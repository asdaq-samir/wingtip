# 0069. CI fast, reproducible and iron-clad: what changed on 2026-11-30, and why

- **Date:** 2026-11-30
- **Status:** Accepted (the owner, 2026-11-30: "CI is highest priority", "CI runs and reproduction should be instantly", "Can we make CI iron clad?", "make it simpler while keeping the speeds", "Use GitHub maximally because it's free")
- **Builds on:** 0068 (one CI, one job per area). Pull requests #618 to #647. How CI works is docs/CI.md; this records what changed and the measurements behind it.

## Why

The nights had been red for weeks. Worse, CI could pass while it was broken:

- the browser suite skipped itself and showed green;
- only 2 of 197 browser specs were type-checked;
- a stale catalog hid 900+ iOS tests;
- the iOS and Android caches were saved and never restored, because the restore and save paths differed.

A failure took hours to reproduce. A full run without iOS took 72 minutes and iOS 72 to 83. Hung or blocked runs went unnoticed until someone asked. Every iOS fix was proved by the whole 25-minute suite again.

## Decision

### Speed

| Path | Before | After |
|---|---|---|
| Full run without iOS | 72 min | ~25 min |
| iOS full run | 72–83 min, red | ~25 min |
| iOS build | 15 min every run | 0 (reused) or ~2–3 min (incremental) |
| iOS products to a shard | 2.5–6 min | 3–9 s |
| Android | ~18 min | ~9 min |
| Browser shards | 18–30 min each | ~12 min |
| Recorded browser tests | needed the stack | 900 tests in 8.7 min, no stack |
| Night's flaky rerun | 30 min | 18 s |
| Pull request | ~3 min, browser suite skipped | ~3 min, real checks |

- **Browser tests:**
  - shards are balanced by each test's measured seconds (`e2e_shards.py`);
  - one plan job splits the specs between stack shards and no-stack runners (`e2e_plan.sh`);
  - recorded planner and gateway answers let 206 specs and then 900 tests run with no stack (`E2E_NO_STACK=1`).
- **iOS:**
  - **Build once and reuse it.** A Linux `ios-plan` job keys the products by everything the build reads. A green build with that key is reused, and otherwise the build is incremental from the branch's or main's cache, since a dispatch now saves its DerivedData and engine build too.
  - **Shards:** five of them (3 iPhone, 2 iPad), planned on CI's own per-device seconds. The products are downloaded and untarred before the simulator boots, because booting alongside the download had starved it.
  - **Faster tests:**
    - CardRuleTests is split by card group;
    - wait helpers skip XCTest's one-second first-check delay at 122 call sites;
    - the map's animated moves are off under `-uitest-no-motion`;
    - Swift is built with `-O`;
    - each shard warms the app with one launch before its tests.
  - **Not adopted:**
    - **LaunchReuse's reset between tests** is off (`LaunchReuse.reuse`): on CI it left taps landing behind the sheet after a card had been open.
    - **Screenshots instead of screen recording** measured −6% against run-to-run noise and was dropped.
- **Android:** built once, the emulator tests split, lint in its own job.
- **Python:** testmon runs only the tests a change reaches (216 of 1,420 for a small change).
- **Nights:** only what changed since the last green night runs (the iOS UI classes included), with a full night weekly or when CI changes.

### Reproducing a failure

- **On CI:** one dispatch input, `tests`, reruns the named tests alone in any area, in minutes. Its selectors are `e2e:<spec[:line]>`, `ios:<Class>`, `android:<Class[.method]>`, `py:<service>:<node id>`, `engine:<crate>[::<test>]`, `java:<Class[#method]>` and `web:<file>`. The night issue prints each failure's command in that form.
- **On the Mac,** about a minute each:
  - `repro.sh` uses CI's page and the run's recorded network;
  - `repro-ios.sh` and `repro-android.sh` use CI's own built app.
- **Evidence kept for 30 days:** traces, HAR files, stack logs and the environment each run ran on.
- **The loop:** reproduce locally, rerun the failing test on CI, then one full proof at the end, never a full suite per attempt.

### Iron-clad: CI cannot pass while broken

- **Tests ran (`tests_ran.py`):** every test job, the iOS shards included, counts what it ran. It fails on zero, and on full runs on a drop of more than 5% against the last green night.
- **A weekly canary (`canary.yml`):** it plants one failure per area in each job's checkout, and fails if any area stays green.
- **Failure paths tested:** CI's scripts are tested on their failure paths (`test_ci_scripts.py`). A pipe lint (`pipe_lint.py`) stops `| head` under pipefail, which had failed a passing iOS shard. A gate check (`ci_gates.py`) fails when a test job is missing from "CI passed".
- **Determinism:**
  - no live internet: each outside host is named in `e2e_outside_known.txt`, a list that only shrinks;
  - an account per test worker, the time zone pinned, recorded answers, sleeps banned on every platform.
- **The night record:** cache hits and the runner images (Xcode, simulator runtime, browsers, toolchains) are watched each night, and a change shows at the top of the night issue.

### Hangs and blocks are found without anyone asking

- **Fetches:** every network fetch has a short limit and a retry, and the Maven wrapper's download is cached. A stalled download had once left a pull request blocked.
- **Step limits:** the steps that can hang have limits below the job's (artifact download, boot, warm-up, stack start), and none was raised.
- **Silent commands:** a command silent for `STALL_MINUTES` is stopped and named, with a sample of what it was doing.
- **A watchdog (`ci-watchdog.yml`, every 10 minutes).** It names:
  - jobs past 1.5× their usual time;
  - jobs queued over 10 minutes;
  - runs that hold runners after a cancel;
  - runs pending, waiting or needing approval;
  - pull requests blocked by a red check, in conflict, or with no checks started;
  - infrastructure failures, with the rerun command.

  It writes one comment to the "Night CI" issue per new finding, and nothing when all is well. `scripts/dev/gh-pool.sh --stalled` shows the same from the Mac.

### Sharing GitHub's runners

GitHub's free plan runs about 20 jobs at once for the account, the five macOS among them; Linux is not a separate pool.

- **One run per branch:** a new dispatch on a branch cancels its older run, as a pull request's push does.
- **Shard caps:** a pull request runs at most 8 recorded browser shards.
- **One iOS proof at a time,** and proofs narrowed to what changed.
- **Check first:** `gh-pool.sh --room` before a full proof.

### Simpler

The audit is `~/wingtip-audits/ci-simplicity-2026-11-30.md`, which scored 1.63/3.

- one `full` output from `changes` replaces 12 copies of the condition;
- our own `areas.py` replaces dorny/paths-filter;
- the Android settings and cache keys are each written once;
- one browser plan job replaces two;
- dead scripts and paths are removed;
- CLAUDE.md and the guard describe CI as it is;
- docs/CI.md opens with "How CI works" and a diagram.

## Consequences

- **Full runs:** about 25 minutes, and a pull request about 3 minutes with real checks. A red test is rerun alone in minutes, and a red run names its cause, its command and its evidence.
- **More to learn, each piece small:** a newcomer now meets the no-stack mode, iOS build reuse and the guards. "How CI works" is the five-minute way in.
- **Open, tracked:**
  - **The iPad plan audit** (`TODO(ios-audit-ipad)`) times out intermittently inside XCTest on CI's iPad. It stays in the suite, not skipped; #647 prints each call's time to find which check.
  - **The reset between iOS tests:** worth about 10 minutes when it works, off until its own proof is green.
  - **One shard balancer** for browser, iOS and Android.
  - **A re-measured simplicity score** after these changes.
