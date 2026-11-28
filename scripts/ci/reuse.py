#!/usr/bin/env python3
"""The result cache (decision 0067): a test job whose input hash matches one that
was green before is not run again ("reused green result").

The hash of a job is its CI filter's paths in scripts/areas.yml, plus the
`global` ones (and engine/ for the Python suites, which run on its wheel), each
tracked file's blob id and name. A green job's marker is an Actions cache entry
`green-<job>-<hash>`, saved by ci.yml's `mark-green` job and looked up here
through the cache list, as the pull request's own ref or main (what a cache may
be read from). Used by plan.py; `python3 reuse.py <job>...` prints the keys.
"""

import hashlib
import json
import os
import subprocess
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), ".."))
from areas import filters, glob_regex, load  # noqa: E402

JOBS = ("test-web", "test-engine", "test-gateway", *(f"test-{s}" for s in ("planner", "wingtip", "jobs", "ingest", "weather", "xplane")))
ENGINE_USERS = JOBS[3:]


def keys(jobs=JOBS):
    named = filters(load())
    files = subprocess.run(["git", "ls-files", "-s"], capture_output=True, text=True, check=True).stdout.splitlines()
    entries = [(line.split(maxsplit=3)[3], line.split()[1]) for line in files]
    out = {}
    for job in jobs:
        globs = [*named[job], *named["global"], *(["engine/**"] if job in ENGINE_USERS else [])]
        regexes = [glob_regex(g) for g in globs]
        digest = hashlib.sha256()
        for path, blob in entries:
            if any(r.match(path) for r in regexes):
                digest.update(f"{blob} {path}\n".encode())
        out[job] = f"green-v1-{job}-{digest.hexdigest()[:32]}"
    return out


def green(key):
    """True when a green marker with this key is readable from this run."""
    ref = os.environ.get("GITHUB_REF", "")
    repo = os.environ.get("GITHUB_REPOSITORY")
    if not repo:  # off CI (the pre-push preflight): nothing is reused, every suite runs
        return False
    api = f"repos/{repo}/actions/caches?key={key}&per_page=20"
    found = subprocess.run(
        ["gh", "api", api, "--jq", ".actions_caches[] | select(.key == \"" + key + "\") | .ref"], capture_output=True, text=True
    )
    return found.returncode == 0 and any(r in (ref, "refs/heads/main") for r in found.stdout.split())


if __name__ == "__main__":
    print(json.dumps(keys(tuple(sys.argv[1:]) or JOBS), indent=1))
