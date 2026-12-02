#!/usr/bin/env bash
# The night's full CI run on main, asked for by the Mac mini at 03:00
# Central (09:00 UTC; its LaunchAgent, install-night-run.sh): GitHub's own
# schedule started it hours late (17:52 for 09:17 on 2026-11-29). Every
# test of every area (`full`). One write, with the owner's GitHub login from
# git's keychain, never printed.
set -euo pipefail
log=$HOME/Library/Logs/wingtip-night-run.log
token=$(printf 'protocol=https\nhost=github.com\n\n' | git credential fill | sed -n 's/^password=//p')
[ -n "$token" ] || { echo "$(date -u +%FT%TZ) no GitHub login in git's keychain" >>"$log"; exit 1; }
# GitHub's own schedule (ci.yml, 08:47 UTC) comes first; this asks only
# when no scheduled run of today's has started (the plain runs list: the
# filtered ones lag by minutes).
today=$(date -u +%F)
started=$(curl -s -K - 'https://api.github.com/repos/asdaq-samir/wingtip/actions/workflows/ci.yml/runs?per_page=30' <<<"header = \"Authorization: Bearer $token\"" |
  python3 -c "import json,sys; print(sum(r['event'] == 'schedule' and r['created_at'].startswith('$today') for r in json.loads(sys.stdin.read(), strict=False).get('workflow_runs', [])))")
if [ "${started:-0}" -gt 0 ]; then
  echo "$(date -u +%FT%TZ) night run already started by GitHub's schedule" >>"$log"
  exit 0
fi
code=$(curl -s -o /dev/null -w '%{http_code}' -X POST -K - \
  -H 'Accept: application/vnd.github+json' \
  -d '{"ref":"main","inputs":{"full":true}}' \
  https://api.github.com/repos/asdaq-samir/wingtip/actions/workflows/ci.yml/dispatches <<<"header = \"Authorization: Bearer $token\"")
echo "$(date -u +%FT%TZ) night run asked: HTTP $code" >>"$log"
[ "$code" = 204 ]
