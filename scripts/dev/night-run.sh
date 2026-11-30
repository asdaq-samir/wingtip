#!/usr/bin/env bash
# The night's full CI run on main, asked for by the Mac mini at 03:00
# Central (09:00 UTC; its LaunchAgent, install-night-run.sh): GitHub's own
# schedule started it hours late (17:52 for 09:17 on 2026-11-29). With reach:
# only what changed since the last green night, everything on a Sunday or
# when CI changed (scripts/ci/night_base.sh). One write,
# with the owner's GitHub login from git's keychain, never printed.
set -euo pipefail
log=$HOME/Library/Logs/wingtip-night-run.log
token=$(printf 'protocol=https\nhost=github.com\n\n' | git credential fill | sed -n 's/^password=//p')
[ -n "$token" ] || { echo "$(date -u +%FT%TZ) no GitHub login in git's keychain" >>"$log"; exit 1; }
code=$(curl -s -o /dev/null -w '%{http_code}' -X POST -K - \
  -H 'Accept: application/vnd.github+json' \
  -d '{"ref":"main","inputs":{"full":true,"reach":true}}' \
  https://api.github.com/repos/asdaq-samir/wingtip/actions/workflows/ci.yml/dispatches <<<"header = \"Authorization: Bearer $token\"")
echo "$(date -u +%FT%TZ) night run asked: HTTP $code" >>"$log"
[ "$code" = 204 ]
