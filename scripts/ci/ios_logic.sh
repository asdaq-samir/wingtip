#!/usr/bin/env bash
# The iPhone's logic on Linux (apps/ios/WingtipKit; docs/NATIVE.md,
# "WingtipKit"): the engine built as a Linux library for the package's
# binding (engine/bindings/ffi/build-linux.sh, kept by CI's cache and the
# Mac's engine store), then `swift test`, the view models' and their
# logic's tests, in seconds where the app's build and simulator take a
# runner of their own at night (ios.sh). Swift is .tool-versions' (the
# swift image); where this shell has none (the Mac, CI's runner), the
# package is tested in that image, its .build in a volume or $SWIFT_BUILD.
# TESTS (a dispatch's `tests`, ios: WingtipKit's classes, from rerun.py):
# those alone (swift test --filter).
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
run engine/bindings/ffi/build-linux.sh
kit=apps/ios/WingtipKit
# swift test's xunit reports (XCTest's, and Swift Testing's beside it), in
# the package's .xunit, which git ignores: ci.yml's action-junit-report reads
# them, and a run that reported no test is red there.
# In CI, the package's inputs stamped by content, so a .build restored from
# main's cache recompiles what changed, not the whole fresh checkout.
[ -z "${CI:-}" ] || run python3 scripts/ci/content-mtimes.py "$kit"/Package.* "$kit/Sources" "$kit/Tests" "$kit/API" "$kit/Recorded" "$kit/Engine/linux"
rm -rf "$kit/.xunit"
mkdir -p "$kit/.xunit"
filter=()
[ -z "${TESTS:-}" ] || filter=(--filter "$(tr ' ' '|' <<< "$TESTS")")
if command -v swift > /dev/null && [ "$(uname -s)" = Linux ]; then
  run_in "$kit" swift test --parallel --xunit-output .xunit/tests.xml ${filter[@]+"${filter[@]}"}
else
  image="swift:$(scripts/build/toolchain.sh get swift)-noble"
  build=${SWIFT_BUILD:-wingtipkit-build}
  case "$build" in /*) mkdir -p "$build" ;; esac
  run docker run --rm -v "$PWD/$kit:/w" -v "$build:/w/.build" -w /w "$image" swift test --parallel --xunit-output .xunit/tests.xml ${filter[@]+"${filter[@]}"}
fi
