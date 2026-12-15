"""GET /api/ritual/org -- the org chart, read from the hub's org file (Team Agile).

The contract is docs/hub/org.md. Two readers implement it -- this file and the
CLI's ``Scripts/Read-OrgChart.ps1`` (the ``OrgChart`` verb) -- and one table
holds them to each other: ``Tests/fixtures/org/table.json`` and the responses
beside it, asserted from ``Tests/test_org.py`` and ``tkTestToolkit -OrgChart``.
The ``kind`` of a failure is the contract; the sentence is the CLI's wording.

Three layers, so the rule is testable without a hub:

- ``read_org_chart`` -- PURE over the file's text and a test of whether a
  prompt name is in any of the folders a role is looked up in. The same checks
  in the same order, the same tolerance of an unknown key (said, never
  refused), the same derived seat ``state``, the
  positions in tree order with their ``level``. It never raises.
- ``find_org_chart`` -- the hub layer: where the file is, whether a hub was
  named at all, and the folders a position's prompt is looked up in
  (``prompt_dirs``: the hub's agentic/org/, the hub's agentic/, the toolkit's
  agentic/org/).
- the route -- the thin layer: ``find_org_chart`` plus each position's prompt
  as the Studio's reading room knows it (``promptTitle``, ``promptRef``,
  ``promptDescription``), taken
  through ``agent/studio/prompts.py``'s one record, never a second parser --
  and the file's ``etag``, the SHA-256 of its bytes, which ``Staff -Seat
  -IfMatch`` checks before it writes.

The route is a READ: nothing here writes. The file's one writer is the CLI's
``Staff``, which the page reaches through the bridge.
"""

from __future__ import annotations

import asyncio
import hashlib
import json
import math
import re
from collections.abc import Callable
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any

from fastapi import HTTPException

from ..core import log_writer, models
from ..core.config import API_PREFIX, ORG_PRESETS_DIR, file_in_folder, hub_configured, hub_folder, hub_root
from ..core.consts import (
    consts,
    org_file,
    org_portrait_candidates,
    org_portrait_seats,
    org_portraits,
    org_roles_folder,
    rituals_org_presets_route,
    rituals_org_route,
)
from ..studio import prompts
from .standup import api

ROUTE = rituals_org_route().removeprefix(API_PREFIX)
PRESETS_ROUTE = rituals_org_presets_route().removeprefix(API_PREFIX)

# The kinds the reader's callers add to the file's own (docs/hub/org.md, "What is checked").
KIND_NO_HUB = "no-hub"
KIND_MISSING = "missing"
KIND_UNKNOWN_TREE = "unknown-tree"

# What a key may be, level by level: anything else is said and ignored. The
# retired keys -- a tree's ``name`` (read as its title when there is no
# ``title``), ``machines``, a seat's ``machine`` and ``active`` -- are known, so
# an older file reads without a word, and none of the last three is served.
_KNOWN_KEYS = {
    "top": ("activeTree", "trees"),
    "tree": (
        "id",
        "title",
        "name",
        "size",
        "shortDescription",
        "description",
        "teamSize",
        "preset",
        "activatedAt",
        "positions",
        "machines",
    ),
    "position": ("id", "title", "prompt", "reportsTo", "defaultModel", "recommend", "seats"),
    "seat": ("id", "roleTitle", "model", "person", "session", "merges", "space", "portrait", "machine", "active"),
}

_PATH_SEPARATOR = re.compile(r"[\\/]")


@dataclass
class OrgResult:
    """What a read found. ``status`` is ``ok`` (``chart`` is the response),
    ``missing`` or ``invalid`` (``kind`` and ``message`` say what is wrong)."""

    status: str
    kind: str = ""
    message: str = ""
    warnings: list[str] = field(default_factory=list)
    active_tree: str = ""
    chart: dict | None = None
    seat_count: int = 0
    # Every tree of the file, in its order, as the route lists them (``tree_summaries``).
    trees: list[dict] = field(default_factory=list)
    path: str = ""
    # The SHA-256 of the file's bytes, as read: the route's ``etag``, which the
    # page sends back to ``Staff -Seat`` as ``-IfMatch``.
    etag: str = ""


# -- Reading a field the way the CLI's reader does -----------------------------


def _field(obj: Any, name: str) -> Any:
    """One field of a JSON object by its exact spelling; None when absent or
    when ``obj`` is not an object."""
    return obj.get(name) if isinstance(obj, dict) else None


