"""My Pull Requests carries what "Needs you" is worked out from.

``az repos pr list`` already answers every reviewer and their vote, so ``/prs``
keeps them from the same row -- no second ``az`` call -- and names the signed-in
user's own vote, matched on the identity the list was asked for. Open threads
come from the cards that fetched the pull request's review comments, and a pull
request whose comments were never fetched carries ``None``, not ``0``. The rule
itself is the web's (web/src/modules/ado/needsYou.ts, pinned by a table there).

``subprocess.run`` is stubbed inside ``accounting.py`` and the card read is a
fixed table, so a signed-in machine or a real hub cannot pass a failing case.

Run directly:  python3 Tests/test_prs_votes.py
Under pytest:  python3 -m pytest Tests/
"""

import json
import sys
import tempfile
import time
import unittest
from pathlib import Path
from unittest import mock

PKG_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(PKG_ROOT))
sys.path.insert(0, str(Path(__file__).resolve().parent))  # Tests/, for _skipguard

from _skipguard import skip_module  # noqa: E402

try:
    from fastapi.testclient import TestClient

    from agent.ado import accounting, pr_comments
    from agent.app import app
    from agent.core import env as env_route
    from agent.core import identity, tier
except Exception as e:  # pragma: no cover - environment without the deps
    skip_module(f"cannot import the app ({type(e).__name__}: {e})")

client = TestClient(app)

ORG = "https://dev.azure.com/example"
EMAIL = "Someone@Example.com"
CFG = {
    "org": ORG,
    "status": "active",
    "activeSpace": "demo",
    "email": EMAIL,
    "branchUser": "",
    "projects": [{"name": "Demo", "repo": "WebApp", "hasRepo": True}],
    "spaces": [{"slug": "demo", "name": "Demo", "status": "active"}],
}


def _pr(pr_id, reviewers, **over):
    return {
        **over,
        "pullRequestId": pr_id,
        "title": f"PR {pr_id}",
        "sourceRefName": "refs/heads/a",
        "targetRefName": "refs/heads/main",
        "creationDate": "2026-12-01T00:00:00Z",
        "reviewers": reviewers,
    }


AUTHORED = [
    _pr(1, [{"displayName": "Reviewer One", "uniqueName": "one@example.com", "vote": -5}]),
    _pr(2, []),
]
for _row in AUTHORED:  # the creator filter's own rows say who "me" is: no extra read for the id
    _row["createdBy"] = {"id": "11111111-1111-1111-1111-111111111111"}
REVIEWING = [
    _pr(3, [{"displayName": "Me", "uniqueName": "someone@example.com", "vote": 0}]),
    _pr(4, [{"displayName": "Me", "uniqueName": "SOMEONE@example.com", "vote": 10}]),
    _pr(5, [{"displayName": "[Demo]\\Team", "uniqueName": "vstfs:///Classification/TeamProject/x", "vote": 0}]),
    _pr(6, [{"displayName": "Me", "uniqueName": "someone@example.com", "vote": 0, "hasDeclined": True}]),
    _pr(7, [{"displayName": "Me", "uniqueName": "someone@example.com", "vote": 0}], isDraft=True),
]


class PrsVotes(unittest.TestCase):
    def setUp(self):
        self.calls = []

        def run(cmd, **kw):
            self.calls.append(cmd)
            rows = AUTHORED if "--creator" in cmd else REVIEWING
            return mock.Mock(returncode=0, stdout=json.dumps(rows), stderr="")

        self.patches = [
            mock.patch.object(accounting, "load_config", lambda: CFG),
            mock.patch.object(env_route, "load_config", lambda: CFG),
            mock.patch.object(identity, "load_config", lambda: CFG),
            mock.patch.object(tier, "hub_root", lambda: PKG_ROOT),
            mock.patch.object(tier, "shutil", mock.Mock(which=lambda _n: "/usr/bin/git")),
            mock.patch.object(tier, "_probe_ado", lambda _org: True),
            mock.patch.object(accounting.subprocess, "run", run),
            mock.patch.object(accounting, "open_threads_by_pr", lambda: {1: 0, 2: 3}),
        ]
        for p in self.patches:
            p.start()
        identity.identity_cache_clear()
        tier.probe_cache_clear()
        body = client.get("/api/prs").json()
        self.by_id = {p["pull_request_id"]: p for p in body["prs"]}

    def tearDown(self):
        for p in self.patches:
            p.stop()
        identity.identity_cache_clear()
        tier.probe_cache_clear()

    def test_reviewers_and_votes_come_from_the_same_read(self):
        self.assertEqual(
            self.by_id[1]["reviewers"],
            [{"name": "Reviewer One", "unique_name": "one@example.com", "vote": -5, "has_declined": False}],
        )
        self.assertEqual(len(self.calls), 2, "one creator read and one reviewer read, nothing more")

    def test_my_vote_is_the_identitys_ignoring_case(self):
        self.assertEqual(self.by_id[3]["my_vote"], 0)
        self.assertEqual(self.by_id[4]["my_vote"], 10)

    def test_a_declined_review_and_a_draft_come_from_the_same_row(self):
        self.assertTrue(self.by_id[6]["my_declined"])
        self.assertTrue(self.by_id[6]["reviewers"][0]["has_declined"])
        self.assertFalse(self.by_id[3]["my_declined"])
        self.assertTrue(self.by_id[7]["is_draft"])
        self.assertFalse(self.by_id[3]["is_draft"])

    def test_not_listed_by_name_is_no_vote_of_mine(self):
        self.assertIsNone(self.by_id[5]["my_vote"])
        self.assertIsNone(self.by_id[1]["my_vote"])

    def test_open_threads_are_the_fetched_cards_and_none_when_never_fetched(self):
        self.assertEqual(self.by_id[1]["open_threads"], 0)
        self.assertEqual(self.by_id[2]["open_threads"], 3)
        self.assertIsNone(self.by_id[3]["open_threads"])


