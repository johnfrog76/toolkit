"""Every hub route reads a file the same way: a link in the hub that leads out
of the hub is not served, whichever route is asked, whether it is a link to a
file or a link to a folder.

A route lists a hub folder through ``hub_files`` and opens a named hub file
through ``file_in_folder`` (agent/core/config.py, both on ``is_hub_file``).
One table of cases, run against every route that reads a hub file through one
small adapter each, so every route answers alike for every row:

- a file inside the hub is listed and served, and names its path;
- a link to a file inside the hub is listed and served, and names the path it
  resolves to;
- a link to a file that leads out of the hub is not listed, answers exactly
  what the route answers for a name that is not there, and neither the file's
  text nor its path appears in any answer;
- the served folder, or the folder above it, as a link that leads out of the
  hub: the same as the row above;
- the served folder as a link to a folder inside the hub: listed and served;
- the hub itself reached through a link: listed and served;
- a name with ``..``, or an absolute name, is refused before anything in the
  served folder, or the file the name points at, is read or stat'ed.

An adapter says what its route has: a list, a detail, a name the request
carries, a file the tool names itself (``resume.md``, ``org.json``), a count
rather than names. A row a route has nothing for -- the folder above a file at
the hub's root, a name for a route that takes none -- is not asked of it. Most
adapters ask the route over HTTP; the few behind a gate a scratch hub cannot
open (the standup's cards, the org chart, the stress files, a position's
prompt) ask the function the route calls.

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

    from agent.ado import sprint
    from agent.app import app
    from agent.core import config
    from agent.core.config import card_types
    from agent.solitaire import org, standup
except Exception as exc:  # pragma: no cover - environment without the deps
    skip_module(f"cannot import the app ({type(exc).__name__}: {exc})")

FIXTURE_HUB = PKG_ROOT / "Tests" / "fixtures" / "hub"
# A card in the shape GetPRComments writes, with one open thread, so the PR
# comments list shows it.
PR_CARD = PKG_ROOT / "Tests" / "fixtures" / "parsers" / "pr-multi-round.md"
ORG_CHART = PKG_ROOT / "samples" / "hub" / "org.json"
MARKER = "Kept-elsewhere-Q7Z3"
DESIGN_ID = "b0a4d1de-5c3e-4f7a-8b21-9d0e6f3a2c11"  # the fixture hub's board-ideas.md
COUNTED = "(counted)"


def _names(answer) -> set[str]:
    """Every file name a list answer carries, wherever in its shape."""
    found: set[str] = set()
    if isinstance(answer, dict):
        for key, value in answer.items():
            if key in ("name", "filename", "file", "folder") and isinstance(value, str):
                found.add(value)
            elif key == "path" and isinstance(value, str):
                found.add(value.replace("\\", "/").rpartition("/")[2])
            found |= _names(value)
    elif isinstance(answer, list):
        for value in answer:
            found |= _names(value)
    return found


class _Answer:
    """A function's answer in the shape the rows read a response in."""

    def __init__(self, status_code: int, body):
        self.status_code = status_code
        self._body = body
        self.text = json.dumps(body, default=str)

    def json(self):
        return self._body


def _card(heading: str, extra: str = "") -> str:
    return f"# Bug: {heading}\n\n{extra}"


