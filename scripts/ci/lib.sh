# Sourced by each area script (scripts/ci/<area>.sh; decision 0068), which
# CI and the Mac both run. BASE is the commit the change is held against
# (origin/main on a pull request); empty, the area runs in full, as the night
# does. CHANGED names a file of paths to use instead of git's, and DRY_RUN=1
# prints each command instead of running it: together, a dry run of an
# area's selection on a sample diff.
# shellcheck shell=bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
BASE=${BASE:-}
PATH=$PATH:$HOME/.cargo/bin:$HOME/.local/bin

# Whether BASE and HEAD share history here. A reached night's BASE is the
# last green night's commit (night_base.sh), older than CI's two-deep
# checkout: it is fetched, then the history back to its date, once, so
# `BASE...HEAD` and every tool given BASE see it.
have_base() {
  git merge-base "$BASE" HEAD > /dev/null 2>&1 && return 0
  git fetch -q --no-tags --depth=1 origin "$BASE" 2> /dev/null || git fetch -q --no-tags --depth=1 origin "$BASE" || return 1
  git fetch -q --no-tags --shallow-since="$(git show -s --format=%cI "$BASE")" origin "$(git rev-parse HEAD)" 2> /dev/null || return 1
  git merge-base "$BASE" HEAD > /dev/null 2>&1
}
if [ -n "$BASE" ] && [ -z "${CHANGED:-}" ] && ! have_base; then
  echo "lib.sh: $BASE is not in this checkout's history; everything runs" >&2
  BASE=
fi

# The paths the change touches, one a line; nothing when BASE is empty.
changed() {
  if [ -n "${CHANGED:-}" ]; then
    cat "$CHANGED"
  elif [ -n "$BASE" ]; then
    git diff --name-only "$BASE"...HEAD
  fi
}

# Whether a changed path matches the extended regex $1. Not `changed | grep -q`:
# under pipefail grep's early exit can kill git diff (SIGPIPE) on a long diff,
# and the pipeline says no match where there was one (pipe_lint.py).
touches() { grep -qE "$1" < <(changed); }

# Whether the planner on localhost:$1 says it is warm within $2 seconds,
# asked once a second (e2e.sh's stack and scripts/dev/ci-stack.sh's).
planner_warm() {
  local _
  for _ in $(seq "$2"); do
    if curl -sf "http://localhost:$1/" | grep '"warm":true' > /dev/null; then return 0; fi
    sleep 1
  done
  return 1
}

# Each command echoed before it runs; in a dry run, only echoed. One that
# fails says so, named, so a red check never ends with no reason (a tool
# that exits 1 and prints nothing); RUN_OK lists exit codes that are a pass
# (pytest's 5, no test selected).
run() {
  echo "+ $*" >&2
  [ -z "${DRY_RUN:-}" ] || return 0
  "$@" || failed $? "$*"
}
run_in() {
  local dir=$1
  shift
  echo "+ (in $dir) $*" >&2
  [ -z "${DRY_RUN:-}" ] || return 0
  (cd "$dir" && "$@") || failed $? "(in $dir) $*"
}
failed() { # STATUS COMMAND
  [[ " ${RUN_OK:-} " == *" $1 "* ]] || echo "::error title=$(basename "$0")::$2 exited $1" >&2
  return "$1"
}

# How many tests ran, from the tool's report (tests_ran.py report KIND
# PATH... [--expect]): a notice ci.yml's tests-ran job adds up, and with
# --expect none is red. Where there is no Python (the Mac's Java image), skipped.
tests_ran() {
  echo "+ tests_ran $*" >&2
  [ -z "${DRY_RUN:-}" ] && command -v python3 > /dev/null || return 0
  python3 scripts/ci/tests_ran.py report "$@"
}

# The weekly canary (canary.yml, ci.yml's `canary` input): this area's one
# failure, planted in this checkout alone, which its checks must turn red.
[ -z "${CANARY:-}" ] || scripts/ci/canary.sh plant "$(basename "$0")" "${1:-}"
