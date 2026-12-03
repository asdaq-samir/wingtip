#!/usr/bin/env bash
# The simulator each kind of iOS test runs on, by name (`name`), and its
# udid on the selected Xcode's iOS (`udid`, for mise's ios:test, which boots
# it and grants the app the position first, and the Mac's repro-ios.sh and
# simulators.sh). SIMULATOR names one outright (ios.yml's matrix).
set -euo pipefail
cd "$(dirname "$0")/../.."
DEVICE=${DEVICE:-iPhone}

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
name=${SIMULATOR:-$name}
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

DEVELOPER_DIR=${DEVELOPER_DIR:-$(scripts/ci/select-xcode.sh)} && export DEVELOPER_DIR
[ "${1:-}" = udid ] || { echo "usage: ios_boot.sh name|udid" >&2 && exit 64; }
udid
