"""The agent's reader for ``consts.json`` -- the package's contract file.

``consts.json`` at the package root holds the literals that cross a half
boundary: a string or pattern the CLI, the agent and the web UI must agree on to
the character. It is JSON because it is the one format all three read with no
new dependency -- ``ConvertFrom-Json`` on the PowerShell 5.1 floor,
``json.load`` here, a build-time ``import`` in Vite.

Read it through the accessors below rather than reaching into the dict, so a
misspelled key is an ``AttributeError`` at the call site instead of a silent
``None`` that compiles to a regex matching nothing.

A missing or malformed file raises. It is not configuration with a sensible
default -- it is the contract the three halves agree on, and guessing at it is
how two halves quietly stop agreeing. ``config.py`` keeps its own job: orgs,
commands and ``workItemTypes`` are CONFIGURATION, which a team may change; these
are the CONTRACT, which nobody may change alone.
"""

import functools
import json
import re
from pathlib import Path

# agent/core/consts.py -> agent/core -> agent -> package root
CONSTS_PATH = Path(__file__).resolve().parents[2] / "consts.json"


@functools.lru_cache(maxsize=1)
def consts() -> dict:
    """The parsed contract file. Cached for the process."""
    return json.loads(CONSTS_PATH.read_text(encoding="utf-8-sig"))


# -- The values, named ------------------------------------------------------
# One accessor per key the agent actually uses. A key nothing here reads is
# still in the file for the other halves; adding an accessor is how this half
# starts depending on it.


def version() -> str:
    """The product's version: the one string Env, /api/env and the System page say."""
    return consts()["version"]


def repository_url() -> str:
    """The package's own repository, as an address -- what a Space's repository is
    compared with when the package has no git origin to read."""
    return consts()["repository"]["url"]


def stamp_closed() -> str:
    return consts()["stamps"]["closed"]


def stamp_created() -> str:
    return consts()["stamps"]["created"]


def token_pr_url() -> str:
    return consts()["tokens"]["prUrl"]


def token_pr_review_heading() -> str:
    return consts()["tokens"]["prReviewHeading"]


def token_previous_round() -> str:
    return consts()["tokens"]["previousRound"]


def token_posted() -> str:
    """The line under a thread's Reply: that ReplyPR fills with the day it posted."""
    return consts()["tokens"]["posted"]


def token_published_label() -> str:
    """The label of a review comment's published-date line."""
    return consts()["tokens"]["publishedLabel"]


def token_squash_phrase() -> str:
    """The words between the pull request's number and the base branch in the bullet Land writes."""
    return consts()["tokens"]["squashPhrase"]


def status_backlog() -> str:
    """``Backlog`` -- a card in ``backlog/``: planned, not in play (a folder state)."""
    return consts()["status"]["backlog"]


def status_active() -> str:
    return consts()["status"]["active"]


def status_in_progress() -> str:
    return consts()["status"]["inProgress"]


def status_code_review() -> str:
    return consts()["status"]["codeReview"]


def status_done() -> str:
    return consts()["status"]["done"]


def folder_current() -> str:
    return consts()["folders"]["current"]


def folder_archive() -> str:
    return consts()["folders"]["archive"]


def folder_backlog() -> str:
    """A Space's third card folder: cards planned, not yet in play."""
    return consts()["folders"]["backlog"]


def folder_assets() -> str:
    """The Space's folder for what a card keeps that is not text -- its cover."""
    return consts()["folders"]["assets"]


def folder_releases() -> str:
    """The Space's folder for a release's order: one file per release, where Plan
    creates a new one (docs/hub/milestones.md)."""
    return consts()["folders"]["releases"]


def folder_milestones() -> str:
    """The older name of the Space's folder of release orders, read forever and
    never migrated (docs/hub/milestones.md)."""
    return consts()["folders"]["milestones"]


def release_folders() -> list[str]:
    """The folders a Space's release orders are read from, the first that holds a
    title's file winning: ``releases/``, then the older ``milestones/``. Mirror:
    ``Get-P20ReleaseFolderNames``."""
    return [folder_releases(), folder_milestones()]


def stamp_cover() -> str:
    """``**Cover:**`` -- a card's picture, ``../assets/<card key>/<file>``."""
    return consts()["stamps"]["cover"]


def stamp_before() -> str:
    """``**Before:**`` -- the other half of a before/after proof."""
    return consts()["stamps"]["before"]


def cover_extensions() -> tuple[str, ...]:
    """The image types a cover may be, lowercase, no dot."""
    return tuple(consts()["assets"]["coverExtensions"])


def cover_max_bytes() -> int:
    """The largest image ``Cover`` copies."""
    return int(consts()["assets"]["coverMaxBytes"])


def review_file_name() -> str:
    return consts()["reviews"]["fileName"]


def review_slug_separator() -> str:
    return consts()["reviews"]["slugSetSeparator"]


