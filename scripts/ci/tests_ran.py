#!/usr/bin/env python3
"""How many tests a job ran, from its tool's own report, and whether that is
too few (docs/CI.md, "Tests ran"). A job that runs no test is green while
broken: the browser suite skipped on a full run, a stale string catalog that
stopped the iPhone's 900-odd tests before they started.

  tests_ran.py report KIND PATH... [--expect]
      count the report(s), print `tests ran: N` and, on GitHub, a notice
      titled "tests ran" that the run's tests-ran job adds up; --expect makes
      none a failure (a selection that was asked to run tests).
      KIND: junit (files or folders of JUnit XML: Vitest, pytest, nextest,
      Surefire, Gradle, am instrument, swift test's xunit), playwright (its
      JSON report), xcresult (a result bundle, through xcresulttool),
      nextest (its log: "Summary [...] N tests run: ...").
  tests_ran.py sum < jobs.tsv
      "name<TAB>conclusion<TAB>count" a job (count empty when it reported
      none) to {"counts": {group: n}, "failed": [group, ...]}.
  tests_ran.py compare BASELINE CURRENT AREAS
      each group the run's areas (a JSON list) expect against the last green
      full night's counts (BASELINE, {"run": id, "counts": {...}}; a missing
      file compares nothing): none, or over 5% fewer, fails, named.

A skipped test is not counted. A group is a job's name before " (", the
shards of one suite together, but for a Python service's leg.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

# Fewer than this share of the last green full night's tests fails a group.
KEEP = 0.95
# The groups each area's jobs report as, on a full run. TODO(ios-fast): the
# iOS shards ("ios") once ios_test.sh reports its xcresult's count.
EXPECT = {
    "web": ["web"],
    "e2e": ["e2e"],
    "engine": ["engine"],
    "gateway": ["gateway"],
    "planner": ["python (planner)"],
    "wingtip": ["python (wingtip)"],
    "ingest": ["python (ingest)"],
    "weather": ["python (weather)"],
    "jobs": ["python (jobs)"],
    "ios": ["ios-logic"],
    "android": ["android", "android-device"],
}


def junit(paths: list[str]) -> int:
    files: list[Path] = []
    for p in map(Path, paths):
        files += sorted(p.rglob("*.xml")) if p.is_dir() else [p] if p.is_file() else []
    n = 0
    for f in files:
        try:
            root = ET.parse(f).getroot()
        except ET.ParseError as e:
            raise SystemExit(f"::error title=Tests ran::{f} is no JUnit XML: {e}") from e
        n += sum(1 for case in root.iter("testcase") if case.find("skipped") is None)
    return n


def playwright(paths: list[str]) -> int:
    n = 0

    def walk(suite: dict) -> None:
        nonlocal n
        for spec in suite.get("specs", []):
            for t in spec.get("tests", []):
                n += any(r.get("status") != "skipped" for r in t.get("results", []))
        for inner in suite.get("suites", []):
            walk(inner)

    for p in paths:
        if Path(p).is_file():
            for suite in json.loads(Path(p).read_text()).get("suites", []):
                walk(suite)
    return n


def xcresult(paths: list[str]) -> int:
    n = 0
    for p in paths:
        if not Path(p).exists():
            continue
        out = subprocess.run(
            ["xcrun", "xcresulttool", "get", "test-results", "summary", "--path", p, "--format", "json"],
            check=True,
            capture_output=True,
            text=True,
        ).stdout
        s = json.loads(out)
        n += int(s.get("totalTestCount", 0)) - int(s.get("skippedTests", 0))
    return n


def nextest(paths: list[str]) -> int:
    runs = [
        int(m.group(1))
        for p in paths
        if Path(p).is_file()
        for m in re.finditer(r"Summary \[[^\]]*\]\s+(\d+) tests? run:", Path(p).read_text(errors="replace"))
    ]
    return runs[-1] if runs else 0


def report(kind: str, paths: list[str], expect: bool) -> int:
    count = {"junit": junit, "playwright": playwright, "xcresult": xcresult, "nextest": nextest}.get(kind)
    if not count:
        raise SystemExit(__doc__)
    n = count(paths)
    print(f"tests ran: {n} ({kind}: {' '.join(paths)})")
    if os.environ.get("GITHUB_ACTIONS"):
        print(f"::notice title=tests ran::{n}")
    if expect and n == 0:
        print(
            f"::error title=No tests ran::the {kind} report ({' '.join(paths)}) counts no test run, "
            "where this job was asked to run some: a selection, a listing or a build that left them out"
        )
        return 1
    return 0


def group(name: str) -> str:
    return name if name.startswith("python (") else name.split(" (")[0]


def summed(lines: list[str]) -> dict:
    counts: dict[str, int] = {}
    failed: set[str] = set()
    for line in lines:
        name, conclusion, n = (line.split("\t") + ["", ""])[:3]
        g = group(name)
        if conclusion in ("failure", "cancelled", "timed_out"):
            failed.add(g)
        if n.strip():
            counts[g] = counts.get(g, 0) + int(n)
    return {"counts": counts, "failed": sorted(failed)}


def compare(baseline: dict, current: dict, areas: list[str]) -> list[str]:
    """Each expected group's count, a sentence for each that is none or over
    5% under the last green full night's; a group whose job failed is that
    job's red already."""
    was = baseline.get("counts", {})
    now = current.get("counts", {})
    problems = []
    for g in sorted({g for a in areas for g in EXPECT.get(a, [])}):
        if g in current.get("failed", []):
            continue
        n = now.get(g, 0)
        if n == 0:
            problems.append(f"{g} ran no tests (or reported none) on a full run")
        elif g in was and n < KEEP * was[g]:
            problems.append(
                f"{g} ran {n} tests, {was[g]} on the last green full night (run {baseline.get('run', '?')}): "
                f"{was[g] - n} fewer, over {100 - KEEP * 100:.0f}%"
            )
    return problems


def main(argv: list[str]) -> int:
    what = argv[1] if len(argv) > 1 else ""
    if what == "report" and len(argv) > 3:
        rest = [a for a in argv[3:] if a != "--expect"]
        return report(argv[2], rest, "--expect" in argv[3:])
    if what == "sum":
        print(json.dumps(summed(sys.stdin.read().splitlines()), sort_keys=True))
        return 0
    if what == "compare" and len(argv) == 5:
        base = Path(argv[2])
        baseline = json.loads(base.read_text()) if base.is_file() else {}
        current = json.loads(Path(argv[3]).read_text())
        for g, n in sorted(current.get("counts", {}).items()):
            print(f"{g}: {n} tests (last green full night: {baseline.get('counts', {}).get(g, '-')})")
        problems = compare(baseline, current, json.loads(argv[4]))
        for p in problems:
            print(f"::error title=Tests ran::{p}")
        return 1 if problems else 0
    raise SystemExit(__doc__)


if __name__ == "__main__":
    sys.exit(main(sys.argv))