def _text(value: Any) -> str:
    """A field as text: a string or a number is its trimmed text, anything else
    (absent, null, an object, an array, a boolean) is ''."""
    if isinstance(value, bool) or value is None:
        return ""
    if isinstance(value, str):
        return value.strip()
    if isinstance(value, int):
        return str(value)
    if isinstance(value, float):
        if math.isfinite(value) and value.is_integer() and abs(value) < 1e15:
            return str(int(value))
        return repr(value)
    return ""


def _items(value: Any) -> list:
    """The elements of a JSON array field; a field that is not an array holds none."""
    return value if isinstance(value, list) else []


def _texts(value: Any) -> list[str]:
    """A JSON array field as its elements' text, each read as ``_text`` reads
    one, the empty ones left out; a field that is not an array holds none."""
    return [t for t in (_text(x) for x in _items(value)) if t]


def _flag(value: Any) -> bool | None:
    """A JSON boolean as itself; anything else (absent, a string, a number) is None."""
    return value if isinstance(value, bool) else None


def _whole(value: Any) -> int | None:
    """A JSON whole number as itself; anything else (a boolean, a fraction, text) is None."""
    return value if isinstance(value, int) and not isinstance(value, bool) else None


# -- A seat's portrait ---------------------------------------------------------

# The root position's seat, in the rule that names the seats taking a portrait.
PORTRAIT_ROOT = "root"
PORTRAIT_ALL = "all"


def portraits() -> tuple[str, ...]:
    """The ids a seat may carry as its portrait, in the picker's order: the
    people of consts.json org.portraits, then the candidates of
    org.portraitCandidates while it lists any."""
    return org_portraits() + org_portrait_candidates()


def takes_portrait(is_root: bool, prompt: str, rule: tuple[str, ...] | None = None) -> bool:
    """Does a seat of this position take a portrait? consts.json
    org.portraitSeats is the one rule: ``all`` names every seat, ``root`` the
    root position's seat, any other entry a key of org.roles, naming the seats of a position whose
    role (its prompt) is that file. Test-P20OrgTakesPortrait is the same rule,
    and Tests/fixtures/org/portraits.json holds the two to it. Every name is
    matched exactly, case included. ``rule`` stands in for the consts' list (the
    shared table's rule rows)."""
    roles = consts()["org"]["roles"]
    for entry in org_portrait_seats() if rule is None else rule:
        if entry == PORTRAIT_ALL:
            return True
        if entry == PORTRAIT_ROOT:
            if is_root:
                return True
        elif prompt and roles.get(entry) == prompt:
            return True
    return False


def is_portrait(value: Any) -> bool:
    """Is this a portrait the tool draws? The value read as text (trimmed), then
    matched exactly, case included -- Test-P20OrgPortrait's rule, held to it by
    Tests/fixtures/org/portraits.json."""
    text = _text(value)
    return bool(text) and text in portraits()


def executive_face(is_root: bool, prompt: str) -> str:
    """The face an executive seat draws when it holds no portrait of its own, or
    '' for a seat that is no executive's: consts.json org.executivePortraits,
    keyed by the entries ``takes_portrait`` reads (root, or a key of org.roles),
    every name matched exactly. Get-P20OrgExecutiveFace is the same rule."""
    roles = consts()["org"]["roles"]
    for entry, face in consts()["org"].get("executivePortraits", {}).items():
        if entry == PORTRAIT_ROOT:
            if is_root:
                return face
        elif prompt and roles.get(entry) == prompt:
            return face
    return ""


def reserved_portrait(is_root: bool, prompt: str, portrait: str) -> str:
    """What a seat RESERVES (docs/hub/org.md, "A seat's portrait"), staffed or
    vacant -- so no later write that staffs a seat can break the uniqueness: its
    own portrait where the seat takes one and it is an id the tool draws; else
    its executive face; '' for a seat that is no executive's and chose none.
    What a seat reserves is unique across every seat of the tree.
    Get-P20OrgReservedPortrait is the same rule."""
    if takes_portrait(is_root, prompt) and is_portrait(portrait):
        return _text(portrait)
    return executive_face(is_root, prompt)


def portrait_holder(chart: dict, portrait: str, except_address: str = "", stored: str = "") -> str:
    """The seat (<position>.<seat>) of a chart that reserves this portrait, other
    than ``except_address``; '' when none does. It reads the served ``reserves``.
    ``stored`` is the portrait the seat being edited already stores: it is never
    taken from that seat, so choosing it again is a re-choice, not a clash."""
    if stored and _text(stored) == portrait:
        return ""
    for position in chart["tree"]["positions"]:
        for seat in position["seats"]:
            address = f"{position['id']}.{seat['id']}"
            if address != except_address and seat.get("reserves") and seat["reserves"] == portrait:
                return address
    return ""


