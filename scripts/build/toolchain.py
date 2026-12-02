"""Every file that must name a toolchain's version itself, held to .tool-versions.

    scripts/build/toolchain.sh --check      say which places differ, and fail
    scripts/build/toolchain.sh get <name>   one version, as a script wants it

The file is the one source (the owner, 2026-11-09). CI's setup actions and
the scripts read it; what cannot read a file -- a Dockerfile's FROM, .nvmrc,
rust-toolchain.toml, the pom, the Gradle files, the wrappers, the dev
container -- names the version itself, and Renovate moves those copies in
the same pull request as the .tool-versions line (renovate.json's groups;
the owner, 2026-12-01: "no upkeep for versions"). This check, in guards,
fails a pull request where one was missed, so it never merges by itself.
The docs name no version: they point at .tool-versions. Standard library
only, and Python 3.9's, as the Mac's own python3 runs it.

Not held, on purpose: .ruff.toml's target-version (py313; it says why)
and the engine wheel's requires-python floor (engine/bindings/py), which
say the oldest Python the code reads on, not the one it runs on.
"""

from __future__ import annotations

import fnmatch
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# Where an image is named by its tag and built or run: not the docs.
IMAGE_FILES = ["*Dockerfile*", "*docker-compose*.yml", "*.sh", ".github/workflows/*.yml"]


def bare(version: str) -> str:
    """temurin-25 -> 25: setup-java and mise want the vendor, the rest the number.
    A version that starts with its number keeps its pre-release (2.0.0-ALPHA-4)."""
    return version if version[:1].isdigit() else version.rsplit("-", 1)[-1]


# Each place: the files (fnmatch over the tracked paths), a pattern whose
# first group is the version, the .tool-versions name it must equal, and
# "exact", "pin" (==) or "prefix" where a shorter version is the same one (an
# image's python:3.15 tag, pinned by digest, for 3.15.2). A hint is for a
# place another tool writes.
PLACES = [
    (["apps/web/.nvmrc"], r"\A(\S+)\s*\Z", "nodejs", "exact", None),
    (["engine/rust-toolchain.toml"], r'^channel = "([^"]+)"', "rust", "exact", None),
    (["engine/*/Cargo.toml"], r'^edition = "([^"]+)"', "rust-edition", "exact", None),
    (["services/gateway/pom.xml"], r"<java\.version>([^<]+)</java\.version>", "java", "exact", None),
    (["services/gateway/pom.xml"], r"<palantirJavaFormat>\s*<version>([^<]+)</version>", "palantir-java-format", "exact", None),
    (["apps/android/app/build.gradle.kts"], r"JavaVersion\.VERSION_(\d+)", "java", "exact", None),
    (["apps/android/app/build.gradle.kts"], r"JvmTarget\.JVM_(\d+)", "java", "exact", None),
    (
        ["apps/android/gradle/gradle-daemon-jvm.properties"],
        r"^toolchainVersion=(\d+)",
        "java",
        "exact",
        "./gradlew updateDaemonJvm --jvm-version {v} --jvm-vendor adoptium, in apps/android",
    ),
    (["services/*/requirements-dev*.txt"], r"^ruff(\S*)$", "ruff", "pin", None),
    (["services/gateway/.mvn/wrapper/maven-wrapper.properties"], r"apache-maven/([^/]+)/", "maven", "exact", None),
    ([".devcontainer/devcontainer.json"], r'features/node:1": \{ "version": "([^"]+)"', "nodejs", "exact", None),
    ([".devcontainer/devcontainer.json"], r'features/python:1": \{ "version": "([^"]+)"', "python", "exact", None),
    # Images by tag, each pinned by digest beside it where it is built.
    (IMAGE_FILES, r"\bpython:(\d+(?:\.\d+)*)-", "python", "prefix", None),
    (IMAGE_FILES, r"\brust:(\d+(?:\.\d+)*)-", "rust", "prefix", None),
    (IMAGE_FILES, r"\bnode:(\d+(?:\.\d+)*)-", "nodejs", "prefix", None),
    # Maven's release candidates are tagged in full (maven:4.0.0-rc-7-...).
    (IMAGE_FILES, r"\bmaven:(\d+(?:\.\d+)*(?:-rc-\d+)?)-", "maven", "prefix", None),
    (IMAGE_FILES, r"\beclipse-temurin[:-](\d+)\b", "java", "exact", None),
    # The Swift image WingtipKit's tests run in (ios.yml's logic job).
    (IMAGE_FILES, r"\bswift:(\d+(?:\.\d+)*)-", "swift", "exact", None),
    # One Debian under every image that names its release.
    (IMAGE_FILES, r"\b(?:python|rust|node|postgres):[\w.]+?-(?:slim-)?(bookworm|bullseye|trixie|forky)\b", "debian", "exact", None),
    # maturin's home is the engine wheel's pyproject.toml; the base image's
    # stage that live-engine.sh builds without a context repeats it.
    (["services/Dockerfile.base"], r"pip install maturin==(\S+)", "maturin", "exact", None),
    # Semgrep's image in the guards workflow, beside .tool-versions' for the Mac.
    ([".github/workflows/guards.yml"], r"semgrep/semgrep:([\d.]+)", "semgrep", "exact", None),
]

