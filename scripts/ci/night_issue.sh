#!/usr/bin/env bash
# The night's one issue (ci.yml's "CI passed", a full run on main): what
# failed and what passed only on a retry, and which night it was (NIGHT:
# "full: <why>" or "changed since <sha>"), as one checklist, in the one open
# issue "Night CI", labelled ready; a green night with nothing flaky writes
# nothing. A flaky test is a failure that hides (the owner, 2026-11-30): it
# is listed every night it retries, and one listed twice is fixed as a red
# one. One write a night, so GitHub is written to gently. DRY_RUN=1 prints
# the body and writes nothing (docs/CI.md, "Reproducing a failure").
#
# Each failure links its job and the job's artifact (the browser shard's
# traces, HARs and stack logs, CI's page, the iOS result bundle, Android's
# reports), quotes its failing lines and gives the narrow command that
# reruns it (failure_summary.py), with the seed where the runner shuffles;
# a red browser test also says how the night's own reruns of it went
# (ci.yml's e2e-again: VERDICTS). Then what the run ran on.
set -euo pipefail
repo=$GITHUB_REPOSITORY
run=$GITHUB_RUN_ID
server=${GITHUB_SERVER_URL:-https://github.com}
summary="$(dirname "$0")/failure_summary.py"
jobs=$(gh api "repos/$repo/actions/runs/$run/jobs?per_page=100" --paginate)
artifacts=$(gh api "repos/$repo/actions/runs/$run/artifacts?per_page=100" --jq '.artifacts[] | "\(.name)\t\(.id)"')
ref=$(gh api "repos/$repo/actions/runs/$run" --jq .head_branch)

# The artifacts a job uploads (ci.yml), linked: by a name, or a name's start.
artifact_links() {
  local name=$1 index shard device
  if [[ $name == "e2e ("* ]]; then
    shard=${name#e2e \(}
    index=$((${shard%%/*} - 1))
    set -- "playwright-$index" "page-*-$index"
  elif [[ $name == "ios ("* ]]; then
    # A shard, "ios (iPad 2)": its result bundle, and the tests as built.
    device=${name#ios \(}
    device=${device%\)}
    set -- "ios-${device// /-}" ios-products
  elif [[ $name == android* ]]; then
    # Each Android job's reports, and the APKs a shard ran (android-apks).
    set -- "android-reports-*" android-apks
  else
    return 0
  fi
  for want in "$@"; do
    # shellcheck disable=SC2053  # the name is a pattern
    while IFS=$'\t' read -r have id; do
      [[ -n "$have" && $have == $want ]] && printf ' · [%s](%s/%s/actions/runs/%s/artifacts/%s)' "$have" "$server" "$repo" "$run" "$id"
    done <<< "$artifacts"
  done
  return 0
}

# Each failed job with the lines its tool names the failure by, from its
# log: only the web's and the browser's turn a failure into an annotation,
# so the issue says why itself (proved on claude/canary, 2026-11-30: swift
# test's ✘, Surefire's <<< FAILURE!, nextest's FAILED and panicked, pytest's
# and vitest's FAILED and FAIL), and the seeds the shuffling runners print.
why='^(✘ Test .*(issue|failed after)|\s*✘ +[0-9]+ \[.*\(retry|\s+Error: |.*<<< FAILURE!|\s*test .* \.\.\. FAILED|.*panicked at|FAILED |\s*FAIL |.*> .*FAILED|::error|Expecting|E   |Test Case .* failed)'
seeds='Running tests with seed|--randomly-seed='
failed=$(jq -r '.jobs[] | select(.conclusion == "failure" and .name != "CI passed") | "\(.id)\t\(.name)\t\(.html_url)"' <<< "$jobs" | while IFS=$'\t' read -r id name url; do
  echo "- [ ] [$name]($url)$(artifact_links "$name")"
  log=$(gh api "repos/$repo/actions/jobs/$id/logs" 2> /dev/null | cut -c30- | sed 's/\x1b\[[0-9;]*m//g' || true)
  lines=$(grep -E "$why" <<< "$log" | grep -v 'Process completed' || true)
  awk '!seen[$0]++' <<< "$lines" | head -6 | cut -c1-240 | sed '/^$/d; s/^/      /'
  # The annotations' titles too: the gateway's, Android's and iOS's name
  # each test there; a browser shard's run summary its hard reds.
  notes=$(gh api "repos/$repo/check-runs/$id/annotations" --jq '.[] | "title: \(.title)\n\(.message)"' 2> /dev/null || true)
  if [[ $name == "e2e ("* ]]; then
    clues=$(python3 "$summary" reds <<< "$notes" | awk -F'\t' '{ print "[" $1 "] › " $2 }')
  else
    clues=$(printf '%s\n%s\n%s' "$(grep -E "$seeds" <<< "$log" | head -2)" "$lines" "$notes")
  fi
  echo "      Rerun:"
  python3 "$summary" commands "$name" "$run" "$ref" <<< "$clues" | sed 's/^/      - /'
  # The night's own verdict on each red browser test (e2e-again).
  if [ -n "${VERDICTS:-}" ] && [[ $name == "e2e ("* ]]; then
    python3 "$summary" reds <<< "$notes" | while IFS=$'\t' read -r project test; do
      verdict=$(awk -F'\t' -v p="$project" -v t="$test" '$1 == p && $2 == t { print $3 }' <<< "$VERDICTS")
      echo "      - [$project] › $test, rerun alone: ${verdict:-not rerun}"
    done
  fi
done)
# Playwright's summary per shard: the lines under "N flaky".
flaky=$(jq -r '.jobs[] | select(.name | startswith("e2e (")) | .id' <<< "$jobs" | while read -r id; do
  gh api "repos/$repo/check-runs/$id/annotations" --jq '.[] | select(.title == "🎭 Playwright Run Summary") | .message' |
    awk '/^ *[0-9]+ flaky/ { on = 1; next } /^ *[0-9]+ [a-z]/ { on = 0 } on && /\[/ { sub(/^ +/, ""); print "- [ ] " $0 }'
done)

[ -n "$failed$flaky" ] || { echo "night: green, nothing flaky" && exit 0; }
# Which night it was (ci.yml's changes job, night_base.sh): everything, or
# only what changed since the last green night.
kind=${NIGHT:-full}
[[ $kind != "changed since "* ]] || kind="only what changed since [${kind#changed since }]($server/$repo/compare/${kind#changed since }...${GITHUB_SHA:-HEAD})"
body="Night of $(date -u +%F) ($kind), [run $run]($server/$repo/actions/runs/$run). Each one's annotations on the run say why; fix the root cause, never a retry or a longer wait."
[ -z "$failed" ] || body+=$'\n\n**Failed**\n'"$failed"
[ -z "$flaky" ] || body+=$'\n\n**Flaky** (passed on a retry)\n'"$flaky"
# What the run ran on, as its jobs reported it (ci.yml passes their outputs).
registry="ghcr.io/$repo"
ran=$(
  [ -z "${KEYS:-}" ] || for k in $KEYS; do [ "${k%%:*}" = page ] || echo "- ${k%%:*}: \`$registry/${k%%:*}:e2e-${k#*:}\`"; done
  [ -z "${KEYS:-}" ] || echo "- page: key \`$(tr ' ' '\n' <<< "$KEYS" | sed -n 's/^page://p')\`"
  [ -z "${PLAYWRIGHT_IMAGE:-}" ] || echo "- Playwright: \`$PLAYWRIGHT_IMAGE\`${BROWSERS:+, $BROWSERS}"
  [ -z "${CYCLE:-}" ] || echo "- FAA chart cycle: $CYCLE; the planner's data: cache \`${DATA_KEY:-?}\`"
  [ -z "${XCODE:-}" ] || echo "- iOS: $XCODE, simulator $RUNTIME"
  [ -z "${ANDROID_API:-}" ] || echo "- Android: emulator API $ANDROID_API"
)
[ -z "$ran" ] || body+=$'\n\n**Ran on**\n'"$ran"
[ -z "${DRY_RUN:-}" ] || { echo "$body" && exit 0; }

open=$(gh issue list --repo "$repo" --state open --search 'in:title "Night CI"' --json number --jq '.[0].number // empty')
if [ -n "$open" ]; then
  gh issue comment "$open" --repo "$repo" --body "$body"
else
  gh issue create --repo "$repo" --title "Night CI" --label ready --body "$body"
fi
