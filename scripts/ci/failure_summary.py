#!/usr/bin/env python3
"""The narrow command for each failure the night issue quotes
(scripts/ci/night_issue.sh; docs/CI.md, "Reproducing a failure"), read
from the lines it already takes from a red job's log and annotations, and
the night's verdict on each red browser test. The first failure_summary.py
(deleted with the old CI in 657038bb8) kept a table for jobs that no longer
exist; this keeps its idea, a command a tool's own failure line names, for
ci.yml's jobs as they are.

  failure_summary.py commands JOB RUN REF < lines   each failure's command, Markdown
  failure_summary.py reds < summaries               a browser shard's hard reds: "project<TAB>file:line"
  failure_summary.py verdicts REPORT.json           "project<TAB>file:line<TAB>fails k/n, broken|flaky"
  failure_summary.py infra CONCLUSION STEP TESTS < log   why a job is infrastructure, not code: a sentence, or nothing
  failure_summary.py grep < reds                    a --grep for those reds, each on its own project

Each test's CI rerun is one dispatch with `tests` (ci.yml; rerun.py routes
it): the test alone, on CI's runner, in minutes.

The order a runner used is given where it shuffles: Vitest's seed
(vite.config.ts, sequence.shuffle) and pytest-randomly's. nextest, Surefire,
Gradle, xcodebuild, swift test and Playwright run in their fixed order.
"""

from __future__ import annotations

import json
import re
import shlex
import sys
from collections import defaultdict

# python.sh's services: the folder pytest runs in.
PYTHON_DIRS = {
    "planner": "services/planner",
    "wingtip": "services/planner",
    "jobs": "services/jobs",
    "ingest": "services/ingest",
    "weather": "services/weather",
    "xplane": "tools/xplane-driver",
}
FIXED = "{} runs its tests in a fixed order: no seed to repeat."
CARGO = "cargo test --manifest-path engine/Cargo.toml"
XCODE = (
    "scripts/dev/xcodebuild.sh -project apps/ios/Wingtip.xcodeproj -scheme Wingtip "
    '-destination "platform=iOS Simulator,name=<the newest {}>" test -only-testing:{}'
)
SWIFT = "(cd apps/ios/WingtipKit && swift test --filter {})"
GRADLE = "(cd apps/android && ./gradlew testDebugUnitTest --tests {})"
MVN = "(cd services/gateway && ./mvnw -B test -Dtest={})"
# A test rerun alone on CI: a dispatch's `tests`, one selector (rerun.py).
RERUN = "gh workflow run ci.yml --ref {} -f tests={}   (alone, on CI)"
# Playwright's own words for a red test: `[mobile] › e2e/x.spec.ts:82:1 › title`.
RED_TEST = re.compile(r"\[([\w-]+)\] › (e2e/\S+?\.spec\.ts:\d+)")


def seed(lines: list[str], pattern: str) -> str | None:
    found = next((m for line in lines if (m := re.search(pattern, line))), None)
    return found.group(1) if found else None


def web(ref: str, lines: list[str]) -> list[str]:
    # Vitest's `FAIL  src/x.test.ts > a group > the test`.
    order = seed(lines, r"seed\D{0,4}(\d+)")
    out = []
    for line in lines:
        m = re.search(r"FAIL\s+(\S+\.test\.tsx?)(?: > (.+))?", line)
        if m:
            name = (m.group(2) or "").split(" > ")[-1].strip()
            # -t is a pattern: the name's own regex characters escaped.
            pattern = re.sub(r"([.*+?^${}()|[\]\\])", r"\\\1", name)
            pick = f" -t {shlex.quote(pattern)}" if name else ""
            again = f" --sequence.seed={order}" if order else ""
            out.append(f"(cd apps/web && npx vitest run {m.group(1)}{pick}{again})")
            out.append(RERUN.format(ref, shlex.quote(f"web:{m.group(1)}")))
    return out + ([] if order else ["Vitest's seed is not in the quoted lines: the job's log starts with it."])


def python(ref: str, service: str, lines: list[str]) -> list[str]:
    where = PYTHON_DIRS.get(service, f"services/{service}")
    order = seed(lines, r"--randomly-seed=(\d+)")
    out = []
    for line in lines:
        m = re.search(r"(?:FAILED|ERROR)\s+(\S+\.py(?:::[\w\[\]\-.]+)+)", line)
        if m:
            again = f" -p randomly --randomly-seed={order}" if order else ""
            out.append(f"(cd {where} && pytest {shlex.quote(m.group(1))}{again})")
            out.append(RERUN.format(ref, shlex.quote(f"py:{service}:{m.group(1)}")))
    return out


