#!/usr/bin/env python3
"""What is hung or blocked in CI now, said before anyone asks (docs/CI.md,
"Hangs"; the owner, 2026-11-30: "the runners hang for some reason and we
don't know about it until I ask").

  ci_watchdog.py            the Mac's dev mode (scripts/dev/gh-pool.sh
                            --stalled): each finding a line, exit 1 when any
  ci_watchdog.py --github   ci-watchdog.yml, every 10 minutes: the findings to
                            the log, and on stdout the "Night CI" comment when
                            one is new since the watchdog's last comments (one
                            episode, one comment; nothing when all is well)

It reads, never writes: the comment is posted by night_issue.sh --post. The
rules, each finding's key the episode it belongs to:
  stalled    a job running past 1.5x its usual time (usual(): the browser
             shards' and iOS shards' measured seconds, e2e_timings.json and
             ios-timings.json; else half its timeout-minutes, which are set
             at two to three times the normal)
  queued     a job queued over 10 minutes
  cancel     a run still running 5 minutes after one of its jobs was cancelled
             (a macOS job keeping its runner after a cancel)
  pending    a run pending over 5 minutes, behind the run that holds its
             concurrency group, named
  waiting    a run waiting on an approval, or action_required
  blocked    an open pull request blocked on a failed check, the check and
             its first error named
  infra      a failed check on an agent's pull request that the runner or the
             network failed (failure_summary.infra), with the rerun command
  dirty      an open pull request in conflict with its base
  no-checks  an open pull request with no check started after 20 minutes
  no-auto    an agent's pull request without auto-merge
The login is the workflow's token, or the git login on the Mac (never printed).
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import urllib.request
from datetime import datetime, timedelta, timezone
from pathlib import Path

CI = Path(__file__).resolve().parent
sys.path.insert(0, str(CI))
import failure_summary  # noqa: E402

REPO = os.environ.get("GITHUB_REPOSITORY") or os.environ.get("GH_REPO") or "asdaq-samir/wingtip"
STALL, QUEUED, AFTER_CANCEL, PENDING, NO_CHECKS = 1.5, 10, 5, 5, 20  # the factor, then minutes
MARK = "<!-- ci-watchdog:"
SELF = ".github/workflows/ci-watchdog.yml"


def when(s: str) -> datetime:
    return datetime.fromisoformat(s.replace("Z", "+00:00"))


def minutes(since: str, now: datetime) -> float:
    return (now - when(since)).total_seconds() / 60


class Api:
    """GitHub's REST API, read-only, each call bounded (20 s) and tried twice."""

    def __init__(self, token: str):
        self.token = token

    def _open(self, path: str):
        req = urllib.request.Request(f"https://api.github.com/repos/{REPO}/{path}")
        req.add_header("Accept", "application/vnd.github+json")
        # Not sent on to the log's storage host, which a redirect points at.
        req.add_unredirected_header("Authorization", f"Bearer {self.token}")
        for attempt in (1, 2):
            try:
                with urllib.request.urlopen(req, timeout=20) as r:
                    return r.read().decode(errors="replace")
            except OSError as e:
                if attempt == 2 or getattr(e, "code", 500) < 500:
                    raise RuntimeError(f"ci_watchdog: GET {path} failed: {e}") from None
        return ""

    def get(self, path: str):
        return json.loads(self._open(path))

    def text(self, path: str) -> str:
        try:
            return self._open(path)
        except RuntimeError:
            return ""


def login() -> str:
    token = os.environ.get("GH_TOKEN") or os.environ.get("GITHUB_TOKEN")
    if token:
        return token
    fill = subprocess.run(
        ["git", "credential", "fill"], input="protocol=https\nhost=github.com\n\n", capture_output=True, text=True, timeout=30, check=True
    ).stdout
    return next(line[9:] for line in fill.splitlines() if line.startswith("password="))


def timeouts(workflow: str) -> dict[str, int]:
    """Each job's timeout-minutes by its name's start ("android-device"), from its file."""
    out, job, name = {}, "", ""
    path = CI.parents[1] / workflow
    for line in path.read_text().splitlines() if path.is_file() else []:
        if m := re.match(r"^  ([\w-]+):\s*$", line):
            job = name = m.group(1)
        elif m := re.match(r"^    name: (.+)", line):
            name = m.group(1).split(" (")[0].strip()
        elif job and (m := re.match(r"^    timeout-minutes: (\d+)", line)):
            out[name] = int(m.group(1))
    return out


