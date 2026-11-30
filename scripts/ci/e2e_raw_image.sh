#!/usr/bin/env bash
# The browser suite's warmed data/raw (e2e-images, its cache KEY) pushed
# as `planner:<KEY>`, once per key, for scripts/dev/ci-data.sh to fetch a
# run's data to the Mac: GitHub's cache has no download, and the planner's
# package is public. One layer, the folder at /raw, gzipped (not zstd as
# the suite's images are) so curl and the Mac's tar unpack it without
# Docker; no attestation, so the tag is the one image. About 750 MB, a
# minute of the job once a week. Needs REGISTRY and a login with
# packages: write.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
: "${REGISTRY:?ghcr.io/<owner>/<repo>}" "${KEY:?the data/raw cache key}"
ref=$REGISTRY/planner:$KEY
if docker buildx imagetools inspect "$ref" > /dev/null 2>&1; then
  echo "e2e_raw_image: $ref is pushed already"
  exit 0
fi
[ -d data/raw ] || { echo "e2e_raw_image: no data/raw" >&2 && exit 1; }
# What the stack's containers wrote is theirs: readable by the build too.
[ -z "${GITHUB_ACTIONS:-}" ] || sudo chmod -R a+rX data/raw
echo "e2e_raw_image: data/raw is $(du -sh data/raw | cut -f1)"
printf 'FROM scratch\nCOPY . /raw\n' |
  run docker buildx build -f - --provenance=false --sbom=false \
    --output "type=registry,name=$ref,compression=gzip,force-compression=true,oci-mediatypes=true" data/raw
