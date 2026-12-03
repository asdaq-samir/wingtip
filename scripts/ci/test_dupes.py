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
            one's (four or more) wholly inside the other's, in order. The
            same for the iPhone's UI tests across classes, from the same
            launch (its arguments, CardTests' launch and open), by their
            taps, typing, swipes and drags, each by the element's identifier
            or label (a `let` naming it followed to its literal). A test
            that carries `// unique: <what it checks that the other does
            not>` (three words or more, above it or in its body) is left out.
            The xctest titles take in WingtipKit's own tests, so a unit test
            copied into the app's is found.
  engine    a web, phone or Python test file that runs a shared fixture's
            cases through the engine (callEngine, Engine.call*, wingtip_native
            .call) against their answers, where the Rust tests (engine/) read
            the same fixture and own its cases: one wiring test a platform
            is allowed (WIRING).

scripts/ci/test_dupes_baseline.json holds each count at its lowest so far:
a count above it fails, with the pairs found; `--write` lowers it; with
`--base REF` a baseline raised against REF fails. The standard library
only; about a second.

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
UNIQUE = re.compile(r"//\s*unique:\s*\S+(\s+\S+){2,}")
MIN_SAME = 4  # actions, for a walk to be worth comparing


def read(path: str) -> str:
    try:
        return (ROOT / path).read_text(errors="ignore")
    except OSError:
        return ""


def words(title: str) -> str:
    t = re.sub(r"@[\w-]+", " ", title)
    t = re.sub(r"([A-Z])([A-Z][a-z])", r"\1 \2", re.sub(r"([a-z0-9])([A-Z])", r"\1 \2", t)).replace("_", " ").lower()
    ws = [w for w in re.findall(r"[a-z0-9]+", t) if w not in STOP]
    return " ".join(ws[1:] if ws and ws[0] == "test" else ws)


def block_end(src: str, i: int, pair: str = "{}") -> int:
    """The index after the bracket that closes the one at src[i], strings,
    template literals and comments skipped."""
    depth, n = 0, len(src)
    while i < n:
        c = src[i]
        if c in "\"'`":
            j = i + 1
            while j < n and src[j] != c:
                j += 2 if src[j] == "\\" else 1
            i = j + 1
            continue
        if src.startswith(("//", "/*"), i):
            end = src.find("\n" if src[i + 1] == "/" else "*/", i)
            i = n if end < 0 else end + (0 if src[i + 1] == "/" else 2)
            continue
        depth += (c == pair[0]) - (c == pair[1])
        if c == pair[1] and depth == 0:
            return i + 1
        i += 1
    return n


def lcs(a: list[str], b: list[str]) -> int:
    prev = [0] * (len(b) + 1)
    for x in a:
        cur = [0]
        for j, y in enumerate(b):
            cur.append(prev[j] + 1 if x == y else max(prev[j + 1], cur[j]))
        prev = cur
    return prev[-1]


def same_walks(tests: list[tuple[str, str, tuple, list[str]]], what: str, start: str) -> list[str]:
    """Pairs (name, group, start, walk) from the same start and of other
    groups whose walks are the same, or the shorter wholly inside the longer
    in order: a true copy, the shorter's checks to be folded into the longer."""
    found = []
    for i, (na, ga, sa, a) in enumerate(tests):
        for nb, gb, sb, b in tests[i + 1 :]:
            if ga == gb or sa != sb:
                continue
            short, long_ = (a, b) if len(a) <= len(b) else (b, a)
            if a == b:
                found.append(f"{na} | {nb}: the same {len(a)} {what} from the same {start}")
            elif lcs(short, long_) == len(short):
                found.append(f"{na} | {nb}: the shorter's {len(short)} {what} all inside the other's, from the same {start}")
    return found


# --- the browser tests' walks ----------------------------------------------

TS_TEST = re.compile(r"(?<![\w.])(?:test|it)(?:\.(?:only|skip|fixme|fail|slow|concurrent))?\(\s*([\"'`])((?:\\.|(?!\1)[^\\])*)\1")
ACTION = re.compile(r"\.(click|dblclick|fill|press|pressSequentially|tap|check|uncheck|hover|selectOption|setInputFiles|dragTo)\(")
TARGET = re.compile(r"\b(getBy\w+|locator)\(\s*([^()]*(?:\([^()]*\)[^()]*)*)\)")
GOTO = re.compile(r"\.goto\(\s*([\"'`])(.*?)\1")
# A route mocked is the walk's data: the same taps over another answer are another path.
ROUTE = re.compile(r"\.route\(")
INIT = re.compile(r"\.addInitScript\(")
USE = re.compile(r"(?<![\w.])test\.use\(")
# A test skipped at some widths runs in other projects than one that is not.
SKIP = re.compile(r"(?<![\w.])test\.skip\(")
CALL = re.compile(r"(?<![\w.])(\w+)\(([^()]*)")
LOCAL_FN = re.compile(
    r"(?:^|\n)\s*(?:export\s+)?(?:async\s+)?function\s+(\w+)\s*\(|(?:^|\n)\s*(?:export\s+)?const\s+(\w+)\s*=\s*(?:async\s*)?\("
)
IMPORTED = re.compile(r"import\s*\{([^}]*)\}\s*from\s*[\"']\.{1,2}/")


def squash(s: str) -> str:
    s = re.sub(r"\$\{[^}]*\}", "*", s)
    return re.sub(r"\s+", "", s).replace("'", '"').replace("`", '"')


def call_of(src: str, paren: int) -> str:
    return src[paren : block_end(src, paren, "()")]


def skips(text: str) -> list[str]:
    """Each width a test skips at, by its condition (its reason left out)."""
    conds = (call_of(text, m.end() - 1).split(",")[0] for m in SKIP.finditer(text))
    return ["skip:" + squash(re.sub(r"\bpage\.viewportSize\(\)[!?]*\.?width|\?\?\s*0|[()]", "", c)) for c in conds]


def in_scope(src: str, at: int, test_at: int) -> bool:
    """Whether a test.use at `at` holds for the test at `test_at`: no
    describe's block that holds the use has closed before the test."""
    opened = src.rfind("test.describe", 0, at)
    return opened < 0 or block_end(src, src.find("{", src.find("=>", opened))) > test_at


def inputs(args: str) -> str:
    """A call's arguments but the page: the data the walk is given."""
    return squash(re.sub(r"^\s*(page|context)\s*,?", "", args))


def actions(body: str, local: dict[str, str], helpers: set[str], seen: frozenset[str] = frozenset()) -> list[str]:
    events: list[tuple[int, list[str]]] = [(m.start(), ["goto:" + squash(m.group(2))]) for m in GOTO.finditer(body)]
    # What the page is started with (its storage, a fake GPS): another start is another path.
    for m in INIT.finditer(body):
        brace = body.find("{", m.end())
        events.append((m.start(), ["init:" + squash(body[brace : block_end(body, brace)] if brace > 0 else "")]))
    # The whole call, its answer too: another answer to the same URL is another start.
    events += [(m.start(), ["route:" + squash(call_of(body, m.end() - 1))]) for m in ROUTE.finditer(body)]
    for m in ACTION.finditer(body):
        start = max(body.rfind(";", 0, m.start()), body.rfind("{", 0, m.start()), body.rfind("\n\n", 0, m.start()))
        targets = [f"{a}({squash(b)})" for a, b in TARGET.findall(body[start + 1 : m.start()])]
        # What is typed, pressed or picked is the walk's too: another value is another path.
        events.append((m.start(), [f"{m.group(1)}:{'.'.join(targets[-3:])}{squash(call_of(body, m.end() - 1))}"]))
    for m in CALL.finditer(body):
        name = m.group(1)
        if name in local and name not in seen:
            given = inputs(m.group(2))
            events.append((m.start(), ([f"with:{name}({given})"] if given else []) + actions(local[name], local, helpers, seen | {name})))
        elif name in helpers:
            events.append((m.start(), [f"call:{name}({inputs(m.group(2))})"]))
    return [a for _, acts in sorted(events, key=lambda e: e[0]) for a in acts]


def walk_start(walk: list[str]) -> tuple[str, ...]:
    """What a walk is given: its pages, routes mocked, init scripts and the
    helpers' arguments. Two walks are one path only from the same start."""
    given = ("use:", "skip:", "goto:", "route:", "init:", "with:")
    return tuple(sorted(t for t in walk if t.startswith(given) or (t.startswith("call:") and not t.endswith("()"))))


def spec_tests(path: str) -> list[tuple[str, str, tuple, list[str]]]:
    """Each test of a spec that says nothing unique, walking MIN_SAME or more."""
    src = read(path)
    helpers = {w.split(" as ")[-1].strip().replace("type ", "").strip() for g in IMPORTED.findall(src) for w in g.split(",")} - {""}
    local = {(m.group(1) or m.group(2)): src[b : block_end(src, b)] for m in LOCAL_FN.finditer(src) if (b := src.find("{", m.end())) > 0}
    out = []
    for m in TS_TEST.finditer(src):
        arrow = src.find("=>", m.end())
        brace = src.find("{", arrow)
        if "${" in m.group(2) or arrow < 0 or brace < 0:
            continue
        body = src[brace : block_end(src, brace)]
        hooks = [h.start() for h in re.finditer(r"(?<![\w.])test\.beforeEach\(", src[: m.start()]) if in_scope(src, h.start(), m.start())]
        uses = [t for h in hooks for t in skips(call_of(src, h + len("test.beforeEach")))] + skips(body)
        uses += [f"use:{squash(call_of(src, u.end() - 1))}" for u in USE.finditer(src[: m.start()]) if in_scope(src, u.start(), m.start())]
        above = src[max(0, src.rfind("\n", 0, max(0, src.rfind("\n", 0, src.rfind("\n", 0, m.start()))))) : m.start()]
        walk = uses + actions(body, local, helpers)
        if not (UNIQUE.search(above) or UNIQUE.search(body)) and len(walk) >= MIN_SAME:
            name = f"{path}:{src.count(chr(10), 0, m.start()) + 1} {m.group(2)[:70]}"
            out.append((name, name, walk_start(walk), walk))
    return out


# --- the iPhone's UI tests' journeys -----------------------------------------

SWIFT_UI_TEST = re.compile(r"func\s+(test\w+)\s*\(\s*\)[^{]*\{")
CLASS = re.compile(r"class\s+(\w+)\s*:\s*XCTestCase")
LET = re.compile(r"let\s+(\w+)\s*=\s*([^\n]+)")
LITERAL = re.compile(r"\[\s*\"([^\"]+)\"\s*\]|\(\s*\"([^\"]+)\"")
LAUNCH = re.compile(r"(?:CardTests\.launch|launchArguments\s*\+=|CardTests\.open|launch)\(?\s*(\[[^\]]*\]|\.\w+\([^)]*\))")
STEP = re.compile(
    r"(\w+(?:\.\w+|\[[^\]]*\])*)\.(tap|typeText|swipeUp|swipeDown|swipeLeft|swipeRight|press)\(([^)]*)\)"
    r"|CardTests\.(drag\w*|scrollTo)\(\s*(\w+)"
)


def literal(expr: str) -> str | None:
    m = LITERAL.search(expr)
    return (m[1] or m[2]) if m else None


def ui_tests(path: str) -> list[tuple[str, str, tuple, list[str]]]:
    """Each UI test that says nothing unique, walking MIN_SAME steps or more."""
    src = read(path)
    cls = CLASS.search(src)
    out = []
    for m in SWIFT_UI_TEST.finditer(src):
        body = src[m.end() : block_end(src, m.end() - 1)]
        names = {n[1]: lit for n in LET.finditer(body) if (lit := literal(n[2]))}
        steps = [
            f"{s[2]} {literal(s[1]) or names.get(s[1].split('.')[0], s[1].split('.')[0])}{' ' + s[3].strip() if s[2] == 'typeText' else ''}"
            if s[2]
            else f"{s[4]} {names.get(s[5], s[5])}"
            for s in STEP.finditer(body)
        ]
        unique = UNIQUE.search(body) or UNIQUE.search(src[max(0, m.start() - 400) : m.start()].split("}")[-1])
        if not unique and len(steps) >= MIN_SAME:
            launch = tuple(re.sub(r"\s+", "", s[1]) for s in LAUNCH.finditer(body))
            out.append((f"{path}: {m[1]}", cls[1] if cls else path, launch, steps))
    return out


# --- titles and engine re-runs -------------------------------------------------

PY_TEST = re.compile(r"^\s*(?:async\s+)?def (test_\w+)\s*\(", re.M)
JAVA_TEST = re.compile(r"@(?:Test|ParameterizedTest)\b[^;{]*?\bvoid\s+(\w+)\s*\(", re.S)
SWIFT_TEST = re.compile(r"@Test(?:\(\s*\"([^\"]+)\"[^)]*\))?\s*(?:@\w+\s*)*func\s+(\w+)|func\s+(test\w+)\s*\(")
KT_TEST = re.compile(r"@Test\b\s*(?:@\w+(?:\([^)]*\))?\s*)*fun\s+(`[^`]+`|\w+)\s*\(")


def titles(layer: str, src: str) -> list[str]:
    if layer in ("e2e", "vitest"):
        return [m.group(2) for m in TS_TEST.finditer(src) if "${" not in m.group(2)]
    if layer == "xctest":
        return [a or b or c for a, b, c in SWIFT_TEST.findall(src)]
    if layer == "android":
        return [t.strip("`") for t in KT_TEST.findall(src)]
    return (PY_TEST if layer == "pytest" else JAVA_TEST).findall(src)


def same_titles(by_layer: dict[str, list[str]]) -> dict[str, list[str]]:
    found: dict[str, list[str]] = {}
    for layer, paths in by_layer.items():
        seen: dict[str, list[str]] = defaultdict(list)
        for p in paths:
            for t in titles(layer, read(p)):
                if k := words(t):
                    seen[k].append(f"{p}: {t[:90]}")
        found[layer] = [" | ".join(v) for v in seen.values() if len(v) > 1 for _ in v[1:]]
    return found


ENGINE_CALL = {
    "web": re.compile(r"\bcallEngine\("),
    "ios": re.compile(r"\bEngine\.call\w*\("),
    "android": re.compile(r"\bEngine\.call\w*[<(]"),
    "python": re.compile(r"\bwingtip_native\.call\(|\bnative\.call\("),
}
PLATFORM = {"vitest": "web", "xctest": "ios", "android": "android", "pytest": "python"}
ANSWER = re.compile(r"\b(answer|expected)\b")


def engine_reruns(by_layer: dict[str, list[str]], files: list[str]) -> dict[str, list[str]]:
    owned = {
        f
        for p in files
        if p.startswith("engine/") and p.endswith(".rs")
        for f in re.findall(r"fixtures/(?:[\w-]+/)*([\w-]+)\.json", read(p))
    }
    owned_rx = re.compile(r"\b(%s)(\.json\b|\"\s*,\s*withExtension)" % "|".join(sorted(owned))) if owned else None
    found: dict[str, list[str]] = {k: [] for k in ENGINE_CALL}
    for layer, platform in PLATFORM.items():
        for p in by_layer.get(layer, []):
            src = read(p) if p != WIRING.get(platform) else ""
            if not (hit := owned_rx.search(src) if owned_rx else None):
                continue
            lines = src.splitlines()
            # The engine asked and its answer compared to the case's, within a few lines.
            if any(ENGINE_CALL[platform].search(line) and ANSWER.search("\n".join(lines[i : i + 4])) for i, line in enumerate(lines)):
                found[platform].append(f"{p}: {hit.group(1)}")
    return found


# --- the counts ----------------------------------------------------------------


def findings() -> dict[str, dict[str, list[str]]]:
    files = subprocess.run(["git", "-C", str(ROOT), "ls-files", "-z"], capture_output=True, check=True).stdout.decode().split("\0")
    by_layer = {k: [p for p in files if rx.search(p)] for k, rx in LAYERS.items()}
    web = [t for p in by_layer["e2e"] for t in spec_tests(p)]
    ios = [t for p in by_layer["xctest"] if "/WingtipUITests/" in p for t in ui_tests(p)]
    journeys = {"e2e": same_walks(web, "actions", "start"), "xctest": same_walks(ios, "steps", "launch")}
    return {"titles": same_titles(by_layer), "journeys": journeys, "engine": engine_reruns(by_layer, files)}


def main(argv: list[str]) -> int:
    found = findings()
    now = {c: {k: len(v) for k, v in ks.items()} for c, ks in found.items()}
    held = json.loads(BASELINE.read_text()) if BASELINE.exists() else {}
    for f in (f"{c} {k}: {f}" for c, ks in found.items() for k, v in ks.items() for f in v) if "--list" in argv else ():
        print(f)
    if "--write" in argv:
        kept = {c: {k: min(v, held.get(c, {}).get(k, v)) for k, v in ks.items()} for c, ks in now.items()}
        BASELINE.write_text(json.dumps(kept, indent=2, sort_keys=True) + "\n")
        print(f"test_dupes: baseline written ({sum(sum(k.values()) for k in kept.values())} findings held)")
        return 0
    bad = False
    if "--base" in argv:
        ref = argv[argv.index("--base") + 1]
        shown = subprocess.run(["git", "-C", str(ROOT), "show", f"{ref}:{BASELINE_PATH}"], capture_output=True, text=True)
        old = json.loads(shown.stdout) if shown.returncode == 0 else held
        for c, ks in held.items():
            for k, v in ks.items():
                if v > (was := old.get(c, {}).get(k, 0)):
                    bad = True
                    print(f"::error file={BASELINE_PATH}::raised against the base ({c} {k}: {was} at {ref}, {v} now): it only goes down")
    for c, ks in now.items():
        for k, n in ks.items():
            limit = held.get(c, {}).get(k, 0)
            if n > limit:
                bad = True
                why = "remove the copy and keep the test that checks more"
                print(f"::error title=No duplicated test or journey::{c} {k} rose from {limit} to {n}: {why}")
                print("\n".join(f"  {f}" for f in found[c][k]))
            elif n < limit:
                print(f"{c} {k}: {n}, below the baseline's {limit}: `python3 scripts/ci/test_dupes.py --write` lowers it")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
