#!/usr/bin/env bash
# The browser specs this branch adds or edits, run before it is pushed
# (decision 0048; the calm wave, the owner, 2026-11-29): only those, at most
# three minutes, against the owner's live stack. What else the change
# reaches is the wave's validation's, on GitHub.
#
#   scripts/dev/branch-specs.sh [--list] [--dev] [--repeat N] [--project P] [spec ...]
#
# The specs: with none named, `git diff --name-only --diff-filter=AM <base>
# -- apps/web/e2e`, the base where this branch left origin/main, each
# *.spec.ts; or the ones named (`e2e/undo.spec.ts:83`, a line to run one
# test), to run again a spec that failed on CI.
#
# The page is CI's, so a failure only CI shows shows here: this checkout's
# own production build (`vite build`, as scripts/ci/e2e.sh does) served by
# `vite preview` on a free port, its /api passed to the live stack's gateway
# on :8080 (vite.config.ts's proxy), so the specs drive this branch's code
# over the owner's one stack and its warm planner. The build is made once
# for a tree: kept in the docker volume wingtip-web-dist, keyed by the
# tree, the lockfile and any uncommitted diff, the newest three kept. And
# the Mac's CPU is slowed to a CI runner's: e2e/test.ts sets Chromium's
# CPU throttling to $E2E_CPU_THROTTLE (default 1.5; 0 or 1 is none; why 1.5:
# docs/LOCAL-DEV.md, "Browser specs like CI's"). Retries are off, so a
# test that needs one fails here.
#   --dev        the old page, Vite's dev server (hot reload, no build), for
#                a developer who wants it; still throttled.
#   --repeat N   each test N times (Playwright's --repeat-each), to catch
#                one that fails now and then; default 1.
#   --project P  Playwright's project, mobile (the default) or desktop.
#   --list       names the specs and stops.
#   --cpu-gl     the browsers on CI's share of a runner: two CPUs
#                ($E2E_GL_CPUS) and two workers, as ci.yml's e2e gives
#                them. WebGL is SwiftShader both here and on CI (no GPU in
#                either container; docs/LOCAL-DEV.md, "Browser specs like
#                CI's"), so what differs is the cores it draws on: twelve
#                here, about two there. On by itself when a spec's name
#                says map, 3d or terrain; --no-cpu-gl turns it off.
# A spec on recordings (apps/web/scripts/recorded-specs.mjs) runs its tests
# not tagged @e2e with no stack at all (E2E_NO_STACK, e2e/noStack.ts;
# docs/LOCAL-DEV.md, "No-stack specs"): the same build, everything else
# answered from files, no sign-in, the live stack never asked; only what
# is left (its @e2e journeys, the other specs) goes to the live stack.
# The one stack on the Mac is the owner's (CLAUDE.md, Checks): only when it
# is down does this fall back to a ci-stack (scripts/dev/ci-stack.sh up,
# run, down), taken down again after; that one is CI's already, so it
# takes the specs and --repeat and no throttle. Playwright's --global-timeout
# ends a run of the branch's own specs at three minutes, its summary
# written; a run of named specs or with --repeat has no cap. A clean pass
# of the branch's own specs, once, adds "<commit> <tree>" to the git dir's
# branch-specs-passed, which the pre-push hook reads before a push that
# changes the web app; a run of named specs or with --repeat records
# nothing.
set -euo pipefail

here=$(cd "$(dirname "$0")/../.." && pwd)
PATH=$PATH:$HOME/.docker/bin:/Applications/Docker.app/Contents/Resources/bin
turn="$here/scripts/dev/one-at-a-time.sh"
CAP_MS=180000
list="" dev="" repeat=1 project=mobile named="" gl=auto
while [ $# -gt 0 ]; do
  case $1 in
    --list) list=1 ;;
    --dev) dev=1 ;;
    --repeat) repeat=${2:?--repeat wants a number}; shift ;;
    --project) project=${2:?--project wants a name}; shift ;;
    --cpu-gl) gl=1 ;;
    --no-cpu-gl) gl="" ;;
    -*) sed -n '2,49p' "$0" | sed 's/^# \{0,1\}//'; exit 64 ;;
    *) named="$named ${1#apps/web/}" ;;
  esac
  shift
