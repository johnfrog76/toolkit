"""consts.json parses here, this half reads it, and no Python source retypes it.

``consts.json`` at the package root holds the literals that cross a half
boundary. Three tests, one per side, guard it: this one, ``Tests/Test-Consts.ps1``
and ``web/src/shell/consts.test.ts``. Together they are the parity check the
issue asked for -- every half reports the value it resolved for every key, and
a value that stops agreeing fails somewhere rather than drifting.

Run directly:  python3 Tests/test_consts.py
Under pytest:  python3 -m pytest Tests/
"""

import ast
import io
import ipaddress
import json
import re
import sys
import tokenize
import unittest
from pathlib import Path

PKG_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(PKG_ROOT))
sys.path.insert(0, str(Path(__file__).resolve().parent))

from _skipguard import skip_module  # noqa: E402

try:
    from agent.core import consts as C
except Exception as e:  # pragma: no cover
    skip_module(f"cannot import agent.core.consts ({type(e).__name__}: {e})")

CONSTS_PATH = PKG_ROOT / "consts.json"

# The values, written out. This is the point of a parity test: if someone edits
# consts.json, THIS file is where they are made to say so out loud, and the
# PowerShell and TypeScript sides assert the same strings.
EXPECTED = {
    # The package's own repository: the agent's fallback for a Space that is this
    # package itself when a copy has no git origin to read.
    ("repository", "url"): "https://github.com/johnfrog76/toolkit",
    ("stamps", "closed"): "**Closed:**",
    ("stamps", "created"): "**Created:**",
    ("stamps", "billable"): "**Billable:**",
    # Who takes a card with no issue behind it (D-AR10): Route -Assign writes it.
    ("stamps", "assigned"): "**Assigned:**",
    # The meeting record an agenda line came from: NewPrompt -From writes it.
    ("stamps", "from"): "**From:**",
    # A card's two planning lines, each its own: Plan -Milestone and Plan -Sprint write them.
    ("stamps", "release"): "**Release:**",
    ("stamps", "milestone"): "**Milestone:**",
    # An order file's line naming a GitHub milestone the release wraps.
    ("stamps", "githubMilestone"): "**GitHub milestone:**",
    ("stamps", "maintenance"): "**Maintenance:**",
    ("stamps", "sprint"): "**Sprint:**",
    # Who did the work on a card an agent worked: its model id, beside the Assigned line.
    ("stamps", "agent"): "**Agent:**",
    ("stamps", "started"): "**Started:**",
    ("stamps", "outcome"): "**Outcome:**",
    ("stamps", "review"): "**Review:**",
    ("tokens", "prUrl"): "PR URL:",
    ("tokens", "prReviewHeading"): "## PR Review Comments",
    ("tokens", "previousRound"): "> Previous round:",
    # The design a card names (docs/hub/cards.md).
    ("tokens", "design"): "> Design:",
    ("tokens", "spec"): "> Spec:",
    # The card's Tags: line: Tag writes it, the suggestion and the board's filter read it.
    ("tokens", "tags"): "Tags:",
    ("tokens", "squashPhrase"): "squash-merged to",
    ("tokens", "posted"): "Posted:",
    ("tokens", "publishedLabel"): "Published:",
    ("regex", "prUrlLine"): r"(?m)^PR URL:\s*https://",
    ("regex", "prReviewHeading"): r"(?m)^##\s+PR Review Comments",
    ("regex", "commitBullet"): r"(?m)^\s*-\s+`?([0-9a-f]{7,})`?",
    ("regex", "startedLine"): r"(?m)^\*\*Started:\*\*",
    ("regex", "reviewLine"): r"(?m)^\*\*Review:\*\*",
    ("regex", "sessionName"): r"^(?:([a-z0-9]+(?:-[a-z0-9]+)*)-)?([0-9]{4}-[0-9]{2}-[0-9]{2})\.md$",
    ("regex", "cardId"): r"(?:[0-9]+|(?=[A-Z0-9]{0,3}[0-9])(?=[A-Z0-9]{0,3}[A-Z])[ACDEFGHJKMNPQRTUVWXY234679]{4})",
    ("status", "backlog"): "Backlog",
    ("status", "active"): "Active",
    ("status", "inProgress"): "In Progress",
    ("status", "codeReview"): "Code Review",
    ("status", "done"): "Done",
    ("folders", "current"): "current",
    ("folders", "archive"): "archive",
    ("folders", "backlog"): "backlog",
    ("reviews", "fileName"): "review.md",
    ("reviews", "slugSetSeparator"): "+",
    ("features", "spaceScoped"): ["sprintAwareness", "trainingHoursPerQuarter", "suggestions", "teamSize"],
    ("env", "activeSpace"): "P20_ACTIVE_SPACE",
    ("env", "promptsRoot"): "PROMPTS_ROOT",
    ("env", "agentCacheDir"): "P20_AGENT_CACHE_DIR",
    ("env", "testHistoryDir"): "P20_TEST_HISTORY_DIR",
    ("env", "features"): "P20_FEATURES",
    ("env", "agentPort"): "P20_AGENT_PORT",
    ("env", "teamsWebhookPrefix"): "TEAMS_WEBHOOK_",
    ("env", "testRunMarker"): "P20_TEST_RUN",
    ("env", "standupAsOf"): "P20_STANDUP_AS_OF",
    ("agent", "bindHost"): "127.0.0.1",
    ("agent", "apiPrefix"): "/api",
    ("agent", "responseHeaders"): {
        "Content-Security-Policy": "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob: https:; media-src 'self' blob:; frame-src 'self'; frame-ancestors 'none'; object-src 'none'; base-uri 'none'",  # noqa: E501
        "X-Frame-Options": "DENY",
        "X-Content-Type-Options": "nosniff",
        "Referrer-Policy": "no-referrer",
    },
    ("agent", "framablePrefix"): "/lounge/",
    ("agent", "framableHeaders"): {
        "Content-Security-Policy": "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob: https:; media-src 'self' blob:; frame-src 'self'; frame-ancestors 'self'; object-src 'none'; base-uri 'none'",  # noqa: E501
        "X-Frame-Options": "SAMEORIGIN",
    },
    ("stamps", "sent"): "Sent to",
    ("stamps", "due"): "**Due:**",
    ("stamps", "source"): "**Source:**",
    ("stamps", "ref"): "**Ref:**",
    # A card's pictures (docs/hub/cards.md).
    ("stamps", "cover"): "**Cover:**",
    ("stamps", "before"): "**Before:**",
    ("folders", "assets"): "assets",
    ("folders", "releases"): "releases",
    ("folders", "milestones"): "milestones",
    ("assets", "coverExtensions"): ["png", "jpg", "jpeg", "webp", "gif"],
    ("assets", "coverMaxBytes"): 5242880,
    ("regex", "dueLine"): (
        r"(?m)^\*\*Due:\*\*[ \t]*([0-9]{4}-[0-9]{2}-[0-9]{2})"
        r"(?:T([0-9]{2}:[0-9]{2})(?::([0-9]{2}))?(Z|[+-][0-9]{2}:[0-9]{2})?)?"
    ),
    # A card's Tags: line splits on a comma or an Azure DevOps semicolon.
    ("regex", "tagSeparator"): "[,;]",
    # The shapes of an Azure DevOps git remote and of its address (the checkout resolver, both halves).
    (
        "regex",
        "adoOriginHttps",
    ): r"^https://(?:[^/@\s]+@)?dev\.azure\.com/([^/\s]+)/([^/\s]+)/_git/([^/\s?#]+?)(?:\.git)?/?$",
    (
        "regex",
        "adoOriginVisualStudio",
    ): r"^https://(?:[^/@\s]+@)?([^/.@\s]+)\.visualstudio\.com/(?:DefaultCollection/)?([^/\s]+)/_git/([^/\s?#]+?)(?:\.git)?/?$",
    (
        "regex",
        "adoOriginSsh",
    ): r"^(?:ssh://(?:[^/@\s]+@)?(?:ssh\.dev\.azure\.com|vs-ssh\.visualstudio\.com)(?::[0-9]+)?/|(?:ssh://)?[^/@\s]+@(?:ssh\.dev\.azure\.com|vs-ssh\.visualstudio\.com):)v3/([^/\s]+)/([^/\s]+)/([^/\s]+?)(?:\.git)?/?$",
    ("regex", "adoOrgDev"): r"^https?://(?:[^/@\s]+@)?dev\.azure\.com/([^/\s]+)",
    ("regex", "adoOrgVisualStudio"): r"^https?://(?:[^/@\s]+@)?([^/.@\s]+)\.visualstudio\.com(?:[/:]|$)",
    # A commit's Co-Authored-By trailer, the key in any case: group 1 the name (commit_co_authors).
    ("regex", "coAuthorTrailer"): r"(?mi)^[ \t]*Co-Authored-By:[ \t]*([^<\r\n]*?)[ \t]*<[^>\r\n]*>",
    # Land's last line: what became of its issue step (the CLI writes it, the web UI reads it).
    ("regex", "landClose"): r"(?m)^\[RESULT\] close=(closed|skipped)(?: reason=([^\r\n]*))?\r?$",
    # A card's Assigned value that ends in a seat (Route -Seat): group 1 who, group 2 the seat.
    ("regex", "assignedSeat"): r"^(.*?)[ \t]*\(seat[ \t]+([^()\r\n]+?)[ \t]*\)$",
    ("regex", "releaseTag"): r"^v?(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$",
    ("reminders", "buckets"): ["overdue", "today", "upcoming"],
    ("reminders", "snooze"): ["1h", "tomorrow", "nextweek"],
    # A Teams recipient's type: the engine posts the first list and skips the second.
    ("communication", "webhookRecipientTypes"): ["channel", "chat"],
    ("communication", "deferredRecipientTypes"): ["person"],
    # The three halves a test run covers: Test writes them, log.py serves them.
    ("tests", "halves"): ["agent", "cli", "web"],
    ("tests", "legacyHalf"): "cli",
    # Where a machine keeps its test history (Tests/fixtures/test-history/paths.json).
    ("tests", "summaryFile"): "test-summary.{machine}.json",
    ("tests", "resultsFile"): "test-results.{machine}.log",
    ("tests", "historyBase"): {"windows": "LOCALAPPDATA", "linux": "XDG_STATE_HOME"},
    ("tests", "historyFallback"): {
        "windows": "AppData/Local",
        "macos": "Library/Application Support",
        "linux": ".local/state",
    },
    ("tests", "historyPath"): {
        "windows": "ToolKit/TestHistory",
        "macos": "ToolKit/TestHistory",
        "linux": "toolkit/test-history",
    },
    ("visibility", "public"): "public",
    ("visibility", "private"): "private",
    ("visibility", "unknown"): "unknown",
    ("visibility", "publicLine"): "This repository is public",
    ("docs", "readme"): "README.md",
    ("docs", "root"): "docs",
    ("docs", "segment"): r"^[A-Za-z0-9_][A-Za-z0-9._-]*$",
    ("docs", "landingUrl"): "https://johnfrog76.github.io/toolkit/",
    ("spaces", "renamed"): {"test": "azure-demo"},
    ("spaces", "azureDemo"): "azure-demo",
    ("studio", "noteName"): r"^[A-Za-z0-9][A-Za-z0-9._-]*\.md$",
    ("studio", "threadLine"): "> GitHub:",
    ("studio", "promoteLabel"): "design",
    ("studio", "promptsRoute"): "/api/studio/prompts",
    ("studio", "ledgerRoute"): "/api/studio/ledger",
    ("design", "idKey"): "id",
    ("design", "idRegex"): r"^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$",
    ("design", "states"): ["Design", "Spec", "Complete", "Archived"],
    ("design", "outcomes"): ["shipped", "dropped"],
    ("design", "docsLine"): "> Docs:",
    ("design", "docsRegex"): r"(?m)^>[ \t]*Docs:[ \t]*(\S[^\r\n]*?)[ \t]*\r?$",
    (
        "design",
        "cardLineRegex",
    ): r"(?m)^>[ \t]*(Design|Spec):[ \t]*(?:\[([^\]\r\n]*)\]\(([^)\r\n]*)\))?[ \t]*([^\r\n]*?)[ \t]*\r?$",
    ("studio", "threadRegex"): r"(?m)^>\s*GitHub:\s*(https://github\.com/([^/\s]+)/([^/\s]+)/issues/([0-9]{1,9}))\s*$",
    ("rituals", "route"): "/api/ritual/standup",
    ("rituals", "triageRoute"): "/api/ritual/triage",
    ("rituals", "milestonesRoute"): "/api/ritual/milestones",
    ("rituals", "releasesRoute"): "/api/ritual/releases",
    ("rituals", "orgRoute"): "/api/ritual/org",
    ("rituals", "orgPresetsRoute"): "/api/ritual/org/presets",
    ("rituals", "assignMe"): "me",
    ("rituals", "ceremoniesFile"): "Config/ceremonies.json",
    ("rituals", "vocabularyFile"): "Config/standup-vocabulary.json",
    ("rituals", "workerLabelPrefix"): "Routed to",
    ("rituals", "walkLabel"): "verify-close",
    ("rituals", "labelWidth"): 9,
    ("rituals", "attendRoute"): "/api/ritual/standup/attend",
    ("rituals", "remindRoute"): "/api/ritual/standup/remind",
    ("rituals", "remindSource"): "standup",
    ("rituals", "remindTitle"): "Standup",
    ("rituals", "remindDays"): "Mon-Fri",
    ("rituals", "weekdays"): ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"],
    # The work grain (D-TA20).
    ("rituals", "grains"): ["detail", "work", "brief"],
    ("rituals", "numberWords"): [
        "zero",
        "one",
        "two",
        "three",
        "four",
        "five",
        "six",
        "seven",
        "eight",
        "nine",
        "ten",
        "eleven",
        "twelve",
    ],
    ("rituals", "workHeadRegex"): r"^(?:[A-Za-z]+:\s+)?(.+?)(?:\s+--\s+|:\s+|$)",
    (
        "rituals",
        "workThreadRegex",
    ): r"(?m)^>\s*GitHub:\s*<?(?:https://github\.com/[^/\s>]+/[^/\s>]+/issues/|#)([0-9]{1,9})(?![0-9])",
    ("rituals", "workDesignRegex"): r"design/([A-Za-z0-9][A-Za-z0-9_-]*)\.md",
    ("rituals", "workSmallWordRegex"): r"^[a-z]{1,3}$",
    # The also-ons fold (D-SA9): the most groups a folded sentence names.
    ("rituals", "proseFoldNames"): 4,
    # The dress (D-SA11): the guard's checks in order, and its four patterns.
    ("rituals", "dressGuards"): [
        "empty",
        "ref-added",
        "ref-dropped",
        "number",
        "count-dropped",
        "kind",
        "name-dropped",
        "name",
    ],
    (
        "rituals",
        "dressRefRegex",
    ): r"#[0-9]+|(?<![\w#])(?=[A-Z0-9]{0,3}[0-9])(?=[A-Z0-9]{0,3}[A-Z])[ACDEFGHJKMNPQRTUVWXY234679]{4}(?!\w)",
    ("rituals", "dressNumberRegex"): r"(?<![\w#])[0-9]+(?!\w)",
    ("rituals", "dressNameRegex"): r"(?<![\w'-])[A-Z][A-Za-z0-9'-]*",
    ("rituals", "dressPronounRegex"): r"^I(?:'[a-z]+)?$",
    # What moved: a slot item's motion, and the hash its card's bullet threads.
    ("rituals", "motions"): ["closed", "started", "inProgress"],
    ("rituals", "releaseStates"): ["inProgress", "planned", "shipped"],
    ("rituals", "releaseCarried"): "Carried from {tag}",
    ("rituals", "releaseCardShipped"): "shipped",
    ("rituals", "releaseWalkFailed"): (
        "The commits of {tags} could not be read, so a card that shipped there is not recognised; "
        "those releases are read by their tag names alone."
    ),
    ("rituals", "releaseHashesUnread"): (
        "The clone could not be asked about some cards' commits, so those cards are not recognised as shipped."
    ),
    ("rituals", "suggestShapes"): ["start", "delegate", "route", "place"],
    ("rituals", "suggestOwnerSeat"): "fable",
    ("rituals", "cornerShapes"): ["oneLeft", "manyLeft", "reached", "nothingInReach"],
    # The standup room's sizes, the chair included, and what unset reads as.
    ("rituals", "teamSizes"): [3, 6, 9],
    ("rituals", "teamSizeDefault"): 9,
    # The standup's room: the nine windows in grid order (a cast id and its plate),
    # the chair's, the windows three labels keep, and the engineer's.
    ("rituals", "room"): {
        "windows": [
            {"id": "dev-hero", "plate": "DEV-HERO"},
            {"id": "ops-dev", "plate": "OPS-DEV"},
            {"id": "minimalist", "plate": "MINIMALIST"},
            {"id": "new-hire", "plate": "NEW HIRE"},
            {"id": "vibemancer", "plate": "AI VIBEMANCER"},
            {"id": "ultrawide", "plate": "ULTRAWIDE OVERLORD"},
            {"id": "qa", "plate": "QA ALCHEMIST"},
            {"id": "pm", "plate": "PM (TREADMILL)"},
            {"id": "designer", "plate": "DESIGNER"},
        ],
        "chair": "pm",
        "kept": {"fable": "dev-hero", "opus": "vibemancer", "sonnet": "minimalist"},
        "engineer": "dev-hero",
    },
    ("rituals", "suggestExclusions"): ["notBillable", "waiting", "inFlight", "theirs", "dismissed"],
    ("rituals", "text"): {
        "title": "Standup -- {date}",
        "dateFormat": "dddd d MMMM yyyy",
        "queueHeading": "Waiting on you",
        "queueEmpty": "Nothing is waiting on you.",
        "walk": "Walk",
        "tracker": "Tracker",
        "yesterday": "Yesterday",
        "today": "Today",
        "blockers": "Blockers",
        "mug": "Status",
        "yesterdayEmpty": "nothing closed",
        "todayEmpty": "nothing in flight",
        "blockersEmpty": "no blockers",
        "blockerSuffix": " (verify-close)",
        "noWorkers": "No worker labels in this Space.",
        "adoTracker": "Azure DevOps is the human team's board, and its standup is the one the team holds; "
        "Team Agile reads a GitHub Space's issues and cards, or a local Space's cards.",
        "trackerNotGitHub": "This Space's tracker is not GitHub -- {ritual} reads a GitHub Space's issues.",
        "trackerNotAsked": "This Space is {status}, so its tracker is not asked.",
        "trackerTier": "The tracker is not reachable from here (tier {tier}).",
        "trackerNoRepo": "This GitHub Space names no repository -- "
        "give its address a repository, or add one to its projects.",
        "trackerManyRepos": "Issue numbers are per-repository, and this board has {n}: {repos}.",
        "trackerGhMissing": "gh is not installed, so the tracker was not asked.",
        "trackerGhNoAnswer": "gh did not answer for {repo}: {error}",
        "trackerGhSilent": "gh did not answer for {repo}",
        "trackerRepoUnreadable": "gh cannot read {repo} -- "
        "it does not exist yet, or it is private to an account this gh login is not",
        "trackerNotJson": "gh answered for {repo} with something that is not JSON",
        "trackerReadFailed": "The tracker read failed: {error}",
        "check": "Check",
        "checkCardArchived": "{item} -- the card is archived, but the issue is still open.",
        "checkIssueClosed": "{item} -- the issue is closed, but the card is not archived.",
        "briefWalkOne": "walk",
        "briefWalkMany": "walks",
        "briefDecideOne": "decision",
        "briefDecideMany": "decisions",
        "briefLookOne": "look",
        "briefLookMany": "looks",
        "briefAllPc": "all on the PC",
        "briefWhoPc": "the PC",
        "briefWhoYou": "you",
        "briefClosed": "{n} closed yesterday",
        "briefClosedNone": "nothing yesterday",
        "briefOpen": "{n} open",
        "briefOpenNone": "nothing open",
        "briefInFlight": "none in flight",
        "briefBlocker": "{n} blocker",
        "briefBlockers": "{n} blockers",
        "briefWorkerNone": "nothing today",
        "briefInFlightUnknown": "In flight is not yet known: every routed issue reads as open.",
        "briefNext": "Next: the {kind} -- {n} on {who}.",
        "briefNextNone": "Next: nothing is waiting on you.",
        "suggestNext": "Next: {sentence} ({command})",
        "suggestStart": "{ref} is {why} -- start it?",
        "suggestDelegate": "{ref} is {size}-sized and well defined -- send it to the crew?",
        "suggestRoute": "{ref} is {why}{nobody} -- route it?",
        "suggestNobody": " and nobody has it",
        "suggestPlace": "{ref} is {size}-sized but has no milestone -- place it?",
        "suggestPlaceCard": "{ref} is {size}-sized but has no release -- place it?",
        "suggestWhyLast": "the last open {noun} in milestone {milestone}",
        "suggestWhyLastRelease": "the last open {noun} in release {milestone}",
        "suggestWhyMilestone": "the oldest open {kind} in milestone {milestone}",
        "suggestWhyRelease": "the oldest open {kind} in release {milestone}",
        "suggestWhyOldest": "the oldest open {kind}",
        "suggestNounCard": "card",
        "suggestNounIssue": "issue",
        "suggestCommandStart": "StartWork {arg}",
        "suggestCommandLaunch": "StartWork {arg} -Launch",
        "suggestCommandRoute": "Route {arg} -Assign <me|size>",
        "suggestCommandPlace": "Route {arg} -Milestone <title>",
        "suggestCommandPlaceCard": "Plan {arg} -Milestone <title>",
        "cornerOneLeft": "one more {noun} {ref} to get milestone {milestone} - start it now",
        "cornerOneLeftRelease": "one more {noun} {ref} to get release {milestone} - start it now",
        "cornerManyLeft": "{n} more {noun} to get milestone {milestone} - start {ref} now",
        "cornerManyLeftRelease": "{n} more {noun} to get release {milestone} - start {ref} now",
        "cornerReached": "milestone {milestone} reached",
        "cornerReachedRelease": "release {milestone} reached",
        "cornerNothingInReach": "no milestone or release in reach - place an issue with Route or a card with Plan",
        "cornerNounCards": "cards",
        "cornerNounIssues": "issues",
        "cornerNounItems": "items",
        "cornerChevron": ">",
        "cornerBrief": "Corner: {line}",
        "cornerBriefCommand": "Corner: {line} {chevron} ({command})",
        "workYesterday": "{name}, {n} closed",
        "workToday": "{name}, {n}",
        "workBlockers": "{name}, {n} to walk",
        "workWalk": "{name}, {n} to walk",
        "workGroup": "{name}, {n}",
        # The prose: the work grain spoken as standup language.
        "proseSentence": "{lead} {body}.",
        "proseYesterday": "Yesterday I closed",
        "proseYesterdayAlso": "I also closed",
        "proseToday": "Today I'm on",
        "proseTodayAlso": "I'm also on",
        "proseBlockers": "Blocked on",
        "proseBlockersAlso": "Also blocked on",
        "proseBlockersNone": "No blockers.",
        "proseYesterdayNone": "Yesterday I picked up where I left off.",
        "proseYesterdayWorked": "Yesterday I worked on {refs}.",
        "proseYesterdayWorkedMany": "Yesterday I worked on {n} items.",
        "proseTodayNone": "Today I'll pick up the next item from the board.",
        "turnOpen": "Good morning.",
        "turnClose": "That's it for me.",
        "chairYesterday": "Yesterday I walked {refs}.",
        "chairYesterdayMany": "Yesterday I did {n} walks.",
        "chairToday": "Today I'll {body}.",
        "chairTodayNone": "Today I'll keep the board moving.",
        "chairWalk": "walk {refs}",
        "chairWalkMany": "do {n} walks",
        "chairDecide": "decide {refs}",
        "chairDecideMany": "make {n} decisions",
        "chairLook": "look at {refs}",
        "chairLookMany": "look at {n} items",
        "chairClauseSeparator": ", ",
        "chairClauseLast": ", and ",
        "proseWalk": "Waiting on you to walk",
        "proseWalkAlso": "Also to walk",
        "proseDecide": "Waiting on you to decide",
        "proseDecideAlso": "Also to decide",
        "proseLook": "Waiting on you to look at",
        "proseLookAlso": "Also to look at",
        "proseOne": "{n} in {name}: {item}",
        "proseTodayOne": "{name}: {item}",
        "proseMany": "{n} in {name} ({refs})",
        "proseBare": "{item}",
        "proseItem": "{ref}, {clause}",
        "proseRefSeparator": ", ",
        "proseTodayFold": "{n} more: {names}",
        "proseTodayFoldCount": "{n} more designs",
        "proseNameSeparator": ", ",
        "proseNameLast": " and ",
        "itemMotion": "{ref} ({motion}) {title}",
        "motionStarted": "started",
        "commitOne": "{n} commit",
        "commitMany": "{n} commits",
        "countsTotal": "Since {date}: {counts}.",
        "countsNone": "nothing moved",
        "countsSeparator": ", ",
        "countsClosed": "{n} closed",
        "countsStarted": "{n} started",
        "countsInProgress": "{n} in progress",
        "countsUndated": "({n} undated)",
    },
    # StartWork's hand-off block (D-AR5): the CLI types these four, the web's copy
    # box finds the block's title by the first; Tests/fixtures/start-work/ holds
    # the block they make, which Tests/test_bridge.py reads back through the bridge.
    # The name of /env's boolean for StartWork's launch (D-AR13): served and read by it.
    ("startWork", "launchEnvFlag"): "startWorkLaunch",
    # The Space's own note, relative to its folder: HowWeWork writes it, StartWork
    # quotes it, the Studio's Prompts card lists it.
    ("startWork", "howWeWorkNote"): "agentic/how-we-work.md",
    # The line HowWeWork prints for a repository's AGENTS.md; the web finds it by this shape.
    ("startWork", "howWeWorkLine"): "How we work here: {path}",
    # The gh read limits both halves share (Standup/Triage and their routes).
    ("ghReads", "openIssues"): 500,
    ("ghReads", "allIssues"): 500,
    ("ghReads", "labels"): 500,
    ("ghReads", "repoMissing"): ["could not resolve to a repository", "not found (http 404)", "http 404"],
    # Claude Code usage: /env's flag (the inventory row's key) and the burn route.
    ("usage", "envFlag"): "claudeUsage",
    # The bridge's refusal contract: the id the CLI raises a stated refusal with, and bridge.ps1's exit code for it.
    ("bridge", "refusalErrorId"): "P20StatedRefusal",
    ("bridge", "refusalExitCode"): 3,
    ("usage", "burnRoute"): "/api/usage/burn",
    # The Azure DevOps sign-in: the one command all three halves name, and /env's field for the strip.
    ("signIn", "azCommand"): "az login --allow-no-subscriptions",
    ("signIn", "envField"): "azSignIn",
    # A refused sign-in, as the probe's words say it: Env's tracker row and /env's read one rule.
    ("signIn", "refusalCodeRegex"): r"\b(TF400813|AADSTS[0-9]+)\b",
    ("signIn", "refusalStatusRegex"): (
        r"(?:\bHTTP(?:/[0-9.]+)?:? |\bHTTP Error |\b[Ss]tatus(?: [Cc]ode)?:? '?|\()401\b"
        r"|\b401 (?:[Ss]tatus|Unauthorized|\(Unauthorized\)|Client Error)|\b[Ss]tatus code '?Unauthorized\b"
    ),
    ("signIn", "refusalStatusLabel"): "HTTP 401",
    ("signIn", "refusalPageRegex"): r"<title>\s*sign in|<!doctype\s+html|^\s*<html",
    ("signIn", "refusalPageLabel"): "the sign-in page",
    ("signIn", "connectedDetail"): "connected ({org})",
    ("signIn", "unreachableDetail"): "unreachable ({org})",
    ("signIn", "refusalDoc"): 'docs/modules/ado.md, "Signing in with a personal Microsoft account"',
    ("signIn", "refusalNextStep"): (
        "sign in again ({azCommand}), check spaces.{slug}.tenant,"
        " or az devops login with a personal access token -- {doc}"
    ),
    ("signIn", "refusalDetail"): "refused the sign-in ({org}, {code}) -- {nextStep}",
    # The Tier line, and its reason for a refused sign-in: Env's Tier line and /env's tierLabel.
    ("signIn", "refusalTierWhy"): "{space} is active but Azure DevOps refused the sign-in ({code})",
    ("signIn", "tierTwoLabel"): "Working from your cards (Tier 2) -- {why}",
    # The statuses a reply may set, per tracker.
    ("replyStatuses", "ado"): ["fixed", "active", "pending", "byDesign", "wontFix", "closed"],
    ("replyStatuses", "github"): ["fixed", "closed", "active"],
    # The pull request role words: the agent writes them, the web compares against them.
    ("prRoles", "author"): "Author",
    ("prRoles", "reviewer"): "Reviewer",
    # The typed plan readings' subfolder of usage/: the CLI writes it, the agent fingerprints it.
    ("usage", "readingsFolder"): "readings",
    # The endings of a backup copy of a card file, never a card: is_backup_file reads them.
    ("cardFiles", "backupSuffixes"): ["~", ".orig", ".bak", ".rej", ".swp", ".tmp"],
    # The card kinds, the primary one and the note endings that are never a card: is_card_file reads them.
    ("cardFiles", "kinds"): [".prompt.md", ".md"],
    ("cardFiles", "primaryKind"): ".prompt.md",
    ("cardFiles", "notSuffixes"): [".notes.md"],
    # The words a cost line puts before the models it leaves out: the CLI and the web read them.
    ("usage", "unpricedPhrase"): "not counting",
    # The org chart's hub file: the agent reads it through org_file().
    ("org", "file"): "org.json",
    # The role prompts' folder inside an agentic folder: read through org_roles_folder().
    ("org", "rolesFolder"): "org",
    # Where the package keeps the org presets: config.ORG_PRESETS_DIR is read through org_presets_folder().
    ("org", "presetsFolder"): "samples/org-presets",
    # The Org tab's "Use this org" steps and Staff -Preset's VP defaults: the web asks, the CLI fills.
    ("org", "steps"): {
        "owner": "You",
        "vpEngineering": "opus",
        "vpProduct": "fable",
        "families": ["opus", "fable", "sonnet"],
        "recommended": ["opus", "fable"],
    },
    # The role files asked about by name, and every other role's default family:
    # Staff fills with them, the web's seat dialog too.
    ("org", "roles"): {
        "vpEngineering": "vp-of-engineering.prompt.md",
        "vpProduct": "vp-of-product.prompt.md",
        "teamLead": "team-lead.prompt.md",
    },
    ("org", "roleDefaults"): {"team-lead.prompt.md": "opus", "intern.prompt.md": "haiku", "butler.prompt.md": "haiku"},
    # Staff -Seat's -IfMatch refusal, which the seat dialog finds in the verb's answer.
    ("org", "changedSince"): "changed since you read it",
    # The ids the owner's seat may carry as its portrait: Staff -Portrait checks them, the readers serve them.
    ("org", "portraits"): [
        "minimalist",
        "pm",
        "dev-hero",
        "designer",
        "ultrawide",
        "ops-dev",
        "new-hire",
        "vibemancer",
        "qa",
    ],
    # The candidate characters, offered after every person while listed (may be emptied).
    ("org", "portraitCandidates"): ["robot", "alien", "kubernetes-wizard"],
    # The executive seats, by the rule's entry, and the face each draws with no portrait.
    ("org", "executivePortraits"): {"root": "owner", "vpEngineering": "ultrawide", "vpProduct": "designer"},
    # The one rule naming the seats that take a portrait: every seat today.
    ("org", "portraitSeats"): ["all"],
    # The model map a card's Agent id is looked up in: the agent reads it through models_file().
    ("models", "file"): "Config/models.json",
    # The order a card's agent is worked out in: the agent reads it through model_agent_sources().
    ("models", "agentSources"): ["line", "assigned", "trailer", "none"],
    # The ids no model produced: the agent reads them through model_not_models().
    ("models", "notModels"): ["<synthetic>"],
    # Daily's window: the billing script, the CLI's Daily and GET /api/billing refuse
    # a window in these words (Scripts/Resolve-BillingWindow.ps1 is the rule).
    ("billing", "text"): {
        "halfWindow": "-Since and -Until go together: pass both (YYYY-MM-DD), or neither for this week.",
        "notADay": "{name} '{value}' is not a day: yyyy-MM-dd.",
        "backwards": "-Since {since} is after -Until {until}.",
    },
    ("startWork", "text"): {
        "head": "# Start work: {kind} {id} -- {title}",
        "howWeWork": "## How we work in {space} ({source})",
        "work": "## The work: {kind} {id} ({source})",
        "prompt": "## The prompt ({source})",
    },
}


