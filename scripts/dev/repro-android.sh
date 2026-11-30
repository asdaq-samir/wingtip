#!/usr/bin/env bash
# One Android instrumented test that failed on CI, run again on the Mac in
# about a minute, without building: the run's android-apks artifact (the
# debug APK and its androidTest APK, built once for every emulator shard)
# and the red shards' android-reports-<shard> (the emulator's results and
# logcat) downloaded through ci-artifact.sh, both APKs installed on
# the local emulator, and the one test run with `adb shell am instrument -e
# class`, in a turn of one-at-a-time.sh. One emulator at most (CLAUDE.md):
# a running one is used; else the first AVD (AVD= to choose) is started
# without a window and shut down after. The SDK is ANDROID_HOME, or
# ~/Library/Android/sdk. CI's emulator is API 35 x86_64; the Mac's is
# arm64, which CI's APKs carry the engine for since ci.yml builds both.
#
#   scripts/dev/repro-android.sh <run-id> <Class#method | pkg.Class#method>
#   scripts/dev/repro-android.sh <run-id> --list      what failed, and what was kept
set -euo pipefail
cd "$(dirname "$0")/../.."
usage='usage: repro-android.sh <run-id> <Class#method|pkg.Class#method>|--list'
run=${1:?$usage}
which=${2:?$usage}
dir=$(scripts/dev/ci-artifact.sh "$run" android-apks)
app=$(find "$dir" -path '*debug/*.apk' ! -name '*androidTest*' | head -1)
tests=$(find "$dir" -name '*androidTest*.apk' | head -1)

if [ "$which" = --list ]; then
  for name in $(scripts/dev/ci-artifact.sh "$run" --names | awk '$1 ~ /^android-reports/ { print $1 }'); do
    ln -sfn "$(scripts/dev/ci-artifact.sh "$run" "$name")" "$dir/$name"
  done
  python3 - "$dir" << 'EOF'
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

found = 0
for path in sorted(p for d in [Path(sys.argv[1]), *Path(sys.argv[1]).glob("android-reports*")] for p in d.rglob("*.xml")):
    if "androidTest-results" not in str(path) and "test-results" not in str(path):
        continue
    for case in ET.parse(path).getroot().iter("testcase"):
        failed = case.find("failure")
        if failed is not None:
            found += 1
            print("  %s#%s: %s" % (case.get("classname"), case.get("name"), (failed.get("message") or "").splitlines()[0][:160] if failed.get("message") else ""))
print("%d failed (from the emulator's and the unit tests' XML; none kept before ci.yml uploaded them)" % found)
EOF
  for apk in "$app" "$tests"; do
    [ -z "$apk" ] || echo "kept: ${apk#"$dir"/}, $(du -h "$apk" | cut -f1), ABIs $(unzip -l "$apk" | grep -oE 'lib/[^/]+/' | sort -u | cut -d/ -f2 | xargs)"
  done
  [ -n "$app" ] || echo "kept: no APK (the unit tests or lint failed, or a run before ci.yml kept them)"
  exit 0
fi

[ -n "$app" ] && [ -n "$tests" ] || {
  echo "repro-android: run $run kept no APKs: it ran before ci.yml kept them" >&2
  exit 1
}
sdk=${ANDROID_HOME:-$HOME/Library/Android/sdk}
adb=$sdk/platform-tools/adb
[ -x "$adb" ] || { echo "repro-android: no Android SDK at $sdk (ANDROID_HOME)" >&2 && exit 1; }
abi=x86_64
[ "$(uname -m)" != arm64 ] || abi=arm64-v8a
unzip -l "$app" | grep -q "lib/$abi/" || {
  echo "repro-android: run $run's APK has no engine for this Mac's $abi emulator; it ran before ci.yml built arm64-v8a too" >&2
  exit 1
}

# pkg.Class#method, or Class#method found in this checkout's androidTest.
cls=$which
if [[ "${which%%#*}" != *.* ]]; then
  file=$(grep -rlE "class ${which%%#*}\b" apps/android/app/src/androidTest | head -1 || true)
  [ -n "$file" ] || { echo "repro-android: no androidTest class ${which%%#*}; name its package" >&2 && exit 1; }
  cls=$(sed -n 's/^package //p' "$file" | head -1).$which
fi

serial=$("$adb" devices | awk '$1 ~ /^emulator-/ && $2 == "device" { print $1; exit }')
if [ -z "$serial" ]; then
  avd=${AVD:-$("$sdk/emulator/emulator" -list-avds | head -1)}
  [ -n "$avd" ] || { echo "repro-android: no AVD; make one in Android Studio's Device Manager" >&2 && exit 1; }
  echo "repro-android: starting $avd"
  "$sdk/emulator/emulator" -avd "$avd" -no-window -no-audio -no-boot-anim -no-snapshot-save > /dev/null 2>&1 &
  started=$!
  trap '"$adb" -s "${serial:-emulator-5554}" emu kill > /dev/null 2>&1 || kill "$started" 2> /dev/null || true' EXIT
  for _ in $(seq 180); do
    serial=$("$adb" devices | awk '$1 ~ /^emulator-/ { print $1; exit }')
    [ -z "$serial" ] || [ "$("$adb" -s "$serial" shell getprop sys.boot_completed 2> /dev/null | tr -d '\r')" != 1 ] || break
    sleep 1
  done
  [ "$("$adb" -s "$serial" shell getprop sys.boot_completed 2> /dev/null | tr -d '\r')" = 1 ] || { echo "repro-android: $avd did not boot in 3 minutes" >&2 && exit 1; }
fi
aapt2=$(find "$sdk/build-tools" -name aapt2 | sort -V | tail -1)
target=$("$aapt2" dump packagename "$app")
"$adb" -s "$serial" install -r -t "$app" > /dev/null
"$adb" -s "$serial" install -r -t "$tests" > /dev/null
runner=$("$adb" -s "$serial" shell pm list instrumentation | tr -d '\r' | sed -n "s/^instrumentation:\([^ ]*\) (target=$target)$/\1/p" | head -1)
echo "repro-android: $cls on $serial ($("$adb" -s "$serial" shell getprop ro.build.version.release | tr -d '\r'), $runner"
log=$dir/repro-$(date +%H%M%S).txt
scripts/dev/one-at-a-time.sh "repro-android $run" "$adb" -s "$serial" shell am instrument -w -r -e class "$cls" "$runner" | tee "$log"
# am instrument exits 0 whatever the tests did.
! grep -qE '^INSTRUMENTATION_(STATUS_CODE: -2|FAILED)|FAILURES!!!' "$log"