def space_scoped_features() -> tuple[str, ...]:
    """The feature flags an ORG may set (``spaces[].features``); every other flag
    is the engineer's. The CLI's ``SpaceScopedFeatures`` reads the same list."""
    return tuple(consts()["features"]["spaceScoped"])


# -- The patterns, compiled once --------------------------------------------
# They travel as strings so all three halves can hold the same one; each half
# compiles its own. ``(?m)`` is inside the pattern rather than passed as a flag
# for the same reason -- .NET and Python both read it, JS does not take a
# leading inline flag, so the web's consts.ts strips it where it needs to.


@functools.cache
def pattern(group: str, key: str) -> re.Pattern:
    return re.compile(consts()[group][key])


def re_pr_url_line() -> re.Pattern:
    return pattern("regex", "prUrlLine")


def re_pr_review_heading() -> re.Pattern:
    return pattern("regex", "prReviewHeading")


def re_commit_bullet() -> re.Pattern:
    return pattern("regex", "commitBullet")


def re_started_line() -> re.Pattern:
    """``**Started:**`` -- a person's In Progress, for a card with nothing checked in."""
    return pattern("regex", "startedLine")


def re_review_line() -> re.Pattern:
    """``**Review:**`` -- a person's Code Review, for a card with no pull request."""
    return pattern("regex", "reviewLine")


def re_session_name() -> re.Pattern:
    """A meeting record's filename: ``[<series>-]YYYY-MM-DD.md``. Group 1 is the
    series (None for the default, the 1:1), group 2 the date."""
    return pattern("regex", "sessionName")


def stamp_started() -> str:
    return consts()["stamps"]["started"]


def stamp_review() -> str:
    return consts()["stamps"]["review"]


def stamp_billable() -> str:
    """``**Billable:**`` -- the line that takes a card off a timesheet when it says no."""
    return consts()["stamps"]["billable"]


def stamp_assigned() -> str:
    """``**Assigned:**`` -- who takes a card with no issue behind it: ``me``, or a size."""
    return consts()["stamps"]["assigned"]


def stamp_from() -> str:
    """``**From:**`` -- the meeting record an agenda line came from, by its file
    stem (``<series>-YYYY-MM-DD``, or the bare date for the 1:1). NewPrompt -From writes it."""
    return consts()["stamps"]["from"]


def stamp_release() -> str:
    """``**Release:**`` -- the release a card is planned into. Plan -Milestone writes it
    on a card that carries no release line yet."""
    return consts()["stamps"]["release"]


def stamp_milestone() -> str:
    """``**Milestone:**`` -- the release line's older name, read forever when a card
    has no ``**Release:**`` line, and edited in place by Plan (docs/hub/cards.md)."""
    return consts()["stamps"]["milestone"]


def stamp_github_milestone() -> str:
    """``**GitHub milestone:**`` -- an order file's line naming a GitHub milestone the
    release wraps, one line per milestone. Read by the Backlog's release rule
    (``backlog_issues``) and by the CLI's Releases."""
    return consts()["stamps"]["githubMilestone"]


def stamp_maintenance() -> str:
    """``**Maintenance:**`` -- a release plan file's line marking it a maintenance plan
    (``yes``, ignoring case): judged within its own major.minor line only, where an
    ordinary plan is judged within its major. Written by hand; read by Releases and the
    Backlog's carry in both halves."""
    return consts()["stamps"]["maintenance"]


def stamp_sprint() -> str:
    """``**Sprint:**`` -- the sprint a card is in, and for a card with no milestone line (every
    card written before the two were separate) its milestone too. Plan -Sprint writes it."""
    return consts()["stamps"]["sprint"]


def stamp_agent() -> str:
    """``**Agent:**`` -- who did the work on a card an agent worked: its model id, beside
    the ``**Assigned:**`` line. A card a person worked alone has no such line."""
    return consts()["stamps"]["agent"]


def token_tags() -> str:
    """``Tags:`` -- the card's tags line under ``## Work Item Info``. Tag writes it."""
    return consts()["tokens"]["tags"]


def card_backup_suffixes() -> tuple[str, ...]:
    """The endings that mark a backup copy of a card file (``cardFiles.backupSuffixes``):
    ``~`` and the extensions a merge tool or an editor leaves beside the original. Lower
    case; a name is matched ignoring case."""
    return tuple(s.lower() for s in consts()["cardFiles"]["backupSuffixes"])


def card_kinds() -> tuple[str, ...]:
    """The kinds a card file may be (``cardFiles.kinds``): a name must end, ignoring case, in
    one of them. Lower case."""
    return tuple(s.lower() for s in consts()["cardFiles"]["kinds"])


def card_primary_kind() -> str:
    """The kind a verb writes when it creates a card (``cardFiles.primaryKind``)."""
    return consts()["cardFiles"]["primaryKind"]


