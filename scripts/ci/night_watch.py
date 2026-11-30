#!/usr/bin/env python3
"""What the night ran on and which caches it found, against the nights
before (night_issue.sh; docs/CI.md, "The night's record").

  night_watch.py scan < logs       {"caches": {prefix: hit|miss}, "versions": {...}}
      from every job's log, each after a "### JOB <name>" line: the cache
      actions' "Cache restored from key" / "Cache not found for input keys",
      the runner images ("Image:" and "Version:" under "Runner Image"), the
      tool caches' Node, Python and Java and rustc's version; and from the
      environment the job outputs ci.yml passes (XCODE, RUNTIME, BROWSERS,
      PLAYWRIGHT_IMAGE, ANDROID_API).
  night_watch.py record PREV NOW SCAN COUNTS GREEN FULL
      the new record (NOW, a folder) from the last one (PREV, a folder, may
      be empty) and prints the issue's lines: "top:" each version changed
      since the last green night, "infra:" each cache prefix missed two
      nights running. The versions move only on a green night, the test
      counts (COUNTS, tests-ran's JSON) only on a green full one, the misses
      every night.

A cache never restored night after night is a restore whose key or paths
differ from its save's (the Android and iOS builds, 2026-11-30: a cache's
version is a hash of its paths, so a restore listing others never finds it).
"""

from __future__ import annotations

import json
import os
import re
import sys
from pathlib import Path

HIT = re.compile(r"Cache restored from key: (\S+)")
MISS = re.compile(r"Cache not found for input keys: ([^,\s]+)")
TOOLS = {
    "Node": re.compile(r"hostedtoolcache/node/(\d+\.\d+\.\d+)/"),
    "Python": re.compile(r"hostedtoolcache/Python/(\d+\.\d+\.\d+)/"),
    "Java": re.compile(r"hostedtoolcache/Java_\w+_jdk/([\w.+-]+?)/"),
    "Rust": re.compile(r"\brustc (\d+\.\d+\.\d+)\b"),
}
FROM_ENV = {
    "XCODE": "Xcode",
    "RUNTIME": "iOS simulator runtime",
    "BROWSERS": "Playwright's browsers",
    "PLAYWRIGHT_IMAGE": "Playwright's image",
    "ANDROID_API": "Android emulator API",
}


def prefix(key: str) -> str:
    """A key less its trailing hashes, numbers and run ids: one kind of cache."""
    parts = key.split("-")
    while len(parts) > 1 and re.fullmatch(r"[0-9a-f]{7,}|\d+", parts[-1]):
        parts.pop()
    return "-".join(parts)


def scan(text: str, env: dict[str, str]) -> dict:
    caches: dict[str, str] = {}
    versions: dict[str, str] = {}
    image = None
    for line in text.splitlines():
        if m := HIT.search(line):
            caches[prefix(m.group(1))] = "hit"
        elif m := MISS.search(line):
            caches.setdefault(prefix(m.group(1)), "miss")
        elif m := re.match(r"\s*Image: (\S+)", line):
            image = m.group(1)
        elif image and (m := re.match(r"\s*Version: (\S+)", line)):
            versions[f"runner {image}"] = m.group(1)
            image = None
        for name, pattern in TOOLS.items():
            if name not in versions and (m := pattern.search(line)):
                versions[name] = m.group(1)
    for var, name in FROM_ENV.items():
        if env.get(var):
            versions[name] = env[var]
    return {"caches": caches, "versions": versions}


def load(folder: Path, name: str) -> dict:
    f = folder / name
    try:
        return json.loads(f.read_text()) if f.is_file() else {}
    except ValueError:
        return {}


def record(prev: Path, now: Path, found: dict, counts: dict, green: bool, full: bool) -> list[str]:
    was_versions = load(prev, "versions.json")
    was_misses = set(load(prev, "misses.json").get("misses", []))
    misses = sorted(p for p, s in found["caches"].items() if s == "miss")
    lines = [
        f"top: {k}: {was_versions[k]} → {v}" for k, v in sorted(found["versions"].items()) if k in was_versions and was_versions[k] != v
    ]
    lines += [
        f"infra: cache `{p}` was not restored two nights running: its restore's key or paths differ from its save's, or nothing saves it"
        for p in misses
        if p in was_misses
    ]
    now.mkdir(parents=True, exist_ok=True)
    (now / "versions.json").write_text(json.dumps(found["versions"] if green else was_versions, indent=1))
    (now / "misses.json").write_text(json.dumps({"misses": misses}, indent=1))
    keep = counts if green and full and counts.get("counts") else load(prev, "counts.json")
    (now / "counts.json").write_text(json.dumps(keep, indent=1))
    return lines


def main(argv: list[str]) -> int:
    if len(argv) == 2 and argv[1] == "scan":
        print(json.dumps(scan(sys.stdin.read(), dict(os.environ)), sort_keys=True))
        return 0
    if len(argv) == 8 and argv[1] == "record":
        found = json.loads(Path(argv[4]).read_text())
        try:
            counts = json.loads(argv[5]) if argv[5].strip() else {}
        except ValueError:
            counts = {}
        print("\n".join(record(Path(argv[2]), Path(argv[3]), found, counts, argv[6] == "1", argv[7] == "1")))
        return 0
    sys.exit(__doc__)


if __name__ == "__main__":
    sys.exit(main(sys.argv))
