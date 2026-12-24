"""The Spaces card's ledger (docs/modules/studio.md, "The routes").

Every GitHub Space's row facts in ONE read: one aliased ``gh api graphql`` call
for every repository (issue counts, open issues' labels and milestones, recently
closed issues, visibility), one ``gh run list`` per repository in parallel, all
kept on disk per Space for the visibility cache's 600 s. What is pinned here:

- the GraphQL call count does not grow with the number of Spaces (one per
  ``LEDGER_CHUNK`` repositories), and no tier probe is made on the way;
- a second read inside the TTL -- a second mount, or an agent restart -- makes
  no gh call at all; Refresh, an expired entry or a changed address does;
- a Space whose read did not fully answer is not kept;
- the report counts what ``accounting._github_issue_report`` counts, from the
  same issues;
- no argv puts a query in a URL;
- a design repository's live ``design/`` and ``spec/`` ride the same alias, and
  are counted by the Design tab's own grouping: designs in flight, specs, and
  files with no ``id:`` -- no ``design/``, no counts.

No network: ``subprocess.run`` is stubbed and answers like gh.

Run:  python3 -m pytest Tests/test_ledger.py
"""

import json
import re
import subprocess
import sys
import tempfile
import time
import unittest
from datetime import UTC, datetime, timedelta
from pathlib import Path
from unittest import mock

PKG_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(PKG_ROOT))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from _skipguard import skip_module  # noqa: E402

try:
    from fastapi.testclient import TestClient

    from agent.ado import accounting, design
    from agent.app import app
    from agent.core import disk_cache
    from agent.core.consts import studio_ledger_route
    from agent.studio import ledger
except Exception as exc:  # pragma: no cover - environment without the deps
    skip_module(f"cannot import the app ({type(exc).__name__}: {exc})")

NOW = datetime.now(UTC)
THIS_WEEK = (NOW - timedelta(days=2)).strftime("%Y-%m-%dT%H:%M:%SZ")
LONG_AGO = "2000-01-01T00:00:00Z"

# One backlog, every shape the report distinguishes: severities, a kind from
# either label, an issue with BOTH kind labels (the first one counts), two
# milestones that tie (the newest-created first keeps its place), closed this
# week and long ago, and an open issue with nothing on it.
ISSUES = [
    {"state": "OPEN", "labels": ["bug", "sev1"], "milestone": "M2", "closedAt": None},
    {"state": "OPEN", "labels": ["enhancement"], "milestone": "M1", "closedAt": None},
    {"state": "OPEN", "labels": ["p2", "enhancement", "bug"], "milestone": "M1", "closedAt": None},
    {"state": "OPEN", "labels": ["p1"], "milestone": "M2", "closedAt": None},
    {"state": "OPEN", "labels": [], "milestone": None, "closedAt": None},
    {"state": "CLOSED", "labels": ["bug"], "milestone": "M1", "closedAt": THIS_WEEK},
    {"state": "CLOSED", "labels": [], "milestone": None, "closedAt": LONG_AGO},
]


def gh_issue_list_rows(issues):
    """The rows ``gh issue list --json state,labels,milestone,closedAt`` gives."""
    return [
        {
            "state": i["state"],
            "labels": [{"name": n} for n in i["labels"]],
            "milestone": {"title": i["milestone"]} if i["milestone"] else None,
            "closedAt": i["closedAt"],
        }
        for i in issues
    ]


def repo_node(issues, visibility="PUBLIC", open_total=None, has_next=False, has_issues=True, url=""):
    """One alias's answer to the ledger query, from the same issues."""
    opened = [i for i in issues if i["state"] == "OPEN"]
    closed = [i for i in issues if i["state"] == "CLOSED"]
    return {
        "visibility": visibility,
        "hasIssuesEnabled": has_issues,
        "url": url,
        "open": {"totalCount": len(opened) if open_total is None else open_total},
        "closed": {"totalCount": len(closed)},
        "openRows": {
            "pageInfo": {"hasNextPage": has_next, "endCursor": "CUR1" if has_next else None},
            "nodes": [
                {
                    "labels": {"nodes": [{"name": n} for n in i["labels"]]},
                    "milestone": {"title": i["milestone"]} if i["milestone"] else None,
                }
                for i in opened
            ],
        },
        "recentRows": {
            "pageInfo": {"hasNextPage": False, "endCursor": None},
            "nodes": [{"closedAt": i["closedAt"], "updatedAt": i["closedAt"]} for i in closed],
        },
    }


RUNS = [
    {
        "displayTitle": "ci",
        "workflowName": "CI",
        "status": "completed",
        "conclusion": "success",
        "headBranch": "main",
        "updatedAt": "2026-10-20T10:00:00Z",
        "url": "u",
    }
]


def space(slug, repo=None, status="active", org=None):
    return {"slug": slug, "org": org or f"https://github.com/johnfrog76/{repo or slug}", "status": status}


