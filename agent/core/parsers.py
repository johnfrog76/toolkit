"""Prompt-file parsers -- pure, content-only.

These are the canonical parsers for the prompt-file markdown format.
``Scripts/Get-PromptStatus.ps1`` implements the same derivation in PowerShell,
and ``Tests/test_parsers.py`` exercises both against the shared fixtures in
``Tests/fixtures/parsers/`` so the two cannot drift unnoticed.

Nothing here touches the filesystem: state is derived from content, and the
caller supplies the file name and modified date.
"""

import re
from datetime import date

# The ONE tracker rule (D-G2): a pure
# function of an address, shared with the Space's own derivation.
from .config import tracker
from .consts import (
    card_backup_suffixes,
    card_id_shape,
    card_kinds,
    card_not_suffixes,
    cover_extensions,
    folder_archive,
    folder_backlog,
    folder_releases,
    model_agent_sources,
    re_assigned_seat,
    re_card_design_line,
    re_co_author_trailer,
    re_commit_bullet,
    re_design_id,
    re_pr_url_line,
    re_release_tag,
    re_review_line,
    re_started_line,
    re_tag_separator,
    release_folders,
    rituals_assign_me,
    rituals_release_card_shipped,
    rituals_release_carried,
    rituals_release_states,
    stamp_agent,
    stamp_assigned,
    stamp_billable,
    stamp_created,
    stamp_from,
    stamp_github_milestone,
    stamp_maintenance,
    stamp_milestone,
    stamp_release,
    stamp_sprint,
    status_active,
    status_backlog,
    status_code_review,
    status_done,
    status_in_progress,
    token_pr_url,
    token_previous_round,
    token_squash_phrase,
    token_tags,
)
from .models import model_by_co_author, read_model_current, read_model_map

# The state vocabulary and the two patterns that derive it come from
# consts.json, the package's contract file -- NOT from literals here. This
# module and Scripts/Get-PromptStatus.ps1 are the two implementations of one
# state machine, and the fixtures only ever caught drift after it was written.
#
_DATED_NAME = re.compile(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}-", re.ASCII)

# A work item number is read as a signed 64-bit integer, the range ``[long]::TryParse``
# gives the CLI's reader.
_MAX_WORK_ITEM_ID = 2**63 - 1


def card_id(name: str, prefixes: list[str] | tuple[str, ...] = ()) -> str | None:
    """The id a card's FILENAME carries, as a string, or None.

    The mirror of ``Get-P20CardId`` in ``Scripts/Resolve-CardName.ps1``, and held
    to it by one shared table, ``Tests/fixtures/parsers/card-ids.json``:

    - an optional type prefix from ``workItemTypes`` (matched ignoring case),
    - the id -- ``consts.json`` ``regex.cardId``, matched case-SENSITIVELY, so a
      lowercase slug can never read as an id,
    - the dash that starts the slug.

    A dated file (``<date>-PR141415``) is not a card. A number is
    normalised: ``0141`` and ``141`` are one work item. Digits are ASCII only, the
    prefix match is ASCII-only too, and a number past the signed 64-bit range is
    not an id.
    """
    if _DATED_NAME.match(name):
        return None
    alts = sorted({re.escape(p) for p in prefixes if p})
    head = f"(?i:{'|'.join(alts)})?" if alts else ""
    m = re.match(f"^{head}({card_id_shape()})-", name, re.ASCII)
    if not m:
        return None
    found = m.group(1)
    if not found.isdigit():
        return found
    number = int(found)
    return str(number) if number <= _MAX_WORK_ITEM_ID else None


def is_backup_file(name: str) -> bool:
    """Is this file name a backup copy of another file: it ends, ignoring case, in one
    of ``consts.json`` ``cardFiles.backupSuffixes`` (``~``, ``.orig``, ``.bak``, ...)?
    ``141-x.md.orig`` carries the card's id and is not the card. The mirror of
    ``Test-P20BackupFileName`` in ``Scripts/Resolve-CardName.ps1``."""
    lowered = name.lower()
    return any(lowered.endswith(suffix) for suffix in card_backup_suffixes())


def is_image_file(name: str) -> bool:
    """Is this file name a picture: it ends, ignoring case, in ``.`` and one of
    ``consts.json`` ``assets.coverExtensions``? ``Task139-diagram.png`` carries the card's id
    and is not the card. The mirror of ``Test-P20ImageFileName``."""
    lowered = name.lower()
    return any(lowered.endswith(f".{ext.lower()}") for ext in cover_extensions())


def is_non_card_file(name: str) -> bool:
    """A file that is not a card whatever id its name carries: a backup copy, a picture, a
    note about a card (it ends in one of ``cardFiles.notSuffixes``), or a file whose name
    ends in none of the card kinds (``cardFiles.kinds``) -- a saved log, a PDF, a script.
    The mirror of ``Test-P20NotCardFileName``."""
    if is_backup_file(name) or is_image_file(name):
        return True
    lowered = name.lower()
    if any(lowered.endswith(suffix) for suffix in card_not_suffixes()):
        return True
    return not any(lowered.endswith(kind) for kind in card_kinds())


def is_card_file(name: str, prefixes: list[str] | tuple[str, ...] = ()) -> bool:
    """Is this file name a card? A name that does not start with a dot, is not a non-card
    (``is_non_card_file``: it ends in a card kind and is no backup, picture or note) and carries
    a card id (``card_id``). The one rule behind what Releases, the Backlog and the standup
    list, held to ``Test-P20CardFileName`` in ``Scripts/Resolve-CardName.ps1`` by
    ``Tests/fixtures/parsers/card-files.json``."""
    return not name.startswith(".") and not is_non_card_file(name) and card_id(name, prefixes) is not None


def card_design(content: str) -> dict | None:
    """The design a card names, or None (docs/hub/cards.md, "Inside the file").

    The line is ``> Design: [<title>](<link>) <id>`` -- what ``NewPrompt
    -Design`` writes under ``> Template:`` -- or the corpus's hand-written
    ``> Spec: [<title>](<link>) <words>``, read as written. ``consts.json``
    ``design.cardLineRegex`` is the pattern; ``Get-P20CardDesign`` in
    ``Scripts/Read-DesignTree.ps1`` is the other reader, and both are held to
    ``Tests/fixtures/parsers/design-lines.json``.

    A card names ONE design: its first Design line, else its first Spec line. An
    empty line names nothing. Returns ``kind`` (design | spec), ``title``,
    ``link``, ``id`` (the design's id when the first word after the link is
    one, else "") and ``note`` (the rest of those words).
    """
    found: dict[str, dict] = {}
    for m in re_card_design_line().finditer(content or ""):
        kind = m.group(1).lower()
        if kind in found:
            continue
        title, link, words = (m.group(2) or "").strip(), (m.group(3) or "").strip(), (m.group(4) or "").strip()
        parts = re.split(r"[ \t]+", words, maxsplit=1)
        doc_id, note = "", words
        if parts[0] and re_design_id().match(parts[0]):
            doc_id, note = parts[0], (parts[1].strip() if len(parts) > 1 else "")
        if m.group(2) is None and m.group(3) is None and not doc_id:
            title, note = words, ""  # no link: a person's words are the title
        if not (title or link or doc_id or note):
            continue  # "> Design:" and nothing after it
        found[kind] = {"kind": kind, "title": title, "link": link, "id": doc_id, "note": note}
    return found.get("design") or found.get("spec")


# The ledger's order: the cards in play first, Backlog after them -- Status
# folds it under the active cards (docs/CLI.md, "Status"). The board draws
# Backlog as its FIRST column; that is a picture's choice, not this sort's.
_STATUS_ORDER = {status_active(): 0, status_in_progress(): 1, status_code_review(): 2, status_backlog(): 3}


def status_sort_key(status: str, file_name: str) -> tuple[int, str]:
    """Ledger order: state first, then file name, ordinal.

    The pair is the contract, not just the state: ``Scripts/Get-PromptStatus.ps1``
    sorts by the same two keys with an ordinal comparison, so the CLI's numbering
    and the web's list are the same order for the same hub. Sorting by state
    alone left the tie to the host -- Windows PowerShell 5.1's ``Sort-Object``
    is not stable, so the CLI rotated a list of Active cards while the agent did
    not.

    File name because it is the only within-state key the reader can predict:
    docs/CLI.md ("The workflow") fixes the order of the state CHECKS and says nothing about
    the order of cards inside a state.
    """
    return (_STATUS_ORDER.get(status, 99), file_name)


