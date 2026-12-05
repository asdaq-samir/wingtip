# Wingtip Maps — for agents

A flight planner for pilots, VFR and IFR: the FAA chart on a map that works like
Maps on an iPhone, and the route, checkpoints and nav log for a flight.
It is headed for an iOS app. README.md has the services and the layout,
docs/README.md every doc, docs/decisions the owner's decisions and why.

## Architecture

Functional core, imperative shell, four layers, each with one job
(decisions 0001-0004; docs/ARCHITECTURE.md):

- **The Rust engine** (`engine/facade` over the domain crates in
  `engine/crates`, layered as engine/README.md says). Every aviation rule
  or figure lives there once. No network, no screen, no clock of its own.
  Each rule is a name asked through `engine/facade/src/call.rs`, JSON in
  and out, declared in one contract file beside its code
  (`engine/crates/<crate>/contract/<name>.json`), from which the dispatch
  table and `engine/contract/engine.schema.json` are generated.
- **The planner** (FastAPI, `services/planner`: `app` over `wingtip`) works
  out a flight: it fetches the FAA's data, reads the weather and the live
  feeds from the shared store, runs the chart model and chart vision, and
  asks the engine every rule (`wingtip_native.call`). It fetches no
  weather, reads no feed, calls no model and builds no tiles.
- **The services beside it** (`services/ingest`, `weather`, `jobs`), each
  its own image on `services/Dockerfile.base`, hold no rule of their own.
  Ingest and weather write the shared store (the data volume and
  Postgres); the planner reads it, so no pilot's request waits on a live
  fetch. The server makes no model call (decision 0041): the phones' AI
  runs on the phone, and a pilot's own Claude or ChatGPT reaches the
  planner through its MCP connector (`services/planner/app/mcp`). The apps
  talk only to the gateway, which forwards to the planner the
  `/api/planner/*` paths the planner's document marks `x-gateway`.
- **Spring Boot** (`services/gateway`) is who the pilot is and what they
  saved: accounts, sign-in, records, the public API, scheduled mail. It
  holds no aviation logic and asks the planner for a figure (`PlannerClient`).
  AC 61-65K's endorsement texts are the engine's (`endorsement_kinds`); the
  gateway keeps only the pilot's records of them. Add no new rule there.
