#!/usr/bin/env python3
"""The simplicity ratchet's counts that are not a code pattern (CLAUDE.md,
"Simplicity rules"; the owner, 2026-11-12: "make simplicity rules as hard
rules"). The patterns are Semgrep's (scripts/ci/semgrep/counts.yml, held
against the base by --baseline-commit); what is left here is a file's
size, a count of suppressions another tool keeps, and what Semgrep cannot
see (its .semgrepignore leaves the tests out).

Each count is measured on the working tree and on the base commit
(`--base REF`, origin/main by default), read live from its tree, so no
baseline is kept by hand: a count above REF's fails, with what to do.

The route link's JavaScript budget (apps/web/e2e/route-load.spec.ts) is
the wave's start figure: it never rises, and falls only on the wave's own
branch (claude/integration, or its validation), at the wave's end
(simplicity audit 2026-11-23, O1).

The standard library only.

  python3 scripts/ci/simplicity_ratchet.py [--base REF] [--report]
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ROUTE_LOAD = "apps/web/e2e/route-load.spec.ts"
ROUTE_LOAD_BUDGET = re.compile(r"^const ROUTE_LOAD_BUDGET = ([\d_]+);", re.M)
WAVE_BRANCH = re.compile(r"^claude/(integration|validate-.+|wave[\w.-]*)$")
READ = ("apps", "services", "engine", "tools")
ANDROID = "apps/android/app/src/main/kotlin/app/wingtipmaps/android/ui"
IOS_TESTS = tuple(f"apps/ios/{d}/" for d in ("WingtipTests", "WingtipUITests", "WingtipWatchTests", "WingtipKit/Tests"))
# Tests, fixtures and what a generator writes, left out of the .shared count.
SKIP = re.compile(r"(\.test\.|\.spec\.|/e2e/|/tests?/|Tests?/|/fixtures/|/[Gg]enerated/|apps/ios/WingtipKit/API/)")


class Tree:
    """The tracked files, of the working tree or (ref) of a commit, read from an archive of it."""

    def __init__(self, ref: str | None = None):
        self.ref, self.root = ref, ROOT
        if ref:
            self.tmp = tempfile.TemporaryDirectory()
            archive = subprocess.run(["git", "-C", str(ROOT), "archive", ref, *READ], capture_output=True, check=True).stdout
            subprocess.run(["tar", "-x", "-C", self.tmp.name], input=archive, check=True)
            self.root = Path(self.tmp.name)

    def git(self, *args: str) -> str:
        return subprocess.run(["git", "-C", str(ROOT), *args], capture_output=True, text=True, errors="replace").stdout

    def files(self, *prefixes: str) -> list[str]:
        ls = ["ls-tree", "-r", "--name-only", self.ref] if self.ref else ["ls-files"]
        return self.git(*ls, "--", *prefixes).splitlines()

    def text(self, path: str) -> str:
        try:
            return (self.root / path).read_text(errors="replace")
        except (FileNotFoundError, IsADirectoryError):
            return ""

    def count(self, rx: str, prefix: str, suffix: str, skip: re.Pattern | None = None) -> int:
        found = re.compile(rx)
        return sum(len(found.findall(self.text(p))) for p in self.files(prefix) if p.endswith(suffix) and not (skip and skip.search(p)))

    def lines(self, path: str) -> int:
        return self.text(path).count("\n")

    def suppressed(self, tests: bool) -> int:
        data = json.loads(self.text("apps/web/eslint-suppressions.json") or "{}")
        return sum(v.get("no-restricted-syntax", {}).get("count", 0) for k, v in data.items() if (".test." in k) == tests)


# name -> (how it is counted, what to do when it rises)
METRICS = {
    "ios_shared_references": (
        lambda t: t.count(r"\.shared\b", "apps/ios", ".swift", SKIP),
        "a new singleton reference: pass the screen's model in through .environment (FlightSession) instead",
    ),
    "ios_root_view_lines": (
        lambda t: t.lines("apps/ios/Wingtip/Views/RootView.swift"),
        "RootView grew: put the new state in its screen's model",
    ),
    "android_root_screen_lines": (
        lambda t: t.lines(f"{ANDROID}/RootScreen.kt"),
        "RootScreen grew: put the new state in its screen's ViewModel",
    ),
    "android_map_pane_lines": (lambda t: t.lines(f"{ANDROID}/MapPane.kt"), "MapPane grew: move the new state into a ViewModel"),
    "android_map_pane_state_lines": (
        lambda t: len(re.findall(r"remember|mutableStateOf|collectAsState", t.text(f"{ANDROID}/MapPane.kt"))),
        "MapPane holds more state: move it into a ViewModel",
    ),
    "web_plan_workspace_lines": (
        lambda t: t.lines("apps/web/src/features/fpl/vm/usePlanWorkspace.ts"),
        "usePlanWorkspace grew: give the state its own hook",
    ),
    "gateway_http_client_builders": (
        lambda t: t.count(
            r"HttpClient\.new(Builder|HttpClient)\(|RestClient\.(builder|create)\(", "services/gateway/src/main", ".java", SKIP
        ),
        "a new HTTP client in the gateway: ask the planner through PlannerClient",
    ),
    # Each `nosemgrep` is a finding let stand with why; CI's guards do not
    # honour a new one (--disable-nosem), and the list of them only shrinks.
    "semgrep_suppressions": (
        lambda t: len(t.git("grep", "-o", "nosemgrep", *([t.ref] if t.ref else []), "--", *READ).splitlines()),
        "a new `nosemgrep`: import from the one home, move the rule into the engine or use the shared component",
    ),
    "hand_built_web_controls": (lambda t: t.suppressed(tests=False), "apps/web/eslint-suppressions.json grew: use the stock component"),
    # A sleep in a test (the owner, 2026-11-30), each platform's lint refusing a new one.
    "web_test_sleeps": (
        lambda t: t.suppressed(tests=True),
        "apps/web/eslint-suppressions.json grew a test's sleep: wait for the state (vi.waitFor, findBy, expect.poll) or use fake timers",
    ),
    "python_test_sleeps": (
        lambda t: sum(t.text(p).count("noqa: TID251") for p in t.files("services/", "tools/") if p.endswith(".py")),
        "a new `noqa: TID251`: wait for the state (threading.Event.wait, a condition polled to a deadline, a fake clock), never time.sleep",
    ),
    "ios_test_sleeps": (
        # SwiftLint's no_test_sleep (apps/ios/.swiftlint.yml), counted the same way in both trees.
        lambda t: sum(
            len(re.findall(r"\b(?:sleep|usleep|Thread\.sleep)\s*\(", t.text(p))) for p in t.files(*IOS_TESTS) if p.endswith(".swift")
        ),
        "a new sleep in an iOS test: wait for the element (waitForExistence, an expectation), never sleep",
    ),
}


def measure(tree: Tree) -> dict[str, int]:
    return {name: int(count(tree)) for name, (count, _why) in METRICS.items()}


def route_load_moved(base: Tree) -> str | None:
    """Why the route-load budget may not change as it has against the base, or None."""
    budget = [ROUTE_LOAD_BUDGET.search(t.text(ROUTE_LOAD)) for t in (base, Tree())]
    if not all(budget):
        return None
    before, now = (int(m.group(1).replace("_", "")) for m in budget)
    branch = os.environ.get("GITHUB_HEAD_REF") or os.environ.get("GITHUB_REF_NAME") or Tree().git("branch", "--show-current").strip()
    if now > before:
        return f"ROUTE_LOAD_BUDGET rose from {before} to {now}: it only goes down; take the bytes out instead"
    if now < before and not WAVE_BRANCH.match(branch):
        return (
            f"ROUTE_LOAD_BUDGET lowered from {before} to {now} on {branch or 'a detached HEAD'}: it is the wave's start "
            "figure, lowered once at the wave's end on claude/integration, so the wave's savings stay its room"
        )
    return None


def main(argv: list[str]) -> int:
    ref = argv[argv.index("--base") + 1] if "--base" in argv else "origin/main"
    base = Tree(ref)
    now, before = measure(Tree()), measure(base)
    if "--report" in argv:
        for name, n in now.items():
            print(f"{name:32} {n:6}  ({ref}: {before[name]})")
        return 0
    failed = []
    if why := route_load_moved(base):
        failed.append(f"::error file={ROUTE_LOAD},title=Route-load budget::{why} (simplicity_ratchet.py)")
    # A count the base's ratchet does not have yet starts at its count here.
    known = Tree().git("show", f"{ref}:{Path(__file__).relative_to(ROOT)}")
    for name, n in now.items():
        if f'"{name}"' in known and n > before[name]:
            failed.append(
                f"::error title=Simplicity ratchet::{name} rose from {before[name]} at {ref} to {n}: {METRICS[name][1]}. "
                "It only goes down (CLAUDE.md, 'Simplicity rules')."
            )
    print("\n".join(failed) or f"simplicity ratchet: {len(now)} counts, none above {ref}'s")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
