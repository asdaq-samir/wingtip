---
name: ci-speed-audit
description: Audit and cut the CI's wall time within its one design (decision 0068): one job per area, run only when its paths change, each running only what changed with its tools' own selection, caches keyed by content. Use when CI is slow, before adding a job or test, after a red run that dragged, or when asked to make CI faster, smarter or leaner.
---

# CI speed audit

The owner's rules (2026-11-28): "Simplify CI, de-duplicate it, de-bloat it, make it unique and targeted"; standard tools over bespoke scripts. Speed-ups need no ask; never raise a timeout, never loosen what is checked, never add a custom selection, reuse or tier layer: each one added before broke (decision 0068, "Why").

## 1. Measure (public API, no token)
- `curl -s "https://api.github.com/repos/asdaq-samir/wingtip/actions/runs?per_page=20"`, then `/runs/<id>/jobs`: seconds per job and per step, marked setup, cache restore, build, test.
- A pull request takes as long as its slowest area; name it.

## 2. The design to hold (docs/CI.md)
- One `ci.yml`, one job per area, one `scripts/ci/<area>.sh` each, which the Mac runs too (`scripts/dev/check.sh`). Workflows stay near 600 lines in all; logic lives in the area scripts.
- `.github/filters.yml` is the one paths table, read by `scripts/areas.py` alone: in ci.yml's `changes` job and in `check.sh all-changed` on the Mac. The engine reaches its callers only through the wasm, the contract and the bindings.
- Selection is the tool's own: Vitest `--changed`, Playwright `--shard`, pytest-testmon, nextest `rdeps()`, Maven `-ff`, xcodebuild `-only-testing`, Gradle `--tests`. Fix a gap in the tool's input (a filter path, a spec's test id), not with a new script.
- Main's push tests nothing again; the night runs everything.

## 3. Where time goes, in order
- **Setup:** an `actions/cache` keyed by lockfile, toolchain and sources for what a job installs or builds (node_modules, Cargo and sccache, Gradle, DerivedData, the engine's wheel, XCFramework and Android libraries). A miss on every run means a key with too much in it.
- **Build:** one build a job; an artifact two areas need is built from a cache keyed by its inputs, not handed between jobs.
- **Tests:** one test a rule, at the lowest level (the engine's fixtures); a browser spec asserting a unit fact moves to Vitest; the app loaded once a spec file, not once a test.

## 4. Check before pushing a change to CI
- `scripts/build/tool.sh actionlint`, `scripts/build/tool.sh zizmor --offline .github/workflows`, shellcheck on the scripts changed.
- `DRY_RUN=1 CHANGED=<paths file> BASE=HEAD^ scripts/ci/<area>.sh` prints what an area would run for a diff.

## 5. Report
Per job: seconds before and after (measured, or marked estimated), what no longer runs and the test that still covers it. Keep it short.
