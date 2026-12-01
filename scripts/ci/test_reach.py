#!/usr/bin/env python3
"""The Android and gateway tests a change reaches, for a pull request
(scripts/ci/android.sh, gateway.sh; the night runs every test; the iOS
app's are ios_shards.py's `reach`). Changed paths on stdin.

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
ANDROID_TEST = ROOT / "apps" / "android" / "app" / "src" / "test"
GATEWAY_TEST = ROOT / "services" / "gateway" / "src" / "test" / "java"
DECLARES = re.compile(r"^\s*(?:\w+\s+)*(?:class|object|interface)\s+(\w{3,})", re.M)


def read(path: Path) -> str:
    return path.read_text(errors="replace") if path.is_file() else ""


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
    print("\n".join({"android": android, "gateway": gateway}[sys.argv[1]](paths)))
