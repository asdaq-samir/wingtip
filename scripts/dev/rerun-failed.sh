#!/usr/bin/env bash
# rerun-failed.sh <pr|sha> [--list|--pin|--unpin]: asks GitHub to rerun only the newest
# red run's failed jobs, and prints the failed browser spec ids from the annotations.
# --list only prints them. --pin also sets the repo variable E2E_SPECS to them, so the next check or pull
# request run (scripts/ci/browser_specs.py) runs only those specs; --unpin clears it.
set -euo pipefail
api=$(dirname "$0")/gh-api.sh
case ${2:-} in --unpin) "$api" variables/E2E_SPECS -X PATCH -d '{"name":"E2E_SPECS","value":""}' >/dev/null; echo unpinned; exit ;; esac
sha=$1
if [[ $sha =~ ^[0-9]+$ ]]; then sha=$("$api" "pulls/$sha" | jq -r .head.sha); fi
run=$("$api" "actions/runs?head_sha=$sha&per_page=30" |
  jq -r '[.workflow_runs[] | select(.conclusion == "failure")] | sort_by(.created_at) | last | .id // empty')
[[ -n $run ]] || { echo "no red run for $sha" >&2; exit 1; }
specs=""
for job in $("$api" "actions/runs/$run/jobs?per_page=100" | jq -r '.jobs[] | select(.conclusion == "failure") | .id'); do
  specs+=" $("$api" "check-runs/$job/annotations" | jq -r '.[].message' | grep -oE 'e2e/[A-Za-z0-9._/-]+\.spec\.ts(:[0-9]+)?' || true)"
done
specs=$(tr ' ' '\n' <<<"$specs" | sort -u | tr '\n' ' ')
echo "run $run failed specs: ${specs:-none}"
[[ ${2:-} == --list ]] && exit 0
"$api" "actions/runs/$run/rerun-failed-jobs" -X POST >/dev/null
echo "rerunning run $run's failed jobs only"
if [[ ${2:-} == --pin && -n $specs ]]; then
  "$api" variables/E2E_SPECS -X PATCH -d "{\"name\":\"E2E_SPECS\",\"value\":\"${specs% }\"}" >/dev/null
  echo "E2E_SPECS pinned; scripts/dev/rerun-failed.sh $1 --unpin when done"
fi
