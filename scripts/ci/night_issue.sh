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
#
# A job that was cancelled or timed out, or failed with no test failing in it
# and a setup step failing or the runner or the network named in its log
# (failure_summary.py infra), is no code's: it is listed apart, "Infrastructure,
# not code", with the step it ended in and its last log lines, and the night
# reruns it once (night_rerun.sh, from the ids this writes to INFRA_IDS). The
# rerun's attempt (GITHUB_RUN_ATTEMPT 2) comes back here and writes only
# whether each such job then passed.
#
# RECORD, a folder CI's cache keeps from night to night (night_watch.py):
# what the run ran on, against the last green night, a change said at the
# top of the issue; a cache prefix restored by no job two nights running,
# with the infrastructure; and the last green full night's test counts
# (COUNTS, ci.yml's tests-ran), which that job holds the next full run to.
set -euo pipefail
repo=$GITHUB_REPOSITORY
run=$GITHUB_RUN_ID
server=${GITHUB_SERVER_URL:-https://github.com}
summary="$(dirname "$0")/failure_summary.py"

post() { # BODY: a comment on the one open issue, or the issue itself
  local open
  open=$(gh issue list --repo "$repo" --state open --search 'in:title "Night CI"' --json number --jq '.[0].number // empty')
  if [ -n "$open" ]; then
    gh issue comment "$open" --repo "$repo" --body "$1"
  else
    gh issue create --repo "$repo" --title "Night CI" --label ready --body "$1"
  fi
}

# The watchdog's one comment an episode (ci_watchdog.py, ci-watchdog.yml):
# --post BODY writes it to the same issue, and nothing else runs.
[ "${1:-}" != --post ] || { post "$2" && exit 0; }

jobs=$(gh api "repos/$repo/actions/runs/$run/jobs?per_page=100" --paginate)
artifacts=$(gh api "repos/$repo/actions/runs/$run/artifacts?per_page=100" --jq '.artifacts[] | "\(.name)\t\(.id)"')
ref=$(gh api "repos/$repo/actions/runs/$run" --jq .head_branch)
infra_file=$(mktemp)
trap 'rm -f "$infra_file"' EXIT

# The night's one rerun (night_rerun.sh) has run: each job it reran, and whether it passed.
if [ "${GITHUB_RUN_ATTEMPT:-1}" -gt 1 ]; then
  again=$(jq -r '.jobs[] | select(.run_attempt > 1 and .name != "CI passed" and .name != "night-issue" and .conclusion != null) |
      "- \(.name): \(if .conclusion == "success" then "passed" else "failed again (\(.conclusion)), [its log](\(.html_url))" end)"' <<< "$jobs")
  [ -n "$again" ] || { echo "night: attempt ${GITHUB_RUN_ATTEMPT}, nothing rerun" && exit 0; }
  body="Night of $(date -u +%F), [run $run]($server/$repo/actions/runs/$run): the infrastructure failures above, rerun once (never again):"$'\n'"$again"
  [ -z "${DRY_RUN:-}" ] || { echo "$body" && exit 0; }
  post "$body"
  exit 0
fi

# Every finished job's log, once: the failures below quote theirs, and
# night_watch.py reads them all for the caches and what the run ran on.
logs=$(mktemp -d)
trap 'rm -rf "$infra_file" "$logs"' EXIT
jq -r '.jobs[] | select(.conclusion != null) | .id' <<< "$jobs" | while read -r id; do
  gh api "repos/$repo/actions/jobs/$id/logs" 2> /dev/null | cut -c30- | sed 's/\x1b\[[0-9;]*m//g' > "$logs/$id" || true
done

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
    set -- "ios-${device// /-}" "ios-failures-${device// /-}" ios-products.tgz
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

# Each job's last five nights before this one (ci.yml's dispatches on main),
# newest first, a red job's history beside it: one that has been red for a
# week reads apart from one red tonight (Mini1 read five runs by hand to
# see the iPad audit fail on its shard every night, 2026-12-01).
history=$(mktemp)
trap 'rm -rf "$infra_file" "$logs" "$history"' EXIT
gh api "repos/$repo/actions/workflows/ci.yml/runs?event=workflow_dispatch&branch=main&per_page=6" --jq ".workflow_runs[] | select(.id != $run) | .id" 2> /dev/null |
  sed -n 1,5p | while read -r past; do
  gh api "repos/$repo/actions/runs/$past/jobs?per_page=100" --paginate --jq '.jobs[] | "\(.name)\t\(.conclusion // "running")"' 2> /dev/null || true
done > "$history" || true
past_nights() { # NAME: its last nights' marks, ✓ passed, ✗ failed, · neither
  awk -F'\t' -v n="$1" '$1 == n { printf "%s ", ($2 == "success" ? "✓" : $2 == "failure" ? "✗" : "·") }' "$history"
}

# Each failed job with the lines its tool names the failure by, from its
# log: only the web's and the browser's turn a failure into an annotation,
# so the issue says why itself (proved on claude/canary, 2026-11-30: swift
# test's ✘, Surefire's <<< FAILURE!, nextest's FAILED and panicked, pytest's
# and vitest's FAILED and FAIL), and the seeds the shuffling runners print.
why='^(✘ Test .*(issue|failed after)|\s*✘ +[0-9]+ \[.*\(retry|\s+Error: |.*<<< FAILURE!|\s*test .* \.\.\. FAILED|.*panicked at|FAILED |\s*FAIL |.*> .*FAILED|::error|Expecting|E   |Test Case .* failed)'
seeds='Running tests with seed|--randomly-seed='
failed=$(jq -r '.jobs[] | select(.conclusion == "failure" or .conclusion == "cancelled" or .conclusion == "timed_out") | select(.name != "CI passed" and .name != "night-issue") |
    "\(.id)\t\(.name)\t\(.html_url)\t\(.conclusion)\t\([.steps[] | select(.conclusion == "failure" or .conclusion == "cancelled" or .conclusion == "timed_out")][0].name // "")"' <<< "$jobs" |
  while IFS=$'\t' read -r id name url conclusion step; do
    log=$(cat "$logs/$id" 2> /dev/null || true)
    lines=$(grep -E "$why" <<< "$log" | grep -v 'Process completed' || true)
    # The annotations' titles too: the gateway's, Android's and iOS's name
    # each test there; a browser shard's run summary its hard reds.
    notes=$(gh api "repos/$repo/check-runs/$id/annotations" --jq '.[] | "title: \(.title)\n\(.message)"' 2> /dev/null || true)
    tests=1
    { [ -n "$lines" ] || [ -n "$(python3 "$summary" reds <<< "$notes")" ]; } || tests=0
    reason=$(python3 "$summary" infra "$conclusion" "$step" "$tests" <<< "$log")
    if [ -n "$reason" ]; then
      {
        echo "- [ ] [$name]($url): $reason"
        echo "      Last log lines:"
        grep -v '^\s*$' <<< "$log" | tail -8 | cut -c1-240 | sed 's/^/      > /'
        # A cancelled job keeps no log: its last steps, as the run recorded them.
        [ -n "$log" ] || jq -r --argjson id "$id" '.jobs[] | select(.id == $id) | [.steps[] | select(.conclusion != "skipped")] | .[-4:][] |
          "      > (no log kept) step \(.number) \(.name): \(.conclusion // "running")"' <<< "$jobs"
        echo "      Rerun: once, by the night itself (the result follows as a comment); by hand, the run's \"Re-run failed jobs\"."
        printf '@@%s\n' "$id"
      } >> "$infra_file"
      continue
    fi
    echo "- [ ] [$name]($url)$(artifact_links "$name")"
    marks=$(past_nights "$name")
    [ -z "$marks" ] || echo "      The last nights, newest first: $marks"
    awk '!seen[$0]++' <<< "$lines" | sed -n 1,6p | cut -c1-240 | sed '/^$/d; s/^/      /'
    if [[ $name == "e2e ("* ]]; then
      clues=$(python3 "$summary" reds <<< "$notes" | awk -F'\t' '{ print "[" $1 "] › " $2 }')
    else
      clues=$(printf '%s\n%s\n%s' "$(grep -E "$seeds" <<< "$log" | sed -n 1,2p)" "$lines" "$notes")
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
# The infrastructure's jobs: their ids to the rerun (INFRA_IDS), the rest to the issue.
infra=$(grep -v '^@@' "$infra_file" || true)
[ -z "${INFRA_IDS:-}" ] || { grep '^@@' "$infra_file" | tr -d '@' > "$INFRA_IDS" || true; }
# Playwright's summary per shard: the lines under "N flaky".
flaky=$(jq -r '.jobs[] | select(.name | startswith("e2e (")) | .id' <<< "$jobs" | while read -r id; do
  gh api "repos/$repo/check-runs/$id/annotations" --jq '.[] | select(.title == "🎭 Playwright Run Summary") | .message' |
    awk '/^ *[0-9]+ flaky/ { on = 1; next } /^ *[0-9]+ [a-z]/ { on = 0 } on && /\[/ { sub(/^ +/, ""); print "- [ ] " $0 }'
done)

# The night's record (night_watch.py): the runner's changes since the last
# green night, and the caches missed two nights running.
top="" missed=""
if [ -n "${RECORD:-}" ]; then
  scan=$(mktemp) prev=$(mktemp -d)
  cat "$logs"/* 2> /dev/null | python3 "$(dirname "$0")/night_watch.py" scan > "$scan"
  cp -R "$RECORD"/. "$prev"/ 2> /dev/null || true
  green=1 full=1
  [ -z "$failed$infra" ] || green=0
  [[ ${NIGHT:-full} == full* ]] || full=0
  watch=$(python3 "$(dirname "$0")/night_watch.py" record "$prev" "$RECORD" "$scan" "${COUNTS:-}" "$green" "$full")
  top=$(sed -n 's/^top: /- /p' <<< "$watch")
  missed=$(sed -n 's/^infra: /- [ ] /p' <<< "$watch")
  infra+=${missed:+${infra:+$'\n'}$missed}
fi

# Pins with a newer version on the runner, which Renovate's dashboard cannot
# list (Xcode, its simulators, Google's emulator and images): each job's
# "Newer than the pin" warning, once.
newer=$(cat "$logs"/* 2> /dev/null | sed -n 's/.*Newer than the pin::\(.*\)$/- [ ] \1/p' | awk '!seen[$0]++')
[ -n "$failed$flaky$infra$top$newer" ] || { echo "night: green, nothing flaky" && exit 0; }
# Which night it was (ci.yml's changes job, night_base.sh): everything, or
# only what changed since the last green night.
kind=${NIGHT:-full}
[[ $kind != "changed since "* ]] || kind="only what changed since [${kind#changed since }]($server/$repo/compare/${kind#changed since }...${GITHUB_SHA:-HEAD})"
body="Night of $(date -u +%F) ($kind), [run $run]($server/$repo/actions/runs/$run). Each one's annotations on the run say why; fix the root cause, never a retry or a longer wait."
[ -z "$top" ] || body+=$'\n\n**The runner changed since the last green night** (a red that started tonight may be this)\n'"$top"
[ -z "$failed" ] || body+=$'\n\n**Failed**\n'"$failed"
[ -z "$infra" ] || body+=$'\n\n**Infrastructure, not code** (the runner or the network, not a test; rerun once)\n'"$infra"
[ -z "$flaky" ] || body+=$'\n\n**Flaky** (passed on a retry)\n'"$flaky"
[ -z "$newer" ] || body+=$'\n\n**Newer than the pin** (bump it in .tool-versions or ci.yml, with the names newest_simulator.py gives, and prove it on a dispatch)\n'"$newer"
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

post "$body"