ME_ID = "11111111-1111-1111-1111-111111111111"
IDENTITY_TABLE = json.loads((PKG_ROOT / "Tests" / "fixtures" / "ado-identity" / "table.json").read_text("utf-8"))


class FindMyReviewer(unittest.TestCase):
    """Which reviewer is the signed-in user: by identity id, the name where an id is missing."""

    def test_the_table(self):
        for row in IDENTITY_TABLE["rows"]:
            with self.subTest(row["name"]):
                found = accounting.find_my_reviewer(row["reviewers"], row["email"], row["my_id"])
                self.assertEqual(row["reviewers"][found]["vote"] if found is not None else None, row["expect_vote"])


class PrsMatchedById(unittest.TestCase):
    """The panel's own read: a reviewer under another unique name is still you."""

    def _prs(self, authored, reviewing, connection_id=""):
        calls = []

        def run(cmd, **kw):
            calls.append(cmd)
            if "invoke" in cmd:
                return mock.Mock(returncode=0 if connection_id else 1, stdout=connection_id + "\n", stderr="")
            rows = authored if "--creator" in cmd else reviewing
            return mock.Mock(returncode=0, stdout=json.dumps(rows), stderr="")

        cfg = {**CFG, "email": "pat@example.com"}
        patches = [
            mock.patch.object(accounting, "load_config", lambda: cfg),
            mock.patch.object(env_route, "load_config", lambda: cfg),
            mock.patch.object(identity, "load_config", lambda: cfg),
            mock.patch.object(tier, "hub_root", lambda: PKG_ROOT),
            mock.patch.object(tier, "shutil", mock.Mock(which=lambda _n: "/usr/bin/git")),
            mock.patch.object(tier, "_probe_ado", lambda _org: True),
            mock.patch.object(accounting.subprocess, "run", run),
            mock.patch.object(accounting, "open_threads_by_pr", dict),
        ]
        for p in patches:
            p.start()
        self.addCleanup(lambda: [p.stop() for p in patches])
        identity.identity_cache_clear()
        tier.probe_cache_clear()
        self.addCleanup(identity.identity_cache_clear)
        self.addCleanup(tier.probe_cache_clear)
        body = client.get("/api/prs").json()
        return {p["pull_request_id"]: p for p in body["prs"]}, calls

    def test_another_unique_name_with_my_id_is_my_vote(self):
        reviewing = [_pr(3, [{"id": ME_ID, "displayName": "Pat", "uniqueName": "CONTOSO\\pat", "vote": 10}])]
        by_id, calls = self._prs([], reviewing, connection_id=ME_ID)
        self.assertEqual(by_id[3]["my_vote"], 10)
        self.assertEqual(sum("invoke" in c for c in calls), 1, "the id is read once")

    def test_my_id_comes_from_a_pull_request_of_mine_with_no_extra_read(self):
        authored = [_pr(1, [], createdBy={"id": ME_ID})]
        reviewing = [_pr(3, [{"id": ME_ID.upper(), "displayName": "Pat", "uniqueName": "CONTOSO\\pat", "vote": 5}])]
        by_id, calls = self._prs(authored, reviewing)
        self.assertEqual(by_id[3]["my_vote"], 5)
        self.assertFalse(any("invoke" in c for c in calls))

    def test_the_read_is_pinned_to_the_preview_api_version(self):
        reviewing = [_pr(3, [{"id": ME_ID, "displayName": "Pat", "uniqueName": "pat@example.com", "vote": 0}])]
        _, calls = self._prs([], reviewing, connection_id=ME_ID)
        invoke = next(c for c in calls if "invoke" in c)
        self.assertEqual(invoke[invoke.index("--api-version") + 1], "5.0-preview")

    def test_a_refused_read_is_held_for_the_session_and_logs_one_warn(self):
        reviewing = [_pr(3, [{"id": ME_ID, "displayName": "Pat", "uniqueName": "pat@example.com", "vote": 10}])]
        with mock.patch.object(identity.log_writer, "write_log") as log:
            by_id, calls = self._prs([], reviewing)  # the read exits 1
            self.assertEqual(by_id[3]["my_vote"], 10, "the name match stands")
            before = sum("invoke" in c for c in calls)
            with mock.patch.object(identity, "time") as clock:
                clock.monotonic.return_value = time.monotonic() + 10_000  # far past the TTL
                self.assertEqual(identity.resolve_identity_id(ORG), "")
            warns = [c for c in log.call_args_list if c.args[0] == "WARN" and "connection data" in c.args[2]]
        self.assertEqual(before, 1)
        self.assertEqual(len(warns), 1, "one WARN, not one per page")

    def test_no_id_to_be_had_keeps_the_name_match(self):
        reviewing = [
            _pr(3, [{"id": ME_ID, "displayName": "Pat", "uniqueName": "CONTOSO\\pat", "vote": 10}]),
            _pr(4, [{"id": ME_ID, "displayName": "Pat", "uniqueName": "pat@example.com", "vote": 10}]),
        ]
        by_id, _ = self._prs([], reviewing)
        self.assertIsNone(by_id[3]["my_vote"], "no id on my side, and the names differ")
        self.assertEqual(by_id[4]["my_vote"], 10)


