#!/usr/bin/env python3
"""The iOS simulator runtimes this Xcode has, for the night issue and repro-ios.sh.

    xcrun simctl list runtimes available -j | scripts/dev/ios_runtime.py            newest: "iOS 27.0 (24A5260i)"
    xcrun simctl list runtimes available -j | scripts/dev/ios_runtime.py has 27.0   exit 0 when installed

The newest is what newest_simulator.py's pick runs on a runner that has
one runtime; CI prints it (ios.sh, ci.yml's "ran" step) so a phone failure
can be rerun on the Mac on the same runtime (docs/CI.md, "Reproducing a failure").
"""

import json
import sys


def main() -> int:
    runtimes = [r for r in json.load(sys.stdin)["runtimes"] if r.get("platform") == "iOS" and r.get("isAvailable")]
    if sys.argv[1:2] == ["has"]:
        return 0 if any(r["version"] == sys.argv[2] for r in runtimes) else 1
    if runtimes:
        newest = max(runtimes, key=lambda r: [int(n) for n in r["version"].split(".")])
        print(f"iOS {newest['version']} ({newest['buildversion']})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
