#!/usr/bin/env bash
# The night's one issue (ci.yml's "CI passed", a full run on main): what
# failed and what passed only on a retry, as one checklist, in the one open
# issue "Night CI", labelled ready; a green night with nothing flaky writes
# nothing. A flaky test is a failure that hides (the owner, 2026-11-30): it
# is listed every night it retries, and one listed twice is fixed as a red
# one. One write a night, so GitHub is written to gently.
set -euo pipefail
repo=$GITHUB_REPOSITORY
run=$GITHUB_RUN_ID
jobs=$(gh api "repos/$repo/actions/runs/$run/jobs?per_page=100" --paginate)

# Each failed job with the lines its tool names the failure by, from its
# log: only the web's and the browser's turn a failure into an annotation,
# so the issue says why itself (proved on claude/canary, 2026-11-30: swift
# test's ✘, Surefire's <<< FAILURE!, nextest's FAILED and panicked, pytest's
# and vitest's FAILED and FAIL).
why='^(✘ Test .*(issue|failed after)|.*<<< FAILURE!|\s*test .* \.\.\. FAILED|.*panicked at|FAILED |\s*FAIL |.*> .*FAILED|::error|Expecting|E   )'
failed=$(jq -r '.jobs[] | select(.conclusion == "failure" and .name != "CI passed") | "\(.id)\t\(.name)"' <<< "$jobs" | while IFS=$'\t' read -r id name; do
  echo "- [ ] $name"
  gh api "repos/$repo/actions/jobs/$id/logs" 2> /dev/null | cut -c30- | sed 's/\x1b\[[0-9;]*m//g' | grep -E "$why" | grep -v 'Process completed' |
    head -6 | cut -c1-240 | sed 's/^/      /'
done)
# Playwright's summary per shard: the lines under "N flaky".
flaky=$(jq -r '.jobs[] | select(.name | startswith("e2e (")) | .id' <<< "$jobs" | while read -r id; do
  gh api "repos/$repo/check-runs/$id/annotations" --jq '.[] | select(.title == "🎭 Playwright Run Summary") | .message' |
    awk '/^ *[0-9]+ flaky/ { on = 1; next } /^ *[0-9]+ [a-z]/ { on = 0 } on && /\[/ { sub(/^ +/, ""); print "- [ ] " $0 }'
done)

[ -n "$failed$flaky" ] || { echo "night: green, nothing flaky" && exit 0; }
body="Night of $(date -u +%F), [run $run]($GITHUB_SERVER_URL/$repo/actions/runs/$run). Each one's annotations on the run say why; fix the root cause, never a retry or a longer wait."
[ -z "$failed" ] || body+=$'\n\n**Failed**\n'"$failed"
[ -z "$flaky" ] || body+=$'\n\n**Flaky** (passed on a retry)\n'"$flaky"

open=$(gh issue list --repo "$repo" --state open --search 'in:title "Night CI"' --json number --jq '.[0].number // empty')
if [ -n "$open" ]; then
  gh issue comment "$open" --repo "$repo" --body "$body"
else
  gh issue create --repo "$repo" --title "Night CI" --label ready --body "$body"
fi
