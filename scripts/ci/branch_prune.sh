#!/usr/bin/env bash
# Every claude/ branch already merged into main is deleted, each night, by
# the workflow's own token (ci.yml's branch-prune; the owner, 2026-11-30: "Each
# branch that's merged to main should be deleted"). GitHub deletes a pull
# request's branch at its merge; this takes the rest: proofs dispatched on
# a branch of their own, merge branches, a session's leftovers. A branch
# with an open pull request, or one commit main lacks, is kept. One delete
# at a time, two seconds apart, at most 40 a night: GitHub's writes gently.
set -euo pipefail
repo=${GITHUB_REPOSITORY:?}
open=$(gh api "repos/$repo/pulls?state=open&per_page=100" --jq '.[].head.ref')
gone=0
while read -r branch; do
  [ -n "$branch" ] || continue
  grep -qxF "$branch" <<< "$open" && { echo "kept $branch: an open pull request"; continue; }
  ahead=$(gh api "repos/$repo/compare/main...$branch" --jq .ahead_by 2> /dev/null || echo unknown)
  [ "$ahead" = 0 ] || { echo "kept $branch: $ahead commit(s) main lacks"; continue; }
  gh api -X DELETE "repos/$repo/git/refs/heads/$branch" > /dev/null && echo "deleted $branch (merged into main)"
  gone=$((gone + 1))
  [ "$gone" -lt 40 ] || { echo "branch_prune.sh: 40 deleted, the rest tomorrow"; break; }
  sleep 2
done < <(gh api "repos/$repo/branches?per_page=100" --paginate --jq '.[].name | select(startswith("claude/"))')
echo "branch_prune.sh: $gone merged branch(es) deleted"
