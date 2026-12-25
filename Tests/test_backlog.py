"""The Backlog's rows: ``backlog_rows`` and ``GET /api/backlog``.

The rule is one shared table, ``Tests/fixtures/parsers/backlog-order.json``,
which ``tkTestToolkit -Backlog`` asserts from the CLI's half too: the rows of
``backlog/`` milestone by milestone, ranked by the milestone's file, then the
cards with no milestone; rank, age, the heading's type and title, and the
filters. The tracker join is a second shared table,
``Tests/fixtures/parsers/backlog-issues.json``: each row's issue, severity,
opened day, state and release (its card's line, else the release that wraps its
issue's GitHub milestone), and the open issues no card holds. The route is a
folder read over a scratch hub with the tracker read stubbed -- and on an Azure
DevOps Space, or for an undeclared Space, it is a 404.

Run:  python3 -m pytest Tests/test_backlog.py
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
    from agent.core.parsers import backlog_card, backlog_issues, backlog_rows, backlog_wraps
except Exception as exc:  # pragma: no cover
    skip_module(f"the agent's dependencies are not installed: {exc}")

TABLE = json.loads((PKG_ROOT / "Tests/fixtures/parsers/backlog-order.json").read_text(encoding="utf-8"))
JOIN = json.loads((PKG_ROOT / "Tests/fixtures/parsers/backlog-issues.json").read_text(encoding="utf-8"))
JOIN_KEYS = ["id", "number", "url", "severity", "opened", "state", "release", "from_milestone"]
KEYS = ["rank", "id", "title", "type", "milestone", "tags", "age", "in_play"]
GH_ORG = "https://github.com/someone/product"
ADO_ORG = "https://dev.azure.com/acme"


def _case_rows(case):
    eol = "\r\n" if case["crlf"] else "\n"
    cards = [
        c
        for c in (
            backlog_card(k["file"], k["folder"], eol.join(k["lines"]), TABLE["typeNames"], TABLE["prefixes"])
            for k in case["cards"]
        )
        if c
    ]
    # Keyed <folder>/<name>, as the route reads them from releases/ and milestones/.
    files = {f"{m['folder']}/{m['file']}": eol.join(m["lines"]) for m in case["milestones"]}
    f = case["filter"]
    rows = backlog_rows(cards, files, case["today"], f["milestone"], f["tag"], f["type"])
    return [{k: r[k] for k in KEYS} for r in rows]


class TheSharedTable(unittest.TestCase):
    def test_every_case(self):
        for case in TABLE["cases"]:
            with self.subTest(case["name"]):
                self.assertEqual(_case_rows(case), case["rows"])

    def test_the_table_has_a_case_for_every_rule(self):
        names = " | ".join(c["name"] for c in TABLE["cases"])
        for shape in (
            "with a file first",
            "a card in play is a row in its ranked place",
            "a card in play the order does not list",
            "stale id",
            "not at the title's slug",
            "no Created",
            "no milestone",
            "impossible date",
            "emoji",
            "BMP symbol",
            "accented letter",
            "Sprint line",
            "filter by milestone",
            "filter by tag",
            "filter by type",
            "filters AND",
            "CRLF",
            "cards are all in play is no group",
            "an empty Space",
            "releases/ and milestones/",
        ):
            self.assertIn(shape, names)


def _join_case(case):
    eol = "\r\n" if case["crlf"] else "\n"
    cards = [
        c
        for c in (
            backlog_card(k["file"], k["folder"], eol.join(k["lines"]), JOIN["typeNames"], JOIN["prefixes"])
            for k in case["cards"]
        )
        if c
    ]
    files = {f"{m['folder']}/{m['file']}": eol.join(m["lines"]) for m in case["milestones"]}
    f = case["filter"]
    rows = backlog_rows(cards, files, case["today"], f["milestone"], f["tag"], f["type"])
    joined = backlog_issues(
        rows, cards, case["issues"], files, JOIN["severities"], f["milestone"], f["tag"], f["type"], JOIN["formerly"]
    )
    return [{k: r[k] for k in JOIN_KEYS} for r in joined["rows"]], joined["issues"]


class TheTrackerJoin(unittest.TestCase):
    def test_every_case(self):
        for case in JOIN["cases"]:
            with self.subTest(case["name"]):
                rows, issues = _join_case(case)
                self.assertEqual(rows, case["rows"])
                self.assertEqual(issues, case["openIssues"])

    def test_every_wrap(self):
        for case in JOIN["wraps"]:
            with self.subTest(case["name"]):
                self.assertEqual(backlog_wraps(case["files"]), case["expect"])

    def test_the_table_has_a_case_for_every_rule(self):
        names = " | ".join(c["name"] for c in JOIN["cases"] + JOIN["wraps"])
        for shape in (
            "a card's link joins its issue",
            "wrapping its issue's milestone",
            "its own line wins",
            "newest first",
            "a closed one and a held one left out",
            "first label",
            "no tracker read",
            "filter by tag or type",
            "filter by milestone",
            "releases/ is read before",
            "the first by name",
            "a placeholder",
            "no heading",
            "more than one milestone",
        ):
            self.assertIn(shape, names)


def _write(path: Path, lines: list[str]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes("\n".join(lines).encode("utf-8"))


class TheRoute(unittest.TestCase):
    """The route over a scratch Space: the first case of the table with rows in
    play, written to disk, read back the same."""

    def setUp(self):
        self.root = Path(tempfile.mkdtemp(prefix="p20-backlog-"))
        self.addCleanup(shutil.rmtree, self.root, True)
        case = next(c for c in TABLE["cases"] if "a card in play is a row in its ranked place" in c["name"])
        self.case = case
        self.space = self.root / "home"
        for k in case["cards"]:
            _write(self.space / k["folder"] / k["file"], k["lines"])
        for m in case["milestones"]:
            _write(self.space / m["folder"] / m["file"], m["lines"])
        # A file that is not a card is not a row.
        _write(self.space / "backlog" / "notes.md", ["# Notes"])
        app = FastAPI()
        app.include_router(backlog.api, prefix="/api")
        self.client = TestClient(app)

    def _get(self, org=GH_ORG, query="", spaces=None, tracker=None):
        self.asked: list[tuple] = []

        def read(cfg, space, refresh):
            self.asked.append((space, refresh))
            return tracker or ([], [], {"ok": True, "reason": ""})

        cfg = {
            "org": org,
            "activeSpace": "home",
            "workItemTypes": {n: {"filePrefix": p} for n, p in zip(TABLE["typeNames"], TABLE["prefixes"])},
            "spaces": spaces or [{"slug": "home", "org": org, "promptsFolder": "home"}],
        }
        with (
            mock.patch.object(backlog, "load_config", return_value=cfg),
            mock.patch.object(backlog, "resolve_dirs", return_value=(self.space / "current", self.space / "archive")),
            mock.patch.object(backlog, "org_folder", side_effect=lambda e: self.root / e["promptsFolder"]),
            # The scratch root is the hub: every hub route reads a file the same way.
            mock.patch.object(backlog, "hub_root", return_value=self.root),
            mock.patch.object(backlog, "date") as clock,
            mock.patch.object(backlog, "_tracker_read", side_effect=read),
        ):
            clock.today.return_value.isoformat.return_value = self.case["today"]
            return self.client.get(f"/api/backlog{query}")

    def test_a_github_space_serves_the_table_rows(self):
        r = self._get()
        self.assertEqual(r.status_code, 200)
        body = r.json()
        self.assertEqual(body["space"], "home")
        self.assertEqual([{k: row[k] for k in KEYS} for row in body["rows"]], self.case["rows"])
        self.assertEqual(body["count"], len(self.case["rows"]))
        self.assertTrue(all(row["file"].endswith(".prompt.md") for row in body["rows"]))

    def test_the_plan_cards_are_read_current_then_backlog_then_archive(self):
        # "The first card" of a plan breaks its ties in the order the CLI reads the folders: current/,
        # backlog/, archive/ -- not the order the route happened to build them in.
        for folder, name in (("current", "Task9001-c"), ("backlog", "Task9002-b"), ("archive", "Task9003-a")):
            _write(self.space / folder / f"{name}.prompt.md", [f"# Task {name[4:8]}: x", "", "**Release:** v1.9.0"])
        seen = {}
        real = backlog.backlog_rows

        def spy(*args, **kwargs):
            seen["plan_cards"] = args[7] if len(args) > 7 else kwargs.get("plan_cards")
            return real(*args, **kwargs)

        with mock.patch.object(backlog, "backlog_rows", side_effect=spy):
            self.assertEqual(self._get().status_code, 200)
        files = [c["file"] for c in seen["plan_cards"] if c["file"].startswith("Task900")]
        self.assertEqual(files, ["Task9001-c.prompt.md", "Task9002-b.prompt.md", "Task9003-a.prompt.md"])

    def test_a_note_and_a_log_carrying_an_id_are_not_cards_and_an_md_card_is(self):
        for folder, name in (
            ("backlog", "Task299-presenter-notes.notes.md"),
            ("current", "Task9004-run1-009f8b85.txt"),
            ("current", "Task9005-kept.md"),
        ):
            _write(self.space / folder / name, [f"# Task {name[4:8]}: x", "", "**Release:** v1.9.0"])
        seen = {}
        real = backlog.backlog_rows

        def spy(*args, **kwargs):
            seen["plan_cards"] = args[7] if len(args) > 7 else kwargs.get("plan_cards")
            return real(*args, **kwargs)

        with mock.patch.object(backlog, "backlog_rows", side_effect=spy):
            self.assertEqual(self._get().status_code, 200)
        files = {c["file"] for c in seen["plan_cards"]}
        self.assertIn("Task9005-kept.md", files)
        self.assertNotIn("Task299-presenter-notes.notes.md", files)
        self.assertNotIn("Task9004-run1-009f8b85.txt", files)

    def test_a_space_with_no_tracker_serves_them_too(self):
        r = self._get(org="")
        self.assertEqual(r.status_code, 200)
        self.assertEqual(len(r.json()["rows"]), len(self.case["rows"]))

    def test_the_filters_travel_as_query_arguments(self):
        r = self._get(query="?milestone=m2&type=bug")
        self.assertEqual([row["id"] for row in r.json()["rows"]], ["141"])
        r = self._get(query="?milestone=M2")
        self.assertEqual([row["in_play"] for row in r.json()["rows"]][:2], [True, False])
        r = self._get(query="?tag=nothing")
        self.assertEqual(r.json()["rows"], [])

    def test_an_azure_devops_space_is_a_404_naming_mywork(self):
        r = self._get(org=ADO_ORG)
        self.assertEqual(r.status_code, 404)
        self.assertIn("MyWork", r.json()["detail"])

    def test_a_named_space_reads_its_own_folder_and_its_own_tracker(self):
        spaces = [
            {"slug": "home", "org": ADO_ORG, "promptsFolder": "elsewhere"},
            {"slug": "product", "org": GH_ORG, "promptsFolder": "home"},
        ]
        r = self._get(org=ADO_ORG, query="?space=product", spaces=spaces)
        self.assertEqual(r.status_code, 200)
        self.assertEqual(r.json()["space"], "product")
        self.assertEqual(len(r.json()["rows"]), len(self.case["rows"]))
        spaces[1]["org"] = ADO_ORG
        self.assertEqual(self._get(org=GH_ORG, query="?space=product", spaces=spaces).status_code, 404)

    def test_order_files_are_read_from_releases_and_the_older_milestones(self):
        # The case with a file in each folder, written to disk: the route reads both,
        # and the title's file in releases/ wins over the same title's in milestones/.
        case = next(c for c in TABLE["cases"] if c["name"].startswith("releases/ and milestones/"))
        for name in ("current", "backlog", "releases", "milestones"):
            shutil.rmtree(self.space / name, ignore_errors=True)
        for k in case["cards"]:
            _write(self.space / k["folder"] / k["file"], k["lines"])
        for m in case["milestones"]:
            _write(self.space / m["folder"] / m["file"], m["lines"])
        r = self._get()
        self.assertEqual(r.status_code, 200)
        self.assertEqual([{k: row[k] for k in KEYS} for row in r.json()["rows"]], case["rows"])

    def test_an_undeclared_space_is_a_404_naming_it(self):
        r = self._get(query="?space=nowhere")
        self.assertEqual(r.status_code, 404)
        self.assertIn("nowhere", r.json()["detail"])

    def test_a_space_with_no_folders_has_no_rows(self):
        shutil.rmtree(self.space)
        r = self._get()
        self.assertEqual(r.status_code, 200)
        self.assertEqual(
            r.json(),
            {
                "space": "home",
                "count": 0,
                "rows": [],
                "issues": [],
                "severities": [],
                "tracker": {"ok": True, "reason": ""},
                "releases": {},
                "releases_reason": "",
            },
        )
        # The keys in the order Backlog -AsJson prints them (Test-Backlog.ps1 holds the CLI's),
        # then releases: the group line's state words, which only the page draws.
        self.assertEqual(
            list(r.json()),
            ["space", "count", "rows", "issues", "severities", "tracker", "releases", "releases_reason"],
        )

    def test_the_tracker_join_is_served(self):
        # An issue the in-play card's link names, and one no card holds.
        card = next(k for k in self.case["cards"] if k["folder"] == "current")
        url = "https://github.com/someone/product/issues/5"
        lines = [line for line in card["lines"] if line]
        _write(self.space / card["folder"] / card["file"], [*lines, f"**ADO Link:** {url}", ""])
        issues = [
            {
                "number": 5,
                "title": "Five",
                "state": "OPEN",
                "labels": [{"name": "sev1"}],
                "milestone": None,
                "createdAt": "2026-10-01T00:00:00Z",
                "url": url,
            },
            {
                "number": 6,
                "title": "Six",
                "state": "OPEN",
                "labels": [],
                "milestone": None,
                "createdAt": "2026-10-02T00:00:00Z",
                "url": url[:-1] + "6",
            },
        ]
        r = self._get(tracker=(issues, ["sev1"], {"ok": True, "reason": ""}))
        body = r.json()
        joined = next(row for row in body["rows"] if row["id"] == card["file"].split("-")[0].removeprefix("Task"))
        self.assertEqual((joined["number"], joined["severity"], joined["opened"]), (5, "sev1", "2026-10-01"))
        self.assertEqual(joined["state"], "Active")
        self.assertEqual([i["number"] for i in body["issues"]], [6])
        self.assertEqual(body["severities"], ["sev1"])
        self.assertEqual(body["tracker"], {"ok": True, "reason": ""})

    def test_a_tracker_that_did_not_answer_keeps_the_rows(self):
        r = self._get(tracker=([], [], {"ok": False, "reason": "gh is not installed."}))
        self.assertEqual(r.status_code, 200)
        self.assertEqual(len(r.json()["rows"]), len(self.case["rows"]))
        self.assertEqual(r.json()["issues"], [])
        self.assertEqual(r.json()["tracker"], {"ok": False, "reason": "gh is not installed."})

    def test_refresh_reads_the_tracker_again_for_the_space_asked(self):
        self._get(query="?refresh=1")
        self.assertEqual(self.asked, [("", True)])
        spaces = [
            {"slug": "home", "org": GH_ORG, "promptsFolder": "home"},
            {"slug": "product", "org": GH_ORG, "promptsFolder": "home"},
        ]
        self._get(query="?space=product", spaces=spaces)
        self.assertEqual(self.asked, [("product", False)])

    def test_reading_writes_nothing(self):
        before = {p: p.read_bytes() for p in self.space.rglob("*") if p.is_file()}
        self._get()
        self._get(query="?milestone=M2")
        after = {p: p.read_bytes() for p in self.space.rglob("*") if p.is_file()}
        self.assertEqual(before, after)


class TheTrackerRead(unittest.TestCase):
    """``_tracker_read``: the ceremonies' kept read, with opened days, the bodies dropped."""

    def test_it_asks_the_kept_read_and_drops_the_bodies(self):
        from agent.solitaire import standup
        from agent.solitaire import tracker as ritual_tracker

        rows = [{"number": 1, "body": "long", "createdAt": "2026-10-01T00:00:00Z"}]
        with (
            mock.patch.object(
                ritual_tracker, "read_tracker", return_value=([], rows, {"ok": True, "reason": ""})
            ) as read,
            mock.patch.object(standup, "ceremonies", return_value={"triage": {"severities": ["sev1", "sev2"]}}),
        ):
            issues, severities, state = backlog._tracker_read({"org": GH_ORG, "status": "active"}, "", True)
        self.assertEqual(issues, [{"number": 1, "createdAt": "2026-10-01T00:00:00Z"}])
        self.assertEqual(severities, ["sev1", "sev2"])
        self.assertTrue(state["ok"])
        kwargs = read.call_args.kwargs
        self.assertEqual((kwargs["state"], kwargs["body"], kwargs["refresh"]), ("open", True, True))


if __name__ == "__main__":
    unittest.main()
