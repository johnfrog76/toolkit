"""Team Agile's GET /api/ritual/releases -- one reader, the CLI's, behind the gate.

docs/modules/solitaire-agile.md, "Releases: what shipped, read from git";
agent/solitaire/releases.py. Holds:

1. The gate: the route is the standup's router's, so it is 404 wherever Team
   Agile is off -- the switch unset, or the Space answered ``alone`` -- and no
   verb runs.
2. One reader: the route runs ``Releases -AsJson`` through the bridge's runner,
   by the function the CLI's command table names, and serves what it printed in
   the model's shape. ``?space=`` passes through as ``-Space``; an unknown Space
   is 404 before any verb runs. ``?card=`` is filtered here from the whole read
   -- a row whose id or file is exactly it, each folder kept -- until the bridge can
   tell the verb's stated refusal from a failure.
   Each release's GitHub Release, its changelog entry count and ``next``, the
   release in progress with its plan -- its tag, its cards in order with their
   states, the carried marked, and its progress -- and the version it suggests pass
   through whole, the shared tables' reads (``Tests/fixtures/rituals/releases.json``,
   which the web's tab draws, and ``suggested-version.json``'s rows) unchanged --
   and the timeline with them: each shipped release's notes and checkpoints, the
   release in progress's checkpoints and ``later``, the plans after the next
   release, and each shipped release's cards by what was planned and the GitHub
   milestones reached in it (``release-timeline.json``'s cases).
3. The failures: a missing part is the verb's own ``ok`` false and its sentence,
   served 200; a card that names nothing is 404; a verb that fails, card or no
   card, or answers no JSON, is 502; a verb not in the table 503.

The rule itself -- which hash, which tag -- is the CLI's, held by
``tkTestToolkit -Releases``; nothing here reads git.

Run:  python3 -m pytest Tests/test_ritual_releases.py
"""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from _skipguard import skip_module

try:
    from fastapi import FastAPI
    from fastapi.testclient import TestClient

    from agent.core import config
    from agent.core import consts as C
    from agent.solitaire import api as solitaire_api
except Exception as e:  # pragma: no cover - environment without the deps
    skip_module(f"cannot import the app ({type(e).__name__}: {e})")


# The plan's fields where there is no plan: what the verb prints then.
_NO_PLAN = {
    "tag": None,
    "theme": "",
    "planFile": "",
    "planLine": (
        "No plan for the next release yet: tkPlan <id> -Milestone "
        "<major>.<minor>.<patch>, with or without a leading v, starts one."
    ),
    "cards": [],
    "done": 0,
    "total": 0,
    "progressLine": "",
    "milestones": [],
    "milestonesLine": "",
    "milestonesWhy": "",
}

# What a plan card row carries when its plan wraps no GitHub milestone.
_A_CARD = {"kind": "card", "issue": None, "url": "", "sources": [], "state": None}


def _answer() -> dict:
    """What ``Releases -AsJson`` prints for a Space with one release and four cards."""
    return {
        "space": "widgets",
        "repo": "acme/widgets",
        "ok": True,
        "reason": "",
        "hint": "",
        "checkout": "/clones/widgets",
        "checkoutSource": "configured",
        "fetchedAt": "2026-11-30T09:15:00-08:00",
        "stale": "Tags are this clone's own and may be behind the remote: last fetched 2026-11-30 09:15.",
        "next": {
            "label": "v1.2.0",
            "since": "v1.1.0",
            "branch": "main",
            "behind": False,
            "commits": 12,
            "commitsLine": "12 commits since v1.1.0",
            "entries": 4,
            "entriesLine": "4 changelog entries",
            "notes": [
                {"kind": "added", "heading": "Added", "entries": ["One thing.", "Another."]},
                {"kind": "fixed", "heading": "Fixed", "entries": ["A fix."]},
                {"kind": "other", "heading": "Other", "entries": ["Written by hand."]},
            ],
            "suggested": {
                "version": "v1.2.0",
                "bump": "minor",
                "counts": {"added": 2, "changed": 0, "removed": 0, "fixed": 1},
                "line": "Suggested version: v1.2.0 (minor, from 2 added and 1 fixed entries)",
            },
            "url": "https://github.com/acme/widgets/compare/v1.1.0...main",
            "closing": "From v1.1.0 to the tip of main. The tag moves this release to Shipped.",
            "checkpoints": [],
            "tag": "v1.2.0",
            "theme": "the plan comes first",
            "planFile": "releases/v1-2-0.md",
            "planLine": "",
            "cards": [
                {
                    "id": "P4Q7",
                    "file": "P4Q7-not-yet.prompt.md",
                    "folder": "current",
                    "title": "Not yet",
                    "status": "In Progress",
                    "shippedIn": "v1.1.0",
                    "shippedLine": "Shipped in v1.1.0",
                    "carriedFrom": "v1.1.0",
                    "carriedLine": "Carried from v1.1.0",
                    **_A_CARD,
                },
                {
                    "id": "103",
                    "file": "Task103-no-commit.prompt.md",
                    "folder": "current",
                    "title": "No commit",
                    "status": "Active",
                    "shippedIn": None,
                    "shippedLine": "",
                    "carriedFrom": None,
                    "carriedLine": "",
                    **_A_CARD,
                },
            ],
            "done": 0,
            "total": 2,
            "progressLine": "0 of 2 cards done",
            "milestones": [],
            "milestonesLine": "",
            "milestonesWhy": "",
        },
        "tags": [
            {
                "tag": "v1.1.0",
                "date": "2026-11-20",
                "cards": [{"id": "K7M2", "file": "K7M2-landed.prompt.md", "folder": "archive", "title": "Landed"}],
                "url": "https://github.com/acme/widgets/releases/tag/v1.1.0",
                "entries": 3,
                "entriesLine": "3 changelog entries",
            },
            {
                "tag": "v1.0.0",
                "date": "2026-10-01",
                "cards": [],
                "url": "https://github.com/acme/widgets/releases/tag/v1.0.0",
                "entries": None,
                "entriesLine": "no CHANGELOG.md at v1.0.0",
            },
        ],
        "cards": [
            {
                "id": "K7M2",
                "file": "K7M2-landed.prompt.md",
                "title": "Landed",
                "folder": "archive",
                "state": "shipped",
                "shippedIn": "v1.1.0",
                "hash": "c84c6e3",
                "hashSource": "squash",
                "line": "Shipped in v1.1.0",
            },
            {
                "id": "P4Q7",
                "file": "P4Q7-not-yet.prompt.md",
                "title": "Not yet",
                "folder": "current",
                "state": "unreleased",
                "shippedIn": None,
                "hash": "1a2b3c4",
                "hashSource": "bullet",
                "line": "Not in a release yet",
            },
            {
                "id": "103",
                "file": "Task103-no-commit.prompt.md",
                "title": "No commit",
                "folder": "current",
                "state": "noCommit",
                "shippedIn": None,
                "hash": None,
                "hashSource": None,
                "line": "No commit",
            },
            {
                "id": "104",
                "file": "104-gone.prompt.md",
                "title": "Gone",
                "folder": "archive",
                "state": "notInClone",
                "shippedIn": None,
                "hash": None,
                "hashSource": None,
                "line": "Commits not in this clone",
            },
        ],
        "text": "Releases -- widgets\n...",
    }


