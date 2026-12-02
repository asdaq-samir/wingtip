#!/usr/bin/env bash
# A shard's simulator booted (ci.yml's ios-test) once the products are
# downloaded and untarred: booted beside them, it slowed them from 5 to 15 s
# to 2 to 6 minutes (run 46494668460). DEVICE's simulator (iPhone, iPad or
# iPhone Duo; `name` below) is named in $OUT/ios-sim for ios_test.sh, and the boot
# goes on in the background, its end noted in $OUT/ios-sim-booted with the
# seconds it took (ci.yml waits for it). On a runner, too, Apple's
# developer services are pointed nowhere: test-without-building waited
# about 3.3 minutes before it touched the simulator (CoreSimulator's log in
# run 46467894153's result bundle), and xcodebuild asking
# developerservices2.apple.com, which a simulator's tests never need, is a
# wait reported on CI elsewhere; with this and the early boot the setup
# was 11 s (run 46494668460), which ios_test.sh prints each run. Once
# booted, the simulator is quieted (`quiet`, below).
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
DEVICE=${DEVICE:-iPhone}
OUT=${RUNNER_TEMP:-/tmp}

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

# The simulator's own processes (their executables are in its runtime's
# root, a .simruntime), the busiest first: by CPU now (`now`) or by CPU
# seconds since they started (`total`, ios_test.sh's after the tests).
busiest() {
  local col=1
  [ "$1" = total ] && col=2
  # shellcheck disable=SC2009  # every process's figures, not one's pid
  ps -Ao pcpu=,cputime=,comm= | { grep -F .simruntime/ || true; } | awk '{ n = split($2, t, ":"); s = 0
    for (i = 1; i <= n; i++) s = s * 60 + t[i]
    name = $0; sub(/^ *[^ ]+ +[^ ]+ +/, "", name); sub(/.*\//, "", name); gsub(/ /, "_", name)
    printf "%s %.0f %s\n", $1, s, name }' |
    sort -rn -k"$col" | awk 'NR <= 8 { printf "  %5s%% %5ss %s\n", $1, $2, $3 }'
}
# On a runner (3 cores), the background services a fresh simulator runs
# that the tests never use, put out of the way once it has booted: the Mac
# saw BackgroundShortcutRunner, icloudmailagent and ManagementTestSubscriber
# each at about 80% of a core (2026-11-30). icloudmailagent (no iCloud
# account here) is disabled in the simulator's launchd; the two XPC
# services, started on demand by their clients, are only stopped, and
# ios_test.sh's `total` shows whether they came back. diagnosticd, the
# fourth, is the Mac's own, outside the simulator: left alone.
if [ "${1:-}" = busiest ]; then
  busiest "${2:-now}"
  exit 0
fi
if [ "${1:-}" = quiet ]; then
  sim=$2
  echo "busiest after the boot:" && busiest now
  # The job's Xcode is already chosen (ci.yml runs select-xcode.sh first,
  # into $GITHUB_ENV): asking again here, in the background, died on
  # "echo: write error: Broken pipe" under set -e, so no line below ever
  # ran on a runner (run 46784139210's quieting log).
  [ -n "${DEVELOPER_DIR:-}" ] || { DEVELOPER_DIR=$(scripts/ci/select-xcode.sh 2> /dev/null) && export DEVELOPER_DIR; }
  xcrun simctl spawn "$sim" launchctl disable system/com.apple.icloudmailagent 2>&1 | sed 's/^/  /' || true
  xcrun simctl spawn "$sim" launchctl bootout system/com.apple.icloudmailagent 2>&1 | sed 's/^/  /' || true
  # #653: the apps it launches log nowhere (diagnosticd took 300 to 400
  # CPU seconds a shard streaming them), and apsd, push's daemon, stays
  # off (with Apple's servers blocked it reconnected 5,400 times a shard).
  xcrun simctl spawn "$sim" launchctl setenv OS_ACTIVITY_MODE disable 2>&1 | sed 's/^/  /' || true
  xcrun simctl spawn "$sim" launchctl disable user/foreground/com.apple.apsd 2>&1 | sed 's/^/  /' || true
  pkill -9 -f '\.simruntime/.*/(BackgroundShortcutRunner|ManagementTestSubscriber|icloudmailagent|apsd)( |$)' || true
  sleep 5
  echo "apsd after quieting: $(pgrep -f '\.simruntime/.*/apsd( |$)' | wc -l | tr -d ' ') running"
  echo "busiest 5 s after quieting:" && busiest now
  exit 0
fi
DEVELOPER_DIR=$(scripts/ci/select-xcode.sh) && export DEVELOPER_DIR
if [ "${1:-}" = udid ]; then
  udid
  exit
fi
if [ -n "${GITHUB_ACTIONS:-}" ]; then
  echo "127.0.0.1 developerservices2.apple.com" | sudo -n tee -a /etc/hosts > /dev/null || true
  # The runner's 7 GB is the stalls' cause (#653): the tests' processes
  # outgrow it, the kernel compresses memory and the app's accessibility
  # loader, a background thread, waits past XCTest's 60 s. Spotlight's
  # indexer is one memory user the tests never need.
  sudo -n mdutil -a -i off > /dev/null 2>&1 || true
fi
start=$SECONDS
sim=$(udid)
echo "$sim" > "$OUT/ios-sim"
rm -f "$OUT/ios-sim-booted"
# Quieted before its end is noted (on a runner only: a Mac's simulator
# keeps what launchctl disables), its log in $OUT/ios-sim-quiet.log.
quiet=""
[ -z "${GITHUB_ACTIONS:-}" ] || quiet=$0
# The boot's end is noted first and the quieting runs after it, alone and
# for 60 s at most: run 46516007358's iPhone shards 1 and 3 waited the boot
# step's 5 minutes out with the quieting inside the boot, where a
# launchctl call into the simulator can hang. A quieting that hangs now
# costs nothing; ios_test.sh's `total` still shows what ran.
nohup bash -c 'xcrun simctl bootstatus "$1" -b > /dev/null 2>&1; rc=$?
  echo "$(($(date +%s) - $2)) s, exit $rc" > "$3"
  if [ -n "$4" ]; then
    "$4" quiet "$1" > "$5" 2>&1 & q=$!
    (sleep 60 && kill -9 "$q" 2> /dev/null && echo "quieting stopped at 60 s" >> "$5") &
  fi' \
  _ "$sim" "$(($(date +%s) - (SECONDS - start)))" "$OUT/ios-sim-booted" "$quiet" "$OUT/ios-sim-quiet.log" > /dev/null 2>&1 &
echo "ios_boot.sh: $name $sim booting, found in $((SECONDS - start)) s"
