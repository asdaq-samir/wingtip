#!/usr/bin/env bash
# A shard's simulator booted (ci.yml's ios-test) once the products are
# downloaded and untarred: booted beside them, it slowed them from 5 to 15 s
# to 2 to 6 minutes (run 46494668460). DEVICE's simulator (iPhone, iPad or
# iPhone Duo; `name` below) is named in $OUT/ios-sim for ios_test.sh, and the boot
# goes on in the background, its end noted in $OUT/ios-sim-booted with the
# seconds it took (ci.yml waits for it). On a runner, too, Apple's
# developer services are pointed nowhere: test-without-building waited
# about 3.3 minutes before it touched the simulator (CoreSimulator's log in
# run 46467894153's result bundle), and xcodebuild asking
# developerservices2.apple.com, which a simulator's tests never need, is a
# wait reported on CI elsewhere; with this and the early boot the setup
# was 11 s (run 46494668460), which ios_test.sh prints each run.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
DEVICE=${DEVICE:-iPhone}
OUT=${RUNNER_TEMP:-/tmp}

# The device each kind's tests run on, by name; xcodebuild gives it the
# newest iOS the selected Xcode has, its own SDK's. The iPad is the mini:
# XCTest's accessibility audit ran out of its time on CI's runner on the
# 13-inch, on 27.0 and on 27.2 (run 46684514796); on the mini it does not.
case $DEVICE in
  iPhone) name="iPhone 18 Pro" ;;
  iPad) name="iPad mini (A20 Pro)" ;;
  "iPhone Duo") name="iPhone Duo" ;;
  *) echo "ios_boot.sh: DEVICE is iPhone, iPad or iPhone Duo, not $DEVICE" >&2 && exit 64 ;;
esac
if [ "${1:-}" = name ]; then
  echo "$name"
  exit 0
fi
# Its udid, for a boot before xcodebuild starts: the device of that name on
# the runtime of the Xcode's own SDK (iOS-27-2, or iOS-27-2-iPhone19-4 for
# a device's own build), the one xcodebuild picks; made there when this
# Mac or runner has none, and no udid is an error, never an empty pick.
udid() {
  local runtime sim
  runtime=iOS-$(xcrun --sdk iphonesimulator --show-sdk-version | tr . -)
  sim=$(xcrun simctl list devices available -j | jq -r --arg name "$name" --arg rt "$runtime" \
    '[.devices | to_entries[] | select(.key | test("\\." + $rt + "(-|$)")) | .value[] | select(.name == $name) | .udid] | .[0] // empty')
  [ -n "$sim" ] || sim=$(xcrun simctl create "$name" "$name" "com.apple.CoreSimulator.SimRuntime.$runtime") ||
    { echo "ios_boot.sh: no $name simulator on $runtime, and none could be made" >&2 && return 1; }
  echo "$sim"
}

DEVELOPER_DIR=$(scripts/ci/select-xcode.sh) && export DEVELOPER_DIR
if [ "${1:-}" = udid ]; then
  udid
  exit
fi
if [ -n "${GITHUB_ACTIONS:-}" ]; then
  echo "127.0.0.1 developerservices2.apple.com" | sudo -n tee -a /etc/hosts > /dev/null || true
fi
start=$SECONDS
sim=$(udid)
echo "$sim" > "$OUT/ios-sim"
rm -f "$OUT/ios-sim-booted"
# The boot's end is noted in the background. No quieting of the
# simulator's services: measured on the runners (#653, runs 46786219560 to
# 46788114461) launchd restarts apsd and diagnosticd's load stays the same.
nohup bash -c 'xcrun simctl bootstatus "$1" -b > /dev/null 2>&1; rc=$?
  echo "$(($(date +%s) - $2)) s, exit $rc" > "$3"' \
  _ "$sim" "$(($(date +%s) - (SECONDS - start)))" "$OUT/ios-sim-booted" > /dev/null 2>&1 &
echo "ios_boot.sh: $name $sim booting, found in $((SECONDS - start)) s"
