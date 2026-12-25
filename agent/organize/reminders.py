"""GET /api/reminders -- the open reminders, each with its bucket worked out.

A reminder is one file in the hub's ``reminders/current/`` -- the folder the hub
names (``hub.json`` ``folders.reminders``, default ``reminders``), a sibling of
``growth/`` and ``manager/``, never under an org. Its id is in the filename, read
by the one id rule (``regex.cardId``); its fields are footer lines -- Due, Source,
Ref and Created -- whose labels come from ``consts.json`` and are never typed here.

The bucket -- overdue, today, upcoming -- is DERIVED here, against the local
clock, and never stored: a file that stored it would be wrong by morning. The
CLI's ``Reminders`` works it out the same way, and the two are held to one table,
``Tests/fixtures/reminders/buckets.json``. A timed due is stored with the writer's
offset (``YYYY-MM-DDTHH:MM:SS-08:00``) and is one instant: it is converted to the
reader's clock -- ``now``'s zone when ``now`` is aware, else this machine's -- and the
bucket rule runs on that wall clock. A due with no offset is local, as it always was; a
malformed offset reads as the local ``HH:MM`` before it. A due date with no time is a
floating local day, due at the end of it. ``due`` in the response is the reader-local
``YYYY-MM-DD`` or ``YYYY-MM-DDTHH:MM``, never the stored text, and the list sorts by the
instant. The agent never writes a due (docs/hub/reminders.md, "Times, offsets and zones").

A reminder's ``ref`` is free text. When the WHOLE of it has the shape of a card's
id (``regex.cardId``) and a card in the active Space's ``current/`` or
``archive/`` carries that id -- read by ``card_id()``, the one id rule -- the
item gains ``card``: what the web needs to link to it. Anything else stays the
plain text it was (docs/modules/organize.md, "A ref that names a card").
"""

from __future__ import annotations

import re
from datetime import UTC, date, datetime, timedelta, timezone, tzinfo
from pathlib import Path

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from ..core.config import card_types, hub_files, hub_folder, hub_root, load_config, resolve_dirs
from ..core.consts import (
    card_id_shape,
    folder_archive,
    folder_current,
    re_due_line,
    reminder_buckets,
    stamp_created,
    stamp_ref,
    stamp_source,
)
from ..core.parsers import _parse_status_metadata, card_id, is_card_file


def organize_enabled() -> bool:
    return bool((load_config().get("features") or {}).get("organize", False))


def _require_organize() -> None:
    # A dependency, not a conditional mount: re-read per request, so a flag
    # flipped in another terminal needs no restart. Off is 404, not 403.
    if not organize_enabled():
        raise HTTPException(status_code=404, detail="the organize module is off (features.organize)")


api = APIRouter(dependencies=[Depends(_require_organize)])

# A reminder's filename: the id, then the dash that starts the slug. No type
# prefix -- a reminder has none -- and the id shape is the contract's.
_ID = re.compile(r"^(" + card_id_shape() + r")-")
_H1 = re.compile(r"(?m)^#\s+(.+)$")


def _footer(text: str, stamp: str) -> str:
    m = re.search(r"(?m)^" + re.escape(stamp) + r"[ \t]*(.*)$", text)
    return m.group(1).strip() if m else ""


_STORED_DUE = re.compile(
    r"^([0-9]{4}-[0-9]{2}-[0-9]{2})(?:T([0-9]{2}:[0-9]{2})(?::([0-9]{2}))?(Z|[+-][0-9]{2}:[0-9]{2})?)?$"
)
_MAX_OFFSET_MINUTES = 14 * 60


def _offset(text: str) -> timedelta | None:
    """``Z`` or ``+HH:MM`` -> the offset, or None when it is out of range."""
    if text == "Z":
        return timedelta(0)
    hours, minutes = int(text[1:3]), int(text[4:6])
    if minutes > 59 or hours * 60 + minutes > _MAX_OFFSET_MINUTES:
        return None
    delta = timedelta(hours=hours, minutes=minutes)
    return -delta if text[0] == "-" else delta


