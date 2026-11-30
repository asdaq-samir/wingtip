#!/usr/bin/env python3
"""Why testmon will, or will not, select: what the recorded data holds against
this runner. Prints the recorded environment's Python and package list against
the installed one (testmon re-runs every test when they differ: it opens a
fresh environment with no tests under it), and how many tests are recorded.
  python3 scripts/ci/testmon_report.py .testmon/wingtip
"""

import sqlite3
import sys
import sysconfig

from testmon.common import drop_patch_version, get_system_packages

path = sys.argv[1]
con = sqlite3.connect(path)
now = drop_patch_version(get_system_packages())
for env_id, name, packages, python in con.execute("select id, environment_name, system_packages, python_version from environment"):
    old = set((packages or "").split(", "))
    new = set(now.split(", "))
    print(f"testmon env {env_id} '{name}': recorded python {python!r}, here {sysconfig.get_python_version()!r}")
    print(
        f"testmon packages: {len(old)} recorded, {len(new)} here; only recorded: {sorted(old - new)[:20]}; only here: {sorted(new - old)[:20]}"
    )
    print("testmon tests recorded:", con.execute("select count(*) from test_execution where environment_id = ?", (env_id,)).fetchone()[0])
