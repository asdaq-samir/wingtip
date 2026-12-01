#!/usr/bin/env python3
"""Fails an iOS job that ran no test (docs/CI.md, "Tests ran"): the phones'
result bundles and swift test's xunit, which mikepenz/action-junit-report
(ci.yml's `require_tests`) cannot read for the other areas' JUnit.

  tests_ran.py report KIND PATH... [--expect]
      KIND: junit (a file or folder of JUnit XML) or xcresult (a result
      bundle, through xcresulttool); --expect makes none a failure.

A skipped test is not counted.
"""

from __future__ import annotations

import json
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


def junit(paths: list[str]) -> int:
    files: list[Path] = []
    for p in map(Path, paths):
        files += sorted(p.rglob("*.xml")) if p.is_dir() else [p] if p.is_file() else []
    return sum(1 for f in files for case in ET.parse(f).getroot().iter("testcase") if case.find("skipped") is None)


def xcresult(paths: list[str]) -> int:
    n = 0
    for p in filter(Path.exists, map(Path, paths)):
        out = subprocess.run(
            ["xcrun", "xcresulttool", "get", "test-results", "summary", "--path", str(p), "--format", "json"],
            check=True,
            capture_output=True,
            text=True,
        ).stdout
        s = json.loads(out)
        n += int(s.get("totalTestCount", 0)) - int(s.get("skippedTests", 0))
    return n


def main(argv: list[str]) -> int:
    count = {"junit": junit, "xcresult": xcresult}.get(argv[2] if len(argv) > 2 else "")
    if argv[1:2] != ["report"] or not count:
        raise SystemExit(__doc__)
    paths = [a for a in argv[3:] if a != "--expect"]
    n = count(paths)
    print(f"tests ran: {n} ({argv[2]}: {' '.join(paths)})")
    if "--expect" in argv and n == 0:
        print(f"::error title=No tests ran::the {argv[2]} report ({' '.join(paths)}) counts no test run")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
