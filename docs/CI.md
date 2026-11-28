# CI

What runs, when, and how to move it onto the owner's Mac mini.

## Rules

The owner, 2026-11-10: "how can we make it permanent rule to keep CI
efficient, using cache, non-redundant testing and latest versions and
warnings as errors etc." These are those rules (decision
[0034](decisions/0034-ci-stays-lean.md)); a guard enforces each one a
script can check, and the rest are for whoever writes a test or a job.

1. **A pull request is green or red in about 3 minutes** (tier 1, below;
   the owner, 2026-11-10: "3-minute gate: browser smoke, images and
   iPhone UI smoke run after merge"). The budget is the run from its
   first job's start to its last job's end, and never less than its
   longest job's: a pull request that touches a phone app waits for that
   app's build too. Each job's budget, in minutes (`BUDGETS` in
   `scripts/ci/ci_budget.py`): `changes`, `api-compat`,
   `dependency-review` 1; `engine-wheel`, `infra`, `test-jobs`,
   `test-ingest`, `test-weather`, `test-flight` 2;
   `guards`, `test-web`, `test-engine`, `test-gateway`, `test-planner`,
   `test-wingtip` 3; Android 5, iOS 6. After merge: the image builds 4,
   each `e2e` shard 8, main's push 14 in all. The `budget` job writes
   every run's table to its summary, and a job over its budget, a job
   with none, or a run over its total is a warning on the run.
   *Guards:* `ci_budget.py` (warns, never fails); `test_tiers.py` fails
   a tier-1 job given more than 3 minutes, the phones' builds aside.
2. **Every check in exactly one tier**: the pull request (tier 1, which
   main's push runs again, every test rather than the affected ones),
   after merge on main (tier 2), or the night (tier 3). "CI passed" waits
   for every fast tier-1 job and no other (decision 0066: the browser specs
   and the phones run beside it, never gating); the browser suite and the image
   builds are tier 2 and stay there; no tier-1 job needs a later one. A
   browser journey (a spec file, or a top-level `describe` in one) has one
   `@smoke` test; every spec has a `@smoke` or `@flight-critical` test or
   is listed in `scripts/ci/test_tiers_nightly.txt`; every iOS UI test
   class is in main's push's `-only-testing` or the night's full run, and
   a pull request's iOS run has none; and no check command runs in two
   pull-request jobs. *Guard:* `test_tiers.py`.
3. **Only what a change touches.** Each job runs behind `changes`' path
   filter (`scripts/areas.yml`), and a skipped job counts as passed.
   Within a job, a pull request runs the tests its change reaches: Vitest's
   `--changed` against the main it lands on, the engine's touched crates
   and those that use them (`scripts/ci/engine_affected.py`), each Python
   suite's own leg. A pull request of words only (docs, Markdown, skills,
   notebooks) runs `changes` and `guards`' seconds-long checks, nothing
   else; a web change never builds the phones (only the code generated
   into them does). Yet every app a pull request changes is built in
   tier 1 (#499; its own tree, decision 0044): the web app's `vite build`,
   Android's compile and iOS's build. *Guards:* `scripts/areas.py check`
   keeps the filter the table's; `test_tiers.py` the apps' builds.
4. **Cache everything; main and the night save, pull requests read.**
   Each cache step has an id and, on a miss, says so
   (`::notice title=Cache miss::<name>`); `budget` lists the misses, and
   on main, whose saves every pull request reads, a miss is a warning (a
   key that rotates weekly is expected to miss once a week). The store is
   GitHub's 10 GB a repository, past which it evicts the least recently
   used: on 2026-11-14 it held 10.86 GB, 5 GB of it code scanning's
   dependency caches written from PR #577's pushes, and main's iPhone
   DerivedData went within an hour of being saved, so every iOS run that
   day built from nothing (9-22 min). Since then code scanning runs on
   main alone with no dependency cache (`codeql.yml`), a closed pull
   request's caches are deleted (`pr-caches.yml`, `scripts/ci/pr_caches.sh`),
   and `budget` warns once the store passes 9 GB. *Guard:* `ci_budget.py`.
5. **Newest versions, warnings fatal.** docs/versions.md's rules: every
   toolchain and library on its newest stable release, majors too; a
   held one is listed there with why. Renovate (`renovate.json`) keeps
   one issue, its Dependency Dashboard, "Newer versions (Renovate
   dashboard)", listing whatever is behind, the pinned Actions' newest
   commits too. It runs in dashboard-only mode: no pull request opens and
   nothing merges until the owner ticks an update in that issue (one at a
   time), and the repository's GitHub writes stay the one issue's edits
   (decision 0024: no bot pull requests; CLAUDE.md, "Write to GitHub
   gently"). Warnings are errors in tsc (strict), ESLint (`--max-warnings
   0`), Swift, Clang, Kotlin, Android lint, Rust, clippy, javac, pytest
   and ruff. *Guard:* `warnings_fatal.py`.
6. **Batch pushes.** Every push to a pull request runs CI again and
   cancels the run before it: commit as you go, push when the change is
   whole. The integration branch above all: 8 of its pull request's last
   20 runs (2026-11-13/14) were cancelled by the next push, one 16.6
   minutes in, 2 of the 20 green, and a push to `claude/validate-<wave>`
   cancels any validation running the same way, and a push to
   `claude/check-<topic>` that branch's last check ("Validating a wave").
   Merge the wave's branches into `claude/integration` locally, then push
   its tip once; in the validation pass, push once per set of fixes, after all
   of the set's own checks have passed, and not again until its run ends.
   A red run is not cancelled (it was, by `halt`, until 2026-11-28: the phones' builds died twice): one run reports every failure. And the pre-push hook holds a push against the branch
   it builds on (main, or the wave's), so it refuses only what that push
   added and is not skipped. Its default is `scripts/dev/preflight.sh`
   ("Pass first time", below).
7. **Never raise a timeout to get green.** A job that runs long is made
   faster (a cache, a smaller set, a split) or moved to the night; its
   budget moves only with the reason in the commit.
8. **No flaky tests.** A pull request retries a browser test once at
   most (`playwright.config.ts`); a test that passes only on its retry is
   moved to the night within a day, and the nightly flake hunt keeps it in
   the one issue "Flaky tests (nightly)" until it is fixed. *Guards:*
   `test_tiers.py` (retries); `flaky_tests.py` (the issue).
9. **No live internet in pull-request tests.** Tests read recorded
   copies, not NOAA, AWC, FAA or adsb.lol; the night's `sources` job asks
   each live source once whether it still answers
   (`scripts/ci/sources_answer.py`). The browser suite's weather is a
   recorded day, its times moved to now (below, "Live sources"); its
   radar and satellite times, the model layer and adsb.lol are still
   live. *Guard:* `sources` at night.
10. **A red night comes first, and a red main.** A scheduled run of CI,
    Native iOS or Native Android that fails writes its section of one
    issue, "Nightly CI failed"; main's push that fails after a merge (tier
    2) writes its section of another, "Main CI failed (after merge)". Each
    is labelled `ready`, written at once (`nightly-issue.yml`,
    `scripts/ci/nightly_issue.py`, one write a run), holds no merge, and
    is fixed before new feature work.
11. **CI runs what the Mac runs.** A step calls `scripts/dev/check.sh`,
    `scripts/ci/*` or `scripts/build/*`; no logic lives only in YAML
    (`scripts/ci/guards.sh` runs on the Mac as in the guards job). A
    `run:` over 15 lines is a script waiting to be written: the ones
    there were when the rule came in are listed in
    `scripts/ci/workflow_rules_allow.txt`, which only shrinks. *Guard:*
    `workflow_rules.py`.
    The stock linters do the rest of the looking: actionlint 1.7.12
    (syntax, expressions, and the shell of every `run:` through
    shellcheck) and zizmor 1.32.0 (script injection, credentials left in
    a checkout, permissions, triggers), run by `workflow_rules.py` at the
    versions in `.tool-versions` (settings in `.github/actionlint.yaml`
    and `.github/zizmor.yml`, each exception with its reason); shellcheck
    0.11.0 over every tracked shell script and the pre-push hook
    (`scripts/ci/shellcheck.sh`, `.shellcheckrc`; `scripts/` alone until
    2026-11-14, which left infra's deploy and backup, the engine's phone
    builds and `.github/e2e-keys.sh` unlinted); lychee 0.24.2 over the
    Markdown's links and heading anchors, offline (`scripts/ci/check_links.sh`,
    `lychee.toml`). All are installed by mise through
    `scripts/build/tool.sh`, the Mac and CI alike, so a finding is the same
    in both. Where a step's text must be shell and not a template, an
    untrusted or even a static `${{ }}` goes through `env:`.
12. **Every failure names what failed.** A job puts the failing test and
    its first error on the run as an `::error` annotation and uploads its
    log on failure; no `|| true` hides a check (the few read afterwards
    are listed, each with why). A red run's summary then gathers them:
    each failed job's first error and the narrow command that reproduces
    it on the Mac (`scripts/ci/failure_summary.py`, in the `budget` job,
    one table a job a row), which is what decision 0042 asks to be run
    before the fix is pushed. A job that leaves no annotation gets only
    its failed step and its whole area. *Guard:* `workflow_rules.py`
    (`|| true`).
13. **A rule is tested once, at the lowest level that can hold it.** An
    aviation rule is tested in the engine against the shared fixtures
    (`apps/web/src/lib/fixtures`), which every app's tests read rather
    than keeping their own copy of a rule's expectations; a screen has
    unit tests; browser and UI tests prove journeys only. Written policy.
    And every test asserts: a test whose body holds no assertion and
    calls no helper that does, or one skipped with no condition
    (`test.skip("…")`, `@pytest.mark.skip`, `#[ignore]`, `@Disabled`,
    `@Ignore`, `.disabled`), fails, in every suite but vitest's, whose
    `vitest/expect-expect` and `no-focused-tests` are ESLint's; a focused
    browser test is ESLint's and Playwright's `forbidOnly`. *Guard:*
    `test_assertions.py`.
14. **Least privilege.** Every workflow has a top-level `permissions:`,
    read-only but for the few that write (listed with why); every action
    outside the repository is pinned to a commit; no
    `pull_request_target`; a fork's pull request gets no secrets, and
    the self-hosted runners serve no fork (the runner variables stay unset
    while the repository is public, "Where it runs"). *Guard:*
    `workflow_rules.py`.
15. **macOS minutes are scarce.** The iOS tests (and TestFlight on main)
    are the only macOS jobs; anything that can run on Linux does.
    *Guard:* `workflow_rules.py`.
16. **Small configuration.** The workflows' lines in all stay within the
    budget in `workflow_rules_allow.txt`, set at the total on
    2026-11-10 and lowered with the tiers. *Guard:* `workflow_rules.py`.
17. **A generated file is checked before the job builds or tests further**
    (decision 0044). The iPhone job builds, checks the string catalog,
    then runs the tests (`scripts/ci/ios_test.sh`): in run 43732738720 it
    ran 753 s of green tests before the catalog failed it in ten.
    `test-engine` holds the committed WebAssembly to the engine before
    `cargo test`; the phones' models, the tokens, the screens and the
    icons are `test-web`'s own `generated` leg; `python_suite.sh` checks
    the connector's calls before pytest. *Guard:* `test_tiers.py` (the
    iPhone job's order).
18. **A pull request runs the browser specs its change reaches, and the
    gate waits for them** (decision
    [0048](decisions/0048-browser-specs-gate.md), the owner, 2026-11-19:
    "make it a hard rule so we don't waste time"). The `specs` job
    (`scripts/ci/browser_specs.py`) follows each changed file to the specs
    whose screens it draws or feeds (`apps/web/scripts/reached-specs.mjs`:
    the source files that hold a spec's test ids and what they import,
    within the features those are in, by dependency-cruiser's graph); a
    change to the page's HTML, the styles, the build's config, the
    packages, the tokens or an API document runs the `@smoke` set. `e2e`
    runs them on the phone project, three a shard and ten shards at most,
    each shard given its own specs by their time (`scripts/ci/spec_seconds.py`:
    longest first, each to the shard with least; the times are the night's
    median of the last day's runs, in the Actions cache `e2e-spec-seconds-`),
    not Playwright's `--shard`, which deals an equal count of tests: PR
    #589's ten shards took 240 to 730 s of tests (run 44951296175), the
    run waiting on the slowest.
    It replaced 0044's rule that a pull request ran only the specs it
    added or changed, beside the gate: a three-day redesign changed few
    spec files, so almost none ran, and #585 merged with three red. A
    web change now takes the pull request past the three minutes, to the
    browser run's 6 to 15. On the Mac, a branch passes the specs reached
    since its last pass before its push (`scripts/dev/branch-specs.sh`),
    and a spec red here alone is run on `scripts/dev/ci-stack.sh`, a copy
    of this job's stack; the whole reached set is this job's. *Guard:*
    `test_tiers.py` (`specs`, `e2e-page`, `e2e-page-push`, `e2e-images` and `e2e` are tier 1 and in
    the gate, and `e2e` runs what `specs` chose).
19. **No job waits for what it does not use** (decision 0044). The
    guards' three legs waited about a minute each for the engine's wheel
    (run 43783303925), which only the planner's flight-critical test
    imports: that test is `test-python`'s now, the planner's own suite
    when it runs and a `flight` leg when it does not
    (`scripts/ci/plan.py`), and the guards start with the run. The
    build check makes no `.br` or `.gz` (`WINGTIP_PRECOMPRESS=0`): it
    reads the JavaScript's own bytes and serves nothing, and they took
    the build from about 30 s to 89; the images' builds make them.

The guards run in the `guards` job, seconds on every change; run them on
the Mac with `python3 scripts/ci/<name>.py`, or all of them with
`scripts/ci/guards.sh` (`WEB=false ENGINE=false FLIGHT=false` for the
seconds-long ones).

### Live sources

The browser suite's stack (`infra/docker-compose.ci.yml`) turns the
FAA's downloads off, and its weather service replays a recorded day
rather than fetching one (`WEATHER_REPLAY`, `services/weather/app/replay.py`;
CI audit 2026-11-23, M2): the METARs, TAFs, winds aloft, SIGMETs, AIRMETs,
G-AIRMETs, PIREPs, the SPC outlook, GLMP's modelled weather (cut to the
corridor) and the TFRs in `apps/web/e2e/fixtures/weather` (1.1 MB), written
at the start with every time in them moved by the whole hours from the
recording to now, the reports' own day-and-time groups too. So a spec reads
the same weather every night: brief-glance's private-field line and
pass-times' TFRs went red on one night's reports alone. A new recording,
from a live store, is
`python -m app.replay record data/raw/weather apps/web/e2e/fixtures/weather`
in the weather image. Still reached live while a test runs: the radar's
and the satellite's newest times (IEM, nowCOAST), the model layer
(NOMADS), USGS elevations (seeded from
`apps/web/e2e/fixtures/elevation_cache.csv` for the corridor only) and
adsb.lol traffic. The unit suites have no network guard either; a socket
guard in `pytest_guards.py` is the follow-up.

**Waits in the browser specs.** No time is slept before a measure: a
spec waits on what the page says (a web-first assertion, `expect.poll`,
`toPass`, `settled()`, the page's own marks), and `e2e/pacing.ts` is the
one home of `waitForTimeout`, for time that is the test's input (`hold`:
a finger held, a gesture's beat) or its claim (`watchFor`: nothing
happens in a window), and `steady` for a reading with no mark of its own.
ESLint refuses a `waitForTimeout` anywhere else, and a route glob whose
`**` follows a word (`"**/api/x**"` is `[^/]*` at its end: a URL
predicate instead). The shared session (`auth.setup.ts`) signs in by
API, with no page to wait on.

## The result cache (decision 0067)

A pull request's test-web, test-engine, test-gateway and Python legs are skipped ("Reused green result") when their input hash (`scripts/ci/reuse.py`) matches a green one: `mark-green` saves a tiny cache entry for each suite that passed. A fix push reruns only what it touched.

## The tiers

The owner, 2026-11-10: "3-minute gate: browser smoke, images and iPhone
UI smoke run after merge." Before, "CI passed" waited for the browser
suite's shards' neighbours, every unit suite in full and the iPhone's UI
smoke: about 8 to 14 minutes a pull request (15.4 in run 42876898472, of
which 7 waited on a rerun of Android). Now a pull request waits for tier 1
alone, and the slower proofs run on main's push once it has merged, where
a failure is one issue, not a held merge. `scripts/ci/test_tiers.py` holds
`ci.yml` to this shape.

**Tier 1, the pull request's gate** (what "CI passed" waits for, but for `android`, `ios` and the browser jobs, which run beside it: decision 0066; main's
push runs it again, every test rather than the affected ones). Each job
only where the change touched what it reads (`changes`; a skipped job
counts as passing). Expected times are each job's own, from its start;
they are what the budgets allow, to be lowered once runs show them:

