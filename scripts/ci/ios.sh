#!/usr/bin/env bash
# The iPhone and iPad app's area (apps/ios), built once and its tests split
# into shards (docs/CI.md, "iOS"): the Swift's layout, SwiftLint, the
# engine's XCFramework (kept by CI's cache), the project, one
# build-for-testing into DERIVED (cached), the string catalog and the
# licences, then the tests planned into shards of about equal time
# (ios_shards.py: every test on the iPhone, the ones marked @ipad on the
# iPad). With BASE (a night since the last green one), the tests the
# change reaches (ios_shards.py reach); BASE empty, every test. On CI
# the products are tarred for ci.yml's ios-test jobs (IOS_SPLIT=1) and the
# plan is $OUT/ios-shards.json; on the Mac each device's tests then run
# here, one shard after the other (ios_test.sh).
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
DERIVED=${DERIVED:-${RUNNER_TEMP:-/tmp}/derived}
OUT=${RUNNER_TEMP:-/tmp}
# The shards each device's tests are split into: CI's five macOS runners at
# once (GitHub's limit for this account) are the iPhone's three and the
# iPad's two, all started together once the build is done, or at once when
# a green run's products are reused (docs/CI.md).
IPHONE_SHARDS=${IPHONE_SHARDS:-3}
IPAD_SHARDS=${IPAD_SHARDS:-2}
# The plan: each device's shards, from the tests reached (BASE set) or
# every test (BASE empty), in $OUT/ios-shards.json. Python alone, so CI's
# ios-plan job makes it on Linux before any macOS runner starts
# (`ios.sh plan`), and the shards read theirs from it.
plan() {
  local reached=()
  # A dispatch's `tests` (ios:, rerun.py): those classes alone, "CardRuleTests
  # WingtipTests/AIFeaturesTests" or WingtipTests, each device's that it has,
  # so a red iOS test is rerun on CI in minutes, not with the whole suite.
  if [ -n "${TESTS:-}" ]; then
    for t in $TESTS; do case $t in */*) echo "$t" ;; WingtipTests) echo "$t" ;; *) echo "WingtipUITests/$t" ;; esac; done > "$OUT/ios-reached.txt"
    reached=("$OUT/ios-reached.txt")
  elif [ -n "$BASE" ]; then
    changed | python3 scripts/ci/ios_shards.py reach > "$OUT/ios-reached.txt"
    reached=("$OUT/ios-reached.txt")
  fi
  python3 - "$OUT/ios-shards.json" "$IPHONE_SHARDS" "$IPAD_SHARDS" ${reached[@]+"${reached[@]}"} << 'EOF'
import json, subprocess, sys
out, counts, reached = sys.argv[1], {"iPhone": sys.argv[2], "iPad": sys.argv[3]}, sys.argv[4:]
plan = {d: json.loads(subprocess.run([sys.executable, "scripts/ci/ios_shards.py", "plan", d, n, *reached],
                                     check=True, capture_output=True, text=True).stdout) for d, n in counts.items()}
json.dump(plan, open(out, "w"), indent=1)
for d, shards in plan.items():
    for i, s in enumerate(shards, 1):
        print(f"ios.sh: {d} shard {i}: {' '.join(s)}")
EOF
}
if [ "${1:-}" = plan ]; then
  plan
  exit 0
fi
if [ -z "${DRY_RUN:-}" ]; then
  DEVELOPER_DIR=$(scripts/ci/select-xcode.sh) && export DEVELOPER_DIR
fi
host=$(python3 -c "from urllib.parse import urlparse; print(urlparse('${WINGTIP_URL:-https://wingtipmaps.app/app/plan}').hostname)")

{ [ -n "$BASE" ] && ! touches '\.swift$'; } || run scripts/dev/format.sh --check swift
# SwiftLint as it comes (apps/ios/.swiftlint.yml, mise's install at .tool-versions'
# version), skipped with mise's install of it when no Swift or its config changed.
{ [ -n "$BASE" ] && ! touches '\.swift$|^apps/ios/\.swiftlint'; } || run_in apps/ios ../../scripts/build/tool.sh swiftlint lint --strict --quiet
[ -d apps/ios/WingtipKit/Engine/apple ] || run env WINGTIP_ENGINE_SLICES=simulator engine/bindings/ffi/build-xcframework.sh
run scripts/build/tool.sh xcodegen generate --spec apps/ios/project.yml --project apps/ios --quiet
# Inputs stamped by content, so a fresh checkout's mtimes do not rebuild DerivedData.
run python3 scripts/ci/content-mtimes.py apps/ios apps/web/src/lib/fixtures apps/web/src/lib/acs.json \
  services/planner/tests_wingtip/fixtures/native/phone

# For any simulator, the iPhone's and the iPad's alike: arm64 alone (the
# runners' and the Mac's), and every device's resources kept rather than
# the one destination's. A debug build's debug information in the objects
# (dwarf, no dSYM to make), no code coverage, no index; Xcode's compilation
# cache on, as scripts/dev/xcodebuild.sh has it on the Mac, its store in
# DerivedData, which CI's cache keeps. Without the Mac's prefix mapping: a
# runner's paths are the same every run, and with it the strings' sources
# came out as "/^src/Sources/...", which ios-strings.sh could not find, so
# WingtipKit's and Nuke's 122 words read as gone (run 46452635502).
opts=(-project apps/ios/Wingtip.xcodeproj -scheme Wingtip -configuration Debug -derivedDataPath "$DERIVED"
  -destination "generic/platform=iOS Simulator" ARCHS=arm64 ONLY_ACTIVE_ARCH=YES ENABLE_ONLY_ACTIVE_RESOURCES=NO
  DEBUG_INFORMATION_FORMAT=dwarf CLANG_ENABLE_CODE_COVERAGE=NO -enableCodeCoverage NO COMPILER_INDEX_STORE_ENABLE=NO
  COMPILATION_CACHE_ENABLE_CACHING=YES COMPILATION_CACHE_CAS_PATH="$DERIVED/CompilationCache.noindex"
  # Optimised Swift in the Debug build the tests run (DEBUG's code paths
  # kept, @testable kept by ENABLE_TESTABILITY): the UI tests' waits were
  # mostly the main thread building SwiftUI screens on a launch or a card's
  # open, slower unoptimised (a sample of the app each second during them,
  # 2026-11-30, scratchpad idle/).
  SWIFT_OPTIMIZATION_LEVEL=-O ENABLE_TESTABILITY=YES
  CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= PROVISIONING_PROFILE_SPECIFIER= WINGTIP_HOST="$host"
  # Every target's words for the catalog, WingtipKit's too: project.yml's
  # setting reaches the app's targets, not the package's (2026-11-30: its 111
  # moved strings were missing, and the catalog check failed every iOS job).
  SWIFT_EMIT_LOC_STRINGS=YES
  WINGTIP_BUNDLE_ID="${WINGTIP_BUNDLE_ID:-app.wingtipmaps.ios}")
# What CI's cache gave back (main's night saves it), so a cold build is seen
# as one: the compilation cache's store and the products, before the build.
for d in CompilationCache.noindex Build SourcePackages; do
  echo "ios.sh: restored $d: $(du -sh "$DERIVED/$d" 2> /dev/null | cut -f1 || true)"
done
start=$SECONDS
run xcodebuild -quiet "${opts[@]}" build-for-testing
echo "ios.sh: build-for-testing $((SECONDS - start)) s"
# The catalog's and the licences' checks report and the tests still run: a
# stale catalog once stopped the job before any of its 900 tests (2026-11-30).
stale=0
run scripts/build/ios-strings.sh --check --derived-data "$DERIVED" || stale=1
run scripts/build/licences.sh ios --check "$DERIVED/SourcePackages" || stale=1

plan

# The tests as built, for the shards (and, from a red shard's artifact,
# scripts/dev/repro-ios.sh on the Mac): the .xctestrun and the simulator's
# products in one gzipped tar, which keeps their links and modes (an
# artifact keeps neither), leaving out what only a build reads (modules,
# objects, static libraries, dSYMs), with the plan. ci.yml uploads it as
# it is (archive: false), so a shard downloads one file and untars it,
# where a zip inside the artifact's own zip was unpacked twice.
if [ -n "${IOS_SPLIT:-}" ]; then
  tgz=$OUT/ios-products.tgz
  rm -f "$tgz"
  # shellcheck disable=SC2016  # expanded by the inner shell, in the products
  run_in "$DERIVED/Build/Products" bash -c 'tar -czf "$0" --no-mac-metadata --exclude "*.swiftmodule" --exclude "*.swiftdoc" \
    --exclude "*.swiftinterface" --exclude "*.abi.json" --exclude "*.o" --exclude "*.a" --exclude "*.dSYM" \
    ./*.xctestrun Debug-iphonesimulator -C "$1" ios-shards.json' "$tgz" "$OUT"
  [ -n "${DRY_RUN:-}" ] || echo "ios.sh: products $(du -sh "$DERIVED/Build/Products" | cut -f1), kept as $(du -h "$tgz" | cut -f1)"
  exit "$stale"
fi

# On the Mac: every shard of the device asked for (DEVICE, the iPhone by
# default), one after the other, from the products just built.
failed=0
n=$(python3 -c "import json, sys; print(len(json.load(open(sys.argv[1]))[sys.argv[2]]))" "$OUT/ios-shards.json" "${DEVICE:-iPhone}")
for ((i = 1; i <= n; i++)); do
  PRODUCTS=$DERIVED/Build/Products SHARD=$i run scripts/ci/ios_test.sh || failed=1
done
[ "$failed" = 0 ] && exit "$stale"
exit 1
