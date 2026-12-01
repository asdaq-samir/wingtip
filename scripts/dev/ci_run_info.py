#!/usr/bin/env python3
"""What repro-ios.sh reads of a CI run to run its red test where it ran.

    ci_run_info.py job <device-shard> < jobs.json   the job whose log says how it ran
    ci_run_info.py log < job.log                    "<Xcode build> <iOS>" from that log

`job`: the build job ("ios"), or where a green build was reused and that
job was skipped (its log a 404, run 46665683205), the red shard's own
("ios (iPad 2)"). `log`: Xcode's build version and the simulator's iOS, as
the build job prints them ("simulator runtime: iOS 27.2") or a shard does
("ios_test.sh: ran on iPad mini (A20 Pro), iOS 27.2 (pinned: ...)"); a
field the log does not have is "-". Tested by scripts/ci/test_ci_run_info.py.
"""

from __future__ import annotations

import json
import re
import sys


def job(jobs: dict, shard: str) -> str:
    ran = [j for j in jobs.get("jobs", []) if j.get("conclusion") not in (None, "skipped")]
    for name in ("ios", "ios (%s)" % shard.replace("-", " ")):
        for j in ran:
            if j["name"] == name:
                return str(j["id"])
    return ""


def from_log(log: str) -> tuple[str, str]:
    build = re.search(r"Z Build version (\S+)", log)
    ios = re.search(r"Z simulator runtime: iOS ([0-9][0-9.]*)", log) or re.search(
        r"ios_test\.sh: ran on .*, iOS ([0-9][0-9.]*) \(pinned", log
    )
    return (build[1] if build else "-", ios[1] if ios else "-")


def main() -> int:
    if len(sys.argv) == 3 and sys.argv[1] == "job":
        print(job(json.load(sys.stdin), sys.argv[2]))
    elif len(sys.argv) == 2 and sys.argv[1] == "log":
        print(*from_log(sys.stdin.read()))
    else:
        print(__doc__, file=sys.stderr)
        return 64
    return 0


if __name__ == "__main__":
    sys.exit(main())
