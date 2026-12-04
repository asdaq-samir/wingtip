#!/usr/bin/env bash
# The simulator each kind of iOS test runs on, by name (`name`), and its
# udid on the selected Xcode's iOS (`udid`, for the Mac's repro-ios.sh and
# simulators.sh), and on CI (`warm <Wingtip.app>`) its boot, the app's
# install with the use of the position granted, and its first launch, done
# before xcodebuild starts.
#
# Why no stock tool replaces the rest (looked at 2026-12-04): xcodebuild's
# -destination by name finds and boots the device but only once the first
# test asks, which is the stall `warm` exists to move out of XCTest's 60 s
# launch limit; futureware-tech/simulator-action finds, makes and boots by
# model and an os_version range, not by the Xcode's own SDK runtime, and
# the tests once ran on another runtime than the Xcode's (d8bd06e88), so
# `udid` keeps that pick, which the Mac's repro-ios.sh and simulators.sh
# also need. What `warm` keeps is what no stock tool does: the app's warm
# launch, the accessibility default, PosterBoard's KEYNOTE_MODE and
# `simctl privacy grant`, each with its reason below.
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
case ${1:-} in
  udid) udid ;;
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
    sim=$(udid)
    xcrun simctl bootstatus "$sim" -b
    bundle=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")
    start=$SECONDS
    xcrun simctl install "$sim" "$app"
    # The app's use of the position granted before any test launches it: on
    # a fresh simulator the system's question otherwise stood over the app,
    # out of its accessibility tree, once a screen asked (OwnShip), and an
    # audit could not read the app under it ("Invalid target app", code
    # -902, runs 42867578624 and 47000816480). Granted after the install:
    # simctl privacy accepts a grant for an app not yet there but keeps
    # none, while one made here outlives xcodebuild's install over it.
    xcrun simctl privacy "$sim" grant location "$bundle"
    # Accessibility on for every app before any starts, so the app's warm
    # launch here and the test runner's own launch each load UIKit's
    # accessibility bundles as they start. Left off, XCTest turned it on
    # inside its own 70 s "loading Accessibility" wait, before any test,
    # and the runner's main thread, loading UIKit's accessibility bundle
    # behind the runtime's lock on a simulator still busy with its first
    # boot, outlasted it: XCTest aborted the runner at
    # -[XCTWaiter(StallHandling) handleStalledWait:] (run 47024045721
    # iPad-1, its crash log and session log in the result bundle).
    xcrun simctl spawn "$sim" defaults write com.apple.Accessibility ApplicationAccessibilityEnabled -bool true
    xcrun simctl launch "$sim" "$bundle" -uitest-no-motion > /dev/null
    xcrun simctl terminate "$sim" "$bundle"
    # PosterBoard's own Keynote mode on, so the wallpaper prewarm SpringBoard
    # hands dasd after a first boot (posterboardupdate.prewarm, CPU, memory,
    # disk and GPU intensive) returns at once instead of snapshotting every
    # poster. On CI's runner it was handed over 11 to 16 minutes after the
    # boot, mid-tests, and ran 2.5 to 9 minutes, while xcodebuild answered
    # nothing: "Failed to terminate" (run 47087146493 iPad-1), "the last
    # test's app did not end itself" (run 47180544264 iPhone-1, 19:48 inside
    # 19:41 to 19:50). PosterBoard reads the key at each update
    # (PBFPosterExtensionDataStore executeUpdate) and clears it only in its
    # first boot's data store migration, so it is written once the boot and
    # the app's launch are done: on run 47191563158 the key held on all five
    # shards, and iPhone-3's prewarm, handed over mid-tests, took 0.01 s.
    xcrun simctl spawn "$sim" defaults write com.apple.PosterBoard.unprotectedUserDefaults KEYNOTE_MODE -bool true
    echo "ios_boot.sh: $name ($sim) booted; $bundle installed, granted the position and launched once in $((SECONDS - start)) s"
    ;;
  *) echo "usage: ios_boot.sh name|udid|warm <Wingtip.app>" >&2 && exit 64 ;;
esac
