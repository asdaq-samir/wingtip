#!/usr/bin/env bash
# One Python service's area: ruff, its import contracts and pytest. On a
# pull request pytest-testmon picks the tests the change reaches, from the
# data the night records (.testmon/, cached); a change testmon cannot see
# (anything but Python under the service) runs them all, as BASE empty does.
#   BASE=origin/main scripts/ci/python.sh planner
#   INSTALL=1 ...   installs the service's requirements first (CI)
#   TESTS="tests/test_x.py::test_y ..."  those node ids alone, no lint
#                    (a dispatch's `tests`, py:<service>:)
#   --where SERVICE  prints its directory and requirements (check.sh's image)
#   --list           prints every service, one a line (ci.yml's python matrix)
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
services=(planner wingtip ingest weather jobs xplane sim)
[ "${1:-}" != --list ] || { printf '%s\n' "${services[@]}" && exit 0; }
where=
[ "${1:-}" != --where ] || { where=1 && shift; }
leg=${1:?a service: ${services[*]}}
case "$leg" in
  planner) dir=services/planner req=requirements-dev.txt code="app tests" tests=tests ;;
  wingtip) dir=services/planner req=requirements-dev-wingtip.txt code="wingtip tests_wingtip" tests=tests_wingtip ;;
  jobs) dir=services/jobs req=requirements-dev-jobs.txt code=charts tests=charts/tests ;;
  ingest) dir=services/ingest req=requirements-dev.txt code="ingest tests" tests=tests ;;
  weather) dir=services/weather req=requirements-dev.txt code="app tests" tests=tests ;;
  xplane) dir=tools/xplane-driver req="" code=. tests=tests ;;
  sim) exec scripts/ci/sim_suite.sh ;;
  *) echo "python.sh: no service '$leg'" >&2 && exit 64 ;;
esac
[ -z "$where" ] || { echo "$dir $req" && exit 0; }

if [ -n "${INSTALL:-}" ]; then
  command -v uv > /dev/null || run pip install -q uv
  if [ -n "$req" ]; then
    run uv pip install --system -q -r "$dir/$req"
  else
    run uv pip install --system -q "$(grep -E '^pytest==' services/planner/requirements-dev.txt | sed 's/ .*//')"
  fi
fi
if [ -n "${TESTS:-}" ]; then
  # shellcheck disable=SC2086  # the node ids are a word list
  run_in "$dir" pytest -q $TESTS
  exit 0
fi
ruff=ruff
[ "$(ruff --version 2> /dev/null)" = "ruff $(scripts/build/toolchain.sh get ruff)" ] || ruff="uvx -q ruff@$(scripts/build/toolchain.sh get ruff)"
# shellcheck disable=SC2086  # the code and tests are word lists
run_in "$dir" $ruff check $code
case "$leg" in
  planner) run_in "$dir" lint-imports && run_in "$dir" python ../../scripts/build/planner_calls.py --check ;;
  ingest | weather | jobs) run_in "$dir" env PYTHONPATH=../planner lint-imports ;;
esac

select=()
if [ -n "$req" ]; then
  export TESTMON_DATAFILE=$PWD/.testmon/$leg
  # The canary's planted test is recorded elsewhere: main's saved data stays the night's.
  [ -z "${CANARY:-}" ] || TESTMON_DATAFILE=${RUNNER_TEMP:-/tmp}/testmon-canary-$leg
  mkdir -p .testmon
  # testmon re-runs every test when the installed packages differ from the
  # recorded ones, and CI's own tools come and go: maturin, installed only
  # when the engine wheel's cache missed (a change to engine/), and uv,
  # pip's where mise's is not on the PATH. They are no code a test
  # reaches, so they are left out of that list, here and in the report.
  ignore=(pytest-testmon uv maturin pip)
  select=(-n auto --dist loadfile --testmon-noselect -o "testmon_ignore_dependencies=${ignore[*]}")
  # The engine is a wheel testmon cannot see into: a change under engine/
  # (a rule the planner asks) runs every test, as it would reach any of them.
  if [ -n "$BASE" ] && [ -f "$TESTMON_DATAFILE" ] && ! changed | grep -E "^$dir/" | grep -vE '\.py$' > /dev/null && ! touches '^engine/'; then
    select=(-n auto --dist loadfile --testmon -o "testmon_ignore_dependencies=${ignore[*]}")
    (cd "$dir" && python3 ../../scripts/ci/testmon_report.py "${ignore[@]}") || true
  fi
fi
# testmon with nothing to select exits 5: no test reached, a pass. The JUnit
# report counts what ran (tests_ran.py): none is red unless testmon selected.
junit=${RUNNER_TEMP:-/tmp}/pytest-$leg.xml
rm -f "$junit"
# shellcheck disable=SC2086
RUN_OK=5 run_in "$dir" pytest $tests -q --junitxml="$junit" ${select[@]+"${select[@]}"} || [ $? = 5 ]
if [[ " ${select[*]-} " == *" --testmon "* ]]; then tests_ran junit "$junit"; else tests_ran junit "$junit" --expect; fi
