# 0067. A suite that passed on the same inputs is not run again

- **Date:** 2026-11-28
- **Status:** Accepted (the owner, 2026-11-28: "you have bloated the CI with unnecessary tests and you are doing the same work instead of reusing some of the previous work"; "unique, targeted, shared")
- **Amends:** 0034 (the tiers)

## Decision

- **Reuse:** `scripts/ci/reuse.py` hashes a suite's inputs (its filter's paths in `scripts/areas.yml`, the `global` ones, and `engine/` for the Python suites). `plan.py` skips test-web, test-engine, test-gateway and each Python leg whose hash has a green marker ("Reused green result" notice); `mark-green` saves a marker (an Actions cache entry `green-v1-<job>-<hash>`) for each suite that passed. A fix push reruns only the suites its change touched. Not on main's push, the night or a wave, which run everything. `REUSE=off` disables it.
- **Built once:** the engine wheel (`engine-wheel`) and the images (`build-images`) were already built once a run; the WebAssembly is built in test-engine only, the xcframework and the Android libraries once each in their own workflow, cached by the engine's files.
- **One test a rule:** a rule the engine's fixture test holds is not re-run case by case in the planner or the web; each caller keeps one wiring test. Removed: the planner's copies of the flightRules, dataCycles and windsAloftGrid fixture cases.
