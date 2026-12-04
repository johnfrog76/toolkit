"""The Environment card's rows tell "never asked" from "tried and failed".

The owner, looking at an archived org whose card read "ADO unreachable" and
"0 active prompts" in red: "archive doesn't request at all, and local tried and
failed to get access." An archived org and a local one are never probed, so neither
can FAIL the ADO row; and an archived org is supposed to have nothing in flight.

Run:  python3 -m pytest Tests/test_env_org_state.py
"""

import sys
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from _skipguard import skip_module

try:
    from agent.core import env as env_module
    from agent.core.env import (
        INFO,
        _ado_access_check,
        _checks,
        _config_block,
        _git_history_check,
        _home_short,
        _identity_check,
        _Probe,
    )
except Exception as exc:  # pragma: no cover - a machine without the agent's deps
    skip_module(f"the agent's dependencies are not installed: {exc}")

URL = "https://dev.azure.com/YOUR-ADO-ORG"


class TheAdoAccessRow(unittest.TestCase):
    def test_an_archived_org_is_never_asked_so_it_cannot_fail(self):
        for url in (URL, ""):
            row = _ado_access_check("archive", url, False)
            self.assertTrue(row["ok"], row)
            self.assertEqual(row["detail"], "not contacted -- archived")
            self.assertNotIn("unreachable", row["detail"])
            # A check that cannot run is information, never counted (#689).
            self.assertIs(row[INFO], True)

    def test_a_local_org_is_never_asked_either(self):
        row = _ado_access_check("local", "", False)
        self.assertEqual((row["ok"], row["detail"], row[INFO]), (True, "not configured (expected)", True))

    def test_only_an_active_space_can_fail_and_it_says_which_way(self):
        # An active Space's row is a check: no `info` key, pass or fail.
        self.assertEqual(_ado_access_check("active", URL, False), {"ok": False, "detail": "unreachable (YOUR-ADO-ORG)"})
        self.assertEqual(_ado_access_check("active", "", False), {"ok": False, "detail": "no org URL configured"})
        self.assertEqual(_ado_access_check("active", URL, True), {"ok": True, "detail": "connected (YOUR-ADO-ORG)"})


class TheGitHistoryRow(unittest.TestCase):
    """A hub that is not a repository is the ordinary case; it fails only when git was wanted."""

    def test_no_repository_with_storesync_none_is_ok_and_says_why(self):
        row = _git_history_check(False, "none")
        self.assertTrue(row["ok"], row)
        self.assertIn("storeSync is 'none'", row["detail"])

    def test_no_repository_with_storesync_git_is_the_one_failure(self):
        row = _git_history_check(False, "git")
        self.assertFalse(row["ok"], row)
        self.assertIn("storeSync is 'git'", row["detail"])

    def test_a_repository_is_ok_either_way(self):
        for sync in ("git", "none"):
            self.assertEqual(_git_history_check(True, sync), {"ok": True, "detail": ".git found"})


class TheIdentityRow(unittest.TestCase):
    """Only Azure DevOps reads an identity, so without it an empty one is a note."""

    def test_no_identity_with_ado_off_is_a_note(self):
        row = _identity_check({"email": "", "source": ""}, False)
        self.assertEqual(row, {"ok": True, "detail": "not set -- only Azure DevOps uses it"})

    def test_no_identity_with_ado_on_is_a_failure_that_names_the_fix(self):
        row = _identity_check({"email": "", "source": ""}, True)
        self.assertFalse(row["ok"], row)
        self.assertIn("config.local.json", row["detail"])

    def test_an_identity_is_ok_and_says_where_it_came_from(self):
        row = _identity_check({"email": "me@example.com", "source": "config"}, False)
        self.assertEqual(row, {"ok": True, "detail": "me@example.com (from config)"})


class TheSwitcherList(unittest.TestCase):
    """/env's `spaces` keeps a retired Space; only `switcherSpaces` leaves it off."""

    def _block(self, active):
        cfg = {
            "spaces": [
                {"slug": "a", "name": "A", "status": "active"},
                {"slug": "gone", "name": "Gone", "status": "archive"},
            ],
            "activeSpace": active,
            "isDemoDismissed": False,
        }
        return _config_block(cfg)

    def test_a_retired_space_is_in_spaces_but_not_in_the_switcher(self):
        block = self._block("a")
        self.assertEqual([s["slug"] for s in block["spaces"]], ["a", "gone"])
        self.assertEqual(block["switcherSpaces"], ["a"])

    def test_the_retired_space_you_are_in_stays_in_the_switcher(self):
        self.assertEqual(self._block("gone")["switcherSpaces"], ["a", "gone"])


