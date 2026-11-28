#!/usr/bin/env bash
# pr.sh <branch>: a small change (30 browser specs or fewer, no phone) opens the
# pull request at once, its own CI running only what it reaches. A big one is first
# pushed to claude/check-<topic> (decision 0062), waited for, and opens the PR only
# when green. On red it prints the failures and reproduces each narrowly, pins
# E2E_SPECS to the failed specs and reruns the failed jobs only, so the fix push runs
# just those; green unpins. The guard refuses any other PR creation.
set -euo pipefail
here=$(dirname "$0")
branch=$1
check=claude/check-${branch#claude/}
# The Mac has no Node: the specs reached are listed by the web's image's node.
command -v node > /dev/null || export REACHED_SPECS_NODE="docker run --rm -i -v $PWD/apps/web:/w -w /w node:26-slim node"
# A count that could not be made is a big change, never a small one.
reach=$(python3 "$here/../ci/browser_specs.py" --list origin/main) && reach=$(grep -c . <<< "$reach") || reach=999
git push -q origin "$branch"
if (( reach <= 30 )) && ! git diff --name-only "origin/main...$branch" | grep -q '^apps/\(ios\|android\)/'; then
  echo "small change ($reach specs, no phone): opening the pull request at once"
  exec gh pr create --head "$branch" --fill
fi
git push origin "$branch:refs/heads/$check"
sha=$(git rev-parse "$branch")
for _ in $(seq 80); do   # bounded: 40 minutes
  sleep 30
  state=$("$here/gh-api.sh" "actions/runs?head_sha=$sha&branch=$check&per_page=5" |
    jq -r '[.workflow_runs[]][0] | "\(.status // "none") \(.conclusion // "")"')
  case $state in
    "completed success") break ;;
    "completed "*) echo "check red ($state):" >&2
      "$here/rerun-failed.sh" "$sha" --pin >&2
      echo "reproduce a spec: scripts/dev/ci-stack.sh run <spec>; a unit job: the narrow command in the run's summary" >&2
      exit 1 ;;
  esac
done
[[ $state == "completed success" ]] || { echo "check not finished in time" >&2; exit 1; }
if [[ -n $("$here/gh-api.sh" variables/E2E_SPECS | jq -r .value) ]]; then "$here/rerun-failed.sh" x --unpin; fi
gh pr create --head "$branch" --fill
