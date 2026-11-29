"""The design note route and the PR comments route agree: a link in the hub
that leads out of the hub is not served, whether it is a link to a file or a
link to a folder.

Both routes open a file found by listing a hub folder -- the note route the
hub's ``design/``, the PR comments route the active Space's ``current/`` -- and
both take it through the same core helpers, ``file_in_folder`` and
``is_hub_file`` (agent/core/config.py). The other routes that use those helpers
-- growth, 1:1 sessions and reference documents -- are run through the same
table. One table of cases, run against each route through a small adapter, so
every route answers alike for every row:

- a file inside the hub is listed and served, and names its path;
- a link to a file inside the hub is listed and served, and names the path it
  resolves to;
- a link to a file that leads out of the hub is not listed, answers exactly
  what the route answers for a name that is not there, and neither the file's
  text nor its path appears in any answer;
- the served folder, or the folder above it, as a link that leads out of the
  hub: the same as the row above;
- the served folder as a link to a folder inside the hub: listed and served,
  named by the path it resolves to;
- the hub itself reached through a link: listed and served;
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
# comments list shows it.
PR_CARD = PKG_ROOT / "Tests" / "fixtures" / "parsers" / "pr-multi-round.md"
MARKER = "Kept-elsewhere-Q7Z3"


def _names(answer) -> set[str]:
    """Every file name a list answer carries, wherever in its shape."""
    found: set[str] = set()
    if isinstance(answer, dict):
        for key, value in answer.items():
            if key in ("name", "filename", "file") and isinstance(value, str):
                found.add(value)
            elif key == "path" and isinstance(value, str):
                found.add(value.replace("\\", "/").rpartition("/")[2])
            found |= _names(value)
    elif isinstance(answer, list):
        for value in answer:
            found |= _names(value)
    return found


class _Route:
    """How one route is asked: its folder, a file's name and text, its list, its detail."""

    name = ""
    list_url = ""
    detail_url = ""
    path_key = "path"
    # Whether the detail names the path a link resolves to, or the entry it opened.
    names_real_path = True

    def __init__(self, case: "TheRoutesAgree"):
        self.case = case

    def folder(self) -> Path:
        raise NotImplementedError

    def file_name(self, tag: str) -> str:
        raise NotImplementedError

    def text(self, heading: str) -> str:
        raise NotImplementedError

    def address(self, name: str) -> str:
        """What the detail is asked for a file of the served folder."""
        return name

    def listed(self) -> set[str]:
        return _names(self.case.client.get(self.list_url).json())

    def list_texts(self) -> list[str]:
        return [self.case.client.get(self.list_url).text]

    def detail(self, address: str):
        return self.case.client.get(f"{self.detail_url}/{address}")

    def dotted_or_absolute_names(self, outside: Path) -> list[str]:
        return ["%2E%2E", "..%2F..%2F..%2Fbeside.md", "..%5C..%5C..%5Cbeside.md", str(outside).replace("/", "%2F")]


class _NoteRoute(_Route):
    name = "design note"
    list_url = "/api/studio/design"
    detail_url = "/api/studio/design"
    path_key = "file_path"

    def folder(self) -> Path:
        return self.case.hub / "design" / "archive"

    def file_name(self, tag: str) -> str:
        return f"{tag}.md"

    def text(self, heading: str) -> str:
        return f"# {heading}\n\nA note.\n"

    def address(self, name: str) -> str:
        return f"design/archive/{name}"

    def list_texts(self) -> list[str]:
        c = self.case.client
        # The search answer repeats its query, so its hits are what is read.
        hits = c.get(f"/api/studio/design/search?q={MARKER}").json()["hits"]
        return [c.get(self.list_url).text, json.dumps(hits)]

    def dotted_or_absolute_names(self, outside: Path) -> list[str]:
        return ["design/%2E%2E/beside.md", "..%2Fbeside.md", "design/archive/%2E%2E/%2E%2E/beside.md", str(outside)]


class _PrRoute(_Route):
    name = "PR comments"
    list_url = "/api/pr-comments"
    detail_url = "/api/pr-comments"
    path_key = "file_path"

    def folder(self) -> Path:
        return self.case.hub / "test" / "current"

    def file_name(self, tag: str) -> str:
        return f"70-{tag}.prompt.md"

    def text(self, heading: str) -> str:
        body = PR_CARD.read_text(encoding="utf-8")
        first, _, rest = body.partition("\n")
        return f"# {heading}\n{rest}" if first.startswith("# ") else f"# {heading}\n\n{body}"


