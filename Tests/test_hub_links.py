"""One rule for a link in the hub, asserted from the agent's side of one table.

Tests/fixtures/hub-links/table.json is the table; Tests/Test-HubLinks.ps1
asserts the same rows through the CLI's Scripts/Resolve-HubLink.ps1, so the
two halves cannot drift apart. Here a file row is asked of ``is_hub_file`` and
a folder row of ``hub_files`` (agent/core/config.py), and the verbs block of
the routes the CLI's verbs answer beside: the board (``/api/status``) for
Status and Dashboard, the Org route's reader (``find_org_chart``) for
OrgChart, the Design tab's reader (``list_hub_designs``) for MoveDesign,
StampDesign and Env, and the Burn route's readings key (``_readings_key``)
for Burn; the 1:1 page (``/api/manager``), the Growth page's reader, the
Reviews page's reader (``_scan_reviews``) and the Resume page
(``/api/resume``) for MeetingAgenda, NewGrowth, WorkReview and UpdateResume.
The moveDesign and moves rows are the terminal's alone: the agent moves
nothing.

A link row skips, by name, on a host that cannot make a symbolic link.

Run:  python3 -m pytest Tests/test_hub_links.py
"""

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

    from agent.ado import reporting
    from agent.app import app
    from agent.core import config, usage
    from agent.core.config import disk_case, hub_files, is_hub_file, path_within
    from agent.growth import growth
    from agent.solitaire import org
    from agent.studio import notes
except Exception as e:  # pragma: no cover - environment without the deps
    skip_module(f"cannot import the agent ({type(e).__name__}: {e})")

TABLE = json.loads((PKG_ROOT / "Tests" / "fixtures" / "hub-links" / "table.json").read_text(encoding="utf-8"))
ORG_CHART = PKG_ROOT / "samples" / "hub" / "org.json"
SAMPLES = PKG_ROOT / "samples" / "hub"
CARD = "card.prompt.md"
LINKED_IDEA = "---\nid: 6f1c2a9e-0d4b-4c1e-9a77-1b2c3d4e5f60\n---\n\n# Linked idea\n"


def expected(row) -> bool:
    """The row's answer on this host: one value, or one per platform."""
    followed = row["followed"]
    if isinstance(followed, dict):
        return followed["windows"] if os.name == "nt" else followed["default"]
    return followed


def case_blind(base: Path) -> bool:
    """Whether the disk under ``base`` ignores letter case: ``HUB`` is the layout's ``hub``."""
    return (base / "HUB").is_dir()


class _Scratch(unittest.TestCase):
    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        # The real path, so {base} in a link names the folder the disk sees.
        self.base = Path(os.path.realpath(self._tmp.name))
        for rel in TABLE["layout"]["files"]:
            p = self.base / rel
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(f"# {rel}\n", encoding="utf-8")
        for rel in TABLE["layout"]["folders"]:
            (self.base / rel).mkdir(parents=True, exist_ok=True)

    def tearDown(self):
        self._tmp.cleanup()

    def target(self, text: str) -> str:
        return text.replace("{base}", str(self.base))

    def link(self, rel: str, target: str) -> None:
        where = self.base / rel
        written = self.target(target)
        resolved = Path(written) if os.path.isabs(written) else where.parent / written
        try:
            os.symlink(written, where, target_is_directory=resolved.is_dir())
        except (OSError, NotImplementedError) as e:
            self.skipTest(f"this host cannot create a symbolic link ({type(e).__name__})")


