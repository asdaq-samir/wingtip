#!/usr/bin/env python3
"""The iOS tests split into shards of about equal time (scripts/ci/ios.sh,
ci.yml's ios-test jobs; docs/CI.md, "iOS").

  plan <device> <shards> [reached]   the -only-testing ids of each shard,
      as JSON (a list of lists). The iPhone runs every test; the iPad only
      those marked `// @ipad: <why>` above their class or test method,
      the ones whose screen differs on the iPad (as the web's desktop
      project runs only @layout). `reached`, a file of `reach`'s
      targets, limits them to those; with none, every test.
  timings <xcresult> [out]   a run's result bundle's seconds, written to out
      (ios_test.sh's $OUT/ios-timings.json, ci.yml's ios-timings-<device>-<i>).
  refresh <run-id | file>...   ios-timings.json refreshed from each run's
      ios-timings-<device>-<i> artifacts (scripts/dev/ci-artifact.sh) or a
      file of `timings` whose name holds its device; a later one's figure
      wins. Run on a full run's id when the tests have changed much, or
      when a shard runs far past the others.
  reach                the -only-testing targets a change reaches, one a
      line, from the changed paths on stdin (ios.sh, at night since the
      last green night): see REACH.
  ipad                 the iPad's tests, each with its marker's why.
  setup <began>        from a result bundle's action log on stdin (the
      action's log as JSON), the seconds from xcodebuild's start (`began`,
      epoch seconds) to its test action's start: its own setup, printed
      by ios_test.sh.

Each shard is filled longest first, onto the one with the least time so far
(timings from ios-timings.json, CI's measured seconds for each device, as
the iPad's simulator runs the same test slower; a test the device has no
figure for takes the other's). The unit tests go
as one target, a UI class as one unless it is slow (over SLOW seconds), when
its tests go one by one so no class sets the shards' pace. A class or test
with no timing (new since the file was written) goes to the shard with the
least, so a new test is never left out; the tests themselves are read from
the source, never from the timings.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
UI = ROOT / "apps" / "ios" / "WingtipUITests"
TIMINGS = Path(__file__).with_name("ios-timings.json")
SLOW = 180.0
UNKNOWN = 30.0
APP = "apps/ios/Wingtip/"
# The app's sources each UI class drives, as prefixes of paths under
# apps/ios/Wingtip/ (test_ios_shards.py checks every class has a line and
# every prefix names a file). SHELL is the app's frame every class stands
# on: the launch, the root and its sheet, the cards' host, the map, the
# search, the design and the words. The card, audit and sheet classes
# open every card (CardTests.cards), so they drive the whole app but the
# folders in OFF_SCREEN, which no UI test opens.
SHELL = (
    "WingtipApp.swift",
    "Session.swift",
    "Navigation/",
    "Views/Root",
    "Views/SplitLayout",
    "Views/Map",
    "Map/",
    "Search/",
    "Design/",
    "Words/",
    "Tiles/",
    "Offline/",
    "API/",
    "Engine/",
    "Assets.xcassets/",
    "Localizable.xcstrings",
    "PrivacyInfo.xcprivacy",
)
OFF_SCREEN = (
    "Activity/",
    "Atc/",
    "Diagnostics/",
    "Drills/",
    "Intents/",
    "Logbook/",
    "OnDevice/",
    "Receiver/",
    "Scratchpad/",
    "Shared/",
    "Voice/",
    "WeatherWatch/",
)
EVERY_CARD = ("",)
REACH: dict[str, tuple[str, ...]] = {
    "AccessibilityAuditTests": EVERY_CARD,
    "ApproachActionsTests": (*SHELL, "Plates/", "Route/", "Brief/", "Views/Approach", "Views/Route", "DryRun.swift"),
    "CardRuleTests": EVERY_CARD,
    "CardScrollTests": EVERY_CARD,
    "CardSmokeTests": (*SHELL, "Views/Airport"),
    "DocumentsIPadTests": (*SHELL, "Documents/", "Library/", "Views/YouView"),
    "IPadLayoutTests": SHELL,
    "LaunchTests": (*SHELL, "Views/YouView", "Views/Account"),
    "MapButtonsTests": SHELL,
    "PlateMapTests": (*SHELL, "Plates/", "Route/", "Views/Route"),
    "SheetPageToggleTests": (*SHELL, "Route/", "Views/Route", "Views/Airport"),
    "StoreShotsTests": (),
}
CLASS = re.compile(r"^\s*(?:final\s+)?class\s+(\w+)\s*:\s*XCTestCase")
TEST = re.compile(r"^\s*func\s+(test\w+)\s*\(")
MARK = re.compile(r"^\s*//\s*@ipad:\s*(.+)$")


def inventory() -> dict[str, dict]:
    """Every UI test class: its tests and which are the iPad's, and why."""
    classes: dict[str, dict] = {}
    for path in sorted(UI.glob("*.swift")):
        current, why = None, None
        for line in path.read_text().splitlines():
            if m := MARK.match(line):
                why = m[1].strip()
            elif m := CLASS.match(line):
                current = classes.setdefault(m[1], {"tests": [], "ipad": {}, "whole": None})
                current["whole"], why = why, None
            elif current is not None and (m := TEST.match(line)):
                current["tests"].append(m[1])
                if why or current["whole"]:
                    current["ipad"][m[1]] = why or current["whole"]
                why = None
    return classes


