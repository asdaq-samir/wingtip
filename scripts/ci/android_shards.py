#!/usr/bin/env python3
"""The Android instrumented test classes one emulator shard runs (ci.yml's
android-device matrix; android_device_tests.sh), split by class and
balanced by measured time: each class's seconds on CI's emulator are in
android_shards.json, written from a run's results (--write), and the
classes are dealt longest first, each to the shard with the least so far.
A class with no time yet (a new one) goes to the smallest shard after
them, so it is run somewhere before it is ever measured.

  python3 scripts/ci/android_shards.py 1/2                the classes of shard 1 of 2, comma-separated
  python3 scripts/ci/android_shards.py --plan 2           every shard's classes and seconds
  python3 scripts/ci/android_shards.py --write RESULTS... the times from JUnit XML (android_instrument.py's)
"""

from __future__ import annotations

import json
import re
import sys
import xml.etree.ElementTree as ET
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SOURCES = ROOT / "apps/android/app/src/androidTest"
TIMES = Path(__file__).with_name("android_shards.json")


def classes() -> list[str]:
    """Every androidTest class with a @Test, by its full name."""
    found = []
    for path in sorted(SOURCES.rglob("*.kt")):
        text = path.read_text()
        if "@Test" not in text:
            continue
        package = re.search(r"^package\s+([\w.]+)", text, re.M)
        for name in re.findall(r"^(?:@\S+\s+)*class\s+(\w+)", text, re.M):
            found.append(f"{package.group(1)}.{name}" if package else name)
    return found


def plan(count: int) -> list[tuple[float, list[str]]]:
    times = json.loads(TIMES.read_text())
    every = classes()
    known = sorted((c for c in every if c in times), key=lambda c: (-times[c], c))
    shards: list[tuple[float, list[str]]] = [(0.0, []) for _ in range(count)]
    for name in known + sorted(c for c in every if c not in times):
        i = min(range(count), key=lambda k: (shards[k][0], k))
        total, names = shards[i]
        shards[i] = (total + times.get(name, 0.0), names + [name])
    return shards


def write(paths: list[str]) -> None:
    seconds: dict[str, float] = defaultdict(float)
    for path in paths:
        for case in ET.parse(path).getroot().iter("testcase"):
            seconds[case.get("classname") or ""] += float(case.get("time") or 0)
    times = json.loads(TIMES.read_text())
    times.update({name: round(s, 1) for name, s in seconds.items() if name})
    TIMES.write_text(json.dumps(dict(sorted(times.items())), indent=1) + "\n")


def main(args: list[str]) -> None:
    if args[:1] == ["--write"]:
        write(args[1:])
    elif args[:1] == ["--plan"]:
        for i, (total, names) in enumerate(plan(int(args[1])), 1):
            print(f"shard {i}: {total:.1f} s, {', '.join(n.rsplit('.', 1)[-1] for n in names)}")
    elif len(args) == 1 and re.fullmatch(r"\d+/\d+", args[0]):
        index, count = map(int, args[0].split("/"))
        print(",".join(plan(count)[index - 1][1]))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
