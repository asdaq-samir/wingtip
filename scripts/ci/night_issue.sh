#!/usr/bin/env bash
# The night's one issue (ci.yml's night-issue, a full run on main): which jobs
# failed, what passed only on a retry, and which night it was (NIGHT: "full:
# <why>" or "changed since <sha>"), as one checklist in the one open issue
# "Night CI", labelled ready; a green night with nothing flaky writes nothing.
# A flaky test is a failure that hides (the owner, 2026-11-30): it is listed
# every night it retries, and one listed twice is fixed as a red one. One
# write a night. DRY_RUN=1 prints the body and writes nothing.
#
# The jobs and their conclusions are GitHub's own (`gh run view --json
# jobs`); the failed tests are named by each job's annotations
# (mikepenz/action-junit-report, Playwright's github reporter). Each job
# links its artifacts (a browser shard's traces and HARs, the iOS result
# bundle, Android's reports) and says how to rerun it on the Mac (lib.sh's
# red check prints the same line); a red browser test also says how the
# night's own reruns of it went (ci.yml's e2e-again: VERDICTS).
set -euo pipefail
repo=$GITHUB_REPOSITORY
run=$GITHUB_RUN_ID
server=${GITHUB_SERVER_URL:-https://github.com}
summary="$(dirname "$0")/failure_summary.py"

jobs=$(gh run view "$run" --repo "$repo" --json jobs --jq .jobs)
artifacts=$(gh api "repos/$repo/actions/runs/$run/artifacts?per_page=100" --jq '.artifacts[] | "\(.name)\t\(.id)"')

# The artifacts a job uploads (ci.yml), linked: by a name, or a name's start.
artifact_links() {
  local name=$1 shard device
  if [[ $name == "e2e ("* ]]; then
    shard=${name#e2e \(}
    set -- "playwright-$((${shard%%/*} - 1))" "page-*-$((${shard%%/*} - 1))"
  elif [[ $name == "ios ("* ]]; then
    device=${name#ios \(}
    device=${device%\)}
    set -- "ios-${device// /-}" ios-products.tgz
  elif [[ $name == android* ]]; then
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

failed=$(jq -r '.[] | select(.conclusion == "failure" or .conclusion == "cancelled" or .conclusion == "timedOut") | select(.name != "CI passed" and .name != "night-issue") |
    "\(.databaseId)\t\(.name)\t\(.url)\t\(.conclusion)\t\([.steps[] | select(.conclusion == "failure" or .conclusion == "cancelled")][0].name // "")"' <<< "$jobs" |
  while IFS=$'\t' read -r id name url conclusion step; do
    echo "- [ ] [$name]($url): $conclusion in \"$step\"$(artifact_links "$name")"
    if [[ $name == "e2e ("* ]]; then
      notes=$(gh api "repos/$repo/check-runs/$id/annotations" --jq '.[] | "title: \(.title)\n\(.message)"' 2> /dev/null || true)
      python3 "$summary" reds <<< "$notes" | while IFS=$'\t' read -r project test; do
        verdict=$(awk -F'\t' -v p="$project" -v t="$test" '$1 == p && $2 == t { print $3 }' <<< "${VERDICTS:-}")
        echo "      - [$project] › $test, rerun alone: ${verdict:-not rerun}"
      done
    fi
  done)
# Playwright's summary per shard: the lines under "N flaky".
flaky=$(jq -r '.[] | select(.name | startswith("e2e (")) | .databaseId' <<< "$jobs" | while read -r id; do
  gh api "repos/$repo/check-runs/$id/annotations" --jq '.[] | select(.title == "🎭 Playwright Run Summary") | .message' |
    awk '/^ *[0-9]+ flaky/ { on = 1; next } /^ *[0-9]+ [a-z]/ { on = 0 } on && /\[/ { sub(/^ +/, ""); print "- [ ] " $0 }'
done)

[ -n "$failed$flaky" ] || { echo "night: green, nothing flaky" && exit 0; }
# Which night it was (ci.yml's changes job, night_base.sh): everything, or
# only what changed since the last green night.
kind=${NIGHT:-full}
[[ $kind != "changed since "* ]] || kind="only what changed since [${kind#changed since }]($server/$repo/compare/${kind#changed since }...${GITHUB_SHA:-HEAD})"
body="Night of $(date -u +%F) ($kind), [run $run]($server/$repo/actions/runs/$run). Each job's annotations name its failed tests and its log ends with the command that reruns it on the Mac; fix the root cause, never a retry or a longer wait."
[ -z "$failed" ] || body+=$'\n\n**Failed**\n'"$failed"
[ -z "$flaky" ] || body+=$'\n\n**Flaky** (passed on a retry)\n'"$flaky"
# What the run ran on, as its jobs reported it (ci.yml passes their outputs).
registry="ghcr.io/$repo"
ran=$(
  [ -z "${KEYS:-}" ] || for k in $KEYS; do [ "${k%%:*}" = page ] || echo "- ${k%%:*}: \`$registry/${k%%:*}:e2e-${k#*:}\`"; done
  [ -z "${KEYS:-}" ] || echo "- page: key \`$(tr ' ' '\n' <<< "$KEYS" | sed -n 's/^page://p')\`"
  pw=${PLAYWRIGHT_IMAGE:-$(scripts/ci/playwright_image.sh 2> /dev/null || true)}
  [ -z "$pw" ] || echo "- Playwright: \`$pw\`${BROWSERS:+, $BROWSERS}"
  [ -z "${CYCLE:-}" ] || echo "- FAA chart cycle: $CYCLE; the planner's data: cache \`${DATA_KEY:-?}\`"
  [ -z "${XCODE:-}" ] || echo "- iOS: $XCODE, simulator $RUNTIME${NEWER_IOS:+; newer on this Xcode: $NEWER_IOS (scripts/ci/ios_boot.sh)}"
  # The devices are fixed (a picker broke once); a newer one is said, not taken.
  newest=$(timeout 60 "${ANDROID_HOME:-/nonexistent}/cmdline-tools/latest/bin/sdkmanager" --list 2> /dev/null |
    sed -n 's/^ *system-images;android-\([0-9]*\);default;x86_64 .*/\1/p' | sort -n | tail -1 || true)
  [ -z "${ANDROID_API:-}" ] || echo "- Android: emulator API $ANDROID_API$([ "${newest:-0}" -le "$ANDROID_API" ] || echo "; newer: API $newest (ANDROID_API in ci.yml)")"
)
[ -z "$ran" ] || body+=$'\n\n**Ran on**\n'"$ran"
[ -z "${DRY_RUN:-}" ] || { echo "$body" && exit 0; }

open=$(gh issue list --repo "$repo" --state open --search 'in:title "Night CI"' --json number --jq '.[0].number // empty')
if [ -n "$open" ]; then
  gh issue comment "$open" --repo "$repo" --body "$body"
else
  gh issue create --repo "$repo" --title "Night CI" --label ready --body "$body"
fi
