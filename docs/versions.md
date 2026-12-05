# Versions: what each part runs, the rules, and what is next

What every part of Wingtip pins, where each pin lives, the rules a version
follows, the upgrades known to be coming and how an upgrade lands. This
page names no version number for what Renovate moves: the files are the
record (`.tool-versions` for the toolchains and tools, each part's own
list for its libraries).

## The rules

The owner, 2026-11-09, standing:

- **Newest, always, majors too.** Every toolchain, image, library and
  Action is on its newest stable release. An upgrade needs no approval;
  anything held back is listed below with the reason.
- **Warnings are errors** in every toolchain: tsc, ESLint
  (`--max-warnings 0`), Vite and vitest, ruff, Python tests under
  `-W error`, Rust (`-D warnings`, clippy), Swift
  (`SWIFT_TREAT_WARNINGS_AS_ERRORS`, Swift 6 mode), Kotlin
  (`allWarningsAsErrors`) and Android lint, Java (`-Werror`). Staying on
  the newest is how deprecation warnings are kept away; a suppression
  needs a comment saying why the cause cannot be fixed.
- **One version of each toolchain everywhere**: the Mac, every Docker
  image and CI read [`.tool-versions`](../.tool-versions) (CI through
  mise-action and setup-java, the scripts through
  `scripts/build/toolchain.sh get <name>`). The files that cannot read it
  (a Dockerfile's `FROM`, `.nvmrc`, `rust-toolchain.toml`, the Maven
  wrapper, the dev container, the requirements' ruff, the pom, the Gradle
  files) name the version themselves; Renovate moves them in the same
  pull request as the `.tool-versions` line (`renovate.json`'s groups),
  and `scripts/build/toolchain.sh --check`, in CI's `guards`, fails
  where one differs. Renovate reads every line of `.tool-versions`: its asdf manager
  the ones it knows, and `renovate.json`'s custom managers the rest, each
  from its own registry (GitHub releases, PyPI, npm, Maven Central,
  Docker's official images for Swift and Debian's codename, the edition
  guide for Rust's edition). `mise.toml` tells mise how to read the lines
  its registry has no tool for (jscpd from npm, cargo-about from GitHub)
  and to leave alone the pins only the scripts read (Debian, Rust's
  edition, swift-openapi-generator, palantir-java-format), so no mise run
  warns about them. A tool with a home of its own is not repeated in
  `.tool-versions`: Gradle (its wrapper), detekt (its Gradle plugin, in
  `apps/android/gradle/libs.versions.toml`), Prettier and dependency-cruiser
  (`apps/web/package.json`), Playwright's image (`@playwright/test` there,
  through `infra/docker-compose.ci.yml`), maturin
  (`engine/bindings/py/pyproject.toml`), and the release binaries checked
  against their sums (mise in `scripts/build/tool.sh`, sccache in
  `scripts/build/shared-cache.sh`, cargo-about and LicensePlist in `scripts/build/licences.sh`), which a
  person moves with their sums.
- **The platform's own component, even in a release candidate**, never a
  copy of our own, and bumped to stable when it ships (decision
  [0016](decisions/0016-stock-components.md)).
- **Exact pins.** Python requirements pin `==`, the web's lockfile is
  committed, every image is pinned by digest beside its tag, and every
  GitHub Action is pinned to its release's commit with the release in a
  comment.
- **No upkeep for versions** (the owner, 2026-12-01, replacing decision
  [0024](decisions/0024-no-dependabot-prs.md)'s "dashboard only"; full
  mode 2026-12-05, "CI does the chores itself"): Renovate runs in full
  mode (`renovate.json`'s `mode`, over the Mend app's Silent setting) and
  opens, at the weekend (Chicago time), one pull request a week
  per ecosystem: npm, Cargo, the Python packages, Maven, Gradle, Swift, the
  GitHub Actions (digests among them), the Docker images and the
  toolchains (each `.tool-versions` line with every copy of it), plus a
  weekly lock file refresh. Patch, minor, digest and lock file updates
  merge by themselves once the required checks pass (GitHub's auto-merge,
  `platformAutomerge`); a major is a pull request of its own per ecosystem,
  merged by a person. At most three are open at once and two opened an
  hour, so the runner pool is not flooded. A security fix comes at once,
  at any size, and merges itself. The Dependency Dashboard issue ("Newer
  versions (Renovate dashboard)") lists what is open or held. Dependabot's
  alerts stay on.

## Where each part's pins live

| Part | Its pins | Also named by |
|---|---|---|
| Java (Temurin, the LTS) | `.tool-versions` `java` | the pom's `java.version`, the gateway's images, Android's Gradle files and daemon JVM |
| Python | `.tool-versions` `python` | every service and job image (`python:<minor>-slim`), the dev container |
| Rust and its edition | `.tool-versions` `rust`, `rust-edition` | `engine/rust-toolchain.toml` (rustup reads it), the engine crates, the images that build the engine |
| Node | `.tool-versions` `nodejs` | `apps/web/.nvmrc`, the `node:<major>-slim` images, the dev container |
| Maven | `.tool-versions` `maven` | `./mvnw`'s wrapper (`services/gateway/.mvn/wrapper`), the gateway's build image |
| Gradle | `apps/android/gradle/wrapper/gradle-wrapper.properties` | |
| Xcode | none: each machine's default, the newest stable (`scripts/ci/select-xcode.sh`) | |
| Debian | `.tool-versions` `debian` | every Debian-based image's tag |
| Formatters and linters | `.tool-versions` (ruff, SwiftFormat, ktlint, palantir-java-format, shellcheck, actionlint, zizmor, SwiftLint, Semgrep, jscpd, oasdiff, cfn-lint, XcodeGen, uv) | the requirements' ruff, the pom's palantir-java-format; Prettier is `apps/web/package.json`'s |
| Web | `apps/web/package.json` and its lockfile | Playwright's image follows `@playwright/test` |
| iPhone, iPad and Watch | `apps/ios/project.yml` | |
| Android | `apps/android/gradle/libs.versions.toml` | |
| Servers | `services/*/requirements*.txt`, `services/gateway/pom.xml` | |
| Machine learning | `ml/requirements-ml.txt` (scikit-learn only, decision [0027](decisions/0027-scikit-learn-only.md)) | |
| Images the stack runs | `docker-compose.yml`, `infra/docker-compose.prod.yml` | |

Not held to `.tool-versions` on purpose (`scripts/build/toolchain.py`
says why): ruff's `target-version` and the engine wheel's
`requires-python` floor say the oldest Python the code reads on, not the
one it runs on. The iPhone's deployment target and the Watch's (decision
0040) and Android's SDK levels are the owner's choices, not versions to
chase.

## Held back, and why

| What | Pinned | Newest | Why it waits | Moves when |
|---|---|---|---|---|
| TypeScript | 6.0.3 | 7.x | typescript-eslint 8.72 supports TypeScript below 6.1 only ([its support range](https://typescript-eslint.io/users/dependency-versions/)), and openapi-typescript 7.13, its newest, asks for 5.x (let onto 6 by an override in package.json); on 7 neither the lint nor `npm run types` would run (commit dd9dae944, 2026-11-09) | typescript-eslint declares TypeScript 7, and openapi-typescript runs on it |
| Material 3 (Android) | 1.6.0-alpha01 | 1.6.0-alpha01 (1.4.0 the newest stable) | Not held back: the newest alpha, taken on purpose (decision 0016; audit round 2, 2026-11-21), with Compose's UI 1.14.0-alpha01, each over the alpha BOM until a BOM carries them | a BOM carries them |
| Java | 25 (LTS) | 27 (non-LTS, September 2026) | The gateway and Android stay on one Java, the LTS the owner named on 2026-11-09 ("Java 25 everywhere"), which AGP's D8 and Spring Boot 4.1 both take | The next LTS, or the owner's word |
| APScheduler (`wingtip.schedule`) | 3.11.3 | 4.0.0a6 | 4.0's alphas rewrite the API (data stores, async first) and have had no release since 2025-04-27, while 3.11.3, its maintained line, came on 2026-06-28 | 4.0 has a release newer than the 3.x line's |
| maven-compiler-plugin | 3.16.0 | 4.0.0-beta-5 | 4.0's beta deprecates `annotationProcessorPaths` (a warning on every build), and its replacement, a dependency of type `classpath-processor`, put Lombok on javac's processor path alone, not its class path, so the gateway did not compile (`target/javac.args`, 2026-11-14, on Maven 4.0.0-rc-7); Lombok as a `jar` and a `processor` dependency both is read as one | A compiler 4.0 release that puts a `classpath-processor` on both paths |
| CI's Android emulator | API 35 x86_64 | API 37 | The instrumented tests' emulator image (`ci.yml`); the app itself compiles against 37.2 | No reason is recorded: try API 37 at the next pass that touches the job |

## Planned upgrades

| When | Upgrade | Blocked by | Source |
|---|---|---|---|
| 2026-11-19 | Spring Boot 4.2.0 (and 4.1.3 the same day) | Nothing known; its milestone is due that day | [spring-boot milestones](https://github.com/spring-projects/spring-boot/milestones) |
| When Google ships it | Material 3 1.5.0 stable (rc01 since 2026-11-04; beta02 was 2026-10-21) | Google's release; then `material3` may go back on the BOM if the BOM carries 1.5.0 | [Compose Material 3 releases](https://developer.android.com/jetpack/androidx/releases/compose-material3) |
| When Google ships it | AppFunctions 1.0.0 stable; ML Kit Prompt API out of beta | Google's releases | [docs/android-ai.md](android-ai.md) |
| When the tools accept it | TypeScript 7 | typescript-eslint and openapi-typescript (above) | [typescript-eslint](https://typescript-eslint.io/users/dependency-versions/) |
| 2026-12-24 | Rust 1.101.0 | Nothing | [releases.rs](https://releases.rs/) |

Renovate takes whatever is newer between them (above, "No upkeep for
versions"); the holds above are rules in `renovate.json` (TypeScript below
7, Java 25), so they are not offered.

## How an upgrade lands

1. **By Renovate**, on its own: its pull request moves the
   `.tool-versions` line and every file that names the version, CI runs
   the areas that tool reaches (`.github/filters.yml`'s
   `.tool-versions:<tool>` entries), and it merges once CI passes. A
   major is its own pull request, merged by a person. By hand (Java, a tool held
   to its sums): change the line and every file
   `scripts/build/toolchain.sh --check` then names, with any step it
   prints only another tool can do, such as `./gradlew updateDaemonJvm`.
2. **A library**: change its pin where it lives (`apps/web/package.json`
   with `npm install`, `services/*/requirements*.txt`,
   `services/gateway/pom.xml`, `apps/android/gradle/libs.versions.toml`,
   `engine/*/Cargo.toml`), and the lockfile with it.
3. **Regenerate what comes from it**, never by hand: the engine contract
   (`cargo run -p wingtip-contract-gen`), the web's types (`npm run
   types`), the phones' engine calls (`scripts/build/engine-contract-apps.sh`)
   and API models (`scripts/build/api-models-apps.sh`), the MCP
   connector's calls (`scripts/build/planner-calls.sh`), the OpenAPI documents
   (`python -m app.openapi`, `WRITE_OPENAPI=1 mvn -B test`), the design
   tokens (`scripts/build/design-tokens.sh`) and the `.wasm`
   (`scripts/build/build-engine-wasm.sh`).
4. **Check** the areas it touches with `scripts/dev/check.sh <area>`
   (CLAUDE.md's table; warnings fail them), then
   `scripts/dev/format.sh --check`, `scripts/build/tool.sh mise run guards:sizes` and
   `scripts/build/toolchain.sh --check`.
5. **Commit** with what moved from what to what, why anything stayed, and
   the checks that passed.
