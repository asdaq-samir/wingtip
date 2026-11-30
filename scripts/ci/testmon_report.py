#!/usr/bin/env python3
"""Why testmon selects what it does: run from a service's folder, it asks
testmon (on a copy of the recorded data, which it would otherwise rewrite)
what pytest will ask it, and says whether the installed packages or Python
differ from the recorded ones (testmon then re-runs every test), how many
tests are recorded and which files it finds changed.
  TESTMON_DATAFILE=.testmon/wingtip python3 scripts/ci/testmon_report.py [IGNORED PACKAGE...]
"""

import os
import shutil
import sys
import sqlite3
import tempfile

from testmon.common import drop_patch_version, get_system_packages
from testmon.testmon_core import TestmonData

copy = os.path.join(tempfile.mkdtemp(), "data")
shutil.copy(os.environ["TESTMON_DATAFILE"], copy)
os.environ["TESTMON_DATAFILE"] = copy
packages = get_system_packages(ignore=sys.argv[1:])
for (recorded,) in sqlite3.connect(copy).execute("select system_packages from environment"):
    old, new = set(recorded.split(", ")), set(drop_patch_version(packages).split(", "))
    if old != new:
        print(f"testmon: packages only recorded: {sorted(old - new)}; only here: {sorted(new - old)}")
data = TestmonData.for_local_run(os.getcwd(), system_packages=packages)
data.determine_stable()
print(
    f"testmon: packages changed: {data.system_packages_change}; {len(data.all_tests)} tests recorded, {len(data.unstable_test_names)} affected"
)
files = sorted(data.unstable_files)
print(f"testmon: files it finds changed ({len(files)}): {', '.join(files[:25])}")
