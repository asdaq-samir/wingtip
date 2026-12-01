#!/usr/bin/env python3
"""The simulator to test on, by its id: the newest of a kind this Xcode has.

    xcrun simctl list devices available -j | scripts/dev/newest_simulator.py iPhone|iPad|"iPhone Duo" [<iOS version>]

Prints the udid, or nothing when the kind is not installed. The one pick
for simulators.sh, check.sh, validate-wave.sh and ci.yml.

Sorting by name put "iPhone Air" after every numbered model on Xcode 27.2,
so the tests ran on the Air rather than the newest iPhone. The pick is the
highest model number instead, and of that model the plain one before the
Max or the e ("iPhone 18 Pro" over "iPhone 18 Pro Max" and "iPhone 18e");
an iPad is the iPad mini where there is one, else the smallest iPad Pro: the
13-inch Pro's four times an iPhone's pixels ran XCTest's accessibility
audit out of its own time on CI's 3-core runner every night (code -56,
runs 46559165627, 46612160227, and with screenshots for video and the
simulator's log turned down, 46623782489 and 46628079902), and the 11-inch
too (46659473652; the owner, 2026-12-01: "try 11 inch or the mini"). iPhone Duo, the
foldable, is its own kind and never an iPhone's pick.

The runtime is the selected Xcode's own, its simulator SDK's version
(Xcode 27.2's iOS 27.2; .tool-versions pins the Xcode), so CI and the Mac
test on the iOS they build for: with every runtime counted, CI's runner,
which keeps older ones, ran every iPad shard on iOS 27.0 (the result
bundles of runs 46612160227 to 46665683205). No simulator on that runtime
prints nothing and says why, rather than taking another. A version given
("27.0") is taken instead, for repro-ios.sh to run where a CI job ran.
"""

import json
import re
import subprocess
import sys


def key(kind: str, name: str) -> tuple:
    size = re.search(r"(\d+)-inch", name)
    if kind == "iPad":
        return (name.startswith("iPad mini"), name.startswith("iPad Pro"), -int(size.group(1)) if size else 0, -len(name))
    model = re.match(rf"{re.escape(kind)} (\d+)(e?)", name)
    # The e, the budget model, after the others of its number: by length
    # alone "iPhone 18e" came before "iPhone 18 Pro".
    return (int(model.group(1)) if model else 0, not (model and model.group(2)), -len(name))


def version(runtime: str) -> tuple:
    """iOS-27-2, or iOS-27-0-iPhone19-4, as (27, 2)."""
    found = re.search(r"iOS-(\d+)-(\d+)", runtime)
    return (int(found.group(1)), int(found.group(2))) if found else (0, 0)


def sdk_version() -> str:
    """The selected Xcode's simulator SDK version ("27.2"), or "" without one."""
    try:
        done = subprocess.run(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"], capture_output=True, text=True, check=True)
    except (OSError, subprocess.CalledProcessError):
        return ""
    return done.stdout.strip()


def main() -> int:
    kind = sys.argv[1] if len(sys.argv) > 1 else "iPhone"
    # A runtime's key ends in iOS-27-0, or iOS-27-0-iPhone19-4 for a device-specific build.
    wanted = sys.argv[2] if len(sys.argv) > 2 else sdk_version()
    if not wanted:
        print("newest_simulator.py: no iOS simulator SDK in the selected Xcode (xcrun)", file=sys.stderr)
        return 1
    only = re.compile(rf"iOS-{wanted.replace('.', '-')}(-|$)")
    # The newest runtime first: two of a model on two runtimes, or two
    # minis whose names tie ("iPad mini (A17 Pro)" on iOS 27.0, "(A20 Pro)"
    # on 27.2), took the older on CI (run 46665683205's iPad shards).
    devices = [
        (version(runtime), d)
        for runtime, ds in json.load(sys.stdin)["devices"].items()
        if "iOS" in runtime and (only is None or only.search(runtime))
        for d in ds
        if d["name"].startswith(kind) and ("Duo" in d["name"]) == (kind == "iPhone Duo")
    ]
    if not devices:
        print(f"newest_simulator.py: no {kind} simulator on iOS {wanted}, the selected Xcode's", file=sys.stderr)
        return 0
    print(max(devices, key=lambda vd: (vd[0], key(kind, vd[1]["name"])))[1]["udid"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
