#!/usr/bin/env bash
# The machine's default Xcode, printed as its DEVELOPER_DIR; in a GitHub
# job, also set for the job's later steps through $GITHUB_ENV. No version
# is pinned (the owner, 2026-12-01: no upkeep for versions): GitHub's
# runner image defaults to its newest stable Xcode, the Mac to its App
# Store one, and the simulator follows the Xcode's own SDK
# (scripts/dev/simulator.py), so a run's build and tests always match.
# repro-ios.sh checks the Mac's Xcode against a CI run's.
#
#   scripts/ci/select-xcode.sh                      in a workflow step
#   export DEVELOPER_DIR=$(scripts/ci/select-xcode.sh)   on the Mac
set -euo pipefail

dir=$(xcode-select -p)
[ -z "${GITHUB_ENV:-}" ] || echo "DEVELOPER_DIR=$dir" >> "$GITHUB_ENV"
DEVELOPER_DIR=$dir xcodebuild -version >&2
echo "$dir"
