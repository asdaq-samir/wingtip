#!/usr/bin/env python3
"""Marks `public` what a Swift file in WingtipKit declares, for the app to use.

WingtipKit (apps/ios/WingtipKit) is a module of its own, so what the app
calls in it must be public. This writes `public` before every declaration
at a file's top level or in a type's or an extension's body (not in a
protocol's, a function's or an accessor's) that names no access level, and
before `private(set)` where none is named; extensions themselves are left
as they are (a conformance's cannot be public). Run on files moved into
the package, and by the generators whose output the package compiles
(engine-contract-apps.sh, api-models-apps.mjs, design-tokens.sh), so a
generated file is public from the start.

usage: swift_public.py FILE...   (in place)   or   swift_public.py -  (stdin to stdout)
"""

import re
import sys

ACCESS = re.compile(r"\b(public|private|fileprivate|internal|open|package)\b(?!\(set\))")
MODIFIER = r"(?:@[\w.]+(?:\([^()]*\))?\s+|nonisolated(?:\(\w+\))?\s+|static\s+|class(?=\s+(?:func|var|let|subscript))\s+|final\s+|override\s+|mutating\s+|nonmutating\s+|convenience\s+|required\s+|lazy\s+|indirect\s+|dynamic\s+|weak\s+|unowned\s+|optional\s+|(?:private|fileprivate|internal|public|package|open)\(set\)\s+|(?:public|private|fileprivate|internal|open|package)\s+)*"
DECL = re.compile(r"^(\s*)(" + MODIFIER + r")(class|struct|enum|protocol|typealias|actor|func|var|let|init|subscript|macro)\b")
TYPE_BODY = re.compile(r"\b(class|struct|enum|actor|extension|protocol)\s+[\w.]+")


def code_of(line, in_block):
    """The line with its strings and comments blanked, and whether a /* */ is still open."""
    out = []
    i = 0
    while i < len(line):
        if in_block:
            end = line.find("*/", i)
            if end < 0:
                return "".join(out), True
            i = end + 2
            in_block = False
            continue
        c = line[i]
        if line.startswith("//", i):
            break
        if line.startswith("/*", i):
            in_block = True
            i += 2
            continue
        if c == '"':
            j = i + 1
            while j < len(line) and line[j] != '"':
                j += 2 if line[j] == "\\" else 1
            out.append('""')
            i = j + 1
            continue
        out.append(c)
        i += 1
    return "".join(out), in_block


def publicize(text):
    lines = text.split("\n")
    stack = []  # one per open brace: "type", "protocol" or "other"
    in_block = False
    in_multiline = False
    pending_kind = None  # a type declared on a line whose brace comes later
    for n, line in enumerate(lines):
        if line.count('"""') % 2 == 1:
            in_multiline = not in_multiline
            continue
        if in_multiline:
            continue
        code, in_block = code_of(line, in_block)
        scope_ok = all(k == "type" for k in stack)
        m = DECL.match(line)
        if m and scope_ok and not line.lstrip().startswith("case "):
            mods = m.group(2)
            if not ACCESS.search(mods):
                indent = m.group(1)
                # After the attributes, before the other modifiers.
                attrs = re.match(r"((?:@[\w.]+(?:\([^()]*\))?\s+)*)", mods).group(1)
                lines[n] = indent + attrs + "public " + mods[len(attrs) :] + line[len(m.group(1)) + len(mods) :]
        t = TYPE_BODY.search(code)
        kind_here = None
        if t and re.match(r"^\s*(" + MODIFIER + r")(class|struct|enum|actor|extension|protocol)\b", code):
            kind_here = "protocol" if t.group(1) == "protocol" else "type"
            # A private type's or extension's members stay as they are.
            # (so do a public extension's, public already).
            head = code.split(t.group(1))[0] + " "
            if re.match(r"^\s*(?:\S+\s+)*?(private|fileprivate)\s", head) or (t.group(1) == "extension" and re.search(r"\bpublic\s", head)):
                kind_here = "private"
        if kind_here:
            pending_kind = kind_here
        for c in code:
            if c == "{":
                stack.append(pending_kind or "other")
                pending_kind = None
            elif c == "}":
                if stack:
                    stack.pop()
    return memberwise("\n".join(lines))