def usual(job: dict, siblings: list[dict], limits: dict[str, int]) -> float:
    """A job's usual minutes: measured where CI keeps its tests' seconds, else
    half its limit; never over half (a narrow run's one shard is short)."""
    name, half = job["name"], limits.get(job["name"].split(" (")[0], 360) / 2
    if m := re.match(r"e2e \((\d+)/(\d+)\)", name):
        tests = json.loads((CI / "e2e_timings.json").read_text())
        # Two browsers a shard, about two minutes' stack before the tests.
        return min(half, sum(sum(t.values()) for t in tests.values()) / 60 / 2 / int(m.group(2)) + 2)
    if m := re.match(r"ios \((\w+) \d+\)", name):
        n = sum(1 for j in siblings if j["name"].startswith(f"ios ({m.group(1)} "))
        # The device's every test over its shards, five minutes' boot and
        # install: ios-timings.json keeps each device's seconds apart
        # ({"iPhone": {...}, "iPad": {...}}); a flat file is the older form.
        timings = json.loads((CI / "ios-timings.json").read_text())
        seconds = timings.get(m.group(1), timings) if isinstance(timings.get(m.group(1)), dict) else timings
        return min(half, sum(v for v in seconds.values() if isinstance(v, (int, float))) / 60 / max(n, 1) + 5)
    return half


def run_findings(api, run: dict, runs: list[dict], now: datetime) -> list[tuple[str, str]]:
    out, rid, url = [], run["id"], run["html_url"]
    label = f"run {rid} ({run['name']} on {run['head_branch']})"
    if run["status"] == "pending" and minutes(run["created_at"], now) > PENDING:
        holder = next(
            (
                r
                for r in runs
                if r["id"] != rid
                and r["status"] in ("in_progress", "queued")
                and r["path"] == run["path"]
                and r["event"] == run["event"]
                and r["head_branch"] == run["head_branch"]
            ),
            None,
        )
        held = f", held by run {holder['id']} ({holder['html_url']})" if holder else ""
        out.append((f"pending:{rid}", f"{label} pending {minutes(run['created_at'], now):.0f} min{held}: {url}"))
    if run["status"] == "waiting" or run.get("conclusion") == "action_required":
        out.append((f"waiting:{rid}", f"{label} waits on an approval ({run['status']}, {run.get('conclusion')}): {url}"))
    if run["status"] not in ("in_progress", "queued"):
        return out
    jobs = api.get(f"actions/runs/{rid}/jobs?per_page=100")["jobs"]
    limits = timeouts(run["path"])
    for j in jobs:
        if j["status"] == "in_progress" and j.get("started_at"):
            took, normal = minutes(j["started_at"], now), usual(j, jobs, limits)
            if took > STALL * normal:
                step = next((s["name"] for s in j.get("steps", []) if s["status"] == "in_progress"), "?")
                out.append(
                    (
                        f"stalled:{j['id']}",
                        f"{j['name']} running {took:.0f} min, usually {normal:.0f}, in step \"{step}\" ({label}): {j['html_url']}",
                    )
                )
        elif j["status"] == "queued" and minutes(j["created_at"], now) > QUEUED:
            out.append(
                (
                    f"queued:{j['id']}",
                    f"{j['name']} queued {minutes(j['created_at'], now):.0f} min "
                    f"({label}; scripts/dev/gh-pool.sh shows what holds the runners): {j['html_url']}",
                )
            )
    cancels = [
        j for j in jobs if j.get("conclusion") == "cancelled" and j.get("completed_at") and minutes(j["completed_at"], now) > AFTER_CANCEL
    ]
    busy = [j["name"] for j in jobs if j["status"] in ("in_progress", "queued")]
    if cancels and busy:
        out.append(
            (
                f"cancel:{rid}",
                f"{label} still holds {', '.join(busy)} {minutes(cancels[0]['completed_at'], now):.0f} min "
                f"after a cancel; force-cancel: POST actions/runs/{rid}/force-cancel: {url}",
            )
        )
    return out


def first_error(api, check: dict) -> str:
    notes = api.get(f"check-runs/{check['id']}/annotations")
    errs = [a for a in notes if a.get("annotation_level") == "failure" and "Process completed" not in a.get("message", "")]
    return (errs or notes or [{"message": "no annotation"}])[0]["message"].splitlines()[0][:200]


