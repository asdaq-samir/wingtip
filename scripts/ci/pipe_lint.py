#!/usr/bin/env python3
"""No early-exit reader after a producer in a pipeline under pipefail, in
scripts/ci (guards.sh; docs/CI.md, "Guards").

`producer | head -1` and `producer | grep -q x` end as soon as they have their
line; a producer still writing then dies of SIGPIPE (141), and under
`set -o pipefail` the pipeline fails though nothing did: with `set -e` the
script stops (a passing iOS shard killed so, 2026-11-30), and in an `if` or
after `!` the answer flips (lib.sh's `touches` read a long diff as no match).
Read the whole input instead: `sed -n 1p`, `sed -n 1,6p`, `grep x > /dev/null`,
or `grep -q x < <(producer)`; or end the line with `|| true` where its status
does not matter. A line may say `# pipefail-safe: <why>`.

  pipe_lint.py [FILE...]   every scripts/ci/*.sh by default; exit 1 on a finding

pipe_lint_allow.txt lists files not yet fixed, each with its owner's
TODO; it only shrinks.
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
EARLY = re.compile(r"\|\s*(head\b[^|]*|grep\s+(?:-\w*[qm]\w*|--quiet|--max-count)\b[^|]*)")
PIPEFAIL = re.compile(r"pipefail|lib\.sh")


def allowed() -> set[str]:
    f = Path(__file__).with_name("pipe_lint_allow.txt")
    lines = f.read_text().splitlines() if f.is_file() else []
    return {line.split()[0] for line in lines if line.strip() and not line.startswith("#")}


def logical(text: str):
    """Each command line with its continuations, and where it starts."""
    buf, start = "", 0
    for n, line in enumerate(text.splitlines(), 1):
        if not buf:
            start = n
        if line.lstrip().startswith("#") and not buf:
            continue
        buf += " " + line.strip()
        if buf.endswith(("\\", "|", "&&", "||")):
            buf = buf.rstrip("\\")
            continue
        yield start, buf.strip()
        buf = ""
    if buf:
        yield start, buf.strip()


def findings(path: Path) -> list[str]:
    text = path.read_text()
    if not PIPEFAIL.search(text):
        return []
    out = []
    for n, line in logical(text):
        m = EARLY.search(line)
        if not m or "pipefail-safe" in line or re.search(r"\|\|\s*true\b", line[m.end() :]):
            continue
        where = path.relative_to(ROOT) if path.is_relative_to(ROOT) else path
        out.append(
            f"{where}:{n}: `| {m.group(1)[:30].strip()}` after a producer under pipefail: "
            "it can exit early and kill the producer (SIGPIPE), failing the pipeline; "
            "read all of it (sed -n 1p, grep ... > /dev/null) or end with || true"
        )
    return out


def main(argv: list[str]) -> int:
    files = [Path(a).resolve() for a in argv[1:]] or sorted((ROOT / "scripts/ci").glob("*.sh"))
    skip = allowed()
    problems = [p for f in files if not f.is_relative_to(ROOT) or str(f.relative_to(ROOT)) not in skip for p in findings(f)]
    for p in problems:
        print(p)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
