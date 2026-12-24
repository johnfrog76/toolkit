# `<org>/current/`, `<org>/backlog/` and `<org>/archive/` — the card

One file per piece of work, and the file is the record. This document is the shape's owner. It is the
**data model of the product**: every verb writes or reads this file, the agent serves it as fields, the
board draws it, and Daily is built from it. This is where a reader starts; the documents that own a
part of it keep their subjects and are linked from here -- `docs/CLI.md` (state, dates, bytes),
`AGENTS.md` (the id rule, the links), `consts.json` (the
tokens) and the templates.

**A card is a prompt.** It is called a prompt file because an agent works from it, and a card because a
person plans, tracks and accounts with it. Same file. "Custom" is not a concept in the code: a card that
did not come from Azure DevOps is a card with no link on it, and nothing else about it differs.

## Where it lives

```text
<promptsRoot>/                     the hub -- config's promptsRoot, never this repo's parent folder
  hub.json                         the hub's own orgs and folder names (optional)
  <promptsFolder>/                 one per org -- spaces[].promptsFolder, e.g. demo/
    current/                       cards in flight
      214-search-returns-duplicates.prompt.md
      Spike-K7M2-photo-import.prompt.md
    backlog/                       cards planned, not yet in play -- where NewPrompt writes unless -Now (never on an Azure DevOps Space)
      Task9QHT-cache-the-thumbnails.prompt.md
    archive/                       cards that are done
      198-fix-the-export.prompt.md
      198-fix-the-export-r1.prompt.md      an earlier round of the same card
    assets/                        what a card keeps that is not text -- see "A card's pictures"
      214/before.png  214/cover.png
```

- `current`, `archive` and `backlog` are `consts.json` `folders` -- a contract, not configuration.
  `backlog/` is a SPACE's folder only: a hub-root sibling (`growth/`, `manager/`) has none.
