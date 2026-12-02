"""The areas a change reaches, and the design generators.

  areas.py areas        reads paths on stdin, prints the areas of
                        .github/filters.yml they touch; a change to CI
                        itself (`ci`) reaches every area. A changed
                        .tool-versions is the tools whose lines changed
                        against $BASE (HEAD^1 without it), each a path
                        `.tool-versions:<tool>`: a linter's bump reaches
                        the areas that run it, not every area
  areas.py hits         reads paths on stdin, prints every filter they
                        touch, `ci` and `images` among them (ci.yml's
                        `changes` job)
  areas.py names        every area, in order
  areas.py generators   scripts/areas.yml's design generators, one a line,
                        tab-separated: name, title, script, its sources and
                        its outputs (each space-separated), for regen-all.sh
                        and mise-tasks/web/generated

Standard library only (the Mac's python3 and CI's both run it), so the files
are read by a small parser for their own layout: two-space indents,
`key: value`, `key:` then a nested block or `- item` lines, full-line
comments.
"""

import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FILTERS = ROOT / ".github" / "filters.yml"
GENERATORS = ROOT / "scripts" / "areas.yml"
# Not areas of their own: `ci` reaches all, `images` is main's deploy build,
# and the site and infra are guards' (.github/workflows/guards.yml).
NOT_AREAS = {"ci", "images", "site", "infra"}


def scalar(text):
    text = text.strip()
    if len(text) >= 2 and text[0] == text[-1] and text[0] in "'\"":
        return text[1:-1]
    return text


def parse(text):
    lines = [(len(raw) - len(raw.lstrip()), raw.strip()) for raw in text.splitlines() if raw.strip() and not raw.lstrip().startswith("#")]

    def block(i, indent):
        if lines[i][1].startswith("- "):
            items = []
            while i < len(lines) and lines[i][0] == indent and lines[i][1].startswith("- "):
                items.append(scalar(lines[i][1][2:]))
                i += 1
            return items, i
        mapping = {}
        while i < len(lines) and lines[i][0] == indent:
            key, _, value = lines[i][1].partition(":")
            i += 1
            if value.strip():
                mapping[key.strip()] = scalar(value)
            elif i < len(lines) and lines[i][0] > indent:
                mapping[key.strip()], i = block(i, lines[i][0])
            else:
                mapping[key.strip()] = {}
        return mapping, i

    return block(0, 0)[0]


def glob_regex(pattern):
    """A filter glob as picomatch reads it: `**/` any folders or none, `*` and `?` within one."""
    out, i = "", 0
    while i < len(pattern):
        if pattern.startswith("**/", i):
            out, i = out + "(?:.*/)?", i + 3
        elif pattern.startswith("**", i):
            out, i = out + ".*", i + 2
        else:
            c = pattern[i]
            out += "[^/]*" if c == "*" else "[^/]" if c == "?" else re.escape(c)
            i += 1
    return re.compile(out + r"\Z")


def tool_lines(paths):
    """The paths, a changed .tool-versions also as `.tool-versions:<tool>` for
    each line added or removed against $BASE; every tool where git cannot say."""
    if ".tool-versions" not in paths:
        return paths
    diff = subprocess.run(
        ["git", "-C", str(ROOT), "diff", "-U0", os.environ.get("BASE") or "HEAD^1", "--", ".tool-versions"], capture_output=True, text=True
    )
    if diff.returncode == 0:
        lines = [x[1:] for x in diff.stdout.splitlines() if x[:1] in "+-" and x[:3] not in ("+++", "---")]
    else:
        lines = (ROOT / ".tool-versions").read_text().splitlines()
    tools = {x.split()[0] for x in lines if x.strip() and not x.lstrip().startswith("#")}
    return paths + [f".tool-versions:{t}" for t in sorted(tools)]


def hits(paths):
    filters = parse(FILTERS.read_text())
    paths = tool_lines(paths)
    return [name for name, globs in filters.items() if any(glob_regex(g).match(p) for p in paths for g in globs)]


def areas_for(paths):
    filters = parse(FILTERS.read_text())
    hit = hits(paths)
    if "ci" in hit:
        return [name for name in filters if name not in NOT_AREAS]
    return [name for name in hit if name not in NOT_AREAS]


def main(argv):
    cmd = argv[1] if len(argv) > 1 else ""
    if cmd in ("areas", "hits"):
        paths = [p for p in (line.strip() for line in sys.stdin) if p]
        found = areas_for(paths) if cmd == "areas" else hits(paths)
        if found:
            print("\n".join(found))
    elif cmd == "names":
        print("\n".join(name for name in parse(FILTERS.read_text()) if name not in NOT_AREAS))
    elif cmd == "generators":
        for name, g in parse(GENERATORS.read_text())["generators"].items():
            print("\t".join([name, g["title"], g["script"], " ".join(g["sources"]), " ".join(g["outputs"])]))
    else:
        print(__doc__, file=sys.stderr)
        return 64
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
