#!/usr/bin/env bash
# The browser specs (apps/web/e2e): the three images this commit runs, built
# by bake on main's registry cache (.github/ci-images.hcl), the page, the
# stack up and the planner warm, then the specs the change reaches. Those
# are apps/web/scripts/reached-specs.mjs's, which follows a changed source
# file through the import graph to the specs that draw it, where
# Playwright's own --only-changed follows only the specs' imports; BASE
# empty, every spec. SHARD (i/n) splits the night's run; IOS_AUDIT=1 adds
# every iPhone and iPad size. Needs PLAYWRIGHT_IMAGE and REGISTRY.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
PW=${PLAYWRIGHT_IMAGE:?the image ci.yml names}
compose() { docker compose -f docker-compose.yml -f infra/docker-compose.ci.yml "$@"; }

specs=
# The selection runs depcruise, so the web's packages come first (a cache miss installs).
if [ -z "${DRY_RUN:-}" ] && [ ! -d apps/web/node_modules ]; then (cd apps/web && npm ci --no-audit --no-fund); fi
if [ -n "$BASE" ]; then
  if command -v node > /dev/null; then
    specs=$(changed | (cd apps/web && node scripts/reached-specs.mjs))
  else
    specs="(the specs reached-specs.mjs finds)"
  fi
  [ -n "$specs" ] || { echo "e2e: the change reaches no spec" && exit 0; }
fi

if [ -z "${DRY_RUN:-}" ]; then
  mkdir -p data/raw/packs/tiles apps/web/dist
  [ -e data/raw/elevation_cache.csv ] || cp apps/web/e2e/fixtures/elevation_cache.csv data/raw/
  rm -f data/raw/packs/tiles/*.pmtiles
  cp apps/web/e2e/fixtures/overlay-tiles/* data/raw/packs/tiles/
  chmod -R a+rwX data
fi
[ -d apps/web/node_modules ] || run_in apps/web npm ci --no-audit --no-fund
run docker buildx bake -f .github/ci-images.hcl ci --load
run_in apps/web npx vite build
run compose up -d --no-build --wait db mailpit gateway planner weather
if [ -z "${DRY_RUN:-}" ]; then
  for _ in $(seq 240); do
    if curl -sf -o /dev/null http://localhost:8080/app/plan; then break; fi
    sleep 1
  done
  for _ in $(seq 900); do
    if curl -sf http://localhost:8084/ | grep -q '"warm":true'; then break; fi
    sleep 1
  done
  curl -sf http://localhost:8084/ | grep -q '"warm":true' || { echo "::error::the planner never reported itself warm" && compose logs --tail 80 planner && exit 1; }
fi
# shellcheck disable=SC2086  # the specs are a word list
run docker run --rm --network host -e CI=1 -e IOS_AUDIT -v "$PWD/apps/web:/w" -w /w "$PW" \
  npx playwright test $specs ${SHARD:+--shard="$SHARD" --pass-with-no-tests} --reporter=list,github
