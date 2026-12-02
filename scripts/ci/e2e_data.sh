#!/usr/bin/env bash
# The browser suite's planner data made ready for the stack, the one recipe
# CI's shards (e2e.sh), a CI run's data on the Mac (scripts/dev/ci-data.sh)
# and the Mac's copy of CI's stack (scripts/dev/ci-stack.sh) share: the
# suite's recorded ground heights and the ground under its routes in
# place, the suite's overlay tiles in place of any packs' tiles, and the
# data folder open to the containers' users.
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
# And the ground under the suite's routes, fetched where the warmed data
# lacks it, before the stack is closed (the weekly cache keeps it after):
# the USGS 3DEP tiles any of its points is read from and the terrain tiles
# an IFR floor reads (e2e/fixtures/dem-tiles.txt, terrain-tiles.txt). Each
# file whole (.part, then renamed); eight at a time.
fetch() { [ -s "$2" ] || { mkdir -p "$(dirname "$2")" && curl -sfL --retry 3 -o "$2.part" "$1" && mv "$2.part" "$2"; }; }
export -f fetch
{
  grep -v '^#' apps/web/e2e/fixtures/dem-tiles.txt | while read -r name; do
    echo "https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/1/TIFF/current/$name/USGS_1_$name.tif $raw/dem/USGS_1_$name.tif"
  done
  grep -v '^#' apps/web/e2e/fixtures/terrain-tiles.txt | while read -r tile; do
    echo "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/$tile.png $raw/terrain-tiles/$tile.png"
  done
} | xargs -P 8 -n 2 bash -c 'fetch "$0" "$1"'
# And the places near the suite's fields as the planner kept them from
# Overture Maps' release (wingtip.nearby; CDLA Permissive 2.0), recorded from
# the Mac's kept answers: read from disk where the bucket cannot be reached.
cp -R apps/web/e2e/fixtures/overture_places "$raw/"
rm -f "$raw"/packs/tiles/*.pmtiles
cp apps/web/e2e/fixtures/overlay-tiles/* "$raw/packs/tiles/"
# The folder data/raw is in: the services write beside it (the whole tree is
# mounted at /workspace).
chmod -R a+rwX "$(dirname "$raw")"
