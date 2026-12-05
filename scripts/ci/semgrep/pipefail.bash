#!/usr/bin/env bash
# Semgrep's own test of pipefail.yml (`semgrep --test scripts/ci/semgrep`).
set -euo pipefail
# ruleid: pipefail-early-reader
x=$(find . | head -1)
# ruleid: pipefail-early-reader
if git diff | grep -q a; then :; fi
# ruleid: pipefail-early-reader
n=$(git log | grep -m1 commit)
# ruleid: pipefail-early-reader
git ls-files |
  head -n 3
# ok: pipefail-early-reader
y=$(find . | sed -n 1p)
# ok: pipefail-early-reader
z=$(ls | head -1 || true)
# ok: pipefail-early-reader
w=$(ls | head -1) # pipefail-safe: ls has written all of it by then
# a comment: x | head -1
# ok: pipefail-early-reader
if grep -q a < <(git diff); then :; fi
echo "$x $y $z $w $n"
