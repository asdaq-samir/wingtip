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
from pathlib import Path
from types import SimpleNamespace

CI = Path(__file__).resolve().parent
ROOT = CI.parents[1]
sys.path.insert(0, str(CI))
import ci_gates  # noqa: E402
import ci_watchdog  # noqa: E402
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
                elif "--jq .head_branch" in a:
                    print("main")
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


class Watchdog(unittest.TestCase):
    """ci_watchdog.py's verdicts on stubbed API answers, at 12:00."""

    NOW = ci_watchdog.when("2026-11-30T12:00:00Z")

    def api(self, answers: dict):
        return SimpleNamespace(get=answers.__getitem__, text=lambda path: answers.get(path, ""))

    def run_(self, i, status, at="11:00", branch="claude/x", **kw):
        r = {"id": i, "status": status, "name": "CI", "head_branch": branch, "event": "workflow_dispatch"}
        return {**r, "path": ".github/workflows/ci.yml", "html_url": f"r{i}", "created_at": f"2026-11-30T{at}:00Z", **kw}

    def job(self, i, name, status, at, **kw):
        t = f"2026-11-30T{at}:00Z"
        return {"id": i, "name": name, "status": status, "created_at": t, "started_at": t, "html_url": f"j{i}", "steps": [], **kw}

    def test_hung_queued_held_after_a_cancel_pending_and_waiting_runs_are_named(self):
        runs = [
            self.run_(1, "in_progress"),
            self.run_(2, "pending", "11:50"),
            self.run_(3, "waiting"),
            self.run_(4, "completed", conclusion="action_required"),
        ]
        jobs = [
            self.job(10, "gateway", "in_progress", "11:40", steps=[{"name": "Run scripts/ci/gateway.sh", "status": "in_progress"}]),
            self.job(11, "e2e (1/16)", "in_progress", "11:50"),
            self.job(12, "android-device (phone-1)", "queued", "11:45"),
            self.job(13, "ios (iPhone 1)", "in_progress", "11:00"),
            self.job(14, "web", "completed", "11:00", conclusion="cancelled", completed_at="2026-11-30T11:30:00Z"),
        ]
        api = self.api(
            {
                "actions/runs?per_page=50": {"workflow_runs": runs},
                "actions/runs/1/jobs?per_page=100": {"jobs": jobs},
                "actions/runs/3/jobs?per_page=100": {"jobs": []},
                "pulls?state=open&per_page=50": [],
            }
        )
        found = dict(ci_watchdog.findings(api, self.NOW))
        self.assertIn('gateway running 20 min, usually 10, in step "Run scripts/ci/gateway.sh"', found["stalled:10"])
        self.assertNotIn("stalled:11", found)  # ten minutes of a shard's seventeen
        self.assertIn("queued 15 min", found["queued:12"])
        self.assertIn("still holds gateway, e2e (1/16), android-device (phone-1), ios (iPhone 1) 30 min after a cancel", found["cancel:1"])
        self.assertIn("force-cancel", found["cancel:1"])
        self.assertIn("pending 10 min, held by run 1 (r1)", found["pending:2"])
        self.assertIn("waits on an approval (waiting", found["waiting:3"])
        self.assertIn("action_required", found["waiting:4"])

    def test_blocked_dirty_unchecked_unmerging_and_infra_pull_requests_are_named(self):
        def pr(n, ref, at="11:00"):
            return {
                "number": n,
                "head": {"sha": f"s{n}", "ref": ref},
                "base": {"ref": "main"},
                "html_url": f"p{n}",
                "created_at": f"2026-11-30T{at}:00Z",
            }

        def check(i, name, conclusion):
            return {
                "id": i,
                "name": name,
                "conclusion": conclusion,
                "html_url": f"c{i}",
                "details_url": f"https://x/actions/runs/9/job/{i}",
            }

        failed_step = {"steps": [{"name": "Run scripts/ci/gateway.sh", "conclusion": "failure"}], "run_id": 9}
        api = self.api(
            {
                "actions/runs?per_page=50": {"workflow_runs": []},
                "pulls?state=open&per_page=50": [pr(1, "owner-x"), pr(2, "claude/a"), pr(3, "claude/b"), pr(4, "claude/c", "11:50")],
                "pulls/1": {"mergeable_state": "blocked", "auto_merge": None},
                "pulls/2": {"mergeable_state": "blocked", "auto_merge": {"merge_method": "merge"}},
                "pulls/3": {"mergeable_state": "dirty", "auto_merge": None},
                "pulls/4": {"mergeable_state": "clean", "auto_merge": {}},
                "commits/s1/check-runs?per_page=100": {"check_runs": [check(21, "CI passed", "failure"), check(22, "web", "failure")]},
                "commits/s2/check-runs?per_page=100": {"check_runs": [check(23, "gateway", "failure")]},
                "commits/s3/check-runs?per_page=100": {"check_runs": []},
                "commits/s4/check-runs?per_page=100": {"check_runs": []},
                "actions/jobs/22": {"steps": [{"name": "Run scripts/ci/web.sh", "conclusion": "failure"}], "run_id": 8},
                "actions/jobs/22/logs": "FAIL src/x.test.ts",
                "check-runs/22/annotations": [
                    {"annotation_level": "failure", "message": "Process completed with exit code 1."},
                    {"annotation_level": "failure", "message": "x.test.ts > adds\nmore"},
                ],
                "actions/jobs/23": failed_step,
                "actions/jobs/23/logs": "wget: Failed to fetch https://repo.maven.apache.org/maven2/apache-maven.zip",
            }
        )
        found = dict(ci_watchdog.findings(api, self.NOW))
        self.assertEqual(found["blocked:1:s1"], "#1 (owner-x) blocked on web: x.test.ts > adds: c22")
        self.assertNotIn("no-auto:1", found)  # not an agent's
        self.assertIn("gateway is the infrastructure's, not the code's", found["infra:2:23"])
        self.assertIn("Failed to fetch", found["infra:2:23"])
        self.assertIn("rerun: gh run rerun 9 --failed", found["infra:2:23"])
        self.assertNotIn("blocked:2:s2", found)
        self.assertIn("conflicts with main", found["dirty:3:s3"])
        self.assertIn("open 60 min with no check started", found["no-checks:3:s3"])
        self.assertIn("gh pr merge 3 --auto", found["no-auto:3"])
        self.assertEqual([k for k in found if ":4" in k], [])  # ten minutes old, merging

    def test_one_comment_an_episode_and_none_when_all_is_well(self):
        found = [("stalled:1", "a"), ("queued:2", "b")]
        self.assertEqual(ci_watchdog.comment([], set(), self.NOW), "")
        self.assertEqual(ci_watchdog.comment(found, {"stalled:1", "queued:2"}, self.NOW), "")
        body = ci_watchdog.comment(found, {"stalled:1"}, self.NOW)
        self.assertIn("- [ ] a\n- [ ] **new** b", body)
        api = self.api(
            {
                "issues?state=open&per_page=100": [{"number": 5, "title": "Night CI"}],
                "issues/5/comments?per_page=100&since=2026-11-29T12:00:00Z": [{"body": body}],
            }
        )
        self.assertEqual(ci_watchdog.told(api, self.NOW), {"stalled:1", "queued:2"})


if __name__ == "__main__":
    unittest.main(verbosity=1)
