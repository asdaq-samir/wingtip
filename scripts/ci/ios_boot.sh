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
# wait reported on CI elsewhere; ios_test.sh measures that setup and
# samples xcodebuild during it, so the log says whether this was it.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
DEVICE=${DEVICE:-iPhone}
OUT=${RUNNER_TEMP:-/tmp}
DEVELOPER_DIR=$(scripts/ci/select-xcode.sh) && export DEVELOPER_DIR
if [ -n "${GITHUB_ACTIONS:-}" ]; then
  echo "127.0.0.1 developerservices2.apple.com" | sudo -n tee -a /etc/hosts > /dev/null || true
fi
start=$SECONDS
sim=$(xcrun simctl list devices available -j 2> /dev/null | python3 scripts/dev/newest_simulator.py "$DEVICE" || true)
[ -n "$sim" ] || { echo "ios_boot.sh: no $DEVICE simulator" >&2 && exit 1; }
echo "$sim" > "$OUT/ios-sim"
rm -f "$OUT/ios-sim-booted"
nohup bash -c 'xcrun simctl bootstatus "$1" -b > /dev/null 2>&1; rc=$?; echo "$(($(date +%s) - $2)) s, exit $rc" > "$3"' \
  _ "$sim" "$(($(date +%s) - (SECONDS - start)))" "$OUT/ios-sim-booted" > /dev/null 2>&1 &
echo "ios_boot.sh: $DEVICE $sim booting, found in $((SECONDS - start)) s"