class TheFileParses(unittest.TestCase):
    def test_it_is_json_and_has_every_group(self):
        raw = json.loads(CONSTS_PATH.read_text(encoding="utf-8-sig"))
        for group in (
            "repository",
            "stamps",
            "tokens",
            "cardFiles",
            "regex",
            "status",
            "folders",
            "ghReads",
            "reviews",
            "features",
            "reminders",
            "communication",
            "env",
            "docs",
            "visibility",
            "spaces",
            "studio",
            "design",
            "rituals",
            "startWork",
            "signIn",
            "billing",
            "assets",
            "tests",
            "org",
            "models",
            "agent",
        ):
            self.assertIn(group, raw)

    def test_every_expected_value_is_what_the_file_says(self):
        raw = json.loads(CONSTS_PATH.read_text(encoding="utf-8-sig"))
        for (group, key), value in EXPECTED.items():
            with self.subTest(key=f"{group}.{key}"):
                self.assertEqual(raw[group][key], value)

    def test_no_pattern_reads_digits_with_a_unicode_class(self):
        """A shared pattern reads digits as [0-9]: \\d and \\D read every script's digits in
        .NET and Python and only ASCII in JavaScript, so the halves would disagree."""
        raw = json.loads(CONSTS_PATH.read_text(encoding="utf-8-sig"))

        def patterns(node, trail):
            if isinstance(node, dict):
                for k, v in node.items():
                    yield from patterns(v, trail + [k] if k != "_" else None)
            elif isinstance(node, str) and trail and (trail[0] == "regex" or trail[-1].endswith("Regex")):
                yield ".".join(trail), node
            elif isinstance(node, list) and trail:
                for item in node:
                    yield from patterns(item, trail)

        for key, text in patterns(raw, []):
            with self.subTest(key=key):
                self.assertNotRegex(text, r"\\[dD]", f"{key} reads digits with a class that is not ASCII-only")

    def test_every_key_in_the_file_is_accounted_for(self):
        """A key added to consts.json without a line here is a key nobody agreed to."""
        raw = json.loads(CONSTS_PATH.read_text(encoding="utf-8-sig"))
        found = {(g, k) for g, body in raw.items() if isinstance(body, dict) for k in body if not k.startswith("_")}
        self.assertEqual(found, set(EXPECTED), "consts.json and this test disagree about its keys")


