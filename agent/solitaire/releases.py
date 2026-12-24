"""GET /api/ritual/releases -- which release each card shipped in (Team Agile).

A release is a tag on main, and what shipped in it is derived from git each
time, never stored (docs/modules/solitaire-agile.md, "Releases: what shipped,
read from git"). The answer is two lists: each release tag, newest first, with
the cards it shipped, its GitHub Release and its changelog entry count, and
each card of the Space with its shipped-in and the line a card's page shows
("Shipped in v1.7.0", "Not in a release yet", "Commits not in this clone",
"No commit") -- and ``next``, the release in progress after the newest tag,
which the Releases tab opens on: named for its plan's tag where a plan is
titled with one, with the plan's cards in order and their states, the cards
a cut tag did not contain carried in first, and the version it suggests from
the changelog.d/ entries waiting to fold. The read is a timeline: a shipped
release also carries its notes (its CHANGELOG.md section at its tag), its cards
by what was planned for it -- planned and shipped, planned and carried forward,
shipped without being planned -- the GitHub milestones reached in its window, and its
checkpoints, the pre-release tags inside it, each with the cards first shipped
at it that it shipped; a checkpoint vX.Y.Z-rc.N goes in X.Y.Z's box -- its release,
else its plan (the next release or a later one), else the lowest release above
it, else the release in progress; and ``later`` lists every plan after the next
release. A plan that wraps GitHub milestones
(its order file's ``**GitHub milestone:**`` lines) carries their issues in the
same list and each milestone's progress -- the verb reads the tracker for
them, and this passes them through.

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
# Its switch for a read that keeps only the cards: no tracker read behind it.
RELEASES_CARDS_ONLY = "-CardsOnly"


class ReleaseCardRef(BaseModel):
    id: str = ""
    file: str = ""
    folder: str = ""  # current or archive: a card is its folder and its file
    title: str = ""


class ReleaseNoteGroup(BaseModel):
    """Changelog entries of one kind, under the heading the fold uses: the release in
    progress's waiting entries, or a shipped release's own, from its CHANGELOG.md
    section at its tag."""

    kind: str = ""  # added, changed, removed, fixed; a heading written by hand, lowercased; other
    heading: str = ""  # "Added", "Changed", "Removed", "Fixed", a hand-written heading, or "Other"
    entries: list[str] = []


class ReleaseCheckpoint(BaseModel):
    """A checkpoint: a pre-release tag (v1.7.0-rc.1) inside a release, never a release
    of its own, with the cards first shipped at it -- the shipped rule run with the
    checkpoints as boundaries too. The rule is the CLI's (Invoke-P20Checkpoints)."""

    tag: str = ""
    date: str = ""
    cards: list[ReleaseCardRef] = []


class ReleasePlanSource(BaseModel):
    """One source chip on a plan row: kind milestone or release, the chip's text
    ("Sprint 4", "release line", "release line v1.3.0") and its accessible name
    ("GitHub milestone: Sprint 4", "Release line: v1.3.0"), each the verb's words."""

    kind: str = ""
    text: str = ""
    name: str = ""


class ReleasePlanCard(BaseModel):
    """A card of the release in progress's plan, in its order: the carried first."""

    id: str = ""
    file: str = ""
    folder: str = ""  # current, backlog or archive
    title: str = ""
    status: str = ""  # the one state rule's word: Backlog, Active, In Progress, Code Review, Done
    shippedIn: str | None = None  # the release it shipped in, when it did
    shippedLine: str = ""  # "Shipped in v1.10.0", the verb's words; "" when it has not shipped
    carriedFrom: str | None = None  # the plan whose tag was cut without it; None: planned here
    carriedLine: str = ""  # "Carried from v1.10.0", the verb's words; "" when not carried
    # A plan that wraps GitHub milestones lists their issues in the same list: kind is
    # "issue" for an issue no card is joined to (status then "Open" or "Closed"), "card"
    # otherwise. issue and url are the GitHub issue's, where the row has one.
    kind: str = "card"
    issue: int | None = None
    url: str = ""
    # The row's source chips, the verb's words: none on a card the plan holds by its
    # release line alone; the milestone's title on a milestone's row; that and a
    # release line chip on a card joined to a milestone's issue.
    sources: list[ReleasePlanSource] = []
    # An issue row's state on the tracker, "open" or "closed", for a reader to compare
    # on; status keeps the verb's word. None on a card's row.
    state: str | None = None


