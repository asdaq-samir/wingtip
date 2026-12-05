# CI

This page holds the why and the how. It names no run, no timing and no
version: those go stale, and the code is the record. For what a job does
step by step, read `.github/workflows/ci.yml` and the area's own workflow
(`.github/workflows/<area>.yml`); for versions, [versions.md](versions.md) and
`.tool-versions`. The decisions behind it: 0034 (lean CI), 0068 (one CI, one
job per area), 0069 (fast, reproducible), 0070 (stock reporting, no
watchdog).

## How CI works

`.github/workflows/ci.yml` is the orchestrator and runs no test itself. Its
`changes` job asks `dorny/paths-filter` which areas a change reaches, over
`.github/filters.yml`, the one table of paths to areas (`scripts/areas.py`
reads the same file for the Mac). Each area is then one reusable workflow
(`guards.yml`, `web.yml`, `engine.yml`, `python.yml`, `gateway.yml`,
`android.yml`, `ios.yml`, `e2e.yml`), made of stock steps whose commands are
mise tasks (`mise-tasks/<area>/`). The Mac runs the same tasks
(`scripts/dev/check.sh <area>`, or `mise run <area>:<task>`), so a red job
is reproduced with the command it ran. Every job runs on GitHub's own
runners. A change to ci.yml or filters.yml (`ci`) reaches every area; one to an area's own workflow, tasks or scripts, that area. The
engine reaches the web, the Python and the phones only through what it
builds into them (the committed WebAssembly, the contract, the bindings), so
a rule change runs every caller and a test-only change in a crate runs the
engine alone.

Inside an area the tools' own selection holds where there is one: `tests`,
an input of each area's workflow, runs the named tests alone ("Reproducing a
failure"). Python and the gateway run every test every time.

"CI passed" is the one check main requires: `re-actors/alls-green` over
every job of ci.yml. An area not reached is skipped and counts for nothing;
a red or cancelled one fails it. `guards:gates` (yq over ci.yml) keeps the
job list whole.

## The tiers

