"""scripts/areas.py reads .github/filters.yml, the one table of which area a
changed path reaches: ci.yml's `changes` job, scripts/dev/check.sh
all-changed and the pre-push hook all through areas.py (decision 0068). An area missed here is a check that passes
on the Mac and fails in CI; an area added for nothing is minutes for nothing.
"""

import subprocess
import sys
from pathlib import Path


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
    # ci.yml reads `ci` (every area on a pull request), `images` (main's
    # deploy build) and `stack` (a pull request's browser specs build the
    # stack's images) from these; none is an area.
    assert areas(".github/workflows/ci.yml", "services/gateway/pom.xml", cmd="hits") == ["ci", "gateway", "images", "stack"]


def test_a_tool_bump_reaches_every_area_that_reads_the_file():
    # As dorny/paths-filter matches it in ci.yml: the file, not its lines.
    blocks, area = {}, None
    for line in (ROOT / ".github" / "filters.yml").read_text().splitlines():
        if line and not line.startswith((" ", "#")):
            area = line.rstrip(":")
        elif area and line.strip() == "- .tool-versions":
            blocks[area] = True
    run = subprocess.run(
        [sys.executable, str(ROOT / "scripts" / "areas.py"), "areas"], input=".tool-versions\n", capture_output=True, text=True, check=True
    )
    assert sorted(run.stdout.split()) == sorted(a for a in blocks if a not in ("ci", "images"))
