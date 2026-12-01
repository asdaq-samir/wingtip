#!/usr/bin/env python3
"""Every job of ci.yml is in "CI passed"'s needs, and in the night issue's,
unless it is named here with why (guards.sh; docs/CI.md, "Guards"). Both
lists are kept by hand: a test job left out of `passed` fails nothing when
it is red, and one left out of `night-issue` is never reported.

  ci_gates.py [ci.yml]   exit 1 naming each job a gate leaves out

The standard library only: a job is a two-space key under `jobs:`, its needs
the `needs:` line (a [list], one name, or a `- name` list under it).
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

WORKFLOW = Path(__file__).resolve().parents[2] / ".github/workflows/ci.yml"
# The jobs no gate waits for, each with why.
NOT_GATED = {
    "passed": "the gate itself",
    "night-issue": "reports the night once every gated job is done",
    "cache-prune": "housekeeping after the gate",
    "images": "main's push only: builds images, tests nothing",
    "caches": "main's push only: fills caches, tests nothing",
    "e2e-images": "main's push and the night: builds the suite's images, tests nothing",
    "e2e-timings": "main's full run: merges the shards' seconds, tests nothing",
    "ios-timings": "main's full run: merges the iOS shards' seconds, tests nothing",
}
# Waited for by the night issue only: a verdict on reds that already failed e2e.
NIGHT_ONLY = {"e2e-again"}


def jobs(text: str) -> dict[str, list[str]]:
    found: dict[str, list[str]] = {}
    body = text.split("\njobs:\n", 1)[1]
    job, listing = None, False
    for line in body.splitlines():
        if m := re.match(r"^  ([A-Za-z0-9_-]+):\s*$", line):
            job, listing = m.group(1), False
            found[job] = []
        elif job and (m := re.match(r"^    needs:\s*(.*)$", line)):
            value = m.group(1).strip()
            listing = not value
            found[job] = [n.strip() for n in value.strip("[]").split(",") if n.strip()]
        elif job and listing and (m := re.match(r"^      - ([A-Za-z0-9_-]+)\s*$", line)):
            found[job].append(m.group(1))
        elif listing and not line.startswith("      "):
            listing = False
    return found


def problems(found: dict[str, list[str]]) -> list[str]:
    out = []
    gated = set(found) - set(NOT_GATED)
    for gate, want in (("passed", gated - NIGHT_ONLY), ("night-issue", gated)):
        if gate not in found:
            out.append(f"ci.yml has no `{gate}` job")
            continue
        for job in sorted(want - set(found[gate])):
            out.append(f"`{job}` is not in `{gate}`'s needs: add it, or name it in ci_gates.py's NOT_GATED with why")
    for job in sorted(set(NOT_GATED) - set(found)):
        out.append(f"ci_gates.py names `{job}`, which ci.yml no longer has")
    return out


def main(argv: list[str]) -> int:
    path = Path(argv[1]) if len(argv) > 1 else WORKFLOW
    found = problems(jobs(path.read_text()))
    for p in found:
        print(f"::error title=CI gates::{p}")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