- **Each app is a shell that gets data, keeps state and draws**, and asks
  the engine the rest by name: the web through `callEngine`
  (apps/web/src/lib/engine, the engine built to WebAssembly), the phones
  through the bindings uniffi generates from engine/bindings/ffi
  (`call(name, json)`), with the typed EngineCalls on top. A rule
  found in a component, a hook, a Swift view, a Java service or a route
  handler is a bug: move it into the engine and delete the copy (#482).
- **Screens are view and view model** (MVVM): the view draws, one hook (web)
  or observable model (iOS, Android) per screen holds its state and makes
  its calls. How a figure is written on the screen stays with each app.
- **Data comes in at the edges**: the planner's endpoints, the shared
  store and the cycle packs feed the engine; the engine never fetches.
- **Adding or changing a rule** is engine/README.md's "The contract, and
  adding a rule": the Rust in the lowest crate that can hold it, its
  contract file, then `cargo run -p wingtip-contract-gen` in engine/,
  `npm run types` in apps/web, `scripts/build/engine-contract-apps.sh`,
  its test against the shared fixtures (apps/web/src/lib/fixtures),
  `scripts/build/build-engine-wasm.sh` (the `.wasm` is committed), and
  the images that link it rebuilt. CI checks every generated file matches.

## Simplicity rules

**Stock first, a hard rule** (the owner, 2026-12-04: "push back on
non-stock changes. Instead give me stock options that maybe look or
behave a bit different"): before building what's asked, check whether it
needs home-made code (its own timing, gestures, focus, animation, stores,
waits, servers or scripts). If it does, say so and offer one to three stock
options (Base UI, React Aria, MapLibre, Motion, TanStack, Playwright,
Spring, the platform's own APIs), each with how it looks or behaves
differently, the recommended one first. Home-made code only where no stock
option exists, shown from the library's own docs or source, as small as it
can be, and why in its comment. Most of the flaky tests fixed in December
2026 came from home-made glue and waits.
And while working on anything, home-made code that a stock option
could replace is raised with the owner at once, and its swap goes first,
ahead of the task at hand (also the owner's hard rule, 2026-12-04).

Hard rules, checked as you write (the edit-time hook), at the push and in
`guards` (docs/CI.md, "Guards"). Each names its one home:

- **Unit factors** (0.3048, 1852, 6076 …) only in each language's units
  module: `wingtip/units.py`, the web's `lib/geo.ts`, `Format/Units.swift`,
  `format/Units.kt`. Semgrep (`scripts/ci/semgrep/`).
- **Map maths**: Mercator and tiles only in `lib/map/tileMath.ts` or
  `wingtip.geo`; hex-to-RGB only in `rgbOf` (`lib/rgb.ts`). Semgrep.
- **The planner only through the generated clients**: the web's `lib/api/`,
  `planner_calls.py`, `PlannerClient`, the phones' API folders; no `/api/`
  path typed elsewhere. Semgrep, ArchUnit, detekt.
- **No HTML markers** on the map but the own-ship arrow: draw a layer. Semgrep.
- **The engine owns every rule and the great-circle maths**: no cited
  figure outside it (Semgrep, `rules-boundary.yml`), no haversine or bearing
  (Semgrep, ArchUnit); only `wingtip.geo` and the web's `lib/geo.ts` keep
  their own.
- **Stock components**: no raw `<button>`, `<details>` or `role="alert"`
  outside `components/ui` (ESLint).
- **Feature boundaries**: a web feature only through its `index.ts`
  (dependency-cruiser); the Python services' `.importlinter` contracts.
- **No copy-paste** over 100 tokens (jscpd).
- **No duplicated test or journey**, on any platform: no two tests of a
  layer with one title, no browser test walking another's path (or `//
  unique: <what it alone checks>`), no engine fixture's cases run again
  outside the one wiring test a platform keeps (`test_dupes.py`, none
  allowed: no stock tool compares tests across files).
- **New files ≤300 lines**, old ones ≤400 (`mise run guards:sizes`, our own:
  no stock linter tells a new file from an old one).
- **The ratchet only goes down**: `scripts/ci/simplicity_ratchet.py`'s
  counts (`.shared`, root-screen lines, gateway HTTP clients …) never rise,
  nor do Semgrep's (`scripts/ci/semgrep/counts.yml`).
- **Never raise a baseline or an allow list to pass**: fix the code. The
  size, copy-paste and ratchet checks count main's tree live and the
  duplicate check allows none (no baseline file); the rest's `--write`
  only lowers one, and CI fails one raised
  against main; Semgrep's baseline is main itself, and CI reads no new
  `nosemgrep`.

## Branches

Code first, validation at the end (decisions 0005 and 0006: "all code
changes should be fast and all should be tested at the end with the
integration branch"):

- A session works only in a worktree of its own (`git worktree add
  ../wingtip-<topic> -b claude/<topic> origin/main`, or from
  `origin/claude/integration` when the wave's brief says so); the main
  checkout stays on `main`, and no session switches it or commits on it.
- Each piece of work is a `claude/<topic>` branch, pushed once when the
  code is done, with no pull request yet (a push starts no CI; pushed to
  `claude/check-<topic>` too, ci.yml runs the areas it changes: the early
  check). Before
  that push: a compile or type check of what changed, the generated files it
  needs, and **the change's own tests, run narrowly** (decision 0042):
  `vitest <files>` or `--changed`, `pytest <paths>`, `cargo test -p
  <crate>`, `gradlew … --tests <class>`, `xcodebuild … -only-testing:<class>`.
  A few minutes, never a whole suite. No browser run while coding (the
  owner, 2026-11-14): a spec is written with the code. **The specs a
  branch adds or edits pass before its push** (the calm wave, 2026-11-29):
  `scripts/dev/branch-specs.sh` runs only those, three minutes at most, on
  the branch's own page over the owner's live stack (CI's stack, `mise run
  e2e:up`, only when it is down), the one browser run the guard lets through while coding.
  The browser suite runs at night and on a full dispatch of ci.yml, not
  on a pull request (the owner, 2026-11-29); a red spec is rerun with
  its trace in the run's `playwright-report` and `mise run e2e:test
  <spec>` on CI's stack, or a `tests` dispatch of e2e.yml, and fixed, never skipped or loosened.
- Work that builds on an unmerged branch merges that branch in; nothing
  waits for a merge.
- **The order, a hard rule** (the owner, 2026-11-14: "make all the code
  changes first, then merge and tidy up, then live, then validate only
  the code changes"; "Phones go after live"): every web, engine and
  service branch of a wave finishes its code first; then they merge into
  `claude/integration` in one pass, the generated files regenerated once,
  and the worktrees, branches and simulators tidied; then live; then the
  phones' ports; then the validation of the wave's own changes. No merge,
  go-live or validation while a branch is still coding.
- **Small waves:** 3 to 5 branches a wave, merged into
  `claude/integration` and validated within the day; the next wave starts
  from it.
- **Live for the owner first:** once a wave is merged into
  `claude/integration`, `scripts/dev/go-live.sh` (in
  `~/Developer/wingtip-live`) tidies the Mac and moves the live tree to it,
  before any lengthy test or CI. The stack stays down: the owner is assumed
  not to be testing and asks for it when he is (2026-11-12); then, or for an
  agent's screenshots, `go-live.sh --dev` starts it in dev mode (the
  source mounted and reloaded on save, a move to a new commit in seconds,
  no image built unless a Dockerfile or lockfile changed); `--up` is the
  production build, for the service worker and speed checks. The owner
  is told what to try.
- **Web first (decision 0038):** a change a pilot sees is made on the web
  as the proof of concept; the iPhone and Android follow only on the
  owner's word for that piece (the hook refuses phone edits and merges
  until its topic is in `~/.config/wingtip/phones-approved`).
- **Enforced (decision 0042):** `.claude/hooks/guard.py` lets a
  narrow test run at any time and refuses a whole suite on the Mac,
  always: the Mac runs only narrow tests and quick checks.
- **Then the wave's pull request to `main`** (decision 0068): its CI runs
  the checks and unit tests of every area the wave reaches, each only what
  changed, in about three minutes (iOS's logic tests on Linux among them);
  the browser suite and the phones' builds and UI tests run at night and
  on a full dispatch (docs/CI.md). "CI passed" waits for every area that ran. A failure is reproduced on GitHub:
  "Re-run failed jobs", or its area's workflow dispatched with `tests`, the
  tool's own filter (docs/CI.md, "Reproducing a failure"), fixed in one commit
  set and pushed once; the pull request merges by itself once "CI passed"
  is green (auto-merge-agents.yml). Nothing merges red. An asked-for
  review is put right in "Address review:" commits.
- **Parallel work merges cleanly:**
  - Split work by area so two agents never own the same files; each brief
    names what the agent owns and leaves alone, and a change another
    area needs goes in the report, not the code.
  - Generated files are never merged by hand: take either side and
    regenerate (contract-gen, `npm run types`, the wasm,
    `engine-contract-apps.sh`, `api-models-apps.sh`).
  - Shared lists (`docker-compose.yml`, `ci.yml`, `.github/filters.yml`,
    `check.sh`, `scripts/areas.yml`, the CloudFormation template, the docs' tables):
    add an entry in its own block, in order, changing no neighbour.
  - Branches don't merge `main` in during a wave; the integration branch
    does, once, and keeps a log of each conflict and how it was resolved.
  - Moves and renames across the tree run alone, at a wave's start or end.
- **Fast turnover:** start every independent piece at once, and a
  dependent one on the branch it needs, with `TODO(<branch>)` seams.
  Mechanical work goes to a faster model; aviation rules and architecture
  stay on the strongest. Owner decisions are gathered onto one page with a
  recommendation each, not asked mid-wave. Briefs are short and point at
  files.
- **Smarter validation (the owner, 2026-11-28, docs/CI.md):** a red run's
  summary names each failure and its rerun command; a fix reruns only what
  failed (the area's workflow dispatched with `tests`: Playwright's own
  arguments for e2e.yml, `-only-testing` for ios.yml, Gradle's `--tests`
  for android.yml, the named unit command otherwise), and a branch is
  proved by its `claude/check-<topic>` push before its pull request opens.
  A wave is validated by the normal full run, `gh workflow run ci.yml`
  on its branch: only the areas it changed, in full, no stress (the
  night's alone); a red shard reruns with e2e.yml's `rerun=<run id>`.
- Never push to `main`. Never force-push. Merge to bring a branch up to
  date; never rebase a pushed one.
- Claude's review is on demand (the "review" label), not a gate. The
  aviation-check skill is applied to every figure or rule while writing it.
- Write to GitHub gently, as the `ship` skill says: one write at a time,
  ten seconds apart, a long list as one issue's checklist (a burst got the
  owner's account suspended in October 2026).
- Issues: "ready" (nothing left for the owner to decide) or "owner" (the
  owner decides, then labels it "ready"). Only the owner takes "owner" off.
- How to check, ship and review: the skills in `.claude/skills`. Outside
  skills installed for the user (`~/.claude/skills`: Emil Kowalski's,
  Anthropic's, Vercel's and others) are guidance only: where they differ,
  this file, the stock-components rule, Apple's HIG, the design tokens and
  the owner's decisions win, and validation stays at the end.

## Never

- Commit anything under `data/labels/` or `data/processed/`: the owner's
  ratings and features live there, changed locally on purpose. The two
  seed files git tracks there (`labels/checkpoint_notes.csv`,
  `processed/candidates_c81_kdlh.csv`; docs/DATA.md, "The data folder")
  are the one exception, and a change to them is staged only when it is
  the point of the commit. Stage paths by name, never `git add -A` or
  `git add .`.
- Edit `services/planner/app/detection.py` (a kept read is hashed against it).
- Tag a commit.
- Move a panel or a control to another part of the screen without the
  owner saying so in the issue.

## Checks

While writing code, a compile or type check and the change's own tests,
narrowly (decision 0042). Each area is one reusable workflow,
`.github/workflows/<area>.yml`, of stock steps whose commands are mise tasks
(`mise-tasks/<area>/`) the Mac runs too (decision 0068; docs/CI.md):
`scripts/dev/check.sh <area>` runs them in Docker where the Mac lacks the
tool (`all-changed`: the guards and every area the branch reaches).
`ci.yml` calls each area that `.github/filters.yml` says a change reaches
(dorny/paths-filter), and "CI passed" (re-actors/alls-green) waits for
them all. Every
worktree's builds share the engine store, sccache, Xcode's and Gradle's
caches (docs/LOCAL-DEV.md, "Shared build caches").

**One stack on the Mac, the owner's live stack** (2026-11-29): no session
starts its own; CI's stack (`mise run e2e:up`) only to reproduce a CI failure,
then `mise run e2e:down`.

| Area | Script | What it runs on a pull request (the night and a full dispatch: everything, the browser suite and the phones too) |
|---|---|---|
| `guards` | `guards.yml`, `mise run guards` | file sizes, Semgrep (one home, the rules boundary, the brand, the shared parts, no early reader under pipefail), Stylelint, jscpd, the ratchet, duplicated tests, every job in "CI passed" (yq), the toolchain, shellcheck, actionlint, zizmor, oasdiff, cfn-lint, the site |
| `web` | `web.yml`, `mise-tasks/web/*` | `check`: the generated types, tsc, ESLint, Prettier, knip, the layers, the build and its first-load budget; `test`: every Vitest test; `generated`: every committed generated file, rebuilt then `git diff` |
| `e2e` | `mise-tasks/e2e` (`e2e.yml`) | the browser suite, Playwright's `--shard` over 16 stack runners and 16 no-stack ones (docs/CI.md, "e2e") |
| `engine` | `engine.yml`, `mise-tasks/engine/*` | `lint`: the layers, rustfmt, clippy `-D warnings`, cargo-machete; `test`: nextest over every crate; `generated`: the wasm and its budget, the licences, rebuilt then `git diff` |
| `planner`, `wingtip`, `ingest`, `weather`, `jobs`, `xplane`, `sim` | `python.yml`, `mise run services:<package>` | ruff, import-linter, every pytest test, the engine's wheel built by maturin-action |
| `gateway` | `gateway.yml`, `mise run gateway:test` | Spotless and `./mvnw -B test`, one shared Postgres |
| `ios` | `mise run ios:<task>` (`.github/workflows/ios.yml`) | the Swift package's logic tests on Linux (`ios:logic`); at night and on a dispatch, the build once and every test, a test plan a runner |
| `android` | `android.sh` | nothing; at night and on a dispatch, detekt, the unit tests, lint, the debug build and the emulator tests |

- **Python outside check.sh** wants `pip install -r requirements-dev.txt`
  (the app) or `requirements-dev-wingtip.txt` (wingtip) in `services/planner`.
- **Toolchains:** one version each, in its one home (`.tool-versions` or
  the tool's own file); Renovate bumps minor and patch releases by itself,
  every copy in one pull request, and `scripts/build/toolchain.sh --check`
  checks they agree (docs/versions.md).
- **Formatting:** `scripts/dev/format.sh`, one pinned formatter a language;
  `--check` to check.
- **Edit-time hook** (`.claude/settings.json`, `scripts/dev/simplicity_hook.py`):
  after each Edit or Write in apps/, services/ or engine/, the
  simplicity rules on that file, a second or two; a break comes back to
  be fixed at once.
- **Pre-push hook** (`scripts/dev/install-hooks.sh` once per clone): the
  guards and the generated files, held against the branch's base, in
  seconds; the tests are the pull request's. ESLint and Prettier are not
  in it: run them on the web files a push changes (Prettier from the
  repo's root, where `.prettierrc.yaml` is), or CI's `web / check` refuses
  them minutes later (PR #738, twice). Don't skip it (decision 0044): `SKIP_HOOKS=1` is for a hook that
  is itself broken, and the push's report says so.
- **An API that changes changes its document:** `python -m app.openapi`
  (the planner; then `scripts/build/planner-calls.sh` for the MCP connector's calls) or `WRITE_OPENAPI=1 mvn -B test` (the
  gateway), then `npm run types` and `scripts/build/api-models-apps.sh`;
  commit them all.
- **Browser tests** (`apps/web/e2e`) need the whole stack, or the
  recorded answers (`E2E_NO_STACK=1`): write or update the spec for a
  change a pilot sees, with the code; it runs at night and on a dispatch
  (the owner, 2026-11-29). Mobile runs every test, desktop only
  those tagged `@layout`: tag a test that measures positions, sizes,
  overlaps or detents, branches on the viewport, or is a desktop's own.
- **CI stays lean** (decision 0068): one job per area, run only when its
  paths change, each running only what the change touches with its tools'
  own selection; caches keyed by content; nothing tested twice on the same
  tree (main's push only builds the images); the night runs everything;
  no flaky test kept, no live internet in a pull request's tests, no
  timeout raised to get green, actions pinned, least privilege.
- **On the owner's Mac, full throttle without swapping** (the owner,
  2026-11-12): every browser run, suite, image build, Xcode or Gradle
  build and measurement goes through `scripts/dev/one-at-a-time.sh
  "<label>" <command>`, whose turns the swap watcher sets (6 while the Mac
  isn't swapping, 3 once it is; `install-swap-watch.sh`, docs/LOCAL-DEV.md);
  `--alone` for a speed measurement. Never wrap `check.sh` in it. A quick
  check of a minute or two runs outside it. One simulator and one
  emulator at most. The live stack runs only while the owner tests or an
  agent needs it (go-live.sh stops the web build once it has built);
  scratch stacks, their volumes and an agent's build outputs go when it's
  done.

## The app on the phone

Most pilots fly with an iPad, the primary device (decision 0058). Judge
every screen on the iPad, in portrait, landscape and split views, as well
as at an iPhone's width, against Apple's Human Interface Guidelines first
(the `ipad-iphone-review` skill). How cards open, close and scroll, the
one search and the airport weather marks: docs/design/rules.md, on all
three apps.

- Hit areas are 44 points, but controls never grow to get there: the
  shared `hit-*` utility makes the area (hand-written pseudo-element
  areas are held at zero by the ratchet), and rows sit at `gap-2` so the
  areas meet.
- Stock components over hand-rolled ones, on every platform (shadcn on
  Base UI and React Aria on the web, SwiftUI, Material 3): the platform's
  own component even in a release candidate, never a copy of our own;
  used as they come, with their own states, motion, gestures and haptics
  (decision 0016). The Native look is each platform out of the box; the
  brand looks change only the tokens.
- Tappable things are the look's tint; type sizes come from `lib/text.ts`.
- Every colour, type role, spacing, corner, material, motion and tap
  target is a token in `design/tokens.json`, generated into each app by
  `scripts/build/design-tokens.sh`: change a value there, never in a
  generated copy.
- Panels are the platform's stock sheet with detents, like Apple Maps
  (decision 0018). On the web the sheet is solid at every size, the look's
  `--sheet`, not Liquid Glass; glass only on what floats over the map, its
  buttons (owner decision 2026-11-10 (decisions page)).
- Errors show where they happen (`lib/problems`), not in a toast.
- Discrete settings are menus or segmented controls, not sliders.

## Aviation

Every figure and rule the code states or computes — altitudes, clearances,
weather minimums, airspace — must be right and say where it comes from
(14 CFR part and section, the AIM paragraph, the FAA data set) in a
comment. A wrong one is a safety problem, not a style one.

- **Closed fields are never open (hard rule, decision 0043):** a field
  NASR's APT_BASE lists with any ARPT_STATUS but O (CI closed
  indefinitely, CP closed permanently) is never shown or offered as an
  open field: not on the map, in any list, as a landing site, stop,
  alternate or checkpoint. Where it appears at all (its ident searched,
  its card) it is labelled Closed. The engine's `field_status` rules it;
  ask it, never compare the code by hand.

## Writing

- Comments say why, in plain sentences, as the code around them does.
- The app's words say "airplane", the FAA's word, and set the FAA's own
  capitalised text in sentence case with its codes kept
  (`lib/advisories` `faaWords`); raw reports stay as sent.
- A commit message is a paragraph: what changed for the pilot or the
  developer, and why, with the evidence (a test, a measurement).