| Job | What | Expected |
|---|---|---|
| `changes` | The path filter, and whether a pull request is words only | under 30 s |
| `engine-wheel` | The engine's Python wheel, once a run, for every job that imports it (cached: seconds; an engine change compiles only what it changed, from main's last build) | 20 s warm, 1-2 min on an engine change |
| `guards` | Every quick check, in three legs on a runner each (`repo`, `web`, `engine`), each leg's checks all started at once (`scripts/ci/guards.sh`): the paths filter, the rules boundary, the legal pages, the tiers, warnings fatal, the workflows' rules, the links; file sizes, toolchain versions, the brand tokens, unused Python, the simplicity rules (Semgrep, jscpd, the ratchet); ruff and the Python's layout; where the change touched them, the website, the web app's tsc, ESLint, Prettier, knip and layers, SwiftLint and detekt, the web's engine rules, and the engine's layering, WebAssembly size, cargo-machete, rustfmt, clippy and open-source notices (`scripts/build/licences.sh engine --check`); and the engine's flight-critical examples | 1-3 min (its slowest check: ESLint on a web change, clippy on an engine change) |
| `test-web` | Three legs, a runner each (`scripts/ci/web_suite.sh`; one after the other they were 4.0 minutes, and two at once on one runner slower still): `tests`, Vitest over the tests the change reaches (`--changed`); `build`, `vite build` and the first-load budget; `generated`, the generated files are the committed ones, on a pull request only those it touched (`scripts/ci/web_generated.sh`: the phones' models and engine calls, the icons, and each design generator of `scripts/areas.yml`'s `generators` table, the tokens, the map style, the screens, the words and the card actions, each by its generator, source and output) | 1.5-2.5 min |
| `test-engine` | The committed WebAssembly, where its inputs changed, first; then `cargo test` over the touched crates, those that use them and the contract test (`scripts/ci/engine_affected.py`) | 1-3 min |
| `test-python` | One leg per suite the change touches: `test-planner`, `test-wingtip`, `test-jobs`, `test-ingest`, `test-weather` (`scripts/ci/python_suite.sh`); and `test-flight`, the planner's flight-critical test alone, on every change but words that does not run the planner's suite | 1-3 min each |
| `test-gateway` | The Java's layout and `mvn test`, when the gateway changed | 2-3 min |
| `api-compat`, `dependency-review`, `infra` | An API document's breaking changes; a manifest's or lock's new advisories; the production files | under 1 min |
| `android` (beside the gate) | `native-android.yml`: the engine (cached), compiled, `testDebugUnitTest lintDebug` with Gradle's caches | 4-5 min |
| `ios` (beside the gate) | `native-ios.yml` with `unit_only`: XcodeGen, the build, the string catalog held to what the Swift says, then the unit tests (`WingtipTests`) on the newest iPhone simulator (`scripts/ci/ios_test.sh`), DerivedData restored from main | 4-6 min |
| `specs`, `e2e-page`, `e2e-page-push`, `e2e-images`, `e2e` (beside the gate; two specs a shard, sixteen shards at most) | On a change to the web app or an API document: the browser specs it reaches (rule 18), against the stack built from the commit, on the phone project, three a shard, dealt to the shards by their time | 6-15 min |

