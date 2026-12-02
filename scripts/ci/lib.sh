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

# Every download fails in a minute or two, named, where a stalled one held
# the job to its limit (docs/CI.md, "Hangs"; #642's Maven wrapper, 2026-11-30):
# wget (the Maven wrapper's) 30 s without a byte and three tries, git under
# 1 KB/s for a minute. ci.yml's env bounds npm and Maven's own downloads;
# pip, uv, cargo and Gradle time out by themselves (15 to 30 s, retried).
export WGETRC=${WGETRC:-$PWD/scripts/ci/wgetrc}
export GIT_HTTP_LOW_SPEED_LIMIT=${GIT_HTTP_LOW_SPEED_LIMIT:-1000} GIT_HTTP_LOW_SPEED_TIME=${GIT_HTTP_LOW_SPEED_TIME:-60}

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
    if curl -sf --max-time 5 "http://localhost:$1/" | grep '"warm":true' > /dev/null; then return 0; fi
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

# The command that reproduces a red check on the Mac: check.sh, the same
# scripts/ci/<area>.sh in Docker, held against the same BASE (every test when
# BASE is empty, as the night runs it). A Python service is python.sh's argument.
lib_area=$(basename "$0" .sh)
[ "$lib_area" != python ] || lib_area=${1:-python}
lib_area=${lib_area//_/-}
failed() { # STATUS COMMAND
  [[ " ${RUN_OK:-} " == *" $1 "* ]] || {
    echo "::error title=$(basename "$0")::$2 exited $1" >&2
    if [ -n "$BASE" ]; then
      echo "rerun on the Mac: BASE=$BASE scripts/dev/check.sh $lib_area" >&2
    else
      echo "rerun on the Mac: scripts/dev/check.sh --full $lib_area" >&2
    fi
  }
  return "$1"
}

# The phones' tests that ran, from their result bundle or xunit
# (tests_ran.py report KIND PATH... [--expect]): none with --expect is red.
# The other areas' JUnit is ci.yml's mikepenz/action-junit-report.
tests_ran() {
  echo "+ tests_ran $*" >&2
  [ -z "${DRY_RUN:-}" ] && command -v python3 > /dev/null || return 0
  python3 scripts/ci/tests_ran.py report "$@"
}
