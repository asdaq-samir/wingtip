#!/usr/bin/env python3
"""The browser suite's shards, balanced by each test's measured seconds
rather than Playwright's --shard, which splits by count: on run
46428728597 the sixteen ran 6 to 28 minutes, the slowest setting the pace.

  plan TIMINGS     Playwright's `--list --reporter=json` on stdin; prints
                   {"1/n": [argument, ...]}, the shard's arguments for its
                   one Playwright run: its test locations (file:line, every
                   project) and, when it holds part of a split location, a
                   --grep keeping that file's tests to its projects (one
                   run, so its two workers stay busy to the end; two runs
                   one after the other each idled a worker at its tail,
                   run 46452324484). Each location costs its seconds in
                   TIMINGS, main's last full run's (ci.yml's e2e-timings
                   saves them in CI's cache; a new one the median a test,
                   times its tests; no file, 20 s a test: a split by count);
                   one over half a shard's share, alone in its file (the
                   iOS audit's loop, every screen at one line), is split
                   into one unit a project. The units go longest first to
                   the shard with the fewest seconds so far. n: enough shards for about SHARD_S (360) seconds of
                   tests each on two workers, at most MAX_SHARDS (16);
                   with MIN_TESTS, one for each MIN_TESTS tests (times
                   REPEAT) instead, as the no-stack runners are counted.
  count LOCATIONS  the tests the listing on stdin has at those locations.

plan and count take --only REGEX or --except REGEX: the tests whose grep
title (Playwright's: " <project> <file> <describes> <title> <tags>") it
matches, or does not, as a --grep or --grep-invert would keep them; that is
how ci.yml's one plan (e2e_plan.sh) splits one listing between the stack's
shards and the no-stack ones (recorded-specs.mjs --stack-grep).
  merge REPORT...  Playwright JSON reports (main's full run's shards'); prints
                   the timings, {"e2e/a.spec.ts:12": {"mobile": seconds}},
                   every try added up.
"""

import json
import math
import os
import re
import statistics
import sys

WORKERS = 2


def specs(suite: dict, path: tuple[str, ...] = ()):
    """Each spec with the titles of the suites it is in (its file's first)."""
    path = (*path, suite.get("title", ""))
    for spec in suite.get("specs", []):
        yield spec, path
    for child in suite.get("suites", []):
        yield from specs(child, path)


def location(spec: dict) -> str:
    # The report's file is relative to the config's rootDir, its testDir
    # (apps/web/e2e); the location as the list reporter and the CLI name it.
    file = spec["file"] if spec["file"].startswith("e2e/") else f"e2e/{spec['file']}"
    return f"{file}:{spec['line']}"


def keeper(args: list[str]):
    """--only REGEX / --except REGEX as a test of a grep title; none, all kept."""
    if len(args) == 2 and args[0] in ("--only", "--except"):
        rx, only = re.compile(args[1]), args[0] == "--only"
        return lambda title: bool(rx.search(title)) == only
    return lambda title: True


def listed(report: dict, keep=lambda title: True) -> dict[str, dict[str, int]]:
    tests: dict[str, dict[str, int]] = {}
    for suite in report["suites"]:
        for spec, path in specs(suite):
            # The JSON report names a tag without its @ (Playwright's json.ts).
            tags = ["@" + t.removeprefix("@") for t in spec.get("tags", [])]
            for t in spec["tests"]:
                if not keep(" ".join(["", t["projectName"], *path, spec["title"], *tags])):
                    continue
                per = tests.setdefault(location(spec), {})
                per[t["projectName"]] = per.get(t["projectName"], 0) + 1
    return tests


def plan(timings: dict[str, dict[str, float]], tests: dict[str, dict[str, int]]) -> dict[str, list[str]]:
    known = [timings[loc][p] / c for loc, per in tests.items() for p, c in per.items() if p in timings.get(loc, {})]
    each = statistics.median(known) if known else 20.0
    cost = {(loc, p): timings.get(loc, {}).get(p, each * c) for loc, per in tests.items() for p, c in per.items()}
    total = sum(cost.values())
    n = math.ceil(total / WORKERS / int(os.environ.get("SHARD_S", "360")))
    if os.environ.get("MIN_TESTS"):
        count = sum(c for per in tests.values() for c in per.values()) * int(os.environ.get("REPEAT") or 1)
        n = math.ceil(count / int(os.environ["MIN_TESTS"]))
    n = max(1, min(int(os.environ.get("MAX_SHARDS", "16")), n, len(tests)))
    units: dict[tuple[str, str | None], float] = {}
    files = [loc.rsplit(":", 1)[0] for loc in tests]
    for loc, per in tests.items():
        whole = sum(cost[(loc, p)] for p in per)
        alone = files.count(loc.rsplit(":", 1)[0]) == 1
        if whole > total / n / 2 and len(per) > 1 and alone:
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
        args = sorted({loc for loc, _ in shard})
        split = sorted({loc for loc, p in shard if p})
        if split:
            # Every test outside the split files, and theirs in this shard's
            # projects: Playwright greps " <project> <file> <titles> <tags>",
            # the file relative to the testDir.
            names = [re.escape(loc.rsplit(":", 1)[0].removeprefix("e2e/")) for loc in split]
            keep = []
            for loc, name in zip(split, names):
                projects = "|".join(re.escape(p) for p in sorted({p for at, p in shard if at == loc and p}))
                keep.append(rf"^\s*(?:{projects})\s+{name}\s")
            args.append(rf"--grep=^(?!.*\s(?:{'|'.join(names)})\s)|" + "|".join(keep))
        out[f"{i + 1}/{n}"] = args
        print(f"e2e_shards: {i + 1}/{n} {len(shard)} units, {load[i] / WORKERS / 60:.1f} min expected", file=sys.stderr)
    return out


def merge(paths: list[str]) -> dict[str, dict[str, float]]:
    out: dict[str, dict[str, float]] = {}
    for path in paths:
        for suite in json.load(open(path))["suites"]:
            for spec, _ in specs(suite):
                for t in spec["tests"]:
                    per = out.setdefault(location(spec), {})
                    seconds = sum(r.get("duration", 0) for r in t.get("results", [])) / 1000
                    per[t["projectName"]] = round(per.get(t["projectName"], 0) + seconds, 1)
    return dict(sorted(out.items()))


if __name__ == "__main__":
    if sys.argv[1] == "count":
        tests = listed(json.load(sys.stdin), keeper(sys.argv[3:]))
        print(sum(sum(tests.get(loc, {}).values()) for loc in sys.argv[2].split()))
    elif sys.argv[1] == "plan":
        path = sys.argv[2]
        # The seed when no cache came back, as ios_shards.py's SEED.
        path = path if os.path.exists(path) else os.path.join(os.path.dirname(__file__), "e2e_timings.json")
        timings = json.load(open(path)) if os.path.exists(path) else {}
        tests = listed(json.load(sys.stdin), keeper(sys.argv[3:]))
        print(json.dumps(plan(timings, tests) if tests else {}))
    else:
        print(json.dumps(merge(sys.argv[2:]), indent=0))
