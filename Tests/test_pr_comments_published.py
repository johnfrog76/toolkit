"""A review comment's ``Published:`` line, as the agent serves it.

GetPRComments writes ISO 8601 in UTC, ending in Z. Cards written before that carry
the moment as PowerShell formatted a ``[datetime]`` -- ``MM/dd/yyyy HH:mm:ss``,
US order, UTC -- and the page printed "NaN years ago" for every one. The agent
reads both shapes and serves one ISO string; anything else is served as None.

The table is shared: Tests/fixtures/pr-comments/published-dates.json, asserted
here, by ``tkTestToolkit -PRComments`` (the writer) and by the web suite
(``web/src/utility/dates.test.ts``, the relative age).

Run directly:  python3 Tests/test_pr_comments_published.py
Under pytest:  python3 -m pytest Tests/
"""

import json
import sys
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT))
sys.path.insert(0, str(Path(__file__).resolve().parent))  # Tests/, for _skipguard

from _skipguard import skip_module  # noqa: E402

try:
    from agent.ado.pr_comments import _parse_pr_comments, published_iso
    from agent.core.consts import token_pr_review_heading
except ImportError as exc:  # pragma: no cover - the agent's deps are not installed
    skip_module(f"agent dependencies not installed: {exc}")

TABLE_PATH = REPO_ROOT / "Tests" / "fixtures" / "pr-comments" / "published-dates.json"
TABLE = json.loads(TABLE_PATH.read_text(encoding="utf-8"))


def _card(line: str, newline: str = "\n") -> str:
    return newline.join(
        [
            f"{token_pr_review_heading()} (PR 34)",
            "",
            "### Comment 1 (Thread 77)",
            "Line: `src/a.ts` L4",
            "Reviewer/Bot: reviewer-a",
            line,
            "Status: active",
            "Comment: Rename this.",
            "Code suggestion: (none)",
            "",
        ]
    )


class PublishedDateTable(unittest.TestCase):
    def test_the_table_has_every_shape(self):
        shapes = {row["shape"] for row in TABLE["rows"]}
        self.assertEqual(shapes, {"iso", "legacy", "unreadable"})

    def test_each_line_is_served_as_the_table_says(self):
        for row in TABLE["rows"]:
            with self.subTest(row["name"]):
                value = row["line"][len("Published:") :]
                self.assertEqual(published_iso(value), row["served"])

    def test_the_card_parser_serves_the_same(self):
        for row in TABLE["rows"]:
            for newline in ("\n", "\r\n"):
                with self.subTest(row["name"], newline=repr(newline)):
                    _, _, comments = _parse_pr_comments(_card(row["line"], newline))
                    self.assertEqual(len(comments), 1)
                    self.assertEqual(comments[0]["published_date"], row["served"])
                    self.assertEqual(comments[0]["status"], "active")

    def test_a_comment_with_no_published_line_has_no_date(self):
        card = _card("").replace("\n\nStatus:", "\nStatus:")
        _, _, comments = _parse_pr_comments(card)
        self.assertIsNone(comments[0]["published_date"])

    def test_what_is_served_reads_back_as_itself(self):
        for row in TABLE["rows"]:
            if row["served"]:
                with self.subTest(row["name"]):
                    self.assertEqual(published_iso(row["served"]), row["served"])


if __name__ == "__main__":
    unittest.main()
