#!/usr/bin/env bash
# The browser specs on recordings, with no stack (E2E_NO_STACK; docs/CI.md,
# "No-stack specs"): apps/web/scripts/recorded-specs.mjs's specs, their tests
# not tagged @e2e, against CI's built page served from files, the planner,
# the gateway and the map answered from recordings and fixtures
# (e2e/noStack.ts), in the browsers' image with no network at all: nothing
# to start, nothing to warm, and a request no recording answers fails its
# test with its path. On a pull request (BASE set), those of them the change
# reaches (reached-specs.mjs); BASE empty, all of them; SPECS (ci.yml's
# `specs`) names them, those on recordings kept. SHARD (i/n) splits them by
# test, WORKERS the browsers a runner. The page is apps/web/dist when it
# holds this commit's key (CI's cache, the stack shards' too), else built.
# Needs PLAYWRIGHT_IMAGE.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
PW=${PLAYWRIGHT_IMAGE:?the image ci.yml names}
start=$SECONDS
(cd apps/web && { [ -d node_modules ] || npm ci --no-audit --no-fund >&2; })

if [ -n "${SPECS:-}" ]; then
  # shellcheck disable=SC2086  # the specs are a word list
  specs=$(cd apps/web && node scripts/recorded-specs.mjs $SPECS | xargs)
elif [ -n "$BASE" ]; then
  # shellcheck disable=SC2046  # the reached specs are a word list
  specs=$(cd apps/web && node scripts/recorded-specs.mjs $(changed | node scripts/reached-specs.mjs) | xargs)
  [ -n "$specs" ] || { echo "e2e-recorded: the change reaches no spec on recordings" >&2 && exit 0; }
else
  specs=$(cd apps/web && node scripts/recorded-specs.mjs | xargs)
fi
[ -n "$specs" ] || { echo "e2e-recorded: no spec on recordings asked" >&2 && exit 0; }
echo "e2e-recorded: $(wc -w <<< "$specs" | tr -d ' ') specs: $specs" >&2

# PLAN=1 (ci.yml's e2e-recorded-plan): the specs and the shards only, a
# runner for each MIN_TESTS tests, at most RUNNERS, as Playwright lists them.
if [ -n "${PLAN:-}" ]; then
  # shellcheck disable=SC2086  # the specs are a word list
  list=$(cd apps/web && CI=1 E2E_NO_STACK=1 E2E_FULL=${E2E_FULL:-} npx playwright test --list $specs --grep-invert @e2e 2>&1) || {
    echo "::error title=No-stack specs::Playwright could not list the specs" >&2
    tail -20 <<< "$list" >&2
    exit 1
  }
  tests=$(sed -nE 's/^Total: ([0-9]+) tests?.*/\1/p' <<< "$list")
  n=$(((${tests:-0} * ${REPEAT:-1} + ${MIN_TESTS:-15} - 1) / ${MIN_TESTS:-15}))
  [ "$n" -le "${RUNNERS:-8}" ] || n=${RUNNERS:-8}
  echo "e2e-recorded: ${tests:-0} tests over $n runners" >&2
  echo "specs=$specs"
  echo "shards=$(jq -nc --argjson n "$n" '[range(1; $n + 1) | "\(.)/\($n)"]')"
  echo "page=$(bash .github/e2e-keys.sh | awk '$1 == "page" { print $2 }')"
  exit 0
fi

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
# shellcheck disable=SC2086  # the specs are a word list
run docker run --rm --network wingtip-offline -e CI=1 -e E2E_NO_STACK=1 -e E2E_FULL -e PLAYWRIGHT_JSON_OUTPUT_NAME -v "$PWD/apps/web:/w" -w /w "$PW" \
  npx playwright test $specs --grep-invert @e2e --pass-with-no-tests ${WORKERS:+--workers="$WORKERS"} ${SHARD:+--shard="$SHARD"} --reporter="${REPORTER:-list,github}" $repeat || status=$?
echo "e2e-recorded: the specs ran in $((SECONDS - t)) s, $((SECONDS - start)) s in all"
exit "$status"