class _Route:
    """How one route is asked."""

    name = ""
    list_url = ""  # "" when the route has no list
    detail_url = ""  # "" when the route has no detail
    path_key = "path"  # the detail's field naming the file
    # How the detail names the file: "real" (where a link resolves), "entry"
    # (the entry it opened), "name" (a path ending in the file's name), "" (none).
    path_rule = "real"
    fixed = False  # the tool names the file itself: one name, every tag
    at_root = False  # the file sits at the hub's root
    takes_names = True  # the request carries a name
    # A route that walks the folders below its own (the reviews, as Path.rglob
    # did) never enters a folder that is a link, wherever it leads.
    enters_linked_folders = True
    # The route finds a name by listing its folders (the helper's own listing),
    # so the folder is read for any name; the named file never is.
    lists_to_match = False

    def __init__(self, case: "_HubCase"):
        self.case = case

    def prepare(self) -> None:
        """Anything the route needs before a row places its file."""

    def folder(self) -> Path:
        raise NotImplementedError

    def file_name(self, tag: str) -> str:
        raise NotImplementedError

    def text(self, heading: str) -> str:
        return f"# {heading}\n\nKept for reading.\n"

    def key(self, tag: str) -> str:
        """What the list names the file by, and what the detail is asked for."""
        return self.file_name(tag)

    def listed(self) -> set[str]:
        return _names(self.case.client.get(self.list_url).json())

    def list_texts(self) -> list[str]:
        return [self.case.client.get(self.list_url).text] if self.list_url else []

    def detail(self, key: str):
        return self.case.client.get(f"{self.detail_url}/{key}")

    def missing_answer(self):
        """What the route answers for a file that is not there."""
        if not self.fixed:
            return self.detail(self.key("missing"))
        entry = self.folder() / self.file_name("missing")
        aside = entry.with_name(entry.name + ".aside")
        os.rename(entry, aside)
        try:
            return self.detail(self.key("missing"))
        finally:
            os.rename(aside, entry)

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

    def key(self, tag: str) -> str:
        return f"design/archive/{self.file_name(tag)}"

    def listed(self) -> set[str]:
        return {f"design/archive/{n}" for n in super().listed()}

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
        return f"71-{tag}.prompt.md"

    def text(self, heading: str) -> str:
        body = PR_CARD.read_text(encoding="utf-8")
        first, _, rest = body.partition("\n")
        return f"# {heading}\n{rest}" if first.startswith("# ") else f"# {heading}\n\n{body}"


class _CardRoute(_Route):
    name = "card"
    list_url = "/api/status"
    detail_url = "/api/status"

    def folder(self) -> Path:
        return self.case.hub / "test" / "current"

    def file_name(self, tag: str) -> str:
        return f"72-{tag}.prompt.md"

    def text(self, heading: str) -> str:
        return _card(heading)


class _BacklogRoute(_Route):
    name = "backlog"
    # A Space with no tracker: the fixture's own Space is an Azure DevOps one,
    # whose backlog the route leaves to MyWork. Same folder.
    list_url = "/api/backlog?space=plain"

    def folder(self) -> Path:
        return self.case.hub / "test" / "backlog"

    def file_name(self, tag: str) -> str:
        return f"76-{tag}.prompt.md"

    def text(self, heading: str) -> str:
        return _card(heading)


class _BoundCardRoute(_Route):
    name = "card bound to a design"
    list_url = "/api/studio/design"

    def folder(self) -> Path:
        return self.case.hub / "test" / "current"

    def file_name(self, tag: str) -> str:
        return f"73-{tag}.prompt.md"

    def text(self, heading: str) -> str:
        return _card(heading, f"> Design: [Board ideas](design/board-ideas.md) {DESIGN_ID}\n")

    def listed(self) -> set[str]:
        body = self.case.client.get(self.list_url).json()
        return {c["file"] for d in body["designs"] for c in d.get("cards", [])}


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
    path_rule = "entry"

    def folder(self) -> Path:
        return self.case.hub / "reference" / "current"

    def file_name(self, tag: str) -> str:
        return f"{tag}.md"


class _ReviewRoute(_Route):
    name = "review"
    list_url = "/api/reviews"
    detail_url = "/api/reviews"
    fixed = True
    enters_linked_folders = False
    RANGE = "2026-01-01_2026-01-31"

    def folder(self) -> Path:
        return self.case.hub / "reviews" / "test" / "2026" / self.RANGE

    def prepare(self) -> None:
        self.folder().mkdir(parents=True, exist_ok=True)

    def file_name(self, tag: str) -> str:
        return "review.md"

    def key(self, tag: str) -> str:
        return self.RANGE

    def text(self, heading: str) -> str:
        return f"---\norgs: [test]\n---\n\n# {heading}\n\nA review.\n"

    def listed(self) -> set[str]:
        return {r["folder"] for r in self.case.client.get(self.list_url).json()["reviews"]}

    def dotted_or_absolute_names(self, outside: Path) -> list[str]:
        return [
            "%2E%2E",
            "..%2F2026-01-01_2026-01-31",
            "2026-01-01_2026-01-31%2F..%2F..",
            str(outside).replace("/", "%2F"),
        ]


