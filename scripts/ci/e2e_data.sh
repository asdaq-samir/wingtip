#!/usr/bin/env bash
# The browser suite's planner data made ready for the stack, the one recipe
# CI's shards (e2e.sh), a CI run's data on the Mac (scripts/dev/ci-data.sh)
# and the Mac's copy of CI's stack (scripts/dev/ci-stack.sh) share: the
# corridor's elevations seeded, the suite's overlay tiles in place of any
# packs' tiles, and the data folder open to the containers' users.
#   scripts/ci/e2e_data.sh <data/raw folder>
set -euo pipefail
cd "$(dirname "$0")/../.."
raw=${1:?the data/raw folder}
mkdir -p "$raw/packs/tiles" "$raw/gateway-cds"
[ -e "$raw/elevation_cache.csv" ] || cp apps/web/e2e/fixtures/elevation_cache.csv "$raw/"
rm -f "$raw"/packs/tiles/*.pmtiles
cp apps/web/e2e/fixtures/overlay-tiles/* "$raw/packs/tiles/"
# The folder data/raw is in: the services write beside it (the whole tree is
# mounted at /workspace).
chmod -R a+rwX "$(dirname "$raw")"
