#!/usr/bin/env bash
# gh-api.sh <curl args after the URL path>: GitHub's API as the owner's git login,
# the token from `git credential fill` and never printed (not in argv either).
set -euo pipefail
repo=${GH_REPO:-asdaq-samir/wingtip}
token=$(printf 'protocol=https\nhost=github.com\n\n' | git credential fill | sed -n 's/^password=//p')
path=$1; shift
printf 'header = "Authorization: Bearer %s"\n' "$token" |
  curl -fsS -K - -H 'Accept: application/vnd.github+json' "$@" "https://api.github.com/repos/$repo/$path"