class FakeGh:
    """``subprocess.run`` as gh answers it. ``nodes`` holds each repository's
    alias answer (a missing one is NOT_FOUND); ``down`` makes every call fail
    the way a signed-out gh does."""

    def __init__(self, nodes=None, down=False, page=None):
        self.nodes = nodes or {}
        self.down = down
        self.page = page
        self.calls: list[list[str]] = []
        self.queries: list[str] = []

    def kinds(self):
        return [" ".join(c[1:3]) for c in self.calls]

    def __call__(self, argv, **_kw):
        argv = list(argv)
        self.calls.append(argv)
        if self.down:
            return subprocess.CompletedProcess(argv, 1, stdout="", stderr="gh: To get started, run gh auth login")
        if argv[:3] == ["gh", "run", "list"]:
            return subprocess.CompletedProcess(argv, 0, stdout=json.dumps(RUNS), stderr="")
        if argv[:3] == ["gh", "api", "graphql"]:
            qfile = next(a.split("@", 1)[1] for a in argv if a.startswith("query=@"))
            query = Path(qfile).read_text(encoding="utf-8")
            self.queries.append(query)
            fields = dict(a.split("=", 1) for a in argv[argv.index("graphql") + 1 :] if "=" in a)
            if "page:" in query:
                return subprocess.CompletedProcess(argv, 0, stdout=json.dumps(self.page), stderr="")
            data, errors = {}, []
            for key in sorted(k for k in fields if re.fullmatch(r"o\d+", k)):
                i = key[1:]
                repo = f"{fields[key]}/{fields['n' + i]}"
                if repo in self.nodes:
                    data[f"r{i}"] = self.nodes[repo]
                else:
                    data[f"r{i}"] = None
                    errors.append(
                        {
                            "type": "NOT_FOUND",
                            "path": [f"r{i}"],
                            "message": f"Could not resolve to a Repository with the name '{repo}'.",
                        }
                    )
            out = {"data": data, **({"errors": errors} if errors else {})}
            return subprocess.CompletedProcess(argv, 1 if errors else 0, stdout=json.dumps(out), stderr="")
        return subprocess.CompletedProcess(argv, 0, stdout="johnfrog76", stderr="")


class LedgerCase(unittest.TestCase):
    def setUp(self):
        self.hub = tempfile.mkdtemp()
        accounting.visibility_cache_clear()
        ledger._written.clear()
        patches = [
            mock.patch.object(ledger, "hub_root", return_value=Path(self.hub)),
            mock.patch.object(ledger.shutil, "which", return_value="/usr/bin/git"),
            mock.patch.object(ledger.log_writer, "write_log"),
            mock.patch.object(accounting.log_writer, "write_log"),
        ]
        for p in patches:
            p.start()
            self.addCleanup(p.stop)

    def read(self, cfg, gh, refresh=False, tier=1):
        with (
            mock.patch.object(accounting.subprocess, "run", side_effect=gh),
            mock.patch.object(accounting, "_resolve_tier", return_value=(tier, tier == 1)) as probe,
        ):
            out = ledger.read_ledger(cfg, refresh=refresh)
        self.probe = probe
        return out

    @staticmethod
    def cfg(*spaces):
        return {"spaces": list(spaces)}


class TheCallCount(LedgerCase):
    def test_one_graphql_call_whatever_the_number_of_spaces(self):
        for n in (1, 3, 8):
            with self.subTest(spaces=n):
                spaces = [space(f"p{i}") for i in range(n)]
                gh = FakeGh({f"johnfrog76/p{i}": repo_node(ISSUES) for i in range(n)})
                out = self.read(self.cfg(*spaces), gh, refresh=True)
                self.assertEqual(gh.kinds().count("api graphql"), 1)
                self.assertEqual(gh.kinds().count("run list"), n)
                self.assertEqual(len(gh.calls), n + 1)
                self.assertEqual(set(out.spaces), {f"p{i}" for i in range(n)})

    def test_past_the_chunk_one_more_call_per_chunk(self):
        n = ledger.LEDGER_CHUNK + 5
        spaces = [space(f"p{i}") for i in range(n)]
        gh = FakeGh({f"johnfrog76/p{i}": repo_node(ISSUES) for i in range(n)})
        out = self.read(self.cfg(*spaces), gh)
        self.assertEqual(gh.kinds().count("api graphql"), 2)
        self.assertEqual(out.spaces["p24"].report.open, 5)

    def test_no_tier_probe_is_made_when_the_call_answers(self):
        gh = FakeGh({"johnfrog76/toolkit": repo_node(ISSUES)})
        self.read(self.cfg(space("toolkit")), gh)
        self.probe.assert_not_called()
        self.assertNotIn("api users/johnfrog76", gh.kinds())

    def test_two_spaces_on_one_repository_ask_it_once(self):
        gh = FakeGh({"johnfrog76/toolkit": repo_node(ISSUES)})
        out = self.read(self.cfg(space("a", "toolkit"), space("b", "toolkit")), gh)
        self.assertEqual(len(gh.queries), 1)
        self.assertEqual(gh.queries[0].count("repository("), 1)
        self.assertEqual(out.spaces["a"].report, out.spaces["b"].report)

    def test_a_backlog_past_a_page_reads_its_next_page_and_counts_it(self):
        extra = [{"state": "OPEN", "labels": ["p1"], "milestone": None, "closedAt": None}]
        page = {
            "data": {
                "repository": {
                    "page": {
                        "pageInfo": {"hasNextPage": False, "endCursor": None},
                        "nodes": [{"labels": {"nodes": [{"name": "p1"}]}, "milestone": None}],
                    }
                }
            }
        }
        gh = FakeGh({"johnfrog76/big": repo_node(ISSUES, open_total=6, has_next=True)}, page=page)
        out = self.read(self.cfg(space("big")), gh)
        self.assertEqual(gh.kinds().count("api graphql"), 2)
        page_argv = gh.calls[[i for i, k in enumerate(gh.kinds()) if k == "api graphql"][1]]
        self.assertIn("after=CUR1", page_argv)
        self.assertEqual(out.spaces["big"].report.sev["p1"], 2 + len(extra))


