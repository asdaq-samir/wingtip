#!/usr/bin/env python3
"""CI does its own chores (the owner, 2026-12-05): when a pull request's CI
fails only on formatting or on generated files left stale, this formats or
regenerates them and pushes one commit to the pull request's branch.
.github/workflows/ci-autofix.yml runs it as three jobs, each on a machine
of its own (docs/CI.md, "CI autofix"):

  autofix.py plan          read the failed run; write `fixes` and `pr` to $GITHUB_OUTPUT
  autofix.py fix PATCH     in the branch's checkout, run each fix, write the diff (no token here)
  autofix.py push PATCH    apply the diff's allowed files to a fresh checkout, commit, push

plan only reads GitHub. It acts on a failed `pull_request` run of this
repository's own branch (never a fork's), whose branch still ends at the
commit that failed and whose commit is not this bot's own (MARK: no loop),
and only when every failed job's every failed step is one RULES knows: a
mise task's failure named by the task's last traced command (`set -x`), or
its own words. One failure of any other kind (a test, a lint, a budget)
and nothing is done: the run's red is the code's to fix.

fix runs the branch's own formatters (scripts/dev/format.sh) and tasks, so
its job holds no token: only the diff leaves it. push, run from main's copy
of this file, keeps of the diff what a fix may change: a formatter only the
pull request's own files, and no file made or removed; a generator its
task's outputs (GENERATED), made or removed among them. Nothing else, no
mode change, no rename. The commit's push starts the pull request's CI
again (MERGE_TOKEN), or a dispatch of ci.yml where only GITHUB_TOKEN is set.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MARK = "CI's chores only:"
# Colours, raw or as gh prints them ("^[" for the escape).
ANSI = re.compile(r"(\x1b|\^\[)\[[0-9;]*m")
STAMP = re.compile(r"^\S*\d{4}-\d\d-\d\dT[\d:.]+Z ?")
TASK_FAILED = re.compile(r"\[([\w-]+:[\w-]+)\] ERROR task failed")
SPOTLESS = re.compile(r"Failed to execute goal com\.diffplug\.spotless:spotless-maven-plugin:\S+:check")
# (mise task, its last traced command or None for any, its words or None, the fix).
RULES = [
    ("web:check", "npm run -s format:check", None, "format:web"),
    (
        "web:check",
        "git diff --exit-code -- apps/web/src/lib/api apps/web/src/lib/engine engine/facade/web-rules.txt",
        None,
        "run:web:check",
    ),
    ("web:generated", "set +x", None, "run:web:generated"),
    ("engine:lint", "cargo fmt --all --check", None, "format:rust"),
    (
        "engine:generated",
        "git diff --exit-code -- apps/web/src/lib/engine/wingtip-engine.wasm engine/licences "
        "apps/android/app/aboutlibraries/licenses/wingtip-engine.json apps/ios/Wingtip/Settings.bundle/com.mono0926.LicensePlist",
        None,
        "run:engine:generated",
    ),
    ("guards:python-format", None, None, "format:python"),
    ("ios:lint", "swiftformat apps/ios --lint --quiet", None, "format:swift"),
    ("android:check", "scripts/dev/format.sh --check kotlin", None, "format:kotlin"),
    ("gateway:test", None, SPOTLESS, "format:java"),
]
# What each generating task writes (its git diff's paths), which push may
# change, make or remove; the design generators' outputs are added from
# scripts/areas.yml. test_autofix.py holds each path to its task's file.
GENERATED = {
    "web:check": ["apps/web/src/lib/api", "apps/web/src/lib/engine", "engine/facade/web-rules.txt"],
    "web:generated": [
        "apps/ios/WingtipKit/API",
        "apps/ios/WingtipKit/Sources/WingtipKit/API/Generated",
        "apps/ios/WingtipKit/Sources/WingtipKit/Engine/Generated",
        "apps/android/app/src/main/kotlin/app/wingtipmaps/android/api/generated",
        "apps/android/app/src/main/kotlin/app/wingtipmaps/android/engine/generated",
        "docs/brand",
        "docs/store",
        "apps/ios/Wingtip/Assets.xcassets",
        "apps/ios/WingtipWatch/Assets.xcassets",
        "apps/android/app/src/main/res",
        "apps/web/public",
        "apps/site/assets",
    ],
    "engine:generated": [
        "apps/web/src/lib/engine/wingtip-engine.wasm",
        "engine/licences",
        "apps/android/app/aboutlibraries/licenses/wingtip-engine.json",
        "apps/ios/Wingtip/Settings.bundle/com.mono0926.LicensePlist",
    ],
}


def say(text: str) -> None:
    print(f"autofix: {text}", flush=True)


def gh(*args: str) -> str:
    return subprocess.run(["gh", *args], capture_output=True, text=True, check=True).stdout


def git(*args: str, check: bool = True) -> str:
    return subprocess.run(["git", "-c", "core.hooksPath=/dev/null", *args], capture_output=True, text=True, check=check).stdout


def task_lines(task: str) -> set[str]:
    area, name = task.split(":")
    path = ROOT / "mise-tasks" / area / name
    return {line.strip() for line in path.read_text().splitlines()} if path.exists() else set()


def failed_steps(log: str) -> list[list[str]]:
    """Each step of a job's log that ended in a non-zero exit, as its lines."""
    lines = [STAMP.sub("", ANSI.sub("", raw.split("\t", 2)[-1])) for raw in log.splitlines()]
    steps, current = [], []
    for line in lines:
        if line.startswith("##[group]Run "):
            current = []
            steps.append(current)
        current.append(line)
    return [s for s in steps if any(re.match(r"##\[error\]Process completed with exit code [1-9]", ln) for ln in s)]


