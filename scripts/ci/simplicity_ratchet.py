#!/usr/bin/env python3
"""The simplicity ratchet: the counts the simplicity audits measure by hand,
measured on every change, none allowed to rise (CLAUDE.md, "Simplicity
rules"; the owner, 2026-11-12: "make simplicity rules as hard rules so we
don't have to run simplicity fixes").

Each metric below is one of the audit's regex counts (the 2026-11-12
report, measured the same way at both commits) or a total another guard
keeps. scripts/ci/simplicity_baseline.json holds each at its lowest so far:
a count above it fails, with what to do; a count below it is said, and
`--write` lowers the baseline to it. Nothing raises it: `--write` takes the
lower of the two, and a metric is added only with `--seed`.

The median files a change touches (the audit's change amplification) is
reported with `--report`, not gated: one commit's size is not a fault.

The route link's JavaScript budget (apps/web/e2e/route-load.spec.ts) is
the wave's start figure: the spec fails only on growth past it, and with
`--base` this never lets it rise, and lets it fall only on the wave's own
branch (claude/integration, or its validation), at the wave's end, to the
figure measured then (simplicity audit 2026-11-23, O1: lowered at every
merge, it left no room, and wave 3 spent five commits trimming to it).

The standard library only, for the Mac's python3 (3.9); a second or two.

  python3 scripts/ci/simplicity_ratchet.py             check
  python3 scripts/ci/simplicity_ratchet.py --base REF  and the baseline not raised against REF (guards)
  python3 scripts/ci/simplicity_ratchet.py --write     lower the baseline to today's counts
  python3 scripts/ci/simplicity_ratchet.py --report    print every count, and the change median
"""

from __future__ import annotations

import json
import os
import re
import statistics
import subprocess
import sys
from pathlib import Path

import changed
from source_literals import ENGINE_UNIT, HAVERSINE, HAVERSINE_HOMES, MERCATOR, MERCATOR_HOMES, SEARCH_BOX, SEARCH_BOX_HOMES, UNIT
from source_literals import DEGREE_MARGIN, DEGREE_MARGIN_HOMES, EVERY_SOURCE, code_of, rust_code, text

ROOT = Path(__file__).resolve().parents[2]
ROUTE_LOAD = "apps/web/e2e/route-load.spec.ts"
ROUTE_LOAD_BUDGET = re.compile(r"^const ROUTE_LOAD_BUDGET = ([\d_]+);", re.M)
WAVE_BRANCH = re.compile(r"^claude/(integration|validate-.+|wave[\w.-]*)$")
BASELINE = ROOT / "scripts/ci/simplicity_baseline.json"
# Tests, fixtures and what a generator writes, as the audit leaves them out.
SKIP = re.compile(
    r"(\.test\.|\.spec\.|/e2e/|/tests?/|tests_wingtip/|Tests?/|androidTest/|/fixtures/|/[Gg]enerated/|apps/ios/WingtipKit/API/|\.d\.ts$"
    r"|lib/engine/contract\.ts$|planner_client\.py$|planner_models\.py$)"
)


def files(prefix: str, suffix: str) -> list[str]:
    out = subprocess.run(["git", "-C", str(ROOT), "ls-files", "-z", "--", prefix], capture_output=True, check=True)
    return [p for p in out.stdout.decode().split("\0") if p.endswith(suffix) and not SKIP.search(p)]


def occurrences(prefix: str, suffix: str, pattern: str) -> int:
    rx = re.compile(pattern, re.M)
    return sum(len(rx.findall(text(p))) for p in files(prefix, suffix))


def files_matching(prefix: str, suffix: str, *patterns: str) -> int:
    rxs = [re.compile(p, re.M) for p in patterns]
    return sum(1 for p in files(prefix, suffix) if all(rx.search(text(p)) for rx in rxs))


def lines(path: str) -> int:
    return text(path).count("\n")


def json_total(path: str) -> int:
    """The findings another guard's baseline holds (it only shrinks; counted here to show the trend)."""
    data = json.loads(text(path) or "{}")
    if isinstance(data, dict):
        return sum(v if isinstance(v, int) else sum(v.values()) for v in data.values())
    return len(data)


