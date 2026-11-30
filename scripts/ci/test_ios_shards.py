#!/usr/bin/env python3
"""ios_shards.py's reach: every UI class has its line in REACH, each prefix
names a file of the app, and a change reaches what it should. The standard
library only: `python3 scripts/ci/test_ios_shards.py`, or pytest."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ios_shards  # noqa: E402

APP = ios_shards.ROOT / "apps" / "ios" / "Wingtip"
UI = "WingtipUITests/"


class Reach(unittest.TestCase):
    def test_every_class_has_its_line(self) -> None:
        self.assertEqual(sorted(ios_shards.inventory()), sorted(ios_shards.REACH))

    def test_every_prefix_names_a_file(self) -> None:
        files = [str(p.relative_to(APP)) + ("/" if p.is_dir() else "") for p in APP.rglob("*")]
        prefixes = {p for ps in ios_shards.REACH.values() for p in ps} | set(ios_shards.OFF_SCREEN)
        for prefix in sorted(prefixes - {""}):
            self.assertTrue(any(f.startswith(prefix) for f in files), prefix)

    def test_a_feature_folder_reaches_its_classes_alone(self) -> None:
        got = ios_shards.reach(["apps/ios/Wingtip/Library/ReaderView.swift"])
        self.assertIn(UI + "DocumentsIPadTests", got)
        self.assertIn(UI + "CardRuleTests", got)
        self.assertNotIn(UI + "PlateMapTests", got)
        self.assertNotIn(UI + "LaunchTests", got)
        self.assertIn("WingtipTests", got)

    def test_off_screen_reaches_the_unit_tests_alone(self) -> None:
        self.assertEqual(ios_shards.reach(["apps/ios/Wingtip/Intents/FlyIntent.swift"]), ["WingtipTests"])

    def test_the_shell_reaches_every_class_that_runs(self) -> None:
        got = set(ios_shards.reach(["apps/ios/Wingtip/Views/RootView.swift"]))
        want = {UI + c for c, p in ios_shards.REACH.items() if p}
        self.assertEqual(got - {"WingtipTests"}, want)

    def test_shared_code_reaches_every_class(self) -> None:
        every = {UI + c for c in ios_shards.inventory()}
        for path in (
            "apps/ios/WingtipKit/Sources/WingtipKit/Plan.swift",
            "apps/ios/project.yml",
            ".github/workflows/ci.yml",
            "apps/ios/WingtipUITests/LaunchReuse.swift",
        ):
            self.assertTrue(every <= set(ios_shards.reach([path])), path)

    def test_a_ui_class_alone_reaches_itself(self) -> None:
        self.assertEqual(ios_shards.reach(["apps/ios/WingtipUITests/PlateMapTests.swift"]), [UI + "PlateMapTests"])
        self.assertEqual(ios_shards.reach(["docs/NATIVE.md"]), [])


if __name__ == "__main__":
    unittest.main()
