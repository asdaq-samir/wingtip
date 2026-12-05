#!/usr/bin/env bash
# The browser specs this branch adds or edits, run before it is pushed
# (decision 0048; the calm wave, the owner, 2026-11-29): only those, at most
# three minutes, against the owner's live stack. What else the change
# reaches is the wave's validation's, on GitHub.
#
#   scripts/dev/branch-specs.sh [--list] [--dev] [--repeat N] [--project P] [spec ...]
#
# The specs: with none named, `git diff --name-only --diff-filter=AM <base>
# -- apps/web/e2e`, the base where this branch left origin/main, each
# *.spec.ts; or the ones named (`e2e/undo.spec.ts:83`, a line to run one
# test), to run again a spec that failed on CI.
#
# The page is CI's, so a failure only CI shows shows here: this checkout's
# own production build (`vite build`, as the gateway's image does) served by
# `vite preview` on a free port, its /api passed to the live stack's gateway
# on :8080 (vite.config.ts's proxy), so the specs drive this branch's code
# over the owner's one stack and its warm planner. The build is made once
# for a tree: kept in the docker volume wingtip-web-dist, keyed by the
# tree, the lockfile and any uncommitted diff, in a folder per worktree
# (the newest three of each kept; a folder pruned once not run for a week
# and of no worktree this clone lists), so parallel runs, of this clone's
# worktrees or another clone's, never evict one another's build. And
# the Mac's CPU is slowed to a CI runner's: e2e/test.ts sets Chromium's
# CPU throttling to $E2E_CPU_THROTTLE (default 1.5; 0 or 1 is none; why 1.5:
# docs/LOCAL-DEV.md, "Browser specs like CI's"). Retries are off, so a
# test that needs one fails here.
#   --dev        the old page, Vite's dev server (hot reload, no build), for
#                a developer who wants it; still throttled.
#   --repeat N   each test N times (Playwright's --repeat-each), to catch
#                one that fails now and then; default 1.
#   --project P  Playwright's project, mobile (the default) or desktop.
#   --list       names the specs and stops.
#   --cpu-gl     the browsers on CI's share of a runner: two CPUs
#                ($E2E_GL_CPUS) and two workers, as ci.yml's e2e gives
#                them. WebGL is SwiftShader both here and on CI (no GPU in
#                either container; docs/LOCAL-DEV.md, "Browser specs like
#                CI's"), so what differs is the cores it draws on: twelve
#                here, about two there. On by itself when a spec's name
#                says map, 3d or terrain; --no-cpu-gl turns it off.
# A spec on recordings (apps/web/scripts/recorded-specs.mjs) runs its tests
# not tagged @e2e with no stack at all (E2E_NO_STACK, e2e/noStack.ts;
# docs/LOCAL-DEV.md, "No-stack specs"): the same build, everything else
# answered from files, no sign-in, the live stack never asked; only what
# is left (its @e2e journeys, the other specs) goes to the live stack.
# The one stack on the Mac is the owner's (CLAUDE.md, Checks): only when it
# is down does this fall back to CI's (mise run e2e:build, e2e:warm, e2e:up,
# e2e:test, e2e:down), taken down again after; that one is CI's already, so
# it takes the specs and --repeat and no throttle. Playwright's --global-timeout
# ends a run of the branch's own specs at three minutes, its summary
# written; a run of named specs or with --repeat has no cap.
set -euo pipefail

here=$(cd "$(dirname "$0")/../.." && pwd -P)
PATH=$PATH:$HOME/.docker/bin:/Applications/Docker.app/Contents/Resources/bin
turn="$here/scripts/dev/one-at-a-time.sh"
CAP_MS=180000
list="" dev="" repeat=1 project=mobile named="" gl=auto
while [ $# -gt 0 ]; do
  case $1 in
    --list) list=1 ;;
    --dev) dev=1 ;;
    --repeat) repeat=${2:?--repeat wants a number}; shift ;;
    --project) project=${2:?--project wants a name}; shift ;;
    --cpu-gl) gl=1 ;;
    --no-cpu-gl) gl="" ;;
    -*) sed -n '2,45p' "$0" | sed 's/^# \{0,1\}//'; exit 64 ;;
    *) named="$named ${1#apps/web/}" ;;
  esac
  shift
done
case $repeat in '' | *[!0-9]* | 0) echo "branch-specs: --repeat wants a whole number, 1 or more" >&2; exit 64 ;; esac
named=$(xargs <<<"$named")
# Only the branch's own specs, run once, have the three-minute cap; a run
# of named specs or of repeats has none.
cap=""
if [ -z "$named" ] && [ "$repeat" = 1 ]; then cap="--global-timeout=$CAP_MS"; fi
tree=$(git -C "$here" rev-parse 'HEAD^{tree}')