def in_code(rx: re.Pattern, homes: tuple, tops=(("engine", ".rs"), ("services", ".py"))) -> int:
    """How often `rx` is found in the code (comments and strings out) of every file under `tops` but its homes."""
    return sum(len(rx.findall(code_of(p))) for top, suffix in tops for p in files(top, suffix) if not p.endswith(homes))


def git_grep(word: str, *paths: str) -> list[str]:
    """Each place `word` is found in the tracked files under `paths`."""
    return subprocess.run(["git", "-C", str(ROOT), "grep", "-o", word, "--", *paths], capture_output=True, text=True).stdout.splitlines()


def web_suppressed(tests: bool) -> int:
    """The web's bulk-suppressed no-restricted-syntax findings: the tests' (sleeps) or the rest's (hand-built controls)."""
    data = json.loads(text("apps/web/eslint-suppressions.json") or "{}")
    return sum(v.get("no-restricted-syntax", {}).get("count", 0) for k, v in data.items() if (".test." in k) == tests)


def tracked(prefixes: tuple, suffix: str) -> list[str]:
    """Every tracked file under the prefixes, tests included (files() leaves them out)."""
    out = subprocess.run(["git", "-C", str(ROOT), "ls-files", "-z", "--", *prefixes], capture_output=True, check=True)
    return [p for p in out.stdout.decode().split("\0") if p.endswith(suffix)]


