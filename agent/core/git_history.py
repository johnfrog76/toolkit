"""The day each file in a folder last changed, from ONE ``git log``.

Two readers want the same fact about a folder of files -- when each one last
changed -- and both used to be able to ask git once per file. One log for the
whole folder answers all of them: ``git log`` is newest first, so the first time
a file is named is its last change.

- ``folder_changes`` is the one call: a set of pathspecs under one folder, every
  file directly inside one of them, keyed by its path relative to the folder.
  The status route reads a Space's ``current/`` and ``backlog/`` with it in one
  call (agent/ado/status.py).
- ``folder_history`` is the Studio prompts' read of one folder: the same map by
  file name, plus the URL base its rows link a file's history from
  (agent/studio/prompts.py).

The CLI's twin is Scripts/Get-PromptStatus.ps1's one log for ``current/``;
Tests/fixtures/status-modified/ pins the day both derive, from both suites.
Without a rename or merge commit that dropped a change, the first naming is
exactly what ``git log -1 -- <file>`` answered per card: a renamed or moved
card's day is the commit that renamed or moved it, in both.

Read only; nothing raises. Outside a clone, or when git cannot answer, there is
no map, and each caller falls back to the file's mtime.
"""

from __future__ import annotations

import re
import subprocess
from collections import OrderedDict
from collections.abc import Sequence
from pathlib import Path

from .child import ChildReadError, run_read
from .clock import local_day

GITHUB_REMOTE = re.compile(r"github\.com[:/]+([^/\s]+)/([^/\s]+?)(?:\.git)?/?$")

# The record separator: a NUL before each commit line, which no path can hold.
_LOG_FORMAT = "--format=%x00%H %at"


def git_read(args: list[str], cwd: Path) -> str | None:
    """stdout of one git read in ``cwd``, or None when git cannot answer."""
    try:
        result = run_read(["git", *args], 10, shell=False, cwd=str(cwd))
    except (OSError, subprocess.SubprocessError, ValueError, ChildReadError):
        return None
    return result.stdout if result.returncode == 0 else None


# Hashes asked of one ``git rev-list`` at a time, as the CLI's ``Find-P20RepoHashes``
# asks: the command line stays short on every platform.
_HASH_CHUNK = 100


# Each clone's release walks, kept in this process only: nothing is written. A tag
# object never changes, so the commits a release adds over the release before it, read
# once, are right for as long as that pair of tag objects stands; a tag deleted and
# made again is a new object and so a new key. Bounded per clone root, and in the
# number of roots, oldest out first.
_WALK_ROOTS = 8
_WALKS_PER_ROOT = 512
_walks: OrderedDict[str, OrderedDict[tuple[str, str], frozenset[str]]] = OrderedDict()


def clear_release_walks() -> None:
    """Forget every kept walk (a test's clean start)."""
    _walks.clear()


def _kept_walks(root: Path) -> OrderedDict[tuple[str, str], frozenset[str]]:
    kept = _walks.setdefault(str(root), OrderedDict())
    _walks.move_to_end(str(root))
    while len(_walks) > _WALK_ROOTS:
        _walks.popitem(last=False)
    return kept