class _ReminderRoute(_Route):
    name = "reminder"
    list_url = "/api/reminders"

    def folder(self) -> Path:
        return self.case.hub / "reminders" / "current"

    def file_name(self, tag: str) -> str:
        return f"R7K2-{tag}.md"

    def text(self, heading: str) -> str:
        return f"# {heading}\n\n---\n\n**Due:** 2026-09-21\n**Source:** manual\n"


class _ReminderCardRoute(_Route):
    name = "reminder's card"
    list_url = "/api/reminders"

    def prepare(self) -> None:
        reminder = self.case.hub / "reminders" / "current" / "R9K3-names-a-card.md"
        reminder.write_text("# Look at card 74\n\n---\n\n**Source:** manual\n**Ref:** 74\n", encoding="utf-8")

    def folder(self) -> Path:
        return self.case.hub / "test" / "current"

    def file_name(self, tag: str) -> str:
        return f"74-{tag}.prompt.md"

    def text(self, heading: str) -> str:
        return _card(heading)

    def listed(self) -> set[str]:
        items = self.case.client.get(self.list_url).json()["items"]
        return {i["card"]["file"] for i in items if i.get("card")}


class _ResumeRoute(_Route):
    name = "resume"
    detail_url = "/api/resume"
    fixed = True
    takes_names = False

    def prepare(self) -> None:
        (self.folder() / "resume.md").unlink(missing_ok=True)

    def folder(self) -> Path:
        return self.case.hub / "resume"

    def file_name(self, tag: str) -> str:
        return "resume.md"

    def key(self, tag: str) -> str:
        return ""

    def detail(self, key: str):
        return self.case.client.get(self.detail_url)


class _EngagementRoute(_Route):
    """The engagement cards count the Space's archive: a count, not names."""

    name = "engagement count"
    list_url = "/api/engagement/test/work-breakdown"
    path_rule = ""

    def prepare(self) -> None:
        self.folder().mkdir(parents=True, exist_ok=True)
        self.baseline = self._total()

    def _total(self) -> int:
        by_type = self.case.client.get(self.list_url).json()["byType"]
        return sum(v for k, v in by_type.items() if k != "prReviews")

    def folder(self) -> Path:
        return self.case.hub / "test" / "archive"

    def file_name(self, tag: str) -> str:
        return f"77-{tag}.prompt.md"

    def text(self, heading: str) -> str:
        return _card(heading)

    def key(self, tag: str) -> str:
        return COUNTED

    def listed(self) -> set[str]:
        return {COUNTED} if self._total() > self.baseline else set()


class _YoursPromptRoute(_Route):
    name = "prompt of yours"
    list_url = "/api/studio/prompts"
    detail_url = "/api/studio/prompts/yours"
    path_key = "file_path"
    # The Studio names the entry under the folder as it resolved the folder.
    path_rule = "name"

    def prepare(self) -> None:
        self.folder().mkdir(parents=True, exist_ok=True)

    def folder(self) -> Path:
        return self.case.hub / "agentic"

    def file_name(self, tag: str) -> str:
        return f"{tag}.prompt.md"

    def key(self, tag: str) -> str:
        return tag

    def text(self, heading: str) -> str:
        return f"---\ntitle: {heading}\ndescription: one line\n---\n\n# {heading}\n"

    def listed(self) -> set[str]:
        rows = self.case.client.get(self.list_url).json()["prompts"]
        return {r["name"] for r in rows if r.get("group") == "yours"}


class _HowWeWorkRoute(_YoursPromptRoute):
    name = "how-we-work note"
    fixed = True
    takes_names = False

    def folder(self) -> Path:
        return self.case.hub / "test" / "agentic"

    def file_name(self, tag: str) -> str:
        return "how-we-work.md"

    def key(self, tag: str) -> str:
        return "how-we-work"