class TheDiskCache(LedgerCase):
    def setUp(self):
        super().setUp()
        self.spaces = self.cfg(space("toolkit"), space("deck", "connected-deck"))
        self.nodes = {"johnfrog76/toolkit": repo_node(ISSUES), "johnfrog76/connected-deck": repo_node([])}

    def test_a_second_read_inside_the_ttl_asks_nothing(self):
        first = self.read(self.spaces, FakeGh(self.nodes))
        gh = FakeGh(self.nodes)
        second = self.read(self.spaces, gh)
        self.assertEqual(gh.calls, [])
        self.assertEqual(second, first)

    def test_an_agent_restart_reads_the_disk(self):
        self.read(self.spaces, FakeGh(self.nodes))
        accounting.visibility_cache_clear()  # nothing held in memory survives a restart
        gh = FakeGh(self.nodes)
        out = self.read(self.spaces, gh)
        self.assertEqual(gh.calls, [])
        self.assertEqual(out.spaces["toolkit"].report.open, 5)
        self.assertTrue(disk_cache.get_json(ledger.LEDGER_DIR, "toolkit.json"))

    def test_refresh_asks_again(self):
        self.read(self.spaces, FakeGh(self.nodes))
        gh = FakeGh(self.nodes)
        self.read(self.spaces, gh, refresh=True)
        self.assertEqual(gh.kinds().count("api graphql"), 1)

    def test_past_the_ttl_asks_again(self):
        self.read(self.spaces, FakeGh(self.nodes))
        gh = FakeGh(self.nodes)
        later = time.time() + ledger.LEDGER_TTL_SECONDS + 1
        with mock.patch.object(ledger.time, "time", return_value=later):
            self.read(self.spaces, gh)
        self.assertEqual(gh.kinds().count("api graphql"), 1)

    def test_the_ttl_is_the_visibility_caches(self):
        self.assertEqual(ledger.LEDGER_TTL_SECONDS, accounting.VISIBILITY_TTL_SECONDS)
        self.assertGreaterEqual(ledger.LEDGER_TTL_SECONDS, 600)

    def test_only_the_space_that_changed_is_read_again(self):
        self.read(self.spaces, FakeGh(self.nodes))
        moved = self.cfg(space("toolkit"), space("deck", "deck-two"))
        gh = FakeGh({**self.nodes, "johnfrog76/deck-two": repo_node([])})
        self.read(moved, gh)
        self.assertEqual(len(gh.queries), 1)
        self.assertIn("n0=deck-two", gh.calls[0])
        self.assertEqual(gh.kinds().count("run list"), 1)

    def test_a_removed_spaces_file_is_dropped_on_the_next_write_and_a_present_one_stays(self):
        self.read(self.spaces, FakeGh(self.nodes))
        self.assertIsNotNone(disk_cache.get_json(ledger.LEDGER_DIR, "deck.json"))
        only_toolkit = self.cfg(space("toolkit"))
        self.read(only_toolkit, FakeGh(self.nodes))  # all warm: no write, nothing dropped yet
        self.assertIsNotNone(disk_cache.get_json(ledger.LEDGER_DIR, "deck.json"))
        self.read(only_toolkit, FakeGh(self.nodes), refresh=True)  # a write
        self.assertIsNone(disk_cache.get_json(ledger.LEDGER_DIR, "deck.json"))
        self.assertIsNotNone(disk_cache.get_json(ledger.LEDGER_DIR, "toolkit.json"))

    def test_a_read_that_did_not_answer_is_not_kept(self):
        gh = FakeGh({"johnfrog76/toolkit": repo_node(ISSUES)})  # connected-deck: not found
        out = self.read(self.spaces, gh)
        self.assertIn("connected-deck", out.spaces["deck"].report.reason)
        self.assertIn(accounting.REPO_UNREADABLE, out.spaces["deck"].report.reason)
        self.assertIsNone(disk_cache.get_json(ledger.LEDGER_DIR, "deck.json"))
        again = FakeGh(self.nodes)
        self.read(self.spaces, again)
        self.assertEqual(len(again.queries), 1)
        self.assertIn("n0=connected-deck", again.calls[0])


class TheTier(LedgerCase):
    def test_local_and_archived_spaces_are_unsupported_and_ask_nothing(self):
        gh = FakeGh()
        out = self.read(self.cfg(space("demo", status="local"), space("old", status="archive")), gh)
        self.assertEqual(gh.calls, [])
        for slug in ("demo", "old"):
            self.assertFalse(out.spaces[slug].report.supported)
            self.assertFalse(out.spaces[slug].deploys.supported)

    def test_only_github_spaces_have_a_row(self):
        cfg = self.cfg(space("toolkit"), {"slug": "acme", "org": "https://dev.azure.com/acme", "status": "active"})
        out = self.read(cfg, FakeGh({"johnfrog76/toolkit": repo_node(ISSUES)}))
        self.assertEqual(set(out.spaces), {"toolkit"})

    def test_no_hub_is_below_tier_1(self):
        with mock.patch.object(ledger, "hub_root", return_value=Path(self.hub) / "nowhere"):
            gh = FakeGh()
            out = self.read(self.cfg(space("toolkit")), gh)
        self.assertEqual(gh.calls, [])
        self.assertFalse(out.spaces["toolkit"].report.supported)

    def test_a_signed_out_gh_reads_not_connected_as_before(self):
        gh = FakeGh(down=True)
        out = self.read(self.cfg(space("toolkit")), gh, tier=2)
        self.probe.assert_called_once()
        self.assertFalse(out.spaces["toolkit"].report.supported)
        self.assertEqual(gh.kinds(), ["api graphql"])

    def test_a_call_that_failed_with_the_tracker_there_says_why(self):
        gh = FakeGh(down=True)
        out = self.read(self.cfg(space("toolkit")), gh, tier=1)
        rep = out.spaces["toolkit"].report
        self.assertTrue(rep.supported)
        self.assertIn("johnfrog76/toolkit", rep.reason)
        self.assertIn("gh auth login", rep.reason)
        self.assertIsNone(disk_cache.get_json(ledger.LEDGER_DIR, "toolkit.json"))