class TheRoute(unittest.TestCase):
    features = {"solitaireAgile": True}
    how = "agents"

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name)
        hub = base / "hub"
        (hub / "widgets" / "current").mkdir(parents=True)
        default = base / "config.default.json"
        local = base / "config.local.json"
        default.write_text(
            json.dumps(
                {
                    "activeSpace": "widgets",
                    "features": self.features,
                    "promptsRoot": str(hub),
                    "spaces": [
                        {
                            "slug": "widgets",
                            "status": "active",
                            "promptsFolder": "widgets",
                            "org": "https://github.com/acme/widgets",
                            "howIWork": self.how,
                        },
                        {"slug": "gadgets", "status": "active", "org": "https://github.com/acme/gadgets"},
                    ],
                }
            ),
            encoding="utf-8",
        )
        local.write_text("{}", encoding="utf-8")
        self.calls: list[tuple[str, list[str]]] = []
        self.reply: dict | None = _answer()
        self.code = 0
        self.err = ""
        self.patches = [
            mock.patch.object(config, "DEFAULT_CONFIG_PATH", default),
            mock.patch.object(config, "LOCAL_CONFIG_PATH", local),
            mock.patch.dict(os.environ, {}, clear=False),
            mock.patch("agent.ado.bridge.command_map", return_value={"Releases": "Get-P20Releases"}),
            mock.patch("agent.ado.bridge.command_timeout", return_value=120),
            mock.patch("agent.ado.bridge._run", side_effect=self._run),
        ]
        for p in self.patches:
            p.start()
        for var in ("PROMPTS_ROOT", C.env_active_space(), C.env_features()):
            os.environ.pop(var, None)
        app = FastAPI()
        app.include_router(solitaire_api, prefix="/api")
        self.client = TestClient(app)
        self.path = C.rituals_releases_route()

    def tearDown(self):
        for p in reversed(self.patches):
            p.stop()
        self.tmp.cleanup()

    def _run(self, function, params, timeout, extra_env=None):
        self.calls.append((function, list(params)))
        out = ""
        reply = self.reply
        if any(p.startswith("-Card:") for p in params) and reply is not None and reply.get("ok"):
            # The verb's own -Card: an id or an exact file, never a partial name; none is its stated refusal.
            card = next(p for p in params if p.startswith("-Card:")).removeprefix("-Card:")
            named = [c for c in reply.get("cards") or [] if c.get("id") == card or c.get("file") == card]
            if not named:
                return subprocess.CompletedProcess(
                    ["pwsh"], C.bridge_refusal_exit_code(), stdout="", stderr=f"No card {card} in this Space."
                )
            reply = {**reply, "cards": named}
        if self.code == 0 and reply is not None:
            out = "WARNING: a word on the way up\n" + json.dumps(reply, indent=2)
        return subprocess.CompletedProcess(["pwsh"], self.code, stdout=out, stderr=self.err)

    def test_the_route_is_the_contract_path(self):
        self.assertEqual(self.path, "/api/ritual/releases")

    def test_one_reader_releases_asjson_through_the_bridge(self):
        res = self.client.get(self.path)
        self.assertEqual(res.status_code, 200, res.text)
        self.assertEqual(self.calls, [("Get-P20Releases", ["-AsJson"])])
        body = res.json()
        self.assertTrue(body["ok"])
        self.assertEqual([t["tag"] for t in body["tags"]], ["v1.1.0", "v1.0.0"])
        self.assertEqual(body["tags"][0]["cards"][0]["file"], "K7M2-landed.prompt.md")
        self.assertEqual(body["fetchedAt"], "2026-11-30T09:15:00-08:00")
        self.assertIn("may be behind the remote", body["stale"])

    def test_each_release_carries_its_page_and_its_notes(self):
        tags = self.client.get(self.path).json()["tags"]
        self.assertEqual(
            [(t["tag"], t["url"], t["entries"], t["entriesLine"]) for t in tags],
            [
                ("v1.1.0", "https://github.com/acme/widgets/releases/tag/v1.1.0", 3, "3 changelog entries"),
                ("v1.0.0", "https://github.com/acme/widgets/releases/tag/v1.0.0", None, "no CHANGELOG.md at v1.0.0"),
            ],
        )

    def test_the_release_in_progress_is_served_whole(self):
        self.assertEqual(self.client.get(self.path).json()["next"], _answer()["next"])

    def test_no_branch_and_no_tag_are_sentences_with_null_counts(self):
        self.reply = {
            **_answer(),
            "tags": [],
            "next": {
                "label": "Unreleased",
                "since": None,
                "branch": None,
                "behind": False,
                "commits": None,
                "commitsLine": "no local main or master branch in this clone",
                "entries": None,
                "entriesLine": "no local branch to read changelog.d/ from",
                "suggested": {
                    "version": None,
                    "bump": None,
                    "counts": None,
                    "line": "No suggested version: there is no release tag to count from.",
                },
                "url": "https://github.com/acme/widgets/commits/main",
                "closing": "From the first commit to the tip of main. The tag moves this release to Shipped.",
                "notes": [],
                "checkpoints": [],
                **_NO_PLAN,
            },
        }
        body = self.client.get(self.path).json()
        self.assertEqual(body["next"], self.reply["next"])
        self.assertEqual(body["tags"], [])

    def test_the_shared_tables_reads_are_served_unchanged(self):
        # Tests/fixtures/rituals/releases.json: the reads the web's Releases tab draws.
        fixture = Path(__file__).resolve().parent / "fixtures" / "rituals" / "releases.json"
        table = json.loads(fixture.read_text("utf-8"))
        for name, read in table["reads"].items():
            self.reply = read
            body = self.client.get(self.path).json()
            self.assertEqual(body, read, name)

    def test_the_plan_passes_through_its_cards_in_order_the_carried_marked(self):
        n = self.client.get(self.path).json()["next"]
        self.assertEqual(
            (n["tag"], n["label"], n["planFile"], n["progressLine"]),
            ("v1.2.0", "v1.2.0", "releases/v1-2-0.md", "0 of 2 cards done"),
        )
        self.assertEqual(
            [(c["id"], c["status"], c["carriedFrom"], c["carriedLine"]) for c in n["cards"]],
            [("P4Q7", "In Progress", "v1.1.0", "Carried from v1.1.0"), ("103", "Active", None, "")],
        )

    def test_the_notes_so_far_pass_through_grouped_by_kind(self):
        n = self.client.get(self.path).json()["next"]
        self.assertEqual(
            [(g["kind"], g["heading"], g["entries"]) for g in n["notes"]],
            [
                ("added", "Added", ["One thing.", "Another."]),
                ("fixed", "Fixed", ["A fix."]),
                ("other", "Other", ["Written by hand."]),
            ],
        )

    def test_the_shared_tables_planned_read_carries_its_notes_and_a_shipped_member(self):
        fixture = Path(__file__).resolve().parent / "fixtures" / "rituals" / "releases.json"
        self.reply = json.loads(fixture.read_text("utf-8"))["reads"]["planned"]
        n = self.client.get(self.path).json()["next"]
        self.assertEqual([g["heading"] for g in n["notes"]], ["Added", "Fixed"])
        self.assertEqual(
            [(c["id"], c["shippedLine"]) for c in n["cards"] if c["shippedIn"]], [("K7M2", "Shipped in v1.10.0")]
        )

    def test_the_suggested_version_passes_through_every_row_of_the_shared_table(self):
        # Tests/fixtures/rituals/suggested-version.json: one row per input the rule
        # distinguishes, each row's expect what the verb prints as next.suggested. The
        # rule is the CLI's (tkTestToolkit -Releases runs it on the same rows); the
        # route serves each unchanged, in the model's shape.
        fixture = Path(__file__).resolve().parent / "fixtures" / "rituals" / "suggested-version.json"
        rows = json.loads(fixture.read_text("utf-8"))["rows"]
        self.assertEqual(
            [r["name"] for r in rows],
            [
                "removed",
                "added",
                "fixedOnly",
                "changedOnly",
                "mixed",
                "noEntries",
                "noTag",
                "rcNewer",
                "notRead",
                "noVTag",
                "zeroAdded",
                "zeroRemoved",
                "outOfOrder",
                "maintenanceFixed",
                "maintenanceAdded",
                "maintenanceNoLineTag",
                "maintenanceNoTag",
            ],
        )
        for row in rows:
            answer = _answer()
            answer["next"]["suggested"] = row["expect"]
            self.reply = answer
            got = self.client.get(self.path).json()["next"]["suggested"]
            self.assertEqual(got, row["expect"], row["name"])
            # A suggestion names a version and its bump together, or neither.
            self.assertEqual(got["version"] is None, got["bump"] is None, row["name"])

    def test_a_plan_that_wraps_github_milestones_passes_through_every_row_of_the_shared_table(self):
        # Tests/fixtures/rituals/plan-milestones.json: one row per input the rule
        # distinguishes -- no milestone, one, two, an issue that is also a card, a card
        # whose release line and issue milestone disagree, an issue the order file
        # orders, a closed issue, the tracker unread, a title the repository lacks. The
        # rule is the CLI's (tkTestToolkit -Releases runs every row); the route serves
        # each row's plan unchanged, in the model's shape, every field kept.
        fixture = Path(__file__).resolve().parent / "fixtures" / "rituals" / "plan-milestones.json"
        rows = json.loads(fixture.read_text("utf-8"))["rows"]
        self.assertEqual(
            [r["name"] for r in rows],
            [
                "noMilestone",
                "oneMilestone",
                "twoMilestones",
                "issueIsCard",
                "disagree",
                "orderedIssue",
                "closedIssue",
                "trackerUnread",
                "missingTitle",
                "carriedWrapped",
            ],
        )
        for row in rows:
            expect = row["expect"]
            answer = _answer()
            for key in ("cards", "progressLine", "planLine", "milestones", "milestonesLine", "milestonesWhy"):
                answer["next"][key] = expect[key]
            self.reply = answer
            got = self.client.get(self.path).json()["next"]
            for key in ("cards", "progressLine", "planLine", "milestones", "milestonesLine", "milestonesWhy"):
                self.assertEqual(got[key], expect[key], f"{row['name']}: {key}")
            # An issue's row is once: no id twice in the one list.
            ids = [c["id"] for c in got["cards"]]
            self.assertEqual(len(ids), len(set(ids)), row["name"])
        # Not read: the sentence ends at its full stop, and gh's words travel apart.
        unread = next(r["expect"] for r in rows if r["name"] == "trackerUnread")
        self.assertEqual(
            (unread["milestonesLine"], unread["milestonesWhy"]),
            (
                "The GitHub milestones this plan wraps were not read, so only its cards show.",
                "gh is not installed here",
            ),
        )

    def test_the_timeline_passes_through_every_case_of_the_shared_table(self):
        # Tests/fixtures/rituals/release-timeline.json: a release with two checkpoints
        # (-rc tags) and one cut since the last release, each with the cards first
        # shipped at it that its box shipped, each in its own release's or plan's
        # box; a shipped release's notes from its CHANGELOG.md section; the plans
        # after the next release. The rule is the CLI's (tkTestToolkit -Releases
        # runs every case); the route serves each expect unchanged, in the model's shape.
        fixture = Path(__file__).resolve().parent / "fixtures" / "rituals" / "release-timeline.json"
        table = json.loads(fixture.read_text("utf-8"))
        cp = table["checkpoints"]["expect"]
        self.assertEqual(sorted(cp["releases"]), ["v1.0.0", "v1.1.0"])
        self.assertEqual([c["tag"] for c in cp["releases"]["v1.1.0"]], ["v1.1.0-rc.1", "v1.1.0-rc.2"])
        answer = _answer()
        for t in answer["tags"]:
            t["checkpoints"] = cp["releases"][t["tag"]]
        answer["next"]["checkpoints"] = cp["next"]
        self.reply = answer
        body = self.client.get(self.path).json()
        self.assertEqual({t["tag"]: t["checkpoints"] for t in body["tags"]}, cp["releases"])
        self.assertEqual(body["next"]["checkpoints"], cp["next"])
        # A checkpoint is never a release of its own: no tag row is named for one.
        self.assertEqual([t["tag"] for t in body["tags"]], ["v1.1.0", "v1.0.0"])

        rows = table["notes"]["rows"]
        self.assertEqual(
            [r["name"] for r in rows], ["groupedInTheFoldsOrder", "noHeading", "theLastSection", "noSection"]
        )
        for row in rows:
            answer = _answer()
            answer["tags"][0]["notes"] = row["expect"]
            self.reply = answer
            got = self.client.get(self.path).json()["tags"][0]["notes"]
            self.assertEqual(got, row["expect"], row["name"])

        for row in table["notes"]["fenced"]["rows"]:
            answer = _answer()
            answer["tags"][0]["notes"] = row["expect"]
            self.reply = answer
            got = self.client.get(self.path).json()["tags"][0]["notes"]
            self.assertEqual(got, row["expect"], row["name"])

        later = table["later"]["expect"]["later"]
        self.assertEqual([p["tag"] for p in later], ["v1.3.0", "v2.0.0"])
        answer = _answer()
        answer["later"] = later
        self.reply = answer
        got = self.client.get(self.path).json()["later"]
        self.assertEqual([{k: p[k] for k in want} for p, want in zip(got, later, strict=True)], later)
        # A later plan's checkpoints default to none where the verb filled none.
        self.assertEqual([p["checkpoints"] for p in got], [[], []])
        # Nothing is carried into a later plan: the carried go to the release in progress.
        self.assertEqual([c["carriedFrom"] for p in got for c in p["cards"]], [None] * 4)

        # Each checkpoint goes in its own release's or plan's box, and lists only a card
        # that box shipped: a branch v1.1.0 did not contain lists nothing at its rc.1;
        # v2.0.0-rc.1 is the later plan v2.0.0's, never the next release's.
        cases = {c["name"]: c for c in table["checkpointCases"]}
        self.assertEqual(sorted(cases), ["a branch the release did not contain", "each rc in its own box"])
        self.assertEqual(cases["a branch the release did not contain"]["expect"]["releases"]["v1.1.0"][0]["cards"], [])
        own = cases["each rc in its own box"]["expect"]
        self.assertEqual([c["tag"] for c in own["later"]["v2.0.0"]], ["v2.0.0-rc.1"])
        self.assertNotIn("v2.0.0-rc.1", [c["tag"] for c in own["next"]])
        for case in [table["checkpoints"], *table["checkpointCases"]]:
            expect = case["expect"]
            answer = _answer()
            template = answer["tags"][0]
            answer["tags"] = [{**template, "tag": tag, "checkpoints": rows} for tag, rows in expect["releases"].items()]
            answer["next"]["checkpoints"] = expect["next"]
            answer["later"] = [{**later[0], "tag": tag, "checkpoints": rows} for tag, rows in expect["later"].items()]
            self.reply = answer
            body = self.client.get(self.path).json()
            self.assertEqual({t["tag"]: t["checkpoints"] for t in body["tags"]}, expect["releases"], case["name"])
            self.assertEqual(body["next"]["checkpoints"], expect["next"], case["name"])
            self.assertEqual({p["tag"]: p["checkpoints"] for p in body["later"]}, expect["later"], case["name"])

    def test_a_shipped_releases_groups_by_tag_time_pass_through_the_shared_table(self):
        # Tests/fixtures/rituals/release-timeline.json, shippedGroupsByTime: which tags were
        # cut before a shipped release is read by time, not version (a patch tagged after a
        # later minor), with version order where tags tie or a date is unreadable. The rule
        # is the CLI's (tkTestToolkit -Releases runs every case); the route serves the
        # groups unchanged.
        fixture = Path(__file__).resolve().parent / "fixtures" / "rituals" / "release-timeline.json"
        table = json.loads(fixture.read_text("utf-8"))
        cases = {c["name"]: c for c in table["shippedGroupsByTime"]["cases"]}
        self.assertEqual(
            sorted(cases),
            [
                "a late patch lists its own cards",
                "a late patch marked maintenance keeps its own groups",
                "a patch tagged after a later minor",
                "a tag spelled with and without its v is one version",
                "a tag with no readable date falls back to version order",
                "the next patch on a minor line builds on that minor",
                "two tags cut at one moment fall back to version order",
            ],
        )
        groups = ("plannedShipped", "carried", "unplanned", "plannedLine")
        for case in cases.values():
            answer = _answer()
            template = answer["tags"][0]
            answer["tags"] = [{**template, "tag": tag, **want} for tag, want in case["expect"].items()]
            self.reply = answer
            body = self.client.get(self.path).json()
            self.assertEqual({t["tag"]: {k: t[k] for k in groups} for t in body["tags"]}, case["expect"], case["name"])
        # The release cut after the minor never shows the carry from it; cut at one moment,
        # version order stands and it does.
        late = cases["a patch tagged after a later minor"]["expect"]["v1.8.0"]["carried"]
        self.assertEqual([(c["id"], c["carriedFrom"]) for c in late], [("71", None)])
        tied = cases["two tags cut at one moment fall back to version order"]["expect"]["v1.8.0"]["carried"]
        self.assertEqual([(c["id"], c["carriedFrom"]) for c in tied], [("71", "v1.7.1")])

    def test_a_shipped_releases_groups_and_reached_milestones_pass_through_the_shared_table(self):
        # Tests/fixtures/rituals/release-timeline.json: a shipped release's cards by what
        # was planned -- planned and shipped, planned and carried forward, shipped without
        # being planned -- and the GitHub milestones reached in its window. The rule is
        # the CLI's (tkTestToolkit -Releases runs every case); the route serves each
        # release's groups and milestones unchanged, in the model's shape.
        fixture = Path(__file__).resolve().parent / "fixtures" / "rituals" / "release-timeline.json"
        table = json.loads(fixture.read_text("utf-8"))
        cases = {c["name"]: c for c in table["shippedGroups"]["cases"]}
        self.assertEqual(
            sorted(cases),
            [
                "a maintenance plan, not tagged",
                "a maintenance plan, tagged",
                "a maintenance release takes no carried card",
                "a release line in either spelling",
                "a release with no plan",
                "every planned card in no group",
                "three releases",
            ],
        )
        groups = ("plannedShipped", "carried", "unplanned", "plannedLine")
        for case in cases.values():
            answer = _answer()
            template = answer["tags"][0]
            answer["tags"] = [{**template, "tag": tag, **want} for tag, want in case["expect"].items()]
            self.reply = answer
            body = self.client.get(self.path).json()
            self.assertEqual({t["tag"]: {k: t[k] for k in groups} for t in body["tags"]}, case["expect"], case["name"])
        # The three groups of v1.1.0, as the table reads them: a card carried into it
        # keeps its mark; a card planned and closed with nothing to ship is in none.
        three = cases["three releases"]["expect"]["v1.1.0"]
        self.assertEqual([c["id"] for c in three["plannedShipped"]], ["1", "12", "4", "7"])
        self.assertEqual([c["carriedLine"] for c in three["plannedShipped"]][2], "Carried from v1.0.0")
        self.assertEqual([c["id"] for c in three["carried"]], ["3", "5"])
        self.assertEqual([c["id"] for c in three["unplanned"]], ["11", "2"])
        self.assertNotIn("6", [c["id"] for g in groups[:3] for c in three[g]])
        # A release no card was planned for has no planned groups: unplanned is its
        # cards, the one flat list, drawn with the groups' rows and no heading.
        none = cases["a release with no plan"]["expect"]["v0.1.0"]
        self.assertEqual(
            (none["plannedShipped"], none["carried"], [c["id"] for c in none["unplanned"]], none["plannedLine"]),
            (None, None, ["21"], ""),
        )
        # Cards were planned and none is in either planned group: the line says why.
        hidden = cases["every planned card in no group"]["expect"]
        self.assertEqual(
            {tag: want["plannedLine"] for tag, want in hidden.items()},
            {
                "v0.1.0": "",
                "v0.2.0": "Every card planned for v0.2.0 shipped in an earlier release.",
                "v0.3.0": "Every card planned for v0.3.0 was archived with nothing to ship.",
                "v0.4.0": "Every card planned for v0.4.0 shipped in an earlier release"
                " or was archived with nothing to ship.",
            },
        )

        reached = table["reachedMilestones"]
        for expect in (reached["expect"], reached["unread"]["expect"]):
            answer = _answer()
            template = answer["tags"][0]
            answer["tags"] = [
                {
                    **template,
                    "tag": tag,
                    "milestones": want["milestones"],
                    "milestonesLine": want["line"],
                    "milestonesWhy": want["why"],
                }
                for tag, want in expect.items()
            ]
            self.reply = answer
            body = self.client.get(self.path).json()
            self.assertEqual(
                {
                    t["tag"]: {"milestones": t["milestones"], "line": t["milestonesLine"], "why": t["milestonesWhy"]}
                    for t in body["tags"]
                },
                expect,
            )
        # Where a window ends (Set-P20TagWindowEnds, the CLI's): each case's milestones
        # pass through under the tags the rule placed them in, the lightweight tag's
        # dated heading, an annotated tag's own time and a tie included.
        ends = {c["name"]: c for c in reached["windowEnds"]["cases"]}
        self.assertEqual(
            sorted(ends),
            [
                "a commit at +02:00 ends its heading's day at 23:59:59 there",
                "a commit at +05:30 ends its heading's day at 23:59:59 there",
                "a commit at -08:00 ends its heading's day at 23:59:59 there",
                "a commit on a daylight-saving change day takes the offset it carries",
                "a fence of four backticks is not closed by three",
                "a fenced heading alone leaves the commit's time",
                "a heading dated before the commit ends at the commit",
                "a heading in the other spelling of the tag's version counts",
                "a heading inside a code fence is not read",
                "a heading whose date is not a day ends at the commit",
                "a later same-day tag with no heading has an empty window",
                "a lightweight day-end never passes the next tag's own moment",
                "a lightweight tag whose commit has no changelog ends at its commit",
                "a lightweight tag with a dated heading ends at the end of that day",
                "a lightweight tag with no heading ends at its commit",
                "a milestone closed after the day's last release commit lands in that release",
                "a patch tagged after a later release the same day keeps a window of its own",
                "a same-day pair on different commits each keeps its own milestones",
                "an annotated tag keeps its own time and ignores the heading",
                "two tags on one commit with dated headings: the lower ends at the commit, the higher at its day",
                "two tags on one commit with no headings share one moment, and the lower version takes it",
            ],
        )
        for case in ends.values():
            answer = _answer()
            template = answer["tags"][0]
            answer["tags"] = [
                {
                    **template,
                    "tag": tag,
                    "milestones": want["milestones"],
                    "milestonesLine": want["line"],
                    "milestonesWhy": want["why"],
                }
                for tag, want in case["expect"].items()
            ]
            self.reply = answer
            body = self.client.get(self.path).json()
            self.assertEqual(
                {
                    t["tag"]: {"milestones": t["milestones"], "line": t["milestonesLine"], "why": t["milestonesWhy"]}
                    for t in body["tags"]
                },
                case["expect"],
                case["name"],
            )
        # The closed-just-after-the-commit row is the one the rule exists for: the
        # milestone is the release's it was closed for, and the first release's is empty.
        dated = ends["a lightweight tag with a dated heading ends at the end of that day"]["expect"]
        self.assertEqual(
            [m["title"] for m in dated["v1.1.0"]["milestones"]], ["Closed after the commit", "Closed on the day"]
        )
        self.assertEqual(dated["v1.0.0"]["milestones"], [])
        # Each reached milestone is listed under one release and no other; one reached
        # earlier than planned is under the release it was reached in.
        listed = [m["title"] for want in reached["expect"].values() for m in want["milestones"]]
        self.assertEqual(len(listed), len(set(listed)))
        self.assertIn("Planned for v1.2.0", [m["title"] for m in reached["expect"]["v1.1.0"]["milestones"]])
        for gone in ("Still open", "No issues", "After the last tag"):
            self.assertNotIn(gone, listed)
        # The tracker unread: every release lists none, says so in a sentence that ends
        # at its full stop, and carries gh's own words apart from it.
        unread = reached["unread"]["expect"].values()
        self.assertEqual(
            {(len(w["milestones"]), w["line"], w["why"]) for w in unread},
            {(0, "The GitHub milestones reached in this release were not read.", "gh did not answer")},
        )

    def test_a_verb_that_predates_shipped_groups_still_reads_with_none(self):
        old = _answer()
        for t in old["tags"]:
            for key in (
                "plannedShipped",
                "carried",
                "unplanned",
                "plannedLine",
                "theme",
                "milestones",
                "milestonesLine",
                "milestonesWhy",
            ):
                t.pop(key, None)
        self.reply = old
        body = self.client.get(self.path).json()
        # None, never an empty list standing in: the web draws the flat list and no
        # milestone sentence for a read that did not say.
        self.assertEqual(
            {
                (
                    t["plannedShipped"],
                    t["carried"],
                    t["unplanned"],
                    t["plannedLine"],
                    t["theme"],
                    t["milestones"],
                    t["milestonesLine"],
                    t["milestonesWhy"],
                )
                for t in body["tags"]
            },
            {(None, None, None, "", "", None, "", "")},
        )

    def test_a_verb_that_predates_the_timeline_still_reads_with_none(self):
        old = _answer()
        del old["next"]["checkpoints"]
        old.pop("later", None)
        for t in old["tags"]:
            t.pop("notes", None)
            t.pop("checkpoints", None)
        self.reply = old
        body = self.client.get(self.path).json()
        self.assertEqual(body["later"], [])
        self.assertEqual(body["next"]["checkpoints"], [])
        self.assertEqual([(t["notes"], t["checkpoints"]) for t in body["tags"]], [([], [])] * 2)

    def test_a_verb_that_predates_wrapped_milestones_still_reads_with_none(self):
        old = _answer()
        del old["next"]["milestones"], old["next"]["milestonesLine"]
        for c in old["next"]["cards"]:
            for key in ("kind", "issue", "url", "sources", "state"):
                del c[key]
        self.reply = old
        n = self.client.get(self.path).json()["next"]
        self.assertEqual((n["milestones"], n["milestonesLine"]), ([], ""))
        self.assertEqual({(c["kind"], c["issue"], c["url"]) for c in n["cards"]}, {("card", None, "")})

    def test_a_verb_that_predates_the_suggestion_still_reads_with_none(self):
        old = _answer()
        del old["next"]["suggested"]
        self.reply = old
        self.assertIsNone(self.client.get(self.path).json()["next"]["suggested"])

    def test_a_verb_that_predates_the_plan_still_reads_with_no_plan(self):
        old = _answer()
        del old["next"]["notes"]
        for key in _NO_PLAN:
            del old["next"][key]
        old["next"]["label"] = "Unreleased"
        self.reply = old
        n = self.client.get(self.path).json()["next"]
        self.assertEqual(
            (n["tag"], n["theme"], n["planFile"], n["planLine"], n["cards"], n["done"], n["total"], n["progressLine"]),
            (None, "", "", "", [], 0, 0, ""),
        )
        self.assertEqual(n["notes"], [])

    def test_a_verb_that_predates_the_fields_still_reads(self):
        old = _answer()
        del old["next"]
        for t in old["tags"]:
            for key in ("url", "entries", "entriesLine"):
                del t[key]
        self.reply = old
        body = self.client.get(self.path).json()
        self.assertIsNone(body["next"])
        self.assertEqual([(t["url"], t["entries"], t["entriesLine"]) for t in body["tags"]], [("", None, "")] * 2)

    def test_each_card_carries_its_state_and_the_verbs_line(self):
        cards = {c["file"]: c for c in self.client.get(self.path).json()["cards"]}
        self.assertEqual(
            {f: (c["state"], c["shippedIn"], c["line"]) for f, c in cards.items()},
            {
                "K7M2-landed.prompt.md": ("shipped", "v1.1.0", "Shipped in v1.1.0"),
                "P4Q7-not-yet.prompt.md": ("unreleased", None, "Not in a release yet"),
                "Task103-no-commit.prompt.md": ("noCommit", None, "No commit"),
                "104-gone.prompt.md": ("notInClone", None, "Commits not in this clone"),
            },
        )
        self.assertEqual(cards["K7M2-landed.prompt.md"]["hashSource"], "squash")

    def test_a_card_that_also_shipped_elsewhere_passes_its_list_and_line_through(self):
        # The rule is the CLI's (Get-P20CardAlsoIn): a fix on main and its backport on a maintenance
        # branch. This passes what the verb printed; a verb that predates the field reads [].
        split = {
            **_answer()["cards"][0],
            "id": "81",
            "file": "Task81-fix-and-backport.prompt.md",
            "shippedIn": "v2.0.0",
            "alsoIn": ["v1.8.4", "v1.9.1"],
            "line": "Shipped in v2.0.0, also v1.8.4, v1.9.1",
        }
        self.reply = {**_answer(), "cards": [*_answer()["cards"], split]}
        cards = {c["id"]: c for c in self.client.get(self.path).json()["cards"]}
        self.assertEqual(
            (cards["81"]["shippedIn"], cards["81"]["alsoIn"], cards["81"]["line"]),
            ("v2.0.0", ["v1.8.4", "v1.9.1"], "Shipped in v2.0.0, also v1.8.4, v1.9.1"),
        )
        self.assertEqual(cards["K7M2"]["alsoIn"], [])

    def test_space_and_card_are_passed_to_the_verb(self):
        # The verb keeps the card's rows (-Card) and asks the tracker nothing.
        self.client.get(f"{self.path}?space=gadgets&card=K7M2")
        self.assertEqual(self.calls, [("Get-P20Releases", ["-AsJson", "-Card:K7M2", "-Space", "gadgets"])])

    def test_a_read_without_a_card_asks_for_the_whole_read(self):
        self.client.get(f"{self.path}?space=gadgets")
        self.assertEqual(self.calls, [("Get-P20Releases", ["-AsJson", "-Space", "gadgets"])])

    def test_a_card_found_is_its_rows_by_id_or_exact_file_each_folder_kept(self):
        fresh = {
            **_answer()["cards"][0],
            "folder": "current",
            "state": "noCommit",
            "shippedIn": None,
            "line": "No commit",
        }
        self.reply = {**_answer(), "cards": [*_answer()["cards"], fresh]}
        for asked in ("K7M2", "K7M2-landed.prompt.md"):
            body = self.client.get(f"{self.path}?card={asked}").json()
            self.assertEqual(
                [(c["folder"], c["line"]) for c in body["cards"]],
                [("archive", "Shipped in v1.1.0"), ("current", "No commit")],
                asked,
            )
            self.assertEqual(len(body["tags"]), 2, "the tags are the whole read")
        body = self.client.get(f"{self.path}?card=P4Q7").json()
        self.assertEqual([c["file"] for c in body["cards"]], ["P4Q7-not-yet.prompt.md"])

    def test_an_unknown_space_is_404_naming_it_and_no_verb_runs(self):
        res = self.client.get(f"{self.path}?space=nowhere")
        self.assertEqual(res.status_code, 404)
        self.assertIn("nowhere", res.json()["detail"])
        self.assertEqual(self.calls, [])

    def test_a_missing_part_is_the_verbs_sentence_served_200(self):
        self.reply = {
            **_answer(),
            "ok": False,
            "reason": "No release can be read here: no clone of acme/widgets was found on this machine.",
            "hint": "Name the clone with tkConfig -Set spaceCheckouts.widgets.path=<the folder of your clone>.",
            "checkout": "",
            "fetchedAt": None,
            "next": None,
            "tags": [],
            "cards": [],
        }
        res = self.client.get(self.path)
        self.assertEqual(res.status_code, 200)
        body = res.json()
        self.assertFalse(body["ok"])
        self.assertIsNone(body["next"])
        self.assertIn("spaceCheckouts.widgets.path", body["hint"])
        self.assertEqual(body["cards"], [])

    def test_a_card_that_names_nothing_is_404_never_a_partial_name(self):
        for asked in ("10", "K7M", "landed"):
            res = self.client.get(f"{self.path}?card={asked}")
            self.assertEqual(res.status_code, 404, asked)
            self.assertIn(f"No card {asked}", res.json()["detail"])

    def test_with_a_card_a_failure_of_the_verb_is_502_and_its_stated_refusal_is_404(self):
        # exit 1 the function threw, 2 the bridge's own pre-flight, 127 no such function: failures.
        for code in (1, 2, 127):
            self.code, self.err = code, "Error: it broke"
            res = self.client.get(f"{self.path}?card=K7M2")
            self.assertEqual(res.status_code, 502, code)
            self.assertIn("it broke", res.json()["detail"])
        self.code, self.err = C.bridge_refusal_exit_code(), "Error: it said no"
        res = self.client.get(f"{self.path}?card=K7M2")
        self.assertEqual(res.status_code, 404)
        self.assertIn("it said no", res.json()["detail"])

    def test_a_card_that_begins_with_a_dash_is_the_cards_value_not_a_parameter(self):
        res = self.client.get(f"{self.path}?card=-Space")
        self.assertEqual(res.status_code, 404)
        self.assertEqual(self.calls, [("Get-P20Releases", ["-AsJson", "-Card:-Space"])])

    def test_a_backlog_card_is_found_with_its_row(self):
        planned = {**_answer()["cards"][0], "id": "B7B7", "file": "B7B7-planned.prompt.md", "folder": "backlog"}
        planned = {**planned, "state": "noCommit", "shippedIn": None, "line": "No commit"}
        self.reply = {**_answer(), "cards": [*_answer()["cards"], planned]}
        res = self.client.get(f"{self.path}?card=B7B7")
        self.assertEqual(res.status_code, 200)
        self.assertEqual([(c["folder"], c["state"]) for c in res.json()["cards"]], [("backlog", "noCommit")])

    def test_a_stated_refusal_without_a_card_is_400_and_a_thrown_failure_502(self):
        self.code, self.err = C.bridge_refusal_exit_code(), "Error: no such space"
        self.assertEqual(self.client.get(self.path).status_code, 400)
        self.code = 1
        self.assertEqual(self.client.get(self.path).status_code, 502)

    def test_with_a_card_a_missing_part_is_still_its_sentence_200(self):
        self.reply = {**_answer(), "ok": False, "reason": "No release tags yet.", "tags": [], "cards": []}
        res = self.client.get(f"{self.path}?card=K7M2")
        self.assertEqual(res.status_code, 200)
        self.assertFalse(res.json()["ok"])

    def test_a_tags_card_carries_its_folder(self):
        body = self.client.get(self.path).json()
        self.assertEqual(body["tags"][0]["cards"][0]["folder"], "archive")

    def test_a_verb_that_fails_is_502_with_what_it_said(self):
        self.code, self.err = 1, "Error: it broke"
        res = self.client.get(self.path)
        self.assertEqual(res.status_code, 502)
        self.assertIn("it broke", res.json()["detail"])

    def test_no_json_is_502(self):
        self.reply = None
        res = self.client.get(self.path)
        self.assertEqual(res.status_code, 502)

    def test_a_verb_not_in_the_table_is_503(self):
        with mock.patch("agent.ado.bridge.command_map", return_value={}):
            res = self.client.get(self.path)
        self.assertEqual(res.status_code, 503)
        self.assertEqual(self.calls, [])

    def test_nothing_is_written_to_the_hub(self):
        hub = Path(self.tmp.name) / "hub"
        before = sorted(p.relative_to(hub).as_posix() for p in hub.rglob("*"))
        self.client.get(self.path)
        self.assertEqual(sorted(p.relative_to(hub).as_posix() for p in hub.rglob("*")), before)