class ReleasePlanMilestone(BaseModel):
    """A GitHub milestone the plan wraps (its order file's **GitHub milestone:** line),
    with its own progress from its issues; found false where the repository has no
    milestone of that title, and the line then says so."""

    title: str = ""
    found: bool = False
    number: int | None = None
    url: str = ""  # the milestone's page on GitHub; "" when not found
    done: int = 0  # its closed issues
    total: int = 0
    reached: bool = False  # every issue closed, and at least one
    line: str = ""  # "2 of 4 issues closed", or why there is no count


class ReleaseReachedMilestone(ReleasePlanMilestone):
    """A GitHub milestone a shipped release reached: every issue closed, and at least
    one, its last issue closed in the release's window -- after the release tag before
    it in time was cut, and by its own. The rule is the CLI's (Select-P20ReachedMilestones)."""

    reachedAt: str | None = None  # when its last issue closed, ISO 8601 UTC
    reachedLine: str = ""  # "reached <yyyy-MM-dd>", the verb's words


class ReleaseTag(BaseModel):
    tag: str
    date: str = ""
    cards: list[ReleaseCardRef] = []
    url: str = ""  # the tag's GitHub Release
    entries: int | None = None  # its section of CHANGELOG.md at the tag; None when there is none
    entriesLine: str = ""  # "3 changelog entries", or why there is no count
    notes: list[ReleaseNoteGroup] = []  # its CHANGELOG.md section at the tag, grouped by kind; none without one
    checkpoints: list[ReleaseCheckpoint] = []  # its -rc tags since the release before it, oldest first
    # Its cards by what was planned for it, the CLI's rule (Invoke-P20ShippedGroups):
    # planned and shipped, planned and carried forward, shipped without being planned.
    # plannedShipped and carried are None where no card was planned for it, when
    # unplanned is every card it shipped, the one flat list; all three None from a verb
    # that predates the groups -- never an empty list standing in for one.
    plannedShipped: list[ReleasePlanCard] | None = None
    carried: list[ReleasePlanCard] | None = None
    unplanned: list[ReleasePlanCard] | None = None
    plannedLine: str = ""  # why the planned groups are empty where cards were planned; "" otherwise
    theme: str = ""  # its plan's theme, from the order file titled with its tag; "" with none
    # The GitHub milestones reached in its window (Select-P20ReachedMilestones): None
    # from a verb that predates them, or a read that asked only for the cards (-CardsOnly).
    milestones: list[ReleaseReachedMilestone] | None = None
    milestonesLine: str = ""  # "... were not read." where the tracker did not answer
    milestonesWhy: str = ""  # gh's own words for why, said on a line of their own


class ReleaseSuggestion(BaseModel):
    """The version the release in progress suggests: the newest release tag bumped
    by the largest kind waiting in changelog.d/ -- removed major, added minor,
    changed or fixed patch. The rule is the CLI's (Get-P20SuggestedVersion); this
    passes it through. A suggestion only: nothing tags, folds or publishes."""

    version: str | None = None  # "v1.3.0"; None with no suggestion
    bump: str | None = None  # major, minor or patch; None with no suggestion
    counts: dict[str, int] | None = None  # the waiting entries by kind; None when they were not counted
    # "Suggested version: v1.3.0 (minor, from 2 added entries)", or why there is none;
    # "" where the read's own line already says why (no changelog.d/, a failed read).
    line: str = ""


