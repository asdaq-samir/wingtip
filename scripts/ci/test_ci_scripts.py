#!/usr/bin/env python3
"""CI's own scripts on their failure paths (guards.sh; docs/CI.md, "Guards"):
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
import textwrap
import unittest
import unittest.mock
from pathlib import Path

CI = Path(__file__).resolve().parent
ROOT = CI.parents[1]
sys.path.insert(0, str(CI))
import ci_gates  # noqa: E402
import e2e_shards  # noqa: E402
import pipe_lint  # noqa: E402
import tests_ran  # noqa: E402


def sh(script: str, env: dict | None = None, cwd: Path = ROOT) -> subprocess.CompletedProcess:
    # Never the canary's run's CANARY: these scripts plant nothing here.
    base = {k: v for k, v in os.environ.items() if k != "CANARY"}
    return subprocess.run(["bash", "-c", script], cwd=cwd, env={**base, **(env or {})}, capture_output=True, text=True, timeout=120)


def stub(folder: Path, name: str, body: str) -> None:
    f = folder / name
    f.write_text("#!/usr/bin/env python3\n" + textwrap.dedent(body))
    f.chmod(0o755)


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

    def test_run_ok_is_a_pass_said_nothing_of(self):
        r = sh(". scripts/ci/lib.sh && RUN_OK=5 run bash -c 'exit 5' || [ $? = 5 ]")
        self.assertEqual(r.returncode, 0)
        self.assertNotIn("::error", r.stderr)

    def test_night_issue_names_each_red_job_and_its_rerun_and_the_record(self):
        with tempfile.TemporaryDirectory() as d:
            bin_, record = Path(d) / "bin", Path(d) / "record"
            bin_.mkdir()
            record.mkdir()
            (record / "misses.json").write_text('{"misses": ["cargo-v2-Linux-X64"]}')
            (record / "versions.json").write_text('{"runner ubuntu-26.04": "20261123.1"}')
            stamp = "2026-11-30T03:00:00.0000000Z "
            stub(
                bin_,
                "gh",
                f"""
                import json, sys
                a = " ".join(sys.argv[1:])
                jobs = [{{"id": 11, "name": "python (planner)", "conclusion": "failure", "html_url": "u11",
                          "steps": [{{"name": "Run scripts/ci/python.sh", "conclusion": "failure"}}]}},
                        {{"id": 12, "name": "engine", "conclusion": "failure", "html_url": "u12",
                          "steps": [{{"name": "Run scripts/ci/engine.sh", "conclusion": "failure"}}]}}]
                if a.endswith("/jobs?per_page=100 --paginate"):
                    print(json.dumps({{"jobs": jobs}}))
                elif "jobs/11/logs" in a:
                    print("{stamp}FAILED tests/test_x.py::test_y - assert 1 == 2")
                elif "jobs/12/logs" in a:
                    print("{stamp}Cache not found for input keys: cargo-v2-Linux-X64-abc1234def")
                    print("{stamp}Image: ubuntu-26.04")
                    print("{stamp}Version: 20261130.1")
                    print("{stamp}error: could not compile")
                    print("{stamp}##[warning]::warning title=Newer than the pin::Xcode 27.3 on the runner, .tool-versions pins 27.2")
                elif "--jq .head_branch" in a:
                    print("main")
                elif "workflows/ci.yml/runs" in a:
                    print("5\\n6")
                elif "runs/5/jobs" in a:
                    print("python (planner)\\tfailure")
                elif "runs/6/jobs" in a:
                    print("python (planner)\\tsuccess")
            """,
            )
            r = sh(
                "scripts/ci/night_issue.sh",
                {
                    "PATH": f"{bin_}:{os.environ['PATH']}",
                    "DRY_RUN": "1",
                    "GITHUB_REPOSITORY": "o/r",
                    "GITHUB_RUN_ID": "1",
                    "RECORD": str(record),
                },
            )
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn("[python (planner)](u11)", r.stdout)
            self.assertIn("pytest tests/test_x.py::test_y", r.stdout)
            self.assertIn("-f tests=py:planner:tests/test_x.py::test_y", r.stdout)
            # Its last nights, newest first.
            self.assertIn("The last nights, newest first: ✗ ✓", r.stdout)
            self.assertIn("- [ ] Xcode 27.3 on the runner, .tool-versions pins 27.2", r.stdout)
            self.assertIn("[engine](u12)", r.stdout)
            self.assertIn("BASE= scripts/ci/engine.sh", r.stdout)
            self.assertIn("runner ubuntu-26.04: 20261123.1 → 20261130.1", r.stdout)
            self.assertIn("`cargo-v2-Linux-X64` was not restored two nights running", r.stdout)
            self.assertLess(r.stdout.index("The runner changed"), r.stdout.index("**Failed**"))


class TheMac(unittest.TestCase):
    def night_base(self, date: str) -> subprocess.CompletedProcess:
        head = sh("git rev-parse HEAD").stdout.strip()
        with tempfile.TemporaryDirectory() as d:
            bin_ = Path(d)
            stub(bin_, "date", date)
            stub(
                bin_,
                "gh-api",
                f"""
                import json, sys
                if "workflows/ci.yml/runs" in sys.argv[1]:
                    print(json.dumps({{"workflow_runs": [{{"created_at": "2026-11-29T09:00:00Z", "id": 7, "head_sha": "{head}"}}]}}))
                else:
                    print(json.dumps({{"jobs": [{{"name": "night (full: weekly (Sunday))", "conclusion": "success"}}]}}))
            """,
            )
            r = sh(
                "scripts/ci/night_base.sh",
                {
                    "PATH": f"{bin_}:{os.environ['PATH']}",
                    "GH_API": str(bin_ / "gh-api"),
                    "REACH": "true",
                    "TODAY": "1",
                    "GITHUB_REPOSITORY": "o/r",
                },
            )
        return r, head

    BSD = """
        import calendar, sys, time
        a = sys.argv[1:]
        if "-d" in a:
            sys.exit("date: illegal option -- d")
        if "-f" in a:
            print(calendar.timegm(time.strptime(a[a.index("-f") + 2], "%Y-%m-%dT%H:%M:%SZ")))
        else:
            print(calendar.timegm(time.strptime("2026-11-30", "%Y-%m-%d")))
    """

    def test_night_base_reads_a_date_with_bsd_date(self):
        r, head = self.night_base(self.BSD)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn(f"base={head}", r.stdout)

    def test_night_base_fails_loud_when_no_date_reads_it(self):
        r, _ = self.night_base(self.BSD.replace('if "-f" in a:', 'if "-f" in a:\n    sys.exit("no")'))
        self.assertNotEqual(r.returncode, 0)

    def test_web_installs_when_only_the_tools_cache_made_node_modules(self):
        with tempfile.TemporaryDirectory() as d:
            for f in ("lib.sh", "web.sh", "canary.sh"):
                (Path(d) / "scripts/ci").mkdir(parents=True, exist_ok=True)
                shutil.copy(CI / f, Path(d) / "scripts/ci" / f)
            cache = Path(d) / "apps/web/node_modules/.cache"
            cache.mkdir(parents=True)
            r = sh("bash scripts/ci/web.sh", {"DRY_RUN": "1", "BASE": ""}, cwd=Path(d))
            self.assertIn("npm ci", r.stderr)
            (cache.parent / ".package-lock.json").write_text("{}")
            r = sh("bash scripts/ci/web.sh", {"DRY_RUN": "1", "BASE": ""}, cwd=Path(d))
            self.assertNotIn("npm ci", r.stderr)


class TestsRan(unittest.TestCase):
    def test_none_ran_where_some_were_asked_for_is_red(self):
        with tempfile.TemporaryDirectory() as d:
            f = Path(d) / "r.xml"
            f.write_text('<testsuite><testcase name="a"><skipped/></testcase></testsuite>')
            r = sh(f"python3 scripts/ci/tests_ran.py report junit {f} --expect")
            self.assertEqual(r.returncode, 1)
            self.assertIn("No tests ran", r.stdout)
            f.write_text('<testsuites><testsuite><testcase name="a"/><testcase name="b"/></testsuite></testsuites>')
            self.assertEqual(tests_ran.junit([d]), 2)

    def test_playwright_counts_tests_that_ran(self):
        ran, skipped, retried = ({"status": "passed"},), ({"status": "skipped"},), ({"status": "failed"}, {"status": "passed"})
        tests = [{"results": list(r)} for r in (ran, skipped)]
        report = {"suites": [{"specs": [{"tests": tests}], "suites": [{"specs": [{"tests": [{"results": list(retried)}]}]}]}]}
        with tempfile.NamedTemporaryFile("w", suffix=".json") as f:
            json.dump(report, f)
            f.flush()
            self.assertEqual(tests_ran.playwright([f.name]), 2)

    def test_a_suite_skipped_or_shrunk_on_a_full_run_is_named(self):
        now = tests_ran.summed(
            [
                "e2e (1/2)\tsuccess\t",
                "web\tsuccess\t2300",
                "ios (iPhone 1)\tfailure\t",
                "python (planner)\tsuccess\t1000",
                "python (planner)\tsuccess\t",
            ]
        )
        base = {"run": "9", "counts": {"web": 2408, "python (planner)": 1412}}
        problems = tests_ran.compare(base, now, ["web", "e2e", "planner"])
        self.assertEqual(len(problems), 2)
        self.assertIn("e2e ran no tests", problems[0])
        self.assertIn("python (planner) ran 1000 tests, 1412", problems[1])
        self.assertEqual(tests_ran.compare(base, now, ["web"]), [])  # 2300 is within 5% of 2408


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


class Canary(unittest.TestCase):
    def test_an_area_that_stays_green_fails_the_canary(self):
        with tempfile.TemporaryDirectory() as d:
            (Path(d) / "scripts/ci").mkdir(parents=True)
            shutil.copy(CI / "canary.sh", Path(d) / "scripts/ci/canary.sh")
            r = sh("scripts/ci/canary.sh plant web.sh", cwd=Path(d))
            self.assertIn("CANARY_PLANTED", (Path(d) / "apps/web/src/lib/canary.test.ts").read_text(), r.stderr)
            stub(
                Path(d),
                "gh",
                """
                import sys
                a = " ".join(sys.argv[1:])
                if "/jobs?" in a:
                    print("1\\tguards\\tfailure\\n2\\tweb\\tsuccess\\n3\\tengine\\tfailure")
                elif "jobs/1/logs" in a:
                    print("echo $CANARY_PLANTED  SC2086")
                elif "jobs/3/logs" in a:
                    print("error: could not compile")
            """,
            )
            r = sh(
                "scripts/ci/canary.sh check",
                {
                    "PATH": f"{d}:{os.environ['PATH']}",
                    "DRY_RUN": "1",
                    "GITHUB_REPOSITORY": "o/r",
                    "GITHUB_RUN_ID": "1",
                    "AREAS": '["web", "engine", "gateway"]',
                },
                cwd=Path(d),
            )
        self.assertEqual(r.returncode, 1, r.stderr)
        self.assertNotIn("guards (guards)", r.stdout)
        self.assertIn("web (web): success, not red", r.stdout)
        self.assertIn("engine (engine): red, but its log never names", r.stdout)
        self.assertIn("gateway (gateway): never ran", r.stdout)


class Rerun(unittest.TestCase):
    """A dispatch's `tests` (rerun.py): each selector to its area's job, the
    old `specs` as e2e:, and a name that is no test's red before a runner starts."""

    def route(self, tests: str, specs: str = "") -> subprocess.CompletedProcess:
        return sh("python3 scripts/ci/rerun.py", {"TESTS": tests, "SPECS": specs})

    def test_each_selector_reaches_its_area_alone(self):
        r = self.route("py:planner:tests/test_x.py::test_y engine:wingtip-core::tests::a java:FooTest#bar", "undo.spec.ts:53")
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
