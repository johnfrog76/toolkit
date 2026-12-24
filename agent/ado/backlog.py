"""GET /api/backlog -- the Backlog: a Space's waiting cards as ranked rows, each
milestone's cards in play shown in their place.

The same rows the CLI's ``Backlog`` prints, from the same rule
(``backlog_rows`` in ``agent/core/parsers.py``; ``Get-P20BacklogRows`` in
``Scripts/Read-Backlog.ps1``), held together by
``Tests/fixtures/parsers/backlog-order.json``. A folder read: the Space's
``current/`` and ``backlog/`` and its release order files, in ``releases/`` and
the older ``milestones/`` (``release_order_file`` picks a title's). Nothing is
written, and the rows answer offline.

On a GitHub Space the rows are joined to the tracker's open issues -- each
row's issue number, severity and the day it was opened, and the open issues no
card holds -- by one rule, ``backlog_issues`` (``Get-P20BacklogIssues`` in the
CLI's ``Backlog -AsJson``), held by ``Tests/fixtures/parsers/backlog-issues.json``.
That read is the ceremonies' kept tracker read (``agent/solitaire/tracker.py``):
kept for its time-to-live, and served from the standup's all-states read when
that one is fresh, so a Backlog opened after the standup pays no second gh call.
The route waits on it -- the folder rows come with the join, not before it. A
tracker that does not answer is ``tracker.ok`` false and its sentence, and the
rows still come.

A card whose release line names a release already tagged is not left in that
group: it sits in the release in progress, marked ``carried_line`` ("Carried from
v1.1.0"), by the Releases read's own carry rule (``release_plan_carried`` in
``agent/core/parsers.py``, the mirror of the CARRIED step of ``Invoke-P20ReleasePlan``,
held by ``Tests/fixtures/parsers/backlog-carry.json``). Derived on read: the card file is
not touched. Where no release is in progress, or no tag is known, it stays where its line puts it.

Each release group's state -- in progress, planned or shipped -- is ``releases``,
title to word, by the Releases read's own rule (``release_states`` in
``agent/core/parsers.py``, the mirror of ``Get-P20ReleaseStates`` in
``Scripts/Read-Releases.ps1``, held by ``Tests/fixtures/parsers/release-states.json``).
Its inputs are the order files, every card's release line -- ``archive/`` too, as
Releases reads them -- and the local tags of the Space's clone on this machine
(``space_checkout``, as the Design tab finds it: the configured checkout, then the
nav shortcuts' paths, then ``<wsRoot>/<repo>``). A card in ``current/`` or ``archive/``
whose commits a release tag already holds names no plan, as Releases drops it: its
commit bullets are read from the card, and ``release_hash_read`` asks the clone which of
them it has and what the release tags reach. Local git reads only, none fetching: each
candidate's ``rev-parse --show-toplevel`` and ``remote get-url origin``, then
``for-each-ref`` for the tags, one ``rev-list <tag> ^<previous release>`` for each release not yet kept
(``release_hash_read`` keeps a walk in memory by the tag objects' ids), and one ``rev-list --no-walk``
for every hundred commit hashes the cards name. No checkout, or a read that fails, is an
empty map: the line then carries no word, as it would for a release Releases does not
know. Read whether or not Team Agile is on: the state is the release's, not a
ritual's.

On an Azure DevOps Space there is no backlog in ToolKit -- the company's is in
Azure DevOps, and a card there is work assigned to you -- so the route is a 404
naming ``MyWork``, the way the verb refuses (docs/modules/ado.md).
"""

import asyncio
import logging
from datetime import date
from pathlib import Path

from fastapi import APIRouter, HTTPException, Query
from pydantic import BaseModel

from ..core.checkout import space_checkout
from ..core.config import (
    backlog_dir,
    card_types,
    hub_files,
    hub_root,
    load_config,
    org_folder,
    resolve_dirs,
    tracker,
    tracker_repos,
)
from ..core.consts import (
    folder_archive,
    folder_backlog,
    folder_current,
    release_folders,
    rituals_release_card_shipped,
    rituals_release_hashes_unread,
    rituals_release_walk_failed,
)
from ..core.git_history import git_read, release_hash_read
from ..core.parsers import (
    backlog_card,
    backlog_group_filter,
    backlog_issues,
    backlog_rows,
    card_commit_hashes,
    card_milestone,
    card_shipped,
    is_card_file,
    release_carry_into,
    release_plan_carried,
    release_states,
    release_version,
)
from . import accounting
from .accounting import space_entry

