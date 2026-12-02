#!/usr/bin/env bash
# The data/raw a CI run's browser suite ran on, fetched to the Mac, and the
# one live stack's planner and weather pointed at it for a repro and back.
# A run's shards restore the warmed data by its cache key (e2e-raw-v2-<ISO
# week>, read from a shard's log), and e2e-images pushes each key's as the
# image planner:<key> (scripts/ci/e2e_raw_image.sh): one gzipped layer,
# fetched with curl from GHCR (the package is public) and unpacked into
# ${CI_DATA_DIR:-~/wingtip-ci-data}/<key>/raw, once. Then CI's own
# touches (scripts/ci/e2e_data.sh), and compose.ci-data.yml
# beside it: the snapshot mounted over /workspace/data/raw in the planner
# and weather, with the CI stack's settings for them (no chart or FAA
# refresh, the recorded weather; infra/docker-compose.ci.yml). The live
# data (data/raw of the main checkout) is never written, nor data/labels
# or data/processed; no second stack is started. --newest fetches the
# data a run starting now restores (this ISO week's key, else the newest
# pushed before it, as the e2e-data action's restore-keys) and prints its
# folder, for scripts/dev/ci-stack.sh to run on.
#
#   scripts/dev/ci-data.sh <run-id>           fetch, and print how to point
#   scripts/dev/ci-data.sh <run-id> --live    point the live planner and weather at it
#   scripts/dev/ci-data.sh --back             put them back on the live data
#   scripts/dev/ci-data.sh --newest           fetch this week's, print its data/raw folder
set -euo pipefail
cd "$(dirname "$0")/../.."
repo=${GH_REPO:-asdaq-samir/wingtip}
image=$repo/planner
root=${CI_DATA_DIR:-$HOME/wingtip-ci-data}

