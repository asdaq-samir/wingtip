#!/usr/bin/env bash
# The engine's area (engine/): its layering, rustfmt, clippy with warnings
# denied, no unused dependency, the licences, the committed WebAssembly and
# its size, then the tests: on a pull request the crates the change touches
# and every crate that uses them (nextest's own rdeps() filterset), all of
# them when the workspace, the contract or the shared fixtures changed, or
# BASE is empty. TESTS ("<crate> <crate>::<test>", a dispatch's `tests`,
# engine:): those crates' tests alone, or those matching <test>, no lint.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
M=(--manifest-path engine/Cargo.toml)
NEXTEST=0.9.152
MACHETE=0.9.2
if [ -z "${DRY_RUN:-}" ]; then
  command -v cargo-nextest > /dev/null || {
    case "$(uname -m)" in aarch64 | arm64) os=linux-arm ;; *) os=linux ;; esac
    mkdir -p "$HOME/.cargo/bin" && curl -LsSf --connect-timeout 20 --max-time 120 --retry 3 "https://get.nexte.st/$NEXTEST/$os" | tar -xzf - -C "$HOME/.cargo/bin"
  }
  command -v cargo-machete > /dev/null || cargo install -q --locked "cargo-machete@$MACHETE"
fi

if [ -n "${TESTS:-}" ]; then
  pkgs=() expr=
  for t in $TESTS; do
    crate=${t%%::*} name=${t#*::}
    pkgs+=(-p "$crate")
    if [ "$name" = "$t" ]; then pick="package($crate)"; else pick="(package($crate) & test($name))"; fi
    expr="${expr:+$expr | }$pick"
  done
  run cargo nextest run --cargo-profile ci "${M[@]}" "${pkgs[@]}" -E "$expr"
  exit 0
fi
run python3 scripts/ci/engine_layers.py
run scripts/dev/format.sh --check rust
run cargo clippy "${M[@]}" --workspace --all-targets -- -D warnings
run cargo machete engine
if [ -z "$BASE" ] || touches '^engine/(Cargo\.lock|about\.toml)'; then
  run scripts/build/licences.sh engine --check
fi
if [ -z "$BASE" ] || touches '^engine/(crates|facade|bindings/wasm)/|^engine/Cargo\.'; then
  run scripts/build/build-engine-wasm.sh
  run git diff --exit-code --stat apps/web/src/lib/engine/wingtip-engine.wasm
  run python3 scripts/ci/wasm_size.py
fi

filter=()
if [ -n "$BASE" ] && ! touches '^engine/(Cargo\.(toml|lock)|rust-toolchain\.toml|contract/|\.config/)|^apps/web/src/lib/fixtures/'; then
  expr=
  for dir in $(changed | sed -nE 's#^(engine/(crates/[^/]+|facade|bindings/[^/]+))/.*#\1#p' | sort -u); do
    [ -f "$dir/Cargo.toml" ] || continue
    name=$(sed -nE 's/^name = "(.*)"/\1/p' "$dir/Cargo.toml" | sed -n 1p)
    expr="${expr:+$expr | }rdeps($name)"
  done
  [ -n "$expr" ] || { echo "engine: no crate changed, no tests to run"; exit 0; }
  filter=(-E "$expr")
fi
# nextest's summary counts what ran (tests_ran.py); none on a full run is red.
log=${RUNNER_TEMP:-/tmp}/nextest.log
run cargo nextest run --cargo-profile ci "${M[@]}" --workspace --no-tests=pass ${filter[@]+"${filter[@]}"} 2>&1 | tee "$log"
expect=()
[ -n "$BASE" ] || expect=(--expect)
tests_ran nextest "$log" ${expect[@]+"${expect[@]}"}
