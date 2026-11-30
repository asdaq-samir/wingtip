"""The iPhone's UI test journeys, for test_dupes.py: each XCTest UI test's
launch (its launch arguments, CardTests' launch and open) and its ordered
taps, typing, swipes and drags, each by the element's identifier or label
where the test names one (a `let` naming the element followed to its
literal). Two tests in different classes whose journeys from the same
launch are the same, or the one's (four steps or more) wholly inside the
other's in order, are a copy. `// unique: <what it checks that the other
does not>` (three words or more) above the test or in it leaves it out.
"""

from __future__ import annotations

import re

from dupe_journeys import MIN_SAME, UNIQUE, block_end, lcs, read

TEST = re.compile(r"func\s+(test\w+)\s*\(\s*\)[^{]*\{")
CLASS = re.compile(r"class\s+(\w+)\s*:\s*XCTestCase")
LET = re.compile(r"let\s+(\w+)\s*=\s*([^\n]+)")
LITERAL = re.compile(r"\[\s*\"([^\"]+)\"\s*\]|\(\s*\"([^\"]+)\"")
LAUNCH = re.compile(r"(?:CardTests\.launch|launchArguments\s*\+=|CardTests\.open|launch)\(?\s*(\[[^\]]*\]|\.\w+\([^)]*\))")
STEP = re.compile(
    r"(\w+(?:\.\w+|\[[^\]]*\])*)\.(tap|typeText|swipeUp|swipeDown|swipeLeft|swipeRight|press)\(([^)]*)\)"
    r"|CardTests\.(drag\w*|scrollTo)\(\s*(\w+)"
)


def target(expr: str, names: dict[str, str]) -> str:
    """The element an expression names: its literal, or a `let`'s."""
    m = LITERAL.search(expr)
    if m:
        return m[1] or m[2]
    head = expr.split(".")[0]
    return names.get(head, head)


def journey(body: str) -> tuple[tuple[str, ...], list[str]]:
    names: dict[str, str] = {}
    for m in LET.finditer(body):
        lit = LITERAL.search(m[2])
        if lit:
            names[m[1]] = lit[1] or lit[2]
    start = tuple(re.sub(r"\s+", "", m[1]) for m in LAUNCH.finditer(body))
    steps = []
    for m in STEP.finditer(body):
        if m[2]:
            steps.append(f"{m[2]} {target(m[1], names)}{' ' + m[3].strip() if m[2] == 'typeText' else ''}")
        else:
            steps.append(f"{m[4]} {names.get(m[5], m[5])}")
    return start, steps


def ui_tests(path: str) -> list[tuple[str, str, tuple[str, ...], list[str], bool]]:
    src = read(path)
    out = []
    cls = CLASS.search(src)
    for m in TEST.finditer(src):
        body = src[m.end() : block_end(src, m.end() - 1)]
        above = src[max(0, m.start() - 400) : m.start()].split("}")[-1]
        start, steps = journey(body)
        unique = bool(UNIQUE.search(body) or UNIQUE.search(above))
        out.append((cls[1] if cls else path, f"{path}: {m[1]}", start, steps, unique))
    return out


def same_swift_journeys(paths: list[str]) -> list[str]:
    tests = [t for p in paths if "/WingtipUITests/" in p for t in ui_tests(p)]
    found = []
    for i, (ca, na, sa, a, ua) in enumerate(tests):
        for cb, nb, sb, b, ub in tests[i + 1 :]:
            if ca == cb or ua or ub or sa != sb or min(len(a), len(b)) < MIN_SAME:
                continue
            short, long_ = (a, b) if len(a) <= len(b) else (b, a)
            if a == b:
                found.append(f"{na} | {nb}: the same {len(a)} steps from the same launch")
            elif lcs(short, long_) == len(short):
                found.append(f"{na} | {nb}: the shorter's {len(short)} steps all inside the other's, from the same launch")
    return found
