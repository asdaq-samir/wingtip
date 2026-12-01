"""scripts/areas.py reads .github/filters.yml, the one table of which area a
changed path reaches: ci.yml's `changes` job, scripts/dev/check.sh
all-changed and the pre-push hook all through areas.py (decision 0068). An area missed here is a check that passes
on the Mac and fails in CI; an area added for nothing is minutes for nothing.
"""

import os
import subprocess
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parents[3]


def areas(*paths: str, cmd: str = "areas") -> list[str]:
    run = subprocess.run(
        [sys.executable, str(ROOT / "scripts" / "areas.py"), cmd], input="\n".join(paths) + "\n", capture_output=True, text=True, check=True
    )
    return run.stdout.split()


def test_a_web_change_is_the_web_and_its_specs():
    assert areas("apps/web/src/components/Map.tsx") == ["web", "e2e"]


def test_the_engine_reaches_the_apps_only_through_what_it_builds():
    assert areas("engine/crates/altitude/src/lib.rs") == ["engine"]
    assert areas("apps/web/src/lib/engine/wingtip-engine.wasm") == ["web", "e2e", "planner", "wingtip", "ios", "android"]


def test_wingtip_reaches_every_python_that_imports_it():
    assert areas("services/planner/wingtip/airspace.py") == ["e2e", "planner", "wingtip", "ingest", "weather", "jobs"]


def test_a_phone_change_is_its_phone_alone():
    assert areas("apps/ios/Wingtip/App.swift") == ["ios"]
    assert areas("apps/android/app/src/main/kotlin/app/wingtipmaps/android/Plan.kt") == ["android"]


def test_a_change_to_ci_reaches_every_area():
    assert set(areas(".github/workflows/ci.yml")) >= {"web", "engine", "gateway", "planner", "ios", "android"}


def test_words_alone_reach_nothing():
    assert areas("docs/CI.md") == []


def test_hits_keep_ci_and_the_deploy_images_for_the_changes_job():
    # ci.yml reads `ci` (every area on a pull request) and `images` (main's
    # deploy build) from these; neither is an area.
    assert areas(".github/workflows/ci.yml", "services/gateway/pom.xml", cmd="hits") == ["ci", "gateway", "images"]


def base_with(old: str, new: str) -> str:
    """A commit, written beside the repository's objects, whose .tool-versions
    has `old` where the checkout has `new`: the checkout as a bump of it."""
    git = ["git", "-C", str(ROOT)]
    if subprocess.run([*git, "rev-parse", "--git-dir"], capture_output=True).returncode:
        pytest.skip("no git repository here (a worktree mounted without its main checkout)")
    text = (ROOT / ".tool-versions").read_text()
    assert new in text
    blob = subprocess.run([*git, "hash-object", "-w", "--stdin"], input=text.replace(new, old), capture_output=True, text=True, check=True)
    entry = f"100644 blob {blob.stdout.strip()}\t.tool-versions\n"
    tree = subprocess.run([*git, "mktree"], input=entry, capture_output=True, text=True, check=True)
    who = {f"GIT_{role}_{part}": value for role in ("AUTHOR", "COMMITTER") for part, value in (("NAME", "test"), ("EMAIL", "test@invalid"))}
    commit = subprocess.run(
        [*git, "commit-tree", tree.stdout.strip(), "-m", "base"], capture_output=True, text=True, check=True, env={**os.environ, **who}
    )
    return commit.stdout.strip()


def tool_bump(old: str, new: str) -> list[str]:
    run = subprocess.run(
        [sys.executable, str(ROOT / "scripts" / "areas.py"), "areas"],
        input=".tool-versions\n",
        capture_output=True,
        text=True,
        check=True,
        env={**os.environ, "BASE": base_with(old, new)},
    )
    return run.stdout.split()


def test_a_tool_bump_reaches_the_areas_that_run_it():
    # Renovate's weekly bumps (2026-12-01): ruff, the Python areas; a guard's
    # linter, none (guards runs on every pull request); never every area.
    ruff = next(line for line in (ROOT / ".tool-versions").read_text().splitlines() if line.startswith("ruff "))
    assert tool_bump("ruff 0.0.1", ruff) == ["planner", "wingtip", "ingest", "weather", "jobs", "xplane", "sim"]
    semgrep = next(line for line in (ROOT / ".tool-versions").read_text().splitlines() if line.startswith("semgrep "))
    assert tool_bump("semgrep 0.0.1", semgrep) == []
