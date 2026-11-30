#!/usr/bin/env bash
# The night's one rerun of what the infrastructure failed (night-rerun.yml;
# docs/CI.md, "Infrastructure, not code"): waits, with a deadline, for the
# night's run to be complete (GitHub reruns only a completed run's jobs, so
# its own last step cannot), then reruns each job night_issue.sh found to be
# the runner's or the network's, with the job's dependents, through the
# workflow's token. Once: the night's own first attempt asks, a rerun's never
# does, and a job this attempt already reran is left. The rerun's attempt
# writes its verdict as a comment (night_issue.sh). DRY_RUN=1 prints the calls.
#   night_rerun.sh RUN "JOB_ID JOB_ID ..."
set -euo pipefail
repo=$GITHUB_REPOSITORY
run=${1:?the run}
ids=${2:?the jobs}
api() { if [ -n "${DRY_RUN:-}" ]; then echo "gh api $*"; else gh api "$@"; fi; }

[ -z "${DRY_RUN:-}" ] || { for id in $ids; do api -X POST "repos/$repo/actions/jobs/$id/rerun"; done && exit 0; }
for _ in $(seq 60); do # ten minutes at most
  [ "$(gh api "repos/$repo/actions/runs/$run" --jq .status)" != completed ] || break
  sleep 10
done
[ "$(gh api "repos/$repo/actions/runs/$run" --jq .status)" = completed ] || { echo "::warning::run $run never completed: no rerun" && exit 0; }
[ "$(gh api "repos/$repo/actions/runs/$run" --jq .run_attempt)" = 1 ] || { echo "run $run is past its first attempt: no rerun" && exit 0; }
for id in $ids; do
  echo "rerunning job $id of run $run, once"
  api -X POST "repos/$repo/actions/jobs/$id/rerun" > /dev/null
  sleep 10 # one write at a time, gently
done
