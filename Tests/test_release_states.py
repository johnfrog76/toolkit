"""A release title's state: ``release_states`` and the Backlog's ``releases``.

The rule is one shared table, ``Tests/fixtures/parsers/release-states.json``,
which ``tkTestToolkit -Releases`` asserts from the CLI's half
(``Get-P20ReleaseStates``): shipped for a tag the clone has, in progress for the
next release, planned for a plan after it, and no state otherwise. The agent
reads a card's state from the clone's commits (``card_shipped``), as Releases does,
so a card a release tag already holds names no plan in either half.

The Backlog serves the states as ``releases``, from the clone's local tags --
three local git reads, none fetching: the configured checkout's two, then
``git for-each-ref`` -- and an empty map where there is no clone to read.

Run:  python3 -m pytest Tests/test_release_states.py
"""

import json
import shutil
import subprocess
import sys
import tempfile
import threading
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
    from agent.core import git_history
    from agent.core.checkout import SpaceCheckout
    from agent.core.consts import rituals_release_states, rituals_release_walk_failed
    from agent.core.git_history import clear_release_walks, release_hash_read
    from agent.core.parsers import card_commit_hashes, card_shipped, release_states, release_version
except Exception as exc:  # pragma: no cover
    skip_module(f"the agent's dependencies are not installed: {exc}")

TABLE = json.loads((PKG_ROOT / "Tests/fixtures/parsers/release-states.json").read_text(encoding="utf-8"))
SHIPPED = json.loads((PKG_ROOT / "Tests/fixtures/parsers/card-shipped.json").read_text(encoding="utf-8"))
HASHES = json.loads((PKG_ROOT / "Tests/fixtures/parsers/card-commit-hashes.json").read_text(encoding="utf-8"))
GH_ORG = "https://github.com/someone/product"


class TheSharedTable(unittest.TestCase):
    def test_every_row(self):
        for row in TABLE["rows"]:
            with self.subTest(row=row["name"]):
                got = release_states(row["titles"], row["files"], row["cards"], row["tags"])
                self.assertEqual(got, row["expected"])

    def test_the_words_are_the_contracts(self):
        words = set(rituals_release_states())
        for row in TABLE["rows"]:
            self.assertLessEqual(set(row["expected"].values()), words, row["name"])

    def test_the_table_has_a_row_for_every_state_and_the_shipped_card(self):
        seen = {s for row in TABLE["rows"] for s in row["expected"].values()}
        self.assertEqual(seen, set(rituals_release_states()))
        self.assertTrue(any(row["expected"] == {} for row in TABLE["rows"]))
        self.assertTrue(any(c.get("state") == "shipped" for row in TABLE["rows"] for c in row["cards"]))
        self.assertTrue(any(c.get("state") == "unreleased" for row in TABLE["rows"] for c in row["cards"]))

    def test_a_version_sorts_by_number_not_by_name(self):
        self.assertLess(release_version("v1.9.0"), release_version("v1.10.0"))
        self.assertIsNone(release_version("v1.2.0-rc.1"))
        self.assertIsNone(release_version("1.2.0-rc.1"))
        self.assertIsNone(release_version("V1.2.0"))
        # A tag with no v is the same version as one with it.
        self.assertEqual(release_version("1.10.0"), release_version("v1.10.0"))
        self.assertLess(release_version("1.9.0"), release_version("v1.10.0"))
        self.assertIsNone(release_version("v2147483648.0.0"))
        self.assertEqual(release_version("v2147483647.0.0"), (2147483647, 0, 0))


