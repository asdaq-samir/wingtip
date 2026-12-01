#!/usr/bin/env bash
# The gateway's area (services/gateway, one Maven module): Spotless's layout
# and the JUnit suite, failing fast, its Testcontainers classes on one shared
# Postgres a JVM (SharedPostgres). TESTS narrows it (-Dtest's list), as the
# Mac's pre-push does for the classes a change touched, and a dispatch's
# `tests` (java:, space-separated, made a comma list here); on a pull request
# with no TESTS, the classes the change reaches (test_reach.py; none, the
# tests only compiled). BASE empty: every test.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
mvn=./mvnw
command -v mvn > /dev/null && [ ! -x services/gateway/mvnw ] && mvn=mvn
goal="test"
if [ -z "${TESTS:-}" ] && [ -n "$BASE" ]; then
  TESTS=$(changed | python3 scripts/ci/test_reach.py gateway | paste -sd, -)
  [ -n "$TESTS" ] || goal=test-compile
  [ "$TESTS" != ALL ] || TESTS=
fi
TESTS=${TESTS:+${TESTS// /,}}
narrow=()
[ -z "${TESTS:-}" ] || narrow=("-Dtest=$TESTS" -Dsurefire.failIfNoSpecifiedTests=false)
# A red run names each failed test (junit_annotations.py), which 657038bb8
# deleted with android_failures.py still importing it (found 2026-11-30 on
# claude/canary: the planted CanaryTest had no annotation).
rm -rf services/gateway/target/surefire-reports
run_in services/gateway "$mvn" -B -ff spotless:check "$goal" ${narrow[@]+"${narrow[@]}"} || {
  ! command -v python3 > /dev/null || (cd services/gateway && python3 ../../scripts/ci/junit_annotations.py)
  exit 1
}
# Surefire's reports count what ran (tests_ran.py): none is red when tests were asked for.
[ "$goal" != test ] || tests_ran junit services/gateway/target/surefire-reports --expect
