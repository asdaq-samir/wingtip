#!/usr/bin/env bash
# The engine for the iPhone's logic on Linux (apps/ios/WingtipKit, `swift
# test` on a pull request, scripts/ci/ios_logic.sh): wingtip-ffi built as a
# static library for this Linux's architecture (or WINGTIP_LINUX_TARGET's),
# its C header and a module map that links it (the package's
# WingtipEngineFFI system library), and the same Swift uniffi-bindgen
# writes for the iPhone (build-xcframework.sh) over them. A static library
# links nothing here, so a Mac's cargo writes the one its Docker's Linux
# links. Writes apps/ios/WingtipKit/Engine/linux and the package's
# Sources/WingtipEngine/WingtipEngine.swift, neither committed, with
# engine.hash, the engine it was built from (CI caches the folder by it).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
engine=$(cd "$here/../.." && pwd)
kit="$engine/../apps/ios/WingtipKit"
out="$kit/Engine/linux"
command -v cargo >/dev/null || PATH=$PATH:$HOME/.cargo/bin
# shellcheck source=scripts/build/shared-cache.sh
. "$engine/../scripts/build/shared-cache.sh"
arch=$(uname -m)
[ "$arch" = arm64 ] && arch=aarch64
target=${WINGTIP_LINUX_TARGET:-$arch-unknown-linux-gnu}
kind=linux-engine-$target
swift="$kit/Sources/WingtipEngine/WingtipEngine.swift"
# Built afresh only for another engine: CI's cache and this Mac's store
# keep the folder by the engine's hash.
if [ "$(cat "$out/engine.hash" 2>/dev/null)" != "$(engine_store_key)" ] && ! engine_store_restore "$kind" "$out"; then
  rustup target add "$target"
  cargo rustc --release --manifest-path "$engine/Cargo.toml" -p wingtip-ffi --lib --crate-type staticlib --target "$target"
  lib="$engine/target/$target/release/libwingtip_ffi.a"
  gen="$engine/target/uniffi-swift-linux"
  rm -rf "$gen" "$out"
  (cd "$engine" && cargo run -p wingtip-ffi-bindgen -- generate --no-format --library "$lib" --language swift --out-dir "$gen")
  mkdir -p "$out"
  cp "$lib" "$gen/WingtipEngineFFI.h" "$gen/WingtipEngine.swift" "$out/"
  # uniffi's module map names the header only; this one links the library
  # too, which SwiftPM finds by Package.swift's -L.
  printf 'module WingtipEngineFFI {\n  header "WingtipEngineFFI.h"\n  link "wingtip_ffi"\n  export *\n}\n' > "$out/module.modulemap"
  engine_stamp "$out"
  engine_store_publish "$kind" "$out"
fi
mkdir -p "$(dirname "$swift")"
cp "$out/WingtipEngine.swift" "$swift"
echo "built $out"
