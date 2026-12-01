#!/usr/bin/env bash
# The weekly canary (docs/CI.md, "The canary"): one planted failure per
# area, which that area's checks must turn red. canary.yml dispatches ci.yml
# on main with `canary` once a week; nothing is pushed, no branch made.
#
#   canary.sh plant SCRIPT [LEG]   lib.sh, when CANARY is set: writes the
#       area's failing test (or broken file) into this checkout alone
#   canary.sh check                ci.yml's canary job: each area the run
#       ran must have its job red, and red on the planted failure (its log
#       says CANARY_PLANTED); any that stayed green, never ran or went red
#       for another reason fails the job and goes on the one open issue
#       "CI canary", in one write. DRY_RUN=1 prints the body instead.
#
# An earlier session planted these by hand on claude/canary (run
# 46391178183): every job went red, but Android's and the gateway's named no
# test (aeb187d06), which only a red that says why would have shown.
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
token=CANARY_PLANTED

plant() { # PATH, the content on stdin
  mkdir -p "$(dirname "$1")"
  cat > "$1"
  echo "canary: planted this area's failure in $1" >&2
}

python_test() {
  plant "$1/test_canary.py" << EOF
"""The weekly canary's planted failure (scripts/ci/canary.sh)."""


def test_canary() -> None:
    planted = "$token"
    assert not planted, planted
EOF
}

case "${1:-}" in
  plant)
    case "${2:-}" in
      guards.sh) echo "echo \$$token" >> scripts/ci/kvm.sh && echo "canary: planted a shellcheck finding in scripts/ci/kvm.sh" >&2 ;;
      web.sh)
        plant apps/web/src/lib/canary.test.ts << EOF
import { expect, test } from "vitest";

test("canary web unit", () => {
  expect("$token").toBe("");
});
EOF
        ;;
      e2e.sh | e2e_plan.sh)
        plant apps/web/e2e/canary.spec.ts << EOF
import { expect, test } from "./test";

test("canary browser spec", async () => {
  expect("$token").toBe("");
});
EOF
        ;;
      engine.sh)
        plant engine/crates/core/tests/canary.rs << EOF
//! The weekly canary's planted failure (scripts/ci/canary.sh).

#[test]
fn canary_engine() {
    let planted = String::from("$token");
    assert!(planted.is_empty(), "{planted}");
}
EOF
        ;;
      python.sh)
        case "${3:-}" in
          planner) python_test services/planner/tests ;;
          wingtip) python_test services/planner/tests_wingtip ;;
          ingest) python_test services/ingest/tests ;;
          weather) python_test services/weather/tests ;;
          jobs) python_test services/jobs/charts/tests ;;
        esac
        ;;
      gateway.sh)
        plant services/gateway/src/test/java/app/wingtipmaps/gateway/CanaryTest.java << EOF
package app.wingtipmaps.gateway;

import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;

class CanaryTest {
    @Test
    void canaryGateway() {
        assertThat("$token").isEmpty();
    }
}
EOF
        ;;
      android.sh)
        [ -z "${PART:-}" ] || [ "$PART" = checks ] || exit 0
        plant apps/android/app/src/test/kotlin/app/wingtipmaps/android/CanaryTest.kt << EOF
package app.wingtipmaps.android

import org.junit.Assert.assertEquals
import org.junit.Test

class CanaryTest {
    @Test
    fun canaryAndroid() {
        assertEquals("", "$token")
    }
}
EOF
        ;;
      ios_logic.sh)
        plant apps/ios/WingtipKit/Tests/WingtipKitTests/CanaryTests.swift << EOF
import Testing

struct CanaryTests {
    @Test func canaryIOSLogic() {
        let planted = "$token"
        #expect(planted.isEmpty)
    }
}
EOF
        ;;
      ios.sh)
        plant apps/ios/WingtipTests/CanaryTests.swift << EOF
import XCTest

final class CanaryTests: XCTestCase {
    func testCanaryIOS() {
        XCTAssertEqual("$token", "")
    }
}
EOF
        ;;
    esac
    ;;
  check)
    repo=${GITHUB_REPOSITORY:?owner/repo}
    run=${GITHUB_RUN_ID:?the run}
    areas=${AREAS:?the areas run, as JSON}
    jobs=$(gh api "repos/$repo/actions/runs/$run/jobs?per_page=100" --paginate --jq '.jobs[] | "\(.id)\t\(.name)\t\(.conclusion)"')
    # Each area's jobs, as names or a name's start (ci.yml).
    expect() {
      case "$1" in
        guards | web | engine | gateway) echo "$1" ;;
        e2e) echo "e2e (*" ;;
        planner | wingtip | ingest | weather | jobs) echo "python ($1)" ;;
        ios) echo "ios-logic" && echo "ios (*" ;;
        android) echo "android" ;;
      esac
    }
    problems=""
    for area in guards $(jq -r '.[]' <<< "$areas"); do
      want=()
      while IFS= read -r w; do want+=("$w"); done < <(expect "$area")
      for w in ${want[@]+"${want[@]}"}; do
        found=0
        while IFS=$'\t' read -r id name conclusion; do
          # shellcheck disable=SC2053  # the name is a pattern
          [[ -n "$name" && $name == $w ]] || continue
          found=1
          if [ "$conclusion" != failure ]; then
            problems+="- [ ] $name ($area): $conclusion, not red on its planted failure"$'\n'
          elif ! grep -q "$token" <<< "$(gh api "repos/$repo/actions/jobs/$id/logs" 2> /dev/null || true)"; then
            problems+="- [ ] $name ($area): red, but its log never names the planted failure ($token): red for another reason, or saying nothing"$'\n'
          fi
        done <<< "$jobs"
        [ "$found" = 1 ] || problems+="- [ ] $w ($area): never ran, so its planted failure went unseen"$'\n'
      done
    done
    [ -n "$problems" ] || { echo "canary: every area went red on its planted failure" && exit 0; }
    body="Canary of $(date -u +%F), [run $run](${GITHUB_SERVER_URL:-https://github.com}/$repo/actions/runs/$run): one failure planted per area (scripts/ci/canary.sh); these did not go red on it, so CI can pass with them broken:"$'\n'"$problems"
    echo "$body"
    [ -z "${DRY_RUN:-}" ] || exit 1
    open=$(gh issue list --repo "$repo" --state open --search 'in:title "CI canary"' --json number --jq '.[0].number // empty')
    if [ -n "$open" ]; then
      gh issue comment "$open" --repo "$repo" --body "$body"
    else
      gh issue create --repo "$repo" --title "CI canary" --label ready --body "$body"
    fi
    exit 1
    ;;
  *) echo "usage: canary.sh plant SCRIPT [LEG] | check" >&2 && exit 2 ;;
esac
