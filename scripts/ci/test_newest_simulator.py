#!/usr/bin/env python3
"""scripts/dev/newest_simulator.py's pick, the one simulator CI and the Mac
test on: the named device of each kind, on the iOS asked for and no other.
The iOS is given, so no Xcode is needed: `python3
scripts/ci/test_newest_simulator.py`, or pytest."""

from __future__ import annotations

import json
import subprocess
import sys
import unittest
from pathlib import Path

PICK = Path(__file__).resolve().parents[1] / "dev" / "newest_simulator.py"
RT = "com.apple.CoreSimulator.SimRuntime."


def pick(devices: dict[str, list[str]], kind: str, version: str) -> tuple[str, str]:
    """The name picked from {runtime: [names]} (each name its own udid), and what it said."""
    listing = {"devices": {RT + rt: [{"name": n, "udid": n} for n in names] for rt, names in devices.items()}}
    done = subprocess.run([sys.executable, str(PICK), kind, version], input=json.dumps(listing), capture_output=True, text=True, check=True)
    return done.stdout.strip(), done.stderr.strip()


class Pick(unittest.TestCase):
    def test_the_named_device_on_the_ios_asked_for_alone(self) -> None:
        # CI's runner keeps iOS 27.0 beside Xcode 27.2's 27.2, and every
        # iPad shard ran on 27.0 (runs 46612160227 to 46665683205).
        both = {"iOS-27-0": ["iPad mini (A20 Pro)"], "iOS-27-2": ["iPad mini (A17 Pro)", "iPad mini (A20 Pro)"]}
        self.assertEqual(pick(both, "iPad", "27.2")[0], "iPad mini (A20 Pro)")
        self.assertEqual(pick({"iOS-27-0": ["iPad mini (A20 Pro)"]}, "iPad", "27.2")[0], "")

    def test_none_is_none_and_says_why(self) -> None:
        got, said = pick({"iOS-27-2": ["iPhone 18e", "iPhone 17 Pro"]}, "iPhone", "27.2")
        self.assertEqual(got, "")
        self.assertIn("no iPhone 18 Pro simulator on iOS 27.2", said)

    def test_a_device_specific_runtime_counts(self) -> None:
        self.assertEqual(pick({"iOS-27-2-iPhone19-4": ["iPhone 18 Pro"]}, "iPhone", "27.2")[0], "iPhone 18 Pro")

    def test_each_kind_its_own_device(self) -> None:
        # The iPad is the mini: XCTest's accessibility audit ran out of its
        # time on CI's 13-inch on 27.2 as on 27.0 (run 46684514796).
        every = {"iOS-27-2": ["iPad Pro 13-inch (M5)", "iPad mini (A20 Pro)", "iPhone 18e", "iPhone 18 Pro", "iPhone Duo"]}
        self.assertEqual(pick(every, "iPad", "27.2")[0], "iPad mini (A20 Pro)")
        self.assertEqual(pick(every, "iPhone", "27.2")[0], "iPhone 18 Pro")
        self.assertEqual(pick(every, "iPhone Duo", "27.2")[0], "iPhone Duo")

    def test_the_pinned_ios_is_a_version(self) -> None:
        ios = subprocess.run(
            [str(PICK.parents[1] / "build/toolchain.sh"), "get", "ios-simulator"], capture_output=True, text=True, check=True
        ).stdout.strip()
        self.assertRegex(ios, r"^\d+\.\d+$")


if __name__ == "__main__":
    unittest.main()
