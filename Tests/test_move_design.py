"""MoveDesign (the Studio, core; design lifecycle L3; docs/modules/studio.md, "The verbs").

The verb typed in a fresh shell -- this package's module and nothing else, per
AGENTS.md "One toolkit per shell" -- standing in a scratch repository, or with
-Hub against a scratch hub. Nothing here touches this repository's own design/.

Every road (Spec, Archive shipped or dropped, Complete), every refusal in the
spec's table (exit 2, one sentence, nothing written), the journey lines, the
stamps, the bytes (LF for the scaffolded spec, a CRLF note kept CRLF), staging
without a commit in a repo, and storeSync in the hub.

Run:  python3 -m pytest Tests/test_move_design.py
"""

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

PKG_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(Path(__file__).resolve().parent))

from _shortpath import long_path  # noqa: E402

CONSTS = json.loads((PKG_ROOT / "consts.json").read_text(encoding="utf-8"))
CLOSED = CONSTS["stamps"]["closed"]
OUTCOME = CONSTS["stamps"]["outcome"]
CREATED = CONSTS["stamps"]["created"]
DOCS = CONSTS["design"]["docsLine"]
# The spec template's lead section, left as written when the note has no description.
LEAD_PLACEHOLDER = (
    (PKG_ROOT / "templates" / "Spec.template.md")
    .read_text(encoding="utf-8")
    .replace("\r\n", "\n")
    .split("## What is it\n\n", 1)[1]
    .split("\n", 1)[0]
)

ID_A = "aaaaaaaa-0000-4000-8000-000000000001"
ID_B = "bbbbbbbb-0000-4000-8000-000000000002"
ID_C = "cccccccc-0000-4000-8000-000000000003"
ID_D = "dddddddd-0000-4000-8000-000000000004"
ID_E = "eeeeeeee-0000-4000-8000-000000000005"
ID_F = "ffffffff-0000-4000-8000-000000000006"
ID_G = "99999999-0000-4000-8000-000000000007"
TODAY_RX = r"\d{4}-\d{2}-\d{2}"


def _pwsh():
    return shutil.which("pwsh")


def _git(path: Path, *args: str) -> str:
    out = subprocess.run(["git", "-C", str(path), *args], capture_output=True, text=True, check=False)
    return out.stdout + out.stderr


def _staged(path: Path) -> list[str]:
    """The index as A / D / M lines, renames split: what was staged, not how git pairs it."""
    return sorted(_git(path, "status", "--porcelain", "--no-renames").strip().splitlines())