class _StandupCardsRoute(_Route):
    """The standup's cards (``read_cards``), behind Team Agile's gate."""

    name = "standup cards"
    list_url = "read_cards"

    def folder(self) -> Path:
        return self.case.hub / "test" / "current"

    def file_name(self, tag: str) -> str:
        return f"75-{tag}.prompt.md"

    def text(self, heading: str) -> str:
        return _card(heading)

    def _rows(self) -> list[dict]:
        names, prefixes = card_types()
        return standup.read_cards(config.org_folder({"promptsFolder": "test"}), names, prefixes)

    def listed(self) -> set[str]:
        return {r["file"] for r in self._rows()}

    def list_texts(self) -> list[str]:
        return [json.dumps(self._rows(), default=str)]


class _OrgChartRoute(_Route):
    """``org.json`` at the hub's root (``find_org_chart``), behind Team Agile's gate."""

    name = "org chart"
    detail_url = "find_org_chart"
    fixed = True
    at_root = True
    takes_names = False
    path_rule = "entry"

    def folder(self) -> Path:
        return self.case.hub

    def file_name(self, tag: str) -> str:
        return "org.json"

    def key(self, tag: str) -> str:
        return ""

    def text(self, heading: str) -> str:
        data = json.loads(ORG_CHART.read_text(encoding="utf-8"))
        data["title"] = heading
        return json.dumps(data)

    def detail(self, key: str):
        r = org.find_org_chart()
        missing = r.status == "missing"
        body = {"detail": r.message} if missing else {"path": r.path, "status": r.status}
        return _Answer(404 if missing else 200, body)


class _StressLogRoute(_Route):
    """The hub-root stress log (``_stress_log_default``), behind sprint awareness."""

    name = "stress log"
    detail_url = "_stress_log_default"
    fixed = True
    at_root = True
    takes_names = False
    path_rule = "entry"

    def folder(self) -> Path:
        return self.case.hub

    def file_name(self, tag: str) -> str:
        return "stress-log.json"

    def key(self, tag: str) -> str:
        return ""

    def text(self, heading: str) -> str:
        return json.dumps({"org": "test", "note": heading})

    def detail(self, key: str):
        path = sprint._stress_log_default()
        if path is None:
            return _Answer(404, {"detail": "no stress log"})
        return _Answer(200, {"path": str(path), "log": json.loads(path.read_text(encoding="utf-8"))})


class _StressHistoryRoute(_Route):
    """A Space's stress history (``_read_history``), behind sprint awareness."""

    name = "stress history"
    detail_url = "_read_history"
    fixed = True
    takes_names = False
    path_rule = ""

    def folder(self) -> Path:
        return self.case.hub / "test"

    def file_name(self, tag: str) -> str:
        return "stress-history.widget.json"

    def key(self, tag: str) -> str:
        return ""

    def text(self, heading: str) -> str:
        return json.dumps([{"date": "2026-01-02", "note": heading}])

    def detail(self, key: str):
        rows = sprint._read_history(config.org_folder({"promptsFolder": "test"}), "widget")
        return _Answer(200 if rows else 404, rows if rows else {"detail": "no history"})


class _PositionPromptRoute(_Route):
    """A position's prompt in the hub's roles folder (``find_prompt``)."""

    name = "position prompt"
    detail_url = "find_prompt"
    lists_to_match = True
    path_rule = "entry"

    def prepare(self) -> None:
        self.folder().mkdir(parents=True, exist_ok=True)

    def folder(self) -> Path:
        return self.case.hub / "agentic" / "org"

    def file_name(self, tag: str) -> str:
        return f"{tag}.prompt.md"

    def detail(self, key: str):
        path = org.find_prompt(key)
        if path is None:
            return _Answer(404, {"detail": f"no prompt {key}"})
        return _Answer(200, {"path": str(path), "text": path.read_text(encoding="utf-8")})

    def dotted_or_absolute_names(self, outside: Path) -> list[str]:
        return ["..", "../../beside.md", "..\\..\\beside.md", str(outside)]