def card_not_suffixes() -> tuple[str, ...]:
    """The endings of a file that is a note about a card, never a card
    (``cardFiles.notSuffixes``). Lower case."""
    return tuple(s.lower() for s in consts()["cardFiles"]["notSuffixes"])


def card_id_shape() -> str:
    """The shape of a card's id, WITHOUT anchors: a work item number, or the
    four-character id of a card with no work item. A string, not a pattern --
    the caller composes ``^(prefix)?(<shape>)-`` around it, exactly as
    ``Scripts/Resolve-CardName.ps1`` does."""
    return consts()["regex"]["cardId"]


def re_closed_stamp_date() -> re.Pattern:
    """``**Closed:** yyyy-mm-dd`` -- the stamp plus the date the engagement summary reads.

    Built from the stamp rather than retyped: the date shape belongs to this
    half (nothing else parses it), the stamp does not.
    """
    return re.compile(r"(?m)^" + re.escape(stamp_closed()) + r"[^\S\r\n]*([0-9]{4}-[0-9]{2}-[0-9]{2})")


def env_teams_webhook_prefix() -> str:
    """The front of every ``TEAMS_WEBHOOK_<RECIPIENT>`` variable."""
    return consts()["env"]["teamsWebhookPrefix"]


def webhook_recipient_types() -> tuple[str, ...]:
    """The recipient types that post through their webhook: a Teams channel and a
    Teams chat, sent the same way. The CLI's gate 2 checks the same list."""
    return tuple(consts()["communication"]["webhookRecipientTypes"])


def deferred_recipient_types() -> tuple[str, ...]:
    """The recipient types config may name that never post (``person``: a direct
    message, not built)."""
    return tuple(consts()["communication"]["deferredRecipientTypes"])


def pr_role_author() -> str:
    """The role of a pull request the signed-in engineer opened, as ``GET /api/prs`` carries it."""
    return consts()["prRoles"]["author"]


def pr_role_reviewer() -> str:
    """The role of a pull request the signed-in engineer was asked to review."""
    return consts()["prRoles"]["reviewer"]


def env_test_run_marker() -> str:
    """Set by every test runner; while it is set, nothing posts to a real webhook."""
    return consts()["env"]["testRunMarker"]


def agent_bind_host() -> str:
    """The interface the agent listens on: the loopback, never a wildcard."""
    return consts()["agent"]["bindHost"]


def env_active_space() -> str:
    """Names a Space slug that stands in for config.local.json's ``activeSpace``."""
    return consts()["env"]["activeSpace"]


def env_features() -> str:
    """Holds a JSON object that stands in for config.local.json's top-level ``features``."""
    return consts()["env"]["features"]


def env_agent_cache_dir() -> str:
    """Moves the agent's on-disk cache off the user cache folder (the test runners' scratch)."""
    return consts()["env"]["agentCacheDir"]


def env_test_history_dir() -> str:
    """Moves the machine's test history off its per-machine folder (the test runners' scratch)."""
    return consts()["env"]["testHistoryDir"]


def stamp_sent() -> str:
    """The line a send writes under ``## Sent``: "Sent to <recipient>: <date>"."""
    return consts()["stamps"]["sent"]


def stamp_due() -> str:
    """A reminder's ``**Due:**`` footer line (Organize)."""
    return consts()["stamps"]["due"]


def stamp_source() -> str:
    return consts()["stamps"]["source"]


def stamp_ref() -> str:
    return consts()["stamps"]["ref"]


def re_tag_separator() -> re.Pattern:
    """What splits a card's ``Tags:`` line: a comma, or an Azure DevOps semicolon."""
    return pattern("regex", "tagSeparator")


def re_co_author_trailer() -> re.Pattern:
    """One ``Co-Authored-By`` trailer line of a commit message, the key in any case
    (the pattern carries ``(?mi)``): group 1 the name before the ``<email>``."""
    return pattern("regex", "coAuthorTrailer")


def re_assigned_seat() -> re.Pattern:
    """A card's ``**Assigned:**`` value that ends in a seat of the org chart --
    ``opus (seat team-lead.alpha)``, as ``Route -Seat`` writes it: group 1 who
    takes it, group 2 the seat's address. A value it does not match has no seat."""
    return pattern("regex", "assignedSeat")


def re_release_tag() -> re.Pattern:
    """A release tag: ``[v]<major>.<minor>.<patch>`` and nothing after it, matched
    case-sensitively. ``v1.7.0-rc.1`` and ``1.7.0-rc.1`` are not."""
    return pattern("regex", "releaseTag")


def re_due_line() -> re.Pattern:
    """``**Due:** YYYY-MM-DD``, or a time after it: group 1 the date, group 2 ``HH:MM``,
    group 3 the seconds, group 4 the offset (``Z`` or ``+HH:MM``). Groups 2-4 may be absent;
    an offset it cannot capture (``-8:00``) leaves group 4 empty and the due reads as local."""
    return pattern("regex", "dueLine")


