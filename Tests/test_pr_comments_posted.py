"""A review comment's ``Posted:`` line decides whether the agent serves it open.

``GetPRComments`` writes the line empty under ``Reply:``; ``ReplyPR`` fills it
with the day it posted. A block with the line is resolved once it has a value,
and a block without it (a card from before) reads as it always did. The table
is shared with the CLI suite (``tkTestToolkit -PRComments``), which holds the
writer to the same cases.

Run directly:  python3 Tests/test_pr_comments_posted.py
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
    from agent.ado import pr_comments
except Exception as e:  # pragma: no cover - environment without the deps
    skip_module(f"cannot import the app ({type(e).__name__}: {e})")

TABLE = json.loads((REPO_ROOT / "Tests" / "fixtures" / "pr-comments" / "posted.json").read_text(encoding="utf-8"))


def _card(lines: list[str], after: list[str] | None = None) -> str:
    return "\n".join(
        [
            "# Bug 1: a card",
            "",
            "PR URL: https://dev.azure.com/o/p/_git/r/pullrequest/9",
            "",
            "## PR Review Comments (PR 9)",
            "",
            "### Comment 1 (Thread 77)",
            *lines,
            *(after if after is not None else ["", "---", ""]),
            "",
        ]
    )


class PostedLineRule(unittest.TestCase):
    def test_every_row_of_the_shared_table(self):
        for row in TABLE["rules"]:
            with self.subTest(row["name"]):
                _, _, comments = pr_comments._parse_pr_comments(_card(row["lines"], row.get("after")))
                self.assertEqual(len(comments), 1)
                self.assertEqual(comments[0]["is_open"], row["isOpen"])

    def test_the_line_is_read_by_the_contract_token_not_a_literal(self):
        from agent.core.consts import token_posted

        self.assertEqual(token_posted(), "Posted:")

    def test_a_card_written_by_the_fetch_is_open_until_posted(self):
        """What GetPRComments writes today: the placeholder decision, empty slots."""
        lines = ["Status: active", "Comment: x", "Decision: take / reject / modify", "Reply: ", "Posted: "]
        _, _, comments = pr_comments._parse_pr_comments(_card(lines))
        self.assertTrue(comments[0]["is_open"])


if __name__ == "__main__":
    unittest.main()
