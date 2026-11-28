#!/usr/bin/env bash
# The browser specs (apps/web/e2e): the specs the change reaches, the three
# images this commit runs, the page, the stack up and the planner warm,
# then the specs. The specs are apps/web/scripts/reached-specs.mjs's, which
# follows a changed source file through the import graph to the specs that
# draw it; BASE empty, every spec. SPECS names them instead (ci.yml's
# e2e-plan job works them out once for every shard), and PLAN=1 only works
# them out: it prints `specs=` and `shards=` (one shard for each six specs,
# at most 16; the night 16) and stops. Each image is pulled by its key
# (.github/e2e-keys.sh), which main's push builds (e2e_images.sh), and
# built here only when no commit has pushed that key yet; the page is built
# once per key too. The pulls, the page and the stack start side by side.
# SHARD (i/n) splits the run; IOS_AUDIT=1 adds every iPhone and iPad size.
# Needs PLAYWRIGHT_IMAGE; REGISTRY to pull.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
PW=${PLAYWRIGHT_IMAGE:?the image ci.yml names}
compose() { docker compose -f docker-compose.yml -f infra/docker-compose.ci.yml "$@"; }

specs=${SPECS:-}
if [ -z "$specs" ] && [ -n "$BASE" ]; then
  # The selection runs depcruise, so the web's packages come first (a cache miss installs).
  if [ -z "${DRY_RUN:-}" ] && [ ! -d apps/web/node_modules ]; then (cd apps/web && npm ci --no-audit --no-fund); fi
  if command -v node > /dev/null; then
    specs=$(changed | (cd apps/web && node scripts/reached-specs.mjs))
  else
    specs="(the specs reached-specs.mjs finds)"
  fi
fi
if [ -n "${PLAN:-}" ]; then
  n=$(wc -w <<< "$specs" | tr -d " ")
  if [ -z "$BASE" ]; then shards=16; elif [ "$n" = 0 ]; then shards=0; else shards=$(((n + 5) / 6)); fi
  [ "$shards" -le 16 ] || shards=16
  echo "specs=$specs"
  echo "shards=$(jq -nc --argjson n "$shards" '[range(1; $n + 1) | "\(.)/\($n)"]')"
  exit 0
fi
[ -n "$specs" ] || [ -z "$BASE" ] || { echo "e2e: the change reaches no spec" && exit 0; }

if [ -z "${DRY_RUN:-}" ]; then
  mkdir -p data/raw/packs/tiles apps/web/dist
  [ -e data/raw/elevation_cache.csv ] || cp apps/web/e2e/fixtures/elevation_cache.csv data/raw/
  rm -f data/raw/packs/tiles/*.pmtiles
  cp apps/web/e2e/fixtures/overlay-tiles/* data/raw/packs/tiles/
  chmod -R a+rwX data
fi

# Started at once, waited for below: the browsers' image, each service's
# image by its key (a miss is built), and the page.
pids=()
run docker pull -q "$PW" > /dev/null &
pids+=($!)
keys=$(bash .github/e2e-keys.sh)
page=$(awk '$1 == "page" { print $2 }' <<< "$keys")
pulls=()
while read -r name key; do
  [ "$name" != page ] || continue
  # shellcheck disable=SC2015  # a failed pull is a miss, built below
  { [ -n "${REGISTRY:-}" ] && [ -z "${DRY_RUN:-}" ] && docker pull -q "$REGISTRY/$name:e2e-$key" > /dev/null 2>&1 &&
    docker tag "$REGISTRY/$name:e2e-$key" "wingtip-$name:ci"; } &
  pulls+=("$!:$name")
done <<< "$keys"
# The page, unless dist already holds this key's (CI's cache, or the last run here).
if [ "$(cat apps/web/dist/.page-key 2> /dev/null)" != "$page" ]; then
  [ -d apps/web/node_modules ] || run_in apps/web npm ci --no-audit --no-fund
  { run_in apps/web npx vite build && { [ -n "${DRY_RUN:-}" ] || echo "$page" > apps/web/dist/.page-key; }; } &
  pids+=($!)
fi
missing=()
for p in "${pulls[@]}"; do wait "${p%%:*}" || missing+=("${p#*:}"); done
[ ${#missing[@]} = 0 ] || run docker buildx bake -f .github/ci-images.hcl "${missing[@]}" --load
run compose up -d --no-build --wait db mailpit gateway planner weather
for p in "${pids[@]}"; do wait "$p"; done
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
