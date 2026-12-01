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
  watched "$@" || failed $? "$*"
}
run_in() {
  local dir=$1
  shift
  echo "+ (in $dir) $*" >&2
  [ -z "${DRY_RUN:-}" ] || return 0
  (cd "$dir" && watched "$@") || failed $? "(in $dir) $*"
}

# STALL_MINUTES set, a command whose output and STALL_DIR (its result
# folder, if named) both stay the same size that long is hung: what its
# processes are doing is printed (macOS's `sample`, Linux's /proc) and it is
# stopped, named (docs/CI.md, "Hangs"). For the tools that go quiet for
# minutes on end, Gradle and xcodebuild -quiet; unset, the command just runs.
watched() {
  [ -n "${STALL_MINUTES:-}" ] || { "$@"; return; }
  local out flag pid status=0
  out=$(mktemp) flag=$(mktemp -u)
  "$@" > >(tee "$out") 2>&1 &
  pid=$!
  stall_watch "$pid" "$out" "$flag" "$*" &
  wait "$pid" || status=$?
  descendants "$!" | xargs kill 2> /dev/null || true
  rm -f "$out"
  if [ -f "$flag" ]; then
    rm -f "$flag"
    return 124
  fi
  return "$status"
}
stall_watch() { # PID OUTPUT FLAG COMMAND
  local size last="" still=0 p
  while kill -0 "$1" 2> /dev/null; do
    sleep "${STALL_POLL:-30}" > /dev/null 2>&1
    size="$(wc -c < "$2") $( [ -z "${STALL_DIR:-}" ] || du -sk "$STALL_DIR" 2> /dev/null)"
    if [ "$size" = "$last" ]; then still=$((still + ${STALL_POLL:-30})); else still=0 last=$size; fi
    [ "$still" -ge $((STALL_MINUTES * 60)) ] || continue
    echo "::error title=$(basename "$0")::$4 stalled, no output for $STALL_MINUTES min; what it was doing:" >&2
    for p in $(descendants "$1" | sed -n 1,6p); do
      ps -o pid=,stat=,etime=,command= -p "$p" | cut -c1-200 >&2 || true
      if [ -r "/proc/$p/wchan" ]; then
        echo "  waiting in $(cat "/proc/$p/wchan"); $(grep -E '^State' "/proc/$p/status")" >&2
      elif command -v sample > /dev/null; then
        sample "$p" 1 2> /dev/null | grep -E '^ +[0-9]+ ' | sed -n 1,15p >&2 || true
      fi
    done
    touch "$3"
    descendants "$1" | xargs kill 2> /dev/null || true
    return 0
  done
}
descendants() { # PID: it and every process under it, deepest last
  local c
  echo "$1"
  for c in $(pgrep -P "$1" 2> /dev/null); do descendants "$c"; done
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
