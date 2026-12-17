"""A Space's checkout on this machine (spaceCheckouts.<slug>.path, #146).

The agent's half: agent/core/checkout.py reads the configured path and checks it
names a clone of the Space's repository -- the rule the CLI's resolver applies to
the same path first (Scripts/Resolve-SpaceCheckout.ps1). The path and origin rules
are held to the CLI's by Tests/fixtures/space-checkout/table.json, which
tkTestToolkit -Design asserts too. GET /api/design carries the answer for the
Design tab, read fresh on every request; the setting comes from config.local.json
only. docs/CONFIGURATION.md, "A Space's checkout on this machine".

Run:  python3 -m pytest Tests/test_space_checkout.py
"""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

PKG_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(PKG_ROOT))
sys.path.insert(0, str(Path(__file__).resolve().parent))
from _skipguard import skip_module  # noqa: E402

try:
    from fastapi.testclient import TestClient

    from agent.ado import design
    from agent.app import app
    from agent.core import checkout, config
except Exception as e:  # pragma: no cover
    skip_module(f"cannot import the app ({type(e).__name__}: {e})")

TABLE = json.loads((PKG_ROOT / "Tests/fixtures/space-checkout/table.json").read_text(encoding="utf-8"))


def _git(path: Path, *args: str) -> None:
    subprocess.run(["git", "-C", str(path), *args], check=True, capture_output=True)


class TheSharedTable(unittest.TestCase):
    def test_a_path_as_written(self):
        # What counts as absolute is the platform's: a row that carries "os" runs
        # only there, a row without one runs everywhere, and any other value fails.
        here = "windows" if os.name == "nt" else "posix"
        for row in TABLE["paths"]:
            with self.subTest(written=row["written"]):
                self.assertIn(row.get("os", here), ("posix", "windows"), "a row's os is posix, windows or absent")
                if row.get("os", here) != here:
                    continue
                if "home" in row:
                    want = str(Path.home() / row["home"]) if row["home"] else str(Path.home())
                else:
                    want = row["expect"]
                self.assertEqual(checkout.checkout_path(row["written"]), want)

    def test_a_trailing_separator_is_taken_off_and_a_root_keeps_its_own(self):
        # Both separators named, as Windows reads a path, so its rows run here.
        for row in TABLE["trailing"]:
            with self.subTest(path=row["path"]):
                self.assertEqual(checkout.trim_trailing_separator(row["path"], "\\/"), row["expect"])

    def test_the_repository_a_remote_names(self):
        for row in TABLE["origins"]:
            with self.subTest(url=row["url"]):
                self.assertEqual(checkout.origin_repo(row["url"]), row["repo"])

    def test_the_repository_an_azure_devops_remote_names(self):
        for row in TABLE["adoOrigins"]:
            with self.subTest(url=row["url"]):
                self.assertEqual(checkout.ado_origin_repo(row["url"]), row["repo"])

    def test_the_one_repository_a_space_names(self):
        for row in TABLE["targets"]:
            with self.subTest(org=row["org"], projects=row["projects"]):
                self.assertEqual(checkout.checkout_target(row["org"], row["projects"]), row["repo"])

    def test_a_clone_answers_for_the_space_whose_repository_it_is(self):
        for row in TABLE["clones"]:
            with self.subTest(org=row["org"], origin=row["origin"]):
                target = checkout.checkout_target(row["org"], row["projects"])
                hit = bool(target) and checkout.any_origin_repo(row["origin"], target).lower() == target.lower()
                self.assertEqual(hit, row["match"])

    def test_the_search_after_the_configured_path(self):
        # The nav shortcuts' paths by name ignoring case, then <wsRoot>/<repo
        # name>. A row whose wsRoot joins with the platform's separator carries os.
        here = "windows" if os.name == "nt" else "posix"
        for row in TABLE["search"]:
            with self.subTest(row=row):
                self.assertIn(row.get("os", here), ("posix", "windows"), "a row's os is posix, windows or absent")
                if row.get("os", here) != here:
                    continue
                cfg = {"navAliases": row["aliases"], "wsRoot": row["wsRoot"]}
                self.assertEqual(checkout.search_candidates(cfg, row["repo"]), row["expect"])

    def test_a_nav_key_that_still_carries_the_prefix(self):
        for row in TABLE["bareKeys"]:
            with self.subTest(row=row):
                self.assertEqual(config.bare_alias_key(row["key"], row["prefix"]), row["expect"])

    def test_a_match_ignores_case(self):
        for row in TABLE["matches"]:
            with self.subTest(row=row):
                same = bool(row["origin"]) and row["origin"].lower() == row["space"].lower()
                self.assertEqual(same, row["match"])