# -- Reading the document ------------------------------------------------------


def _warnings(data: dict, file_name: str) -> list[str]:
    """An unknown key is tolerated, like hub.json's: ignored, and said once. A
    key that starts with an underscore is a note and is never said."""
    found: list[str] = []

    def check(obj: Any, level: str, where: str) -> None:
        if not isinstance(obj, dict):
            return
        for key in obj:
            if key.startswith("_") or key in _KNOWN_KEYS[level]:
                continue
            found.append(f"{file_name}: '{key}' is not a key this tool reads{where} -- ignored.")

    check(data, "top", "")
    for tree in _items(_field(data, "trees")):
        tree_id = _text(_field(tree, "id"))
        check(tree, "tree", f" in tree '{tree_id}'")
        for position in _items(_field(tree, "positions")):
            position_id = _text(_field(position, "id"))
            check(position, "position", f" in position '{position_id}' of tree '{tree_id}'")
            is_root = not _text(_field(position, "reportsTo"))
            for seat in _items(_field(position, "seats")):
                seat_id = _text(_field(seat, "id"))
                where = f" in seat '{seat_id}' of position '{position_id}' in tree '{tree_id}'"
                check(seat, "seat", where)
                # A portrait is on a seat the rule names (org.portraitSeats), and one
                # of the ids; anything else is ignored, and said. An empty one is no portrait.
                portrait = _text(_field(seat, "portrait"))
                if not portrait:
                    continue
                # How to take it away: the empty -Portrait goes on any seat.
                remove = f"Staff -Seat {position_id}.{seat_id} -Tree {tree_id} -Portrait '' removes it."
                if not takes_portrait(is_root, _text(_field(position, "prompt"))):
                    found.append(f"{file_name}: the portrait{where} is on a seat that takes none -- ignored; {remove}")
                elif not is_portrait(portrait):
                    found.append(
                        f"{file_name}: the portrait '{portrait}'{where} is not one this tool draws -- ignored; {remove}"
                    )
    return found


def _model(data: dict) -> tuple[list[dict] | None, tuple[str, str] | None]:
    """The document as plain trees -> positions -> seats, or the first entry
    with no id in document order: ``(trees, None)`` or ``(None, (kind, message))``."""
    trees: list[dict] = []
    for t_index, tree in enumerate(_items(_field(data, "trees")), start=1):
        tree_id = _text(_field(tree, "id"))
        if not tree_id:
            return None, ("missing-id", f"Tree {t_index} has no id.")
        positions: list[dict] = []
        for p_index, position in enumerate(_items(_field(tree, "positions")), start=1):
            position_id = _text(_field(position, "id"))
            if not position_id:
                return None, ("missing-id", f"Position {p_index} of tree '{tree_id}' has no id.")
            seats: list[dict] = []
            for s_index, seat in enumerate(_items(_field(position, "seats")), start=1):
                seat_id = _text(_field(seat, "id"))
                if not seat_id:
                    return None, (
                        "missing-id",
                        f"Seat {s_index} of position '{position_id}' in tree '{tree_id}' has no id.",
                    )
                seats.append(
                    {
                        "id": seat_id,
                        "roleTitle": _text(_field(seat, "roleTitle")),
                        "model": _text(_field(seat, "model")),
                        "person": _text(_field(seat, "person")),
                        "session": _text(_field(seat, "session")),
                        "merges": _flag(_field(seat, "merges")),
                        "space": _text(_field(seat, "space")),
                        "portrait": _text(_field(seat, "portrait")),
                    }
                )
            positions.append(
                {
                    "id": position_id,
                    "title": _text(_field(position, "title")) or position_id,
                    "prompt": _text(_field(position, "prompt")),
                    "reportsTo": _text(_field(position, "reportsTo")),
                    "defaultModel": _text(_field(position, "defaultModel")),
                    "recommend": _texts(_field(position, "recommend")),
                    "seats": seats,
                }
            )
        trees.append(
            {
                "id": tree_id,
                # An older file's ``name`` is the title when there is no ``title``.
                "title": _text(_field(tree, "title")) or _text(_field(tree, "name")) or tree_id,
                "size": _text(_field(tree, "size")),
                "shortDescription": _text(_field(tree, "shortDescription")),
                "description": _text(_field(tree, "description")),
                "teamSize": _whole(_field(tree, "teamSize")),
                "preset": _text(_field(tree, "preset")),
                "activatedAt": _text(_field(tree, "activatedAt")),
                "positions": positions,
            }
        )
    return trees, None


def _first_duplicate(ids: list[str]) -> str:
    seen: set[str] = set()
    for one in ids:
        if one in seen:
            return one
        seen.add(one)
    return ""