# The product's version, typed once in consts.json. The module manifest and the
# web package carry their own literal, so each is held to it here by name.
# MUST match Tests/Test-Consts.ps1's and web/src/shell/consts.test.ts's.
EXPECTED_VERSION = "1.11.0"


class OneVersion(unittest.TestCase):
    """A bump is one edit in three files, and a partial one fails naming the file left behind."""

    MANIFEST = PKG_ROOT / "Prompt20Toolkit" / "Prompt20Toolkit.psd1"
    PACKAGE = PKG_ROOT / "web" / "package.json"

    def test_the_contract_states_the_version(self):
        raw = json.loads(CONSTS_PATH.read_text(encoding="utf-8-sig"))
        self.assertEqual(raw["version"], EXPECTED_VERSION)
        self.assertRegex(raw["version"], r"^\d+\.\d+\.\d+$")
        self.assertEqual(C.version(), EXPECTED_VERSION)

    def test_the_one_top_level_value_is_the_version(self):
        raw = json.loads(CONSTS_PATH.read_text(encoding="utf-8-sig"))
        scalars = sorted(k for k, v in raw.items() if not k.startswith("_") and not isinstance(v, dict))
        self.assertEqual(scalars, ["version"])

    def test_the_module_manifest_carries_the_same_version(self):
        m = re.search(r"(?m)^\s*ModuleVersion\s*=\s*'([^']*)'", self.MANIFEST.read_text(encoding="utf-8-sig"))
        found = m.group(1) if m else None
        self.assertEqual(
            found,
            C.version(),
            f"Prompt20Toolkit/Prompt20Toolkit.psd1 says {found!r}, consts.json says {C.version()!r}",
        )

    def test_the_web_package_carries_the_same_version(self):
        found = json.loads(self.PACKAGE.read_text(encoding="utf-8-sig")).get("version")
        self.assertEqual(found, C.version(), f"web/package.json says {found!r}, consts.json says {C.version()!r}")


