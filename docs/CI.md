# CI

## How CI works

One workflow, `.github/workflows/ci.yml`, with one job per area (decision
0068; what changed on 2026-11-30 and its measurements: decision 0069). Each job runs one script, `scripts/ci/<area>.sh`, and the Mac runs
the same script (`scripts/dev/check.sh <area>`), so a red job is
reproduced with the command it ran. Every job runs on GitHub's own
runners. The rest of this page is the detail; this section is the map.

```mermaid
flowchart LR
  ev["pull request<br/>main's push<br/>the night (03:00)<br/>a dispatch"] --> changes["changes<br/>areas.py over filters.yml"]
  changes --> areas["one job per area<br/>guards, web, engine, python,<br/>gateway, ios-logic …<br/>scripts/ci/&lt;area&gt;.sh"]
  changes --> plan["e2e-plan<br/>e2e_plan.sh"]
  plan --> rec["e2e-recorded (i/n)<br/>no stack, recordings"]
  plan -. "full or tests only" .-> stack["e2e (i/n)<br/>the whole stack"]
  changes -. "night only" .-> phones["ios, ios-test,<br/>android …"]
  areas --> passed{{"CI passed<br/>(the one required check)"}}
  rec --> passed
  stack --> passed
  phones --> passed
  passed -. "a night on main" .-> issue["night issue<br/>'Night CI'"]
```

**What runs when** (the table in "When it runs" has each case):

- **A pull request** runs `guards` and the areas its paths reach
  (`.github/filters.yml`), each held against the main it lands on
  (`BASE=HEAD^1`) and so running only the tests the change reaches. The
  browser specs it reaches run on recordings, with no stack
  (`e2e-recorded`, at most 8 runners); the stack's suite and the phones'
  builds wait for the night. "CI passed", the one check main requires,
  takes about three minutes, longer when a change reaches many browser
  specs.
- **Main's push** tests nothing again. It builds the deploy images whose
  inputs changed, the browser suite's images by key, and the caches that
  pull requests read: only main writes caches ("Rules").
- **The night** is a dispatch from the Mac mini at 03:00 with `full` and
  `reach`: only what changed since the last green night, everything on a
  Sunday or when CI itself changed ("The night"). It adds the stack's
  browser suite, the iPhone and iPad, and the Android emulator. What
  failed goes to the one issue "Night CI".
- **A dispatch** (`gh workflow run ci.yml --ref <branch> -f …`) proves a
  branch: `full` for every test, `areas: "e2e"` (or `"ios,android"`) for
  those alone, `tests: "e2e:<file>:<line> py:planner:<node id> …"` for
  the named tests alone, in any area (with `repeat` for browser specs).

**A failure** is reproduced with one narrow command, which the job's
summary and the night issue print under it ("Reproducing a failure"): the
area's own test command for a unit test, a `tests` dispatch on CI, or
`scripts/dev/repro.sh <run> <file>:<line>` on the Mac for a browser test.
Locally, only narrow tests run; whole suites run on GitHub.

**The runners** are about 20 jobs at once for the whole account, the five
macOS among them ("Sharing the runners"). A new push or dispatch on a
branch cancels its older run; prove a branch narrowly, with `areas` or
`tests`; and check `scripts/dev/gh-pool.sh --room` before a full proof.

## When it runs

| Event | What runs |
|---|---|
| Pull request | `guards`, and each area its paths reach (`.github/filters.yml`), each running only what the change touches; of the browser specs, only those it reaches on recordings (`e2e-recorded`, "No-stack specs"), never the stack's suite (the owner, 2026-11-29: it needs the whole stack, about 20 minutes, and gated merges for weeks), so a pull request is about 3 minutes |
| Push to main | nothing is tested again: `images` builds the deploy images when their inputs changed (`:sha-<commit>` and `:latest`), `e2e-images` the browser suite's three by key, and `e2e-images` also the planner's warmed data/raw once a week (`WARM_ONLY=1 e2e.sh`, the shards' cache, pushed as `planner:<key>` for `ci-data.sh`), `caches` the exact-key caches a pull request reads (the web's packages and the engine's wheel), since a pull request's own caches are its own |
| The night (03:00 on the Mac mini's clock, asked for by its LaunchAgent, `scripts/dev/install-night-run.sh`, since GitHub's own schedule ran hours late, with `full` and `reach`); what failed or was flaky goes to the one open issue "Night CI" (`scripts/ci/night_issue.sh`), which says which night it was | only what changed since the last green night ("The night", below): the areas those commits reach, each running only the tests they reach, as a pull request does but with the night's phones, emulator and iOS audit; on a Sunday, or when CI changed, the full run below |
| By hand with `full` (no `reach`), and the night's full run | every area in full: every test, Android lint and the debug build, the iPad, the Android emulator, every iPhone and iPad size in the browser specs over 16 shards; it saves the caches the pull requests read (DerivedData, the Android build) |
| By hand with `tests` (and `repeat`) | the named tests alone, in any area, nothing else run ("Reproducing a failure"); a browser spec `repeat` times on CI's built page and fresh stack (`tests: "e2e:undo.spec.ts:53 e2e:tfr-card.spec.ts"`). `specs`, the old browser-only input, is read as `tests` with each spec `e2e:` until the next release. Every failed browser test on CI keeps its Playwright trace and a HAR in the shard's `playwright-<n>` artifact, and `scripts/dev/repro.sh` reruns it on the Mac from them ("Reproducing a failure") |
| By hand with `full` and `areas` ("ios,android", "e2e") | those areas alone, each in full, so a dispatch proving one area takes no runner (above all no macOS slot, five at once) for the others; a name `scripts/areas.py names` does not give (or `e2e`) fails the run |
| Saturday 14:17 UTC, `canary.yml` (or by hand with `full` and `canary`) | every area in full with one failure planted per area in each job's checkout, the browser suite on its planted spec alone; the `canary` job checks each went red on it ("The canary", below) |

`release.yml` sends the phones' builds to TestFlight and Play's internal
track from main once a phone's inputs changed, each once its store's keys
are set. `auto-merge-agents.yml` merges a claude/ pull request once "CI
passed"; `claude-review.yml` reviews on its label; `codeql.yml` runs weekly.

## The night

`scripts/ci/night_base.sh`, in the `changes` job, holds the night against
the newest green night: a successful dispatched run of
ci.yml on main whose night-issue job ran, named `night (full: …)` or
`night (changed since <sha>)` so the next night can read it back from the
API with the workflow's token. Its commit is `BASE` for every area: the
areas are `scripts/areas.py areas` over the paths changed since, and each
area's script selects within itself as on a pull request (Vitest
`--changed`, `reached-specs.mjs`, `test_reach.py`, testmon, the touched
crates). `lib.sh` fetches that commit and the history back to its date
into each job's two-deep checkout (`have_base`, a few seconds); one it
cannot fetch runs everything.

Everything runs instead (`base` empty, `night (full: <why>)`):

- on a Sunday (UTC), the weekly full night;
- when no green night is found, or the last green full night is 7 days
  old or more;
- when CI itself changed since: `.github/`, `scripts/ci/`'s scripts (not its baselines),
  `scripts/areas.*`, `.tool-versions`, `services/Dockerfile.base`,
  `engine/rust-toolchain.toml`;
- when asked by hand: `full` without `reach` is a full run.

By hand, `full` with `since: <full sha>` runs only what changed since that
commit, no rule above applied; such a run (`night (asked since …)`) is
never read back as a green night.

Nothing changed since the last green night: no area runs, and the night
is green. The night issue starts "Night of <date> (only what changed since
<sha>)" with a compare link, or "(full: weekly (Sunday))"; the flaky list
and `e2e-again`'s verdicts are as before. To see a night's choice on the
Mac: `REACH=true GITHUB_REPOSITORY=asdaq-samir/wingtip
GH_API=<a gh-api-like script> scripts/ci/night_base.sh` in a checkout of
main.

## The areas

