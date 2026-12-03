#!/usr/bin/env bash
# The simulator each kind of iOS test runs on, by name (`name`), and its
# udid on the selected Xcode's iOS (`udid`, for the Mac's repro-ios.sh and
# simulators.sh), and on CI its first boot kept (`settle`), its boot begun
# (`boot`), and its boot's end and the app's install with the use of the
# position granted (`warm <Wingtip.app>`), before xcodebuild starts.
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
# Each command's time in the log, so a slow warm says which step it was.
t() {
  local s
  s=$(date +%s)
  "$@"
  echo "ios_boot.sh: $(($(date +%s) - s)) s: $*" >&2
}
case ${1:-} in
  udid) udid ;;
  # The simulator's first boot done once and kept (ios.yml's simulator job
  # saves its data in GitHub's cache, each test job restores it before its
  # boot). A first boot on CI's 3-core runner starts a few hundred daemons,
  # widget and poster extensions and first-run migrations, which held the
  # runner at a load of 500 for minutes after bootstatus returned: the
  # install took 135 to 156 s, the location grant 47 to 59 s and spawning
  # defaults 21 s (runs 47114499564 iPhone and 47120022852 iPad), and the
  # tests after them ran slow under it. Not the runtime's dyld cache: the
  # image builds it (runner-images #13149), and the runtimes ship it.
  # Here the device is booted, left until the runner's load falls under
  # twice its cores (or 15 minutes), and shut down clean.
  settle)
    sim=$(udid)
    t xcrun simctl bootstatus "$sim" -b
    cores=$(sysctl -n hw.ncpu)
    end=$((SECONDS + 900))
    until [ "$(sysctl -n vm.loadavg | awk '{print int($2)}')" -lt $((2 * cores)) ] || [ $SECONDS -ge $end ]; do
      echo "ios_boot.sh: load $(sysctl -n vm.loadavg) at $SECONDS s" >&2
      sleep 30
    done
    echo "ios_boot.sh: settled at $SECONDS s, load $(sysctl -n vm.loadavg)" >&2
    t xcrun simctl shutdown "$sim"
    ;;
  # The boot begun, not waited for, while the job fetches the app; warm
  # waits for its end.
  boot) t xcrun simctl boot "$(udid)" ;;
  # The simulator booted to the end and the app installed before
  # xcodebuild, with its use of the position granted: on a fresh simulator
  # the system's question otherwise stood over the app, out of its
  # accessibility tree, once a screen asked (OwnShip), and an audit could
  # not read the app under it ("Invalid target app", code -902, runs
  # 42867578624 and 47000816480). Granted after the install: simctl privacy
  # accepts a grant for an app not yet there but keeps none, while one made
  # here outlives xcodebuild's install over it.
  warm)
    app=${2:?usage: ios_boot.sh warm <Wingtip.app>}
    t0=$(date +%s)
    sim=$(udid)
    t xcrun simctl bootstatus "$sim" -b
    t xcrun simctl install "$sim" "$app"
    t xcrun simctl privacy "$sim" grant location "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")"
    echo "ios_boot.sh: $name ($sim) warm in $(($(date +%s) - t0)) s" >&2
    ;;
  *) echo "usage: ios_boot.sh name|udid|settle|boot|warm <Wingtip.app>" >&2 && exit 64 ;;
esac