def engine(ref: str, lines: list[str]) -> list[str]:
    # nextest's `FAIL [ 0.004s] (1/9) wingtip-core::contract tests::name`.
    out = []
    for line in lines:
        m = re.search(r"FAIL \[[^\]]*\]\s+(?:\(\s*\d+/\d+\)\s+)?([\w-]+)(?:::(\S+))?\s+(\S+)", line)
        if m:
            crate, binary, test = m.groups()
            target = f" --test {binary}" if binary and not binary.startswith("bin/") else ""
            out.append(f"{CARGO} -p {crate}{target} {test} -- --exact")
            out.append(RERUN.format(ref, shlex.quote(f"engine:{crate}::{test}")))
    return out + [FIXED.format("nextest")]


def gateway(ref: str, lines: list[str]) -> list[str]:
    # Surefire's `[ERROR] app.x.FooTest.bar -- Time elapsed ... <<< FAILURE!`, or the job's `Class.method` titles.
    out = []
    for line in lines:
        m = re.search(r"(?:^|[\s\]])(?:[a-z]\w*\.)*([A-Z]\w*)[.#](\w+)(?:[:(]|\s).*?(?:<<< (?:FAILURE|ERROR)!|$)", line)
        if m and ("<<<" in line or line.startswith("title:")):
            out.append(MVN.format(f"{m.group(1)}#{m.group(2)}"))
            out.append(RERUN.format(ref, f"java:{m.group(1)}#{m.group(2)}"))
    return out + [FIXED.format("Surefire")]


def ios(ref: str, device: str, lines: list[str]) -> list[str]:
    out = []
    for line in lines:
        m = re.search(r"Test Case '-\[(\w+)\.(\w+) (\w+)\]' failed", line)
        if m:
            out.append(XCODE.format(device, "/".join(m.groups())))
            out.append(RERUN.format(ref, f"ios:{m.group(1)}/{m.group(2)}" if m.group(1) == "WingtipTests" else f"ios:{m.group(2)}"))
    return out + [FIXED.format("xcodebuild")]


def ios_logic(ref: str, lines: list[str]) -> list[str]:
    out = []
    for line in lines:
        m = re.search(r"Test Case '(?:-\[)?\w+\.(\w+)[ .](\w+)\]?' failed", line) or re.search(r"✘ Test (\w+)\(", line)
        if m:
            out.append(SWIFT.format(shlex.quote(".".join(m.groups()) if m.re.groups == 2 else m.group(1))))
            if m.re.groups == 2:
                out.append(RERUN.format(ref, f"ios:{m.group(1)}"))
    return out + [FIXED.format("swift test")]


def android(ref: str, lines: list[str]) -> list[str]:
    # android_failures.py's `Android test failed: com.x.FooTest.bar`, else Gradle's `FooTest > bar FAILED`.
    out = []
    for line in lines:
        m = re.search(r"Android test failed: ((?:\w+\.)*[A-Z]\w*)\.\w+", line) or re.search(r"(?:^|\s)([A-Z]\w*) > \w+.* FAILED", line)
        if m:
            name = m.group(1) if "." in m.group(1) else f"*.{m.group(1)}"
            out.append(GRADLE.format(shlex.quote(name)))
            out.append(RERUN.format(ref, f"android:{m.group(1).split('.')[-1]}"))
    return out + [FIXED.format("Gradle")]


def browser(run: str, ref: str, lines: list[str]) -> list[str]:
    out = []
    for project, test in sorted({m.groups() for line in lines if (m := RED_TEST.search(line))}):
        out.append(f"gh workflow run ci.yml --ref {ref} -f tests=e2e:{test} -f repeat=3   (on CI's page and stack)")
        out.append(f"scripts/dev/repro.sh {run} {test} --project {project}   (on the Mac, from its trace and HAR, no stack)")
    return out + [FIXED.format("Playwright")]


def commands(job: str, run: str, ref: str, lines: list[str]) -> list[str]:
    name, _, leg = job.partition(" (")
    leg = leg.rstrip(")")
    found = {
        "web": lambda: web(ref, lines),
        "python": lambda: python(ref, leg, lines),
        "engine": lambda: engine(ref, lines),
        "gateway": lambda: gateway(ref, lines),
        "ios": lambda: ios(ref, leg, lines),
        "ios-logic": lambda: ios_logic(ref, lines),
        "android": lambda: android(ref, lines),
        "e2e": lambda: browser(run, ref, lines),
    }.get(name, lambda: [])()
    unique = list(dict.fromkeys(found))
    if not any(c.startswith(("(", "cargo", "scripts", "gh ")) for c in unique):
        # No test named: the job's whole area, as the night ran it.
        script = f"scripts/ci/{name.replace('-', '_')}.sh" + (f" {leg}" if name == "python" else "")
        unique.insert(0, f"BASE= {script}   (no test named: the whole area)")
    return [shown(c) for c in unique]