def _split_heading(heading: str, type_names) -> tuple[str | None, str]:
    """``"Bug 141: Recipe search"`` -> ``("Bug", "Recipe search")``.

    The H1 is the record of a card's TYPE (spec 5.0): the filename prefix is
    lossy -- a bare filename is a Bug only by convention -- so type is read here,
    against the CONFIGURED type names, longest first so "User Story" is not read
    as a type called "User". A heading that names no known type has no type, and
    its whole text is its name.
    """
    for type_name in sorted((t for t in type_names if t), key=len, reverse=True):
        m = re.match(rf"(?i){re.escape(type_name)}\s+(?:{card_id_shape()}|[A-Za-z0-9]+)\s*:\s*(.*)$", heading)
        if m:
            return type_name, m.group(1).strip()
    return None, heading


# The shipped type names, for a caller that has no config to hand (a test, a
# script). The agent passes config's own, so a team's type is known too.
_DEFAULT_TYPE_NAMES = ("User Story", "Task", "Feature", "Bug", "Spike")


def card_billable(content: str) -> bool:
    """False when the card says ``**Billable:** no``; no line means billable.

    The one reader of ``stamps.billable`` in this half: the card model reads it,
    and so does the standup (a not-billable card is not a standup row). The CLI's
    mirror is ``Test-P20CardBillable`` in ``Scripts/Get-PromptFileStatus.ps1``,
    which Daily and the standup read through."""
    return not re.search(r"(?mi)^" + re.escape(stamp_billable()) + r"\s*no\b", content or "")


def billable_cards(cards: list[dict] | tuple[dict, ...]) -> list[dict]:
    """The BILLING FILTER, as a step of its own: the card rows that are not marked
    ``**Billable:** no`` (a row with no ``billable`` key is billable), in the order
    given. The readers about billable work call it -- the standup, the suggestion's
    lanes -- and a reader about what happened does not (the Corner's join, Releases);
    the table is in ``docs/modules/solitaire-agile.md``, "The join". The mirror of
    ``Select-P20BillableCards`` in ``Scripts/Get-PromptFileStatus.ps1``."""
    return [c for c in cards or [] if c.get("billable", True) is not False]


_ISSUE_NUMBER = re.compile(r"(?:0|[1-9][0-9]*)", re.ASCII)


def card_issue_number(card_id_text: object) -> int | None:
    """The issue number a card's id names, or None: ASCII digits only, written as
    the number is (no leading zero), so a short id (``K7M2``) names no issue. The
    ONE rule a card joins its GitHub issue by; the mirror of
    ``Get-P20CardIssueNumber`` in ``Scripts/Resolve-CardName.ps1``, held to it by
    ``Tests/fixtures/rituals/card-issue-join.json``. Billing is not asked here."""
    text = str(card_id_text or "")
    if not _ISSUE_NUMBER.fullmatch(text):
        return None
    number = int(text)
    return number if number <= _MAX_WORK_ITEM_ID else None


def join_cards_to_issues(cards: list[dict], numbers) -> tuple[dict[int, list[dict]], list[dict]]:
    """Cards joined to the issues of a read, by id, in the order given: ``(joined,
    alone)`` -- ``joined`` is issue number -> the cards naming it, ``alone`` the cards
    that name none. Blind to billing: a not-billable card joins like any other; a
    reader that must not count one calls ``billable_cards``. The mirror of
    ``Join-P20CardsToIssues``. It lives here, beside ``card_id``, because the
    standup, the suggestion and the Corner all import the parsers already."""
    known = {int(n) for n in numbers or []}
    joined: dict[int, list[dict]] = {}
    alone: list[dict] = []
    for card in cards or []:
        number = card_issue_number(card.get("id"))
        if number is not None and number in known:
            joined.setdefault(number, []).append(card)
        else:
            alone.append(card)
    return joined, alone


def card_status(content: str, folder: str = "") -> str:
    """A card's derived state: where the file is, then what it says.

    The mirror of ``Get-PromptFileStatus`` in ``Scripts/Get-PromptFileStatus.ps1``,
    held to it by ``Tests/fixtures/parsers/states.json``. The first that holds wins:

    - the file is in ``backlog/``  -> Backlog (a folder state, whatever the text says)
    - the file is in ``archive/``  -> Done    (the same)
    - a ``PR URL:`` line or a ``**Review:**`` line -> Code Review
    - a commit bullet or a ``**Started:**`` line -> In Progress
    - otherwise -> Active

    ``folder`` is the folder's name or path (its last segment is read); empty is
    ``current/``, which is what every caller meant before backlog/ existed.
    """
    leaf = re.split(r"[/\\]", (folder or "").rstrip("/\\"))[-1] if folder else ""
    if leaf == folder_backlog():
        return status_backlog()
    if leaf == folder_archive():
        return status_done()
    if re_pr_url_line().search(content) or re_review_line().search(content):
        return status_code_review()
    if re_commit_bullet().search(content) or re_started_line().search(content):
        return status_in_progress()
    return status_active()


def _assigned_parts(content: str) -> tuple[str, str]:
    """The first ``**Assigned:**`` line split in two: (who, seat). The value is
    trimmed; where it ends in a seat -- ``opus (seat team-lead.alpha)``, as
    ``Route -Seat`` writes it, matched by ``regex.assignedSeat`` -- who is what
    comes before it and seat the seat's address; any other value is who, whole,
    and seat "". No line is ("", ""). The CLI's ``Get-P20CardAssignedParts``."""
    m = re.search(r"(?m)^" + re.escape(stamp_assigned()) + r"[ \t]*([^\r\n]*?)[ \t]*\r?$", content or "")
    if not m:
        return "", ""
    value = m.group(1)
    s = re_assigned_seat().match(value)
    if s:
        return s.group(1), s.group(2)
    return value, ""


def card_assigned(content: str) -> str:
    """Who takes the card: the value of its first ``**Assigned:**`` line, trimmed;
    "" when it has none (nobody). A seat the line ends in is not part of it
    (``card_assigned_seat`` reads that).

    ``Route -Assign`` writes it on a card with no issue behind it -- ``me``, or
    a size (D-AR10) -- and ``Route -Seat`` on an issue's card, with the seat. The
    one reader of ``stamps.assigned`` in this half; the CLI's mirror is
    ``Get-P20CardAssigned`` in ``Scripts/Get-PromptFileStatus.ps1``, and
    ``Tests/fixtures/parsers/assigned-lines.json`` holds the two to one table."""
    return _assigned_parts(content)[0]


def card_assigned_seat(content: str) -> str:
    """The seat of the org chart a card's ``**Assigned:**`` line names --
    ``team-lead.alpha`` in ``**Assigned:** opus (seat team-lead.alpha)`` -- and ""
    for a line with no seat, or no line. ``Get-P20CardAssignedSeat`` in the CLI;
    the same table holds both."""
    return _assigned_parts(content)[1]


def card_agent(content: str) -> str:
    """Who did the work, when an agent did: the value of the card's first
    ``**Agent:**`` line, trimmed -- a model id, as written -- and "" when it has
    none (a person worked it alone).

    The line sits beside ``**Assigned:**``: the person owns the card, the agent
    worked it. The value is never parsed here; ``agent/core/models.py``'s
    ``model_info`` looks it up in the model map. The one reader of
    ``stamps.agent`` in this half; the CLI's mirror is ``Get-P20CardAgent`` in
    ``Scripts/Get-PromptFileStatus.ps1``, and ``Tests/fixtures/parsers/agent-lines.json``
    holds the two to one table."""
    m = re.search(r"(?m)^" + re.escape(stamp_agent()) + r"[ \t]*([^\r\n]*?)[ \t]*\r?$", content or "")
    return m.group(1) if m else ""


_GIT_HASH = re.compile(r"^[0-9a-f]{7,40}$")


def commit_co_authors(message: str | None) -> list[str]:
    """The names a commit message's ``Co-Authored-By`` trailers carry, trimmed, in
    the order they are written: one per line that matches consts.json
    ``regex.coAuthorTrailer`` (the key in any case, the name before an
    ``<email>``). A person's name is a name too; whether it names a model is
    ``models.model_by_co_author``'s question. The mirror of
    ``Get-P20CommitCoAuthors``; ``Tests/fixtures/parsers/agent-source.json``
    holds the two to one table."""
    names = (m.group(1).strip() for m in re_co_author_trailer().finditer(message or ""))
    return [n for n in names if n]


def git_messages(raw: str | None) -> dict[str, str]:
    """The output of ``git log --no-walk=unsorted --ignore-missing
    --format=%x00%H%x1f%B <hashes>`` -> short hash (its first seven characters,
    lower case) -> the commit's message, its trailing line endings removed.

    A record with no unit separator, or whose hash is not 7 to 40 hex
    characters, is skipped; a commit given twice keeps the first. Pure: the
    caller runs git. The mirror of ``ConvertFrom-P20GitMessages``."""
    out: dict[str, str] = {}
    for rec in (raw or "").split("\x00"):
        cut = rec.find("\x1f")
        if cut < 0:
            continue
        full = rec[:cut].strip().lower()
        if not _GIT_HASH.match(full):
            continue
        key = full[:7]
        if key not in out:
            out[key] = rec[cut + 1 :].rstrip("\r\n")
    return out


