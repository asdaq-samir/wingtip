#!/usr/bin/env bash
# A red browser test of a CI run, rerun on the Mac in seconds, with no stack:
#   scripts/dev/repro.sh <run-id> <e2e/file.spec.ts:line> [--project mobile] [--cpus 1]
# From the run's artifacts (ci.yml's e2e, on failure): the test's HAR, which
# e2e/test.ts kept beside its trace, and CI's own build of the page for the
# run's page key (page-<key>-<n>; .github/e2e-keys.sh). The page is served as
# the gateway serves it (repro_page.mjs), every other request is answered from
# the HAR (E2E_REPLAY, Playwright's routeFromHAR) with no network at all, and
# the test runs alone, without a retry, from the run's own commit, in CI's
# browser image. It opens nothing: it prints the result beside CI's, the time
# and both traces. Never a local build: a run with no page or no HAR says so,
# and how to get them (docs/CI.md, "Reproducing a failure"). --cpus gives
# the browser a runner's share of the Mac (CI's four cores carry the stack
# and two workers): a test that fails on CI's pace and passes on the Mac's.
# --cpu-gl gives it two (--cpus 2, unless --cpus says), CI's share for its
# software WebGL: SwiftShader on CI and here alike, on fewer cores there
# (docs/LOCAL-DEV.md, "Browser specs like CI's"); on by itself for a spec
# whose name says map, 3d or terrain, --no-cpu-gl off. The zone and
# language are CI's (UTC, en-US; playwright.config.ts) whatever the Mac's.
# --harness takes the replay's own files (e2e/test.ts, account.ts,
# replay.ts, auth.setup.ts and playwright.config.ts) from this checkout,
# for a run made before they changed.
# A test that failed in e2e-recorded (its playwright-recorded-<n>) ran with
# no stack (E2E_NO_STACK, e2e/noStack.ts): it runs so here too, CI's page and
# the recordings of its commit answering, not its HAR, and no sign-in.
#   GH_API     a script that reads GitHub's API as you (default:
#              ~/wingtip-audits/gh-api.sh; `<path> [curl args]`, token unprinted)
#   REPRO_DIR  where runs are kept (~/.cache/wingtip/repro)
set -euo pipefail
cd "$(dirname "$0")/../.."
root=$PWD
run=${1:?usage: repro.sh <run-id> <e2e/file.spec.ts:line> [--project mobile]}
want=${2:?usage: repro.sh <run-id> <e2e/file.spec.ts:line> [--project mobile]}
shift 2
project=mobile
cpus=()
harness=
gl=auto
while [ $# -gt 0 ]; do
  case "$1" in
    --project) project=${2:?--project wants a name} && shift 2 ;;
    --cpus) cpus=(--cpus "${2:?--cpus wants a number}") && shift 2 ;;
    --harness) harness=1 && shift ;;
    --cpu-gl) gl=1 && shift ;;
    --no-cpu-gl) gl="" && shift ;;
    *) echo "repro: what is $1?" >&2 && exit 64 ;;
  esac
done
api=${GH_API:-$HOME/wingtip-audits/gh-api.sh}
pw=$(sed -nE 's/^ *PLAYWRIGHT_IMAGE: *//p' .github/workflows/ci.yml | head -1)
dir=${REPRO_DIR:-$HOME/.cache/wingtip/repro}/$run
mkdir -p "$dir"
start=$SECONDS
file=${want%%:*}
line=${want#*:}
line=${line%%:*}
if [ "$gl" = auto ]; then
  case $(basename "$file") in *map* | *3d* | *terrain*) gl=1 ;; *) gl="" ;; esac