# The live stack's planner, and the compose files and folder it was started
# with (compose's own labels), so the two services are recreated as they are.
live() {
  local labels
  labels=$(docker inspect wingtip-planner-1 --format '{{index .Config.Labels "com.docker.compose.project.config_files"}}|{{index .Config.Labels "com.docker.compose.project.working_dir"}}|{{.State.Running}}' 2> /dev/null) ||
    { echo "ci-data: the live stack is down; start it (go-live.sh --up) first: no second stack" >&2 && exit 1; }
  [ "${labels##*|}" = true ] || { echo "ci-data: the live planner is stopped; start the live stack first" >&2 && exit 1; }
  workdir=$(cut -d'|' -f2 <<< "$labels")
  files=()
  IFS=, read -ra all <<< "${labels%%|*}"
  for f in "${all[@]}"; do [[ "$f" == "$root"/* ]] || files+=(-f "$f"); done
}
recreate() { (cd "$workdir" && docker compose -p wingtip "${files[@]}" "$@" up -d --no-deps --no-build planner weather); }

if [ "${1:-}" = --back ]; then
  live
  recreate
  echo "ci-data: the live planner and weather are back on the live data"
  exit 0
fi
say() { echo "ci-data: $*" >&2; }
token() { curl -fsS "https://ghcr.io/token?scope=repository:$image:pull" | python3 -c 'import json, sys; print(json.load(sys.stdin)["token"])'; }

if [ "${1:-}" = --newest ]; then
  key=$(curl -fsS -H "Authorization: Bearer $(token)" "https://ghcr.io/v2/$image/tags/list?n=1000" | python3 -c 'import json, sys
week = "e2e-raw-v2-" + sys.argv[1]
keys = [t for t in json.load(sys.stdin)["tags"] if t.startswith("e2e-raw-v2-") and t <= week]
print(max(keys, default=""))' "$(date -u +%G-%V)")
  [ -n "$key" ] || { say "no e2e-raw-v2 data pushed to ghcr.io/$image (main's e2e-images pushes a week's)" && exit 1; }
else
  run=${1:?usage: ci-data.sh <run-id> [--live] | --back | --newest}
  key=$(scripts/dev/gh-api.sh "actions/runs/$run/jobs?per_page=100" | python3 -c 'import json, sys
jobs = [j for j in json.load(sys.stdin)["jobs"] if j["status"] == "completed" and (j["name"].startswith("e2e (") or j["name"] == "e2e-images")]
jobs.sort(key=lambda j: (j["conclusion"] != "failure", j["name"] == "e2e-images"))
for j in jobs[:3]: print(j["id"])' | while read -r job; do
  # A failed shard first; a log not yet kept is passed over.
  k=$(scripts/dev/gh-api.sh "actions/jobs/$job/logs" -L 2> /dev/null | sed -n 's/.*Cache restored from key: \(e2e-raw-[^ ]*\).*/\1/p' | head -1 || true)
  [ -z "$k" ] || { echo "$k" && break; }
done)
  [ -n "$key" ] || { say "run $run restored no e2e-raw cache (no browser shard ran, or its log has gone)" && exit 1; }
fi
dest=$root/$key
say "the planner data is $key"

if [ ! -f "$dest/.complete" ]; then
  token=$(token)
  manifest=$(curl -fsS -H "Authorization: Bearer $token" \
    -H 'Accept: application/vnd.oci.image.manifest.v1+json, application/vnd.oci.image.index.v1+json' \
    "https://ghcr.io/v2/$image/manifests/$key") ||
    { say "ghcr.io/$image:$key is not pushed (e2e-images pushes a week's key on its next run)" && exit 1; }
  layer=$(python3 -c 'import json, sys
m = json.load(sys.stdin)
print(m["layers"][0]["digest"], m["layers"][0]["size"])' <<< "$manifest")
  say "fetching $((${layer#* } / 1000000)) MB into $dest"
  rm -rf "$dest" && mkdir -p "$dest"
  curl -fsSL -H "Authorization: Bearer $token" "https://ghcr.io/v2/$image/blobs/${layer%% *}" | tar -xzf - -C "$dest"
  scripts/ci/e2e_data.sh "$dest/raw"
  touch "$dest/.complete"
fi
say "$(du -sh "$dest/raw" | cut -f1) in $dest/raw"
[ "${1:-}" != --newest ] || { echo "$dest/raw" && exit 0; }

# The override: the snapshot over data/raw, and the CI stack's settings
# for the two services (what infra/docker-compose.ci.yml adds to them).
here=$PWD
base=$(docker compose -p wingtip -f "$here/docker-compose.yml" config --format json 2> /dev/null)
ci=$(docker compose -p wingtip -f "$here/docker-compose.yml" -f "$here/infra/docker-compose.ci.yml" config --format json 2> /dev/null)
python3 -c 'import json, sys
base, ci, raw = json.loads(sys.argv[1]), json.loads(sys.argv[2]), sys.argv[3]
print("# Written by scripts/dev/ci-data.sh: the live planner and weather on CI data.")
print("services:")
for s in ("planner", "weather"):
    before = base["services"][s].get("environment", {})
    env = {k: v for k, v in ci["services"][s].get("environment", {}).items() if before.get(k) != v}
    print(f"  {s}:\n    volumes:\n      - {raw}:/workspace/data/raw\n    environment:")
    for k, v in sorted(env.items()):
        print(f"      {k}: {json.dumps(v)}")' "$base" "$ci" "$dest/raw" > "$dest/compose.ci-data.yml"

if [ "${2:-}" = --live ]; then
  live
  recreate -f "$dest/compose.ci-data.yml"
  echo "ci-data: the live planner and weather now read $dest/raw; scripts/dev/ci-data.sh --back puts them back"
else
  echo "ci-data: scripts/dev/ci-data.sh $run --live points the live planner and weather at it (the live stack up);"
  echo "         scripts/dev/ci-data.sh --back puts them back. The override: $dest/compose.ci-data.yml"
fi
