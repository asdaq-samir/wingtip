#!/usr/bin/env bash
# The browser specs (apps/web/e2e): the specs the change reaches, the three
# images this commit runs, the page, the stack up and the planner warm,
# then the specs. The specs are apps/web/scripts/reached-specs.mjs's, which
# follows a changed source file through the import graph to the specs that
# draw it, and the @smoke set when the suite's own machinery changed; BASE
# empty, every spec. PLAN=1 only works them out, for ci.yml's e2e-plan:
# `groups=`, the shards by wall time (e2e_groups.py, about a spec each, at
# most 16), and `page=`, the page's key. SPECS (a shard's) and PAGE (the
# plan's key) are then used as given. Each image is pulled by its key
# (.github/e2e-keys.sh), which main's push builds (e2e_images.sh), and
# built here only when no commit has pushed that key; the page is built
# once per key. The pulls, the page and the stack start side by side, and
# the gateway's class-data archive is kept in data/raw (CI's cache) so the
# next start reads it. IOS_AUDIT=1 adds every iPhone and iPad size. Needs
# PLAYWRIGHT_IMAGE; REGISTRY to pull.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
PW=${PLAYWRIGHT_IMAGE:?the image ci.yml names}
compose() { docker compose -f docker-compose.yml -f infra/docker-compose.ci.yml "$@"; }
web_packages() { [ -d apps/web/node_modules ] || (cd apps/web && npm ci --no-audit --no-fund >&2); }

specs=${SPECS:-}
if [ -z "$specs" ] && [ -n "$BASE" ]; then
  web_packages # the selection runs depcruise
  specs=$(changed | (cd apps/web && node scripts/reached-specs.mjs))
  if touches '^(scripts/ci/e2e|\.github/(ci-images\.hcl|e2e-keys\.sh|workflows/ci\.yml)|infra/docker-compose\.ci\.yml|docker-compose\.yml)'; then
    specs="$specs $(cd apps/web && grep -rlE "[\"']@smoke[\"']" --include='*.spec.ts' e2e | sort)"
  fi
  specs=$(tr ' ' '\n' <<< "$specs" | sort -u | xargs)
fi
keys=$(bash .github/e2e-keys.sh)
PAGE=${PAGE:-$(awk '$1 == "page" { print $2 }' <<< "$keys")}
if [ -n "${PLAN:-}" ]; then
  if [ -n "$BASE" ] && [ -z "$specs" ]; then groups='[]'; else groups=$(python3 scripts/ci/e2e_groups.py 16 <<< "$specs"); fi
  echo "groups=$groups"
  echo "page=$PAGE"
  exit 0
fi
[ -n "$specs" ] || [ -z "$BASE" ] || { echo "e2e: the change reaches no spec" && exit 0; }

mkdir -p data/raw/packs/tiles data/raw/gateway-cds apps/web/dist
[ -e data/raw/elevation_cache.csv ] || cp apps/web/e2e/fixtures/elevation_cache.csv data/raw/
rm -f data/raw/packs/tiles/*.pmtiles
cp apps/web/e2e/fixtures/overlay-tiles/* data/raw/packs/tiles/
chmod -R a+rwX data

# Started at once, waited for below: the browsers' image, each service's
# image by its key (a miss is built), and the page.
start=$SECONDS
pids=()
docker pull -q "$PW" > /dev/null &
pids+=($!)
pulls=()
while read -r name key; do
  [ "$name" != page ] || continue
  # shellcheck disable=SC2015  # a failed pull is a miss, built below
  { [ -n "${REGISTRY:-}" ] && docker pull -q "$REGISTRY/$name:e2e-$key" > /dev/null 2>&1 &&
    docker tag "$REGISTRY/$name:e2e-$key" "wingtip-$name:ci"; } &
  pulls+=("$!:$name")
done <<< "$keys"
# The page, unless dist already holds this key's (CI's cache, or the last run here).
if [ "$(cat apps/web/dist/.page-key 2> /dev/null)" != "$PAGE" ]; then
  web_packages
  { run_in apps/web npx vite build && echo "$PAGE" > apps/web/dist/.page-key; } &
  pids+=($!)
fi
missing=()
for p in "${pulls[@]}"; do wait "${p%%:*}" || missing+=("${p#*:}"); done
echo "e2e: images pulled in $((SECONDS - start)) s${missing[*]:+, building ${missing[*]}}"
[ ${#missing[@]} = 0 ] || run docker buildx bake -f .github/ci-images.hcl "${missing[@]}" --load
# Stopped at the end, on CI, so the JVM writes its class-data archive.
[ -z "${GITHUB_ACTIONS:-}" ] || trap 'compose stop -t 20 gateway > /dev/null 2>&1 || true' EXIT
run compose up -d --no-build --wait db mailpit gateway planner weather
echo "e2e: stack healthy at $((SECONDS - start)) s"
for p in "${pids[@]}"; do wait "$p"; done
for _ in $(seq 240); do
  if curl -sf -o /dev/null http://localhost:8080/app/plan; then break; fi
  sleep 1
done
for _ in $(seq 900); do
  if curl -sf http://localhost:8084/ | grep -q '"warm":true'; then break; fi
  sleep 1
done
curl -sf http://localhost:8084/ | grep -q '"warm":true' || { echo "::error::the planner never reported itself warm" && compose logs --tail 80 planner && exit 1; }
echo "e2e: planner warm at $((SECONDS - start)) s; $(compose logs gateway 2> /dev/null | grep -om1 'Started [A-Za-z]* in [0-9.]* seconds' || true)"
# shellcheck disable=SC2086  # the specs are a word list
run docker run --rm --network host -e CI=1 -e IOS_AUDIT -v "$PWD/apps/web:/w" -w /w "$PW" \
  npx playwright test $specs --reporter=list,github
