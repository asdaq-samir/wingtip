#!/usr/bin/env bash
# The engine for the Android app: wingtip-ffi built as a shared library for
# the three ABIs Google Play and the emulator want -- 64-bit ARM (every
# phone sold today), 32-bit ARM (the old ones Play still serves) and
# x86_64 (the emulator CI tests on) -- put where the app's Gradle build
# packs it (app/engine/jniLibs/<abi>/libwingtip_ffi.so), and the Kotlin
# uniffi-bindgen writes over it (app/engine/generated, package
# app.wingtipmaps.android.engine.ffi), which loads it through JNA. Both
# generated from the Rust's #[uniffi::export] functions each time, never
# edited. The twin of build-xcframework.sh for the iPhone.
# Needs rustup and an Android NDK, the newest the machine has, so no NDK
# version is pinned anywhere (the owner, 2026-12-01: "no upkeep"): on
# GitHub's runner ANDROID_NDK_LATEST_HOME (ANDROID_NDK_HOME is an older
# one, the image's default), elsewhere the highest ndk/<version> in the SDK
# ($ANDROID_HOME, ~/Library/Android/sdk on a Mac, ~/Android/Sdk on Linux).
# Its path goes in app/engine/ndk, which the app's Gradle build reads as
# ndkPath, so the library is stripped by the NDK that linked it and no
# build downloads one. The NDK's linker lays out every 64-bit library on
# 16 KB pages, as Google Play asks (checked by scripts/ci/android_build.sh).
# Writes apps/android/app/engine/, which is not committed, with engine.hash,
# the engine it was built from.
#
# WINGTIP_ENGINE_ABIS names the ABI folders to build, a space between
# (arm64-v8a alone for a pull request's unit tests and lint, which package
# no APK and link no library: a third of the 248 s the three took on PR
# #589, run 44932668280); unset, all three.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
engine=$(cd "$here/../.." && pwd)
out="$engine/../apps/android/app/engine"
# rustup's cargo, where a shell that has not read ~/.cargo/env (an agent's,
# a launchd job's) has no Rust on its PATH.
command -v cargo >/dev/null || PATH=$PATH:$HOME/.cargo/bin
ndk=${ANDROID_NDK_LATEST_HOME:-}
if [ -z "$ndk" ] || [ ! -f "$ndk/source.properties" ]; then
  ndk=""
  for sdk in "${ANDROID_HOME:-}" "${ANDROID_SDK_ROOT:-}" "$HOME/Library/Android/sdk" "$HOME/Android/Sdk"; do
    if [ -n "$sdk" ] && [ -d "$sdk/ndk" ]; then
      ndk=$(find "$sdk/ndk" -mindepth 2 -maxdepth 2 -name source.properties -exec dirname {} \; | sort -V | tail -1)
      [ -z "$ndk" ] || break
    fi
  done
fi
if [ -z "$ndk" ]; then
  echo "build-android.sh: no Android NDK: install one with Android Studio's SDK Manager (SDK Tools, NDK (Side by side)) or \`sdkmanager \"ndk;<version>\"\`" >&2
  exit 1
fi
echo "build-android.sh: using the NDK at $ndk" >&2
# Built once per engine on this Mac: a worktree whose engine another has
# built already copies it from the shared store (scripts/build/shared-cache.sh,
# docs/LOCAL-DEV.md); 53 s of three targets saved each time (2026-11-10).
# The NDK's version is part of the kind, so a newer NDK builds afresh.
# shellcheck source=scripts/build/shared-cache.sh
. "$engine/../scripts/build/shared-cache.sh"
# The engine's hash written beside the libraries (engine_stamp), which
# go-live.sh holds to the checkout's engine, and the NDK's path for Gradle.
kind=android-engine-ndk$(basename "$ndk")${WINGTIP_ENGINE_ABIS:+-${WINGTIP_ENGINE_ABIS// /-}}
if engine_store_restore "$kind" "$out"; then engine_stamp "$out" && echo "$ndk" > "$out/ndk"; exit 0; fi
# The NDK's prebuilt clang for the machine building, and the API level
# the app's minSdk names (apps/android/app/build.gradle.kts): the engine is
# linked against the same Android libc the app runs on.
case "$(uname -s)" in
  Darwin) host=darwin-x86_64 ;;
  *) host=linux-x86_64 ;;
esac
bin="$ndk/toolchains/llvm/prebuilt/$host/bin"
api=26
# Rust's target, the ABI folder the app's build expects, and the clang's
# own name for the target (the 32-bit ARM one differs).
targets=(
  "aarch64-linux-android arm64-v8a aarch64-linux-android"
  "armv7-linux-androideabi armeabi-v7a armv7a-linux-androideabi"
  "x86_64-linux-android x86_64 x86_64-linux-android"
)
rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android
lib=libwingtip_ffi.so
rm -rf "$out"
first=
for entry in "${targets[@]}"; do
  read -r target abi triple <<< "$entry"
  if [ -n "${WINGTIP_ENGINE_ABIS:-}" ] && ! grep -qw -- "$abi" <<< "$WINGTIP_ENGINE_ABIS"; then continue; fi
  clang="$bin/${triple}${api}-clang"
  # Cargo's and the cc crate's names for the target's tools, each with the
  # target's dashes made underscores.
  under=${target//-/_}
  export "CARGO_TARGET_$(echo "$under" | tr '[:lower:]' '[:upper:]')_LINKER=$clang"
  export "CC_$under=$clang"
  export "AR_$under=$bin/llvm-ar"
  cargo rustc --release --manifest-path "$engine/Cargo.toml" -p wingtip-ffi --lib --crate-type cdylib --target "$target"
  first=${first:-$abi}
  mkdir -p "$out/jniLibs/$abi"
  cp "$engine/target/$target/release/$lib" "$out/jniLibs/$abi/$lib"
done
# The Kotlin read from the first built ABI's library (any one holds the same
# exports; ABIs may name only x86_64), itself (library mode), with no
# formatter run over it, so the same library always writes the same Kotlin;
# in a generated folder, which ktlint and detekt pass over.
(cd "$engine" && cargo run -p wingtip-ffi-bindgen -- generate --no-format \
  --library "$out/jniLibs/$first/$lib" --language kotlin --out-dir "$out/generated")
engine_stamp "$out"
echo "$ndk" > "$out/ndk"
engine_store_publish "$kind" "$out"
echo "built $out"
