#!/usr/bin/env python3
"""Why testmon selects what it does: run from a service's folder, it asks
testmon (on a copy of the recorded data, which it would otherwise rewrite)
what pytest will ask it, and says whether the installed packages or Python
differ from the recorded ones (testmon then re-runs every test), how many
tests are recorded and which files it finds changed.
  TESTMON_DATAFILE=.testmon/wingtip python3 scripts/ci/testmon_report.py
"""

import os
import shutil
import tempfile

from testmon.common import get_system_packages
from testmon.testmon_core import TestmonData

copy = os.path.join(tempfile.mkdtemp(), "data")
shutil.copy(os.environ["TESTMON_DATAFILE"], copy)
os.environ["TESTMON_DATAFILE"] = copy
data = TestmonData.for_local_run(os.getcwd(), system_packages=get_system_packages())
data.determine_stable()
print(
    f"testmon: packages changed: {data.system_packages_change}; {len(data.all_tests)} tests recorded, {len(data.unstable_test_names)} affected"
)
files = sorted(data.unstable_files)
print(f"testmon: files it finds changed ({len(files)}): {', '.join(files[:25])}")
