# CI

One workflow, `.github/workflows/ci.yml`, one job per area (decision 0068).
Each job runs one script, `scripts/ci/<area>.sh`, which the Mac runs too
(`scripts/dev/check.sh <area>`), so a red job is reproduced with the same
command it ran.

## When it runs

| Event | What runs |
|---|---|
| Pull request | `guards`, and each area its paths reach (`.github/filters.yml`), each running only what the change touches |
| Push to main | nothing is tested again: `images` builds the deploy images when their inputs changed (`:sha-<commit>` and `:latest`) |
| The night (09:17 UTC), or by hand with `full` | every area in full: every test, the iPad, the Android emulator, every iPhone and iPad size in the browser specs over four shards |

`release.yml` sends the phones' builds to TestFlight and Play's internal
track from main once a phone's inputs changed, each once its store's keys
are set. `auto-merge-agents.yml` merges a claude/ pull request once "CI
passed"; `claude-review.yml` reviews on its label; `codeql.yml` runs weekly.

## The areas

| Job | Script | Runs on a pull request |
|---|---|---|
| `changes` | dorny/paths-filter over `.github/filters.yml` | the areas to run; a change to CI itself reaches all |
| `guards` | `guards.sh` | the repository's rules, below |
| `web` | `web.sh` | the API types, tsc, ESLint, Prettier, knip, the layers, Vitest `--changed`, the build within its first-load budget, the generated files touched |
| `e2e` | `e2e.sh` | the three images (bake, on main's registry cache), the stack, the browser specs `apps/web/scripts/reached-specs.mjs` finds the change reaches |
| `engine` | `engine.sh` | the layers, rustfmt, clippy, cargo-machete, the WebAssembly and its size when a crate changed, nextest over `rdeps()` of the changed crates |
| `python (<service>)` | `python.sh <service>` | ruff, import-linter, pytest with testmon (the night records its data) |
| `gateway` | `gateway.sh` | Spotless and the JUnit suite, `-ff`, one shared Postgres |
| `ios (<device>)` | `ios.sh` | SwiftLint on what changed, one build-for-testing (DerivedData cached), the strings and licences, the unit tests, the card smoke and the UI test classes changed |
| `android` | `android.sh` | detekt on what changed, Gradle's unit tests (only the classes changed when only tests changed), lint and the debug build |
| `CI passed` | | every area that ran passed; one not reached is skipped and does not count |

The engine reaches the web, the Python and the phones only through what it
builds into them: the committed WebAssembly (which changes whenever a rule
does), the contract and the bindings. A rule change therefore runs every
caller; a test-only change in a crate runs the engine alone.

Every area script reads `BASE`, the commit the change is held against (the
pull request merge's first parent, `HEAD^1`, so a two-deep checkout is
enough); empty, it runs everything. `DRY_RUN=1 CHANGED=<file of paths>`
prints what it would run for a diff.

## Rules

- **Nothing merges red.** "CI passed" is the one check main's ruleset
  requires. Nothing is cancelled when a leg is red; a newer push to the
  same pull request replaces its run.
- **Fail fast** in every script (`set -e`, Maven `-ff`); no retry hides a
  failure but Playwright's one retry on CI, and no timeout is raised to
  get green.
- **Caches are `actions/cache`**, keyed by the lockfile, the toolchain and
  the sources: node_modules, Cargo and sccache, Gradle, DerivedData (saved
  by the night), the engine's wheel, XCFramework and Android libraries,
  the planner's FAA data (weekly) and testmon's data.
- **Local equals CI.** `scripts/dev/check.sh <area>` runs the same script
  (in Docker where the Mac lacks the tool), held against origin/main;
  `all-changed` runs the guards and every area the branch reaches; the
  pre-push hook runs the guards and the changed areas against the branch's
  base, leaving the browser specs and the phones to the pull request.
- **Actions pinned** to a commit, its tag in a comment; permissions read
  only unless a job says otherwise; actionlint and zizmor hold both.

## Guards

`scripts/ci/guards.sh`, one job, each a rule that has caught a real
defect, held against `BASE`:

| Check | Tool | Baseline |
|---|---|---|
| No new source file over 300 lines, no grown one over 400 | `file_sizes.py` | `file_sizes_allow.txt`, `file_sizes_new_allow.txt` |
| One home per constant or helper: unit factors, Mercator, hex-to-RGB, hand HTTP to the planner, HTML markers, great-circle maths | Semgrep (`semgrep_check.py`, `semgrep/`) | `semgrep/baseline.json` |
| No aviation figure outside the engine (a constant with a cited 14 CFR, AIM, AC or ACS source, or an engine rule's name defined again) | `rules_boundary.py` (`--list` prints every hit) | `rules_boundary_allow.txt` |
| No raw style value outside `design/tokens.json` | `brand_guard.py` | `brand_guard_allow.txt` |
| A card's head, section title and close drawn by the shared component | `shared_parts_guard.py` | `shared_parts_guard_allow.txt` |
| No new copy-paste over 100 tokens | jscpd (`jscpd_check.py`) | `jscpd_baseline.json` |
| The simplicity ratchet's counts never rise | `simplicity_ratchet.py` | `simplicity_baseline.json` |
| One version of each toolchain; the legal pages; the Python's layout; shellcheck; actionlint; zizmor | `toolchain.sh --check`, `legal_pages.py`, `format.sh`, `tool.sh` | none |
| When an OpenAPI document changed: no break a released phone would meet | oasdiff `breaking` | `.github/api-breaks.txt` |
| When `infra/` or `apps/site/` changed: cfn-lint and `health.sh`, the site built and checked | cfn-lint, `apps/site/check.py` | none |

A baseline only shrinks: `--write` lowers it, and one raised against main
fails. The agents' edit-time hook (`scripts/dev/simplicity_hook.py`) runs
the same rules on each file as it is written. ESLint (the stock-component
bans), dependency-cruiser and knip are the web's; SwiftLint and detekt the
phones' (`phone_lint.sh`, baselines in `phones/`).

An API break is fine before launch (no released app): add oasdiff's line
for it, dated, with its reason, to `.github/api-breaks.txt`. After launch,
make the change additive: a new field or endpoint beside the old.

## Reproducing a red job

Run the job's script with the pull request's base, as its log's first
`+` lines show: `BASE=origin/main scripts/dev/check.sh <area>` on the Mac,
or for one test the tool's own filter (`vitest <file>`, `pytest
<path>::<test>`, `cargo nextest run -p <crate> <test>`, `TESTS=<Class>
scripts/dev/check.sh gateway`, xcodebuild `-only-testing:`, Gradle
`--tests`). A browser spec needs the stack: `scripts/dev/ci-stack.sh up|run
<spec>|down`.