done
case $repeat in '' | *[!0-9]* | 0) echo "branch-specs: --repeat wants a whole number, 1 or more" >&2; exit 64 ;; esac
named=$(xargs <<<"$named")
# Only the branch's own specs, run once, are the pre-push record's and the
# three-minute cap's; a run of named specs or of repeats is neither.
gate=1
if [ -n "$named" ] || [ "$repeat" != 1 ]; then gate=""; fi
stamp="$(git -C "$here" rev-parse --git-dir)/branch-specs-passed"
case "$stamp" in /*) ;; *) stamp="$here/$stamp" ;; esac
tree=$(git -C "$here" rev-parse 'HEAD^{tree}')
record() {
  [ -n "$gate" ] || return 0
  { tail -n 49 "$stamp" 2>/dev/null || true; echo "$(git -C "$here" rev-parse HEAD) $tree"; } > "$stamp.new"
  mv "$stamp.new" "$stamp"
}

if [ -n "$named" ]; then
  specs=$named
else
  base=$(git -C "$here" merge-base origin/main HEAD)
  specs=$(git -C "$here" diff --name-only --diff-filter=AM "$base" -- apps/web/e2e | grep '\.spec\.ts$' | sed 's|^apps/web/||' | xargs || true)
  if [ -z "$specs" ]; then
    echo "branch-specs: the branch adds or edits no browser spec"
    [ -n "$list" ] || record
    exit 0
  fi
  echo "branch-specs: $(wc -w <<<"$specs" | tr -d ' ') specs added or edited: $specs"
fi
if [ -n "$list" ]; then
  [ -z "$named" ] || echo "branch-specs: named: $named"
  exit 0
fi
if [ -n "$gate" ] && [ -n "$(git -C "$here" status --porcelain --untracked-files=no)" ]; then
  echo "branch-specs: commit first; the pass is recorded against the commit's tree" >&2
  exit 2
fi
cap=""
[ -z "$gate" ] || cap="--global-timeout=$CAP_MS"
# CI's cores for the browsers' software WebGL, for a map or 3D spec.
if [ "$gl" = auto ]; then
  gl=""
  for spec in $specs; do
    case $(basename "${spec%%:*}") in *map* | *3d* | *terrain*) gl=1 ;; esac
  done
fi
glcpus=() workers=""
if [ -n "$gl" ]; then
  glcpus=(--cpus "${E2E_GL_CPUS:-2}")
  workers="--workers=2"
  echo "branch-specs: --cpu-gl, the browsers on ${E2E_GL_CPUS:-2} CPUs and two workers, as on CI's runner"
fi

image=$(sed -nE 's/^ *PLAYWRIGHT_IMAGE: *([^ ]+).*/\1/p' "$here/.github/workflows/ci.yml" | head -1)
# Which run with no stack, and the grep that leaves their tests out of the
# stack's run; a spec on recordings stays for the stack only for its @e2e ones.
recorded() { docker run --rm -v "$here/apps/web:/w" -w /w "$image" node scripts/recorded-specs.mjs "$@"; }
# shellcheck disable=SC2086 # one argument per spec file
nostack=$(recorded $specs | xargs)
stack_grep=$(recorded --stack-grep)
stack=""
for s in $specs; do
  if ! grep -qxF "$s" <<<"$(tr ' ' '\n' <<<"$nostack")" || grep -q '@e2e' "$here/apps/web/${s%%:*}"; then stack="$stack $s"; fi
done
stack=$(xargs <<<"$stack")
[ -z "$nostack" ] || echo "branch-specs: with no stack: $nostack"
[ -z "$stack" ] || echo "branch-specs: on the live stack: $stack"
if [ -n "$stack" ] && ! curl -sf -o /dev/null http://localhost:8080/app/; then
  # The owner's stack is down: a ci-stack of this worktree's own, then down.
  echo "branch-specs: the live stack is down; a ci-stack for this run alone"
  trap '"$here/scripts/dev/ci-stack.sh" down' EXIT
  "$here/scripts/dev/ci-stack.sh" up
  # shellcheck disable=SC2086 # $cap is one option or none; one argument per spec file
  "$here/scripts/dev/ci-stack.sh" run --retries=0 --repeat-each="$repeat" --grep-invert "$stack_grep" --pass-with-no-tests $cap $stack
  # shellcheck disable=SC2086 # one argument per spec file
  [ -z "$nostack" ] || "$here/scripts/dev/ci-stack.sh" run --retries=0 --repeat-each="$repeat" --grep-invert @e2e $cap $nostack
  record
  echo "branch-specs: passed on a ci-stack"
  exit 0
fi

