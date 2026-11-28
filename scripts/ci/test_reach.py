#!/usr/bin/env python3
"""The phone and gateway tests a change reaches, for a pull request
(scripts/ci/ios.sh, android.sh, gateway.sh; the night runs every test).
Changed paths on stdin.

  ios      one xcodebuild -only-testing target a line: WingtipTests (every
           unit test) when anything but a test changed, a changed test
           class itself, and the UI test classes that ask for an
           accessibility identifier a changed screen file sets (a UI
           test's support file changed: every UI class).
  android  ALL, or one unit test class a line: a changed test class, and
           the classes whose source names a class a changed Kotlin
           file makes; a resource, a manifest, the build, a test helper
           or anything outside the app (fixtures, API documents, the
           engine): ALL. Nothing printed: compile only.
  gateway  the same for services/gateway's JUnit classes: a changed test
           class, and those naming a changed main class; a resource, a
           migration, the pom or anything outside the gateway's Java: ALL.
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
IOS = ROOT / "apps" / "ios"
ANDROID_TEST = ROOT / "apps" / "android" / "app" / "src" / "test"
GATEWAY_TEST = ROOT / "services" / "gateway" / "src" / "test" / "java"
SETS_ID = re.compile(r'accessibilityIdentifier\(\s*"([^"\\]*)')
LITERAL = re.compile(r'"([A-Za-z][\w.-]{2,})')
DECLARES = re.compile(r"^\s*(?:\w+\s+)*(?:class|object|interface)\s+(\w{3,})", re.M)


def read(path: Path) -> str:
    return path.read_text(errors="replace") if path.is_file() else ""


def ios(changed: list[str]) -> list[str]:
    out: set[str] = set()
    ui = {p.stem: read(p) for p in (IOS / "WingtipUITests").glob("*Tests.swift")}
    ids: set[str] = set()
    for path in changed:
        m = re.match(r"apps/ios/(Wingtip(?:UI)?Tests)/([A-Za-z0-9]+Tests)\.swift$", path)
        if m:
            out.add(f"{m[1]}/{m[2]}")
            continue
        if path.startswith("apps/ios/WingtipUITests/"):
            out.update(f"WingtipUITests/{c}" for c in ui)
            continue
        if path.startswith("apps/ios/WingtipTests/"):
            out.add("WingtipTests")
            continue
        out.add("WingtipTests")
        if path.startswith("apps/ios/Wingtip/") and path.endswith(".swift"):
            ids.update(i for i in SETS_ID.findall(read(ROOT / path)) if len(i) >= 3)
    for cls, text in ui.items():
        asked = LITERAL.findall(text)
        if any(a.startswith(i) for i in ids for a in asked):
            out.add(f"WingtipUITests/{cls}")
    return sorted(out)


def android(changed: list[str]) -> list[str]:
    tests = {p.stem: read(p) for p in ANDROID_TEST.rglob("*Test.kt")}
    out: set[str] = set()
    names: set[str] = set()
    for path in changed:
        if re.match(r"apps/android/app/src/test/.*Test\.kt$", path):
            out.add(Path(path).stem)
        elif re.match(r"apps/android/app/src/(main|debug|genai|nogenai)/.*\.kt$", path):
            names.add(Path(path).stem)
            names.update(DECLARES.findall(read(ROOT / path)))
        elif re.match(r"apps/android/app/src/androidTest/", path) or path.endswith((".md", ".txt")):
            continue
        else:
            return ["ALL"]
    if names:
        pattern = re.compile(r"\b(" + "|".join(map(re.escape, sorted(names))) + r")\b")
        out.update(cls for cls, text in tests.items() if pattern.search(text))
    return sorted(out)


def gateway(changed: list[str]) -> list[str]:
    tests = {p.stem: read(p) for p in GATEWAY_TEST.rglob("*.java") if re.search(r"(Test|Tests|IT)$", p.stem)}
    out: set[str] = set()
    names: set[str] = set()
    for path in changed:
        if path.endswith(".md"):
            continue
        if re.match(r"services/gateway/src/test/java/.*(Test|Tests|IT)\.java$", path):
            out.add(Path(path).stem)
        elif re.match(r"services/gateway/src/main/java/.*\.java$", path):
            names.add(Path(path).stem)
        else:
            return ["ALL"]
    if names:
        pattern = re.compile(r"\b(" + "|".join(map(re.escape, sorted(names))) + r")\b")
        out.update(cls for cls, text in tests.items() if pattern.search(text))
    return sorted(out)


if __name__ == "__main__":
    paths = [line.strip() for line in sys.stdin if line.strip()]
    print("\n".join({"ios": ios, "android": android, "gateway": gateway}[sys.argv[1]](paths)))