api = APIRouter()
log = logging.getLogger(__name__)


class BacklogRow(BaseModel):
    """One waiting card (docs/hub/milestones.md, "The Backlog: the order as a table")."""

    rank: int | None = None  # its place among the milestone's ranked cards; None when unranked
    id: str
    title: str = ""
    type: str = ""  # a configured type name, "" when the heading names none
    milestone: str = ""
    tags: list[str] = []
    age: int | None = None  # days since the card was created; None without a date
    created: str = ""
    file: str = ""
    in_play: bool = False  # a card in current/: shown in its milestone's place, not waiting
    # The tracker half (backlog_issues): its issue, when a card's link is one the read holds.
    number: int | None = None
    url: str = ""
    severity: str = ""  # the issue's first severity label, "" for none
    opened: str = ""  # the day its issue was opened, else the card's created day
    state: str = ""  # the card's derived state
    # Its card's release line, else the release wrapping its issue's milestone; for a card a
    # tag was cut without, the release in progress it is carried into (carried_from names the line).
    release: str = ""
    from_milestone: bool = False  # the release came from the wrap, not the card
    carried_from: str = ""  # the shipped release the card's line names, "" for a card not carried
    carried_line: str = ""  # "Carried from v1.1.0": the Releases read's own words, "" for none


class BacklogIssue(BaseModel):
    """An open issue no card holds."""

    number: int
    title: str = ""
    url: str = ""
    severity: str = ""
    opened: str = ""
    milestone: str = ""  # its GitHub milestone, "" for none
    release: str = ""  # the release whose order file wraps that milestone, "" for none
    from_milestone: bool = False


class BacklogTracker(BaseModel):
    ok: bool = False
    reason: str = ""


class BacklogResponse(BaseModel):
    space: str
    count: int
    rows: list[BacklogRow]
    issues: list[BacklogIssue] = []
    # Triage's severity labels, in the ceremony's order (Config/ceremonies.json):
    # the order the page's Severity sort follows.
    severities: list[str] = []
    tracker: BacklogTracker = BacklogTracker()
    # Each release title's state, title -> inProgress | planned | shipped
    # (consts.json rituals.releaseStates); a title with none is absent.
    releases: dict[str, str] = {}
    # Why a release's commits were not read, when a walk of one failed (that release is then
    # read by its tag name alone); "" when every read answered. Not drawn.
    releases_reason: str = ""


def _read_folder(folder, name: str, type_names, prefixes) -> list[dict]:
    if not folder.is_dir():
        return []
    cards = []
    for f in hub_files(folder, hub_root()):
        if not is_card_file(f.name, prefixes):
            continue
        card = backlog_card(f.name, name, f.read_text(encoding="utf-8-sig", errors="replace"), type_names, prefixes)
        if card:
            cards.append(card)
    return cards


def _plan_rows(folder, prefixes) -> list[dict]:
    """A folder's cards as the plan rule reads them: ``{release, squash, bullets}`` for each,
    the release line ("" for none) and the hashes of its commit bullets. What Releases reads
    from ``current/`` and ``archive/``, folders the Backlog does not list whole."""
    if not folder.is_dir():
        return []
    rows = []
    for f in hub_files(folder, hub_root()):
        if not is_card_file(f.name, prefixes):
            continue
        content = f.read_text(encoding="utf-8-sig", errors="replace")
        squash, bullets = card_commit_hashes(content)
        rows.append({"release": card_milestone(content), "squash": squash, "bullets": bullets, "file": f.name})
    return rows


def _release_clone(cfg: dict, space: str) -> Path | None:
    """The Space's clone on this machine; None when there is no clone to read. Local git
    reads, none fetching: ``space_checkout``'s two for each candidate. A GitHub Space naming
    one repository, and its clone here (``spaceCheckouts.<slug>.path``, else a nav shortcut's
    path or ``<wsRoot>/<repo>``), as the Releases read needs them."""
    org, _status, projects = accounting.space_scope(cfg, space)
    repos = tracker_repos(org, projects)
    slug = space or str(cfg.get("activeSpace") or "")
    if tracker(org) != "github" or len(repos) != 1 or not slug:
        return None
    checkout = space_checkout(slug, repos[0], cfg)
    if not checkout.ready or not checkout.root:
        return None
    return Path(checkout.root)


