"""A Space's checkout on this machine -- ``spaceCheckouts.<slug>.path``.

Where a Space's own repository is cloned here, as this machine says
(config.local.json only; never hub.json, which other machines read and whose
clones sit elsewhere). Written by ``Config -Set``, the one writer.

Both resolvers SEARCH, in one order. The agent's, for the Design tab's product
rows and the Backlog's release lines: the configured path first, then every nav
shortcut's path (``aliases.<Name>.path``) in name order, then
``<wsRoot>/<repo name>``. The CLI's (Scripts/Resolve-SpaceCheckout.ps1,
``Resolve-P20SpaceCheckout``) asks the same, with the folder you stand in
before the nav shortcuts -- a candidate that means nothing to the agent, so it
stays the CLI's. A candidate counts only when it is inside a git repository
whose origin (GitHub, or Azure DevOps in any of its https or ssh forms) is the
Space's repo, compared ignoring case. ``MoveDesign -Space <slug>``, which the
rows run through the bridge, searches the same places.
Tests/fixtures/space-checkout/table.json holds the path, origin and search-order
rules to the CLI's, from both suites.

Read only; nothing raises.
"""

from __future__ import annotations

import os
import re
from pathlib import Path
from urllib.parse import unquote

from pydantic import BaseModel

from .config import load_config, tracker, tracker_repos
from .consts import consts
from .git_history import git_read

# A drive with nothing after it, which a trimmed drive root must not become.
_DRIVE = re.compile(r"^[A-Za-z]:$")
# The same pattern as Get-P20GitHubOriginRepo (Scripts/Resolve-Tracker.ps1),
# ignoring case as that one does.
_ORIGIN = re.compile(r"github\.com[:/]+([^/\s]+)/([^/\s]+?)(?:\.git)?/?$", re.IGNORECASE)


def _ado_patterns(*keys: str) -> list[re.Pattern]:
    # The shapes are consts.json regex.*; the host is matched ignoring case.
    return [re.compile(consts()["regex"][k], re.IGNORECASE) for k in keys]


class SpaceCheckout(BaseModel):
    """What the Design tab needs to know about the Space's checkout."""

    # The Space it was checked for: what MoveDesign -Space takes.
    space: str = ""
    # The setting, spelled for Config -Set: spaceCheckouts.<slug>.path.
    key: str = ""
    # As written in config.local.json ("" when unset).
    path: str = ""
    # The clone's top level, when the path names a clone of the Space's repo.
    root: str = ""
    # True only then: the rows offer the moves.
    ready: bool = False
    # Where root came from: "configured" (the setting), "found" (a nav
    # shortcut's path, or <wsRoot>/<repo name>), "" when there is no root.
    source: str = ""
    # Why not, in a sentence the tab prints ("" when ready or unset).
    reason: str = ""


def checkout_key(slug: str) -> str:
    return f"spaceCheckouts.{slug}.path"


def trim_trailing_separator(path: str, seps: str | None = None) -> str:
    """A folder path without the directory separators at its end. A root is
    left as it is: a path that is nothing but separators, and a drive root,
    which keeps one (``C:\\`` stays ``C:\\``; ``C:`` alone is the drive's
    current folder). The same rule as Remove-P20TrailingSeparator
    (Scripts/ConvertTo-NativeArgument.ps1), held to it by the fixture's
    ``trailing`` rows. ``seps`` is the running platform's unless a test names
    them."""
    if seps is None:
        seps = os.sep + (os.altsep or "")
    p = path or ""
    trimmed = p.rstrip(seps)
    if len(trimmed) == len(p) or not trimmed:
        return p
    if _DRIVE.match(trimmed):
        return trimmed + p[2]
    return trimmed


def checkout_path(written: str) -> str:
    """A configured path as written: absolute, or under ``~``. A relative path
    has nothing on this machine to be relative to, so it is "". A separator at
    its end is taken off; a root keeps its own."""
    p = (written or "").strip()
    if not p:
        return ""
    if p == "~" or p.startswith(("~/", "~\\")):
        rest = p[1:].lstrip("/\\")
        return str(Path.home() / rest) if rest else str(Path.home())
    return trim_trailing_separator(p) if Path(p).is_absolute() else ""


def origin_repo(url: str) -> str:
    """``owner/name`` from a GitHub remote URL, "" for anything else."""
    m = _ORIGIN.search((url or "").strip())
    return f"{m.group(1)}/{m.group(2)}" if m else ""


def ado_origin_repo(url: str) -> str:
    """``org/project/repo`` from an Azure DevOps remote URL (percent-escapes
    read), "" for anything else."""
    text = (url or "").strip()
    for rx in _ado_patterns("adoOriginHttps", "adoOriginVisualStudio", "adoOriginSsh"):
        m = rx.search(text)
        if m:
            return "/".join(unquote(m.group(i)) for i in (1, 2, 3))
    return ""


