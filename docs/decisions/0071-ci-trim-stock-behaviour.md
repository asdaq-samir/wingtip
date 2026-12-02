# 0071. The night runs everything, and CI keeps no home-made report, verdict or cache pruning

- **Date:** 2026-12-01
- **Status:** Accepted (the owner's standing rule: stock tools as they come, nothing home-made unless measured to pay a lot, prefer deleting; and "I want CI lightning fast": none of this touches a pull request's path)
- **Supersedes:** 0069's "Nights" (only what changed since the last green night) and "Tests ran (`tests_ran.py`)"; 0070's night issue, its `tests_ran.py` for the phones, and what it kept of `e2e-again`

## Decision

- **The browser suite's verdicts (`e2e-again`, `failure_summary.py`):** deleted. Playwright's own retry (`playwright.config.ts`, unchanged) marks a test that passes on retry "flaky" in its report; one red on every try is red.
- **The night's reach (`night_base.sh`, the `reach` and `since` inputs, `lib.sh`'s `have_base`):** deleted. The night is `full`: every test of every area. `tests` and `areas` stay for reproducing a failure.
- **The night issue (`night_issue.sh`, its job, the runners' versions it printed):** deleted. A red night is GitHub's red mark on main and its failure email.
- **Cache pruning (`cache_prune.sh`):** deleted. GitHub evicts caches itself (10 GB, least recently used first). `branch_prune.sh` stays, in its own `branch-prune` job.
- **Tests ran (`tests_ran.py`, `lib.sh`'s `tests_ran`):** deleted. The iPhone's shards (xcbeautify's JUnit report) and WingtipKit (`swift test`'s xunit) go through `mikepenz/action-junit-report` with `require_tests`, as every other area does. Xcode ships no JUnit export, so the shard's converter is xcbeautify, on GitHub's macOS images.

Kept: `e2e-timings` and `ios-timings`. A cache entry per shard would need the plan to restore an unknown number of entries (`actions/cache` restores one key, and GitHub's API cannot download a cache), and the iOS merge lays a shard's seconds over the last saved; that is more home-made code than the two short jobs.