def prompt_places(agentic_folder: str) -> str:
    """The three folders a position's prompt is looked up in, as the
    unknown-prompt sentence names them -- the CLI's words exactly."""
    roles = org_roles_folder()
    return (
        f"the hub's {agentic_folder}/{roles}/ or {agentic_folder}/ folder "
        f"or the toolkit's {prompts.AGENTIC_DIR.name}/{roles}/"
    )


def _check_tree(tree: dict, prompt_exists: Callable[[str], bool], agentic_folder: str) -> tuple[str, str] | None:
    """One tree's rules, in a fixed order, the first broken one a failure: a
    position or seat id used twice, a reportsTo that names nothing, a loop, not
    exactly one root, a prompt that is in none of the folders a role is looked
    up in."""
    tree_id = tree["id"]
    positions = tree["positions"]
    dup = _first_duplicate([p["id"] for p in positions])
    if dup:
        return "duplicate-position", f"Two positions in tree '{tree_id}' share the id '{dup}'."
    for position in positions:
        dup = _first_duplicate([s["id"] for s in position["seats"]])
        if dup:
            return (
                "duplicate-seat",
                f"Two seats in position '{position['id']}' of tree '{tree_id}' share the id '{dup}'.",
            )
    by_id = {p["id"]: p for p in positions}
    for position in positions:
        if position["reportsTo"] and position["reportsTo"] not in by_id:
            return (
                "unknown-reports-to",
                (
                    f"Position '{position['id']}' in tree '{tree_id}' reports to '{position['reportsTo']}', "
                    "which is not a position in that tree."
                ),
            )
    # A loop: walk up from each position, in file order; the first chain that
    # meets itself names the loop from the position where it closes.
    for position in positions:
        path: list[str] = []
        current: dict | None = position
        while current is not None:
            if current["id"] in path:
                loop = path[path.index(current["id"]) :] + [current["id"]]
                return "cycle", f"Positions in tree '{tree_id}' report to each other in a loop: {' -> '.join(loop)}."
            path.append(current["id"])
            current = by_id[current["reportsTo"]] if current["reportsTo"] else None
    roots = [p["id"] for p in positions if not p["reportsTo"]]
    if not roots:
        return "no-root", f"Tree '{tree_id}' has no root: exactly one position reports to nobody."
    if len(roots) > 1:
        return (
            "several-roots",
            f"Tree '{tree_id}' has {len(roots)} roots ({', '.join(roots)}): exactly one position reports to nobody.",
        )
    for position in positions:
        name = position["prompt"]
        if not name:
            continue
        is_name = not _PATH_SEPARATOR.search(name) and name not in (".", "..")
        if not (is_name and prompt_exists(name)):
            return (
                "unknown-prompt",
                (
                    f"Position '{position['id']}' in tree '{tree_id}' names the prompt '{name}', "
                    f"which is not a file in {prompt_places(agentic_folder)}."
                ),
            )
    return None


def _chart(tree: dict, active_tree: str) -> dict:
    """One validated tree as the response (docs/hub/org.md, "The response"): its
    positions in tree order -- the root, then each position's reports in file
    order, depth first -- each with its level and its seats' derived state."""
    children: dict[str, list[dict]] = {}
    root: dict | None = None
    for position in tree["positions"]:
        if not position["reportsTo"]:
            root = position
        else:
            children.setdefault(position["reportsTo"], []).append(position)
    ordered: list[dict] = []
    stack: list[tuple[dict, int]] = [(root, 0)] if root else []
    while stack:
        position, level = stack.pop()
        seats = []
        for s in position["seats"]:
            seat = {
                "id": s["id"],
                "roleTitle": s["roleTitle"] or None,
                "model": s["model"] or None,
                "person": s["person"] or None,
                "session": s["session"] or None,
                "merges": s["merges"],
                "space": s["space"] or None,
                "state": "staffed" if (s["model"] or s["person"]) else "vacant",
            }
            # The seat's portrait, where the rule names the seat and the id is one
            # the tool draws; else nothing, so a file without it reads as before.
            if takes_portrait(level == 0, position["prompt"]) and is_portrait(s["portrait"]):
                seat["portrait"] = s["portrait"]
            # What a seat reserves, staffed or vacant, so the page draws it
            # "locked" and Staff refuses it from one fact.
            reserves = reserved_portrait(level == 0, position["prompt"], s["portrait"])
            if reserves:
                seat["reserves"] = reserves
            seats.append(seat)
        ordered.append(
            {
                "id": position["id"],
                "title": position["title"],
                "prompt": position["prompt"] or None,
                "reportsTo": position["reportsTo"] or None,
                "defaultModel": position["defaultModel"] or None,
                "recommend": list(position["recommend"]),
                "level": level,
                "seats": seats,
            }
        )
        for child in reversed(children.get(position["id"], [])):
            stack.append((child, level + 1))
    # The seats that hold the merge, in tree order, each by its address as Staff
    # -Seat takes it. An org has exactly one; any other count carries the sentence
    # (docs/hub/org.md, "The merge: one seat").
    merging = [seat_address(p["id"], s["id"]) for p in ordered for s in p["seats"] if s["merges"] is True]
    return {
        "activeTree": active_tree,
        "tree": {
            "id": tree["id"],
            "title": tree["title"],
            "size": tree["size"] or None,
            "shortDescription": tree["shortDescription"] or None,
            "description": tree["description"] or None,
            "teamSize": tree["teamSize"],
            "preset": tree["preset"] or None,
            "positions": ordered,
            "merging": merging,
            "mergingWarning": merge_warning(tree["id"], merging) or None,
        },
    }


