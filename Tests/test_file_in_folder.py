"""``file_in_folder``: a hub file is taken from its folder's own listing, by exact name.

One table, the rule's whole input space: the names the helper must not find,
one row per shape, and the names it must find. Every route that opens a hub file
by a requested name goes through it, and each route's own suite asserts the
route's answer for the same shapes. With a root named, an entry is a file only
when its real path -- every link resolved, its folder's included -- is a regular
file inside the real root; with none, only a regular file that is not a link --
the rule a route's list applies too, through ``is_hub_file``.

Run:  python3 -m pytest Tests/test_file_in_folder.py
"""

import ntpath
import os
import posixpath
import sys
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from _skipguard import skip_module  # noqa: E402

try:
    from agent.core.config import file_in_folder, hub_files, is_hub_file, name_matches, real_root
except Exception as e:  # pragma: no cover - environment without the deps
    skip_module(f"cannot import the agent ({type(e).__name__}: {e})")

NAME = "2026-03-01.md"


class FileInFolder(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.base = Path(self.tmp.name)
        self.folder = self.base / "hub" / "current"
        self.folder.mkdir(parents=True)
        (self.folder / NAME).write_text("# inside\n", encoding="utf-8")
        (self.folder / "a dir.md").mkdir()
        (self.base / "hub" / "beside.md").write_text("# beside\n", encoding="utf-8")
        (self.base / "outside.md").write_text("# outside\n", encoding="utf-8")

    def tearDown(self):
        self.tmp.cleanup()

    def test_the_names_it_finds(self):
        found = file_in_folder(self.folder, NAME)
        self.assertEqual(found, self.folder / NAME)
        self.assertEqual(found.read_text(encoding="utf-8"), "# inside\n")
        (self.folder / "with space.prompt.md").write_text("x", encoding="utf-8")
        self.assertEqual(file_in_folder(self.folder, "with space.prompt.md"), self.folder / "with space.prompt.md")
        self.assertEqual(file_in_folder(str(self.folder), NAME), self.folder / NAME)

    def test_the_names_it_does_not_find(self):
        rows = {
            "a name that climbs": "../beside.md",
            "a name that climbs twice": "../../outside.md",
            "two dots alone": "..",
            "one dot alone": ".",
            "a forward slash in the name": f"sub/{NAME}",
            "a backslash in the name": f"..\\{NAME}",
            "an absolute path": str(self.base / "outside.md"),
            "an absolute path to a file in the folder": str(self.folder / NAME),
            "a colon in the name": f"D:{NAME}",
            "a colon in the name, same letter twice": f"C:{NAME}",
            "a name starting with a tilde": f"~/{NAME}",
            "a tilde alone": "~",
            "an empty name": "",
            "a NUL in the name": f"{NAME}\0",
            "a very long name": "x" * 4096 + ".md",
            "a directory's name": "a dir.md",
            "the name in other letter case": NAME.upper(),
            "the name with a trailing space": f"{NAME} ",
            "a name not in the folder": "2099-01-01.md",
        }
        for shape, name in rows.items():
            with self.subTest(shape=shape):
                self.assertIsNone(file_in_folder(self.folder, name))

    def _links(self) -> None:
        hub = self.base / "hub"
        (hub / "elsewhere").mkdir()
        try:
            os.symlink(hub / "beside.md", self.folder / "inside.md")
            os.symlink(self.folder / NAME, self.folder / "same-folder.md")
            os.symlink(self.base / "outside.md", self.folder / "outside.md")
            os.symlink(hub / "gone.md", self.folder / "broken.md")
            os.symlink(hub / "elsewhere", self.folder / "to-a-dir.md")
            os.symlink(self.folder / "inside.md", self.folder / "chain.md")
            os.symlink(self.folder / "outside.md", self.folder / "chain-out.md")
        except (OSError, NotImplementedError) as e:
            self.skipTest(f"this host cannot create a symbolic link ({type(e).__name__})")

    def test_a_link_to_a_file_inside_the_root_is_found(self):
        self._links()
        root = self.base / "hub"
        for name in ("inside.md", "same-folder.md", "chain.md"):
            with self.subTest(name=name):
                found = file_in_folder(self.folder, name, root)
                self.assertEqual(found, self.folder / name)
                self.assertTrue(is_hub_file(found, root))

    def test_a_link_that_leaves_the_root_is_broken_or_ends_at_a_directory_is_not_found(self):
        self._links()
        root = self.base / "hub"
        rows = {
            "a link to a file outside the root": "outside.md",
            "a link through a link to a file outside the root": "chain-out.md",
            "a broken link": "broken.md",
            "a link to a directory": "to-a-dir.md",
        }
        for shape, name in rows.items():
            with self.subTest(shape=shape):
                self.assertIsNone(file_in_folder(self.folder, name, root))
                self.assertFalse(is_hub_file(self.folder / name, root))

    def test_with_no_root_a_link_is_never_found(self):
        self._links()
        for name in ("inside.md", "same-folder.md", "outside.md"):
            with self.subTest(name=name):
                self.assertIsNone(file_in_folder(self.folder, name))
                self.assertFalse(is_hub_file(self.folder / name))

    def test_a_link_to_the_root_itself_is_not_a_file(self):
        try:
            os.symlink(self.base / "hub", self.folder / "root.md")
        except (OSError, NotImplementedError) as e:
            self.skipTest(f"this host cannot create a symbolic link ({type(e).__name__})")
        self.assertIsNone(file_in_folder(self.folder, "root.md", self.base / "hub"))

    def test_a_file_in_a_folder_linked_out_of_the_root_is_not_found(self):
        out = self.base / "elsewhere"
        out.mkdir()
        (out / NAME).write_text("# outside\n", encoding="utf-8")
        root = self.base / "hub"
        try:
            os.symlink(out, root / "linked", target_is_directory=True)
            os.symlink(self.folder, root / "linked-in", target_is_directory=True)
            os.symlink(root, self.base / "hub-link", target_is_directory=True)
        except (OSError, NotImplementedError) as e:
            self.skipTest(f"this host cannot create a symbolic link ({type(e).__name__})")
        # A regular file whose folder is a link out of the root.
        self.assertIsNone(file_in_folder(root / "linked", NAME, root))
        self.assertFalse(is_hub_file(root / "linked" / NAME, root))
        # A folder linked to a folder inside the root, and a root reached through a link.
        self.assertEqual(file_in_folder(root / "linked-in", NAME, root), root / "linked-in" / NAME)
        via = self.base / "hub-link"
        self.assertEqual(file_in_folder(via / "current", NAME, via), via / "current" / NAME)
        self.assertTrue(is_hub_file(via / "current" / NAME, real_root(via), resolved=True))

    def test_a_folder_that_is_not_there_or_not_a_folder_has_no_files(self):
        self.assertIsNone(file_in_folder(self.base / "missing", NAME))
        self.assertIsNone(file_in_folder(self.folder / NAME, NAME))
        self.assertIsNone(file_in_folder(Path(f"{self.folder}\0"), NAME))


class ANameMatchesAsThePlatformGlobs(unittest.TestCase):
    """``hub_files``' pattern matches a name as ``Path.glob`` does on each
    platform: letter case exact on macOS and Linux, ignored on Windows. Stated
    for both platforms here, through each one's own ``normcase``, on any host."""

    ROWS = [
        # (name, pattern, posix, windows)
        ("board.md", "*.md", True, True),
        ("NOTE.MD", "*.md", False, True),
        ("REVIEW.md", "review.md", False, True),
        ("review.md", "review.md", True, True),
        ("Zeta-UPPER.PROMPT.MD", "*.prompt.md", False, True),
        ("notes.txt", "*.md", False, False),
    ]

    def test_each_platform(self):
        for name, pattern, posix, windows in self.ROWS:
            with self.subTest(name=name, pattern=pattern):
                self.assertEqual(name_matches(name, pattern, posixpath.normcase), posix)
                self.assertEqual(name_matches(name, pattern, ntpath.normcase), windows)

    def test_this_host_agrees_with_path_glob(self):
        """One file per folder, so a disk that ignores letter case holds each."""
        for name, pattern, _posix, _windows in self.ROWS:
            with self.subTest(name=name, pattern=pattern), tempfile.TemporaryDirectory() as tmp:
                folder = Path(tmp)
                (folder / name).write_text("x", encoding="utf-8")
                globbed = len(list(folder.glob(pattern)))
                self.assertEqual(len(hub_files(folder, folder.parent, pattern)), globbed)
                rglobbed = len(list(folder.rglob(pattern)))
                self.assertEqual(len(hub_files(folder, folder.parent, pattern, recursive=True)), rglobbed)


if __name__ == "__main__":
    unittest.main()
