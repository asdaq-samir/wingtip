#!/usr/bin/env bash
# The browser suite's one plan (ci.yml's e2e-plan): the specs worked out
# once, listed once by Playwright, split between the stack's shards (e2e.sh)
# and the no-stack ones (e2e_recorded.sh) by recorded-specs.mjs's
# --stack-grep, each side balanced by its tests' measured seconds
# (e2e_shards.py). Prints for $GITHUB_OUTPUT:
#   shards=, assign=     the stack's matrix and each shard's arguments, about
#                        six minutes of tests a shard, at most 16 (STACK=1
#                        alone: a full run or `specs`; a pull request runs
#                        no stack)
#   recorded=, recorded_assign=   the same for the no-stack runners, one for
#                        each MIN_TESTS tests, at most RUNNERS
#   page=, keys=         the page's key, and every image's for the night issue
# With PAGE_BUILD, the page too (apps/web/dist), when any spec is reached.
# The specs: SPECS as given; else on a pull request or a reached night (BASE
# set) those reached-specs.mjs finds the change reaches, and with STACK the
# @smoke set when the suite's own machinery changed; BASE empty, every spec.
# A full run that lists no test, or Playwright unable to list, is red.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
web() { (cd apps/web && "$@"); }
[ -f apps/web/node_modules/.package-lock.json ] || web npm ci --no-audit --no-fund >&2
keys=$(bash .github/e2e-keys.sh)
out() { # STACK_PLAN RECORDED_PLAN, each {"i/n": [argument, ...]}
  echo "shards=$(jq -c 'keys_unsorted' <<< "$1")"
  echo "assign=$(jq -c . <<< "$1")"
  echo "recorded=$(jq -c 'keys_unsorted' <<< "$2")"
  echo "recorded_assign=$(jq -c . <<< "$2")"
  echo "page=$(awk '$1 == "page" { print $2 }' <<< "$keys")"
  # Every image's key on one line, for the night issue's record of what ran.
  echo "keys=$(awk '{ printf "%s%s:%s", NR > 1 ? " " : "", $1, $2 }' <<< "$keys")"
}

specs=${SPECS:-}
if [ -z "$specs" ] && [ -n "$BASE" ]; then
  specs=$(changed | web node scripts/reached-specs.mjs)
  if [ -n "${STACK:-}" ] && touches '^(scripts/ci/e2e|\.github/(ci-images\.hcl|e2e-keys\.sh|workflows/ci\.yml)|infra/docker-compose\.ci\.yml|docker-compose\.yml)'; then
    specs="$specs $(cd apps/web && grep -rlE "[\"']@smoke[\"']" --include='*.spec.ts' e2e | sort)"
  fi
  specs=$(tr ' ' '\n' <<< "$specs" | sort -u | xargs)
  [ -n "$specs" ] || { echo "e2e-plan: the change reaches no spec" >&2 && out {} {} && exit 0; }
fi
echo "e2e-plan: ${specs:-every spec}" >&2
# PAGE_BUILD=1 (ci.yml, on a miss of main's cached page): the page built
# here once, beside the plan, for every runner to download, where each
# runner built it itself.
page_pid=""
if [ -n "${PAGE_BUILD:-}" ]; then
  page=$(awk '$1 == "page" { print $2 }' <<< "$keys")
  { run_in apps/web npx vite build > /dev/null && echo "$page" > apps/web/dist/.page-key; } >&2 &
  page_pid=$!
fi
# A full run (the night, or one asked for in full) takes the iOS audit's
# projects too (playwright.config.ts's E2E_FULL and IOS_AUDIT).
if [ -z "$BASE" ] || [ "${FULL:-}" = true ]; then export E2E_FULL=1; fi
listed() { # LOCATIONS [FLAG...]: Playwright's JSON listing
  local locs=$1
  shift
  # shellcheck disable=SC2086  # the locations are a word list
  web env CI=1 npx playwright test --list --reporter=json --pass-with-no-tests $locs "$@" 2> /dev/null || {
    echo "::error title=Browser specs::Playwright could not list the specs" >&2
    exit 1
  }
}
count() { jq '[.. | objects | select(has("specs")) | .specs[].tests | length] | add // 0'; }
list=$(listed "$specs")
# A full run lists every test: none is a suite that cannot load, not a green night.
[ -n "$BASE" ] || [ "$(count <<< "$list")" -gt 0 ] || {
  echo "::error title=Browser specs::a full run lists no browser test" >&2
  exit 1
}
grep=$(web node scripts/recorded-specs.mjs --stack-grep)
# Main's last full run's seconds, restored by ci.yml (none: an equal split).
timings=e2e-timings.json

# One side's plan: e2e_shards.py over the listing kept by FILTER (--only or
# --except the stack grep), then its locations listed again with the flags
# its shards run with, to check they select at least the tests the plan
# counted (a file:line Playwright read otherwise would leave tests out unsaid).
side() { # NAME FILTER RUN_FLAG...
  local name=$1 filter=$2 plan locs want got
  shift 2
  plan=$(python3 scripts/ci/e2e_shards.py plan "$timings" "$filter" "$grep" <<< "$list")
  locs=$(jq -r '[.[][] | select(startswith("--") | not)] | unique | join(" ")' <<< "$plan")
  if [ -n "$locs" ]; then
    want=$(python3 scripts/ci/e2e_shards.py count "$locs" "$filter" "$grep" <<< "$list")
    got=$(listed "$locs" "$@" | count)
    [ "$got" -ge "$want" ] || {
      echo "::error title=Browser specs::the $name shards' locations list $got tests, the plan $want" >&2
      exit 1
    }
  fi
  echo "$plan"
}
stack='{}'
[ -z "${STACK:-}" ] || stack=$(SHARD_S=$((360 / ${REPEAT:-1} + 1)) side stack --except --grep-invert "$grep")
recorded=$(MIN_TESTS=${MIN_TESTS:-15} MAX_SHARDS=${RUNNERS:-16} side recorded --only --grep-invert @e2e)
[ -z "$page_pid" ] || wait "$page_pid" || { echo "::error title=Browser specs::the page did not build" >&2 && exit 1; }
out "$stack" "$recorded"
