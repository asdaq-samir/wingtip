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
# The job reads Surefire's reports (ci.yml's action-junit-report).
rm -rf services/gateway/target/surefire-reports
run_in services/gateway "$mvn" -B -ff spotless:check "$goal" ${narrow[@]+"${narrow[@]}"}
