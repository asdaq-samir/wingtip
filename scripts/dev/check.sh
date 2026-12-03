#!/usr/bin/env bash
# An area's checks on the owner's Mac: the same mise tasks (mise-tasks/<area>/)
# its workflow, .github/workflows/<area>.yml, runs (decision 0068), in Docker where the Mac lacks the tool (node, pytest,
# Maven, Rust), on the host for the phones, each in its own turn of
# scripts/dev/one-at-a-time.sh. Held against origin/main, so each runs only
# what the branch changed, as on its pull request; --full runs everything.
#
#   scripts/dev/check.sh <area>...       web engine gateway planner wingtip ingest
#                                        weather jobs xplane sim ios ios-logic android guards
#   scripts/dev/check.sh all-changed     guards and every area the branch and its
#                                        uncommitted files reach (.github/filters.yml)
#   scripts/dev/check.sh --areas         reads paths on stdin, prints their areas
#   scripts/dev/check.sh --full <area>   every test of the area
# The browser specs (e2e) need the whole stack: mise run e2e:up, then e2e:test.
set -euo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
PATH=$PATH:$HOME/.docker/bin:/Applications/Docker.app/Contents/Resources/bin:$HOME/.local/bin:$HOME/.cargo/bin
tool() { "$here/scripts/build/toolchain.sh" get "$1"; }
RUST_IMAGE=rust:$(tool rust)-slim-$(tool debian)
JAVA_IMAGE=maven:$(tool maven)-eclipse-temurin-$(tool java)
# shellcheck source=scripts/build/shared-cache.sh
. "$here/scripts/build/shared-cache.sh"
# shellcheck source=scripts/dev/check-images.sh
. "$here/scripts/dev/check-images.sh"
git -C "$here" fetch -q origin main 2> /dev/null || true
BASE=${BASE-origin/main}
if [ "${1:-}" = --full ]; then BASE= && shift; fi
export BASE

changed_paths() {
  { git -C "$here" diff --name-only origin/main...HEAD; git -C "$here" diff --name-only HEAD; git -C "$here" ls-files -o --exclude-standard; } | sort -u
}

run_area() {
  local tag dir req
  case "$1" in
    web)
      tag=$(web_image)
      docker run --rm -v "$here:/repo" --tmpfs /repo/apps/web/node_modules:exec -w /repo -e BASE "$tag" \
        sh -c 'cp -a /node_modules/. apps/web/node_modules/ && mise-tasks/web/check && mise-tasks/web/test' ;;
    # The Python packages: CI's mise task (mise-tasks/services/<package>),
    # every test, in an image with the package's requirements (python.yml's matrix).
    planner | wingtip | ingest | weather | jobs | xplane | sim)
      case "$1" in
        wingtip) dir=services/planner req=requirements-dev-wingtip.txt ;;
        planner) dir=services/planner req=requirements-dev.txt ;;
        jobs) dir=services/jobs req=requirements-dev-jobs.txt ;;
        ingest | weather) dir=services/$1 req=requirements-dev.txt ;;
        xplane) dir=tools/xplane-driver req=requirements-dev.txt ;;
        sim) dir=tools/sim-flight req=requirements-dev.txt ;;
      esac
      tag=$(py_image "$dir" "$req")
      docker run --rm -v "$here:/repo" -w /repo -e PYTEST_ADDOPTS="-p no:cacheprovider" "$tag" "mise-tasks/services/$1" ;;
    engine)
      local args=() arg
      while IFS= read -r arg; do [ -n "$arg" ] && args+=("$arg"); done < <(sccache_docker_args)
      docker run --rm -v "$here:/repo" -w /repo -e BASE -e CARGO_TARGET_DIR=/target \
        -v wingtip-cargo-registry:/usr/local/cargo/registry -v wingtip-cargo-git:/usr/local/cargo/git -v wingtip-cargo-tools:/tools \
        -v "wingtip-cargo-target-$(echo "$here" | shasum | cut -c1-8)":/target ${args[@]+"${args[@]}"} \
        "$RUST_IMAGE" sh -c 'apt-get -qq update > /dev/null && apt-get -qq install -y git curl python3 > /dev/null; rustup component add clippy rustfmt 2> /dev/null
          export PATH=$PATH:/tools/bin; command -v cargo-nextest > /dev/null || cargo install -q --locked --root /tools cargo-nextest cargo-machete
          mise-tasks/engine/lint && mise-tasks/engine/test' ;;
    gateway)
      docker run --rm -v "$here:/repo" -v /repo/services/gateway/target -v fp-m2:/root/.m2 -w /repo -e BASE -e TESTS \
        -v /var/run/docker.sock:/var/run/docker.sock -e TESTCONTAINERS_HOST_OVERRIDE=host.docker.internal \
        "$JAVA_IMAGE" mise-tasks/gateway/test ${TESTS:+"-Dtest=$TESTS" -Dsurefire.failIfNoSpecifiedTests=false} ;;
    # ios.yml's order: the build, then the simulator warmed with the app
    # installed and granted the position (ios_boot.sh warm), then the tests.
    ios) (cd "$here" && m="scripts/build/tool.sh mise" && $m run ios:lint && $m run ios:build && $m run ios:catalog &&
      scripts/ci/ios_boot.sh warm apps/ios/.build/derived/Wingtip.xctestproducts/Binaries/0/Debug-iphonesimulator/Wingtip.app &&
      $m run ios:test) ;;
    guards) (cd "$here" && scripts/build/tool.sh mise run guards) ;;
    # The Android app's mise tasks, as .github/workflows/android.yml runs them.
    android) (cd "$here" && m="scripts/build/tool.sh mise" && { [ -d apps/android/app/engine ] || $m run android:engine; } && $m run android:check && $m run android:lint) ;;
    # The iPhone's logic on Linux, `swift test` in the swift image (WingtipKit).
    ios-logic) (cd "$here" && mise run ios:logic) ;;
    *) echo "check: no area '$1'" >&2 && return 64 ;;
  esac
}

case "${1:-}" in
  --areas) python3 "$here/scripts/areas.py" areas && exit 0 ;;
  --run) run_area "$2"; exit $? ;;
  "" | -h | --help) sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//' && exit 64 ;;
  all-changed)
    # shellcheck disable=SC2046  # the areas are a word list
    set -- guards $(changed_paths | python3 "$here/scripts/areas.py" areas | grep -vx e2e || true) ;;
esac
status=0
for area in "$@"; do
  "$here/scripts/dev/one-at-a-time.sh" "check $area ($(basename "$here"))" "$0" --run "$area" || status=1
done
exit "$status"