def _short_hash(value: str) -> str:
    return str(value).strip().lower()[:7]


def _trailer_model(content: str, messages: dict, models: dict) -> str | None:
    """The trailer source: each of the card's commits votes once for every model
    its trailers name; most votes wins, a tie to the first seen."""
    msgs: dict[str, str] = {}
    for k, v in messages.items():
        key = _short_hash(k)
        if key and key not in msgs:
            msgs[key] = "" if v is None else str(v)
    hashes: list[str] = []
    for h in re_commit_bullet().findall(content or ""):
        key = h.lower()[:7]
        if key not in hashes:
            hashes.append(key)
    votes: dict[str, int] = {}
    for h in hashes:
        if h not in msgs:
            continue
        named: list[str] = []
        for name in commit_co_authors(msgs[h]):
            mid = model_by_co_author(name, models)
            if mid and mid not in named:
                named.append(mid)
        for mid in named:
            votes[mid] = votes.get(mid, 0) + 1
    if not votes:
        return None
    best = max(votes.values())
    # dicts keep insertion order: the first id to reach the best count was seen first.
    return next(mid for mid, n in votes.items() if n == best)


def resolve_card_agent(
    content: str | None,
    label: str | None = "",
    messages: dict | None = None,
    models: dict | None = None,
    order: list[str] | tuple[str, ...] | None = None,
    current: dict | None = None,
) -> dict:
    """Who worked a card, worked out every time it is read and never written into
    it: ``{id, family, source}``. The sources are tried in ``order`` (default
    consts.json ``models.agentSources``) and the first that answers wins:

    - ``line``: the card's Agent line, as ``card_agent`` reads it -- the id
      as written; family from the id's row, else the id as written.
    - ``assigned``: a card with NO Agent line whose ``**Assigned:**``
      value (``card_assigned``) names a worker -- a size, which
      ``Route -Assign <size>`` writes on a card with no issue. Read tolerantly: a
      key of the map's ``current`` block (ignoring case) is its model, id ``current[size]`` and
      family that id's (else the id as written); any other value is the worker
      as written, id None and family the value. Empty, ``rituals.assignMe``
      (``me``, in any case) and an ``@<login>`` do not answer.
    - ``trailer``: only when ``messages`` is given -- the card's own commit
      bullets (``regex.commitBullet``, the squash-merged bullet among them,
      distinct by their first seven characters, in bullet order) looked up in
      ``messages``; each commit votes once for every model its ``Co-Authored-By``
      trailers name, most votes wins, a tie to the first seen in bullet then
      trailer order; a name no row carries is ignored, a hash with no message
      skipped.
    - ``label``: not in the shipped order, read only where ``order`` names it --
      the card's issue's worker label, trimmed: id None, family the label as
      written.
    - ``none``: a person worked it alone -- id and family None.

    An order that leaves ``none`` out still ends in it. ``messages`` is short
    hash -> message (``git_messages``; a longer key is cut to seven) or None for
    not read; ``models`` the map, None for the shipped one; ``current`` its ``current`` block. The mirror of
    ``Resolve-P20CardAgent``; ``Tests/fixtures/parsers/agent-source.json`` holds
    the two to one table."""
    rows = read_model_map() if models is None else models
    # The map's ``current`` block (worker size -> model id): the shipped one with
    # the shipped map, else what the caller passes (none is empty).
    if current is None:
        current = read_model_current() if models is None else {}
    # Keyed in lower case: a size matches ignoring case, as models.current_model matches it.
    sizes = {str(k).lower(): v for k, v in (current or {}).items()} if isinstance(current, dict) else {}
    for source in model_agent_sources() if order is None else order:
        if source == "line":
            mid = card_agent(content or "")
            if mid:
                row = rows.get(mid)
                family = row.get("family") if isinstance(row, dict) else None
                return {"id": mid, "family": family or mid, "source": "line"}
        elif source == "assigned":
            # A size's model may later come from the map's own size lookup
            # (models.current_model, the CLI's Get-P20ModelForSize); the step stays here.
            if card_agent(content or ""):
                continue
            size = card_assigned(content or "")
            if not size or size.lower() == rituals_assign_me().lower() or size.startswith("@"):
                continue
            mid = sizes.get(size.lower())
            if not mid:
                return {"id": None, "family": size, "source": "assigned"}
            row = rows.get(mid)
            family = row.get("family") if isinstance(row, dict) else None
            return {"id": str(mid), "family": family or str(mid), "source": "assigned"}
        elif source == "trailer":
            if messages is None:
                continue
            mid = _trailer_model(content or "", messages, rows)
            if mid:
                row = rows.get(mid)
                family = row.get("family") if isinstance(row, dict) else None
                return {"id": mid, "family": family or mid, "source": "trailer"}
        elif source == "label":
            text = (label or "").strip()
            if text:
                return {"id": None, "family": text, "source": "label"}
        elif source == "none":
            break
    return {"id": None, "family": None, "source": "none"}


def card_from_record(content: str) -> str | None:
    """The meeting record the card came from: the value of its first ``**From:**``
    line, trimmed -- the record's file stem, ``<series>-YYYY-MM-DD`` or the bare
    date for the 1:1 -- else None (no line, or an empty one).

    ``NewPrompt -From`` writes it when an agenda line becomes a card
    (docs/modules/communication.md). The one reader of ``stamps.from`` in this
    half; ``Tests/fixtures/parsers/from-lines.json`` is its table, the same shape
    as the ``**Assigned:**`` one."""
    m = re.search(r"(?m)^" + re.escape(stamp_from()) + r"[ \t]*([^\r\n]*?)[ \t]*\r?$", content or "")
    return (m.group(1) or None) if m else None


def _card_line(content: str, stamp: str) -> tuple[bool, str]:
    """A card's FIRST ``<stamp> value`` line: (present, value). The value is trimmed,
    and "" for a parenthesised template placeholder (``(not linked)``, ``(none)``)
    as for an empty line. The milestone and sprint readers share it, so the two
    lines are read by one rule. Mirror: ``Get-P20CardLineValue``."""
    m = re.search(r"(?m)^" + re.escape(stamp) + r"[ \t]*([^\r\n]*?)[ \t]*\r?$", content or "")
    if not m:
        return False, ""
    value = m.group(1)
    return True, ("" if value.startswith("(") else value)


def card_ado_url(content: str) -> str | None:
    """The card's own ``**ADO Link:**`` address when it is an ``https://`` one, else
    None. What makes a card ``linked``, and what ``tracker()`` reads to say which
    tracker the card belongs to (docs/hub/cards.md, "The model, as the agent serves
    it"). Mirror: ``Get-P20CardAdoUrl``."""
    m = re.search(r"(?m)^\*\*ADO Link:\*\*\s*(https://\S+)", content or "")
    return m.group(1).strip() if m else None


def card_release_line(content: str) -> tuple[bool, str, str]:
    """A card's release line: ``(present, value, stamp)``. Its first ``**Release:**``
    line, else its first ``**Milestone:**`` line -- the line's older name, read
    forever, so no hub is migrated -- and the ``**Release:**`` line wins when a card
    has both. ``stamp`` is the label the line carries, the one an edit rewrites in
    place; with no line it is ``**Release:**``, the label a first write gives.
    Mirror: ``Get-P20CardReleaseLine``; ``Tests/fixtures/parsers/card-release.json``."""
    for stamp in (stamp_release(), stamp_milestone()):
        present, value = _card_line(content, stamp)
        if present:
            return True, value, stamp
    return False, "", stamp_release()


def card_milestone(content: str) -> str:
    """The milestone a card names, WHOLE and trimmed -- never the card model's
    ``sprint``, which keeps the last path segment and cuts it at eighteen
    characters for the board. "" when it has none, or a placeholder.

    A card's release and its sprint are two lines (``card_release_line``,
    ``stamps.sprint``; docs/hub/cards.md, "Milestone and sprint: two lines"): a
    release line -- ``**Release:**``, else the older ``**Milestone:**`` -- is the
    milestone; a placeholder is none, and the sprint line is then a sprint only;
    a card with NO release line reads its
    first ``**Sprint:**`` line, exactly as every card read before the two were
    separate -- files outlive their templates. Except on an Azure DevOps card (its
    own ``**ADO Link:**`` reads ``ado`` by ``tracker()``): there the sprint line is
    the board's iteration path, which was never a milestone, so such a card's
    milestone is its release line alone.

    D-AR11: the milestone is the destination. The CLI's mirror is
    ``Get-P20CardMilestone`` in ``Scripts/Get-PromptFileStatus.ps1``;
    ``Tests/fixtures/parsers/card-milestone.json`` holds the two to one table."""
    present, value, _stamp = card_release_line(content)
    if present:
        return value
    if tracker(card_ado_url(content)) == "ado":
        return ""
    return _card_line(content, stamp_sprint())[1]


