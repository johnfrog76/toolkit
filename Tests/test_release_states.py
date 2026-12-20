"""A release title's state: ``release_states`` and the Backlog's ``releases``.

The rule is one shared table, ``Tests/fixtures/parsers/release-states.json``,
which ``tkTestToolkit -Releases`` asserts from the CLI's half
(``Get-P20ReleaseStates``): shipped for a tag the clone has, in progress for the
next release, planned for a plan after it, and no state otherwise. The agent
reads no card hashes, so the one row where the CLI's git read answers
differently carries the agent's answer and says why.

The Backlog serves the states as ``releases``, from the clone's local tags --
three local git reads, none fetching: the configured checkout's two, then
``git for-each-ref`` -- and an empty map where there is no clone to read.

Run:  python3 -m pytest Tests/test_release_states.py
"""

import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

PKG_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(PKG_ROOT))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from _skipguard import skip_module  # noqa: E402

try:
    from fastapi import FastAPI
    from fastapi.testclient import TestClient

    from agent.ado import backlog
    from agent.core.checkout import SpaceCheckout
    from agent.core.consts import rituals_release_states
    from agent.core.parsers import release_states, release_version
except Exception as exc:  # pragma: no cover
    skip_module(f"the agent's dependencies are not installed: {exc}")

TABLE = json.loads((PKG_ROOT / "Tests/fixtures/parsers/release-states.json").read_text(encoding="utf-8"))
GH_ORG = "https://github.com/someone/product"


class TheSharedTable(unittest.TestCase):
    def test_every_row(self):
        for row in TABLE["rows"]:
            with self.subTest(row=row["name"]):
                lines = [c.get("release", "") for c in row["cards"]]
                got = release_states(row["titles"], row["files"], lines, row["tags"])
                self.assertEqual(got, row.get("agentExpected", row["expected"]))

    def test_the_words_are_the_contracts(self):
        words = set(rituals_release_states())
        for row in TABLE["rows"]:
            for answer in (row["expected"], row.get("agentExpected", {})):
                self.assertLessEqual(set(answer.values()), words, row["name"])

    def test_the_table_has_a_row_for_every_state_and_the_stated_difference(self):
        seen = {s for row in TABLE["rows"] for s in row["expected"].values()}
        self.assertEqual(seen, set(rituals_release_states()))
        self.assertTrue(any(row["expected"] == {} for row in TABLE["rows"]))
        differ = [row for row in TABLE["rows"] if "agentExpected" in row]
        self.assertTrue(differ)
        self.assertTrue(all(row["why"] for row in differ))

    def test_a_version_sorts_by_number_not_by_name(self):
        self.assertLess(release_version("v1.9.0"), release_version("v1.10.0"))
        self.assertIsNone(release_version("v1.2.0-rc.1"))
        self.assertIsNone(release_version("v2147483648.0.0"))
        self.assertEqual(release_version("v2147483647.0.0"), (2147483647, 0, 0))