class TheCardsHashes(unittest.TestCase):
    """``card_commit_hashes`` over the shared table, and ``card_shipped``'s rule."""

    def test_every_row(self):
        for row in HASHES["rows"]:
            texts = [row["content"]] + ([row["content"].replace("\n", "\r\n")] if row.get("crlf") else [])
            for text in texts:
                with self.subTest(row=row["name"], crlf=text != row["content"]):
                    self.assertEqual(card_commit_hashes(text), (row["squash"], row["bullets"]))

    def test_every_shipped_row(self):
        for row in SHIPPED["rows"]:
            with self.subTest(row=row["name"]):
                got = card_shipped(row["squash"], row["bullets"], row["known"], set(row["released"]))
                self.assertEqual(got, row["expected"])

    def test_the_squash_bullets_the_clone_has_decide_else_the_other_bullets(self):
        known = {"aaa": "aaa1", "bbb": "bbb1", "ccc": "ccc1"}
        released = {"aaa1", "bbb1"}
        # Every hash it has is in a release.
        self.assertTrue(card_shipped([], ["aaa", "bbb"], known, released))
        # One it has is in none: the card has not shipped, however early the other was.
        self.assertFalse(card_shipped([], ["aaa", "ccc"], known, released))
        # A hash the clone has not is skipped: its branch commit is gone.
        self.assertTrue(card_shipped([], ["aaa", "gone"], known, released))
        # The squash bullets the clone has stand for the card; the bullets then decide nothing.
        self.assertTrue(card_shipped(["aaa"], ["aaa", "ccc"], known, released))
        self.assertFalse(card_shipped(["ccc"], ["aaa"], known, released))
        # Squash bullets the clone has none of fall back to the other bullets.
        self.assertTrue(card_shipped(["gone"], ["aaa"], known, released))
        # No hash the clone has, no commit at all: not shipped.
        self.assertFalse(card_shipped([], ["gone"], known, released))
        self.assertFalse(card_shipped([], [], known, released))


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
            return "v1.0.0 aaa\nv1.1.0-rc.1 bbb\n\n"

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
            mock.patch.object(backlog, "_release_clone", return_value=None if tags is None else Path("/clone")),
            mock.patch.object(
                backlog,
                "_release_tag_refs",
                return_value=None if tags is None else [(t, f"oid-{t}") for t in tags],
            ),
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


class TheKeptCard(unittest.TestCase):
    """A card kept as ``.md``: the release in progress, as the Backlog reads it.

    Releases reads a file as a card when it ends in ``.prompt.md`` or ``.md`` and carries an id
    (``Tests/fixtures/parsers/card-files.json``). The waiting card here names a shipped
    release, and the only card naming the next one is a ``.md`` in ``current/``; a ``.txt`` log
    and a ``.notes.md`` note naming other releases are no cards."""

    def setUp(self):
        self.root = Path(tempfile.mkdtemp(prefix="p20-kept-card-"))
        self.addCleanup(shutil.rmtree, self.root, True)
        self.space = self.root / "home"
        _write(self.space / "backlog" / "141-first.prompt.md", ["# Bug 141: first", "", "**Release:** v1.1.0"])
        _write(self.space / "current" / "142-kept.md", ["# Bug 142: kept", "", "**Release:** v1.2.0"])
        _write(self.space / "current" / "144-run1-009f8b85.txt", ["# Bug 144: log", "", "**Release:** v1.8.0"])
        _write(self.space / "backlog" / "299-notes.notes.md", ["# Bug 299: note", "", "**Release:** v1.7.0"])
        _write(self.space / "current" / ".143-hidden.md", ["# Bug 143: hidden", "", "**Release:** v1.9.0"])
        app = FastAPI()
        app.include_router(backlog.api, prefix="/api")
        self.client = TestClient(app)

    def _get(self):
        cfg = {"org": GH_ORG, "activeSpace": "home", "spaces": [{"slug": "home", "org": GH_ORG}]}
        refs = [(t, f"oid-{t}") for t in ("v1.0.0", "v1.1.0")]
        with (
            mock.patch.object(backlog, "load_config", return_value=cfg),
            mock.patch.object(backlog, "resolve_dirs", return_value=(self.space / "current", self.space / "archive")),
            mock.patch.object(backlog, "hub_root", return_value=self.root),
            mock.patch.object(backlog, "_tracker_read", return_value=([], [], {"ok": True, "reason": ""})),
            mock.patch.object(backlog, "_release_clone", return_value=Path("/clone")),
            mock.patch.object(backlog, "_release_tag_refs", return_value=refs),
        ):
            return self.client.get("/api/backlog").json()

    def test_an_md_card_decides_the_release_in_progress(self):
        r = self._get()
        # 142 names v1.2.0 as a .md card, so v1.2.0 is in progress and the waiting card, named
        # for the tagged v1.1.0, moves into it; the dot-file's v1.9.0 names no plan.
        self.assertEqual(r["releases"], {"v1.2.0": "inProgress"})
        by_id = {row["id"]: row for row in r["rows"]}
        self.assertEqual(sorted(by_id), ["141", "142"])  # the dot-file, the .txt log and the note are no rows
        self.assertEqual((by_id["141"]["release"], by_id["141"]["carried_from"]), ("v1.2.0", "v1.1.0"))