A pull request that leaves the web app alone is about 3 minutes in all: `changes`, then the wheel from
its cache, then `guards` beside the tests. One that changes the engine
takes about 4 (the wheel and the crates compile what changed); one that
touches a phone app waits for that app's build, and one that touches the
web app for the browser specs it reaches. A pull request of docs,
Markdown, skills or notebooks runs `changes` and the seconds-long guards:
under a minute.

**Tier 2, after merge** (main's push; nothing waits for it):

| What | Expected |
|---|---|
| `e2e-images`: the browser suite's images, each built once per key (on a pull request too, for its specs); the page is built by `e2e-page` with a read-only token and pushed by `e2e-page-push`, which runs nothing of the branch (security review 2026-11-23, H2) | 1-3 min |
| `e2e` (3 shards): the `@smoke` and `@flight-critical` browser tests on the phone project and on `webkit-ipad` (Safari's engine on an 11-inch iPad Pro upright, touch: the iPad is the primary device, decision 0058; its project runs only that set, at night too), and `sheet-webkit.spec.ts` on `webkit-phone`, against the whole stack, in a slim copy of the Playwright image (`.github/ci-images.hcl`: no full Chrome or Firefox; WebKit kept, keyed on the recipe too by `scripts/ci/playwright_slim_key.sh`) | 5-8 min |
| `build-images`: every service image whose inputs changed, pushed as `:sha-<commit>` for Promote | 1-4 min |
| Native iOS's own run: the unit tests, the `CardSmokeTests` UI smoke and `IPadLayoutTests` on the iPhone and the iPad, and `DocumentsIPadTests` on the iPad alone, each its own runner (`test`, `test (iPad)`: the iPad is the primary users', the owner 2026-11-21), then TestFlight and, once Apple has processed the build, the beta group (`testflight_beta.py`, up to 20 min more; docs/store/beta.md) | 6-8 min, then up to 20 |
| Native Android's own run: the build, unit tests, lint and a debug APK; the signed release bundle to Play's internal testing where `PLAY_SERVICE_ACCOUNT` is set (`play_internal.py`) | 4-6 min |
| CodeQL (`codeql.yml`): the six languages on main's push and on Mondays, `build-mode: none`, no dependency cache; never on a pull request. It takes over once the repository's default setup is off (Settings, Code security, CodeQL analysis, "Disable CodeQL"): GitHub runs that one on every pull request too, and refuses an advanced workflow's results while it is on | 4-6 min |

About 10 minutes after a merge, in all. A red run writes its section of
one issue, "Main CI failed (after merge)", labelled `ready`
(`nightly-issue.yml`, one write; rule 10), for the next agent to fix.
Promote publishes only a commit whose whole run on main passed.

**Tier 3, every night** (CI at 09:17 UTC, Native iOS at 09:37, Native
Android at 09:47, as asked: GitHub has started them 7 to 9 hours late), or
by hand (Run workflow), unchanged. While a wave is open the three run on
`claude/integration` too (`night-integration`, `night_integration.sh`),
its reds in an issue of their own, "Nightly CI failed (claude/integration)"
(the owner took the CI audit's H4, 2026-11-23). Playwright stops itself at
28 minutes, under the shard's `timeout 1800`, so a long shard still
writes its report, and each shard names every red test in one annotation
(`e2e_summary.py`) past GitHub's ten a step; a failed iOS or Android test
or lint error is an annotation of its own (`ios_failures.py`,
`android_failures.py`).

| What | Expected |
|---|---|
| CI: every unit suite in full, every browser test on the phone, desktop, the iPhones and the iPad dealt by time over twelve shards, the whole iOS audit (WebKit, every device) on four of its own (over ten by `--shard`, six to eight shards a night met the 1800 s wrapper; CI audit 2026-11-23, H1), WCAG 2.2 and Lighthouse; the API reference, Javadoc and wingtip's pdoc; the flake hunt | ~15 min |
| Native iOS, `full`: the whole suite (launch, flow and accessibility tests, the store shots, `CardRuleTests`, `CardScrollTests`) and the device's first screen, on the iPhone, the iPad and iPhone Duo, each its own runner (`test`, `test (iPad)`, `test (iPhone Duo)`): the three on one runner took over 80 minutes and were cancelled at the limit twice (#572) | ~30 min each |
| Native Android: the build, a debug APK, then the instrumented tests on an API 35 emulator, `device (phone)` every test and `device (tablet)` (a Pixel Tablet, 1280 x 800 dp) the `@LargeScreen` ones, each its own runner; a wave's validation runs both too, a pull request neither | ~15 min |

## Validating a wave

The owner, 2026-11-21 (decision
[0054](decisions/0054-validation-on-github.md)): "Do everything you can
do", taking the recommendation "a workflow you trigger runs the full
browser suite and both phones across many runners on a wave branch, so
validation takes minutes, not hours, and the Mac never swaps. The repo is
public, so minutes are free." A wave's heavy validation is GitHub's; the
Mac runs only the narrow tests and quick checks a branch runs before its
push (decision 0042), and `.claude/hooks/guard.py` refuses a whole suite
there, live stack or not.

Validation is smart (the owner, 2026-11-22, decision
[0062](decisions/0062-smart-validation.md): "I think you can make
validation smart but you didn't do it. This happens over and over
again."). Each branch is checked on GitHub as soon as its fix is ready.
After a red run, only what failed runs again, along with what the fixes
reach. One full run ends the wave. All three go through
`scripts/dev/validate-wave.sh`, and its push to a branch starts
`.github/workflows/validate-wave.yml`. That workflow calls `ci.yml` with
`wave: true`: the same jobs and scripts as every run, none copied.
`scripts/ci/validation.py` tells the three apart by the branch:

```sh
scripts/dev/validate-wave.sh --check              # claude/check-<topic>: this branch alone, early
scripts/dev/validate-wave.sh wave3 --failed       # claude/validate-failed/wave3/<run>: the newest red run's failures
scripts/dev/validate-wave.sh wave3 --failed 45089884568   # that run's
scripts/dev/validate-wave.sh wave3 --full         # claude/validate-wave3: everything, the last proof
```

**1. A check, per branch, early.** An agent pushes its branch to
`claude/check-<topic>` the moment a fix is ready, before or after it is
merged into the wave. A dispatch of `validate-wave.yml` on a branch does
the same once the workflow is on main; its `base` input picks the branch
to compare against.

- **The base:** the nearest of `claude/wave*`, `claude/integration` and
  `main`, the one the branch is fewest commits ahead of (GitHub's compare
  API).
- **What runs:** what a pull request would run for that diff. The paths
  filter picks the areas and their unit tests. `browser_specs.py` picks
  the specs the diff reaches, on the wave's four projects (`mobile`,
  `desktop`, `webkit-phone`, `webkit-ipad`) rather than the pull request's
  one, so a red the full run would find shows here. A branch that
  reaches half the suite or more runs the wave's own 16 shards of it.
  iOS runs its unit tests alone.
- **Cost:** a few minutes on GitHub's runners and nothing on the Mac.
  Each check branch is its own concurrency group, so two agents' checks
  never cancel each other.

**2. A rerun of what failed.** After a red run, the fixes are merged into
the wave and its tip is pushed to `claude/validate-failed/<wave>/<run>`.
The run is the wave's newest failed one unless named. The script deletes
the wave's older rerun branches; their runs are kept. Reading the red run
through the API, the `changes` job takes:

- **Jobs:** each job that failed or was cancelled (`validation.py`'s
  `AREAS` gives the filter it is due under), and each one the commits
  since that run's commit reach (the paths filter, with that commit as
  its base). The guards run on every run, since any file reaches them.
  iOS runs its iPad legs only when iOS failed.
- **Browser tests:** the hard reds of each red shard's Playwright run
  summary (not the tests that passed on their retry), and
  `browser_specs.py` deals the shards:
  - each known red runs on its own project with `--retries=0`, six to a
    shard (`REDS_A_SHARD`). It keeps its own timeout, so it still fails
    the run, but it cannot spend a shard on the retry's second timeout;
  - a known red's spec that the commits changed or reach runs whole on
    the wave's projects, still with no retry, since its lines may have
    moved;
  - every other spec the commits reach runs on the wave's projects with
    the usual retry. When they reach half the suite or more (a shared
    hook such as `useOpenScreen.ts` reaches 190 of 191 specs, and each of
    wave 3's fix rounds reached all 191), only the specs they edit run,
    and the rest are left to the full run;
  - a shard that left no list of its reds (its setup failed, it timed
    out, or a setup test failed and the rest did not run) runs again
    with the arguments its annotation gives (`e2e_summary.py`'s `args:`
    line, or `--shard=k/16` for a wave's run from before that line
    existed);
  - when the browser tests never ran at all (the images or the plan
    failed), the whole suite runs again.

  The specs job says which it did, in its log and its summary: how many
  specs it picked of how many the commits reach, with the known reds and
  lost shards, or that it fell back to every spec and why.

`GH_TOKEN=$(gh auth token) python3 scripts/ci/validation.py show <run>`
prints what a rerun of a run would take. Run 45089884568 gives 53 reds (by file and line),
one lost shard, both phones, the engine, wingtip and the X-Plane leg.

**3. One full run, at the end.** Once the checks and reruns are green,
the wave's tip goes to `claude/validate-<wave>` (`--full`, or no flag).
`changes` takes everything as due: `validation.py` writes `all=true` and
`plan.py` builds both phones. The run is the night's, without the audits,
the flake hunt and the issue, and with CI's usual retry:

| What | Shards / runners | Expected |
|---|---|---|
| `guards` (three legs), `test-web` (three), `test-engine` (every crate), `test-python` (every suite), `test-gateway`, `test-sim`, `infra` | one runner each | 1-5 min |
| `build-images`: every service image, built, not pushed | 1 | 2-6 min |
| `e2e`: every spec on `mobile`, `desktop` and `webkit-phone`, and on `webkit-ipad` the smoke set and the `ipad-*` specs (`browser_specs.py`'s `WAVE_SHARDS`), after `e2e-images`; dealt to the shards by time, slowest first to the least loaded, from the night's seconds or else the last whole validation's (`spec_seconds.py latest`, each spec's seconds summed over its shards), and by Playwright's `--shard` where neither is there | 16 | ~13-14 min (4.5-20 by `--shard`, run 45127491141) |
| `e2e`, the iOS audit: `e2e/ios` on every device (`IOS_AUDIT`), by project as at night (`browser_specs.py`'s `AUDIT_PROJECTS`), so a wave green here is not red the first night after its merge (the owner, 2026-11-27: "Add it") | 4 | ~15-17 min passing (some 200 tests a shard) |
| `ios`: `native-ios.yml` without `unit_only`: on the newest iPhone the build, once for every leg (`ios_products.py`), then `WingtipTests` and `CardSmokeTests`, as main's push runs them; on the newest iPad its whole suite, as the night runs it, in four legs (`test (iPad 1/4)` to `test (iPad 3/4)`, the UI classes `ios_test.sh`'s `IPAD_LEG_1` to `IPAD_LEG_3` name, and `test (iPad 4/4)`, every other test; decision 0058), each booting its simulator while the iPhone builds and testing that build, on macOS | 5 | 8-13 min to the build, ~20 (iPhone), ~25-30 min (each iPad leg) |
| `android`: `native-android.yml`, `testDebugUnitTest lintDebug assembleDebug` (the APK kept with the run), and beside it, not after it, the emulator's tests on the phone and the tablet | 3 | 4-14 min, ~8-15 min (each device) |

About 25 to 30 minutes from the push, the iPad's legs the longest: the
iPhone's build (some 8 to 13 minutes, the engine and the app) and then the
longest leg's tests (the card rule's suite alone some 15). Before the
build was shared and the shards dealt by time it was 33 (run
45127491141, 2026-11-23: each iPad leg's own build 13 minutes before its
first test, the slowest of sixteen shards 20 and the Android devices
starting at minute 14). GitHub runs 20 jobs at once on
a free account, so the sixteen shards and the short jobs share them.
`CI passed` is the verdict; `budget` holds the run to the night's budgets
and names each failure with its narrow command (`failure_summary.py`),
and each e2e shard writes its failures as annotations, as on every run.
Read it with `gh run list -w "Validate wave" -b claude/validate-<wave>`
and `gh run view <id> --log-failed`. A failure is reproduced with that
narrow command, fixed on its branch (and checked there, above), merged
into integration, and the tip pushed again with `--failed`; the full run
comes once more, last. Every `claude/validate-*` push is one concurrency
group (`validate-wave`, cancel-in-progress), so a newer validation
cancels an older one, whichever wave or kind it was. It opens no pull request or issue and
pushes no image but the browser suite's `e2e` ones, as a pull request's
run does; Promote and the nightly issue follow `CI` alone. Caches are read as on any branch (main's), and a cache
a wave saves stays on its branch.

Then the wave's pull request to `main` runs tier 1 as always, and merges
itself once "CI passed" is green. Pushing any other `claude/` branch
starts no CI, but `claude/validate-*`, `claude/validate-failed/*` and
`claude/check-*` (this workflow) and `claude/native-*` (the phones' own
workflows).

## What gates a merge

main's ruleset requires one check, **CI passed** (the `passed` job in
`ci.yml`), and `auto-merge-agents.yml` merges a pull request on it. It
fails if any job it waits on failed or was cancelled; a skipped one
counts as passing. It waits on the fast tier-1 jobs above, not the browser specs or the
phones' builds (decision 0066, superseding 0048 here: they run beside it,
and one red after merge is the "Main CI failed (after merge)" issue), and nothing after merge:
the smoke set and the image builds report on main's push, and a failure
there is fixed forward (the owner, 2026-11-07, then 2026-11-10).

