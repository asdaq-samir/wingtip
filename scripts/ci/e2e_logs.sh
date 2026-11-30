#!/usr/bin/env bash
# A failed browser shard's stack, kept (ci.yml's e2e, on failure): each
# service's whole log (the planner, the gateway, the weather, the database,
# Mailpit, and ingest where it ran) into apps/web/test-results/stack/, which
# the shard's playwright-<n> artifact uploads beside the traces and HARs,
# and the last lines of each into the job's log as before. CI's stack runs
# with no secret set (docker-compose.yml's defaults: the keys empty, the
# local passwords), and its logs held none on run 46425800470; still, what
# looks like one is masked before it leaves the runner: a value after a
# password, secret, token, key, cookie or authorization, a bearer
# credential, a JWT, a sign-in link's token and a URL's user:password.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
out=apps/web/test-results/stack
# The browsers' container wrote test-results as root: the runner takes it back.
[ ! -d apps/web/test-results ] || [ -w apps/web/test-results ] || sudo -n chown -R "$(id -u):$(id -g)" apps/web/test-results
mkdir -p "$out"
compose() { docker compose -f docker-compose.yml -f infra/docker-compose.ci.yml "$@"; }
redact() {
  sed -E \
    -e 's/(bearer[[:space:]]+)[A-Za-z0-9._~+\/=-]+/\1[redacted]/Ig' \
    -e 's/((pass(word)?|secret|token|api[_-]?key|private[_-]?key|cookie|authorization|session)["'\'']?[[:space:]]*[=:][[:space:]]*["'\'']?)[^"'\''&[:space:],;]+/\1[redacted]/Ig' \
    -e 's/eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]+/[jwt redacted]/g' \
    -e 's#(://[^/:@[:space:]]+:)[^@/[:space:]]+@#\1[redacted]@#g'
}
for service in $(compose ps -a --services 2> /dev/null); do
  compose logs --no-color --timestamps "$service" 2>&1 | redact > "$out/$service.log" || true
  echo "::group::$service (last 200 lines; whole in the artifact's stack/$service.log)"
  tail -200 "$out/$service.log"
  echo "::endgroup::"
done
