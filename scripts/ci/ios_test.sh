#!/usr/bin/env bash
# One shard of the iOS tests (docs/CI.md, "iOS"): shard SHARD of DEVICE's
# (iPhone or iPad) plan, ios-shards.json, run from the tests as ios.sh built
# them (PRODUCTS: the .xctestrun and the simulator's products) with
# test-without-building on the newest simulator of DEVICE, booted from the
# job's start by ios_boot.sh (here, where it did not run: the Mac's
# repro-ios.sh). The boot's seconds and xcodebuild's own setup's before
# its tests are printed. Its result bundle is $OUT/Wingtip.xcresult; a red
# shard names each failed test and why. Each test's seconds are written to
# $OUT/ios-timings.json, for ios-timings.json's next refresh.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
DEVICE=${DEVICE:-iPhone}
SHARD=${SHARD:?which shard}
OUT=${RUNNER_TEMP:-/tmp}
PRODUCTS=${PRODUCTS:-$OUT/products}
if [ -z "${DRY_RUN:-}" ]; then
  DEVELOPER_DIR=$(scripts/ci/select-xcode.sh) && export DEVELOPER_DIR
fi
# The simulator ios_boot.sh named and is booting; xcodebuild is started
# without waiting for it, as it touched the simulator only after its own
# setup of about 3.3 minutes (run 46467894153's CoreSimulator log), by
# which time the boot (70 to 110 s) is done.
boot=""
if [ -s "$OUT/ios-sim" ]; then
  sim=$(cat "$OUT/ios-sim")
else
  sim=$(xcrun simctl list devices available -j 2> /dev/null | python3 scripts/dev/newest_simulator.py "$DEVICE" || true)
  [ -n "$sim" ] || [ -n "${DRY_RUN:-}" ] || { echo "ios_test.sh: no $DEVICE simulator" >&2 && exit 1; }
  [ -n "${DRY_RUN:-}" ] || xcrun simctl bootstatus "$sim" -b > /dev/null 2>&1 &
  boot=$!
fi

