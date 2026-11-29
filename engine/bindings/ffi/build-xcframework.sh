#!/usr/bin/env bash
# The engine for the iOS app: wingtip-ffi built for the iPhone and for the
# simulator on both Apple silicon and Intel Macs, put in one XCFramework
# with the C header and module map uniffi-bindgen writes (the module
# WingtipEngineFFI), and the Swift it writes over them
# (Generated/WingtipEngine.swift, the app's `import WingtipEngine`, a
# target of the app's package, apps/ios/WingtipKit). Generated from the library each time, never
# edited: the Rust's #[uniffi::export] functions are the one source.
# Run on a Mac with Xcode and rustup (GitHub's macOS runner, ci.yml);
# writes apps/ios/WingtipKit/Engine/apple/, which is not committed, with
# engine.hash, the engine it was built from.
#
# WINGTIP_ENGINE_SLICES=simulator builds the simulator's slice alone, for
# this Mac's architecture: all a simulator test links, a third of the
# work (CI's test job, where the three took 342 s of an 18-minute job on
# PR #589, run 44932668280). Archiving for a device needs the whole one.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
engine=$(cd "$here/../.." && pwd)
out="$engine/../apps/ios/WingtipKit/Engine/apple"
# rustup's cargo, where a shell that has not read ~/.cargo/env (an agent's,
# a launchd job's) has no Rust on its PATH.
command -v cargo >/dev/null || PATH=$PATH:$HOME/.cargo/bin
# Built once per engine on this Mac: a worktree whose engine another has
# built already copies it from the shared store (scripts/build/shared-cache.sh,
# docs/LOCAL-DEV.md); 53 s of three targets saved each time (2026-11-10).
# shellcheck source=scripts/build/shared-cache.sh
. "$engine/../scripts/build/shared-cache.sh"
# The engine's hash written beside the framework (engine_stamp), which
# scripts/dev/xcodebuild.sh holds to the checkout's engine before it builds.
kind=ios-engine
targets=(aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios)
if [ "${WINGTIP_ENGINE_SLICES:-}" = simulator ]; then
  kind=ios-engine-simulator
  case "$(uname -m)" in arm64) targets=(aarch64-apple-ios-sim) ;; *) targets=(x86_64-apple-ios) ;; esac
fi
# The Swift over the framework, WingtipKit's WingtipEngine target.
swift_out() {
  mkdir -p "$engine/../apps/ios/WingtipKit/Sources/WingtipEngine"
  cp "$out/Generated/WingtipEngine.swift" "$engine/../apps/ios/WingtipKit/Sources/WingtipEngine/WingtipEngine.swift"
}
if engine_store_restore "$kind" "$out"; then engine_stamp "$out"; swift_out; exit 0; fi
rustup target add "${targets[@]}"
for target in "${targets[@]}"; do
  cargo rustc --release --manifest-path "$engine/Cargo.toml" -p wingtip-ffi --lib --crate-type staticlib --target "$target"
done
lib=libwingtip_ffi.a
gen="$engine/target/uniffi-swift"
rm -rf "$gen"
# The bindings read from the iPhone's library itself (library mode), with
# no formatter run over them, so the same library always writes the same
# Swift.
(cd "$engine" && cargo run -p wingtip-ffi-bindgen -- generate --no-format \
  --library "$engine/target/${targets[0]}/release/$lib" --language swift --out-dir "$gen")
mkdir -p "$gen/include"
cp "$gen/WingtipEngineFFI.h" "$gen/include/"
cp "$gen/WingtipEngineFFI.modulemap" "$gen/include/module.modulemap"
sim="$engine/target/ios-simulator"
mkdir -p "$sim"
rm -rf "$out"
mkdir -p "$out"
if [ "$kind" = ios-engine-simulator ]; then
  xcodebuild -create-xcframework -library "$engine/target/${targets[0]}/release/$lib" -headers "$gen/include" \
    -output "$out/WingtipEngineFFI.xcframework"
else
  lipo -create "$engine/target/aarch64-apple-ios-sim/release/$lib" "$engine/target/x86_64-apple-ios/release/$lib" -output "$sim/$lib"
  xcodebuild -create-xcframework \
    -library "$engine/target/aarch64-apple-ios/release/$lib" -headers "$gen/include" \
    -library "$sim/$lib" -headers "$gen/include" \
    -output "$out/WingtipEngineFFI.xcframework"
fi
# Kept beside the framework, which the store and CI's cache keep whole,
# and copied into WingtipKit as its WingtipEngine target (not committed).
mkdir -p "$out/Generated"
cp "$gen/WingtipEngine.swift" "$out/Generated/WingtipEngine.swift"
engine_stamp "$out"
engine_store_publish "$kind" "$out"
swift_out
echo "built $out"