class TheConfiguredCheckout(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.base = Path(self._tmp.name).resolve()
        self.clone = self.base / "clone"
        (self.clone / "design").mkdir(parents=True)
        _git(self.base, "init", "-q", str(self.clone))
        _git(self.clone, "remote", "add", "origin", "git@github.com:o/r.git")

    def tearDown(self):
        self._tmp.cleanup()

    def ask(self, written, repo="o/r"):
        cfg = {"spaceCheckouts": {"prod": {"path": written}} if written is not None else {}}
        return checkout.space_checkout("prod", repo, cfg)

    def test_unset_is_not_ready_and_says_nothing(self):
        got = self.ask(None)
        self.assertEqual(
            (got.space, got.key, got.path, got.ready, got.reason), ("prod", "spaceCheckouts.prod.path", "", False, "")
        )

    def test_a_clone_of_the_repo_is_ready_from_any_folder_inside_it(self):
        for written in (str(self.clone), str(self.clone / "design")):
            got = self.ask(written, repo="O/R")
            self.assertTrue(got.ready, got.reason)
            self.assertEqual(Path(got.root).resolve(), self.clone)

    def test_every_reason_names_the_setting(self):
        other = self.base / "other"
        other.mkdir()
        cases = {
            "relative/path": "neither an absolute path nor under ~",
            str(self.base / "missing"): "not a folder on this machine",
            str(other): "not inside a git repository",
        }
        for written, words in cases.items():
            got = self.ask(written)
            self.assertFalse(got.ready)
            self.assertIn("spaceCheckouts.prod.path", got.reason)
            self.assertIn(words, got.reason)
        got = self.ask(str(self.clone), repo="o/other")
        self.assertFalse(got.ready)
        self.assertIn("is a clone of o/r, not o/other", got.reason)
        _git(self.clone, "remote", "set-url", "origin", "https://gitlab.com/o/r.git")
        self.assertIn("its origin is not on GitHub", self.ask(str(self.clone)).reason)

    def test_a_clone_of_an_azure_devops_repo_is_ready(self):
        for url in (
            "https://dev.azure.com/acme/proj/_git/repo",
            "git@ssh.dev.azure.com:v3/acme/proj/repo",
            "ssh://git@ssh.dev.azure.com/v3/acme/proj/repo.git",
            "https://acme.visualstudio.com/DefaultCollection/proj/_git/repo.git",
        ):
            _git(self.clone, "remote", "set-url", "origin", url)
            got = self.ask(str(self.clone), repo="acme/proj/repo")
            self.assertTrue(got.ready, got.reason)
        got = self.ask(str(self.clone), repo="acme/proj/other")
        self.assertFalse(got.ready)
        self.assertIn("is a clone of acme/proj/repo, not acme/proj/other", got.reason)
        _git(self.clone, "remote", "set-url", "origin", "git@github.com:o/r.git")
        self.assertIn("its origin is not on Azure DevOps", self.ask(str(self.clone), repo="acme/proj/repo").reason)


class TheConfigLayer(unittest.TestCase):
    """config.local.json's spaceCheckouts reaches load_config; the shipped file never does."""

    def test_only_this_machine_names_a_checkout(self):
        with tempfile.TemporaryDirectory() as tmp:
            local = Path(tmp) / "config.local.json"
            local.write_text(json.dumps({"spaceCheckouts": {"prod": {"path": "/srv/r"}}}), encoding="utf-8")
            env = {k: v for k, v in os.environ.items() if k != "PROMPTS_ROOT"}
            with mock.patch.dict(os.environ, env, clear=True), mock.patch.object(config, "LOCAL_CONFIG_PATH", local):
                cfg = config.load_config()
            self.assertEqual(cfg["spaceCheckouts"], {"prod": {"path": "/srv/r"}})
            self.assertEqual(checkout.configured_checkout("prod", cfg), "/srv/r")
        default = json.loads((PKG_ROOT / "config.default.json").read_text(encoding="utf-8"))
        self.assertNotIn("spaceCheckouts", default, "a path is this machine's; the shipped config never names one")


class TheDesignRoute(unittest.TestCase):
    """GET /api/design carries the active Space's checkout, fresh on every request,
    and reads the listing from the clone once the checkout is ready."""

    def setUp(self):
        design.clear_cache()
        self.client = TestClient(app)

    def test_the_listing_carries_the_checkout_of_the_space_you_are_in(self):
        listed = design.DesignListResponse(repo="o/r", source="github")
        local = design.DesignListResponse(repo="o/r", source="checkout")
        roots = []
        answers = [
            checkout.SpaceCheckout(key="spaceCheckouts.prod.path"),
            checkout.SpaceCheckout(key="spaceCheckouts.prod.path", path="/c", root="/c", ready=True),
        ]
        calls = []

        def fake(slug, repo, cfg=None):
            calls.append((slug, repo))
            return answers[len(calls) - 1]

        with (
            mock.patch.object(design, "repo_gate", return_value="o/r"),
            mock.patch.object(design, "list_design", return_value=listed),
            mock.patch.object(design, "list_design_local", side_effect=lambda repo, root: roots.append(root) or local),
            mock.patch.object(design, "load_config", return_value={"activeSpace": "prod"}),
            mock.patch.object(
                design, "resolve_dirs", return_value=(Path("/nowhere/current"), Path("/nowhere/archive"))
            ),
            mock.patch.object(design, "space_checkout", side_effect=fake),
        ):
            first = self.client.get("/api/design").json()
            second = self.client.get("/api/design").json()
        self.assertEqual(calls, [("prod", "o/r"), ("prod", "o/r")])
        self.assertFalse(first["checkout"]["ready"])
        self.assertEqual(first["checkout"]["key"], "spaceCheckouts.prod.path")
        self.assertTrue(second["checkout"]["ready"])
        # Not ready: GitHub's listing. Ready: the clone's, at its top level.
        self.assertEqual((first["source"], second["source"]), ("github", "checkout"))
        self.assertEqual(roots, [Path("/c")])


if __name__ == "__main__":
    unittest.main()


class TheSearchedCheckout(unittest.TestCase):
    """With no usable configured path, a clone under a nav shortcut or at
    <wsRoot>/<repo name> answers, as the CLI's Releases and MoveDesign find it."""

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.base = Path(self._tmp.name).resolve()
        self.clone = self.base / "ws" / "r"
        self.clone.mkdir(parents=True)
        _git(self.base, "init", "-q", str(self.clone))
        _git(self.clone, "remote", "add", "origin", "https://github.com/o/r.git")
        self.other = self.base / "other"
        self.other.mkdir()
        _git(self.base, "init", "-q", str(self.other))
        _git(self.other, "remote", "add", "origin", "https://github.com/o/elsewhere.git")

    def tearDown(self):
        self._tmp.cleanup()

    def ask(self, configured=None, aliases=None, ws_root=""):
        cfg = {
            "spaceCheckouts": {"prod": {"path": configured}} if configured is not None else {},
            "navAliases": aliases or {},
            "wsRoot": ws_root,
        }
        return checkout.space_checkout("prod", "o/r", cfg)

    def test_a_nav_shortcut_names_the_clone(self):
        got = self.ask(aliases={"Other": str(self.other), "Product": str(self.clone)})
        self.assertEqual((got.ready, got.source, got.path, got.reason), (True, "found", "", ""))
        self.assertEqual(Path(got.root).resolve(), self.clone)

    def test_the_workspace_root_names_the_clone(self):
        got = self.ask(ws_root=str(self.base / "ws"))
        self.assertEqual((got.ready, got.source), (True, "found"))
        self.assertEqual(Path(got.root).resolve(), self.clone)

    def test_the_configured_path_comes_first(self):
        got = self.ask(configured=str(self.clone), aliases={"Other": str(self.other)})
        self.assertEqual((got.ready, got.source), (True, "configured"))

    def test_a_configured_path_that_is_not_the_clone_is_passed_over(self):
        got = self.ask(configured=str(self.other), aliases={"Product": str(self.clone)})
        self.assertEqual((got.ready, got.source, got.reason), (True, "found", ""))
        self.assertEqual(got.path, str(self.other))

    def test_with_no_clone_anywhere_the_reason_is_the_configured_paths(self):
        got = self.ask(configured=str(self.other), aliases={"Other": str(self.other)}, ws_root=str(self.base))
        self.assertFalse(got.ready)
        self.assertEqual(got.source, "")
        self.assertIn("spaceCheckouts.prod.path", got.reason)
        self.assertIn("is a clone of o/elsewhere, not o/r", got.reason)
        unset = self.ask(aliases={"Other": str(self.other)})
        self.assertEqual((unset.ready, unset.reason), (False, ""))

    def test_a_relative_shortcut_is_not_searched(self):
        got = self.ask(aliases={"Rel": "ws/r"})
        self.assertFalse(got.ready)


class TheNavShortcutsInConfig(unittest.TestCase):
    def test_the_shipped_table_then_this_machine_bare_keyed(self):
        defaults = {"aliases": {"Hub": {"path": ""}, "Repos": {"path": ""}}}
        local = {
            "aliases": {"tkRepos": {"path": "/srv/repos"}, "Mine": {"path": "/srv/mine"}, "Hub": {"display": False}}
        }
        self.assertEqual(
            config.nav_aliases(defaults, local, "tk"),
            {"Hub": "", "Repos": "/srv/repos", "Mine": "/srv/mine"},
        )