class ThisHalfReadsIt(unittest.TestCase):
    def test_the_accessors_return_the_contract_values(self):
        self.assertEqual(C.repository_url(), EXPECTED[("repository", "url")])
        self.assertEqual(C.stamp_closed(), EXPECTED[("stamps", "closed")])
        self.assertEqual(C.stamp_created(), EXPECTED[("stamps", "created")])
        self.assertEqual(C.token_pr_url(), EXPECTED[("tokens", "prUrl")])
        self.assertEqual(C.token_pr_review_heading(), EXPECTED[("tokens", "prReviewHeading")])
        self.assertEqual(C.token_previous_round(), EXPECTED[("tokens", "previousRound")])
        self.assertEqual(C.token_squash_phrase(), EXPECTED[("tokens", "squashPhrase")])
        self.assertEqual(C.token_posted(), EXPECTED[("tokens", "posted")])
        self.assertEqual(C.token_published_label(), EXPECTED[("tokens", "publishedLabel")])
        self.assertEqual(C.status_active(), EXPECTED[("status", "active")])
        self.assertEqual(C.status_in_progress(), EXPECTED[("status", "inProgress")])
        self.assertEqual(C.status_code_review(), EXPECTED[("status", "codeReview")])
        self.assertEqual(C.status_done(), EXPECTED[("status", "done")])
        self.assertEqual(C.folder_current(), EXPECTED[("folders", "current")])
        self.assertEqual(C.folder_archive(), EXPECTED[("folders", "archive")])
        self.assertEqual(C.folder_backlog(), EXPECTED[("folders", "backlog")])
        self.assertEqual(C.status_backlog(), EXPECTED[("status", "backlog")])
        self.assertEqual(C.folder_assets(), EXPECTED[("folders", "assets")])
        self.assertEqual(C.folder_milestones(), EXPECTED[("folders", "milestones")])
        self.assertEqual(C.folder_releases(), EXPECTED[("folders", "releases")])
        self.assertEqual(C.release_folders(), [EXPECTED[("folders", "releases")], EXPECTED[("folders", "milestones")]])
        self.assertEqual(C.stamp_cover(), EXPECTED[("stamps", "cover")])
        self.assertEqual(C.stamp_before(), EXPECTED[("stamps", "before")])
        self.assertEqual(list(C.cover_extensions()), EXPECTED[("assets", "coverExtensions")])
        self.assertEqual(C.cover_max_bytes(), EXPECTED[("assets", "coverMaxBytes")])
        self.assertEqual(C.review_file_name(), EXPECTED[("reviews", "fileName")])
        self.assertEqual(C.review_slug_separator(), EXPECTED[("reviews", "slugSetSeparator")])
        self.assertEqual(list(C.space_scoped_features()), EXPECTED[("features", "spaceScoped")])
        self.assertEqual(C.docs_readme(), EXPECTED[("docs", "readme")])
        self.assertEqual(list(C.test_halves()), EXPECTED[("tests", "halves")])
        self.assertEqual(C.test_legacy_half(), EXPECTED[("tests", "legacyHalf")])
        self.assertEqual(C.docs_root(), EXPECTED[("docs", "root")])
        self.assertTrue(C.re_docs_segment().match("CLI.md"))
        self.assertFalse(C.re_docs_segment().match(".."))
        self.assertEqual(C.docs_landing_url(), EXPECTED[("docs", "landingUrl")])
        self.assertEqual(C.renamed_spaces(), EXPECTED[("spaces", "renamed")])
        self.assertEqual(C.azure_demo_space(), EXPECTED[("spaces", "azureDemo")])
        self.assertEqual(C.visibility_public(), EXPECTED[("visibility", "public")])
        self.assertEqual(C.visibility_private(), EXPECTED[("visibility", "private")])
        self.assertEqual(C.visibility_unknown(), EXPECTED[("visibility", "unknown")])
        self.assertEqual(C.visibility_public_line(), EXPECTED[("visibility", "publicLine")])
        self.assertEqual(C.studio_thread_line(), EXPECTED[("studio", "threadLine")])
        self.assertTrue(C.re_studio_note_name().match("board-ideas.md"))
        self.assertEqual(C.studio_prompts_route(), EXPECTED[("studio", "promptsRoute")])
        self.assertEqual(C.studio_ledger_route(), EXPECTED[("studio", "ledgerRoute")])
        self.assertFalse(C.re_studio_note_name().match("../hub.json"))
        self.assertEqual(C.re_studio_thread().search("x\n> GitHub: https://github.com/o/r/issues/7\n").group(4), "7")
        self.assertEqual(C.design_id_key(), EXPECTED[("design", "idKey")])
        self.assertEqual(list(C.design_states()), EXPECTED[("design", "states")])
        self.assertEqual(list(C.design_outcomes()), EXPECTED[("design", "outcomes")])
        self.assertEqual(C.stamp_outcome(), EXPECTED[("stamps", "outcome")])
        self.assertEqual(C.design_docs_line(), EXPECTED[("design", "docsLine")])
        self.assertEqual(C.token_design(), EXPECTED[("tokens", "design")])
        self.assertEqual(C.token_spec(), EXPECTED[("tokens", "spec")])
        m = C.re_card_design_line().search(
            "# T\r\n> Design: [Board ideas](../../design/board-ideas.md) ee925272-9564-4816-8944-e6b39c86339c\r\n"
        )
        self.assertEqual(
            m.groups(), ("Design", "Board ideas", "../../design/board-ideas.md", "ee925272-9564-4816-8944-e6b39c86339c")
        )
        self.assertTrue(C.re_card_design_line().pattern.startswith("(?m)^>"))
        self.assertTrue(C.token_design().startswith(">") and C.token_spec().startswith(">"))
        self.assertEqual(
            C.re_design_docs().search("# S\n\n> Docs: docs/hub/design.md\n").group(1), "docs/hub/design.md"
        )
        self.assertTrue(C.re_design_id().match("ee925272-9564-4816-8944-e6b39c86339c"))
        self.assertFalse(C.re_design_id().match("EE925272-9564-4816-8944-e6b39c86339c"))  # lowercase only
        self.assertFalse(C.re_design_id().match("ee925272-9564-1816-8944-e6b39c86339c"))  # v4 only
        self.assertFalse(C.re_design_id().match("ee925272956448168944e6b39c86339c"))  # hyphenated
        self.assertEqual(C.rituals_route(), EXPECTED[("rituals", "route")])
        self.assertEqual(C.rituals_triage_route(), EXPECTED[("rituals", "triageRoute")])
        self.assertEqual(C.rituals_milestones_route(), EXPECTED[("rituals", "milestonesRoute")])
        self.assertEqual(C.rituals_releases_route(), EXPECTED[("rituals", "releasesRoute")])
        self.assertEqual(C.rituals_org_route(), EXPECTED[("rituals", "orgRoute")])
        self.assertEqual(C.rituals_org_presets_route(), EXPECTED[("rituals", "orgPresetsRoute")])
        self.assertEqual(C.rituals_ceremonies_file(), EXPECTED[("rituals", "ceremoniesFile")])
        self.assertEqual(C.rituals_vocabulary_file(), EXPECTED[("rituals", "vocabularyFile")])
        self.assertEqual(C.rituals_worker_label_prefix(), EXPECTED[("rituals", "workerLabelPrefix")])
        self.assertEqual(C.rituals_walk_label(), EXPECTED[("rituals", "walkLabel")])
        self.assertEqual(C.rituals_label_width(), EXPECTED[("rituals", "labelWidth")])
        self.assertEqual(C.rituals_text(), EXPECTED[("rituals", "text")])
        self.assertEqual(C.rituals_grains(), tuple(EXPECTED[("rituals", "grains")]))
        self.assertEqual(C.rituals_number_words(), tuple(EXPECTED[("rituals", "numberWords")]))
        self.assertEqual(C.rituals_work_head_regex(), EXPECTED[("rituals", "workHeadRegex")])
        self.assertEqual(C.rituals_work_thread_regex(), EXPECTED[("rituals", "workThreadRegex")])
        self.assertEqual(C.rituals_work_design_regex(), EXPECTED[("rituals", "workDesignRegex")])
        self.assertEqual(C.rituals_work_small_word_regex(), EXPECTED[("rituals", "workSmallWordRegex")])
        self.assertEqual(C.rituals_prose_fold_names(), EXPECTED[("rituals", "proseFoldNames")])
        self.assertEqual(C.rituals_dress_guards(), tuple(EXPECTED[("rituals", "dressGuards")]))
        self.assertEqual(C.rituals_dress_ref_regex(), EXPECTED[("rituals", "dressRefRegex")])
        self.assertEqual(C.rituals_dress_number_regex(), EXPECTED[("rituals", "dressNumberRegex")])
        self.assertEqual(C.rituals_dress_name_regex(), EXPECTED[("rituals", "dressNameRegex")])
        self.assertEqual(C.rituals_dress_pronoun_regex(), EXPECTED[("rituals", "dressPronounRegex")])
        self.assertEqual(C.rituals_motions(), tuple(EXPECTED[("rituals", "motions")]))
        self.assertEqual(C.rituals_release_states(), tuple(EXPECTED[("rituals", "releaseStates")]))
        self.assertEqual(C.rituals_release_carried(), EXPECTED[("rituals", "releaseCarried")])
        self.assertEqual(C.rituals_release_card_shipped(), EXPECTED[("rituals", "releaseCardShipped")])
        self.assertEqual(C.rituals_release_walk_failed(), EXPECTED[("rituals", "releaseWalkFailed")])
        self.assertEqual(C.rituals_release_hashes_unread(), EXPECTED[("rituals", "releaseHashesUnread")])
        self.assertEqual(C.rituals_suggest_shapes(), tuple(EXPECTED[("rituals", "suggestShapes")]))
        self.assertEqual(C.rituals_suggest_exclusions(), tuple(EXPECTED[("rituals", "suggestExclusions")]))
        self.assertEqual(C.rituals_suggest_owner_seat(), EXPECTED[("rituals", "suggestOwnerSeat")])
        self.assertEqual(C.rituals_corner_shapes(), tuple(EXPECTED[("rituals", "cornerShapes")]))
        self.assertEqual(C.rituals_team_sizes(), tuple(EXPECTED[("rituals", "teamSizes")]))
        self.assertEqual(C.rituals_team_size_default(), EXPECTED[("rituals", "teamSizeDefault")])
        self.assertEqual(C.rituals_room(), EXPECTED[("rituals", "room")])
        self.assertEqual(C.startwork_launch_env_flag(), EXPECTED[("startWork", "launchEnvFlag")])
        self.assertEqual(C.startwork_how_we_work_note(), EXPECTED[("startWork", "howWeWorkNote")])
        self.assertEqual(C.gh_read_limit_open_issues(), EXPECTED[("ghReads", "openIssues")])
        self.assertEqual(C.gh_read_limit_all_issues(), EXPECTED[("ghReads", "allIssues")])
        self.assertEqual(C.gh_read_limit_labels(), EXPECTED[("ghReads", "labels")])
        self.assertEqual(list(C.gh_repo_missing_markers()), EXPECTED[("ghReads", "repoMissing")])
        self.assertEqual(C.az_login_command(), EXPECTED[("signIn", "azCommand")])
        self.assertEqual(C.sign_in_env_field(), EXPECTED[("signIn", "envField")])
        self.assertEqual(C.re_ado_refusal_code().pattern, EXPECTED[("signIn", "refusalCodeRegex")])
        self.assertEqual(C.re_ado_refusal_status().pattern, EXPECTED[("signIn", "refusalStatusRegex")])
        self.assertEqual(C.re_ado_refusal_page().pattern, EXPECTED[("signIn", "refusalPageRegex")])
        # The one sign-in page rule is read ignoring case, as the CLI's Test-P20AdoSignInPage reads it.
        self.assertTrue(C.re_ado_refusal_page().flags & re.IGNORECASE)
        self.assertEqual(
            C.ado_connected_detail("acme"), EXPECTED[("signIn", "connectedDetail")].replace("{org}", "acme")
        )
        self.assertEqual(
            C.ado_unreachable_detail("acme"), EXPECTED[("signIn", "unreachableDetail")].replace("{org}", "acme")
        )
        self.assertEqual(C.ado_refusal_status_label(), EXPECTED[("signIn", "refusalStatusLabel")])
        self.assertEqual(C.ado_refusal_page_label(), EXPECTED[("signIn", "refusalPageLabel")])
        self.assertEqual(
            C.ado_refusal_next_step("x"),
            EXPECTED[("signIn", "refusalNextStep")]
            .replace("{azCommand}", EXPECTED[("signIn", "azCommand")])
            .replace("{slug}", "x")
            .replace("{doc}", EXPECTED[("signIn", "refusalDoc")]),
        )
        # The next step names the sign-in command through {azCommand}: the command is
        # typed once, in signIn.azCommand, and never retyped in a sentence.
        self.assertIn("{azCommand}", EXPECTED[("signIn", "refusalNextStep")])
        self.assertNotIn("az login", EXPECTED[("signIn", "refusalNextStep")])
        self.assertIn("{azCommand}", C.consts()["signIn"]["refusalNextStep"])
        self.assertNotIn("az login", C.consts()["signIn"]["refusalNextStep"])
        self.assertTrue(
            C.ado_refusal_next_step("x").startswith(f"sign in again ({C.az_login_command()}), check"),
            C.ado_refusal_next_step("x"),
        )
        self.assertNotIn("{", C.ado_refusal_next_step("x"))
        detail = C.ado_refusal_detail("acme", "TF400813", "x")
        self.assertTrue(detail.startswith("refused the sign-in (acme, TF400813) -- "), detail)
        self.assertEqual(
            C.tier_two_label(C.ado_refusal_tier_why("'x'", "TF400813")),
            EXPECTED[("signIn", "tierTwoLabel")].replace(
                "{why}", EXPECTED[("signIn", "refusalTierWhy")].replace("{space}", "'x'").replace("{code}", "TF400813")
            ),
        )
        self.assertEqual(C.bridge_refusal_exit_code(), EXPECTED[("bridge", "refusalExitCode")])
        self.assertEqual(C.usage_env_flag(), EXPECTED[("usage", "envFlag")])
        self.assertEqual(C.usage_burn_route(), EXPECTED[("usage", "burnRoute")])
        self.assertEqual(list(C.card_backup_suffixes()), EXPECTED[("cardFiles", "backupSuffixes")])
        self.assertEqual(list(C.card_kinds()), EXPECTED[("cardFiles", "kinds")])
        self.assertEqual(C.card_primary_kind(), EXPECTED[("cardFiles", "primaryKind")])
        self.assertEqual(list(C.card_not_suffixes()), EXPECTED[("cardFiles", "notSuffixes")])
        self.assertEqual(C.usage_readings_folder(), EXPECTED[("usage", "readingsFolder")])
        self.assertEqual(C.org_file(), EXPECTED[("org", "file")])
        self.assertEqual(C.org_roles_folder(), EXPECTED[("org", "rolesFolder")])
        self.assertEqual(C.org_presets_folder(), EXPECTED[("org", "presetsFolder")])
        self.assertEqual(C.consts()["org"]["steps"], EXPECTED[("org", "steps")])
        for key in (
            "roles",
            "roleDefaults",
            "changedSince",
            "portraits",
            "portraitCandidates",
            "portraitSeats",
            "executivePortraits",
        ):
            self.assertEqual(C.consts()["org"][key], EXPECTED[("org", key)])
        self.assertEqual(C.org_portraits(), tuple(EXPECTED[("org", "portraits")]))
        self.assertEqual(C.org_portrait_candidates(), tuple(EXPECTED[("org", "portraitCandidates")]))
        self.assertEqual(C.org_portrait_seats(), tuple(EXPECTED[("org", "portraitSeats")]))
        self.assertEqual(C.models_file(), EXPECTED[("models", "file")])
        self.assertEqual(C.model_agent_sources(), tuple(EXPECTED[("models", "agentSources")]))
        self.assertEqual(C.model_not_models(), tuple(EXPECTED[("models", "notModels")]))
        self.assertEqual(C.re_co_author_trailer().pattern, EXPECTED[("regex", "coAuthorTrailer")])
        trailer = "Fix\n\nCo-Authored-By: Claude Opus 5.5 <a@b>\r\nco-authored-by:  A Person  <p@q>\n"
        trailer += "Co-Authored-By: no email"
        names = [n.strip() for n in C.re_co_author_trailer().findall(trailer)]
        self.assertEqual(names, ["Claude Opus 5.5", "A Person"])
        self.assertEqual(C.re_assigned_seat().pattern, EXPECTED[("regex", "assignedSeat")])
        self.assertEqual(
            C.re_assigned_seat().match("opus (seat team-lead.alpha)").groups(), ("opus", "team-lead.alpha")
        )
        self.assertIsNone(C.re_assigned_seat().match("opus (for now)"))
        self.assertEqual(C.re_release_tag().pattern, EXPECTED[("regex", "releaseTag")])
        for name in ("v1.10.0", "1.10.0"):
            self.assertTrue(C.re_release_tag().match(name), name)
        for name in ("v1.10.0-rc.1", "1.10.0-rc.1", "V1.10.0"):
            self.assertIsNone(C.re_release_tag().match(name), name)
        self.assertEqual(C.stamp_agent(), EXPECTED[("stamps", "agent")])
        self.assertEqual(C.billing_text(), EXPECTED[("billing", "text")])
        self.assertEqual(C.webhook_recipient_types(), tuple(EXPECTED[("communication", "webhookRecipientTypes")]))
        self.assertEqual(C.deferred_recipient_types(), tuple(EXPECTED[("communication", "deferredRecipientTypes")]))
        self.assertEqual(C.pr_role_author(), EXPECTED[("prRoles", "author")])
        self.assertEqual(C.pr_role_reviewer(), EXPECTED[("prRoles", "reviewer")])

    def test_the_worker_rule_reads_the_contract(self):
        """The pane's worker chips and the standup read one prefix, not two."""
        from agent.ado import accounting

        self.assertEqual(accounting.WORKER_LABEL_PREFIX, C.rituals_worker_label_prefix())

    def test_the_flag_scope_rule_reads_the_contract(self):
        """config.SPACE_FEATURES is the file's list, not a tuple typed beside it."""
        from agent.core import config

        self.assertEqual(tuple(config.SPACE_FEATURES), C.space_scoped_features())
        source = (PKG_ROOT / "agent" / "core" / "config.py").read_text(encoding="utf-8")
        self.assertNotIn('SPACE_FEATURES = ("sprintAwareness",)', source)

    def test_the_patterns_compile_and_match_real_card_text(self):
        self.assertTrue(C.re_pr_url_line().search("# Card\nPR URL: https://dev.azure.com/x"))
        self.assertFalse(C.re_pr_url_line().search("# Card\nPR URL: not-a-url"))
        self.assertTrue(C.re_commit_bullet().search("Commits:\n- 80e2168 add grid"))
        self.assertFalse(C.re_commit_bullet().search("Commits:\n- (pending)"))
        # One group: findall returns the hashes, and their number is the lane rule's count.
        self.assertEqual(
            C.re_commit_bullet().findall("- 80e2168 a\n- `abcdef1234` b\n- (pending)"), ["80e2168", "abcdef1234"]
        )
        self.assertTrue(C.re_pr_review_heading().search("## PR Review Comments -- Round 2 (PR 35)"))
        m = C.re_closed_stamp_date().search("body\n**Closed:** 2026-09-17\n")
        self.assertEqual(m.group(1), "2026-09-17")

    def test_the_state_machine_agrees_with_the_contract(self):
        """parsers.py derives its vocabulary from the file, not from literals."""
        from agent.core import parsers

        self.assertEqual(
            set(parsers._STATUS_ORDER),
            {C.status_active(), C.status_in_progress(), C.status_code_review(), C.status_backlog()},
        )