class _GrowthRoute(_Route):
    name = "growth"
    list_url = "/api/growth"
    detail_url = "/api/growth"

    def folder(self) -> Path:
        return self.case.hub / "growth" / "current"

    def file_name(self, tag: str) -> str:
        return f"training-2026-01-01-{tag}.prompt.md"

    def text(self, heading: str) -> str:
        return f"# Training Artifact\n\n---\n\n## Title\n\n{heading}\n"


class _ManagerRoute(_Route):
    name = "1:1 session"
    list_url = "/api/manager"
    detail_url = "/api/manager"

    def folder(self) -> Path:
        return self.case.hub / "manager" / "current"

    def file_name(self, tag: str) -> str:
        return f"{tag}-2026-03-01.md"

    def text(self, heading: str) -> str:
        return f"# 2026-03-01\n\n## Stage\ndraft\n\n## Since Last Session\n{heading}\n"


class _ReferenceRoute(_Route):
    name = "reference"
    list_url = "/api/reference"
    detail_url = "/api/reference"
    # The reference detail names the entry it opened, not where a link resolves.
    names_real_path = False

    def folder(self) -> Path:
        return self.case.hub / "reference" / "current"

    def file_name(self, tag: str) -> str:
        return f"{tag}.md"

    def text(self, heading: str) -> str:
        return f"# {heading}\n\nKept for reading.\n"