ROUTES = (
    _NoteRoute,
    _PrRoute,
    _CardRoute,
    _BacklogRoute,
    _BoundCardRoute,
    _GrowthRoute,
    _ManagerRoute,
    _ReferenceRoute,
    _ReviewRoute,
    _ReminderRoute,
    _ReminderCardRoute,
    _ResumeRoute,
    _EngagementRoute,
    _YoursPromptRoute,
    _HowWeWorkRoute,
    _StandupCardsRoute,
    _OrgChartRoute,
    _StressLogRoute,
    _StressHistoryRoute,
    _PositionPromptRoute,
)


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


class _HubCase(unittest.TestCase):
    """A scratch copy of the fixture hub, and a config that points at it."""

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        self.base = Path(self._tmp.name)
        self.hub = self.base / "hub"
        shutil.copytree(FIXTURE_HUB, self.hub)
        for folder in ("design/archive", "reference/current", "test/backlog"):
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
        os.environ.pop("P20_ACTIVE_SPACE", None)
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
                    "spaces": [
                        {"slug": "test", "status": "local", "promptsFolder": "test"},
                        {"slug": "plain", "name": "Plain", "status": "local", "promptsFolder": "test"},
                    ],
                }
            ),
            encoding="utf-8",
        )

    def _link(self, link: Path, target: Path) -> None:
        try:
            link.symlink_to(target, target_is_directory=target.is_dir())
        except FileExistsError:
            raise
        except (OSError, NotImplementedError) as e:
            self.skipTest(f"this host cannot create a symbolic link ({type(e).__name__})")

    @staticmethod
    def _slug(route: _Route) -> str:
        return "".join(c if c.isalnum() else "-" for c in route.name)