def reminder_buckets() -> tuple[str, ...]:
    """overdue, today, upcoming -- derived at read time, never stored."""
    return tuple(consts()["reminders"]["buckets"])


def reminder_snooze_words() -> tuple[str, ...]:
    return tuple(consts()["reminders"]["snooze"])


def test_halves() -> tuple[str, ...]:
    """agent, cli, web -- the halves a test run covers, in the order ``Test`` runs them."""
    return tuple(consts()["tests"]["halves"])


def test_legacy_half() -> str:
    """What a ``test-summary`` suite entry with no ``half`` is read as."""
    return consts()["tests"]["legacyHalf"]


def test_history_file(kind: str, machine: str) -> str:
    """``test-summary.<machine>.json`` (kind ``summary``) or ``test-results.<machine>.log``
    (kind ``results``), from ``tests.summaryFile`` / ``tests.resultsFile``."""
    key = "summaryFile" if kind == "summary" else "resultsFile"
    return consts()["tests"][key].replace("{machine}", machine)


def test_history_pieces(platform_name: str) -> tuple[str, list[str], list[str]]:
    """One platform's (base variable, fallback segments, path segments) -- the
    pieces of where a machine keeps its test history. An empty base variable means
    the platform reads none."""
    t = consts()["tests"]
    base = t["historyBase"].get(platform_name, "")
    fallback = [p for p in t["historyFallback"][platform_name].split("/") if p]
    path = [p for p in t["historyPath"][platform_name].split("/") if p]
    return base, fallback, path


def docs_readme() -> str:
    """The Docs tab's landing page, at the repo root."""
    return consts()["docs"]["readme"]


def docs_root() -> str:
    """The folder whose markdown tree the Docs tab lists."""
    return consts()["docs"]["root"]


def re_docs_segment() -> re.Pattern:
    """One path segment the Docs routes accept: never '..', '.' or empty."""
    return re.compile(consts()["docs"]["segment"])


def docs_landing_url() -> str:
    """The public landing page's deployed address (GitHub Pages) -- not a Docs-tab
    file. The README's Documentation table links it as a literal; this is the
    same address the web app's Home foot reads."""
    return consts()["docs"]["landingUrl"]


def visibility_public() -> str:
    """A GitHub Space's repository is public: ``public``."""
    return consts()["visibility"]["public"]


def visibility_private() -> str:
    """...private, or INTERNAL as gh says it: ``private``."""
    return consts()["visibility"]["private"]


def visibility_unknown() -> str:
    """...not answered by the tracker -- never a guess: ``unknown``."""
    return consts()["visibility"]["unknown"]


def visibility_public_line() -> str:
    """The one line a write to a public repository carries."""
    return consts()["visibility"]["publicLine"]


def azure_demo_space() -> str:
    """The shipped Azure demo Space's slug."""
    return consts()["spaces"]["azureDemo"]


def renamed_spaces() -> dict[str, str]:
    """A shipped Space's old slug -> its new one (``test`` -> ``azure-demo``)."""
    return dict(consts()["spaces"]["renamed"])


def re_studio_note_name() -> re.Pattern:
    """One design note's file name -- one markdown file, no path (Studio S2b)."""
    return pattern("studio", "noteName")


def studio_thread_line() -> str:
    """The line that names a document's thread: ``> GitHub:`` then the issue URL."""
    return consts()["studio"]["threadLine"]


def re_studio_thread() -> re.Pattern:
    """A ``> GitHub: <issue url>`` line: group 1 the URL, 2 owner, 3 repo, 4 number."""
    return pattern("studio", "threadRegex")


def studio_prompts_route() -> str:
    """The Studio's Prompts card's read: ``/api/studio/prompts``."""
    return consts()["studio"]["promptsRoute"]


def studio_ledger_route() -> str:
    """The Spaces card's one read of every GitHub Space's ledger: ``/api/studio/ledger``."""
    return consts()["studio"]["ledgerRoute"]


# -- The design lifecycle's identity (L1; docs/hub/design.md) --


def design_id_key() -> str:
    """The frontmatter key a design's id is written under: ``id``."""
    return consts()["design"]["idKey"]


def re_design_id() -> re.Pattern:
    """The shape of a design's id: a UUID v4, lowercase, hyphenated (anchored)."""
    return pattern("design", "idRegex")


def design_states() -> list[str]:
    """The four states a design can be in, in road order."""
    return list(consts()["design"]["states"])


def design_outcomes() -> list[str]:
    """What an archived note without a spec may say became of it."""
    return list(consts()["design"]["outcomes"])


def stamp_outcome() -> str:
    """``**Outcome:**`` -- shipped or dropped, on a note archived without a spec (L2 reads, L3 writes)."""
    return consts()["stamps"]["outcome"]


