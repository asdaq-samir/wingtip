#!/usr/bin/env bash
# What holds GitHub's runners now: the jobs running and queued in every
# unfinished run, Linux and macOS apart. The free plan runs about 20 jobs at
# once for the account, the five macOS among them, so a full proof started
# while iOS shards wait only queues them (docs/CI.md, "Sharing the runners").
#   scripts/dev/gh-pool.sh          the pool, run by run
#   scripts/dev/gh-pool.sh --room   exit 1 when a macOS job is queued, or
#                                   when fewer than 16 jobs' room is left
#   scripts/dev/gh-pool.sh --stalled  what is hung or blocked (ci_watchdog.py:
#                                   stalled, queued, held after a cancel,
#                                   pending, waiting, pull requests blocked);
#                                   exit 1 when anything is, for the Mac's watcher
# Reads with the git login (scripts/dev/gh-api.sh); writes nothing.
set -euo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
[ "${1:-}" != --stalled ] || exec python3 "$here/scripts/ci/ci_watchdog.py"
api() { "$here/scripts/dev/gh-api.sh" "$@"; }
ids=$(api "actions/runs?per_page=50" | python3 -c '
import json, sys
for r in json.load(sys.stdin)["workflow_runs"]:
    if r["status"] != "completed":
        print(r["id"], r["head_branch"])')
total=0 mac_queued=0
while read -r id branch; do
  [ -n "$id" ] || continue
  line=$(api "actions/runs/$id/jobs?per_page=100" | python3 -c '
import json, sys
busy = {"in_progress", "queued", "waiting", "pending"}
n = {"linux": 0, "mac": 0, "mac_queued": 0}
for j in json.load(sys.stdin)["jobs"]:
    if j["status"] not in busy:
        continue
    mac = any("xcode" in l or "macos" in l for l in j["labels"])
    n["mac" if mac else "linux"] += 1
    n["mac_queued"] += mac and j["status"] == "queued"
print(n["linux"], n["mac"], n["mac_queued"])')
  read -r linux mac queued <<< "$line"
  [ $((linux + mac)) -gt 0 ] || continue
  echo "$id $branch: $linux Linux, $mac macOS ($queued queued)"
  total=$((total + linux + mac)) mac_queued=$((mac_queued + queued))
done <<< "$ids"
echo "pool: $total of about 20 jobs; macOS queued: $mac_queued"
if [ "${1:-}" = --room ] && { [ "$mac_queued" -gt 0 ] || [ $((20 - total)) -lt 16 ]; }; then
  echo "gh-pool: no room for a full proof now; narrow it (areas, specs) or wait" >&2
  exit 1
fi
