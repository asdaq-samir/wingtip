#!/usr/bin/env bash
# check-green.sh [branch]: exit 0 only if claude/check-<topic>'s newest run for this
# branch's tip passed (what pr.sh waits for and the guard asks before a PR is opened).
set -euo pipefail
branch=${1:-$(git branch --show-current)}
sha=$(git rev-parse "$branch")
conclusion=$("$(dirname "$0")/gh-api.sh" "actions/runs?head_sha=$sha&branch=claude/check-${branch#claude/}&per_page=5" |
  jq -r '[.workflow_runs[]][0].conclusion // "none"')
echo "check of $branch at ${sha:0:9}: $conclusion"
[[ $conclusion == success ]]
