#!/usr/bin/env python3
"""CI's own scripts on their failure paths (mise run guards:ci-scripts; docs/CI.md, "Guards"):
each case a way CI passed while broken on 2026-11-30, held to the
failure being named. The standard library only:
`python3 scripts/ci/test_ci_scripts.py`, or pytest.
"""

from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

CI = Path(__file__).resolve().parent
sys.path.insert(0, str(CI))
import ci_gates  # noqa: E402
import pipe_lint  # noqa: E402


class Pipefail(unittest.TestCase):
    def test_the_lint_names_head_and_grep_q_and_lets_safe_forms_be(self):
        with tempfile.TemporaryDirectory() as d:
            f = Path(d) / "x.sh"
            f.write_text(
                "set -euo pipefail\nx=$(find . | head -1)\nif git diff | grep -q a; then :; fi\n"
                "y=$(find . | sed -n 1p)\nz=$(ls | head -1 || true)\n"
            )
            found = pipe_lint.findings(f)
        self.assertEqual([p.split(":")[1] for p in found], ["2", "3"])
        self.assertIn("SIGPIPE", found[0])


class Gates(unittest.TestCase):
    def test_a_job_left_out_of_passed_is_named(self):
        found = ci_gates.jobs(ci_gates.WORKFLOW.read_text())
        found["passed"] = [j for j in found["passed"] if j != "gateway"]
        self.assertEqual(
            [p for p in ci_gates.problems(found) if "gateway" in p],
            ["`gateway` is not in `passed`'s needs: add it, or name it in ci_gates.py's NOT_GATED with why"],
        )
        self.assertEqual(ci_gates.problems(ci_gates.jobs(ci_gates.WORKFLOW.read_text())), [])


if __name__ == "__main__":
    unittest.main(verbosity=1)
