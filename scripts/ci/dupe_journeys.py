"""The browser tests' walks, for test_dupes.py: each test's ordered page
actions (goto paths, the getBy*/locator targets of each click, fill, press,
tap, check or hover, the shared helpers it calls with what they are given, a
route mocked, an init script, and a local helper's own actions in its place),
and the pairs that walk the same path. The standard library only."""

from __future__ import annotations

import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TS_TEST = re.compile(r"(?<![\w.])(?:test|it)(?:\.(?:only|skip|fixme|fail|slow|concurrent))?\(\s*([\"'`])((?:\\.|(?!\1)[^\\])*)\1")
UNIQUE = re.compile(r"//\s*unique:\s*\S+(\s+\S+){2,}")
MIN_SAME = 4  # actions, for a walk to be worth comparing


def read(path: str) -> str:
    try:
        return (ROOT / path).read_text(errors="ignore")
    except OSError:
        return ""


def block_end(src: str, i: int, pair: str = "{}") -> int:
    """The index after the brace that closes the one at src[i], strings,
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
        if src.startswith("//", i):
            i = src.find("\n", i)
            i = n if i < 0 else i
            continue
        if src.startswith("/*", i):
            i = src.find("*/", i)
            i = n if i < 0 else i + 2
            continue
        if c == pair[0]:
            depth += 1
        elif c == pair[1]:
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    return n


ACTION = re.compile(r"\.(click|dblclick|fill|press|pressSequentially|tap|check|uncheck|hover|selectOption|setInputFiles|dragTo)\(")
TARGET = re.compile(r"\b(getBy\w+|locator)\(\s*([^()]*(?:\([^()]*\)[^()]*)*)\)")
GOTO = re.compile(r"\.goto\(\s*([\"'`])(.*?)\1")
# A route mocked is the walk's data: the same taps over another answer are another path.
ROUTE = re.compile(r"\.route\(")
INIT = re.compile(r"\.addInitScript\(")
USE = re.compile(r"(?<![\w.])test\.use\(")
# A test skipped at some widths runs in other projects than one that is not.
SKIP = re.compile(r"(?<![\w.])test\.skip\(")


def skips(text: str) -> list[str]:
    """Each width a test skips at, by its condition (its reason left out)."""
    out = []
    for m in SKIP.finditer(text):
        call = text[m.end() - 1 : block_end(text, m.end() - 1, "()")]
        cond = re.sub(r"\bpage\.viewportSize\(\)[!?]*\.?width|\?\?\s*0|[()]", "", call.split(",")[0])
        out.append("skip:" + squash(cond))
    return out


def in_scope(src: str, at: int, test_at: int) -> bool:
    """Whether a test.use at `at` holds for the test at `test_at`: no
    describe's block that holds the use has closed before the test."""
    opened = src.rfind("test.describe", 0, at)
    if opened < 0:
        return True
    brace = src.find("{", src.find("=>", opened))
    return block_end(src, brace) > test_at


CALL = re.compile(r"(?<![\w.])(\w+)\(([^()]*)")
LOCAL_FN = re.compile(
    r"(?:^|\n)\s*(?:export\s+)?(?:async\s+)?function\s+(\w+)\s*\(|(?:^|\n)\s*(?:export\s+)?const\s+(\w+)\s*=\s*(?:async\s*)?\("
)
IMPORTED = re.compile(r"import\s*\{([^}]*)\}\s*from\s*[\"']\.{1,2}/")


def squash(s: str) -> str:
    s = re.sub(r"\$\{[^}]*\}", "*", s)
    return re.sub(r"\s+", "", s).replace("'", '"').replace("`", '"')


def inputs(args: str) -> str:
    """A call's arguments but the page: the data the walk is given."""
    return squash(re.sub(r"^\s*(page|context)\s*,?", "", args))


