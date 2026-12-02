#!/usr/bin/env bash
# The repository's own rules (CLAUDE.md, "Simplicity rules"), in ci.yml's
# guards job and on the Mac: each one a real defect it has caught, held
# against BASE (origin/main by default). An area's lint is its own script's.
#   no new source file over 300 lines, no grown one over 400   file_sizes.py
#   one home per constant or helper                           Semgrep
#   no aviation figure outside the engine                     Semgrep
#   no raw style value outside design/tokens.json             brand_guard.py
#   every card head and section title its shared component    Semgrep
#   no new copy-paste                                         jscpd
#   no count above BASE's                                   simplicity_ratchet.py
#   no duplicated test or journey                             test_dupes.py
#   one version of each toolchain                             toolchain.sh --check
#   no head or grep -q after a producer under pipefail         pipe_lint.py
#   every job in "CI passed"'s needs and the night issue's     ci_gates.py
#   CI's scripts fail loud on their failure paths              test_ci_scripts.py
#   the legal pages, the Python's layout, the shell and the workflows
#   and, when they changed: no API break a released phone would meet
#   (oasdiff), the infrastructure's templates, the website
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
base=${BASE:-origin/main}
BASE=$base
run python3 scripts/ci/file_sizes.py --base "$base"
# Semgrep's rules (scripts/ci/semgrep/*.yml, over what .semgrepignore
# leaves) on what the commits since BASE change, with its own baseline: a
# finding BASE has is not reported, a new one fails, and a `nosemgrep`
# comment does not hide it (one written there is the edit-time hook's and
# the ratchet's). Its engine crashes (-11, "used too much memory") under an
# unlimited hard stack, as on GitHub's runners and in Docker (run
# 43339068488): a 1 GiB hard limit scans every file (measured in a Linux
# container); the Mac's is finite already.
if [ "$(ulimit -Hs)" = unlimited ] || [ "$(ulimit -Hs)" -gt 1048576 ]; then
  if [ "$(ulimit -Ss)" = unlimited ] || [ "$(ulimit -Ss)" -gt 1048576 ]; then ulimit -Ss 1048576; fi
  ulimit -Hs 1048576
fi
run scripts/build/tool.sh semgrep scan --config scripts/ci/semgrep --baseline-commit "$base" --disable-nosem --error \
  --metrics=off --disable-version-check --oss-only --quiet
run python3 scripts/ci/brand_guard.py
run python3 scripts/ci/jscpd_check.py --base "$base"
run python3 scripts/ci/simplicity_ratchet.py --base "$base"
run python3 scripts/ci/test_test_dupes.py
run python3 scripts/ci/test_ios_shards.py
run python3 scripts/ci/test_dupes.py --base "$base"
run python3 scripts/ci/pipe_lint.py
run python3 scripts/ci/ci_gates.py
run python3 scripts/ci/test_ci_scripts.py
run python3 scripts/ci/test_e2e_closed.py
run scripts/build/toolchain.sh --check
run scripts/build/legal_pages.py --check
run scripts/dev/format.sh --check python
# shellcheck disable=SC2046  # one path a word
run scripts/build/tool.sh shellcheck -x $(git ls-files 'scripts/*.sh' 'infra/*.sh')
# With the pinned shellcheck named, so the Mac checks the workflows' scripts
# as CI does (actionlint skips them silently when none is on the PATH).
run scripts/build/tool.sh actionlint -shellcheck "$(scripts/build/tool.sh --path shellcheck)"
run scripts/build/tool.sh zizmor --offline --no-progress .github/workflows

if touches '^services/(planner|gateway)/openapi\.json$'; then
  for doc in services/planner/openapi.json services/gateway/openapi.json; do
    mkdir -p "/tmp/base/$(dirname "$doc")"
    git show "$base:$doc" > "/tmp/base/$doc" 2> /dev/null || continue
    run docker run --rm -v /tmp/base:/base:ro -v "$PWD:/head:ro" "tufin/oasdiff:v$(scripts/build/toolchain.sh get oasdiff)" breaking \
      "/base/$doc" "/head/$doc" --fail-on ERR --err-ignore /head/.github/api-breaks.txt
  done
fi
if touches '^infra/'; then
  run uvx -q "cfn-lint@$(scripts/build/toolchain.sh get cfn-lint)" infra/cloudformation/*.yaml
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