class TheReport(LedgerCase):
    def test_it_counts_what_the_pane_report_counts_from_the_same_issues(self):
        def old_gh(argv, **_kw):
            return subprocess.CompletedProcess(argv, 0, stdout=json.dumps(gh_issue_list_rows(ISSUES)), stderr="")

        with mock.patch.object(accounting.subprocess, "run", side_effect=old_gh):
            old = accounting._github_issue_report("https://github.com/johnfrog76/toolkit", [])
        new = ledger.issue_report(["johnfrog76/toolkit"], {"johnfrog76/toolkit": repo_node(ISSUES)}, {})
        self.assertEqual(new.model_dump(), old.model_dump())
        self.assertEqual((new.open, new.closed, new.closed_recent), (5, 2, 1))
        self.assertEqual(new.sev, {"p1": 2, "p2": 1})
        self.assertEqual(new.kind, {"bug": 1, "feat": 2})
        self.assertEqual([m.title for m in new.milestones], ["M2", "M1"])

    def test_the_report_carries_the_ceremonys_severities_in_its_order_from_both_builders(self):
        names = ["p2", "p1", "p3"]
        rows = [
            {"state": "OPEN", "labels": ["p3"], "milestone": None, "closedAt": None},
            {"state": "OPEN", "labels": ["p1"], "milestone": None, "closedAt": None},
        ]

        def old_gh(argv, **_kw):
            return subprocess.CompletedProcess(argv, 0, stdout=json.dumps(gh_issue_list_rows(rows)), stderr="")

        with (
            mock.patch.object(accounting, "triage_severities", return_value=names),
            mock.patch.object(ledger, "triage_severities", return_value=names),
        ):
            with mock.patch.object(accounting.subprocess, "run", side_effect=old_gh):
                old = accounting._github_issue_report("https://github.com/johnfrog76/toolkit", [])
            new = ledger.issue_report(["johnfrog76/toolkit"], {"johnfrog76/toolkit": repo_node(rows)}, {})
        self.assertEqual(new.severities, names)
        self.assertEqual(old.severities, names)
        self.assertEqual(new.model_dump(), old.model_dump())
        self.assertEqual(new.sev, {"p3": 1, "p1": 1})

    def test_the_deploys_are_the_pane_deploys(self):
        gh = FakeGh({"johnfrog76/toolkit": repo_node(ISSUES)})
        out = self.read(self.cfg(space("toolkit")), gh)
        runs = out.spaces["toolkit"].deploys.runs
        self.assertEqual((runs[0].repo, runs[0].title, runs[0].conclusion), ("toolkit", "CI", "success"))


class TheSharedCounting(unittest.TestCase):
    """``accounting.tally_open_issue`` and its two companions: the one rule the pane
    report and the ledger both count an issue by."""

    SEVS = ["sev1", "sev2", "sev3"]

    def tally(self, labels, milestone=""):
        rep = accounting.IssueReport()
        mil: dict[str, int] = {}
        accounting.tally_open_issue(rep, mil, labels, milestone, self.SEVS)
        return rep, mil

    def test_one_row_per_distinction(self):
        table = [
            ("a severity label", ["sev1"], "", {"sev1": 1}, {}, {}),
            ("a severity of odd case", ["SEV2"], "", {"sev2": 1}, {}, {}),
            ("two severities", ["sev1", "sev3"], "", {"sev1": 1, "sev3": 1}, {}, {}),
            ("no severity", ["docs"], "", {}, {}, {}),
            ("a bug label", ["bug"], "", {}, {"bug": 1}, {}),
            ("a feature label", ["enhancement"], "", {}, {"feat": 1}, {}),
            ("a milestone", [], "M1", {}, {}, {"M1": 1}),
            ("no milestone", [], "", {}, {}, {}),
            ("everything on it", ["SEV2", "enhancement"], "M2", {"sev2": 1}, {"feat": 1}, {"M2": 1}),
        ]
        for name, labels, milestone, sev, kind, mil in table:
            with self.subTest(name):
                rep, got = self.tally(labels, milestone)
                self.assertEqual((rep.sev, rep.kind, got), (sev, kind, mil))

    def test_an_earlier_spelling_counts_as_the_configured_priority(self):
        sevs, former = ["p1", "p2", "p3", "p4"], {"p1": "sev1", "p2": "sev2", "p3": "sev3", "p4": "sev4"}
        table = [
            ("the earlier spelling", ["sev2"], {"p2": 1}),
            ("the earlier spelling in odd case", ["SEV3"], {"p3": 1}),
            ("the configured name", ["p1"], {"p1": 1}),
            ("both spellings of the one priority", ["sev2", "p2"], {"p2": 1}),
            ("no map: the earlier spelling is no priority", ["sev2"], {}),
        ]
        for name, labels, want in table:
            with self.subTest(name):
                rep = accounting.IssueReport()
                mapping = None if name.startswith("no map") else former
                accounting.tally_open_issue(rep, {}, labels, "", sevs, mapping)
                self.assertEqual(rep.sev, want)

    def test_counts_add_up_across_issues(self):
        rep = accounting.IssueReport()
        mil: dict[str, int] = {}
        for labels, milestone in [(["sev1"], "M1"), (["sev1"], "M2"), ([], "M1")]:
            accounting.tally_open_issue(rep, mil, labels, milestone, self.SEVS)
        self.assertEqual((rep.sev, mil), ({"sev1": 2}, {"M1": 2, "M2": 1}))

    def test_closed_within_reads_a_timestamp_at_or_after_the_cutoff(self):
        since = NOW - timedelta(days=7)
        self.assertTrue(accounting.closed_within(THIS_WEEK, since))
        self.assertTrue(accounting.closed_within(since.isoformat(), since))  # exactly at the cutoff
        self.assertFalse(accounting.closed_within((since - timedelta(seconds=1)).isoformat(), since))
        self.assertFalse(accounting.closed_within(LONG_AGO, since))
        self.assertFalse(accounting.closed_within("", since))
        self.assertFalse(accounting.closed_within(None, since))
        self.assertFalse(accounting.closed_within("not a date", since))

    def test_finish_orders_milestones_and_states_the_reason_only_when_nothing_counted(self):
        rep = accounting.IssueReport()
        accounting.finish_issue_report(rep, {"a": 1, "b": 3}, ["why"])
        self.assertEqual([m.title for m in rep.milestones], ["b", "a"])
        self.assertEqual(rep.reason, "why")
        rep = accounting.IssueReport(open=1)
        accounting.finish_issue_report(rep, {}, ["why"])
        self.assertIsNone(rep.reason)