class NoPythonSourceRetypesIt(unittest.TestCase):
    """The grep-based half of the guard, for the literals distinctive enough to grep.

    ``Active``, ``current`` and ``archive`` are ordinary English -- they appear
    as org statuses, week selectors and prose -- so a text search for them would
    report noise rather than drift. Those keys are held by the parity assertions
    above instead, which is the stronger check anyway: all three halves state the
    value they resolved.
    """

    GUARDED = [
        ("stamps.closed", "**Closed:**"),
        ("stamps.created", "**Created:**"),
        ("tokens.prUrl", "PR URL:"),
        ("tokens.prReviewHeading", "## PR Review Comments"),
        ("tokens.posted", "Posted:"),
        ("tokens.publishedLabel", "Published:"),
        ("tokens.previousRound", "> Previous round:"),
        ("regex.commitBullet", r"[0-9a-f]{7,}"),
        ("reviews.fileName", "review.md"),
        ("env.agentPort", "P20_AGENT_PORT"),
        ("env.testRunMarker", "P20_TEST_RUN"),
        ("env.standupAsOf", "P20_STANDUP_AS_OF"),
        ("env.activeSpace", "P20_ACTIVE_SPACE"),
        ("env.features", "P20_FEATURES"),
        ("stamps.due", "**Due:**"),
        ("stamps.cover", "**Cover:**"),
        ("stamps.before", "**Before:**"),
        ("stamps.outcome", "**Outcome:**"),
        # The role words are ordinary English; their quoted form in code is not.
        ("prRoles.author", '"Author"'),
        ("prRoles.reviewer", '"Reviewer"'),
        ("stamps.from", "**From:**"),
        ("stamps.release", "**Release:**"),
        ("stamps.milestone", "**Milestone:**"),
        ("stamps.agent", "**Agent:**"),
        ("studio.threadLine", "GitHub:\\s*(https"),
        ("rituals.workerLabelPrefix", "Routed to"),
        ("rituals.text.queueHeading", "Waiting on you"),
        ("rituals.text.queueEmpty", "Nothing is waiting on you."),
        # Quoted: "has nothing in flight" is ordinary English in /env's tier note.
        ("rituals.text.todayEmpty", '"nothing in flight"'),
        ("rituals.text.yesterdayEmpty", '"nothing closed"'),
        ("rituals.text.noWorkers", "No worker labels in this Space."),
        ("rituals.route", "/api/ritual/standup"),
        ("studio.promptsRoute", "/api/studio/prompts"),
        ("studio.ledgerRoute", "/api/studio/ledger"),
        ("rituals.text.workBlockers", "{n} to walk"),
        ("rituals.text.proseBlockersNone", "No blockers."),
        # A slot with nothing beside one with something: standup.py reads the lines from rituals.text.
        ("rituals.text.proseYesterdayNone", "Yesterday I picked up where I left off."),
        ("rituals.text.proseTodayNone", "Today I'll pick up the next item from the board."),
        # The turn's frame: standup.py reads it from rituals.text.
        ("rituals.text.turnOpen", "Good morning."),
        ("rituals.text.turnClose", "That's it for me."),
        # The chair's own turn: standup.py reads it from rituals.text.
        ("rituals.text.chairTodayNone", "Today I'll keep the board moving."),
        ("rituals.text.proseYesterday", "Yesterday I closed"),
        ("visibility.publicLine", "This repository is public"),
        # The /env field for StartWork's launch: served through startwork_launch_env_flag().
        ("startWork.launchEnvFlag", "startWorkLaunch"),
        # The Space's how-we-work note: read through startwork_how_we_work_note().
        ("startWork.howWeWorkNote", "agentic/how-we-work.md"),
        # Claude Code usage: served through usage_env_flag() and usage_burn_route().
        ("usage.envFlag", "claudeUsage"),
        # A release read's two sentences: read through rituals_release_walk_failed() and its twin.
        ("rituals.releaseWalkFailed", "could not be read, so a card that shipped there is not recognised"),
        ("rituals.releaseHashesUnread", "could not be asked about some cards' commits"),
        # The org chart's file name: served through org_file(), never typed.
        ("org.file", "org.json"),
        # The model map's path: served through models_file(), never typed.
        ("models.file", "Config/models.json"),
        # The ids no model produced: read through model_not_models(), never typed.
        ("models.notModels", "<synthetic>"),
        # The trailer's key: read through re_co_author_trailer(), never typed into a pattern.
        ("regex.coAuthorTrailer", "Authored-By:"),
        # The release tag's shape: read through re_release_tag(), never typed.
        ("regex.releaseTag", r"\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$"),
        # The gh read limits: served through gh_read_limit_*(), never typed as a --limit.
        ("ghReads.labels", '"--limit", "200"'),
        ("ghReads.openIssues", '"--limit", "100"'),
        ("ghReads.allIssues", '"--limit", "300"'),
        ("usage.burnRoute", "/api/usage/burn"),
        # The sign-in command: said through az_login_command(), never typed in a hint.
        ("signIn.azCommand", "az login --allow-no-subscriptions"),
        # A refused sign-in's words and code: read through the ado_refusal_*() accessors, never typed.
        ("signIn.refusalNextStep", "or az devops login with a personal access token"),
        ("signIn.refusalDoc", "Signing in with a personal Microsoft account"),
        ("signIn.refusalCodeRegex", "TF400813|AADSTS"),
        # The Tier line and a refused sign-in's reason: read through tier_two_label() and ado_refusal_tier_why().
        ("signIn.tierTwoLabel", "Working from your cards (Tier 2) --"),
        ("signIn.refusalTierWhy", "is active but Azure DevOps refused"),
        # The tracker row's answered and unanswered sentences: read through ado_connected_detail()
        # and ado_unreachable_detail(), never typed.
        ("signIn.connectedDetail", "connected ("),
        ("signIn.unreachableDetail", "unreachable ("),
        ("usage.unpricedPhrase", "not counting"),
        # Daily's window sentences: the route reads them through billing_text().
        ("billing.text.halfWindow", "-Since and -Until go together"),
        ("billing.text.notADay", "is not a day: yyyy-MM-dd"),
        # The Tracker line's sentences: agent/solitaire/tracker.py reads them through rituals_text().
        ("rituals.text.trackerTier", "The tracker is not reachable from here"),
        ("rituals.text.trackerNotGitHub", "reads a GitHub Space's issues"),
        ("rituals.text.trackerReadFailed", "The tracker read failed"),
        # A repository gh cannot read: accounting.py reads the words through gh_repo_missing_markers().
        ("ghReads.repoMissing", "could not resolve to a repository"),
    ]

    # The allowlist, and why each entry is on it:
    #   agent/core/consts.py -- the reader. It names keys, not values.
    #   Tests/                -- the tests, which must state the values to check them.
    # Comments and docstrings are skipped everywhere rather than whole files
    # being excused: explaining a literal is fine, comparing against one is not.
    ALLOWED = {"agent/core/consts.py"}

    @staticmethod
    def spans_tokens(value):
        """True for a guarded value that is a list of two or more string literals
        (``"--limit", "200"``): no one token holds it, so it is matched against
        the code of a logical line instead."""
        try:
            node = ast.parse("(" + value + ")", mode="eval").body
        except SyntaxError:
            return False
        return isinstance(node, ast.Tuple) and len(node.elts) > 1

    @classmethod
    def offending_literals(cls, source, filename="<source>"):
        """(line, key) for each guarded value inside the code of ``source``.

        The split is by token, not by the shape of a line: a STRING token (and an
        f-string's literal part, where the tokenizer makes one) is code unless it
        is a docstring; a COMMENT is prose. Whatever the statement around it --
        a return, a yield, a bare expression -- a guarded literal in code is a hit.
        A value that is itself a list of literals is matched against the source
        of each logical line with comments and docstrings taken out. Limit: a
        value spread across implicit concatenation (two adjacent literals) is
        not seen, and nor is one built at run time. ``filename`` names the file
        in a parse or tokenize error.
        """
        docs = []
        for node in ast.walk(ast.parse(source, filename=filename)):
            if isinstance(node, (ast.Module, ast.ClassDef, ast.FunctionDef, ast.AsyncFunctionDef)):
                first = node.body[0] if node.body else None
                if (
                    isinstance(first, ast.Expr)
                    and isinstance(first.value, ast.Constant)
                    and isinstance(first.value.value, str)
                ):
                    docs.append(((first.lineno, first.col_offset), (first.end_lineno, first.end_col_offset)))
        string_kinds = {tokenize.STRING}
        middle = getattr(tokenize, "FSTRING_MIDDLE", None)
        if middle is not None:
            string_kinds.add(middle)
        src_lines = source.splitlines()
        hits = []
        logical = []  # (start_line, text) pieces of the current logical line's code
        prev_end = None
        try:
            for tok in tokenize.generate_tokens(io.StringIO(source).readline):
                if tok.type in (tokenize.NEWLINE, tokenize.ENDMARKER):
                    if logical:
                        text, first_line = "".join(t for t, _ in logical), logical[0][1]
                        hits += [
                            (first_line, key) for key, value in cls.GUARDED if cls.spans_tokens(value) and value in text
                        ]
                    logical, prev_end = [], None
                    continue
                if tok.type in (tokenize.COMMENT, tokenize.NL, tokenize.INDENT, tokenize.DEDENT):
                    continue
                if any(lo <= tok.start and tok.end <= hi for lo, hi in docs):
                    continue
                if prev_end is not None:
                    same = prev_end[0] == tok.start[0]
                    gap = src_lines[tok.start[0] - 1][prev_end[1] : tok.start[1]] if same else " "
                    logical.append((gap, tok.start[0]))
                logical.append((tok.string, tok.start[0]))
                prev_end = tok.end
                if tok.type in string_kinds:
                    for key, value in cls.GUARDED:
                        if not cls.spans_tokens(value) and value in tok.string:
                            hits.append((tok.start[0], key))
        except tokenize.TokenError as err:
            raise ValueError(f"{filename}: {err}") from err
        return sorted(set(hits))

    def test_no_runtime_python_carries_a_contract_literal(self):
        offenders = []
        for py in sorted((PKG_ROOT / "agent").rglob("*.py")):
            rel = py.relative_to(PKG_ROOT).as_posix()
            if rel in self.ALLOWED:
                continue
            source = py.read_text(encoding="utf-8")
            lines = source.splitlines()
            for line, key in self.offending_literals(source, rel):
                offenders.append(f"{rel}:{line}  ({key})  {lines[line - 1].strip()[:80]}")
        self.assertEqual(offenders, [], "\n".join(offenders))

    def test_the_guard_flags_a_literal_whatever_the_line_around_it(self):
        token = "**Closed:**"
        for name, src in {
            "return": f'def f():\n    return "{token}"\n',
            "yield": f'def f():\n    yield "{token}"\n',
            "f-string": 'def f(day):\n    return f"Posted: {day}"\n',
            "bare expression": f'x = 1\n"{token}"\n',
            "single quotes": f"x = None\nf'{token}'\n",
        }.items():
            with self.subTest(name):
                self.assertTrue(self.offending_literals(src), name)

    def test_a_literal_list_is_flagged_in_code_and_not_in_prose(self):
        flagged = 'args = ["gh", "issue", "list", "--limit", "200"]\n'
        self.assertEqual([k for _, k in self.offending_literals(flagged)], ["ghReads.labels"])
        split = 'args = [\n    "gh",\n    "--limit", "100",\n]\n'
        self.assertEqual([k for _, k in self.offending_literals(split)], ["ghReads.openIssues"])
        for src in (
            'def f():\n    """Pass "--limit", "200" to gh."""\n',
            'args = []  # "--limit", "200"\n',
        ):
            self.assertEqual(self.offending_literals(src), [])

    def test_code_beside_a_docstring_on_its_line_is_still_code(self):
        src = 'def f(): """Prose."""; return "**Closed:**"\n'
        self.assertEqual([k for _, k in self.offending_literals(src)], ["stamps.closed"])

    def test_a_file_that_fails_to_parse_names_itself(self):
        with self.assertRaises(SyntaxError) as caught:
            self.offending_literals("def (:\n", "agent/broken.py")
        self.assertEqual(caught.exception.filename, "agent/broken.py")

    def test_every_guarded_value_can_match_in_code(self):
        for key, value in self.GUARDED:
            with self.subTest(key=key):
                if self.spans_tokens(value):
                    line = f"x = [{value}]\n"
                else:
                    line = f'x = r"{value}"\n' if "\\" in value else f"x = {value!r}\n"
                self.assertIn(key, [k for _, k in self.offending_literals(line)], value)

    def test_the_guard_lets_prose_name_a_literal(self):
        token = "**Closed:**"
        for name, src in {
            "function docstring": f'def f():\n    """Writes {token} first."""\n    return 1\n',
            "module docstring": f'"""The {token} stamp."""\nx = 1\n',
            "class docstring": f'class C:\n    """{token}"""\n',
            "comment": f"x = 1  # {token}\n",
        }.items():
            with self.subTest(name):
                self.assertEqual(self.offending_literals(src), [], name)

    def test_a_string_after_the_docstring_is_still_code(self):
        src = 'def f():\n    """Prose."""\n    return "**Closed:**"\n'
        self.assertEqual([k for _, k in self.offending_literals(src)], ["stamps.closed"])