PROP = re.compile(r"^\s*public\s+(?:private\(set\)\s+)?(var|let)\s+(`?\w+`?)\s*:\s*([^={]+?)\s*(?:=\s*(.+?))?\s*$")


UNTYPED = re.compile(r"^\s*public\s+(?:private\(set\)\s+)?(var|let)\s+(`?\w+`?)\s*=\s*(.+?)\s*$")


class Untyped:
    """A stored property with no type written, its type read off a plain default."""

    def __init__(self, kind, name, typ, default):
        self.parts = (kind, name, typ, default)

    def group(self, i):
        return self.parts[i - 1]


def untyped(code):
    m = UNTYPED.match(code)
    if not m:
        return None
    default = m.group(3)
    if default in ("true", "false"):
        typ = "Bool"
    elif re.fullmatch(r'""|".*"', default):
        typ = "String"
    elif re.fullmatch(r"-?\d[\d_]*", default):
        typ = "Int"
    elif re.fullmatch(r"-?\d[\d_]*\.\d+", default):
        typ = "Double"
    elif re.fullmatch(r"[A-Z][\w.]*\(\)", default):
        typ = default[:-2]
    else:
        return None
    return Untyped(m.group(1), m.group(2), typ, default)


def memberwise(text):
    """A public init in each public struct that declares none, as Swift's
    own memberwise one, which stays internal to the package otherwise."""
    lines = text.split("\n")
    stack = []  # (kind, line of the brace, facts) per open brace
    in_block = False
    in_multiline = False
    pending = None
    inserts = []
    for n, line in enumerate(lines):
        if line.count('"""') % 2 == 1:
            in_multiline = not in_multiline
            continue
        if in_multiline:
            continue
        code, in_block = code_of(line, in_block)
        top = stack[-1] if stack else None
        if top and top[0] == "struct":
            facts = top[2]
            if re.match(r"^\s*(?:public\s+)?(?:nonisolated\s+)?init[?!]?\s*[(<]", code):
                facts["init"] = True
            elif re.match(r"^\s*public\s+(?:private\(set\)\s+)?(var|let)\b", code) and "static" not in code.split("var")[0].split("let")[0]:
                m = PROP.match(code) or untyped(code)
                if not m or "{" in code:
                    if "{" not in code:
                        facts["unknown"] = True
                elif not (m.group(1) == "let" and m.group(4)):
                    facts["props"].append((m.group(2), m.group(3).strip(), m.group(4) if m.group(1) == "var" else None))
        d = re.match(r"^\s*(?:@[\w.]+(?:\([^()]*\))?\s+)*public\s+(?:nonisolated\s+)?struct\s+\w+", code)
        if d:
            pending = ("struct", n, {"init": False, "props": [], "unknown": False})
        elif re.match(r"^\s*(?:@[\w.]+(?:\([^()]*\))?\s+)*(?:\w+\s+)*(class|enum|actor|extension|protocol|struct)\s+[\w.]+", code):
            pending = ("type", n, None)
        for c in code:
            if c == "{":
                stack.append(pending or ("other", n, None))
                pending = None
            elif c == "}":
                if stack:
                    kind, _, facts = stack.pop()
                    if kind == "struct" and not facts["init"] and not facts["unknown"] and facts["props"]:
                        inserts.append((n, facts["props"], re.match(r"^(\s*)", line).group(1)))
    for n, props, indent in reversed(inserts):
        inner = indent + "    "
        params = ", ".join(
            f"{name}: "
            + ("@escaping " if "->" in typ and not typ.endswith("?") else "")
            + typ
            + (f" = {default}" if default else (" = nil" if typ.endswith("?") else ""))
            for name, typ, default in props
        )
        body = "".join(f"\n{inner}    self.{name} = {name}" for name, _, _ in props)
        lines.insert(n, f"\n{inner}public nonisolated init({params}) {{{body}\n{inner}}}")
    return "\n".join(lines)


def main():
    if sys.argv[1:] == ["-"]:
        sys.stdout.write(publicize(sys.stdin.read()))
        return
    for path in sys.argv[1:]:
        with open(path) as f:
            text = f.read()
        new = publicize(text)
        if new != text:
            with open(path, "w") as f:
                f.write(new)


if __name__ == "__main__":
    main()
