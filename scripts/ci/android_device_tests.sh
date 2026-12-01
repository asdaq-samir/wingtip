#!/usr/bin/env bash
# The emulator's instrumented tests (ci.yml's android-device and
# android-release jobs), on the device DEVICE names:
#
# - phone (the default): the classes of SHARD (i/n; android_shards.py
#   deals them by measured time), from the debug and androidTest APKs the
#   apks runner built once (android-apks, unpacked into APKS), installed
#   with adb and run with `am instrument` (android_instrument.py): no
#   Gradle, no build, no lint here.
# - tablet (a Pixel Tablet, 1280 x 800 dp on its side, Android's 10.5-inch
#   test size): the wide layouts' tests alone (@LargeScreen: WidePanesTest,
#   TabletLayoutTest), as the phone's sheet tests ask for a sheet a tablet
#   does not have; the same APKs.
# - release: the release build, R8's, started and its engine called
#   (ReleaseEngineTest, :baselineprofile's benchmarkRelease build, built
#   before the emulator by android.sh PART=release, so Gradle only
#   installs and runs it here).
#
# TESTS (a dispatch's `tests`, android: instrumented classes, from
# rerun.py: "pkg.FooTest,pkg.BarTest#method") runs those alone on DEVICE.
#
# The emulator's timings are no device's, so the startup benchmark and the
# profile's generator are left out (docs/NATIVE-ANDROID.md).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
cd "$here/../../apps/android"
# A red run names each failed test and its message (android_failures.py):
# the night's said only "There were failing tests" (2026-11-29).
report() { python3 "$here/android_failures.py" .; exit 1; }
device=${DEVICE:-phone}
# adb from the SDK the emulator runs on, whatever the PATH has.
[ -z "${ANDROID_HOME:-}" ] || PATH=$ANDROID_HOME/platform-tools:$PATH
if [[ "$device" == release ]]; then
  ./gradlew --stacktrace --build-cache --configuration-cache :baselineprofile:connectedBenchmarkReleaseAndroidTest \
    -Pandroid.testInstrumentationRunnerArguments.class=app.wingtipmaps.android.baselineprofile.ReleaseEngineTest || report
  exit 0
fi

# What the tests run on, held to ci.yml's ANDROID_API: the emulator's
# Android, said, and another fails the job, as the iOS shards' are held to
# .tool-versions (2026-12-01).
api=$(adb shell getprop ro.build.version.sdk | tr -d '\r')
echo "android_device_tests: on $(adb shell getprop ro.product.model | tr -d '\r'), API $api (pinned: API ${ANDROID_API:-?})"
[[ -z "${ANDROID_API:-}" || "$api" == "$ANDROID_API" ]] || {
  echo "::error title=Emulator::the tests run on API $api, not the pinned API $ANDROID_API"
  exit 1
}

# Newer than the pin (Renovate has no source for Google's emulator or its
# images): a warning, which the night's issue lists, never a change.
sdk=$(ls -d "${ANDROID_HOME:-/nonexistent}"/cmdline-tools/*/bin 2> /dev/null | sort -V | tail -n 1 || true)
if [[ -n "$sdk" ]]; then
  list=$("$sdk/sdkmanager" --list 2> /dev/null || true)
  newest_api=$(sed -n 's/^ *system-images;android-\([0-9]*\);default;x86_64 .*/\1/p' <<< "$list" | sort -n | tail -n 1)
  [[ -z "$newest_api" || "$newest_api" -le "${ANDROID_API:-0}" ]] ||
    echo "::warning title=Newer than the pin::Android API $newest_api's emulator image is out, ci.yml pins API $ANDROID_API"
  newest_emulator=$(sed -n 's/^ *emulator *| *\([0-9.]*\) .*/\1/p' <<< "$list" | sort -V | tail -n 1)
  have_emulator=$("${ANDROID_HOME}/emulator/emulator" -version 2> /dev/null | sed -n 's/.*emulator version \([0-9.]*\).*/\1/p' | head -n 1 || true)
  [[ -z "$newest_emulator" || -z "$have_emulator" || "$(printf '%s\n%s\n' "$have_emulator" "$newest_emulator" | sort -V | tail -n 1)" == "$have_emulator" ]] ||
    echo "::warning title=Newer than the pin::Android emulator $newest_emulator is out, ci.yml pins $have_emulator (ANDROID_EMULATOR_BUILD ${ANDROID_EMULATOR_BUILD:-?})"
fi

apks=${APKS:-app/build/outputs/apk}
app=$(find "$apks" -path '*debug/*.apk' ! -name '*androidTest*' | sed -n 1p)
tests=$(find "$apks" -name '*androidTest*.apk' | sed -n 1p)
[[ -n "$app" && -n "$tests" ]] || { echo "android_device_tests: no debug or androidTest APK under $apks" >&2; exit 1; }
adb install -r -t "$app" > /dev/null
adb install -r -t "$tests" > /dev/null
runner=$(adb shell pm list instrumentation | tr -d '\r' | sed -n 's/^instrumentation:\([^ ]*wingtipmaps[^ ]*\) .*/\1/p' | sed -n 1p)
[[ -n "$runner" ]] || { echo "android_device_tests: the androidTest APK installed no instrumentation" >&2; exit 1; }

if [[ -n "${TESTS:-}" ]]; then
  args=(-e class "$TESTS")
  name=$device-rerun
elif [[ "$device" == tablet ]]; then
  args=(-e annotation app.wingtipmaps.android.LargeScreen)
  name=tablet
else
  shard=${SHARD:-1/1}
  args=(-e class "$(python3 "$here/android_shards.py" "$shard")")
  name=phone-${shard%/*}
fi
results=app/build/outputs/androidTest-results/connected/TEST-$name.xml
python3 "$here/android_instrument.py" "$results" "$runner" "${args[@]}" || {
  adb logcat -d > "app/build/outputs/androidTest-results/connected/logcat-$name.txt" 2> /dev/null || true
  report
}
# The shard's JUnit counts what ran (tests_ran.py): a planned shard that ran none is red.
python3 "$here/tests_ran.py" report junit "$results" --expect