@unittest.skipIf(_pwsh() is None, "pwsh is not on this machine")
class TheMoveDesignVerb(unittest.TestCase):
    NOTE = (
        f'---\nid: {ID_A}\ndescription: "What the board could show next"\n---\n\n# Board ideas\n\n'
        "> GitHub: https://github.com/o/r/issues/90\n\n## The idea\n\nText.\n\n**Created:** 2026-10-01\n"
    )
    CRLF_NOTE = f"---\r\nid: {ID_B}\r\n---\r\n\r\n# A second room\r\n\r\nCRLF note.\r\n"
    PAIR_NOTE = f"---\nid: {ID_C}\ndescription: 'The pair'\n---\n\n# The pair\n\n**Created:** 2026-09-01\n"
    PAIR_SPEC = f"---\nid: {ID_C}\n---\n\n# The pair (spec)\n\nContract.\n"
    LONELY_SPEC = f"---\nid: {ID_D}\n---\n\n# Lonely (spec)\n"
    DONE_NOTE = f"---\nid: {ID_E}\n---\n\n# Done\n\n{CLOSED} 2026-09-30\n"

    def setUp(self):
        self._tmp = tempfile.TemporaryDirectory()
        base = long_path(self._tmp.name)
        self.pkg = base / "pkg"
        self.hub = base / "hub"
        self.repo = base / "repo"
        self.pkg.mkdir()
        for item in ("utilities.psm1", "config.default.json", "consts.json"):
            shutil.copy(PKG_ROOT / item, self.pkg / item)
        for folder in ("Scripts", "Config", "Prompt20Toolkit", "templates"):
            shutil.copytree(PKG_ROOT / folder, self.pkg / folder)
        self.log = base / "log"
        self.log.mkdir()
        # The hub: a declared Space with its own design/, the root design/ and spec/, under git.
        (self.hub / "demo" / "current").mkdir(parents=True)
        (self.hub / "hub.json").write_text(
            json.dumps(
                {
                    "storeSync": "git",
                    "orgs": [
                        {"slug": "demo", "name": "Demo", "status": "local", "promptsFolder": "demo"},
                    ],
                }
            ),
            encoding="utf-8",
        )
        self.write(
            self.hub / "design/hub-note.md", f"---\nid: {ID_A}\n---\n\n# A hub note\n\n**Created:** 2026-10-02\n"
        )
        self.write(self.hub / "demo/design/space-note.md", f"---\nid: {ID_B}\n---\n\n# A Space's note\n")
        self.init_repo(self.hub)
        self.commit(self.hub)
        # The repository.
        self.write(self.repo / "design/board-ideas.md", self.NOTE)
        self.write(self.repo / "design/a-second-room.md", self.CRLF_NOTE)
        self.write(self.repo / "design/the-pair.md", self.PAIR_NOTE)
        self.write(self.repo / "spec/the-pair.spec.md", self.PAIR_SPEC)
        self.write(self.repo / "spec/lonely.spec.md", self.LONELY_SPEC)
        self.write(self.repo / "design/archive/done.md", self.DONE_NOTE)
        self.write(self.repo / "design/unstamped.md", "# No id\n")
        self.write(self.repo / "docs/board.md", "# Board docs\n")
        self.init_repo(self.repo)
        subprocess.run(
            ["git", "-C", str(self.repo), "remote", "add", "origin", "https://github.com/o/r.git"], check=True
        )
        self.commit(self.repo)

    def tearDown(self):
        self._tmp.cleanup()

    @staticmethod
    def init_repo(path: Path):
        subprocess.run(["git", "init", "-q", str(path)], check=True, capture_output=True)
        subprocess.run(["git", "-C", str(path), "config", "user.email", "t@t"], check=True)
        subprocess.run(["git", "-C", str(path), "config", "user.name", "t"], check=True)

    @staticmethod
    def commit(path: Path):
        subprocess.run(["git", "-C", str(path), "add", "-A"], check=True, capture_output=True)
        subprocess.run(["git", "-C", str(path), "commit", "-q", "-m", "init"], check=True, capture_output=True)

    @staticmethod
    def write(path: Path, text: str):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(text.encode("utf-8"))

    @staticmethod
    def read(path: Path) -> str:
        return path.read_bytes().decode("utf-8")

    @staticmethod
    def snapshot(root: Path) -> dict:
        return {str(p): p.read_bytes() for p in root.rglob("*") if p.is_file() and ".git" not in p.parts}

    def run_verbs(self, snippet: str, at: Path | None = None, local: dict | None = None) -> str:
        (self.pkg / "config.local.json").write_text(
            json.dumps(
                {
                    "promptsRoot": self.hub.as_posix(),
                    "activeOrg": "demo",
                    "quietStart": True,
                    **(local or {}),
                }
            ),
            encoding="utf-8",
        )

        def q(p):
            return str(p).replace("'", "''")

        at = at or self.repo
        body = (
            f"$env:PSModulePath = '{q(self.pkg)}'; $env:PROMPTS_ROOT = ''; $env:P20_USAGE_LOG_DIR = '{q(self.log)}'; "
            f"Import-Module '{q(self.pkg)}/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>$null 6>$null; "
            f"try {{ Set-Location -LiteralPath '{q(at)}' -ErrorAction Stop }} "
            f"catch {{ 'CD-FAILED: ' + $_; exit 97 }}; {snippet}"
        )
        env = {k: v for k, v in os.environ.items() if k != "PROMPTS_ROOT" and not k.startswith("TEAMS_WEBHOOK_")}
        out = subprocess.run(
            [_pwsh(), "-NoProfile", "-NonInteractive", "-Command", body],
            capture_output=True,
            text=True,
            timeout=240,
            env=env,
            check=False,
        )
        return out.stdout + out.stderr

    def move(self, args: str, at: Path | None = None, local: dict | None = None) -> str:
        return self.run_verbs(f"tkMoveDesign {args}; 'X=' + $LASTEXITCODE", at, local)

    def assert_refused(self, args: str, sentence: str, at: Path | None = None, local: dict | None = None):
        before = self.snapshot(at or self.repo)
        out = self.move(args, at, local)
        self.assertIn("X=2", out)
        self.assertEqual(out.count("Error:"), 1, out)
        self.assertIn(sentence, out)
        self.assertEqual(self.snapshot(at or self.repo), before, "a refusal wrote something")
        return out

    # -- The verb is there --------------------------------------------------------

    def test_the_bridge_can_call_it_and_help_answers(self):
        out = self.run_verbs("'MAP=' + (Get-P20CommandMap); tkMoveDesign -Help")
        self.assertIn('"MoveDesign"', out)
        self.assertIn("-To Spec|Archive|Complete", out)

    def test_what_if_names_the_git_root_and_writes_nothing(self):
        before = self.snapshot(self.repo)
        out = self.move("board-ideas -To Spec -WhatIf")
        first = out.strip().split("\n")[0]
        self.assertTrue(first.startswith("Git root: ") and first.endswith("repo"), out)
        self.assertIn("Would scaffold spec/board-ideas.spec.md", out)
        self.assertIn("Would append to design/board-ideas.md", out)
        self.assertIn("X=0", out)
        self.assertEqual(self.snapshot(self.repo), before)
        self.assertEqual(_git(self.repo, "status", "--porcelain").strip(), "")

    # -- -To Spec -------------------------------------------------------------------

    def test_to_spec_scaffolds_the_spec_and_writes_the_journey(self):
        out = self.move("board-ideas -To Spec")
        self.assertIn("X=0", out)
        spec = self.repo / "spec/board-ideas.spec.md"
        raw = spec.read_bytes()
        self.assertFalse(raw.startswith(b"\xef\xbb\xbf"), "a BOM")
        self.assertNotIn(b"\r\n", raw, "the scaffolded spec is LF")
        text = raw.decode("utf-8")
        self.assertTrue(
            text.startswith(
                f'---\nid: {ID_A}\ndescription: "What the board could show next"\n---\n\n'
                "# Board ideas (spec)\n\n## What is it\n\nWhat the board could show next\n\n"
                "> GitHub: https://github.com/o/r/issues/90\n\nVersion 0.1"
            ),
            text[:320],
        )
        # The lead section opens the spec, before the thread and the version lines, and
        # the numbered sections keep their numbers.
        headings = re.findall(r"(?m)^#{1,6} .*$", text)
        self.assertEqual(headings[:3], ["# Board ideas (spec)", "## What is it", "## 1. Problem"], headings)
        note = self.read(self.repo / "design/board-ideas.md")
        self.assertRegex(
            note,
            r"## Journey\n\n- 2026-10-01 Design: written as design/board-ideas\.md in o/r\. "
            r"Thread: https://github\.com/o/r/issues/90\n- "
            + TODAY_RX
            + r" Spec: became spec/board-ideas\.spec\.md in o/r\.\n\n\*\*Created:\*\* 2026-10-01\n$",
        )
        # Staged, never committed: the product's history is the engineer's.
        self.assertEqual(_staged(self.repo), ["A  spec/board-ideas.spec.md", "M  design/board-ideas.md"])
        self.assertEqual(_git(self.repo, "rev-list", "--count", "HEAD").strip(), "1")
        self.assertIn("Staged, not committed", out)
        self.assertIn('git commit -m "design: Board ideas graduates to spec/board-ideas.spec.md"', out)

    def test_a_block_scalar_description_reaches_the_spec_as_one_line(self):
        for name, head in (("folded", ">"), ("literal", "|")):
            with self.subTest(name):
                self.write(
                    self.repo / f"design/{name}-note.md",
                    f"---\nid: aaaaaaaa-0000-4000-8000-0000000000{'a1' if name == 'folded' else 'a2'}\n"
                    f"description: {head}\n  The board shows\n  what is next.\n---\n\n# {name} note\n",
                )
                self.commit(self.repo)
                out = self.move(f"{name}-note -To Spec")
                self.assertIn("X=0", out)
                text = self.read(self.repo / f"spec/{name}-note.spec.md")
                front = text.split("\n---\n", 1)[0].split("\n")
                self.assertEqual(len(front), 3, front)
                self.assertEqual(front[2], 'description: "The board shows what is next."')

    def test_a_note_with_no_thread_gets_a_spec_without_the_line(self):
        self.move("a-second-room -To Spec")
        text = self.read(self.repo / "spec/a-second-room.spec.md")
        self.assertTrue(
            text.startswith(
                f'---\nid: {ID_B}\ndescription: ""\n---\n\n# A second room (spec)\n\n## What is it\n\n'
                f"{LEAD_PLACEHOLDER}\n\nVersion 0.1"
            ),
            text[:320],
        )
        self.assertNotIn("> GitHub:", text)
        # The CRLF note keeps its endings, journey and all; no Created line, so the
        # journey closes the file.
        raw = (self.repo / "design/a-second-room.md").read_bytes()
        self.assertNotIn(b"\n", raw.replace(b"\r\n", b""), "a bare LF")
        self.assertIn(b"## Journey\r\n\r\n- ", raw)

    def test_to_spec_refusals(self):
        self.assert_refused("the-pair -To Spec", "already carries its id in spec/the-pair.spec.md")
        self.assert_refused("lonely -To Spec", "has no note to graduate")
        self.assert_refused("done -To Spec", "a note in design/archive/ does not graduate")
        self.write(self.repo / "spec/board-ideas.spec.md", "# Already here\n")
        self.assert_refused("board-ideas -To Spec", "spec/board-ideas.spec.md already exists. Not overwriting it.")

    # -- -To Archive ----------------------------------------------------------------

    def test_to_archive_shipped(self):
        out = self.move("a-second-room.md -To Archive")
        self.assertIn("X=0", out)
        self.assertFalse((self.repo / "design/a-second-room.md").exists())
        raw = (self.repo / "design/archive/a-second-room.md").read_bytes()
        self.assertNotIn(b"\n", raw.replace(b"\r\n", b""), "a bare LF line in a CRLF note")
        text = raw.decode("utf-8").replace("\r\n", "\n")
        self.assertRegex(text, rf"{re.escape(CLOSED)} {TODAY_RX}\n{re.escape(OUTCOME)} shipped\n")
        self.assertRegex(
            text,
            r"\n- "
            + TODAY_RX
            + r" Shipped: shipped as written\. This note is now design/archive/a-second-room\.md in o/r\.\n",
        )
        # The journey sits above the stamps, not under them.
        self.assertLess(text.index("## Journey"), text.index(CLOSED))
        self.assertEqual(_staged(self.repo), ["A  design/archive/a-second-room.md", "D  design/a-second-room.md"])

    def test_an_empty_closed_line_is_filled_in_place(self):
        path = self.repo / "design/a-second-room.md"
        self.write(path, self.read(path).replace("\r\n", "\n").replace("\n", "\r\n") + f"{CLOSED}\r\nAfter.\r\n")
        self.commit(self.repo)
        out = self.move("a-second-room.md -To Archive")
        self.assertIn("X=0", out)
        raw = (self.repo / "design/archive/a-second-room.md").read_bytes().decode("utf-8")
        self.assertRegex(raw, rf"{re.escape(CLOSED)} {TODAY_RX}\r\nAfter\.\r\n")
        self.assertEqual(raw.count(CLOSED), 1, raw)

    def test_an_empty_closed_line_in_a_spec_is_filled_and_nothing_is_added_at_the_end(self):
        path = self.repo / "spec/the-pair.spec.md"
        self.write(path, self.read(path).rstrip("\n") + f"\n\n{CLOSED}\n\nAfter.\n")
        self.commit(self.repo)
        out = self.move("cccccccc -To Complete -Doc docs/board.md")
        self.assertIn("X=0", out)
        text = self.read(self.repo / "spec/archive/the-pair.spec.md").replace("\r\n", "\n")
        self.assertRegex(text, rf"\n{re.escape(CLOSED)} {TODAY_RX}\n\nAfter\.\n$")

    def test_what_if_names_the_date_a_dated_closed_line_keeps(self):
        path = self.repo / "design/board-ideas.md"
        self.write(path, self.read(path).rstrip("\n") + f"\n{CLOSED} 2020-05-05\n")
        self.commit(self.repo)
        out = self.move("board-ideas -To Archive -WhatIf")
        self.assertIn(f"with {CLOSED} 2020-05-05 and", out)

    def test_to_archive_dropped_needs_its_reason_and_writes_it(self):
        self.assert_refused("a-second-room -To Archive -Dropped", "-Dropped needs -Reason")
        out = self.move('a-second-room -To Archive -Dropped -Reason "The Lounge already does this"')
        self.assertIn("X=0", out)
        text = self.read(self.repo / "design/archive/a-second-room.md").replace("\r\n", "\n")
        self.assertIn(f"{OUTCOME} dropped\n", text)
        self.assertRegex(
            text,
            r"- "
            + TODAY_RX
            + r" Dropped: The Lounge already does this\. This note is now design/archive/a-second-room\.md in o/r\.",
        )

    def test_to_archive_refusals(self):
        self.assert_refused(
            "the-pair -To Archive", "its spec spec/the-pair.spec.md is live, so the note does not archive alone"
        )
        self.assert_refused("lonely -To Archive", "has no note to archive")
        self.assert_refused("done -To Archive", "already in design/archive/done.md")
        self.write(self.repo / "design/archive/board-ideas.md", "# Already here\n")
        self.assert_refused(
            "board-ideas -To Archive", "design/archive/board-ideas.md already exists. Not overwriting it."
        )
        self.assert_refused("board-ideas -To Spec -Dropped", "-Dropped belongs to -To Archive")

    # -- -To Complete ---------------------------------------------------------------

    def test_to_complete_archives_both_and_writes_the_docs_line(self):
        out = self.move("cccccccc -To Complete -Doc docs/board.md")
        self.assertIn("X=0", out)
        self.assertFalse((self.repo / "design/the-pair.md").exists())
        self.assertFalse((self.repo / "spec/the-pair.spec.md").exists())
        spec = self.read(self.repo / "spec/archive/the-pair.spec.md")
        self.assertTrue(
            spec.startswith(f"---\nid: {ID_C}\n---\n\n# The pair (spec)\n\n{DOCS} docs/board.md\n\nContract.\n"), spec
        )
        self.assertRegex(spec, rf"{re.escape(CLOSED)} {TODAY_RX}\n$")
        note = self.read(self.repo / "design/archive/the-pair.md")
        self.assertRegex(
            note,
            r"- 2026-09-01 Design: written as design/the-pair\.md in o/r\.\n- "
            + TODAY_RX
            + r" Complete: built\. The docs are docs/board\.md\. This note is now design/archive/the-pair\.md "
            r"and the spec is spec/archive/the-pair\.spec\.md, in o/r\.\n",
        )
        self.assertRegex(note, rf"\*\*Created:\*\* 2026-09-01\n{re.escape(CLOSED)} {TODAY_RX}\n$")
        self.assertEqual(
            _staged(self.repo),
            [
                "A  design/archive/the-pair.md",
                "A  spec/archive/the-pair.spec.md",
                "D  design/the-pair.md",
                "D  spec/the-pair.spec.md",
            ],
        )
        self.assertEqual(_git(self.repo, "rev-list", "--count", "HEAD").strip(), "1")

    def test_a_spec_standing_alone_completes_without_a_note(self):
        out = self.move("lonely -To Complete -Doc docs/board.md")
        self.assertIn("X=0", out)
        self.assertTrue((self.repo / "spec/archive/lonely.spec.md").exists())
        self.assertIn(f"{DOCS} docs/board.md", self.read(self.repo / "spec/archive/lonely.spec.md"))

    # -- The Docs line: under the title the title rule finds (and under the lead section when
    # it opens the body), never above the frontmatter --

    TITLED_NOTE = f"---\nid: {ID_F}\n---\n\n# Titled\n"

    def complete_spec(self, spec_text: str) -> bytes:
        """A stamped note and its spec (the spec's text as given), completed: the archived spec's bytes."""
        self.write(self.repo / "design/titled.md", self.TITLED_NOTE)
        self.write(self.repo / "spec/titled.spec.md", spec_text)
        self.commit(self.repo)
        out = self.move("ffffffff -To Complete -Doc docs/board.md")
        self.assertIn("X=0", out)
        self.assertNotIn("Error:", out)
        return (self.repo / "spec/archive/titled.spec.md").read_bytes()

    def read_id(self, path: Path) -> str:
        """The id the CLI's reader takes from the file, '' for none."""
        scripts = str(self.pkg / "Scripts").replace("'", "''")
        file = str(path).replace("'", "''")
        out = self.run_verbs(
            f". (Join-Path '{scripts}' 'Read-DesignTree.ps1'); "
            f"'ID=' + (Get-P20FileId -Text ([System.IO.File]::ReadAllText('{file}')))"
        )
        m = re.search(r"ID=(\S*)", out)
        return m.group(1) if m else ""

    def test_a_spec_titled_by_a_second_level_heading_keeps_its_frontmatter_and_its_id(self):
        raw = self.complete_spec(f"---\nid: {ID_F}\n---\n\n## Title\nThe titled spec\n\n## Contract\n\nWords.\n")
        text = raw.decode("utf-8")
        self.assertTrue(text.startswith(f"---\nid: {ID_F}\n---\n"), text)
        self.assertEqual(text.count(DOCS), 1, text)
        self.assertTrue(
            text.startswith(
                f"---\nid: {ID_F}\n---\n\n## Title\nThe titled spec\n\n{DOCS} docs/board.md\n\n## Contract\n"
            ),
            text,
        )
        self.assertEqual(self.read_id(self.repo / "spec/archive/titled.spec.md"), ID_F)

    def test_a_crlf_spec_titled_by_a_second_level_heading_stays_crlf(self):
        raw = self.complete_spec(f"---\r\nid: {ID_F}\r\n---\r\n\r\n## Title\r\nThe titled spec\r\n\r\nWords.\r\n")
        self.assertNotIn(b"\n", raw.replace(b"\r\n", b""), "a bare LF line in a CRLF spec")
        self.assertTrue(
            raw.startswith(
                f"---\r\nid: {ID_F}\r\n---\r\n\r\n## Title\r\nThe titled spec\r\n\r\n{DOCS} docs/board.md\r\n\r\n"
                "Words.\r\n".encode()
            ),
            raw,
        )
        self.assertEqual(self.read_id(self.repo / "spec/archive/titled.spec.md"), ID_F)

    def test_a_spec_with_frontmatter_and_no_title_gets_the_line_as_its_first_body_line(self):
        raw = self.complete_spec(f"---\nid: {ID_F}\n---\n\n## Contract\n\nWords.\n")
        text = raw.decode("utf-8")
        self.assertTrue(text.startswith(f"---\nid: {ID_F}\n---\n\n{DOCS} docs/board.md\n\n## Contract\n"), text)
        self.assertEqual(self.read_id(self.repo / "spec/archive/titled.spec.md"), ID_F)

    def test_the_docs_line_placement_table(self):
        """The placement rule row by row, text in and text out, over the writer's own text half."""
        rows = [
            # A '# ' title: under it, as before.
            ("---\nid: x\n---\n\n# T\n\nWords.\n", "---\nid: x\n---\n\n# T\n\nD\n\nWords.\n"),
            ("---\nid: x\n---\n\n# T\nWords.\n", "---\nid: x\n---\n\n# T\n\nD\n\nWords.\n"),
            # A '## Title' section: under the title line, so the title still reads.
            ("---\nid: x\n---\n\n## Title\nT\n\n## C\n", "---\nid: x\n---\n\n## Title\nT\n\nD\n\n## C\n"),
            ("## Title\n\nT\n## C\n", "## Title\n\nT\n\nD\n\n## C\n"),
            # Frontmatter and no title the rule reads: the body's first line.
            ("---\nid: x\n---\n\n## C\n", "---\nid: x\n---\n\nD\n\n## C\n"),
            ("---\nid: x\n---\n## C\n\n# Deep\n", "---\nid: x\n---\n\nD\n\n## C\n\n# Deep\n"),
            ("---\nid: x\n---\n\n## Title\n\n## C\n", "---\nid: x\n---\n\nD\n\n## Title\n\n## C\n"),
            ("---\nid: x\n---\n", "---\nid: x\n---\n\nD\n"),
            # No frontmatter, no heading: the top, as before.
            ("Just words.\n", "\nD\n\nJust words.\n"),
            # The lead section opens the body: under its first paragraph, so it stays first.
            (
                "---\nid: x\n---\n\n# T\n\n## What is it\n\nL.\n\n> GitHub: u\n\nV\n",
                "---\nid: x\n---\n\n# T\n\n## What is it\n\nL.\n\nD\n\n> GitHub: u\n\nV\n",
            ),
            ("# T\n\n## What is it\n\nL one\nL two\n## C\n", "# T\n\n## What is it\n\nL one\nL two\n\nD\n\n## C\n"),
            ("# T\n\n## What is it\n\n## C\n", "# T\n\n## What is it\n\nD\n\n## C\n"),
            # A lead that is not the first thing after the title is passed over: under the title.
            ("# T\n\nWords.\n\n## What is it\n\nL.\n", "# T\n\nD\n\nWords.\n\n## What is it\n\nL.\n"),
            # The line is there already: nothing changes.
            ("---\nid: x\n---\n\n> Docs: a.md\n", "---\nid: x\n---\n\n> Docs: a.md\n"),
        ]
        payload = json.dumps([r[0] for r in rows]).replace("'", "''")
        scripts = str(self.pkg / "Scripts").replace("'", "''")
        out = self.run_verbs(
            f". (Join-Path '{scripts}' 'Read-DesignTree.ps1'); "
            f"$rows = '{payload}' | ConvertFrom-Json; "
            "$res = @(foreach ($r in $rows) { Add-P20DocsLineText -Text $r -DocsLine 'D' }); "
            "'JSON=' + (ConvertTo-Json -InputObject $res -Compress)"
        )
        got = json.loads(out[out.index("JSON=") + 5 :].strip().splitlines()[0])
        for (given, want), have in zip(rows, got, strict=True):
            self.assertEqual(have, want, given)

    def test_the_lead_section_fill_table(self):
        """The lead section's first paragraph becomes the description, row by row, over the writers' text half."""
        rows = [
            # The placeholder paragraph is replaced; the rest of the file is not touched.
            (("# T\n\n## What is it\n\nPlaceholder.\n\n## P\n", "Desc."), "# T\n\n## What is it\n\nDesc.\n\n## P\n"),
            (("# T\n\n## What is it\n\nOne\nTwo\n\nKept.\n", "Desc."), "# T\n\n## What is it\n\nDesc.\n\nKept.\n"),
            # An empty section, or one at the end of the file, gets the paragraph.
            (("# T\n\n## What is it\n## P\n", "Desc."), "# T\n\n## What is it\n\nDesc.\n\n## P\n"),
            (("# T\n\n## What is it", "Desc."), "# T\n\n## What is it\n\nDesc."),
            # A description over several lines is one paragraph.
            (("# T\n\n## What is it\n\nP.\n", "One.\nTwo."), "# T\n\n## What is it\n\nOne. Two.\n"),
            # No description, or no lead heading: unchanged.
            (("# T\n\n## What is it\n\nPlaceholder.\n", ""), "# T\n\n## What is it\n\nPlaceholder.\n"),
            (("# T\n\n## Problem\n\nP.\n", "Desc."), "# T\n\n## Problem\n\nP.\n"),
            # The heading is matched as written, case and all.
            (("# T\n\n## What Is It\n\nP.\n", "Desc."), "# T\n\n## What Is It\n\nP.\n"),
        ]
        payload = json.dumps([{"t": r[0][0], "d": r[0][1]} for r in rows]).replace("'", "''")
        scripts = str(self.pkg / "Scripts").replace("'", "''")
        out = self.run_verbs(
            f". (Join-Path '{scripts}' 'Read-DesignTree.ps1'); "
            f"$rows = '{payload}' | ConvertFrom-Json; "
            "$res = @(foreach ($r in $rows) { Set-P20DesignLeadText -Text $r.t -Description $r.d }); "
            "'JSON=' + (ConvertTo-Json -InputObject $res -Compress)"
        )
        got = json.loads(out[out.index("JSON=") + 5 :].strip().splitlines()[0])
        for (given, want), have in zip(rows, got, strict=True):
            self.assertEqual(have, want, given)

    def test_to_complete_refusals(self):
        self.assert_refused("the-pair -To Complete", "-Doc <path> names the document it landed in")
        self.assert_refused(
            "the-pair -To Complete -Doc docs/nope.md", "-Doc docs/nope.md does not exist in this repository"
        )
        self.assert_refused("board-ideas -To Complete -Doc docs/board.md", "'Board ideas' is Design, not Spec")
        self.assert_refused("done -To Complete -Doc docs/board.md", "is Archived, not Spec")

    # -- -To Archive -Dropped on a Spec ---------------------------------------------

    def test_dropping_a_spec_archives_both_files_together(self):
        self.assert_refused("the-pair -To Archive -Dropped", "-Dropped needs -Reason")
        out = self.move('cccccccc -To Archive -Dropped -Reason "Never built"')
        self.assertIn("X=0", out)
        self.assertFalse((self.repo / "design/the-pair.md").exists())
        self.assertFalse((self.repo / "spec/the-pair.spec.md").exists())
        spec = self.read(self.repo / "spec/archive/the-pair.spec.md")
        self.assertRegex(spec, rf"{re.escape(CLOSED)} {TODAY_RX}\n{re.escape(OUTCOME)} dropped\n$")
        self.assertNotIn(DOCS, spec)
        note = self.read(self.repo / "design/archive/the-pair.md")
        self.assertRegex(
            note,
            r"- 2026-09-01 Design: written as design/the-pair\.md in o/r\.\n- "
            + TODAY_RX
            + r" Dropped: Never built\. This note is now design/archive/the-pair\.md "
            r"and the spec is spec/archive/the-pair\.spec\.md, in o/r\.\n",
        )
        self.assertRegex(note, rf"{re.escape(CLOSED)} {TODAY_RX}\n{re.escape(OUTCOME)} dropped\n$")
        self.assertEqual(
            _staged(self.repo),
            [
                "A  design/archive/the-pair.md",
                "A  spec/archive/the-pair.spec.md",
                "D  design/the-pair.md",
                "D  spec/the-pair.spec.md",
            ],
        )

    def test_a_live_spec_still_refuses_archive_without_dropped(self):
        self.assert_refused("the-pair -To Archive", "its spec spec/the-pair.spec.md is live")
        self.assert_refused("the-pair -To Archive", "-To Archive -Dropped -Reason <text> drops both")

    def test_a_spec_standing_alone_can_be_dropped(self):
        out = self.move('lonely -To Archive -Dropped -Reason "No longer wanted"')
        self.assertIn("X=0", out)
        self.assertRegex(self.read(self.repo / "spec/archive/lonely.spec.md"), rf"{re.escape(OUTCOME)} dropped\n$")

    # -- Naming the design ------------------------------------------------------------

    def test_names_an_id_prefix_a_file_or_a_stem_and_refuses_the_ambiguous_and_the_unknown(self):
        self.assert_refused("nothing-here -To Spec", "No design named 'nothing-here' in this repository")
        self.assert_refused("unstamped -To Spec", "design/unstamped.md is not a design yet: it carries no id")
        self.write(self.repo / "design/twin.md", "---\nid: aaaaaaaa-1111-4000-8000-000000000009\n---\n\n# Twin\n")
        self.assert_refused("aaaaaaaa -To Spec", "'aaaaaaaa' names 2 designs in this repository")
        self.assert_refused("-To Spec", "MoveDesign needs the design to move")
        self.assert_refused("board-ideas", "MoveDesign needs -To")
        out = self.move("the-pair.spec.md -To Complete -Doc docs/board.md -WhatIf")
        self.assertIn("Would move spec/the-pair.spec.md", out)

    # -- The hub: -Hub, -Hub -Space, storeSync ----------------------------------------

    def test_hub_moves_follow_store_sync(self):
        out = self.move("hub-note -To Archive -Hub", at=self.hub)
        self.assertIn("X=0", out)
        first = out.strip().split("\n")[0]
        self.assertTrue(first.startswith("Hub: ") and first.endswith("hub"), out)
        self.assertTrue((self.hub / "design/archive/hub-note.md").exists())
        self.assertIn("Committed.", out)
        self.assertEqual(_git(self.hub, "rev-list", "--count", "HEAD").strip(), "2")
        self.assertEqual(_git(self.hub, "status", "--porcelain").strip(), "")
        text = self.read(self.hub / "design/archive/hub-note.md")
        self.assertIn("This note is now design/archive/hub-note.md in the hub.", text)

    def test_a_hub_move_whose_commit_fails_is_a_stated_refusal(self):
        hook = self.hub / ".git" / "hooks" / "pre-commit"
        hook.write_bytes(b"#!/bin/sh\necho 'hook says no'\nexit 1\n")
        hook.chmod(0o755)  # git runs a hook only when it is executable; Windows ignores the bit
        out = self.move("hub-note -To Archive -Hub", at=self.hub)
        self.assertIn("X=2", out)
        self.assertEqual(out.count("Error:"), 1, out)
        self.assertIn("is not committed", out)
        self.assertIn("hook says no", out)
        self.assertIn("Hint:", out)
        self.assertNotIn("Committed.", out)
        self.assertTrue((self.hub / "design/archive/hub-note.md").exists(), "the move is on disk")
        self.assertFalse((self.hub / "design/hub-note.md").exists())
        self.assertEqual(_git(self.hub, "rev-list", "--count", "HEAD").strip(), "1")

    def test_hub_space_moves_that_spaces_own_folder(self):
        out = self.move("space-note -To Archive -Hub -Space demo -Dropped -Reason because", at=self.hub)
        self.assertIn("X=0", out)
        self.assertTrue((self.hub / "demo/design/archive/space-note.md").exists())
        self.assertIn("in the hub (demo).", self.read(self.hub / "demo/design/archive/space-note.md"))
        self.assert_refused("space-note -To Archive -Hub -Space nowhere", "No Space 'nowhere' is declared", at=self.hub)
        # -Space alone is the Space's own repository; Demo has no GitHub address, so no checkout.
        self.assert_refused(
            "space-note -To Archive -Space demo", "The Demo Space has no checkout here to move a design in", at=self.hub
        )
        self.assert_refused("space-note -To Archive -Space nowhere", "No Space 'nowhere' is declared", at=self.hub)

    # -- -Hub -Space -To Complete: -Doc is the Space's repository's, not the hub's ------

    def test_hub_space_complete_finds_the_clone_through_its_configured_checkout(self):
        archived = self.space_with_a_spec("https://github.com/o/r")
        local = {"spaceCheckouts": {"prod": {"path": self.repo.as_posix()}}}
        out = self.move("shipped -Hub -Space prod -To Complete -Doc docs/board.md", at=self.hub, local=local)
        self.assertIn("X=0", out)
        self.assertRegex(out, r"Doc: docs/board\.md in o/r at .*repo")
        self.assertIn(f"{DOCS} docs/board.md", self.read(archived))

    # -- -Space alone: the Space's own repository, in its checkout here (#146) ---------

    def commits(self, path: Path) -> int:
        return len(_git(path, "rev-list", "--all").split())

    def test_space_moves_stage_in_its_configured_checkout_and_never_commit(self):
        self.space_with_a_spec("https://github.com/o/r")
        local = {"spaceCheckouts": {"prod": {"path": self.repo.as_posix()}}}
        before = self.commits(self.repo)
        # Standing in the hub -- as the bridge stands in the package: the setting finds the clone.
        out = self.move("board-ideas -To Archive -Space prod", at=self.hub, local=local)
        self.assertIn("X=0", out)
        self.assertNotIn("Error:", out)
        first = out.strip().split("\n")[0]
        self.assertRegex(first, r"^Git root: .*repo \(the Prod Space's checkout\)$")
        self.assertIn("Staged, not committed. Suggested:", out)
        self.assertIn('git commit -m "design: Board ideas archived (shipped)"', out)
        self.assertNotIn("Committed.", out)
        self.assertEqual(self.commits(self.repo), before, "the move committed")
        self.assertEqual(_staged(self.repo), ["A  design/archive/board-ideas.md", "D  design/board-ideas.md"])
        self.assertIn(
            "This note is now design/archive/board-ideas.md in o/r.",
            self.read(self.repo / "design/archive/board-ideas.md"),
        )
        # The hub is untouched.
        self.assertEqual(_git(self.hub, "status", "--porcelain").strip(), "")

    def test_space_moves_take_every_road(self):
        self.space_with_a_spec("https://github.com/o/r")
        local = {"spaceCheckouts": {"prod": {"path": (self.repo / "design").as_posix()}}}  # a folder inside the clone
        out = self.move("board-ideas -To Spec -Space prod", at=self.hub, local=local)
        self.assertIn("X=0", out)
        self.assertTrue((self.repo / "spec/board-ideas.spec.md").exists())
        out = self.move("the-pair -To Complete -Doc docs/board.md -Space prod", at=self.hub, local=local)
        self.assertIn("X=0", out)
        self.assertTrue((self.repo / "spec/archive/the-pair.spec.md").exists())
        out = self.move("a-second-room -To Archive -Dropped -Reason no -Space prod", at=self.hub, local=local)
        self.assertIn("X=0", out)
        self.assertIn("Staged, not committed.", out)

    def test_a_space_with_no_checkout_here_refuses_and_names_the_setting(self):
        self.space_with_a_spec("https://github.com/o/r")
        out = self.assert_refused(
            "board-ideas -To Archive -Space prod",
            "The Prod Space has no checkout here to move a design in",
            at=self.hub,
        )
        self.assertIn("spaceCheckouts.prod.path is not set", out)
        self.assertIn("Config -Set spaceCheckouts.prod.path=", out)
        self.assertEqual(_staged(self.repo), [])

    def test_a_configured_checkout_of_another_repository_is_passed_over_and_said(self):
        self.space_with_a_spec("https://github.com/o/other")
        local = {"spaceCheckouts": {"prod": {"path": self.repo.as_posix()}}}
        out = self.assert_refused(
            "board-ideas -To Archive -Space prod", "The Prod Space has no checkout here", at=self.hub, local=local
        )
        self.assertIn("is a clone of o/r, not o/other", out)
        self.assertEqual(_staged(self.repo), [])

    def test_the_configured_checkout_wins_over_the_folder_you_stand_in(self):
        # A second clone of o/r: the setting is the one used, wherever you stand.
        second = self.hub.parent / "second"
        shutil.copytree(self.repo, second)
        self.space_with_a_spec("https://github.com/o/r")
        local = {"spaceCheckouts": {"prod": {"path": second.as_posix()}}}
        out = self.move("board-ideas -To Archive -Space prod", at=self.repo, local=local)
        self.assertIn("X=0", out)
        self.assertRegex(out.strip().split("\n")[0], r"second \(the Prod Space's checkout\)$")
        self.assertTrue((second / "design/archive/board-ideas.md").exists())
        self.assertTrue((self.repo / "design/board-ideas.md").exists())

    def space_with_a_spec(self, org: str) -> Path:
        """A Space 'prod' whose design and spec live in the hub, its address `org`."""
        (self.hub / "hub.json").write_text(
            json.dumps(
                {
                    "storeSync": "git",
                    "orgs": [
                        {"slug": "demo", "name": "Demo", "status": "local", "promptsFolder": "demo"},
                        {"slug": "prod", "name": "Prod", "status": "local", "promptsFolder": "prod", "org": org},
                    ],
                }
            ),
            encoding="utf-8",
        )
        self.write(self.hub / "prod/spec/shipped.spec.md", f"---\nid: {ID_D}\n---\n\n# Shipped (spec)\n\nContract.\n")
        # A document of the same name in the hub's own Space folder: never what -Doc means.
        self.write(self.hub / "prod/docs/hub-only.md", "# In the hub\n")
        self.commit(self.hub)
        return self.hub / "prod/spec/archive/shipped.spec.md"

    def test_hub_space_complete_finds_the_doc_in_the_clone_you_stand_in(self):
        archived = self.space_with_a_spec("https://github.com/o/r")
        # docs/board.md is in the repository (origin o/r), not in the hub.
        self.assertFalse((self.hub / "prod/docs/board.md").exists())
        out = self.move("shipped -Hub -Space prod -To Complete -Doc docs/board.md", at=self.repo)
        self.assertIn("X=0", out)
        self.assertNotIn("Error:", out)
        self.assertRegex(out, r"Doc: docs/board\.md in o/r at .*repo")
        self.assertIn(f"{DOCS} docs/board.md", self.read(archived))
        self.assertFalse((self.hub / "prod/spec/shipped.spec.md").exists())
        self.assertIn("Committed.", out)

    def test_hub_space_complete_finds_the_clone_through_a_nav_shortcut(self):
        archived = self.space_with_a_spec("https://github.com/o/r")
        local = {"aliases": {"Product": {"path": self.repo.as_posix(), "description": "the product"}}}
        out = self.move("shipped -Hub -Space prod -To Complete -Doc docs/board.md", at=self.hub, local=local)
        self.assertIn("X=0", out)
        self.assertRegex(out, r"Doc: docs/board\.md in o/r at .*repo")
        self.assertIn(f"{DOCS} docs/board.md", self.read(archived))

    def test_hub_space_complete_finds_the_clone_at_ws_root(self):
        # <wsRoot>/<repo name> is asked after the caller's candidates: a clone of o/r at ws/r.
        archived = self.space_with_a_spec("https://github.com/o/r")
        ws = self.repo.parent / "ws"
        clone = ws / "r"
        self.write(clone / "docs/board.md", "# Board docs\n")
        self.init_repo(clone)
        subprocess.run(["git", "-C", str(clone), "remote", "add", "origin", "https://github.com/o/r.git"], check=True)
        self.commit(clone)
        out = self.move(
            "shipped -Hub -Space prod -To Complete -Doc docs/board.md", at=self.hub, local={"wsRoot": ws.as_posix()}
        )
        self.assertIn("X=0", out)
        self.assertRegex(out, r"Doc: docs/board\.md in o/r at .*ws[/\\]r")
        self.assertIn(f"{DOCS} docs/board.md", self.read(archived))

    def test_hub_space_complete_with_no_clone_here_takes_the_doc_as_written(self):
        archived = self.space_with_a_spec("https://github.com/o/not-cloned-here")
        out = self.move("shipped -Hub -Space prod -To Complete -Doc docs/anywhere.md", at=self.hub)
        self.assertIn("X=0", out)
        self.assertNotIn("Error:", out)
        self.assertIn("Note: -Doc docs/anywhere.md is taken as written, not checked: for the Prod Space,", out)
        self.assertIn("no clone of o/not-cloned-here was found on this machine", out)
        self.assertIn(f"{DOCS} docs/anywhere.md", self.read(archived))

    def test_hub_space_complete_refuses_a_doc_missing_from_the_clone_and_says_where_it_looked(self):
        self.space_with_a_spec("https://github.com/o/r")
        local = {"aliases": {"Product": {"path": self.repo.as_posix(), "description": "the product"}}}
        for doc in ("docs/nope.md", "prod/docs/hub-only.md", "docs/hub-only.md"):
            out = self.assert_refused(
                f"shipped -Hub -Space prod -To Complete -Doc {doc}",
                f"-Doc {doc} does not exist in o/r, the Prod Space's repository, checked out at ",
                at=self.hub,
                local=local,
            )
            self.assertRegex(out, r"checked out at .*repo")
        self.assertTrue((self.hub / "prod/spec/shipped.spec.md").exists())

    def test_in_repo_and_hub_root_complete_still_look_in_their_own_tree(self):
        # In a repository, -Doc is that repository's, whatever the Spaces say.
        self.space_with_a_spec("https://github.com/o/r")
        self.assert_refused(
            "the-pair -To Complete -Doc docs/nope.md", "-Doc docs/nope.md does not exist in this repository"
        )
        out = self.move("lonely -To Complete -Doc docs/board.md")
        self.assertIn("X=0", out)
        self.assertNotIn("Doc: docs/board.md in", out)
        # -Hub with no -Space: the hub's own tree, as before.
        self.write(self.hub / "spec/hub-note.spec.md", f"---\nid: {ID_A}\n---\n\n# A hub note (spec)\n")
        self.commit(self.hub)
        self.assert_refused("hub-note -Hub -To Complete -Doc docs/board.md", "does not exist in the hub.", at=self.hub)

    def test_to_spec_makes_the_spec_folder_when_there_is_none(self):
        # The one move that did not create its target folder threw from the writer.
        self.assertFalse((self.hub / "spec").exists())
        out = self.move("hub-note -To Spec -Hub", at=self.hub)
        self.assertIn("X=0", out)
        self.assertNotIn("Could not find a part of the path", out)
        self.assertTrue((self.hub / "spec/hub-note.spec.md").exists(), out)
        self.assertIn(f"id: {ID_A}", self.read(self.hub / "spec/hub-note.spec.md"))
        # and the same in a repository whose design/ has never graduated anything
        shutil.rmtree(self.repo / "spec")
        _git(self.repo, "add", "-A")
        out = self.move("board-ideas -To Spec")
        self.assertIn("X=0", out)
        self.assertNotIn("Could not find a part of the path", out)
        self.assertTrue((self.repo / "spec/board-ideas.spec.md").exists(), out)

    def test_a_completion_stamps_the_spec_after_a_blank_line(self):
        out = self.move("cccccccc -To Complete -Doc docs/board.md")
        self.assertIn("X=0", out)
        spec = self.read(self.repo / "spec/archive/the-pair.spec.md")
        self.assertRegex(spec, rf"Contract\.\n\n{re.escape(CLOSED)} {TODAY_RX}\n$")

    # -- A design half completed: its spec archived, its note still live ---------------

    HALF_NOTE = f"---\nid: {ID_G}\ndescription: 'Half done'\n---\n\n# Half done\n\n**Created:** 2026-07-01\n"
    HALF_SPEC = (
        f"---\nid: {ID_G}\n---\n\n# Half done (spec)\n\n{DOCS} docs/board.md\n\nContract.\n\n{CLOSED} 2026-08-15\n"
    )

    def half_completed(self):
        self.write(self.repo / "design/half.md", self.HALF_NOTE)
        self.write(self.repo / "spec/archive/half.spec.md", self.HALF_SPEC)
        self.commit(self.repo)

    def tree_state(self) -> str:
        """The state and mismatch the CLI's own tree reader gives the half-completed design."""
        scripts = str(self.pkg / "Scripts").replace("'", "''")
        repo = str(self.repo).replace("'", "''")
        out = self.run_verbs(
            f". (Join-Path '{scripts}' 'Read-DesignTree.ps1'); "
            f"$t = Read-P20DesignTree -DesignDir '{repo}/design' -SpecDir '{repo}/spec' -Base '{repo}'; "
            f"$d = @($t.Designs | Where-Object {{ $_.Id -eq '{ID_G}' }})[0]; "
            "'STATE=' + $d.State + ';MISMATCH=' + $d.Mismatch"
        )
        m = re.search(r"STATE=(\S*?);MISMATCH=(\S*)", out)
        self.assertTrue(m, out)
        return f"{m.group(1)}/{m.group(2)}"

    def test_a_half_completed_design_finishes_through_to_complete(self):
        self.half_completed()
        self.assertEqual(self.tree_state(), "Complete/True")
        spec_before = self.read(self.repo / "spec/archive/half.spec.md")
        out = self.move("half -To Complete")
        self.assertIn("X=0", out)
        self.assertNotIn("Error:", out)
        self.assertFalse((self.repo / "design/half.md").exists())
        self.assertEqual(self.read(self.repo / "spec/archive/half.spec.md"), spec_before, "the spec was touched")
        note = self.read(self.repo / "design/archive/half.md")
        # Closed is the spec's own date, not today's.
        self.assertRegex(note, rf"\*\*Created:\*\* 2026-07-01\n{re.escape(CLOSED)} 2026-08-15\n$")
        self.assertRegex(
            note,
            r"- " + TODAY_RX + r" Complete: followed its spec, which was completed on 2026-08-15\. "
            r"This note is now design/archive/half\.md and the spec is spec/archive/half\.spec\.md, in o/r\.\n",
        )
        self.assertEqual(_staged(self.repo), ["A  design/archive/half.md", "D  design/half.md"])
        self.commit(self.repo)
        self.assertEqual(self.tree_state(), "Complete/False")

    def test_a_half_completed_design_without_a_spec_closed_date_is_stamped_today_and_says_so(self):
        self.write(self.repo / "design/half.md", self.HALF_NOTE)
        self.write(self.repo / "spec/archive/half.spec.md", self.HALF_SPEC.replace(f"\n{CLOSED} 2026-08-15\n", ""))
        self.commit(self.repo)
        out = self.move("half -To Complete")
        self.assertIn("X=0", out)
        self.assertIn("has no", out)
        note = self.read(self.repo / "design/archive/half.md")
        self.assertRegex(note, rf"{re.escape(CLOSED)} {TODAY_RX}\n$")
        self.assertIn("followed its spec, which has no Closed date.", note)

    def test_what_if_on_a_half_completed_design_changes_nothing_and_prints_the_move(self):
        self.half_completed()
        before = self.snapshot(self.repo)
        out = self.move("half -To Complete -WhatIf")
        self.assertIn("X=0", out)
        self.assertIn("Would move design/half.md -> design/archive/half.md", out)
        self.assertIn(f"Would stamp design/archive/half.md with {CLOSED} 2026-08-15", out)
        self.assertIn("Nothing was written (-WhatIf).", out)
        self.assertEqual(self.snapshot(self.repo), before)
        self.assertEqual(_staged(self.repo), [])

    def test_a_half_completed_design_refuses_both_archives_and_points_at_complete(self):
        self.half_completed()
        for args in ("half -To Archive", "half -To Archive -Dropped -Reason x", "half -To Archive -WhatIf"):
            out = self.assert_refused(
                args, "followed its spec, which is already archived, so the note cannot be archived"
            )
            self.assertIn("-To Complete", out)

    def test_a_half_completed_design_takes_a_doc_only_if_it_is_the_one_its_spec_names(self):
        self.half_completed()
        self.write(self.repo / "docs/other.md", "# Other\n")
        self.commit(self.repo)
        self.assert_refused(
            "half -To Complete -Doc docs/other.md",
            f"spec/archive/half.spec.md already says `{DOCS} docs/board.md`, and -Doc names docs/other.md.",
        )
        out = self.move("half -To Complete -Doc docs/board.md")
        self.assertIn("X=0", out)
        self.assertTrue((self.repo / "design/archive/half.md").exists())

    # -- A line already in the file: the move and the file agree ----------------------

    def with_outcome(self, rel: str, outcome: str):
        path = self.repo / rel
        self.write(path, self.read(path).rstrip("\n") + f"\n{OUTCOME} {outcome}\n")
        _git(self.repo, "add", "-A")
        _git(self.repo, "commit", "-q", "-m", "outcome")

    def test_a_different_doc_than_the_spec_already_names_is_refused(self):
        self.write(
            self.repo / "spec/the-pair.spec.md", self.PAIR_SPEC.replace("Contract.", f"{DOCS} docs/a.md\n\nContract.")
        )
        self.write(self.repo / "docs/a.md", "# A\n")
        self.write(self.repo / "docs/b.md", "# B\n")
        _git(self.repo, "add", "-A")
        _git(self.repo, "commit", "-q", "-m", "docs")
        sentence = f"spec/the-pair.spec.md already says `{DOCS} docs/a.md`, and -Doc names docs/b.md."
        self.assert_refused("cccccccc -To Complete -Doc docs/b.md", sentence)
        self.assert_refused("cccccccc -To Complete -Doc docs/b.md -WhatIf", sentence)
        # The same path, spelled with a backslash: it agrees, and the line is kept once.
        out = self.move("cccccccc -To Complete -Doc docs\\a.md")
        self.assertIn("X=0", out)
        spec = self.read(self.repo / "spec/archive/the-pair.spec.md")
        self.assertEqual(spec.count(DOCS), 1, spec)
        self.assertIn(f"{DOCS} docs/a.md\n", spec)
        note = self.read(self.repo / "design/archive/the-pair.md")
        self.assertIn("The docs are docs/a.md.", note)

    def test_a_prewritten_outcome_that_contradicts_an_archive_is_refused(self):
        self.with_outcome("design/board-ideas.md", "dropped")
        sentence = f"design/board-ideas.md already says `{OUTCOME} dropped`, and this move would stamp shipped."
        self.assert_refused("board-ideas -To Archive", sentence)
        self.assert_refused("board-ideas -To Archive -WhatIf", sentence)
        # The word it already says, moved the way it says: kept, one line, one word everywhere.
        out = self.move('board-ideas -To Archive -Dropped -Reason "Not now"')
        self.assertIn("X=0", out)
        text = self.read(self.repo / "design/archive/board-ideas.md")
        self.assertEqual(text.count(OUTCOME), 1, text)
        self.assertIn(f"{OUTCOME} dropped\n", text)
        self.assertRegex(text, r" Dropped: Not now\.")

    def test_a_prewritten_shipped_outcome_that_contradicts_a_drop_is_refused(self):
        self.with_outcome("design/board-ideas.md", "shipped")
        sentence = f"design/board-ideas.md already says `{OUTCOME} shipped`, and this move would stamp dropped."
        self.assert_refused('board-ideas -To Archive -Dropped -Reason "Not now"', sentence)
        self.assert_refused('board-ideas -To Archive -Dropped -Reason "Not now" -WhatIf', sentence)

    def test_a_prewritten_outcome_with_a_date_agrees_with_its_word(self):
        self.with_outcome("design/board-ideas.md", "Shipped 2026-11-20")
        out = self.move("board-ideas -To Archive -WhatIf")
        self.assertIn("X=0", out)
        out = self.move("board-ideas -To Archive")
        self.assertIn("X=0", out)
        text = self.read(self.repo / "design/archive/board-ideas.md")
        self.assertEqual(text.count(OUTCOME), 1, text)
        self.assertIn(f"{OUTCOME} Shipped 2026-11-20\n", text)
        self.assertRegex(text, r" Shipped: shipped as written\.")

    def _bare_outcome_is_filled_in_place(self, rel: str, eol: str, args: str, after: str = ""):
        path = self.repo / rel
        base = self.read(path).replace("\r\n", "\n").rstrip("\n")
        self.write(path, (base + f"\n{OUTCOME}{after}\nshipped\n").replace("\n", eol))
        _git(self.repo, "add", "-A")
        _git(self.repo, "commit", "-q", "-m", "bare")
        out = self.move(args)
        self.assertIn("X=0", out)
        raw = (self.repo / "design/archive" / Path(rel).name).read_bytes().decode("utf-8")
        self.assertEqual(raw.count(OUTCOME), 1, raw)
        self.assertIn(f"{OUTCOME} shipped{eol}shipped{eol}", raw)
        if eol == "\r\n":
            self.assertNotIn("\n", raw.replace("\r\n", ""), "a bare LF line in a CRLF note")

    def test_a_bare_outcome_line_is_filled_in_place_and_the_next_line_kept(self):
        self._bare_outcome_is_filled_in_place("design/board-ideas.md", "\n", "board-ideas -To Archive")

    def test_a_bare_outcome_line_in_a_crlf_note_keeps_its_line_ending(self):
        self._bare_outcome_is_filled_in_place("design/a-second-room.md", "\r\n", "a-second-room -To Archive")

    def test_a_bare_outcome_line_holding_a_non_breaking_space_is_filled_in_place(self):
        self._bare_outcome_is_filled_in_place("design/board-ideas.md", "\n", "board-ideas -To Archive", "\u00a0")

    def _bare_docs_is_filled_in_place(self, token: str, eol: str):
        spec = self.PAIR_SPEC.replace("Contract.", f"{token}\nSome prose.\n\nContract.").replace("\n", eol)
        self.write(self.repo / "spec/the-pair.spec.md", spec)
        self.commit(self.repo)
        out = self.move("cccccccc -To Complete -Doc docs/board.md")
        self.assertIn("X=0", out)
        raw = self.read(self.repo / "spec/archive/the-pair.spec.md")
        self.assertEqual(raw.count("Docs:"), 1, raw)
        self.assertIn(f"{DOCS} docs/board.md{eol}Some prose.{eol}", raw)
        if eol == "\r\n":
            self.assertNotIn("\n", raw.replace("\r\n", ""), "a bare LF line in a CRLF spec")

    def test_a_bare_docs_line_is_filled_in_place_and_the_next_line_kept(self):
        self._bare_docs_is_filled_in_place(DOCS, "\n")

    def test_a_bare_docs_line_in_a_crlf_spec_keeps_its_line_ending(self):
        self._bare_docs_is_filled_in_place(DOCS, "\r\n")

    def test_a_bare_docs_line_spelled_without_its_space_is_filled_in_place(self):
        self._bare_docs_is_filled_in_place(">Docs:", "\n")

    def test_a_bare_docs_line_spelled_with_a_tab_is_filled_in_place(self):
        self._bare_docs_is_filled_in_place(">\tDocs:", "\n")

    def test_a_bare_first_outcome_does_not_hide_a_later_one_that_contradicts_the_move(self):
        path = self.repo / "design/board-ideas.md"
        self.write(path, self.read(path).rstrip("\n") + f"\n{OUTCOME}\n{OUTCOME} dropped\n")
        self.commit(self.repo)
        sentence = f"design/board-ideas.md already says `{OUTCOME} dropped`, and this move would stamp shipped."
        self.assert_refused("board-ideas -To Archive", sentence)

    def test_a_bare_closed_line_above_a_date_does_not_date_a_half_completed_move(self):
        self.write(self.repo / "design/half.md", self.HALF_NOTE)
        spec = self.HALF_SPEC.replace(f"{CLOSED} 2026-08-15", f"{CLOSED}\n2026-08-15")
        self.write(self.repo / "spec/archive/half.spec.md", spec)
        self.commit(self.repo)
        out = self.move("half -To Complete")
        self.assertIn("X=0", out)
        note = self.read(self.repo / "design/archive/half.md")
        self.assertRegex(note, rf"{re.escape(CLOSED)} {TODAY_RX}\n$")
        self.assertIn("followed its spec, which has no Closed date.", note)

    def test_a_bare_created_line_above_a_date_does_not_date_the_journey(self):
        path = self.repo / "design/board-ideas.md"
        self.write(path, self.read(path).replace(f"{CREATED} 2026-10-01", f"{CREATED}\n2026-10-01"))
        self.commit(self.repo)
        out = self.move("board-ideas -To Spec")
        self.assertIn("X=0", out)
        note = self.read(path)
        self.assertRegex(note, r"## Journey\n\n- " + TODAY_RX + r" Design: written as design/board-ideas\.md")

    def test_dropping_a_spec_refuses_an_outcome_either_file_already_contradicts(self):
        self.with_outcome("spec/the-pair.spec.md", "shipped")
        sentence = f"spec/the-pair.spec.md already says `{OUTCOME} shipped`, and this move would stamp dropped."
        self.assert_refused('the-pair -To Archive -Dropped -Reason "Not now"', sentence)
        self.assert_refused('the-pair -To Archive -Dropped -Reason "Not now" -WhatIf', sentence)

    def test_outside_a_repository_it_refuses_and_points_at_hub(self):
        bare = self.hub.parent / "bare"
        bare.mkdir()
        out = self.move("x -To Spec", at=bare)
        self.assertIn("X=2", out)
        self.assertIn("is not inside a git repository", out)


if __name__ == "__main__":
    unittest.main()