The phone builds are among the jobs it waits on. They used to be
workflows beside CI, which the ruleset could not require (a
path-filtered workflow stays pending on every pull request it skips), so
#499 merged with the Android app not compiling (fixed in #501). Now
`native-android.yml` and `native-ios.yml` are reusable workflows as well
as their own, and `ci.yml` calls them as the `android` and `ios` jobs
when `changes` finds the pull request touches the app's own tree
(scripts/areas.yml's `ios-app` and `android-app`; decision
[0044](decisions/0044-red-runs-end-early.md)); the iPhone's UI smoke is
the one part left to main's push. `test_tiers.py` fails a `ci.yml` in
which a pull request would no longer build the web app, Android or iOS:

- **Android:** `apps/android/**` (its generated API models, engine calls,
  tokens and screens among it), `.editorconfig`, `native-android.yml`.
- **iOS:** `apps/ios/**` (the same), `scripts/build/ios-strings.sh`,
  `scripts/ci/ios_test.sh`, `scripts/ci/content-mtimes.py`, `native-ios.yml`.
- **Both:** a change to `ci.yml` itself, or anything in its `global`
  filter, as for every other job.
- **Not at the gate, since 2026-11-15:** a change to `engine/**`, the
  shared fixtures (`apps/web/src/lib/fixtures/**`, `acs.json`, the native
  fixtures) or `design/**` alone. It held every engine change's gate for
  a build of 5 to 21 minutes; the engine's own tests hold the same
  fixtures, and the generated code such a change makes lands under the
  apps, which does gate. The apps' own workflows still build on those
  paths after merge, and a break there is main's one `ready` issue.