if [ -n "$named" ]; then
  specs=$named
else
  base=$(git -C "$here" merge-base origin/main HEAD)
  specs=$(git -C "$here" diff --name-only --diff-filter=AM "$base" -- apps/web/e2e | grep '\.spec\.ts$' | sed 's|^apps/web/||' | xargs || true)
  if [ -z "$specs" ]; then
    echo "branch-specs: the branch adds or edits no browser spec"
    exit 0
  fi
  echo "branch-specs: $(wc -w <<<"$specs" | tr -d ' ') specs added or edited: $specs"
fi
if [ -n "$list" ]; then
  [ -z "$named" ] || echo "branch-specs: named: $named"
  exit 0
fi
# CI's cores for the browsers' software WebGL, for a map or 3D spec.
if [ "$gl" = auto ]; then
  gl=""
  for spec in $specs; do
    case $(basename "${spec%%:*}") in *map* | *3d* | *terrain*) gl=1 ;; esac
  done
fi
glcpus=() workers=""
if [ -n "$gl" ]; then
  glcpus=(--cpus "${E2E_GL_CPUS:-2}")
  workers="--workers=2"
  echo "branch-specs: --cpu-gl, the browsers on ${E2E_GL_CPUS:-2} CPUs and two workers, as on CI's runner"
fi

# Playwright's image at apps/web/package.json's version, as CI's (infra/docker-compose.ci.yml).
image=mcr.microsoft.com/playwright:v$(jq -r '.devDependencies["@playwright/test"]' "$here/apps/web/package.json")-noble
# Which run with no stack, and the grep that leaves their tests out of the
# stack's run; a spec on recordings stays for the stack only for its @e2e ones.
recorded() { docker run --rm -v "$here/apps/web:/w" -w /w "$image" node scripts/recorded-specs.mjs "$@"; }
# shellcheck disable=SC2086 # one argument per spec file
nostack=$(recorded $specs | xargs)
stack_grep=$(recorded --stack-grep)
stack=""
for s in $specs; do
  if ! grep -qxF "$s" <<<"$(tr ' ' '\n' <<<"$nostack")" || grep -q '@e2e' "$here/apps/web/${s%%:*}"; then stack="$stack $s"; fi
done
stack=$(xargs <<<"$stack")
[ -z "$nostack" ] || echo "branch-specs: with no stack: $nostack"
[ -z "$stack" ] || echo "branch-specs: on the live stack: $stack"
if [ -n "$stack" ] && ! curl -sf -o /dev/null http://localhost:8080/app/; then
  # The owner's stack is down: CI's stack of this worktree's own (mise-tasks/e2e),
  # every spec on it as on CI, then down.
  echo "branch-specs: the live stack is down; CI's stack for this run alone"
  trap 'mise run e2e:down' EXIT
  "$turn" "e2e stack" sh -c 'mise run e2e:build && mise run e2e:warm && mise run e2e:up'
  # shellcheck disable=SC2086 # $cap is one option or none; one argument per spec file
  "$turn" "branch specs" mise run e2e:test --retries=0 --repeat-each="$repeat" --project="$project" $cap $stack $nostack
  echo "branch-specs: passed on CI's stack"
  exit 0
fi

