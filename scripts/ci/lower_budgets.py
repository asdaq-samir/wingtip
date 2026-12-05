#!/usr/bin/env python3
"""Lower each budget that only goes down to what it holds now, never raise
one (the owner, 2026-12-05: CI does the chores itself). The night's
.github/workflows/budgets.yml runs it on main and opens or updates one pull
request with what it lowered (docs/CI.md, "Budgets lowered").

  - the engine's WebAssembly, raw and gzipped (mise-tasks/engine/generated):
    the committed module's sizes, rounded up to the next 500 bytes, as the
    task's own comment keeps them "just over the module as it last shrank";
  - the web's first load (mise-tasks/web/check's --budget): the bytes
    first-load.mjs counted on the night's build (--first-load N) with 10,000
    bytes (about 1%) over it, rounded up to the next 10,000, so the next
    small change still builds and a growth of a feature's size is looked at;
  - the duplicated tests' baseline (test_dupes.py --write, which only lowers).

The simplicity ratchet keeps no baseline (it reads main's tree live), and
ROUTE_LOAD_BUDGET falls only on a wave's branch (simplicity_ratchet.py).

  lower_budgets.py [--first-load BYTES] [--summary FILE]

The standard library only. Exit 0 whether or not anything was lowered.
"""

from __future__ import annotations

import datetime
import gzip
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
WASM = ROOT / "apps/web/src/lib/engine/wingtip-engine.wasm"
ENGINE_TASK = ROOT / "mise-tasks/engine/generated"
WEB_TASK = ROOT / "mise-tasks/web/check"
WASM_BUDGETS = re.compile(r"raw_budget=(\d+) gzip_budget=(\d+)")
WASM_NOTE = re.compile(r"\(\d{4}-\d\d-\d\d: [\d,]+ bytes, [\d,]+ gzipped;")
FIRST_LOAD = re.compile(r"(first-load\.mjs dist --budget )(\d+)")


def up(n: int, step: int) -> int:
    return -(-n // step) * step


def commas(n: int) -> str:
    return f"{n:,}"


def lower_wasm(lines: list[str]) -> None:
    data = WASM.read_bytes()
    raw, gz = len(data), len(gzip.compress(data, 9, mtime=0))
    text = ENGINE_TASK.read_text()
    m = WASM_BUDGETS.search(text)
    old_raw, old_gz = int(m.group(1)), int(m.group(2))
    new_raw, new_gz = min(old_raw, up(raw, 500)), min(old_gz, up(gz, 500))
    if (new_raw, new_gz) == (old_raw, old_gz):
        return
    text = WASM_BUDGETS.sub(f"raw_budget={new_raw} gzip_budget={new_gz}", text, count=1)
    today = datetime.date.today().isoformat()
    text = WASM_NOTE.sub(f"({today}: {commas(raw)} bytes, {commas(gz)} gzipped;", text, count=1)
    ENGINE_TASK.write_text(text)
    lines.append(
        f"- The engine's WebAssembly: raw {commas(old_raw)} to {commas(new_raw)} ({commas(raw)} now), "
        f"gzipped {commas(old_gz)} to {commas(new_gz)} ({commas(gz)} now), in `mise-tasks/engine/generated`."
    )


def lower_first_load(measured: int, lines: list[str]) -> None:
    text = WEB_TASK.read_text()
    m = FIRST_LOAD.search(text)
    old = int(m.group(2))
    new = min(old, up(measured + 10_000, 10_000))
    if new == old:
        return
    WEB_TASK.write_text(FIRST_LOAD.sub(rf"\g<1>{new}", text, count=1))
    lines.append(f"- The web's first load: {commas(old)} to {commas(new)} bytes ({commas(measured)} now), in `mise-tasks/web/check`.")


def lower_test_dupes(lines: list[str]) -> None:
    path = "scripts/ci/test_dupes_baseline.json"
    subprocess.run([sys.executable, str(ROOT / "scripts/ci/test_dupes.py"), "--write"], check=True, capture_output=True)
    changed = subprocess.run(["git", "-C", str(ROOT), "diff", "--quiet", "--", path]).returncode
    if changed:
        lines.append(f"- The duplicated tests' baseline, `{path}` (`test_dupes.py --write`).")


def main(argv: list[str]) -> int:
    lines: list[str] = []
    lower_wasm(lines)
    if "--first-load" in argv:
        lower_first_load(int(argv[argv.index("--first-load") + 1]), lines)
    lower_test_dupes(lines)
    summary = "\n".join(lines) if lines else "Nothing shrank."
    print(summary)
    if "--summary" in argv:
        Path(argv[argv.index("--summary") + 1]).write_text(summary + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
