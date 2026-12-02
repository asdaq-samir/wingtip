# CI

This page holds the why and the how. It names no run, no timing and no
version: those go stale, and the code is the record. For what a job does
step by step, read `.github/workflows/ci.yml` and the header of the
`scripts/ci/<name>` it runs; for versions, [versions.md](versions.md) and
`.tool-versions`. The decisions behind it: 0034 (lean CI), 0068 (one CI, one
job per area), 0069 (fast, reproducible), 0070 (stock reporting, no
watchdog).

## How CI works

One workflow, `.github/workflows/ci.yml`, one job per area. Each job runs one
script, `scripts/ci/<area>.sh`, and the Mac runs the same script
(`scripts/dev/check.sh <area>`), so a red job is reproduced with the command
it ran. Every job runs on GitHub's own runners. `.github/filters.yml` is the
one table of which area a path reaches (`scripts/areas.py` reads it for the
Mac); a change to CI itself reaches every area. The engine reaches the web,
the Python and the phones only through what it builds into them (the
committed WebAssembly, the contract, the bindings), so a rule change runs
every caller and a test-only change in a crate runs the engine alone.

Inside a job the tools' own selection runs only what the change reaches,
held against `BASE`, the merge's first parent (`HEAD^1`, so a two-deep
checkout is enough): Vitest `--changed`, pytest-testmon, nextest's
`rdeps()`, `test_reach.py` for Maven and Gradle. An empty `BASE` runs
everything. `DRY_RUN=1 CHANGED=<file of paths>` prints what a script would
run for a diff.

"CI passed" is the one check main requires. It waits for every area that
ran; an area not reached is skipped and counts for nothing.

## The tiers

| Event | What runs, and why |
|---|---|
| Pull request | `guards` and each area its paths reach, each only on what changed. Browser specs it reaches run on recordings with no stack (`e2e-recorded`); the stack's suite and the phones' builds wait for the night. The goal is a merge gate of minutes, since the stack's suite gated merges for weeks (the owner, 2026-11-29). |
| Push to main | Tests nothing again. It builds the deploy images when their inputs changed, the browser suite's images by key, and the caches pull requests read ("Caches"). |
| The night | GitHub's own schedule at 08:47 UTC (ci.yml's `schedule`), with `full`: every test of every area, the stack's browser suite, the iPhone and iPad and the Android emulator among them. A red night is GitHub's red mark on main and its failure email (decision 0071). |
| A dispatch | `gh workflow run ci.yml --ref <branch>` with `full`, `areas: "ios,android"` (those areas alone, each in full, so one proof takes no runner from the others), or `tests:` ("Reproducing a failure"). The inputs are described in ci.yml's `on:` block. |

Other workflows: `release.yml` (the phones to TestFlight with fastlane's
`pilot` and Play's internal track with r0adkll/upload-google-play,
from main), `auto-merge-agents.yml` (merges a `claude/` pull request
once "CI passed"), `claude-review.yml` (on its label), `codeql.yml` (weekly).

### Validating a wave