# The build's key: the tree, what is changed and not yet committed (a run of
# named specs may be on a dirty tree), the image and the lockfile.
dirty=$(git -C "$here" diff HEAD -- apps | shasum -a 256 | cut -c1-12)
key=$({ echo "$tree $dirty $image"; cat "$here/apps/web/package-lock.json"; } | shasum -a 256 | cut -c1-16)
vol=wingtip-npm-branch-specs-$({ cat "$here/apps/web/package-lock.json"; echo "$image"; } | shasum -a 256 | cut -c1-12)
wt=$(printf %s "$here" | shasum -a 256 | cut -c1-12)
live_wt=$(git -C "$here" worktree list --porcelain | sed -n 's/^worktree //p' | while read -r w; do printf '%s\n' "$w" | shasum -a 256 | cut -c1-12; done | xargs)
auth=$(sed -n 's/^MAILPIT_UI_AUTH=//p' "$HOME/Developer/wingtip/.env" 2>/dev/null || true)
# What runs in the browsers' image, in apps/web; the specs are its arguments.
inner=$(
  cat <<'INNER'
set -e
[ -f node_modules/.package-lock.json ] || npm ci --no-audit --no-fund --loglevel=error
# Free ports a run, so parallel runs never collide (port 0 is refused by
# --strictPort): the page's, the no-stack server's (E2E_NO_STACK_PORT) and
# the HAR specs' page (E2E_HAR_PORT, e2e/noStack.ts).
ports=$(node -e 'const net=require("net");const a=net.createServer().listen(0,()=>{const b=net.createServer().listen(0,()=>{console.log(a.address().port,b.address().port);a.close();b.close()})})')
port=${ports% *} har_port=${ports#* }
# One folder of builds per worktree, so a run never evicts another's build;
# only this worktree's older ones go, and a gone worktree's whole folder:
# not run for a week and of no worktree this clone lists (another clone's
# worktrees, and one added after this run listed them, are not listed:
# kept while they run).
mine=/dist-cache/$WT
mkdir -p "$mine" && touch "$mine"
dist=$mine/$KEY
export E2E_NO_STACK_PORT=$port E2E_HAR_PORT=$har_port
build() {
  [ ! -f "$dist/index.html" ] || return 0
  echo "branch-specs: building the page (kept for this tree)"
  rm -rf "$dist.tmp"
  npx vite build --outDir "$dist.tmp" --emptyOutDir > /tmp/build.log 2>&1 || { tail -30 /tmp/build.log; exit 1; }
  mv "$dist.tmp" "$dist"
  ls -dt "$mine"/*/ | tail -n +4 | xargs -r rm -rf
}
for d in $(find /dist-cache -mindepth 1 -maxdepth 1 -type d -mtime +7); do
  echo "$LIVE_WT" | grep -qw "$(basename "$d")" || rm -rf "$d"
done
if [ -n "$NO_STACK_SPECS" ]; then
  build
  echo "branch-specs: no stack, the page built, CPU throttled ${E2E_CPU_THROTTLE}x, each test x$REPEAT"
  # shellcheck disable=SC2086
  E2E_NO_STACK=1 E2E_PAGE=$dist npx playwright test --project="$PROJECT" --reporter=list --retries=0 --repeat-each="$REPEAT" --grep-invert @e2e --pass-with-no-tests $CAP $NO_STACK_SPECS
fi
[ $# -gt 0 ] || exit 0
if [ -n "$DEV" ]; then
  npx vite --host 127.0.0.1 --port "$port" --strictPort > /tmp/vite.log 2>&1 &
else
  build
  npx vite preview --outDir "$dist" --host 127.0.0.1 --port "$port" --strictPort > /tmp/vite.log 2>&1 &
fi
for _ in $(seq 1 300); do
  # Vite colours its lines even into a file, "Local" and its colon apart.
  url=$(sed 's/\x1b\[[0-9;]*m//g' /tmp/vite.log | sed -n 's/.*Local: *\(http[^ ]*\).*/\1/p' | head -1)
  [ -n "$url" ] && break
  sleep 0.1
done
[ -n "$url" ] || { cat /tmp/vite.log; exit 1; }
echo "branch-specs: this branch's page at $url ($([ -n "$DEV" ] && echo "dev server" || echo "build")), CPU throttled ${E2E_CPU_THROTTLE}x, each test x$REPEAT"
# $CAP and $WORKERS are one option or none.
# shellcheck disable=SC2086
BASE_URL=${url%/app/} npx playwright test --project="$PROJECT" --reporter=list --retries=0 --repeat-each="$REPEAT" --grep-invert "$STACK_GREP" --pass-with-no-tests $CAP $WORKERS "$@"
INNER
)
# shellcheck disable=SC2086 # one argument per spec file
# The Mac's own zone and language (TZ, LANG) go in as they are:
# playwright.config.ts sets CI's, UTC and en-US, whatever they say.
"$turn" "branch-specs ($(basename "$here"))" docker run --rm --network host -e CI=1 ${glcpus[@]+"${glcpus[@]}"} \
  -e TZ -e LANG -e MAILPIT_URL=http://localhost:8025 -e MAILPIT_UI_AUTH="$auth" \
  -e DEV="$dev" -e KEY="$key" -e WT="$wt" -e LIVE_WT="$live_wt" -e REPEAT="$repeat" -e CAP="$cap" -e WORKERS="$workers" -e PROJECT="$project" \
  -e NO_STACK_SPECS="$nostack" -e STACK_GREP="$stack_grep" \
  -e E2E_CPU_THROTTLE="${E2E_CPU_THROTTLE:-1.5}" \
  -v "$here:/repo" -v "$vol:/repo/apps/web/node_modules" -v wingtip-web-dist:/dist-cache \
  -w /repo/apps/web "$image" sh -c "$inner" sh $stack
echo "branch-specs: passed"
