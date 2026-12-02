#!/usr/bin/env bash
# Playwright's image, at the version of @playwright/test that
# apps/web/package.json pins, its one home: the browsers in the image are
# the ones that release drives. CI's browser jobs and the Mac's scripts
# (branch-specs.sh, ci-stack.sh, sim-flight.sh, repro.sh) run it.
set -euo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
version=$(sed -nE 's/^ *"@playwright\/test": *"([^"]+)".*/\1/p' "$here/apps/web/package.json")
echo "mcr.microsoft.com/playwright:v${version:?no @playwright/test in apps/web/package.json}-noble"
