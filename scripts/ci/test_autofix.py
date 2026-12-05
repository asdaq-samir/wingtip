"""autofix.py's reading of a failed job and what its push may change
(mise run guards:ci-scripts)."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import autofix  # noqa: E402


def job_log(task: str, *lines: str) -> str:
    """A job's log as `gh run view --log` prints it: job, step, stamp, line."""
    body = ["##[group]Run actions/checkout@abc", "Syncing repository", f"##[group]Run mise run {task}", *lines]
    body += [f"\x1b[36m[{task}]\x1b[0m \x1b[31mERROR\x1b[0m task failed", "##[error]Process completed with exit code 1."]
    return "\n".join(f"web / check\tUNKNOWN STEP\t2026-12-05T01:09:07.5387917Z {line}" for line in body)


def fixes(log: str) -> list[str | None]:
    return [autofix.classify(step) for step in autofix.failed_steps(log)]


class Classify(unittest.TestCase):
    def test_prettier(self):
        log = job_log("web:check", "+ npx eslint . --max-warnings 0", "+ npm run -s format:check", "[warn] src/a.ts")
        self.assertEqual(fixes(log), ["format:web"])
        self.assertEqual(fixes(log.replace("\x1b", "^[")), ["format:web"])

    def test_stale_types_despite_the_diffs_plus_lines(self):
        diff = "git diff --exit-code -- apps/web/src/lib/api apps/web/src/lib/engine engine/facade/web-rules.txt"
        log = job_log("web:check", "+ npm run -s types", f"+ {diff}", "+++ b/engine/facade/web-rules.txt", "+ airport_search")
        self.assertEqual(fixes(log), ["run:web:check"])

    def test_a_lint_is_no_chore(self):
        log = job_log("web:check", "+ npx eslint . --max-warnings 0", "##[error]  17:21  error  Unexpected use of force")
        self.assertEqual(fixes(log), [None])

    def test_the_wasm_budget_is_no_chore(self):
        diff = "+ git diff --exit-code -- apps/web/src/lib/engine/wingtip-engine.wasm engine/licences "
        diff += "apps/android/app/aboutlibraries/licenses/wingtip-engine.json apps/ios/Wingtip/Settings.bundle/com.mono0926.LicensePlist"
        log = job_log("engine:generated", diff, "+ set +x", "##[error]raw 1,073,151 over 1,068,000")
        self.assertEqual(fixes(log), [None])

    def test_rustfmt_but_not_clippy(self):
        self.assertEqual(fixes(job_log("engine:lint", "+ cd engine", "+ cargo fmt --all --check", "Diff in a.rs")), ["format:rust"])
        clippy = "+ cargo clippy --workspace --all-targets -- -D warnings"
        self.assertEqual(fixes(job_log("engine:lint", "+ cargo fmt --all --check", clippy)), [None])

    def test_swiftlint_after_swiftformat_is_no_chore(self):
        log = job_log("ios:lint", "+ swiftformat apps/ios --lint --quiet", "+ cd apps/ios", "+ swiftlint lint --strict --quiet")
        self.assertEqual(fixes(log), [None])

    def test_spotless_but_not_a_test(self):
        spotless = "[ERROR] Failed to execute goal com.diffplug.spotless:spotless-maven-plugin:3.1.0:check (default-cli)"
        self.assertEqual(fixes(job_log("gateway:test", spotless)), ["format:java"])
        surefire = "[ERROR] Failed to execute goal org.apache.maven.plugins:maven-surefire-plugin:3.5:test"
        self.assertEqual(fixes(job_log("gateway:test", surefire)), [None])

    def test_a_step_with_no_task_is_no_chore(self):
        log = "\n".join(["##[group]Run npx playwright test", "1 failed", "##[error]Process completed with exit code 1."])
        self.assertEqual(fixes(log), [None])


class Rules(unittest.TestCase):
    def test_each_rule_and_output_is_its_task_s_own(self):
        for task, trace, _, _ in autofix.RULES:
            lines = autofix.task_lines(task)
            self.assertTrue(lines, f"mise-tasks for {task}")
            if trace and trace != "set +x":
                self.assertIn(trace, lines, task)
        for task, paths in autofix.GENERATED.items():
            text = " ".join(autofix.task_lines(task))
            for path in paths:
                self.assertIn(path, text, task)


class Allowed(unittest.TestCase):
    def test_a_formatter_keeps_to_the_pull_request_s_files(self):
        own = {"apps/web/src/a.ts"}
        self.assertEqual(autofix.allowed("apps/web/src/a.ts", ["format:web"], own), (True, False))
        self.assertEqual(autofix.allowed("apps/web/src/b.ts", ["format:web"], own), (False, False))

    def test_a_generator_keeps_to_its_outputs(self):
        with mock.patch.object(autofix, "generator_outputs", return_value=["apps/web/src/lib/tokens.ts"]):
            self.assertEqual(autofix.allowed("engine/facade/web-rules.txt", ["run:web:check"], set()), (True, True))
            self.assertEqual(autofix.allowed("apps/web/src/lib/api/new.ts", ["run:web:check"], set()), (True, True))
            self.assertEqual(autofix.allowed("apps/web/src/lib/tokens.ts", ["run:web:generated"], set()), (True, True))
            self.assertEqual(autofix.allowed("apps/web/src/main.tsx", ["run:web:check"], set()), (False, False))
            self.assertEqual(autofix.allowed("apps/web/src/lib/apiary.ts", ["run:web:check"], set()), (False, False))


if __name__ == "__main__":
    unittest.main()