def card_milestone_from_github(content: str) -> bool:
    """Whether the title ``card_milestone`` reads is a GitHub issue's milestone
    rather than the card's own release. True only for a card with NO release line
    (``card_release_line``) whose own ``**ADO Link:**`` names a GitHub issue
    (``tracker()`` reads ``github``) and whose ``**Sprint:**`` line names something:
    ``NewPrompt`` and ``StartWork`` copy the issue's milestone title onto that line.
    A release line is the card's own release, written by ``Plan``, whatever
    the card is linked to. Mirror: ``Test-P20CardMilestoneFromGitHub``; the
    ``github`` column of ``Tests/fixtures/parsers/card-milestone.json``."""
    if card_release_line(content)[0]:
        return False
    if tracker(card_ado_url(content)) != "github":
        return False
    return bool(_card_line(content, stamp_sprint())[1])


def card_sprint(content: str) -> str:
    """The sprint a card names: its first ``**Sprint:**`` line's value, WHOLE and
    trimmed, "" for none or a placeholder -- whatever the milestone line says.
    Mirror: ``Get-P20CardSprint``, same table."""
    return _card_line(content, stamp_sprint())[1]


def card_tags(content: str) -> list[str]:
    """The card's ``Tags:`` line, split on commas or semicolons (``regex.tagSeparator``:
    an Azure DevOps work item's tags arrive ``a; b``) and trimmed, empties dropped;
    [] when it has none or a parenthesised placeholder. The suggestion reads a
    card's severity and size from it, and the board's tag filter the whole list.
    ``Tag`` writes it. Mirror: ``Get-P20CardTags``, same table."""
    m = re.search(r"(?m)^" + re.escape(token_tags()) + r"[ \t]*([^\r\n]*?)[ \t]*\r?$", content or "")
    value = m.group(1) if m else ""
    if value.startswith("("):
        return []
    return [t.strip() for t in re_tag_separator().split(value) if t.strip()]


_ORDER_HEADING = re.compile(r"^##[ \t]+Order[ \t]*$", re.IGNORECASE)
_ANY_HEADING = re.compile(r"^#{1,6}[ \t]")
_ORDER_BULLET = re.compile(r"^[ \t]*[-*+][ \t]+(\S+)")


def milestone_slug(title: str) -> str:
    """A milestone file's name without ``.md``: the title slugged the way a card's
    slug is -- lowercased, every run of anything but a-z and 0-9 one hyphen,
    trimmed, at most 60 characters. ``M2 -- 1.2.0`` is ``m2-1-2-0``. Mirror:
    ``ConvertTo-P20MilestoneSlug``; ``Tests/fixtures/parsers/milestone-order.json``."""
    slug = re.sub(r"[^a-z0-9]+", "-", (title or "").lower()).strip("-")
    if len(slug) > 60:
        slug = slug[:60].rstrip("-")
    return slug


def milestone_order_ids(text: str) -> list[str]:
    """The ids in a milestone file's ``## Order``, in file order, each once: a
    bullet's first word, up to the next heading. Mirror: ``Get-P20MilestoneOrderIds``."""
    lines = (text or "").replace("\r\n", "\n").split("\n")
    ids: list[str] = []
    inside = False
    for line in lines:
        if not inside:
            inside = bool(_ORDER_HEADING.match(line))
            continue
        if _ANY_HEADING.match(line):
            break
        m = _ORDER_BULLET.match(line)
        if m and m.group(1) not in ids:
            ids.append(m.group(1))
    return ids


def _order_member(line: str, title: str) -> bool:
    """Whether a card's release line makes it a member of a title's order: the same text,
    case and all, or, for a release tag, the same version (``1.9.0`` and ``v1.9.0`` are one
    plan). Mirror: ``Test-P20OrderMember`` in ``Scripts/Get-MilestoneOrder.ps1``."""
    if not title:
        return False
    if line == title:
        return True
    a, b = release_version(line), release_version(title)
    return a is not None and a == b


def milestone_order(text: str, title: str, cards: list[dict]) -> dict:
    """A milestone's order, the one reader in this half (docs/hub/milestones.md).

    ``text`` is the milestone file ("" when there is none), ``title`` the
    milestone, ``cards`` the Space's open cards as ``{id, milestone, created}``.
    The ranked list is the file's ids that a card carrying that release on its
    release line still answers, in file order; then the members the file does not list,
    by created day, oldest first (a card with no date last, ties by id) --
    unranked, never dropped. An id with no card, or whose card names another
    milestone, is skipped and counted as ``stale``; a reader never deletes it.

    Mirror: ``Get-P20MilestoneOrder`` in ``Scripts/Get-MilestoneOrder.ps1``;
    ``Tests/fixtures/parsers/milestone-order.json`` holds the two to one table."""
    members = {str(c.get("id", "")): c for c in cards or [] if _order_member(str(c.get("milestone") or ""), title)}
    ranked: list[str] = []
    stale = 0
    for cid in milestone_order_ids(text):
        if cid in members:
            ranked.append(cid)
        else:
            stale += 1
    rest = [c for cid, c in members.items() if cid not in ranked]
    rest.sort(key=lambda c: (str(c.get("created") or "") == "", str(c.get("created") or ""), str(c.get("id", ""))))
    return {"ranked": ranked, "unranked": [str(c.get("id", "")) for c in rest], "stale": stale}


def card_heading(content: str) -> str:
    """A card's ``# `` heading, whole and trimmed, a leading emoji dropped; "" for none.
    ``_split_heading`` reads its type and name. Mirror: ``Get-P20CardHeading``
    in ``Scripts/Read-Backlog.ps1``."""
    m = re.search(r"(?m)^#\s+(.+)", content or "")
    if not m:
        return ""
    return re.sub(r"^[\U00002600-\U0001FFFF]\s*", "", m.group(1).strip())


_DAY = re.compile(r"^[0-9]{4}-[0-9]{2}-[0-9]{2}")


def card_created(content: str) -> str:
    """The yyyy-MM-dd a card's (or a milestone file's) first ``**Created:**`` line
    starts with; "" for none or a placeholder. The same read
    ``Get-P20SpaceOpenCards`` makes."""
    m = _DAY.match(_card_line(content, stamp_created())[1])
    return m.group(0) if m else ""


def milestone_file_title(text: str) -> str:
    """The title a milestone file names: its first ``# `` heading, trimmed; "" for
    none. Mirror: ``Get-P20MilestoneTitle``."""
    m = re.search(r"(?m)^#[ \t]+([^\r\n]*?)[ \t]*\r?$", text or "")
    return m.group(1) if m else ""


def release_order_file(files: dict[str, str], title: str) -> dict:
    """Which order file is a release's (docs/hub/milestones.md, "Where the order
    file is"). ``files`` maps ``<folder>/<name>`` -- a folder of ``release_folders()``
    -- to the file's text. The title's file is ``<slug>.md`` in ``releases/``, else
    in the older ``milestones/``, and only when its ``# `` heading names the title
    exactly: a title with a file in both reads the one in ``releases/``. Returns
    ``{key, text, exists, other, other_key}``: with no file naming the title, ``key``
    is where a new one goes -- ``releases/<slug>.md`` -- and ``other`` the heading of
    the first file at the slug that names another title (``other_key`` its key; ``other`` is empty when that file
    has no ``# `` heading at all), which Plan refuses to write beside. A title with no slug has no key.
    Mirror: ``Select-P20ReleaseOrderFile``; ``Tests/fixtures/parsers/card-release.json``."""
    slug = milestone_slug(title)
    if not slug:
        return {"key": "", "text": "", "exists": False, "other": "", "other_key": ""}
    for folder in release_folders():
        key = f"{folder}/{slug}.md"
        text = files.get(key)
        if text is not None and milestone_file_title(text) == title:
            return {"key": key, "text": text, "exists": True, "other": "", "other_key": ""}
    other, other_key = "", ""
    for folder in release_folders():
        key = f"{folder}/{slug}.md"
        if key in files:
            other, other_key = milestone_file_title(files[key]), key
            break
    new_key = f"{folder_releases()}/{slug}.md"
    return {"key": new_key, "text": "", "exists": False, "other": other, "other_key": other_key}