def any_origin_repo(url: str, repo: str) -> str:
    """The repository a remote names, read on the tracker ``repo`` belongs to:
    ``org/project/repo`` is Azure DevOps's shape, ``owner/name`` GitHub's."""
    return ado_origin_repo(url) if (repo or "").count("/") == 2 else origin_repo(url)


def ado_org_name(org_url: str) -> str:
    """The organisation an Azure DevOps address names, "" when it names none."""
    text = (org_url or "").strip()
    for rx in _ado_patterns("adoOrgDev", "adoOrgVisualStudio"):
        m = rx.search(text)
        if m:
            return unquote(m.group(1))
    return ""


def checkout_target(org_url: str, projects: list[dict] | None) -> str:
    """The one repository a Space's checkout is a clone of, "" when its address
    names no single one. GitHub: ``owner/name``. Azure DevOps: ``org/project/repo``
    from the address's organisation and the one projects[] entry (its repo,
    else the project's own name). The CLI's copy is Get-P20CheckoutTarget."""
    kind = tracker(org_url)
    if kind == "github":
        found = tracker_repos(org_url, projects)
        return found[0] if len(found) == 1 else ""
    if kind != "ado":
        return ""
    org = ado_org_name(org_url)
    named = [p for p in (projects or []) if p.get("name")]
    if not org or len(named) != 1:
        return ""
    return f"{org}/{named[0]['name']}/{named[0].get('repo') or named[0]['name']}"


def configured_checkout(slug: str, cfg: dict | None = None) -> str:
    """The path spaceCheckouts.<slug>.path names here, as written ("")."""
    table = (cfg if cfg is not None else load_config()).get("spaceCheckouts") or {}
    entry = table.get(slug) if isinstance(table, dict) else None
    if isinstance(entry, dict):
        return str(entry.get("path") or "")
    return ""


def search_candidates(cfg: dict, repo: str) -> list[str]:
    """The paths searched after the configured checkout, in order: every nav
    shortcut's path, by its name ignoring case, then ``<wsRoot>/<repo name>``.
    As written; the caller reads each with checkout_path. The CLI's copy is
    Get-P20NavAliasPaths plus Resolve-P20SpaceCheckout's wsRoot candidate."""
    aliases = cfg.get("navAliases") or {}
    out = [str(aliases[k]) for k in sorted(aliases, key=str.casefold) if str(aliases[k] or "").strip()]
    ws = str(cfg.get("wsRoot") or "").strip()
    name = (repo or "").split("/")[-1]
    if ws and name:
        out.append(os.path.join(ws, name))
    return out


def _clone_of(path: str, repo: str) -> tuple[str, str]:
    """(the clone's top level, "") when ``path`` is inside a clone of ``repo``;
    else ("", why), in words a reason can print."""
    folder = Path(path)
    if not folder.is_dir():
        return "", "that is not a folder on this machine"
    top = (git_read(["rev-parse", "--show-toplevel"], folder) or "").strip()
    if not top:
        return "", "it is not inside a git repository"
    found = any_origin_repo(git_read(["remote", "get-url", "origin"], Path(top)) or "", repo)
    if found.lower() != (repo or "").lower():
        where = "Azure DevOps" if (repo or "").count("/") == 2 else "GitHub"
        if found:
            return "", f"it is a clone of {found}, not {repo}"
        return "", f"its origin is not on {where}, so it is not a clone of {repo}"
    return str(Path(top)), ""


def space_checkout(slug: str, repo: str, cfg: dict | None = None) -> SpaceCheckout:
    """The Space's checkout: the configured path when it is a clone of
    ``repo``, else the first searched candidate that is. With none, ``reason``
    says why the configured path was passed over ("" when it is unset)."""
    cfg = cfg if cfg is not None else load_config()
    key = checkout_key(slug)
    written = configured_checkout(slug, cfg)
    out = SpaceCheckout(space=slug, key=key, path=written)
    passed_over = ""
    if written.strip():
        path = checkout_path(written)
        if not path:
            passed_over = f"{key} is '{written}', which is neither an absolute path nor under ~."
        else:
            top, why = _clone_of(path, repo)
            if top:
                out.root, out.ready, out.source = top, True, "configured"
                return out
            passed_over = f"{key} is {path}, but {why}."
    for candidate in search_candidates(cfg, repo):
        path = checkout_path(candidate)
        if not path:
            continue
        top, _why = _clone_of(path, repo)
        if top:
            out.root, out.ready, out.source = top, True, "found"
            return out
    out.reason = passed_over
    return out
