#!/usr/bin/env python3
"""ci_watchdog.py's verdicts (docs/CI.md, "Hangs"): on stubbed API answers,
each kind of stuck job, run or pull request it names. Split from
test_ci_scripts.py to keep each under file_sizes.py's limit. The standard
library only: `python3 scripts/ci/test_ci_watchdog.py`, or pytest.
"""

from __future__ import annotations

import sys
import unittest
from pathlib import Path
from types import SimpleNamespace

CI = Path(__file__).resolve().parent
sys.path.insert(0, str(CI))
import ci_watchdog  # noqa: E402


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
