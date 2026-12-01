#!/usr/bin/env bash
# The browser specs on recordings, with no stack (E2E_NO_STACK; docs/CI.md,
# "No-stack specs"): apps/web/scripts/recorded-specs.mjs's specs, their tests
# not tagged @e2e, against CI's built page served from files, the planner,
# the gateway and the map answered from recordings and fixtures
# (e2e/noStack.ts), in the browsers' image with no network at all: nothing
# to start, nothing to warm, and a request no recording answers fails its
# test with its path. RUNS is one runner's arguments from ci.yml's e2e-plan
# (e2e_plan.sh, which works out the specs and balances the runners by their
# tests' seconds); SPECS names them by hand instead, those on recordings
# kept. WORKERS is the browsers a runner. The page is apps/web/dist when it
# holds this commit's key (CI's cache, the stack shards' too), else built.
# Playwright's image is apps/web/package.json's (playwright_image.sh).
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
PW=${PLAYWRIGHT_IMAGE:-$(scripts/ci/playwright_image.sh)}
start=$SECONDS
(cd apps/web && { [ -f node_modules/.package-lock.json ] || npm ci --no-audit --no-fund >&2; })

if [ -n "${RUNS:-}" ]; then
  mapfile -t args < <(jq -r '.[]' <<< "$RUNS")
else
  # shellcheck disable=SC2086  # the specs are a word list
  mapfile -t args < <(cd apps/web && node scripts/recorded-specs.mjs ${SPECS:-})
fi
[ ${#args[@]} -gt 0 ] || { echo "e2e-recorded: no spec on recordings asked" >&2 && exit 0; }
echo "e2e-recorded: ${args[*]}" >&2

page=$(bash .github/e2e-keys.sh | awk '$1 == "page" { print $2 }')
if [ "$(cat apps/web/dist/.page-key 2> /dev/null)" != "$page" ]; then
  run_in apps/web npx vite build
  echo "$page" > apps/web/dist/.page-key
fi
docker image inspect "$PW" > /dev/null 2>&1 || docker pull -q "$PW" > /dev/null
echo "e2e-recorded: page and browsers ready at $((SECONDS - start)) s"

# A network with no way out (docker's --internal: no gateway), so a request
# that left the browser could not be answered at all. Not --network none:
# with no interface Chromium says it is offline (navigator.onLine false),
# and the page's queries then hold their retries until it is online, 30 s
# at a time (overlay.spec's refused Google session, run 46495777793).
docker network inspect wingtip-offline > /dev/null 2>&1 || docker network create --internal wingtip-offline > /dev/null
repeat=""
[ "${REPEAT:-1}" -le 1 ] || repeat="--repeat-each=$REPEAT"
t=$SECONDS
status=0
# shellcheck disable=SC2086  # repeat is one word or none
run docker run --rm --network wingtip-offline -e CI=1 -e E2E_NO_STACK=1 -e E2E_FULL -e PLAYWRIGHT_JSON_OUTPUT_NAME -v "$PWD/apps/web:/w" -w /w "$PW" \
  npx playwright test "${args[@]}" --grep-invert @e2e --pass-with-no-tests ${WORKERS:+--workers="$WORKERS"} --reporter="${REPORTER:-list,github}" $repeat || status=$?
echo "e2e-recorded: the specs ran in $((SECONDS - t)) s, $((SECONDS - start)) s in all"
exit "$status"
