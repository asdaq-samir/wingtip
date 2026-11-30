#!/usr/bin/env python3
"""Instrumented tests run straight from the APKs, with no Gradle: `adb
shell am instrument -w -r` on the emulator (android_device_tests.sh, one
ci.yml shard), its raw status read as it comes and written as JUnit XML
where Gradle's connected run wrote its own
(app/build/outputs/androidTest-results/connected/), so
android_failures.py, android_shards.py --write and repro-android.sh
--list read it the same. Each test's seconds are timed here, as the
lines arrive. Exits 1 on a failed test, a crashed process or no test run.

  python3 scripts/ci/android_instrument.py OUT.xml RUNNER [am instrument -e ARGS...]
"""

from __future__ import annotations

import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from pathlib import Path

# am instrument's status codes (InstrumentationResultParser's).
START, OK, ERROR, FAILURE, IGNORED, ASSUMPTION = 1, 0, -1, -2, -3, -4


def run(out: Path, runner: str, extra: list[str]) -> int:
    cmd = ["adb", "shell", "am", "instrument", "-w", "-r", *extra, runner]
    print("+", " ".join(cmd), flush=True)
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, text=True, errors="replace")
    cases: list[dict] = []
    status: dict[str, str] = {}
    key = ""
    began = 0.0
    result: list[str] = []
    assert proc.stdout
    for raw in proc.stdout:
        line = raw.rstrip("\r\n")
        if line.startswith("INSTRUMENTATION_STATUS: "):
            key, _, value = line[len("INSTRUMENTATION_STATUS: ") :].partition("=")
            status[key] = value
        elif line.startswith("INSTRUMENTATION_STATUS_CODE: "):
            code = int(line.split(":", 1)[1])
            name = f"{status.get('class', '')}#{status.get('test', '')}"
            if code == START:
                began = time.monotonic()
                print(f"  {name}", flush=True)
            else:
                cases.append(
                    {
                        "class": status.get("class", ""),
                        "test": status.get("test", ""),
                        "code": code,
                        "stack": status.get("stack", ""),
                        "time": time.monotonic() - began,
                    }
                )
                if code in (ERROR, FAILURE):
                    print(f"  FAILED {name}\n{status.get('stack', '')}", flush=True)
            status, key = {}, ""
        elif line.startswith(("INSTRUMENTATION_RESULT: ", "INSTRUMENTATION_CODE: ", "INSTRUMENTATION_FAILED: ")):
            result.append(line)
            key = ""
        elif key:
            status[key] += "\n" + line
        else:
            result.append(line)
    proc.wait()
    text = "\n".join(result)
    crashed = "Process crashed" in text or "INSTRUMENTATION_FAILED" in text
    if crashed and status.get("test"):
        # The test the process died in never reported its end.
        cases.append(
            {
                "class": status.get("class", ""),
                "test": status.get("test", ""),
                "code": ERROR,
                "stack": text,
                "time": time.monotonic() - began,
            }
        )
    write(out, cases)
    bad = [c for c in cases if c["code"] in (ERROR, FAILURE)]
    skipped = sum(c["code"] in (IGNORED, ASSUMPTION) for c in cases)
    print(f"{len(cases)} tests, {len(bad)} failed, {skipped} skipped, {sum(c['time'] for c in cases):.1f} s", flush=True)
    if crashed or not cases or proc.returncode:
        print(text, file=sys.stderr)
    return 1 if bad or crashed or not cases or proc.returncode else 0


def write(out: Path, cases: list[dict]) -> None:
    suite = ET.Element(
        "testsuite",
        name=out.stem,
        tests=str(len(cases)),
        failures=str(sum(c["code"] == FAILURE for c in cases)),
        errors=str(sum(c["code"] == ERROR for c in cases)),
        skipped=str(sum(c["code"] in (IGNORED, ASSUMPTION) for c in cases)),
        time=f"{sum(c['time'] for c in cases):.3f}",
    )
    for c in cases:
        case = ET.SubElement(suite, "testcase", classname=c["class"], name=c["test"], time=f"{c['time']:.3f}")
        if c["code"] in (ERROR, FAILURE):
            first = (c["stack"].strip().splitlines() or ["failed"])[0]
            ET.SubElement(case, "failure", message=first[:500]).text = c["stack"]
        elif c["code"] in (IGNORED, ASSUMPTION):
            ET.SubElement(case, "skipped")
    out.parent.mkdir(parents=True, exist_ok=True)
    ET.ElementTree(suite).write(out, encoding="utf-8", xml_declaration=True)


if __name__ == "__main__":
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    sys.exit(run(Path(sys.argv[1]), sys.argv[2], sys.argv[3:]))
