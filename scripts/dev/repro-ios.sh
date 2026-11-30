#!/usr/bin/env bash
# One iOS test that failed on CI, run again on the Mac in about a minute,
# without building: the red job's artifact (ios-<device>: the result bundle
# and ios-products.zip, the .xctestrun and the simulator's products that
# ios.sh keeps on a failure) downloaded through ci-artifact.sh, and
# `xcodebuild test-without-building -xctestrun … -only-testing:` on the
# newest simulator of the device (newest_simulator.py), in a turn of
# one-at-a-time.sh. The Mac's Xcode must be CI's (.tool-versions'
# `xcode`, select-xcode.sh): the job log's is checked against it. A
# simulator this boots is shut down after.
#
#   scripts/dev/repro-ios.sh <run-id> <Class/method | Target/Class/method> [--device iPhone|iPad]
#   scripts/dev/repro-ios.sh <run-id> --list [--device iPhone|iPad]   what failed, and what was kept
#
# The night's tests run in shards (ci.yml's ios, ios-<device>-<i> for its
# i-th): `--device iPad-2` takes the iPad's second shard's artifact.
set -euo pipefail
cd "$(dirname "$0")/../.."
usage='usage: repro-ios.sh <run-id> <Class/method|Target/Class/method>|--list [--device iPhone|iPad]'
run=${1:?$usage}
which=${2:?$usage}
device=iPhone
[ "${3:-}" != --device ] || device=${4:?$usage}
shard=""
[[ $device != *-* ]] || { shard=${device#*-} && device=${device%%-*}; }
dir=$(scripts/dev/ci-artifact.sh "$run" "ios-$device${shard:+-$shard}")

# The bundle is the artifact itself (one path uploaded) or beside the zip.
bundle=$dir/Wingtip.xcresult
[ -d "$bundle" ] || { [ -f "$dir/Info.plist" ] && ln -sfn "$dir" "$dir.xcresult" && bundle=$dir.xcresult; }
if [ "$which" = --list ]; then
  if [ -d "$bundle" ]; then
    xcrun xcresulttool get test-results summary --path "$bundle" --format json | python3 -c 'import json, sys
d = json.load(sys.stdin)
dev = d["devicesAndConfigurations"][0]["device"]
print("%s: %d failed of %d, on %s (iOS %s)" % (d["result"], d["failedTests"], d["totalTestCount"], dev["deviceName"], dev["osVersion"]))
for f in d.get("testFailures", []):
    print("  " + f.get("targetName", "?") + "/" + f.get("testIdentifierString", f["testName"]) + ": " + f["failureText"].splitlines()[0])'
  fi
  if [ -f "$dir/ios-products.zip" ]; then
    echo "kept: ios-products.zip, $(du -h "$dir/ios-products.zip" | cut -f1)"
    unzip -l "$dir/ios-products.zip" | grep -E '\.xctestrun$|\.(app|xctest)/$' | awk '{print "  " $4}'
  else
    echo "kept: the result bundle alone (no failed test, or a run before ios.sh kept its products)"
  fi
  exit 0
fi

[ -f "$dir/ios-products.zip" ] || {
  echo "repro-ios: run $run kept no built tests (ios-products.zip): its tests passed, or it ran before ios.sh kept them" >&2
  exit 1
}
DEVELOPER_DIR=$(scripts/ci/select-xcode.sh 2> /dev/null) && export DEVELOPER_DIR
mine=$(xcodebuild -version | sed -n 's/^Build version //p')
job=$(scripts/dev/gh-api.sh "actions/runs/$run/jobs?per_page=100" |
  python3 -c 'import json, sys
print(next((str(j["id"]) for j in json.load(sys.stdin)["jobs"] if j["name"].startswith("ios (" + sys.argv[1])), ""))' "$device")
ci=""
[ -z "$job" ] || ci=$(scripts/dev/gh-api.sh "actions/jobs/$job/logs" -L | sed -n 's/.*Z Build version //p' | head -1)
if [ -n "$ci" ] && [ "$ci" != "$mine" ]; then
  echo "repro-ios: CI built with Xcode $ci, this Mac has $mine: install CI's (.tool-versions) or the run means nothing here" >&2
  exit 1
fi
echo "repro-ios: Xcode $mine${ci:+, matching CI}"

products=$dir/products
[ -d "$products" ] || { mkdir -p "$products.tmp" && unzip -q "$dir/ios-products.zip" -d "$products.tmp" && mv "$products.tmp" "$products"; }
xctestrun=$(find "$products" -maxdepth 1 -name '*.xctestrun' | head -1)

# Class/method: the test target is the folder of apps/ios whose Swift
# declares the class (as this checkout has it).
target=$which
if [ "$(tr -cd / <<< "$which" | wc -c)" -lt 2 ]; then
  cls=${which%%/*}
  file=$(grep -rlE "(class|struct|extension|enum) $cls\b" apps/ios/WingtipTests apps/ios/WingtipUITests apps/ios/WingtipWatchTests 2> /dev/null | head -1 || true)
  [ -n "$file" ] || { echo "repro-ios: no test target declares $cls; name it, Target/Class/method" >&2 && exit 1; }
  target=$(cut -d/ -f3 <<< "$file")/$which
fi

sim=$(xcrun simctl list devices available -j | python3 scripts/dev/newest_simulator.py "$device")
[ -n "$sim" ] || { echo "repro-ios: no $device simulator for this Xcode" >&2 && exit 1; }
if ! xcrun simctl list devices | grep -q "$sim) (Booted)"; then
  trap 'xcrun simctl shutdown "$sim" 2> /dev/null || true' EXIT
fi
xcrun simctl bootstatus "$sim" -b > /dev/null
out=$dir/repro-$(date +%H%M%S).xcresult
echo "repro-ios: $target on $(xcrun simctl list devices | grep "$sim" | sed 's/^ *//; s/ (.*//')"
scripts/dev/one-at-a-time.sh "repro-ios $run" xcodebuild test-without-building -xctestrun "$xctestrun" \
  -destination "platform=iOS Simulator,id=$sim" -only-testing:"$target" -resultBundlePath "$out"
