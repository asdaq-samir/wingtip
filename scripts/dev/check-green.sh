#!/usr/bin/env bash
# check-green.sh [branch]: exit 0 only if the merge gate (CI passed) on this
# branch's tip passed (what pr.sh waits for and the guard asks before a PR is opened).
set -euo pipefail
branch=${1:-$(git branch --show-current)}
sha=$(git rev-parse "$branch")
# The merge gate's own check, "CI passed" (decision 0066), not the whole run: the
# browser specs and the phones run beside it and may still be going.
conclusion=$("$(dirname "$0")/gh-api.sh" "commits/$sha/check-runs?per_page=100" |
  jq -r '[.check_runs[] | select(.name | endswith("CI passed"))][0].conclusion // "none"')
echo "check of $branch at ${sha:0:9}: $conclusion"
[[ $conclusion == success ]]
