#!/usr/bin/env python3
"""CI's own scripts on their failure paths (mise run guards:ci-scripts; docs/CI.md, "Guards"):
each case a way CI passed while broken, or failed saying nothing, on
2026-11-30, run in a dry run or against stubs and held to exit non-zero
with the failure named. The standard library only:
`python3 scripts/ci/test_ci_scripts.py`, or pytest.
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
import unittest.mock
from pathlib import Path

CI = Path(__file__).resolve().parent
ROOT = CI.parents[1]
sys.path.insert(0, str(CI))
import ci_gates  # noqa: E402
import e2e_shards  # noqa: E402
import pipe_lint  # noqa: E402


def sh(script: str, env: dict | None = None, cwd: Path = ROOT) -> subprocess.CompletedProcess:
    return subprocess.run(["bash", "-c", script], cwd=cwd, env={**os.environ, **(env or {})}, capture_output=True, text=True, timeout=120)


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

    def test_touches_finds_a_match_at_the_top_of_a_long_diff(self):
        # lib.sh's `changed | grep -q` said no match on a diff past the pipe's buffer.
        with tempfile.NamedTemporaryFile("w", suffix=".txt") as f:
            f.write("engine/x.rs\n" + "apps/web/y.ts\n" * 200000)
            f.flush()
            r = sh(". scripts/ci/lib.sh && touches '^engine/'", {"CHANGED": f.name, "BASE": ""})
        self.assertEqual(r.returncode, 0, r.stderr)


class RedSaysWhy(unittest.TestCase):
    def test_a_failed_command_is_named(self):
        r = sh(". scripts/ci/lib.sh && run false")
        self.assertEqual(r.returncode, 1)
        self.assertIn("::error title=", r.stderr)
        self.assertIn("false exited 1", r.stderr)

    def test_a_failed_command_says_how_to_rerun_it(self):
        r = sh(". scripts/ci/lib.sh && run false", {"BASE": ""})
        self.assertIn("rerun on the Mac: scripts/dev/check.sh --full ", r.stderr)

    def test_run_ok_is_a_pass_said_nothing_of(self):
        r = sh(". scripts/ci/lib.sh && RUN_OK=5 run bash -c 'exit 5' || [ $? = 5 ]")
        self.assertEqual(r.returncode, 0)
        self.assertNotIn("::error", r.stderr)


class TheMac(unittest.TestCase):
    def test_web_installs_when_only_the_tools_cache_made_node_modules(self):
        with tempfile.TemporaryDirectory() as d:
            for f in ("lib.sh", "web.sh"):
                (Path(d) / "scripts/ci").mkdir(parents=True, exist_ok=True)
                shutil.copy(CI / f, Path(d) / "scripts/ci" / f)
            cache = Path(d) / "apps/web/node_modules/.cache"
            cache.mkdir(parents=True)
            r = sh("bash scripts/ci/web.sh", {"DRY_RUN": "1", "BASE": ""}, cwd=Path(d))
            self.assertIn("npm ci", r.stderr)
            (cache.parent / ".package-lock.json").write_text("{}")
            r = sh("bash scripts/ci/web.sh", {"DRY_RUN": "1", "BASE": ""}, cwd=Path(d))
            self.assertNotIn("npm ci", r.stderr)


class E2EPlan(unittest.TestCase):
    def test_one_listing_splits_between_the_stack_and_recordings_and_loses_none(self):
        # recorded-specs.mjs --stack-grep's shape: a spec on recordings, but its @e2e tests.
        grep = r"(?:^|[ /])(?:tabs\.spec\.ts)(?= )(?!.*@e2e)"

        def spec(file, title, line, tags, *projects):
            return {"title": title, "file": file, "line": line, "tags": tags, "tests": [{"projectName": p} for p in projects]}

        listing = {
            "suites": [
                {
                    "title": "tabs.spec.ts",
                    "specs": [
                        spec("tabs.spec.ts", "opens", 5, [], "mobile", "desktop"),
                        spec("tabs.spec.ts", "signs in", 7, ["e2e"], "mobile"),
                    ],
                    "suites": [{"title": "a journey @e2e", "specs": [spec("tabs.spec.ts", "pays", 9, [], "mobile")]}],
                },
                {"title": "map.spec.ts", "specs": [spec("map.spec.ts", "draws", 3, ["smoke"], "mobile")]},
            ]
        }
        stack = e2e_shards.listed(listing, e2e_shards.keeper(["--except", grep]))
        recorded = e2e_shards.listed(listing, e2e_shards.keeper(["--only", grep]))
        # A tag (the report drops its @) or an @e2e describe keeps a test on the stack.
        self.assertEqual(sorted(stack), ["e2e/map.spec.ts:3", "e2e/tabs.spec.ts:7", "e2e/tabs.spec.ts:9"])
        self.assertEqual(recorded, {"e2e/tabs.spec.ts:5": {"mobile": 1, "desktop": 1}})
        # The no-stack side counted by tests (MIN_TESTS), at most MAX_SHARDS.
        env = {"MIN_TESTS": "1", "MAX_SHARDS": "8", "REPEAT": ""}
        with unittest.mock.patch.dict(os.environ, env):
            self.assertEqual(list(e2e_shards.plan({}, stack)), ["1/3", "2/3", "3/3"])
        r = subprocess.run(
            [sys.executable, str(CI / "e2e_shards.py"), "plan", "none.json", "--only", "nothing matches"],
            input=json.dumps(listing), capture_output=True, text=True, env={**os.environ, **env},
        )  # fmt: skip
        # Nothing on one side: no shard, not one with no locations (which runs every spec).
        self.assertEqual((r.returncode, json.loads(r.stdout)), (0, {}), r.stderr)


class Gates(unittest.TestCase):
    def test_a_job_left_out_of_passed_is_named(self):
        found = ci_gates.jobs(ci_gates.WORKFLOW.read_text())
        found["passed"] = [j for j in found["passed"] if j != "gateway"]
        self.assertEqual(
            [p for p in ci_gates.problems(found) if "gateway" in p],
            ["`gateway` is not in `passed`'s needs: add it, or name it in ci_gates.py's NOT_GATED with why"],
        )
        self.assertEqual(ci_gates.problems(ci_gates.jobs(ci_gates.WORKFLOW.read_text())), [])


class Rerun(unittest.TestCase):
    """A dispatch's `tests` (rerun.py): each selector to its area's job, and a name that is no test's red before a runner starts."""

    def route(self, tests: str) -> subprocess.CompletedProcess:
        return sh("python3 scripts/ci/rerun.py", {"TESTS": tests})

    def test_each_selector_reaches_its_area_alone(self):
        r = self.route("py:planner:tests/test_x.py::test_y engine:wingtip-core::tests::a java:FooTest#bar e2e:undo.spec.ts:53")
        self.assertEqual(r.returncode, 0, r.stderr)
        out = dict(line.split("=", 1) for line in r.stdout.splitlines())
        self.assertEqual(json.loads(out["areas"]), ["e2e", "engine", "gateway", "planner"])
        self.assertEqual(
            json.loads(out["tests"]),
            {"planner": "tests/test_x.py::test_y", "engine": "wingtip-core::tests::a", "gateway": "FooTest#bar", "e2e": "undo.spec.ts:53"},
        )
        self.assertEqual(json.loads(out["android_device"]), [])

    def test_nothing_named_runs_as_before(self):
        r = self.route("")
        self.assertEqual(r.stdout.splitlines(), ["areas=[]", "tests={}", "android_device=[]"])

    def test_an_unknown_area_or_crate_is_red_and_named(self):
        cases = (("foo:bar", "no area foo"), ("engine:nope", "no crate nope"), ("py:nope:t.py", "py:<service>"))
        for bad, said in cases:
            r = self.route(bad)
            self.assertEqual(r.returncode, 1, bad)
            self.assertIn(said, r.stderr)


if __name__ == "__main__":
    unittest.main(verbosity=1)