def design_docs_line() -> str:
    """``> Docs:`` -- where a Complete spec's durable part landed."""
    return consts()["design"]["docsLine"]


def re_design_docs() -> re.Pattern:
    """A ``> Docs: <path>`` line: group 1 the path."""
    return pattern("design", "docsRegex")


def token_design() -> str:
    """``> Design:`` -- the line a card carries naming the design it was worked against (toolkit card 4.6)."""
    return consts()["tokens"]["design"]


def token_spec() -> str:
    """``> Spec:`` -- the corpus's hand-written form of the same line, read as written."""
    return consts()["tokens"]["spec"]


def re_card_design_line() -> re.Pattern:
    """A card's ``> Design:`` / ``> Spec:`` line: group 1 the word, 2 the link's
    text, 3 its target, 4 what follows (the id, or a person's words)."""
    return pattern("design", "cardLineRegex")


# -- Solitaire Agile's Ritual Engine (docs/modules/solitaire-agile.md) --
# The CLI's Standup and GET /api/ritual/standup render the SAME text, so every
# fixed word of it is read from here, never typed in agent/solitaire/.


def rituals_route() -> str:
    """The standup's route, with the /api prefix: ``/api/ritual/standup``."""
    return consts()["rituals"]["route"]


def rituals_triage_route() -> str:
    """Triage's route, with the /api prefix: ``/api/ritual/triage``."""
    return consts()["rituals"]["triageRoute"]


def rituals_milestones_route() -> str:
    """The Releases tab's route, with the /api prefix: ``/api/ritual/milestones``."""
    return consts()["rituals"]["milestonesRoute"]


def rituals_releases_route() -> str:
    """The Releases read, with the /api prefix: ``/api/ritual/releases``."""
    return consts()["rituals"]["releasesRoute"]


def rituals_org_route() -> str:
    """The org chart's route, with the /api prefix: ``/api/ritual/org``."""
    return consts()["rituals"]["orgRoute"]


def rituals_org_presets_route() -> str:
    """The org presets' route, with the /api prefix: ``/api/ritual/org/presets``."""
    return consts()["rituals"]["orgPresetsRoute"]


def rituals_assign_me() -> str:
    """``me`` -- the one answer to who takes an item that is not a size (D-AR10):
    ``Route -Assign me``, a card's ``**Assigned:** me``, and a triage item's
    ``who`` when its assignee is the signed-in gh user."""
    return consts()["rituals"]["assignMe"]


def rituals_ceremonies_file() -> str:
    """The ceremonies' slot lists, relative to the package root."""
    return consts()["rituals"]["ceremoniesFile"]


def rituals_vocabulary_file() -> str:
    """phrasebook, nothing, nothingToday, excuses, fakeWork, verbs -- relative to the package root."""
    return consts()["rituals"]["vocabularyFile"]


def rituals_worker_label_prefix() -> str:
    """A label routes to a worker when its description starts with this."""
    return consts()["rituals"]["workerLabelPrefix"]


def rituals_walk_label() -> str:
    """The label that puts an open issue in the human's walk queue."""
    return consts()["rituals"]["walkLabel"]


def rituals_label_width() -> int:
    """The column a slot label is padded to, before two spaces."""
    return int(consts()["rituals"]["labelWidth"])


def rituals_text() -> dict[str, str]:
    """Every fixed string of the standup's rendering, by its key."""
    return dict(consts()["rituals"]["text"])


# -- The reminder to attend (D-TA15) --------------------------------------
# An Organize reminder the CLI writes and the attend route re-arms; the cadence
# is its own Ref line, ``HH:mm <days>`` in these day names.


def rituals_attend_route() -> str:
    """POST: attending re-arms the standup reminder. ``/api/ritual/standup/attend``."""
    return consts()["rituals"]["attendRoute"]


def rituals_remind_route() -> str:
    """GET: the standup reminder as it stands. ``/api/ritual/standup/remind``."""
    return consts()["rituals"]["remindRoute"]


def rituals_remind_source() -> str:
    """The **Source:** tag a standup reminder carries: ``standup``."""
    return consts()["rituals"]["remindSource"]


def rituals_remind_title() -> str:
    """The title a standup reminder is written with."""
    return consts()["rituals"]["remindTitle"]


def rituals_remind_days() -> str:
    """The cadence ``-Days`` defaults to."""
    return consts()["rituals"]["remindDays"]


def rituals_weekdays() -> tuple[str, ...]:
    """The day names a cadence is written in, Monday first."""
    return tuple(consts()["rituals"]["weekdays"])


# -- The work grain (D-TA20) ---------------------------------------------


def rituals_grains() -> tuple[str, ...]:
    """The three registers of detail -- detail, work, brief -- the CLI's -Grain and the page choose from."""
    return tuple(consts()["rituals"]["grains"])