def shown(line: str) -> str:
    """A command in backticks, the words after its three spaces beside it; a sentence as it is."""
    command, _, note = line.partition("   ")
    if not command.startswith(("(", "cargo ", "scripts/", "gh ", "BASE=")):
        return line
    return f"`{command}`" + (f" {note}" if note else "")


def reds(text: str) -> list[str]:
    """The `N failed` block of Playwright's run summaries: each test once."""
    found, on = [], False
    for line in text.splitlines():
        if re.match(r"^\s*\d+ failed", line):
            on = True
        elif re.match(r"^\s*\d+ [a-z]", line):
            on = False
        elif on and (m := RED_TEST.search(line)):
            found.append("\t".join(m.groups()))
    return list(dict.fromkeys(found))


def verdicts(report: dict) -> list[str]:
    """Each test's failures over its N runs with no retry: N of N broken, fewer flaky."""
    fails: dict[tuple[str, str], int] = defaultdict(int)
    seen: dict[tuple[str, str], int] = defaultdict(int)

    def walk(suite: dict) -> None:
        for spec in suite.get("specs", []):
            for t in spec.get("tests", []):
                key = (t["projectName"], f"e2e/{spec['file']}:{spec['line']}")
                for r in t.get("results", []):
                    seen[key] += 1
                    fails[key] += r.get("status") not in ("passed", "skipped")
        for inner in suite.get("suites", []):
            walk(inner)

    for suite in report.get("suites", []):
        walk(suite)
    out = []
    for (project, test), n in sorted(seen.items()):
        k = fails[(project, test)]
        word = "broken" if k == n else "flaky" if k else "passed every time"
        out.append(f"{project}\t{test}\tfails {k}/{n}, {word}")
    return out


# A job's steps that are the runner's or an action's, not the area's own script
# (ci.yml's "Run scripts/ci/<area>.sh"): their failing is the setup's.
SETUP_STEP = re.compile(r"^(Set up job|Initialize containers|Complete job|Post |Run (actions|docker|\./\.github)/)")
# What a log says when the runner or the network failed, not a test.
LOST = re.compile(
    r"runner has received a shutdown signal|lost communication with the server|operation was canceled"
    r"|No space left on device|Received request to deprovision|The job was canceled|exceeded the maximum execution time"
    r"|unable to access 'https://|Connection (reset|timed out)|TLS handshake timeout|net/http: request canceled"
    r"|503 Service Unavailable|failed to pull|toomanyrequests"
    # A download that failed or stalled (#642's Maven wrapper, 2026-11-30), and lib.sh's stall check.
    r"|Failed to fetch https?://|Could not transfer artifact|Read timed out|stalled, no output for",
    re.I,
)


def infra(conclusion: str, step: str, tests: bool, log: str) -> str:
    """Why a failed job is the infrastructure's and not the code's (the night
    issue's "infrastructure, not code", and the one rerun it earns): it was
    cancelled or timed out, or it failed with no test in it failing and a
    setup step failing or the log naming the runner or the network. Empty
    for a failure the code made."""
    if conclusion in ("cancelled", "timed_out"):
        return f"{'cancelled' if conclusion == 'cancelled' else 'timed out'} in step \"{step or 'unknown'}\""
    if conclusion != "failure" or tests:
        return ""
    if SETUP_STEP.match(step):
        return f"setup step \"{step}\" failed, no test ran"
    if m := LOST.search(log):
        return f"step \"{step}\" failed with no test failing; the log says \"{m.group(0)}\""
    return ""


def grep(lines: list[str]) -> str:
    """Each red on its own project alone: Playwright greps " <project> <file> <titles>",
    the file relative to the testDir, apps/web/e2e."""
    out = []
    for line in lines:
        project, test = line.split("\t")[:2]
        file = test.rsplit(":", 1)[0].removeprefix("e2e/")
        out.append(rf"^\s*{re.escape(project)}\s+{re.escape(file)}\s")
    return "|".join(out)


def main(argv: list[str]) -> None:
    what = argv[1] if len(argv) > 1 else ""
    if what == "commands":
        print("\n".join(commands(argv[2], argv[3], argv[4], sys.stdin.read().splitlines())))
    elif what == "reds":
        print("\n".join(reds(sys.stdin.read())))
    elif what == "infra":
        print(infra(argv[2], argv[3], argv[4] == "1", sys.stdin.read()))
    elif what == "grep":
        print(grep([line for line in sys.stdin.read().splitlines() if line.strip()]))
    elif what == "verdicts":
        with open(argv[2]) as f:
            print("\n".join(verdicts(json.load(f))))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv)
