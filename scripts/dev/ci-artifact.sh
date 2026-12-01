#!/usr/bin/env bash
# One artifact of a CI run, downloaded (and unzipped) on the Mac, for the
# repro scripts (repro-ios.sh, repro-android.sh): prints the folder it is
# in, ${CI_REPRO_DIR:-$TMPDIR/wingtip-ci-repro}/<run>/<name>, fetched once
# (macOS clears $TMPDIR of files untouched for three days, so nothing piles up).
# Through gh-api.sh (the owner's git login; the token never printed).
# A red job's artifacts are kept 30 days, the iOS products 14 (ci.yml's retention-days).
#
#   scripts/dev/ci-artifact.sh <run-id> <artifact name>
#   scripts/dev/ci-artifact.sh <run-id> --names     the run's artifacts
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
api=${GH_API:-$here/gh-api.sh}
run=${1:?usage: ci-artifact.sh <run-id> <artifact name>|--names}
name=${2:?usage: ci-artifact.sh <run-id> <artifact name>|--names}
[[ "$run" =~ ^[0-9]+$ ]] || { echo "ci-artifact: a run id is a number: $run" >&2 && exit 64; }

list=$("$api" "actions/runs/$run/artifacts?per_page=100")
if [ "$name" = --names ]; then
  python3 -c 'import json, sys
for a in json.load(sys.stdin)["artifacts"]:
    print("%-24s %8.1f MB  %s" % (a["name"], a["size_in_bytes"] / 1e6, "expired" if a["expired"] else "until " + a["expires_at"]))' <<< "$list"
  exit 0
fi
id=$(python3 -c 'import json, sys
for a in json.load(sys.stdin)["artifacts"]:
    if a["name"] == sys.argv[1] and not a["expired"]:
        print(a["id"]); break' "$name" <<< "$list")
[ -n "$id" ] || {
  echo "ci-artifact: run $run has no artifact \"$name\" (expired, or the job passed); it has:" >&2
  "$0" "$run" --names >&2
  exit 1
}
dir=${CI_REPRO_DIR:-${TMPDIR:-/tmp}/wingtip-ci-repro}/$run/$name
if [ ! -f "$dir/.complete" ]; then
  rm -rf "$dir" && mkdir -p "$dir"
  echo "ci-artifact: downloading $name ($id) of run $run" >&2
  "$api" "actions/artifacts/$id/zip" -L -o "$dir.zip"
  # An artifact uploaded as one file (archive: false, ci.yml's
  # ios-products.tgz) comes as that file, not a zip: kept under its name.
  if [ "$(head -c 2 "$dir.zip")" = PK ]; then
    unzip -q "$dir.zip" -d "$dir" && rm "$dir.zip"
  else
    mv "$dir.zip" "$dir/$name"
  fi
  touch "$dir/.complete"
fi
echo "$dir"