def pr_findings(api, pr: dict, now: datetime) -> list[tuple[str, str]]:
    n, sha, agent = pr["number"], pr["head"]["sha"], pr["head"]["ref"].startswith("claude/")
    pull = api.get(f"pulls/{n}")
    checks = api.get(f"commits/{sha}/check-runs?per_page=100")["check_runs"]
    label, out = f"#{n} ({pr['head']['ref']})", []
    if pull.get("mergeable_state") == "dirty":
        out.append((f"dirty:{n}:{sha}", f"{label} conflicts with {pr['base']['ref']}: merge it in and push: {pr['html_url']}"))
    if not checks and minutes(pr["created_at"], now) > NO_CHECKS:
        out.append(
            (f"no-checks:{n}:{sha}", f"{label} open {minutes(pr['created_at'], now):.0f} min with no check started: {pr['html_url']}")
        )
    if agent and pull.get("auto_merge") is None:
        out.append((f"no-auto:{n}", f"{label} has no auto-merge (gh pr merge {n} --auto --merge): {pr['html_url']}"))
    failed = [c for c in checks if c.get("conclusion") in ("failure", "timed_out") and c["name"] != "CI passed"]
    for c in failed[:1] if agent or pull.get("mergeable_state") == "blocked" else []:
        job = api.get(f"actions/jobs/{c['id']}") if "/actions/runs/" in (c.get("details_url") or "") else {}
        step = next((s["name"] for s in job.get("steps", []) if s.get("conclusion") in ("failure", "timed_out")), "")
        why = failure_summary.infra(c["conclusion"], step, False, api.text(f"actions/jobs/{c['id']}/logs")) if job else ""
        if agent and why:
            out.append(
                (
                    f"infra:{n}:{c['id']}",
                    f"{label}: {c['name']} is the infrastructure's, not the code's ({why}); "
                    f"rerun: gh run rerun {job['run_id']} --failed: {c['html_url']}",
                )
            )
        elif pull.get("mergeable_state") == "blocked":
            out.append((f"blocked:{n}:{sha}", f"{label} blocked on {c['name']}: {first_error(api, c)}: {c['html_url']}"))
    return out


def findings(api, now: datetime) -> list[tuple[str, str]]:
    runs = api.get("actions/runs?per_page=50")["workflow_runs"]
    out = []
    for run in runs:
        recent = minutes(run["created_at"], now) < 24 * 60
        if run["path"] != SELF and (run["status"] != "completed" or (recent and run.get("conclusion") == "action_required")):
            out += run_findings(api, run, runs, now)
    for pr in api.get("pulls?state=open&per_page=50"):
        if not pr.get("draft"):
            out += pr_findings(api, pr, now)
    return out


def told(api, now: datetime) -> set[str]:
    """The keys the watchdog's comments on the open "Night CI" issue gave in the last day."""
    issues = [i for i in api.get("issues?state=open&per_page=100") if i["title"] == "Night CI" and "pull_request" not in i]
    if not issues:
        return set()
    since = (now - timedelta(days=1)).strftime("%Y-%m-%dT%H:%M:%SZ")
    keys = set()
    for c in api.get(f"issues/{issues[0]['number']}/comments?per_page=100&since={since}"):
        for m in re.finditer(re.escape(MARK) + r" (.*?) -->", c.get("body", "")):
            keys.update(m.group(1).split())
    return keys


def comment(found: list[tuple[str, str]], known: set[str], now: datetime) -> str:
    """The one comment for an episode: every finding, the new ones marked; nothing when none is new."""
    if not [k for k, _ in found if k not in known]:
        return ""
    lines = [f"- [ ] {'**new** ' if k not in known else ''}{text}" for k, text in found]
    return (
        f"CI watchdog, {now:%Y-%m-%d %H:%M} UTC: hung or blocked (scripts/ci/ci_watchdog.py; docs/CI.md, \"Hangs\").\n\n"
        + "\n".join(lines)
        + f"\n\n{MARK} {' '.join(k for k, _ in found)} -->"
    )


def main(argv: list[str]) -> int:
    api, now = Api(login()), datetime.now(timezone.utc)
    found = findings(api, now)
    for _, text in found:
        print(text, file=sys.stderr if "--github" in argv else sys.stdout)
    if "--github" in argv:
        print(comment(found, told(api, now), now))
        return 0
    if not found:
        print("ci_watchdog: nothing hung or blocked")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
