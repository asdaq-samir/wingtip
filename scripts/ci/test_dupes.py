#!/usr/bin/env python3
"""No duplicated test or journey (CLAUDE.md, "Simplicity rules"; the owner,
2026-11-28: no test or journey walked twice, on any platform).

Three counts, each a layer's, none allowed to rise:

  titles    two tests of one layer (the browser specs, vitest, pytest, the
            gateway's JUnit, XCTest, Android's tests) whose titles are the
            same once normalized: case, punctuation, tags, a test_ or test
            prefix and the small words dropped, camelCase and snake_case
            split into words.
  journeys  two browser tests from the same start (the pages, the routes
            mocked, the init scripts and the helpers' arguments) whose
            ordered page actions (goto paths, the getBy*/locator targets of
            each click, fill, press, tap, check or hover, the helpers called,
            a local helper's own actions in its place) are the same, or the
            one's (four or more) wholly inside the other's, in order. A test
            that carries `// unique: <what it checks that the other does
            not>` (three words or more, above it or in its body) is left out.
            The same for the iPhone's UI tests across classes, from the same
            launch arguments, by their taps, typing, swipes and drags
            (dupe_swift_journeys.py); the xctest titles take in WingtipKit's
            own tests, so a unit test copied into the app's is found.
  engine    a web, phone or Python test file that runs a shared fixture's
            cases through the engine (callEngine, Engine.call*, wingtip_native
            .call) against their answers, where the Rust tests (engine/) read
            the same fixture and own its cases: one wiring test a platform
            is allowed (WIRING).

scripts/ci/test_dupes_baseline.json holds each count at its lowest so far:
a count above it fails, with the pairs found; `--write` lowers it; with
`--base REF` a baseline raised against REF fails, as simplicity_ratchet.py's.
The standard library only, for the Mac's python3; about a second.

  python3 scripts/ci/test_dupes.py             check
  python3 scripts/ci/test_dupes.py --base REF  and the baseline not raised against REF (guards)
  python3 scripts/ci/test_dupes.py --write     lower the baseline to today's counts
  python3 scripts/ci/test_dupes.py --list      print every finding
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
from collections import defaultdict
from pathlib import Path

from dupe_journeys import TS_TEST, same_journeys
from dupe_swift_journeys import same_swift_journeys

ROOT = Path(__file__).resolve().parents[2]
BASELINE_PATH = "scripts/ci/test_dupes_baseline.json"
BASELINE = ROOT / BASELINE_PATH

LAYERS = {
    "e2e": re.compile(r"^apps/web/e2e/.*\.spec\.ts$"),
    "vitest": re.compile(r"^apps/web/(src|scripts)/.*\.test\.tsx?$"),
    "pytest": re.compile(r"^(services|scripts)/.*(^|/)test_\w+\.py$"),
    "junit": re.compile(r"^services/gateway/src/test/.*\.java$"),
    "xctest": re.compile(r"^apps/ios/(\w*Tests|WingtipKit/Tests)/.*\.swift$"),
    "android": re.compile(r"^apps/android/.*/src/(test|androidTest)/.*\.kt$"),
}
# The one test a platform keeps that passes the shared fixtures through its
# own bridge to the engine, whose Rust tests own the cases.
WIRING = {
    "web": "apps/web/src/lib/engine/engine.test.ts",
    "ios": "apps/ios/WingtipTests/BridgeFixturesTests.swift",
    "android": "apps/android/app/src/androidTest/kotlin/app/wingtipmaps/android/EngineFixturesTest.kt",
}
STOP = set("a an and the of to in on at is are its it as by for with from or be into".split())


def tracked() -> list[str]:
    out = subprocess.run(["git", "-C", str(ROOT), "ls-files", "-z"], capture_output=True, check=True)
    return out.stdout.decode().split("\0")


def read(path: str) -> str:
    try:
        return (ROOT / path).read_text(errors="ignore")
    except OSError:
        return ""


def words(title: str) -> str:
    t = re.sub(r"@[\w-]+", " ", title)
    t = re.sub(r"([A-Z])([A-Z][a-z])", r"\1 \2", re.sub(r"([a-z0-9])([A-Z])", r"\1 \2", t)).replace("_", " ").lower()
    ws = [w for w in re.findall(r"[a-z0-9]+", t) if w not in STOP]
    if ws and ws[0] == "test":
        ws = ws[1:]
    return " ".join(ws)


# --- titles -------------------------------------------------------------

PY_TEST = re.compile(r"^\s*(?:async\s+)?def (test_\w+)\s*\(", re.M)
JAVA_TEST = re.compile(r"@(?:Test|ParameterizedTest)\b[^;{]*?\bvoid\s+(\w+)\s*\(", re.S)
SWIFT_TEST = re.compile(r"@Test(?:\(\s*\"([^\"]+)\"[^)]*\))?\s*(?:@\w+\s*)*func\s+(\w+)|func\s+(test\w+)\s*\(")
KT_TEST = re.compile(r"@Test\b\s*(?:@\w+(?:\([^)]*\))?\s*)*fun\s+(`[^`]+`|\w+)\s*\(")


def titles(layer: str, src: str) -> list[str]:
    if layer in ("e2e", "vitest"):
        return [m.group(2) for m in TS_TEST.finditer(src) if "${" not in m.group(2)]
    if layer == "pytest":
        return PY_TEST.findall(src)
    if layer == "junit":
        return JAVA_TEST.findall(src)
    if layer == "xctest":
        return [a or b or c for a, b, c in SWIFT_TEST.findall(src)]
    return [t.strip("`") for t in KT_TEST.findall(src)]


def same_titles(by_layer: dict[str, list[str]]) -> dict[str, list[str]]:
    found: dict[str, list[str]] = {}
    for layer, paths in by_layer.items():
        seen: dict[str, list[str]] = defaultdict(list)
        for p in paths:
            for t in titles(layer, read(p)):
                k = words(t)
                if k:
                    seen[k].append(f"{p}: {t[:90]}")
        found[layer] = [" | ".join(v) for v in seen.values() if len(v) > 1 for _ in v[1:]]
    return found


# --- engine re-runs ------------------------------------------------------

ENGINE_CALL = {
    "web": re.compile(r"\bcallEngine\("),
    "ios": re.compile(r"\bEngine\.call\w*\("),
    "android": re.compile(r"\bEngine\.call\w*[<(]"),
    "python": re.compile(r"\bwingtip_native\.call\(|\bnative\.call\("),
}
PLATFORM = {"vitest": "web", "xctest": "ios", "android": "android", "pytest": "python"}
ANSWER = re.compile(r"\b(answer|expected)\b")


def engine_reruns(by_layer: dict[str, list[str]], files: list[str]) -> dict[str, list[str]]:
    owned = set()
    for p in files:
        if p.startswith("engine/") and p.endswith(".rs"):
            owned.update(re.findall(r"fixtures/(?:[\w-]+/)*([\w-]+)\.json", read(p)))
    owned_rx = re.compile(r"\b(%s)(\.json\b|\"\s*,\s*withExtension)" % "|".join(sorted(owned))) if owned else None
    found: dict[str, list[str]] = {k: [] for k in ENGINE_CALL}
    for layer, platform in PLATFORM.items():
        for p in by_layer.get(layer, []):
            if p == WIRING.get(platform):
                continue
            src = read(p)
            hit = owned_rx.search(src) if owned_rx else None
            if not hit:
                continue
            lines = src.splitlines()
            # The engine asked and its answer compared to the case's, within a few lines.
            if any(ENGINE_CALL[platform].search(line) and ANSWER.search("\n".join(lines[i : i + 4])) for i, line in enumerate(lines)):
                found[platform].append(f"{p}: {hit.group(1)}")
    return found


# --- the counts ----------------------------------------------------------


def findings() -> dict[str, dict[str, list[str]]]:
    files = tracked()
    by_layer: dict[str, list[str]] = {k: [p for p in files if rx.search(p)] for k, rx in LAYERS.items()}
    journeys = {"e2e": same_journeys(by_layer["e2e"]), "xctest": same_swift_journeys(by_layer["xctest"])}
    return {"titles": same_titles(by_layer), "journeys": journeys, "engine": engine_reruns(by_layer, files)}


def raised(base: str | None, now: dict) -> list[str]:
    if not base:
        return []
    shown = subprocess.run(["git", "-C", str(ROOT), "show", f"{base}:{BASELINE_PATH}"], capture_output=True, text=True)
    if shown.returncode != 0:
        return []
    old = json.loads(shown.stdout)
    return [
        f"{c} {k}: {old.get(c, {}).get(k, 0)} at {base}, {v} now"
        for c, ks in now.items()
        for k, v in ks.items()
        if v > old.get(c, {}).get(k, 0)
    ]


def main(argv: list[str]) -> int:
    found = findings()
    now = {c: {k: len(v) for k, v in ks.items()} for c, ks in found.items()}
    base = json.loads(BASELINE.read_text()) if BASELINE.exists() else {}
    if "--list" in argv:
        for c, ks in found.items():
            for k, v in ks.items():
                for f in v:
                    print(f"{c} {k}: {f}")
    if "--write" in argv:
        kept = {c: {k: min(v, base.get(c, {}).get(k, v)) for k, v in ks.items()} for c, ks in now.items()}
        BASELINE.write_text(json.dumps(kept, indent=2, sort_keys=True) + "\n")
        print(f"test_dupes: baseline written ({sum(sum(k.values()) for k in kept.values())} findings held)")
        return 0
    ref = argv[argv.index("--base") + 1] if "--base" in argv else None
    bad = False
    for line in raised(ref, base):
        print(f"::error file={BASELINE_PATH}::raised against the base ({line}): it only goes down")
        bad = True
    for c, ks in now.items():
        for k, n in ks.items():
            held = base.get(c, {}).get(k, 0)
            if n > held:
                bad = True
                print(
                    f"::error title=No duplicated test or journey::{c} {k} rose from {held} to {n}: "
                    "remove the copy and keep the test that checks more"
                )
                for f in found[c][k]:
                    print(f"  {f}")
            elif n < held:
                print(f"{c} {k}: {n}, below the baseline's {held}: `python3 scripts/ci/test_dupes.py --write` lowers it")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