They are called on pull requests (claude/integration's included) and on
CI started by hand; main's pushes and the nights run them in their own
workflows, so they are not built twice there.

### Caches

- **iOS:** the engine's framework, keyed by the engine's files: the test
  job's is the simulator's slice alone (`WINGTIP_ENGINE_SLICES=simulator`,
  `engine-ios-sim-`), a third of the three slices' 342 s on an engine
  change (run 44932668280), and `testflight` builds the whole one; and
  DerivedData, keyed by `.tool-versions` and `project.yml` and written
  only by main's push and the night (a pull request's would crowd the
  repository's 10 GB). xcodebuild compares file times, which a checkout
  sets anew, so the job stamps each input from its content first
  (`scripts/ci/content-mtimes.py`) and tells XCBuild to ignore the new
  inodes (`IgnoreFileSystemDeviceInodeChanges`). Measured on the Mac mini
  (Xcode 27.2, `build-for-testing`, 2026-11-10), each restore a tar round
  trip as actions/cache makes it: from nothing, 563 Swift compiles in 44 s;
  a cached DerivedData after a fresh checkout without the stamping, all 563
  again (67 s, slower than none); with it, nothing to do (1 s), and a
  one-file change 3 compiles (9 s). On run 42867578624 the hosted runner
  spent about nine minutes building and running the unit tests before the
  first UI test, which is what the cache cuts.
- **Android:** the engine's libraries, keyed by the engine's files (a
  pull request's call, which packages no APK, builds arm64-v8a alone for
  the bindings, `WINGTIP_ENGINE_ABIS`, `engine-android-arm64-`: a third of
  the three ABIs' 248 s, run 44932668280), and
  Gradle's home and build cache through `gradle/actions/setup-gradle`
  (`cache-provider: basic`, the Actions cache; written from main only).
  Its configuration cache is not on: setup-gradle saves it only with a
  `GRADLE_ENCRYPTION_KEY` secret, and it would save seconds of
  configuration, not the minutes of dependencies and compilation.
- **e2e:** the images are built once per content key and pulled from
  GHCR (`.github/e2e-keys.sh`), the layer cache is the registry's
  (`:buildcache`, from main), and the planner's data, the corridor's
  charts and the suite's packages are Actions caches. A key no earlier
  commit built costs `e2e-images` 1-3 minutes, which the shards overlap
  with their own setup.

The iOS job runs on `MAC_RUNNER` (the Mac mini, free) or else GitHub's
`xcode-27` runner, the one hosted image with the Xcode `.tool-versions`
names (27.2; `macos-26` has no 27 release, so `scripts/ci/select-xcode.sh`
finds none there, run 42763113825; actions/runner-images'
`images/macos/xcode-27-arm64-Readme.md` lists what it has). It is a
preview image (actions/runner-images#14404), so it may queue longer. It is
free while the repository is public, ten times a Linux
minute's price on a private one, about 6 to 13 macOS minutes for each
pull request that touches the iPhone app, the engine or the shared
fixtures.

The Python suites keep the FAA's reference files (`data/raw`) between
runs, a week at a time, rather than fetching them each run: the planner's
suite was 131 s with them fetched (#452) and 159 s in one run (#474),
against 11 s warm. The planner's cache holds the charts and their tiles
(`charts.nosync`, `chart_tiles.nosync`) too, since its first plans of
C81 -> KDLH read the corridor's sectional tiles: 185 s of a 215 s run
with the charts left out. The other jobs keep the charts in a cache of
their own, so this one is separate (`tests-raw-planner-v2-`).

The browser suite's planner builds no cycle pack (`CYCLE_PACK=0` in
`infra/docker-compose.ci.yml`, 400 MB a run), so no overlay tiles of its
own, and the map's airspace, airports, navaids and fixes are drawn from
the tiles alone. The e2e job copies the suite's own archive
(`apps/web/e2e/fixtures/overlay-tiles`, 2.2 MB, the box 91.5 W to 87.2 W,
41.4 N to 43.4 N: Chicago, C81 and the fields west of them) into
`data/raw/packs/tiles` before the planner starts. It is built from a
local stack's cycle pack by `scripts/build/e2e-overlay-tiles.sh`, again
whenever `wingtip.vector_tiles.VERSION` changes (services/jobs/charts/tests/test_overlays.py checks
it). Specs about the chart's fields use the real ones in that box; a
mocked `/api/airports/in-view` only gives them their weather.

A pull request merges once "CI passed" is green; Claude's review no
longer gates it and runs only when the "review" label is put on the pull
request (the owner, 2026-11-06), so agents run the checks that cover their
change, and the aviation-check skill, before pushing.

Promote tags the images after main's push is green, tier 2 included. A
nightly failure is said in its run and does not hold Promote.

Each push to main also brings the open, non-draft `claude/` pull requests
that are behind it up to date (`update-branches.yml`): GitHub's "update
branch", a merge of main, one at a time ten seconds apart, at most ten a
run, leaving alone any pushed to in the last five minutes. It updates with
`MERGE_TOKEN`, since a push made with the workflow's own `GITHUB_TOKEN`
starts no workflow and the pull request would sit with no checks; the
owner's token's merge commit starts CI like the owner's push. One that
main does not merge into cleanly gets the label `needs-merge`, taken off
once its branch is current again: merge main into it by hand.

Each night and after each push to main, `tidy-branches.yml` deletes the
`claude/` branches on GitHub whose work is on main, by
`scripts/dev/tidy-branches.sh --github` (the Mac's rules without its
worktrees: a branch with a commit in the last six hours or an open pull
request stays), in one push, with a bundle of what it deleted in the
run's artifact for 90 days.

GitHub starts no pull-request workflow on a branch that conflicts with
its base, so a conflicted pull request shows no failing check: #579 sat
a day that way (2026-11-14/15). Every open one therefore carries one
comment saying so (`scripts/ci/pr_conflicts.py`, the same workflow's
second step: on main's push and four times a day), removed once it
merges cleanly, so a later conflict is said afresh.

**CI autofix** (`ci-autofix.yml`, `scripts/ci/autofix_format.sh`) only
formats (the owner, 2026-11-15). A failure that was the runner's reruns
once. Otherwise, on a failed run of a `claude/` pull request whose
branch still ends at the commit that failed, it runs
`scripts/dev/format.sh` for the languages the pull request changed and
pushes one commit of the pull request's own files among those laid out,
"CI's formatting only: ...", with `MERGE_TOKEN`, so CI starts again. A
branch that has been pushed to since is left to its newer run. It edits
nothing else, opens nothing, comments nowhere and never formats its own
commit. Main's failures are `nightly-issue.yml`'s alone. It is three
jobs on three machines: `plan` reads GitHub; `format` runs the branch's
own formatters, which are the branch's code, on a machine with no token
at all and hands on only their diff; `push`, on a fresh checkout, applies
the diff's changes to existing files of the pull request's own, commits
them with hooks off and pushes. Until the deep security review of
2026-11-21 the formatters ran beside `MERGE_TOKEN` in one job, where a
branch could have read it from the calling script's `/proc` or a
`pre-push` hook it wrote.

A browser test tagged `@flight-critical` runs on main's push too, with
the smoke set: the journey a pilot cannot be without in the air (plan, nav
log, emergency, offline), and the same with the connection gone before
anything is asked (the page loaded again offline where a worker holds it;
the nav log, Emergency, Nearest and Direct To each answer or say "No
connection"), kept to those two. Its engine and planner twins run in
every pull request's `guards`.

A test belongs in the smoke set (`{ tag: "@smoke" }` on the `test(...)`)
when it is the one that proves a journey works end to end -- planning a
route, the nav log, the map, the brief, sign-in -- and is fast. It runs
after merge, on main's push; everything else runs at night. A change a
pilot sees still writes or updates its spec; the pull request runs the
specs it reaches, and a wave's validation runs every spec ("Validating a
wave").

Run the smoke set locally against the running stack:

```sh
npx playwright test --project=mobile --grep @smoke
```

(34 passed in 52 s on the Mac mini, 2026-11-06.)

On the Mac, a run like that goes through `scripts/dev/one-at-a-time.sh
"<label>" <command>`, whose turns the swap watcher sets, and only for the
one spec a change reaches; the whole suite and every area's checks are a
wave's validation, on GitHub (decision 0054).

## The jobs

`.github/workflows/ci.yml`, on a pull request, a push to main, every
night, by hand (Run workflow) and called by `validate-wave.yml` for a
wave's validation. `changes` decides which of the rest a
change needs; a job it skips counts as passing.

| Job | What it runs |
|---|---|
| `changes` | The path filter: which suites, images and phone builds a change touches, and whether it is docs only. Tier 1 |
| `guards` | Every quick check, in three legs on a runner each, a leg's checks all at once (`scripts/ci/guards.sh`; `repo` holds those of the whole tree, `web` the web app's, `engine` the engine's and its flight-critical): the paths filter is `scripts/areas.yml`'s; no aviation rule outside the engine (below); the legal pages; CI's own rules (`test_tiers.py`, `warnings_fatal.py`, `workflow_rules.py` with actionlint and zizmor, "Rules" above); every Markdown link (lychee); shellcheck over the scripts; no source file new or grown past 400 lines, nor new past 300 (below, "The layers"), one version of each toolchain, no raw style value outside the tokens, no unused Python, the simplicity rules (below); a phone's SwiftLint or detekt where the change touched it; ruff over every Python suite and the Python's layout; on an API document's change, no removed operation, field or enum value a client still names (`scripts/ci/api_removals.py`, "API compatibility" below); where the change touched them, the website, the web app's types, tsc, ESLint, Prettier and knip, and the engine's layering, WebAssembly size, cargo-machete, rustfmt, clippy and its open-source notices (cargo-about writes `engine/licences/NOTICES.txt` from `Cargo.lock` and accepts only `engine/about.toml`'s licences); the web's engine rules (`scripts/build/web_rules.py --check`). And **flight-critical**, on every change but words alone: what must never break in the air. The engine against worked examples from the FAA's own texts (`apps/web/src/lib/fixtures/flightCritical.json`: the nav log's wind triangle, groundspeed, heading and fuel from FAA-H-8083-25C ch. 16; 14 CFR 91.159 and 91.179 cruising altitudes; 91.151 and 91.167 reserves; 91.155 minimums; AIM 5-3-8 hold entries; glide at a ratio), and the planner's KMSN to KOSH nav log and nearest fields (`tests/test_flight_critical.py`). Where the engine changed, its worked examples run once, in `test-engine` (wingtip-engine's tests), not again in `guards`. The browser's journey is tagged `@flight-critical` and runs in `e2e`; the phones' twins run in their native jobs. Tier 1 |
| `test-engine` | The engine's `cargo test`: on a pull request the crates it touched, those that use them and the contract test (`scripts/ci/engine_affected.py`), elsewhere every crate; that the committed WebAssembly matches the engine, where its inputs changed. Tier 1 |
| `test-web` | `npm run types`, then one of three legs of `scripts/ci/web_suite.sh`, each on its own runner: `tests`, Vitest (`--changed` on a pull request); `build`, `vite build` and the first-load budget (the first load's static graph alone; what a route link really loads, its lazily loaded chunks too, is `e2e/route-load.spec.ts`'s budget, a `@smoke` browser test, since only a browser knows which chunks a route asks for); `generated`, the generated files (the phones' API models and engine calls, the tokens, the screens, the icons) being the committed ones. Tier 1 |
| `test-gateway` | The Java's layout and `mvn test`: the gateway's JUnit suite, with a real Postgres in Testcontainers. Tier 1 |
| `test-python` | One matrix leg per Python suite a change touches (`test-planner`, `test-wingtip`, `test-jobs`, `test-ingest`, `test-weather`): pytest over the suite on its own requirements (`scripts/ci/python_suite.sh`, whose table of legs the Mac's `scripts/dev/check.sh` runs too, with `--local`, and the guards' ruff reads, with `--lint`); the planner's, ingest's, jobs' and weather's legs also run `lint-imports`, and the planner's checks its MCP connector's generated calls (`scripts/build/planner_calls.py --check`). `changes` lists the legs (its `python` output, from each suite's filter in `scripts/areas.yml`, and `flight`, the planner's flight-critical test alone, on every change but words where the planner's own leg is not among them); none skips the job, which counts as passing. Tier 1 |
| `engine-wheel` | wingtip's Rust extension (`engine/bindings/py`), built once a run by `.github/actions/engine-wheel` (`mode: build`) and uploaded as the `engine-wheel` artifact, which `guards`, `test-python`, `docs` and the flake hunt install (`mode: install`). The wheel's cache is keyed on everything under `engine/` and the toolchains, so a run that leaves the engine alone restores it in seconds; an engine change builds from main's last Cargo build. Main and the night save both. It was built in six jobs before (2026-11-10). Tier 1 |
| `android`, `ios` | The phone builds (`native-android.yml`, `native-ios.yml` with `unit_only`), when a pull request touches them (above). Tier 1 |
| `specs` | "Browser specs reached": what `e2e` runs and on how many shards (`scripts/ci/browser_specs.py`): on a pull request, the specs its change reaches (rule 18); the smoke set on main's push; everything at night |
| `e2e`, `e2e-images` | The browser suite (Playwright, `apps/web/e2e`) against the stack built from the commit (`infra/docker-compose.ci.yml`): on a pull request the specs `specs` chose, which "CI passed" waits for (rule 18); the `@smoke` and `@flight-critical` sets on the phone and WebKit iPad projects over three shards on main's push; everything over ten at night, and on the phone, desktop and WebKit phone projects (and the WebKit iPad's smoke set) over sixteen in a wave's validation |
| `build-images` | Every service image whose inputs changed; each Python image imports its own code as its last step, so a missing dependency fails the build. Tier 2 |
| `api-compat` | No breaking change to an OpenAPI document (below). Tier 1 |
| `infra` | cfn-lint, `docker compose config` and `caddy validate` over the production files, and `health.sh` on stand-ins (`scripts/ci/health_sh_test.sh`; their shell scripts are `guards`' shellcheck). Tier 1 |
| `dependency-review` | New dependencies' advisories, on a public repository's pull requests that change a manifest or lock (`deps` in `scripts/areas.yml`). Tier 1 |
| `docs` | The gateway's Javadoc, the API reference and wingtip's pdoc, at night |
| `standards` | Lighthouse and the speed lab against their thresholds, at night |
| `flake-hunt-python`, `flake-hunt-web`, `flake-report` | The nightly flake hunt (below) |
| `passed` | "CI passed", the one check a merge waits on |
| `sources` | At night: the live sources the stack reads still answer (`scripts/ci/sources_answer.py`) |
| `backup-restore` | At night: a dump made by `scripts/dev/backup-db.sh` restored whole into an empty Postgres, its rows and grants counted (`scripts/ci/backup_restore.sh`) |
| `budget` | Last, never failing, and on a cancelled run too (`if: always()`): on a red run, each failed job's first error and the narrow command for it on the Mac (`scripts/ci/failure_summary.py`, rule 12); then this run's minutes against the budget, its cache misses and the cache store's size (a warning past 9 of GitHub's 10 GB), in the run's summary (`scripts/ci/ci_budget.py`) |

Images go to GHCR from main; `promote.yml` copies the ones that passed to
ECR and deploys them ([README-AWS.md](README-AWS.md#deploys)).

### The test suites

| Suite | Proves |
|---|---|
| `engine/` (`cargo test`) | Every engine rule against the shared fixtures in `apps/web/src/lib/fixtures`, and the contract |
| `services/planner/tests_wingtip/` | wingtip's data work: geo, features, the model registry, the remote-URI guards, parsing with the network mocked |
| `services/planner/tests/` | The planner's HTTP contract: status codes and shapes, a failing source reaching the caller as a clean 502, the committed `openapi.json` matching the app, the chart model's scores and reload |
| `services/{ingest,weather}/tests/` | Each service's readers and stores |
| `services/gateway/src/test/` | The HTTP contract (`@WebMvcTest`: 400, 405, 409), the pilot-scoping guards, the committed `openapi.json`, and Flyway's migrations against a real Postgres with `ddl-auto: validate` |
| `apps/web` (Vitest) | The pages' decisions as pure functions: filters, ordering, the nav log's rows |
| `apps/web/e2e` (Playwright) | Pages in a real browser at phone and desktop sizes, against the whole stack |

Left to the developer by design: what needs the live network or a trained
model (`collect`, a retrain); mocking those would test the mock, not the
upstream data that actually breaks.

On the Mac, `scripts/dev/check.sh <area>` runs the quick ones for a part
of the repository in Docker ([LOCAL-DEV.md](LOCAL-DEV.md#the-developer-scripts)).

## Rules boundary

Every aviation rule or figure is the engine's (CLAUDE.md, issue #482).
The `guards` job, on every run and one of the jobs "CI passed" waits on,
runs `scripts/ci/rules_boundary.py`: in the web app, the
phones (and their widgets and watch), every service (the gateway, the
planner's app and wingtip, weather, ingest, jobs) it finds a constant set to a number, or to a list of numbers,
with a regulatory source cited beside it or in the comment above
(14 CFR, a part 61/91/71/73/95/97 section, the AIM, an AC, the ACS, an
FAA Order), and an engine rule's name defined again. What is there and is
not a rule -- the owner's FL-045 formatting, a display span -- is listed
in `scripts/ci/rules_boundary_allow.txt` as a count per file with why. A
file past its count fails: move the rule into the engine and ask it by
name, or list the file with its reason. `--list` prints every hit.

## The layers

The architecture holds itself (the owner, 2026-11-09: "follow modular
architecture"), each layer by a check that fails the run:

- **The web app:** dependency-cruiser (`apps/web/.dependency-cruiser.cjs`,
  `npm run layers`, in `guards`' "Web: layers"): `lib/` and `hooks/`
  import neither `components/` nor `features/`; a component or another
  feature reaches a feature only through its `index.ts`
  ([apps/web/README.md](../apps/web/README.md#project-layout)).
- **The Python services:** `lint-imports` (each service's `.importlinter`,
  in `test-python`'s planner, ingest, jobs and weather legs): `wingtip` never
  imports `app`, no router imports another, only `app.main` imports the
  routers; only an airplane card reads the NTSB store (an `ignore_imports`
  line that no longer matches failing); and wingtip imports no job.
- **The gateway:** ArchUnit (`ArchitectureTest`, in `test-gateway`): no
  aviation maths (`Math`'s trigonometry), and the planner reached through
  `PlannerClient` only; today's breaks are frozen in
  `src/test/resources/archunit_store` and may only leave it.
- **The engine:** `scripts/ci/engine_layers.py` (in `guards`): each crate's
  wingtip-* dependencies are exactly engine/README.md's crate table's.
- **The web's engine:** its WebAssembly is built with only the rules the
  web asks. `scripts/build/web_rules.py` lists them from the web's
  `callEngine` calls into `engine/facade/web-rules.txt` (the build's list)
  and `apps/web/src/lib/engine/webRules.ts` (the names `callEngine` takes);
  `guards` ("Web engine rules") runs it with `--check`, so a list that
  differs from the code fails, and `test` rebuilds the module and fails
  where it differs from the committed one. `scripts/ci/wasm_size.py` (in
  `guards`, "Engine: WebAssembly size") fails the module over its budget,
  raw and gzipped, about 10% above its size, and says its size in Brotli
  beside them (what a browser that asks for Brotli downloads), not
  budgeted.
- **Every language:** `guards` ("File sizes") runs
  `scripts/ci/file_sizes.py`: no tracked TypeScript, Python, Rust, Swift,
  Kotlin, Java, shell, build JavaScript, C# or Gradle file over 400 lines,
  and no file new against the base branch over 300 (the owner's target),
  generated files aside, past `scripts/ci/file_sizes_allow.txt` (the files
  over 400 when the budget came in, at the lines they had) and
  `scripts/ci/file_sizes_new_allow.txt` (the wave's new files of 301-400
  lines on 2026-11-12). A listed file may not grow, and neither list may
  gain or raise an entry against the base branch's; a split lowers its
  count (`--write`). A file moved since the base (git's rename detection)
  is the file it was: held to 400, its entry carried to its new path.

## Simplicity rules

The simplicity audits' findings, held as checks so they cannot come back
(the owner, 2026-11-12: "make simplicity rules as hard rules"; CLAUDE.md,
"Simplicity rules"). Each looks only at the files a change touches, each
holds today's exceptions in a baseline that only shrinks (`--write` lowers
it, never raises it; a baseline raised against the base branch fails, an
entry for a moved file compared under its old path: `changed.raised`), and
each runs in `guards`, the pre-push hook and, for one file at a time, the
agents' edit-time hook (`scripts/dev/simplicity_hook.py`, a Claude Code
`PostToolUse` hook in `.claude/settings.json`):

| Check | Tool | Baseline |
|---|---|---|
| One home per constant or helper: unit factors, Mercator, hex-to-RGB, hand HTTP to the planner, HTML markers, great-circle maths (`scripts/ci/semgrep_check.py`, rules in `scripts/ci/semgrep/`) | Semgrep, the free CLI, metrics off | `scripts/ci/semgrep/baseline.json` |
| No new copy-paste over 100 tokens (`scripts/ci/jscpd_check.py`) | jscpd | `scripts/ci/jscpd_baseline.json` |
| Stock components on the web: no raw `<button>`, `<details>` or `role="alert"` outside `components/ui` | ESLint's `no-restricted-syntax` | `apps/web/eslint-suppressions.json` |
| The web's feature layers | dependency-cruiser | none |
| The phones' dead code; no HTTP library outside Android's `api/` (`scripts/ci/phone_lint.sh`, on a phone change) | SwiftLint, detekt | `scripts/ci/phones/` |
| The simplicity ratchet: the audit's counts (`scripts/ci/simplicity_ratchet.py`; `--report` adds the median files a commit touches, merges left out, not gated), and the route link's JavaScript budget (`e2e/route-load.spec.ts`), the wave's start figure: never raised, lowered only on `claude/integration` at the wave's end | the standard library | `scripts/ci/simplicity_baseline.json` |

## API compatibility

The iPhone app in the App Store keeps calling the servers for months
after each release, from every phone that has not updated. So a pull
request that changes `services/planner/openapi.json` or
`services/gateway/openapi.json` runs `api-compat` ("API compatibility"):
[oasdiff](https://github.com/oasdiff/oasdiff)'s `breaking` check, its
Docker image pinned by digest, compares each document with main's and
fails on an ERR-level break -- an endpoint, a response field or an enum
value removed or renamed, a request parameter or field made required, a
type narrowed. Adding a field or an endpoint passes. It takes seconds,
runs only when a document changed, and is one of the jobs "CI passed"
waits on.

Prefer the additive change: a new field or endpoint beside the old one,
and the old one removed only once no released app calls it. When a
break is meant, the pull request adds a line for each change to
`.github/api-breaks.txt` (oasdiff's `--err-ignore` file): the date, the
method and path, and oasdiff's words for the change as the failure
printed them -- with backticks round the names, as oasdiff writes them in
its ignore matching (single quotes do not match) -- for example

```
2026-11-06 GET /api/briefing removed the required property `hazards` from the response with the `200` status -- no released app reads it
```

The lines stay after the merge, as the record of what was broken when.

`guards` adds one more, on the same change (`scripts/ci/api_removals.py`,
the "API removals" check, the same pinned oasdiff): every operation,
path, parameter, field or enum value a document removes or renames
against the base branch (oasdiff's `changelog`) is looked up in the code
that calls that server -- the web's `lib/api`, the planner's MCP connector
(`planner_calls.py`, `app/mcp`), the gateway's `PlannerClient` and
`upstream/` interfaces, and the phones' `API` folders -- and a name still
there fails, with its file and line. `api-breaks.txt` does not let it
through: a client in the same tree still asking for what is gone is a bug
whatever the released apps do. A name is looked up only once the new
document has it nowhere (a field `kind` taken from one schema but kept in
others cannot be told apart by text, and is left to the apps' compilers
and `api-compat`). With neither document changed it ends at once, without
Docker. To see it before pushing:

```sh
python3 scripts/ci/api_removals.py --base origin/main
```

The phones decode leniently too, so the other direction, a server that
ships before the app, needs no rule: a field or an enum value the app does
not know yet is passed over or kept as its string (docs/NATIVE.md,
docs/NATIVE-ANDROID.md).
To see the breaks before pushing:

```sh
git show origin/main:services/planner/openapi.json > /tmp/base.json
docker run --rm -v /tmp:/base -v "$PWD:/head" tufin/oasdiff:v1.39.0 \
  breaking /base/base.json /head/services/planner/openapi.json --format singleline
```

## Where it runs

Most jobs' machine comes from a repository variable, so moving them is a
setting, not a change to the workflows:

- `LINUX_RUNNER`: the Linux jobs (default `ubuntu-26.04`, GitHub's)
- `MAC_RUNNER`: Native iOS (default GitHub's `xcode-27`)

Some jobs always run on GitHub's `ubuntu-26.04`, whatever the variable
says, because the Mac mini is Apple silicon and they need x86: `e2e`,
`e2e-images` and `build-images` (the images go to AWS's t3 machines, and
e2e tests those same images), Native Android (the SDK's Linux tools and
emulator are x86 only), and Promote (it builds and pushes for AWS).

A private repository pays for GitHub's runners by the minute (3,000 a
month on Pro, macOS at ten times the rate), and `dependency-review` skips
itself there, since it needs Advanced Security. The rest run on the Mac
mini for free:

- **Linux jobs (`mini-linux`):** a Lima VM, `wingtip-ci`, running Ubuntu
  with its own Docker and the runners. Its setup (`~/.config/wingtip-ci/wingtip-ci.yaml`,
  copied into Lima's instance and re-run at every boot) gives it what the
  jobs take from GitHub's image: Docker CE with Compose and Buildx, gh,
  jq, shellcheck, Temurin 25 and Maven, rustup's tools on the PATH,
  Docker Hub through mirror.gcr.io, and amd64 through Rosetta for
  `scripts/build/build-engine-wasm.sh`. A job-started hook gives each runner
  back a clean Python before every job, as a fresh GitHub machine would;
  the jobs write to `$RUNNER_TEMP`, not `/tmp`, since three runners share
  the VM, and `hub-mirror` leaves its Docker alone when the mirror is
  already set. It must be a VM, not a container:
  the jobs use `sudo`, `localhost` and `--network host` as on GitHub's
  machines, and their ports would otherwise meet the live stack's.
- **iOS (`mini`):** a runner on the Mac itself, which has Xcode, rustup
  and xcodegen (in `~/.local/bin`; no Homebrew, no sudo).
- Then **Settings → Secrets and variables → Actions → Variables:** set
  `LINUX_RUNNER` to `mini-linux` and `MAC_RUNNER` to `mini`.

Unset the variables to go back to GitHub's runners. Only once the
repository is private: on a public one any fork's pull request could run
its code on the Mac. Since 2026-11-07 the repository is public again, the
variables are unset and every job runs on GitHub's runners; the VM is
kept for when it goes private.

## Pass first time

The owner, 2026-11-21: "a smarter CI so it passes on first push". PR #589
was red three times that day: on the simplicity ratchet (RootView 183
lines against a baseline of 175), which the pre-push hook ran only when a
source file it named changed; then on nine browser specs, and on two hard
reds (`fuel-gauge.spec.ts:24`, `plan-cards-heads.spec.ts:49`).

`scripts/dev/preflight.sh`, the pre-push hook's default, runs what tier 1
will run for the change, narrowly, by asking CI's own scripts rather than
keeping a list of its own: `scripts/areas.py filters` gives the paths
filter's matches, `plan.py` the jobs (`EVENT=pull_request`), and then
`guards.sh`'s `repo` leg itself (with `BASE`, no shallow fetch), the
generated files (`scripts/build/regen-all.sh --check --base`), the
WebAssembly's budget and the engine's layering, the change's own unit tests
(Vitest `--changed`, pytest on the test files it changed) and the specs
`browser_specs.py --list` says the pull request will run, which
`branch-specs.sh` must have passed (`--specs` runs them). What it leaves to
GitHub it names: tsc and ESLint whole, clippy and the engine's tests
(`--heavy`), the gateway, the phones. A minute or two; every Docker run in
a turn of `one-at-a-time.sh`. `PRE_PUSH_TESTS=0` leaves the unit tests to
CI.

`scripts/build/regen-all.sh` runs every generator in order (the contract,
the web's types, the phones' engine calls, the planner's document and MCP
calls, the gateway's document, the phones' API models, the tokens, the
screens, the shared words, the web's engine rules, the WebAssembly);
`--check` names each one whose committed files are stale, and `--light`
leaves out the ones that need cargo, Maven or the planner's Python.

Each failed job ends with a notice naming the narrow command that
reproduces it (`failure_summary.py`, in `budget`), now including
`changes`, `specs` and the image builds.

## Flaky tests

A flaky test passes and fails on the same code. Each one costs a rerun and
an hour of someone deciding whether it was their change, so the suites are
set up to make them show early and in the test that causes them
(2026-11-06, after a debounce timer in `useAirportSearch.test.tsx` fired
after its test, and test doubles in `services/planner/tests_wingtip/test_traffic.py` leaked into
the tests after them, #494).

**Random order, every run.** pytest runs with pytest-randomly
(both of `services/planner`'s `requirements-dev*.txt`) and vitest with
`sequence.shuffle` (`apps/web/vite.config.ts`), so a test that passes only after
another one fails here, not one day in CI. The order comes from a seed
printed at the top of the run: `pytest --randomly-seed=N` and
`npx vitest run --sequence.seed=N` repeat it, and `pytest -p no:randomly` runs
in file order. A test that cannot yet run in any order is marked
`@pytest.mark.order_dependent` (it runs after the rest, in file order;
`services/planner/conftest.py`) or `describe(name, { shuffle: false }, ...)`, and listed to
be fixed.

**Guards for the usual causes.**
- Python (`services/planner/pyproject.toml`, the one rootdir of both
  suites, and its `conftest.py`, which imports `pytest_guards.py`): no cache of the last run (`-p no:cacheprovider`), unknown
  marks are errors (`--strict-markers`), and a test that leaves one of
  wingtip's or an app's functions replaced -- a test double put on a module
  by assignment rather than `monkeypatch.setattr` -- fails at its own
  teardown, naming it.
- Web (`apps/web/src/test/guards.ts`, before every test file): what Testing
  Library rendered is unmounted after each test (vitest's globals are off,
  so it was not), the real timers a jsdom file leaves still to fire are
  cleared as it ends (one firing after its jsdom is gone was an unhandled
  error), a test that leaves fake timers on fails, and an unhandled error
  or rejection fails the run (`dangerouslyIgnoreUnhandledErrors: false`).
- ESLint (`apps/web/eslint.config.js`): `@vitest/eslint-plugin`'s recommended
  rules and no `.only` in the unit tests, eslint-plugin-testing-library's
  for the `*.test.tsx` files (async queries awaited, no side effects in
  `waitFor`), and no
  `.only` in the browser specs; Playwright's `forbidOnly` in CI as well.

**Browser tests retry once, in CI only** (`apps/web/playwright.config.ts`). A
test that passes on its retry is flaky: the run passes, the `github`
reporter marks it on the commit's checks, and it goes to the nightly issue
below. A real regression fails both goes.

**The nightly flake hunt** (`ci.yml`: `flake-hunt-python`,
`flake-hunt-web`, `flake-report`). Every night the root and planner Python
suites and the web unit suite run five times each in random order; a test
that failed at least once and passed at least once is flaky. With the
browser tests that passed only on their retry (that night's run and the
last day's pull requests and waves), the list goes into one standing issue,
"Flaky tests (nightly)", a checklist kept 14 days after a test was last
seen (`scripts/ci/flaky_tests.py`). Tier 2 writes to it too: when a CI run
on main's push completes, `nightly-issue.yml` lists its browser tests that
passed only on their retry that hour (`--after-merge`), ten seconds after
its own issue's write. A reader ticks a test once its cause is fixed; it is
unticked if it flakes again. No test is skipped or quarantined for being on
the list. The script makes one GitHub write a run at most -- the issue
created, or its body edited, never a comment -- and none when the list has
not changed.

**A red run's summary names the red tests alone.** `failure_summary.py`
reads Playwright's run summary on each shard: the command it gives runs
each hard red by its project and line (`npx playwright test
--project=mobile e2e/fuel-gauge.spec.ts:24`), and the tests that passed on
their retry are named apart, not as what failed. On PR #589's second run
the shard's command had named three specs, two of them only flaky.

To fix one: take the seed from the run that failed, repeat the order, and
look at what the test before it left behind (a module global, a mock, fake
timers, a component still mounted, a file). Fix the test, not the code,
unless the code is wrong.

## Smarter validation

(The owner, 2026-11-28: "enforce smarter CI validation".) A red run is never
cancelled, so the phones finish and one run names every failure. A fix reruns
only what failed: `scripts/dev/rerun-failed.sh <pr|sha>` asks GitHub for
`rerun-failed-jobs` and prints the failed spec ids; `--pin` sets the repo
variable `E2E_SPECS`, which `browser_specs.py` runs alone on the next check or
pull request run (`--unpin` clears it). A pull request opens only through
`scripts/dev/pr.sh <branch>`: a small change (30 browser specs or fewer, no phone) opens at once; a big one is first pushed to `claude/check-<topic>` and opens only when green (on red it prints the failures, pins `E2E_SPECS` to them and reruns the failed jobs, so the fix push runs just those, one spec a shard, failures first; green unpins); `.claude/hooks/guard.py` refuses `gh pr create` or a `curl` to
`/pulls` unless `scripts/dev/check-green.sh` passes. A spec a change touches
first runs `--repeat-each 5` at `--cpus 4` on `scripts/dev/ci-stack.sh`.
