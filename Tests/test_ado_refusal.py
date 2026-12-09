"""A refused Azure DevOps sign-in reads as a refusal in /env, never as "unreachable".

The tier probe asks ``az devops project list``. When the organization refuses the
identity, ``az`` says so in words -- ``TF400813``, ``AADSTS50020``, a 401 status,
or the sign-in page where JSON was asked for -- and ``tkEnv``'s ADO Add-on row has
named the refusal and the next step since the CLI learned to. The agent's probe
read the same answer as a bare failure, so the web UI's tracker card said the
service did not answer.

The cases are ONE table, ``Tests/fixtures/ado-refusal/table.json``, which
``tkTestToolkit -Environment`` runs the CLI's rule over too: the two halves read
the probe's answer the same way and say it in one sentence.

Run directly:  python3 Tests/test_ado_refusal.py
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
from _tracker_cli import unreachable  # noqa: E402

try:
    from fastapi.testclient import TestClient

    from agent.app import app
    from agent.core import ado_refusal, tier
    from agent.core import env as env_route
    from agent.core.env import _ado_access_check
except Exception as e:  # pragma: no cover - environment without the deps
    skip_module(f"cannot import the app ({type(e).__name__}: {e})")

client = TestClient(app)

TABLE = json.loads((PKG_ROOT / "Tests" / "fixtures" / "ado-refusal" / "table.json").read_text(encoding="utf-8"))
ORG = TABLE["org"]
SLUG = TABLE["slug"]
ROWS = TABLE["rows"]
NEXT_STEP = (
    f"sign in again (az login --allow-no-subscriptions), check spaces.{SLUG}.tenant,"
    " or az devops login with a personal access token"
    ' -- docs/modules/ado.md, "Signing in with a personal Microsoft account"'
)


def _run_read_for(row):
    """Stand in for ``run_read`` inside tier.py: the probe's one az call answers the row."""

    def run_read(cmd, timeout, **_kw):
        run_read.calls.append(cmd)
        if row.get("raises") == "timeout":
            raise subprocess.TimeoutExpired(cmd="az", timeout=timeout)
        return mock.Mock(returncode=row["exit"], stdout=row["stdout"], stderr=row["stderr"])

    run_read.calls = []
    return run_read


def _cfg():
    return {
        "org": ORG,
        "status": "active",
        "activeSpace": SLUG,
        "features": {},
        "spaces": [{"slug": SLUG, "name": "Live ADO", "status": "active", "org": ORG}],
    }


class TheTable(unittest.TestCase):
    def test_the_table_has_the_cases_the_card_names(self):
        reads = {(r["read"], r["code"]) for r in ROWS}
        for must in (
            ("refused", "TF400813"),
            ("refused", "AADSTS50020"),
            ("refused", "HTTP 401"),
            ("refused", "the sign-in page"),
            ("unreachable", None),
            ("reachable", None),
        ):
            self.assertIn(must, reads)
        self.assertTrue(any("merely contain 401" in r["case"] for r in ROWS), "the prose-401 row is gone")


class TheRule(unittest.TestCase):
    """probe_verdict over every row the CLI's Get-P20AdoProbeVerdict reads."""

    def test_every_row(self):
        for row in ROWS:
            if row.get("raises"):
                continue
            with self.subTest(case=row["case"]):
                self.assertEqual(
                    ado_refusal.probe_verdict(row["exit"], row["stdout"], row["stderr"]),
                    (row["read"], row["code"]),
                )

    def test_the_row_sentence(self):
        for row in ROWS:
            with self.subTest(case=row["case"]):
                self.assertEqual(ado_refusal.access_detail(ORG, row["read"], row["code"], SLUG), row["detail"])

    def test_the_next_step_names_the_space(self):
        self.assertEqual(ado_refusal.next_step(SLUG), NEXT_STEP)


class TheProbe(unittest.TestCase):
    """The tier probe keeps what it was told, behind the same cache as the answer."""

    def setUp(self):
        tier.probe_cache_clear()

    def tearDown(self):
        tier.probe_cache_clear()

    def test_every_row_through_the_probe(self):
        for row in ROWS:
            with self.subTest(case=row["case"]):
                tier.probe_cache_clear()
                stub = _run_read_for(row)
                with mock.patch.object(tier, "run_read", stub):
                    reachable = tier._probe_tracker_cached(ORG, refresh=True)
                self.assertEqual(len(stub.calls), 1, stub.calls)
                self.assertEqual(reachable, row["read"] == "reachable")
                self.assertEqual(tier.ado_refusal(ORG), row["code"] if row["read"] == "refused" else None)

    def test_clearing_the_cache_forgets_the_refusal(self):
        row = next(r for r in ROWS if r["code"] == "TF400813")
        with mock.patch.object(tier, "run_read", _run_read_for(row)):
            tier._probe_tracker_cached(ORG, refresh=True)
        self.assertEqual(tier.ado_refusal(ORG), "TF400813")
        tier.probe_cache_clear()
        self.assertIsNone(tier.ado_refusal(ORG))


