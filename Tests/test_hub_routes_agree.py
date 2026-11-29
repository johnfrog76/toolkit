"""The design note route and the PR comments route agree: a link in the hub
that leads out of the hub is not served.

Both routes open a file found by listing a hub folder -- the note route the
hub's ``design/``, the PR comments route the active Space's ``current/`` -- and
both take it through the same core helpers, ``file_in_folder`` and
``is_hub_file`` (agent/core/config.py). One table of cases, run against each
route through a small adapter, so the two answer alike for every row:

- a file inside the hub is listed and served, and names its path;
- a link to a file inside the hub is listed and served, and names the path it
  resolves to;
- a link that leads out of the hub is not listed, answers exactly what the
  route answers for a name that is not there, and neither the file's text nor
  its path appears in any answer;
- a name with ``..``, or an absolute name, is refused before anything in the
  served folder, or the file the name points at, is read or stat'ed.

The link rows skip, by name, on a host that cannot make a symbolic link.

Run:  python3 -m pytest Tests/test_hub_routes_agree.py
"""

import builtins
import io
import json
import os
import shutil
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

    from agent.app import app
    from agent.core import config
except Exception as exc:  # pragma: no cover - environment without the deps
    skip_module(f"cannot import the app ({type(exc).__name__}: {exc})")

FIXTURE_HUB = PKG_ROOT / "Tests" / "fixtures" / "hub"
# A card in the shape GetPRComments writes, with one open thread, so the PR
# comments list shows it; a note is any markdown file.
PR_CARD = PKG_ROOT / "Tests" / "fixtures" / "parsers" / "pr-multi-round.md"

# One name per row, valid for both routes (a note's name rule and a card's
# .prompt.md suffix).
INSIDE = "70-inside.prompt.md"
LINK_IN = "71-link-in.prompt.md"
LINK_OUT = "72-link-out.prompt.md"
MISSING = "73-missing.prompt.md"
MARKER = "Kept-elsewhere-Q7Z3"


class _Route:
    """How one route is asked: its folder, its list, its detail, and a file it serves."""

    name = ""

    def __init__(self, case: "TheRoutesAgree"):
        self.case = case

    def folder(self) -> Path:
        raise NotImplementedError

    def text(self, heading: str) -> str:
        raise NotImplementedError

    def listed(self) -> list[str]:
        raise NotImplementedError

    def list_texts(self) -> list[str]:
        raise NotImplementedError

    def detail(self, name: str):
        raise NotImplementedError

    def climbing_names(self, outside: Path) -> list[str]:
        raise NotImplementedError


class _NoteRoute(_Route):
    name = "design note"

    def folder(self) -> Path:
        return self.case.hub / "design"

    def text(self, heading: str) -> str:
        return f"# {heading}\n\nA note.\n"

    def listed(self) -> list[str]:
        return [i["name"] for i in self.case.client.get("/api/studio/design").json()["items"]]

    def list_texts(self) -> list[str]:
        c = self.case.client
        # The search answer repeats its query, so its hits are what is read.
        hits = c.get(f"/api/studio/design/search?q={MARKER}").json()["hits"]
        return [c.get("/api/studio/design").text, json.dumps(hits)]

    def detail(self, name: str):
        return self.case.client.get(f"/api/studio/design/{name}")

    def climbing_names(self, outside: Path) -> list[str]:
        return ["design/%2E%2E/climb.md", "..%2Fclimb.md", "design/archive/%2E%2E/%2E%2E/climb.md", str(outside)]


class _PrRoute(_Route):
    name = "PR comments"

    def folder(self) -> Path:
        return self.case.hub / "test" / "current"

    def text(self, heading: str) -> str:
        body = PR_CARD.read_text(encoding="utf-8")
        first, _, rest = body.partition("\n")
        return f"# {heading}\n{rest}" if first.startswith("# ") else f"# {heading}\n\n{body}"

    def listed(self) -> list[str]:
        return [i["file"] for i in self.case.client.get("/api/pr-comments").json()["items"]]

    def list_texts(self) -> list[str]:
        return [self.case.client.get("/api/pr-comments").text]

    def detail(self, name: str):
        return self.case.client.get(f"/api/pr-comments/{name}")

    def climbing_names(self, outside: Path) -> list[str]:
        return ["%2E%2E", "..%2F..%2F..%2Fclimb.md", "..%5C..%5C..%5Cclimb.md", str(outside).replace("/", "%2F")]


ROUTES = (_NoteRoute, _PrRoute)


class _Watch:
    """Every path the process opens, stats or lists while it is in force."""

    def __init__(self):
        self.paths: list[str] = []
        self._patches = []

    def _wrap(self, owner, attr):
        real = getattr(owner, attr)

        def seen(path, *a, **kw):
            try:
                self.paths.append(os.fspath(path))
            except TypeError:
                pass
            return real(path, *a, **kw)

        self._patches.append(mock.patch.object(owner, attr, seen))

    def __enter__(self):
        for owner, attr in ((os, "stat"), (os, "lstat"), (os, "scandir"), (os, "listdir"), (io, "open")):
            self._wrap(owner, attr)
        self._wrap(builtins, "open")
        for p in self._patches:
            p.start()
        return self

    def __exit__(self, *exc):
        for p in reversed(self._patches):
            p.stop()

    def touched(self, *places: Path) -> list[str]:
        wanted = [os.path.normcase(os.path.realpath(p)) for p in places] + [os.path.normcase(str(p)) for p in places]
        out = []
        for seen in self.paths:
            s = os.path.normcase(seen)
            if any(s == w or s.startswith(w + os.sep) for w in wanted):
                out.append(seen)
        return out