# The build's key: the tree, what is changed and not yet committed (a run of
# named specs may be on a dirty tree), the image and the lockfile.
dirty=$(git -C "$here" diff HEAD -- apps | shasum -a 256 | cut -c1-12)
key=$({ echo "$tree $dirty $image"; cat "$here/apps/web/package-lock.json"; } | shasum -a 256 | cut -c1-16)
vol=wingtip-npm-branch-specs-$({ cat "$here/apps/web/package-lock.json"; echo "$image"; } | shasum -a 256 | cut -c1-12)
auth=$(sed -n 's/^MAILPIT_UI_AUTH=//p' "$HOME/Developer/wingtip/.env" 2>/dev/null || true)
# What runs in the browsers' image, in apps/web; the specs are its arguments.
inner=$(
  cat <<'INNER'
set -e
[ -f node_modules/.package-lock.json ] || npm ci --no-audit --no-fund --loglevel=error
# A free port (port 0 is refused by --strictPort).
port=$(node -e 'const s=require("net").createServer().listen(0,()=>{console.log(s.address().port);s.close()})')
dist=/dist-cache/$KEY
build() {
  [ ! -f "$dist/index.html" ] || return 0
  echo "branch-specs: building the page (kept for this tree)"
  rm -rf "$dist.tmp"
  npx vite build --outDir "$dist.tmp" --emptyOutDir > /tmp/build.log 2>&1 || { tail -30 /tmp/build.log; exit 1; }
  mv "$dist.tmp" "$dist"
  ls -dt /dist-cache/*/ | tail -n +4 | xargs -r rm -rf
}
if [ -n "$NO_STACK_SPECS" ]; then
  build
  echo "branch-specs: no stack, the page built, CPU throttled ${E2E_CPU_THROTTLE}x, each test x$REPEAT"
  # shellcheck disable=SC2086
  E2E_NO_STACK=1 E2E_PAGE=$dist npx playwright test --project="$PROJECT" --reporter=list --retries=0 --repeat-each="$REPEAT" --grep-invert @e2e $CAP $NO_STACK_SPECS
fi
[ $# -gt 0 ] || exit 0
if [ -n "$DEV" ]; then
  npx vite --host 127.0.0.1 --port "$port" --strictPort > /tmp/vite.log 2>&1 &
else
  build
  npx vite preview --outDir "$dist" --host 127.0.0.1 --port "$port" --strictPort > /tmp/vite.log 2>&1 &
fi
for _ in $(seq 1 300); do
  # Vite colours its lines even into a file, "Local" and its colon apart.
  url=$(sed 's/\x1b\[[0-9;]*m//g' /tmp/vite.log | sed -n 's/.*Local: *\(http[^ ]*\).*/\1/p' | head -1)
  [ -n "$url" ] && break
  sleep 0.1
done
[ -n "$url" ] || { cat /tmp/vite.log; exit 1; }
echo "branch-specs: this branch's page at $url ($([ -n "$DEV" ] && echo "dev server" || echo "build")), CPU throttled ${E2E_CPU_THROTTLE}x, each test x$REPEAT"
# $CAP and $WORKERS are one option or none.
# shellcheck disable=SC2086
BASE_URL=${url%/app/} npx playwright test --project="$PROJECT" --reporter=list --retries=0 --repeat-each="$REPEAT" --grep-invert "$STACK_GREP" --pass-with-no-tests $CAP $WORKERS "$@"
INNER
)
# shellcheck disable=SC2086 # one argument per spec file
# The Mac's own zone and language (TZ, LANG) go in as they are:
# playwright.config.ts sets CI's, UTC and en-US, whatever they say.
"$turn" "branch-specs ($(basename "$here"))" docker run --rm --network host -e CI=1 ${glcpus[@]+"${glcpus[@]}"} \
  -e TZ -e LANG -e MAILPIT_URL=http://localhost:8025 -e MAILPIT_UI_AUTH="$auth" \
  -e DEV="$dev" -e KEY="$key" -e REPEAT="$repeat" -e CAP="$cap" -e WORKERS="$workers" -e PROJECT="$project" \
  -e NO_STACK_SPECS="$nostack" -e STACK_GREP="$stack_grep" \
  -e E2E_CPU_THROTTLE="${E2E_CPU_THROTTLE:-1.5}" \
  -v "$here:/repo" -v "$vol:/repo/apps/web/node_modules" -v wingtip-web-dist:/dist-cache \
  -w /repo/apps/web "$image" sh -c "$inner" sh $stack
record
if [ -n "$gate" ]; then
  echo "branch-specs: passed; recorded for commit $(git -C "$here" rev-parse --short=12 HEAD), tree ${tree:0:12}"
else
  echo "branch-specs: passed; nothing recorded (named specs or --repeat)"
fi
