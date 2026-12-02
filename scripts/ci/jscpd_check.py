#!/usr/bin/env python3
"""No new copy-paste: jscpd (MIT, .tool-versions' version) over the code in
apps/, services/, engine/ and tools/, in TypeScript, Python, Swift, Kotlin,
Java, Rust and C# (CLAUDE.md, "Simplicity rules").

jscpd reads the whole tree in a few seconds, so it always does; what fails
is a clone touching a file the change touches (`--base REF`, or files given,
against HEAD) where the pair of files has more clones than at REF. REF's
count is read live, jscpd over REF's tree (git archive), only when such a
pair has any: no baseline is kept, and a clone taken out stays out.

The threshold is scripts/ci/jscpd.json's 100 tokens over 5 lines: below it,
the 2026-11-12 tree's hits were Compose and Spring boilerplate (365 Kotlin
pairs at 50 tokens); at it, 44 pairs, each a real copy (FlightDto beside
FlightSummaryDto, the two photo models, the two weather bars). Tests,
fixtures and generated files are left out; their generators are checked.

  python3 scripts/ci/jscpd_check.py --base FETCH_HEAD   clones touching the change (guards)
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CONFIG = ROOT / "scripts/ci/jscpd.json"
AREAS = ["apps", "services", "engine", "tools"]


def version() -> str:
    for line in (ROOT / ".tool-versions").read_text().splitlines():
        if line.startswith("jscpd "):
            return line.split()[1]
    raise SystemExit(".tool-versions has no jscpd line")


def full(root: Path, name: str) -> str:
    """jscpd names a file from the folder it was given (web/src/...): the repository's path."""
    for area in AREAS:
        if (root / area / name).is_file():
            return f"{area}/{name}"
    return name


def clones(root: Path = ROOT) -> list[dict]:
    if not shutil.which("npx"):
        print("jscpd: no npx here (CI runs it)")
        # Skipped on a Mac (no Node there), a failure in CI. A Mac skip exits 0:
        # guards.sh stops at any other code, so its 3 failed every guards run
        # on the Mac, and the pre-push hook with it (2026-11-30).
        sys.exit(1 if os.environ.get("GITHUB_ACTIONS") else 0)
    with tempfile.TemporaryDirectory() as out:
        run = subprocess.run(
            ["npx", "-y", f"jscpd@{version()}", "--config", str(CONFIG), "--output", out, *AREAS], cwd=root, capture_output=True, text=True
        )
        report = Path(out) / "jscpd-report.json"
        if not report.exists():
            print(run.stdout[-2000:], run.stderr[-2000:])
            sys.exit(2)
        found = []
        for d in json.loads(report.read_text())["duplicates"]:
            a, b = full(root, d["firstFile"]["name"]), full(root, d["secondFile"]["name"])
            found.append(
                {
                    "a": a,
                    "b": b,
                    "a_line": d["firstFile"]["start"],
                    "b_line": d["secondFile"]["start"],
                    "lines": d["lines"],
                    "tokens": d.get("tokens", 0),
                }
            )
        return found


def git(*args: str) -> list[str]:
    return subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, text=True, check=True).stdout.splitlines()


def pair(c: dict) -> str:
    return " | ".join(sorted((c["a"], c["b"])))


def clones_at(ref: str) -> Counter:
    """Each pair's clones in REF's tree."""
    with tempfile.TemporaryDirectory() as tree:
        archive = subprocess.run(["git", "-C", str(ROOT), "archive", ref, *AREAS], capture_output=True, check=True).stdout
        subprocess.run(["tar", "-x", "-C", tree], input=archive, check=True)
        return Counter(pair(c) for c in clones(Path(tree)))


def main(argv: list[str]) -> int:
    found = clones()
    counts = Counter(pair(c) for c in found)
    # The files the change touches: those given, else git's against BASE,
    # committed or not, and new ones. jscpd.json's ignore list already
    # keeps tests, fixtures and generated files out of every clone.
    base = argv[argv.index("--base") + 1] if "--base" in argv else "HEAD"
    files = [a for a in argv if not a.startswith("--") and a != base]
    if files:
        touched = {Path(f).resolve().relative_to(ROOT).as_posix() for f in files}
    else:
        touched = set(git("diff", "--name-only", "--diff-filter=AMR", base) + git("ls-files", "--others", "--exclude-standard"))
    mine = {p: n for p, n in counts.items() if any(f in touched for f in p.split(" | "))}
    before: Counter = Counter()
    if mine:
        rows = (r.split("\t") for r in git("diff", "--name-status", "--diff-filter=R", "--find-renames", "-l5000", base))
        moved = {r[2]: r[1] for r in rows if len(r) == 3}
        at = clones_at(base)
        # A file moved since the base keeps the clones it had under its old path.
        before = Counter({p: at[" | ".join(sorted(moved.get(f, f) for f in p.split(" | ")))] for p in mine})
    failed = False
    for p, n in sorted(mine.items()):
        if n > before[p]:
            failed = True
            for c in found:
                if pair(c) == p:
                    print(
                        f"::error file={c['a']},line={c['a_line']}::copied code: {c['lines']} lines ({c['tokens']} tokens) "
                        f"here are the same as {c['b']}:{c['b_line']}. Move them into one function both call "
                        f"({n} clone(s) between these files, {before[p]} at {base})."
                    )
    if failed:
        print("One home per helper (CLAUDE.md, 'Simplicity rules').")
        return 1
    print(f"jscpd: {len(touched)} changed file(s), no new clone against {base} ({len(found)} in the tree)")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