def _write(path: Path, lines: list[str]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


class TheTagRead(unittest.TestCase):
    """``_release_tags``: past the checkout's own two reads, one ``for-each-ref``, or None."""

    CFG = {"org": GH_ORG, "activeSpace": "home", "spaces": [{"slug": "home", "org": GH_ORG}]}

    def test_a_ready_checkout_gives_its_tags_from_one_for_each_ref(self):
        calls: list[list[str]] = []

        def read(args, cwd):
            calls.append(list(args))
            return "v1.0.0\nv1.1.0-rc.1\n\n"

        ready = SpaceCheckout(space="home", root="/clone", ready=True)
        with (
            mock.patch.object(backlog, "space_checkout", return_value=ready) as found,
            mock.patch.object(backlog, "git_read", side_effect=read),
        ):
            tags = backlog._release_tags(self.CFG, "")
        self.assertEqual(tags, ["v1.0.0", "v1.1.0-rc.1"])
        self.assertEqual(found.call_args.args[:2], ("home", "someone/product"))
        self.assertEqual(len(calls), 1)
        self.assertEqual(calls[0][0], "for-each-ref")

    def test_no_checkout_or_a_failed_read_is_none(self):
        with mock.patch.object(backlog, "space_checkout", return_value=SpaceCheckout(space="home")):
            self.assertIsNone(backlog._release_tags(self.CFG, ""))
        ready = SpaceCheckout(space="home", root="/clone", ready=True)
        with (
            mock.patch.object(backlog, "space_checkout", return_value=ready),
            mock.patch.object(backlog, "git_read", return_value=None),
        ):
            self.assertIsNone(backlog._release_tags(self.CFG, ""))

    def test_a_space_that_names_no_single_github_repository_is_none(self):
        with mock.patch.object(backlog, "space_checkout") as found:
            self.assertIsNone(backlog._release_tags({**self.CFG, "org": ""}, ""))
            self.assertIsNone(backlog._release_tags({**self.CFG, "org": "https://github.com/someone"}, ""))
        found.assert_not_called()


class TheRoute(unittest.TestCase):
    """``releases`` on GET /api/backlog, over a scratch Space."""

    def setUp(self):
        self.root = Path(tempfile.mkdtemp(prefix="p20-release-states-"))
        self.addCleanup(shutil.rmtree, self.root, True)
        self.space = self.root / "home"
        _write(self.space / "backlog" / "141-first.prompt.md", ["# Bug 141: first", "", "**Release:** v1.1.0"])
        _write(self.space / "backlog" / "142-second.prompt.md", ["# Bug 142: second", "", "**Release:** v1.3.0"])
        _write(self.space / "backlog" / "143-third.prompt.md", ["# Bug 143: third", "", "**Release:** v1.0.0"])
        # Done and archived: its release line still names a plan, as Releases reads it.
        _write(self.space / "archive" / "140-done.prompt.md", ["# Bug 140: done", "", "**Release:** v1.2.0"])
        app = FastAPI()
        app.include_router(backlog.api, prefix="/api")
        self.client = TestClient(app)

    def _get(self, tags, query=""):
        cfg = {"org": GH_ORG, "activeSpace": "home", "spaces": [{"slug": "home", "org": GH_ORG}]}
        with (
            mock.patch.object(backlog, "load_config", return_value=cfg),
            mock.patch.object(backlog, "resolve_dirs", return_value=(self.space / "current", self.space / "archive")),
            mock.patch.object(backlog, "hub_root", return_value=self.root),
            mock.patch.object(backlog, "_tracker_read", return_value=([], [], {"ok": True, "reason": ""})),
            mock.patch.object(backlog, "_release_tags", return_value=tags),
        ):
            return self.client.get("/api/backlog" + query)

    def test_each_group_title_carries_its_state(self):
        r = self._get(["v1.0.0", "v1.1.0"])
        self.assertEqual(r.status_code, 200)
        # v1.2.0 is the next release by an archived card's line, so v1.3.0 is planned; the cards
        # of the two tagged releases are carried into v1.2.0, so no group is left to say shipped.
        self.assertEqual(r.json()["releases"], {"v1.2.0": "inProgress", "v1.3.0": "planned"})
        by_id = {row["id"]: row for row in r.json()["rows"]}
        self.assertEqual(by_id["141"]["release"], "v1.2.0")
        self.assertEqual(by_id["141"]["carried_from"], "v1.1.0")
        self.assertEqual(by_id["141"]["carried_line"], "Carried from v1.1.0")
        self.assertEqual(by_id["143"]["carried_from"], "v1.0.0")
        self.assertEqual(by_id["142"]["release"], "v1.3.0")
        self.assertEqual(by_id["142"]["carried_from"], "")

    def test_the_milestone_filter_follows_the_group_a_card_ends_in(self):
        ids = lambda r: sorted(row["id"] for row in r.json()["rows"])  # noqa: E731
        # 141 (v1.1.0) and 143 (v1.0.0) are carried into v1.2.0, where no card's own line names it.
        self.assertEqual(ids(self._get(["v1.0.0", "v1.1.0"], "?milestone=V1.2.0")), ["141", "143"])
        self.assertEqual(ids(self._get(["v1.0.0", "v1.1.0"], "?milestone=v1.1.0")), [])
        self.assertEqual(ids(self._get(["v1.0.0", "v1.1.0"], "?milestone=v1.3.0")), ["142"])
        self.assertEqual(self._get(["v1.0.0", "v1.1.0"], "?milestone=v1.2.0").json()["count"], 2)
        # With no tag known nothing is carried, so a card answers to its own line.
        self.assertEqual(ids(self._get(None, "?milestone=v1.1.0")), ["141"])

    def test_no_clone_to_read_is_no_state_at_all(self):
        r = self._get(None)
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.json()["releases"], {})
        self.assertEqual(len(r.json()["rows"]), 3)
        # No tag is known, so no card is carried: each stays in the release its line names.
        self.assertEqual({row["release"] for row in r.json()["rows"]}, {"v1.0.0", "v1.1.0", "v1.3.0"})


if __name__ == "__main__":
    unittest.main()