| Event | What runs, and why |
|---|---|
| Pull request | `guards` and each area its paths reach. The iPhone's part is WingtipKit's `logic` on Linux; Android runs `check` and `lint`; the web's unit tests and browser specs are those the change reaches (Vitest's `--changed`, Playwright's `--only-changed`; "web", "e2e"). The goal is a merge gate of minutes, since the stack's suite gated merges for weeks (the owner, 2026-11-29). |
| Push to a `claude/check-*` branch | The areas the branch changes against main, as a pull request does, plus the Android emulator's tests and R8 build (`github.event_name == 'push'` in android.yml), when the branch reaches them. Used as a branch's early check; it is no pull request. |
| Push to main | The areas the merge changed (the same filters), the Android emulator's tests and release build among them, and `images`: the deploy images (`.github/images.hcl`) when their inputs changed, pushed to GHCR. |
| The night | GitHub's own schedule at 08:47 UTC (ci.yml's `schedule`), no Mac involved, with `full`: every area, the browser suite and the iPhone and iPad and the Android emulator among them, under stress to hunt flaky tests (`stress`; "The night"). A red night, main push or full dispatch opens one "Main CI failed" issue labelled `ready` (or comments on the open one) listing the failed jobs, and main's next green run closes it (ci.yml's `alert`; the owner, 2026-12-03). |
| A dispatch | `gh workflow run ci.yml --ref <branch>`: the areas the branch changes against main (paths-filter's merge base), each in full; `-f full=true` runs every area, and `-f stress=true` adds the night's stress. To run one area, or one test, dispatch that area's workflow ("Reproducing a failure"); each has its own `full` and `tests`, android adds `device-tests` and iOS `device`. |

The whole browser suite (`e2e`) runs on the night and a dispatch reaching the web. A
pull request reaching the web runs the specs its change reaches (e2e.yml's
`changed`; "e2e"), the owner's change to decision 0068 (2026-12-03: "make
CI iron clad").

Other workflows: `release.yml` (from main, once a phone's inputs changed: the iPhone to TestFlight with fastlane's
`pilot` and the Android bundle to Play's internal track with r0adkll/upload-google-play), `auto-merge-agents.yml` (merges a `claude/` pull request
once "CI passed"), `ci-autofix.yml` (a pull request's formatting and generated files, "CI autofix"), `budgets.yml` (nightly, the budgets that only go down lowered, "Budgets lowered"), `claude-review.yml` (on its label), `codeql.yml` (main's push and weekly, Mondays).

### Validating a wave

A wave is validated by the normal full run, stock and once (the owner,
2026-12-04): `gh workflow run ci.yml --ref <wave branch>`, then the wave's
pull request to `main`, whose "CI passed" waits for every area the wave
reaches. The dispatch runs the areas the wave changes against main
(paths-filter's merge base), each in full: the browser suite on its 16
shards at two workers a runner with failOnFlakyTests, and the phones' build
and plans only if the wave reaches them. A web-only wave waits on no macOS
runner; the phones' suites run every night and in each validation whose
wave changes their inputs, so none goes untested for more than a day. The stress run
(`--repeat-each=2`, the phones in random order) is the night's flake hunt
alone. `-f full=true` runs every area, for a change to ci.yml.

A red run is fixed in one commit set and only what failed runs again: a
red browser shard by `gh workflow run e2e.yml --ref <branch> -f
rerun=<run id>`, which runs the failed tests that each shard of that run
kept (its `.last-run.json`, Playwright's `--last-failed`) on one shard; any
other job by its area's `tests` ("Reproducing a failure"), or GitHub's
"Re-run failed jobs" for a job that fell over before its tests. Then the
full dispatch once more, or the pull request's own run. Nothing merges
red; the pull request merges by itself once green.

### The night

The night runs everything (`full`), whatever changed: no reach from the
last green night (decision 0071).

And it hunts flaky tests (`stress`, ci.yml's `changes`: the schedule, or a
dispatch's `stress`), since a flaky test shows far more often on a busy CPU
and a test leaning on another's state only in another order (the iPhone's
sample PDF, 2026-12-03). Each flaky test the night finds is a finding to
fix, never a retry to raise:

- The browser suite (e2e.yml) runs every test twice (Playwright's
  `--repeat-each=2`) at the day's two browsers a runner, on the stack's
  shards and the recordings'. Three and four were tried and made the
  flakes they hunted: the browsers draw the map in software (SwiftShader),
  and a starved page took 3.5 s for one locator, losing a card's nesting
  poll, an Undo toast and terrain's two minutes on time alone (runs
  47283988713 and 47289194790). Playwright's own advice for CI is fewer
  workers on a shared runner, scaled out by sharding
  (https://playwright.dev/docs/ci), so the owner took two (2026-12-04).
  Twice the tests on 32 shards each, not 16, keep each job inside its own time;
  GitHub's 20 jobs at once queue the rest. `failOnFlakyTests` holds: a pass
  on the retry is red.
- The iPhone and iPad (ios.yml) run each plan in XCTest's random order: its
  `Random` configuration (`testExecutionOrdering`), picked by xcodebuild's
  `-only-test-configuration` (ios:test's `CONFIG`; by day the plan's first).
  Not twice over (`-test-iterations 2`): a plan's tests take 8 to 12
  minutes after a 5-minute boot on a quiet day and up to 37 on a busy one,
  so twice would pass the job's 30, and more plans would only queue on the
  five macOS runners.

A pull request, a push and a plain full dispatch run as before.

## The areas

One job per area in ci.yml, each calling the area's reusable workflow; the
workflow's header says what it runs.

| Job | Workflow and tasks | Note |
|---|---|---|
| `changes` | `dorny/paths-filter` over `.github/filters.yml` | which areas run |
| `guards` | `guards.yml` (`mise-tasks/guards`) | the repository's rules ("Guards"); every run |
| `web` | `web.yml` (`mise-tasks/web`) | see "web" below |
| `e2e` | `e2e.yml` (`mise-tasks/e2e`) | the browser suite, on the stack and with no stack, Playwright's own sharding; a full run, or a pull request's reached specs; see "e2e" |
| `engine` | `engine.yml` (`mise-tasks/engine`) | see "engine" below |
| `python` | `python.yml`: `wheel`, `test (<package>)` (`mise-tasks/services/<package>`) | the engine's wheel once, then each package's ruff, import-linter and every pytest test ("Python and the gateway") |
| `gateway` | `gateway.yml`: `test` (`mise-tasks/gateway/test`) | Spotless and every JUnit class, one shared Postgres ("Python and the gateway") |
| `ios` | `ios.yml` (`mise-tasks/ios`) | `logic`, WingtipKit's `swift test` on Linux, on every run reaching the iPhone; `build` and `test` on a full run; see "iOS" |
| `android` | `android.yml` (`mise-tasks/android`) | `build`: the checks, unit tests and lint in one Gradle run on every run reaching it, and on a full run or a push the APKs in that run and the emulator's tests after it, beside the release build; see "Android" |
| `images` | `docker/bake-action` over `docker-compose.yml` and `.github/images.hcl`, group `ship`: each image pushed as `sha-<sha>` and `latest` | a push whose inputs changed |
| `passed` | `re-actors/alls-green` | "CI passed", the gate; `guards:gates` keeps its list whole |
| `branch-prune` | `scripts/ci/branch_prune.sh` | main's full run: merged `claude/` branches deleted |
| `alert` | `gh issue` | main's night, push or full dispatch: a red one opens or comments on the issue "Main CI failed", a green one closes it; not gated |

### Python and the gateway

Two reusable workflows, stock actions and the tools' own commands, each
called by ci.yml (`workflow_call`) or by hand (`workflow_dispatch`), with
`tests` to re-run a failure: pytest's `-k` expression, or Surefire's
`-Dtest`. Both run every test every time (`full` changes nothing); the
suites take a minute or two.

- **`python.yml`**: `wheel` builds the engine's wheel (`wingtip_native`,
  abi3, the `ci` profile) once with `PyO3/maturin-action`, which reads
  maturin's version from `engine/bindings/py/pyproject.toml` and Rust's from
  `engine/rust-toolchain.toml`, its own sccache on; the wheel goes to the
  matrix as the artifact `engine-wheel`. Each package then gets uv and
  Python from `.tool-versions` by `astral-sh/setup-uv` (a venv on the PATH,
  setup-uv's cache), `uv pip install`s its requirements file and the wheel,
  and runs `mise run services:<package>`: ruff, import-linter where the
  package has contracts, pytest over every core (`-n auto`), its JUnit
  report read by `mikepenz/action-junit-report`. The wingtip and planner
  tests' downloads in `data/raw` are kept a week by `actions/cache`.
- **`gateway.yml`**: `actions/setup-java` (Temurin at `.tool-versions`,
  `cache: maven`, which keeps `~/.m2/repository` and the wrapper's Maven),
  then `mise run gateway:test`: `./mvnw -B spotless:check test`. Maven's
  resolver gives up on a stalled download in a minute, three tries
  (`services/gateway/.mvn/maven.config`), not at its 30-minute default.

The Mac runs the same files: `scripts/dev/check.sh <package>` or `gateway`
runs the task in its Docker image, and `mise run services:<package>` runs
it where the tools are installed.

## Rules

Decision 0034's lean rules, kept:

- **Nothing merges red.** Nothing is cancelled when a leg is red; a newer
  push to the same pull request replaces its run.
- **Fail fast** in every script (`set -e`). No retry hides a
  failure (Playwright's one retry on CI only names a flaky test; it still
  fails the run), and no timeout is raised to get green.
- **Never build what did not change.** Caches are keyed by the lockfile, the
  `.tool-versions` lines the job uses (not the whole file) and the sources.
  Docker Hub's images are pulled as they are: GitHub's runners are not
  held to its pull limit for public images
  ([docs.github.com](https://docs.github.com/en/actions/reference/limits)),
  and every build and Testcontainers pull has gone without a mirror since
  2026-12-02 with no 429.
- **Local equals CI.** `scripts/dev/check.sh <area>` runs the same mise tasks
  (in Docker where the Mac lacks the tool); `all-changed` runs the guards and
  every area the branch reaches (`scripts/areas.py` over filters.yml). The
  pre-push hook runs only the guards and the generated files, leaving the
  unit tests to the pull request.
- **Each journey walked once** (the owner, 2026-11-28): a browser test is
  unique, targeted and under 60 s, setting up its own state. Mobile runs
  every test; desktop only `@layout`; the iPad's WebKit only the
  layout-sensitive journeys; no test reruns an engine fixture's cases the
  Rust tests own (`test_dupes.py`).
- **Calm browser specs.** Every spec imports `test` from `e2e/test.ts`, which
  opens each on the same day (`NOON`) and FAA cycle (`CYCLE`) with motion
  off; `e2e/test.ts`'s header names the opt-outs (`motion`, `clock`). About
  twenty core journeys are tagged `@e2e` and walk the real stack; the rest
  take the planner's answers from recordings.
- **No sleep in any test** (the owner, 2026-11-30). Each platform's linter
  bans it and names what to wait for (ESLint, ruff `TID251`, SwiftLint,
  detekt, Clippy's `disallowed-methods`); the old ones are held by each
  linter's own baseline and counted by the ratchet, so they only go.
- **Actions pinned** to a commit, its tag in a comment; permissions read-only
  unless a job says otherwise; actionlint and zizmor hold both.

### web

`.github/workflows/web.yml`, a reusable workflow of stock steps
(`actions/setup-node` with its npm cache, `npm ci`, `jdx/mise-action`
without installing tools), whose commands are mise file tasks the Mac runs
too (`mise run web:<task>`, or the file itself in check.sh's image):

- `check` (`mise-tasks/web/check`): `npm run types` and
  `scripts/build/web_rules.py` regenerated, then `git diff --exit-code`;
  tsc (the app and every browser spec), ESLint, Prettier, knip, the
  layers, the build and its first-load budget. The page is uploaded as
  the artifact `web-dist`.
- `test` (`mise-tasks/web/test`): on a pull request, the tests its change
  reaches (Vitest's `--changed` against the merge's first parent, with
  `--passWithNoTests`); on any other run every Vitest test, in Vitest's
  default forks (no selection: the whole suite is about a minute and a
  half; threads were 76 s against 94 s but failed the two tests that set
  `process.env.TZ`, which a worker thread cannot change), its
  JUnit report through action-junit-report. `tests` runs those files or
  names alone.
- `generated` (`mise-tasks/web/generated`): every file the apps commit
  from design/, the OpenAPI documents and the engine's contract (the
  phones' API models and engine calls, `scripts/areas.yml`'s design
  generators, the app icons), regenerated, then `git diff --exit-code`.

### engine

`.github/workflows/engine.yml`: `dtolnay/rust-toolchain` at
`rust-toolchain.toml`'s channel, `Swatinem/rust-cache` (one shared key a
job, main saving), cargo-machete and cargo-nextest from
`taiki-e/install-action`, then mise file tasks:

- `lint` (`mise-tasks/engine/lint`): `engine_layers.py` (the README's crate
  table; cargo-deny's `[bans]` cannot hold the table itself, a crate's
  uses exactly rather than at most, nor route's options per user, so the
  script stays), `cargo fmt --check`, clippy with warnings denied,
  `cargo machete`.
- `test` (`mise-tasks/engine/test`): every crate's tests with
  `cargo nextest run --cargo-profile ci`, the contract test among them;
  `tests` passes nextest's own selection (`-p wingtip-weather metar`).
- `generated` (`mise-tasks/engine/generated`): the WebAssembly rebuilt in
  Docker and the licence notices, then `git diff --exit-code`, and
  the module's raw and gzipped budget (the task's own lines).

### CI autofix

CI does its own chores (the owner, 2026-12-05): a pull request from this
repository whose CI failed only on formatting or on generated files left
stale gets one commit that formats or regenerates them, and CI runs again
on it. `.github/workflows/ci-autofix.yml` runs on CI's `workflow_run`, in
three jobs (`scripts/ci/autofix.py` says each in full):

- `plan` reads the failed run. Every failed job's every failed step must be
  a chore, told by the mise task that failed and its last traced command
  (`set -x`) or its own words: Prettier (`web:check`'s `format:check`), the
  web's types and engine rules (`web:check`'s `git diff`), the phones' API
  models, engine calls, design generators and icons (`web:generated`), the
  WebAssembly and licences (`engine:generated`'s `git diff`, not its
  budget), rustfmt (`engine:lint`), ruff format (`guards:python-format`),
  SwiftFormat (`ios:lint`), ktlint (`android:check`) and Spotless
  (`gateway:test`). One other failure (a test, a lint, a budget) and
  nothing is done. Nor for a fork, a branch that has moved on since the
  failed commit, or the bot's own commit ("CI's chores only:"), so it
  never loops.
- `fix` runs the branch's own `scripts/dev/format.sh <language>` and the
  failed generating tasks on a machine with no token and `contents: read`,
  and uploads only their diff.
- `push`, from main's copy of the script on a fresh checkout, keeps of the
  diff a formatter's changes to the pull request's own files and a
  generator's changes among its task's outputs (made or removed there
  too), puts back the rest, refuses a mode change or rename, and pushes
  one commit with hooks off and no force. The push uses `MERGE_TOKEN`
  where set, so the pull request's CI starts as on any push; with
  `GITHUB_TOKEN` alone it dispatches ci.yml on the branch.

`scripts/ci/test_autofix.py` (in `guards:ci-scripts`) holds the reading of
a log and what a push may change; each rule's command and each output path
must be its task's own.

### Budgets lowered

A budget that only goes down follows what shrank without a person (the
owner, 2026-12-05): `.github/workflows/budgets.yml`, each night after the
night's CI (and by dispatch), builds main's web, and
`scripts/ci/lower_budgets.py` lowers the engine's WebAssembly budgets
(`mise-tasks/engine/generated`, to just over the committed module), the
web's first-load budget (`mise-tasks/web/check`, to 10 KB over the
night's build) and the duplicated tests' baseline (`test_dupes.py
--write`), each only where it would fall, never rising. What it lowered
goes into one pull request, `claude/budgets-down`, opened or updated by
`peter-evans/create-pull-request`, which merges itself once "CI passed"
(`auto-merge-agents.yml`). The build runs in a job with no token; only its
diff reaches the job that holds one (`MERGE_TOKEN` where set, so the pull
request's CI starts). The simplicity ratchet keeps no baseline (it reads
main live), and `ROUTE_LOAD_BUDGET` falls only on a wave's branch, so
neither is here. `scripts/ci/test_lower_budgets.py` holds that each
falls and none rises.

### Caches

**Main writes the big ones.** A cache saved from a branch is readable by
that ref alone and, saved in volume, pushes main's out of GitHub's 10 GB
limit. So the heavy caches are saved on main only: Swatinem/rust-cache
(`save-if` main), the iPhone's Xcode compilation cache and WingtipKit's
`.build` (`actions/cache/save` guarded by `github.ref == 'refs/heads/main'`),
setup-gradle at its default, which saves from the default branch only. The smaller ones are plain `actions/cache`
(the planner's `data/raw`, the Python requirements' downloads, the Swift
OpenAPI generator), and the package managers' (npm, uv, Maven) are their
setup actions' own. A key names its contents' inputs, never the commit or
the run (the iPhone's two add the commit only to save a fresh one beside the
last, restoring by prefix), so a night that changed nothing saves little.
Tools (Python, Node, uv, the linters) come from `jdx/mise-action` or the
stock setup actions over `.tool-versions`; Java stays setup-java's. GitHub
evicts the caches itself (10 GB, least recently used first). Main's full run
ends with `branch_prune.sh`, which deletes merged `claude/` branches (the
owner, 2026-11-30).

A build a pull request needs is kept by main, so the pull request reuses it:
the iPhone's logic's engine for Linux is keyed on the engine's sources, and
WingtipKit's `.build` on its `Package.resolved` and the Swift image, the
newest for its sources first (ios.yml's `logic`); the checkout's files keep
their last commit's times (`chetan/git-restore-mtime-action`) so a restored
`.build` recompiles only what changed.

### Versions

One version of each toolchain, in `.tool-versions` or the file that owns it;
[versions.md](versions.md) has the rules and where each pin lives. Renovate
(`renovate.json`, full mode) opens one pull request a week per ecosystem at
the weekend, at most three at once and two an hour, and automerges patch,
minor, digest and lock file updates once the required checks pass; a major
is its own pull request, merged by a person.
`scripts/build/toolchain.sh --check` (in `guards`) fails a copy that drifted.
A security fix merges itself at any size. Linux jobs run on `ubuntu-latest`;
the phones' on `xcode-27`, GitHub's Xcode 27 image, which has no
version-free label. No Xcode or Android NDK is pinned: each is the runner
image's own (the NDK `ANDROID_NDK_LATEST_HOME`, written for Gradle by
`build-android.sh`), and their versions are in the caches' keys. The test
devices are fixed.

### Sharing the runners

GitHub's free plan runs about 20 jobs at once for the whole account, the five
macOS jobs inside those 20; Linux is not a separate pool. So: one run per
branch at a time (`concurrency` in ci.yml and each area's workflow: a new push
or dispatch cancels the older run, except on main, whose runs queue); the
browser suite is 16 stack shards and 16 no-stack shards, so only a full run
or a deliberate dispatch starts it; one full iOS proof at a time; prove
narrowly. `scripts/dev/gh-pool.sh` shows what holds the runners, and `--room`
exits 1 when a macOS job is queued or room is short, before a full proof is
dispatched. A cancelled macOS job can keep its runner for minutes; a run that
will not end is force-cancelled and the proof dispatched on a branch of
another name.

### Hangs

A stalled step must fail fast and name itself, never wait out the job
(decision 0070: no stall sampler, no watchdog; what still hangs ends at the
job's `timeout-minutes`, set on every job). Downloads are bounded where they
happen: Maven's resolver gives up in a minute, three tries
(`services/gateway/.mvn/maven.config`), the emulator's boot at 300 seconds
(`emulator-boot-timeout`), the stack's start by `docker compose up --wait`
(`--wait-timeout` in `e2e:up` and `e2e:warm`), each iOS test at 6 minutes
(xcodebuild's `-default-test-execution-time-allowance` in `ios:test`: the
test fails by name, a spindump of its wait in the bundle, and the plan goes
on). Read
the number beside each in the workflow, and never raise one to get green.

### Tests ran

A job that runs no test is green while broken (2026-11-30: the browser suite
skipped on a full run, 2 of 197 specs type-checked, a stale string catalog
that stopped the iPhone's tests). Each test job's JUnit goes through one stock
action, `mikepenz/action-junit-report`: each failed test is an annotation
naming it, and `require_tests` makes none reported red (a full run and a
browser shard, not a pull request's `--changed`). The iPhone's shards report
through xcbeautify's JUnit and WingtipKit through `swift test`'s xunit, read
by the same action.

### Flaky tests

A flaky test is fixed, never retried for ever. Unit suites run in a new
random order every run (pytest-randomly, Vitest's `sequence.shuffle`) so
leftover state fails in the test that left it; both print their seed, and
`--randomly-seed=<n>` or `--sequence.seed=<n>` repeats an order. Shared
guards live in `services/planner/pytest_guards.py` and
`apps/web/src/test/guards.ts`. Browser tests get one retry on CI only
(`playwright.config.ts`); one that passes on retry is marked "flaky" in
Playwright's own report, with both tries' traces, and fails the run all the
same (`failOnFlakyTests`): a pass that needed a second go is fixed, not
counted green.

## Guards

`.github/workflows/guards.yml`, four jobs side by side, each step a mise
task in `mise-tasks/guards` that is a stock tool's command; the Mac runs
the same tasks (`mise run guards`, the pre-push hook; `mise run
guards:<task>` for one). Each rule is held against the merge base with
main (`BASE` overrides it): a finding main has is not reported, a new one
fails.

| Rule (CLAUDE.md) | Tool | Task |
|---|---|---|
| One home per constant or helper, no aviation figure outside the engine, the shared parts | Semgrep (`scripts/ci/semgrep/*.yml`), `--baseline-commit --disable-nosem`, in its own image | `semgrep` |
| No early reader (`\| head`, `\| grep -q`) under pipefail in scripts/ci and scripts/build | Semgrep (`pipefail.yml`, tested on `pipefail.bash`), on those files by name (`.semgrepignore` leaves `scripts/` out of the scan) | `semgrep` |
| No raw style value: the web's Tailwind classes and TypeScript, Android's Compose | Semgrep (`brand.yml`, tested by `semgrep --test` on `brand.tsx`, `brand.kt`) | `semgrep` |
| No raw style value: the web's CSS | Stylelint (`apps/web/stylelint.config.mjs`: `color-no-hex`, `color-named`, `function-disallowed-list`, `declaration-strict-value`) | `stylelint` |
| No secret in a committed HAR, no stray body, every answer as its OpenAPI document says ("HAR specs") | Vitest with Ajv (`apps/web/e2e/har.test.ts`) | `har` |
| No raw style value: SwiftUI | SwiftLint's `brand_*` custom rules (`apps/ios/.swiftlint.yml`, its baseline), in the iOS area | |
| No new copy-paste over 100 tokens | jscpd (`.jscpd.json`), `--baseline-from-ref BASE --fail-on-new-clones=0` | `jscpd` |
| No new file over 300 lines, no grown one over 400 | the task's own shell (`git`, `awk`) | `sizes` |
| No count above main's | The counts that are code patterns: Semgrep (`scripts/ci/semgrep/counts.yml`); the rest (a file's lines, the suppressions other tools keep, the tests' sleeps, which `.semgrepignore` leaves out): `simplicity_ratchet.py` | `semgrep`, `ratchet` |
| No duplicated test or journey | `test_dupes.py` (its cases: `test_test_dupes.py`) | `test-dupes` |
| Every job in "CI passed"'s needs, but the gate and the two that report it | yq over ci.yml's jobs and `passed`'s needs | `gates` |
| One version of each toolchain | `toolchain.sh --check` | `toolchain` |
| The shell and the workflows | ShellCheck, actionlint, zizmor | `shell`, `workflows` |
| Python's format, the legal pages, the site | `ruff format --check`, `legal_pages.py --check`, the site's build and check | `python-format`, `legal`, `site` |
| The infrastructure | cfn-lint, `infra/server/health_test.sh` (GNU date: CI's runner) | `infra` |
| No API break a released phone would meet | oasdiff's own action, each document against main's | (CI only) |

Our own scripts stay only where no stock tool says the same: the file
sizes (ESLint's `max-lines`, SwiftLint's `file_length` and detekt's
`LargeClass` hold one limit for every file; none tells a new file from an
old one), the ratchet's counts that are no code pattern, and the duplicated tests and
journeys. The gates are yq's query in the task, and the pipefail lint a
Semgrep rule (ShellCheck has no rule for it). None keeps a baseline file:
the size and ratchet checks read main's tree live, and the duplicate check
allows none (any finding fails). The
agents' edit-time hook (`scripts/dev/simplicity_hook.py`) runs Semgrep and
the file sizes on each file as it is written. ESLint, dependency-cruiser
and knip are the web's; SwiftLint (`apps/ios/.swiftlint.yml`) and detekt (its
Gradle plugin, `mise run android:check`) the phones'.

### API compatibility

oasdiff holds every OpenAPI document against main for a break a released
phone would meet. Before launch a break is fine: add oasdiff's line for it,
dated and with its reason, to `.github/api-breaks.txt`. After launch, make
the change additive (a new field or endpoint beside the old).

## Reproducing a failure

A failure is rerun where it failed, on GitHub, and narrowed to the test.
Its annotations name the failed tests (`mikepenz/action-junit-report`), and
the run's page lists each failed job with its artifacts. Locally only narrow
tests run; whole suites run on GitHub.

**On CI, in minutes, any area:** GitHub's "Re-run failed jobs" on the run
repeats exactly what failed. To run a test alone, dispatch the area's own
workflow with its `tests` input, in the area's own selector:

```
gh workflow run e2e.yml --ref <branch> -f tests="e2e/undo.spec.ts:53 --repeat-each=5"
gh workflow run ios.yml --ref <branch> -f tests="WingtipUITests/CardRuleTests" -f device=iPad
gh workflow run python.yml --ref <branch> -f tests="test_x"
```

The inputs, each described in its workflow's `on:` block: `web.yml` Vitest
files or names; `engine.yml` cargo nextest's own selection (`-p
wingtip-weather metar`); `python.yml` pytest's `-k`; `gateway.yml`
Surefire's `-Dtest`; `android.yml` Gradle `--tests` filters, and
`device-tests` for the emulator's AndroidJUnitRunner class filter (on the
phone alone); `ios.yml` `-only-testing` ids or WingtipKit's `swift test
--filter`, on `device` iPhone or iPad; `e2e.yml` Playwright's own
arguments, or `rerun=<run id>` for that run's failed tests (each shard's
`.last-run.json` artifact, `last-run-<n>`, with `--last-failed`), on one stack shard and one recorded runner, each running the
named tests of its own (a spec on recordings with no stack, the rest on
the stack). A dispatch with `tests` runs only that, with
no lint and no build of the rest (a `tests` run of `ios.yml` still builds the
app once).

**On the Mac, from a run's artifacts** (`scripts/dev/ci-artifact.sh <run>
--names` lists them; each is fetched once into `$TMPDIR/wingtip-ci-repro/`, which macOS clears):

| Failed | Command |
|---|---|
| a browser test | the run's merged HTML report (`playwright-report`, each failed test's trace in it): `npx playwright show-report <folder>`; to run it again, `mise run e2e:test <spec>:<line>` on a stack up with `e2e:up` (below), or the dispatch above with `--repeat-each` |
| an iOS test | `scripts/dev/repro-ios.sh <run> <Class/method> [--device iPhone-1\|iPad-2]`, from the red plan's result bundle and the run's `ios-products.tgz`, no build; `--list` names what failed |
| an Android instrumented test | `scripts/dev/repro-android.sh <run> <Class#method>`, from the run's `android-apks` and `android-reports-*`, on the Mac's emulator; `--list` likewise |
| a unit test | its tool's narrow command: Vitest `npx vitest run <file> -t "<name>" --sequence.seed=<seed>`, pytest `<path>::<test> -p randomly --randomly-seed=<seed>`, cargo `test -p <crate> <name> -- --exact`, Maven `TESTS=<Class> scripts/dev/check.sh gateway`, Gradle `--tests <class>`, `swift test --filter` |
| a job no test names | the area's tasks with the pull request's base: `BASE=origin/main scripts/dev/check.sh <area>` |
| a browser spec against CI's stack | `mise run e2e:build`, `e2e:warm`, `e2e:up`, `e2e:test <spec>`, `e2e:down`, briefly |

The two scripts' headers say what each needs (the same Xcode as CI's, one
emulator at most). `repro-ios.sh` refuses a Mac whose Xcode differs from the
job's; `repro-android.sh` runs the debug and androidTest APKs the build job
kept.

**What a red job keeps.** The browser suite keeps one merged HTML report
(`playwright-report`, each failed test's trace in it), and a red shard the
stack's logs (`stack-<n>`); a red iOS plan, or one whose test step ran out of the job's time left after the boot, its result bundle (`ios-<plan>`)
and the build's `ios-products.tgz`; the Android jobs their APKs and reports.
Retention is set where each is uploaded in its workflow: the traces, stack
logs and result bundles for days or weeks, the APKs and Android reports for
30 days, the hand-offs between jobs (the page, the wheel, the products' blob
reports) for a day. A test that passes on the Mac failed on timing or the
browser, not on what the planner answered: rerun it on CI with
`--repeat-each`.

### The same test, alone and on the Mac

A red test reproduces alone on the Mac only if nothing but the test decides
how it runs. Three things used to leak and are now fixed:

- **One account a worker, reset before each test** (`e2e/account.ts`). Specs
  once shared one developer account, so a test that wrote to it changed what
  every later test opened with. Each worker has its own developer, and the
  setup's session is put back to blank before each test. The addresses are
  developers only through `docker-compose.yml`'s `APP_DEVELOPER_EMAILS`
  (never production's).
- **CI's zone and language.** `playwright.config.ts` pins the browser's
  `timezoneId` and `locale` to UTC and en-US and Node's `TZ` to UTC, so dates
  agree whatever the Mac's zone.
- **CI's cores for the map's WebGL.** WebGL is software (SwiftShader) in CI's
  image and in the Mac's containers alike; what differs is the cores.
  `branch-specs.sh --cpu-gl` gives the browsers two CPUs
  and two workers, by themselves for a spec named map, 3d or terrain.

### iOS

`.github/workflows/ios.yml`, its steps mise's tasks (`mise-tasks/ios`), which
the Mac runs too (`scripts/dev/check.sh ios`). Xcode is the image's newest
stable (`maxim-lobanov/setup-xcode`, `latest-stable`; no pin). `build` runs
`xcodebuild build-for-testing` once for any simulator (`ios:build`) with
Xcode's compilation cache (`COMPILATION_CACHE_ENABLE_CACHING`, its store in
`actions/cache`, saved by main), and uploads the test products bundle
(`-testProductsPath`) as `ios-products.tgz`; SwiftFormat, SwiftLint, the
string catalog and the licences are checked after the upload, so a red one
still lets the tests run. `test` is a matrix over Xcode test plans
(`apps/ios/TestPlans`), one a runner: six plans for the account's five macOS
runners, so `iPhone-4`, last in the matrix, waits for the first free one
(iPad-1's, about 14 minutes in) rather than any plan passing the test step's
15 minutes: `xcodebuild test-without-building -testProductsPath … -testPlan`,
the simulator booted by xcodebuild by name, the report JUnit by xcbeautify
for `mikepenz/action-junit-report`, each test's line and time in the log as
it ends (not `--quiet`), so a step cut off at its time still says what ran.
The plans are balanced from measured test times, the slower of the busy
runs' result bundles (47508617591, 47513144335, 47092831017, 47354094831):
the iPhone's tests come to about 41 minutes on a busy runner, which three
plans could not hold inside the 15 (run 47508617591 lost iPhone-1 and
iPhone-3 to it, 47513144335 iPhone-3, whose share had grown to every
AccessibilityXXL card test), so four take about 10 to 11 minutes each,
after some 1.5 minutes of xcodebuild's start: `iPhone-1`, `iPhone-2` and
`iPhone-4` each list audits, a share of the card rule's tests and a few
whole classes by name, and `iPhone-3` is the unit tests and every other UI
test (it skips what the other three select, so a new class or test lands
there; one over a minute is listed in the shortest plan instead); `iPad-1`
and `iPad-2` the tests whose screen differs on the iPad (the sidebar, the
inspector, the menu bar's keys, the documents reader, the card rule's ways
back, the sidebar's audit), each listed by name: a new iPad test is added
to the shorter. `Wingtip` is every test, the scheme's
default, which a dispatch's `tests` narrows (`-only-testing`) on its
`device`. `logic` runs WingtipKit's `swift test` in the Swift image
(docs/NATIVE.md) on every run; the app's build and simulators wait for the
night.

### Android

`.github/workflows/android.yml`, stock, each step a mise task in
`mise-tasks/android/` that the Mac runs the same way (`mise run
android:<task>`). `engine` builds the engine's libraries once (cargo-ndk
from taiki-e/install-action, Swatinem/rust-cache shared and saved by main,
`build-android.sh`) and hands them on as the artifact `android-engine`:
every ABI when the emulator or `release` runs, x86_64 alone otherwise,
since the unit tests and lint need only the Kotlin bindings read from one
library.
rust-cache's key leaves out its environment hash, which counted whatever
toolchains the runner image carried and so missed main's cache.
Then `build`, on setup-java and setup-gradle's own cache, runs one Gradle
invocation (`android:check` with more tasks after `--`), which Gradle
schedules side by side on one configuration and one Kotlin compile
(build cache, configuration cache and parallel builds on in
`gradle.properties`): ktlint, detekt and `testDebugUnitTest` (the `tests`
input takes Gradle `--tests` filters and runs them alone), `lintDebug`,
and with `full`, or on a push, the debug and androidTest APKs (kept as
`android-apks` for `repro-android.sh`). On those APKs the same job runs
Gradle's `connectedDebugAndroidTest` on a phone emulator (every test) and
then a tablet's (the `@LargeScreen` ones) on
reactivecircus/android-emulator-runner (KVM opened as its README says; the
`device-tests` input builds the APKs alone and takes AndroidJUnitRunner's
class filter, on the phone alone). Beside it, `release` (R8's
benchmarkRelease build and `ReleaseEngineTest`). The store's release
build and its 16 KB check are release.yml's (`mise run android:release`).
The APKs carry the engine for every ABI, so `repro-android.sh` runs them on
the Mac's arm64 emulator too.

## e2e

The browser suite (`.github/workflows/e2e.yml`) is Playwright's own CI
recipe ([playwright.dev/docs/ci](https://playwright.dev/docs/ci),
[test-sharding](https://playwright.dev/docs/test-sharding)) against the whole
stack, each step a mise task (`mise-tasks/e2e`) the Mac runs too:

1. **images**: `docker/bake-action` bakes the gateway, the planner and the
   weather service straight from `docker-compose.yml`'s builds (Bake reads
   a compose file as it is), tagged by `infra/docker-compose.ci.yml`'s
   `image:` (`E2E_REGISTRY`/`<name>:e2e-<sha>`); `.github/images.hcl`
   adds only each image's cache, GitHub's (`type=gha`) and main's
   `:buildcache`. Each is pushed to GHCR, zstd. The packages are public:
   the shards pull them with no login. The Mac's `mise run e2e:build`
   bakes the same two compose files with `--load`.
2. **warm**: the planner's `data/raw` in one `actions/cache` step, keyed by
   the ISO week and the hash of the ground lists and fixtures. On a miss,
   last week's is restored and `mise run e2e:warm` fetches what is missing
   and warms the planner once, with a way out; the post step saves it.
3. **test**: 16 shards, each `mise run e2e:up` (`docker compose up --wait`:
   every service healthy, the planner once it says it is warm) and `mise run
   e2e:test --shard=<i>/16`. `fullyParallel` splits by test, two workers a
   shard (the stack shares the runner's four cores). Each shard uploads its
   blob report; a red one the stack's logs.
4. **recorded**: the specs on recordings with no stack ("No-stack
   specs"), 16 shards of `mise run e2e:recorded --shard=<i>/16`, two
   browsers each (at four, three tests went red on time and layout), the page copied out of the gateway's image; the stack's
   shards leave those tests out (`recorded-specs.mjs --stack-grep`). A
   dispatch's `tests` runs on one of each, `e2e:recorded` taking the specs
   it names that are on recordings and nothing if none is.
   Both read the page from the **page** job: `vite build` once on the
   runner, as main's web build, handed over as the artifact `page` and
   mounted over the gateway image's (whose own build of the same tree
   loaded 16% more JavaScript on a route link).
   Playwright's image (`mcr.microsoft.com/playwright:v<version>-noble`,
   the version **page** reads from `apps/web/package.json`) is each test
   and recorded shard's `services:` entry, never run: the runner pulls it
   as it starts the job, retrying a failed fetch, where the mise task's
   own `docker run` gave up on one reset from MCR (run 47198275004).
5. **report**: `npx playwright merge-reports` makes one HTML report
   (`playwright-report`, each failure's trace in it) and the JUnit file
   `mikepenz/action-junit-report` annotates.

**A pull request** (`changed`, when the web or e2e filter matched) runs
only the specs **reached** lists: Playwright's own `--only-changed` against
the merge's first parent (it walks the specs' import graph in Node, so a
change to a component the specs only reach through the page picks none,
and one to `e2e/test.ts` picks them all), once
(`--no-deps`: the setup project runs with any of them), and the specs it
adds or edits (`git diff --diff-filter=AMR`) three times with
`--repeat-each=3`, so a flaky new test can't merge while a helper's change
reaches the suite only once. Each set, on the stack and on recordings, gets
as many shards as its tests fill, 25 on the stack (about three minutes at
two workers) and 100 on recordings, up to the full run's 16; an empty set
starts no runner. Unless the
change reaches the stack's images (the `stack` filter), the shards pull
main's `:latest` and nothing is built.

`full` adds every iPhone and iPad size of the iOS audit (`IOS_AUDIT`);
`tests` runs Playwright's own arguments (`e2e/undo.spec.ts:53
--repeat-each=5`) on one stack shard, a test on recordings too.

## No live internet

Every CI failure must reproduce on the Mac (the owner, 2026-11-30), so
nothing a browser test reads may come from outside the stack:

- **The page.** On CI (and in `branch-specs.sh`), `e2e/outside.ts` answers
  every request to a host but the stack's own: map tile hosts get a blank
  pixel (the suite asserts structure, never pixels) and any other host is
  refused, failing the test with it named.
- **The stack.** The weather service replays its recording
  (`WEATHER_REPLAY_ONLY`), the planner reads the warmed `data/raw` with
  refreshes off (`infra/docker-compose.ci.yml`), live feeds' keys are unset
  and ingest is not in the stack.
- **Closed.** Docker's own isolation: the stack's network is internal
  (`infra/docker-compose.ci.yml`), so no service reaches a host outside it,
  from its start; only `e2e:warm` opens it (`E2E_INTERNAL=false`). The
  browsers run in Playwright's image in the gateway's network
  (`network_mode: service:gateway`), so the page is `http://localhost:8080`
  and the inbox `mailpit:8025`, with GLib's base network monitor
  (`GIO_USE_NETWORK_MONITOR=base`), as WebKit takes a network with no
  default route for no network at all (`navigator.onLine` false). A spec
  that needs an outside answer fails where the planner says what it could
  not fetch; its answer goes into the warmed data, a recording or a
  fixture, never a way back out. The ground under the suite's routes is the
  USGS 3DEP tiles and terrain tiles of 18 one-degree cells
  (`e2e/fixtures/dem-tiles.txt`, `terrain-tiles.txt`; about 1 GB), which
  `e2e:warm` alone fetches; the heights recorded in `elevation_cache.csv`
  (some outside those cells) are joined to the warmed data's; and the
  places near the suite's fields are Overture's answers as the planner kept
  them (`e2e/fixtures/overture_places`).

## Recorded planner answers

`e2e/fixtures/planner.ts` (the `planner` fixture of `e2e/test.ts`) answers a
spec's `/api/planner/*` asks from JSON under `e2e/recorded/`. Each recording
is listed in the fixture's `Recordings` and `tsc -p tsconfig.e2e.json` (the
web area) checks it against the generated `src/lib/api/schema.d.ts`, so a
field the planner renames fails there, not as a blank page. `planner.routes()`
answers any recorded route; a route nobody recorded goes to the stack, so a
spec's first run logs what it still asks. Record one with
`scripts/dev/record-route.py` (its header has the options: stops joined by `+`,
`--brief`, `--fields`, `--search`, `--index`). Every ask that takes a time is
recorded with `depart` at `NOON`, so the plan reads as the page's day. When the
stack's cycle moves on, bump `NOON` and `CYCLE` in `e2e/test.ts` together, run
`tsc -p tsconfig.e2e.json`, and commit the recordings with the change that
needed them.

## No-stack specs

A spec on recordings needs no stack: `E2E_NO_STACK=1` (`e2e/noStack.ts`, an
auto fixture of `e2e/test.ts`) answers every request to the page's host from
files, after the spec's own routes and the planner fixture's:

- **the page** from a build (`E2E_PAGE`, else `apps/web/dist`), served as the
  gateway serves it;
- **the planner's routes** from `planner.routes()`;
- **the gateway** from the developer's answers recorded off the live stack
  (`e2e/recorded/gateway.json`, checked against
  `services/gateway/openapi.json`), held per test by
  `e2e/fixtures/gateway.ts`: a write changes that test's copy alone, so no
  test sees another's and none needs a sign-in;
- **the map and the rest** from `e2e/fixtures/mapLayers.ts` and the other
  recordings under `e2e/recorded/`, blank pixels for pictures;
- **a spec's own asks** (`route.fetch()`, `page.request`) from
  `e2e/noStackServer.ts`, Playwright's `globalSetup` with no stack.

What none of them answers is refused, and the test fails naming each method
and path, so a new ask is seen the first time. Record more with
`scripts/dev/record-stackless.py`; a red's `error-context.md` names what it
asked. On CI the browsers run in their image on an internal Docker network
with no way out, and the page is told it is online (Chromium and WebKit with no
way out say they are not).

**Which specs.** `apps/web/scripts/recorded-specs.mjs` works it out from the
specs themselves: a spec whose top-level `test.beforeEach` asks the planner
fixture is on recordings, unless it signs a pilot in by the emailed link.
Those tests not tagged `@e2e` run with no stack, on the Mac
(`branch-specs.sh`) and on CI (e2e.yml's `recorded`); the stack's shards
leave them out with `--stack-grep`, so each test runs in one place.

## HAR specs

The stock way to the same end, taking over from the recordings above one
spec at a time: a spec with `test.use({ har: true })` (`e2e/test.ts`) is
answered by Playwright's own `context.routeFromHAR` (`e2e/har.ts`). One HAR
a test and project, `e2e/har/<spec>.<project>-<test>.har`, all in the one
folder, their bodies in `e2e/har/_bodies/` by their hash and shared by every
spec (Playwright reads a body only from inside its HAR's folder). The page is
vite's preview of the build (`E2E_PAGE`, else `dist`), Playwright's
`webServer` on :4198, recording and replaying alike, since a HAR entry is
found by its whole URL (a run of `scripts/dev/branch-specs.sh` serves it on
a port of its own, `E2E_HAR_PORT`, and the asks are put back on :4198). The
chart's tiles and the planner's pictures are a blank pixel, the ground one
flat tile, and the page's diagnostics a 204; the overlay archive (read by
byte range, of which a HAR keeps only the first) and the airports in view
(a different answer for every box and every hour's weather) are answered as
with no stack (`fixtures/mapLayers.ts`'s `answerMapLayer`): none of them in
a HAR.

Every `/api/` ask is the test's HAR's, after the spec's own `page.route`
answers, found as Playwright's lookup finds it: by its whole URL, method and
body. **An ask the HAR does not hold fails the test**, each one named. So
that lookup works as it comes, the page asks the same in every run, recording
or replaying:

- a route's course and checkpoints carry the chart's cycle (`c`), asked
  ahead only once the chart has answered (`lib/queryClient`'s
  `prefetchCourse`, as `usePlan` asks them), where one went without it
  before the chart's answer and the page's own with it;
- the briefing is asked in steps its answers decide (`useRouteBriefing`):
  the route alone first, then, once that is in, with the nav log's ETE and
  legs when they are whole (or will not be), where a 250 ms wait had it
  asked with the ETE alone on the way, or not, as the checkpoints fell;
  and the NOTAMs that matter are ranked once the plan has settled, its
  time, altitude and runways into the wind the ones it keeps
  (`lib/briefPlan`'s `settled`), not again with each as it came, and a
  debriefed approach's transition once all of them are drawn
  (`ApproachDebrief`);
- the map's middle, which the search page's Nearest is asked of, is left
  where it was by a move that only takes the sheet's room
  (`lib/map/gl/camera`'s `room`, `lib/map/mapCentre`): asked again for
  every height the sheet came to rest at, before a card over it or after;
- no read ahead (the Recents and Saved planned at idle, Fly Here's nav log
  before the tap, `ahead=true`): a HAR spec's page is on a connection the
  pilot asked to spare (`saveData`), as whether it fell idle for one was
  as the frames fell;
- an ask the page lets go of before its answer is whole (a nav log's
  stream cut by the next route or a `page.goto`) is kept as never answered
  (status -1), which Playwright's replay leaves hanging, as the stack did,
  where an answer at once took the page on to asks the recording never
  reached;
- what a spec's own steps race the page to (the planner's search under a
  pick made on Enter, the route two pasted words make before Enter puts
  the third in, the bare planner `setMap3d` leaves at once) never comes,
  the spec's own `page.route` holding or refusing it, as
  `route-fields.spec` does the search; and a spec that leaves the page as
  it loads waits for what it would ask first (`search-desk.spec`'s
  Nearest);
- the one thing put the same before the lookup (`asRecorded`, a context
  route that falls back with the URL changed, `route.fallback({ url })`):
  an instant in a query (a forecast "at" an arrival, an alternate's ETA)
  goes on its hour, since the page's day runs on from NOON with the test's
  seconds, which the recording, waiting on the stack, spends more of
  (`page.clock` would hold them, but installed it fakes the page's timers
  and performance; `e2e/test.ts`, `dayFrom`); and a run's own port goes
  back to the recorded one.

Record a spec's HARs on the live stack, its page built (`vite build`), CPU
throttled as CI's runner (`E2E_CPU_THROTTLE=1.5`, as `branch-specs.sh`):

```
docker run --rm --network host --ipc=host -e CI=1 -e HAR_UPDATE=1 -e E2E_CPU_THROTTLE=1.5 \
  -e MAILPIT_URL=http://localhost:8025 -e MAILPIT_UI_AUTH=… -v "$PWD:/repo" -w /repo/apps/web \
  mcr.microsoft.com/playwright:v<version>-noble npx playwright test e2e/<spec>.spec.ts --retries=0
```

Each test records into its own output folder, and its teardown, once the
page's asks have been answered and none asked for two seconds (what the
stack was still working out as the test ended, which the replay answers
within it), writes the HAR fit to commit: no answer of the spec's own
(`page.route`'s fulfil, which it answers again on replay) but the chart's
pinned cycle, no `cookie`, `set-cookie`, `authorization`, XSRF or
session header, nor the gateway's identity headers (`SECRET_HEADER`), no
`date` or request id, a repeated ask once, an ask the page gave up on
before its answer came after any answer to the same, and its bodies copied
into the store; a test that skips itself on a project records none. `guards:har` (`e2e/har.test.ts`, on every pull request) fails on a
secret header, on a body named and missing or stored and named by no HAR
(`git rm` those after recording again), and on a JSON answer that no longer
fits the planner's or the gateway's OpenAPI document, which takes over from
`fixtures/planner.ts`'s compile-time check as the recordings go.

`recorded-specs.mjs` lists a HAR spec with the specs on recordings, so it runs
with no stack (`mise run e2e:recorded`) and the stack's shards leave it out.
A spec's `route.fetch()` goes from Node straight to the network, past every
route and so past the HAR: a spec that changes part of an answer asks
`harFetch(route)` (`e2e/harFetch.ts`) instead, and changes it as before.
Recording, it is `route.fetch()` of the ask as the HARs key it, its answer
kept in the test's HAR as an `_apiRequest` entry (after the page's own, which
the page's lookup takes first), its body in the store; replaying, it is that
answer, found by the same rules as the page's (the ask as recorded, then
method, URL and a POST's body), handed back as Playwright's own
`APIResponse` from a server of the worker's, as `route.fulfill({ response })`
reads one. One no HAR holds fails the test, named. Outside a `har` spec it is
`route.fetch()`.

**The night records them again** (`ci.yml`'s nightly run passes `record`
to `e2e.yml`, whose `har` job): on the night's own stack (`mise run e2e:up`,
its images, page and warmed data as the shards'), `mise run e2e:har` runs
every HAR spec with `HAR_UPDATE=1` (Playwright's `update`, `updateMode:
"minimal"`), removes the bodies no HAR names any more, and replays each
spec once with no stack (`e2e:recorded`); green, the HAR folder is the
`har-recorded` artifact. `ci.yml`'s `har-pr` job, the only one of the
night's that may write (`contents` and `pull-requests`), opens or brings up
to date one pull request, `claude/har-recorded`, with every HAR and body
that changed (peter-evans/create-pull-request, pinned by digest; the
owner's `MERGE_TOKEN` where there is one, so its CI runs), and opens none
when nothing changed. It merges as any agent's does once "CI passed" is
green.
