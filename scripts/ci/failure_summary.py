#!/usr/bin/env python3
"""The night's verdict on each red browser test (ci.yml's e2e-again and
scripts/ci/night_issue.sh): the tests a shard's Playwright run summary names
red, a --grep that runs each alone on its own project, and, from that rerun's
JSON report, whether each fails every time or only some.

  failure_summary.py reds < summaries        a browser shard's hard reds: "project<TAB>file:line"
  failure_summary.py grep < reds             a --grep for those reds, each on its own project
  failure_summary.py verdicts REPORT.json    "project<TAB>file:line<TAB>fails k/n, broken|flaky"
"""

from __future__ import annotations

import json
import re
import sys
from collections import defaultdict

# Playwright's own words for a red test: `[mobile] › e2e/x.spec.ts:82:1 › title`.
RED_TEST = re.compile(r"\[([\w-]+)\] › (e2e/\S+?\.spec\.ts:\d+)")


def reds(text: str) -> list[str]:
    """The `N failed` block of Playwright's run summaries: each test once."""
    found, on = [], False
    for line in text.splitlines():
        if re.match(r"^\s*\d+ failed", line):
            on = True
        elif re.match(r"^\s*\d+ [a-z]", line):
            on = False
        elif on and (m := RED_TEST.search(line)):
            found.append("\t".join(m.groups()))
    return list(dict.fromkeys(found))


def verdicts(report: dict) -> list[str]:
    """Each test's failures over its N runs with no retry: N of N broken, fewer flaky."""
    fails: dict[tuple[str, str], int] = defaultdict(int)
    seen: dict[tuple[str, str], int] = defaultdict(int)

    def walk(suite: dict) -> None:
        for spec in suite.get("specs", []):
            for t in spec.get("tests", []):
                key = (t["projectName"], f"e2e/{spec['file']}:{spec['line']}")
                for r in t.get("results", []):
                    seen[key] += 1
                    fails[key] += r.get("status") not in ("passed", "skipped")
        for inner in suite.get("suites", []):
            walk(inner)

    for suite in report.get("suites", []):
        walk(suite)
    out = []
    for (project, test), n in sorted(seen.items()):
        k = fails[(project, test)]
        word = "broken" if k == n else "flaky" if k else "passed every time"
        out.append(f"{project}\t{test}\tfails {k}/{n}, {word}")
    return out


def grep(lines: list[str]) -> str:
    """Each red on its own project alone: Playwright greps " <project> <file> <titles>",
    the file relative to the testDir, apps/web/e2e."""
    out = []
    for line in lines:
        project, test = line.split("\t")[:2]
        file = test.rsplit(":", 1)[0].removeprefix("e2e/")
        out.append(rf"^\s*{re.escape(project)}\s+{re.escape(file)}\s")
    return "|".join(out)


def main(argv: list[str]) -> None:
    what = argv[1] if len(argv) > 1 else ""
    if what == "reds":
        print("\n".join(reds(sys.stdin.read())))
    elif what == "grep":
        print(grep([line for line in sys.stdin.read().splitlines() if line.strip()]))
    elif what == "verdicts":
        with open(argv[2]) as f:
            print("\n".join(verdicts(json.load(f))))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv)