CARD = """# Bug 141: something

PR URL: https://dev.azure.com/example/Demo/_git/WebApp/pullrequest/{pr}

## PR Review Comments (PR {pr})

### Comment 1 (Thread 11)
Reviewer/Bot: Someone
Comment: one
Decision: {d1}
Reply: {r1}

### Comment 2 (Thread 12)
Reviewer/Bot: Someone
Comment: two
Decision: take
Reply: done
"""


class OpenThreadsByPr(unittest.TestCase):
    """The card read: the same parse and open rule as /pr-comments."""

    def test_the_table(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            cur = root / "current"
            cur.mkdir()
            (cur / "141-open.prompt.md").write_text(
                CARD.format(pr=39, d1="take / reject / modify", r1=""), encoding="utf-8"
            )
            (cur / "142-resolved.prompt.md").write_text(CARD.format(pr=40, d1="take", r1="done"), encoding="utf-8")
            (cur / "143-no-comments.prompt.md").write_text(
                "# Bug 143\n\nPR URL: https://dev.azure.com/example/Demo/_git/WebApp/pullrequest/41\n",
                encoding="utf-8",
            )
            with (
                mock.patch.object(pr_comments, "resolve_dirs", lambda: (cur, root / "archive")),
                mock.patch.object(pr_comments, "hub_root", lambda: root),
            ):
                counts = pr_comments.open_threads_by_pr()
        self.assertEqual(counts, {39: 1, 40: 0})

    def test_a_card_that_cannot_be_read_is_skipped_and_reads_as_never_fetched(self):
        """The two OSErrors a read can meet -- a card that vanished after the
        listing (FileNotFoundError) and one the file system refuses
        (PermissionError) -- are skipped: its pull request has no key, and the
        others still count. Bytes that are not UTF-8 never raise (errors="replace")."""
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            cur = root / "current"
            cur.mkdir()
            good = cur / "141-open.prompt.md"
            good.write_text(CARD.format(pr=39, d1="take / reject / modify", r1=""), encoding="utf-8")
            gone = cur / "142-gone.prompt.md"
            bad = cur / "143-unreadable.prompt.md"
            bad.write_text(CARD.format(pr=41, d1="take / reject / modify", r1=""), encoding="utf-8")
            real_read = Path.read_text

            def read_text(self, *a, **kw):
                if self.name == bad.name:
                    raise PermissionError(13, "Permission denied", str(self))
                return real_read(self, *a, **kw)

            with (
                mock.patch.object(pr_comments, "resolve_dirs", lambda: (cur, root / "archive")),
                mock.patch.object(pr_comments, "hub_root", lambda: root),
                # The listing names a card that is gone by the time it is read.
                mock.patch.object(pr_comments, "hub_files", lambda *_a, **_k: [good, gone, bad]),
                mock.patch.object(Path, "read_text", read_text),
            ):
                counts = pr_comments.open_threads_by_pr()
        self.assertEqual(counts, {39: 1})


if __name__ == "__main__":
    unittest.main()