def rituals_number_words() -> tuple[str, ...]:
    """A count as the voice says it, by index; digits past the list's end."""
    return tuple(consts()["rituals"]["numberWords"])


def rituals_work_head_regex() -> str:
    """A title's head: a one-word type tag dropped, cut at ' -- ' or ': ' (group 1)."""
    return consts()["rituals"]["workHeadRegex"]


def rituals_work_thread_regex() -> str:
    """The ``> GitHub:`` thread an issue's body names; group 1 is its number."""
    return consts()["rituals"]["workThreadRegex"]


def rituals_work_design_regex() -> str:
    """The ``design/<note>.md`` an issue's body names; group 1 is the note's stem."""
    return consts()["rituals"]["workDesignRegex"]


def rituals_work_small_word_regex() -> str:
    """A trailing word the common stem does not count ('the', 'of')."""
    return consts()["rituals"]["workSmallWordRegex"]


def rituals_prose_fold_names() -> int:
    """The most groups a folded sentence names; past it, the sentence says the count alone."""
    return int(consts()["rituals"]["proseFoldNames"])


# -- What moved ---------------------------------------------


def rituals_motions() -> tuple[str, ...]:
    """A slot item's motion, by index: closed, started, inProgress -- also the counts' field names."""
    return tuple(consts()["rituals"]["motions"])


def rituals_release_states() -> tuple[str, ...]:
    """A release title's state, by index: inProgress, planned, shipped -- the
    words ``release_states`` answers with and the Backlog's group line reads."""
    return tuple(consts()["rituals"]["releaseStates"])


def rituals_release_card_shipped() -> str:
    """A card's state when every commit of it the clone has is in a release tag: the Releases
    read's own word, and the one that drops its release line from the plan titles."""
    return str(consts()["rituals"]["releaseCardShipped"])


def rituals_release_walk_failed() -> str:
    """The sentence for release tags whose commit walk failed, ``{tags}`` those tags joined
    with ``, ``: they are read by their tag names alone. The Backlog's ``releases_reason`` and
    the CLI's Releases and Backlog say it."""
    return str(consts()["rituals"]["releaseWalkFailed"])


def rituals_release_hashes_unread() -> str:
    """The sentence for cards' hashes the clone could not be asked about: those cards are not
    recognised as shipped. Joined to ``rituals_release_walk_failed`` with one space."""
    return str(consts()["rituals"]["releaseHashesUnread"])


def rituals_release_carried() -> str:
    """The mark on a card carried from a plan whose tag was cut without it, ``{tag}``
    the plan it came from: the Releases read's ``carriedLine`` and the Backlog row's."""
    return str(consts()["rituals"]["releaseCarried"])


def rituals_suggest_shapes() -> tuple[str, ...]:
    """The suggestion's shapes, by index: start, delegate, route -- what its action is."""
    return tuple(consts()["rituals"]["suggestShapes"])


def rituals_suggest_exclusions() -> tuple[str, ...]:
    """The suggestion's exclusions, IN ORDER: notBillable, waiting, inFlight, theirs,
    dismissed -- an item is excluded by the first it meets."""
    return tuple(consts()["rituals"]["suggestExclusions"])


def rituals_suggest_owner_seat() -> str:
    """``fable`` -- the worker label that is the owner's own seat (D-AR10): a size, never
    a crew delegation, so an item it sizes is the owner's to start."""
    return consts()["rituals"]["suggestOwnerSeat"]


def rituals_corner_shapes() -> tuple[str, ...]:
    """The PM Corner's shapes, by index: oneLeft, manyLeft, reached, nothingInReach --
    which line it reads (docs/modules/solitaire-agile.md, "The PM Corner")."""
    return tuple(consts()["rituals"]["cornerShapes"])


def rituals_team_sizes() -> tuple[int, ...]:
    """The room sizes a Space may state as ``spaces[].features.teamSize``: 3, 6, 9 --
    the standup's windows, the chair included (docs/modules/solitaire-agile.md,
    "The team size: who is in the room")."""
    return tuple(int(n) for n in consts()["rituals"]["teamSizes"])


def rituals_team_size_default() -> int:
    """The room size an unset ``teamSize``, or one not in ``rituals_team_sizes``, reads as: 9."""
    return int(consts()["rituals"]["teamSizeDefault"])


def rituals_room() -> dict:
    """The standup's room (docs/modules/solitaire-agile.md, "The team size: who is
    in the room"): ``windows``, the nine windows in grid order, each a cast ``id``
    and the ``plate`` its persona wears; ``chair``, the cast id whose window is the
    chair's; ``kept``, a worker label -> the window it keeps; ``engineer``, the
    window the engineer takes when no member owns it."""
    return consts()["rituals"]["room"]


# -- The dress (D-SA11) ---------------------------------------------------


def rituals_dress_guards() -> tuple[str, ...]:
    """The dress guard's checks, in the order they run; the first that fails is the reason."""
    return tuple(consts()["rituals"]["dressGuards"])


