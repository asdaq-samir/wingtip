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

plan=$PRODUCTS/ios-shards.json
[ -f "$plan" ] || plan=$OUT/ios-shards.json
only=()
while read -r target; do only+=("-only-testing:$target"); done < <(
  python3 -c 'import json, sys
shards = json.load(open(sys.argv[1]))[sys.argv[2]]
n = int(sys.argv[3])
print("\n".join(shards[n - 1] if n <= len(shards) else []))' "$plan" "$DEVICE" "$SHARD")
[ -z "$boot" ] || wait "$boot" || true
[ ${#only[@]} -gt 0 ] || { echo "ios_test.sh: $DEVICE shard $SHARD has no tests" && exit 0; }
echo "ios_test.sh: $DEVICE shard $SHARD: ${only[*]}"

xctestrun=$(find "$PRODUCTS" -maxdepth 1 -name '*.xctestrun' | head -1)
[ -n "$xctestrun" ] || [ -n "${DRY_RUN:-}" ] || { echo "ios_test.sh: no .xctestrun in $PRODUCTS" >&2 && exit 1; }
rm -rf "$OUT/Wingtip.xcresult"
status=0
start=$SECONDS
began=$(date +%s)
# Where xcodebuild's setup goes, sampled a minute in (macOS's sample),
# printed after the run beside the setup's seconds.
if [ -z "${DRY_RUN:-}" ] && [ -n "${GITHUB_ACTIONS:-}" ]; then
  (sleep 60 && pgrep -nx xcodebuild | xargs -I{} sample {} 3 -file "$OUT/xcodebuild-sample.txt" > /dev/null 2>&1) &
fi
run xcodebuild -quiet test-without-building -xctestrun "$xctestrun" -destination "platform=iOS Simulator,id=$sim" \
  -resultBundlePath "$OUT/Wingtip.xcresult" "${only[@]}" || status=$?
echo "ios_test.sh: tests $((SECONDS - start)) s"
[ ! -s "$OUT/ios-sim-booted" ] || echo "ios_test.sh: the simulator booted in $(cat "$OUT/ios-sim-booted")"
[ -n "${DRY_RUN:-}" ] || [ ! -d "$OUT/Wingtip.xcresult" ] ||
  xcrun xcresulttool get log --path "$OUT/Wingtip.xcresult" --type action --compact 2> /dev/null |
  python3 scripts/ci/ios_shards.py setup "$began" || true
if [ -s "$OUT/xcodebuild-sample.txt" ]; then
  echo "::group::xcodebuild sampled a minute in"
  # head closes the pipe early: under pipefail that failed the script
  # before the red shard's summary and the timings (run 46494668460).
  sed -n '/Call graph:/,/Total number in stack/p' "$OUT/xcodebuild-sample.txt" | cut -c1-220 | head -120 || true
  sed -n '/Sort by top of stack/,$p' "$OUT/xcodebuild-sample.txt" | head -25 || true
  echo "::endgroup::"
fi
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
