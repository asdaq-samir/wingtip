#!/usr/bin/env bash
# The newest stable Xcode in /Applications, printed as its DEVELOPER_DIR; in
# a GitHub job, also set for the job's later steps through $GITHUB_ENV. No
# version is pinned (the owner, 2026-12-01: no upkeep for versions), and the
# simulator follows the Xcode's own SDK (scripts/ci/ios_boot.sh), so a run's
# build and tests always match. Not the machine's default: GitHub's xcode-27
# image defaults to Xcode 27.1 and has no iOS 27.1 simulator, only 27.0 and
# 27.2 (run 46763129554). Betas and release candidates are skipped.
# repro-ios.sh checks the Mac's Xcode against a CI run's.
#
#   scripts/ci/select-xcode.sh                      in a workflow step
#   export DEVELOPER_DIR=$(scripts/ci/select-xcode.sh)   on the Mac
set -euo pipefail

best="" best_version=""
for app in /Applications/Xcode*.app; do
  [ -d "$app" ] || continue
  case "$app" in *[Bb]eta* | *_RC* | *Release_Candidate*) continue ;; esac
  version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist" 2> /dev/null) || continue
  if [ -z "$best" ] || [ "$(printf '%s\n%s\n' "$best_version" "$version" | sort -V | tail -1)" = "$version" ]; then
    best=$app best_version=$version
  fi
done
dir=${best:+$best/Contents/Developer}
dir=${dir:-$(xcode-select -p)}
[ -z "${GITHUB_ENV:-}" ] || echo "DEVELOPER_DIR=$dir" >> "$GITHUB_ENV"
DEVELOPER_DIR=$dir xcodebuild -version >&2
echo "$dir"
