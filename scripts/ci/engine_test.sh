#!/usr/bin/env bash
# One third of the engine's tests, as ci.yml's test-engine matrix runs it
# (docs/CI.md, "The tiers"): cargo-nextest over the crates
# engine_affected.py chose, its --partition splitting every test, not every
# crate, evenly over the runners.
#
#   PACKAGES='-p a -p b' CONTRACT=true scripts/ci/engine_test.sh <n>/<of>
#
# Partition 1 also runs the contract test alone when wingtip-engine is not
# among the crates. Nextest runs no doc tests; the engine has none.
set -euo pipefail
cd "$(dirname "$0")/../.."
part=${1:?a partition, n/of}
# Pinned: nextest's own release binary, a few seconds, no compile.
NEXTEST=0.9.152
if ! command -v cargo-nextest > /dev/null; then
  case "$(uname -m)" in aarch64 | arm64) os=linux-arm ;; *) os=linux ;; esac
  mkdir -p "$HOME/.cargo/bin"
  curl -LsSf "https://get.nexte.st/$NEXTEST/$os" | tar -xzf - -C "$HOME/.cargo/bin"
fi
manifest=(--manifest-path engine/Cargo.toml)
# Every crate's build from sccache's Actions cache (the sccache action, in
# ci.yml, put it on the path), none compiled twice across runs or partitions.
if command -v sccache > /dev/null; then
  export RUSTC_WRAPPER=sccache SCCACHE_GHA_ENABLED=true CARGO_INCREMENTAL=0
fi
# shellcheck disable=SC2086  # engine_affected.py's -p flags, one a word
cargo nextest run --cargo-profile ci "${manifest[@]}" $PACKAGES --partition "count:$part" --no-tests=pass
if [ "${part%%/*}" = 1 ] && [ "${CONTRACT:-false}" = true ]; then
  cargo nextest run --cargo-profile ci "${manifest[@]}" -p wingtip-engine --test contract
fi
