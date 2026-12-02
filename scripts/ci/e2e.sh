#!/usr/bin/env bash
# The browser specs on the stack (apps/web/e2e): the three images this
# commit runs, the page, the stack up and the planner warm, then the specs.
# RUNS is one shard's arguments from ci.yml's e2e-plan (e2e_plan.sh, which
# works out the specs and balances the shards); SPECS (and SHARD, i/n) names
# them by hand instead (e2e-again); neither, every spec. PAGE is the page's
# key. WARM_ONLY=1 starts the planner alone on data/raw and stops it once
# warm: main's e2e-images does, so the FAA files and what the warm-up
# keeps beside them are in CI's cache before a shard needs them. Each image is pulled by its key
# (.github/e2e-keys.sh), which main's push builds (e2e_images.sh), and
# built here only when no commit has pushed that key; the page is built
# once per key. The pulls, the page and the stack start side by side, and
# the gateway's class-data archive is kept in data/raw (CI's cache) so the
# next start reads it. IOS_AUDIT=1 adds every iPhone and iPad size. Needs
# REGISTRY to pull; Playwright's image is apps/web/package.json's
# (playwright_image.sh).
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
PW=${PLAYWRIGHT_IMAGE:-$(scripts/ci/playwright_image.sh)}
compose() { docker compose -f docker-compose.yml -f infra/docker-compose.ci.yml "$@"; }
# npm's own record of an install, not a bare folder a cache restore can make (as web.sh).
web_packages() { [ -f apps/web/node_modules/.package-lock.json ] || (cd apps/web && npm ci --no-audit --no-fund >&2); }

specs=${SPECS:-}
# A full run (the night, or one asked for in full) takes the iOS audit's
# projects too (playwright.config.ts's E2E_FULL).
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

mkdir -p apps/web/dist
# The warm-up fetches what the ground lists name; a shard only checks it has it.
scripts/ci/e2e_data.sh ${WARM_ONLY:+--fetch} data/raw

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
# From here the stack reaches nothing outside: the planner, warm, is taken
# off its one way out (infra/docker-compose.ci.yml's networks; docs/CI.md,
# "No live internet"). The browsers run in the gateway's network, where the
# page is http://localhost:8080 and the inbox is reached by its name. That
# network has no default route, which WebKit's GLib network monitor reads
# as offline (navigator.onLine false, so the page raises no problem: "a
# service out" never showed its Try Again); GLib's base monitor, which
# takes the network as there, is the one the browsers use.
run docker network disconnect "$(compose config --format json | jq -r .networks.outside.name)" "$(compose ps -q planner)"
gateway=$(compose ps -q gateway)
pw() {
  # shellcheck disable=SC2086  # repeat is one word or none
  run docker run --rm --network "container:$gateway" -e MAILPIT_URL=http://mailpit:8025 -e GIO_USE_NETWORK_MONITOR=base -e CI=1 -e IOS_AUDIT -e E2E_FULL -e PLAYWRIGHT_JSON_OUTPUT_NAME -e PLAYWRIGHT_JUNIT_OUTPUT_NAME=test-results/junit.xml -v "$PWD/apps/web:/w" -w /w "$PW" \
    npx playwright test "$@" "${stack_only[@]}" --reporter="${REPORTER:-list,github,json},junit" $repeat ${RETRIES:+--retries="$RETRIES"}
}
# Playwright's JSON report: each test's seconds for main's next plan. Its
# JUnit, test-results/junit.xml, is what ci.yml's action-junit-report reads.
export PLAYWRIGHT_JSON_OUTPUT_NAME=${PLAYWRIGHT_JSON_OUTPUT_NAME:-test-results/timings-0.json}
status=0
if [ -n "${RUNS:-}" ]; then
  # A balanced shard (e2e_shards.py): its arguments, a --grep among them, as given.
  mapfile -t args < <(jq -r '.[]' <<< "$RUNS")
  pw "${args[@]}" || status=$?
else
  # shellcheck disable=SC2086  # the specs are a word list
  pw $specs ${SHARD:+--shard="$SHARD"} || status=$?
fi
exit "$status"