def seat_address(position_id: str, seat_id: str) -> str:
    """A seat's whole address as Staff -Seat takes it: <position>.<seat>, or,
    where either id holds a dot, each id quoted -- 'x.y'.'z' (the CLI's
    Format-P20OrgSeatAddress)."""
    if "." in position_id or "." in seat_id:
        return f"'{position_id}'.'{seat_id}'"
    return f"{position_id}.{seat_id}"


def _join_names(names: list[str]) -> str:
    """Names with commas and one "and": a, b and c."""
    if len(names) <= 1:
        return "".join(names)
    return ", ".join(names[:-1]) + f" and {names[-1]}"


def merge_warning(tree_id: str, merging: list[str]) -> str:
    """The sentence a tree carries when its count of merging seats is not one,
    else ''. The CLI's Get-P20OrgMergeWarning is the same sentence, and the
    shared table (Tests/fixtures/org/table.json) holds the two to it."""
    fix = "Staff -Seat <position>.<seat> -Merges"
    if not merging:
        return f"No seat in the tree '{tree_id}' holds the merge, and an org has exactly one: {fix} gives it to one."
    if len(merging) > 1:
        return (
            f"{len(merging)} seats in the tree '{tree_id}' hold the merge ({_join_names(merging)}), "
            f"and an org has exactly one: {fix} moves it to one."
        )
    return ""


def _no_constant(name: str):
    raise ValueError(f"{name} is not valid JSON")


def read_org_chart(
    text: str,
    prompt_exists: Callable[[str], bool],
    agentic_folder: str = "agentic",
    tree_id: str = "",
    file_name: str = "",
) -> OrgResult:
    """The org chart in ``text`` (the file's contents), for the tree in use or
    ``tree_id``. ``prompt_exists`` says whether a name is a file in any of the
    folders a role is looked up in (``prompt_dirs``); ``agentic_folder`` is the
    hub's agentic folder's name, for the sentence. Never raises."""
    file_name = file_name or org_file()
    try:
        data = json.loads(text.lstrip("﻿"), parse_constant=_no_constant)
    except ValueError as e:
        return OrgResult("invalid", "unreadable", f"{file_name} is not valid JSON ({e}).")
    if not isinstance(data, dict):
        return OrgResult("invalid", "unreadable", f"{file_name} must be a JSON object at the top level.")

    warnings = _warnings(data, file_name)

    def fail(kind: str, message: str) -> OrgResult:
        return OrgResult("invalid", kind, message, warnings)

    raw_trees = _field(data, "trees")
    if not isinstance(raw_trees, list) or not raw_trees:
        return fail("no-trees", f"{file_name} has no trees: 'trees' must be an array with at least one tree.")
    trees, failure = _model(data)
    if failure:
        return fail(*failure)
    assert trees is not None

    tree_ids = [t["id"] for t in trees]
    dup = _first_duplicate(tree_ids)
    if dup:
        return fail("duplicate-tree", f"Two trees share the id '{dup}'.")

    active = _text(_field(data, "activeTree"))
    if not active:
        if len(trees) != 1:
            return fail(
                "no-active-tree",
                f"'activeTree' is not set and {file_name} has {len(trees)} trees ({', '.join(tree_ids)}): "
                "name the one in use.",
            )
        active = trees[0]["id"]
    if active not in tree_ids:
        return fail(
            "unknown-active-tree", f"'activeTree' names '{active}', which is not a tree. Trees: {', '.join(tree_ids)}."
        )

    for tree in trees:
        broken = _check_tree(tree, prompt_exists, agentic_folder)
        if broken:
            return fail(*broken)

    chosen = active
    if tree_id:
        if tree_id not in tree_ids:
            return fail(
                KIND_UNKNOWN_TREE,
                f"-Tree names '{tree_id}', which is not a tree in {file_name}. Trees: {', '.join(tree_ids)}.",
            )
        chosen = tree_id
    picked = next(t for t in trees if t["id"] == chosen)
    chart = _chart(picked, active)
    seat_count = sum(len(p["seats"]) for p in chart["tree"]["positions"])
    return OrgResult(
        "ok",
        warnings=warnings,
        active_tree=active,
        chart=chart,
        seat_count=seat_count,
        trees=tree_summaries(trees, active),
    )