class TheRouteWithTheFlagOff(TheRoute):
    features = {}

    def test_off_is_404_not_403_and_no_verb_runs(self):
        res = self.client.get(self.path)
        self.assertEqual(res.status_code, 404)
        self.assertIn("features.solitaireAgile", res.json()["detail"])
        self.assertEqual(self.calls, [])

    test_one_reader_releases_asjson_through_the_bridge = None
    test_each_card_carries_its_state_and_the_verbs_line = None
    test_a_card_that_also_shipped_elsewhere_passes_its_list_and_line_through = None
    test_each_release_carries_its_page_and_its_notes = None
    test_the_release_in_progress_is_served_whole = None
    test_no_branch_and_no_tag_are_sentences_with_null_counts = None
    test_a_verb_that_predates_the_fields_still_reads = None
    test_the_plan_passes_through_its_cards_in_order_the_carried_marked = None
    test_a_verb_that_predates_the_plan_still_reads_with_no_plan = None
    test_the_notes_so_far_pass_through_grouped_by_kind = None
    test_the_shared_tables_planned_read_carries_its_notes_and_a_shipped_member = None
    test_the_shared_tables_reads_are_served_unchanged = None
    test_the_suggested_version_passes_through_every_row_of_the_shared_table = None
    test_a_verb_that_predates_the_suggestion_still_reads_with_none = None
    test_a_plan_that_wraps_github_milestones_passes_through_every_row_of_the_shared_table = None
    test_a_verb_that_predates_wrapped_milestones_still_reads_with_none = None
    test_the_timeline_passes_through_every_case_of_the_shared_table = None
    test_a_verb_that_predates_the_timeline_still_reads_with_none = None
    test_a_shipped_releases_groups_and_reached_milestones_pass_through_the_shared_table = None
    test_a_shipped_releases_groups_by_tag_time_pass_through_the_shared_table = None
    test_a_verb_that_predates_shipped_groups_still_reads_with_none = None
    test_space_and_card_are_passed_to_the_verb = None
    test_a_read_without_a_card_asks_for_the_whole_read = None
    test_a_card_found_is_its_rows_by_id_or_exact_file_each_folder_kept = None
    test_with_a_card_a_missing_part_is_still_its_sentence_200 = None
    test_an_unknown_space_is_404_naming_it_and_no_verb_runs = None
    test_a_missing_part_is_the_verbs_sentence_served_200 = None
    test_a_card_that_names_nothing_is_404_never_a_partial_name = None
    test_with_a_card_a_failure_of_the_verb_is_502_and_its_stated_refusal_is_404 = None
    test_a_stated_refusal_without_a_card_is_400_and_a_thrown_failure_502 = None
    test_a_card_that_begins_with_a_dash_is_the_cards_value_not_a_parameter = None
    test_a_backlog_card_is_found_with_its_row = None
    test_a_tags_card_carries_its_folder = None
    test_a_verb_that_fails_is_502_with_what_it_said = None
    test_no_json_is_502 = None
    test_a_verb_not_in_the_table_is_503 = None


class TheRouteWhereTheSpaceWorksAlone(TheRouteWithTheFlagOff):
    """The switch is on, but the Space answered ``alone``: Team Agile is off there."""

    features = {"solitaireAgile": True}
    how = "alone"

    def test_off_is_404_not_403_and_no_verb_runs(self):
        res = self.client.get(self.path)
        self.assertEqual(res.status_code, 404)
        self.assertIn("howIWork", res.json()["detail"])
        self.assertEqual(self.calls, [])


class TheAppMountsIt(unittest.TestCase):
    def test_the_app_serves_the_route(self):
        from agent.app import app

        self.assertIn(C.rituals_releases_route(), set(app.openapi()["paths"]))


if __name__ == "__main__":
    unittest.main(verbosity=2)
