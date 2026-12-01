#!/usr/bin/env bash
# The repository's own rules (CLAUDE.md, "Simplicity rules"), in ci.yml's
# guards job and on the Mac: each one a real defect it has caught, held
# against BASE (origin/main by default). An area's lint is its own script's.
#   no new source file over 300 lines, no grown one over 400   file_sizes.py
#   one home per constant or helper                           Semgrep
#   no aviation figure outside the engine                     rules_boundary.py
#   no raw style value outside design/tokens.json             brand_guard.py
#   every card head and section title its shared component    shared_parts_guard.py
#   no new copy-paste                                         jscpd
#   no count above its baseline                               simplicity_ratchet.py
#   no duplicated test or journey                             test_dupes.py
#   one version of each toolchain                             toolchain.sh --check
#   no head or grep -q after a producer under pipefail         pipe_lint.py
#   every job in "CI passed"'s needs and the night issue's     ci_gates.py
#   CI's scripts fail loud on their failure paths              test_ci_scripts.py
#   the iOS tests on the pinned Xcode's own simulator runtime   test_newest_simulator.py
#   no runner, base image or emulator chosen as it runs        pins_guard.py
#   what repro-ios.sh and the iOS report read of a run         test_ci_run_info.py
#   the legal pages, the Python's layout, the shell and the workflows
#   and, when they changed: no API break a released phone would meet
#   (oasdiff), the infrastructure's templates, the website
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
base=${BASE:-origin/main}
BASE=$base
run python3 scripts/ci/file_sizes.py --base "$base"
run python3 scripts/ci/semgrep_check.py --base "$base"
run python3 scripts/ci/rules_boundary.py
run python3 scripts/ci/brand_guard.py
run python3 scripts/ci/shared_parts_guard.py
run python3 scripts/ci/jscpd_check.py --base "$base"
run python3 scripts/ci/simplicity_ratchet.py --base "$base"
run python3 scripts/ci/test_test_dupes.py
run python3 scripts/ci/test_ios_shards.py
run python3 scripts/ci/test_newest_simulator.py
run python3 scripts/ci/pins_guard.py
run python3 scripts/ci/test_ci_run_info.py
run python3 scripts/ci/test_dupes.py --base "$base"
run python3 scripts/ci/pipe_lint.py
run python3 scripts/ci/ci_gates.py
run python3 scripts/ci/test_ci_scripts.py
run python3 scripts/ci/test_ci_watchdog.py
run python3 scripts/ci/test_e2e_closed.py
run scripts/build/toolchain.sh --check
run scripts/build/legal_pages.py --check
run scripts/dev/format.sh --check python
# shellcheck disable=SC2046  # one path a word
run scripts/build/tool.sh shellcheck -x $(git ls-files 'scripts/*.sh' 'infra/*.sh')
run scripts/build/tool.sh actionlint
run scripts/build/tool.sh zizmor --offline --no-progress .github/workflows

if touches '^services/(planner|gateway)/openapi\.json$'; then
  for doc in services/planner/openapi.json services/gateway/openapi.json; do
    mkdir -p "/tmp/base/$(dirname "$doc")"
    git show "$base:$doc" > "/tmp/base/$doc" 2> /dev/null || continue
    run docker run --rm -v /tmp/base:/base:ro -v "$PWD:/head:ro" tufin/oasdiff:v1.39.0 breaking \
      "/base/$doc" "/head/$doc" --fail-on ERR --err-ignore /head/.github/api-breaks.txt
  done
fi
if touches '^infra/'; then
  run uvx -q cfn-lint@1.60.0 infra/cloudformation/*.yaml
  # health.sh runs on the Linux server, with GNU date: on a Mac its test
  # runs in a Linux container, as BSD date has no -d (every Mac push that
  # touched infra/ failed the pre-push hook here, 2026-11-30).
  if [ "$(uname -s)" = Darwin ]; then
    run docker run --rm -v "$PWD:/w:ro" -w /w "python:$(scripts/build/toolchain.sh get python)-slim" bash scripts/ci/health_sh_test.sh
  else
    run scripts/ci/health_sh_test.sh
  fi
fi
if touches '^apps/site/'; then
  run python3 apps/site/build.py
  run python3 apps/site/check.py
fi