class TheVisibility(LedgerCase):
    def test_the_answer_is_the_contracts_word_and_seeds_the_visibility_cache(self):
        gh = FakeGh({"johnfrog76/toolkit": repo_node([], "PUBLIC"), "johnfrog76/katie-site": repo_node([], "PRIVATE")})
        out = self.read(self.cfg(space("toolkit"), space("katie-site")), gh)
        self.assertEqual(out.spaces["toolkit"].visibility.visibility, "public")
        self.assertEqual(out.spaces["katie-site"].visibility.visibility, "private")
        later = FakeGh()
        with mock.patch.object(accounting.subprocess, "run", side_effect=later):
            self.assertEqual(accounting._gh_repo_visibility("johnfrog76/toolkit"), "public")
        self.assertEqual(later.calls, [])

    def test_a_repository_gh_cannot_read_is_unknown_and_not_held(self):
        out = self.read(self.cfg(space("ghost")), FakeGh())
        self.assertEqual(out.spaces["ghost"].visibility.visibility, "unknown")
        self.assertNotIn("johnfrog76/ghost", accounting._visibility_cache)


class TheRepoRecord(LedgerCase):
    """One cached record per repository -- visibility, has_issues, url -- that
    the Spaces card and the Docs tab both read."""

    URL = "https://github.com/johnfrog76/toolkit"

    def test_the_ledger_holds_has_issues_and_the_url_beside_the_visibility(self):
        gh = FakeGh(
            {
                "johnfrog76/toolkit": repo_node([], "PUBLIC", url=self.URL),
                "johnfrog76/katie-site": repo_node([], "PRIVATE", has_issues=False, url="https://github.com/x/k"),
            }
        )
        self.read(self.cfg(space("toolkit"), space("katie-site")), gh)
        self.assertEqual(
            accounting.cached_repo_record("johnfrog76/toolkit"),
            {"visibility": "public", "has_issues": True, "url": self.URL},
        )
        self.assertFalse(accounting.cached_repo_record("johnfrog76/katie-site")["has_issues"])
        later = FakeGh()
        with mock.patch.object(accounting.subprocess, "run", side_effect=later):
            self.assertEqual(accounting.gh_repo_record("johnfrog76/toolkit")["url"], self.URL)
        self.assertEqual(later.calls, [])

    def test_an_agent_restart_seeds_the_record_again_from_the_disk(self):
        gh = FakeGh({"johnfrog76/toolkit": repo_node([], url=self.URL)})
        self.read(self.cfg(space("toolkit")), gh)
        accounting.visibility_cache_clear()
        self.assertIsNone(accounting.cached_repo_record("johnfrog76/toolkit"))
        again = FakeGh()
        self.read(self.cfg(space("toolkit")), again)
        self.assertEqual(again.calls, [])
        self.assertEqual(accounting.cached_repo_record("johnfrog76/toolkit")["url"], self.URL)

    def test_a_record_seeded_from_disk_keeps_the_age_it_was_read_at(self):
        record = accounting.repo_record("public", True, self.URL)
        accounting.remember_repo_record("o/old", record, age=accounting.VISIBILITY_TTL_SECONDS - 1)
        self.assertIsNotNone(accounting.cached_repo_record("o/old"))
        accounting.remember_repo_record("o/stale", record, age=accounting.VISIBILITY_TTL_SECONDS + 1)
        self.assertIsNone(accounting.cached_repo_record("o/stale"))

    def test_the_rest_read_fills_the_same_record(self):
        def rest(argv, **_kw):
            body = {"visibility": "private", "has_issues": False, "html_url": "https://github.com/o/r"}
            return subprocess.CompletedProcess(argv, 0, stdout=json.dumps(body), stderr="")

        with mock.patch.object(accounting.subprocess, "run", side_effect=rest) as run:
            self.assertEqual(accounting._gh_repo_visibility("o/r"), "private")
            self.assertEqual(
                accounting.gh_repo_record("o/r"),
                {"visibility": "private", "has_issues": False, "url": "https://github.com/o/r"},
            )
        self.assertEqual(run.call_count, 1)

    def test_an_unknown_visibility_is_answered_and_never_held(self):
        def silent(argv, **_kw):
            return subprocess.CompletedProcess(argv, 1, stdout="", stderr="HTTP 404")

        with mock.patch.object(accounting.subprocess, "run", side_effect=silent):
            rec = accounting.gh_repo_record("o/none")
        self.assertEqual(rec, {"visibility": "unknown", "has_issues": None, "url": ""})
        self.assertIsNone(accounting.cached_repo_record("o/none"))


