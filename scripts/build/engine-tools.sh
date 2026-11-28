#!/usr/bin/env bash
# Generates the engine rules a pilot's own AI may ask through the MCP
# connector (decision 0065) from engine/contract/engine.schema.json, those
# whose contract file marks them "x-assistant": true:
#
#   services/planner/app/generated/engine_rules.json  each one's description and input schema
#
#   scripts/build/engine-tools.sh           write it
#   scripts/build/engine-tools.sh --check   fail where it differs (CI)
#
# Python's standard library alone, as card-actions.sh is.
set -euo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
exec python3 "$here/scripts/build/engine_tools.py" "$@"