# Each part of a release tag must fit a 32-bit signed integer: System.Version's
# limit, which the CLI's Get-P20ReleaseVersion keeps.
_VERSION_PART_MAX = 2**31 - 1


def release_version(name: str) -> tuple[int, int, int] | None:
    """A release tag's version, to sort by; None for any other name (consts.json
    ``regex.releaseTag``, or a part past a 32-bit signed integer).
    Mirror: ``Get-P20ReleaseVersion`` in ``Scripts/Read-Releases.ps1``."""
    m = re_release_tag().match(str(name or ""))
    if not m:
        return None
    parts = tuple(int(g) for g in m.groups())
    if any(p > _VERSION_PART_MAX for p in parts):
        return None
    return parts[0], parts[1], parts[2]


def release_file_keys(files: dict[str, str]) -> list[str]:
    """The order files' keys in the one order any pick among them is made in: ``releases/``
    before the older ``milestones/`` (``release_folders()``), then by file name, ordinal.
    Mirror: ``Get-P20ReleaseFileKeys``."""
    order = {name: i for i, name in enumerate(release_folders())}

    def key(k: str) -> tuple:
        folder, _, name = k.partition("/")
        return (order.get(folder, len(order)), name)

    return sorted(files or {}, key=key)


def _plan_titles(files: dict[str, str], cards: list[dict]) -> list[tuple[tuple[int, int, int], str]]:
    """Every plan's (version, title), lowest version first: the release line of a card
    that has not shipped (``state`` not ``shipped``), then each order file's title that
    ``release_order_file`` resolves to that file; only a title that is a release tag. A plan
    is its VERSION: ``1.9.0`` and ``v1.9.0`` are one plan, shown under the spelling of its
    order file where it has one, else of the first card that names it; a version is listed once,
    so the order of the result needs no tie-break.
    Mirror: ``Get-P20PlanTitles`` in ``Scripts/Read-Releases.ps1``."""
    by_card: dict[tuple[int, int, int], str] = {}
    # "The first card" is the first by file name, compared ordinally; a card with no file
    # (a row with none to give) keeps its place in the input, after those that have one.
    ordered = sorted(enumerate(cards or []), key=lambda ic: (ic[1].get("file", "") == "", ic[1].get("file", ""), ic[0]))
    for _, card in ordered:
        release = card.get("release", "")
        if not release or card.get("state") == rituals_release_card_shipped():
            continue
        v = release_version(release)
        if v is not None and v not in by_card:
            by_card[v] = release
    by_file: dict[tuple[int, int, int], str] = {}
    for key in release_file_keys(files):
        text = files[key]
        title = milestone_file_title(text)
        if not title or release_order_file(files, title)["key"] != key:
            continue
        v = release_version(title)
        if v is not None and v not in by_file:
            by_file[v] = title
    rows = [(v, by_file.get(v) or by_card[v]) for v in set(by_card) | set(by_file)]
    return sorted(rows, key=lambda r: r[0])


_Version = tuple[int, int, int]


def release_plan_file(files: dict[str, str], title: str) -> dict:
    """The order file of the PLAN a title names, matched by version: of the files whose own
    heading is that version in either spelling (and is the file the one rule finds for
    that heading), the first in ``release_file_keys`` order -- ``releases/`` before
    ``milestones/``, then by name. A title that is no release tag, or a plan with no such
    file, is ``release_order_file``'s answer. Same shape. Mirror: ``Select-P20PlanOrderFile``."""
    version = release_version(title)
    if version is not None:
        for key in release_file_keys(files):
            heading = milestone_file_title(files[key])
            if heading and release_version(heading) == version and release_order_file(files, heading)["key"] == key:
                return {"key": key, "text": files[key], "exists": True, "other": "", "other_key": ""}
    return release_order_file(files, title)


def release_maintenance(files: dict[str, str], title: str) -> bool:
    """Whether a release's plan file is marked a maintenance plan: a ``**Maintenance:** yes``
    line (``stamps.maintenance``), the value compared ignoring case; any other value, no
    line or no file is an ordinary plan. Mirror: ``Test-P20ReleaseMaintenance``."""
    found = release_plan_file(files, title)
    if not found.get("exists"):
        return False
    pattern = r"(?m)^" + re.escape(stamp_maintenance()) + r"[ \t]*([^\r\n]*?)[ \t]*\r?$"
    return any(m.group(1).lower() == "yes" for m in re.finditer(pattern, found.get("text", "")))


def release_passed(title: str, files: dict[str, str], tags: list[str]) -> bool:
    """Whether a plan has been passed: a release tag at or above its version exists in its
    own major on any line, or any release tag exists in the NEXT major (``v2.0.0`` passes every
    1.x plan left behind). A tag two or more majors up passes nothing, so a stray far-ahead tag
    (``v10.0.0``) moves no 1.x plan. A plan whose file is marked ``**Maintenance:** yes``
    is judged on its own major.minor line only. A pre-release tag is no release tag
    (``release_version``) and passes nothing. The cards naming a passed plan are carried.
    Mirror: ``Test-P20PlanPassed`` in ``Scripts/Read-Releases.ps1``."""
    version = release_version(title)
    if version is None:
        return False
    maintenance = release_maintenance(files, title)
    for t in tags or []:
        v = release_version(t)
        if v is None:
            continue
        if maintenance:
            if v[0] != version[0] or v < version or v[1] != version[1]:
                continue
            return True
        if v[0] == version[0] + 1:
            return True
        if v[0] != version[0] or v < version:
            continue
        return True
    return False


def _release_horizon(
    files: dict[str, str], cards: list[dict], tags: list[str]
) -> tuple[_Version | None, tuple[_Version, str] | None, list[tuple[_Version, str]]]:
    """(the newest release tag's version, the next release as (version, title), every
    plan): the next release is the lowest plan not passed (``release_passed``), the lowest
    plan with no tag. None where there is no plan to be next.
    Mirror: ``Select-P20NextPlan`` in ``Scripts/Read-Releases.ps1``."""
    newest = max((v for t in tags or [] if (v := release_version(t)) is not None), default=None)
    plans = _plan_titles(files, cards)
    nxt = next(((v, t) for v, t in plans if not release_passed(t, files, tags)), None)
    return newest, nxt, plans


def _carry_plan(files: dict[str, str], cards: list[dict], tags: list[str]) -> tuple[_Version, str] | None:
    """The plan a carry puts cards into: the lowest plan not passed that is ORDINARY -- a plan
    marked ``**Maintenance:** yes`` is a line of its own and takes no card another release left
    behind. None where there is no such plan, and where there is no plan at all.
    Mirror: ``Select-P20CarryPlan`` in ``Scripts/Read-Releases.ps1``."""
    _newest, nxt, plans = _release_horizon(files, cards, tags)
    if nxt is None:
        return None
    for v, t in plans:
        if not release_passed(t, files, tags) and not release_maintenance(files, t):
            return v, t
    return None


def release_states(titles: list[str], files: dict[str, str], cards: list[dict], tags: list[str]) -> dict[str, str]:
    """Each title's release state, by the Releases read's rule (docs/modules/
    solitaire-agile.md, "Releases: what shipped, read from git"), in the words of
    consts.json ``rituals.releaseStates``:

    - shipped: the title's version is a release tag's in ``tags`` (the clone's local tag names),
      whichever of ``v1.8.0`` and ``1.8.0`` each is spelled;
    - inProgress: the title is the next release -- the lowest plan not passed
      (``release_passed``; with no tag, the lowest plan);
    - planned: a plan above the next release that is not passed either.

    A title none of the three knows is left out. A plan is a release-tag title
    named by a card's release line (``cards``, every folder's) or by an
    order file (``files``, keyed ``<folder>/<name>``) that ``release_order_file``
    resolves to. ``cards`` are ``{release, state}`` rows, every folder's: a card whose
    ``state`` is ``shipped`` -- every commit of it the clone has is in a release tag
    (``card_shipped``) -- names no plan, as Releases drops it; any other state, or none,
    keeps its line.

    Mirror: ``Get-P20ReleaseStates`` in ``Scripts/Read-Releases.ps1``;
    ``Tests/fixtures/parsers/release-states.json`` holds both halves to one table."""
    in_progress, planned, shipped = rituals_release_states()
    tagged = {v for t in tags or [] if (v := release_version(t)) is not None}
    _newest, nxt, plans = _release_horizon(files, cards, tags)
    later = {v for v, t in plans if nxt is not None and v > nxt[0] and not release_passed(t, files, tags)}
    out: dict[str, str] = {}
    for title in titles or []:
        if not title or title in out:
            continue
        version = release_version(title)
        if version in tagged:
            out[title] = shipped
        elif nxt is not None and version == nxt[0]:
            out[title] = in_progress
        elif version in later:
            out[title] = planned
    return out


