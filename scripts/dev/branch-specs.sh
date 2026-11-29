#!/usr/bin/env bash
# The browser specs this branch adds or edits, run before it is pushed
# (decision 0048; the calm wave, the owner, 2026-11-29): only those, at most
# three minutes, against the owner's live stack. What else the change
# reaches is the wave's validation's, on GitHub.
#
#   scripts/dev/branch-specs.sh [--list]
#
# The specs: `git diff --name-only --diff-filter=AM <base> -- apps/web/e2e`,
# the base where this branch left origin/main, each *.spec.ts. The page:
# this checkout's own, from Vite's dev server (no build) on a free port,
# its /api passed to the live stack's gateway on :8080 (vite.config.ts's
# proxy), so the specs drive this branch's code over the owner's one stack
# and its warm planner. The one stack on the Mac is the owner's (CLAUDE.md,
# Checks): only when it is down does this fall back to a ci-stack
# (scripts/dev/ci-stack.sh up, run, down), taken down again after. With
# --list it names the specs and stops. Playwright's --global-timeout ends
# the run at three minutes, its summary written. A clean pass adds
# "<commit> <tree>" to the git dir's branch-specs-passed, which the
# pre-push hook reads before a push that changes the web app.
set -euo pipefail

here=$(cd "$(dirname "$0")/../.." && pwd)
PATH=$PATH:$HOME/.docker/bin:/Applications/Docker.app/Contents/Resources/bin
turn="$here/scripts/dev/one-at-a-time.sh"
CAP_MS=180000
list=""
for a in "$@"; do
  case $a in
    --list) list=1 ;;
    *) sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit 64 ;;
  esac
done
stamp="$(git -C "$here" rev-parse --git-dir)/branch-specs-passed"
case "$stamp" in /*) ;; *) stamp="$here/$stamp" ;; esac
tree=$(git -C "$here" rev-parse 'HEAD^{tree}')
record() {
  { tail -n 49 "$stamp" 2>/dev/null || true; echo "$(git -C "$here" rev-parse HEAD) $tree"; } > "$stamp.new"
  mv "$stamp.new" "$stamp"
}

base=$(git -C "$here" merge-base origin/main HEAD)
specs=$(git -C "$here" diff --name-only --diff-filter=AM "$base" -- apps/web/e2e | grep '\.spec\.ts$' | sed 's|^apps/web/||' | xargs || true)
if [ -z "$specs" ]; then
  echo "branch-specs: the branch adds or edits no browser spec"
  [ -n "$list" ] || record
  exit 0
fi
echo "branch-specs: $(wc -w <<<"$specs" | tr -d ' ') specs added or edited: $specs"
[ -n "$list" ] && exit 0
if [ -n "$(git -C "$here" status --porcelain --untracked-files=no)" ]; then
  echo "branch-specs: commit first; the pass is recorded against the commit's tree" >&2
  exit 2
fi

image=$(sed -nE 's/^ *PLAYWRIGHT_IMAGE: *([^ ]+).*/\1/p' "$here/.github/workflows/ci.yml" | head -1)
if ! curl -sf -o /dev/null http://localhost:8080/app/; then
  # The owner's stack is down: a ci-stack of this worktree's own, then down.
  echo "branch-specs: the live stack is down; a ci-stack for this run alone"
  trap '"$here/scripts/dev/ci-stack.sh" down' EXIT
  "$here/scripts/dev/ci-stack.sh" up
  # shellcheck disable=SC2086 # one argument per spec file
  "$here/scripts/dev/ci-stack.sh" run --global-timeout=$CAP_MS $specs
  record
  echo "branch-specs: passed on a ci-stack; recorded for commit $(git -C "$here" rev-parse --short=12 HEAD)"
  exit 0
fi

vol=wingtip-npm-branch-specs-$({ cat "$here/apps/web/package-lock.json"; echo "$image"; } | shasum -a 256 | cut -c1-12)
auth=$(sed -n 's/^MAILPIT_UI_AUTH=//p' "$HOME/Developer/wingtip/.env" 2>/dev/null || true)
# shellcheck disable=SC2086 # one argument per spec file
"$turn" "branch-specs ($(basename "$here"))" docker run --rm --network host -e CI=1 \
  -e MAILPIT_URL=http://localhost:8025 -e MAILPIT_UI_AUTH="$auth" \
  -v "$here:/repo" -v "$vol:/repo/apps/web/node_modules" -w /repo/apps/web "$image" sh -c '
    [ -f node_modules/.package-lock.json ] || npm ci --no-audit --no-fund --loglevel=error
    # The dev server on a free port (port 0 is refused by --strictPort), its
    # address read from its own first lines.
    npx vite --host 127.0.0.1 --port "$(node -e "const s=require(\"net\").createServer().listen(0,()=>{console.log(s.address().port);s.close()})")" --strictPort > /tmp/vite.log 2>&1 &
    for _ in $(seq 1 300); do
      url=$(sed -n "s/.*Local: *\(http[^ ]*\).*/\1/p" /tmp/vite.log | head -1)
      [ -n "$url" ] && break
      sleep 0.1
    done
    [ -n "$url" ] || { cat /tmp/vite.log; exit 1; }
    echo "branch-specs: this branch'"'"'s page at $url"
    BASE_URL=${url%/app/} npx playwright test --project=mobile --reporter=list --global-timeout='"$CAP_MS"' "$@"' sh $specs
record
echo "branch-specs: passed; recorded for commit $(git -C "$here" rev-parse --short=12 HEAD), tree ${tree:0:12}"
