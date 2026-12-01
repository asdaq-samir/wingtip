#!/usr/bin/env bash
# The browser specs (apps/web/e2e): the specs the change reaches, the three
# images this commit runs, the page, the stack up and the planner warm,
# then the specs. The specs are apps/web/scripts/reached-specs.mjs's, which
# follows a changed source file through the import graph to the specs that
# draw it, and the @smoke set when the suite's own machinery changed; BASE
# empty, every spec. PLAN=1 only works them out, for ci.yml's e2e-plan:
# `specs=`, `shards=` and `assign=`, each shard's runs balanced by its
# tests' measured seconds (e2e_shards.py, about six minutes of tests a
# shard, at most 16), and `page=`, the page's key. RUNS (a shard's arguments),
# or SPECS and SHARD (i/n, Playwright's own split), and PAGE are then used
# as given. WARM_ONLY=1 starts the planner alone on data/raw and stops it once
# warm: main's e2e-images does, so the FAA files and what the warm-up
# keeps beside them are in CI's cache before a shard needs them. Each image is pulled by its key
# (.github/e2e-keys.sh), which main's push builds (e2e_images.sh), and
# built here only when no commit has pushed that key; the page is built
# once per key. The pulls, the page and the stack start side by side, and
# the gateway's class-data archive is kept in data/raw (CI's cache) so the
# next start reads it. IOS_AUDIT=1 adds every iPhone and iPad size. Needs
# PLAYWRIGHT_IMAGE; REGISTRY to pull.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
PW=${PLAYWRIGHT_IMAGE:?the image ci.yml names}
compose() { docker compose -f docker-compose.yml -f infra/docker-compose.ci.yml "$@"; }
# npm's own record of an install, not a bare folder a cache restore can make (as web.sh).
web_packages() { [ -f apps/web/node_modules/.package-lock.json ] || (cd apps/web && npm ci --no-audit --no-fund >&2); }

specs=${SPECS:-}
# The weekly canary runs its planted spec alone (canary.sh): the question is
# whether a red spec turns a shard red, which one shard answers.
[ -z "${CANARY:-}" ] || specs=e2e/canary.spec.ts
if [ -z "$specs" ] && [ -n "$BASE" ]; then
  web_packages # the selection runs depcruise
  specs=$(changed | (cd apps/web && node scripts/reached-specs.mjs))
  if touches '^(scripts/ci/e2e|\.github/(ci-images\.hcl|e2e-keys\.sh|workflows/ci\.yml)|infra/docker-compose\.ci\.yml|docker-compose\.yml)'; then
    specs="$specs $(cd apps/web && grep -rlE "[\"']@smoke[\"']" --include='*.spec.ts' e2e | sort)"
  fi
  specs=$(tr ' ' '\n' <<< "$specs" | sort -u | xargs)
fi
# A full run (the night, or one asked for in full) takes the iOS audit's
# projects too (playwright.config.ts's E2E_FULL), a reached night on the
# specs it reaches.
if [ -z "$BASE" ] || [ "${FULL:-}" = true ]; then export E2E_FULL=1; fi
# The tests that run with no stack (scripts/ci/e2e_recorded.sh, ci.yml's
# e2e-recorded) are left out here: a spec on recordings keeps only its @e2e
# journeys on the stack (apps/web/scripts/recorded-specs.mjs).
# (WARM_ONLY's job has no Node and runs no spec.)
stack_only=()
if [ -z "${WARM_ONLY:-}" ]; then
  stack_only=(--grep-invert "$(cd apps/web && node scripts/recorded-specs.mjs --stack-grep)" --pass-with-no-tests)