class ReleaseNext(BaseModel):
    """The release in progress: after the newest tag, to the tip of the clone's
    local default branch (the whole branch with no tag). A count that could not
    be read is None with its sentence, never 0. Every line is the verb's. Its
    plan -- the order file titled with the next release's tag -- names it, and
    lists its cards with the ones a cut tag did not contain carried in first."""

    label: str = ""  # the plan's tag, else "Unreleased": it has no tag yet
    tag: str | None = None  # the next release's tag, from its plan; None with no plan
    theme: str = ""  # the plan's Theme line; "" when unset
    planFile: str = ""  # the plan's order file, e.g. releases/v1-11-0.md; "" with none
    planLine: str = ""  # why there are no planned cards (no plan, or no card names it); "" otherwise
    cards: list[ReleasePlanCard] = []
    done: int = 0  # the cards whose state is Done
    total: int = 0
    progressLine: str = ""  # "1 of 4 cards done"; "" with no cards
    milestones: list[ReleasePlanMilestone] = []  # the GitHub milestones the plan wraps
    milestonesLine: str = ""  # that the tracker was not read, ending at its full stop; "" when it was, or was not asked
    milestonesWhy: str = ""  # why not, gh's own words, said on a line of their own
    since: str | None = None  # the newest release tag, None with no tag
    branch: str | None = None  # the default branch read (origin/HEAD's, else main, else master); None: none here
    behind: bool = False  # the newest tag is not on the branch yet (fetched, not pulled): nothing counted
    commits: int | None = None
    commitsLine: str = ""  # "12 commits since v1.10.0", or why there is no count
    entries: int | None = None  # the entries waiting in changelog.d/ on main
    entriesLine: str = ""
    notes: list[ReleaseNoteGroup] = []  # the notes so far: the waiting entries, grouped by kind
    checkpoints: list[ReleaseCheckpoint] = []  # its own -rc tags, and those above every release and plan, oldest first
    suggested: ReleaseSuggestion | None = None  # the version it suggests; None from a verb that predates it
    url: str = ""  # the compare view from the last tag to the branch, else the branch's commits
    closing: str = ""  # "From v1.10.0 to the tip of main. The tag moves this release to Shipped."


class ReleaseLaterPlan(BaseModel):
    """A plan after the next release, in version order: its cards and the GitHub
    milestones it wraps, read by the next release's own rule, with nothing carried in
    -- and no notes, no suggested version and no dates, for nothing of it is tagged
    as a release; an -rc tag of its own version is one of its checkpoints."""

    tag: str = ""  # the plan's tag
    theme: str = ""
    planFile: str = ""
    planLine: str = ""  # "No card names v2.0.0 yet."; "" with cards
    cards: list[ReleasePlanCard] = []
    done: int = 0
    total: int = 0
    progressLine: str = ""
    milestones: list[ReleasePlanMilestone] = []
    milestonesLine: str = ""
    milestonesWhy: str = ""
    checkpoints: list[ReleaseCheckpoint] = []  # its own -rc tags (vX.Y.Z-rc.N for its X.Y.Z), oldest first


class ReleaseCard(BaseModel):
    id: str = ""
    file: str = ""
    title: str = ""
    folder: str = ""  # current or archive
    state: str = ""  # shipped, unreleased, notInClone or noCommit
    shippedIn: str | None = None
    # The other releases that first hold a commit of the card its release does not (a fix and its
    # backport), in cut order; empty when there are none. The CLI's rule (Get-P20CardAlsoIn).
    alsoIn: list[str] = []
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
    releasesReason: str = ""  # a release whose commits could not be read, read by its tag name alone; "" when none
    next: ReleaseNext | None = None  # the release in progress; None where the read could not happen
    later: list[ReleaseLaterPlan] = []  # the plans after the next release, in version order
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


def read_releases(space: str = "", cards_only: bool = False) -> dict:
    """``Releases -AsJson`` through the bridge's runner, parsed. Blocking:
    PowerShell runs here. Any failure of the verb is 502. ``cards_only`` passes
    ``-CardsOnly``: the verb asks the tracker nothing, for a read that keeps only
    the cards (a card page's "Shipped in" line)."""
    function = bridge.command_map().get(RELEASES_COMMAND)
    if not function:
        raise HTTPException(status_code=503, detail=f"'{RELEASES_COMMAND}' is not in this CLI's command table.")
    params = ["-AsJson"]
    if cards_only:
        params.append(RELEASES_CARDS_ONLY)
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
    # A card's line is git's alone: the verb is not asked to read the tracker for it.
    data = await asyncio.to_thread(read_releases, space, bool(card))
    # A missing part (ok false) is its sentence, 200, with or without a card.
    if card and data.get("ok"):
        # Filtered here, not by the verb's -Card, until the bridge can tell a stated refusal from a failure.
        named = cards_named(data.get("cards") or [], card)
        if not named:
            where = data.get("space") or "this Space"
            raise HTTPException(status_code=404, detail=f"No card {card} in {where}'s current/ or archive/.")
        data = {**data, "cards": named}
    return data