def rituals_dress_ref_regex() -> str:
    """A ref in a dressed sentence: an issue's ``#n``, or a card-id-shaped word."""
    return consts()["rituals"]["dressRefRegex"]


def rituals_dress_number_regex() -> str:
    """A number in a dressed sentence: digits standing alone (not ``#<n>``, not ``20g``)."""
    return consts()["rituals"]["dressNumberRegex"]


def rituals_dress_name_regex() -> str:
    """A capitalised word in a dressed sentence -- read as a name unless the facts have it."""
    return consts()["rituals"]["dressNameRegex"]


def rituals_dress_pronoun_regex() -> str:
    """The first person's capital I (``I``, ``I'm``, ``I've``), which is no name."""
    return consts()["rituals"]["dressPronounRegex"]


def startwork_launch_env_flag() -> str:
    """``startWorkLaunch`` -- the name of the top-level boolean ``GET /api/env`` carries for
    StartWork's launch (D-AR13); the web's copy box reads it by the same name."""
    return consts()["startWork"]["launchEnvFlag"]


def gh_read_limit_open_issues() -> int:
    """How many open issues one ``gh issue list --state open`` reads."""
    return int(consts()["ghReads"]["openIssues"])


def gh_read_limit_all_issues() -> int:
    """How many issues, in every state, one ``gh issue list --state all`` reads."""
    return int(consts()["ghReads"]["allIssues"])


def gh_read_limit_labels() -> int:
    """How many labels one ``gh label list`` reads."""
    return int(consts()["ghReads"]["labels"])


def gh_repo_missing_markers() -> tuple[str, ...]:
    """The lowercased words that mark gh's first stderr line as a repository it
    cannot read -- it does not exist, or this login cannot see it."""
    return tuple(str(m) for m in consts()["ghReads"]["repoMissing"])


def az_login_command() -> str:
    """``az login --allow-no-subscriptions`` -- the one command a person types to sign
    in to Azure DevOps. Said and checked, never run: /env serves it, the CLI's hints
    print it and the web's sign-in strip shows it from the same key."""
    return consts()["signIn"]["azCommand"]


def sign_in_env_field() -> str:
    """``azSignIn`` -- the name of the object ``GET /api/env`` carries for the sign-in
    strip; the web reads it by the same name."""
    return consts()["signIn"]["envField"]


@functools.lru_cache(maxsize=1)
def re_ado_refusal_code() -> re.Pattern:
    """A refused Azure DevOps sign-in's code: group 1 is ``TF400813`` or ``AADSTS<digits>``.
    The CLI's Env row reads the same pattern (Get-P20AdoRefusalCode)."""
    return re.compile(consts()["signIn"]["refusalCodeRegex"])


@functools.lru_cache(maxsize=1)
def re_ado_refusal_status() -> re.Pattern:
    """A 401 said AS A STATUS in a tracker CLI's words -- never any 401 in prose."""
    return re.compile(consts()["signIn"]["refusalStatusRegex"])


@functools.lru_cache(maxsize=1)
def re_ado_refusal_page() -> re.Pattern:
    """Azure DevOps' sign-in page, where JSON was asked for: the one rule the CLI's
    probe and REST path read too, applied ignoring case by every reader."""
    return re.compile(consts()["signIn"]["refusalPageRegex"], re.IGNORECASE)


def ado_refusal_status_label() -> str:
    """``HTTP 401`` -- what a refusal said as a status is called."""
    return consts()["signIn"]["refusalStatusLabel"]


def ado_refusal_page_label() -> str:
    """``the sign-in page`` -- what a refusal answered with that page is called."""
    return consts()["signIn"]["refusalPageLabel"]


def ado_connected_detail(org: str) -> str:
    """The tracker row's sentence when the organization answered -- the CLI's Env row's, word for word."""
    return consts()["signIn"]["connectedDetail"].replace("{org}", org)


def ado_unreachable_detail(org: str) -> str:
    """The tracker row's sentence when the organization did not answer -- the CLI's Env row's, word for word."""
    return consts()["signIn"]["unreachableDetail"].replace("{org}", org)


def ado_refusal_next_step(slug: str) -> str:
    """The next step after a refused sign-in, naming the sign-in command, the Space ``slug`` and the doc."""
    sign_in = consts()["signIn"]
    return (
        sign_in["refusalNextStep"]
        .replace("{azCommand}", sign_in["azCommand"])
        .replace("{slug}", slug)
        .replace("{doc}", sign_in["refusalDoc"])
    )


def ado_refusal_detail(org: str, code: str, slug: str) -> str:
    """The tracker row's sentence for a refused sign-in -- the CLI's Env row's, word for word."""
    return (
        consts()["signIn"]["refusalDetail"]
        .replace("{org}", org)
        .replace("{code}", code)
        .replace("{nextStep}", ado_refusal_next_step(slug))
    )