# -- The designs -------------------------------------------------------------------

ID_A = "0a1b2c3d-4e5f-4a6b-8c7d-9e0f1a2b3c4d"
ID_B = "1b2c3d4e-5f6a-4b7c-9d8e-0f1a2b3c4d5e"
ID_C = "2c3d4e5f-6a7b-4c8d-ae9f-1a2b3c4d5e6f"


def design_text(doc_id, title):
    head = f"---\nid: {doc_id}\n---\n\n" if doc_id else ""
    return f"{head}# {title}\n\nBody.\n"


# Three designs in flight: A with its spec (Spec), B and C notes alone (Design);
# one note with no id; and the README, which is not a design.
LIVE = {
    "design": {
        "a.md": design_text(ID_A, "A"),
        "b.md": design_text(ID_B, "B"),
        "c.md": design_text(ID_C, "C"),
        "loose.md": design_text("", "Loose"),
        "README.md": "# The folder\n",
    },
    "spec": {"a.spec.md": design_text(ID_A, "A spec")},
}


def tree(files, null_text=()):
    return {
        "entries": [
            {"name": n, "type": "blob", "oid": f"{i:040x}", "object": {"text": None if n in null_text else t}}
            for i, (n, t) in enumerate(files.items())
        ]
        + [{"name": "archive", "type": "tree", "oid": "f" * 40, "object": {}}]
    }


def design_node(folders, null_text=()):
    """A repo alias's answer with its live design folders, ``lf0`` design/ and
    ``lf1`` spec/ (a folder not in ``folders`` is null, as GitHub answers it)."""
    node = repo_node(ISSUES)
    for i, folder in enumerate(("design", "spec")):
        node[f"lf{i}"] = tree(folders[folder], null_text) if folder in folders else None
    return node


class TheDesignCounts(LedgerCase):
    def test_a_space_with_design_notes_and_specs_counts_both(self):
        gh = FakeGh({"johnfrog76/toolkit": design_node(LIVE)})
        out = self.read(self.cfg(space("toolkit")), gh)
        got = out.spaces["toolkit"].design
        self.assertEqual((got.in_flight, got.specs, got.not_stamped), (3, 1, 1))

    def test_the_design_folders_ride_the_one_call(self):
        gh = FakeGh({"johnfrog76/toolkit": design_node(LIVE), "johnfrog76/deck": design_node(LIVE)})
        self.read(self.cfg(space("toolkit"), space("deck")), gh)
        self.assertEqual(gh.kinds().count("api graphql"), 1)
        self.assertEqual(len(gh.calls), 3)
        query = gh.queries[0]
        self.assertIn("fragment ledgerDesign on Repository", query)
        self.assertEqual(query.count("...ledgerDesign"), 2)
        self.assertIn("lf0=HEAD:design", gh.calls[0])
        self.assertIn("lf1=HEAD:spec", gh.calls[0])
        self.assertNotIn("archive", query)

    def test_the_counts_match_the_design_tab_over_the_same_files(self):
        from test_design import FakeRepo

        design.clear_cache()
        with mock.patch.object(design.subprocess, "run", side_effect=FakeRepo(LIVE)):
            tab = design.list_design("johnfrog76/toolkit")
        gh = FakeGh({"johnfrog76/toolkit": design_node(LIVE)})
        got = self.read(self.cfg(space("toolkit")), gh).spaces["toolkit"].design
        states = [d.state for d in tab.designs]
        self.assertEqual(got.in_flight, len(states))
        self.assertEqual(got.specs, states.count("Spec"))
        self.assertEqual(got.not_stamped, sum(1 for n in tab.notShown if n.reason == design.NO_ID_REASON))

    def test_no_design_folder_has_no_counts(self):
        for folders in ({}, {"spec": LIVE["spec"]}):
            with self.subTest(folders=sorted(folders)):
                gh = FakeGh({"johnfrog76/toolkit": design_node(folders)})
                out = self.read(self.cfg(space("toolkit")), gh, refresh=True)
                self.assertIsNone(out.spaces["toolkit"].design)

    def test_an_empty_design_folder_counts_zero(self):
        gh = FakeGh({"johnfrog76/toolkit": design_node({"design": {}})})
        got = self.read(self.cfg(space("toolkit")), gh).spaces["toolkit"].design
        self.assertEqual((got.in_flight, got.specs, got.not_stamped), (0, 0, 0))

    def test_an_unstamped_file_is_counted_as_not_stamped(self):
        gh = FakeGh({"johnfrog76/toolkit": design_node({"design": {"x.md": "# X\n", "y.md": "# Y\n"}})})
        got = self.read(self.cfg(space("toolkit")), gh).spaces["toolkit"].design
        self.assertEqual((got.in_flight, got.specs, got.not_stamped), (0, 0, 2))

    def test_a_blob_github_would_not_inline_is_left_out_never_called_unstamped(self):
        gh = FakeGh({"johnfrog76/toolkit": design_node(LIVE, null_text=("b.md", "loose.md"))})
        got = self.read(self.cfg(space("toolkit")), gh).spaces["toolkit"].design
        self.assertEqual((got.in_flight, got.specs, got.not_stamped), (2, 1, 0))
        self.assertEqual(gh.kinds().count("api graphql"), 1)

    def test_an_owner_grained_address_has_no_counts(self):
        owner = {
            "slug": "fleet",
            "org": "https://github.com/johnfrog76",
            "status": "active",
            "projects": [{"repo": "toolkit"}],
        }
        gh = FakeGh({"johnfrog76/toolkit": design_node(LIVE)})
        out = self.read(self.cfg(owner), gh)
        self.assertIsNone(out.spaces["fleet"].design)
        self.assertNotIn("ledgerDesign", gh.queries[0])
        self.assertNotIn("$lf0", gh.queries[0])

    def test_the_counts_are_kept_with_the_row(self):
        self.read(self.cfg(space("toolkit")), FakeGh({"johnfrog76/toolkit": design_node(LIVE)}))
        gh = FakeGh()
        got = self.read(self.cfg(space("toolkit")), gh).spaces["toolkit"].design
        self.assertEqual(gh.calls, [])
        self.assertEqual((got.in_flight, got.specs, got.not_stamped), (3, 1, 1))

    def test_a_note_left_live_after_its_spec_was_archived_is_in_flight_here(self):
        # The one difference from the Design tab (docs/modules/studio.md): the
        # archive is not read, so the tab's Complete-with-a-mismatch is in flight.
        gh = FakeGh({"johnfrog76/toolkit": design_node({"design": {"a.md": design_text(ID_A, "A")}, "spec": {}})})
        got = self.read(self.cfg(space("toolkit")), gh).spaces["toolkit"].design
        self.assertEqual((got.in_flight, got.specs), (1, 0))