def card_commit_hashes(content: str) -> tuple[list[str], list[str]]:
    """(the squash bullets' hashes, every commit bullet's hash) of a card, lowercase, in
    file order: the hashes that stand for it in the Releases read. A commit bullet is
    ``regex.commitBullet`` anywhere in the card; a squash bullet is one whose text after
    the hash is `` #<n> <tokens.squashPhrase> <base>``, in any case (the CLI reads it so).
    Mirror: ``Get-P20CardSquashHashes`` and ``Get-P20CardBulletHashes`` in
    ``Scripts/Add-CommitBullet.ps1``."""
    bullet = re_commit_bullet()
    tail = re.compile(r"^\s+#[0-9]+\s+" + re.escape(token_squash_phrase()) + r"\s+\S", re.IGNORECASE)
    squash: list[str] = []
    every: list[str] = []
    for line in (content or "").replace("\r\n", "\n").split("\n"):
        m = bullet.search(line)
        if not m:
            continue
        h = m.group(1).lower()
        every.append(h)
        if tail.match(line[m.end() :]):
            squash.append(h)
    return squash, every


def card_shipped(squash: list[str], bullets: list[str], known: dict[str, str], released: set[str]) -> bool:
    """Whether a release tag holds the card: the squash bullets the clone has, else the
    other bullets it has -- ``known`` maps a hash the card names to the clone's full one,
    and a hash not in it is skipped -- and every one of those is in ``released`` (the full
    hashes the release tags reach). A card is in a release when its last commit is, so one
    held by none is none; a card whose hashes the clone has none of has not shipped.
    Mirror: ``Get-P20CardRelease`` in ``Scripts/Read-Releases.ps1`` (its tag non-empty)."""
    for group in (squash, bullets):
        here = [h for h in group if h in known]
        if here:
            return all(known[h] in released for h in here)
    return False


def release_carry_into(cards: list[dict], files: dict[str, str], plan_cards: list[dict], tags: list[str]) -> str:
    """The release a carry puts cards into, or "" where none is: the lowest ordinary plan in
    progress (``_carry_plan`` -- never a plan marked
    ``**Maintenance:** yes``), when a card in backlog/ names a passed plan (``release_passed``),
    which is what ``release_plan_carried`` carries. ``cards`` are the Space's
    open cards (``backlog_card``), ``plan_cards`` the ``{release, state}`` rows that decide
    the release in progress. ``backlog_rows`` takes it as ``into``, so the group a carry
    makes holds the cards in play that name it, as one a waiting card made does. A row
    whose release came from a wrapped GitHub milestone has no line of its own and is not
    carried, so only a card's line counts here.

    Mirror: ``Get-P20BacklogCarryInto`` in ``Scripts/Read-Backlog.ps1``."""
    newest, _nxt, _plans = _release_horizon(files, plan_cards, tags)
    nxt = _carry_plan(files, plan_cards, tags)
    if newest is None or nxt is None:
        return ""
    for c in cards:
        if c.get("folder") != folder_backlog():
            continue
        v = release_version(c.get("milestone", ""))
        if v is not None and release_passed(c.get("milestone", ""), files, tags):
            return nxt[1]
    return ""


def release_plan_carried(rows: list[dict], files: dict[str, str], cards: list[dict], tags: list[str]) -> list[dict]:
    """The Backlog's rows with the cards a release tag was cut without carried into the
    release in progress, as the Releases read carries them (docs/modules/solitaire-agile.md,
    "Releases: what shipped, read from git"; docs/hub/milestones.md, "The Backlog: the
    order as a table").

    ``rows`` are ``backlog_issues``' rows, each card open (current/ or backlog/). A row
    whose own release line names a passed plan
    (``release_passed``: a release tag of its own major at or above it, or on its own major.minor
    line for a plan marked ``**Maintenance:** yes``) is carried: its ``release`` becomes the release
    in progress (``_carry_plan``: the lowest ordinary one), its ``rank`` None (it is not in that release's order file),
    ``carried_from`` the plan it came from and ``carried_line`` that plan in the words of
    consts.json ``rituals.releaseCarried``. The card file is not touched. A row whose
    release came from a wrapped GitHub milestone (``from_milestone``) has no line of its
    own, and Releases carries by the line: it stays. With no tag, or no release in progress
    (Releases carries then under no tag, a group the Backlog does not have), every row
    stays where it was. The carried rows are a block, by the plan they came from, oldest
    first, then by file name, set after the release in progress's ranked rows -- first among its
    unranked ones -- (else where its own rows begin, else where the first of them was); the rest
    keep their order. ``cards`` are ``{release, state}`` rows, every folder's, which decide the
    release in progress as ``release_states`` reads them: a card whose commits a release tag
    holds names no plan.

    Mirror: the CARRIED step of ``Invoke-P20ReleasePlan`` in ``Scripts/Read-Releases.ps1``;
    ``Tests/fixtures/parsers/backlog-carry.json`` holds both to one table."""
    newest, _nxt, _plans = _release_horizon(files, cards, tags)
    nxt = _carry_plan(files, cards, tags)
    words = rituals_release_carried()
    carried: list[tuple[tuple[int, int, int], str, dict]] = []
    kept: list[dict] = []
    at: int | None = None
    for r in rows:
        v = release_version(r.get("release", ""))
        if (
            newest is None
            or nxt is None
            or r.get("from_milestone")
            or v is None
            or not release_passed(r.get("release", ""), files, tags)
        ):
            kept.append({**r, "carried_from": "", "carried_line": ""})
            continue
        if at is None:
            at = len(kept)
        carried.append(
            (
                v,
                r.get("file", ""),
                {
                    **r,
                    "release": nxt[1],
                    "rank": None,
                    "carried_from": r["release"],
                    "carried_line": words.replace("{tag}", r["release"]),
                },
            )
        )
    if nxt is not None:
        own = [i for i, r in enumerate(kept) if release_version(r.get("release", "")) == nxt[0]]
        ranked = [i for i in own if kept[i].get("rank") is not None and not kept[i].get("from_milestone")]
        if ranked:
            at = ranked[-1] + 1
        elif own:
            at = own[0]
    carried.sort(key=lambda c: (c[0], c[1]))
    block = [c[2] for c in carried]
    return kept if at is None else kept[:at] + block + kept[at:]


def _same_release(a: str, b: str) -> bool:
    """Whether two release titles are one group: equal ignoring case, or the same version
    (``1.9.0`` and ``v1.9.0``). Mirror: ``Test-P20SameRelease``."""
    va, vb = release_version(a), release_version(b)
    return _fold(a) == _fold(b) or (va is not None and va == vb)


def backlog_group_filter(rows: list[dict], milestone: str) -> list[dict]:
    """The rows whose group is ``milestone``, ignoring case: the group a row ends in --
    the release a carried card was carried into (``release_plan_carried``), else its
    card's own release line. Applied after the carry, so ``v1.2.0`` keeps a card carried
    into it and ``v1.1.0`` does not return it. Mirror: ``Get-P20BacklogRead``'s filter in
    ``Scripts/Read-Backlog.ps1``."""
    return [r for r in rows if _same_release(r["release"] if r.get("carried_from") else r["milestone"], milestone)]


def backlog_card(name: str, folder: str, content: str, type_names, prefixes) -> dict | None:
    """One open card as the Backlog reads it: ``{id, title, type, milestone, tags,
    created, folder, file, state, link}``, or None for a file with no id. ``title`` is the
    heading's name -- the heading whole when it names no known type -- and
    ``type`` "" for none; ``state`` is the card's derived state (``card_status``)
    and ``link`` its own ``**ADO Link:**`` address, "" for none -- what
    ``backlog_issues`` joins an issue on. Mirror: ``ConvertTo-P20BacklogCard``."""
    cid = card_id(name, prefixes)
    if not cid:
        return None
    heading = card_heading(content)
    card_type, title = _split_heading(heading, type_names) if heading else (None, "")
    return {
        "id": cid,
        "title": title,
        "type": card_type or "",
        "milestone": card_milestone(content),
        "tags": card_tags(content),
        "created": card_created(content),
        "folder": folder,
        "file": name,
        "state": card_status(content, folder),
        "link": card_ado_url(content) or "",
    }


def _age(created: str, today: str) -> int | None:
    try:
        days = (date.fromisoformat(today) - date.fromisoformat(created)).days
    except ValueError:
        return None
    return max(0, days)


def _fold(value: str, spaces: bool = False) -> str:
    v = (value or "").lower()
    return re.sub(r"\s+", "", v) if spaces else v


