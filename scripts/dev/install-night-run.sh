#!/usr/bin/env bash
# Installs (or with --remove takes out) the LaunchAgent that asks for the
# night's full CI run at 03:00 (night-run.sh), as install-swap-watch.sh does
# the swap watcher's.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
label=app.wingtipmaps.night-run
bin=$HOME/.local/bin/wingtip-night-run
plist=$HOME/Library/LaunchAgents/$label.plist
launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
if [ "${1:-}" = "--remove" ]; then rm -f "$plist" "$bin"; echo "night run removed"; exit 0; fi
mkdir -p "$(dirname "$bin")" "$(dirname "$plist")"
install -m 755 "$here/night-run.sh" "$bin"
sed -e "s|__SCRIPT__|$bin|" -e "s|__HOME__|$HOME|g" "$here/launchd/$label.plist" >"$plist"
launchctl bootstrap "gui/$(id -u)" "$plist"
echo "night run installed: $bin, 03:00 daily (log ~/Library/Logs/wingtip-night-run.log)"