fi
keys=$(bash .github/e2e-keys.sh)
PAGE=${PAGE:-$(awk '$1 == "page" { print $2 }' <<< "$keys")}
if [ -n "${PLAN:-}" ]; then
  assign='{}'
  if [ -z "$BASE" ] || [ -n "$specs" ]; then
    web_packages
    # A suite Playwright cannot list (a spec that does not load) is red here,
    # not a night with no shards that looks green (2026-11-30: one import
    # stopped every spec loading, and the full run skipped the suite).
    listed() {
      # shellcheck disable=SC2068  # the specs are a word list
      (cd apps/web && CI=1 E2E_FULL=${E2E_FULL:-} IOS_AUDIT=${IOS_AUDIT:-} npx playwright test --list --reporter=json $@ "${stack_only[@]}" 2> /dev/null) || {
        echo "::error title=Browser specs::Playwright could not list the specs" >&2
        exit 1
      }
    }
    count() { jq '[.. | objects | select(has("specs")) | .specs[].tests | length] | add // 0'; }
    # shellcheck disable=SC2086  # the specs are a word list
    list=$(listed $specs)
    # A full run lists every test: none is a suite that cannot load, not a green night.
    [ -n "$BASE" ] || [ "$(count <<< "$list")" -gt 0 ] || {
      echo "::error title=Browser specs::a full run lists no browser test" >&2
      exit 1
    }
    # None left for the stack (every spec asked runs without it, in
    # e2e-recorded): no shard. A shard with no locations ran Playwright
    # with none, which is every spec: a 28-minute stack suite for a
    # dispatch of two recorded specs (2026-11-30, run 46528970790).
    if [ "$(count <<< "$list")" -eq 0 ]; then
      echo "specs=$specs"
      echo "shards=[]"
      echo "assign={}"
      echo "page=$PAGE"
      exit 0
    fi
    # The shards by each test's measured seconds (e2e_shards.py): the
    # night's timings (CI's cache, e2e-timings.json) or the committed ones.
    timings=e2e-timings.json
    [ -f "$timings" ] || timings=scripts/ci/e2e_timings.json
    assign=$(SHARD_S=$((360 / ${REPEAT:-1} + 1)) python3 scripts/ci/e2e_shards.py plan "$timings" <<< "$list")
    # The locations as given select their tests (a file:line Playwright
    # read otherwise would leave tests out unsaid): listed again, the
    # shards' whole locations give at least the tests the plan counted.
    locs=$(jq -r '[.[][] | select(startswith("--") | not)] | unique | join(" ")' <<< "$assign")
    want=$(python3 scripts/ci/e2e_shards.py count "$locs" <<< "$list")
    # shellcheck disable=SC2086  # the locations are a word list
    got=$(listed $locs | count)
    [ "$got" -ge "$want" ] || {
      echo "::error title=Browser specs::the shards' locations list $got tests, the plan $want" >&2
      exit 1
    }
  fi
  echo "specs=$specs"
  echo "shards=$(jq -c 'keys_unsorted' <<< "$assign")"
  echo "assign=$(jq -c . <<< "$assign")"
  echo "page=$PAGE"
  # Every image's key on one line, for the night issue's record of what ran.
  echo "keys=$(awk '{ printf "%s%s:%s", NR > 1 ? " " : "", $1, $2 }' <<< "$keys")"
  exit 0
fi
[ -n "$specs" ] || [ -z "$BASE" ] || [ -n "${WARM_ONLY:-}" ] || { echo "e2e: the change reaches no spec" && exit 0; }

mkdir -p apps/web/dist
scripts/ci/e2e_data.sh data/raw

# Started at once, waited for below: the browsers' image, each service's
# image by its key (a miss is built), and the page.
start=$SECONDS
pids=()
if [ -z "${WARM_ONLY:-}" ]; then
  docker pull -q "$PW" > /dev/null &
  pids+=($!)
fi
pulls=()
while read -r name key; do
  [ "$name" != page ] || continue
  # shellcheck disable=SC2015  # a failed pull is a miss, built below
  { [ -n "${REGISTRY:-}" ] && docker pull -q "$REGISTRY/$name:e2e-$key" > /dev/null 2>&1 &&
    docker tag "$REGISTRY/$name:e2e-$key" "wingtip-$name:ci"; } &
  pulls+=("$!:$name")
done <<< "$keys"
# The page, unless dist already holds this key's (CI's cache, or the last run here).
if [ -z "${WARM_ONLY:-}" ] && [ "$(cat apps/web/dist/.page-key 2> /dev/null)" != "$PAGE" ]; then
  web_packages
  { run_in apps/web npx vite build && echo "$PAGE" > apps/web/dist/.page-key; } &
  pids+=($!)
