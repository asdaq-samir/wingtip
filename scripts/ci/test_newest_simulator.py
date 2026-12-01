#!/usr/bin/env python3
"""scripts/dev/newest_simulator.py's pick, the one simulator CI and the Mac
test on: only on the runtime asked for (the selected Xcode's, on CI), the
newest model, the iPad mini for an iPad. Each case a pick that went wrong
once. The runtime is given, so no Xcode is needed: `python3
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
    def test_only_the_runtime_asked_for(self) -> None:
        # CI's runner keeps iOS 27.0 beside Xcode 27.2's 27.2, and every
        # iPad shard ran on 27.0 (runs 46612160227 to 46665683205).
        both = {"iOS-27-0": ["iPad mini (A17 Pro)"], "iOS-27-2": ["iPad mini (A20 Pro)"]}
        self.assertEqual(pick(both, "iPad", "27.2")[0], "iPad mini (A20 Pro)")
        self.assertEqual(pick(both, "iPad", "27.0")[0], "iPad mini (A17 Pro)")

    def test_none_on_that_runtime_is_none_and_says_why(self) -> None:
        got, said = pick({"iOS-27-0": ["iPhone 18 Pro"]}, "iPhone", "27.2")
        self.assertEqual(got, "")
        self.assertIn("no iPhone simulator on iOS 27.2", said)

    def test_a_device_specific_runtime_counts(self) -> None:
        self.assertEqual(pick({"iOS-27-2-iPhone19-4": ["iPhone 18 Pro"]}, "iPhone", "27.2")[0], "iPhone 18 Pro")

    def test_the_ipad_is_the_mini_before_any_pro(self) -> None:
        # XCTest's accessibility audit ran out of its time on CI's 13-inch on
        # 27.2 too (run 46684514796); the mini's fewer pixels fit.
        ipads = {"iOS-27-2": ["iPad Pro 13-inch (M5)", "iPad Pro 11-inch (M5)", "iPad mini (A20 Pro)", "iPad (A16)"]}
        self.assertEqual(pick(ipads, "iPad", "27.2")[0], "iPad mini (A20 Pro)")

    def test_without_a_mini_the_smallest_pro_not_one_called_pro_for_its_chip(self) -> None:
        ipads = {"iOS-27-2": ["iPad Pro 13-inch (M5)", "iPad Pro 11-inch (M5)", "iPad Air 11-inch (M4)"]}
        self.assertEqual(pick(ipads, "iPad", "27.2")[0], "iPad Pro 11-inch (M5)")

    def test_the_newest_iphone_not_the_air_nor_the_max(self) -> None:
        iphones = {"iOS-27-2": ["iPhone Air", "iPhone 17 Pro", "iPhone 18 Pro Max", "iPhone 18 Pro", "iPhone 18e"]}
        self.assertEqual(pick(iphones, "iPhone", "27.2")[0], "iPhone 18 Pro")

    def test_the_foldable_is_its_own_kind(self) -> None:
        phones = {"iOS-27-2": ["iPhone Duo", "iPhone 18 Pro"]}
        self.assertEqual(pick(phones, "iPhone", "27.2")[0], "iPhone 18 Pro")
        self.assertEqual(pick(phones, "iPhone Duo", "27.2")[0], "iPhone Duo")


if __name__ == "__main__":
    unittest.main()