def _release_tag_refs(root: Path) -> list[tuple[str, str]] | None:
    """The clone's tags as ``(name, object id)``, from one ``git for-each-ref`` -- the object
    id costs no second read, and keys a release's kept walk; None when git does not answer."""
    out = git_read(["for-each-ref", "--format=%(refname:strip=2) %(objectname)", "refs/tags"], root)
    if out is None:
        return None
    refs = []
    for line in out.splitlines():
        name, _, oid = line.strip().rpartition(" ")
        if name:
            refs.append((name, oid))
    return refs


def _release_tags_at(root: Path) -> list[str] | None:
    """The tag names of the clone at ``root``; None when git does not answer."""
    refs = _release_tag_refs(root)
    return None if refs is None else [name for name, _oid in refs]


def _release_tags(cfg: dict, space: str) -> list[str] | None:
    """The tag names of the Space's clone on this machine; None when there is no clone to
    read or git does not answer: ``_release_clone``, then ``_release_tags_at``."""
    root = _release_clone(cfg, space)
    return None if root is None else _release_tags_at(root)


def _with_state(rows: list[dict], root: Path, refs: list[tuple[str, str]]) -> tuple[list[dict], str]:
    """(``rows`` (``_plan_rows``) as ``{release, state}``, why some release is unread). A
    row's ``state`` is ``shipped`` for a card a release tag already holds (``card_shipped``)
    and "" for any other; nothing is shipped where there is no release tag or no hash.

    A release tag whose walk failed holds nothing known: that tag is read as before, by its
    name alone, and the second part says so ("" when every walk answered) -- logged here and
    sent in the response, never a quiet "not shipped"."""
    release_refs = sorted(
        ((n, o) for n, o in refs if release_version(n) is not None), key=lambda r: release_version(r[0])
    )
    asked = [h for r in rows for h in (*r["squash"], *r["bullets"])]
    read = release_hash_read(root, release_refs, asked) if release_refs and asked else None
    known, released = (read.known, read.released) if read else ({}, set())
    out = [
        {
            "release": r["release"],
            "file": r.get("file", ""),
            "state": rituals_release_card_shipped()
            if known and card_shipped(r["squash"], r["bullets"], known, released)
            else "",
        }
        for r in rows
    ]
    said = []
    if read and read.failed:
        said.append(rituals_release_walk_failed().replace("{tags}", ", ".join(read.failed)))
    if read and read.unread:
        said.append(rituals_release_hashes_unread())
    why = " ".join(said)
    if why:
        log.warning("backlog: %s", why)
    return out, why


def _tracker_read(cfg: dict, space: str, refresh: bool) -> tuple[list[dict], list[str], dict]:
    """(open issues, severity labels, tracker state) for a Space. Never raises.

    The ceremonies' kept read (agent/solitaire/tracker.py), asked with each
    issue's opened day; the severities are Triage's (Config/ceremonies.json),
    read whether or not Team Agile is on -- they are a vocabulary, not its data.
    Imported here: the ceremonies import the core."""
    from ..solitaire import tracker as ritual_tracker
    from ..solitaire.standup import ceremonies

    org, status, projects = accounting.space_scope(cfg, space)
    _labels, issues, state = ritual_tracker.read_tracker(
        org, status, projects, state="open", body=True, ritual="the backlog", refresh=refresh
    )
    severities = list(ceremonies().get("triage", {}).get("severities", []))
    return [{k: v for k, v in i.items() if k != "body"} for i in issues], severities, state