def backlog_rows(
    cards: list[dict],
    milestone_files: dict[str, str],
    today: str,
    milestone: str = "",
    tag: str = "",
    card_type: str = "",
    into: str = "",
    plan_cards: list[dict] | None = None,
) -> list[dict]:
    """The Backlog: the cards in ``backlog/`` as ranked rows (docs/hub/milestones.md,
    "The Backlog: the order as a table"). The one reader in this half.

    ``cards`` are the Space's open cards (``backlog_card``; current/ and backlog/).
    A milestone is a group when a card in backlog/ names it -- or when ``into`` names
    it, the release a carry puts cards into (``release_carry_into``) -- and every member of
    a group is a row in its place -- a card in play too, ``in_play`` True -- so
    the ranks read 1, 2, 3. A card in play with no milestone, or in a milestone
    with no waiting card that ``into`` does not name, is no row. ``milestone_files`` maps a file's
    ``<folder>/<name>`` in ``releases/`` or ``milestones/`` to its text, and
    ``release_order_file`` picks a title's. Milestones with a file -- at the
    title's slug, its heading the title exactly -- go first, by the file's created day (none after the
    dated), ties by title; then milestones with no file, by title; inside each,
    ``milestone_order``'s ranked ids then its unranked; then the cards with no
    milestone, oldest first, no date last, ties by id. ``rank`` is the place among
    the ranked ids (Plan -Rank's count), None when unranked; ``age`` the days since
    created, 0 for a future day, None for none. The filters AND, matched ignoring
    case (``card_type`` ignoring spaces too), and never change a rank.

    Mirror: ``Get-P20BacklogRows`` in ``Scripts/Read-Backlog.ps1``;
    ``Tests/fixtures/parsers/backlog-order.json`` holds the two to one table."""
    waiting = [c for c in cards if c.get("folder") == folder_backlog()]
    # Every open card by id: a group's rows are its members, in play or waiting.
    by_id = {c["id"]: c for c in cards}
    # A release is its VERSION: 1.9.0 and v1.9.0 are one group, titled as the Releases read
    # titles the plan (``_plan_titles``): the plan file's spelling where it has a file, else the
    # first card's by file name, ordinal -- over ``plan_cards`` (every card, archive/ included;
    # the open cards where none are given). Any other title is its own group.
    if not plan_cards:
        plan_cards = [{"release": c.get("milestone", ""), "file": c.get("file", ""), "state": ""} for c in cards]
    spelled = {v: t for v, t in _plan_titles(milestone_files, plan_cards)}

    def group_of(title: str) -> str:
        v = release_version(title)
        return title if v is None else spelled.setdefault(v, title)

    titles: list[str] = []
    for c in sorted(waiting, key=lambda c: c.get("file", "")):
        if c["milestone"]:
            t = group_of(c["milestone"])
            if t not in titles:
                titles.append(t)
    if into and group_of(into) not in titles:
        titles.append(group_of(into))
    cards = [{**c, "milestone": group_of(c["milestone"]) if c.get("milestone") else ""} for c in cards]
    by_id = {c["id"]: c for c in cards}
    waiting = [c for c in cards if c.get("folder") == folder_backlog()]

    groups = []
    for t in titles:
        found = release_order_file(milestone_files, t)
        exists = found["exists"]
        created = card_created(found["text"]) if exists else ""
        key = (0, created == "", created, t) if exists else (1, False, "", t)
        groups.append((key, t, found["text"]))
    groups.sort(key=lambda g: g[0])

    rows: list[dict] = []

    def add(c: dict, rank: int | None) -> None:
        rows.append(
            {
                "rank": rank,
                "id": c["id"],
                "title": c["title"],
                "type": c["type"],
                "milestone": c["milestone"],
                "tags": list(c["tags"]),
                "age": _age(c["created"], today) if c["created"] else None,
                "created": c["created"],
                "file": c.get("file", ""),
                "in_play": c.get("folder") != folder_backlog(),
            }
        )

    for _, t, text in groups:
        order = milestone_order(text, t, cards)
        for i, cid in enumerate(order["ranked"]):
            if cid in by_id:
                add(by_id[cid], i + 1)
        for cid in order["unranked"]:
            if cid in by_id:
                add(by_id[cid], None)
    loose = [c for c in waiting if not c["milestone"]]
    for c in sorted(loose, key=lambda c: (c["created"] == "", c["created"], c["id"])):
        add(c, None)

    if milestone:
        rows = [r for r in rows if _same_release(r["milestone"], milestone)]
    if tag:
        rows = [r for r in rows if any(_fold(t) == _fold(tag) for t in r["tags"])]
    if card_type:
        rows = [r for r in rows if r["type"] and _fold(r["type"], True) == _fold(card_type, True)]
    return rows


def release_github_milestones(text: str) -> list[str]:
    """The GitHub milestones an order file wraps: the value of every
    ``**GitHub milestone:** <title>`` line, in file order, each trimmed and each
    title once; a parenthesised placeholder and an empty line name nothing.
    Mirror: ``Get-P20ReleaseGitHubMilestones`` in ``Scripts/Get-MilestoneOrder.ps1``."""
    titles: list[str] = []
    pattern = r"(?m)^" + re.escape(stamp_github_milestone()) + r"[ \t]*([^\r\n]*?)[ \t]*\r?$"
    for m in re.finditer(pattern, text or ""):
        value = m.group(1)
        if not value or value.startswith("("):
            continue
        if value not in titles:
            titles.append(value)
    return titles


def backlog_wraps(files: dict[str, str]) -> dict[str, str]:
    """GitHub milestone title -> the release whose order file wraps it (the file's
    ``# `` heading). ``files`` is keyed ``<folder>/<name>`` as ``backlog_rows``
    takes them; read ``releases/`` before the older ``milestones/``, each by name
    (ordinal), and a milestone two files wrap is the first's. A file with no
    heading wraps nothing. Mirror: ``Get-P20BacklogWraps``."""
    wraps: dict[str, str] = {}
    picked: set = set()
    for k in release_file_keys(files):
        release = milestone_file_title(files[k])
        if not release:
            continue
        # A release tag is its version: of the files for one version only the one
        # ``release_plan_file`` picks (first in ``release_file_keys`` order, at its own slug)
        # wraps, and the release it names is the plan's shown title, that file's heading.
        v = release_version(release)
        if v is not None:
            if v in picked or release_order_file(files, release)["key"] != k:
                continue
            picked.add(v)
        for title in release_github_milestones(files[k]):
            wraps.setdefault(title, release)
    return wraps


def _issue_key(url: str) -> str:
    return (url or "").strip().rstrip("/").lower()


def _issue_day(issue: dict) -> str:
    m = _DAY.match(str(issue.get("createdAt") or ""))
    return m.group(0) if m else ""


def configured_label(tags: list[str], wanted, formerly: dict | None = None) -> str:
    """The first of an issue's labels that names one of ``wanted``, ignoring case
    (GitHub's label names are), answered as the configured name -- ``P2`` is
    ``p2``. ``formerly`` maps a configured name to its earlier spelling (the triage
    row's ``formerly``): a label in the earlier spelling is answered as the
    configured name too, ``sev2`` as ``p2``. "" for none. The CLI's
    ``Get-P20TriageLabel`` is the same rule; ``Tests/fixtures/rituals/severity-names.json``
    holds the two to one table."""
    by_lower = {str(w).lower(): str(w) for w in wanted}
    for new, old in (formerly or {}).items():
        # The map's names are compared ignoring case, and answered as the configured spelling.
        configured = by_lower.get(str(new).lower())
        if configured:
            by_lower.setdefault(str(old).lower(), configured)
    return next((by_lower[t.lower()] for t in tags if t.lower() in by_lower), "")


