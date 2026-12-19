"""The front-matter reader, row for row from Tests/fixtures/front-matter/table.json.

Run:  python3 -m pytest Tests/test_front_matter.py
"""

import json
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from _skipguard import skip_module

try:
    from agent.ado.design import _front
except Exception as exc:  # pragma: no cover
    skip_module(f"the agent's dependencies are not installed: {exc}")

TABLE = Path(__file__).resolve().parent / "fixtures" / "front-matter" / "table.json"


class FrontMatterTable(unittest.TestCase):
    def test_every_row(self):
        rows = json.loads(TABLE.read_text(encoding="utf-8"))["rows"]
        self.assertTrue(rows)
        for row in rows:
            with self.subTest(row["name"]):
                front, start = _front(row["text"])
                self.assertEqual(front, row["front"])
                self.assertEqual(start, row["start"])


if __name__ == "__main__":
    unittest.main()