ROUTES = (_NoteRoute, _PrRoute, _GrowthRoute, _ManagerRoute, _ReferenceRoute)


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
        for folder in ("design/archive", "reference/current"):
            (self.hub / folder).mkdir(parents=True, exist_ok=True)
        self.default = self.base / "config.default.json"
        self._configure(self.hub)
        local = self.base / "config.local.json"
        local.write_text("{}", encoding="utf-8")
        self._patches = [
            mock.patch.object(config, "DEFAULT_CONFIG_PATH", self.default),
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

    def _configure(self, prompts_root: Path) -> None:
        self.default.write_text(
            json.dumps(
                {
                    "activeSpace": "test",
                    "promptsRoot": str(prompts_root),
                    "features": {"growth": True, "communication": True, "organize": True},
                    "spaces": [{"slug": "test", "status": "local", "promptsFolder": "test"}],
                }
            ),
            encoding="utf-8",
        )

    def _link(self, link: Path, target: Path) -> None:
        try:
            link.symlink_to(target, target_is_directory=target.is_dir())
        except (OSError, NotImplementedError) as e:
            self.skipTest(f"this host cannot create a symbolic link ({type(e).__name__})")

    # -- served --------------------------------------------------------------

    def _assert_served(self, route: _Route, name: str, real: Path, entry: Path) -> None:
        self.assertIn(name, route.listed())
        r = route.detail(route.address(name))
        self.assertEqual(r.status_code, 200, r.text)
        named = r.json()[route.path_key]
        self.assertEqual(named, str(real.resolve()) if route.names_real_path else str(entry))

    def test_a_file_inside_the_hub_is_listed_and_served(self):
        for make in ROUTES:
            route = make(self)
            with self.subTest(route=route.name):
                name = route.file_name("inside")
                f = route.folder() / name
                f.write_text(route.text("Inside"), encoding="utf-8")
                self._assert_served(route, name, f, f)

    def test_a_link_to_a_file_inside_the_hub_is_listed_and_names_where_it_resolves(self):
        for make in ROUTES:
            route = make(self)
            with self.subTest(route=route.name):
                name = route.file_name("link-in")
                target = self.hub / "kept" / route.name.replace(" ", "-").replace(":", "") / name
                target.parent.mkdir(parents=True)
                target.write_text(route.text("Kept inside"), encoding="utf-8")
                self._link(route.folder() / name, target)
                self._assert_served(route, name, target, route.folder() / name)

    def test_a_folder_linked_to_a_folder_inside_the_hub_is_listed_and_served(self):
        for make in ROUTES:
            route = make(self)
            with self.subTest(route=route.name):
                name = route.file_name("folder-in")
                folder = route.folder()
                kept = self.hub / "kept-folder" / route.name.replace(" ", "-").replace(":", "")
                kept.parent.mkdir(exist_ok=True)
                shutil.move(str(folder), kept)
                (kept / name).write_text(route.text("Kept inside"), encoding="utf-8")
                self._link(folder, kept)
                self._assert_served(route, name, kept / name, folder / name)

    def test_a_hub_reached_through_a_link_is_listed_and_served(self):
        link = self.base / "hub-link"
        self._link(link, self.hub)
        self._configure(link)
        for make in ROUTES:
            route = make(self)
            with self.subTest(route=route.name):
                name = route.file_name("via-link")
                (route.folder() / name).write_text(route.text("Through a link"), encoding="utf-8")
                entry = link / route.folder().relative_to(self.hub) / name
                self._assert_served(route, name, route.folder() / name, entry)

    # -- not served ----------------------------------------------------------

    def _assert_not_served(self, route: _Route, name: str, outside: Path) -> None:
        self.assertNotIn(name, route.listed())
        r = route.detail(route.address(name))
        # The refusal: exactly what the route answers for a name that is not there.
        missing_name = route.file_name("missing")
        missing = route.detail(route.address(missing_name))
        self.assertEqual(r.status_code, 404, r.text)
        self.assertEqual(missing.status_code, 404, missing.text)
        self.assertEqual(list(r.json()), ["detail"])
        self.assertEqual(r.json()["detail"], missing.json()["detail"].replace(missing_name, name))
        for text in [r.text, *route.list_texts()]:
            self.assertNotIn(MARKER, text)
            self.assertNotIn(str(outside), text)
            self.assertNotIn(str(outside.resolve()), text)

    def _outside(self, route: _Route) -> Path:
        out = self.base / "outside" / route.name.replace(" ", "-").replace(":", "")
        out.mkdir(parents=True)
        return out

    def test_a_link_to_a_file_that_leads_out_of_the_hub_is_not_listed_and_is_refused(self):
        for make in ROUTES:
            route = make(self)
            with self.subTest(route=route.name):
                name = route.file_name("link-out")
                outside = self._outside(route) / name
                outside.write_text(route.text(MARKER), encoding="utf-8")
                self._link(route.folder() / name, outside)
                self._assert_not_served(route, name, outside)

    def test_the_served_folder_linked_out_of_the_hub_is_not_listed_and_is_refused(self):
        for make in ROUTES:
            route = make(self)
            with self.subTest(route=route.name):
                name = route.file_name("folder-out")
                outside = self._outside(route)
                (outside / name).write_text(route.text(MARKER), encoding="utf-8")
                shutil.rmtree(route.folder())
                self._link(route.folder(), outside)
                self._assert_not_served(route, name, outside / name)

    def test_the_folder_above_linked_out_of_the_hub_is_not_listed_and_is_refused(self):
        for make in ROUTES:
            route = make(self)
            with self.subTest(route=route.name):
                name = route.file_name("above-out")
                above = route.folder().parent
                outside = self._outside(route)
                shutil.move(str(above), outside / above.name)
                moved = outside / above.name / route.folder().name
                (moved / name).write_text(route.text(MARKER), encoding="utf-8")
                self._link(above, outside / above.name)
                self._assert_not_served(route, name, moved / name)

    def test_a_name_with_dots_or_an_absolute_name_is_refused_before_anything_is_read(self):
        for make in ROUTES:
            route = make(self)
            with self.subTest(route=route.name):
                outside = self._outside(route) / "outside.md"
                outside.write_text(route.text(MARKER), encoding="utf-8")
                beside = self.hub / "beside.md"
                beside.write_text(route.text(MARKER), encoding="utf-8")
                # The watch sees a read: a name the route serves touches its folder.
                inside = route.file_name("inside")
                (route.folder() / inside).write_text(route.text("Inside"), encoding="utf-8")
                with _Watch() as watch:
                    self.assertEqual(route.detail(route.address(inside)).status_code, 200)
                self.assertNotEqual(watch.touched(route.folder()), [])
                for name in route.dotted_or_absolute_names(outside):
                    with self.subTest(name=name):
                        with _Watch() as watch:
                            r = route.detail(name)
                        self.assertIn(r.status_code, (400, 404), r.text)
                        self.assertNotIn(MARKER, r.text)
                        self.assertEqual(watch.touched(route.folder(), outside, beside), [])


if __name__ == "__main__":
    unittest.main()
