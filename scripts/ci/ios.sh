#!/usr/bin/env bash
# The iPhone and iPad app's area (apps/ios): the Swift's layout, SwiftLint
# on what changed, the engine's XCFramework (kept by CI's cache), the
# project, one build-for-testing into DERIVED (cached), the string catalog
# and the licences, then the tests on the newest simulator of DEVICE
# (iPhone or iPad), booted in the background while the rest runs. Xcode's
# compilation cache sits in DERIVED, so CI's cache of it keeps both. On a
# pull request, the tests the change reaches: the test classes it touched,
# the unit tests when anything but a UI test changed, and the card smoke
# when the app's own code or project did; Swift's format only when Swift
# changed. BASE empty: every test.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
DEVICE=${DEVICE:-iPhone}
DERIVED=${DERIVED:-${RUNNER_TEMP:-/tmp}/derived}
OUT=${RUNNER_TEMP:-/tmp}
if [ -z "${DRY_RUN:-}" ]; then
  DEVELOPER_DIR=$(scripts/ci/select-xcode.sh) && export DEVELOPER_DIR
fi
host=$(python3 -c "from urllib.parse import urlparse; print(urlparse('${WINGTIP_URL:-https://wingtipmaps.app/app/plan}').hostname)")

sim=$(xcrun simctl list devices available -j 2> /dev/null | python3 scripts/dev/newest_simulator.py "$DEVICE" || true)
[ -n "$sim" ] || [ -n "${DRY_RUN:-}" ] || { echo "ios.sh: no $DEVICE simulator" >&2 && exit 1; }
[ -n "${DRY_RUN:-}" ] || xcrun simctl bootstatus "$sim" -b > /dev/null 2>&1 &
boot=$!

{ [ -n "$BASE" ] && ! touches '\.swift$'; } || run scripts/dev/format.sh --check swift
run scripts/ci/phone_lint.sh ios ${BASE:+--base "$BASE"}
[ -d apps/ios/Frameworks/WingtipEngine ] || run env WINGTIP_ENGINE_SLICES=simulator engine/bindings/ffi/build-xcframework.sh
run xcodegen generate --spec apps/ios/project.yml --project apps/ios --quiet
# Inputs stamped by content, so a fresh checkout's mtimes do not rebuild DerivedData.
run python3 scripts/ci/content-mtimes.py apps/ios apps/web/src/lib/fixtures apps/web/src/lib/acs.json \
  services/planner/tests_wingtip/fixtures/native/phone

only=()
if [ -n "$BASE" ]; then
  mine=$(changed | grep '^apps/ios/' || true)
  for class in $(echo "$mine" | sed -nE 's#^apps/ios/(Wingtip(UI)?Tests)/([A-Za-z0-9]+Tests)\.swift$#\1/\3#p'); do
    only+=("-only-testing:$class")
  done
  ! changed | grep -qvE '^apps/ios/Wingtip(UI)?Tests/' || only+=(-only-testing:WingtipTests)
  ! echo "$mine" | grep -qE '^apps/ios/(Wingtip|WingtipAPI)/|^apps/ios/project\.yml$' || only+=(-only-testing:WingtipUITests/CardSmokeTests)
fi
opts=(-project apps/ios/Wingtip.xcodeproj -scheme Wingtip -configuration Debug -derivedDataPath "$DERIVED"
  -destination "platform=iOS Simulator,id=$sim" CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=
  PROVISIONING_PROFILE_SPECIFIER= COMPILER_INDEX_STORE_ENABLE=NO WINGTIP_HOST="$host"
  COMPILATION_CACHE_ENABLE_CACHING=YES COMPILATION_CACHE_CAS_PATH="$DERIVED/CompilationCache.noindex"
  WINGTIP_BUNDLE_ID="${WINGTIP_BUNDLE_ID:-app.wingtipmaps.ios}")
run xcodebuild -quiet "${opts[@]}" build-for-testing
run scripts/build/ios-strings.sh --check --derived-data "$DERIVED"
run scripts/build/licences.sh ios --check "$DERIVED/SourcePackages"
rm -rf "$OUT/Wingtip.xcresult"
wait "$boot" || true
run xcodebuild -quiet "${opts[@]}" -resultBundlePath "$OUT/Wingtip.xcresult" ${only[@]+"${only[@]}"} test-without-building
