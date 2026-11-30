#!/usr/bin/env python3
"""The browser suite's shards, balanced by each test's measured seconds
rather than Playwright's --shard, which splits by count: on run
46428728597 the sixteen ran 6 to 28 minutes, the slowest setting the pace.

  plan TIMINGS     Playwright's `--list --reporter=json` on stdin; prints
                   {"1/n": [run, ...]}, each run the arguments of one
                   `playwright test` (test locations, file:line, and for a
                   location split by project its --project). Each
                   location costs its seconds in TIMINGS (a new one the
                   median a test, times its tests); one over half a
                   shard's share (the iOS audit's loop, every screen at one
                   line) is split into one unit a project. The units go
                   longest first to the shard with the fewest seconds so
                   far. n: enough shards for about SHARD_S (360) seconds of
                   tests each on two workers, at most MAX_SHARDS (16).
  count LOCATIONS  the tests the listing on stdin has at those locations.
  merge REPORT...  Playwright JSON reports (the night's shards'); prints
                   the timings, {"e2e/a.spec.ts:12": {"mobile": seconds}},
                   every try added up.
"""

import json
import math
import os
import statistics
import sys

WORKERS = 2


def specs(suite: dict):
    yield from suite.get("specs", [])
    for child in suite.get("suites", []):
        yield from specs(child)


def location(spec: dict) -> str:
    # The report's file is relative to the config's rootDir, its testDir
    # (apps/web/e2e); the location as the list reporter and the CLI name it.
    file = spec["file"] if spec["file"].startswith("e2e/") else f"e2e/{spec['file']}"
    return f"{file}:{spec['line']}"


def listed(report: dict) -> dict[str, dict[str, int]]:
    tests: dict[str, dict[str, int]] = {}
    for suite in report["suites"]:
        for spec in specs(suite):
            for t in spec["tests"]:
                per = tests.setdefault(location(spec), {})
                per[t["projectName"]] = per.get(t["projectName"], 0) + 1
    return tests


def plan(timings: dict[str, dict[str, float]], tests: dict[str, dict[str, int]]) -> dict[str, list[str]]:
    known = [timings[loc][p] / c for loc, per in tests.items() for p, c in per.items() if p in timings.get(loc, {})]
    each = statistics.median(known) if known else 20.0
    cost = {(loc, p): timings.get(loc, {}).get(p, each * c) for loc, per in tests.items() for p, c in per.items()}
    total = sum(cost.values())
    n = math.ceil(total / WORKERS / int(os.environ.get("SHARD_S", "360")))
    n = max(1, min(int(os.environ.get("MAX_SHARDS", "16")), n, len(tests)))
    units: dict[tuple[str, str | None], float] = {}
    for loc, per in tests.items():
        whole = sum(cost[(loc, p)] for p in per)
        if whole > total / n / 2 and len(per) > 1:
            units.update({(loc, p): cost[(loc, p)] for p in per})
        else:
            units[(loc, None)] = whole
    load = [0.0] * n
    shards: list[list[tuple[str, str | None]]] = [[] for _ in range(n)]
    for unit in sorted(units, key=lambda u: (-units[u], u[0], u[1] or "")):
        i = load.index(min(load))
        shards[i].append(unit)
        load[i] += units[unit]
    out: dict[str, list[str]] = {}
    for i, shard in enumerate(shards):
        runs = [" ".join(sorted(loc for loc, p in shard if p is None))]
        for project in sorted({p for _, p in shard if p}):
            runs.append(f"--project={project} " + " ".join(sorted(loc for loc, p in shard if p == project)))
        out[f"{i + 1}/{n}"] = [r for r in runs if r]
        print(f"e2e_shards: {i + 1}/{n} {len(shard)} units, {load[i] / WORKERS / 60:.1f} min expected", file=sys.stderr)
    return out


def merge(paths: list[str]) -> dict[str, dict[str, float]]:
    out: dict[str, dict[str, float]] = {}
    for path in paths:
        for suite in json.load(open(path))["suites"]:
            for spec in specs(suite):
                for t in spec["tests"]:
                    per = out.setdefault(location(spec), {})
                    seconds = sum(r.get("duration", 0) for r in t.get("results", [])) / 1000
                    per[t["projectName"]] = round(per.get(t["projectName"], 0) + seconds, 1)
    return dict(sorted(out.items()))


if __name__ == "__main__":
    if sys.argv[1] == "count":
        tests = listed(json.load(sys.stdin))
        print(sum(sum(tests.get(loc, {}).values()) for loc in sys.argv[2].split()))
    elif sys.argv[1] == "plan":
        path = sys.argv[2]
        timings = json.load(open(path)) if os.path.exists(path) else {}
        print(json.dumps(plan(timings, listed(json.load(sys.stdin)))))
    else:
        print(json.dumps(merge(sys.argv[2:]), indent=0))