| Job | Script | Runs on a pull request |
|---|---|---|
| `changes` | `scripts/areas.py hits` over `git diff HEAD^1 HEAD` (`.github/filters.yml`, the matcher `check.sh all-changed` uses); at night `night_base.sh` | the areas to run (the Python ones as `python.sh --list` names them); a change to CI itself reaches all; at night those the commits since the last green night reach ("The night"); `full`, and the ISO `week` the FAA data is cached by, one for the run |
| `guards` | `guards.sh` | the repository's rules, below |
| `web` | `web.sh` | the API types, tsc, ESLint, Prettier, knip, the layers, Vitest `--changed`, the build (beside the checks) within its first-load budget, the generated files touched; tsc's, ESLint's and Prettier's caches kept between runs |
| `e2e-plan` | `e2e_plan.sh` | the browser suite's one plan: the specs `apps/web/scripts/reached-specs.mjs` finds the change reaches (and, for the stack, the @smoke set when the suite's machinery changed), listed once by Playwright and split by `recorded-specs.mjs --stack-grep` between the stack's shards (a full run or `tests` only) and the no-stack runners (whenever e2e is reached). Each side is balanced by `e2e_shards.py`: each test location's measured seconds (main's last full run's JSON reports, the stack's and the no-stack runners', merged by `e2e-timings` into the `e2e-timings-<run>` cache, else the committed `scripts/ci/e2e_timings.json`; a new test the median) dealt longest first to the shard with the fewest seconds so far, a location over half a shard's share (the iOS audit's loop of every screen at one line) split by project. The stack gets enough shards for about six minutes of tests each on two workers, at most 16; the no-stack side a runner for each 15 tests, at most 8 on a pull request and 16 otherwise. Every location is listed again with its side's own filter to check it selects its tests; none reached, no shard. Playwright's own `--shard` splits by count: run 46428728597's sixteen took 6 to 28 minutes of tests |
| `e2e (<i/n>)` | `RUNS=<its runs> e2e.sh` | the three images pulled by key (`.github/e2e-keys.sh`; built only on a key no commit pushed), the page (cached by key), the stack, all side by side, the gateway's class-data archive from the last run, then its specs. The iOS audit (`e2e/ios`, its iPhone and iPad projects) runs only in a full run, the night's or one asked for in full (`E2E_FULL`), never a pull request's even when reached: main's own findings are #601 |
| `e2e-recorded (<i/n>)` | `RUNS=<its runs> e2e_recorded.sh` | its share of the plan's tests on recordings, those not tagged `@e2e`, with no stack ("No-stack specs", below): CI's page for its key (the stack shards' cache), the browsers' image on a network with no way out, two workers |
| `engine` | `engine.sh` | the layers, rustfmt, clippy, cargo-machete, the WebAssembly and its size when a crate changed, nextest over `rdeps()` of the changed crates |
| `python (<service>)` | `python.sh <service>` | ruff, import-linter, pytest with testmon (the night records its data; `uv`, `maturin` and `pip` are left out of the package list testmon compares, as a changed list runs every test) |
| `gateway` | `gateway.sh` | Spotless and the JUnit classes reached (`test_reach.py`: a changed test, or one naming a changed class; a resource, migration or the pom, all; none, compiled only), `-ff`, one shared Postgres |
| `ios-logic` | `ios_logic.sh` | every run reaching the iPhone: the engine built for Linux (cached by its hash), then WingtipKit's `swift test` in the `swift` image, its `.build` from the night (docs/NATIVE.md, "WingtipKit") |
| `ios` | `ios.sh` | the night only (the owner, 2026-11-28; a pull request checks the view models with `ios-logic`, WingtipKit's `swift test` on Linux): SwiftFormat when Swift changed, SwiftLint on what changed, one build-for-testing for any simulator, the iPhone's and the iPad's (arm64, every device's resources, DWARF in the objects, no coverage or index, Xcode's compilation cache; DerivedData from main's night), the strings and licences, then the tests (`BASE` set, a night since the last green one: those `ios_shards.py reach` reaches, the unit tests for any change and the UI classes whose sources in its `REACH` table a change touches, every class for WingtipKit, the project, the UI tests' support, the engine or CI's files; empty: all) planned into shards by `ios_shards.py` and uploaded with the products as `ios-products.tgz` |
| `ios (<device> <i>)` | `ios_boot.sh`, `ios_test.sh` | one shard (ios-test's matrix, from the plan): the products downloaded and untarred first (each step's seconds printed; a boot beside them had slowed them from 5 to 15 s to 2 to 6 minutes, run 46494668460), then the device's simulator booted (`newest_simulator.py`: one named device of each kind, the iPhone 18 Pro, the iPad mini (A20 Pro) and the iPhone Duo, on `.tool-versions`' `ios-simulator`, iOS 27.2, the runtime of its Xcode 27.2; the iPad is the mini because XCTest's accessibility audit ran out of its time on the runner on the 13-inch, run 46684514796; its name and runtime printed as it boots, and a shard whose result bundle says another device or iOS fails); after the tests it prints the runner's CPU, cores, GPU and load and, from the bundle onto the job's page (`ios_report.py`), each accessibility audit call's seconds, a warning at 12 s, short of XCTest's own limit of about 18 s, and the call that overran named; the tests at twice their time in `ios-timings.json`; and each failed test's failure, what it looked for and the screen's controls then, its hierarchy and last frame in the shard's `ios-failures-<device>-<shard>` artifact; the night's issue links that artifact and gives each red job's last five nights, `test-without-building` with the shard's `-only-testing` list. The iPhone runs every test over three shards; the iPad two shards of the tests marked `// @ipad: <why>` (`ios_shards.py ipad` lists them), those whose screen differs on the iPad, as the web's desktop project runs only `@layout`. The UI tests run with no motion (`-uitest-no-motion`, `Launch.app`), but those about a drag's spring |
| `android` | `android.sh` | the night only (the owner, 2026-11-28; `PART=checks` there, the APKs being `android-apks`'s and lint `android-lint`'s): ktlint when Kotlin changed, detekt on what changed, Gradle (build and configuration caches, the app's build folder from the night) with the unit test classes reached (`test_reach.py`: a changed test, or one naming a changed class; a resource or the build, all; none, compiled only), lint when a resource, manifest or the build changed, the debug build when the build changed; one ABI (x86_64) |
| `android-lint` | `PART=lint android.sh` | the night only, beside `android`: Android lint (on a reached night, only when a resource, a manifest or the build changed), so the night's critical path is the longer of the two jobs, not their sum |
| `android-apks` | `PART=apks android.sh` | the night only: the debug and androidTest APKs, built once and kept as `android-apks` for the shards and `repro-android.sh` |
| `android-device (<shard>)` | `android_device_tests.sh` | the night only, after `android-apks`, with no Gradle: the phone's instrumented test classes over two shards balanced by measured time (`android_shards.py` from `android_shards.json`; a new class to the smallest shard; `--write <results>` remeasures), and the tablet's `@LargeScreen` set, each installed with adb and run with `am instrument` (`android_instrument.py`, which writes the JUnit XML), on an emulator booted from the cached quickboot snapshot (`.github/actions/android-avd`, saved only by main's full runs, which runs the shard's script itself, so the emulator's flags are written once and always match the snapshot's) with animations off; the packets the tests sent summarised (`android_net.py`) |
| `android-release` | `PART=release android.sh`, `DEVICE=release android_device_tests.sh` | the night only: R8's benchmarkRelease build, then `ReleaseEngineTest` on an emulator from the snapshot |
| `CI passed` | | every area that ran passed; one not reached is skipped and does not count |

The engine reaches the web, the Python and the phones only through what it
builds into them: the committed WebAssembly (which changes whenever a rule
does), the contract and the bindings. A rule change therefore runs every
caller; a test-only change in a crate runs the engine alone.

Every area script reads `BASE`, the commit the change is held against (the
pull request merge's first parent, `HEAD^1`, so a two-deep checkout is
enough); empty, it runs everything. `DRY_RUN=1 CHANGED=<file of paths>`
prints what it would run for a diff.

## How long a pull request takes

Measured on PR #595's run (bb7e40d78, a change to the whole tree, cold
caches), in the scripts: `ios.sh` 844 s (build-for-testing 357 s with no
DerivedData, the tests 446 s, the format 12 s); `android.sh` 493 s (Gradle's
configuration 33 s, ksp and Kotlin 115 s, lint about 240 s, dex and the
APK 60 s, the unit tests 20 s); `e2e.sh` about 1,450 s a shard (the images
built 146 s, the page 44 s, the stack and the planner's warm-up 165 s, the
browsers' image 29 s, one after the other, then 151 tests on two workers,
1,085 s); `web.sh` 59 s (the build 23 s, the icons' check 21 s).

PR #596's first run (a CI change, so every area, every cache cold in
its scope): iOS cancelled at its 30 minutes (SwiftLint's install 280 s
with no Swift changed, the XCFramework 550 s, a cold build 831 s), web 148 s (npm ci 20 s), android 331 s (the engine library
built 123 s, Gradle 176 s), gateway 129 s (the whole suite 106 s), python
planner 196 s (the engine wheel 43 s, every test 142 s with no testmon
data), engine 128 s. A pull request reads only main's caches and its own,
so main's push and the night write the ones it reads.

The night's Android, split over four runners (run 46453981042, every
cache cold on the branch): the checks 9 min 5 s (Gradle 7 min 18 s, lint
the most of it; format 16 s, detekt 45 s), the APKs 6 min 39 s, the
release 8 min 12 s (R8's build 5 min 32 s), each shard 2 min 15 s to
2 min 31 s after the APKs (phone-1, CardRuleTest's 10 tests, 42 s;
phone-2, 62 tests with 2 skipped, 18 s; the tablet's 6, 22 s). About
9 min of runner time end to end, against one job's 18 min 24 s (run
46446758118), and 72 phone tests and ReleaseEngineTest in both, with
the tablet's 6 back. An emulator from the cached snapshot reports booted
7 to 10 s after it starts (the snapshot loads in 1 to 2 s), against a
cold boot's 26 to 35 s. The snapshot is saved only on main, so a branch's
run, this one among them, takes it once (70 to 85 s) before its tests.

Lint in its own runner (`android-lint`, run 46496730944, cold caches): the
checks 3 min 27 s in android.sh and Android lint 6 min 23 s, against the
9 min 5 s of one job, so detekt (45 s) went to the checks, and the two
took 2 min 5 s and 1 min 45 s on the next run (46498738398), the night's
critical path the longer of them, as `android-apks` and the release run
beside them.

Python and testmon (runs 46495049305 and 46498274048 on claude/py-android,
a reached night held against the commit before): a miss of the engine
wheel's cache, which any change to `engine/` or `.tool-versions` makes,
pip-installed maturin, so testmon found its environment changed and ran
every test: 1,412 in 2 min 26 s and 689 in 40 s (the jobs 3 min 39 s and
1 min 52 s). With `uv`, `maturin` and `pip` left out of the package list
(`python.sh`; `testmon_report.py` prints what testmon finds), the same
miss ran 216 of 1,420 tests in 11 s (job 1 min 14 s) and 20 of 689 in
12 s (1 min 21 s) for a one-line change to `wingtip/atomic.py`.

A one-area change now skips what it does not reach and builds on the
night's outputs. The planner's warm-up is in-process parsing of the FAA
files, whose on-disk products are already in the cached data/raw; what
`e2e.sh` prints (images pulled, stack healthy, planner warm, the
gateway's start, any warm-up step that failed) says where a shard's
setup goes. Its second run (4582d487d) had no data/raw in any cache:
every shard downloaded the FAA files, the stack healthy at 90 s and the
planner warm at 203 s (113 s of it the planner, the gateway 15 s), and
two specs met a planner short of its data; main's `e2e-images` now warms
data/raw once a week for them. Each job's floor is GitHub's: a runner and the checkout,
10 to 20 s on Linux and 20 to 40 s on macOS, and an iOS simulator's boot,
30 to 60 s, which now overlaps the build.

The full run of 2026-11-30, measured (claude/ci-speed): a browser shard's
setup (the images pulled 9 to 24 s, the stack healthy at 43 to 85 s, the
planner warm a second later) is about a minute and a half of a 10 to 26
minute job: the tests are the time, about 480 serial minutes over sixteen
shards of two workers, so fewer shards would be slower. Split by count
(46446758118) the shards ran 9.4 to 25.9 minutes; balanced by seconds
(46463481617) 11.6 to 23.8, the rest of the spread the iOS audit's own
(one project's share took 7 to 16.5 minutes from one run to the next,
its failures waiting out their timeouts). e2e-again, 30 minutes after
"CI passed" in 46452324484, is 18 s when the night has over eight reds.

## Sharing the runners

GitHub's free plan runs about 20 jobs at once for the whole account, and
the five macOS jobs count inside those 20: Linux is not a separate pool.
One run per branch at a time (`concurrency` in ci.yml). What follows from
it (2026-11-30, when full proofs side by side left iOS shards queued and
new proofs pending behind superseded ones):

- A new dispatch on a branch cancels that branch's older run; a pull
  request's push cancels its older run. Main's runs and the night queue.
- The recorded browser shards are 8 on a pull request and 16 at night or
  on a dispatch (`RECORDED_RUNNERS`), so one pull request reaching every
  spec leaves room for the rest.
- One full iOS proof at a time: a build and five shards are six of the
  five macOS. With the build reused, the shards start at once.
- Prove a branch narrowly: `areas` and `tests` name only what it changed.
  A full every-area proof is for a change to CI itself.
- `scripts/dev/gh-pool.sh` shows what holds the runners now;
  `--room` exits 1 when a macOS job is queued or fewer than 16 jobs' room
  is left, before a full proof is dispatched. A cancelled macOS job can
  keep its runner for minutes; a run that will not end is force-cancelled
  (`POST actions/runs/<id>/force-cancel`) and the proof dispatched on a
  branch of another name.

## Hangs

A hung job used to be found when the owner asked (2026-11-30: a macOS job
kept its runner after cancel and force-cancel, an iOS boot waited out its
5 minutes, a Maven wrapper download failed, #642 sat blocked on it, shards
sat queued). Now a stall fails fast and names itself, and what still hangs
is said within ten minutes:

- **Downloads are bounded**, never by the job's limit: wget (the Maven
  wrapper's) 30 s without a byte, three tries (`scripts/ci/wgetrc`, through
  lib.sh's `WGETRC`); git under 1 KB/s for a minute; npm 60 s a request and
  Maven's resolver 60 s, three tries each (ci.yml's `env`); curl to the
  internet `--max-time` and `--retry`, to the stack `--max-time 5`. pip, uv,
  cargo and Gradle bound their own (15 to 30 s, retried).
- **Steps that can hang have their own limit**, about 3x their measured
  normal, below the job's: an artifact download 2 minutes (4 to 7 s), the
  emulator's boot 90 s from its snapshot (about 20 s; 300 s cold), the
  stack's start `--wait-timeout 180` (healthy 47 to 73 s in), the
  planner's warm-up 120 s and its first route 180 s (up to 27 s; main's
  WARM_ONLY warm-up keeps 15 minutes, a cold week fetching FAA files).
