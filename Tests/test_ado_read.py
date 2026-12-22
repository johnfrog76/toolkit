"""A failed Azure DevOps read is a failure, never an empty list.

``/work-items`` (My Work) and ``/prs`` (My Pull Requests) read Azure DevOps
through ``az``. An answer with nothing in it is ``[]``; exit 0 with no output at
all is the shape of a read that did not happen, and so is an answer that is
JSON but not a list (an error object). A row with no id is skipped, with a
line in the log, and the rows beside it still show. The panel used to draw both as
"No ADO work items assigned to you", with the command and its exit code under
it. Now the response says which, in ``ok``, and a failed read's ``reason`` is
what to do next -- the command, its target and its exit code are the log's.

The cases are ONE table, ``Tests/fixtures/ado-read/table.json``, which
``Tests/Test-MyWork.ps1`` types ``MyWork`` and ``MyPRs`` over too: the two
halves read the same answer the same way.

Run directly:  python3 Tests/test_ado_read.py
Under pytest:  python3 -m pytest Tests/
"""

import json
import subprocess
import sys
import unittest
from pathlib import Path
from unittest import mock

PKG_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(PKG_ROOT))
sys.path.insert(0, str(Path(__file__).resolve().parent))  # Tests/, for _skipguard

from _skipguard import skip_module  # noqa: E402

try:
    from fastapi.testclient import TestClient
    from test_accounting_reasons import _az_that, _cfg, _Tier1

    from agent.ado import accounting
    from agent.app import app
    from agent.core import child
except Exception as e:  # pragma: no cover - environment without the deps
    skip_module(f"cannot import the app ({type(e).__name__}: {e})")

client = TestClient(app)

TABLE = json.loads((PKG_ROOT / "Tests" / "fixtures" / "ado-read" / "table.json").read_text(encoding="utf-8"))
ROWS = TABLE["rows"]
SAID = {"signIn": accounting.ADO_NO_ANSWER_REASON, "missing": accounting.AZ_MISSING_REASON}
ROUTES = (("/api/work-items", "items", "boards query"), ("/api/prs", "prs", "repos pr list"))
# The field a row's id is read from, per route -- the table's listing row carries both.
ID_FIELD = {"/api/work-items": "id", "/api/prs": "pullRequestId"}


def _az_for(row):
    if row["raises"] == "timeout":
        return _az_that(raises=subprocess.TimeoutExpired(cmd="az", timeout=30))
    if row["raises"] == "missing":
        return _az_that(raises=FileNotFoundError("az"))
    return _az_that(returncode=row["exit"], stdout=row["stdout"], stderr=row["stderr"])


class _FakedWindows:
    """A row marked ``windows`` read as the agent reads on Windows: az is a
    .cmd found on the PATH, run through the shell, and the shell's own answer
    is what the row holds."""

    def __init__(self, row):
        self.row = row

    def __enter__(self):
        self._patches = []
        if self.row.get("windows"):
            self._patches = [
                mock.patch.object(child.platform, "system", return_value="Windows"),
                mock.patch.object(child.shutil, "which", return_value="C:\\az\\az.cmd"),
            ]
        for p in self._patches:
            p.start()

    def __exit__(self, *exc):
        for p in self._patches:
            p.stop()
        return False


class TheTable(unittest.TestCase):
    def test_the_table_has_the_cases_the_card_names(self):
        cases = {r["case"] for r in ROWS}
        for must in (
            "exit 0 with []",
            "exit 0 with no output",
            "exit 0 with a JSON object",
            "a list whose rows lack an id",
            "a non-zero exit with stderr",
            "a timeout",
            "az not installed",
        ):
            self.assertIn(must, cases)
        for r in ROWS:
            self.assertIn(r["read"], ("empty", "rows", "failed"), r)
            self.assertEqual(bool(r["said"]), r["read"] == "failed", r)
            self.assertEqual("shown" in r, r["read"] == "rows", r)

    def test_every_row_reads_as_the_table_says_on_both_routes(self):
        for route, key, verb in ROUTES:
            for row in ROWS:
                with self.subTest(route=route, case=row["case"]):
                    with (
                        _Tier1(_cfg(), _az_for(row)),
                        _FakedWindows(row),
                        mock.patch.object(accounting.log_writer, "write_log") as log,
                    ):
                        body = client.get(route).json()
                    if row["read"] == "rows":
                        self.assertTrue(body["ok"], body)
                        self.assertIsNone(body["reason"], "a list with rows in it carries no reason")
                        self.assertEqual(body["count"], row["shown"], body)
                        self.assertEqual([r["title"] for r in body[key]], ["Has an id"], body)
                        skipped = [str(c.args[2]) for c in log.call_args_list if c.args[0] == "WARN"]
                        self.assertTrue(
                            any(f"`az {verb}`" in s and f"no {ID_FIELD[route]}" in s for s in skipped),
                            f"the skipped row has its line in the log: {skipped}",
                        )
                        continue
                    self.assertEqual(body["count"], 0)
                    self.assertEqual(body[key], [])
                    if row["read"] == "empty":
                        self.assertTrue(body["ok"], body)
                        self.assertIsNone(body["reason"], "an answer with nothing in it is the plain empty state")
                        continue
                    self.assertFalse(body["ok"], body)
                    self.assertEqual(body["reason"], SAID[row["said"]])
                    # No tool output in the sentence: no command, no exit code.
                    self.assertNotIn(f"`az {verb}`", body["reason"])
                    self.assertNotIn("exit code", body["reason"])
                    # ...it is the log's, whole.
                    logged = " ".join(str(c.args[2]) for c in log.call_args_list if c.args[0] in ("WARN", "ERR"))
                    if row["raises"] != "missing" and not row.get("windows"):
                        self.assertIn(f"`az {verb}`", logged)
                    if row["stderr"] and not row.get("windows"):
                        self.assertIn(row["stderr"].splitlines()[0][:200], logged)
                    if row["raises"] == "" and not row["stdout"] and row["exit"] == 0:
                        self.assertIn("exit code 0, no output", logged)


