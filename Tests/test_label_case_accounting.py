"""The tracker accounting reads an issue's labels the way GitHub names them.

A label's name is case-insensitive on GitHub, so ``Bug``, ``Enhancement`` and
``Sev2`` are the labels ``bug``, ``enhancement`` and ``sev2``. The accounting
reads the type labels (``accounting._LABEL_TO_TYPE``) and the severity names (the
triage ceremony's, ``Config/ceremonies.json``) through one rule, and answers the
configured name. Pinned over every place that reads them: the work-items list,
the issue detail, the pane report and the Studio ledger's report.

No network: ``subprocess.run`` is stubbed and answers like gh.

Run:  python3 -m pytest Tests/test_label_case_accounting.py
"""

import json
import subprocess
import sys
import unittest
from pathlib import Path
from unittest import mock

PKG_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(PKG_ROOT))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from _skipguard import skip_module  # noqa: E402

try:
    from agent.ado import accounting
    from agent.studio import ledger
except Exception as exc:  # pragma: no cover - environment without the deps
    skip_module(f"cannot import the app ({type(exc).__name__}: {exc})")

ORG = "https://github.com/johnfrog76/toolkit"
OWN_SEVERITIES = {"triage": {"severities": ["p1", "p2"]}}

# Open issues, labels as typed: the shipped lower case, then the same names in
# another case, then other severity names in the triage ceremony, in both cases.
OPEN = [
    ["bug", "sev1"],
    ["Bug", "Sev2"],
    ["Enhancement"],
    ["FEATURE", "SEV3"],
    ["P1", "enhancement"],
    ["p2"],
    [],
]


def _row(number: int, labels: list[str]) -> dict:
    return {
        "number": number,
        "title": f"t{number}",
        "state": "OPEN",
        "labels": [{"name": n} for n in labels],
        "milestone": None,
        "closedAt": None,
        "updatedAt": "2026-09-26T00:00:00Z",
        "url": f"https://github.com/johnfrog76/toolkit/issues/{number}",
        "assignees": [],
    }


def _node(label_sets: list[list[str]]) -> dict:
    return {
        "open": {"totalCount": len(label_sets)},
        "closed": {"totalCount": 0},
        "openRows": {
            "pageInfo": {"hasNextPage": False, "endCursor": None},
            "nodes": [{"labels": {"nodes": [{"name": n} for n in ls]}, "milestone": None} for ls in label_sets],
        },
        "recentRows": {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": []},
    }


def _pane_report() -> accounting.IssueReport:
    rows = [_row(i + 1, ls) for i, ls in enumerate(OPEN)]

    def fake_run(argv, **_kw):
        return subprocess.CompletedProcess(argv, 0, stdout=json.dumps(rows), stderr="")

    with mock.patch.object(accounting.subprocess, "run", side_effect=fake_run):
        return accounting._github_issue_report(ORG, [])


def _ledger_report() -> accounting.IssueReport:
    return ledger.issue_report(["johnfrog76/toolkit"], {"johnfrog76/toolkit": _node(OPEN)}, {})


class TheReports(unittest.TestCase):
    """The pane's report and the ledger's count one backlog, one way."""

    def _both(self):
        return {"pane": _pane_report(), "ledger": _ledger_report()}

    def test_a_label_in_another_case_counts_as_the_configured_one(self):
        for name, rep in self._both().items():
            with self.subTest(reader=name):
                self.assertEqual(rep.sev, {"sev1": 1, "sev2": 1, "sev3": 1})
                self.assertEqual(rep.kind, {"bug": 2, "feat": 2})

    def test_other_severity_names_in_the_ceremony_are_counted(self):
        with mock.patch("agent.solitaire.standup.ceremonies", return_value=OWN_SEVERITIES):
            for name, rep in self._both().items():
                with self.subTest(reader=name):
                    self.assertEqual(rep.sev, {"p1": 1, "p2": 1})


class TheKinds(unittest.TestCase):
    def test_the_work_items_list_reads_the_type_label_in_any_case(self):
        rows = [_row(1, ["bug"]), _row(2, ["Bug"]), _row(3, ["Enhancement"]), _row(4, ["x"])]

        def fake_run(argv, **_kw):
            return subprocess.CompletedProcess(argv, 0, stdout=json.dumps(rows), stderr="")

        with mock.patch.object(accounting.subprocess, "run", side_effect=fake_run):
            resp = accounting._github_work_items(ORG, [], True)
        self.assertEqual({i.id: i.type for i in resp.items}, {1: "Bug", 2: "Bug", 3: "Feature", 4: "Issue"})

    def test_the_issue_detail_reads_the_type_label_in_any_case(self):
        got = {}
        for number, labels in ((1, ["bug"]), (2, ["Bug"]), (3, ["Enhancement"])):
            view = {**_row(number, labels), "body": "", "author": {"login": "a"}, "createdAt": "2026-09-01T00:00:00Z"}

            def fake_run(argv, view=view, **_kw):
                out = json.dumps(view) if argv[1] == "issue" else "[]"
                return subprocess.CompletedProcess(argv, 0, stdout=out, stderr="")

            with mock.patch.object(accounting.subprocess, "run", side_effect=fake_run):
                got[number] = accounting._github_issue_detail(ORG, [], number, "").kind
        self.assertEqual(got, {1: "Bug", 2: "Bug", 3: "Feature"})


if __name__ == "__main__":
    unittest.main()
