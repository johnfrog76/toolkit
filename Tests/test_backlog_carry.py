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
    from agent.core.consts import rituals_release_carried
    from agent.core.parsers import (
        backlog_group_filter,
        backlog_issues,
        backlog_rows,
        release_carry_into,
        release_plan_carried,
    )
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


def plan_cards(row: dict) -> list[dict]:
    """Every card's line as the plan rule reads it, with its file name -- the order the first
    card that names a plan is found in."""
    return [{**c, "file": f"{c['id']}-card.prompt.md"} for c in row["cards"]]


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


def read(row: dict) -> dict:
    """The Backlog's read, as ``backlog_for`` composes it: the folder rows, the tracker
    join, then -- where the clone's tags are known -- the carry."""
    cards = open_cards(row)
    into = "" if row["tags"] is None else release_carry_into(cards, row["files"], plan_cards(row), row["tags"])
    rows = backlog_rows(cards, row["files"], "2026-02-01", into=into, plan_cards=plan_cards(row))
    joined = backlog_issues(rows, cards, tracker_issues(row), row["files"], [])
    if row["tags"] is not None:
        joined["rows"] = release_plan_carried(joined["rows"], row["files"], plan_cards(row), row["tags"])
    return joined


def groups(row: dict) -> dict[str, str]:
    """Each row of the Backlog, by card id or #<number>, and the group it is drawn in."""
    joined = read(row)
    out = {r["id"]: r["release"] for r in joined["rows"]}
    out.update({f"#{i['number']}": i["release"] for i in joined["issues"]})
    return out


class TheSharedTable(unittest.TestCase):
    def test_every_row(self):
        for row in TABLE["rows"]:
            with self.subTest(row=row["name"]):
                self.assertEqual(groups(row), row["expected"])

    def test_the_rows_are_printed_in_the_table_order(self):
        for row in TABLE["rows"]:
            with self.subTest(row=row["name"]):
                self.assertEqual([r["id"] for r in read(row)["rows"]], row["order"])

    def test_a_group_shows_the_rows_the_table_names_in_its_order(self):
        for row in TABLE["rows"]:
            for title, want in row.get("shown", {}).items():
                with self.subTest(row=row["name"], group=title):
                    got = [
                        {"id": r["id"], "rank": r["rank"], "in_play": r["in_play"]}
                        for r in read(row)["rows"]
                        if r["release"] == title
                    ]
                    self.assertEqual(got, want)

    def test_a_card_is_carried_when_releases_carries_it_and_a_release_is_in_progress(self):
        for row in TABLE["rows"]:
            with self.subTest(row=row["name"]):
                marked = {r["id"]: r["carried_from"] for r in read(row)["rows"] if r.get("carried_from")}
                want = row["carried"] if row["plan"] else {}
                self.assertEqual(marked, want)
                for r in read(row)["rows"]:
                    if r.get("carried_from"):
                        self.assertEqual(r["release"], row.get("carriedInto", row["plan"]))
                        self.assertIsNone(r["rank"])
                        self.assertEqual(
                            r["carried_line"], rituals_release_carried().replace("{tag}", r["carried_from"])
                        )
                    else:
                        self.assertEqual(r.get("carried_line", ""), "")

    def test_a_milestone_filter_matches_the_group_a_row_ends_in(self):
        for row in TABLE["rows"]:
            for milestone, ids in row.get("filtered", {}).items():
                with self.subTest(row=row["name"], milestone=milestone):
                    kept = backlog_group_filter(read(row)["rows"], milestone)
                    self.assertEqual(sorted(r["id"] for r in kept), sorted(ids))

    def test_the_mark_is_the_releases_words(self):
        self.assertEqual(rituals_release_carried().replace("{tag}", "v1.1.0"), "Carried from v1.1.0")

    def test_the_carried_are_a_block_by_plan_then_file_and_the_rest_keep_their_order(self):
        def row(cid, release, file, **kw):
            return {"id": cid, "release": release, "file": file, "rank": 1, "from_milestone": False, **kw}

        rows = [
            row("1", "v1.0.5", "b.md"),
            row("2", "v1.2.0", "a.md"),
            row("3", "v1.0.5", "a.md"),
            row("4", "v1.3.0", "c.md"),
            row("5", "v1.1.0", "z.md"),
        ]
        out = release_plan_carried(
            rows, {}, [{"release": r} for r in ("v1.0.5", "v1.1.0", "v1.2.0", "v1.3.0")], ["v1.1.0"]
        )
        # The block sits after v1.2.0's ranked rows; the carried are oldest plan first, then by file.
        self.assertEqual([r["id"] for r in out], ["2", "3", "1", "5", "4"])
        self.assertEqual([r["carried_from"] for r in out], ["", "v1.0.5", "v1.0.5", "v1.1.0", ""])

    def test_the_table_has_the_rows_the_ruling_names(self):
        names = " | ".join(r["name"] for r in TABLE["rows"])
        for word in ("no release line", "planned", "in progress", "shipped", "no release tag", "no clone", "wrapped"):
            self.assertIn(word, names)


if __name__ == "__main__":
    unittest.main()