def classify(step: list[str]) -> str | None:
    """The fix for one failed step, or None where it is no chore."""
    tasks = [m.group(1) for ln in step if (m := TASK_FAILED.search(ln))]
    if len(tasks) != 1:
        return None
    task = tasks[0]
    # The last command traced; but where the task's own `git diff` or
    # `set +x` was traced, the diff printed after it starts lines with "+"
    # too, so the last of the task's own lines is the command that failed.
    plus = [ln[2:].strip() for ln in step if ln.startswith("+ ")]
    own = [p for p in plus if p in task_lines(task) | {"set +x"}]
    last = own[-1] if own and (own[-1] == "set +x" or own[-1].startswith("git diff")) else (plus[-1] if plus else None)
    for rule_task, trace, words, fix in RULES:
        if rule_task != task or (trace and trace != last):
            continue
        if words and not any(words.search(ln) for ln in step):
            continue
        return fix
    return None


def plan() -> int:
    repo, run_id = os.environ["GH_REPO"], os.environ["RUN_ID"]
    run = json.loads(gh("api", f"repos/{repo}/actions/runs/{run_id}"))
    branch, sha = run["head_branch"], run["head_sha"]
    if run["conclusion"] != "failure" or run["event"] != "pull_request":
        return say(f"run {run_id} is a {run['event']} run that ended {run['conclusion']}; nothing to do") or 0
    if (run.get("head_repository") or {}).get("full_name") != repo:
        return say(f"run {run_id} is of a fork; nothing to do") or 0
    if (run.get("head_commit") or {}).get("message", "").startswith(MARK):
        return say(f"{sha[:9]} is this bot's own commit, never fixed again; nothing to do") or 0
    prs = json.loads(gh("pr", "list", "--head", branch, "--state", "open", "--json", "number,isCrossRepository"))
    pr = next((p["number"] for p in prs if not p["isCrossRepository"]), None)
    if not pr:
        return say(f"no open pull request from {branch}; nothing to do") or 0
    if gh("api", f"repos/{repo}/git/ref/heads/{branch}", "--jq", ".object.sha").strip() != sha:
        return say(f"{branch} has moved on from {sha[:9]}; its newer run answers for it") or 0
    jobs = json.loads(gh("api", "--paginate", "--slurp", f"repos/{repo}/actions/runs/{run_id}/jobs?per_page=100"))
    fixes: list[str] = []
    for job in (j for page in jobs for j in page["jobs"]):
        # The gate, and the check runs a test report makes (no steps), follow the jobs.
        if job["conclusion"] in ("success", "skipped", "neutral") or job["name"] == "CI passed" or not job["steps"]:
            continue
        steps = failed_steps(gh("run", "view", "--job", str(job["id"]), "--log"))
        found = [classify(s) for s in steps]
        if not steps or None in found:
            return say(f"{job['name']} failed on more than a chore; nothing to do") or 0
        fixes += [f for f in found if f and f not in fixes]
    if not fixes:
        return say("no failed step found; nothing to do") or 0
    say(f"#{pr} {branch} at {sha[:9]}: {' '.join(fixes)}")
    with open(os.environ.get("GITHUB_OUTPUT", os.devnull), "a") as out:
        out.write(f"fixes={' '.join(fixes)}\npr={pr}\n")
    return 0