class TheDockerPageCarriesTheAgentsHeaders(unittest.TestCase):
    """The agent adds consts.json's headers itself; nginx repeats them for the
    page the Docker image serves, in a template that cannot read the file."""

    def test_the_nginx_template_states_each_one_word_for_word(self):
        template = (PKG_ROOT / "web" / "nginx.conf.template").read_text(encoding="utf-8")
        for name, value in C.consts()["agent"]["responseHeaders"].items():
            self.assertIn(f'add_header {name} "{value}" always;', template)

    def test_a_skin_is_framable_by_its_own_origin_and_the_page_by_nothing(self):
        """Skins are only drawn in an iframe; everything else refuses to be framed."""
        template = (PKG_ROOT / "web" / "nginx.conf.template").read_text(encoding="utf-8")
        agent = C.consts()["agent"]
        start = template.index(f"location {agent['framablePrefix']} {{")
        skin = template[start : template.index("}", start)]
        page = template[template.index("location / {") :]
        for name, value in {**agent["responseHeaders"], **agent["framableHeaders"]}.items():
            self.assertIn(f'add_header {name} "{value}" always;', skin)
        self.assertIn("frame-ancestors 'self'", agent["framableHeaders"]["Content-Security-Policy"])
        self.assertEqual(agent["framableHeaders"]["X-Frame-Options"], "SAMEORIGIN")
        self.assertIn('add_header X-Frame-Options "DENY" always;', page)
        self.assertIn("frame-ancestors 'none'", page)

    def test_the_template_drops_a_name_that_is_not_this_machine(self):
        template = (PKG_ROOT / "web" / "nginx.conf.template").read_text(encoding="utf-8")
        self.assertIn("listen 5173 default_server;\n    return 444;", template)

    def test_a_refresh_of_a_route_that_is_also_a_folder_draws_the_app(self):
        """/lounge is a route and a real folder (the skins). A try_files that
        names $uri/ redirects it to add a slash, then refuses the folder; and an
        absolute redirect names the port nginx listens on in the container, not
        the one the host publishes. No route is a folder with an index."""
        template = (PKG_ROOT / "web" / "nginx.conf.template").read_text(encoding="utf-8")
        code = "\n".join(line.split("#", 1)[0] for line in template.splitlines())
        rules = re.findall(r"try_files[^;]*;", code)
        self.assertEqual(rules, ["try_files $uri /index.html;"] * 2)
        self.assertIn("absolute_redirect off;", code)
        public = PKG_ROOT / "web" / "public"
        self.assertEqual(sorted(str(p.relative_to(public)) for p in public.rglob("index.html")), [])