A wave's pull request to `main` is its validation (decision 0068, which
deleted `validate-wave.yml`): "CI passed" waits for every area the wave
reaches, the browser specs and the phones' unit tests among them. The
heavy tier (the stack's suite, both phones in full) is the night, or a
dispatch on the wave's branch for a change to CI itself. Prove a branch
narrowly with `areas` and `tests`; a full every-area proof is for a change to
CI. Nothing merges red; the pull request merges by itself once green.

### The night

The night runs everything (`full`), whatever changed: no reach from the
last green night (decision 0071).

## The areas

One job per area; the script's header says what it runs.

| Job | Script | Note |
|---|---|---|
| `changes` | `areas.py` | which areas run |
| `guards` | `guards.yml` (mise tasks `guards:*`) | the repository's rules ("Guards") |
| `web` (`web.yml`) | `mise-tasks/web/*` | see "web" below |
| `e2e` (`e2e.yml`) | `mise-tasks/e2e` | the browser suite, on the stack and with no stack, Playwright's own sharding; see "e2e" |
| `engine` (`engine.yml`) | `mise-tasks/engine/*` | see "engine" below |
| `python.yml`: `wheel`, `test (<package>)` | `mise-tasks/services/<package>` | the engine's wheel once, then each package's ruff, import-linter and every pytest test ("Python and the gateway") |
| `gateway.yml`: `test` | `mise-tasks/gateway/test` | Spotless and every JUnit class, one shared Postgres ("Python and the gateway") |
| `ios` (`.github/workflows/ios.yml`) | `mise run ios:<task>` (`mise-tasks/ios`) | `logic`, WingtipKit's `swift test` on Linux, on every run reaching the iPhone; `build` and `test`, the night only; see "iOS" |
| `android` | `.github/workflows/android.yml` (`mise run android:<task>`) | the night only; see "Android" |
| `images` | | main's push only |
| `passed` | `ci_gates.py` keeps its list whole | the gate |
| `branch-prune` | `branch_prune.sh` | main's full run: merged `claude/` branches deleted |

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
- **Fail fast** in every script (`set -e`, Maven `-ff`). No retry hides a
  failure except Playwright's one retry on CI, and no timeout is raised to
  get green.
- **Never build what did not change.** Caches are keyed by the lockfile, the
  `.tool-versions` lines the job uses (not the whole file) and the sources.
  A cache more than one job reads is one composite action under
  `.github/actions/`, its key and paths written once.
- **Local equals CI.** `scripts/dev/check.sh <area>` runs the same script (in
  Docker where the Mac lacks the tool); `all-changed` runs the guards and
  every area the branch reaches. The pre-push hook runs only the guards and
  the generated files, leaving the unit tests to the pull request.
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
- `test` (`mise-tasks/web/test`): every Vitest test on every run, in Vitest's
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
  `wasm_size.py`'s budget.

### Caches

**Main writes, every other ref reads.** A cache saved from a branch is
readable by that ref alone and, saved in volume, pushes main's out of GitHub's
10 GB limit. So every cache is `actions/cache/restore`, saved by an
`actions/cache/save` step guarded by `github.ref == 'refs/heads/main'`
(main's push, the night); setup-gradle is read-only and sccache
`READ_ONLY` off main. A key names its contents' inputs, never the commit or
the run, so a night that changed nothing saves nothing. Tools (Python, Node,
uv, the linters) come from one composite action, `.github/actions/tools`
(jdx/mise-action over the `.tool-versions` names a job lists); Java stays
setup-java's. GitHub evicts the caches itself (10 GB, least recently used
first). Main's full run ends with `branch_prune.sh`, which deletes merged
`claude/` branches (the owner, 2026-11-30).

A build a pull request needs is kept by main, so the pull request reuses it:
main's push (`caches`) builds the iPhone's logic's engine for Linux, keyed
on the engine's sources, and WingtipKit's `.build`, keyed on its
`Package.resolved` and the Swift image, the newest for its sources
first (ios.yml's `logic`); the checkout's files keep their last commit's
times (`chetan/git-restore-mtime-action`) so a restored `.build`
recompiles only what changed.

### Versions

One version of each toolchain, in `.tool-versions` or the file that owns it;
[versions.md](versions.md) has the rules and where each pin lives. Renovate
opens one pull request at a time (`renovate.json`) and automerges minor and
patch updates once CI passes; a major waits for a tick in its dashboard.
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
branch at a time (`concurrency` in ci.yml, a new push or dispatch cancels the
older run); the recorded browser shards are 8 on a pull request and 16
otherwise (`RECORDED_RUNNERS`); one full iOS proof at a time; prove narrowly.
`scripts/dev/gh-pool.sh` shows what holds the runners, and `--room` exits 1
when a macOS job is queued or room is short, before a full proof is
dispatched. A cancelled macOS job can keep its runner for minutes; a run that
will not end is force-cancelled and the proof dispatched on a branch of
another name.

### Hangs

A stalled step must fail fast and name itself, never wait out the job
(decision 0070: no stall sampler, no watchdog; what still hangs ends at the
job's `timeout-minutes`). Downloads are bounded where they happen: wget
(`scripts/ci/wgetrc` through `lib.sh`'s `WGETRC`), git, npm and Maven in ci.yml's
`env`, curl with `--max-time` and `--retry`. Steps that can hang carry a
limit of about three times their normal time, below the job's (an artifact
download, the emulator's boot, the stack's start, the planner's warm-up);
read the number beside each in ci.yml and the actions, and never raise one to
get green.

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
Playwright's own report: it does not fail the run.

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
| No raw style value: the web's Tailwind classes and TypeScript, Android's Compose | Semgrep (`brand.yml`, tested by `semgrep --test` on `brand.tsx`, `brand.kt`) | `semgrep` |
| No raw style value: the web's CSS | Stylelint (`apps/web/stylelint.config.mjs`: `color-no-hex`, `color-named`, `function-disallowed-list`, `declaration-strict-value`) | `stylelint` |
| No raw style value: SwiftUI | SwiftLint's `brand_*` custom rules (`apps/ios/.swiftlint.yml`, its baseline), in the iOS area | |
| No new copy-paste over 100 tokens | jscpd (`.jscpd.json`), `--baseline-from-ref BASE --fail-on-new-clones=0` | `jscpd` |
| No new file over 300 lines, no grown one over 400 | `file_sizes.py` | `sizes` |
| No count above main's | `simplicity_ratchet.py` | `ratchet` |
| No duplicated test or journey | `test_dupes.py` | `test-dupes` |
| Every job in "CI passed"'s needs; no early reader under pipefail; CI's scripts fail loud | `ci_gates.py`, `pipe_lint.py`, `unittest discover` over `scripts/ci/test_*.py` | `ci-scripts` |
| One version of each toolchain | `toolchain.sh --check` | `toolchain` |
| The shell and the workflows | ShellCheck, actionlint, zizmor | `shell`, `workflows` |
| Python's format, the legal pages, the site | `ruff format --check`, `legal_pages.py --check`, the site's build and check | `python-format`, `legal`, `site` |
| The infrastructure | cfn-lint, `health_sh_test.sh` (GNU date: CI's runner) | `infra` |
| No API break a released phone would meet | oasdiff's own action, each document against main's | (CI only) |

Our own scripts stay only where no stock tool says the same: the file
sizes (ESLint's `max-lines`, SwiftLint's `file_length` and detekt's
`LargeClass` hold one limit for every file; none tells a new file from an
old one), the ratchet's counts, the duplicated tests and journeys, the
gates (actionlint does not read one job's needs against the others), and
the pipefail lint (ShellCheck has no rule for it). The size, ratchet and
duplicate checks keep no baseline file: each reads main's tree live. The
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

Every failure is one command. A job's log ends with `rerun on the Mac:
scripts/dev/check.sh <area>` (`lib.sh`'s `failed`), its annotations name the
failed tests, and the run's page lists each failed job with its artifacts.
Locally only narrow tests run; whole suites run on GitHub.

**On CI, in minutes, any area:** the dispatch input `tests`, each selector
prefixed by its area:

```
gh workflow run ci.yml --ref <branch> -f tests="ios:CardRuleTests py:planner:tests/test_x.py::test_y"
```

`scripts/ci/rerun.py` (its header lists the selectors: `e2e:`, `ios:`,
`android:`, `py:`, `engine:`, `java:`, `web:`) routes them, runs only those
areas with no lint and the build reused, and fails named on a selector that
matches nothing. Add `-f repeat=3` for a browser spec.

**On the Mac, from a run's artifacts** (`scripts/dev/ci-artifact.sh <run>
--names` lists them; each is fetched once into `$TMPDIR/wingtip-ci-repro/`, which macOS clears):

| Failed | Command |
|---|---|
| a browser test | `scripts/dev/repro.sh <run> <file>:<line> [--project <p>]`, no stack, from the run's HAR |
| an iOS test | `scripts/dev/repro-ios.sh <run> <Class/method> [--device iPhone-1\|iPad-2]` (the plan); `--list` names what failed |
| an Android instrumented test | `scripts/dev/repro-android.sh <run> <Class#method>`; `--list` likewise |
| a unit test | its tool's narrow command: Vitest `npx vitest run <file> -t "<name>" --sequence.seed=<seed>`, pytest `<path>::<test> -p randomly --randomly-seed=<seed>`, cargo `test -p <crate> <name> -- --exact`, Maven `TESTS=<Class> scripts/dev/check.sh java`, Gradle `--tests <class>`, `swift test --filter` |
| a job no test names | the area's script with the pull request's base: `BASE=origin/main scripts/dev/check.sh <area>` |
| a browser spec against CI's stack | `mise run e2e:build`, `e2e:warm`, `e2e:up`, `e2e:test <spec>`, `e2e:down`, briefly |

The scripts' headers say what each needs (the same Xcode as CI's, one
emulator at most). `repro-ios.sh` and `repro-android.sh` refuse a Mac that
differs from the job's in the thing that would change the result.

**What a red job keeps.** The browser suite keeps one merged HTML report
(`playwright-report`), each failed test's trace in it, and a red shard the
stack's logs (`stack-<n>`); a red
iOS shard its result bundle; the Android run its APKs and reports. Only red
jobs keep artifacts for weeks (retention is set where each is uploaded in
ci.yml); a green job's keep their own days. A test that passes on the Mac
failed on timing or the browser, not on what the planner answered: rerun it
on CI with `repeat`.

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
(`apps/ios/TestPlans`), one a runner, five for the account's five macOS
runners: `xcodebuild test-without-building -testProductsPath … -testPlan`,
the simulator booted by xcodebuild by name, the report JUnit by xcbeautify
for `mikepenz/action-junit-report`. The plans are balanced by hand from
main's class times (run 46928446528, about 9.3 minutes of tests each):
`iPhone-1` the audits, `iPhone-2` the unit tests, the card rule's largest
text and its page-back test and the card scroll, `iPhone-3` every other UI
test (it skips what the other two select, so a new class or test lands
there); `iPad-1` and `iPad-2` the tests whose screen differs on the iPad
(the sidebar, the inspector, the menu bar's keys, the documents reader, the
card rule's ways back, the sidebar's audit), each listed by name: a new
iPad test is added to the shorter. `Wingtip` is every test, the scheme's
default, which a dispatch's `tests` narrows (`-only-testing`) on its
`device`. `logic` runs WingtipKit's `swift test` in the Swift image
(docs/NATIVE.md) on every run; the app's build and simulators wait for the
night.

### Android

`.github/workflows/android.yml`, stock, each step a mise task in
`mise-tasks/android/` that the Mac runs the same way (`mise run
android:<task>`). `engine` builds the engine's libraries once (cargo-ndk
from taiki-e/install-action, Swatinem/rust-cache shared and saved by main,
`build-android.sh`) and hands them on as the artifact `android-engine`.
Then, side by side, on setup-java and setup-gradle's own cache (Gradle's
build cache, configuration cache and parallel builds on in
`gradle.properties`): `check` (ktlint, detekt, `testDebugUnitTest`; the
`tests` input takes Gradle `--tests` filters), `lint` (`lintDebug`), and
with `full`: `device`, which assembles the debug and androidTest APKs once
(kept as `android-apks` for `repro-android.sh`) and runs Gradle's
`connectedDebugAndroidTest` on a phone emulator (every test) and then a
tablet's (the `@LargeScreen` ones) on reactivecircus/android-emulator-runner
(KVM opened as its README says; the `device-tests` input takes
AndroidJUnitRunner's class filter, on the phone alone), and `release`
(R8's benchmarkRelease build and `ReleaseEngineTest`). The store's release
build and its 16 KB check are release.yml's (`mise run android:release`).
The APKs carry the engine for every ABI, so `repro-android.sh` runs them on
the Mac's arm64 emulator too.

## e2e

The browser suite (`.github/workflows/e2e.yml`) is Playwright's own CI
recipe ([playwright.dev/docs/ci](https://playwright.dev/docs/ci),
[test-sharding](https://playwright.dev/docs/test-sharding)) against the whole
stack, each step a mise task (`mise-tasks/e2e`) the Mac runs too:

1. **images**: `docker/bake-action` bakes `.github/ci-images.hcl` (the
   gateway; the planner; the weather
   service) from the commit, reading GitHub's cache (`type=gha`) and main's
   `:buildcache`, and pushes each to GHCR as `<name>:e2e-<sha>`. The
   packages are public: the shards pull them with no login.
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
   shards leave those tests out (`recorded-specs.mjs --stack-grep`).
   Both read the page from the **page** job: `vite build` once on the
   runner, as main's web build, handed over as the artifact `page` and
   mounted over the gateway image's (whose own build of the same tree
   loaded 16% more JavaScript on a route link).
5. **report**: `npx playwright merge-reports` makes one HTML report
   (`playwright-report`, each failure's trace in it) and the JUnit file
   `mikepenz/action-junit-report` annotates.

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
