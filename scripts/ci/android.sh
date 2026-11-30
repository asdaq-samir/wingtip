#!/usr/bin/env bash
# The Android app's area (apps/android): the Kotlin's layout, detekt on what
# changed, the engine's libraries (kept by CI's cache), then Gradle with its
# build and configuration caches. On a pull request, what the change
# reaches: ktlint when Kotlin changed; the unit test classes the change
# reaches (test_reach.py; none, the tests only compiled); Android lint when a resource,
# a manifest or the build changed (detekt has the Kotlin); the debug build
# when the build's own configuration changed (the unit tests compile the
# code either way). BASE empty: all of it, and the night adds the
# instrumented tests (ci.yml, on an emulator; android_device_tests.sh).
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
build='^apps/android/([^/]+\.(kts|properties|toml)|gradle/|app/[^/]+\.(kts|pro)$|app/src/[^/]+/AndroidManifest\.xml$)'
{ [ -n "$BASE" ] && ! touches '\.kts?$'; } || run scripts/dev/format.sh --check kotlin
run scripts/ci/phone_lint.sh android ${BASE:+--base "$BASE"}
[ -d apps/android/app/engine ] || run engine/bindings/ffi/build-android.sh

tasks=(testDebugUnitTest)
if [ -n "$BASE" ]; then
  mine=$(changed | grep '^apps/android/' || true)
  reach=$(changed | python3 scripts/ci/test_reach.py android)
  if [ -z "$reach" ]; then
    tasks=(compileDebugUnitTestKotlin)
  elif [ "$reach" != ALL ]; then
    for t in $reach; do tasks+=(--tests "*.$t"); done
  fi
  ! echo "$mine" | grep -qE "$build|^apps/android/app/src/[^/]+/res/|lint" || tasks+=(lintDebug)
  ! echo "$mine" | grep -qE "$build" || tasks+=(assembleDebug)
else
  tasks+=(lintDebug assembleDebug)
fi
# A red build names each failed test and lint error (android_failures.py),
# as android_build.sh's does: CI runs this one, which never did (proved on
# claude/canary, 2026-11-30: "canaryAndroid FAILED" in the log, no annotation).
run_in apps/android ./gradlew --build-cache --configuration-cache --stacktrace "${tasks[@]}" || {
  python3 scripts/ci/android_failures.py apps/android
  exit 1
}
