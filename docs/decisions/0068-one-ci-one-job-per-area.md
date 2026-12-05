# 0068. One CI, one job per area, the tools' own selection

- **Date:** 2026-11-28
- **Status:** Accepted (the owner, 2026-11-28: "Let's start fresh now that we know where our weaknesses are. Simplify CI, de-duplicate it, de-bloat it, make it unique and targeted.")
- **Supersedes:** the CI parts of 0034 (the tiers), 0048 (the browser-specs gate), 0054 (a wave's validation on GitHub), 0062 (early per-branch checks), 0066 (the fast merge gate) and 0067 (reused green results)

## Why

Thirteen workflows of 2,900 lines (ci.yml alone 1,693 lines, 32 jobs, about 60 jobs a pull request) and 86 files, about 8,400 lines, of bespoke selection, reuse, tiers, budgets and summaries in scripts/ci. Each speed fix added a layer that then broke: a missing exec bit, toolchain drift, the paths filter drifting from scripts/areas.yml, and a reuse.py cache hole that skipped test-gateway on PR #594 and let a broken gateway test reach main. Main's push ran the pull request's tests again on the same tree; "Stop on red" cancelled the phones; the browser specs were untargeted (a phone-only change ran 281); setup was 38 to 47% of all job time; the Mac's checks had drifted from CI's.

## Decision

- **One `ci.yml`, one job per area:** guards, web, e2e, engine, python (a leg per service), gateway, ios, android, and main's images. The `changes` job is dorny/paths-filter over `.github/filters.yml`, the one table of which area a path reaches (scripts/areas.py reads it for the Mac). The engine reaches the web, the Python and the phones only through what it builds into them: the committed WebAssembly, which changes whenever a rule does, the contract and the bindings. A change to CI itself runs every area.
- **Inside each job, the tools' own selection, held against the merge's first parent:** Vitest `--changed`; the specs `apps/web/scripts/reached-specs.mjs` reaches (Playwright's `--only-changed` follows only the specs' own imports); pytest-testmon on the data the night records; nextest's `rdeps()` of the changed crates; Maven `-ff`; xcodebuild `-only-testing` (the unit tests, the card smoke and the UI test classes changed); Gradle `--tests` when only unit tests changed. Every step fails fast. Caches are `actions/cache`, keyed by lockfile, toolchain and source: node_modules, Cargo and sccache, Gradle, DerivedData (saved by the night), the engine's wheel, XCFramework and Android libraries, the planner's weekly FAA data and testmon's data. The e2e images build with bake on main's registry cache. The gateway's Testcontainers classes share one Postgres (SharedPostgres, `max_connections=400`).
- **The merge gate:** "CI passed" needs every area job that ran, the phones and the browser specs among them; a job not reached is skipped and counts for nothing; no matrix is cancelled when a leg is red. A pull request takes as long as its slowest area.
- **Main and the night:** main's push runs no test again; it builds the deploy images when their inputs changed, as the commit's tag and `:latest`. The night is the same workflow with every area in full (and the iPad, the Android emulator and every iPhone and iPad size for the browser specs); `workflow_dispatch` with `full` is the same by hand.
- **Local equals CI:** each area is one `scripts/ci/<area>.sh`, run by its CI job and by `scripts/dev/check.sh <area>` (in Docker where the Mac lacks the tool), and the pre-push hook runs the guards and the changed areas the same way, held against the branch's base. `DRY_RUN=1` with `CHANGED=<paths file>` prints what an area would run for a diff.

## The other workflows

Kept: `auto-merge-agents.yml` (merges a claude/ pull request once "CI passed"), `claude-review.yml` (on its label), `codeql.yml` (weekly). New: `release.yml`, the phones' release jobs folded from native-ios.yml and native-android.yml (TestFlight; Play's internal track), from main once a phone's inputs changed.

Deleted, each with why:

- `native-ios.yml`, `native-android.yml`: their tests are ci.yml's ios and android jobs; their release jobs are release.yml's.
- `validate-wave.yml`: a wave's pull request is its validation now that the gate holds every area it reaches; there is no second full run.
- `promote.yml`: the images job tags `:latest` itself. Its ECR copy and deploy.sh run were never live (nothing in production); a deploy job joins ci.yml's images job at launch.
- `ci-autofix.yml`: rerunning a job GitHub never ran and formatting claude/ branches hid failures; the pre-push hook runs the same formatters' checks first. (Brought back on 2026-12-05, the owner: "CI does the chores itself instead of failing and waiting for a human": it acts only when every failure is formatting or a stale generated file, and reruns nothing; docs/CI.md, "CI autofix".)
- `nightly-issue.yml`: a red night is its own run's red mark on main; the issue robot wrote to GitHub on every run.
- `pr-caches.yml`: caches are keyed by content, so a closed pull request's are few and GitHub's own eviction is enough.
- `tidy-branches.yml`, `update-branches.yml`: branch housekeeping is scripts/dev/tidy-branches.sh, run at a wave's end; GitHub tests a pull request's merge with main already, so no update merge is needed.

## Guards

Kept, in `scripts/ci/guards.sh` (one short job) or the area's own lint: file sizes, Semgrep's one-home rules, the rules boundary, the brand guard, the shared-parts guard, jscpd, the simplicity ratchet, the toolchain check, the legal pages, the Python's layout, shellcheck, actionlint and zizmor; oasdiff, cfn-lint and the website when they changed; dependency review on a pull request. ESLint, Prettier, knip, the feature layers and the web's engine rules are web.sh's; ruff and import-linter python.sh's; rustfmt, clippy, cargo-machete, the layers, the WebAssembly and its size engine.sh's; SwiftLint and detekt the phones'.

Dropped: the tiers lists and `test_tiers.py`, the CI budget and failure summaries, the reuse markers, the flake hunts and flaky-test reports, the Lighthouse and WCAG standards run, the night's FAA source checks and integration run, the backup-restore drill in CI (`scripts/dev/restore-drill.sh` keeps it), the docs build, `test_assertions.py` and `warnings_fatal.py` (each toolchain's own warnings-as-errors settings hold it), `workflow_rules.py` (actionlint and zizmor directly), `api_removals.py` (oasdiff covers it), the doc link checker, the unused-Python check, the areas-filter sync check (one table now) and the slim Playwright image.

## Not yet done

The browser specs still load the app once a test (6 to 7 s each); loading it once a spec file needs a worker-scoped page fixture and the specs moved onto it, a change of its own.