class TheArgv(LedgerCase):
    def test_no_argument_puts_a_query_in_a_url(self):
        page = {"data": {"repository": {"page": {"pageInfo": {"hasNextPage": False}, "nodes": []}}}}
        gh = FakeGh(
            {"johnfrog76/a": repo_node(ISSUES, open_total=6, has_next=True), "johnfrog76/b": repo_node([])},
            page=page,
        )
        self.read(self.cfg(space("a"), space("b")), gh)
        self.assertGreaterEqual(len(gh.calls), 4)
        for argv in gh.calls:
            self.assertIsNone(accounting.unsafe_for_shell(argv), argv)
        graphql = [c for c in gh.calls if c[:3] == ["gh", "api", "graphql"]]
        for argv in graphql:
            self.assertTrue(any(a.startswith("query=@") for a in argv), argv)


class TheRoute(LedgerCase):
    def test_get_answers_every_github_space_and_a_second_get_asks_nothing(self):
        cfg = self.cfg(space("toolkit"))
        client = TestClient(app)
        gh = FakeGh({"johnfrog76/toolkit": repo_node(ISSUES)})
        with (
            mock.patch.object(ledger, "load_config", return_value=cfg),
            mock.patch.object(accounting.subprocess, "run", side_effect=gh),
        ):
            first = client.get(studio_ledger_route())
            n = len(gh.calls)
            second = client.get(studio_ledger_route())
            self.assertEqual(len(gh.calls), n)
            client.get(studio_ledger_route() + "?refresh=1")
        self.assertEqual(first.status_code, 200)
        self.assertEqual(first.json(), second.json())
        self.assertEqual(first.json()["spaces"]["toolkit"]["report"]["open"], 5)
        self.assertEqual(gh.kinds().count("api graphql"), 2)