ANDROID = "apps/android/app/src/main"
# name -> (how it is counted, what to do when it rises)
METRICS = {
    # The phones' root screens, the event bus the audit's finding 5 names.
    "ios_shared_references": (
        lambda: occurrences("apps/ios", ".swift", r"\.shared\b"),
        "a new singleton reference: pass the screen's model in through .environment (FlightSession) instead",
    ),
    "ios_root_view_lines": (
        lambda: lines("apps/ios/Wingtip/Views/RootView.swift"),
        "RootView grew: put the new state in its screen's model, not the root",
    ),
    "android_root_screen_lines": (
        lambda: lines(f"{ANDROID}/kotlin/app/wingtipmaps/android/ui/RootScreen.kt"),
        "RootScreen grew: put the new state in its screen's ViewModel, not the root",
    ),
    "android_map_pane_lines": (
        lambda: lines(f"{ANDROID}/kotlin/app/wingtipmaps/android/ui/MapPane.kt"),
        "MapPane grew: move the new state into a ViewModel",
    ),
    "android_map_pane_state_lines": (
        lambda: len(re.findall(r"remember|mutableStateOf|collectAsState", text(f"{ANDROID}/kotlin/app/wingtipmaps/android/ui/MapPane.kt"))),
        "MapPane holds more state: move it into a ViewModel",
    ),
    "web_plan_workspace_lines": (
        lambda: lines("apps/web/src/features/fpl/vm/usePlanWorkspace.ts"),
        "usePlanWorkspace grew: give the new state its own hook",
    ),
    # Views that ask the engine themselves, rather than through their model (MVVM).
    "android_composables_calling_engine": (
        lambda: files_matching(ANDROID, ".kt", r"@Composable", r"\bEngine\.\w+\("),
        "a composable asks the engine: ask it from the screen's ViewModel",
    ),
    "ios_views_calling_engine": (
        lambda: files_matching("apps/ios/Wingtip/Views", ".swift", r"\bEngine\.\w+\("),
        "a view asks the engine: ask it from the screen's model",
    ),
    # A failed engine call read as an answer (the audit's "Valid states").
    "ios_try_engine_default": (
        lambda: occurrences("apps/ios", ".swift", r"try\?\s*Engine\.[^\n]*\?\?"),
        "`try? Engine… ?? default` reads a failure as an answer: show the failure (lib/problems' way)",
    ),
    # An airplane's own figure bounded by literals in a planner endpoint,
    # where the engine states each figure's range once (airplane_figure_ranges,
    # app.plan_query; the 2026-11-14 audit's CODE-10).
    "planner_airplane_figure_literals": (
        lambda: occurrences(
            "services/planner/app",
            ".py",
            r"\b(\w*tas_kt|\w*ias_kt|\w*burn_gph|\w+_fuel_gal|cruise_power_pct|service_ceiling_ft|climb_rate_fpm|glide_ratio)\s*:\s*Annotated\[float[^\]]*Query\([^)]*\b[gl][te]=",
        ),
        "an airplane figure's bounds written by hand: take its range from app.plan_query (the engine's airplane_figure_ranges)",
    ),
    # The gateway's own HTTP clients (finding 6).
    "gateway_http_client_builders": (
        lambda: occurrences("services/gateway/src/main", ".java", r"HttpClient\.new(Builder|HttpClient)\(|RestClient\.(builder|create)\("),
        "a new HTTP client in the gateway: ask the planner through PlannerClient",
    ),
    # Copied constant groups (finding 10): unit factors set as constants
    # outside the units modules, per stack.
    "python_unit_constants": (
        lambda: sum(
            len(re.findall(rf"^_?[A-Z][A-Z0-9_]*\s*=.*{UNIT}", text(p), re.M))
            for p in files("services", ".py") + files("tools", ".py")
            if not p.endswith("wingtip/units.py")
        ),
        "a unit factor set again: import it from wingtip.units",
    ),
    "engine_unit_literals": (
        lambda: sum(
            len(ENGINE_UNIT.findall(rust_code(text(p))))
            for p in files("engine", ".rs")
            if not p.endswith("engine/crates/core/src/units.rs")
        ),
        "a unit factor written in the engine: take it from wingtip_core::units",
    ),
    # The web's unit literals, the engine's list, set or used inline outside
    # lib/geo.ts, its one units home: a `const … =` line alone let
    # `speed * 1.943844` pass (round 3's K6). A unit constant set on the web
    # is Semgrep's unit-constant-outside-units-module (the calm wave folded
    # the ratchet's web_unit_constants into it).
    # Comments and double-quoted strings are taken out as in Rust.
    "web_unit_literals": (
        lambda: sum(
            len(ENGINE_UNIT.findall(rust_code(text(p))))
            for p in files("apps/web/src", ".ts") + files("apps/web/src", ".tsx")
            if not p.endswith("lib/geo.ts")
        ),
        "a unit factor written on the web: take it from lib/geo (M_PER_FT, M_PER_NM, KT_PER_M_S, FT_PER_SM, M_PER_SM)",
    ),
    # The phones' unit literals, the engine's list, outside each phone's one
    # units home (Foundation's Measurement and Units.swift; format/Units.kt).
    "phone_unit_literals": (
        lambda: sum(
            len(ENGINE_UNIT.findall(rust_code(text(p))))
            for p in files("apps/ios", ".swift") + files("apps/android", ".kt")
            if not p.endswith(("apps/ios/WingtipKit/Sources/WingtipKit/Format/Units.swift", "android/format/Units.kt"))
        ),
        "a unit factor written on a phone: convert with Foundation's Measurement or take it from Units.swift / format/Units.kt",
    ),
    # Web Mercator formulas on the phones: the iPhone's are Tiles/TileMath.swift's
    # alone, Android's tiles/TileGrid.kt's.
    "phone_tile_maths": (
        lambda: (
            sum(
                len(re.findall(r"log\(tan\(|atan\(sinh\(|6_378_137", text(p)))
                for p in files("apps/ios", ".swift")
                if not p.endswith("Tiles/TileMath.swift")
            )
            + sum(
                len(re.findall(r"\bln\(tan\(|atan\(sinh\(|6378137", text(p)))
                for p in files("apps/android", ".kt")
                if not p.endswith("tiles/TileGrid.kt")
            )
        ),
        "tile maths written again on a phone: use TileMath (iPhone) or TileGrid (Android)",
    ),
    # The Web Mercator world's size and edge and the earth's radius,
    # written as a number outside each platform's home, in any language
    # (round 4's K2 and K7).
    "mercator_literals": (
        lambda: in_code(MERCATOR, MERCATOR_HOMES, EVERY_SOURCE),
        "the earth's size or Web Mercator's edge written again: take it from lib/map/tileMath.ts, Tiles/TileMath.swift, "
        "tiles/TileGrid.kt, wingtip/geo.py or the engine's core geo (and tags.rs's TERPS_EARTH_FT)",
    ),
    # A search box padded by hand in the engine or a Python service, outside
    # core's geo.rs and wingtip/geo.py (round 5's S1).
    "search_box_formulas": (
        lambda: in_code(SEARCH_BOX, SEARCH_BOX_HOMES),
        "a search box padded by hand: take it from the engine's geo::corridor_bbox or box_around, or wingtip.geo's",
    ),
    # A great-circle distance worked by hand outside the geo homes (round 6's T4).
    "haversine_formulas": (
        lambda: in_code(HAVERSINE, HAVERSINE_HOMES),
        "a great-circle distance worked by hand: ask wingtip.geo.distance_nm or nearest, or the engine's geo",
    ),
    "degree_margin_formulas": (lambda: in_code(DEGREE_MARGIN, DEGREE_MARGIN_HOMES), "margin in degrees: geo::corridor_bbox, core::flat"),
    # The other guards' baselines, their totals (each only shrinks; here
    # for the one trend line).
    "copy_paste_clones": (
        lambda: json_total("scripts/ci/jscpd_baseline.json"),
        "scripts/ci/jscpd_baseline.json grew: it never does; take the copy out",
    ),
    # The Semgrep findings let stand (the one-home rules, no aviation rule
    # outside the engine, the shared parts): each a `nosemgrep` comment with
    # why, which CI's guards do not honour for a new finding (--disable-nosem
    # against the base). Counted here so the list of them only shrinks.
    "semgrep_suppressions": (
        lambda: len(git_grep("nosemgrep", "apps", "services", "engine", "tools")),
        "a new `nosemgrep`: import from the one home, move the rule into the engine or use the shared component",
    ),
    "hand_built_web_controls": (lambda: web_suppressed(tests=False), "apps/web/eslint-suppressions.json grew: use the stock component"),
    # A sleep in a test (the owner, 2026-11-30), each platform's lint
    # refusing a new one; today's held where each linter holds them.
    "web_test_sleeps": (
        lambda: web_suppressed(tests=True),
        "apps/web/eslint-suppressions.json grew a test's sleep: wait for the state (vi.waitFor, findBy, expect.poll) or use fake timers",
    ),
    "python_test_sleeps": (
        lambda: sum(text(p).count("noqa: TID251") for p in tracked(("services/", "tools/"), ".py")),
        "a new `noqa: TID251`: wait for the state (threading.Event.wait, a condition polled to a deadline, a fake clock), never time.sleep",
    ),
    "ios_test_sleeps": (
        lambda: len(json.loads(text("scripts/ci/phones/swiftlint-tests-baseline.json") or "[]")),
        "scripts/ci/phones/swiftlint-tests-baseline.json grew: wait for the element (waitForExistence, an expectation), never sleep",
    ),
    # A control's 44-point hit area is the `hit-*` utility (apps/web/src/index.css);
    # what remains is a fragment kept by hand, because it sits where the
    # base layer's `button::after` gives the area or a neighbour sets its size.
    "web_hand_hit_areas": (
        lambda: occurrences("apps/web/src", ".tsx", r"\bafter:-inset-") + occurrences("apps/web/src", ".ts", r"\bafter:-inset-"),
        "a hand-written after:-inset-… hit area: use hit-y-3, hit-x-2 hit-y-3 or hit-3 (apps/web/src/index.css)",
    ),
    "files_over_400_lines": (
        lambda: len([line for line in text("scripts/ci/file_sizes_allow.txt").splitlines() if line.strip() and not line.startswith("#")]),
        "scripts/ci/file_sizes_allow.txt grew: split the file",
    ),
}


