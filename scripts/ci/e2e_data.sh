#!/usr/bin/env bash
# The browser suite's planner data made ready for the stack, the one recipe
# CI's shards (e2e.sh), a CI run's data on the Mac (scripts/dev/ci-data.sh)
# and the Mac's copy of CI's stack (scripts/dev/ci-stack.sh) share: the
# suite's recorded ground heights and IFR terrain tiles in place, the suite's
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
# And the terrain tiles an IFR floor on the suite's routes reads (wingtip.ifr),
# fetched where the warmed data lacks them, before the stack is closed; the
# weekly cache keeps them after.
grep -v '^#' apps/web/e2e/fixtures/terrain-tiles.txt | while read -r tile; do
  [ -s "$raw/terrain-tiles/$tile.png" ] && continue
  mkdir -p "$(dirname "$raw/terrain-tiles/$tile")"
  curl -sfL --retry 3 -o "$raw/terrain-tiles/$tile.png.part" "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/$tile.png"
  mv "$raw/terrain-tiles/$tile.png.part" "$raw/terrain-tiles/$tile.png"
done
rm -f "$raw"/packs/tiles/*.pmtiles
cp apps/web/e2e/fixtures/overlay-tiles/* "$raw/packs/tiles/"
# The folder data/raw is in: the services write beside it (the whole tree is
# mounted at /workspace).
chmod -R a+rwX "$(dirname "$raw")"