def backlog_for(space: str, milestone: str, tag: str, card_type: str, refresh: bool) -> BacklogResponse:
    """The whole read. Blocking: the folder, then the tracker."""
    cfg = load_config()
    active = cfg.get("activeSpace", "")
    if space and space != active:
        entry = space_entry(cfg, space)
        current_dir = org_folder(entry) / folder_current()
        org_url = entry.get("org", "")
    else:
        current_dir, _ = resolve_dirs()
        org_url = cfg.get("org", "")
    if tracker(org_url) == "ado":
        raise HTTPException(
            status_code=404,
            detail="This Space's backlog is in Azure DevOps; MyWork lists what is assigned to you.",
        )

    type_names, prefixes = card_types(cfg)
    space_dir = current_dir.parent
    cards = _read_folder(current_dir, folder_current(), type_names, prefixes)
    cards += _read_folder(backlog_dir(current_dir), folder_backlog(), type_names, prefixes)
    # Every order file, keyed <folder>/<name>, from releases/ and the older milestones/.
    files: dict[str, str] = {}
    for name in release_folders():
        folder = space_dir / name
        if folder.is_dir():
            for f in hub_files(folder, hub_root()):
                if f.name.endswith(".md"):
                    files[f"{name}/{f.name}"] = f.read_text(encoding="utf-8-sig", errors="replace")

    scope = space if space != active else ""
    issues, severities, state = _tracker_read(cfg, scope, refresh)
    releases: dict[str, str] = {}
    releases_reason = ""
    clone = _release_clone(cfg, scope)
    refs = None if clone is None else _release_tag_refs(clone)
    tags: list[str] | None = None
    plan_cards: list[dict] = []
    into = ""
    if clone is not None and refs is not None:
        tags = [name for name, _oid in refs]
        # Every card's line, as Releases reads them: a card of current/ or archive/ whose
        # commits a tag holds is marked shipped and names no plan; backlog/ has no commit.
        waiting = [
            {"release": c.get("milestone", ""), "file": c.get("file", ""), "state": ""}
            for c in cards
            if c.get("folder") == folder_backlog()
        ]
        in_play = _plan_rows(current_dir, prefixes)
        shipped, releases_reason = _with_state(
            in_play + _plan_rows(space_dir / folder_archive(), prefixes), clone, refs
        )
        # In the order the CLI reads them -- current/, backlog/, archive/ -- which is what "the first
        # card" of a plan breaks its ties by.
        plan_cards = shipped[: len(in_play)] + waiting + shipped[len(in_play) :]
        # The release a carry makes a group of is known before the rows, so its cards in play are in it.
        into = release_carry_into(cards, files, plan_cards, tags)
    else:
        # No tags to read: the plans are still titled from the same cards, none of them shipped.
        in_play = [
            {"release": r["release"], "file": r.get("file", ""), "state": ""} for r in _plan_rows(current_dir, prefixes)
        ]
        waiting = [
            {"release": c.get("milestone", ""), "file": c.get("file", ""), "state": ""}
            for c in cards
            if c.get("folder") == folder_backlog()
        ]
        archived = [
            {"release": r["release"], "file": r.get("file", ""), "state": ""}
            for r in _plan_rows(space_dir / folder_archive(), prefixes)
        ]
        plan_cards = in_play + waiting + archived
    # The milestone filter waits for the carry: it matches the group a row ends in.
    rows = backlog_rows(cards, files, date.today().isoformat(), "", tag, card_type, into, plan_cards)
    joined = backlog_issues(
        rows, cards, issues, files, severities, milestone, tag, card_type, accounting.triage_formerly()
    )
    if tags is not None:
        # A card a tag was cut without sits in the release in progress, as Releases carries it.
        joined["rows"] = release_plan_carried(joined["rows"], files, plan_cards, tags)
        titles = [r.get("release", "") for r in joined["rows"]] + [i.get("release", "") for i in joined["issues"]]
        releases = release_states(titles, files, plan_cards, tags)
    if milestone:
        joined["rows"] = backlog_group_filter(joined["rows"], milestone)
    return BacklogResponse(
        space=space or active,
        count=len(joined["rows"]),
        rows=[BacklogRow(**r) for r in joined["rows"]],
        issues=[BacklogIssue(**i) for i in joined["issues"]],
        severities=severities,
        tracker=BacklogTracker(ok=bool(state.get("ok")), reason=str(state.get("reason") or "")),
        releases=releases,
        releases_reason=releases_reason,
    )


@api.get("/backlog", response_model=BacklogResponse)
async def get_backlog(
    space: str = "", milestone: str = "", tag: str = "", card_type: str = Query("", alias="type"), refresh: int = 0
):
    """The Backlog's rows for a Space -- the active one with no ``space`` -- filtered
    by ``milestone``, ``tag`` and ``type`` (AND, ignoring case), joined to its
    tracker's open issues. ``?refresh=1`` (the page's Refresh) reads the tracker
    again past the kept read. 404 on an Azure DevOps Space, and for a slug no
    Space declares."""
    return await asyncio.to_thread(backlog_for, space, milestone, tag, card_type, bool(refresh))