def backlog_issues(
    rows: list[dict],
    cards: list[dict],
    issues: list[dict],
    files: dict[str, str],
    severities: list[str],
    milestone: str = "",
    tag: str = "",
    card_type: str = "",
    formerly: dict | None = None,
) -> dict:
    """The Backlog's tracker half (docs/hub/milestones.md, "The Backlog: the order
    as a table"): ``backlog_rows``' rows joined to the Space's open issues, and the
    open issues no card holds. Pure; ``{"rows": [...], "issues": [...]}``.

    A card holds an issue when its own link (``backlog_card``'s ``link``) is the
    issue's address, ignoring case and a trailing slash. Each row gains ``number``
    and ``url`` (its issue's, else None and ""), ``severity`` (the issue's first
    label in ``severities`` or its earlier spelling in ``formerly``, answered as the
    configured name, "" for none), ``opened`` (the day the issue was opened,
    else the card's created day), ``state`` (the card's) and its ``release``: the
    card's own line (``milestone``), else the release whose order file wraps the
    issue's GitHub milestone (``backlog_wraps``), else "" -- ``from_milestone``
    True when the wrap placed it. Each open issue with no card is
    ``{number, title, url, severity, opened, milestone, release, from_milestone}``,
    ``milestone`` its GitHub milestone and ``release`` the wrap's, newest first
    (opened, then number, descending). The filters are ``backlog_rows``': an issue
    with no card has no tags and no type, so a ``tag`` or ``card_type`` filter
    keeps none, and ``milestone`` matches its release ignoring case.

    Mirror: ``Get-P20BacklogIssues`` in ``Scripts/Read-Backlog.ps1``;
    ``Tests/fixtures/parsers/backlog-issues.json`` holds the two to one table."""
    wraps = backlog_wraps(files)
    open_issues = [i for i in issues or [] if str(i.get("state", "OPEN")).upper() == "OPEN"]
    by_url = {_issue_key(i.get("url", "")): i for i in open_issues if i.get("url")}
    by_id = {c["id"]: c for c in cards or []}
    held = {_issue_key(c.get("link", "")) for c in cards or [] if c.get("link")}

    def severity(issue: dict) -> str:
        labels = [lab.get("name", "") if isinstance(lab, dict) else str(lab) for lab in issue.get("labels") or []]
        return configured_label(labels, severities or [], formerly)

    def gh_milestone(issue: dict) -> str:
        m = issue.get("milestone")
        return str(m.get("title") or "") if isinstance(m, dict) else str(m or "")

    out_rows = []
    for r in rows:
        card = by_id.get(r["id"], {})
        issue = by_url.get(_issue_key(card.get("link", ""))) if card.get("link") else None
        release, wrapped = r["milestone"], False
        if not release and issue:
            release = wraps.get(gh_milestone(issue), "")
            wrapped = bool(release)
        out_rows.append(
            {
                **r,
                "number": int(issue["number"]) if issue else None,
                "url": str(issue.get("url") or "") if issue else "",
                "severity": severity(issue) if issue else "",
                "opened": (_issue_day(issue) if issue else "") or r.get("created", ""),
                "state": card.get("state", ""),
                "release": release,
                "from_milestone": wrapped,
            }
        )

    out_issues = []
    if not tag and not card_type:
        for i in open_issues:
            if _issue_key(i.get("url", "")) in held:
                continue
            title = gh_milestone(i)
            release = wraps.get(title, "")
            if milestone and not _same_release(release, milestone):
                continue
            out_issues.append(
                {
                    "number": int(i.get("number", 0)),
                    "title": str(i.get("title") or ""),
                    "url": str(i.get("url") or ""),
                    "severity": severity(i),
                    "opened": _issue_day(i),
                    "milestone": title,
                    "release": release,
                    "from_milestone": bool(release),
                }
            )
    out_issues.sort(key=lambda i: (i["opened"], i["number"]), reverse=True)
    return {"rows": out_rows, "issues": out_issues}


def _parse_status_metadata(content: str, type_names=_DEFAULT_TYPE_NAMES, folder: str = "") -> dict:
    """Extract the file-content-derived fields of PromptInfo.

    Returns a dict with keys: title, type, name, linked, tracker, billable, assigned, assigned_seat, agent,
    from_record, sprint, milestone, tags, progress, checked, total, ado_url, pr_url, previous_round, design,
    commits, status -- the content half of the Card model (docs/hub/cards.md, "The model, as the agent serves it").
    ``id`` comes from the FILENAME (``card_id``), so the caller adds it. Fields that need filesystem access (file
    name, modified date) are filled in by the caller.
    """
    title = card_heading(content)
    card_type, name = _split_heading(title, type_names) if title else (None, "")
    if len(title) > 60:
        title = title[:57] + "..."

    checked = len(re.findall(r"(?m)^\s*-\s*\[x\]", content))
    total = len(re.findall(r"(?m)^\s*-\s*\[[x ]\]", content))
    progress = f"{checked}/{total}" if total > 0 else "--"

    ado_url = card_ado_url(content)

    pr_url = None
    # The TOKEN is the contract (consts.json); capturing what follows it is this
    # half's business, so the pattern is built from the token rather than
    # retyping it.
    m = re.search(r"(?m)^" + re.escape(token_pr_url()) + r"\s*(https://\S+)", content)
    if m:
        pr_url = m.group(1).strip()

    # The card came back after archive: the line under `> Template:` names its
    # latest earlier round, relative to the card's own folder (docs/hub/cards.md).
    # The CLI's reader is Get-P20PreviousRoundPath; one fixture holds the two.
    previous_round = None
    m = re.search(r"(?m)^" + re.escape(token_previous_round()) + r"[ \t]*(\S[^\r\n]*?)[ \t]*\r?$", content)
    if m:
        previous_round = m.group(1)

    sprint = "--"
    m = re.search(r"(?m)^\*\*Sprint:\*\*\s*(.+)", content)
    if m:
        segments = re.split(r"[/\\]", m.group(1).strip())
        sprint = segments[-1].strip()
        if len(sprint) > 20:
            sprint = sprint[:18] + ".."

    # How many commit bullets the RECORD carries -- the git token only, not a
    # person's **Started:** line. A card In Progress by a Started line has none,
    # and the web's action model reads this to decide whether Create PR has
    # anything to open a pull request from (web/src/modules/ado/cardActions.ts).
    commits = len(re_commit_bullet().findall(content))
    # The state: the folder first (backlog/, archive/), then Code Review over In
    # Progress over Active -- card_status, the one rule, every pattern and name
    # from consts.json. The PR URL LINE is the gate, not a review heading (the
    # CLI's rule, word for word: "the URL's presence is the gate, not the presence
    # of reviewer comments"), and every lane has two writers: git's token or a
    # person's **Review:** / **Started:** line.
    prompt_status = card_status(content, folder)

    return {
        "title": title,
        "type": card_type,
        "name": name,
        # A card with a link is an "ADO card". That is the whole difference.
        "linked": ado_url is not None,
        # WHOSE ledger stands behind the card: the tracker rule run over
        # the card's OWN link, never the Space's address -- so a card stays
        # honest when Spaces mingle. "none" exactly when not linked.
        "tracker": tracker(ado_url),
        # No line means billable: the whole existing corpus needs no migration.
        "billable": card_billable(content),
        # Who takes it: the **Assigned:** line's value (me, or a size), "" for nobody.
        "assigned": card_assigned(content),
        # The seat of the org chart the Assigned line names (Route -Seat), "" for none.
        "assigned_seat": card_assigned_seat(content),
        # Who did the work, when an agent did: the **Agent:** line's model id, "" for none.
        "agent": card_agent(content),
        # The meeting record an agenda line came from: the **From:** line's
        # record stem, None when the card names none (NewPrompt -From writes it).
        "from_record": card_from_record(content),
        "sprint": sprint,
        # The two planning lines read WHOLE (docs/hub/cards.md, "Milestone and
        # sprint: two lines"): the milestone by the one rule (its own line, else
        # an old card's sprint line), and the tags. The board's filters read them.
        "milestone": card_milestone(content),
        "tags": card_tags(content),
        "progress": progress,
        "checked": checked,
        "total": total,
        "ado_url": ado_url,
        "pr_url": pr_url,
        "previous_round": previous_round,
        # The design the card was worked against (toolkit card 4.6): the line as
        # written, or None. Resolving its id to a design is the route's business.
        "design": card_design(content),
        "commits": commits,
        "status": prompt_status,
    }


def _heading_value(lines: list[str], heading: str) -> str | None:
    """The first line of VALUE under a ``## Heading``, or None.

    Not the first non-empty line: the section ends at the next ``##``, and two
    kinds of line inside it are not values. The writer puts ``---`` between
    groups of headings and writes every heading even when it is empty, so a
    training with no provider used to read its provider as ``---``; and a file
    made by hand from ``templates/Training.template.md`` keeps the template's
    ``<!-- ... -->`` hints, which used to be read as its title, date and status.
    docs/hub/growth.md promises that a template-made file reads the same as a
    generated one, and this is where that promise is kept.
    """
    needle = heading.lower()
    found = False
    in_comment = False
    for line in lines:
        stripped = line.strip()
        if not found:
            if stripped.lower().startswith("## ") and stripped[3:].strip().lower() == needle:
                found = True
            continue
        if in_comment:
            if "-->" in stripped:
                in_comment = False
            continue
        if stripped.startswith("##"):
            return None  # the next heading -- the section was empty
        if not stripped or stripped == "---":
            continue
        if stripped.startswith("<!--"):
            if "-->" not in stripped:
                in_comment = True
            continue
        return stripped
    return None
