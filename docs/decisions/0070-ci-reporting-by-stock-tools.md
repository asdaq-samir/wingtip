# 0070. CI reports tests with a stock action, and has no watchdog, rerun or canary

- **Date:** 2026-12-01
- **Status:** Accepted (the owner's goal for the CI-simplification wave: stock tools over home-made scripts, no upkeep, every failure reproducible by one command)
- **Supersedes:** the parts of 0069 on tests ran, the canary, silent commands, the watchdog and the night's infrastructure rerun

## Decision

- **Tests:** `mikepenz/action-junit-report` in each test job reads the JUnit its tool writes: a failed test is an annotation, the run has a summary, and `require_tests` makes a full run that reported none red. `tests_ran.py` stays only for the phones' xcresult and xunit. The 5% drop against the last green night is gone.
- **Night issue:** built from `gh run view --json jobs` and the annotations, not from parsing logs; no night record, no runner-version diff, no rerun.
- **Hangs:** a job's `timeout-minutes` and the bounded downloads. The stall sampler, the 10-minute watchdog, the night's one infrastructure rerun are deleted; GitHub's run page shows a queue or a blocked pull request.
- **The canary:** deleted. It checked CI against failures it planted itself; a job that runs no test is now `require_tests`' to catch.
- **Every red check says how to rerun it:** `lib.sh`'s `failed` prints `scripts/dev/check.sh <area>` with the run's `BASE`.

Kept: `rerun.py` (it routes a dispatch's `tests`, a reproduction, not a retry), `e2e-again` (a diagnosis that names each red test broken or flaky, no retry to green) and `branch_prune.sh`.