class TheDashboardReadsTheSameTable(unittest.TestCase):
    """``/dashboard`` (its pull-request and work-item counts) and
    ``/dashboard/pipelines/{project}`` read the same answers the same way as
    ``/work-items`` and ``/prs``: ``ok`` says whether the read happened, and a
    failed read's ``reason`` is the same sentence, the command the log's."""

    PIPELINES = "/api/dashboard/pipelines/Demo?repo=WebApp"

    def _read(self, row, route):
        with (
            _Tier1(_cfg(), _az_for(row)),
            _FakedWindows(row),
            mock.patch.object(accounting.log_writer, "write_log") as log,
        ):
            body = client.get(route).json()
        logged = " ".join(str(c.args[2]) for c in log.call_args_list if c.args[0] in ("WARN", "ERR"))
        return body, logged

    def _failed_as_the_table_says(self, row, body, logged, verb):
        self.assertFalse(body["ok"], body)
        self.assertEqual(body["reason"], SAID[row["said"]])
        self.assertNotIn(f"`az {verb}`", body["reason"])
        self.assertNotIn("exit code", body["reason"])
        self.assertNotIn("Demo", body["reason"], "the project the read was asked about is the log's")
        if row["raises"] != "missing" and not row.get("windows"):
            self.assertIn(f"`az {verb}`", logged)
            self.assertIn("Demo", logged)
        if row["stderr"] and not row.get("windows"):
            self.assertIn(row["stderr"].splitlines()[0][:200], logged)
        if row["raises"] == "" and not row["stdout"] and row["exit"] == 0:
            self.assertIn("exit code 0, no output", logged)

    def test_every_row_reads_as_the_table_says_on_the_dashboard(self):
        for row in ROWS:
            with self.subTest(case=row["case"]):
                body, logged = self._read(row, "/api/dashboard")
                if row["read"] == "failed":
                    self.assertEqual((body["pr_count"], body["work_item_count"]), (0, 0))
                    self._failed_as_the_table_says(row, body, logged, "boards query")
                    continue
                self.assertTrue(body["ok"], body)
                self.assertIsNone(body["reason"], body)
                shown = row.get("shown", 0)
                self.assertEqual((body["pr_count"], body["work_item_count"]), (shown, shown), body)

    def test_every_row_reads_as_the_table_says_on_the_pipelines(self):
        for row in ROWS:
            with self.subTest(case=row["case"]):
                body, logged = self._read(row, self.PIPELINES)
                if row["read"] == "failed":
                    self.assertEqual(body["runs"], [])
                    self._failed_as_the_table_says(row, body, logged, "pipelines runs list")
                    continue
                self.assertTrue(body["ok"], body)
                self.assertIsNone(body["reason"], body)
                self.assertEqual(len(body["runs"]), row.get("shown", 0), body)
                if row["read"] == "rows":
                    self.assertEqual([r["build_id"] for r in body["runs"]], [7], body)
                    self.assertIn("no id", logged, "the skipped run has its line in the log")

    def test_no_projects_is_ok_with_its_reason_on_the_dashboard(self):
        with _Tier1(_cfg(projects=[]), _az_that(stdout="[]")):
            body = client.get("/api/dashboard").json()
        self.assertTrue(body["ok"])
        self.assertIn("No projects configured for demo", body["reason"])

    def test_a_missing_identity_leads_but_the_read_still_failed_on_the_dashboard(self):
        with (
            _Tier1(_cfg(email=""), _az_that(returncode=0, stdout="")),
            mock.patch.object(accounting, "resolve_identity", lambda: ("", "")),
        ):
            body = client.get("/api/dashboard").json()
        self.assertFalse(body["ok"])
        self.assertIn("identity", body["reason"].lower())


class ExplainedEmptyIsNotAFailure(unittest.TestCase):
    """An empty list with a reason the reader can fix is read, not failed."""

    def test_no_projects_is_ok_with_its_reason(self):
        for route, _key, _verb in ROUTES:
            with self.subTest(route=route), _Tier1(_cfg(projects=[]), _az_that(stdout="[]")):
                body = client.get(route).json()
            self.assertTrue(body["ok"])
            self.assertIn("No projects configured for demo", body["reason"])

    def test_a_failure_beside_rows_is_not_a_failed_list(self):
        def run(cmd, **kw):
            if "One" in cmd:
                row = {"id": 7, "fields": {"System.Title": "x", "System.TeamProject": "One"}}
                return mock.Mock(returncode=0, stdout=json.dumps([row]), stderr="")
            return mock.Mock(returncode=0, stdout="", stderr="")

        cfg = _cfg(projects=[{"name": "One"}, {"name": "Two"}])
        with _Tier1(cfg, run):
            body = client.get("/api/work-items").json()
        self.assertEqual(body["count"], 1)
        self.assertTrue(body["ok"])
        self.assertIsNone(body["reason"])

    def test_a_missing_identity_leads_but_the_read_still_failed(self):
        with _Tier1(_cfg(email=""), _az_that(returncode=0, stdout="")):
            body = client.get("/api/work-items").json()
        self.assertFalse(body["ok"])
        self.assertIn("identity", body["reason"].lower())


if __name__ == "__main__":
    unittest.main()