def actions(body: str, local: dict[str, str], helpers: set[str], seen: frozenset[str] = frozenset()) -> list[str]:
    events: list[tuple[int, list[str]]] = []
    for m in GOTO.finditer(body):
        events.append((m.start(), ["goto:" + squash(m.group(2))]))
    # What the page is started with (its storage, a fake GPS): another start is another path.
    for m in INIT.finditer(body):
        brace = body.find("{", m.end())
        events.append((m.start(), ["init:" + squash(body[brace : block_end(body, brace)] if brace > 0 else "")]))
    for m in ROUTE.finditer(body):
        # The whole call, its answer too: another answer to the same URL is another start.
        paren = m.end() - 1
        events.append((m.start(), ["route:" + squash(body[paren : block_end(body, paren, "()")])]))
    for m in ACTION.finditer(body):
        start = max(body.rfind(";", 0, m.start()), body.rfind("{", 0, m.start()), body.rfind("\n\n", 0, m.start()))
        targets = [f"{a}({squash(b)})" for a, b in TARGET.findall(body[start + 1 : m.start()])]
        # What is typed, pressed or picked is the walk's too: another value is another path.
        given = squash(body[m.end() - 1 : block_end(body, m.end() - 1, "()")])
        events.append((m.start(), [f"{m.group(1)}:{'.'.join(targets[-3:])}{given}"]))
    for m in CALL.finditer(body):
        name = m.group(1)
        if name in local and name not in seen:
            given = inputs(m.group(2))
            events.append((m.start(), ([f"with:{name}({given})"] if given else []) + actions(local[name], local, helpers, seen | {name})))
        elif name in helpers:
            events.append((m.start(), [f"call:{name}({inputs(m.group(2))})"]))
    return [a for _, acts in sorted(events, key=lambda e: e[0]) for a in acts]


def spec_tests(path: str) -> list[tuple[str, list[str], bool]]:
    src = read(path)
    helpers = {w.split(" as ")[-1].strip() for g in IMPORTED.findall(src) for w in g.split(",")} - {""}
    helpers = {h.replace("type ", "").strip() for h in helpers}
    local: dict[str, str] = {}
    for m in LOCAL_FN.finditer(src):
        brace = src.find("{", m.end())
        if brace > 0:
            local[m.group(1) or m.group(2)] = src[brace : block_end(src, brace)]
    out = []
    for m in TS_TEST.finditer(src):
        if "${" in m.group(2):
            continue
        arrow = src.find("=>", m.end())
        brace = src.find("{", arrow)
        if arrow < 0 or brace < 0:
            continue
        body = src[brace : block_end(src, brace)]
        hooks = [h.start() for h in re.finditer(r"(?<![\w.])test\.beforeEach\(", src[: m.start()]) if in_scope(src, h.start(), m.start())]
        hook_skips = [t for h in hooks for t in skips(src[h : block_end(src, h + len("test.beforeEach"), "()")])]
        uses = (
            hook_skips
            + skips(body)
            + [
                f"use:{squash(src[u.end() - 1 : block_end(src, u.end() - 1, '()')])}"
                for u in USE.finditer(src[: m.start()])
                if in_scope(src, u.start(), m.start())
            ]
        )
        above = src[max(0, src.rfind("\n", 0, max(0, src.rfind("\n", 0, src.rfind("\n", 0, m.start()))))) : m.start()]
        unique = bool(UNIQUE.search(above) or UNIQUE.search(body))
        out.append((f"{path}:{src.count(chr(10), 0, m.start()) + 1} {m.group(2)[:70]}", uses + actions(body, local, helpers), unique))
    return out


def lcs(a: list[str], b: list[str]) -> int:
    prev = [0] * (len(b) + 1)
    for x in a:
        cur = [0]
        for j, y in enumerate(b):
            cur.append(prev[j] + 1 if x == y else max(prev[j + 1], cur[j]))
        prev = cur
    return prev[-1]


def start(walk: list[str]) -> tuple[str, ...]:
    """What a walk is given: its pages, routes mocked, init scripts and the
    helpers' arguments. Two walks are one path only from the same start."""
    return tuple(
        sorted(
            t
            for t in walk
            if t.startswith(("use:", "skip:", "goto:", "route:", "init:", "with:")) or (t.startswith("call:") and not t.endswith("()"))
        )
    )


def same_journeys(specs: list[str]) -> list[str]:
    """Pairs of tests from the same start whose walks are the same, or one
    walk wholly inside the other, in order: a true copy, the shorter's
    checks to be folded into the longer."""
    groups: dict[tuple[str, ...], list[tuple[str, list[str]]]] = {}
    for p in specs:
        for name, walk, unique in spec_tests(p):
            if not unique and len(walk) >= MIN_SAME:
                groups.setdefault(start(walk), []).append((name, walk))
    found = []
    for tests in groups.values():
        for i in range(len(tests)):
            for j in range(i + 1, len(tests)):
                (na, a), (nb, b) = tests[i], tests[j]
                short, long_ = (a, b) if len(a) <= len(b) else (b, a)
                if a == b:
                    found.append(f"{na} | {nb}: the same {len(a)} actions from the same start")
                elif lcs(short, long_) == len(short):
                    found.append(f"{na} | {nb}: the shorter's {len(short)} actions all inside the other's, from the same start")
    return found