class TheIssueReportRoute(LedgerCase):
    """``GET /api/issue-report``: the pane's report, from the ledger's entry for the
    Space, with no ``gh`` call of its own (WEC7)."""

    def get(self, cfg, gh, path):
        with (
            mock.patch.object(accounting, "load_config", return_value=cfg),
            mock.patch.object(accounting.subprocess, "run", side_effect=gh),
            mock.patch.object(accounting, "_resolve_tier", return_value=(1, True)) as probe,
        ):
            res = TestClient(app).get(path)
        self.probe = probe
        return res

    def test_a_one_space_read_leaves_every_other_spaces_file_alone(self):
        # The prune of a removed Space's file needs EVERY declared Space; a one-Space
        # read handed only its own Space would drop the rest. It prunes nothing.
        cfg = self.cfg(space("toolkit"), space("other"))
        gh = FakeGh({"johnfrog76/toolkit": repo_node(ISSUES), "johnfrog76/other": repo_node(ISSUES)})
        self.read(cfg, gh)
        self.assertIsNotNone(disk_cache.get_json(ledger.LEDGER_DIR, "other.json"))
        self.get(cfg, gh, "/api/issue-report?space=toolkit&refresh=1")  # a write, of toolkit alone
        self.assertIsNotNone(disk_cache.get_json(ledger.LEDGER_DIR, "other.json"))
        self.assertIsNotNone(disk_cache.get_json(ledger.LEDGER_DIR, "toolkit.json"))

    def test_a_warm_entry_answers_with_no_gh_call_at_all(self):
        cfg = self.cfg(space("toolkit"))
        gh = FakeGh({"johnfrog76/toolkit": repo_node(ISSUES)})
        foyer = self.read(cfg, gh)
        gh.calls.clear()
        res = self.get(cfg, gh, "/api/issue-report?space=toolkit")
        self.assertEqual(gh.calls, [])
        self.probe.assert_not_called()
        self.assertEqual(res.json(), foyer.spaces["toolkit"].report.model_dump())

    def test_a_cold_entry_is_one_ledger_read_of_that_space_and_then_warm(self):
        cfg = self.cfg(space("toolkit"), space("other"))
        gh = FakeGh({"johnfrog76/toolkit": repo_node(ISSUES), "johnfrog76/other": repo_node(ISSUES)})
        first = self.get(cfg, gh, "/api/issue-report?space=toolkit")
        self.assertEqual(gh.kinds(), ["api graphql", "run list"])
        self.assertEqual(len(gh.queries), 1)
        self.assertEqual(gh.queries[0].count("repository("), 1)
        self.assertEqual(gh.calls[0].count("o0=johnfrog76"), 1)
        self.assertNotIn("o1=johnfrog76", gh.calls[0])
        self.assertEqual(first.json()["open"], 5)
        gh.calls.clear()
        second = self.get(cfg, gh, "/api/issue-report?space=toolkit")
        self.assertEqual(gh.calls, [])
        self.assertEqual(second.json(), first.json())
        # The foyer then finds that Space kept: only the other one is read.
        out = self.read(cfg, gh)
        self.assertEqual(out.spaces["toolkit"].report.model_dump(), first.json())
        self.assertEqual(gh.calls[0].count("o0=johnfrog76"), 1)
        self.assertEqual(len(gh.queries), 2)
        self.assertEqual(gh.queries[1].count("repository("), 1)

    def test_refresh_reads_past_the_kept_entry(self):
        cfg = self.cfg(space("toolkit"))
        gh = FakeGh({"johnfrog76/toolkit": repo_node(ISSUES)})
        self.get(cfg, gh, "/api/issue-report?space=toolkit")
        n = len(gh.calls)
        self.get(cfg, gh, "/api/issue-report?space=toolkit")
        self.assertEqual(len(gh.calls), n)
        self.get(cfg, gh, "/api/issue-report?space=toolkit&refresh=1")
        self.assertEqual(len(gh.calls), 2 * n)

    def test_the_report_is_the_one_the_old_route_answered_over_the_same_backlog(self):
        def old_gh(argv, **_kw):
            return subprocess.CompletedProcess(argv, 0, stdout=json.dumps(gh_issue_list_rows(ISSUES)), stderr="")

        with mock.patch.object(accounting.subprocess, "run", side_effect=old_gh):
            old = accounting._github_issue_report("https://github.com/johnfrog76/toolkit", [])
        cfg = {
            **self.cfg(space("toolkit")),
            "activeSpace": "toolkit",
            "org": space("toolkit")["org"],
            "status": "active",
        }
        gh = FakeGh({"johnfrog76/toolkit": repo_node(ISSUES)})
        res = self.get(cfg, gh, "/api/issue-report")
        self.assertEqual(res.json(), old.model_dump())

    def test_no_space_argument_is_the_active_spaces_entry(self):
        cfg = {**self.cfg(space("a"), space("b")), "activeSpace": "b", "org": space("b")["org"], "status": "active"}
        gh = FakeGh({"johnfrog76/a": repo_node(ISSUES), "johnfrog76/b": repo_node(ISSUES[:2])})
        res = self.get(cfg, gh, "/api/issue-report")
        self.assertEqual(res.json()["open"], 2)
        self.assertIsNotNone(disk_cache.get_json(ledger.LEDGER_DIR, "b.json"))
        self.assertIsNone(disk_cache.get_json(ledger.LEDGER_DIR, "a.json"))

    def test_a_verb_that_writes_an_issue_drops_the_active_spaces_entry_and_no_other_does(self):
        import asyncio

        from agent.ado import bridge

        async def ran(name, req=None):
            return None

        cfg = {**self.cfg(space("toolkit"), space("other")), "activeSpace": "toolkit"}
        gh = FakeGh({"johnfrog76/toolkit": repo_node(ISSUES), "johnfrog76/other": repo_node(ISSUES)})
        self.read(cfg, gh)
        gh.calls.clear()
        with (
            mock.patch.object(bridge, "_run_command", ran),
            mock.patch.object(bridge, "load_config", return_value=cfg),
        ):
            asyncio.run(bridge.run_command("NewPrompt", None))
            self.get(cfg, gh, "/api/issue-report?space=toolkit")
            self.assertEqual(gh.calls, [], "a verb that writes no issue leaves the kept report")
            asyncio.run(bridge.run_command("CloseItem", None))
            self.get(cfg, gh, "/api/issue-report?space=other")
            self.assertEqual(gh.calls, [], "the Space the verb was not in keeps its entry")
            self.get(cfg, gh, "/api/issue-report?space=toolkit")
        self.assertEqual(gh.kinds(), ["api graphql", "run list"])

    def test_a_local_space_is_unsupported_with_gh_not_asked(self):
        cfg = self.cfg(space("toolkit", status="local"))
        gh = FakeGh({"johnfrog76/toolkit": repo_node(ISSUES)})
        res = self.get(cfg, gh, "/api/issue-report?space=toolkit")
        self.assertEqual(res.json()["supported"], False)
        self.assertEqual(gh.calls, [])


if __name__ == "__main__":
    unittest.main()
