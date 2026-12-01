"""One rule for a link in the hub, asserted from the agent's side of one table.

Tests/fixtures/hub-links/table.json is the table; Tests/Test-HubLinks.ps1
asserts the same rows through the CLI's Scripts/Resolve-HubLink.ps1, so the
two halves cannot drift apart. Here a file row is asked of ``is_hub_file`` and
a folder row of ``hub_files`` (agent/core/config.py), and the verbs block of
the routes the CLI's Status and OrgChart answer beside: the board
(``/api/status``) and the Org route's reader (``find_org_chart``).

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

    from agent.app import app
    from agent.core import config
    from agent.core.config import _inside_root, hub_files, is_hub_file
    from agent.solitaire import org
except Exception as e:  # pragma: no cover - environment without the deps
    skip_module(f"cannot import the agent ({type(e).__name__}: {e})")

TABLE = json.loads((PKG_ROOT / "Tests" / "fixtures" / "hub-links" / "table.json").read_text(encoding="utf-8"))
ORG_CHART = PKG_ROOT / "samples" / "hub" / "org.json"
CARD = "card.prompt.md"


def expected(row) -> bool:
    """The row's answer on this host: one value, or one per platform."""
    followed = row["followed"]
    if isinstance(followed, dict):
        return followed["windows"] if os.name == "nt" else followed["default"]
    return followed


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
                if row.get("caseBlindDisk") and not (self.base / row["root"].upper()).exists():
                    self.skipTest(f"{row['case']}: this disk respects letter case")
                for rel, target in row["links"]:
                    self.link(rel, target)
                root = self.base / row["root"]
                path = self.base / row["path"]
                if row["kind"] == "file":
                    self.assertEqual(is_hub_file(path, root), expected(row))
                elif row["kind"] == "write":
                    # An entry that is there is taken only through is_hub_file; a
                    # new file only in a folder whose real path is inside the hub.
                    if os.path.lexists(path):
                        taken = is_hub_file(path, root)
                    else:
                        parent, real = os.path.realpath(path.parent), os.path.realpath(root)
                        taken = parent == real or _inside_root(parent, real)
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
                    "features": {"solitaireAgile": True},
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


if __name__ == "__main__":
    unittest.main()
