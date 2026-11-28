#!/usr/bin/env bash
# pr.sh <branch>: pushes the branch to claude/check-<topic> (decision 0062's early
# check, which runs what the change reaches), waits for it, and only when it is
# green opens the pull request, the one GitHub write. On red it prints the failures
# and the narrow command to reproduce each. The guard refuses any other PR creation.
set -euo pipefail
here=$(dirname "$0")
branch=$1
check=claude/check-${branch#claude/}
git push origin "$branch:refs/heads/$check"
sha=$(git rev-parse "$branch")
for _ in $(seq 80); do   # bounded: 40 minutes
  sleep 30
  state=$("$here/gh-api.sh" "actions/runs?head_sha=$sha&branch=$check&per_page=5" |
    jq -r '[.workflow_runs[]][0] | "\(.status // "none") \(.conclusion // "")"')
  case $state in
    "completed success") break ;;
    "completed "*) echo "check red ($state):" >&2
      "$here/rerun-failed.sh" "$sha" --list >&2
      echo "reproduce a spec: scripts/dev/ci-stack.sh run <spec>; a unit job: the narrow command in the run's summary" >&2
      exit 1 ;;
  esac
done
[[ $state == "completed success" ]] || { echo "check not finished in time" >&2; exit 1; }
gh pr create --head "$branch" --fill