# An org's state (docs/hub/org.md, "An org's state"): derived, never stored.
STATE_ACTIVE = "active"
STATE_DRAFT = "draft"
STATE_INACTIVE = "inactive"


def tree_state(tree: dict, active_tree: str) -> str:
    """``active`` for the tree in use (the file's activeTree, or its one tree);
    else ``inactive`` for a tree that has been in use -- it carries an
    ``activatedAt`` -- and ``draft`` for one that never was. An old file with
    no stamps reads its other trees as drafts. The CLI's Get-P20OrgTreeState
    is the same rule, and Tests/fixtures/org/state.json holds the two to it."""
    if tree["id"] == active_tree:
        return STATE_ACTIVE
    return STATE_INACTIVE if tree["activatedAt"] else STATE_DRAFT


def tree_summaries(trees: list[dict], active_tree: str) -> list[dict]:
    """Every tree of a valid file, in the file's order, as the Org tab lists
    them (docs/hub/org.md, "The response"): ``{id, title, size, preset, active,
    state, activatedAt}``, ``active`` true on the one tree in use and ``state``
    its derived state. Each is read the way ``_chart`` reads a tree, so a title
    here is the title the tree's own chart has."""
    return [
        {
            "id": t["id"],
            "title": t["title"],
            "size": t["size"] or None,
            "preset": t["preset"] or None,
            "active": t["id"] == active_tree,
            "state": tree_state(t, active_tree),
            "activatedAt": t["activatedAt"] or None,
        }
        for t in trees
    ]


# -- The hub -------------------------------------------------------------------


def prompt_dirs() -> list[Path]:
    """Where a position's prompt is looked for, in order (docs/hub/org.md,
    "Where a position's prompt is found"): the hub's agentic/org/, the hub's
    agentic/ as it has always been read, then the toolkit's own agentic/org/.
    The first that has the file wins, so a hub's own role under a shipped name
    is the one used. The CLI's ``Get-P20OrgPromptDirs`` is the same list."""
    agentic = hub_folder("agentic")
    return [agentic / org_roles_folder(), agentic, prompts.shipped_roles_dir()]


def find_prompt(file_name: str) -> Path | None:
    """The first folder's copy of a prompt file NAME, or None."""
    for folder in prompt_dirs():
        path = file_in_folder(folder, file_name, prompts.prompt_root(folder))
        if path is not None:
            return path
    return None


def find_org_chart(tree_id: str = "") -> OrgResult:
    """Read the chart from the hub the agent resolved. ``no-hub`` when nobody
    said where the hub is ("the hub resolved" is not "a hub was configured"),
    ``missing`` when there is no file at its root -- a hub that is not there
    (an unplugged drive) is the same answer, as the CLI's reader gives it."""
    if not hub_configured():
        return OrgResult("missing", KIND_NO_HUB, f"No hub is configured, so there is no {org_file()} to read.")
    root = hub_root()
    # Taken from the hub root's own listing, so a link that leads out of the
    # hub answers as a file that is not there.
    path = file_in_folder(root, org_file(), root)
    if path is None:
        return OrgResult("missing", KIND_MISSING, f"There is no {org_file()} in the hub.", path=str(root / org_file()))
    try:
        raw = path.read_bytes()
    except OSError as e:
        return OrgResult("invalid", "unreadable", f"{org_file()} is not readable ({e}).", path=str(path))
    text = raw.decode("utf-8", errors="replace")

    def prompt_exists(name: str) -> bool:
        return find_prompt(name) is not None

    result = read_org_chart(text, prompt_exists, hub_folder("agentic").name, tree_id.strip())
    result.path = str(path)
    result.etag = hashlib.sha256(raw).hexdigest()
    return result


# -- Each position's prompt, as the reading room knows it -----------------------