class TheRoutesAgree(_HubCase):
    def _each(self, *, below_root: bool = False, names: bool = False):
        """(route) for every adapter the row applies to, each under its own subTest."""
        for make in ROUTES:
            route = make(self)
            if below_root and route.at_root:
                continue
            if names and not (route.takes_names and route.detail_url):
                continue
            yield route

    # -- served --------------------------------------------------------------

    def _assert_served(self, route: _Route, tag: str, real: Path, entry: Path) -> None:
        if route.list_url:
            self.assertIn(route.key(tag), route.listed())
        if not route.detail_url:
            return
        r = route.detail(route.key(tag))
        self.assertEqual(r.status_code, 200, r.text)
        named = r.json().get(route.path_key) if isinstance(r.json(), dict) else None
        if route.path_rule == "real":
            self.assertEqual(named, str(real.resolve()))
        elif route.path_rule == "entry":
            self.assertEqual(named, str(entry))
        elif route.path_rule == "name":
            self.assertTrue(str(named).endswith(route.file_name(tag)), named)

    def test_a_file_inside_the_hub_is_listed_and_served(self):
        for route in self._each():
            with self.subTest(route=route.name):
                route.prepare()
                tag = "inside"
                f = route.folder() / route.file_name(tag)
                f.write_text(route.text("Inside"), encoding="utf-8")
                self._assert_served(route, tag, f, f)

    def test_a_link_to_a_file_inside_the_hub_is_listed_and_names_where_it_resolves(self):
        for route in self._each():
            with self.subTest(route=route.name):
                route.prepare()
                tag = "link-in"
                target = self.hub / "kept" / self._slug(route) / route.file_name(tag)
                target.parent.mkdir(parents=True)
                target.write_text(route.text("Kept inside"), encoding="utf-8")
                entry = route.folder() / route.file_name(tag)
                self._link(entry, target)
                self._assert_served(route, tag, target, entry)

    def test_a_folder_linked_to_a_folder_inside_the_hub_is_listed_and_served(self):
        for route in self._each(below_root=True):
            with self.subTest(route=route.name):
                route.prepare()
                tag = "folder-in"
                folder = route.folder()
                folder.mkdir(parents=True, exist_ok=True)
                kept = self.hub / "kept-folder" / self._slug(route)
                kept.parent.mkdir(exist_ok=True)
                shutil.move(str(folder), kept)
                (kept / route.file_name(tag)).write_text(route.text("Kept inside"), encoding="utf-8")
                self._link(folder, kept)
                if route.enters_linked_folders:
                    self._assert_served(route, tag, kept / route.file_name(tag), folder / route.file_name(tag))
                else:
                    self._assert_not_served(route, tag, kept / route.file_name(tag))

    def test_a_hub_reached_through_a_link_is_listed_and_served(self):
        link = self.base / "hub-link"
        self._link(link, self.hub)
        self._configure(link)
        for route in self._each():
            with self.subTest(route=route.name):
                route.prepare()
                tag = "via-link"
                (route.folder() / route.file_name(tag)).write_text(route.text("Through a link"), encoding="utf-8")
                entry = link / route.folder().relative_to(self.hub) / route.file_name(tag)
                self._assert_served(route, tag, route.folder() / route.file_name(tag), entry)

    # -- not served ----------------------------------------------------------

    def _assert_not_served(self, route: _Route, tag: str, outside: Path) -> None:
        if route.list_url:
            self.assertNotIn(route.key(tag), route.listed())
        texts = route.list_texts()
        if route.detail_url:
            r = route.detail(route.key(tag))
            # The refusal: exactly what the route answers for a file that is not there.
            missing = route.missing_answer()
            self.assertEqual(r.status_code, missing.status_code, r.text)
            self.assertNotEqual(r.status_code, 200, r.text)
            missing_key = route.key("missing")
            want = missing.json()
            if isinstance(want, dict) and isinstance(want.get("detail"), str) and missing_key:
                want = {**want, "detail": want["detail"].replace(missing_key, route.key(tag))}
            self.assertEqual(r.json(), want)
            texts.append(r.text)
        for text in texts:
            self.assertNotIn(MARKER, text)
            self.assertNotIn(str(outside), text)
            self.assertNotIn(str(outside.resolve()), text)

    def _outside(self, route: _Route) -> Path:
        out = self.base / "outside" / self._slug(route)
        out.mkdir(parents=True)
        return out

    def test_a_link_to_a_file_that_leads_out_of_the_hub_is_not_listed_and_is_refused(self):
        for route in self._each():
            with self.subTest(route=route.name):
                route.prepare()
                tag = "link-out"
                outside = self._outside(route) / route.file_name(tag)
                outside.write_text(route.text(MARKER), encoding="utf-8")
                self._link(route.folder() / route.file_name(tag), outside)
                self._assert_not_served(route, tag, outside)

    def test_the_served_folder_linked_out_of_the_hub_is_not_listed_and_is_refused(self):
        for route in self._each(below_root=True):
            with self.subTest(route=route.name):
                route.prepare()
                tag = "folder-out"
                outside = self._outside(route)
                (outside / route.file_name(tag)).write_text(route.text(MARKER), encoding="utf-8")
                # Routes share folders (a Space's current/): an earlier route's link goes first.
                if route.folder().is_symlink():
                    route.folder().unlink()
                elif route.folder().exists():
                    shutil.rmtree(route.folder())
                self._link(route.folder(), outside)
                self._assert_not_served(route, tag, outside / route.file_name(tag))

    def test_the_folder_above_linked_out_of_the_hub_is_not_listed_and_is_refused(self):
        for route in self._each(below_root=True):
            with self.subTest(route=route.name):
                route.prepare()
                tag = "above-out"
                folder = route.folder()
                folder.mkdir(parents=True, exist_ok=True)
                above = folder.parent
                if above == self.hub:
                    continue  # the folder above is the hub itself: the row above covers it
                outside = self._outside(route)
                shutil.move(str(above), outside / above.name)
                moved = outside / above.name / folder.name
                (moved / route.file_name(tag)).write_text(route.text(MARKER), encoding="utf-8")
                self._link(above, outside / above.name)
                self._assert_not_served(route, tag, moved / route.file_name(tag))

    def test_a_name_with_dots_or_an_absolute_name_is_refused_before_anything_is_read(self):
        for route in self._each(names=True):
            with self.subTest(route=route.name):
                route.prepare()
                outside = self._outside(route) / "outside.md"
                outside.write_text(route.text(MARKER), encoding="utf-8")
                beside = self.hub / "beside.md"
                beside.write_text(route.text(MARKER), encoding="utf-8")
                # The watch sees a read: a name the route serves touches its folder.
                (route.folder() / route.file_name("inside")).write_text(route.text("Inside"), encoding="utf-8")
                with _Watch() as watch:
                    self.assertEqual(route.detail(route.key("inside")).status_code, 200)
                self.assertNotEqual(watch.touched(route.folder()), [])
                for name in route.dotted_or_absolute_names(outside):
                    with self.subTest(name=name):
                        with _Watch() as watch:
                            r = route.detail(name)
                        self.assertIn(r.status_code, (400, 404), r.text)
                        self.assertNotIn(MARKER, r.text)
                        places = (outside, beside) if route.lists_to_match else (route.folder(), outside, beside)
                        self.assertEqual(watch.touched(*places), [])