def items(device: str, timings: dict[str, float], reached: set[str] | None) -> list[tuple[str, float | None]]:
    """What a shard can be given, each with its seconds (None: not timed)."""

    def wanted(target: str) -> bool:
        return reached is None or target in reached or target.split("/")[0] in reached

    out: list[tuple[str, float | None]] = []
    if device != "iPad":
        if reached is None or "WingtipTests" in reached:
            out.append(("WingtipTests", timings.get("WingtipTests")))
        else:
            out += [(t, None) for t in sorted(reached) if t.startswith("WingtipTests/")]
    for cls, info in inventory().items():
        target = f"WingtipUITests/{cls}"
        if not info["tests"] or not wanted(target):
            continue
        tests = list(info["ipad"]) if device == "iPad" else info["tests"]
        if not tests:
            continue
        timed = [timings.get(f"{target}/{t}") for t in tests]
        total = sum(t for t in timed if t is not None) if any(t is not None for t in timed) else None
        whole = device != "iPad" or len(tests) == len(info["tests"])
        if whole and (total is None or total < SLOW):
            out.append((target, total))
        else:
            out += [(f"{target}/{t}", s) for t, s in zip(tests, timed)]
    return out


def device_timings(device: str) -> dict[str, float]:
    every = json.loads(TIMINGS.read_text()) if TIMINGS.is_file() else {}
    other = "iPhone" if device == "iPad" else "iPad"
    return every.get(other, {}) | every.get(device, {})


def plan(device: str, shards: int, reached: set[str] | None) -> list[list[str]]:
    timings = device_timings(device)
    load = [[0.0, []] for _ in range(max(1, shards))]
    work = items(device, timings, reached)
    timed = sorted((i for i in work if i[1] is not None), key=lambda i: (-i[1], i[0]))
    for target, secs in timed + [(t, None) for t, s in work if s is None]:
        least = min(load, key=lambda s: s[0])
        least[0] += secs if secs is not None else UNKNOWN
        least[1].append(target)
    return [sorted(s[1]) for s in load if s[1]]


def timings_from(bundle: str) -> dict[str, float]:
    raw = subprocess.run(
        ["xcrun", "xcresulttool", "get", "test-results", "tests", "--path", bundle, "--format", "json"],
        check=True,
        capture_output=True,
        text=True,
    ).stdout
    out: dict[str, float] = {}

    def walk(node: dict) -> None:
        if node.get("nodeType") == "Test Case":
            url = node.get("nodeIdentifierURL", "")
            m = re.search(r"/(Wingtip(?:UI)?Tests)/(.+)$", url)
            if m:
                secs = round(node.get("durationInSeconds") or 0.0, 1)
                if m[1] == "WingtipTests":
                    out["WingtipTests"] = round(out.get("WingtipTests", 0.0) + secs, 1)
                else:
                    out[f"WingtipUITests/{m[2].removesuffix('()')}"] = secs
        for child in node.get("children", []):
            walk(child)

    for node in json.loads(raw)["testNodes"]:
        walk(node)
    return dict(sorted(out.items()))


