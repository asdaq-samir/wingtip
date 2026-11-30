#!/usr/bin/env bash
# The night's tidy of the Actions caches, against GitHub's 10 GB a
# repository (least recently used evicted first, main's among them): on
# main, every entry but the newest of each kind (its key less the last
# "-" part: the commit's, the run's, the week's or the inputs' hash, and
# its paths' version), and every other ref's entry not used for a day,
# which only that ref could read. sccache's are left alone (one a compiled
# file, small). The largest first, at most 30 a night, ten seconds apart
# (the owner's rule for GitHub writes). DRY_RUN=1 lists them. Needs GH_TOKEN
# with actions: write.
set -euo pipefail
repo=${GITHUB_REPOSITORY:?owner/repo}
day=$(($(date -u +%s) - 86400))
gh api --paginate "repos/$repo/actions/caches?per_page=100" --jq '.actions_caches[]' |
  jq -rs --argjson day "$day" '
    map(select(.key | startswith("sccache") | not)) as $all
    | ($all | map(select(.ref == "refs/heads/main"))
        | group_by([(.key | sub("-[^-]+$"; "")), .version])
        | map(sort_by(.created_at) | reverse | .[1:]) | add // []) as $old
    | ($all | map(select(.ref != "refs/heads/main" and (.last_accessed_at | sub("\\.[0-9]+"; "") | fromdateiso8601) < $day))) as $stale
    | ($old + $stale) | sort_by(-.size_in_bytes) | .[:30][]
    | "\(.id)\t\(.size_in_bytes)\t\(.ref)\t\(.key)"' > "${RUNNER_TEMP:-/tmp}/prune.tsv"
total=0
while IFS=$'\t' read -r id size ref key; do
  echo "cache_prune: $key ($ref, $((size / 1000000)) MB)"
  total=$((total + size))
  [ -n "${DRY_RUN:-}" ] || { gh api -X DELETE "repos/$repo/actions/caches/$id" > /dev/null && sleep 10; }
done < "${RUNNER_TEMP:-/tmp}/prune.tsv"
echo "cache_prune: $((total / 1000000)) MB ${DRY_RUN:+would be }freed"
