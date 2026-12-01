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
#
# The night splits it over four runners (ci.yml, docs/CI.md "Android"),
# PART saying which: `checks` (the layout and the unit tests, no APK),
# `lint` (Android lint alone, parallel to the checks, so the longer of the
# two is the critical path, not their sum: 6 min 23 s of lint against 3 min
# 27 s of checks on run 46496730944, detekt, 45 s, stays with the checks), `apks` (the debug and androidTest APKs, built once and
# kept as android-apks for the emulator shards), `release` (R8's
# benchmarkRelease APKs that ReleaseEngineTest installs). Empty, all of
# the first, as the Mac and a pull request run it. TESTS (a dispatch's
# `tests`, android: unit classes as Gradle filters, "*.FooTest[.method]",
# from rerun.py): those unit tests alone, no lint.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
build='^apps/android/([^/]+\.(kts|properties|toml)|gradle/|app/[^/]+\.(kts|pro)$|app/src/[^/]+/AndroidManifest\.xml$)'
PART=${PART:-}
[ -d apps/android/app/engine ] || run engine/bindings/ffi/build-android.sh
# Gradle silent ten minutes is hung (lib.sh's watched): the whole of
# android-release, R8 and all, took 612 s on run 46529069235.
gradle() { # TASK...
  STALL_MINUTES=${STALL_MINUTES:-10} run_in apps/android ./gradlew --build-cache --configuration-cache --stacktrace "$@" || {
    python3 scripts/ci/android_failures.py apps/android
    exit 1
  }
}
case $PART in
  apks)
    gradle assembleDebug assembleDebugAndroidTest
    exit 0
    ;;
  release)
    gradle :app:assembleBenchmarkRelease :baselineprofile:assembleBenchmarkRelease
    exit 0
    ;;
esac
if [ "$PART" = lint ]; then
  # As a pull request reaches it: lint only for a resource, a manifest or the build.
  if [ -n "$BASE" ] && ! changed | grep '^apps/android/' | grep -E "$build|^apps/android/app/src/[^/]+/res/|lint" > /dev/null; then
    echo "android.sh: no resource, manifest or build changed; lint skipped"
    exit 0
  fi
  gradle lintDebug
  exit 0
fi
if [ -n "${TESTS:-}" ]; then
  tasks=(testDebugUnitTest)
  for t in $TESTS; do tasks+=(--tests "$t"); done
  gradle "${tasks[@]}"
  exit 0
fi
{ [ -n "$BASE" ] && ! touches '\.kts?$'; } || run scripts/dev/format.sh --check kotlin
run scripts/ci/phone_lint.sh android ${BASE:+--base "$BASE"}

tasks=(testDebugUnitTest)
if [ -n "$BASE" ]; then
  mine=$(changed | grep '^apps/android/' || true)
  reach=$(changed | python3 scripts/ci/test_reach.py android)
  if [ -z "$reach" ]; then
    tasks=(compileDebugUnitTestKotlin)
  elif [ "$reach" != ALL ]; then
    for t in $reach; do tasks+=(--tests "*.$t"); done
  fi
  [ "$PART" = checks ] || ! grep -E "$build|^apps/android/app/src/[^/]+/res/|lint" <<< "$mine" > /dev/null || tasks+=(lintDebug)
  ! grep -E "$build" <<< "$mine" > /dev/null || tasks+=(assembleDebug)
elif [ "$PART" = checks ]; then
  : # The APKs are the apks runner's, built once; detekt and lint the lint runner's.
else
  tasks+=(lintDebug assembleDebug)
fi
# A red build names each failed test and lint error (android_failures.py),
# as android_build.sh's does: CI runs this one, which never did (proved on
# claude/canary, 2026-11-30: "canaryAndroid FAILED" in the log, no annotation).
gradle "${tasks[@]}"
# Gradle's JUnit reports count the unit tests that ran (tests_ran.py).
[ "${tasks[0]}" != testDebugUnitTest ] || tests_ran junit apps/android/app/build/test-results/testDebugUnitTest --expect