- **A card travels one way**: `backlog/` -> `current/` -> `archive/`, and nothing ever overwrites a card
  in any folder. A planned card is pulled into `current/` by `Move -To Active` or by its first commit or
  pull request; a card leaves for `archive/` through `Archive`, from `current/` or `backlog/`. The one way
  back is an Active card with nothing threaded, `Move -To Backlog` ("State is derived, never stored",
  below). Work that comes back is a NEW card; `Archive` keeps every round as `-r1`, `-r2`
  (matched by the card's ID, so a retitled card is still the same card and each round keeps its own slug)
  (AGENTS.md, "`current/` is protected").
  A card that is a relative link to a file inside the hub is linked again in `archive/`, its target re-written
  relative to the archive folder's real path, so it still resolves and takes the `**Closed:**` stamp; an
  absolute target is moved as it is (`docs/hub/README.md`, "The hub's folders are read in place").
- **Where the file is decides whether it is open.** A card in `archive/` is Done whatever it says inside,
  and a card in `backlog/` is Backlog -- planned, not in play -- whatever it says inside.
- **A card folder is read in place.** The board, a card's page, every other agent route and the terminal's
  verbs read a card only where its real path is inside the hub, so a card, or a card folder, that is a link
  leading out of the hub is not on the board and not in `Status`, and a verb that is asked for it by id or
  name names the link and finds no card. Nothing is written through such a link: `Archive` refuses an
  `archive/` that leads out of the hub, and the relink pass skips a folder that does
  ([the hub](README.md), "The hub's folders are read in place, by one rule in both halves").
- **`Sync` and the links treat `backlog/` as a card folder like the other two**: `Archive -Relink` and
  `Sync`'s link repair walk it (`Get-P20CardFolders`), and a card's `**Cover:**` resolves from it, because
  `assets/` is the card folder's sibling whichever folder that is.

## The filename

```text
[<type prefix>]<id>-<slug>.prompt.md
```

| Part | Rule |
| --- | --- |
| type prefix | From `workItemTypes.<Type>.filePrefix` in config, matched ignoring case in ASCII letters only (`TASK139` reads, a name with the Kelvin sign for the `k` does not): `US-`, `Task`, `Feat-`, `Spike-`, and **nothing** for a Bug. House style, from ~180 archived cards -- config, not code |
| id | **A string.** A work item number (`214`: ASCII digits only, and within the signed 64-bit range -- digits of another script, or a number past it, make the file no card), or the four-character id of a card with no work item (`K7M2`: uppercase, at least one letter and one digit, from an alphabet with no look-alikes). `consts.json` `regex.cardId` |
| slug | The title, lower-cased and dashed. Decoration: nothing parses it |

**One rule reads an id out of a filename** -- `Scripts/Resolve-CardName.ps1` (`Get-P20CardId`), mirrored by
`card_id()` in `agent/core/parsers.py` and held to it by one shared table,
`Tests/fixtures/parsers/card-ids.json`. A file with no id by that rule **is not a card**: it is never
billed, and the status route serves it with `id: null` and no `type` -- it is still LISTED, because a
folder read does not hide a person's file from them. An id is never a substring: `39` does
not match `Task139` (AGENTS.md, "An id is not a substring").

**An id may name its repository.** Issue numbers repeat across repositories, so on a GitHub Space
every verb that takes an id also takes `<repo>#<n>` (`toolkit#12`) or `<owner>/<repo>#<n>`. A card's
repository is the `owner/repo` of the GitHub issue URL on its `**ADO Link:**` line, read ignoring
case; a card with no such link has no repository, and only a bare number reaches it. `<repo>#<n>`
matches the id exactly, drops the cards whose link names another repository, and never falls to the
partial-name reading. A bare number keeps working: where it matches more than one card the verb
refuses, interactive or not, naming each as `<file> (<owner/repo>)` or `<file> (no repository)`. The
form is read in one place, `Resolve-P20CardArgument` (`Scripts/Resolve-CardName.ps1`), and only on a
GitHub Space: on Azure DevOps and on a local Space `x#12` is not an id and reads as it always did.
A Space with one repository behaves as before, and `<repo>#<n>` there has to name that repository.

**A card file is one rule too.** For the Backlog, Releases and the standup alike (the CLI and the agent), a card file is
any file in a Space's folder whose name does not start with `.`, is neither a backup copy nor a picture, and carries an id by the
rule above: the extension does not decide, so a card kept as `.txt`, or with none, is read like an `.md` one.
**A backup copy is never a card.** A name that ends, ignoring case, in one of `consts.json` `cardFiles.backupSuffixes`
(`~`, `.orig`, `.bak`, `.rej`, `.swp`, `.tmp`) is what a merge tool or an editor leaves beside the original --
`141-x.md.orig` carries the card's id and is not the card -- so Status, Dashboard's current list, the standup
(`Standup` and `GET /api/ritual/standup`, in `current/` and in `archive/`), the Backlog, Releases and the card-argument
resolver (`Archive 141` and every verb that takes an id) skip it. **A picture Cover can attach is never a card.** A name that ends, ignoring case, in `.` and one of `consts.json` `assets.coverExtensions`
(`png`, `jpg`, `jpeg`, `webp`, `gif` -- Cover's own list, not typed a second time) carries a card's id and is not the card,
so `Task139-diagram.png` beside `Task139-x.prompt.md` never makes `139` ambiguous. The tests are
`Test-P20BackupFileName` and `Test-P20ImageFileName`, joined by `Test-P20NotCardFileName`, and `is_backup_file()`,
`is_image_file()` and `is_non_card_file()`. Adding a type to Cover's list therefore also stops a file of that type counting
as a card. A picture named for a card stays where it is when the card is archived. The rule is `Test-P20CardFileName` (`Scripts/Resolve-CardName.ps1`), mirrored by `is_card_file()` in
`agent/core/parsers.py` and held to it by one shared table, `Tests/fixtures/parsers/card-files.json`. The
order files in `releases/` and `milestones/` are not cards and stay `.md`.

The verbs that act on a card you name read every card file by the same rule, whatever its extension: `Plan`, `Route`,
`StartWork`, `Tag`, `Move`, `ThreadHash` (named, or finding the card from the branch), `NewPR`, `PublishPR`, `GetPRComments`,
`ReplyPR`, `CloseItem` (with no id), `Land`, `Archive` (its already-archived check too), `Cover`, `Billable` and
`NewItem -FromCard`, the link repair `Sync` and `Archive -Relink` run, and the card counts `NewSpace`, `RetireSpace` and
`RemoveSpace` print. A card kept as `.txt`, or with no extension, is found, shipped, closed, landed, archived and given a cover
as an `.md` one is, and `Plan`'s order reads (ranked, unranked, stale) list it. A verb that writes a new card still writes `.md`.
No verb keeps a list of extensions of its own: each lists the folder without a filter and keeps the files `Test-P20CardFileName`
accepts (`Select-P20CardFiles`, `Scripts/Resolve-CardName.ps1`).

**One id can name several files.** A text log of a test run named for a card (`TaskCG9H-run1-009f8b85.txt` beside
`TaskCG9H-release-v1-11-0.prompt.md`) carries the card's id, so by the rule it is a card file too. A verb that has to choose one
file reads the folders in the order it always did -- `current/` and `backlog/` before `archive/`, so the card in play outranks
anything archived -- and, within one folder, prefers the tool's own: where a `.prompt.md` file carries the id, only the
`.prompt.md` files carry it, and a file in another format counts for an id no `.prompt.md` file carries. Chosen per id, so one
card kept as `.txt` beside others is not touched by it. A folder of `.prompt.md` cards therefore reads exactly as it did, and
two files of the same id and no `.prompt.md` among them are still refused as ambiguous, naming each.

**Archive's rounds count `.prompt.md` and `.md` copies only.** The `-r1`, `-r2` numbering of archived copies of a card counts
the archived files of the same id named `.prompt.md` or `.md`. A log or a picture or any other file that carries the id is not a
round, never renumbers one and never makes the card read as "already archived" while it is in `current/`. A card kept as
`.txt` or with no extension is archived under its own name and extension, and its own earlier rounds (`-r1`, same name and
extension) are counted too, so a second round never lands on the first. An earlier `.md` copy keeps its own extension when
it is renamed `-r1`.

## Inside the file

Three parts, in this order. Only the first and the last are parsed; the middle is for people and agents.

### 1. The heading -- type, id and name

```markdown
# Bug 214: Search returns duplicates when tags overlap
```

`# <Type> <id>: <name>`. **The heading is the record of a card's TYPE** -- the filename prefix is only a
filing convention. The type is matched against the configured `workItemTypes` names, so a team's own type
(`Chore`) is known once config names it. A leading emoji is ignored. A file whose heading does not fit
still has a `title`; it has no `type` and no `name`.

### 2. The sections -- by type, from the template

| Type | Template | Sections, in order |
| --- | --- | --- |
| Bug | `Bug.template.md` | Branch; Git; Repro; Summary; File Changes; Described Changes; Acceptance Criteria; Progress; Questions / Blockers |
| Task | `Task.template.md` | Branch; Git; Context; Summary; Described Changes; Implementation Details; Acceptance Criteria; Questions / Blockers |
| User Story | `UserStory.template.md` | Branch; Git; Summary; Scope; Implementation Details; Described Changes; Acceptance Criteria; Verification; Progress; Questions / Blockers |
| Feature | `Feature.template.md` | Branch; Git; Work Item Info; Summary; Scope; Described Changes; Implementation Details; Acceptance Criteria; Progress; Questions / Blockers |
| Spike | `Spike.template.md` | Branch; Git; Summary; Question; Findings; Recommendation; Done when; Questions / Blockers |
| Meeting | `Meeting.template.md` | Branch; Git; When; Where; Who; Purpose; Notes; Outcomes; Follow-ups; Questions / Blockers -- a meeting you ATTENDED, written after the fact (`NewPrompt -Date` puts `**Created:**` on the day it was); a meeting you RUN is the Meeting Agenda Planner's, under `manager/` |

`## Context` (a Task) and `## Summary` (everything else) start with a description: the work item's own,
for a card made from an id; the text passed to **`NewPrompt -Title ... -Description <text>`**, for a
card made offline; `(TBD)` when neither gave one. Multi-line text is kept exactly. This is not a parsed
token -- it is prose a person edits like the rest of the section.

Sections are documents, not a schema: nothing fails if one is missing or renamed, **except the things
below, which ARE parsed wherever they appear in the file.**

| What | Exactly | Who writes it | What reads it |
| --- | --- | --- | --- |
| A commit | a bullet that starts with a 7+ character hex hash: `- a41c2e9 message`. **Its own line** -- an inline or comma-separated list is not seen. `regex.commitBullet` | `ThreadHash`, under `## Git` / `Commits:` | state: **In Progress** |
| The pull request | a line that starts `PR URL: https://`. `tokens.prUrl` | `NewPR`, `GetPRComments` | state: **Code Review**; the card's `pr_url` |
| A person's Started | the footer line `**Started:** yyyy-MM-dd`. `stamps.started`, `regex.startedLine` | `Move -To InProgress`, a drop on the board, or a hand | state: **In Progress** -- for a card with nothing checked in |
| A person's Review | the footer line `**Review:** yyyy-MM-dd`. `stamps.review`, `regex.reviewLine` | `Move -To CodeReview`, a drop on the board, or a hand | state: **Code Review** -- for a card with no pull request; "look at this thing" |
| A previous round | a line that starts `> Previous round:` and a path relative to the card's own folder, directly under `> Template:` -- `../archive/Task113-title-r2.prompt.md`. `tokens.previousRound` | `NewPrompt`, when the id already has rounds in `archive/`; `Repair-CardLinks.ps1` re-aims it when `Archive` renames a round | the card's `previous_round` (a path, else `null`). **Not state**; the web does not draw it yet |
| The design it was worked against | one header line under `> Template:` (after `> Previous round:` when there is one): `> Design: [<title>](<link>) <id>` -- the design's own title, a link (relative to the card's folder for a hub design, its GitHub page for a repo design) and the design's whole id (`design.idRegex`). `tokens.design`, read by `design.cardLineRegex`. **The corpus's hand-written `> Spec: [<title>](<link>) <words>` (16 cards, `tokens.spec`) is read as written and never rewritten**: its link is shown, and it has no id to resolve. A card names ONE design -- its first Design line, else its first Spec line | `NewPrompt -Design <name\|id>` ([CLI](../CLI.md)); a hand, for an existing card | the card's `design`; the chip on the card page; and every design's row, which lists the cards whose line carries its id (`GET /api/design`, `GET /api/studio/design`). **Not state**: the link may go stale when the design moves -- the id is what is resolved. `Get-P20CardDesign` (`Scripts/Read-DesignTree.ps1`) and `card_design()` (`agent/core/parsers.py`) are held to one table, `Tests/fixtures/parsers/design-lines.json` |
| Review rounds | the heading `## PR Review Comments`, then one block per round. `tokens.prReviewHeading` | `GetPRComments` | the PR Comments card and page. **Not state**: the `PR URL:` LINE is the gate into Code Review, not the presence of comments |
| A review comment's date | in a round's comment block, the line `Published: 2026-12-04T20:15:45.123Z` -- ISO 8601 in UTC, a fraction only where the tracker gave one, the same bytes on every host and culture. **Older cards carry `Published: 12/04/2026 20:15:45`**, which pwsh 7 wrote before: the tracker's UTC moment, month first whatever the machine's culture, and it is read as exactly that. Anything else -- empty, a day-first date, ISO with no offset, a day that does not exist -- is no date, never a guess; the writer keeps such a value as the tracker sent it. `tokens.publishedLabel` | `GetPRComments` (`ConvertTo-P20PublishedDate`, `Scripts/Get-PRComments.ps1`) | the comment's `published_date`, served as ISO in UTC or `null` (`published_iso()`, `agent/ado/pr_comments.py`); the PR Comments page's age, "3 hours ago", which is left empty for `null`. One table, `Tests/fixtures/pr-comments/published-dates.json`, held by the CLI, agent and web suites |
| Whether a comment's reply was posted | in a round's comment block, the line `Posted:` under `Reply:` -- empty when `GetPRComments` writes it, `Posted: 2026-12-22` (yyyy-MM-dd, as the other stamps) once `ReplyPR` has posted the reply, whichever way (the page's Resolve or reply box, or the terminal). `tokens.posted`. **A block with the line is resolved once it has a value** (the block ends at the next heading, a `---` rule or a `##` heading, so a later section's `Posted:` is not its own; when a thread has two unposted blocks, `ReplyPR -Comment <n>` fills the block of that number, and without it the one whose drafted `Reply:` equals the reply it posts, else the first with an empty `Reply:`, else the first), whatever its decision; a reply drafted in the file under `Decision: take` is Triaged until it is posted. **A block without the line -- every card written before it -- reads as it always did**: resolved when it has a decision other than the `take / reject / modify` placeholder and a reply. `ReplyPR` inserts the line under `Reply:` on such a card when it posts, and refuses a thread whose line already has a value, naming the day | `GetPRComments` (empty), `ReplyPR` (filled) | the comment's `is_open` on `GET /api/pr-comments/<file>`, which the PR Comments page's Triaged, Resolved and Resolve read; shared fixture `Tests/fixtures/pr-comments/posted.json`. **Not state** |
| Checkboxes | every `- [ ]` and `- [x]`, anywhere in the file | a person, or an agent working the card | `progress` (`2/4`), `checked`, `total` -- the bar on the card |

`- (pending)` under `Commits:` is a placeholder, not a commit; `ThreadHash` removes it when it writes a
real one.

### 3. The footer -- one fact per line

After a `---` rule, bold-label lines. **This is the part of the model that is stored rather than derived.**

```markdown
---

**Sprint:** RecipeBox\Sprint 8
**Release:** v0.3 -- Share
**Story Points:** 2
**ADO Link:** https://dev.azure.com/YOUR-ADO-ORG/RecipeBox/_workitems/edit/214
**From:** client-weekly-2026-09-11
**Billable:** no
**Assigned:** me
**Agent:** claude-sonnet-5-5
**Before:** ../assets/214/before.png
**Cover:** ../assets/214/cover.png
**Created:** 2026-09-14
**Closed:** 2026-09-18
```

| Line | Means | Written by | Read by |
| --- | --- | --- | --- |
| `**Sprint:**` | The sprint: the iteration path, or any title at all once planned by hand. Only the LAST segment is shown (`Sprint 8`), cut to 20 characters for the board -- the card itself keeps the title whole. **On a card with no release line it is the card's release too** (never on an Azure DevOps card), as every card read before the two were separate ([below](#milestone-and-sprint-two-lines)). `stamps.sprint` | `NewPrompt`, from the work item; `(not linked)` text offline; `Plan <id> -Sprint "<title>"` for a card already made, through `Set-P20CardLine` -- never the tracker (that is `NewItem`/`EditItem`'s own, tracker-bound `-Sprint`); `Plan <id> -Remove [-Only Sprint]` deletes the line | the board's Sprint filter; the card's tag; the model's `sprint` |
| `**Release:**` (on an older card, `**Milestone:**`) | The release the card is planned into -- the destination (D-AR11). A card that gets the line for the first time gets `**Release:**`; a card written before carries `**Milestone:**`, the line's older name, which is read forever and edited in place, so no card is migrated ([below](#milestone-and-sprint-two-lines)). Where the card stands IN the release is not on the card: it is the release's order file ([releases](milestones.md)). **No line means the `**Sprint:**` line names it**; a placeholder (`(none)`) means none, and keeps the Sprint line a sprint only. `stamps.release`, and `stamps.milestone` for the older name | `Plan <id> -Milestone "<title>"`, through `Set-P20CardLine`; `Plan <id> -Sprint` writes one carrying the release the card read, on a card that had none; `Plan <id> -Remove [-Only Milestone]` | the model's `milestone`; the board's Release filter; Team Agile's suggestion and PM Corner ([below](#what-the-suggestion-reads)) |
| `**Story Points:**` | As the work item had it | `NewPrompt` | people |
| `**ADO Link:**` | The work item's address. **An `https://` value here is what makes a card `linked`**; offline it reads `(not linked -- created offline with -Title)` | `NewPrompt`; and `NewItem -FromCard`, which publishes a card made offline as a GitHub issue and writes the issue's URL here, through `Set-P20CardLine` (the card keeps its id) | `linked`, `ado_url`, the repo filter (a card with no ADO link is never hidden by it), *Open in ADO* |
| `**From:**` | The meeting record an agenda line came from, by its file stem: `YYYY-MM-DD` for the 1:1, `<series>-YYYY-MM-DD` for a series -- which says the series and the date. **No line means the card came from no meeting.** The value is the first such line's, trimmed; an empty line names none | `NewPrompt -From <record>`, at birth, directly above `**Created:**` ([communication](../modules/communication.md#an-agenda-line-becomes-a-card)) | the model's `from_record` (`card_from_record`, held to `Tests/fixtures/parsers/from-lines.json`; the CLI writes the line and has no reader of it). `stamps.from` |
| `**Billable:**` | `no` takes the card off Daily and the standup. **No line means billable** -- "billable again" removes the line | `Billable -No`, through `Set-P20CardLine` | Daily and Team Agile's standup (one reader a half: `card_billable`, `Test-P20CardBillable`); the *Not billable* tag. `stamps.billable` |
| `**Assigned:**` | Who takes the card: the person, `me`. The model that works it is the `**Agent:**` line, below. **No line means nobody.** The value is the first such line's, trimmed. A card written before the Agent line existed may hold a size here (`sonnet`, `opus`, `fable`) -- that is legacy, from when `Route -Assign <size>` wrote it on this line. On a GitHub issue the tracker's own fields say who -- the assignee, or the worker label -- so `-Assign` writes the line on a card with no issue behind it. **A seat may follow the value**: `Route <n> -Seat <seat>` routes an issue to a seat of the [org chart](org.md) and writes the seat on the issue's own card -- `**Assigned:** opus (seat team-lead.alpha)` for a model's seat (its size, as the tracker spells the label), `**Assigned:** me (seat owner.owner)` for the owner's. The seat is split off by `consts.json` `regex.assignedSeat`, so who takes it reads `opus` or `me` as it always did, and a value that does not end in `(seat <address>)` is read whole, as before | `Route <id> -Assign me` (Team Agile, D-AR10), and `Route <n> -Seat <seat>` on an issue's card in `current/` or `backlog/`, through `Set-P20CardLine` | the model's `assigned` and `assigned_seat` (one reader a half: `card_assigned` and `card_assigned_seat`, `Get-P20CardAssigned` and `Get-P20CardAssignedSeat`, held to `Tests/fixtures/parsers/assigned-lines.json` from both suites). `stamps.assigned`, `regex.assignedSeat` |
| `**Agent:**` | Who is working it, or did, when an AI agent does the work: the model's id, as its provider writes it (`claude-sonnet-5-5`, `gpt-5`). The person owns the card on `**Assigned:**`; the agent worked it. **No line means a person worked it alone**, and the line is never written as `Agent: none`. The value is the first such line's, trimmed, and is never parsed: what it shows comes from the model map ([below](#the-agent-line)) | `Route <id> -Assign <size>` at the hand-off, with the size's current model id from the model map (Team Agile), through `Set-P20CardLine`; the lead -- the session that ships the card -- rewrites it whenever the work changes hands, and confirms it at sign-off, before the pull request, naming the model that did the work: its own, or the builder's. A builder does not write it. A card keeps one line: it is rewritten, never added to. The shipped build prompt (every `StartWork` block) and the how-we-work note make the lead's part a step | the model's `agent` (one reader a half: `card_agent`, `Get-P20CardAgent`, held to `Tests/fixtures/parsers/agent-lines.json` from both suites). `stamps.agent` |
| `**Cover:**` | The card's picture: a path relative to the card's folder, `../assets/<card key>/cover.<ext>`. **No line means no picture**; a line whose file is missing, or that resolves outside the Space's `assets/`, reads as none too | `Cover`, or `NewPrompt -Cover`, through `Set-P20CardLine` | the board's card face, the list's thumbnail, the card page; the model's `cover`. `stamps.cover` |
| `**Before:**` | The other half of a before/after proof, the same way: `../assets/<card key>/before.<ext>` | `Cover -Before`, or `NewPrompt -Before` | the card page, side by side with the cover; the model's `before`. `stamps.before` |
| `**Created:**` | `yyyy-MM-dd`, the day the card was made -- or the day the work was, with `NewPrompt -Date` | `NewPrompt` | Daily, reviews, the engagement timeline. `stamps.created` |
| `**Closed:**` | `yyyy-MM-dd`, the day it was archived. **Never rewritten**: re-archiving does not change when a card closed | `Archive`, through `Add-ClosedStamp.ps1` | the same. `stamps.closed` |

A verb that adds a footer line to a card that already exists goes through **`Set-P20CardLine`**
(`Scripts/Set-CardLine.ps1`): the line lands directly above `**Created:**`, and a card that already says
what was asked is not written. Cards from before the stamps existed carry no dates; git history can lend
them one (`Scripts/Backfill-CardStamps.ps1`, [CLI](../CLI.md#the-two-dates-a-card-carries-and-the-cards-that-never-got-them)).

Two lines near the top are **links back into the package**, not data: `> Template: ...` and the
`ado-comments workflow` line. They are relative paths, rebuilt whenever a card moves
(`Scripts/Repair-CardLinks.ps1`), and nothing reads them as state. When the hub and the package are
on different drives (or the hub is on a network share) there is no relative path, and the lines carry
the file's **name** instead -- `> Template: Bug.template.md`, and the workflow line without a link --
never a drive letter or an absolute path, which would be wrong on the next machine; a card that
already holds one is rewritten to that form the next time it is repaired. A third line, `> Previous round:`
(see the table above), is a link **inside** the hub: `current/` to `archive/` of one Space does not move
with the package, so it is never recounted -- only re-aimed at the latest earlier round when `Archive`
renames a plain one to `-r1`. A fourth, `> Design:` (the table above), points at a design and is **never
repaired**: its link is for the person reading the file and may go stale when the design moves; the id
after it is what the agent resolves.

### The Agent line

The Agent line means **who is working it, or did**. A card says it on the same line whatever its tracker -- Azure DevOps, GitHub, or none -- so
every reader gets one answer from one record, not from a commit trailer or a tracker label.

**Route writes it at the hand-off; the lead rewrites it whenever the work changes hands, and confirms it
at sign-off.** `Route <id> -Assign <size>` writes the size's current model id (the map's `current` block,
below; a size is a family alias, not an id), and refuses a size that has no `current` entry. From then on
the line is the lead's statement of who is doing the work, confirmed as part of signing the card off, before
the pull request: a lead that did the work names its own model, and a lead that handed the work to a builder
names the builder's. A builder does not write the line. A commit's
`Co-Authored-By` trailer only records who made the commit -- often the lead, who makes the squash -- so it is
at most a fallback another reader may use for a card with no line, never the answer.

**One line, the current answer.** The line can change while the card is worked: when the lead takes the
work back from a builder, or hands it on, it REWRITES the line (a `claude-sonnet-5-5` card the lead
finishes itself becomes `claude-opus-5-5`, say). A card holds one Agent line, never a second; the hub's git
history keeps the earlier values.

The value is a **model id**, the same id `Config/claude-prices.json` and `Burn -Log`'s usage records use, so a card can be
joined to what its work cost.

What an id MEANS is one map, `Config/models.json` (`consts.json` `models.file`), read by every half: a row
per known id with its `provider` (`anthropic`, `openai`, `xai`, ...), its `family` (`sonnet`, `gpt`, ...),
its display `name` (`Sonnet 5.5`) and, where there is one, the `coAuthor` name a commit trailer carries; and
a `current` block naming the id each worker size resolves to (`sonnet` is `claude-sonnet-5-5`), read by
`Get-P20ModelForSize` and `current_model`.
Adding a model is one row. The lookup is `model_info` (`agent/core/models.py`) and `Get-P20ModelInfo`
(`Scripts/Get-PromptFileStatus.ps1`), both answering `{ id, known, provider, family, name }`:

- a **known** id takes its provider, family and name from its row;
- an id with **no row** reads as written -- `known` false, `name` the id, `provider` and `family` null --
  and is reported, never guessed at. Nothing parses an id for a family, and an unknown id is left out of
  any cost, since only the price table's rows can be priced.
- a map that is **missing or not valid JSON** reads as empty, so every id is unknown and reads as
  written; neither lookup throws over it.

The reader takes the FIRST line that starts with `**Agent:**`, as the Assigned reader does, wherever it
sits in the file -- so a card's body that quotes the line at the start of a line, above the footer, would be
read as the line; quote it indented or in backticks. A second Agent line is ignored for the same reason,
which is why the lead keeps one line by rewriting it rather than adding another.

`Tests/fixtures/parsers/models.json` holds the two lookups to one table. The card keeps the id; a reader
that shows it shows the map's name.

The standup, the suggestion and `StartWork -Launch` read a card's worker through the one reader of a card's
agent ([below](#how-a-cards-agent-is-worked-out)): its Agent line -- the known id's family, an unknown id as
written -- else an older card's Assigned worker; `StartWork -Launch` reads those two sources alone. A card
neither names keeps its Assigned line as written (`me`, an `@<login>`), as before.

### Milestone and sprint: two lines

A card carries its release and its sprint on two footer lines, each its own, and can be in both at once:
`Plan <id> -Milestone "<title>"` writes the release line, `Plan <id> -Sprint "<title>"` writes `**Sprint:**`
([CLI](../CLI.md)). The `-Milestone` switch keeps its name from before the toolkit called its own plan a
release; a GitHub milestone is the tracker's, set with `Route -Milestone`.

**The release line has two names, and both are read forever.** A card that gets a release line for the
first time gets `**Release:**`. A card written before that carries `**Milestone:**`, and nothing migrates it:
a card's release line is its first `**Release:**` line, else its first `**Milestone:**` line, and when a
card has both, `**Release:**` wins. `Plan` edits the line a card already has where it is -- an older card's
`**Milestone:**` line is rewritten in place, never joined by a second line -- and `-Remove` takes both.
`Get-P20CardReleaseLine` and `card_release_line()` are the rule, held to one table with its `Plan` rows,
`Tests/fixtures/parsers/card-release.json`. Below, "a release line" is either.

Until the two lines were separate ONE `**Sprint:**` line held a sprint OR a release -- `Plan
-Milestone` wrote it, and a card made from a GitHub issue carries the issue's GitHub milestone there -- and
files outlive their templates, so **the release is read by one rule that keeps every such card reading
as it did**:

| The card carries | Its release | Its sprint |
| --- | --- | --- |
| no release line, a `**Sprint:**` line | the `**Sprint:**` value -- as it always read | the same value |
| an Azure DevOps card: no release line, a `**Sprint:**` line | none -- the Sprint line is the board's iteration path | the `**Sprint:**` value |
| a release line and a `**Sprint:**` line | the release line's value | the `**Sprint:**` value |
| a `**Release:**` line and a `**Milestone:**` line | the `**Release:**` value, wherever it sits | the `**Sprint:**` value |
| a release line that is a placeholder (`(none)`) or empty | none -- and the Sprint line is a sprint only | the `**Sprint:**` value |
| neither, or placeholders only (`(not linked)`) | none | none |

**An Azure DevOps card** is one whose own `**ADO Link:**` is an `https://` address that the tracker rule
(`tracker()` and `Resolve-P20Tracker`, D-G2) reads as `ado` -- the card model's `tracker`, the card's **ado**
badge. Its `**Sprint:**` line is written by `NewPrompt` from the work item's iteration path and was never a
release, so only its own release line names one. A GitHub card (its link a `github.com` issue) and
a card with no link keep the old fallback.

**Where the title came from.** The value a GitHub card reads from its `**Sprint:**` line -- no
release line, its own link a GitHub issue -- is the title `NewPrompt` and `StartWork` copied from
that issue's GitHub milestone, so it is GitHub's, not the card's own. The reader says so: a second answer,
`github`, true for that card and false for every other -- a release line is always the card's
release, whatever the card is linked to. The card still reads the same title; only the words the suggestion
and the PM Corner use for it change (`milestone` for GitHub's, `release` for the card's), and a card's
release line and its issue's GitHub milestone can name different things.

Each value is the first such line's, WHOLE and trimmed. `Get-P20CardMilestone`, `Test-P20CardMilestoneFromGitHub`
and `Get-P20CardSprint` (`Scripts/Get-PromptFileStatus.ps1`) and `card_milestone()`, `card_milestone_from_github()`
and `card_sprint()` (`agent/core/parsers.py`) are the readers, both halves held to one table,
`Tests/fixtures/parsers/card-milestone.json`. The stamps are `consts.json`'s `stamps.release` (with
`stamps.milestone`, its older name) and `stamps.sprint`.

So a write keeps the OTHER reading as it was. `-Milestone` never touches the Sprint line -- on a card
written before the split, its old line stays and reads as its sprint. `-Sprint` on a card with no
release line first writes one carrying the release the card read (its old Sprint value, or
`(none)`), so setting a sprint never moves a card in or out of a release. `-Remove` deletes both lines,
exactly as it always deleted the one; **`-Remove -Only Milestone`** takes the card out of its release and
keeps its sprint (a `(none)` line where a Sprint line would otherwise be read as one), **`-Remove -Only
Sprint`** out of its sprint and keeps its release (on its own line, for an old card). A call that leaves
both readings as they were writes nothing. Nothing here writes the tracker: a card's release is its own
line, a GitHub issue's milestone is `Route -Milestone`, and an Azure DevOps work item's iteration is the
work item's own.

### The Tags line

`Tags:` under `## Work Item Info`, directly below `Priority:` -- the work item's tags at birth, else the
template's `Tags: (None)`. It is read split on commas or semicolons and trimmed, a parenthesised placeholder as none
(`Get-P20CardTags`, `card_tags()`, the same table as the milestone). `Tag <id> <tag>[,<tag>] [-Remove]`
writes it on a card already made, through `Set-P20CardLine`: tags added after the ones already there,
joined by a comma and a space, one it already carries (in any case) not added twice; `-Remove` takes
them off, and the last one off leaves `Tags: (None)`; a card with no line gets one below `Priority:`.
A call that changes no tag writes nothing. Read by the suggestion (a severity and a size, below), the
board's Tag filter and the model's `tags`. `tokens.tags`, and the separator is `regex.tagSeparator`. A line
written with semicolons (`Tags: enhancement; p3`) -- as an Azure DevOps work item's tags arrive, and
as `NewPrompt` and `StartWork` join a GitHub issue's labels -- reads as two tags, and a line
with both separators reads every tag; `Tag` rewrites the line it changes with commas.

### How a card's agent is worked out

Which model worked a card is worked out every time it is read, and **nothing is written into the card**. One
reader a half does it -- `Resolve-P20CardAgent` in `Scripts/Get-PromptFileStatus.ps1` and `resolve_card_agent()`
in `agent/core/parsers.py`, held to one table, `Tests/fixtures/parsers/agent-source.json` -- and it answers
with the model's id (or none), its family, and the source the answer came from. The sources are tried in
the order `consts.json` `models.agentSources` names, and the first that answers wins. The shipped order
is four sources, `line`, `assigned`, `trailer`, `none`: **a tracker's worker label does not decide who worked a card**,
since it says who was meant to do the work, not who did.

| Source | Reads | Answers |
| --- | --- | --- |
| `line` | the card's first `**Agent:**` line (`stamps.agent`) | the id as written; the family from the id's row in `Config/models.json`, else the id as written. An empty line does not answer |
| `assigned` | on a card with no Agent line, the first `**Assigned:**` value (`stamps.assigned`), without a seat that ends it, when it names a worker. `Route <id> -Assign <size>` wrote it on a card with no issue, so on an older card it is the worker, and `Route <n> -Seat` writes a model's seat's size there now; it is read tolerantly: a known family -- a key of the model map's `current` block, matched ignoring case, which says which model id a size (`sonnet`, `opus`) means today -- as its current model, and any other worker's name as written. An empty value, `me` (`rituals.assignMe`, in any case) and an `@<login>` do not answer | a known family: the id `current` gives, and the family from that id's row (else the id as written). Any other name: no id, the family the name as written. An Agent line still wins; this beats a trailer |
| `trailer` | the commits the card's own bullets name (`regex.commitBullet`, the `#<n> squash-merged` bullet among them, each commit once by its first seven characters), when the caller has read their messages | each commit votes once for every model its `Co-Authored-By` trailers name (`regex.coAuthorTrailer`, the key in any case); most votes wins, a tie to the first seen in bullet then trailer order. A trailer name is looked up in the map's `coAuthor`, trimmed and ignoring case, never parsed: a person's name, or a model the map does not know, names nothing |
| `label` | **not in the shipped order.** The card's issue's worker label, as the caller passes it, read only by a caller that passes an order naming `label` | no id; the family is the label as written |
| `none` | -- | no id and no family: a person worked the card alone |

The caller supplies what is not in the card: the commit messages (and the label, for an order that reads it), as one
`git log --no-walk=unsorted --ignore-missing --format=%x00%H%x1f%B <hashes>` read parsed by
`ConvertFrom-P20GitMessages` / `git_messages()`. With no messages the trailer source is skipped, not
guessed. A missing or unreadable model map reads as empty, so the reader never throws for it.

### A card's pictures -- `<space>/assets/`

A card can carry a picture: a screen snap of what was wrong (`**Before:**`) and of what landed
(`**Cover:**`) -- for a GUI issue the snap is often the report itself. Never required, never configured: there is no flag, and a card without one is a complete card.

```text
<promptsRoot>/<space>/
  current/   archive/          the cards
  assets/<card key>/           what a card keeps that is not text
    cover.png                  written by Cover
    before.png                 written by Cover -Before
    cover-r2.png               a later round of the same card
    add_prize_drawer.html      a mock someone put there by hand -- never touched
```

- **`assets/` is the Space's**, a sibling of `current/` and `archive/` (`consts.json` `folders.assets`), so
  `../assets/...` is right from either card folder and `Archive` moves nothing. Images never sit beside the
  cards: `current/` is a person's list of files.
- **The card key** is the filename's type prefix as written and its id as the one id rule reads it --
  `US-467`, `Task211`, `Spike-K7M2`, `214`. An existing folder that differs only in case is used as it is.
- **The sample cards ship with covers**: every card in `samples/hub/demo/current/` and `demo/backlog/`, and
  in `samples/hub/github-demo/current/`, has one, drawn as SVG and sliced to a 800x500 WebP (6-11 KB each),
  attached through `Cover` so the line and the folder are exactly what the verb writes. `Start` copies
  them out with the cards, and from then on they are the person's files. A Demo copied out before this
  has no covers; `Cover -Samples` dresses each sample card that has no `**Cover:**` line, and no other, in
  whichever of `current/`, `backlog/` or `archive/` it now sits. The twenty drawn covers, their
  SVG sources and the generator are `samples/covers/`.
- **Types and size**: png, jpg, jpeg, webp, gif (`assets.coverExtensions`), at most 5 MB
  (`assets.coverMaxBytes`); `Cover` refuses anything else, naming the limit.
- **One cover and one before per card.** Attaching again replaces that card's own picture and says so.
- **Rounds share an id, so they share a folder.** A card that came back takes the first name no other
  round's line holds -- `cover`, `cover-r2`, `cover-r3` -- read from the `**Cover:**` / `**Before:**` lines of
  the cards with that id in `current/` and `archive/`, so an archived round still draws its own picture.
- **The line is the truth.** A picture is served only when the line resolves INSIDE that Space's `assets/`
  (resolved first, then checked), exactly `<card key>/<file>`, an image type, and the file is there.
  `Resolve-P20CardImage` (`Scripts/Add-CardImage.ps1`) and `card_image()` (`agent/core/assets.py`) are held
  to one table, `Tests/fixtures/parsers/covers.json`, from both suites.
- With `storeSync: git`, `Cover` commits the picture and the card together, the way `Archive` commits a move.
- `Repair-CardLinks` is not involved: the path is inside the hub and does not move with the package.
- **From the browser, the same writer** (C2). The card page's drop zone, the header's Replace cover /
  Add before / Delete the cover, and the + dialog's picture field all go one way: the bytes to
  `POST /api/assets/upload`, which puts them in a temp file under the system temp folder and answers its
  path, writing nothing into the hub; then `Cover <card> <path>` (or `NewPrompt -Cover` / `-Before <path>`)
  through the bridge, which copies the file into `assets/<card key>/` and writes the line, after which the bridge removes the upload's temp folder (success or failure; and the agent sweeps any a day old at start). The route
  refuses what the verb would -- a type not in the list, a size over the limit, no bytes -- so the person
  hears it before a shell starts; the zone says the same sentence before the upload. `Tests/test_assets.py`
  asserts the hub's bytes are unchanged after an upload with no `Cover` call. A drop only stages the
  picture: the zone names the file and the button that attaches it, in that button's own label
  (`Press Add cover to attach it.`, or the dialog's), and that button takes focus; a second drop replaces
  the first and says so.

## State is derived, never stored

There is no status field. It is worked out from the file every time, in this order -- the first that
holds wins:

| # | Condition | State |
| --- | --- | --- |
| 1 | the file is in `backlog/` | **Backlog** |
| 2 | the file is in `archive/` | **Done** |
| 3 | a `PR URL: https://` line, **or** a `**Review:**` line | **Code Review** |
| 4 | a commit bullet, **or** a `**Started:**` line | **In Progress** |
| 5 | none of the above | **Active** |

Rows 1 and 2 are FOLDER states, read before the text and whatever it says: a card in `backlog/` is
planned and not in play, a card in `archive/` is done. A file is in exactly one folder, so the two never
meet. Both halves read the folder by its last path segment -- `Get-PromptFileStatus -Content -Folder` and
`card_status(content, folder)` -- held to one table, `Tests/fixtures/parsers/states.json`.

The five words are `consts.json` `status` -- the vocabulary the web sorts and colours by, and the board's
lanes. **Writing the token IS the transition**, and **every lane has two writers**: git's
token, and a person's. `ThreadHash` moves a card to In Progress and so does `Move -To InProgress` (a
`**Started:**` line); `NewPR` moves it to Code Review and so does `Move -To CodeReview` (a `**Review:**`
line); `Archive` moves it to Done and so does `Move -To Done`, which IS `Archive`. Dropping a card on a
lane of the board runs `Move`; on Done it asks one question, and its Archive runs `Land` for a card whose pull
request the tracker says merged and `Archive` for any other, saying after which it was -- `Archive` never touches
the tracker, so an item stays open unless `Land` closed it. The rule does not care who wrote the line, and editing the file by hand is
still a legitimate way to correct a state. A card travels one way: `Move` refuses a lane behind the card.

**A new card is planned, and pulled into play.** `NewPrompt <id>`, `NewPrompt -Title` and the web's New
card dialog (`POST /api/cmd/NewPrompt`, the same script) write the card to `backlog/`; `NewPrompt -Now`
writes it to `current/` as before. **On an Azure DevOps Space a new card is always written to `current/`**:
the team's backlog lives in Azure DevOps, so that Space's board draws no Backlog lane (the tracker is
`Resolve-P20Tracker`'s answer, `/env`'s `tracker`). A local or GitHub Space is as described here. A card leaves `backlog/` two ways, because the state is derived:

- **Explicitly**: `Move <id> -To Active` moves the file to `current/` -- a rename, not a rewrite: the
  card's bytes do not change.
- **On its first write**: the first `ThreadHash` into it, its `NewPR`, or `Move -To InProgress` /
  `-To CodeReview` MOVES the file to `current/` and then writes the line (`Scripts/Move-CardFolder.ps1`,
  `Invoke-P20PullIntoPlay`). What a person types for the ADO flow -- make the card, branch, commit,
  thread -- is unchanged; the card arrives in play with its first commit on it.

So **a card in `backlog/` never carries a commit bullet, a `PR URL:`, `**Started:**` or `**Review:**`**:
the writer that would add one moves the file first. The one way back is `Move <id> -To Backlog`, from
Active only -- it refuses a card that has any of those four lines (threaded work is in play, not
backlog). `Archive` takes a card from either folder, with the same `**Closed:**` stamp: a planned card
can be retired without ever being in play. `StartWork` on a planned card is a stated refusal naming
`Move <id> -To Active`: starting is the decision. The bucket a planned card is planned INTO is its
release, its release line (or, on a card without one, its `**Sprint:**` line), read as on any
other card and written the same way, through `Plan <id> -Milestone "<title>"` ([CLI](../CLI.md)) -- which never pulls the card into `current/` first,
since being planned before being pulled into play is exactly the point.

**What a lane is called is the org's.** The five words above are what is stored, compared and served as
`status` and never change; an org may name each lane for display -- `spaces[].laneNames.{backlog, active,
inProgress, codeReview, done}` in `hub.json` -- and the sample hub's Demo does: To do, Doing, Waiting,
Done, for someone with no team and no tracker. An org that says nothing is called by the five words, so an
Azure DevOps user sees no change. `/env` serves `config.laneNames` keyed by the contract word; the CLI's
`Status` prints the contract words, because it is the ledger.

**The board edits a lane's name in place**: a pencil on the lane header
(`web/src/modules/ado/LaneLabelEditor.tsx`), hover or keyboard-focus to reveal it, click turns the label
into a text box, Enter writes `spaces.<slug>.laneNames.<key>` through `PUT /api/config` -- the one writer,
the `ConfigSettings` precedent, never a second implementation -- Esc or a blur cancels, and a blank value
is the existing "clear a field" shape (`buildConfigEdit`): an `-Unset`, which restores the contract's own
word. `web/src/modules/ado/laneNames.ts`'s `laneConfigKey` is the one place that translates between the
contract word `/env` keys `laneNames` by and the camelCase field name the schema and `Config -Set` take.
Per-lane, per-space: renaming a lane on one org touches nothing on another. Not offered on an archived
org's retrospective, which is read-only by the same rule every other write on that view follows.

**The editor occupies the exact box of the heading it replaces**: one shared inline
style, no margin, one explicit height, the same four typography tokens the resting heading draws from,
worn by both states, with the pencil button staying mounted in both so the row's own height never moves.
And the write follows the Board's own no-optimistic-update rule for a card move: Enter awaits the write
and exits editing only once it succeeds; a refusal -- the hub not writable, or any other error the bridge
reports -- leaves the editor open, the draft intact, and shows the refusal's own sentence, rather than
silently reverting to the old name.

The rule
exists once per half on purpose -- `Scripts/Get-PromptFileStatus.ps1` (which `Get-PromptStatus.ps1` dot-sources) and `agent/core/parsers.py` -- and
both run against the same fixture files in `Tests/fixtures/parsers/`, so a rule that drifts on one side
fails on that side. It only holds for shapes a fixture HAS: `review-heading-no-url.md` holds that a
`## PR Review Comments` heading with no `PR URL:` line is not Code Review, on either side.
**Add a rule, add a fixture -- and assert it from both suites.**

**The landed bullet.** `Land` records the commit a pull request was merged as -- the line a person used
to type by hand at the card's foot -- in one shape:

```text
- c84c6e3 #175 squash-merged to main 2026-10-30
```

The merge commit's first seven characters, the pull request's number, the branch it was merged into and
the merge's local day. It goes under `Commits:`, after the branch's own commits, through the rule
`ThreadHash` writes by (`Scripts/Add-CommitBullet.ps1`), and it is a commit bullet like any other: it
matches `regex.commitBullet`, so it counts in `commits`, and a card carrying only it would read **In
Progress** by row 4 -- but `Land` archives the card next, and row 2, the folder, is read first, so the
card reads **Done**. In an archived card it is the record of what landed, not a state. A hand-written one
at the card's foot is read the same way, and `Land` does not add a second: it looks for the hash anywhere
in the card.

Not a state: **a status field**, of any kind. Planned is now a FOLDER -- `backlog/`, whose cards read as
Backlog because of where they are -- and not a word a card carries: there is no `Status: Planned` line,
no priority and no order within the backlog, and nothing a reader should look for. A card with no pull
request enters Code Review only by a person's `**Review:**` line, and need not enter it at all: a Spike
may go from In Progress to Done.

### A card in a standup

A local Space -- no tracker address, or status `local` -- has a standup over its cards (Team Agile;
Team Agile is on only in a Space answered *With agents*, so this is a GitHub Space still
`local`, or a no-tracker Space read with `-Space` from one). An active GitHub Space reads its cards
too, joined to its issues on the id: a card whose id is an issue's number adds its lane to the issue's
row (and a `Check` line where the two disagree), and any other card goes in the tile below. A card that
says `**Billable:** no` is in neither. For a card of its own:
the derived state above, plus the `**Closed:**` day of an archived card, puts each card in at most one
slot, read fresh every time and never written back.

**Who reports a card is the card's.** The standup asks the one reader of a card's agent
([above](#how-a-cards-agent-is-worked-out)), in the shipped order and never with the issue's worker label:
the card is reported by the member its Agent line, an older card's Assigned worker or, on a connected
GitHub Space, its commits' trailers name -- a labelled worker of that family, else a member of its own --
and by the engineer's tile when it names nobody. A card joined to an issue moves that issue's row to the
same member; an issue with no card stays with its label's worker
([Team Agile](../modules/solitaire-agile.md#where-the-rooms-members-come-from)). The days are the
standup's window: `since` is the start of the previous working day (or the day `Standup -Since`
names), `asOf` is now.

What moved is read from the same file: a card in today is **started** when its `**Started:**` day,
else its `**Created:**` day, is in the window, and **in progress** otherwise; an archived one is
**closed**. Its **commits** are its `- <hash>` bullets -- the lines that make it In Progress -- each hash
counted once by its first seven characters, however many cards thread it
([Team Agile](../modules/solitaire-agile.md#what-moved-and-the-window)).

| The card | Slot |
| --- | --- |
| `archive/`, `**Closed:**` on a day from `since` to `asOf` | **yesterday** |
| `current/`, In Progress | **today** |
| `current/`, Code Review | **today**, and the walk queue ("what waits on you") |
| `current/`, Active; `archive/` closed earlier or never stamped | nowhere |
| `backlog/`, any | nowhere -- the standup and Daily do not read `backlog/`: a planned card is not in play |

The line names the card by its id, what moved where it adds to the slot -- `started`, its commits -- and its
title from the heading (`K7M2 (started, 2 commits) Wire the board`, `139 (1 commit) Write the docs`). Both halves
hold it to one table, `Tests/fixtures/rituals/standup-cards.json`; the add-on's document has the rest
([Team Agile](../modules/solitaire-agile.md#the-two-sources-joined)).

### What the suggestion reads

The standup's suggestion -- one derived next move ([Team Agile](../modules/solitaire-agile.md#the-suggestion-one-next-move-derived))
-- reads four things from a card in `current/` and writes none. No card gains a line for it.

| What | Read from | Rule |
| --- | --- | --- |
| its release | its release line -- the first `**Release:**` line, else the first `**Milestone:**` line -- else -- a card with none that is not an Azure DevOps card -- the first `**Sprint:**` line ([the rule](#milestone-and-sprint-two-lines)), and whether that title is its issue's GitHub milestone | the value WHOLE and trimmed -- `M2 -- 1.2.0, the standup sees the work`, `RecipesApp\Sprint 2` -- never the model's `sprint`, which keeps the last segment and cuts it to 20 characters for the board; a parenthesised placeholder (`(not linked)`, `(none)`) is none |
| its severity and size | the `Tags:` line | split on commas or semicolons and trimmed; the first tag that is one of the triage ceremony's severities or its earlier spelling (`sev3` reads as `p3`, in any case; `triage.formerly`), said as the configured name, and the first that is one of the repo's worker labels |
| who takes it | the `**Assigned:**` line | `me`, or a size; with none, its size |
| its age | the `**Created:**` day | the oldest first; a card with none after every one with one |

`card_milestone`, `card_milestone_from_github` and `card_tags` (`agent/core/parsers.py`) and `Get-P20CardMilestone`,
`Test-P20CardMilestoneFromGitHub` and `Get-P20CardTags` (`Scripts/Get-PromptFileStatus.ps1`) are the readers, held
to one table, `Tests/fixtures/parsers/card-milestone.json`. A title the card has from its issue is said as
a milestone; every other as a release ([Team Agile](../modules/solitaire-agile.md#the-suggestion-one-next-move-derived)).

The PM Corner ([Team Agile](../modules/solitaire-agile.md#the-pm-corner-the-line-the-chevron-the-confetti))
reads the same release through the same readers, and one more thing: an archived card's
`**Closed:**` day, so a release whose last card was archived in the standup's window reads reached. It
writes nothing either.

### The release a card shipped in

Derived from git, never stored: no card gains a line for it, and nothing is written when a tag appears.
Team Agile's `Releases` ([Team Agile](../modules/solitaire-agile.md#releases-what-shipped-read-from-git))
reads a card in `current/` or `archive/` -- one with an id, by the one id rule -- and the Space's clone on this
machine, and answers which release tag (`[v]<major>.<minor>.<patch>`, no prerelease) shipped it.

| What | Read from | Rule |
| --- | --- | --- |
| which hashes stand for it | the commit bullets, anywhere in the card (`regex.commitBullet`) | the landed bullets `Land` writes (`- <hash> #<n> squash-merged to <base> <day>`, above) when the clone has any; else the card's other bullets the clone has. A hash the clone does not have is skipped, and a hash in prose is not a bullet. The order the bullets are written in decides nothing |
| shipped in | those hashes and the clone's local tags | each hash is in its earliest release (a release whose tag reaches another's commit is later than it; releases with no ancestry either way go by version); the card shipped in the LATEST of those, in that same order, because a card ships when its last commit ships. Where that release does not hold every commit of the card (a fix on main and its backport on a maintenance branch), the release that first holds each commit it misses is named too, once each, in that order: `Shipped in v2.0.0, also v1.9.1` -- a commit another release held first is still held by this one when its tag reaches it, and adds nothing. While any of them is in no release, the card reads `Not in a release yet` |
| which card | its folder and its file | a fresh card `NewPrompt` put in `current/` beside an archived round of the same name is a second card, with its own line; the release keeps the archived one |
| `Commits not in this clone` (`notInClone`) | the commit bullets | bullet hashes, none of which the clone has -- branch commits gone with their branch, or not fetched. The card had commits, so it is never `No commit`, and the clone cannot say whether they shipped, so it is never `Not in a release yet`; still listed, never dropped |
| `No commit` (`noCommit`) | -- | no commit bullet at all; the card is still listed, never dropped |

`Format-P20SquashBullet` and `Get-P20CardSquashHashes` (`Scripts/Add-CommitBullet.ps1`) are the landed
bullet's one writer and its reader; the rule is `Scripts/Read-Releases.ps1`, and the agent serves the CLI's
answer rather than a copy of it.

### What the Agenda reads

The Team Agile page's Agenda ([Team Agile](../modules/solitaire-agile.md#the-page)) draws a card in `current/`
that is Active or in Code Review, and a card archived in the standup's window, as tiles, and dates each
tile's one line of fact from the footer -- reading, never writing: `**Created:**` for an Active card
(`Active since <day>`), `**Review:**` for one in Code Review (`In review since <day>`; a card in review by
its `PR URL:` line alone has no day, and the line says `In review`), `**Closed:**` for an archived one
(`Archived <day>`). The cover and the progress are the board's. A card In Progress, or in `backlog/`, is
not on it.

## The model, as the agent serves it

`GET /api/status` lists `current/` and then `backlog/` (a card from `backlog/` is served as `Backlog`, and the
ledger's order puts it after the cards in play); `GET /api/status/{file}` is one card with its text, found
in either. The same facts, as
fields, so nothing downstream parses a heading or a filename (`PromptInfo`, `agent/ado/status.py`):

| Field | From | Notes |
| --- | --- | --- |
| `file` | the filename | the card's identity in the list and in every bridge call; the detail route, `GET /api/status/{filename}`, carries the same name as `filename` |
| `id` | the filename, by the one id rule | a **string**; `null` for a file that is not a card |
| `type`, `name` | the heading | `null` / `""` when the heading does not fit |
| `title` | the heading, whole, cut to 60 characters | predates the model; kept for display |
| `linked` | an `https://` `**ADO Link:**` | the only difference between an ADO card and any other. The card filters' **Linked / Custom** row reads it and nothing else |
| `tracker` | the tracker rule (`tracker()`, D-G2) over the card's OWN `**ADO Link:**`, never the Space's address | `github`, `ado`, or `none` -- `none` exactly when not `linked`. The card's **gh** / **ado** badge, first in the list row's meta line and on the board's card face; a custom card wears none |
| `pinned` | NOT read from the file -- asked of the tracker: the card's `tracker` is `github`, its `**ADO Link:**` is an issue of the Space's own repository, and that number is in the repository's pinned set (one `gh api graphql` `pinnedIssues` call per repo, held 60 seconds and dropped when `EditItem` runs) | `false` unless all three hold **and** the Space is GitHub at Tier 1; at Tier 2, on Azure DevOps and on no tracker `gh` is not asked. The board's card face wears the pin and "Pinned on GitHub" in its meta line and sorts pinned cards first within a lane; the list and the detail route do not carry it |
| `billable` | no `**Billable:** no` line | default `true` |
| `assigned` | the first `**Assigned:**` line's value, trimmed, without a seat that ends it | `me`, or `""` -- nobody; a size here is legacy, from before the Agent line, unless a seat follows it (`Route -Seat`). On the list and the detail route |
| `assigned_seat` | the seat that ends the first `**Assigned:**` line (`regex.assignedSeat`) | the seat's address as `Staff -Seat` names it (`team-lead.alpha`), or `""` -- no seat. On the list and the detail route |
| `agent` | the first `**Agent:**` line's value, trimmed | the model id as written, or `""` -- a person worked it alone; on the list and the detail route. Its provider, family and name are the model map's ([the Agent line](#the-agent-line)), not the field's |
| `from_record` | the first `**From:**` line's value, trimmed | the meeting record's stem (`2026-10-28`, `client-weekly-2026-10-28`), or `null` -- no line, or an empty one; on the list and the detail route. Named `from_record` because `from` is a Python keyword |
| `status` | derived, above | `Backlog`, `Active`, `In Progress`, `Code Review` (and `Done` for archive readers) |
| `progress`, `checked`, `total` | the checkboxes | `--` when there are none |
| `sprint` | `**Sprint:**`, last segment, cut to 20 | `--` when absent |
| `milestone` | the release, WHOLE, by [the rule](#milestone-and-sprint-two-lines): `**Release:**`, else `**Milestone:**`, else an old card's `**Sprint:**` | `""` for none; on the list and the detail route. The field keeps its name. The board's Release filter reads it |
| `tags` | the `Tags:` line, split on commas or semicolons and trimmed | `[]` for none or `(None)`; on the list and the detail route. The board's Tag filter reads it |
| `ado_url`, `pr_url` | the footer; the `PR URL:` line | `null` when absent |
| `cover`, `before` | the `**Cover:**` / `**Before:**` lines, by the rule in "A card's pictures" | the URL of `GET /api/assets/{space}/{card key}/{file}`, or `null` -- no line, a missing file, or a path outside the Space's `assets/`. On the list and the detail route. The board draws `cover` as the top of the card's face (16:10, cropped); the list as a thumbnail inside the meta line; the card page under its header, Before and After side by side. The page reads the line itself to say "the image is missing" rather than draw a broken one |
| `design` | the `> Design:` line, else a hand-written `> Spec:` line, by the rule in the table above | `{ kind, title, link, id, short, note, state, where, path }`, or `null` when the card names none. On the list it is the line as written (`state`, `where`, `path` empty). On the detail route the id is resolved -- the hub's designs from disk, the active GitHub Space's repo through the Design tab's own cached listing when the line's link is a GitHub URL and the tab's gate passes -- and `state` (`Design`, `Spec`, `Complete`, `Archived`), `where` (`hub`, `repo`) and `path` (the document to open) say what was found; a design that cannot be read leaves them empty and the line stands as last written. The card page draws it as a chip that opens the design's reading room |
| `previous_round` | the `> Previous round:` line, as written (relative to the card's folder) | `null` when absent; on the list and the detail route. Held by `Tests/fixtures/parsers/previous-round.md` from both suites |
| `commits` | the commit bullets (`regex.commitBullet`), counted | `0` for `- (pending)` and for a card In Progress only by a `**Started:**` line. What the web's *Create PR* gate reads -- a card with none has nothing to open a pull request from (`web/src/modules/ado/cardActions.ts`) |
| `modified` | the last commit that touched the file, when the hub is a git repository; else the file system | what Home's list sorts by -- a write that changes nothing must not happen. A day from git is the commit's AUTHOR instant on the reader's clock (`%at`), the same rule in `tkStatus` and `/api/status`, so the two cannot show one card two days. Both read it from ONE `git log` of the folder, not one per card: the newest commit that names the file, so a renamed card's day is the commit that renamed it and a card moved from `backlog/` the commit that moved it. A card the log never names (not yet committed) reads the file system, as every card does in a hub that is not a repository. `Tests/fixtures/status-modified/history.json` holds both halves to one day per shape |
| `path` | the file system (detail route only) | the file's absolute path on the agent's machine, shown on the card page with a copy button -- the address a person hands to an assistant |

## Who writes a card

**The CLI, and nothing else.** The web changes a card only through `POST /api/cmd/{name}`, which runs the
verb; there is no native route that CREATES a card in `current/`. Every write goes through `Write-CardText`:
UTF-8, no BOM; a file the tool CREATES is LF (`-New`), a file it EDITS keeps the line endings it has
([CLI](../CLI.md#the-bytes-a-card-is-written-with)). Every reader tolerates both endings. No agent
route edits a card natively either. The agent's own writer, `agent/core/cards.py`, keeps the same edit
rule -- the file's own line ending, no BOM -- for the one hub file it does edit, a meeting session
(`PUT /api/manager/{filename}`), which is not a card.

| Verb | Does to the file |
| --- | --- |
| `NewPrompt <id>` / `-Title` | creates it from the type's template, in `backlog/`; `-Now` in `current/`. For a card already in `current/` or `backlog/` it RETURNS that card and writes nothing -- found by id, whatever the file's extension (a card kept as `.txt`, or with none, is a card); a backup copy, a dot file and a dated record are not. `-Design <name\|id>` adds the `> Design:` header line; `-From <record>` adds the `**From:**` footer line |
| `ThreadHash` | adds commit bullets under `Commits:`; fills `[commit]` placeholders in PR replies with the newest commit it adds, or the `-Hash` named, and leaves them when it adds none. A card in `backlog/` is moved to `current/` first |
| `NewPR` | writes `PR URL:`. A card in `backlog/` is moved to `current/` first |
| `PublishPR` | writes `PR published: <url>` on the line under `PR URL:`, once -- a record, not state |
| `GetPRComments` | writes `PR URL:` if absent; appends review rounds under `## PR Review Comments`. Append-only, safe to re-run. It also writes a side record, `pr-comments/<date>-<repository>-PR<id>.md` in the Space, added to rather than replaced by a second fetch the same day, except with `-OutputFile`, which writes only the file it names ([CLI](../CLI.md)) |
| `Billable` | adds or removes `**Billable:** no` |
| `Route <id> -Assign` | writes `**Assigned:** me` for `me`, or writes (or rewrites) the one `**Agent:** <current id>` line for a size, on a card with no issue behind it -- a card with an id of its own, or any card in a Space with no tracker or a local one; nothing else in the file moves (Team Agile) |
| `Route <n> -Seat <seat>` | on a GitHub issue's own card (its number, in `current/` or `backlog/`), writes (or rewrites) the one `**Assigned:** <size\|me> (seat <address>)` line after the tracker's write; an issue with no card is routed and the line is not written (Team Agile) |
| (the lead) | rewrites `**Agent:** <model id>` by hand whenever the work changes hands, and confirms it at sign-off, before the pull request -- the model that did the work, its own or its builder's, as the build prompt says. A builder does not write it |
| `NewItem -FromCard` | files the card as a GitHub issue -- its name and Summary, the body ending `Toolkit card: <id>` -- and writes the issue's URL into `**ADO Link:**`; refuses a card that is already linked |
| `Cover` | copies a picture into `<space>/assets/<card key>/` and writes `**Cover:**` (or `**Before:**`); `-Remove` deletes both. `NewPrompt -Cover` / `-Before` attach the same way at birth |
| `Move` | adds `**Started:**` or `**Review:**` with today's date (a `backlog/` card moved to `current/` first); `-To Done` is `Archive`; `-To Active` / `-To Backlog` move the file between `backlog/` and `current/` and write nothing |
| `Archive` | moves it from `current/` or `backlog/` to `archive/`, stamps `**Closed:**`, refreshes its package links. Already in `archive/` (by id or exact name): says so, exit 0 |
| `Land` | once the tracker says its pull request is merged: adds the landed bullet under `Commits:` (below), then closes the issue through `CloseItem` and archives through `Archive`, each as it is. Finds the card in `archive/` too, and writes into it there -- never a second round. A step already done is skipped |

## A whole card

`samples/hub/demo/current/214-search-returns-duplicates-when-tags-overlap.prompt.md` is a complete, real
example in the In Progress state; `US-209-...` beside it is in Code Review, `Spike-K7M2-...` is a card with
no work item, and `demo/archive/` holds two that are Done. The parser fixtures
(`Tests/fixtures/parsers/`) are one card per state.

## What is NOT in the model

Hours. A priority. An order within the backlog. A parent or a child. A due date. A status
field -- Backlog is a folder, not a field. Any of them may come (a priority and an order, by design,
will not); none is here, and a reader should not look for one.