# The run's own plan (ci.yml's ios-plan, or ios.sh on the Mac) before the
# one in the products, which may be another run's when they are reused.
plan=$OUT/ios-shards.json
[ -f "$plan" ] || plan=$PRODUCTS/ios-shards.json
only=()
while read -r target; do only+=("-only-testing:$target"); done < <(
  python3 -c 'import json, sys
shards = json.load(open(sys.argv[1]))[sys.argv[2]]
n = int(sys.argv[3])
print("\n".join(shards[n - 1] if n <= len(shards) else []))' "$plan" "$DEVICE" "$SHARD")
[ -z "$boot" ] || wait "$boot" || true
[ ${#only[@]} -gt 0 ] || { echo "ios_test.sh: $DEVICE shard $SHARD has no tests" && exit 0; }
echo "ios_test.sh: $DEVICE shard $SHARD: ${only[*]}"

xctestrun=$(find "$PRODUCTS" -maxdepth 1 -name '*.xctestrun' | sed -n 1p)
[ -n "$xctestrun" ] || [ -n "${DRY_RUN:-}" ] || { echo "ios_test.sh: no .xctestrun in $PRODUCTS" >&2 && exit 1; }
rm -rf "$OUT/Wingtip.xcresult"
# The app launched once before the tests and put away, so the first test's
# launch is a warm one: on a freshly booted simulator the first launch took
# 40 s and the first accessibility audit ran out of XCTest's own time 25 s
# in, where the same audit later in the shard passed (run 46542019024's
# iPad shard 1). A screenshot waits for its first frame; its seconds are
# printed.
app=$PRODUCTS/Debug-iphonesimulator/Wingtip.app
if [ -z "${DRY_RUN:-}" ] && [ -d "$app" ]; then
  warm=$SECONDS
  bundle=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")
  { xcrun simctl install "$sim" "$app" && xcrun simctl launch "$sim" "$bundle" -uitest -uitest-recorded -uitest-no-motion > /dev/null &&
    xcrun simctl io "$sim" screenshot "$OUT/ios-warm.png" > /dev/null 2>&1 && xcrun simctl terminate "$sim" "$bundle"; } ||
    echo "ios_test.sh: the warm-up launch failed; the tests launch cold"
  echo "ios_test.sh: warm-up launch $((SECONDS - warm)) s"
fi
status=0
start=$SECONDS
began=$(date +%s)
run xcodebuild -quiet test-without-building -xctestrun "$xctestrun" -destination "platform=iOS Simulator,id=$sim" \
  -resultBundlePath "$OUT/Wingtip.xcresult" "${only[@]}" || status=$?
# A shard that ran no test is red, named (tests_ran.py): a stale catalog
# once hid 900 of them while the run stayed green.
[ "$status" != 0 ] || [ ! -d "$OUT/Wingtip.xcresult" ] || tests_ran xcresult "$OUT/Wingtip.xcresult" --expect || status=1
echo "ios_test.sh: tests $((SECONDS - start)) s"
[ ! -s "$OUT/ios-sim-booted" ] || echo "ios_test.sh: the simulator booted in $(cat "$OUT/ios-sim-booted")"
# Where the runner's CPU went: the simulator's busiest processes over the
# run, to see whether the services ios_boot.sh quieted came back.
[ -n "${DRY_RUN:-}" ] || [ ! -s "$OUT/ios-sim-quiet.log" ] || {
  echo "ios_test.sh: the simulator's busiest processes over the tests (CPU seconds):"
  scripts/ci/ios_boot.sh busiest total || true
}
[ -n "${DRY_RUN:-}" ] || [ ! -d "$OUT/Wingtip.xcresult" ] ||
  xcrun xcresulttool get log --path "$OUT/Wingtip.xcresult" --type action --compact 2> /dev/null |
  python3 scripts/ci/ios_shards.py setup "$began" || true
[ -n "${DRY_RUN:-}" ] || [ ! -d "$OUT/Wingtip.xcresult" ] ||
  python3 scripts/ci/ios_shards.py timings "$OUT/Wingtip.xcresult" "$OUT/ios-timings.json" || true
# What the runner is, beside how long the tests took: its CPU, cores and
# GPU, and its load as the tests end (a runner with no GPU and 3 cores was
# the iPad audit's cause, inferred for hours, 2026-12-01).
[ -n "${DRY_RUN:-}" ] || echo "ios_test.sh: runner $(sysctl -n machdep.cpu.brand_string 2> /dev/null), $(sysctl -n hw.ncpu) cores, GPU: $(system_profiler SPDisplaysDataType 2> /dev/null | sed -n 's/^ *Chipset Model: //p' | paste -sd, - | sed 's/^$/none/'), load $(sysctl -n vm.loadavg | tr -d '{}')"
# Newer than the pin on this runner (Renovate has no source for Xcode or
# its simulators): a warning, which the night's issue lists, never a change.
if [ -z "${DRY_RUN:-}" ]; then
  pinned_xcode=$(scripts/build/toolchain.sh get xcode) pinned_ios=$(scripts/build/toolchain.sh get ios-simulator)
  newest_xcode=$(for app in /Applications/Xcode*.app; do /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist" 2> /dev/null; done | sort -V | tail -n 1)
  newest_ios=$(xcrun simctl list runtimes available -j 2> /dev/null | python3 -c 'import json, sys
print(max((r["version"] for r in json.load(sys.stdin)["runtimes"] if r.get("platform") == "iOS"), key=lambda v: [int(x) for x in v.split(".")], default=""))')
  for pair in "Xcode $pinned_xcode $newest_xcode" "iOS-simulator $pinned_ios $newest_ios"; do
    read -r what pin have <<< "$pair"
    [ -z "$have" ] || [ "$(printf '%s\n%s\n' "$pin" "$have" | sort -V | tail -n 1)" = "$pin" ] ||
      echo "::warning title=Newer than the pin::$what $have on the runner, .tool-versions pins $pin"
  done
fi
# Read from the bundle onto the run's page (ios_report.py): each audit
# call's seconds, tests far slower than their kept time, and each failed
# test's screen, its files in ios-failures for the artifact.
if [ -z "${DRY_RUN:-}" ] && [ -d "$OUT/Wingtip.xcresult" ]; then
  python3 scripts/ci/ios_report.py audit "$OUT/Wingtip.xcresult" || true
  [ ! -s "$OUT/ios-timings.json" ] || python3 scripts/ci/ios_report.py slower "$OUT/ios-timings.json" "$DEVICE" || true
  [ "$status" = 0 ] || python3 scripts/ci/ios_report.py failures "$OUT/Wingtip.xcresult" "$OUT/ios-failures" || true
fi
# What the tests ran on, from the result bundle itself, held to the one
# device and iOS of newest_simulator.py and .tool-versions' ios-simulator:
# a pick by "newest" ran every iPad shard on iOS 27.0 beside Xcode 27.2,
# unseen for weeks (2026-12-01). Any other fails the shard.
if [ -z "${DRY_RUN:-}" ] && [ -d "$OUT/Wingtip.xcresult" ]; then
  want="$(python3 -c 'import sys; sys.path.insert(0, "scripts/dev"); import newest_simulator as n; print(n.DEVICES[sys.argv[1]])' "$DEVICE"), iOS $(scripts/build/toolchain.sh get ios-simulator)"
  ran=$(xcrun xcresulttool get test-results summary --path "$OUT/Wingtip.xcresult" --format json |
    python3 -c 'import json, sys
d = json.load(sys.stdin)["devicesAndConfigurations"][0]["device"]
print("%s, iOS %s" % (d["deviceName"], d["osVersion"]))')
  echo "ios_test.sh: ran on $ran (pinned: $want)"
  [ "$ran" = "$want" ] || {
    echo "::error title=Simulator::the tests ran on $ran, not the pinned $want"
    status=1
  }
fi
if [ "$status" != 0 ]; then
  # A red run names each failed test and why, from the result bundle: the
  # night's log said only the test's name (2026-11-29).
  xcrun xcresulttool get test-results summary --path "$OUT/Wingtip.xcresult" --format json |
    python3 -c 'import json, sys
for f in json.load(sys.stdin).get("testFailures", []): print("::error title=" + f["testName"] + "::" + f["failureText"].replace("\n", " "))'
  exit 1
fi
