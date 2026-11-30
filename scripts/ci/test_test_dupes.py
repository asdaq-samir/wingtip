#!/usr/bin/env python3
"""test_dupes.py's own cases: a pair of browser tests that walk the same
path is found, and the same pair is let be once one of them says what it
checks that the other does not (`// unique: ...`). The standard library
only: `python3 scripts/ci/test_test_dupes.py`, or pytest."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import dupe_journeys  # noqa: E402
import dupe_swift_journeys  # noqa: E402
import test_dupes  # noqa: E402

WALK = """
  await page.goto("/app/plan?dep=C81&dest=KDLH");
  await page.getByTestId("route-box").click();
  await page.getByRole("button", { name: "Add Stop" }).click();
  await page.getByLabel("Stop").fill("KOSH");
  await page.keyboard.press("Enter");
  await page.getByTestId("navlog-open").click();
"""


def spec(second_note: str = "") -> str:
    return (
        'import { test, expect } from "@playwright/test";\n'
        f'test("a stop typed lands on the route", async ({{ page }}) => {{{WALK}  await expect(page).toHaveURL(/KOSH/);\n}});\n\n'
        f"{second_note}"
        'test("a stop typed shows in the nav log", async ({ page }) => {'
        f'{WALK}  await expect(page.getByText("KOSH")).toBeVisible();\n}});\n'
    )


class Journeys(unittest.TestCase):
    def found(self, src: str) -> list[str]:
        with mock.patch.object(dupe_journeys, "read", lambda _path: src):
            return dupe_journeys.same_journeys(["apps/web/e2e/x.spec.ts"])

    def test_the_same_walk_twice_is_found(self):
        found = self.found(spec())
        self.assertEqual(len(found), 1)
        self.assertIn("the same 6 actions from the same start", found[0])

    def test_a_walk_that_says_what_it_alone_checks_is_let_be(self):
        note = "// unique: the nav log's row, which the URL does not show\n"
        self.assertEqual(self.found(spec(note)), [])

    def test_the_same_taps_from_another_start_are_another_path(self):
        second = 'test("a stop typed shows in the nav log", async ({ page }) => {'
        other = spec().replace(second, second + '\n  await page.route("**/api/planner/navlog", (r) => r.abort());')
        self.assertEqual(self.found(other), [])

    def test_a_bare_unique_mark_is_no_reason(self):
        self.assertEqual(len(self.found(spec("// unique: yes\n"))), 1)


SWIFT = """
final class {cls}: XCTestCase {{
{note}    @MainActor
    func test{name}() throws {{
        let app = CardTests.launch(["-screen", "setup"], size: [])
        let gear = app.buttons["settings-gear"]
        gear.tap()
        app.buttons["Downloads"].tap()
        app.textFields["Search"].typeText("KOSH")
        CardTests.dragDown(gear, in: app)
    }}
}}
"""


class SwiftJourneys(unittest.TestCase):
    def found(self, first: str, second: str) -> list[str]:
        files = {"apps/ios/WingtipUITests/A.swift": first, "apps/ios/WingtipUITests/B.swift": second}
        with mock.patch.object(dupe_swift_journeys, "read", files.__getitem__):
            return dupe_swift_journeys.same_swift_journeys(list(files))

    def test_the_same_launch_and_taps_in_two_classes_are_found(self):
        found = self.found(SWIFT.format(cls="A", name="One", note=""), SWIFT.format(cls="B", name="Two", note=""))
        self.assertEqual(len(found), 1)
        self.assertIn("the same 4 steps from the same launch", found[0])

    def test_a_ui_test_that_says_what_it_alone_checks_is_let_be(self):
        note = "    // unique: the downloads' sizes, which the other does not read\n"
        self.assertEqual(self.found(SWIFT.format(cls="A", name="One", note=""), SWIFT.format(cls="B", name="Two", note=note)), [])

    def test_the_same_taps_from_another_launch_are_another_path(self):
        other = SWIFT.format(cls="B", name="Two", note="").replace('"setup"', '"search"')
        self.assertEqual(self.found(SWIFT.format(cls="A", name="One", note=""), other), [])


class Titles(unittest.TestCase):
    def test_titles_the_same_but_for_case_tags_and_small_words_are_one(self):
        self.assertEqual(test_dupes.words("The stop lands on the route @smoke"), test_dupes.words("stop lands on route"))
        self.assertEqual(test_dupes.words("testAStopLandsOnTheRoute"), test_dupes.words("test_a_stop_lands_on_the_route"))
        self.assertNotEqual(test_dupes.words("a stop lands"), test_dupes.words("a stop is removed"))


if __name__ == "__main__":
    unittest.main()