- **A quiet tool is watched**: lib.sh's `run` with `STALL_MINUTES` set
  stops a command whose output (and `STALL_DIR`, its result folder) has not
  grown in that many minutes, printing what its processes were doing
  (`sample` on macOS, `/proc` on Linux), "stalled, no output for N min",
  which the night issue counts as infrastructure. Gradle has 10
  (android.sh); xcodebuild opts in by setting it.
- **The watchdog** (`scripts/ci/ci_watchdog.py`, `ci-watchdog.yml` every 10
  minutes; on the Mac `scripts/dev/gh-pool.sh --stalled`, exit 1 when
  anything is listed) reads the runs, jobs and open pull requests and
  lists: a job running past 1.5x its usual time (the browser and iOS
  shards' from `e2e_timings.json` and `ios-timings.json`, else half its
  `timeout-minutes`, and never over that half); a job queued over 10
  minutes; a run still holding runners 5 minutes after one of its jobs was
  cancelled (force-cancel it); a run pending over 5 minutes, with the run
  holding its concurrency group; a run waiting on an approval or
  `action_required`; an open pull request blocked on a failed check (the
  check and its first error), in conflict, open 20 minutes with no check,
  or an agent's without auto-merge; and an agent's failed check that is
  the infrastructure's (`failure_summary.py infra`), with
  `gh run rerun <run> --failed`. It writes one comment to the open "Night
  CI" issue per episode (`night_issue.sh --post`): only when a finding is
  new since its comments of the last day, nothing when all is well.