fi
if [ -n "$gl" ] && [ ${#cpus[@]} = 0 ]; then
  cpus=(--cpus 2)
  echo "repro: --cpu-gl, the browser on 2 CPUs, CI's share for its software WebGL"
fi

# The run, its commit and its artifacts.
[ -s "$dir/run.json" ] || "$api" "actions/runs/$run" > "$dir/run.json"
sha=$(jq -r .head_sha "$dir/run.json")
ref=$(jq -r .head_branch "$dir/run.json")
[ -s "$dir/artifacts.json" ] || "$api" "actions/runs/$run/artifacts?per_page=100" > "$dir/artifacts.json"
fetch() { # name: the artifact, unzipped into $dir/<name> once
  [ -d "$dir/$1" ] && return 0
  local id
  id=$(jq -r --arg n "$1" '.artifacts[] | select(.name == $n) | .id' "$dir/artifacts.json")
  [ -n "$id" ] || return 1
  "$api" "actions/artifacts/$id/zip" -L -o "$dir/$1.zip"
  mkdir -p "$dir/$1" && unzip -q -o "$dir/$1.zip" -d "$dir/$1" && rm "$dir/$1.zip"
}
for name in $(jq -r '.artifacts[].name | select(startswith("playwright-"))' "$dir/artifacts.json"); do fetch "$name"; done

# The test's own record (network.json beside its HAR), its first attempt.
pick=$(find "$dir"/playwright-* -name network.json 2> /dev/null | while read -r j; do
  jq -r --arg f "$file" --argjson l "$line" --arg p "$project" \
    'select(.file == $f and .line == $l and .project == $p) | "\(.retry)\t\(input_filename)"' "$j"
done | sort -n | head -1 | cut -f2)
again="gh workflow run ci.yml --ref $ref -f specs=$file:$line -f repeat=1"
if [ -z "$pick" ]; then
  base=$(basename "$file" .spec.ts)
  traces=$(find "$dir"/playwright-* -path "*/$base-*-$project*/trace.zip" 2> /dev/null || true)
  echo "repro: run $run kept no HAR for [$project] $file:$line (a run before HARs, or the test passed)." >&2
  [ -z "$traces" ] || echo "repro: its traces: $(echo "$traces" | xargs)" >&2
  echo "repro: a run that keeps one: $again" >&2
  exit 2
fi
kept=$(dirname "$pick")
shard=$(sed -E "s#^$dir/playwright-(recorded-)?([0-9]+)/.*#\2#" <<< "$kept")
nostack=""
case "$kept" in "$dir"/playwright-recorded-*) nostack=1 ;; esac

# CI's page, for the run's page key: never one built here.
git cat-file -e "$sha^{commit}" 2> /dev/null || git fetch -q origin "$sha"
key=$(REV=$sha bash .github/e2e-keys.sh | awk '$1 == "page" { print $2 }')
page=$(jq -r --arg k "page-$key-" '.artifacts[].name | select(startswith($k))' "$dir/artifacts.json" | sort | head -1)
fetch "${page:-page-$key-$shard}" || {
  echo "repro: run $run uploaded no page for key $key: rerun it on CI ($again)" >&2
  exit 2
}
page=${page:-page-$key-$shard}
[ "$(cat "$dir/$page/.page-key" 2> /dev/null)" = "$key" ] || echo "repro: warning: $page has no .page-key $key" >&2

# The run's own commit of apps/web, and its packages in a volume by lock.
src=$dir/src
[ -d "$src/apps/web" ] || { mkdir -p "$src" && git archive "$sha" apps/web | tar -x -C "$src"; }
if [ -n "$harness" ]; then
  for f in test.ts account.ts replay.ts auth.setup.ts; do cp "apps/web/e2e/$f" "$src/apps/web/e2e/$f"; done
  cp apps/web/playwright.config.ts "$src/apps/web/playwright.config.ts"
fi
# The HAR as CI zipped it (bodies beside it), its bodies embedded for the replay.
mkdir -p "$dir/replay"
python3 -I - "$kept/network.har.zip" "$dir/replay/network.har" << 'EOF'
import base64, json, sys, zipfile
z = zipfile.ZipFile(sys.argv[1])
har = json.loads(z.read("har.har"))
for e in har["log"]["entries"]:
    content = e["response"]["content"]
    if content.get("_file"):
        content.update(text=base64.b64encode(z.read(content.pop("_file"))).decode(), encoding="base64")
json.dump(har, open(sys.argv[2], "w"))
EOF
modules="wingtip-repro-nm-$(git show "$sha:apps/web/package-lock.json" | shasum | cut -c1-12)"
docker run --rm -v "$src/apps/web:/w" -v "$modules:/w/node_modules" -w /w "$pw" \
  sh -c '[ -f node_modules/.package-lock.json ] || npm ci --no-audit --no-fund --loglevel=error > /dev/null'
ready=$((SECONDS - start))

# The test alone, its first attempt's HAR answering, no network.
out=$dir/out
rm -rf "$out" && mkdir -p "$out"
begin=$SECONDS
set +e
# With no stack, the recordings answer and the page is read from /page; else the HAR.
answers=(-e E2E_REPLAY=/replay/network.har)
[ -z "$nostack" ] || answers=(-e E2E_NO_STACK=1 -e E2E_PAGE=/page)
# No way out, but a network: with none Chromium is offline (e2e_recorded.sh).
docker network inspect wingtip-offline > /dev/null 2>&1 || docker network create --internal wingtip-offline > /dev/null
docker run --rm --network wingtip-offline ${cpus[@]+"${cpus[@]}"} -e CI=1 -e E2E_FULL=1 -e IOS_AUDIT=1 "${answers[@]}" \
  -v "$src/apps/web:/w" -v "$modules:/w/node_modules" -v "$dir/$page:/page:ro" -v "$dir/replay:/replay:ro" \
  -v "$root/scripts/dev/repro_page.mjs:/repro_page.mjs:ro" -v "$out:/w/test-results" -w /w "$pw" \
  sh -c '[ -n "$E2E_NO_STACK" ] || node /repro_page.mjs /page 8080 & exec npx playwright test "$0" --project="$1" --retries=0 --reporter=list --trace=on' \
  "$file:$line" "$project" > "$dir/run.log" 2>&1
status=$?
set -e
took=$((SECONDS - begin))

# Beside CI's: the first error each gave.
first_error() { grep -m1 -A4 -E '^[[:space:]]*Error: ' "$1" 2> /dev/null | sed -E 's/^ +//; /^$/d' | head -4 | sed '2,$s/^/        /' || true; }
ours=$(first_error "$dir/run.log")
theirs=$(first_error "$kept/error-context.md")
sed -nE '/^[[:space:]]+[✘✓-] +[0-9]+ /p; /^[[:space:]]+[0-9]+ (passed|failed|flaky)/p' "$dir/run.log"
echo
if [ $status = 0 ]; then
  echo "repro: PASSED here, failed on CI: not reproduced (the HAR answered; the difference is timing or the browser)"
else
  echo "repro: FAILED here as on CI"
  echo "  here: $ours"
  [ -z "$theirs" ] || echo "  CI:   $theirs"
fi
echo "repro: the test ran in ${took} s (${ready} s to fetch and ready; ${SECONDS} s in all)"
echo "repro: trace here: $(find "$out" -path '*-setup' -prune -o -name trace.zip -print | head -1)"
echo "repro: CI's trace: $kept/trace.zip; its stack's logs: $dir/playwright-$shard/stack/"
echo "repro: the whole log: $dir/run.log"
exit $status