class TheRoutesAgree(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.base = Path(self._tmp.name)
        self.hub = self.base / "hub"
        shutil.copytree(FIXTURE_HUB, self.hub)
        default = self.base / "config.default.json"
        default.write_text(
            json.dumps(
                {
                    "activeSpace": "test",
                    "promptsRoot": str(self.hub),
                    "spaces": [{"slug": "test", "status": "local", "promptsFolder": "test"}],
                }
            ),
            encoding="utf-8",
        )
        local = self.base / "config.local.json"
        local.write_text("{}", encoding="utf-8")
        self._patches = [
            mock.patch.object(config, "DEFAULT_CONFIG_PATH", default),
            mock.patch.object(config, "LOCAL_CONFIG_PATH", local),
            mock.patch.dict(os.environ, {}, clear=False),
        ]
        for p in self._patches:
            p.start()
        os.environ.pop("PROMPTS_ROOT", None)
        self.client = TestClient(app)

    def tearDown(self):
        for p in reversed(self._patches):
            p.stop()
        self._tmp.cleanup()

    def _link(self, link: Path, target: Path) -> None:
        try:
            link.symlink_to(target)
        except (OSError, NotImplementedError) as e:
            self.skipTest(f"this host cannot create a symbolic link ({type(e).__name__})")

    # -- the table -------------------------------------------------------------

    def test_a_file_inside_the_hub_is_listed_and_served(self):
        for make in ROUTES:
            route = make(self)
            with self.subTest(route=route.name):
                f = route.folder() / INSIDE
                f.write_text(route.text("Inside"), encoding="utf-8")
                self.assertIn(INSIDE, route.listed())
                r = route.detail(INSIDE)
                self.assertEqual(r.status_code, 200, r.text)
                self.assertEqual(r.json()["file_path"], str(f.resolve()))

    def test_a_link_to_a_file_inside_the_hub_is_listed_and_names_where_it_resolves(self):
        for make in ROUTES:
            route = make(self)
            with self.subTest(route=route.name):
                target = self.hub / "kept" / route.name.replace(" ", "-") / "kept.prompt.md"
                target.parent.mkdir(parents=True)
                target.write_text(route.text("Kept inside"), encoding="utf-8")
                self._link(route.folder() / LINK_IN, target)
                self.assertIn(LINK_IN, route.listed())
                r = route.detail(LINK_IN)
                self.assertEqual(r.status_code, 200, r.text)
                self.assertEqual(r.json()["file_path"], str(target.resolve()))

    def test_a_link_that_leads_out_of_the_hub_is_not_listed_and_is_refused(self):
        for make in ROUTES:
            route = make(self)
            with self.subTest(route=route.name):
                outside = self.base / route.name.replace(" ", "-") / "outside.prompt.md"
                outside.parent.mkdir()
                outside.write_text(route.text(MARKER), encoding="utf-8")
                self._link(route.folder() / LINK_OUT, outside)
                self.assertNotIn(LINK_OUT, route.listed())
                r = route.detail(LINK_OUT)
                # The refusal: exactly what the route answers for a name that is not there.
                missing = route.detail(MISSING)
                self.assertEqual(r.status_code, 404, r.text)
                self.assertEqual(list(r.json()), ["detail"])
                self.assertEqual(r.json()["detail"], missing.json()["detail"].replace(MISSING, LINK_OUT))
                for text in [r.text, *route.list_texts()]:
                    self.assertNotIn(MARKER, text)
                    self.assertNotIn(str(outside), text)
                    self.assertNotIn(str(outside.resolve()), text)

    def test_a_name_that_climbs_or_is_absolute_is_refused_before_anything_is_read(self):
        for make in ROUTES:
            route = make(self)
            with self.subTest(route=route.name):
                outside = self.base / route.name.replace(" ", "-") / "outside.md"
                outside.parent.mkdir()
                outside.write_text(route.text(MARKER), encoding="utf-8")
                climb = self.hub / "climb.md"
                climb.write_text(route.text(MARKER), encoding="utf-8")
                # The watch sees a read: a name the route serves touches its folder.
                (route.folder() / INSIDE).write_text(route.text("Inside"), encoding="utf-8")
                with _Watch() as watch:
                    self.assertEqual(route.detail(INSIDE).status_code, 200)
                self.assertNotEqual(watch.touched(route.folder()), [])
                for name in route.climbing_names(outside):
                    with self.subTest(name=name):
                        with _Watch() as watch:
                            r = route.detail(name)
                        self.assertIn(r.status_code, (400, 404), r.text)
                        self.assertNotIn(MARKER, r.text)
                        self.assertEqual(watch.touched(route.folder(), outside, climb), [])


if __name__ == "__main__":
    unittest.main()
