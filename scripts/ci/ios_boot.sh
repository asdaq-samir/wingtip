#!/usr/bin/env bash
# The simulator each kind of iOS test runs on, by name (`name`), and its
# udid on the selected Xcode's iOS (`udid`, for the Mac's repro-ios.sh and
# simulators.sh), and on CI (`warm <Wingtip.app>`) its boot, the app's
# install with the use of the position granted, and its first launch, done
# before xcodebuild starts.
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
  # tests after them ran slow under it. Not the runtime's dyld cache: it
  # ships prebuilt (simctl runtime dyld_shared_cache update: "obsolete").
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
  # The runtime's dyld shared cache asked for first (simctl's own update,
  # at once where one is built; the runtimes now ship theirs prebuilt).
  boot)
    sim=$(udid)
    rt=$(xcrun simctl list devices -j | jq -r --arg u "$sim" '.devices | to_entries[] | select(any(.value[]; .udid == $u)) | .key')
    t xcrun simctl runtime dyld_shared_cache update "$rt"
    t xcrun simctl boot "$sim"
    ;;
  # The simulator booted to the end and the app launched once and put away,
  # before xcodebuild, so no test's launch is the simulator's first. Left to
  # xcodebuild, the job's first test launched the app on a simulator booted
  # minutes before on a runner booted minutes before: xcodebuild took 46 s
  # (iPhone) and 103 s (iPad) to answer the first launch request, then
  # installed and launched the app, and XCTest's own 60 s for a launch ran
  # out before the app had started (runs 46987551529 iPhone-1 and
  # 46965137204 iPad-2, their session logs: every later launch was answered
  # in 0.1 s). The same timeout came back once this was taken out on
  # 2026-12-01 (26f33b042; run 46542019024's iPad shard before it).
  warm)
    app=${2:?usage: ios_boot.sh warm <Wingtip.app>}
    t0=$(date +%s)
    sim=$(udid)
    t xcrun simctl bootstatus "$sim" -b
    bundle=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")
    start=$SECONDS
    # The accessibility default (below) written while the app installs.
    t xcrun simctl spawn "$sim" defaults write com.apple.Accessibility ApplicationAccessibilityEnabled -bool true &
    a11y=$!
    t xcrun simctl install "$sim" "$app"
    # The app's use of the position granted before any test launches it: on
    # a fresh simulator the system's question otherwise stood over the app,
    # out of its accessibility tree, once a screen asked (OwnShip), and an
    # audit could not read the app under it ("Invalid target app", code
    # -902, runs 42867578624 and 47000816480). Granted after the install:
    # simctl privacy accepts a grant for an app not yet there but keeps
    # none, while one made here outlives xcodebuild's install over it.
    t xcrun simctl privacy "$sim" grant location "$bundle"
    # Accessibility on for every app before any starts, so the app's warm
    # launch here and the test runner's own launch each load UIKit's
    # accessibility bundles as they start. Left off, XCTest turned it on
    # inside its own 70 s "loading Accessibility" wait, before any test,
    # and the runner's main thread, loading UIKit's accessibility bundle
    # behind the runtime's lock on a simulator still busy with its first
    # boot, outlasted it: XCTest aborted the runner at
    # -[XCTWaiter(StallHandling) handleStalledWait:] (run 47024045721
    # iPad-1, its crash log and session log in the result bundle).
    wait "$a11y"
    t xcrun simctl launch "$sim" "$bundle" -uitest-no-motion > /dev/null
    t xcrun simctl terminate "$sim" "$bundle"
    echo "ios_boot.sh: $name ($sim) booted; $bundle installed, granted the position and launched once in $((SECONDS - start)) s"
    echo "ios_boot.sh: warm in $(($(date +%s) - t0)) s" >&2
    ;;
  *) echo "usage: ios_boot.sh name|udid|settle|boot|warm <Wingtip.app>" >&2 && exit 64 ;;
esac
