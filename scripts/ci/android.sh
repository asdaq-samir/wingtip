#!/usr/bin/env bash
# The Android app's area (apps/android): the Kotlin's layout, detekt on what
# changed, the engine's libraries (kept by CI's cache), then Gradle with its
# build cache: unit tests and lint, and the debug build. On a pull request
# that changes only unit test files, those classes alone (--tests); else
# every unit test. The night adds the instrumented tests (ci.yml, on an
# emulator; scripts/ci/android_device_tests.sh).
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
run scripts/dev/format.sh --check kotlin
run scripts/ci/phone_lint.sh android ${BASE:+--base "$BASE"}
[ -d apps/android/app/engine ] || run engine/bindings/ffi/build-android.sh

narrow=()
if [ -n "$BASE" ]; then
  mine=$(changed | grep '^apps/android/' || true)
  tests=$(echo "$mine" | sed -nE 's#^apps/android/app/src/test/.*/([A-Za-z0-9]+Test)\.kt$#\1#p')
  if [ -n "$tests" ] && [ "$(echo "$tests" | wc -l)" = "$(echo "$mine" | wc -l)" ]; then
    for t in $tests; do narrow+=(--tests "*.$t"); done
  fi
fi
run_in apps/android ./gradlew --build-cache --stacktrace testDebugUnitTest ${narrow[@]+"${narrow[@]}"} lintDebug assembleDebug
