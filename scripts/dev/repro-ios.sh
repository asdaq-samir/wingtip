#!/usr/bin/env bash
# One iOS test that failed on CI, run again on the Mac in about a minute,
# without building: the red shard's artifact (ios-<device>-<shard>: its
# result bundle) and the run's ios-products.tgz (the
# .xctestrun and the simulator's products that ios.sh built once for every
# shard) downloaded through ci-artifact.sh, and
# `xcodebuild test-without-building -xctestrun … -only-testing:` on the
# newest simulator of the device (newest_simulator.py), in a turn of
# one-at-a-time.sh. The Mac's Xcode must be CI's (.tool-versions'
# `xcode`, select-xcode.sh): the job log's is checked against it. A
# simulator this boots is shut down after.
#
# The simulator runs the iOS runtime CI's job did (its log's "simulator
# runtime:" line, else the result bundle's own), not the Mac's newest: a
# failure can depend on the runtime. When the Mac lacks it the script prints
# the one command that installs it and stops (several GB: the owner's call).
#
#   scripts/dev/repro-ios.sh <run-id> <Class/method | Target/Class/method> [--device iPhone-1|iPad-2|…]
#   scripts/dev/repro-ios.sh <run-id> --list [--device iPhone-1|iPad-2|…]   what failed, and what was kept
set -euo pipefail
cd "$(dirname "$0")/../.."
usage='usage: repro-ios.sh <run-id> <Class/method|Target/Class/method>|--list [--device <device>-<shard>]'
run=${1:?$usage}
which=${2:?$usage}
shard=iPhone-1
[ "${3:-}" != --device ] || shard=${4:?$usage}
device=${shard%%-*}
dir=$(scripts/dev/ci-artifact.sh "$run" "ios-$shard")
kept=$(scripts/dev/ci-artifact.sh "$run" ios-products.tgz 2> /dev/null || true)
[ -z "$kept" ] || [ ! -f "$kept/ios-products.tgz" ] || ln -sf "$kept/ios-products.tgz" "$dir/ios-products.tgz"

# The bundle is the artifact itself (one path uploaded) or beside the products.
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
  if [ -f "$dir/ios-products.tgz" ]; then
    echo "kept: ios-products.tgz, $(du -h "$dir/ios-products.tgz" | cut -f1)"
    tar -tzf "$dir/ios-products.tgz" | grep -E '\.xctestrun$|\.(app|xctest)/$' | sed 's/^/  /'
  else
    echo "kept: the result bundle alone (no failed test, or a run before ios.sh kept its products)"
  fi
  exit 0
fi

[ -f "$dir/ios-products.tgz" ] || {
  echo "repro-ios: run $run kept no built tests (ios-products.tgz): its tests passed, or it ran before ios.sh kept them" >&2
  exit 1
}
DEVELOPER_DIR=$(scripts/ci/select-xcode.sh 2> /dev/null) && export DEVELOPER_DIR
mine=$(xcodebuild -version | sed -n 's/^Build version //p')
# The build job's log, or where a green build was reused and it was
# skipped (ios-plan; its log is a 404), the red shard's own, which prints
# Xcode's version as it boots.
job=$(scripts/dev/gh-api.sh "actions/runs/$run/jobs?per_page=100" |
  python3 -c 'import json, sys
jobs = [j for j in json.load(sys.stdin)["jobs"] if j["conclusion"] != "skipped"]
shard = "ios (%s)" % sys.argv[1].replace("-", " ")
print(next((str(j["id"]) for name in ("ios", shard) for j in jobs if j["name"] == name), ""))' "$shard")
ci=""
runtime=""
if [ -n "$job" ]; then
  log=$(scripts/dev/gh-api.sh "actions/jobs/$job/logs" -L)
  ci=$(sed -n 's/.*Z Build version //p' <<< "$log" | head -1)
  runtime=$(sed -n 's/.*Z simulator runtime: iOS \([0-9][0-9.]*\).*/\1/p' <<< "$log" | head -1)
fi
# A run before the log line: the version the result bundle's test ran on.
if [ -z "$runtime" ] && [ -d "$bundle" ]; then
  runtime=$(xcrun xcresulttool get test-results summary --path "$bundle" --format json 2> /dev/null |
    python3 -c 'import json, sys
print(json.load(sys.stdin)["devicesAndConfigurations"][0]["device"]["osVersion"].split()[0])' 2> /dev/null || true)
fi
if [ -n "$ci" ] && [ "$ci" != "$mine" ]; then
  echo "repro-ios: CI built with Xcode $ci, this Mac has $mine: install CI's (.tool-versions) or the run means nothing here" >&2
  exit 1
fi
echo "repro-ios: Xcode $mine${ci:+, matching CI}${runtime:+, iOS $runtime as on CI}"

products=$dir/products
[ -d "$products" ] || { mkdir -p "$products.tmp" && tar -xzf "$dir/ios-products.tgz" -C "$products.tmp" && mv "$products.tmp" "$products"; }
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

if [ -n "$runtime" ]; then
  xcrun simctl list runtimes available -j | python3 scripts/dev/ios_runtime.py has "$runtime" || {
    echo "repro-ios: CI ran iOS $runtime, which this Mac does not have (it has: $(xcrun simctl list runtimes available | grep -E '^iOS' | cut -d' ' -f1-2 | paste -sd, -))." >&2
    echo "Install it (several GB; the owner decides), then run this again:" >&2
    echo "  xcodebuild -downloadPlatform iOS -buildVersion $runtime" >&2
    exit 1
  }
else
  echo "repro-ios: CI's runtime unknown (no log line, no result bundle): the Mac's newest simulator" >&2
fi
sim=$(xcrun simctl list devices available -j | python3 scripts/dev/newest_simulator.py "$device" ${runtime:+"$runtime"})
[ -n "$sim" ] || { echo "repro-ios: no $device simulator${runtime:+ on iOS $runtime} for this Xcode" >&2 && exit 1; }
if ! xcrun simctl list devices | grep -q "$sim) (Booted)"; then
  trap 'xcrun simctl shutdown "$sim" 2> /dev/null || true' EXIT
fi
xcrun simctl bootstatus "$sim" -b > /dev/null
out=$dir/repro-$(date +%H%M%S).xcresult
echo "repro-ios: $target on $(xcrun simctl list devices | grep "$sim" | sed 's/^ *//; s/ (.*//')"
scripts/dev/one-at-a-time.sh "repro-ios $run" xcodebuild test-without-building -xctestrun "$xctestrun" \
  -destination "platform=iOS Simulator,id=$sim" -only-testing:"$target" -resultBundlePath "$out"