class AReviewIsReadWhereItIs(_HubCase):
    """The reviews are walked as ``Path.rglob`` walked them: a folder that is a
    link is never entered, even one that leads inside the hub, so a review's
    Space and whether it is archived are read from where it is, never from a
    link's name."""

    def _review(self, folder: Path, title: str, orgs: str) -> None:
        folder.mkdir(parents=True)
        (folder / "review.md").write_text(f"---\norgs: [{orgs}]\n---\n\n# {title}\n", encoding="utf-8")

    def test_a_linked_review_folder_is_not_entered(self):
        from agent.ado import reporting

        reviews = self.hub / "reviews"
        self._review(reviews / "demo" / "2026" / "2026-02-01_2026-02-28", "Demo review", "demo")
        self._review(reviews / "archive" / "demo" / "2025" / "2025-12-01_2025-12-31", "Put away", "demo")
        self._link(reviews / "x", reviews / "archive")
        (reviews / "globex-x").mkdir()
        self._link(reviews / "globex-x" / "2026", reviews / "demo" / "2026")
        live = [(r[0], r[3], r[5]) for r in reporting._scan_reviews(None)]
        mine = [row for row in live if row[0] in ("2026-02-01_2026-02-28", "2025-12-01_2025-12-31")]
        self.assertEqual(mine, [("2026-02-01_2026-02-28", "Demo review", ["demo"])])
        archived = [(r[0], r[5]) for r in reporting._scan_reviews(None, archived=True)]
        self.assertIn(("2025-12-01_2025-12-31", ["demo"]), archived)


class AWriterRefusesTheSameWay(_HubCase):
    """``PUT /api/manager/{file}``, the one agent route that writes a hub file
    by a requested name: a link that leads out of the hub is the same 404 as a
    name that is not there, and nothing is written."""

    BODY = {"since": "Written", "forward": "", "retro_input": ""}

    def _put(self, name: str):
        return self.client.put(f"/api/manager/{name}", json=self.BODY)

    def test_a_link_out_of_the_hub_is_refused_and_nothing_is_written(self):
        folder = self.hub / "manager" / "current"
        outside = self.base / "outside-session"
        outside.mkdir()
        target = outside / "out-2026-03-01.md"
        target.write_text("# 2026-03-01\n\n## Stage\ndraft\n", encoding="utf-8")
        before = target.read_bytes()
        self._link(folder / "out-2026-03-01.md", target)
        r = self._put("out-2026-03-01.md")
        missing = self._put("missing-2026-03-01.md")
        self.assertEqual((r.status_code, r.json()), (missing.status_code, missing.json()))
        self.assertEqual(r.status_code, 404)
        self.assertEqual(target.read_bytes(), before)

    def test_its_folder_linked_out_of_the_hub_is_refused_and_nothing_is_written(self):
        folder = self.hub / "manager" / "current"
        outside = self.base / "outside-sessions"
        shutil.move(str(folder), outside)
        before = {p.name: p.read_bytes() for p in outside.glob("*.md")}
        self._link(folder, outside)
        name = min(before)
        r = self._put(name)
        self.assertEqual(r.status_code, 404, r.text)
        self.assertEqual({p.name: p.read_bytes() for p in outside.glob("*.md")}, before)


if __name__ == "__main__":
    unittest.main()