def measure() -> dict[str, int]:
    return {name: int(count()) for name, (count, _why) in METRICS.items()}


def route_load_budget(source: str) -> int | None:
    found = ROUTE_LOAD_BUDGET.search(source)
    return int(found.group(1).replace("_", "")) if found else None


def branch() -> str:
    named = os.environ.get("GITHUB_HEAD_REF") or os.environ.get("GITHUB_REF_NAME")
    if named:
        return named
    return subprocess.run(["git", "-C", str(ROOT), "branch", "--show-current"], capture_output=True, text=True).stdout.strip()


def route_load_moved(ref: str) -> str | None:
    """Why the route-load budget may not change as it has against `ref`, or None."""
    shown = subprocess.run(["git", "-C", str(ROOT), "show", f"{ref}:{ROUTE_LOAD}"], capture_output=True, text=True)
    before, now = route_load_budget(shown.stdout), route_load_budget(text(ROUTE_LOAD))
    if before is None or now is None or now == before:
        return None
    if now > before:
        return f"ROUTE_LOAD_BUDGET rose from {before} to {now}: it only goes down; take the bytes out instead"
    if not WAVE_BRANCH.match(branch()):
        return (
            f"ROUTE_LOAD_BUDGET lowered from {before} to {now} on {branch() or 'a detached HEAD'}: it is the wave's start "
            "figure, lowered once at the wave's end on claude/integration, so the wave's savings stay its room"
        )
    return None


