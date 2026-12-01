#!/usr/bin/env python3
"""The simulator to test on, by its id: one device of each kind, on one iOS.

    xcrun simctl list devices available -j | scripts/dev/newest_simulator.py iPhone|iPad|"iPhone Duo" [<iOS version>]

Prints the udid, or nothing and why when this Mac or runner has no such
simulator. The one pick for simulators.sh, check.sh, validate-wave.sh and
ci.yml, so CI and the Mac test on the same device and iOS.

The iOS is .tool-versions' `ios-simulator`, the runtime of its `xcode`;
the devices are named below. Nothing is ranked or guessed: a pick by
"newest" took a runtime CI's runner kept from before (every iPad shard ran
on iOS 27.0 beside Xcode 27.2, runs 46612160227 to 46665683205), and the
"A20 Pro" mini for a Pro, and would have taken the iPhone 18e over the
18 Pro. The iPad is the mini: XCTest's accessibility audit ran out of its
time on CI's runner on the 13-inch, on 27.0 and on 27.2 (run 46684514796),
and on the 11-inch (46659473652); on the mini it does not. A bump of Xcode
bumps `ios-simulator` with it, and these names where that Xcode has others.

A version given ("27.0") is taken instead, for repro-ios.sh to run where a
CI job ran.
"""

import json
import re
import subprocess
import sys
from pathlib import Path

DEVICES = {"iPhone": "iPhone 18 Pro", "iPad": "iPad mini (A20 Pro)", "iPhone Duo": "iPhone Duo"}


def pinned_ios() -> str:
    """.tool-versions' ios-simulator, "27.2"."""
    tool = Path(__file__).resolve().parents[2] / "scripts/build/toolchain.sh"
    return subprocess.run([str(tool), "get", "ios-simulator"], capture_output=True, text=True, check=True).stdout.strip()


def main() -> int:
    kind = sys.argv[1] if len(sys.argv) > 1 else "iPhone"
    if kind not in DEVICES:
        print(f"newest_simulator.py: a kind is one of {', '.join(DEVICES)}, not {kind}", file=sys.stderr)
        return 64
    ios = sys.argv[2] if len(sys.argv) > 2 else pinned_ios()
    name = DEVICES[kind]
    # A runtime's key ends in iOS-27-2, or iOS-27-2-iPhone19-4 for a device-specific build.
    runtime = re.compile(rf"\.iOS-{ios.replace('.', '-')}(-|$)")
    for key, devices in json.load(sys.stdin)["devices"].items():
        if runtime.search(key):
            for device in devices:
                if device["name"] == name:
                    print(device["udid"])
                    return 0
    print(f"newest_simulator.py: no {name} simulator on iOS {ios} (.tool-versions' ios-simulator)", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
