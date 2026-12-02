#!/usr/bin/env bash
# One shard of the iOS tests (docs/CI.md, "iOS"): shard SHARD of DEVICE's
# (iPhone or iPad) plan, ios-shards.json, run from the tests as ios.sh built
# them (PRODUCTS: the .xctestrun and the simulator's products) with
# test-without-building on DEVICE's simulator (ios_boot.sh names it),
# booted first by simctl, which returns once the device is fully up.
# xcodebuild's own setup's seconds
# before its tests are printed. Its result bundle is $OUT/Wingtip.xcresult; a red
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
name=$(scripts/ci/ios_boot.sh name)
dest="platform=iOS Simulator,name=$name"
# Booted and settled before the first test: with xcodebuild booting it
# itself, the first UI test met a device still starting and failed on
# three of five runners the night of 2026-12-02 (run 46846607378: the app's
# launch timed out, the audit's time ran out, the app lost its process),
# every later test passing. bootstatus -b is Apple's own wait for it.
if [ -z "${DRY_RUN:-}" ]; then
  udid=$(scripts/ci/ios_boot.sh udid)
  run xcrun simctl bootstatus "$udid" -b > /dev/null
  dest="platform=iOS Simulator,id=$udid"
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
status=0
start=$SECONDS
began=$(date +%s)
# #653: the runner's free memory every 30 s over the tests (macOS's own
# memory_pressure and swap figures), to see whether it runs out as a shard
# goes on, which is when the stalls come.
mem=""
if [ -z "${DRY_RUN:-}" ] && [ -n "${GITHUB_ACTIONS:-}" ]; then
  while :; do
    echo "$((SECONDS - start))s:$(memory_pressure -Q 2> /dev/null | awk '/percentage/ {print $NF}')/$(sysctl -n vm.swapusage | awk '{print $6}')"
    sleep 30
  done > "$OUT/ios-memory.log" &
  mem=$!
fi
# The tests' report as JUnit, by xcbeautify (on GitHub's macOS images), for
# ci.yml's action-junit-report, whose require_tests turns a shard that ran
# no test red (a stale catalog once hid 900 of them while the run stayed
# green). Where xcbeautify is missing (a Mac), xcodebuild's own output.
if command -v xcbeautify > /dev/null; then
  run xcodebuild test-without-building -xctestrun "$xctestrun" -destination "$dest" \
    -resultBundlePath "$OUT/Wingtip.xcresult" "${only[@]}" |
    xcbeautify --quiet --report junit --report-path "$OUT" --junit-report-filename ios-junit.xml || status=$?
else
  run xcodebuild -quiet test-without-building -xctestrun "$xctestrun" -destination "$dest" \
    -resultBundlePath "$OUT/Wingtip.xcresult" "${only[@]}" || status=$?
fi
echo "ios_test.sh: tests $((SECONDS - start)) s"
[ -z "$mem" ] || { kill "$mem" 2> /dev/null || true; echo "ios_test.sh: free memory/swap used over the tests: $(tr '\n' ' ' < "$OUT/ios-memory.log")"; }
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