IMAGE = re.compile(r"\b((?:python|rust|node|maven|eclipse-temurin):[0-9][\w.-]*)(@sha256:[0-9a-f]{64})?")


def read_versions() -> dict[str, str]:
    found = {}
    for line in (ROOT / ".tool-versions").read_text().splitlines():
        words = line.split("#", 1)[0].split()
        if words:
            found[words[0]] = words[1]
    return found


def maturin() -> str:
    text = (ROOT / "engine/bindings/py/pyproject.toml").read_text()
    m = re.search(r'"maturin==([^"]+)"', text)
    return m.group(1) if m else "(not pinned in engine/bindings/py/pyproject.toml)"


def tracked() -> list[str]:
    out = subprocess.run(
        ["git", "-C", str(ROOT), "ls-files", "-co", "--exclude-standard"], capture_output=True, text=True, check=True
    ).stdout
    return [p for p in out.splitlines() if (ROOT / p).is_file()]


def wanted(stated: str, version: str, how: str) -> str:
    """What a place should say: the version, or as many of its parts as the place gives."""
    if how == "pin":
        return "==" + version
    if how == "prefix":
        return ".".join(version.split(".")[: len(stated.split("."))])
    return version


def drift() -> list[str]:
    versions = {k: bare(v) for k, v in read_versions().items()}
    versions["maturin"] = maturin()
    paths = tracked()
    problems: list[str] = []
    for patterns, pattern, name, how, hint in PLACES:
        version, regex, seen = versions[name], re.compile(pattern, re.M), False
        for path in sorted({p for p in paths for g in patterns if fnmatch.fnmatch(p, g)}):
            text = (ROOT / path).read_text()
            for m in regex.finditer(text):
                seen = True
                want = wanted(m.group(1), version, how)
                if m.group(1) != want:
                    line = text.count("\n", 0, m.start()) + 1
                    todo = f"; {hint.format(v=version)}" if hint else ""
                    problems.append(f"{path}:{line}: says {name} {m.group(1) or '(none)'}, the source {version}{todo}")
        if not seen:
            problems.append(f"no place matches {pattern!r} any more: update {Path(__file__).name}'s PLACES")
    problems += digests(paths)
    problems += workflows(paths)
    link = ROOT / "rust-toolchain.toml"
    if not link.is_symlink() or link.readlink().as_posix() != "engine/rust-toolchain.toml":
        problems.append("rust-toolchain.toml: must be a link to engine/rust-toolchain.toml (ln -s engine/rust-toolchain.toml)")
    return problems


def digests(paths: list[str]) -> list[str]:
    """One digest per image tag everywhere it is pinned."""
    found: dict[str, set[str]] = {}
    for path in [p for p in paths if any(fnmatch.fnmatch(p, g) for g in IMAGE_FILES)]:
        for m in IMAGE.finditer((ROOT / path).read_text()):
            if m.group(2):
                found.setdefault(m.group(1), set()).add(m.group(2))
    return [
        f"{ref}: pinned to {len(d)} digests ({', '.join(sorted(x[8:20] for x in d))}): one, everywhere"
        for ref, d in sorted(found.items())
        if len(d) > 1
    ]


def workflows(paths: list[str]) -> list[str]:
    """CI reads the file itself: no version written into a workflow."""
    problems = []
    for path in [p for p in paths if fnmatch.fnmatch(p, ".github/workflows/*.yml")]:
        text = (ROOT / path).read_text()
        for m in re.finditer(r"^\s*((?:python|java|node)-version(?:-file)?): *(.+)$", text, re.M):
            if m.group(1).endswith("-file") and m.group(2).strip() == ".tool-versions":
                continue
            line = text.count("\n", 0, m.start()) + 1
            key = m.group(1).removesuffix("-file")
            problems.append(f"{path}:{line}: {m.group(1)}: {m.group(2).strip()}; use {key}-file: .tool-versions")
    return problems


def main(argv: list[str]) -> int:
    if argv[:1] == ["get"] and len(argv) == 2:
        versions = read_versions()
        if argv[1] not in versions:
            print(f"toolchain: no {argv[1]} in .tool-versions", file=sys.stderr)
            return 64
        print(bare(versions[argv[1]]))
        return 0
    if argv not in ([], ["--check"]):
        print(__doc__, file=sys.stderr)
        return 64
    problems = drift()
    for problem in problems:
        print(f"::error title=Toolchain drift::{problem}")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
