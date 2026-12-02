#!/usr/bin/env bash
# The engine for the Android app: wingtip-ffi built as a shared library for
# the three ABIs Google Play and the emulator want -- 64-bit ARM (every
# phone sold today), 32-bit ARM (the old ones Play still serves) and
# x86_64 (the emulator CI tests on) -- put where the app's Gradle build
# packs it (app/engine/jniLibs/<abi>/libwingtip_ffi.so), and the Kotlin
# uniffi-bindgen writes over it (app/engine/generated, package
# app.wingtipmaps.android.engine.ffi), which loads it through JNA. Both
# generated from the Rust's #[uniffi::export] functions each time, never
# edited. The twin of build-xcframework.sh for the iPhone; `mise run
# android:engine` in CI and on the Mac.
#
# cargo-ndk (`cargo install cargo-ndk`; CI's taiki-e/install-action) sets
# the NDK's clang and ar for each target and copies each library into its
# ABI folder. The NDK is the newest the machine has, so no NDK version is
# pinned anywhere (the owner, 2026-12-01: "no upkeep"): on GitHub's runner
# ANDROID_NDK_LATEST_HOME (ANDROID_NDK_HOME is an older one, the image's
# default), elsewhere the highest ndk/<version> in the SDK. Its linker
# lays out every 64-bit library on 16 KB pages, as Google Play asks. Its
# path goes in app/engine/ndk, which the app's Gradle build reads as
# ndkPath, so the library is stripped by the NDK that linked it and no
# build downloads one. app/engine/ is not committed; engine.hash beside it
# names the engine it was built from.
#
# WINGTIP_ENGINE_ABIS names the ABI folders to build, a space between;
# unset, all three.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
engine=$(cd "$here/../.." && pwd)
out="$engine/../apps/android/app/engine"
# rustup's cargo, where a shell that has not read ~/.cargo/env (an agent's,
# a launchd job's) has no Rust on its PATH.
command -v cargo >/dev/null || PATH=$PATH:$HOME/.cargo/bin
command -v cargo-ndk >/dev/null || { echo "build-android.sh: no cargo-ndk: \`cargo install cargo-ndk\`" >&2; exit 1; }
ndk=${ANDROID_NDK_LATEST_HOME:-}
if [ -z "$ndk" ]; then
  sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}
  ndk=$(ls -d "$sdk"/ndk/*/ 2>/dev/null | sort -V | tail -1)
fi
[ -f "${ndk%/}/source.properties" ] || { echo "build-android.sh: no Android NDK: install one with Android Studio's SDK Manager or \`sdkmanager \"ndk;<version>\"\`" >&2; exit 1; }
export ANDROID_NDK_HOME=${ndk%/}
echo "build-android.sh: using the NDK at $ANDROID_NDK_HOME" >&2
# Built once per engine on this Mac: a worktree whose engine another has
# built already copies it from the shared store (scripts/build/shared-cache.sh,
# docs/LOCAL-DEV.md; nothing in CI). The NDK's version is part of the kind.
# shellcheck source=scripts/build/shared-cache.sh
. "$engine/../scripts/build/shared-cache.sh"
abis=${WINGTIP_ENGINE_ABIS:-arm64-v8a armeabi-v7a x86_64}
kind=android-engine-ndk$(basename "$ANDROID_NDK_HOME")-${abis// /-}
if engine_store_restore "$kind" "$out"; then engine_stamp "$out" && echo "$ANDROID_NDK_HOME" > "$out/ndk"; exit 0; fi
rm -rf "$out"
# The targets added to the toolchain engine/rust-toolchain.toml names.
(cd "$engine" && rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android)
targets=()
for abi in $abis; do targets+=(-t "$abi"); done
# API 26, the app's minSdk (apps/android/app/build.gradle.kts): the engine
# is linked against the same Android libc the app runs on. The crate is a
# cdylib for Android alone (Cargo.toml), hence rustc's --crate-type.
(cd "$engine" && cargo ndk "${targets[@]}" -P 26 -o "$out/jniLibs" \
  rustc --release -p wingtip-ffi --lib --crate-type cdylib)
# The Kotlin read from one built library (any holds the same exports),
# itself (library mode), with no formatter run over it, so the same library
# always writes the same Kotlin; in a generated folder, which ktlint and
# detekt pass over.
first=${abis%% *}
(cd "$engine" && cargo run -p wingtip-ffi-bindgen -- generate --no-format \
  --library "$out/jniLibs/$first/libwingtip_ffi.so" --language kotlin --out-dir "$out/generated")
engine_stamp "$out"
echo "$ANDROID_NDK_HOME" > "$out/ndk"
engine_store_publish "$kind" "$out"
echo "built $out"