def parse_stored_due(text: str) -> tuple[datetime, timedelta | None, bool] | None:
    """A stored due -> (wall clock, offset or None, has a time), or None.

    The wall clock is the one written; the offset is None for a date, a due with
    no offset, and an offset out of range (then the local prefix stands).
    """
    m = _STORED_DUE.match((text or "").strip())
    if not m:
        return None
    try:
        if not m.group(2):
            return datetime.strptime(m.group(1), "%Y-%m-%d"), None, False
        wall = datetime.strptime(f"{m.group(1)}T{m.group(2)}:{m.group(3) or '00'}", "%Y-%m-%dT%H:%M:%S")
    except ValueError:
        return None
    if m.group(4):
        offset = _offset(m.group(4))
        if offset is None:
            return None
        return wall, offset, True
    return wall, None, True


def stored_due(m: re.Match) -> str:
    """The due a ``regex.dueLine`` match stands for. A valid offset is kept; a
    malformed one (or seconds) reads as the legacy local prefix, never refused."""
    if not m.group(2):
        return m.group(1)
    legacy = f"{m.group(1)}T{m.group(2)}"
    if m.group(4):
        full = f"{legacy}:{m.group(3) or '00'}{m.group(4)}"
        if parse_stored_due(full) is not None:
            return full
    return legacy


def _reader_wall(parsed: tuple[datetime, timedelta | None, bool], reader: tzinfo | None) -> datetime:
    """The wall clock the reader sees. ``reader`` None is this machine's zone."""
    wall, offset, _ = parsed
    if offset is None:
        return wall
    return wall.replace(tzinfo=timezone(offset)).astimezone(reader).replace(tzinfo=None)


def local_due(due: str, reader: tzinfo | None = None) -> str:
    """A stored due as the reader sees it: ``YYYY-MM-DD`` or ``YYYY-MM-DDTHH:MM``."""
    parsed = parse_stored_due(due)
    if parsed is None:
        return due
    if not parsed[2]:
        return parsed[0].strftime("%Y-%m-%d")
    return _reader_wall(parsed, reader).strftime("%Y-%m-%dT%H:%M")


def _standard_offset(wall: datetime, reader: tzinfo | None) -> timedelta:
    """The offset an offset-less wall time takes when it sorts, as the CLI's writer gives it.

    A wall time in a spring-forward gap, or in a fall-back overlap, has two readings (the
    two folds); the smaller offset is the zone's standard one, which is what the CLI picks.
    Anywhere else the two folds agree.
    """

    def at(fold: int) -> timedelta:
        w = wall.replace(fold=fold)
        return (w.replace(tzinfo=reader) if reader is not None else w.astimezone()).utcoffset()

    return min(at(0), at(1))


def due_sort_key(due: str, reader: tzinfo | None = None) -> tuple[int, datetime]:
    """What a list sorts by: the instant. A due with no offset sorts as its local wall
    time (in a gap or an overlap, at the standard offset), a date as the start of its day; none, or
    none readable, last."""
    parsed = parse_stored_due(due)
    if parsed is None:
        return 1, datetime.max.replace(tzinfo=UTC)
    wall, offset, _ = parsed
    if offset is not None:
        aware = wall.replace(tzinfo=timezone(offset))
    else:
        aware = wall.replace(tzinfo=timezone(_standard_offset(wall, reader)))
    return 0, aware.astimezone(UTC)


def reminder_bucket(due: str, now: datetime) -> str:
    """overdue | today | upcoming for a stored due value against ``now``.

    No due -> upcoming. A date alone is due at the END of that day. A time is
    overdue only once its minute has passed; a due with an offset is converted to the
    reader's clock first -- ``now``'s zone when ``now`` is aware, else this machine's.
    """
    overdue, today, upcoming = reminder_buckets()
    if not due:
        return upcoming
    parsed = parse_stored_due(due)
    if parsed is None:
        return upcoming
    day_now = now.replace(tzinfo=None)
    if not parsed[2]:
        day = parsed[0].date()
        if day < day_now.date():
            return overdue
        return today if day == day_now.date() else upcoming
    at = _reader_wall(parsed, now.tzinfo).replace(second=0, microsecond=0)
    if at < day_now.replace(second=0, microsecond=0):
        return overdue
    return today if at.date() == day_now.date() else upcoming


class ReminderCard(BaseModel):
    """The card a reminder's ref names, when it names one."""

    id: str
    # What the work is called -- the heading after "Type id:", else the heading.
    title: str
    # consts.json folders: current | archive. Done is the folder.
    folder: str
    # The card's filename: the address the web's card page is keyed by.
    file: str


