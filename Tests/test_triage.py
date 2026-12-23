"""Team Agile's GET /api/ritual/triage -- the grouping rule, the text, the gate.

Triage is implemented twice, here (agent/solitaire/triage.py) and in the CLI's
Triage (Scripts/Triage-Rules.ps1), and held to ONE table:
Tests/fixtures/rituals/triage.json and the golden texts beside it, which
tkTestToolkit -Triage asserts from the other side. The route is a READ; the
answers are the CLI's Route through the bridge, which this suite does not run.

No network: gh and the tier probe are stubbed.

Run:  python3 -m pytest Tests/test_triage.py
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

REPO_ROOT = Path(__file__).resolve().parent.parent
try:
    from fastapi import FastAPI
    from fastapi.testclient import TestClient

    from agent.ado import accounting
    from agent.core import config
    from agent.core import consts as C
    from agent.solitaire import api as solitaire_api
    from agent.solitaire import tracker as solitaire_tracker
    from agent.solitaire import triage
except Exception as e:  # pragma: no cover - environment without the deps
    skip_module(f"cannot import the app ({type(e).__name__}: {e})")

FIXTURES = REPO_ROOT / "Tests" / "fixtures" / "rituals"
TABLE = json.loads((FIXTURES / "triage.json").read_text(encoding="utf-8"))
CASES = {c["name"]: c for c in TABLE["cases"]}
CEREMONIES = json.loads((REPO_ROOT / C.rituals_ceremonies_file()).read_text(encoding="utf-8"))

TOOLKIT = "https://github.com/johnfrog76/toolkit"
ACME = "https://dev.azure.com/acme"


def _fill(case: dict) -> "triage.Triage":
    filled = triage.fill_triage(
        TABLE["labels"], case["issues"], case["tracker"], space=case["space"], viewer=case.get("viewer", "")
    )
    filled.text = triage.render_triage(filled)
    return filled


def _golden(name: str) -> str:
    return (FIXTURES / name).read_bytes().decode("utf-8")


class TheSeverityNames(unittest.TestCase):
    """One table with the CLI (Tests/fixtures/rituals/severity-names.json): the shipped
    priorities, each earlier spelling read as the configured name, in any case."""

    NAMES = json.loads((FIXTURES / "severity-names.json").read_text(encoding="utf-8"))

    def test_the_table_holds_the_shipped_row(self):
        row = CEREMONIES["triage"]
        self.assertEqual(self.NAMES["severities"], row["severities"])
        self.assertEqual(self.NAMES["formerly"], row["formerly"])

    def test_every_row_reads_as_the_configured_name(self):
        from agent.core.parsers import configured_label

        row = CEREMONIES["triage"]
        for case in self.NAMES["cases"]:
            with self.subTest(case["name"]):
                own = "severities" in case
                former = case.get("formerly") if own else row.get("formerly")
                got = configured_label(case["labels"], case.get("severities", row["severities"]), former)
                self.assertEqual(got, case["want"])

    def test_the_suggestion_reads_a_tag_the_same_way(self):
        from agent.solitaire import suggest

        for case in (c for c in self.NAMES["cases"] if "severities" not in c):
            with self.subTest(case["name"]):
                self.assertEqual(
                    suggest.severity_of(case["labels"], suggest.severities(), CEREMONIES["triage"].get("formerly")),
                    case["want"],
                )

    def test_the_agent_reads_the_row_it_ships(self):
        from agent.ado.accounting import severity_labels, triage_formerly

        self.assertEqual(triage_formerly(), self.NAMES["formerly"])
        self.assertEqual(severity_labels(["Bug", "SEV2", "sev4", "docs", "p1"]), ["Bug", "p2", "p4", "docs", "p1"])
        # A severity carried in both spellings is served once, at its first place.
        self.assertEqual(severity_labels(["sev2", "bug", "p2"]), ["p2", "bug"])


class TheCeremonyIsData(unittest.TestCase):
    def test_ceremonies_json_declares_triage_with_its_three_questions(self):
        row = CEREMONIES["triage"]
        self.assertEqual(row["slots"], ["milestone", "severity", "size"])
        self.assertEqual(row["severities"], ["p1", "p2", "p3", "p4"])
        self.assertEqual(row["deepWaterLabel"], "deep-water")

    def test_every_triage_label_has_its_colour_and_description_in_the_one_row(self):
        row = CEREMONIES["triage"]
        names = [*row["severities"], row["deepWaterLabel"]]
        self.assertEqual(sorted(row["labels"]), sorted(names))
        for name in names:
            label = row["labels"][name]
            self.assertRegex(label["color"], r"^[0-9a-f]{6}$", name)
            self.assertTrue(label["description"].strip(), name)
            self.assertFalse(label["description"].lower().startswith("routed to"), name)

    def test_the_route_is_the_contracts(self):
        self.assertEqual(C.rituals_triage_route(), "/api/ritual/triage")


class TheTable(unittest.TestCase):
    """Every case of the shared fixture, issues in, groups out."""

    def test_the_groups_in_order_with_their_counts_and_numbers(self):
        for name, case in CASES.items():
            with self.subTest(case=name):
                got = [
                    {
                        "milestone": g.milestone,
                        "open": g.open,
                        "routed": g.routed,
                        "unrouted": g.unrouted,
                        "context": g.context,
                        "issues": [i.number for i in g.issues],
                    }
                    for g in _fill(case).groups
                ]
                self.assertEqual(got, case["expected"]["groups"])

    def test_each_issues_worker_size_who_severity_and_deep_water(self):
        for name, case in CASES.items():
            with self.subTest(case=name):
                got = {
                    str(i.number): {
                        "worker": i.worker,
                        "size": i.size,
                        "who": i.who,
                        "severity": i.severity,
                        "deepWater": i.deepWater,
                    }
                    for g in _fill(case).groups
                    for i in g.issues
                }
                self.assertEqual(got, case["expected"]["issues"])

    def test_each_issues_card_face_type_opened_and_excerpt(self):
        # The agent's alone: the CLI's Triage reads no body (the fixture's "_").
        for name, case in CASES.items():
            if "card" not in case["expected"]:
                continue
            with self.subTest(case=name):
                got = {
                    str(i.number): {"type": i.type, "opened": i.opened, "excerpt": i.excerpt}
                    for g in _fill(case).groups
                    for i in g.issues
                }
                self.assertEqual(got, case["expected"]["card"])

    def test_the_sizes_are_the_repos_worker_labels(self):
        for name, case in CASES.items():
            with self.subTest(case=name):
                self.assertEqual([s.label for s in _fill(case).sizes], case["expected"]["sizes"])

    def test_the_text_is_the_golden_file_byte_for_byte(self):
        for name, case in CASES.items():
            with self.subTest(case=name):
                self.assertEqual(_fill(case).text, _golden(case["expected"]["text"]))

    def test_the_group_with_no_milestone_comes_first_even_when_smaller(self):
        issues = [
            {"number": n, "title": "t", "state": "OPEN", "labels": [], "milestone": {"title": "Big"}, "url": ""}
            for n in (1, 2, 3)
        ]
        issues.append({"number": 9, "title": "t", "state": "OPEN", "labels": [], "milestone": None, "url": ""})
        groups = triage.fill_triage([], issues, {"ok": True}).groups
        self.assertEqual([g.milestone for g in groups], ["", "Big"])

    def test_a_closed_issue_is_read_past(self):
        groups = _fill(CASES["mixed"]).groups
        self.assertNotIn(139, [i.number for g in groups for i in g.issues])

    def test_who_is_one_rule_assignee_then_size_then_nobody(self):
        """D-AR10: an assignee wins over a size; "me" only when it is the viewer."""
        self.assertEqual(triage.who("johnfrog76", "opus", "JOHNFROG76"), C.rituals_assign_me())
        self.assertEqual(triage.who("octo-crew", "opus", "johnfrog76"), "@octo-crew")
        self.assertEqual(triage.who("johnfrog76", "", ""), "@johnfrog76")
        self.assertEqual(triage.who("", "sonnet", "johnfrog76"), "sonnet")
        self.assertEqual(triage.who("", "", "johnfrog76"), "")

    def test_the_goldens_are_the_scripts(self):
        """Generated, never typed: the regeneration script finds nothing to change."""
        import regenerate_joined_goldens as regen

        for case in TABLE["cases"]:
            name = case["expected"]["text"]
            with self.subTest(golden=name):
                self.assertEqual(_golden(name), regen.goldens()[name])


class TheExcerpt(unittest.TestCase):
    """The start of a body as plain text: what the browser gets instead of the body."""

    ROWS = [
        ("no body", None, ""),
        ("blank", "  \n\n ", ""),
        ("plain", "It breaks on save.", "It breaks on save."),
        ("a heading line is dropped whole", "## Why\n\nIt breaks.", "It breaks."),
        ("an issue ref at a line's start is not a heading", "#123 broke it", "#123 broke it"),
        (
            "emphasis and code marks go, their words stay",
            "A **bold** _x_ `code` ~~gone~~ word",
            "A bold _x_ code gone word",
        ),
        ("a link keeps its text", "See [the docs](https://example.com/d).", "See the docs."),
        ("an image is dropped", "Before ![shot](https://example.com/a.png) after", "Before after"),
        ("an HTML image is dropped", 'Before <img src="https://example.com/a.png"> after', "Before after"),
        ("tags go, entities read", "<b>Bold</b> &amp; <i>more</i>", "Bold & more"),
        ("a comment goes", "<!-- the template -->Kept", "Kept"),
        ("an unclosed comment goes to the end", "Kept <!-- never closed\nhidden", "Kept"),
        ("a fenced block goes", "Before\n```js\nsecret()\n```\nafter", "Before after"),
        ("an unclosed fence goes to the end", "Before\n```\nsecret()", "Before"),
        ("list and quote marks go", "- one\n* two\n1. three\n> quoted\n- [x] done", "one two three quoted done"),
        ("a table reads as its cells", "| a | b |\n|---|:-:|\n| 1 | 2 |", "a b 1 2"),
        ("a rule goes", "Above\n\n---\n\nBelow", "Above Below"),
        ("a star between digits stays", "2*3*4 is 24", "2*3*4 is 24"),
        ("an encoded tag is taken out too", "&lt;b&gt;bold&lt;/b&gt; &amp; plain", "bold & plain"),
        ("an encoded script is taken out with its body", "&lt;script&gt;alert(1)&lt;/script&gt;Kept", "Kept"),
        ("a script or style body goes", "<script>alert(1)</script><style>p{color:red}</style>Kept", "Kept"),
        ("angle brackets in prose stay", "x < y and y > z", "x < y and y > z"),
        ("a link target with parentheses goes whole", "a [link](http://x.com/a_(b)) after", "a link after"),
        ("an image with parentheses goes whole", "a ![i](http://x.com/a_(b).png) after", "a after"),
        ("a link with a title keeps only its text", 'see [docs](https://x.com "Docs") now', "see docs now"),
        ("a reference definition goes", "Text\n[ref]: https://example.com/ref", "Text"),
        ("a setext underline goes", "Title\n=====\nBody", "Title Body"),
        (
            "an unclosed style tag in prose keeps the prose",
            "The `<style>` tag is never closed, so it breaks",
            "The tag is never closed, so it breaks",
        ),
    ]

    def test_the_rows(self):
        for name, body, want in self.ROWS:
            with self.subTest(row=name):
                self.assertEqual(triage.excerpt(body), want)

    def test_a_long_body_is_cut_on_a_word_with_an_ellipsis(self):
        got = triage.excerpt("word " * 200)
        self.assertLessEqual(len(got), triage.EXCERPT_CHARS + 1)
        self.assertTrue(got.endswith("word\u2026"), got[-12:])

    def test_a_long_unbroken_run_is_cut_at_the_limit(self):
        got = triage.excerpt("x" * 1000)
        self.assertEqual(got, "x" * triage.EXCERPT_CHARS + "\u2026")

    def test_no_body_takes_long_whatever_it_holds(self):
        # Runs of blank lines, unclosed brackets and fences: each once cost seconds
        # in a regex that crossed lines. The excerpt reads only the body's start.
        import time

        bodies = {
            "blank lines": "a" + "\n" * 60000 + "b",
            "spaced blank lines": " \n" * 30000,
            "fences": "```\n" * 16000,
            "open brackets": "[" * 65000,
            "open images": "![" * 32000,
            "open angles": "<a" * 32000,
            "stars": "*a" * 32000,
            "a rule-shaped line": " " * 1100 + "-" * 1100 + "|x",
            "open scripts": "<script>" * 8000,
        }
        for name, body in bodies.items():
            with self.subTest(body=name):
                began = time.perf_counter()
                triage.excerpt(body)
                self.assertLess(time.perf_counter() - began, 0.5)

    def test_a_body_at_the_limit_is_not_cut(self):
        body = "y" * triage.EXCERPT_CHARS
        self.assertEqual(triage.excerpt(body), body)


class TheRoute(unittest.TestCase):
    features = {"solitaireAgile": True}

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        base = Path(self.tmp.name)
        hub = base / "hub"
        (hub / "toolkit" / "current").mkdir(parents=True)
        default = base / "config.default.json"
        local = base / "config.local.json"
        default.write_text(
            json.dumps(
                {
                    "activeSpace": "toolkit",
                    "features": self.features,
                    "promptsRoot": str(hub),
                    "spaces": [
                        # Answered with agents: the routes answer only there.
                        {
                            "slug": "toolkit",
                            "status": "active",
                            "promptsFolder": "toolkit",
                            "org": TOOLKIT,
                            "howIWork": "agents",
                        },
                        {
                            "slug": "acme",
                            "status": "active",
                            "promptsFolder": "acme",
                            "org": ACME,
                            "projects": [{"name": "Platform", "repo": "platform"}],
                        },
                    ],
                }
            ),
            encoding="utf-8",
        )
        local.write_text("{}", encoding="utf-8")
        self.patches = [
            mock.patch.object(config, "DEFAULT_CONFIG_PATH", default),
            mock.patch.object(config, "LOCAL_CONFIG_PATH", local),
            mock.patch.dict(os.environ, {}, clear=False),
        ]
        for p in self.patches:
            p.start()
        for var in ("PROMPTS_ROOT", C.env_active_space(), C.env_features()):
            os.environ.pop(var, None)
        app = FastAPI()
        app.include_router(solitaire_api, prefix="/api")
        self.client = TestClient(app)

    def tearDown(self):
        for p in reversed(self.patches):
            p.stop()
        self.tmp.cleanup()

    def _get(self, path: str, case: str = "mixed", tier: int = 1, gh_fails: bool = False):
        fx = CASES[case]
        calls: list[list[str]] = []

        def fake_run(argv, **_kw):
            calls.append(list(argv))
            if gh_fails:
                raise subprocess.TimeoutExpired(argv, 30)
            if argv[:3] == ["gh", "label", "list"]:
                return subprocess.CompletedProcess(argv, 0, stdout=json.dumps(TABLE["labels"]), stderr="")
            if argv[:3] == ["gh", "api", "user"]:
                return subprocess.CompletedProcess(argv, 0, stdout=fx.get("viewer", "") + "\n", stderr="")
            # gh's own shape: label and assignee objects; only the open ones, as --state open asks.
            issues = [
                dict(
                    i,
                    labels=[lab if isinstance(lab, dict) else {"name": lab} for lab in i["labels"]],
                    assignees=[a if isinstance(a, dict) else {"login": a} for a in i.get("assignees", [])],
                )
                for i in fx["issues"]
                if i["state"] == "OPEN"
            ]
            return subprocess.CompletedProcess(argv, 0, stdout=json.dumps(issues), stderr="")

        with (
            mock.patch.object(solitaire_tracker, "_resolve_tier", return_value=(tier, True)),
            mock.patch.object(accounting.subprocess, "run", side_effect=fake_run),
        ):
            res = self.client.get(path)
        return res, calls

    def test_on_it_answers_the_fixtures_mixed_byte_for_byte(self):
        res, calls = self._get("/api/ritual/triage?space=toolkit")
        self.assertEqual(res.status_code, 200)
        body = res.json()
        self.assertEqual(body["text"], _golden("triage-mixed.txt"))
        self.assertEqual((body["ceremony"], body["space"]), ("triage", "toolkit"))
        self.assertEqual(body["tracker"], {"ok": True, "reason": ""})
        self.assertEqual(body["slots"], ["milestone", "severity", "size"])
        self.assertEqual(body["severities"], ["p1", "p2", "p3", "p4"])
        self.assertEqual(body["deepWaterLabel"], "deep-water")
        self.assertEqual(
            body["sizes"],
            [
                {"label": "fable", "name": "Fable"},
                {"label": "opus", "name": "Opus"},
                {"label": "sonnet", "name": "Sonnet"},
            ],
        )
        self.assertEqual(
            [c[:3] for c in calls], [["gh", "label", "list"], ["gh", "issue", "list"], ["gh", "api", "user"]]
        )
        self.assertIn("johnfrog76/toolkit", calls[1])
        self.assertEqual(calls[1][calls[1].index("--state") + 1], "open")
        self.assertIn("milestone", calls[1][calls[1].index("--json") + 1].split(","))
        self.assertIn("assignees", calls[1][calls[1].index("--json") + 1].split(","))
        # The card's face: how each issue starts, and when it was opened.
        self.assertIn("body", calls[1][calls[1].index("--json") + 1].split(","))
        self.assertIn("createdAt", calls[1][calls[1].index("--json") + 1].split(","))
        cards = {i["number"]: i for g in body["groups"] for i in g["issues"]}
        self.assertEqual(cards[140]["excerpt"], CASES["mixed"]["expected"]["card"]["140"]["excerpt"])
        self.assertNotIn("body", cards[140])
        # Who has each issue: "me" is the viewer gh named (D-AR10).
        whos = {i["number"]: i["who"] for g in body["groups"] for i in g["issues"]}
        self.assertEqual((whos[140], whos[143], whos[147]), ("me", "@octo-crew", ""))

    def test_a_viewer_gh_cannot_name_is_nobody_being_me(self):
        """Best effort: `gh api user` failing leaves the assignee as @<login>; triage still answers."""
        fx = CASES["mixed"]

        def fake_run(argv, **_kw):
            if argv[:3] == ["gh", "api", "user"]:
                return subprocess.CompletedProcess(argv, 1, stdout="", stderr="HTTP 401")
            if argv[:3] == ["gh", "label", "list"]:
                return subprocess.CompletedProcess(argv, 0, stdout=json.dumps(TABLE["labels"]), stderr="")
            issues = [i for i in fx["issues"] if i["state"] == "OPEN"]
            return subprocess.CompletedProcess(argv, 0, stdout=json.dumps(issues), stderr="")

        with (
            mock.patch.object(solitaire_tracker, "_resolve_tier", return_value=(1, True)),
            mock.patch.object(accounting.subprocess, "run", side_effect=fake_run),
        ):
            body = self.client.get("/api/ritual/triage?space=toolkit").json()
        self.assertTrue(body["tracker"]["ok"])
        whos = {i["number"]: i["who"] for g in body["groups"] for i in g["issues"]}
        self.assertEqual(whos[140], "@johnfrog76")

    def test_the_response_field_names(self):
        body = self._get("/api/ritual/triage")[0].json()
        self.assertEqual(
            set(body),
            {"ceremony", "space", "tracker", "slots", "severities", "deepWaterLabel", "sizes", "groups", "text"},
        )
        self.assertEqual(set(body["groups"][0]), {"milestone", "open", "routed", "unrouted", "context", "issues"})
        self.assertEqual(
            set(body["groups"][0]["issues"][0]),
            {
                "number",
                "title",
                "url",
                "worker",
                "size",
                "assignee",
                "who",
                "severity",
                "deepWater",
                "type",
                "opened",
                "excerpt",
            },
        )

    def test_no_space_is_the_active_one(self):
        self.assertEqual(self._get("/api/ritual/triage")[0].json()["space"], "toolkit")

    def test_an_ado_space_answers_with_the_tracker_line_and_gh_is_never_asked(self):
        res, calls = self._get("/api/ritual/triage?space=acme")
        self.assertEqual(res.status_code, 200)
        body = res.json()
        self.assertFalse(body["tracker"]["ok"])
        self.assertEqual(body["groups"], [])
        self.assertIn("  Tracker    " + body["tracker"]["reason"], body["text"])
        self.assertEqual(calls, [])

    def test_below_tier_1_is_a_tracker_line(self):
        res, calls = self._get("/api/ritual/triage?space=toolkit", tier=2)
        self.assertEqual(res.status_code, 200)
        self.assertFalse(res.json()["tracker"]["ok"])
        self.assertEqual(calls, [])

    def test_gh_not_answering_is_the_no_tracker_golden(self):
        res, _calls = self._get("/api/ritual/triage?space=toolkit", gh_fails=True)
        body = res.json()
        self.assertEqual(
            body["tracker"], {"ok": False, "reason": "gh did not answer for johnfrog76/toolkit: TimeoutExpired"}
        )
        self.assertEqual(body["text"], _golden("triage-no-tracker.txt"))

    def test_an_unknown_space_is_404_naming_it(self):
        res, calls = self._get("/api/ritual/triage?space=nowhere")
        self.assertEqual(res.status_code, 404)
        self.assertIn("nowhere", res.json()["detail"])
        self.assertEqual(calls, [])

    def test_nothing_is_written_to_the_hub(self):
        hub = Path(self.tmp.name) / "hub"
        before = sorted(p.relative_to(hub).as_posix() for p in hub.rglob("*"))
        self._get("/api/ritual/triage")
        self.assertEqual(sorted(p.relative_to(hub).as_posix() for p in hub.rglob("*")), before)


class TheRouteWithTheFlagOff(TheRoute):
    features = {}

    def test_off_is_404_not_403(self):
        res, calls = self._get("/api/ritual/triage?space=toolkit")
        self.assertEqual(res.status_code, 404)
        self.assertIn("features.solitaireAgile", res.json()["detail"])
        self.assertEqual(calls, [])

    test_on_it_answers_the_fixtures_mixed_byte_for_byte = None
    test_the_response_field_names = None
    test_no_space_is_the_active_one = None
    test_an_ado_space_answers_with_the_tracker_line_and_gh_is_never_asked = None
    test_below_tier_1_is_a_tracker_line = None
    test_gh_not_answering_is_the_no_tracker_golden = None
    test_a_viewer_gh_cannot_name_is_nobody_being_me = None
    test_an_unknown_space_is_404_naming_it = None


class TheAppMountsIt(unittest.TestCase):
    def test_the_app_serves_the_route(self):
        from agent.app import app

        paths = set(
            app.openapi()["paths"]
        )  # fastapi >=0.142 includes routers lazily, so app.routes no longer lists them
        self.assertIn(C.rituals_triage_route(), paths)


if __name__ == "__main__":
    unittest.main(verbosity=2)