def prompt_fields(file_name: str) -> tuple[str | None, str | None, str | None]:
    """(title, ref, description) of a position's prompt: ``prompts.record``'s
    title -- the front matter's ``title``, else the one ``#`` heading, else the
    file's name -- the reading-room reference the Studio's own rows carry
    (``yours/<name>`` for one of yours, ``<name>`` for the toolkit's), and the
    front matter's ``description`` from the same record, None where it has none.
    The file read is the one the room opens: the machine's extension folder's
    copy first, then the lookup's order (``prompt_dirs``) -- the hub's roles,
    the hub's agentic folder, the toolkit's roles. A file the room does not list
    (not ``<name>.prompt.md``) has a title and no ref."""
    if not file_name:
        return None, None, None
    name = prompts.stem(file_name)
    shipped = prompts.shipped_roles_dir()
    folders = [folder for folder, _ in prompts.yours_folders()]
    folders += prompt_dirs()
    text = ""
    found: Path | None = None
    for folder in folders:
        path = file_in_folder(folder, file_name, prompts.prompt_root(folder))
        if path is not None:
            try:
                text = path.read_text(encoding="utf-8-sig")
            except OSError:
                continue
            found = folder
            break
    title, description = prompts.record(text, name)[:2] if text else (name, "")
    ref = None
    if prompts.listed(file_name):
        ref = name if found == shipped else f"{prompts.YOURS}/{name}"
    return title or name, ref, description.strip() or None


def model_name(model: str | None) -> str | None:
    """What a seat's ``model`` is called (docs/hub/org.md, "The response"): the
    model map's ``name`` for an id it has a row for; for a family it names in
    ``current`` (``opus``), the name of the id that family is today; anything
    else as written. Looked up, never parsed; None for a seat with no model."""
    if not model:
        return None
    info = models.model_info(model)
    if info["known"]:
        return info["name"]
    current = models.current_model(model)
    return models.model_info(current)["name"] if current else model


def model_family(model: str | None) -> str | None:
    """The family a seat's ``model`` belongs to, for the seat dialog's picker: the
    model map's ``family`` for an id it has a row for; the family itself for a
    family it names in ``current`` (``opus``); else None. Looked up, never parsed."""
    if not model:
        return None
    info = models.model_info(model)
    if info["known"]:
        return info["family"]
    current = models.current_model(model)
    return models.model_info(current)["family"] if current else None


def family_names() -> dict[str, str]:
    """Each family of the model map's ``current`` block, in its order, by the name
    of the model it resolves to today (the map's name, versioned): the seat dialog's labels.
    Looked up, never parsed; a current id with no row reads as written."""
    return {family: models.model_info(mid)["name"] for family, mid in models.read_model_current().items()}


def with_prompts(chart: dict) -> dict:
    """The chart with the fields only the route adds: ``promptTitle``,
    ``promptRef`` and ``promptDescription`` on every position (each null for a
    position with no prompt; the description null too where the role file's
    front matter has none),
    ``modelName`` and ``modelFamily`` on every seat and ``defaultModelName`` and
    ``defaultModelFamily`` on every position (``model_name``: a pool's line
    written as an id reads as the model's name; ``model_family``)."""
    for position in chart["tree"]["positions"]:
        position["promptTitle"], position["promptRef"], position["promptDescription"] = prompt_fields(
            position["prompt"] or ""
        )
        position["defaultModelName"] = model_name(position["defaultModel"])
        position["defaultModelFamily"] = model_family(position["defaultModel"])
        for seat in position["seats"]:
            seat["modelName"] = model_name(seat["model"])
            seat["modelFamily"] = model_family(seat["model"])
    return chart


def _refusal(result: OrgResult) -> HTTPException:
    """The answer to a read that found no chart. Absent is 404 (the hub has no
    file, or names none), a file that fails its checks is 409 -- the request is
    fine, the stored file conflicts -- and a ``tree`` the file does not have is
    422, as ``standup``'s ``since`` is. Every detail is ``{kind, message}``."""
    if result.status == "missing":
        code = 404
    elif result.kind == KIND_UNKNOWN_TREE:
        code = 422
    else:
        code = 409
    return HTTPException(status_code=code, detail={"kind": result.kind, "message": result.message})


