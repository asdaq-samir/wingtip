#!/usr/bin/env python3
"""The browser specs split into shards by their expected wall time, for
ci.yml's e2e matrix (scripts/ci/e2e.sh, PLAN=1). Reads spec paths
(relative to apps/web) on stdin, every spec when none; prints a JSON list
of {"name": "i/n", "specs": "a b"}, at most CAP shards (argv[1]), as near
one spec a shard as the cap allows. A spec's weight is its test count,
the longest first into the lightest shard (LPT), so a shard's run is its
setup and about its slowest spec."""

import json
import re
import sys
from pathlib import Path

WEB = Path(__file__).resolve().parents[2] / "apps" / "web"
TEST = re.compile(r"^\s*test(?:\.(?:only|fixme|slow))?\(", re.M)


def main() -> None:
    cap = int(sys.argv[1])
    specs = sys.stdin.read().split() or sorted(str(p.relative_to(WEB)) for p in (WEB / "e2e").rglob("*.spec.ts"))
    weight = {s: max(1, len(TEST.findall((WEB / s).read_text()))) if (WEB / s).is_file() else 1 for s in specs}
    n = min(cap, len(specs))
    shards: list[list[str]] = [[] for _ in range(n)]
    load = [0] * n
    for spec in sorted(specs, key=lambda s: -weight[s]):
        i = load.index(min(load))
        shards[i].append(spec)
        load[i] += weight[spec]
    print(json.dumps([{"name": f"{i + 1}/{n}", "specs": " ".join(s)} for i, s in enumerate(shards)], separators=(",", ":")))


if __name__ == "__main__":
    main()
