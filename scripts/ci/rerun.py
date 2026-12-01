#!/usr/bin/env python3
"""A dispatch's `tests` (ci.yml), routed: which jobs run and what each is
given, so a red test in any area is rerun on CI alone, in minutes
(docs/CI.md, "Reproducing a failure"). Each selector names its area:

  e2e:<spec[:line]>            a browser spec (e2e.sh, e2e_recorded.sh: SPECS)
  ios:<Class>                  an iOS test class: the app's UI or unit tests
                               (ios.sh plan), or WingtipKit's (ios_logic.sh)
  android:<Class[.method]>     a unit test (android.sh) or an instrumented one
                               (android_device_tests.sh), by where it lives
  py:<service>:<node id>       pytest's node id in that service (python.sh)
  engine:<crate>[::<test>]     a crate's tests, or those matching <test> (engine.sh)
  java:<Class[#method]>        a gateway test (gateway.sh)
  web:<vitest file>            a unit test file (web.sh)

Reads TESTS (space-separated selectors) and SPECS (the old browser-spec
input, each one e2e:), and prints for $GITHUB_OUTPUT:

  areas=[...]           the jobs' areas: ci.yml's names, with ios-logic and
                        android-device for those parts alone
  tests={area: "..."}   each area's selectors without their prefix; {} when none
  android_device=[...]  the emulator jobs' matrix for the named classes, [] when none

An unknown area, service, crate, file or class fails here, named, before
any runner starts.
"""

from __future__ import annotations

import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
# python.sh's services that run pytest.
SERVICES = ("planner", "wingtip", "ingest", "weather", "jobs", "xplane")
ANDROID = ROOT / "apps/android/app/src"
IOS = ROOT / "apps/ios"


def fail(message: str) -> None:
    print(f"::error title=tests::{message}", file=sys.stderr)
    sys.exit(1)


def crates() -> set[str]:
    names = set()
    for toml in (ROOT / "engine").glob("**/Cargo.toml"):
        if "target" in toml.parts:
            continue
        m = re.search(r'^name = "([^"]+)"', toml.read_text(), re.M)
        if m and "[package]" in toml.read_text():
            names.add(m.group(1))
    return names


def android(sel: str) -> tuple[str, str, bool]:
    """(area, the selector for its runner, on the tablet): a unit test's
    Gradle filter, or an instrumented test's `pkg.Class[#method]`."""
    name, _, method = sel.partition("#")
    parts = name.split(".")
    if not method and len(parts) > 1 and parts[-1][:1].islower():
        method = parts.pop()
    cls = parts[-1]
    for kind in ("test", "androidTest"):
        found = sorted((ANDROID / kind).glob(f"**/{cls}.kt"))
        if found:
            text = found[0].read_text()
            if kind == "test":
                return "android", f"*.{cls}" + (f".{method}" if method else ""), False
            package = re.search(r"^package ([\w.]+)", text, re.M)
            full = (f"{package.group(1)}." if package else "") + cls
            return "android-device", full + (f"#{method}" if method else ""), "@LargeScreen" in text
    fail(f"android:{sel}: no {cls}.kt under apps/android/app/src/test or androidTest")
    raise AssertionError


def ios(sel: str) -> tuple[str, str]:
    """ios-logic for a WingtipKit test, else the simulator's, its target named."""
    if "/" in sel or sel == "WingtipTests":
        return "ios", sel
    declares = re.compile(rf"\b(?:class|struct|enum|extension)\s+{re.escape(sel)}\b")
    # WingtipKit's on Linux (ios-logic), the unit tests by their target, the UI tests bare (ios.sh plan).
    places = (("WingtipKit/Tests", "ios-logic", ""), ("WingtipTests", "ios", "WingtipTests/"), ("WingtipUITests", "ios", ""))
    for folder, area, target in places:
        if any(declares.search(f.read_text(errors="replace")) for f in (IOS / folder).glob("**/*.swift")):
            return area, target + sel
    fail(f"ios:{sel}: no test class of that name under apps/ios")
    raise AssertionError


def route(selectors: list[str]) -> tuple[list[str], dict[str, list[str]], list[dict]]:
    tests: dict[str, list[str]] = {}
    tablet: list[str] = []
    for sel in selectors:
        kind, _, rest = sel.partition(":")
        if not rest:
            fail(f'"{sel}" names no area: e2e, ios, android, py, engine, java or web, then ":"')
        if kind == "e2e":
            area, value = "e2e", rest
        elif kind == "ios":
            area, value = ios(rest)
        elif kind == "android":
            area, value, wide = android(rest)
            if wide:
                tablet.append(value)
                continue
        elif kind == "py":
            area, _, value = rest.partition(":")
            if area not in SERVICES or not value:
                fail(f"py:{rest}: py:<service>:<node id>, the service one of {', '.join(SERVICES)}")
        elif kind == "engine":
            crate = rest.split("::")[0]
            if crate not in crates():
                fail(f"engine:{rest}: no crate {crate} in engine/")
            area, value = "engine", rest
        elif kind == "java":
            area, value = "gateway", rest
        elif kind == "web":
            value = rest.removeprefix("apps/web/")
            if not (ROOT / "apps/web" / value).is_file():
                fail(f"web:{rest}: no file apps/web/{value}")
            area = "web"
        else:
            fail(f'"{sel}": no area {kind}; e2e, ios, android, py, engine, java or web')
        tests.setdefault(area, []).append(value)
    matrix = []
    if "android-device" in tests:
        matrix.append({"name": "phone", "device": "phone", "shard": "", "profile": "", "tests": ",".join(tests["android-device"])})
    if tablet:
        tests.setdefault("android-device", [])
        matrix.append({"name": "tablet", "device": "tablet", "shard": "", "profile": "pixel_tablet", "tests": ",".join(tablet)})
    return sorted(tests), tests, matrix


def main() -> None:
    selectors = os.environ.get("TESTS", "").split() + [f"e2e:{s}" for s in os.environ.get("SPECS", "").split()]
    areas, tests, matrix = route(selectors)
    print("areas=" + json.dumps(areas, separators=(",", ":")))
    print("tests=" + json.dumps({a: " ".join(v) for a, v in tests.items()}, separators=(",", ":")))
    print("android_device=" + json.dumps(matrix, separators=(",", ":")))


if __name__ == "__main__":
    main()