def reach(changed: list[str]) -> list[str]:
    """WingtipTests for any change but to a UI test; a changed UI class
    itself; the classes whose REACH an app source matches; and every class
    for anything else the area holds (WingtipKit, the project, the UI
    tests' support, the engine, the fixtures, CI's files), as it may move
    any screen."""
    classes = list(inventory())
    out: set[str] = set()
    for path in changed:
        if path.endswith(".md"):
            continue
        ui = re.match(r"apps/ios/WingtipUITests/(\w+Tests)\.swift$", path)
        if ui:
            out.add(f"WingtipUITests/{ui[1]}")
            continue
        out.add("WingtipTests")
        if path.startswith(("apps/ios/WingtipTests/", "apps/ios/WingtipWatch", "apps/ios/WingtipWidgets/")):
            continue
        if not path.startswith(APP):
            out.update(f"WingtipUITests/{c}" for c in classes)
            continue
        inner = path.removeprefix(APP)
        for cls in classes:
            prefixes = REACH.get(cls, EVERY_CARD)
            if prefixes == EVERY_CARD and inner.startswith(OFF_SCREEN):
                continue
            if any(inner.startswith(p) for p in prefixes):
                out.add(f"WingtipUITests/{cls}")
    return sorted(out)


def refresh(sources: list[str]) -> None:
    every: dict[str, dict[str, float]] = json.loads(TIMINGS.read_text()) if TIMINGS.is_file() else {}
    every = {d: t for d, t in every.items() if isinstance(t, dict)}
    files: list[Path] = []
    for source in sources:
        if not source.isdigit():
            files.append(Path(source))
            continue
        fetch = ROOT / "scripts" / "dev" / "ci-artifact.sh"
        names = subprocess.run([fetch, source, "--names"], check=True, capture_output=True, text=True).stdout
        for name in sorted({line.split()[0] for line in names.splitlines() if line.startswith("ios-timings-")}):
            folder = subprocess.run([fetch, source, name], check=True, capture_output=True, text=True).stdout.strip()
            files.append(Path(folder) / "ios-timings.json")
    for path in files:
        device = next((d for d in ("iPhone", "iPad") if d in f"{path.parent.name}/{path.name}"), None)
        if device is None or not path.is_file():
            sys.exit(f"ios_shards.py: no device in {path}'s name, or no such file")
        every.setdefault(device, {}).update(json.loads(path.read_text()))
        print(f"ios_shards.py: {device} from {path}")
    out = {d: dict(sorted(every[d].items())) for d in sorted(every)}
    TIMINGS.write_text(json.dumps(out, indent=1) + "\n")


def main(argv: list[str]) -> None:
    if argv[0] == "plan":
        reached = None
        if len(argv) > 3:
            reached = {line.strip() for line in Path(argv[3]).read_text().splitlines() if line.strip()}
        print(json.dumps(plan(argv[1], int(argv[2]), reached)))
    elif argv[0] == "timings":
        Path(argv[2]).write_text(json.dumps(timings_from(argv[1]), indent=1) + "\n")
    elif argv[0] == "reach":
        print("\n".join(reach([line.strip() for line in sys.stdin if line.strip()])))
    elif argv[0] == "refresh":
        refresh(argv[1:])
    elif argv[0] == "setup":
        action = json.load(sys.stdin)
        print(f"ios_test.sh: xcodebuild's setup {action['startTime'] - float(argv[1]):.0f} s before its tests")
    elif argv[0] == "ipad":
        for cls, info in inventory().items():
            for test, why in info["ipad"].items():
                print(f"{cls}/{test}: {why}")
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
