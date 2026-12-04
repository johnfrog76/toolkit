"""GET /api/ritual/releases -- which release each card shipped in (Team Agile).

A release is a tag on main, and what shipped in it is derived from git each
time, never stored (docs/modules/solitaire-agile.md, "Releases: what shipped,
read from git"). The answer is two lists: each release tag, newest first, with
the cards it shipped, and each card of the Space with its shipped-in and the
line a card's page shows ("Shipped in v1.7.0", "Not in a release yet", "Its
commits are not in this clone", "No commit").

**One reader, the CLI's.** The route does not read git or a card itself: it runs
``Releases -AsJson`` in a child PowerShell through the bridge's own runner
(``bridge._run``, the function resolved out of the CLI's command table), as the
burn route runs ``Burn -AsJson``, and serves what the verb printed. So which
hash stands for a card, what a release tag is and every sentence the read says
exist once, in ``Scripts/Read-Releases.ps1``.

**Behind Team Agile's gate.** The router is the standup's, so the route is 404
wherever Team Agile is off -- and the verb is not in the command table there
either. ``?space=<slug>`` reads another declared Space (an unknown one is 404
naming it, before any verb runs); ``?card=`` narrows ``cards`` to that card,
filtered here from the whole read (``cards_named``), 404 when none matches.

A missing part -- no clone of the Space's repository on this machine, a clone
with no release tags, a Space that is not on GitHub -- is ``ok`` false and a
``reason`` sentence, status 200, never an error. Read-only: the verb reads local
tags, never fetches, and writes nothing.
"""

from __future__ import annotations

import asyncio
import json

from fastapi import HTTPException
from pydantic import BaseModel

from ..ado import accounting, bridge
from ..core.config import API_PREFIX, load_config
from ..core.consts import rituals_releases_route
from ..core.log_writer import write_log
from .standup import api

ROUTE = rituals_releases_route().removeprefix(API_PREFIX)
# The verb, by its name in the CLI's command table; the function is the table's.
RELEASES_COMMAND = "Releases"


class ReleaseCardRef(BaseModel):
    id: str = ""
    file: str = ""
    folder: str = ""  # current or archive: a card is its folder and its file
    title: str = ""


class ReleaseTag(BaseModel):
    tag: str
    date: str = ""
    cards: list[ReleaseCardRef] = []


class ReleaseCard(BaseModel):
    id: str = ""
    file: str = ""
    title: str = ""
    folder: str = ""  # current or archive
    state: str = ""  # shipped, unreleased, notInClone or noCommit
    shippedIn: str | None = None
    hash: str | None = None
    hashSource: str | None = None  # squash or bullet
    line: str = ""  # the sentence a card's page shows, the verb's words


class Releases(BaseModel):
    space: str = ""
    repo: str = ""
    ok: bool = False
    reason: str = ""
    hint: str = ""
    checkout: str = ""
    checkoutSource: str = ""
    fetchedAt: str | None = None  # the clone's FETCH_HEAD, local time with its offset
    stale: str = ""  # the tags may be behind the remote, and when they were last fetched
    tags: list[ReleaseTag] = []
    cards: list[ReleaseCard] = []
    text: str = ""


def _json_object(stdout: str) -> dict | None:
    """The one JSON object ``Releases -AsJson`` prints, or None. From the first
    ``{`` to the last ``}``: a warning on the way up would sit in front of it."""
    start, end = stdout.find("{"), stdout.rfind("}")
    if start == -1 or end <= start:
        return None
    try:
        data = json.loads(stdout[start : end + 1])
    except json.JSONDecodeError:
        return None
    return data if isinstance(data, dict) else None


def cards_named(cards: list[dict], card: str) -> list[dict]:
    """The cards ``?card=`` names, by the verb's own answer: a card is its
    folder and its file, and ``card`` matches a row whose ``id`` (the CLI's id
    rule already applied) or whose ``file`` is exactly it -- never a partial
    name. An id may match more than one row: an archived card's rounds, and a
    fresh card in current/ beside an archived one of its name, each kept."""
    return [c for c in cards if card and (c.get("id") == card or c.get("file") == card)]


def read_releases(space: str = "") -> dict:
    """``Releases -AsJson`` through the bridge's runner, parsed. Blocking:
    PowerShell runs here. Any failure of the verb is 502."""
    function = bridge.command_map().get(RELEASES_COMMAND)
    if not function:
        raise HTTPException(status_code=503, detail=f"'{RELEASES_COMMAND}' is not in this CLI's command table.")
    params = ["-AsJson"]
    if space:
        params += ["-Space", space]
    why = bridge.reject_reason(params)
    if why:
        raise HTTPException(status_code=400, detail=why)
    try:
        result = bridge._run(function, params, bridge.command_timeout(RELEASES_COMMAND))
    except Exception as e:  # OSError, TimeoutExpired: a reason, never a crash
        write_log("ERR", f"Agent/{RELEASES_COMMAND}", f"{type(e).__name__}: {e}"[:200])
        raise HTTPException(status_code=502, detail=f"{RELEASES_COMMAND} did not run ({type(e).__name__}: {e})") from e
    if result.returncode != 0:
        detail = (result.stderr or result.stdout or "").strip() or f"{RELEASES_COMMAND} exited {result.returncode}"
        write_log("ERR", f"Agent/{RELEASES_COMMAND}", detail[:200])
        raise HTTPException(status_code=502, detail=detail)
    data = _json_object(result.stdout or "")
    if data is None:
        raise HTTPException(status_code=502, detail=f"{RELEASES_COMMAND} -AsJson produced no readable JSON object")
    return data


@api.get(ROUTE, response_model=Releases)
async def get_releases(space: str = "", card: str = ""):
    # The gate is the router's (Team Agile, per request). An unknown slug is a
    # 404 naming it before any verb runs, as the milestones route's is.
    if space:
        accounting.space_entry(load_config(), space)
    data = await asyncio.to_thread(read_releases, space)
    # A missing part (ok false) is its sentence, 200, with or without a card.
    if card and data.get("ok"):
        # Filtered here, not by the verb's -Card, until the bridge can tell a stated refusal from a failure.
        named = cards_named(data.get("cards") or [], card)
        if not named:
            where = data.get("space") or "this Space"
            raise HTTPException(status_code=404, detail=f"No card {card} in {where}'s current/ or archive/.")
        data = {**data, "cards": named}
    return data