def fix(patch: str) -> int:
    """The branch's own formatters and tasks, here, into the diff PATCH."""
    for item in os.environ.get("FIXES", "").split():
        kind, what = item.split(":", 1)
        cmd = ["scripts/dev/format.sh", what] if kind == "format" else ["mise", "run", what]
        code = subprocess.run(cmd).returncode
        if kind == "format" and code:
            print(f"::notice title=CI autofix::{what}: format.sh exited {code}; what it did lay out is kept")
    new = git("ls-files", "-o", "--exclude-standard", "-z").split("\0")
    if any(new):
        git("add", "--intent-to-add", "--", *[n for n in new if n])
    Path(patch).write_text(git("diff", "--binary"))
    say(f"{len(git('diff', '--name-only').split())} file(s) changed")
    return 0


def allowed(path: str, fixes: list[str], own: set[str]) -> tuple[bool, bool]:
    """Whether push may change PATH, and whether it may make or remove it."""
    made = any(
        path == p or path.startswith(p.rstrip("/") + "/")
        for f in fixes
        if f.startswith("run:")
        for p in GENERATED[f[4:]] + (generator_outputs() if f == "run:web:generated" else [])
    )
    return made or (path in own and any(f.startswith("format:") for f in fixes)), made


def generator_outputs() -> list[str]:
    rows = subprocess.run([sys.executable, str(ROOT / "scripts/areas.py"), "generators"], capture_output=True, text=True, check=True)
    return [o for row in rows.stdout.splitlines() for o in row.split("\t")[-1].split()]


def push(patch: str) -> int:
    fixes, pr, branch = os.environ["FIXES"].split(), os.environ["PR"], os.environ["BRANCH"]
    text = Path(patch).read_text() if Path(patch).exists() else ""
    if not text.strip():
        return say("the fixes changed nothing; nothing to do") or 0
    own = set(gh("api", "--paginate", f"repos/{os.environ['GH_REPO']}/pulls/{pr}/files?per_page=100", "--jq", ".[].filename").split())
    for line in git("apply", "--summary", patch).splitlines():
        m = re.match(r"\s*(create|delete) mode \d+ (.+)$", line)
        if not m or not allowed(m.group(2), fixes, own)[1]:
            print(f"::warning title=CI autofix::the diff does more than a fix may ({line.strip()}); not applied")
            return 1
    git("apply", "--index", patch)
    keep, drop = [], []
    for path in git("diff", "--cached", "--name-only").split():
        (keep if allowed(path, fixes, own)[0] else drop).append(path)
    if drop:
        git("restore", "--staged", "--worktree", "--", *drop, check=False)
        say(f"left as they were, no fix's to change: {' '.join(drop)}")
    if not keep:
        return say("no file a fix may change was changed; nothing to do") or 0
    run_url = os.environ.get("RUN_URL", "")
    message = (
        f"{MARK} {' '.join(fixes)} after CI failed on {os.environ['SHA'][:9]} ({run_url}). CI's autofix "
        "(.github/workflows/ci-autofix.yml, scripts/ci/autofix.py) formats and regenerates a pull request whose "
        "only failures are those, once per failed commit and never its own, so a run that still fails is the code's to fix."
    )
    if os.environ.get("DRY_RUN") == "1":
        print(git("diff", "--cached", "--stat"))
        return say(f"dry run: would commit {len(keep)} file(s) to {branch}:\n{message}") or 0
    bot = ["-c", "user.name=github-actions[bot]", "-c", "user.email=41898282+github-actions[bot]@users.noreply.github.com"]
    git(*bot, "commit", "-q", "--no-verify", "-m", message, "--", *keep)
    # The token reaches git through a helper reading the environment: in no
    # command line and no file. No force: a branch that moved on refuses.
    helper = "!f() { echo username=x-access-token; echo \"password=$PUSH_TOKEN\"; }; f"
    git("-c", "credential.helper=", "-c", f"credential.helper={helper}", "push", "-q", "--no-verify", "origin", f"HEAD:refs/heads/{branch}")
    say(f"{len(keep)} file(s) fixed on {branch} ({git('rev-parse', '--short', 'HEAD').strip()})")
    if os.environ.get("HAS_MERGE_TOKEN") != "true":
        # GITHUB_TOKEN's push starts no workflow: CI is started by hand.
        gh("workflow", "run", "ci.yml", "--ref", branch)
        say("CI started by dispatch (no MERGE_TOKEN)")
    return 0


def main(argv: list[str]) -> int:
    if len(argv) >= 1 and argv[0] == "plan":
        return plan()
    if len(argv) == 2 and argv[0] in ("fix", "push"):
        return fix(argv[1]) if argv[0] == "fix" else push(argv[1])
    print(__doc__.split("\n\n")[1])
    return 64


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
