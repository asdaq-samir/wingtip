#!/usr/bin/env bash
# A shard's simulator booted (ci.yml's ios-test) once the products are
# downloaded and untarred: booted beside them, it slowed them from 5 to 15 s
# to 2 to 6 minutes (run 46494668460). The newest simulator of DEVICE
# (iPhone or iPad) is named in $OUT/ios-sim for ios_test.sh, and the boot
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
  DEVELOPER_DIR=$(scripts/ci/select-xcode.sh) && export DEVELOPER_DIR
  xcrun simctl spawn "$sim" launchctl disable system/com.apple.icloudmailagent 2>&1 | sed 's/^/  /' || true
  xcrun simctl spawn "$sim" launchctl bootout system/com.apple.icloudmailagent 2>&1 | sed 's/^/  /' || true
  pkill -9 -f '\.simruntime/.*/(BackgroundShortcutRunner|ManagementTestSubscriber|icloudmailagent)( |$)' || true
  sleep 5
  echo "busiest 5 s after quieting:" && busiest now
  exit 0
fi
DEVELOPER_DIR=$(scripts/ci/select-xcode.sh) && export DEVELOPER_DIR
if [ -n "${GITHUB_ACTIONS:-}" ]; then
  echo "127.0.0.1 developerservices2.apple.com" | sudo -n tee -a /etc/hosts > /dev/null || true
fi
start=$SECONDS
sim=$(xcrun simctl list devices available -j 2> /dev/null | python3 scripts/dev/newest_simulator.py "$DEVICE" || true)
[ -n "$sim" ] || { echo "ios_boot.sh: no $DEVICE simulator" >&2 && exit 1; }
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
# Named with its runtime, so a run says what it tested on: every iPad
# shard had run on iOS 27.0 beside Xcode 27.2's 27.2 unseen until its
# result bundles were read (2026-12-01).
what=$(xcrun simctl list devices available -j 2> /dev/null | python3 -c 'import json, sys
for runtime, ds in json.load(sys.stdin)["devices"].items():
    for d in ds:
        if d["udid"] == sys.argv[1]:
            print("%s, %s" % (d["name"], runtime.rsplit(".", 1)[-1]))' "$sim" || true)
echo "ios_boot.sh: $DEVICE $sim ($what) booting, found in $((SECONDS - start)) s"
