#!/usr/bin/env bash
# What the night holds its change against (ci.yml's `changes` job; docs/CI.md,
# "The night"): the commit of the newest green night on main, so each area
# runs only if the commits since reach it, and within it only the tests they
# reach, as a pull request does. Everything runs instead on a Sunday (UTC),
# when no night has passed yet, when the last green full night is over seven
# days old, or when CI itself changed since (the workflows, scripts/ci's code, the
# areas, the toolchain, the services' shared base image). Prints `base=` (empty
# for everything) and `night=`, the kind the night issue and the night-issue
# job's name say: "changed since <sha>" or "full: <why>".
#
# A green night is a successful workflow_dispatch or schedule run of ci.yml on
# main whose night-issue job ran: "night (full …)" or the older "night-issue"
# is a full one, "night (changed since …)" a reached one.
#   REACH=true GITHUB_REPOSITORY=o/r scripts/ci/night_base.sh
#   GH_API=/path/to/gh-api-like  answers `GH_API <path>` with the JSON (the Mac)
#   TODAY=7                      the day of the week, 1-7 (7 is Sunday)
#   SINCE=<sha>                  held against that commit, no full-run rule
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
repo=${GITHUB_REPOSITORY:?owner/repo}
api() { if [ -n "${GH_API:-}" ]; then "$GH_API" "$1"; else gh api "repos/$repo/$1"; fi; }
say() { echo "base=$1" && echo "night=$2" && exit 0; }

# A commit asked for by hand (ci.yml's `since`, a full sha): held against
# it, as asked. Such a night is never read back as green, since what came
# before that commit may not have been.
if [ -n "${SINCE:-}" ]; then
  BASE=$SINCE
  have_base || say "" "full: $SINCE could not be fetched"
  say "$BASE" "asked since ${BASE:0:9}"
fi
[ "${REACH:-}" = true ] || say "" "full: asked for in full"
[ "${TODAY:-$(date -u +%u)}" != 7 ] || say "" "full: weekly (Sunday)"

# The green runs, newest first, then each one's night job: the newest green
# night of either kind and the newest full one. 20 runs at most.
runs=$(for event in workflow_dispatch schedule; do
  api "actions/workflows/ci.yml/runs?branch=main&event=$event&status=success&per_page=10" |
    jq -r '.workflow_runs[] | "\(.created_at)\t\(.id)\t\(.head_sha)"'
done | sort -r)
green="" full_at=""
while IFS=$'\t' read -r at id sha; do
  [ -n "$id" ] || continue
  job=$(api "actions/runs/$id/jobs?filter=latest&per_page=100" |
    jq -r '[.jobs[] | select((.name | test("^night(-issue| \\((full|changed))")) and .conclusion == "success") | .name][0] // empty')
  [ -n "$job" ] || continue
  [ -n "$green" ] || green=$sha
  if [[ $job == night-issue || $job == "night (full"* ]]; then
    full_at=$at
    break
  fi
done <<< "$runs"

[ -n "$green" ] || say "" "full: no green night yet"
[ -n "$full_at" ] || say "" "full: no green full night in the last runs"
age=$((($(date -u +%s) - $(date -u -d "$full_at" +%s 2> /dev/null || date -ju -f %Y-%m-%dT%H:%M:%SZ "$full_at" +%s)) / 86400))
[ "$age" -lt 7 ] || say "" "full: the last green full night is $age days old"
BASE=$green
have_base || say "" "full: ${green:0:9} could not be fetched"
if touches '^(\.github/|scripts/ci/[^/]*\.(sh|py)$|scripts/areas\.|\.tool-versions$|services/Dockerfile\.base$|engine/rust-toolchain\.toml$)'; then
  say "" "full: CI changed since ${green:0:9}"
fi
say "$green" "changed since ${green:0:9}"