fi
missing=()
for p in "${pulls[@]}"; do wait "${p%%:*}" || missing+=("${p#*:}"); done
echo "e2e: images pulled in $((SECONDS - start)) s${missing[*]:+, building ${missing[*]}}"
[ ${#missing[@]} = 0 ] || run docker buildx bake -f .github/ci-images.hcl "${missing[@]}" --load
# The stack's start and the planner's warm-up, each bounded about 3x its
# normal (docs/CI.md, "Hangs"): a shard's stack is healthy 47 to 73 s in and
# the planner warm up to 27 s after (46529069235, 46536749354); main's
# WARM_ONLY warm-up may fetch a cold week's FAA files, so keeps its 15 min.
warmed() { # SECONDS_TO_WARM SECONDS_TO_SCORE
  planner_warm 8084 "$1" || { echo "::error::the planner never reported itself warm" && compose logs --tail 80 planner && exit 1; }
  # And the chart scorer: a route's first checkpoints read each hop's chart
  # and load the model, cold over a minute (de4acaf37: checkpoints.spec's
  # rows short at 30 s, its next test 1.7 min), so the specs' own route
  # is scored here, once, before any test asks.
  local t=$SECONDS
  curl -sf --max-time "$2" -o /dev/null 'http://localhost:8084/api/checkpoints?dep=C81&dest=KDLH' ||
    echo "::warning::the first checkpoints (C81 to KDLH) were not scored"
  echo "e2e: planner warm at $((SECONDS - start)) s, its scorer $((SECONDS - t)) s of it"
  compose logs planner 2> /dev/null | grep -E 'warm-up failed|Traceback' | sed 's/^/::warning::/' || true
}
if [ -n "${WARM_ONLY:-}" ]; then
  run compose up -d --no-build --wait --wait-timeout 300 db planner weather
  warmed 900 600
  run compose down
  exit 0
fi
# Stopped at the end, on CI, so the JVM writes its class-data archive.
[ -z "${GITHUB_ACTIONS:-}" ] || trap 'compose stop -t 20 gateway > /dev/null 2>&1 || true' EXIT
run compose up -d --no-build --wait --wait-timeout 180 db mailpit gateway planner weather
echo "e2e: stack healthy at $((SECONDS - start)) s"
for p in "${pids[@]}"; do wait "$p"; done
for _ in $(seq 240); do
  if curl -sf --max-time 5 -o /dev/null http://localhost:8080/app/plan; then break; fi
  sleep 1
done
warmed 120 180
echo "e2e: gateway $(compose logs gateway 2> /dev/null | grep -o 'Started [A-Za-z]* in [0-9.]* seconds' | sed -n 1p || true)"
# What this shard ran on, for the night issue (ci.yml's e2e outputs): the
# FAA chart cycle the planner drew and the browsers' own versions.
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  echo "cycle=$(curl -sf --max-time 10 http://localhost:8084/api/chart | jq -r '.chart_cycle // "?"')" >> "$GITHUB_OUTPUT"
  docker run --rm -v "$PWD/apps/web:/w" -w /w "$PW" node -e 'const p = require("playwright");
    (async () => { const v = []; for (const b of ["chromium", "webkit"]) { const x = await p[b].launch(); v.push(b + " " + x.version()); await x.close(); }
    console.log("browsers=" + v.join(", ")); })()' >> "$GITHUB_OUTPUT" 2> /dev/null || true
fi
# A failure reproduced by hand runs each spec REPEAT times (ci.yml's `repeat`).
repeat=""
[ "${REPEAT:-1}" -le 1 ] || repeat="--repeat-each=$REPEAT"
# The night's verdict on its reds (ci.yml's e2e-again) runs each with no
# retry (RETRIES=0) and a JSON report (REPORTER), to count its failures.
# The stack's connections to the outside logged from here: a service that
# reaches a host not in e2e_outside_known.txt fails the shard with it named
# (e2e_closed.sh; docs/CI.md, "No live internet").
scripts/ci/e2e_closed.sh on
pw() {
  # shellcheck disable=SC2086  # repeat is one word or none
  run docker run --rm --network host -e CI=1 -e IOS_AUDIT -e E2E_FULL -e PLAYWRIGHT_JSON_OUTPUT_NAME -v "$PWD/apps/web:/w" -w /w "$PW" \
    npx playwright test "$@" "${stack_only[@]}" --reporter="${REPORTER:-list,github,json}" $repeat ${RETRIES:+--retries="$RETRIES"}
}
# Playwright's JSON report: each test's seconds for main's next plan, and
# how many ran (tests_ran.py), a shard planned with tests that ran none red.
# The canary's under its own name, so its one spec times no plan.
json=test-results/timings-0.json
[ -z "${CANARY:-}" ] || json=test-results/canary.json
export PLAYWRIGHT_JSON_OUTPUT_NAME=${PLAYWRIGHT_JSON_OUTPUT_NAME:-$json}
status=0
if [ -n "${RUNS:-}" ]; then
  # A balanced shard (e2e_shards.py): its arguments, a --grep among them, as given.
  mapfile -t args < <(jq -r '.[]' <<< "$RUNS")
  pw "${args[@]}" || status=$?
else
  # shellcheck disable=SC2086  # the specs are a word list
  pw $specs ${SHARD:+--shard="$SHARD"} || status=$?
fi
[ "$status" != 0 ] || tests_ran playwright "apps/web/$PLAYWRIGHT_JSON_OUTPUT_NAME" --expect || status=1
scripts/ci/e2e_closed.sh report || status=1
exit "$status"