class TheAgentListensOnTheLoopbackOnly(unittest.TestCase):
    """The agent has no authentication of its own: its bind address is the boundary.

    docs/ARCHITECTURE.md, "Trust model". The host is a cross-half literal
    (``agent.bindHost``); the one place the agent is started reads it, and the
    one other place a port is published binds the same interface.
    """

    START_AGENT = PKG_ROOT / "Scripts" / "Start-Agent.ps1"
    COMPOSE = PKG_ROOT / "web" / "docker-compose.yml"

    VITE_CONFIG = PKG_ROOT / "web" / "vite.config.ts"
    DEFAULT_CONFIG = PKG_ROOT / "config.default.json"

    # A key that would name an interface. ``address`` is not here on purpose: a
    # Space's ``address`` is a tracker's, not a listener's.
    INTERFACE_KEY = re.compile(r"^(host|hostname|bind\w*|listen\w*|interface|iface)$", re.IGNORECASE)

    def test_the_contract_names_a_loopback_host(self):
        self.assertIn(C.agent_bind_host(), ("127.0.0.1", "localhost"))

    def test_the_contract_host_is_a_loopback_address_and_never_a_wildcard(self):
        host = C.agent_bind_host()
        self.assertNotIn(host, ("", "0.0.0.0", "::", "*"), "a wildcard publishes the agent on every interface")
        if host != "localhost":
            addr = ipaddress.ip_address(host)
            self.assertTrue(addr.is_loopback, f"{host} is not a loopback address")
            self.assertFalse(addr.is_unspecified)

    def test_the_default_comes_from_the_one_contract_file_and_not_a_copy(self):
        # Read the file the launcher reads, with no help from the loader under
        # test: the value the launcher passes is exactly this key's.
        raw = json.loads(CONSTS_PATH.read_text(encoding="utf-8-sig"))
        self.assertEqual(raw["agent"]["bindHost"], C.agent_bind_host())
        self.assertIn(raw["agent"]["bindHost"], ("127.0.0.1", "localhost"))

    def test_no_setting_in_the_shipped_config_names_an_interface(self):
        # config.default.json is what every merge starts from and what the
        # settings schema is derived from, so a key that is not here is not one
        # a person can set. The only network keys are a port and CORS origins.
        found = []

        def walk(node, path):
            if isinstance(node, dict):
                for key, value in node.items():
                    if self.INTERFACE_KEY.match(key):
                        found.append(".".join(path + [key]))
                    walk(value, path + [key])
            elif isinstance(node, list):
                for i, value in enumerate(node):
                    walk(value, path + [str(i)])

        walk(json.loads(self.DEFAULT_CONFIG.read_text(encoding="utf-8-sig")), [])
        self.assertEqual(found, [], "a setting that names an interface could widen the agent's bind")

    def test_the_launcher_takes_no_host_parameter_and_the_verb_advertises_none(self):
        text = self.START_AGENT.read_text(encoding="utf-8-sig")
        param = re.search(r"^param\((.*?)^\)", text, re.MULTILINE | re.DOTALL)
        self.assertIsNotNone(param, "Start-Agent.ps1 has a param() block")
        self.assertNotRegex(param.group(1), r"(?i)\$\w*(host|bind|listen|interface)\w*\b")
        config = json.loads(self.DEFAULT_CONFIG.read_text(encoding="utf-8-sig"))
        agent = json.dumps(config["commands"]["Agent"]["switches"]) + config["commands"]["Agent"]["usage"]
        self.assertNotRegex(agent, r"(?i)-(host|bind\w*|listen|interface)\b")

    def test_the_azure_demo_constant_names_a_space_the_shipped_config_declares(self):
        """spaces.azureDemo is typed in consts.json and the Space in config.default.json,
        and nothing else ties them. The web's Prompt Poet offer reads the constant and
        means the shipped sample: an example, local, with no address of its own."""
        shipped = json.loads((PKG_ROOT / "config.default.json").read_text(encoding="utf-8"))
        slug = C.azure_demo_space()
        match = [sp for sp in shipped["spaces"] if sp.get("slug") == slug]
        self.assertEqual(
            len(match), 1, f"consts.json spaces.azureDemo is '{slug}', which config.default.json does not declare"
        )
        self.assertIs(match[0].get("example"), True)
        self.assertEqual(match[0].get("status"), "local")
        self.assertFalse(match[0].get("org"))

    def test_the_dev_server_sets_no_host(self):
        # Vite listens on localhost when it is given none. A `host:` here would
        # be the one line that publishes the UI, so it is absent on purpose.
        text = self.VITE_CONFIG.read_text(encoding="utf-8")
        lines = [ln for ln in text.splitlines() if not ln.strip().startswith(("//", "*", "/*"))]
        code = "\n".join(lines)
        self.assertNotRegex(code, r"(?m)^\s*host\s*:")
        package = json.loads((PKG_ROOT / "web" / "package.json").read_text(encoding="utf-8-sig"))
        for name, command in package["scripts"].items():
            self.assertNotRegex(command, r"--host\b", f"npm script {name!r} widens the dev server")

    def test_the_launcher_hands_uvicorn_the_contract_host(self):
        text = self.START_AGENT.read_text(encoding="utf-8-sig")
        code = [ln for ln in text.splitlines() if not ln.strip().startswith("#")]
        self.assertTrue(
            any(re.match(r"\s*\$bindHost\s*=\s*\(Get-P20Consts\)\.agent\.bindHost\s*$", ln) for ln in code),
            "Start-Agent.ps1 must read the host from consts.json agent.bindHost",
        )
        starts = [ln for ln in code if "'uvicorn'" in ln]
        self.assertEqual(len(starts), 1, "the agent is started in exactly one place")
        m = re.search(r"'--host',\s*(\S+?),\s*'--port'", starts[0])
        self.assertIsNotNone(m, "the uvicorn argument list names --host")
        self.assertEqual(m.group(1), "$bindHost", "--host is the contract's host, never a literal")

    def test_the_docker_image_publishes_its_port_on_the_loopback_only(self):
        text = self.COMPOSE.read_text(encoding="utf-8-sig")
        ports = re.findall(r'^\s*-\s*"([^"]+:\d+:\d+)"\s*$|^\s*-\s*"(\d+:\d+)"\s*$', text, re.MULTILINE)
        published = [a or b for a, b in ports]
        self.assertTrue(published, "docker-compose.yml publishes a port")
        for spec in published:
            self.assertTrue(
                spec.startswith(C.agent_bind_host() + ":"),
                f"published port {spec!r} must name the loopback host, not every interface",
            )


if __name__ == "__main__":
    unittest.main(verbosity=2)
