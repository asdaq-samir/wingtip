#!/usr/bin/env bash
# One shard of the iOS tests (docs/CI.md, "iOS"): shard SHARD of DEVICE's
# (iPhone or iPad) plan, ios-shards.json, run from the tests as ios.sh built
# them (PRODUCTS: the .xctestrun and the simulator's products) with
# test-without-building on the newest simulator of DEVICE, booted while the
# products came. Its result bundle is $OUT/Wingtip.xcresult; a red shard
# names each failed test and why. Each test's seconds are written to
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
sim=$(xcrun simctl list devices available -j 2> /dev/null | python3 scripts/dev/newest_simulator.py "$DEVICE" || true)
[ -n "$sim" ] || [ -n "${DRY_RUN:-}" ] || { echo "ios_test.sh: no $DEVICE simulator" >&2 && exit 1; }
[ -n "${DRY_RUN:-}" ] || xcrun simctl bootstatus "$sim" -b > /dev/null 2>&1 &
boot=$!

plan=$PRODUCTS/ios-shards.json
[ -f "$plan" ] || plan=$OUT/ios-shards.json
only=()
while read -r target; do only+=("-only-testing:$target"); done < <(
  python3 -c 'import json, sys
shards = json.load(open(sys.argv[1]))[sys.argv[2]]
n = int(sys.argv[3])
print("\n".join(shards[n - 1] if n <= len(shards) else []))' "$plan" "$DEVICE" "$SHARD")
wait "$boot" || true
[ ${#only[@]} -gt 0 ] || { echo "ios_test.sh: $DEVICE shard $SHARD has no tests" && exit 0; }
echo "ios_test.sh: $DEVICE shard $SHARD: ${only[*]}"

xctestrun=$(find "$PRODUCTS" -maxdepth 1 -name '*.xctestrun' | head -1)
[ -n "$xctestrun" ] || [ -n "${DRY_RUN:-}" ] || { echo "ios_test.sh: no .xctestrun in $PRODUCTS" >&2 && exit 1; }
rm -rf "$OUT/Wingtip.xcresult"
status=0
start=$SECONDS
run xcodebuild -quiet test-without-building -xctestrun "$xctestrun" -destination "platform=iOS Simulator,id=$sim" \
  -resultBundlePath "$OUT/Wingtip.xcresult" "${only[@]}" || status=$?
echo "ios_test.sh: tests $((SECONDS - start)) s"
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
