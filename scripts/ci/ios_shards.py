#!/usr/bin/env python3
"""The xcodebuild -only-testing targets of one iOS test shard, one a line
(scripts/ci/ios.sh, SHARD=i/n): the UI test classes split over n runners
by their seconds on the night's iPad (ios_test_times.json, from its result
bundle: `xcrun xcresulttool get test-results tests`), each class to the
runner with the fewest seconds so far, longest first; a class not timed
yet counts 60 s. The unit tests (WingtipTests, about 15 s in all) go to
the first shard. Within a runner xcodebuild's parallel testing spreads the
classes over its simulator's clones.
"""

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DECLARES = re.compile(r"^(?:final )?class (\w+): XCTestCase", re.M)


def shards(n: int) -> list[list[str]]:
    times = json.loads((ROOT / "scripts/ci/ios_test_times.json").read_text())
    classes = sorted({c for f in (ROOT / "apps/ios/WingtipUITests").glob("*.swift") for c in DECLARES.findall(f.read_text())})
    load = [0.0] * n
    out: list[list[str]] = [[] for _ in range(n)]
    out[0].append("WingtipTests")
    load[0] += times.get("WingtipTests", 15)
    for c in sorted(classes, key=lambda c: -times.get(c, 60)):
        i = load.index(min(load))
        out[i].append(f"WingtipUITests/{c}")
        load[i] += times.get(c, 60)
    return out


if __name__ == "__main__":
    i, n = (int(x) for x in sys.argv[1].split("/"))
    print("\n".join(shards(n)[i - 1]))