def _git(cwd: Path, *args: str) -> str:
    result = subprocess.run(
        ["git", "-c", "user.name=t", "-c", "user.email=t@example.com", "-C", str(cwd), *args],
        check=True,
        capture_output=True,
        text=True,
    )
    return result.stdout.strip()


class TheClonesCommits(unittest.TestCase):
    """A card a release tag already holds names no plan, read from a real clone: the
    Releases read's own rule, through ``release_hash_read`` and ``card_shipped``."""

    def setUp(self):
        clear_release_walks()
        self.addCleanup(clear_release_walks)
        self.root = Path(tempfile.mkdtemp(prefix="p20-release-ship-"))
        self.addCleanup(shutil.rmtree, self.root, True)
        self.repo = self.root / "repo"
        self.repo.mkdir()
        _git(self.repo, "init", "-q", "-b", "main")
        self.commits = {}
        for name in ("one", "two", "three"):
            (self.repo / f"{name}.txt").write_text(name, encoding="utf-8")
            _git(self.repo, "add", "-A")
            _git(self.repo, "commit", "-q", "-m", name)
            self.commits[name] = _git(self.repo, "rev-parse", "HEAD")
            if name == "one":
                _git(self.repo, "tag", "v1.1.0")
            if name == "two":
                _git(self.repo, "tag", "v1.2.0-rc.1")
        self.space = self.root / "home"
        # 140: archived, named for v1.2.0, its commit in v1.1.0. 150: the same, its commit past the tag.
        _write(
            self.space / "archive" / "140-done.prompt.md",
            [
                "# Bug 140: done",
                "",
                "**Release:** v1.2.0",
                f"- {self.commits['one'][:7]} #1 squash-merged to main 2026-01-01",
            ],
        )
        _write(
            self.space / "archive" / "150-later.prompt.md",
            ["# Bug 150: later", "", "**Release:** v1.3.0", f"- {self.commits['three'][:7]} fix"],
        )
        _write(self.space / "backlog" / "141-first.prompt.md", ["# Bug 141: first", "", "**Release:** v1.1.0"])
        app = FastAPI()
        app.include_router(backlog.api, prefix="/api")
        self.client = TestClient(app)

    def _oid(self, tag):
        return _git(self.repo, "rev-parse", f"refs/tags/{tag}")

    def _counted(self, fail=()):
        """git_read wrapped to count the history walks (``rev-list`` of a tag, not the ``--no-walk``
        read of hashes) and to fail a walk that names one of ``fail``."""
        real = git_history.git_read
        walks: list[list[str]] = []

        def read(args, cwd):
            if args[0] == "rev-list" and "--no-walk" not in args:
                walks.append(list(args))
                if any(f"refs/tags/{t}" in args[1:2] for t in fail):
                    return None
            return real(args, cwd)

        return walks, mock.patch.object(git_history, "git_read", side_effect=read)

    def test_what_the_clone_has_and_what_the_release_tags_reach(self):
        known, released, failed, _unread = release_hash_read(
            self.repo,
            [("v1.1.0", self._oid("v1.1.0"))],
            [self.commits["one"][:7], self.commits["three"][:7], "feedbee"],
        )
        self.assertEqual(
            known, {self.commits["one"][:7]: self.commits["one"], self.commits["three"][:7]: self.commits["three"]}
        )
        self.assertEqual(released, {self.commits["one"]})
        self.assertEqual(failed, [])

    def test_a_clone_that_does_not_answer_walks_fail_and_name_every_tag(self):
        known, released, failed, _unread = release_hash_read(self.root / "nowhere", [("v1.1.0", "abc")], ["abc1234"])
        self.assertEqual((known, released, failed), ({}, set(), ["v1.1.0"]))
        self.assertEqual(_unread, 1)

    def test_a_release_is_walked_once_and_a_new_one_walks_once(self):
        walks, patch = self._counted()
        with patch:
            first = [("v1.1.0", self._oid("v1.1.0"))]
            release_hash_read(self.repo, first, [])
            self.assertEqual(len(walks), 1)
            release_hash_read(self.repo, first, [])
            # The second read of the same tags walks nothing.
            self.assertEqual(len(walks), 1)
            _git(self.repo, "tag", "v1.3.0", self.commits["three"])
            both = first + [("v1.3.0", self._oid("v1.3.0"))]
            _, released, _, _ = release_hash_read(self.repo, both, [])
            # One new release, one new walk: only what it adds over the release before it.
            self.assertEqual(len(walks), 2)
            self.assertEqual(walks[1], ["rev-list", "refs/tags/v1.3.0", "^refs/tags/v1.1.0"])
            self.assertEqual(released, {self.commits[n] for n in ("one", "two", "three")})
            release_hash_read(self.repo, both, [])
            self.assertEqual(len(walks), 2)
            # A tag deleted and made again is a new object, so a new key: it walks again.
            _git(self.repo, "tag", "-f", "v1.3.0", self.commits["two"])
            _, released, _, _ = release_hash_read(self.repo, first + [("v1.3.0", self._oid("v1.3.0"))], [])
            self.assertEqual(len(walks), 3)
            self.assertEqual(released, {self.commits[n] for n in ("one", "two")})

    def test_a_walk_that_fails_adds_nothing_is_named_and_is_never_kept(self):
        _git(self.repo, "tag", "v1.3.0", self.commits["three"])
        refs = [("v1.1.0", self._oid("v1.1.0")), ("v1.3.0", self._oid("v1.3.0"))]
        walks, patch = self._counted(fail=["v1.3.0"])
        with patch:
            _, released, failed, _ = release_hash_read(self.repo, refs, [])
            # The release before it still decides; the failed one is named and holds nothing known.
            self.assertEqual((released, failed), ({self.commits["one"]}, ["v1.3.0"]))
            self.assertEqual(len(walks), 2)
            # Not kept: the next read walks it again, and the release that answered is not walked.
            release_hash_read(self.repo, refs, [])
            self.assertEqual(len(walks), 3)
        _, released, failed, _ = release_hash_read(self.repo, refs, [])
        self.assertEqual(failed, [])
        self.assertEqual(released, {self.commits[n] for n in ("one", "two", "three")})

    def _get(self):
        cfg = {"org": GH_ORG, "activeSpace": "home", "spaces": [{"slug": "home", "org": GH_ORG}]}
        with (
            mock.patch.object(backlog, "load_config", return_value=cfg),
            mock.patch.object(backlog, "resolve_dirs", return_value=(self.space / "current", self.space / "archive")),
            mock.patch.object(backlog, "hub_root", return_value=self.root),
            mock.patch.object(backlog, "_tracker_read", return_value=([], [], {"ok": True, "reason": ""})),
            mock.patch.object(backlog, "_release_clone", return_value=self.repo),
        ):
            return self.client.get("/api/backlog")

    def test_a_shipped_archived_card_names_no_plan_and_one_past_the_tag_still_does(self):
        r = self._get().json()
        # 140's line, v1.2.0, names no plan: its commit is in v1.1.0. 150's commit is in no tag, so
        # v1.3.0 is the release in progress and the waiting card, named for the tagged v1.1.0, moves there.
        self.assertEqual(r["releases"], {"v1.3.0": "inProgress"})
        row = r["rows"][0]
        self.assertEqual((row["id"], row["release"], row["carried_from"]), ("141", "v1.3.0", "v1.1.0"))
        # Only the release tags count: the checkpoint's commit is held by no release.
        (self.space / "archive" / "150-later.prompt.md").write_text(
            f"# Bug 150: later\n\n**Release:** v1.3.0\n- {self.commits['two'][:7]} fix\n", encoding="utf-8"
        )
        self.assertEqual(self._get().json()["releases"], {"v1.3.0": "inProgress"})
        # With 150 gone, v1.2.0 is named by nothing: no release is in progress, so the waiting
        # card stays in v1.1.0, which is a tagged release.
        (self.space / "archive" / "150-later.prompt.md").unlink()
        r = self._get().json()
        self.assertEqual(r["releases"], {"v1.1.0": "shipped"})
        self.assertEqual((r["rows"][0]["release"], r["rows"][0]["carried_from"]), ("v1.1.0", ""))

    def test_a_release_whose_walk_failed_is_read_by_its_name_and_the_reason_is_in_the_payload(self):
        _git(self.repo, "tag", "v1.3.0", self.commits["three"])
        _walks, patch = self._counted(fail=["v1.3.0"])
        with patch:
            r = self._get().json()
        # v1.1.0's walk answered, so 140 (named for v1.2.0, its commit in v1.1.0) still names no plan.
        self.assertNotIn("v1.2.0", r["releases"])
        self.assertEqual(r["releases"], {"v1.1.0": "shipped"})
        # What v1.3.0 holds is unknown, and the response says so.
        self.assertIn("v1.3.0", r["releases_reason"])
        self.assertEqual(r["releases_reason"], rituals_release_walk_failed().replace("{tags}", "v1.3.0"))
        self.assertNotIn("v1.1.0", r["releases_reason"])
        # Unfailed, the reason is gone.
        self.assertEqual(self._get().json()["releases_reason"], "")

    def test_more_release_tags_than_the_bound_still_read_the_second_request_from_the_cache(self):
        _git(self.repo, "tag", "v1.2.0", self.commits["two"])
        _git(self.repo, "tag", "v1.3.0", self.commits["three"])
        _git(self.repo, "tag", "v1.4.0", self.commits["three"])
        refs = [(t, self._oid(t)) for t in ("v1.1.0", "v1.2.0", "v1.3.0", "v1.4.0")]
        walks, patch = self._counted()
        with patch, mock.patch.object(git_history, "_WALKS_PER_ROOT", 2):
            release_hash_read(self.repo, refs, [])
            self.assertEqual(len(walks), 4)
            # Four releases, room for two: the oldest-first read must not evict what it reads next.
            release_hash_read(self.repo, refs, [])
            self.assertEqual(len(walks), 4)

    def test_threads_reading_at_once_never_trip_over_the_cache(self):
        _git(self.repo, "tag", "v1.2.0", self.commits["two"])
        _git(self.repo, "tag", "v1.3.0", self.commits["three"])
        refs = [(t, self._oid(t)) for t in ("v1.1.0", "v1.2.0", "v1.3.0")]
        errors: list[BaseException] = []

        def read():
            try:
                for _ in range(20):
                    release_hash_read(self.repo, refs, [])
                    clear_release_walks()
            except BaseException as exc:
                errors.append(exc)

        with mock.patch.object(git_history, "_WALKS_PER_ROOT", 1):
            threads = [threading.Thread(target=read) for _ in range(8)]
            for t in threads:
                t.start()
            for t in threads:
                t.join()
        self.assertEqual(errors, [])

    def test_a_shallow_clone_stores_no_walk(self):
        refs = [("v1.1.0", self._oid("v1.1.0"))]
        walks, patch = self._counted()
        with patch:
            (self.repo / ".git" / "shallow").write_text(self.commits["one"] + "\n", encoding="utf-8")
            release_hash_read(self.repo, refs, [])
            release_hash_read(self.repo, refs, [])
            # Its history stops at its boundary: each read walks again, and nothing is kept.
            self.assertEqual(len(walks), 2)
            (self.repo / ".git" / "shallow").unlink()
            release_hash_read(self.repo, refs, [])
            release_hash_read(self.repo, refs, [])
            self.assertEqual(len(walks), 3)

    def test_a_worktrees_shallow_file_is_found_in_the_common_directory(self):
        work = self.root / "work"
        _git(self.repo, "worktree", "add", "-q", "--detach", str(work))
        self.assertFalse(git_history._is_shallow(work))
        (self.repo / ".git" / "shallow").write_text(self.commits["one"] + "\n", encoding="utf-8")
        self.assertTrue(git_history._is_shallow(work))
        self.assertTrue(git_history._is_shallow(self.root / "nowhere"))

    def test_a_failed_read_of_the_hashes_is_counted_and_said(self):
        real = git_history.git_read

        def read(args, cwd):
            return None if "--no-walk" in args else real(args, cwd)

        with mock.patch.object(git_history, "git_read", side_effect=read):
            got = release_hash_read(self.repo, [("v1.1.0", self._oid("v1.1.0"))], [self.commits["one"][:7]])
            self.assertEqual((got.known, got.unread), ({}, 1))
            _git(self.repo, "tag", "v1.3.0", self.commits["three"])
            r = self._get().json()
        self.assertIn("could not be asked", r["releases_reason"])
        self.assertNotIn("could not be read", r["releases_reason"])


if __name__ == "__main__":
    unittest.main()
