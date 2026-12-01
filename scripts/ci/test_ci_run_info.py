#!/usr/bin/env python3
"""scripts/dev/ci_run_info.py, what repro-ios.sh reads of a CI run, and
scripts/ci/ios_report.py's reading of a result bundle: each case a run's
own shape. The standard library only: `python3 scripts/ci/test_ci_run_info.py`."""

from __future__ import annotations

import json
import os
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parent / "dev"))
import ci_run_info  # noqa: E402
import ios_report  # noqa: E402


class RunInfo(unittest.TestCase):
    def test_the_build_job_where_it_ran(self) -> None:
        jobs = {"jobs": [{"id": 1, "name": "ios", "conclusion": "success"}, {"id": 2, "name": "ios (iPad 2)", "conclusion": "failure"}]}
        self.assertEqual(ci_run_info.job(jobs, "iPad-2"), "1")

    def test_the_red_shard_where_the_build_was_reused(self) -> None:
        # Run 46665683205: "ios" skipped, its log a 404.
        jobs = {"jobs": [{"id": 1, "name": "ios", "conclusion": "skipped"}, {"id": 2, "name": "ios (iPad 2)", "conclusion": "failure"}]}
        self.assertEqual(ci_run_info.job(jobs, "iPad-2"), "2")
        self.assertEqual(ci_run_info.job({"jobs": []}, "iPad-2"), "")

    def test_xcode_and_ios_from_either_log(self) -> None:
        build = "2026-12-01T10:00:00.0Z Build version 27B52\n2026-12-01T10:00:01.0Z simulator runtime: iOS 27.2\n"
        shard = (
            "2026-12-01T10:00:00.0Z Build version 27B52\n"
            "2026-12-01T10:09:00.0Z ios_test.sh: ran on iPad mini (A20 Pro), iOS 27.2 (pinned: iPad mini (A20 Pro), iOS 27.2)\n"
        )
        self.assertEqual(ci_run_info.from_log(build), ("27B52", "27.2"))
        self.assertEqual(ci_run_info.from_log(shard), ("27B52", "27.2"))
        self.assertEqual(ci_run_info.from_log("nothing"), ("-", "-"))


class Report(unittest.TestCase):
    def test_each_audit_call_and_the_one_that_overran(self) -> None:
        steps = ["Set Up", "audit fpl contrast started", "audit fpl contrast: 3.2 s", "audit fpl trait started", "Tear Down"]
        done, open_calls = ios_report.audit_calls(steps)
        self.assertEqual(done, [("fpl", "contrast", 3.2)])
        self.assertEqual(open_calls, [("fpl", "trait")])

    def test_the_screen_shows_what_was_looked_for_and_what_is_in_front(self) -> None:
        tree = "\n".join(
            [f"  Button, 0x{i:x}, {{{{0, 0}}, {{1, 1}}}}, identifier: 'library-{i}' <AX element pid: 1>" for i in range(40)]
            + [
                "  StaticText, 0x1, label: 'not a control'",
                "  Button, 0x2, {{694.0, 36.0}, {36.0, 36.0}}, label: 'Search' <AX element pid: 1>",
            ]
        )
        got = ios_report.excerpt(tree, ['"Search This Document" SearchField'], most=6)
        self.assertEqual(len(got), 6)
        self.assertTrue(got[-1].endswith("label: 'Search'"))
        self.assertNotIn("not a control", "\n".join(got))
        self.assertNotIn("<AX element", "\n".join(got))

    def test_a_test_far_slower_than_its_kept_time_is_said(self) -> None:
        kept = json.loads((HERE / "ios-timings.json").read_text())["iPad"]
        test, was = next(iter(kept.items()))
        with tempfile.TemporaryDirectory() as tmp:
            now = Path(tmp) / "t.json"
            summary = Path(tmp) / "summary.md"
            now.write_text(json.dumps({test: was * 2 + 21, "WingtipUITests/New/testNew": 500.0}))
            os.environ["GITHUB_STEP_SUMMARY"] = str(summary)
            try:
                ios_report.slower(str(now), "iPad")
            finally:
                del os.environ["GITHUB_STEP_SUMMARY"]
            text = summary.read_text()
        self.assertIn(test, text)
        self.assertNotIn("testNew", text)


if __name__ == "__main__":
    unittest.main()
