# 0066. The merge gate is the fast tier, under 3 minutes

- **Date:** 2026-11-28
- **Status:** Accepted (the owner, 2026-11-28: "Idc how but make the CI lightning fast and avoid dragging it for a long time")
- **Supersedes:** 0048's rule that "CI passed" waits for every browser spec a change reaches, and 0054's flow where the wave's pull request waits for them. 0048's other rules stand.
- **Amends:** 0034 (the tiers)

## Context

Since 0048 a pull request that touched the web app waited 6 to 15 minutes for its browser specs, and the phones' builds took 4 to 6, though the gate is meant to be three (0034). The specs found real bugs, but before the push (`branch-specs.sh`) and in the wave's full run, and the after-merge path already files a `ready` issue for a red main.

## Decision

1. **"CI passed", the one check a merge waits on, waits only for the fast jobs**: `guards`, the web's types and lint, the unit tests the change reaches, and the engine's contract and affected-crate tests (`changes`, `engine-wheel`, `guards`, `test-*`, `infra`, `api-compat`, `dependency-review`). Under 3 minutes on a cached run; a job given more fails `test_tiers.py`.
2. **The browser specs a change reaches and the phones' builds and tests still run on the pull request, in parallel, beside the gate**: `specs`, `e2e-*`, `android`, `ios`. They no longer block "CI passed" or auto-merge. To finish fast too they are dealt two specs a shard over sixteen shards at most (before, three over ten).
3. **A red one after the merge is fixed before new work.** The existing after-merge path reports it: main's push reruns the smoke and flight-critical set and the phones, and "Main CI failed (after merge)" (`ready`) is opened or updated. A wave's full run (0054) is unchanged: it waits for everything; only the wave's pull request no longer does.
4. **Nothing is loosened**: every check still runs, no budget or timeout is raised. `test_tiers.py` holds the `BESIDE` jobs to run on a pull request and stay out of the gate.

## Consequences

A merge can land with a spec red. The pre-push `branch-specs.sh` pass (0048 rule 2) and the wave's full run remain the guard, and the issue is the net.