def release_hash_read(
    root: Path, tags: list[tuple[str, str]], asked: list[str]
) -> tuple[dict[str, str], set[str], list[str]]:
    """(the full hash of each of ``asked`` the clone has, every full hash the release
    ``tags`` reach, the tags whose walk failed).

    ``tags`` are the release tags as ``(name, object id)``, oldest version first. Each
    is walked as the commits it adds over the release before it -- ``git rev-list
    <tag> ^<previous>``, the CLI's ``Read-P20ReleaseFirstIn`` -- so a release costs
    its own commits, and the union of the ranges is what the releases hold. A walk is
    kept under (the tag's object id, the previous tag's object id): the second read of
    the same tags walks nothing, and a new release walks once. A walk that fails or
    times out is not kept, adds nothing, and its tag is named in the third part; the
    caller says so rather than treat what the tag holds as known. One ``git rev-list
    --no-walk --ignore-missing`` per hundred ``asked`` names the ones the clone has.
    Local reads, none fetching. Mirror: ``Find-P20RepoHashes`` and
    ``Read-P20ReleaseFirstIn`` in ``Scripts/Read-Releases.ps1``."""
    kept = _kept_walks(root)
    released: set[str] = set()
    failed: list[str] = []
    prev_name, prev_oid = "", ""
    for name, oid in tags:
        key = (oid, prev_oid)
        walk = kept.get(key)
        if walk is None:
            args = ["rev-list", f"refs/tags/{name}"] + ([f"^refs/tags/{prev_name}"] if prev_name else [])
            out = git_read(args, root)
            if out is None:
                failed.append(name)
            else:
                walk = frozenset(line.strip().lower() for line in out.splitlines() if line.strip())
                kept[key] = walk
                while len(kept) > _WALKS_PER_ROOT:
                    kept.popitem(last=False)
        else:
            kept.move_to_end(key)
        if walk:
            released |= walk
        prev_name, prev_oid = name, oid
    known: dict[str, str] = {}
    unique = list(dict.fromkeys(h for h in asked if h))
    for at in range(0, len(unique), _HASH_CHUNK):
        chunk = unique[at : at + _HASH_CHUNK]
        out = git_read(["rev-list", "--no-walk", "--ignore-missing", *chunk], root)
        if out is None:
            continue
        for line in out.splitlines():
            full = line.strip().lower()
            if not full:
                continue
            for h in chunk:
                if full.startswith(h):
                    known[h] = full
    return known, released, failed


def folder_changes(folder: Path, paths: Sequence[str] = (".",)) -> dict[str, tuple[str, str]] | None:
    """{path relative to ``folder``: (local day, sha)} from ONE ``git log``.

    ``paths`` are pathspecs relative to ``folder`` (``"."`` is the folder
    itself); a file counts when it sits directly inside one of them, so a
    subfolder's files are not mixed in. Keys use ``/``: ``"x.md"`` for ``"."``,
    ``"current/x.md"`` for ``"current"``. None when git could not answer -- not
    a clone, no git, a timeout -- which is a different answer from ``{}``, a
    clone with nothing committed under those paths.
    """
    if not folder.is_dir():
        return None
    specs = [p.strip("/") or "." for p in paths]
    log = git_read(["-c", "core.quotepath=off", "log", _LOG_FORMAT, "--name-only", "--relative", "--", *specs], folder)
    if log is None:
        return None
    parents = {"" if s == "." else s for s in specs}
    changes: dict[str, tuple[str, str]] = {}
    for record in log.split("\x00"):
        lines = [ln.strip() for ln in record.strip().splitlines() if ln.strip()]
        if not lines:
            continue
        sha, _, at = lines[0].partition(" ")
        for name in lines[1:]:
            parent = name.rpartition("/")[0]
            if parent in parents and name not in changes:
                changes[name] = (local_day(at) or "", sha)
    return changes


def folder_history(folder: Path) -> tuple[dict[str, tuple[str, str]], str]:
    """({file name: (local day, sha)}, history URL base) for one folder.

    One ``git log`` for the whole folder (``folder_changes``). The base is
    ``https://github.com/<owner>/<repo>/commits/{sha}/<prefix>`` when the clone's
    origin is on GitHub, "" otherwise -- and nothing at all outside a clone.
    """
    changes = folder_changes(folder)
    if changes is None:
        return {}, ""
    base = ""
    origin = (git_read(["remote", "get-url", "origin"], folder) or "").strip()
    m = GITHUB_REMOTE.search(origin)
    prefix = git_read(["rev-parse", "--show-prefix"], folder)
    if m and prefix is not None:
        base = f"https://github.com/{m.group(1)}/{m.group(2)}/commits/{{sha}}/{prefix.strip()}"
    return changes, base
