#!/usr/bin/env bash
# The browser suite's planner data made ready for the stack, the one recipe
# CI's shards (e2e.sh), a CI run's data on the Mac (scripts/dev/ci-data.sh)
# and the Mac's copy of CI's stack (scripts/dev/ci-stack.sh) share: the
# suite's recorded ground heights and IFR terrain tiles seeded, the suite's
# overlay tiles in place of any packs' tiles, and the data folder open to
# the containers' users.
#   scripts/ci/e2e_data.sh <data/raw folder>
set -euo pipefail
cd "$(dirname "$0")/../.."
raw=${1:?the data/raw folder}
mkdir -p "$raw/packs/tiles" "$raw/gateway-cds"
# The suite's recorded heights joined to whatever the warmed cache holds,
# each line once: the closed stack asks the USGS nothing (docs/CI.md).
fixture=apps/web/e2e/fixtures/elevation_cache.csv
if [ -e "$raw/elevation_cache.csv" ]; then
  awk '!seen[$0]++' "$raw/elevation_cache.csv" <(grep -v '^#' "$fixture") > "$raw/elevation_cache.csv.new"
  mv "$raw/elevation_cache.csv.new" "$raw/elevation_cache.csv"
else
  grep -v '^#' "$fixture" > "$raw/elevation_cache.csv"
fi
# And the terrain tiles an IFR route's floor reads (wingtip.ifr), as recorded.
mkdir -p "$raw/terrain-tiles"
cp -R apps/web/e2e/fixtures/terrain-tiles/. "$raw/terrain-tiles/"
rm -f "$raw"/packs/tiles/*.pmtiles
cp apps/web/e2e/fixtures/overlay-tiles/* "$raw/packs/tiles/"
# The folder data/raw is in: the services write beside it (the whole tree is
# mounted at /workspace).
chmod -R a+rwX "$(dirname "$raw")"
