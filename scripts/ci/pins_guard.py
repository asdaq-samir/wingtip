#!/usr/bin/env python3
"""Nothing CI runs on is chosen when it runs: every runner, base image and
emulator is named, as .tool-versions names the toolchains. A pick left to
the day ("newest", "latest") ran every iPad test on iOS 27.0 beside Xcode
27.2 for weeks, unseen (2026-12-01). Held here, in guards:

- a workflow's runs-on is never a moving label (ubuntu-latest, macos-latest);
- a Dockerfile's FROM an outside image is held by its digest (@sha256);
- every android-emulator-runner step names its emulator-build;
- the iOS simulator is newest_simulator.py's named device on .tool-versions'
  ios-simulator (test_newest_simulator.py), and each shard's result bundle
  is held to it after the tests (ios_test.sh).

`python3 scripts/ci/pins_guard.py`: each break printed, exit 1."""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def tracked(*patterns: str) -> list[Path]:
    out = subprocess.run(["git", "ls-files", *patterns], cwd=ROOT, capture_output=True, text=True, check=True).stdout
    return [ROOT / p for p in out.splitlines() if (ROOT / p).is_file()]


def breaks() -> list[str]:
    found: list[str] = []
    for path in tracked(".github/workflows/*.yml", ".github/actions/*/action.yml"):
        text = path.read_text()
        where = path.relative_to(ROOT)
        for n, line in enumerate(text.splitlines(), 1):
            if re.search(r"runs-on:\s*\S*-latest\b", line):
                found.append(f"{where}:{n}: a moving runner label: {line.strip()}")
        # Each step's `with:` block, from its uses: line to the next step.
        for step in re.split(r"\n\s*- (?=uses:|name:|if:|id:|run:)", text):
            if re.search(r"uses:\s*reactivecircus/android-emulator-runner@", step) and "emulator-build:" not in step:
                found.append(f"{where}: an android-emulator-runner step with no emulator-build")
    for path in tracked("*Dockerfile*"):
        stages: set[str] = set()
        for n, line in enumerate(path.read_text().splitlines(), 1):
            m = re.match(r"\s*FROM\s+(?:--\S+\s+)*(\S+)(?:\s+AS\s+(\S+))?", line, re.IGNORECASE)
            if not m:
                continue
            image, stage = m.group(1), m.group(2)
            if stage:
                stages.add(stage)
            # A stage of its own, an ARG's, or the repo's own base image.
            if image in stages or image.startswith("$") or image.startswith("wingtip-") or "@sha256:" in image:
                continue
            found.append(f"{path.relative_to(ROOT)}:{n}: an outside image without its digest: {image}")
    return found


def main() -> int:
    found = breaks()
    for line in found:
        print(f"pins_guard: {line}")
    return 1 if found else 0


if __name__ == "__main__":
    sys.exit(main())