## Rules

- **Nothing merges red.** "CI passed" is the one check main's ruleset
  requires. Nothing is cancelled when a leg is red; a newer push to the
  same pull request replaces its run.
- **Fail fast** in every script (`set -e`, Maven `-ff`); no retry hides a
  failure but Playwright's one retry on CI, and no timeout is raised to
  get green.
- **Caches: main writes, every other ref reads.** A cache saved from a
  pull request or a branch is readable by that ref alone and pushes main's
  out of GitHub's 10 GB (least recently used first): on 2026-11-30, 361 of
  821 entries, 3.3 of 8.8 GB. So every cache is `actions/cache/restore`,
  saved by an `actions/cache/save` step guarded `github.ref ==
  'refs/heads/main'` (main's push, the night); setup-gradle is
  `cache-read-only` off main, sccache `SCCACHE_GHA_RW_MODE=READ_ONLY`, and
  Maven's repository is an explicit cache rather than setup-java's. A key
  names its contents' inputs, never the commit or the run (the Android
  build and WingtipKit's `.build` by their sources' hash, with
  restore-keys to the nearest), so a night that changed nothing saves
  nothing. Main's full run ends with `cache-prune` (`cache_prune.sh`):
  each kind's older entries on main, and other refs' unused for a day, at
  most 30, ten seconds apart; then `branch_prune.sh` deletes every
  `claude/` branch already merged into main (none with an open pull
  request, none ahead of main), at most 40 a night, by the workflow's own
  token (the owner, 2026-11-30: "Each branch that's merged to main should be
  deleted"). GitHub itself deletes a pull request's branch at its merge.
- **Never build what did not change.** Caches are `actions/cache`, keyed
  by the lockfile, the toolchain and the sources: node_modules and the web
  tools' caches, Cargo and sccache, Gradle and the Android build folder,
  DerivedData (both saved by the night), the engine's wheel, XCFramework
  and Android libraries (by the engine's source hash), the browser page,
  the planner's FAA data (weekly) and testmon's data. The browser suite's
  images are GHCR's, `<name>:e2e-<key>`, pushed by main's `e2e-images`.
  A cache more than one job reads is one composite action, its key and
  paths written once: `web-packages` (saved by `caches`), `e2e-data` (the
  planner's data by the run's week, saved by `e2e-images`) and
  `android-gradle` (its `cache-path` and `cache-key` for the caller's save).
- **Local equals CI.** `scripts/dev/check.sh <area>` runs the same script
  (in Docker where the Mac lacks the tool), held against origin/main;
  `all-changed` runs the guards and every area the branch reaches; the
  pre-push hook (`scripts/dev/hooks/pre-push`) runs only the guards and the
  generated files against the main the push builds on, in seconds, leaving
  the unit tests to the pull request.
- **Each journey walked once** (the owner, 2026-11-28): a browser test
  is unique, targeted and under 60 s, setting up its own state. Mobile
  runs every test; desktop only those tagged `@layout` (positions,
  sizes, overlaps, detents, a branch on the viewport, a desktop's own);
  the iPad's WebKit only the layout-sensitive journeys; and no test
  runs an engine fixture's cases again where the Rust tests own them
  (`test_dupes.py`). Two Playwright workers a shard on the four-core
  runner: at three the stack on the same cores answered late (#598).
- **Calm browser specs** (the calm wave, 2026-11-29): every spec imports
  `test` from `e2e/test.ts`, which opens each on the same day (`NOON`,
  2026-11-27 12:00 UTC, a spec's own times made from it; Date and Intl's
  "now" moved there and time going on, the page's timers and performance
  timeline its own, as page.clock's fake ones broke the reload's and Web
  Vitals' reads), the
  same FAA cycle (`CYCLE`, pinned in `/api/planner/chart`'s answer) and
  a page that does not move (`reducedMotion` and a CSS kill switch); a
  spec about motion says `test.use({ motion: true })`, one that runs the
  clock itself `test.use({ clock: "own" })`, and one about records the
  gateway dates by its own day (an instructor's sign-off)
  `test.use({ clock: "real" })`. No sleep: ESLint refuses
  `waitForTimeout` outside `e2e/pacing.ts` and a `setTimeout` promise
  anywhere; a slow answer is held with pacing's `heldAnswer` and let go
  when the spec has seen what it is about. About twenty journeys, one a
  core flow, are tagged `@e2e`: they walk the real stack end to end
  (`--grep @e2e`); the specs of taps and data take the planner's answers
  from recordings (below).
- **No live internet in the browser suite** (the owner, 2026-11-30: every
  CI failure must reproduce on the Mac). Nothing a test reads comes from
  outside the stack, both ways in:
  - *The page.* On CI (and in `branch-specs.sh`, which sets `CI`),
    `e2e/outside.ts` answers every request to a host but the stack's own:
    the map's tile hosts (`basemap.nationalmap.gov`, the USGS's imagery and
    land-and-water base, found on every map spec in the traces of run
    46428728597; and IEM's and nowCOAST's weather tiles) get one blank
    pixel, the simplest answer that keeps the pictures meaningful, since
    the suite asserts structure, layers and camera, never pixels, and the
    specs that count a host's tiles stub it the same way; any other host
    is refused and the test fails with it named (a spec's own `page.route`
    still comes first). A replay (`E2E_REPLAY`) answers all from its HAR.
  - *The stack.* The weather service replays its recording and fetches
    nothing else (`WEATHER_REPLAY_ONLY`; the model layer off, `WEATHER_FLOW_ON`,
    as the flow spec stubs it; the radar's and satellite's times, which
    the loop specs stub), the planner reads the warmed data/raw
    (`planner:<key>`, `ci-data.sh`) with its refreshes off
    (infra/docker-compose.ci.yml), the live feeds' keys are unset and the
    ingest service is not in the suite's stack. Watched: once the planner is
    warm, `scripts/ci/e2e_closed.sh on` has the runner's firewall log each
    new connection from the stack's network to anything outside it and
    writes down the stack's DNS answers, and when the suite ends
    `e2e_closed.sh report` names each host reached and fails the shard on
    one that `scripts/ci/e2e_outside_known.txt` does not list, with the
    service that reached it (the source address's container). A host is
    named by the server name of the stack's TLS hello to it (captured from
    `on`, read by `e2e_closed.py sni`), its DNS answer, else Amazon's ranges
    (S3's as `s3.amazonaws.com`; a CloudFront edge only as `cloudfront.net`,
    which no line lists, as it says nothing of the host: run 46518095031's
    e2e 14/16 failed on "amazonaws.com (99.86.101.12)", a CloudFront edge
    no DNS answer in the capture named), else its reverse name. That file is
    a ratchet, found on run 46447398683, where the first version refused
    the connections and the specs it reached went red on them: the
    planner still fetches, in the suite, OurAirports' runway and frequency
    tables (`davidmegginson.github.io`), the elevation tiles and USGS
    files (S3), an airport's Wikipedia picture and the USGS's export of it, and some FAA files (aeronav, nfdc, TFRs). The
    weather service's and the gateway's logs named no outside host. Each line goes when
    that host's answer is in the warmed data/raw (the warm-up
    requesting it), a recording, or switched off in the CI compose; a line
    is never added to pass. The warm-up before `on` may fetch (a cold
    week's FAA files).
- **Infrastructure, not code.** A job that ends cancelled or timed out, or
  fails with no test failing in it and a setup step failing or the runner
  or the network named in its log (`failure_summary.py infra`), is listed
  in the night issue apart, as "Infrastructure, not code", with the step
  it ended in and its last log lines (its last steps where a cancel kept
  no log), and is rerun once: `night-issue`'s last step starts
  `night-rerun.yml`, which waits for the run to be complete (GitHub
  reruns only a completed run's jobs) and reruns those jobs alone, not the
  night's real reds, through the workflow's token. The rerun's attempt
  comments on the issue whether each passed; a second rerun is never asked
  for. Only the night's full runs.
- **No sleep in any test** (the owner, 2026-11-30), each platform's lint
  naming what to wait for instead: ESLint's `HAND_SLEEPS` over the specs
  and Vitest's tests, ruff's TID251 (`time.sleep`) over `tests/` and
  `tests_wingtip/`, SwiftLint's `no_test_sleep` over the iPhone's test
  targets (`phones/swiftlint-tests.yml`), detekt's `ForbiddenMethodCall`
  (`Thread.sleep`, `SystemClock.sleep`) over Android's `test` and
  `androidTest` (`phones/detekt-tests.yml`, with the SDK's `android.jar`
  for the types), and Clippy's `disallowed-methods` (`std::thread::sleep`,
  `engine/clippy.toml`). The sleeps there were are held where each linter
  holds them (`eslint-suppressions.json`, `# noqa: TID251`,
  `phones/swiftlint-tests-baseline.json`) and counted by the ratchet
  (`web_test_sleeps`, `python_test_sleeps`, `ios_test_sleeps`), so they
  only go: replace one with a wait and lower the count with `--write`.
- **Actions pinned** to a commit, its tag in a comment; permissions read
  only unless a job says otherwise; actionlint and zizmor hold both.

## Tests ran

A job that runs no test is green while broken (2026-11-30: the browser
suite skipped on a full run while green, 2 of 197 specs type-checked, a
stale string catalog that stopped the iPhone's 900-odd tests). Each test
job counts what it ran from its tool's own report (`tests_ran.py report`,
through `lib.sh`'s `tests_ran`): Vitest's, pytest's, Surefire's, Gradle's
and `am instrument`'s JUnit, swift test's xunit, nextest's summary,
Playwright's JSON, an xcresult. It prints `tests ran: N` and a "tests ran"
notice, and is red on none where tests were asked for (a full run, a
planned shard, a named selection; not a pull request's `--changed` or
testmon that reached none). `web.sh` also holds `tsconfig.e2e.json` to
type-check every spec on disk, and a full run's `e2e-plan` to list some.

On a full run (`base` empty, not the canary) the `tests-ran` job adds the
notices up by suite (a job's name before " (", a Python leg its own) and
is red when an area the run ran reports none, or over 5% fewer than the
last green full night's count, which it reads from the night's record
(below). "CI passed" waits for it. The iOS shards count once `ios_test.sh`
calls `tests_ran xcresult "$OUT/Wingtip.xcresult" --expect` (until then
`ios` is not in `tests_ran.py`'s `EXPECT`).

## The night's record

`night-issue` keeps a folder, `night-record`, in CI's cache (restored and
saved under the same path, as a cache's version is a hash of its paths),
written by `night_watch.py` from every job's log: what the run ran on (the
runner images' "Image"/"Version", Node, Python, Java and rustc as the logs
name them, Xcode, the simulator runtime, Playwright's image and browsers,
the emulator's API), the cache prefixes no job restored ("Cache not found
for input keys"), and the last green full night's test counts. A version
changed since the last green night is said at the top of the night issue
("The runner changed since the last green night"), and a cache prefix
missed two nights running goes under "Infrastructure, not code": its
restore's key or paths differ from its save's (the Android and iOS builds
were never restored so, 2026-11-30). Either writes the issue on a green
night too. The versions move only on a green night, the counts only on a
green full one, the misses every night.

## The canary

Once a week (`canary.yml`, Saturday 14:17 UTC) ci.yml is dispatched on
main with `full` and `canary`: `lib.sh` plants each area's one failure in
that job's checkout (`canary.sh plant`: a shellcheck finding for guards, a
failing Vitest test, browser spec, Rust test, pytest per service, JUnit
test, Android unit test, WingtipKit test and XCTest, each saying
`CANARY_PLANTED`), so nothing is pushed and no branch is made; the browser
suite runs the planted spec alone. The `canary` job then holds each area
the run ran to a red job whose log names `CANARY_PLANTED`: one green, one
that never ran, or one red for another reason (or saying nothing) fails it
and goes on the one open issue "CI canary", in one write. The night issue,
the test counts, testmon's data and the e2e timings are not written by a canary run.
By hand: `gh workflow run ci.yml --ref main -f full=true -f canary=true`.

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
| No duplicated test or journey: one title a layer (browser, vitest, pytest, JUnit, XCTest, Android), no browser test walking another's path (from the same start: pages, routes mocked and their answers, init scripts, `test.use`, width skips and the helpers' arguments; the same actions with their values, or one walk wholly inside the other) unless it says `// unique: <why>`, no engine fixture's cases run again outside each platform's one wiring test | `test_dupes.py`, the walks `dupe_journeys.py` (`--list` prints every pair; its cases `test_test_dupes.py`) | `test_dupes_baseline.json` |
| One version of each toolchain; the legal pages; the Python's layout; shellcheck; actionlint; zizmor | `toolchain.sh --check`, `legal_pages.py`, `format.sh`, `tool.sh` | none |
| No `head` or `grep -q` after a producer under pipefail in `scripts/ci` (the producer dies of SIGPIPE and the pipeline fails, or flips an `if`: a passing iOS shard killed, `lib.sh`'s `touches` reading a long diff as no match); `sed -n 1p`, `grep … > /dev/null` or `< <(…)` instead | `pipe_lint.py` | `pipe_lint_allow.txt` |
| Every job of ci.yml in "CI passed"'s needs and the night issue's, unless `NOT_GATED` says why (both lists are kept by hand: a job left out fails nothing) | `ci_gates.py` | none |
| CI's own scripts on their failure paths, with stubs or a dry run: exit non-zero with the failure named (a red `run` names its command; `touches` on a long diff; `night_base.sh` with BSD `date`; `web.sh` installing when only the tools' cache made node_modules; the night issue naming each red job, its rerun, a changed runner and a cache missed twice; `e2e_closed.py` naming a line it cannot read; the tests-ran counts; the gates; the canary's verdict) | `test_ci_scripts.py` | none |
| Nothing CI runs on chosen as it runs: no `-latest` runner label, an outside base image only by its digest, every Android emulator step its `emulator-build` (ci.yml's `ANDROID_EMULATOR_BUILD`), the iOS simulator `newest_simulator.py`'s named device on `.tool-versions`' `ios-simulator` (a pick by "newest" ran every iPad test on iOS 27.0 beside Xcode 27.2, 2026-12-01); each iOS shard's result bundle, and each Android run's emulator, held to its pin as it runs | `pins_guard.py`, `test_newest_simulator.py`, `ios_test.sh`, `android_device_tests.sh` | none |
| What `repro-ios.sh` reads of a run (the build job's log, or the red shard's where the build was reused) and what the iOS report reads of a bundle | `test_ci_run_info.py` | none |
| When an OpenAPI document changed: no break a released phone would meet | oasdiff `breaking` | `.github/api-breaks.txt` |
| When `infra/` or `apps/site/` changed: cfn-lint and `health.sh`, the site built and checked | cfn-lint, `apps/site/check.py` | none |

A baseline only shrinks: `--write` lowers it, and one raised against main
fails; a ratchet metric new since main starts at its count (`--seed`). The agents' edit-time hook (`scripts/dev/simplicity_hook.py`) runs
the same rules on each file as it is written. ESLint (the stock-component
bans), dependency-cruiser and knip are the web's; SwiftLint and detekt the
phones' (`phone_lint.sh`, baselines in `phones/`).

An API break is fine before launch (no released app): add oasdiff's line
for it, dated, with its reason, to `.github/api-breaks.txt`. After launch,
make the change additive: a new field or endpoint beside the old.

## Reproducing a failure

**A red test, rerun on CI in minutes, in any area:** one dispatch input,
`tests`, names them, space-separated, each with its area
(`gh workflow run ci.yml --ref <branch> -f tests="ios:CardRuleTests py:planner:tests/test_x.py::test_y"`).
Only the areas named run, each only those tests, with no lint and its
build reused or cached as it already is; the night issue prints each
failure's. `scripts/ci/rerun.py`, in the `changes` job, routes them and
fails the run, named, on an area, service, crate, file or class that is
not there, before any runner starts.

| Selector | Job | What runs | Measured (run) |
|---|---|---|---|
| `e2e:<spec[:line]>` | e2e-plan, e2e, e2e-recorded | the spec alone on the stack (and its no-stack tests on recordings), `repeat` times | E2E_TIME |
| `ios:<Class>` (`WingtipTests/<Class>` or `WingtipTests` for the unit tests) | ios-plan, ios-test | `ios.sh plan`'s shards with those classes alone, the build reused or incremental | IOS_TIME |
| `ios:<Class>` of WingtipKit | ios-logic | `swift test --filter <Class>` on Linux | LOGIC_TIME |
| `android:<Class[.method]>`, a unit test | android | `gradlew testDebugUnitTest --tests '*.<Class>'` | ANDROID_TIME |
| `android:<Class[.method]>`, an instrumented test | android-apks, android-device | the APKs, then `am instrument -e class <pkg.Class[#method]>` on one emulator, the tablet for an `@LargeScreen` class | DEVICE_TIME |
| `py:<service>:<node id>` | python (service) | `pytest <node ids>` in the service | PY_TIME |
| `engine:<crate>[::<test>]` | engine | `cargo nextest run -p <crate> -E 'package(<crate>) & test(<test>)'` | ENGINE_TIME |
| `java:<Class[#method]>` | gateway | `mvnw spotless:check test -Dtest=<Class[#method]>` | JAVA_TIME |
| `web:<vitest file>` | web | `vitest run <files>` | WEB_TIME |

The time is the job's, from its start to its end (the queue apart); the
run is its first rerun. First reproduce an iOS test on the Mac with
`scripts/dev/repro-ios.sh` (about a minute, CI's own built app); one full
proof at the end, not one after each fix.

Every failure is one command, and the night issue ("Night CI",
`scripts/ci/night_issue.sh`) writes it under each: its job and artifact
linked, its failing lines quoted, then the rerun that
`scripts/ci/failure_summary.py` reads from those lines, and under each
named test its CI rerun, `gh workflow run ci.yml --ref <ref> -f tests=<area>:<test>`.

| Failed | The command it gives |
|---|---|
| Vitest | `(cd apps/web && npx vitest run <file> -t "<name>" --sequence.seed=<seed>)`: the order is shuffled (vite.config.ts), the seed from the log's "Running tests with seed" |
| pytest | `(cd services/<service> && pytest <path>::<test> -p randomly --randomly-seed=<seed>)`: pytest-randomly's order |
| the engine | `cargo test --manifest-path engine/Cargo.toml -p <crate> [--test <binary>] <name> -- --exact`, from nextest's names |
| the gateway | `(cd services/gateway && ./mvnw -B test -Dtest=<Class>#<method>)`, or `TESTS=<Class> scripts/dev/check.sh java` |
| iOS | `scripts/dev/xcodebuild.sh ... test -only-testing:<Target>/<Class>/<test>`; `swift test --filter` for WingtipKit (ios-logic) |
| Android | `(cd apps/android && ./gradlew testDebugUnitTest --tests <class>)` |
| a browser test | on CI, `gh workflow run ci.yml --ref <branch> -f tests=e2e:<file>:<line> -f repeat=3`; on the Mac, `scripts/dev/repro.sh <run> <file>:<line> --project <p>` |
| a job no test names | the area's own script, `BASE= scripts/ci/<area>.sh` |

nextest, Surefire, Gradle, Xcode, swift test and Playwright run in a
fixed order, and the issue says so. Under each red browser test the night
gives its own verdict: `e2e-again` (the night only) runs up to eight of
its reds alone, three times each with no retry, each on its own project
(a --grep), on the same page and a fresh stack: "fails 3/3, broken" or
"fails k/3, flaky"; over eight reds the night is broken, not flaky, and
none is rerun. The issue ends
with what the run ran on: each image's key on GHCR, Playwright's image
and the browsers' versions, the FAA chart cycle and the data cache, Xcode
and its simulator runtime (also the job log's "simulator runtime:" line), and the Android emulator's API.

A test that failed in `e2e-recorded` (its `playwright-recorded-<n>`, with
CI's page in `page-<key>-recorded-<n>`) is rerun by `repro.sh` the same way
it ran, with no stack: the recordings of its commit answer, not its HAR.

**What a red browser shard keeps.** `playwright-<n>` holds, per failed
test, its trace (`trace: "retain-on-failure"`) and a HAR of its context
(`network.har.zip`: every request but the page's own files, recorded by
`e2e/test.ts` on CI or with `E2E_HAR=1`, deleted when the test passes,
with `network.json` naming the test), and `stack/`, every service's log
(`scripts/ci/e2e_logs.sh`, secrets masked). `page-<key>-<n>` is CI's
build of the page for its key (`.github/e2e-keys.sh`).

**`scripts/dev/repro.sh <run> <file>:<line> [--project mobile]`** reruns
a red browser test on the Mac in seconds, with no stack: it downloads the
run's `playwright-*` and the page for the run's key (through
`scripts/dev/gh-api.sh`, or `GH_API`), takes `apps/web` at the run's
commit, serves CI's page as the gateway does (`repro_page.mjs`), answers
every other request from the test's HAR (`E2E_REPLAY`, `e2e/replay.ts`:
the same URL's answers in turn, else the same path's, else a tile of the
same layer, since a map never asks for exactly the same boxes and tiles
twice; Playwright's exact `routeFromHAR` missed 101 of 612 requests and
the test passed), and runs the test alone, no retry, in CI's browser
image with no network. `--cpus <n>` gives it a runner's share of the
Mac, and `--cpu-gl` (on by itself for a map, 3D or terrain spec) two
CPUs, CI's share for its software WebGL (below); `--harness` takes the
replay's own files from your checkout for a run older than them. It opens nothing; it prints the result, its first error
beside CI's, the time, and both traces (`npx playwright show-trace
<path>`). It never builds a page: a run without a HAR or a page (one
before them) says so, names the traces it has and the CI rerun that
would keep one. A test that passes there failed on timing or the
browser, not on what the planner answered: rerun it on CI with `repeat`.

### The same test, alone and on the Mac

A red test reproduces on the Mac, alone, only if nothing but the test
decides how it runs. Three things did not, and now do (2026-11-30):

- **One account a worker, put back before each test.** Every spec ran as
  developer@example.com on one Postgres, two workers at once, so a test
  that wrote to the account (its home base, number, photo, a saved
  flight, airplane or logbook entry) changed what every later test
  opened with, and its victim passed alone. The specs had fenced it one
  write at a time with mocks (`oneSearch`'s `ownHomeBase`, flight-plan's
  Pilot details, the setup's `blankHomeBase`); the gateway's writes the
  specs make (openapi.json's POST, PUT, PATCH and DELETE, 60 of them)
  are all mocked today but `instructor` and `delete-account`, which sign
  in addresses of their own. Now `e2e/account.ts` gives each worker its
  own developer (worker 0 the setup's, worker n `developer-n@example.com`,
  signed in once by its emailed link and its session kept on the Mac as
  the setup's is), and before each test that opens the setup's session
  puts that account back as the setup left it: no home base or number,
  no photo, no flight, airplane or logbook entry (four reads, about
  30 ms, and a write only for what is there). A spec's own session
  (signed out) is left alone; a replay has no gateway and resets
  nothing. Per test, a fresh account was a sign-in link a test, which
  the gateway's 200 an hour from one caller would not take for a night's
  818 mobile tests. The addresses are developers only by
  `docker-compose.yml`'s `APP_DEVELOPER_EMAILS` (the local and CI
  stacks); production's list is `infra/docker-compose.prod.yml`'s and the
  CloudFormation secret's, without them, and no gateway code changed. On
  a stack started before that list, a worker past 0 says so once and
  runs as the setup's developer, still reset before each test. Proof
  (the live stack, 2026-11-30): a writer (Pilot details' home base set
  to KMSN, unmocked) and a reader (Fly Here from KDLH departs no home),
  serial in one worker: before, reader then writer passed and writer then
  reader failed ("dep=KMSN&dest=KDLH"); after, both orders passed twice.
- **CI's zone and language.** `playwright.config.ts` sets the browser's
  `timezoneId` and `locale` to UTC and en-US, CI's runners', and Node's
  `TZ` to UTC before any spec makes a date, so a spec's own dates and the
  page's agree as on CI whatever the Mac's zone; `branch-specs.sh` passes
  the Mac's `TZ` and `LANG` in as they are, and repro.sh's runs read the
  same config. With `TZ=America/Chicago`, plans.spec:125 (the departure
  day from the calendar) failed before and passes after, as does
  stops.spec:247.
- **CI's cores for the map's WebGL.** WebGL is ANGLE on SwiftShader
  (Vulkan) in CI's browser image on the runner and in the Mac's
  containers alike: there is no GPU in either, and `--use-angle=swiftshader`
  or `--disable-gpu` change nothing (Chromium 158, probed on the Mac; the
  setup prints the renderer and cores in every run's log). What differs
  is the cores it draws on, twelve here and about two of a runner's four
  there. `branch-specs.sh --cpu-gl` and `repro.sh --cpu-gl` give the
  browsers two CPUs (`docker run --cpus 2`, `E2E_GL_CPUS` for another
  figure) and two workers, as CI does, by themselves for a spec whose
  file name says map, 3d or terrain (`--no-cpu-gl` off).
  airspace-3d.spec on the Mac: 34 s alone and 40 to 44 s two at once
  without it, 43 s alone and 72 s two at once with it; on CI 31 s to
  2 min.

Anything else: the job's script with the pull request's base, as its
log's first `+` lines show (`BASE=origin/main scripts/dev/check.sh
<area>`); a browser spec against a stack like CI's,
`scripts/dev/ci-stack.sh up|run <spec>|down`.

A phone's red test, and the data a browser shard ran on, come to the Mac
from the run itself, in about a minute and without building
(`scripts/dev/ci-artifact.sh <run> --names` lists a run's artifacts; each
is fetched once into `~/wingtip-ci-repro/<run>/<name>` through
`gh-api.sh`). Only a red job's artifacts are kept longer, so a failure
is replayable for a month: `playwright-<n>`, `page-<key>-<n>`,
`playwright-again` and `android-reports-*` and `android-apks` 30 days, `ios-<device>-<i>` 14
(the run's `ios-products.tgz`, about 85 MB, a week); what a green job uploads keeps
its own days. GitHub stores a public repository's artifacts free, but
each counts against a limit: the typical red shard is under 1 MB, a
bad afternoon's traces reached 1 GB a shard.

- **iOS.** The `ios` job keeps the tests as built a week, for every
  shard and for the Mac: `ios.sh` tars and gzips the `.xctestrun` and
  `Build/Products` for the simulator (no modules, objects, static
  libraries or dSYMs; links and modes kept) with the shards' plan into
  `ios-products.tgz`, uploaded as that one file (`archive: false`, so
  the artifact is named `ios-products.tgz` and is not zipped again; the
  API hands it back as the file, which `ci-artifact.sh` keeps as it is);
  a red shard keeps its result bundle as `ios-<device>-<i>` 14 days, and
  every shard its tests' seconds as `ios-timings-<device>-<i>`. The
  products are reused, not built again, while their inputs are the same:
  `ios-plan` (Linux, first) hashes apps/ios, the engine, the tests'
  fixtures, `.tool-versions` and the iOS CI scripts into a key
  (`ios-products-v1-…`) and looks for a green build of it, main's cache
  entry by that key (saved by main's night) or, for a week, a run's
  artifact named by it (uploaded by a green `ios` job); found, `ios` is
  skipped and the shards fetch those products at once (the first iPhone
  shard uploads them as the run's `ios-products.tgz`, for `repro-ios.sh`).
  `ios-plan` makes the shards' plan too (`ios.sh plan`). The shards do
  not start beside a build: with five macOS runners at once, the build
  and five waiting shards could hold every slot and leave the build none,
  and four shards beside it would save only their boots (about 1.5 min)
  while one fewer shard costs about 5 min of tests. Each shard boots its
  simulator first, quiets it (`ios_boot.sh quiet`: icloudmailagent
  disabled, BackgroundShortcutRunner and ManagementTestSubscriber
  stopped, the busiest simulator processes printed before and after, and
  by CPU seconds after the tests), then fetches the products.
  `python3 scripts/ci/ios_shards.py refresh <run>...` merges a full
  run's into `scripts/ci/ios-timings.json`, each device's own figures
  (the iPad's simulator runs the same test slower), a later run's
  winning: run it when the tests change much or a shard runs far past
  the others, and commit the file. `scripts/dev/repro-ios.sh <run> --list
  [--device iPad-2]` names what failed and what was kept;
  `scripts/dev/repro-ios.sh <run> <Class/method> [--device iPhone-1|iPad-2]`
  runs that one test with
  `xcodebuild test-without-building -xctestrun … -only-testing:` on the
  Mac's simulator of the device **on CI's iOS runtime**, in a turn of
  `one-at-a-time.sh` (the target found from the class, or named:
  `WingtipUITests/Class/method`). The runtime is the `ios` job log's
  `simulator runtime:` line (else the result bundle's own); when the Mac
  lacks it the script prints `xcodebuild -downloadPlatform iOS
  -buildVersion <version>` and stops, as the runtime is several GB and
  the owner installs it (`xcrun simctl list runtimes` names the Mac's;
  CI's was 27.0 and the Mac's 27.2 on 2026-11-30). CI keeps the runner
  image's newest runtime rather than pinning one, as a pin would
  download several GB on every job. It refuses when the job's Xcode
  build is not the Mac's (both 27.2, 27B52, on 2026-11-30).
- **Android.** Every full run keeps `android-apks`, the debug and
  androidTest APKs the shards ran, built with the engine for x86_64
  (CI's emulator) and arm64-v8a (the Mac's), and a red shard its
  `android-reports-<shard>` (the JUnit XML and logcat). `scripts/dev/repro-android.sh <run> --list`
  names what failed; `scripts/dev/repro-android.sh <run> <Class#method>`
  installs both APKs on the running emulator, or starts the first AVD
  without a window and stops it after (one at most), and runs the one
  test with `adb shell am instrument -e class`. CI's emulator is API 35;
  the Mac's AVD is what Android Studio made (API 37 on 2026-11-30). A unit
  test's failure is Gradle's `--tests` on the Mac, as above.
- **The browser suite's data.** A shard's planner runs on the warmed
  data/raw it restores by key (`e2e-raw-v2-<ISO week>`, its log's "Cache
  restored from key"). A cache has no download, so `e2e-images` also
  pushes each key's data as the image `planner:<key>`
  (`scripts/ci/e2e_raw_image.sh`, one gzipped layer of about 750 MB, once
  a week). `scripts/dev/ci-data.sh <run>` fetches the run's into
  `~/wingtip-ci-data/<key>/raw` with curl (the package is public), does
  to it what CI does (`scripts/ci/e2e_data.sh`: the elevation seed, the
  overlay tiles), and
  writes `compose.ci-data.yml` beside it: that folder over
  `/workspace/data/raw` in the planner and weather, with the CI stack's
  settings for them (no chart or FAA refresh, the recorded weather).
  With the live stack up, `scripts/dev/ci-data.sh <run> --live`
  recreates the live planner and weather on it, with the compose files
  they were started with (compose's own labels) and that override;
  `scripts/dev/ci-data.sh --back` recreates them without it, on the live
  data again. No second stack starts, the main checkout's data/ is
  never written, and the gateway, the database and the page stay the
  live stack's own.

## Recorded planner answers

`e2e/fixtures/planner.ts` (the `planner` fixture of `e2e/test.ts`)
answers a spec's `/api/planner/*` asks from JSON under `e2e/recorded/`:
`planner.answer(path, body)` for one path of the planner's document,
`planner.direct()` and `planner.throughMadison()` for C81 to KDLH's
course, checkpoints and nav log. Each recording is listed in the
fixture's `Recordings` with the path it answers, and `tsc -p
tsconfig.e2e.json` (the web area) checks it against the generated
`src/lib/api/schema.d.ts`: a field the planner renames or adds as
required fails there, not as a blank page. What a spec does not answer
still goes to the stack.

Any route a spec plans is `planner.routes()`: the course, checkpoints, nav
log, briefing, route options, stops along and notes of the route an ask
names (its departure, stops and destination), the fields, NOTAMs, photos and
services of its points, the searches, the TFRs, the airports nearest and the
live feeds, from `e2e/recorded/routes/<route>.json`, `airports.json`,
`searches.json` and `tfrs.json`. A route nobody recorded goes to the stack,
so a spec's first run on the stack logs what it still asks (a response with
a `date` header is the stack's own), and
`scripts/dev/record-route.py C81+KUGN+KPWK` records it (stops joined by `+`;
`--brief` adds the NOTAMs and the departure window, `--fields KDLH` a field's
card, `--search "q=madison&fixes=true"` a search), then `--index` lists the
recordings for `tsc`. Every ask that takes a time is recorded with `depart`
at e2e/test.ts's NOON, so the plan reads as the page's day whenever it was
recorded; the weather in it is the day it was recorded. The chart, its tiles,
the map's layers and the airports' pictures stay the stack's.

To record one again, against the live stack (`go-live.sh --up`), on
the day and cycle of `e2e/test.ts`:

1. Ask the gateway for the answer as the page does, signed in as the
   developer: `curl -s -b "<name>=<value>"
   'http://localhost:8080/api/planner/course?dep=C81&dest=KDLH' >
   apps/web/e2e/recorded/c81-kdlh/course.json` (the nav log is a stream:
   `navlog?...` into `navlog.ndjson` as sent). The cookie is the setup's
   session, in `apps/web/e2e/.auth/developer.json`'s `cookies`.
2. Bump `NOON` and `CYCLE` in `e2e/test.ts` together when the stack's
   cycle has moved on, so the recordings, the page's clock and the chart's
   edition agree.
3. `npx tsc --noEmit -p tsconfig.e2e.json`: a recording the document no
   longer fits names its field.
4. Commit the recordings with the change that needed them.

## No-stack specs

A spec on recordings needs no stack at all: `E2E_NO_STACK=1`
(`e2e/noStack.ts`, an auto fixture of `e2e/test.ts`) answers every request
to the page's host from files, after the spec's own routes and the planner
fixture's:

- **the page** from a build (`E2E_PAGE`, else `apps/web/dist`: CI's page
  for its key, cached as the stack's shards cache it, or a local `vite
  build`), served as the gateway serves it;
- **the planner's routes** from `planner.routes()` and its kind (above);
- **the gateway** from the developer's answers recorded off the live stack
  (`e2e/recorded/gateway.json`: every GET of the gateway's document with no
  `{parameter}`, checked against `services/gateway/openapi.json` by `tsc -p
  tsconfig.e2e.json`), held per test by `e2e/fixtures/gateway.ts`: a PUT,
  PATCH, POST or DELETE changes that test's copy alone and its next GET
  reads it back (a part of one record, a saved flight's watch, is a 404
  until the test puts one), so no test sees another's writes and none needs
  a sign-in; signed in is a test that opens the setup's session, signed out
  one that opens its own empty storage;
- **the map and the rest** from `e2e/fixtures/mapLayers.ts`: the chart's
  tiles, a field's aerial, photo, diagram and plates, an FAA chart's page and
  an airplane's photo a blank pixel (the suite asserts structure, never a
  picture's pixels), the ground one flat terrarium tile at C81's 240 m, the
  e2e's cut overlay tiles by range, the chart's editions, profiles, layers'
  ages, Class B, airports in view, obstacles and airspace volumes (one
  answer for any box) and the airports' index (`recorded/map.json`,
  `airports-index.json.gz`), what the dry run asks wherever it flies (the
  copilot's look around, the airspace ahead, the live feeds) as at C81, live
  traffic as CI's stack's 503, and, exactly as asked, any field, search,
  GET (`recorded/asks.json`; a time or a list of fixes in its query aside),
  stream (`streams.json`: nav logs, the chart vision), POST by its body
  (`posts.json`) and file (`files/`, served by the server below, as Chromium
  cancels a download a route fulfils); planespotters' photos as none;
- **a spec's own asks** (`route.fetch()` to change an answer on its way in,
  `page.request`) from `e2e/noStackServer.ts`, Playwright's `globalSetup`
  with no stack, on the base URL, from the same handlers; a 599 names what
  none answers.

What none of them answers is refused, and the test fails naming each method
and path, so a new ask is seen the first time. The base URL
(`localhost:4199`) is not the live stack's, its session file is its own
(`e2e/.auth/no-stack.json`), and on CI the browsers run in their image on an
internal Docker network (`wingtip-offline`, no gateway), so nothing leaves;
the page is told it is online (`navigator.onLine`), as WebKit and Chromium
with no way out say they are not, and the page's queries then wait 30 s a
retry (overlay.spec's Google session, stops-points' Direct to, places-card's
Try again, run 46495777793 and after).

**Recording.** `scripts/dev/record-route.py` records a route's bundle, a
field, a search or any GET (`--ask`); `scripts/dev/record-stackless.py`
the gateway and the map, and with `--only` a stream (`--stream`), a POST
(`--post PATH BODY`) or a file (`--file`), signed in as the developer by the
emailed link (Mailpit's API). A red's `error-context.md` names what it
asked, and its HAR holds a POST's body.

**Which specs.** `apps/web/scripts/recorded-specs.mjs`, from the specs
themselves, never a list kept by hand: a spec whose top-level
`test.beforeEach` asks the planner fixture is on recordings, unless it signs
a pilot in by the emailed link (the stack's inbox), 135 on 2026-11-30 with
900 tests, and its tests not tagged `@e2e` run with no stack. Its `@e2e`
journeys and every other spec stay on the stack: `e2e.sh` passes the shards
`--grep-invert` of exactly those tests (`--stack-grep`), so each test runs in
one place.

**On CI**, `e2e-plan`'s no-stack side takes the tests the change reaches
(every one at night, in a full run, with `tests`' `e2e:`, or `areas: e2e-recorded`
alone) and gives a runner to each `RECORDED_MIN_TESTS` (15) of them, at most
`RECORDED_RUNNERS` (8 on a pull request, 16 otherwise), `RECORDED_WORKERS`
(2) browsers each, balanced by their tests' seconds (`e2e_shards.py`, as
the stack's shards; main's full run keeps each test's seconds). The runs
below split by count, Playwright's `--shard`, before that. Measured on GitHub, 2026-11-30:

| Run | Runners × workers | Tests | Result | Job, first to last |
|---|---|---|---|---|
| 46463795462 | 2 × 4 | 267 | stopped at 15 min, 128 and 123 of 134 passed | 15 min |
| 46495777793 | 8 × 2 | 900 | 66 red, four shards stopped at 15 min | 9 to 15 min |
| 46505801812 | 16 × 2 | 900 | 581 passed, 23 red | 13.5 min (reds' retries) |
| 46512911516 | 16 × 2 (Playwright's --shard) | 900 | **772 passed, 0 red, 3 flaky** | 8.7 min (runners 89 to 475 s) |

Two workers or four make the same throughput, about ten tests a minute a
runner (a test 10 s on two, 20 s on four: SwiftShader draws the map on the
same four cores), so the wall time is the runner count and the balance:
setup is 15 to 23 s with the page cached. The stack's own shards (run
46463143456) took 329 to 1,271 s each, 72 to 165 s of it to start and warm
the stack.

Split by count, the runners were uneven (89 to 475 s in the green run):
split by each test's seconds, as they are now, sixteen would take about 4.3
minutes each by that run's timings (an estimate until a night has measured them).

It is **in "CI passed"** (11b49a7b0), so a red no-stack run fails the pull
request. A pull request reaching most specs (a change to a shared
component) takes as long as its slowest no-stack runner; a change reaching a few specs is
one or two runners of under two minutes.

**Flaky with no stack** (passed on retry in run 46512911516):
places.spec:19, problems.spec:158 and stops.spec:129; route-change.spec:110
(the fit in flight, `motion: true`) was the run before.
