#!/usr/bin/env bash
# The gateway's area (services/gateway, one Maven module): Spotless's layout
# and the JUnit suite, failing fast, its Testcontainers classes on one shared
# Postgres a JVM (SharedPostgres). TESTS narrows it (-Dtest's list), as the
# Mac's pre-push does for the classes a change touched.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
mvn=./mvnw
command -v mvn > /dev/null && [ ! -x services/gateway/mvnw ] && mvn=mvn
narrow=()
[ -z "${TESTS:-}" ] || narrow=("-Dtest=$TESTS" -Dsurefire.failIfNoSpecifiedTests=false)
run_in services/gateway "$mvn" -B -ff spotless:check test ${narrow[@]+"${narrow[@]}"}
