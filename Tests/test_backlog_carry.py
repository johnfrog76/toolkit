"""Where an open card sits among the Backlog's release groups.

One shared table, ``Tests/fixtures/parsers/backlog-carry.json``, which
``tkTestToolkit -Releases`` asserts from the Releases read's half
(``Invoke-P20ReleasePlan``: the cards it carries and the release it carries them
into) and this suite asserts from the Backlog's: the group each row is drawn in.

Run:  python3 -m pytest Tests/test_backlog_carry.py
"""

import json
import sys
import unittest
from pathlib import Path

PKG_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(PKG_ROOT))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from _skipguard import skip_module  # noqa: E402

try:
    from agent.core.parsers import backlog_issues, backlog_rows
except Exception as exc:  # pragma: no cover
    skip_module(f"the agent's dependencies are not installed: {exc}")

TABLE = json.loads((PKG_ROOT / "Tests/fixtures/parsers/backlog-carry.json").read_text(encoding="utf-8"))
ISSUE_URL = "https://github.com/someone/product/issues/{n}"


def open_cards(row: dict) -> list[dict]:
    """The Space's open cards as ``backlog_card`` reads them (current/ and backlog/)."""
    return [
        {
            "id": c["id"],
            "title": f"Card {c['id']}",
            "type": "",
            "milestone": c["release"],
            "tags": [],
            "created": "",
            "folder": c["folder"],
            "file": f"{c['id']}-card.prompt.md",
            "state": "",
            "link": ISSUE_URL.format(n=c["issue"]) if c.get("issue") else "",
        }
        for c in row["cards"]
        if c["folder"] != "archive"
    ]


def tracker_issues(row: dict) -> list[dict]:
    return [
        {
            "number": i["number"],
            "title": i["title"],
            "url": ISSUE_URL.format(n=i["number"]),
            "state": "OPEN",
            "createdAt": "2026-01-01T00:00:00Z",
            "milestone": {"title": i["milestone"]},
            "labels": [],
        }
        for i in row["issues"]
    ]


def groups(row: dict) -> dict[str, str]:
    """Each row of the Backlog, by card id or #<number>, and the group it is drawn in."""
    cards = open_cards(row)
    rows = backlog_rows(cards, row["files"], "2026-02-01")
    joined = backlog_issues(rows, cards, tracker_issues(row), row["files"], [])
    out = {r["id"]: r["release"] for r in joined["rows"]}
    out.update({f"#{i['number']}": i["release"] for i in joined["issues"]})
    return out


class TheSharedTable(unittest.TestCase):
    def test_every_row(self):
        for row in TABLE["rows"]:
            with self.subTest(row=row["name"]):
                self.assertEqual(groups(row), row["expected"])

    def test_the_table_has_the_rows_the_ruling_names(self):
        names = " | ".join(r["name"] for r in TABLE["rows"])
        for word in ("no release line", "planned", "in progress", "shipped", "no release tag", "no clone", "wrapped"):
            self.assertIn(word, names)


if __name__ == "__main__":
    unittest.main()
