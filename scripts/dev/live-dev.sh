#!/usr/bin/env bash
# The live stack in dev mode (go-live.sh --dev; docs/LOCAL-DEV.md, "Going
# live for the owner"): docker-compose.dev.yml over the stack, so every
# service runs this tree's source and reloads it on a change, and a move
# of the tree to another commit costs no image build unless one is due.
# Run from go-live.sh once the tree is on its commit, or alone.
#
#   scripts/dev/live-dev.sh [compose project]   (default wingtip)
#
# An image is built again only where the files it is made of changed
# since the commit its images were last made for (.live/images): a
# Dockerfile, a requirements file, the gateway's Java. The page's packages
# are installed again only when package-lock.json changed. The engine is
# live-engine.sh's (nothing where it is this engine already). The rest is
# the reloaders': Vite's hot reload, uvicorn's --reload, reload.py.
set -euo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
project=${1:-wingtip}
PATH=$PATH:$HOME/.docker/bin:/Applications/Docker.app/Contents/Resources/bin
cd "$here"
# LIVE_COMPOSE_EXTRA adds a file of its own, as a scratch stack's ports.
export COMPOSE_FILE=docker-compose.yml${LIVE_COMPOSE_EXTRA:+:$LIVE_COMPOSE_EXTRA}:docker-compose.dev.yml
[ -f docker-compose.override.yml ] && COMPOSE_FILE=$COMPOSE_FILE:docker-compose.override.yml
dc() { docker compose -p "$project" "$@"; }
mkdir -p .live

images=""
engine=0
built=$(cat .live/images 2>/dev/null || true)
if [ -n "$built" ] && git cat-file -e "$built^{commit}" 2>/dev/null; then
  for f in $(git diff --name-only "$built" HEAD); do
    case $f in
      services/Dockerfile.base | services/planner/requirements-wingtip*) images="$images planner ingest weather" ;;
      services/planner/Dockerfile | services/planner/requirements*) images="$images planner" ;;
      services/ingest/Dockerfile | services/ingest/requirements*) images="$images ingest" ;;
      services/weather/Dockerfile | services/weather/requirements*) images="$images weather" ;;
      services/gateway/Dockerfile | services/gateway/pom.xml | services/gateway/.mvn/* | services/gateway/src/main/*) images="$images gateway" ;;
      infra/dev-services/*) images="$images dev-services" ;;
      engine/*) engine=1 ;;
    esac
  done
else
  # Not known what they were made for: each once, from the build cache.
  # The base is then built from this engine, so none of live-engine.sh's.
  images="planner ingest weather gateway dev-services"
  rm -rf .live/engine
fi
# shellcheck disable=SC2086  # the images are a word list
images=$(printf '%s\n' $images | sort -u | xargs)
if [ -n "$images" ]; then
  echo "live-dev: building $images"
  # shellcheck disable=SC2086  # the images are a word list
  scripts/dev/one-at-a-time.sh "live-dev: images" docker compose -p "$project" build -q $images
fi

lock=$(shasum -a 256 apps/web/package-lock.json | cut -c1-16)
if [ "$(cat apps/web/node_modules/.wingtip-lock 2>/dev/null)" != "$lock" ]; then
  echo "live-dev: package-lock.json changed; npm ci"
  dc stop web-dev >/dev/null 2>&1 || true
  dc run --rm --no-deps --entrypoint sh web-dev -c "npm ci --no-audit --no-fund >/dev/null && echo $lock > node_modules/.wingtip-lock"
fi

# The gateway first: a production one holds the HTTPS port the dev server
# takes. Then the rest; compose recreates only what changed.
dc up -d --remove-orphans gateway
dc up -d --remove-orphans
# A service whose image was just built, started again on it: `up` alone
# kept the old container (Compose 5.6, 2026-11-29).
# shellcheck disable=SC2086  # the images are a word list
if [ -n "$images" ]; then dc up -d --no-deps --force-recreate $images; fi
dc stop web-build >/dev/null 2>&1 || true
# The engine's extension, where the images' is older than this tree's.
if [ "$engine" = 1 ] || [ -d .live/engine ]; then scripts/dev/live-engine.sh "$project"; fi
for _ in $(seq 1 60); do
  health=$(dc ps --format '{{.Health}}' 2>/dev/null || true)
  case $health in *starting*) sleep 5 ;; *) break ;; esac
done
git rev-parse HEAD > .live/images
echo "live-dev: $(git log --oneline -1 | cut -c1-60) live, reloading on each change"
