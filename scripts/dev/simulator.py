#!/usr/bin/env python3
"""The simulator to test on, by its id: one device of each kind, on one iOS.

    xcrun simctl list devices available -j | scripts/dev/simulator.py iPhone|iPad|"iPhone Duo" [<iOS version>]

Prints the udid, or nothing and why when this Mac or runner has no such
simulator. The one pick for simulators.sh, check.sh, validate-wave.sh and
ci.yml, so CI and the Mac test on the same device and iOS.

The iOS is the selected Xcode's own (its simulator SDK's version: Xcode
27.2's iOS 27.2), so it moves only with the machine's default Xcode; the
devices are named below. A pick by "newest" that compared names, not
runtimes, ran every iPad shard on iOS 27.0, a runtime CI's runner keeps
beside Xcode 27.2's (runs 46612160227 to 46665683205). The iPad is the
mini: XCTest's accessibility audit ran out of its time on CI's runner on
the 13-inch, on 27.0 and on 27.2 (run 46684514796); on the mini it does not.

A version given ("27.0") is taken instead, for repro-ios.sh to run where a
CI job ran.
"""

import json
import re
import subprocess
import sys

DEVICES = {"iPhone": "iPhone 18 Pro", "iPad": "iPad mini (A20 Pro)", "iPhone Duo": "iPhone Duo"}


def xcode_ios() -> str:
    """The selected Xcode's simulator SDK version, "27.2"."""
    done = subprocess.run(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"], capture_output=True, text=True, check=True)
    return done.stdout.strip()


def main() -> int:
    kind = sys.argv[1] if len(sys.argv) > 1 else "iPhone"
    if kind not in DEVICES:
        print(f"simulator.py: a kind is one of {', '.join(DEVICES)}, not {kind}", file=sys.stderr)
        return 64
    ios = sys.argv[2] if len(sys.argv) > 2 else xcode_ios()
    name = DEVICES[kind]
    # A runtime's key ends in iOS-27-2, or iOS-27-2-iPhone19-4 for a device-specific build.
    runtime = re.compile(rf"\.iOS-{ios.replace('.', '-')}(-|$)")
    for key, devices in json.load(sys.stdin)["devices"].items():
        if runtime.search(key):
            for device in devices:
                if device["name"] == name:
                    print(device["udid"])
                    return 0
    print(f"simulator.py: no {name} simulator on iOS {ios} (the selected Xcode's)", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