class TheTable(_Scratch):
    def test_every_row(self):
        for row in TABLE["rows"]:
            with self.subTest(case=row["case"]):
                self.tearDown()
                self.setUp()
                blind = case_blind(self.base)
                if row.get("caseBlindDisk") and not blind:
                    self.skipTest(f"{row['case']}: this disk respects letter case")
                if row.get("posixOnly") and os.name == "nt":
                    self.skipTest(f"{row['case']}: a name on Windows cannot hold a backslash")
                if row.get("caseSensitiveDisk") and blind:
                    self.skipTest(f"{row['case']}: this disk ignores letter case")
                for rel in row.get("files", []):
                    p = self.base / rel
                    p.parent.mkdir(parents=True, exist_ok=True)
                    p.write_text(f"# {rel}\n", encoding="utf-8")
                for rel, target in row["links"]:
                    self.link(rel, target)
                root = self.base / row["root"]
                path = self.base / row["path"]
                if row["kind"] == "file":
                    self.assertEqual(is_hub_file(path, root), expected(row))
                elif row["kind"] == "within":
                    self.assertEqual(path_within(str(path), str(root)), expected(row))
                elif row["kind"] == "write":
                    # An entry that is there is taken only through is_hub_file; a
                    # new file only in a folder whose real path is inside the hub.
                    if os.path.lexists(path):
                        taken = is_hub_file(path, root)
                    else:
                        parent, real = os.path.realpath(path.parent), os.path.realpath(root)
                        taken = path_within(parent, real, or_same=True)
                    self.assertEqual(taken, expected(row))
                else:
                    names = {p.name for p in hub_files(path, root)}
                    self.assertEqual(CARD in names, expected(row))


