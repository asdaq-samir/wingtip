#!/usr/bin/env bash
# The toolchain's versions, from .tool-versions, the one source:
#
#   scripts/build/toolchain.sh --check      fail where a file that names a version differs (guards)
#   scripts/build/toolchain.sh get <name>   one version: java, python, rust, nodejs, ...
#
# The places and how each is held are scripts/build/toolchain.py's.
set -euo pipefail
exec python3 "$(cd "$(dirname "$0")" && pwd)/toolchain.py" "$@"
