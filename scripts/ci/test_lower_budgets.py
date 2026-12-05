"""lower_budgets.py lowers a budget to what shrank and never raises one
(mise run guards:ci-scripts)."""

from __future__ import annotations

import random
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import lower_budgets as lb  # noqa: E402

ENGINE = "# budget just over the module (2026-12-01: 1,000,100 bytes, 400,100 gzipped; git log -L)\nwasm=x raw_budget={} gzip_budget={}\n"
WEB = "npx vite build --logLevel warn\nnode scripts/first-load.mjs dist --budget {}\n"


class Lower(unittest.TestCase):
    def setUp(self):
        tmp = Path(tempfile.mkdtemp())
        self.engine, self.web, self.wasm = tmp / "generated", tmp / "check", tmp / "m.wasm"
        self.wasm.write_bytes(random.Random(1).randbytes(1_024_000))  # bytes gzip cannot shrink
        for name, value in (("ENGINE_TASK", self.engine), ("WEB_TASK", self.web), ("WASM", self.wasm)):
            patcher = mock.patch.object(lb, name, value)
            patcher.start()
            self.addCleanup(patcher.stop)

    def test_the_wasm_budget_falls_to_just_over_the_module(self):
        self.engine.write_text(ENGINE.format(1_100_000, 1_100_000))
        lines: list[str] = []
        lb.lower_wasm(lines)
        text = self.engine.read_text()
        self.assertIn("raw_budget=1024000 gzip_budget=", text)
        self.assertIn("1,024,000 bytes", text)
        self.assertEqual(len(lines), 1)

    def test_the_wasm_budget_never_rises(self):
        self.engine.write_text(ENGINE.format(1_000_000, 1_000_000))
        lines: list[str] = []
        lb.lower_wasm(lines)
        self.assertEqual(self.engine.read_text(), ENGINE.format(1_000_000, 1_000_000))
        self.assertEqual(lines, [])

    def test_the_first_load_falls_to_ten_kilobytes_over_and_never_rises(self):
        self.web.write_text(WEB.format(1_100_000))
        lb.lower_first_load(1_050_123, [])
        self.assertIn("--budget 1070000", self.web.read_text())
        lb.lower_first_load(1_090_000, [])
        self.assertIn("--budget 1070000", self.web.read_text())


if __name__ == "__main__":
    unittest.main()