# The audit's file filter and module rule (scratchpad amp.py of 2026-11-12):
# a module is apps/<x>, services/<x> or a top-level folder; merges are not changes.
def change_median(commits: int = 60) -> tuple[float, float]:
    log = subprocess.run(
        # Each commit's own files, merges left out: on main a wave's merge
        # counted every file of the wave as one change (3,372 on 2026-11-23).
        ["git", "-C", str(ROOT), "log", "--no-merges", f"-{commits}", "--name-only", "--format=format:@@"],
        capture_output=True,
        text=True,
    ).stdout
    sizes, modules = [], []
    for chunk in log.split("@@")[1:]:
        names = [n for n in chunk.split() if not SKIP.search(n) and not n.endswith(".md") and not n.startswith("docs/")]
        if names:
            sizes.append(len(names))
            modules.append(len({"/".join(n.split("/")[:2]) if n.startswith(("apps/", "services/")) else n.split("/")[0] for n in names}))
    return (statistics.median(sizes), statistics.median(modules)) if sizes else (0, 0)


def main(argv: list[str]) -> int:
    now = measure()
    base: dict[str, int] = json.loads(BASELINE.read_text()) if BASELINE.exists() else {}
    if "--report" in argv:
        for name, n in now.items():
            print(f"{name:38} {n:6}  (baseline {base.get(name, '-')})")
        f, m = change_median()
        print(f"{'median files per change (not gated)':38} {f:6}  over {m} module(s), the last 60 commits")
        return 0
    if "--write" in argv:
        kept = {k: min(v, base[k]) if k in base else v for k, v in now.items() if k in base or "--seed" in argv}
        BASELINE.write_text(json.dumps(kept, indent=1) + "\n")
        print(f"simplicity ratchet: baseline written, {len(kept)} metric(s)")
        return 0
    failed = False
    ref = argv[argv.index("--base") + 1] if "--base" in argv else None
    for line in changed.raised(ref, "scripts/ci/simplicity_baseline.json", base, new_ok=True):
        failed = True
        print(f"::error file=scripts/ci/simplicity_baseline.json::raised against the base ({line}): it only goes down")
    why = route_load_moved(ref) if ref else None
    if why:
        failed = True
        print(f"::error file={ROUTE_LOAD},title=Route-load budget::{why} (simplicity_ratchet.py)")
    for name, n in now.items():
        if name not in base:
            print(f"{name}: {n}, not in the baseline (add it with --write --seed)")
        elif n > base[name]:
            failed = True
            print(
                f"::error title=Simplicity ratchet::{name} rose from {base[name]} to {n}: {METRICS[name][1]}. "
                "The baseline only goes down (CLAUDE.md, 'Simplicity rules')."
            )
        elif n < base[name]:
            print(f"{name}: {n}, below the baseline's {base[name]}: `python3 scripts/ci/simplicity_ratchet.py --write` lowers it")
    if not failed:
        print(f"simplicity ratchet: {len(now)} counts, none above the baseline")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
