---
name: ci-speed-audit
description: Audit and cut the CI's wall time: fewer, unique, targeted tests; build only what changed; reuse warm caches from run to run; fast merge gate. Use when CI is slow, before adding a job or test, after a red run that dragged, or when asked to make CI faster, smarter or leaner.
---

# CI speed audit

The owner's rules (2026-11-28): "lightning fast", "only build what was changed and keep it warm", "tests unique, targeted, and share resources … seconds, not minutes", "avoid dragging". Speed-ups need no ask; never raise a timeout or budget, never loosen what is checked, keep the workflows under their line budget (logic in scripts/ci).

## 1. Measure (public API, no token)
- The last runs' jobs and steps: `curl -s "https://api.github.com/repos/asdaq-samir/wingtip/actions/runs?per_page=20"`, then `/runs/<id>/jobs`. Tabulate seconds per job and per step; mark setup, cache restore, build, wait, test.
- What blocks "CI passed" (decision 0066: the fast tier only) and its wall time. The goal is seconds, not minutes (the owner, 2026-11-28).

## 2. Build only what changed
- Every build step (engine wheel, wasm, page, images, xcframework, Android engine, Gradle) hashes its inputs first (scripts/areas.yml paths), restores on a hit and builds nothing, builds only on a miss and saves for the next runs.
- Each artifact built once per run and handed to the jobs that need it.

## 3. Run only what changed
- Result cache (scripts/ci/reuse.py, decision 0067): a suite whose input hash was green before is skipped.
- Unit tests: only the files a change reaches (vitest --changed, pytest paths, cargo -p affected).
- Browser specs: only those reached (scripts/ci/browser_specs.py); after a red run only the failed ones (scripts/dev/rerun-failed.sh, E2E_SPECS), failed ones first.

## 4. Unique tests
- A rule is tested once, at the lowest level (the engine's fixtures); callers keep one wiring test.
- One spec per journey; a spec asserting a unit fact moves to vitest. Name the test that still covers anything removed.

## 5. Shared, warm resources
- One setup per job: one signed-in storageState, one seeded planner and stack per shard, shared stubs and fixtures.
- Caches keyed by content hash carry images, planner data, node_modules, Playwright browsers and engine builds from PR to PR.
- A stack kept warm between PRs needs a long-lived runner; the repo is public, so a self-hosted runner is the owner's call, never added unasked.

## 6. Report
Per job: seconds before and after (measured, or marked estimated), tests removed or merged, what is now reused. Keep it short.
