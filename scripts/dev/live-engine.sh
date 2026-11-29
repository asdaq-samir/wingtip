#!/usr/bin/env bash
# The engine for the live stack's dev mode (docker-compose.dev.yml,
# go-live.sh --dev), built from this tree's engine/ without an image: the
# web's WebAssembly (build-engine-wasm.sh, which the dev server reloads)
# and the planner's Python extension, unpacked into .live/engine, which
# the planner, ingest and weather put ahead of the image's on their
# PYTHONPATH, then those three restarted. Cargo's own output is kept on a
# volume (wingtip-live-engine-target), so a change recompiles only the
# crates it touches and those above them; the shared store (an engine
# another worktree built) skips the build altogether. Nothing is done
# where .live/engine is already this engine.
#
#   scripts/dev/live-engine.sh [compose project]   (default wingtip)
set -euo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
project=${1:-wingtip}
PATH=$PATH:$HOME/.docker/bin:/Applications/Docker.app/Contents/Resources/bin
cd "$here"
# shellcheck source=scripts/build/shared-cache.sh
. scripts/build/shared-cache.sh
out=.live/engine
if engine_stamp_check "$out" scripts/dev/live-engine.sh 2>/dev/null; then
  echo "live-engine: .live/engine is this engine already"
  exit 0
fi
# The committed WebAssembly is the committed engine's (CI holds them to
# each other), so it is built only for an engine edited here.
if ! git diff --quiet HEAD -- engine || [ -n "$(git ls-files -o --exclude-standard engine)" ]; then
  scripts/build/build-engine-wasm.sh
fi
if ! engine_store_restore py-live "$out" scripts/dev/live-engine.sh; then
  # The toolchain is the base image's own stage (services/Dockerfile.base,
  # up to maturin), so the extension is built as the image builds it.
  sed -n '/ AS native$/,/pip install maturin/p' services/Dockerfile.base \
    | docker build -q -t wingtip-native-tools - >/dev/null
  rm -rf "$out.next" && mkdir -p "$out.next"
  # In a turn of the queue, whose slot names the sccache volume.
  scripts/dev/one-at-a-time.sh "live-engine: extension" bash -c '
    cache_args=()
    while IFS= read -r arg; do [ -n "$arg" ] && cache_args+=("$arg"); done < <(. scripts/build/shared-cache.sh; sccache_docker_args)
    exec docker run --rm -m 4g "${cache_args[@]+"${cache_args[@]}"}" "$@"' sh \
    -v "$here/engine:/engine:ro" \
    -v wingtip-live-engine-target:/target \
    -v wingtip-live-engine-registry:/usr/local/cargo/registry \
    -v "$here/$out.next:/out" \
    -e CARGO_TARGET_DIR=/target \
    wingtip-native-tools sh -ec "
      maturin build --release --compatibility linux -m /engine/bindings/py/Cargo.toml -o /tmp/wheels 2>&1 | tail -2
      cd /out && python -m zipfile -e /tmp/wheels/*.whl .
    "
  rm -rf "$out" && mv "$out.next" "$out"
  engine_store_publish py-live "$out" scripts/dev/live-engine.sh
fi
engine_stamp "$out"
docker compose -p "$project" restart planner ingest weather >/dev/null 2>&1 || true
echo "live-engine: the planner, ingest and weather restarted on engine $(cat "$out/engine.hash")"
