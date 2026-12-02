#!/usr/bin/env bash
# release.yml's play job (RELEASE=true): the release build, R8's, as an
# APK and as the Android App Bundle Google Play takes (bundleRelease); the
# tests and lint are CI's (scripts/ci/android.sh), not run again here.
# The job keeps the bundle and R8's mapping file
# (app/build/outputs/mapping/release/mapping.txt) with the run: a crash
# report from a release build names R8's short names, unreadable without it.
#
# The release is signed with the upload key where the repository has its
# secrets (ANDROID_UPLOAD_KEYSTORE, the keystore as base64, and
# ANDROID_UPLOAD_PASSWORD, its store and key password; the key's alias
# "upload" unless ANDROID_UPLOAD_ALIAS says otherwise), unsigned where it
# has none (app/build.gradle.kts). Play App Signing holds the key the
# phones see (docs/NATIVE-ANDROID.md, "Releasing to Google Play"). Every
# release APK is checked for 16 KB pages, which Play requires of updates
# from 1 February 2027, the way developer.android.com/guide/practices/
# page-sizes checks it: `zipalign -c -P 16`, each stored library on a 16 KB
# boundary, and the NDK's `llvm-objdump -p`, each 64-bit library's LOAD
# segments aligned 2**14 or more. The bundle holds the same libraries.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
cd "$here/../../apps/android"
tasks=()
if [[ "${RELEASE:-}" == true ]]; then
  tasks+=(assembleRelease bundleRelease)
  # Play takes an upload only above the last one's version code: the
  # workflow's run number, which only grows (app/build.gradle.kts).
  export ANDROID_VERSION_CODE="${ANDROID_VERSION_CODE:-${GITHUB_RUN_NUMBER:-1}}"
  if [[ -n "${ANDROID_UPLOAD_KEYSTORE:-}" && -n "${ANDROID_UPLOAD_PASSWORD:-}" ]]; then
    keystore="${RUNNER_TEMP:-$(mktemp -d)}/upload.jks"
    printf '%s' "$ANDROID_UPLOAD_KEYSTORE" | base64 --decode > "$keystore"
    export WINGTIP_UPLOAD_KEYSTORE="$keystore" WINGTIP_UPLOAD_PASSWORD="$ANDROID_UPLOAD_PASSWORD"
    export WINGTIP_UPLOAD_ALIAS="${ANDROID_UPLOAD_ALIAS:-upload}"
    echo "The release is signed with the upload key."
  else
    echo "::notice title=Unsigned release::no ANDROID_UPLOAD_KEYSTORE secret; the bundle is built unsigned"
  fi
fi
./gradlew --stacktrace --build-cache "${tasks[@]}"
if [[ "${RELEASE:-}" == true ]]; then
  apk=$(ls app/build/outputs/apk/release/*.apk)
  "$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)/zipalign" -c -P 16 -v 4 "$apk"
  libs=$(mktemp -d)
  unzip -q "$apk" 'lib/*.so' -d "$libs"
  objdump=$(cat app/engine/ndk)/toolchains/llvm/prebuilt/linux-x86_64/bin/llvm-objdump
  # No 64-bit library at all fails too: a check of nothing proves nothing.
  ls "$libs"/lib/arm64-v8a/*.so "$libs"/lib/x86_64/*.so > /dev/null
  for so in "$libs"/lib/arm64-v8a/*.so "$libs"/lib/x86_64/*.so; do
    "$objdump" -p "$so" | awk -v so="${so#"$libs"/}" '/LOAD/ { split($NF, a, /\*\*/); if (a[2] < 14) bad = 1 }
      END { print so ": " (bad ? "a LOAD segment under 16 KB" : "16 KB aligned"); exit bad }'
  done
fi
# Main's signed bundle to Play's internal testing, where the repository has
# the service account (PLAY_SERVICE_ACCOUNT; docs/store/beta.md). The
# package is the build's (ANDROID_NATIVE_APP_ID, else app/build.gradle.kts's
# default).
if [[ "${RELEASE:-}" == true && -n "${PLAY_SERVICE_ACCOUNT:-}" && -n "${WINGTIP_UPLOAD_KEYSTORE:-}" ]]; then
  PLAY_PACKAGE="${ANDROID_NATIVE_APP_ID:-app.wingtipmaps.android.native}" \
    python3 "$here/play_internal.py" app/build/outputs/bundle/release/app-release.aab app/build/outputs/mapping/release/mapping.txt
fi