def _probe(active_count: int, **over) -> "_Probe":
    fields = {
        "prompts_readable": True,
        "prompts_writable": True,
        "git_history": True,
        "active_count": active_count,
        "tier": 1,
        "ado_reachable": True,
        "bridge_host": {"resolved": "pwsh", "path": "/usr/local/bin/pwsh"},
        "identity": {"email": "user@example.com", "source": "az"},
        "sign_in": {},
        **over,
    }
    return _Probe(**fields)


class TheChecksAndTheInformation(unittest.TestCase):
    """#689: the Environment panel counts only the rows that can fail. A row
    marked `info` is a fact -- the hub manifest, the Space's state and the
    active cards -- always ok and never counted. Active prompts was a check that
    failed at zero cards; a Space with no active cards is a normal state."""

    CFG = {"org": "https://github.com/someone", "status": "active", "storeSync": "git"}

    def _rows(self, active_count: int, status: str = "active", **over) -> dict:
        root = Path.home() / "hub"
        with (
            mock.patch.object(env_module, "hub_detail", return_value=f"{root} -- readable"),
            mock.patch.object(env_module, "hub_manifest_detail", return_value="no hub.json"),
            mock.patch.object(env_module, "hub_root", return_value=root),
            mock.patch.object(env_module, "hub_configured", return_value=True),
        ):
            return _checks({**self.CFG, "status": status}, _probe(active_count, **over), False)

    def test_the_information_rows_are_marked_and_always_ok(self):
        rows = self._rows(0)
        info = [k for k, r in rows.items() if r.get(INFO)]
        self.assertEqual(info, ["hubManifest", "activePrompts", "orgState"])
        for key in info:
            self.assertTrue(rows[key]["ok"], key)

    def test_the_tracker_row_is_a_check_only_where_it_can_run(self):
        """The table: archived and local are information (the count drops by
        one), active is a check whether it answered or not."""
        for status, reachable, is_info, ok in (
            ("archive", False, True, True),
            ("local", False, True, True),
            ("active", True, False, True),
            ("active", False, False, False),
        ):
            row = self._rows(1, status, ado_reachable=reachable)["adoReachable"]
            self.assertEqual((bool(row.get(INFO)), row["ok"]), (is_info, ok), status)
        counted = [k for k, r in self._rows(1, "local").items() if not r.get(INFO)]
        self.assertEqual(len(counted), 6)

    def test_every_other_row_is_a_check_and_none_is_marked(self):
        checks = [k for k, r in self._rows(3).items() if not r.get(INFO)]
        self.assertEqual(
            checks,
            [
                "promptsVolume",
                "promptsWritable",
                "configLoaded",
                "gitHistory",
                "adoReachable",
                "identity",
                "bridgeHost",
            ],
        )

    def test_zero_active_cards_is_not_a_failure_in_any_space(self):
        for status in ("active", "local", "archive"):
            row = self._rows(0, status)["activePrompts"]
            self.assertTrue(row["ok"], (status, row))
            self.assertEqual(row["count"], 0)

    def test_the_count_travels_as_a_number(self):
        row = self._rows(3)["activePrompts"]
        self.assertEqual((row["count"], row["detail"]), (3, "3 active prompts"))
        self.assertEqual(self._rows(1)["activePrompts"]["detail"], "1 active prompt")

    def test_the_hub_folder_row_carries_the_folder_with_the_home_written_as_a_tilde(self):
        row = self._rows(1)["promptsVolume"]
        self.assertEqual(row["path"], str(Path("~") / "hub"))
        self.assertEqual(_home_short(Path("/elsewhere/hub")), str(Path("/elsewhere/hub")))
        self.assertEqual(_home_short(Path.home()), "~")

    def test_a_failing_check_still_fails(self):
        rows = self._rows(2, prompts_writable=False, bridge_host={"resolved": None, "path": ""})
        self.assertFalse(rows["promptsWritable"]["ok"])
        self.assertFalse(rows["bridgeHost"]["ok"])
        # The bridge host has no setting, so its sentence carries the fix.
        self.assertEqual(rows["bridgeHost"]["detail"], "no pwsh or powershell on PATH -- install PowerShell 7")

    def test_no_sentence_names_the_home_folder(self):
        """The hub and the bridge host are written with home as `~` in their
        sentences too: the panel draws them, and a page never shows a user path."""
        host = str(Path.home() / ".dotnet" / "tools" / "pwsh")
        rows = self._rows(1, bridge_host={"resolved": "pwsh", "path": host})
        self.assertEqual(rows["promptsVolume"]["detail"], f"{Path('~') / 'hub'} -- readable")
        short = str(Path("~") / ".dotnet" / "tools" / "pwsh")
        self.assertEqual(rows["bridgeHost"]["detail"], f"pwsh ({short})")
        self.assertEqual(rows["bridgeHost"]["path"], short)
        for key, row in rows.items():
            self.assertNotIn(str(Path.home()), row["detail"], key)