class Reminder(BaseModel):
    id: str
    filename: str
    title: str
    # The reader's clock: "YYYY-MM-DD", "YYYY-MM-DDTHH:MM", or "". Never the stored text.
    due: str
    # The text as stored, offset and all: what the list sorts by. Never served.
    stored: str = Field(default="", exclude=True)
    bucket: str
    source: str
    ref: str
    created: str
    # The card ``ref`` names in the active Space, or None: a ref that is prose,
    # or an id no card there carries, stays plain text.
    card: ReminderCard | None = None


class RemindersResponse(BaseModel):
    count: int
    # How many are in each bucket, in display order -- the card's chip counts.
    buckets: dict[str, int]
    items: list[Reminder]
    # The local moment the buckets were worked out against.
    asOf: str


def read_reminder(path: Path, now: datetime) -> Reminder | None:
    m = _ID.match(path.name)
    if not m:
        return None  # not a reminder: no id
    text = path.read_text(encoding="utf-8-sig", errors="replace")
    h1 = _H1.search(text)
    stored = ""
    dm = re_due_line().search(text)
    if dm:
        stored = stored_due(dm)
    return Reminder(
        id=m.group(1),
        filename=path.name,
        title=h1.group(1).strip() if h1 else path.stem,
        due=local_due(stored, now.tzinfo),
        stored=stored,
        bucket=reminder_bucket(stored, now),
        source=_footer(text, stamp_source()),
        ref=_footer(text, stamp_ref()),
        created=_footer(text, stamp_created()),
    )


def ref_card_id(ref: str) -> str | None:
    """The card id a ref IS, or None. The whole ref must have the id's shape --
    ``41`` or ``K7M2``, not ``41 and the review`` -- and it is normalised by the
    one id rule, so ``0041`` and ``41`` name one work item."""
    ref = (ref or "").strip()
    if not re.fullmatch(card_id_shape(), ref):
        return None
    return card_id(f"{ref}-")


def card_index() -> dict[str, ReminderCard]:
    """Every card id in the active Space, to the card it names. ``current/``
    wins over ``archive/``: a card that came back is the one being worked."""
    names, prefixes = card_types()
    found: dict[str, ReminderCard] = {}
    for folder, label in zip(resolve_dirs(), (folder_current(), folder_archive())):
        if not folder.is_dir():
            continue
        for f in hub_files(folder, hub_root()):
            # A card by the card-file rule alone: a note beside a card carries its id
            # too, and a card kind is matched whatever the case of its extension.
            if not is_card_file(f.name, prefixes):
                continue
            cid = card_id(f.name, prefixes)
            if not cid or cid in found:
                continue
            meta = _parse_status_metadata(f.read_text(encoding="utf-8-sig", errors="replace"), names)
            found[cid] = ReminderCard(id=cid, title=meta["name"] or meta["title"] or f.stem, folder=label, file=f.name)
    return found


def resolve_refs(items: list[Reminder]) -> None:
    """Fill ``card`` on every reminder whose ref names a card. The Space is read
    only when some ref has an id's shape."""
    wanted = {r.id: ref_card_id(r.ref) for r in items}
    if not any(wanted.values()):
        return
    index = card_index()
    for r in items:
        cid = wanted[r.id]
        if cid and cid in index:
            r.card = index[cid]


def list_reminders(now: datetime | None = None) -> RemindersResponse:
    now = now or datetime.now()
    folder = hub_folder("reminders") / folder_current()
    items: list[Reminder] = []
    if folder.is_dir():  # a hub that has never had a reminder has no folder, and that is not an error
        for f in hub_files(folder, hub_root(), "*.md"):
            r = read_reminder(f, now)
            if r:
                items.append(r)
    resolve_refs(items)
    order = {b: i for i, b in enumerate(reminder_buckets())}
    # Bucket order, then soonest due first, then undated last, then title.
    items.sort(key=lambda r: (order.get(r.bucket, 9), due_sort_key(r.stored, now.tzinfo), r.title.lower()))
    counts = {b: 0 for b in reminder_buckets()}
    for r in items:
        counts[r.bucket] = counts.get(r.bucket, 0) + 1
    return RemindersResponse(count=len(items), buckets=counts, items=items, asOf=now.strftime("%Y-%m-%dT%H:%M"))


@api.get("/reminders", response_model=RemindersResponse)
def get_reminders() -> RemindersResponse:
    return list_reminders()


# Keep date importable for callers that type a "today" (and the tests).
__all__ = ["api", "date", "list_reminders", "read_reminder", "ref_card_id", "reminder_bucket", "resolve_refs"]
