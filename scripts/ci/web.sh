#!/usr/bin/env bash
# The web app's area (apps/web): its API types, tsc, ESLint, Prettier, knip
# and the feature layers, the engine rules the web may hold, the unit tests
# the change reaches (Vitest's own --changed), the build within its
# first-load budget, and the generated files the change touched. Browser
# specs are scripts/ci/e2e.sh's. The build runs beside the checks, and
# tsc, ESLint and Prettier read their caches in node_modules/.cache (CI's
# cache keeps them between runs).
#   BASE=origin/main scripts/ci/web.sh     a pull request's
#   scripts/ci/web.sh                       everything, as the night
#   TESTS="src/x.test.ts ..." scripts/ci/web.sh   those test files alone,
#                                           nothing else (a dispatch's `tests`, web:)
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
W=apps/web
# Installed unless npm's own record of an install is there: the tools' cache
# (node_modules/.cache) is restored even when the packages' cache misses, and
# made node_modules exist with nothing in it, so a bare -d skipped npm ci and
# the job failed on "openapi-typescript: not found" (#629, 2026-11-30).
[ -f $W/node_modules/.package-lock.json ] || run_in $W npm ci --no-audit --no-fund
if [ -n "${TESTS:-}" ]; then
  # shellcheck disable=SC2086  # the files are a word list
  run_in $W npx vitest run $TESTS
  exit 0
fi
run_in $W npm run -s types
run_in $W env WINGTIP_PRECOMPRESS=0 npx vite build --logLevel warn &
build=$!
run_in $W npx tsc --noEmit
run_in $W npx tsc --noEmit -p tsconfig.e2e.json
# Every spec on disk type-checked, not a few: an include that matched 2 of
# 197 passed this step green (docs/CI.md, "Tests ran").
if [ -z "${DRY_RUN:-}" ]; then
  typed=$(cd $W && npx tsc -p tsconfig.e2e.json --listFilesOnly | grep -c '/e2e/.*\.spec\.ts$' || true)
  specs=$(find $W/e2e -name '*.spec.ts' -not -path '*/node_modules/*' | wc -l | tr -d ' ')
  echo "web: tsc type-checks $typed of the $specs browser specs"
  [ "$typed" = "$specs" ] || { echo "::error title=Browser specs::tsconfig.e2e.json type-checks $typed of the $specs specs on disk" && exit 1; }
fi
run_in $W npx eslint . --max-warnings 0 --cache --cache-strategy content --cache-location node_modules/.cache/eslint/
run_in $W npm run -s format:check
run_in $W npx knip --no-progress
run_in $W npm run -s layers
run python3 scripts/build/web_rules.py --check
# Vitest's JUnit report counts what ran (tests_ran.py); none on a full run is red.
junit=${RUNNER_TEMP:-/tmp}/vitest-junit.xml
rm -f "$junit"
report=(--reporter=default --reporter=junit "--outputFile.junit=$junit")
[ -z "${GITHUB_ACTIONS:-}" ] || report+=(--reporter=github-actions)
if [ -n "$BASE" ]; then
  run_in $W npx vitest run --changed "$BASE" --passWithNoTests "${report[@]}"
  tests_ran junit "$junit"
else
  run_in $W npx vitest run "${report[@]}"
  tests_ran junit "$junit" --expect
fi
wait "$build"
run_in $W node scripts/first-load.mjs dist --budget 1100000
run scripts/ci/web_generated.sh "$BASE"