def org_chart(tree: str = "") -> dict:
    result = find_org_chart(tree)
    for warning in result.warnings:
        log_writer.write_log("WARN", f"agent{ROUTE}", warning)
    if result.status != "ok" or result.chart is None:
        log_writer.write_log("ERR", f"agent{ROUTE}", f"{result.kind}: {result.message}")
        raise _refusal(result)
    chart = with_prompts(result.chart)
    chart["trees"] = result.trees
    # The file's bytes as this read saw them (docs/hub/org.md, "The response"):
    # a seat's edit sends it back, so a file changed since is refused, not overwritten.
    chart["etag"] = result.etag
    # The families a seat can be staffed with -- the model map's current block,
    # in its order -- which the seat dialog offers and Staff -Model resolves.
    chart["families"] = list(models.read_model_current())
    # Each of them by its current model's name, so the page types no version.
    chart["familyNames"] = family_names()
    log_writer.write_log(
        "CMD",
        f"agent{ROUTE}",
        f"tree={chart['tree']['id']} positions={len(chart['tree']['positions'])} seats={result.seat_count}",
    )
    return chart


@api.get(ROUTE)
async def get_org(tree: str = "") -> dict:
    # The gate is the router's (Team Agile, per request). The file is the
    # engineer's, so there is no ``space``: the Space only decides whether the
    # module is on. ``tree`` asks for another tree of the file, as -Tree does.
    return await asyncio.to_thread(org_chart, tree)


# -- The presets ------------------------------------------------------------------
#
# docs/hub/org.md, "Org presets": three starting orgs the toolkit ships in
# samples/org-presets/, each ONE tree in org.json's shape plus what it is
# called and what it fits. The route serves them for the Org tab to preview;
# nothing here writes, and a preset never reaches a hub. A preset's own fields
# are read by name and anything else is ignored without a word, so a later
# field (the swag, the ways of working) reads fine in a reader that predates it.

# The fields a preset carries beside its tree, in the order the response lists them.
PRESET_FIELDS = ("id", "size", "title", "shortDescription", "description", "teamSize")


def read_preset(text: str, prompt_exists: Callable[[str], bool], file_name: str = "") -> dict | None:
    """One preset file's text as ``{id, size, title, shortDescription,
    description, teamSize, chart}``, or None when it is not a preset whose tree
    passes every check ``read_org_chart`` makes. A preset IS one tree in the
    file's shape (docs/hub/org.md, "The shape"), so it is read as the one tree
    of a file; its unknown keys are ignored without a word, at every level."""
    try:
        data = json.loads(text.lstrip("\ufeff"), parse_constant=_no_constant)
    except ValueError:
        return None
    if not isinstance(data, dict):
        return None
    preset_id = _text(_field(data, "id"))
    result = read_org_chart(json.dumps({"trees": [data]}), prompt_exists, file_name=file_name or f"{preset_id}.json")
    if not preset_id or result.status != "ok" or result.chart is None:
        return None
    tree = result.chart["tree"]
    return {
        "id": preset_id,
        "size": tree["size"] or "",
        "title": tree["title"],
        "shortDescription": tree["shortDescription"] or "",
        "description": tree["description"] or "",
        "teamSize": tree["teamSize"],
        "chart": result.chart,
    }


# The order the presets are offered in: smallest first.
_SIZE_ORDER = ("S", "M", "L")


def org_presets(folder: Path | None = None) -> list[dict]:
    """Every preset in ``folder`` (the package's samples/org-presets/), S, M,
    L, then any other size by id. A preset names only the roles the toolkit
    ships, so its prompts are looked up in the toolkit's roles folder alone. A
    file that does not read as a preset is left out and said in the log."""
    folder = folder or ORG_PRESETS_DIR
    shipped = prompts.shipped_roles_dir()

    def prompt_exists(name: str) -> bool:
        return (shipped / name).is_file()

    found: list[dict] = []
    for path in sorted(folder.glob("*.json")) if folder.is_dir() else []:
        try:
            text = path.read_bytes().decode("utf-8", errors="replace")
        except OSError:
            text = ""
        preset = read_preset(text, prompt_exists, path.name)
        if preset is None:
            log_writer.write_log(
                "ERR", f"agent{PRESETS_ROUTE}", f"{path.name} is not a preset this tool reads -- left out."
            )
            continue
        found.append(preset)

    def rank(p: dict) -> tuple[int, str]:
        size = p["size"]
        return (_SIZE_ORDER.index(size) if size in _SIZE_ORDER else len(_SIZE_ORDER), p["id"])

    return sorted(found, key=rank)


def org_presets_response() -> dict:
    presets = org_presets()
    for preset in presets:
        with_prompts(preset["chart"])
    log_writer.write_log("CMD", f"agent{PRESETS_ROUTE}", f"presets={len(presets)}")
    return {"presets": presets}


@api.get(PRESETS_ROUTE)
async def get_org_presets() -> dict:
    # Team Agile's gate, as the chart's own route. The presets are the
    # package's, so no hub is needed to read them.
    return await asyncio.to_thread(org_presets_response)
