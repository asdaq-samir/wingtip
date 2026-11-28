#!/usr/bin/env bash
# The browser suite's three images, each pushed once per key
# (.github/e2e-keys.sh) as `<name>:e2e-<key>` for a pull request's shards
# to pull (scripts/ci/e2e.sh): main's push and the night run it, and it
# builds only the keys no commit has pushed yet, so a push that changes
# none of their inputs builds nothing. Needs REGISTRY and a login with
# packages: write.
# shellcheck source=scripts/ci/lib.sh
. "$(dirname "$0")/lib.sh"
: "${REGISTRY:?ghcr.io/<owner>/<repo>}"
targets=()
while read -r name key; do
  [ "$name" != page ] || continue
  export "$(tr '[:lower:]' '[:upper:]' <<< "$name")_KEY=$key"
  if docker buildx imagetools inspect "$REGISTRY/$name:e2e-$key" > /dev/null 2>&1; then
    echo "$name: e2e-$key is pushed already"
  else
    targets+=("$name")
  fi
done < <(bash .github/e2e-keys.sh)
[ ${#targets[@]} = 0 ] || run docker buildx bake -f .github/ci-images.hcl "${targets[@]}"
