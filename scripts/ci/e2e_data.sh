#!/usr/bin/env bash
# The browser suite's planner data made ready for the stack, the one recipe
# CI's shards (e2e.sh), a CI run's data on the Mac (scripts/dev/ci-data.sh)
# and the Mac's copy of CI's stack (scripts/dev/ci-stack.sh) share: the
# suite's recorded ground heights and the ground under its routes in
# place, the suite's overlay tiles in place of any packs' tiles, and the
# data folder open to the containers' users.
#   scripts/ci/e2e_data.sh [--fetch] <data/raw folder>
set -euo pipefail
cd "$(dirname "$0")/../.."
fetch=0
[ "${1:-}" != --fetch ] || { fetch=1 && shift; }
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
# And the ground under the suite's routes: the USGS 3DEP tiles any of its
# points is read from and the terrain tiles an IFR floor reads
# (e2e/fixtures/dem-tiles.txt, terrain-tiles.txt). Fetched only by the job
# that warms the data (--fetch: e2e-images, whose cache the shards
# restore), each file whole, eight at a time; a shard never fetches, so a
# download is no shard's flake, and fails here, naming the gap, where its
# restored data lacks one.
ground() {
  grep -v '^#' apps/web/e2e/fixtures/dem-tiles.txt | while read -r name; do
    echo "https://prd-tnm.s3.amazonaws.com/StagedProducts/Elevation/1/TIFF/current/$name/USGS_1_$name.tif $raw/dem/USGS_1_$name.tif"
  done
  grep -v '^#' apps/web/e2e/fixtures/terrain-tiles.txt | while read -r tile; do
    echo "https://s3.amazonaws.com/elevation-tiles-prod/terrarium/$tile.png $raw/terrain-tiles/$tile.png"
  done
}
if [ "$fetch" = 1 ]; then
  get() { [ -s "$2" ] || { mkdir -p "$(dirname "$2")" && curl -sfL --retry 3 -o "$2.part" "$1" && mv "$2.part" "$2"; }; }
  export -f get
  ground | xargs -P 8 -n 2 bash -c 'get "$0" "$1"'
fi
missing=$(ground | while read -r _ file; do [ -s "$file" ] || echo "$file"; done)
if [ -n "$missing" ]; then
  echo "::error::$(wc -l <<< "$missing" | tr -d ' ') of the ground files dem-tiles.txt and terrain-tiles.txt list are not in the restored data/raw (the first, ${missing%%$'\n'*}): its warmed data predates the lists. e2e-images warms it (main's push, or a dispatch of ci.yml); a shard does not fetch."
  exit 1
fi
# And the places near the suite's fields as the planner kept them from
# Overture Maps' release (wingtip.nearby; CDLA Permissive 2.0), recorded from
# the Mac's kept answers: read from disk where the bucket cannot be reached.
cp -R apps/web/e2e/fixtures/overture_places "$raw/"
rm -f "$raw"/packs/tiles/*.pmtiles
cp apps/web/e2e/fixtures/overlay-tiles/* "$raw/packs/tiles/"
# The folder data/raw is in: the services write beside it (the whole tree is
# mounted at /workspace).
chmod -R a+rwX "$(dirname "$raw")"
