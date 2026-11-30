#!/usr/bin/env bash
# The iPhone and iPad app's area (apps/ios): the Swift's layout, SwiftLint
# on what changed, the engine's XCFramework (kept by CI's cache), the
# project, one build-for-testing into DERIVED (cached), the string catalog
# and the licences, then the tests on the newest simulator of DEVICE
# (iPhone or iPad), booted in the background while the app builds. On a
# pull request, the tests the change reaches (test_reach.py): the unit
# tests, and a UI test class only when it or a screen file whose
# accessibility identifiers it asks for changed; Swift's format only when
# Swift changed. BASE empty: every test, as the night runs them.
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
{ [ -n "$BASE" ] && ! touches '\.swift$'; } || run scripts/dev/format.sh --check swift
run scripts/ci/phone_lint.sh ios ${BASE:+--base "$BASE"}
[ -d apps/ios/WingtipKit/Engine/apple ] || run env WINGTIP_ENGINE_SLICES=simulator engine/bindings/ffi/build-xcframework.sh
run xcodegen generate --spec apps/ios/project.yml --project apps/ios --quiet
# Inputs stamped by content, so a fresh checkout's mtimes do not rebuild DerivedData.
run python3 scripts/ci/content-mtimes.py apps/ios apps/web/src/lib/fixtures apps/web/src/lib/acs.json \
  services/planner/tests_wingtip/fixtures/native/phone

only=()
if [ -n "$BASE" ]; then
  for target in $(changed | python3 scripts/ci/test_reach.py ios); do only+=("-only-testing:$target"); done
fi
opts=(-project apps/ios/Wingtip.xcodeproj -scheme Wingtip -configuration Debug -derivedDataPath "$DERIVED"
  -destination "platform=iOS Simulator,id=$sim" CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=
  PROVISIONING_PROFILE_SPECIFIER= COMPILER_INDEX_STORE_ENABLE=NO WINGTIP_HOST="$host"
  # Every target's words for the catalog, WingtipKit's too: project.yml's
  # setting reaches the app's targets, not the package's (2026-11-30: its 111
  # moved strings were missing, and the catalog check failed every iOS job).
  SWIFT_EMIT_LOC_STRINGS=YES
  WINGTIP_BUNDLE_ID="${WINGTIP_BUNDLE_ID:-app.wingtipmaps.ios}")
[ -n "${DRY_RUN:-}" ] || xcrun simctl bootstatus "$sim" -b > /dev/null 2>&1 &
boot=$!
run xcodebuild -quiet "${opts[@]}" build-for-testing
# The catalog's and the licences' checks report and the tests still run: a
# stale catalog once stopped the job before any of its 900 tests (2026-11-30).
stale=0
run scripts/build/ios-strings.sh --check --derived-data "$DERIVED" || stale=1
run scripts/build/licences.sh ios --check "$DERIVED/SourcePackages" || stale=1
rm -rf "$OUT/Wingtip.xcresult"
wait "$boot" || true
# A red run keeps the tests as built, for scripts/dev/repro-ios.sh to run
# one on the Mac without building: the .xctestrun and the simulator's
# products, zipped with their links and modes (an artifact keeps neither),
# leaving out what only a build reads (modules, objects, static libraries,
# dSYMs). ci.yml uploads it beside the result bundle.
keep_products() {
  local zip=$OUT/ios-products.zip
  rm -f "$zip"
  (cd "$DERIVED/Build/Products" && zip -qry "$zip" ./*.xctestrun Debug-iphonesimulator \
    -x '*.swiftmodule/*' '*.swiftdoc' '*.swiftinterface' '*.abi.json' '*.o' '*.a' '*.dSYM/*') || return 0
  echo "ios.sh: products $(du -sh "$DERIVED/Build/Products" | cut -f1), kept as $(du -h "$zip" | cut -f1)"
}
# A red run names each failed test and why, from the result bundle: the
# night's log said only the test's name (2026-11-29).
# The night's every test over two clones of the simulator at once, about
# half the time on the runner's cores (the owner, 2026-11-30: "make all the
# work faster"); a pull request's few run on the one simulator.
parallel=()
[ -n "$BASE" ] || parallel=(-parallel-testing-enabled YES -parallel-testing-worker-count 2)
run xcodebuild -quiet "${opts[@]}" ${parallel[@]+"${parallel[@]}"} -resultBundlePath "$OUT/Wingtip.xcresult" ${only[@]+"${only[@]}"} test-without-building || {
  xcrun xcresulttool get test-results summary --path "$OUT/Wingtip.xcresult" --format json |
    python3 -c 'import json, sys
for f in json.load(sys.stdin).get("testFailures", []): print("::error title=" + f["testName"] + "::" + f["failureText"].replace("\n", " "))'
  keep_products
  exit 1
}
exit "$stale"
