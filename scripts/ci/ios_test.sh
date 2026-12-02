#!/usr/bin/env bash
# One shard of the iOS tests (docs/CI.md, "iOS"): shard SHARD of DEVICE's
# (iPhone or iPad) plan, ios-shards.json, run from the tests as ios.sh built
# them (PRODUCTS: the .xctestrun and the simulator's products) with
# test-without-building on DEVICE's simulator by name (ios_boot.sh), booted
# from the job's start by ios_boot.sh (here, where it did not run: ios.sh
# on the Mac). The boot's seconds and xcodebuild's own setup's before
# its tests are printed. Its result bundle is $OUT/Wingtip.xcresult; a red
# shard names each failed test and why. Each test's seconds are written to
# $OUT/ios-timings.json, which main's full runs merge into the next plan's
# (ci.yml's ios-timings).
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
name=$(scripts/ci/ios_boot.sh name)
if [ -s "$OUT/ios-sim" ]; then
  sim=$(cat "$OUT/ios-sim")
elif [ -z "${DRY_RUN:-}" ]; then
  sim=$(scripts/ci/ios_boot.sh udid)
  xcrun simctl bootstatus "$sim" -b > /dev/null 2>&1 &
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
# Products built by one Xcode are never tested by another: the .xctestrun's
# name holds the SDK it was built with (Wingtip_iphonesimulator27.2-arm64),
# and a runner whose image's Xcode moved since the build (ci.yml's ios-plan
# keys the kept products on its Xcode) stops here, named.
if [ -z "${DRY_RUN:-}" ]; then
  sdk=$(xcrun --sdk iphonesimulator --show-sdk-version)
  case $(basename "$xctestrun") in
    *"iphonesimulator$sdk-"*) ;;
    *) echo "::error title=iOS products from another Xcode::$(basename "$xctestrun") was built by another Xcode than this runner's (iOS SDK $sdk); build them again" >&2 && exit 1 ;;
  esac
fi
rm -rf "$OUT/Wingtip.xcresult"
# On a runner, the booted simulator's background services quieted (#653;
# ios_boot.sh quiet) before the app's first launch, 60 s at most, as a
# launchctl call into the simulator can hang.
if [ -z "${DRY_RUN:-}" ] && [ -n "${GITHUB_ACTIONS:-}" ]; then
  xcrun simctl bootstatus "$sim" -b > /dev/null 2>&1 || true
  scripts/ci/ios_boot.sh quiet "$sim" > "$OUT/ios-sim-quiet.log" 2>&1 &
  q=$!
  (sleep 60 && kill -9 "$q" 2> /dev/null && echo "quieting stopped at 60 s" >> "$OUT/ios-sim-quiet.log") &
  timer=$!
  wait "$q" || true
  kill "$timer" 2> /dev/null || true
fi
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
run xcodebuild -quiet test-without-building -xctestrun "$xctestrun" -destination "platform=iOS Simulator,name=$name" \
  -resultBundlePath "$OUT/Wingtip.xcresult" "${only[@]}" || status=$?
# A shard that ran no test is red, named (tests_ran.py): a stale catalog
# once hid 900 of them while the run stayed green.
[ "$status" != 0 ] || [ ! -d "$OUT/Wingtip.xcresult" ] || tests_ran xcresult "$OUT/Wingtip.xcresult" --expect || status=1
echo "ios_test.sh: tests $((SECONDS - start)) s"
[ ! -s "$OUT/ios-sim-booted" ] || echo "ios_test.sh: the simulator booted in $(cat "$OUT/ios-sim-booted")"
# Where the runner's CPU went: the simulator's busiest processes over the
# run, to see whether the services ios_boot.sh quieted came back.
[ -n "${DRY_RUN:-}" ] || [ ! -s "$OUT/ios-sim-quiet.log" ] || {
  echo "ios_test.sh: the quieting (ios_boot.sh quiet):" && sed 's/^/  /' "$OUT/ios-sim-quiet.log"
  echo "ios_test.sh: the simulator's busiest processes over the tests (CPU seconds):"
  scripts/ci/ios_boot.sh busiest total || true
  # The stalls' measure (#653): how short of memory the runner ended.
  memory_pressure -Q 2> /dev/null | tail -1 || true
}
[ -n "${DRY_RUN:-}" ] || [ ! -d "$OUT/Wingtip.xcresult" ] ||
  xcrun xcresulttool get log --path "$OUT/Wingtip.xcresult" --type action --compact 2> /dev/null |
  python3 scripts/ci/ios_shards.py setup "$began" || true
[ -n "${DRY_RUN:-}" ] || [ ! -d "$OUT/Wingtip.xcresult" ] ||
  python3 scripts/ci/ios_shards.py timings "$OUT/Wingtip.xcresult" "$OUT/ios-timings.json" || true
if [ "$status" != 0 ]; then
  # A red run names each failed test and why, from the result bundle: the
  # night's log said only the test's name (2026-11-29).
  xcrun xcresulttool get test-results summary --path "$OUT/Wingtip.xcresult" --format json |
    python3 -c 'import json, sys
for f in json.load(sys.stdin).get("testFailures", []): print("::error title=" + f["testName"] + "::" + f["failureText"].replace("\n", " "))'
  exit 1
fi