def tier_two_label(why: str) -> str:
    """The Tier 2 line with its reason -- the CLI's Env Tier line, word for word."""
    return consts()["signIn"]["tierTwoLabel"].replace("{why}", why)


def ado_refusal_tier_why(space: str, code: str) -> str:
    """Why the tier dropped, when Azure DevOps refused the sign-in: ``space`` is the
    active Space as the CLI names it (quoted), ``code`` the refusal's label."""
    return consts()["signIn"]["refusalTierWhy"].replace("{space}", space).replace("{code}", code)


def bridge_refusal_exit_code() -> int:
    """``3`` -- the code bridge.ps1 exits with for a verb's stated refusal. Not 1 (the
    function threw), 2 (its pre-flight failed) or 127 (no such function)."""
    return int(consts()["bridge"]["refusalExitCode"])


def usage_env_flag() -> str:
    """``claudeUsage`` -- the name of the top-level boolean ``GET /api/env`` carries for
    Claude Code usage on this machine, and the inventory row's key; the System page's
    burn tile reads it by the same name."""
    return consts()["usage"]["envFlag"]


def usage_burn_route() -> str:
    """The current Claude Code burn, today and this week: ``/api/usage/burn``."""
    return consts()["usage"]["burnRoute"]


def usage_readings_folder() -> str:
    """``readings`` -- the subfolder of the hub's ``usage/`` that holds the typed plan
    readings ``Burn -Reading`` appends to, one file per week per machine. The burn
    route fingerprints it, so a new reading is a miss in its cache."""
    return consts()["usage"]["readingsFolder"]


def org_file() -> str:
    """``org.json`` -- the org chart's file at the hub root, beside ``hub.json``
    (docs/hub/org.md). The CLI and the agent read it."""
    return consts()["org"]["file"]


def org_roles_folder() -> str:
    """``org`` -- the folder inside an agentic folder that holds the org's role
    prompts (docs/hub/org.md, "Where a position's prompt is found"). The CLI and
    the agent look a position's prompt up through it."""
    return consts()["org"]["rolesFolder"]


def org_portraits() -> tuple[str, ...]:
    """The ids a seat may carry as its ``portrait`` (docs/hub/org.md, "A seat's
    portrait"), in the order the picker offers them. No key is the default.
    ``Staff -Portrait`` accepts exactly these and the readers serve no other."""
    return tuple(consts()["org"]["portraits"])


def org_portrait_candidates() -> tuple[str, ...]:
    """The candidate characters a seat may carry as its portrait, offered after
    every person while they are listed (consts.json org.portraitCandidates; it
    may be empty). A portrait is an id of ``org_portraits`` or of these."""
    return tuple(consts()["org"].get("portraitCandidates", []))


def org_portrait_seats() -> tuple[str, ...]:
    """The one rule naming the seats that take a portrait: ``root`` (the root
    position's seat, the owner's) or a key of ``org.roles`` (the seats of a
    position whose role is that file). The CLI, the agent and the web read it."""
    return tuple(consts()["org"]["portraitSeats"])


def org_presets_folder() -> str:
    """``samples/org-presets`` -- where the package keeps the org presets, relative
    to the package root (docs/hub/org.md, "Org presets"). The agent serves them;
    the CLI's ``Staff -Preset`` copies one into the hub's org file."""
    return consts()["org"]["presetsFolder"]


def models_file() -> str:
    """``Config/models.json`` -- the model map, relative to the package root: every
    reader of a card's ``**Agent:**`` line takes provider, family and display name from it."""
    return consts()["models"]["file"]


def model_agent_sources() -> tuple[str, ...]:
    """``line``, ``assigned``, ``trailer``, ``none`` -- the shipped order a card's agent is worked
    out in (``parsers.resolve_card_agent``): the first source that answers wins. It
    never reads ``label``, which a caller asks for by passing an order naming it."""
    return tuple(consts()["models"]["agentSources"])


def model_not_models() -> tuple[str, ...]:
    """``<synthetic>`` -- the ids Claude Code writes on a line no model produced. They
    are not a model, known or unknown: ``models.model_object`` answers None for one."""
    return tuple(consts()["models"]["notModels"])


def billing_text() -> dict[str, str]:
    """Daily's window sentences -- ``halfWindow``, ``notADay`` ({name}, {value}) and
    ``backwards`` ({since}, {until}): the billing script, the CLI's Daily and
    ``GET /api/billing`` refuse a window in the same words."""
    return dict(consts()["billing"]["text"])


def startwork_how_we_work_note() -> str:
    """``agentic/how-we-work.md`` -- the Space's own note, relative to its folder in the
    hub: HowWeWork writes it, StartWork quotes it, the Studio's Prompts card lists it."""
    return consts()["startWork"]["howWeWorkNote"]