class TheAccessRow(unittest.TestCase):
    def test_a_refusal_carries_its_code_and_next_step(self):
        row = _ado_access_check("active", ORG, False, "TF400813", SLUG)
        self.assertEqual(
            row,
            {
                "ok": False,
                "detail": next(r["detail"] for r in ROWS if r["code"] == "TF400813"),
                "refusal": {"code": "TF400813", "nextStep": NEXT_STEP},
            },
        )

    def test_no_refusal_is_the_row_it_always_was(self):
        unreachable_row = _ado_access_check("active", ORG, False, None, SLUG)
        self.assertEqual(unreachable_row, {"ok": False, "detail": "unreachable (acme)"})
        self.assertEqual(_ado_access_check("active", ORG, True, None, SLUG), {"ok": True, "detail": "connected (acme)"})

    def test_a_space_never_asked_has_no_refusal_to_carry(self):
        for status in ("local", "archive"):
            self.assertNotIn("refusal", _ado_access_check(status, ORG, False, "TF400813", SLUG))


class TheEnvRoute(unittest.TestCase):
    """GET /api/env over every row: the tracker row is the table's sentence."""

    def setUp(self):
        tier.probe_cache_clear()

    def tearDown(self):
        tier.probe_cache_clear()

    @unreachable("az")
    def test_every_row_through_env(self):
        for row in ROWS:
            with self.subTest(case=row["case"]):
                tier.probe_cache_clear()
                with (
                    mock.patch.object(env_route, "load_config", _cfg),
                    mock.patch.object(tier, "hub_root", lambda: PKG_ROOT),
                    mock.patch.object(tier, "shutil", mock.Mock(which=lambda _n: "/usr/bin/git")),
                    mock.patch.object(tier, "run_read", _run_read_for(row)),
                ):
                    body = client.get("/api/env?refresh=1").json()
                check = body["checks"]["adoReachable"]
                self.assertEqual(check["detail"], row["detail"])
                self.assertEqual(check["ok"], row["read"] == "reachable")
                if row["read"] == "refused":
                    self.assertEqual(check["refusal"], {"code": row["code"], "nextStep": NEXT_STEP})
                    self.assertNotIn("unreachable", check["detail"])
                else:
                    self.assertNotIn("refusal", check)

    @unreachable("az")
    def test_an_earlier_refusal_is_not_shown_when_no_probe_ran(self):
        """With no hub folder (or no git) _resolve_tier asks nothing: the row is the
        tier's unreachable, never the refusal a probe made earlier."""
        row = next(r for r in ROWS if r["code"] == "TF400813")
        with mock.patch.object(tier, "run_read", _run_read_for(row)):
            tier._probe_tracker_cached(ORG, refresh=True)
        self.assertEqual(tier.ado_refusal(ORG), "TF400813", "nothing was kept to go stale")
        asked = _run_read_for(row)
        with (
            mock.patch.object(env_route, "load_config", _cfg),
            mock.patch.object(tier, "hub_root", lambda: PKG_ROOT / "no-such-hub"),
            mock.patch.object(tier, "shutil", mock.Mock(which=lambda _n: "/usr/bin/git")),
            mock.patch.object(tier, "run_read", asked),
        ):
            body = client.get("/api/env?refresh=1").json()
        self.assertEqual(asked.calls, [], "the probe ran; this proves nothing")
        check = body["checks"]["adoReachable"]
        self.assertEqual(check, {"ok": False, "detail": "unreachable (acme)"})

    @unreachable("az")
    def test_no_git_is_the_same(self):
        row = next(r for r in ROWS if r["code"] == "AADSTS50020")
        with mock.patch.object(tier, "run_read", _run_read_for(row)):
            tier._probe_tracker_cached(ORG, refresh=True)
        with (
            mock.patch.object(env_route, "load_config", _cfg),
            mock.patch.object(tier, "hub_root", lambda: PKG_ROOT),
            mock.patch.object(tier, "shutil", mock.Mock(which=lambda _n: None)),
            mock.patch.object(tier, "run_read", _run_read_for(row)),
        ):
            body = client.get("/api/env?refresh=1").json()
        self.assertNotIn("refusal", body["checks"]["adoReachable"])
        self.assertEqual(body["checks"]["adoReachable"]["detail"], "unreachable (acme)")


if __name__ == "__main__":
    unittest.main()