class TheVerbs(_Scratch):
    """The board and the Org route, for the layouts the CLI's Status and OrgChart are asked about."""

    def setUp(self):
        super().setUp()
        self.hub = self.base / "hub"
        default = self.base / "config.default.json"
        default.write_text(
            json.dumps(
                {
                    "activeSpace": "space",
                    "promptsRoot": str(self.hub),
                    "features": {"solitaireAgile": True, "communication": True, "growth": True},
                    "spaces": [{"slug": "space", "name": "Space", "status": "local", "promptsFolder": "space"}],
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
        for name in ("PROMPTS_ROOT", "P20_ACTIVE_SPACE"):
            os.environ.pop(name, None)
        self.client = TestClient(app)

    def tearDown(self):
        for p in reversed(getattr(self, "_patches", [])):
            p.stop()
        super().tearDown()

    def test_the_board_for_a_linked_current_folder(self):
        for row in TABLE["verbs"]["status"]:
            with self.subTest(case=row["case"]):
                current = self.hub / "space" / "current"
                if current.is_symlink():
                    current.unlink()
                else:
                    shutil.rmtree(current)
                self.link("hub/space/current", row["current"])
                body = self.client.get("/api/status").json()
                cards = sorted(c["file"] for c in body["prompts"])
                self.assertEqual(cards, row["cards"])

    def test_the_org_route_for_a_linked_org_json(self):
        chart = ORG_CHART.read_text(encoding="utf-8")
        (self.hub / "data").mkdir()
        (self.hub / "data" / "org.json").write_text(chart, encoding="utf-8")
        (self.base / "out" / "org.json").write_text(chart, encoding="utf-8")
        for row in TABLE["verbs"]["orgChart"]:
            with self.subTest(case=row["case"]):
                link = self.hub / "org.json"
                if link.is_symlink():
                    link.unlink()
                self.link("hub/org.json", row["orgJson"])
                result = org.find_org_chart()
                self.assertEqual(result.status == "ok", row["found"], result.message)
                if not row["found"]:
                    self.assertEqual(result.status, "missing")

    def test_the_design_tab_for_a_linked_note_or_design_folder(self):
        for row in TABLE["verbs"]["design"]:
            with self.subTest(case=row["case"]):
                design = self.hub / "design"
                if design.is_symlink():
                    design.unlink()
                elif design.exists():
                    shutil.rmtree(design)
                for folder in (self.hub / "elsewhere", self.base / "out"):
                    (folder / "idea.md").write_text(LINKED_IDEA, encoding="utf-8")
                    (folder / "design").mkdir(exist_ok=True)
                    (folder / "design" / "linked-idea.md").write_text(LINKED_IDEA, encoding="utf-8")
                link, target = row["link"]
                if link != "hub/design":
                    design.mkdir()
                self.link(link, target)
                titles = [d.title for d in notes.list_hub_designs([], with_cards=False).designs]
                self.assertEqual("Linked idea" in titles, row["shown"], titles)

    def test_the_burn_route_for_a_linked_readings_file(self):
        readings = config.hub_folder("usage") / usage.usage_readings_folder()
        readings.mkdir(parents=True)
        for folder in (self.hub / "elsewhere", self.base / "out"):
            (folder / "readings.json").write_text('{"entries": []}\n', encoding="utf-8")
        for row in TABLE["verbs"]["burn"]:
            with self.subTest(case=row["case"]):
                name = "2026-01-05-linked.json"
                if (readings / name).is_symlink():
                    (readings / name).unlink()
                self.link(str((readings / name).relative_to(self.base)), row["target"])
                listed = [n for n, *_ in usage._readings_key()]
                self.assertEqual(name in listed, row["shown"], listed)

    def entry_row(self, row: dict, text: str) -> None:
        """A verbs row's link, made after its target: a file with ``text``, or a
        folder holding the entry. Whatever stood at the link's path goes first."""
        rel, target = (part.replace("{slug}", "space") for part in row["link"])
        where = self.base / rel
        if where.is_symlink() or where.is_file():
            where.unlink()
        elif where.exists():
            shutil.rmtree(where)
        where.parent.mkdir(parents=True, exist_ok=True)
        written = self.target(target)
        end = Path(written) if os.path.isabs(written) else where.parent / written
        if row.get("folder"):
            (end / row["entry"]).parent.mkdir(parents=True, exist_ok=True)
            (end / row["entry"]).write_text(text, encoding="utf-8")
        else:
            end.parent.mkdir(parents=True, exist_ok=True)
            end.write_text(text, encoding="utf-8")
        self.link(rel, target)

    def test_the_1on1_page_for_a_linked_session(self):
        text = (SAMPLES / "manager" / "current" / "2026-01-22.md").read_text(encoding="utf-8")
        for row in TABLE["verbs"]["meetings"]:
            with self.subTest(case=row["case"]):
                self.entry_row(row, text)
                names = [i["filename"] for i in self.client.get("/api/manager").json()["items"]]
                self.assertEqual(row["entry"] in names, row["found"], names)

    def test_the_growth_page_for_a_linked_item(self):
        text = (
            SAMPLES / "growth" / "current" / "training-2026-03-02-distributed-systems-fundamentals.prompt.md"
        ).read_text(encoding="utf-8")
        for row in TABLE["verbs"]["growth"]:
            with self.subTest(case=row["case"]):
                self.entry_row(row, text)
                names = [i.filename for i in growth._read_all()]
                self.assertEqual(row["entry"] in names, row["found"], names)

    def test_the_reviews_page_for_a_linked_review(self):
        for row in TABLE["verbs"]["reviews"]:
            with self.subTest(case=row["case"]):
                self.entry_row(row, "# Review\n")
                found = [r for r in reporting._scan_reviews("space") if r[4].name == Path(row["entry"]).name]
                self.assertEqual(bool(found), row["found"], found)

    def test_the_resume_page_for_a_linked_resume(self):
        for row in TABLE["verbs"]["resume"]:
            with self.subTest(case=row["case"]):
                self.entry_row(row, "# Resume\n")
                self.assertEqual(self.client.get("/api/resume").status_code == 200, row["found"])


class TheDiskCase(unittest.TestCase):
    """``disk_case`` over listings stated outright, so every rule is asked on any disk."""

    def spelled(self, listings: dict, path: str) -> str:
        def listdir(where):
            key = os.path.normcase(os.fspath(where))
            for folder, names in listings.items():
                if os.path.normcase(folder) == key:
                    return list(names)
            raise FileNotFoundError(where)

        with mock.patch.object(config.os, "listdir", side_effect=listdir):
            return disk_case(path)

    def test_a_name_in_another_case_takes_the_listing_spelling(self):
        listings = {
            os.sep: ["base"],
            os.path.join(os.sep, "base"): ["hub"],
            os.path.join(os.sep, "base", "hub"): ["note.md"],
        }
        self.assertEqual(
            self.spelled(listings, os.path.join(os.sep, "base", "HUB", "note.md")),
            os.path.join(os.sep, "base", "hub", "note.md"),
        )

    def test_two_entries_that_differ_only_by_case_keep_the_typed_one(self):
        listings = {
            os.sep: ["base"],
            os.path.join(os.sep, "base"): ["hub", "Hub"],
            os.path.join(os.sep, "base", "Hub"): ["note.md"],
        }
        self.assertEqual(
            self.spelled(listings, os.path.join(os.sep, "base", "Hub", "note.md")),
            os.path.join(os.sep, "base", "Hub", "note.md"),
        )

    def test_a_name_matching_two_entries_by_case_is_kept_as_typed(self):
        listings = {os.sep: ["base"], os.path.join(os.sep, "base"): ["hub", "Hub"]}
        self.assertEqual(
            self.spelled(listings, os.path.join(os.sep, "base", "HUB", "x")), os.path.join(os.sep, "base", "HUB", "x")
        )

    def test_a_name_that_is_not_there_keeps_the_rest_as_written(self):
        listings = {os.sep: ["base"], os.path.join(os.sep, "base"): ["hub"]}
        self.assertEqual(
            self.spelled(listings, os.path.join(os.sep, "base", "Gone", "HUB")),
            os.path.join(os.sep, "base", "Gone", "HUB"),
        )

    def test_a_name_with_no_letters_is_kept(self):
        listings = {os.sep: ["base"], os.path.join(os.sep, "base"): ["2026"]}
        self.assertEqual(
            self.spelled(listings, os.path.join(os.sep, "base", "2026")), os.path.join(os.sep, "base", "2026")
        )


class TheHubRootInAnotherCase(_Scratch):
    """End to end: the board and a card's read, with promptsRoot typed in
    another letter case on a disk that ignores case -- a relative link and an
    absolute link to a file inside the hub are both served, and a link that
    leads out of the hub is not."""

    def setUp(self):
        super().setUp()
        if not case_blind(self.base):
            self.skipTest("this disk respects letter case: HUB is not the hub")
        default = self.base / "config.default.json"
        default.write_text(
            json.dumps(
                {
                    "activeSpace": "space",
                    "promptsRoot": str(self.base / "HUB"),
                    "spaces": [{"slug": "space", "name": "Space", "status": "local", "promptsFolder": "space"}],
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
        for name in ("PROMPTS_ROOT", "P20_ACTIVE_SPACE"):
            os.environ.pop(name, None)
        self.link("hub/space/current/rel.prompt.md", "../../elsewhere/card.prompt.md")
        self.link("hub/space/current/abs.prompt.md", "{base}/hub/elsewhere/card.prompt.md")
        self.link("hub/space/current/out.prompt.md", "{base}/out/card.prompt.md")
        self.client = TestClient(app)

    def tearDown(self):
        for p in reversed(getattr(self, "_patches", [])):
            p.stop()
        super().tearDown()

    def test_the_board_lists_both_links_inside_and_not_the_one_out(self):
        self.assertEqual(os.path.basename(str(config.hub_root())), "HUB")
        body = self.client.get("/api/status").json()
        cards = sorted(c["file"] for c in body["prompts"])
        self.assertEqual(cards, ["abs.prompt.md", "card.prompt.md", "rel.prompt.md"])

    def test_a_card_read_serves_both_links_inside(self):
        for name in ("rel.prompt.md", "abs.prompt.md"):
            with self.subTest(name=name):
                r = self.client.get(f"/api/status/{name}")
                self.assertEqual(r.status_code, 200, r.text)
                self.assertIn("hub/elsewhere/card.prompt.md", r.json()["content"])

    def test_a_card_read_does_not_follow_a_link_out_of_the_hub(self):
        self.assertEqual(self.client.get("/api/status/out.prompt.md").status_code, 404)


if __name__ == "__main__":
    unittest.main()
