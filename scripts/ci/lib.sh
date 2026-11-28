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

# The paths the change touches, one a line; nothing when BASE is empty.
changed() {
  if [ -n "${CHANGED:-}" ]; then
    cat "$CHANGED"
  elif [ -n "$BASE" ]; then
    git diff --name-only "$BASE"...HEAD
  fi
}

# Whether a changed path matches the extended regex $1.
touches() { changed | grep -qE "$1"; }

# Each command echoed before it runs; in a dry run, only echoed.
run() {
  echo "+ $*" >&2
  [ -n "${DRY_RUN:-}" ] || "$@"
}
run_in() {
  local dir=$1
  shift
  echo "+ (in $dir) $*" >&2
  [ -n "${DRY_RUN:-}" ] || (cd "$dir" && "$@")
}
