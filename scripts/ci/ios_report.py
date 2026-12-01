#!/usr/bin/env python3
"""What an iOS shard's result bundle says, printed in its log and its job's
summary, so a red or slowing shard is read from the run page and not from
a download (2026-12-01: the iPad audit's overrun took hours to trace, each
clue in the bundle).

    ios_report.py audit <xcresult>                each accessibility audit call's seconds
    ios_report.py slower <timings.json> <device>  tests far slower than ios-timings.json
    ios_report.py failures <xcresult> <dir>       each failed test's screen, its picture in <dir>

`audit`: AccessibilityAuditTests marks each call's start and its seconds as
steps of the test; a call at WARN seconds or more is a warning, being near
XCTest's own limit (about 18 s, which it does not let be set: code -56),
and a call started and never done in a failed test is named as the one
that overran. `slower`: a test at twice its kept time and 20 s more, a
warning. `failures`: the failure, the screen's controls around what the
test looked for (the app's own UI hierarchy XCTest attached), and its last
frame as a picture where ffmpeg is installed, in <dir> for the artifact.
Each prints GitHub's ::warning or ::error lines and appends to
$GITHUB_STEP_SUMMARY where there is one; none fails the shard.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

WARN = 12.0
ROOT = Path(__file__).resolve().parents[2]
CONTROLS = re.compile(r"\b(Button|SearchField|TextField|SecureTextField|NavigationBar|Alert|Switch|Tab|Link|Sheet)\b,")


def xcresult(*args: str) -> dict:
    out = subprocess.run(
        ["xcrun", "xcresulttool", "get", "test-results", *args, "--format", "json"], capture_output=True, text=True, check=True
    )
    return json.loads(out.stdout)


def summarize(text: str) -> None:
    print(text)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as out:
            out.write(text + "\n")


def titles(activities: dict) -> list[str]:
    """Every step's title in a test's activities, in order."""
    found: list[str] = []

    def walk(a: dict) -> None:
        found.append(a.get("title", ""))
        for child in a.get("childActivities", []):
            walk(child)

    for run in activities.get("testRuns", []):
        for a in run.get("activities", []):
            walk(a)
    return found


def audit_calls(steps: list[str]) -> tuple[list[tuple[str, str, float]], list[tuple[str, str]]]:
    """The calls done, (screen, check, seconds), and those started and never done."""
    done: list[tuple[str, str, float]] = []
    open_calls: list[tuple[str, str]] = []
    for title in steps:
        if m := re.fullmatch(r"audit (\S+) (\S+) started", title):
            open_calls.append((m[1], m[2]))
        elif m := re.fullmatch(r"audit (\S+) (\S+): ([\d.]+) s", title):
            done.append((m[1], m[2], float(m[3])))
            if (m[1], m[2]) in open_calls:
                open_calls.remove((m[1], m[2]))
    return done, open_calls


def audit(bundle: str) -> None:
    cases: list[tuple[str, str]] = []

    def walk(node: dict) -> None:
        if node.get("nodeType") == "Test Case" and "AccessibilityAuditTests/" in node.get("nodeIdentifier", ""):
            cases.append((node["nodeIdentifier"], node.get("result", "")))
        for child in node.get("children", []):
            walk(child)

    for node in xcresult("tests", "--path", bundle)["testNodes"]:
        walk(node)
    lines: list[str] = []
    for test, result in cases:
        done, open_calls = audit_calls(titles(xcresult("activities", "--path", bundle, "--test-id", test)))
        if not done and not open_calls:
            continue
        slowest = max((s for *_, s in done), default=0.0)
        lines.append(f"- {test} ({result}): slowest call {slowest:.1f} s of {len(done)}")
        for screen, check, seconds in done:
            if seconds >= WARN:
                limit = "XCTest stops a call at about 18 s"
                print(f"::warning title=Audit near XCTest's limit::{test}: {screen} {check} took {seconds:.1f} s ({limit})")
                lines.append(f"  - {screen} {check}: {seconds:.1f} s, near XCTest's limit")
        for screen, check in open_calls if result == "Failed" else []:
            print(f"::error title=Audit overran::{test}: the {check} call on {screen} started and never finished")
            lines.append(f"  - {screen} {check}: started and never finished, the call that overran")
    if lines:
        summarize("### The accessibility audit's calls\n" + "\n".join(lines))


def slower(timings: str, device: str) -> None:
    kept = json.loads((ROOT / "scripts/ci/ios-timings.json").read_text()).get(device, {})
    now = json.loads(Path(timings).read_text())
    lines: list[str] = []
    for test, seconds in sorted(now.items()):
        was = kept.get(test)
        if was and seconds >= 2 * was and seconds - was >= 20:
            print(f"::warning title=Slower than its time::{test}: {seconds:.0f} s, kept {was:.0f} s (scripts/ci/ios-timings.json)")
            lines.append(f"- {test}: {seconds:.0f} s, kept {was:.0f} s")
    if lines:
        summarize(f"### Tests far slower than their kept time ({device})\n" + "\n".join(lines))


def excerpt(hierarchy: str, wanted: list[str], most: int = 30) -> list[str]:
    """The screen's controls, those with a word of what the test looked for
    first, then the front-most (XCTest lists what lies in front last), in
    the screen's order."""
    controls = [re.sub(r" <AX element.*$", "", line.strip()) for line in hierarchy.splitlines() if CONTROLS.search(line)]
    words = {w for q in wanted for w in re.findall(r"[A-Za-z][\w-]{3,}", q)} - {"Button", "SearchField", "TextField", "First", "Match"}
    named = [i for i, line in enumerate(controls) if any(w in line for w in words)]
    keep = set(named[: most // 2])
    for i in range(len(controls) - 1, -1, -1):
        if len(keep) >= most:
            break
        keep.add(i)
    return [controls[i] for i in sorted(keep)]


def failures(bundle: str, out: str) -> None:
    for failure in xcresult("summary", "--path", bundle).get("testFailures", []):
        test = failure["testIdentifierString"]
        folder = Path(out) / re.sub(r"[^A-Za-z0-9]+", "-", test).strip("-")
        folder.mkdir(parents=True, exist_ok=True)
        subprocess.run(
            ["xcrun", "xcresulttool", "export", "attachments", "--path", bundle, "--output-path", str(folder), "--test-id", test],
            capture_output=True,
            check=False,
        )
        manifest = folder / "manifest.json"
        attached = [a for t in json.loads(manifest.read_text()) for a in t.get("attachments", [])] if manifest.exists() else []
        name = {a["suggestedHumanReadableName"]: folder / a["exportedFileName"] for a in attached}
        # What the test looked for: the queries XCTest described as it failed.
        wanted = [m[1] for n in name if n.startswith("Debug description") and (m := re.search(r"`(.*?)`", n))]
        app = [p for n, p in name.items() if n.startswith("App UI hierarchy for app.wingtipmaps")]
        lines = [f"### {test}", f"> {failure['failureText']}"]
        if wanted:
            lines.append("Looked for: " + ", ".join(sorted(set(wanted))))
        if app:
            lines += ["The screen's controls then:", "```", *excerpt(app[-1].read_text(errors="replace"), wanted), "```"]
        videos = [p for n, p in name.items() if p.suffix == ".mp4"]
        if videos and shutil.which("ffmpeg"):
            picture = folder / "last.png"
            subprocess.run(
                [
                    "ffmpeg",
                    "-loglevel",
                    "error",
                    "-sseof",
                    "-0.5",
                    "-i",
                    str(videos[-1]),
                    "-frames:v",
                    "1",
                    "-vf",
                    "scale=600:-1",
                    "-y",
                    str(picture),
                ],
                check=False,
            )
            if picture.exists():
                lines.append(f"Its last frame: `{picture.name}` in this shard's ios-failures artifact.")
        summarize("\n".join(lines))
        # The artifact keeps the hierarchy and the picture, not the video (the result bundle has it).
        for p in videos:
            p.unlink()


def main() -> int:
    what = sys.argv[1] if len(sys.argv) > 1 else ""
    if what == "audit" and len(sys.argv) == 3:
        audit(sys.argv[2])
    elif what == "slower" and len(sys.argv) == 4:
        slower(sys.argv[2], sys.argv[3])
    elif what == "failures" and len(sys.argv) == 4:
        failures(sys.argv[2], sys.argv[3])
    else:
        print(__doc__, file=sys.stderr)
        return 64
    return 0


if __name__ == "__main__":
    sys.exit(main())
