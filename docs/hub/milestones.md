# Releases -- the order file

A **release** is the toolkit's own plan: the cards a Space means to ship together, in order. It is two
things, and they live in two places. Its **membership** is on each card: the card's `**Release:**` line,
or on an older card its `**Milestone:**` line ([the card](cards.md#milestone-and-sprint-two-lines)), naming the release as written -- or, for a release tag, in either spelling: a card naming `1.9.0` is a member of `v1.9.0`. Its **order** -- which card comes first -- is one
small file per release. The file holds only the order, so moving a card edits one line of one file and
never touches a card: no rank line on every card, nothing for two machines to conflict over when the hub
syncs.

Two words, two owners. A **release** is the hub's: the order file and the card's line, written by `Plan`.
A **GitHub milestone** is the tracker's, written by `Route -Milestone`, and shown on the Stats tab and Team
Agile's Releases tab. The two can name the same title, and can differ: nothing here writes the tracker, and
nothing on the tracker writes a card's line.

**New names, and the old ones read forever.** A new card's line is `**Release:**` and a new order file goes in
`releases/`. A hub written before has `**Milestone:**` lines and a `milestones/` folder, and nothing migrates
them: every reader accepts both names, and `Plan` edits a card's line and an order file where they are. The
`-Milestone` switch and this file's own name keep their older names too.

## Where

`<promptsRoot>/<promptsFolder>/releases/<slug>.md` -- a sibling of the Space's `current/`, `backlog/`
and `archive/`. The folder name is `consts.json` `folders.releases`; `folders.milestones` is its older name,
`milestones/`, where a hub written before keeps its files. It belongs to a Space: a hub-root
sibling such as `growth/` or `manager/` has none. A Space where no card has been ranked has no folder,
and that is not an error.

`<slug>` is the release's title slugged the way a card's slug is: lowercased, every run of anything but
`a-z` and `0-9` one hyphen, trimmed, at most 60 characters. `M2 -- 1.2.0` is `m2-1-2-0.md`.

### Where the order file is

A release's file is the title's `<slug>.md` in `releases/`, else in the older `milestones/`, and only a file
whose `#` heading names the title exactly is that release's. So a hub that has both folders reads both, and a
title with a file in each reads the one in `releases/`.

| The Space holds, for the title's slug | The release's file |
| --- | --- |
| a file in `releases/` naming the title | that one |
| a file in `milestones/` naming the title, none in `releases/` | that one, read and edited where it is |
| a file in both naming the title | the one in `releases/` |
| a file in `releases/` naming another title, one in `milestones/` naming this title | the one in `milestones/`: the heading decides |
| none naming the title | none yet; `Plan` creates `releases/<slug>.md` |
| a file at the slug with no `#` heading, or empty | none, and the slug is taken: `Plan -Milestone` refuses, naming it |

`Select-P20ReleaseOrderFile` (`Scripts/Get-MilestoneOrder.ps1`) and `release_order_file()`
(`agent/core/parsers.py`) are the rule, held to one table, `Tests/fixtures/parsers/card-release.json`
(`tkTestToolkit -Plan` and `Tests/test_parsers.py`); `Plan`, `Backlog`, the Backlog route and `Plan -Rank`'s
disk read all go through it.

## One release, one file

```markdown
# M2 -- 1.2.0

**Theme:** the standup sees the work
**Created:** 2026-11-02

## Order

- K7M2 the one that unblocks the rest
- 141
- Q4R9
```

| Part | What it is |
| --- | --- |
| `# <title>` | the exact string a card's release line names, case and all. A file whose heading names a different release is not this release's |
| `**Theme:**` | one line on what the release is for. `Plan` writes `(not set)`, and the line is a person's to fill in |
| `**Created:**` | the day the file was made |
| `**Maintenance:**` | `yes` (any case) marks the release a maintenance plan, judged within its own `major.minor` line only ([the rule](#a-plan-a-release-named-for-its-tag)); any other value, or no line, is an ordinary plan. Written by hand: `Plan` does not write it and has no switch for it |
| `## Order` | one bullet per card, `- <cardId>`, with an optional note after the id. **The line order is the rank**: there are no numbers, so a move is one line removed and one inserted |

Anything outside `## Order` -- a paragraph under the title, a `## Notes` section -- is free text a person
may write. It is never read as the order and never rewritten. Inside `## Order`, a line that is not a
bullet is kept where it is and not read. The file is written UTF-8 with no BOM, LF when `Plan` creates it,
and an edit keeps the terminator the file already has (`Write-CardText`).

## How the order is read

The ranked list is the file's ids that a card naming that release on its release line still answers, in file
order. Then come the members the file does not list, by their `**Created:**` day, oldest first (a card with
no date last, a tie broken by id) -- **unranked, never dropped**. On the first day every member is unranked.

An id in the file with no card, or whose card names another release, is skipped and counted as
**stale**. A reader never deletes it; it stays in the file until a person does. A card that is archived
leaves the open cards, so its line reads as stale too. The cards read are the Space's open ones, in
`current/` and `backlog/`.

| Input | Read as |
| --- | --- |
| an id in `## Order` whose card names this release | ranked, in file order |
| a card naming this release that the file does not list | unranked, by created |
| an id with no open card | stale -- counted, skipped, kept |
| an id whose card names another release | stale -- and not a member here |
| an id listed twice | ranked once, at its first line |
| no file, or a file with no `## Order` | nothing ranked; every member unranked |
| a CRLF file | read the same |

`Get-P20MilestoneOrder` (`Scripts/Get-MilestoneOrder.ps1`) and `milestone_order()`
(`agent/core/parsers.py`) are the readers, one per half, held to one table,
`Tests/fixtures/parsers/milestone-order.json` (`tkTestToolkit -Plan` and `Tests/test_parsers.py`). The
slug rule is in the same table.

## The one writer: `Plan`

| Call | What it does to the order |
| --- | --- |
| `Plan <id> -Milestone "<title>"` | appends the id at the bottom of that release's order -- in the file the rule above finds, wherever it is, else a new one it creates in `releases/`; if the card was in another release, its line leaves that file. A card already listed is not added twice |
| `Plan <id> -Rank top` / `up` / `down` / `<n>` | moves the card's line within its release's order. A position counts the cards the order ranks, from 1, so a stale line is never a step; past the bottom is the bottom. A card the file does not list yet joins it at the bottom first. No card is touched |
| `Plan <id> -Remove`, `Plan <id> -Remove -Only Milestone` | the id's line leaves the order, with the card's line |
| `Plan <id> -Sprint "<title>"`, `-Remove -Only Sprint` | nothing: a sprint is not a release |

`-Rank` on a card with no release refuses, exit 2, naming `Plan <id> -Milestone`. So does `-Milestone`
with a title that has no letter or digit to slug, and with a title whose slug is a file already holding
another release's order, in either folder (`releases/<slug>.md is the order of 'X', not 'Y'.`): two titles cannot share one
file, so one of them is renamed, on its cards and in that file's heading. A file at the slug with no `#` heading at all is taken the same way (`releases/<slug>.md has no '# ' heading, so it is
not read as the order of 'Y'.`): no reader would find the title's rank in it. **Every `Plan` mode that would touch
it refuses** -- `-Milestone` into the release, `-Rank`, `-Remove`, `-Remove -Only Milestone`, and moving a card out of
it to another release -- before the card or the file is written, so nothing is ever a silent no-op. Add the heading to
that file, or move it aside, and plan the card again. Nothing else writes
this file: it is a hub file a person may also edit by hand, and editing the order by hand is a legitimate
way to rank.

Who may rank is the team lead's and the PM's call on a local or GitHub Space; a builder does not. Until a
Space has seats, whoever runs the verb ranks.

## The Backlog: the order as a table

The Backlog is the cards in a Space's `backlog/` as one table -- rank, id, type, release, tags, age and
title -- and its order is the releases' order. A release's cards already in play sit in the same table, in
their ranked place and marked **in play**, so a release reads 1, 2, 3 from its top. `Backlog` prints it and `GET /api/backlog` serves it, from
the same rule:

1. **Release by release.** A release is in the table when a card in `backlog/` names it, or when a card is
   [carried](#a-card-carried-from-a-tagged-release) into it. Releases that have a file go first, by the file's `**Created:**` day (a
   file with none after the dated ones), a tie by title. Then the releases that have no file yet, by
   title. A release has a file when the rule finds one ([Where the order file is](#where-the-order-file-is)):
   `releases/<slug>.md`, else `milestones/<slug>.md`, whose `#` heading names the title exactly -- the same
   lookup `Plan` makes.
2. **Inside a release**, every member in its order -- the ranked cards, then the unranked, as "How the
   order is read" says -- the ones in `current/` among them, marked in play.
3. **Then the cards in `backlog/` with no release**, oldest `**Created:**` first, no date last, a tie by id.

**Rank** is the card's place among its release's ranked cards, from 1 -- the count `Plan <id> -Rank <n>`
uses, and the `#2 of 3` it prints. Because a card in play is shown in its place, the numbers on the page are
the numbers `Plan` takes. An unranked card, and a card with no release, has no rank. A card in play is
there to be seen, not worked: the table's actions are for the waiting cards. **Age** is the whole days since `**Created:**`,
0 for a day in the future, none for no date or an impossible one. **Type** and **title** are read from the
card's `#` heading: a configured type name, the id, a colon, then the title; a heading that names no type
has none, and the whole heading is the title.

The filters -- `-Milestone` (the release), `-Tag`, `-Type` on the verb, `?milestone=`, `?tag=`, `?type=` on
the route, each keeping its name -- go together (AND) and match ignoring case; the type ignores spaces too, so
`UserStory` is `User Story`. The verb's table heads the column `Release`, and its count line names the
filter (`-- release 'm2'`). A filtered row keeps its rank, because the rank is the release's and not the table's. Sorting a column is
a view: nothing about the table ever writes a file, and only `Plan` changes the order.

| Input | Read as |
| --- | --- |
| a card in `backlog/` | a row |
| a card in `current/` naming a release that a waiting card names | a row in its place, marked in play |
| a card in `current/` naming the release a card is [carried](#a-card-carried-from-a-tagged-release) into | a row in its place, marked in play |
| a card in `current/` whose release no waiting card names and no card is carried into, or with no release | not a row |
| a release's file at the title's slug whose heading names the title | the release has a file: sorted by its `**Created:**` |
| a file elsewhere, or whose heading names another title | no file for that release |
| a release's file with no `**Created:**` | after the dated files, before the releases with no file |
| a card the order does not list | after the ranked ones, by created; no rank |
| a card with no release | after every release, by created; no rank |
| no date, or `2026-13-45` | sorted as written; no age |

`Get-P20BacklogRows` (`Scripts/Read-Backlog.ps1`) and `backlog_rows()` (`agent/core/parsers.py`) are the
readers, one per half, held to one table, `Tests/fixtures/parsers/backlog-order.json`
(`tkTestToolkit -Backlog` and `Tests/test_backlog.py`).

### The tracker half: each card's issue, and the issues with no card

On a GitHub Space, `GET /api/backlog` -- and `Backlog -AsJson`, which prints the same shape -- joins the rows to
the Space's open issues, one `gh issue list` read. The agent's is the kept tracker read (`read_tracker` in
`agent/solitaire/tracker.py`): each answer is kept 60 seconds, and it is served from the standup's all-states read
while that one is fresh. The route waits on it -- the folder rows come with the join, not before it -- so the page
reads as loading on a first load until `gh` has answered or been kept; a refresh keeps the list drawn and spins its
Refresh button. A card **holds** an issue when its own `**ADO Link:**` is the issue's address, ignoring letter case and a
trailing slash. Each row then carries:

| Field | Read as |
| --- | --- |
| `number`, `url` | the issue the card holds; none for a card that holds no open issue |
| `severity` | the issue's first label that Triage's severities name (`Config/ceremonies.json`), or an earlier spelling of one (`sev2` for `p2`, `triage.formerly`), said as the configured name, none for none |
| `opened` | the day the issue was opened; else the card's `**Created:**` day |
| `state` | the card's own state ([the card](cards.md)): Backlog, Active, In Progress or Code Review |
| `release`, `from_milestone` | the release rule, below |

**The release rule.** An item's release is, first that holds:

1. its card's release line -- the one `Plan` writes, and the `milestone` the row already carries;
2. the release whose order file **wraps** the GitHub milestone its issue is in -- a
   `**GitHub milestone:** <title>` line ([A plan wraps GitHub milestones](#a-plan-wraps-github-milestones)),
   which names the release by the file's `#` heading. `releases/` is read before `milestones/`, each by name, and
   the first file to wrap a milestone keeps it. Such a row has `from_milestone` true, and the page marks it
   `from GitHub milestone`;
3. none.

The card's stated line always wins over the derived one, and a group is headed by the release's title, never
the milestone's. The open issues no card holds come after the rows as `issues` -- number, title, address,
severity, opened, their GitHub milestone and the release that wraps it, newest first (opened, then number). A
`-Tag` or `-Type` filter keeps none of them (an issue with no card has neither), and `-Milestone` keeps those
whose release it names. Where the tracker is not asked -- a Space that is not GitHub, a local one, `gh` missing
or signed out -- `tracker.ok` is false with the sentence why, every row keeps its card's own fields, and no issue
is listed. `Get-P20BacklogIssues` and `Get-P20BacklogWraps` (`Scripts/Read-Backlog.ps1`) and `backlog_issues()`
and `backlog_wraps()` (`agent/core/parsers.py`) are held to one table, `Tests/fixtures/parsers/backlog-issues.json`.
Beside them the read carries `severities`, Triage's labels in the ceremony's order, which is the order the
page's Priority sort follows.

`Backlog -AsJson` prints the route's keys, in the route's order, from the same rules -- `carried_from` and `carried_line` on each row included -- all but
`releases` ([The release's state on the group line](#the-releases-state-on-the-group-line)), which only the
page draws; the last, `releases_reason`, is printed under the route's own name. Two things follow Triage's
existing split between the CLI and the agent rather than the route: its `tracker.reason` is the CLI's sentence
for why the tracker was not asked (the CLI names a local Space's status, a missing `gh` and an address it cannot
read in its own words), and it reads one repository, as the CLI's `Triage` does, where the agent reads every
repository the Space names.

### The release's state on the group line

`GET /api/backlog` carries `releases`: each release title the list groups by, mapped to its state, by the
rule the Releases read draws its pages by ([Releases: what shipped, read from
git](../modules/solitaire-agile.md#releases-what-shipped-read-from-git)):

| State | When |
| --- | --- |
| `shipped` | the title is a release tag the Space's clone has -- a tagged release that still holds an item not Done. The list draws a shipped group only for what is not [carried](#a-card-carried-from-a-tagged-release): an issue a wrapped milestone placed there, a card placed there only by a wrap, and -- where no release is in progress, so there is nowhere to carry it -- an open card whose line names it |
| `inProgress` | the release in progress: the lowest plan not passed -- no release tag of its own major at or above it, and none in the next major (a plan marked `**Maintenance:** yes`: none on its own `major.minor` line); with no tag, the lowest plan. Plans are matched by version, `1.9.0` and `v1.9.0` being one |
| `planned` | every plan after it |
| none -- the title is absent | anything else: a title that is not a release tag (`[v]<major>.<minor>.<patch>`, `regex.releaseTag`), a version that was never tagged and has been passed (a release tag of its own major is above it), a GitHub milestone's title |

A plan is a release-tag title named by the release line of a card that has not shipped -- in `current/`,
`backlog/` or `archive/`, as Releases reads them -- or by an order file the order-file rule resolves that title
to. A card has shipped when every commit of it the clone has is in a release tag (the squash bullets the clone has
stand for it, else its other commit bullets; a hash the clone lacks is skipped; a card with none has not shipped),
whatever folder it is in, and its line then names no plan: a release named only by such cards is no plan. The tags are the
clone's own, read in the Space's checkout: `spaceCheckouts.<slug>.path` first, then the nav shortcuts' paths and
`<wsRoot>/<repo>`, as the CLI searches less the folder you stand in
([configuration](../CONFIGURATION.md#spacecheckoutsslugpath----a-spaces-checkout-on-this-machine)). Each candidate
is the checkout's `rev-parse --show-toplevel` and `remote get-url origin`, then the clone's `for-each-ref`; a card's
commits are asked of the same clone by one `rev-list <tag> ^<the release before it>` per release tag -- the CLI's
own range read -- and one `rev-list --no-walk --ignore-missing` per hundred hashes the cards of `current/` and
`archive/` name -- none fetching. The agent keeps each walk in memory, keyed on the tag's object id and the previous
release's (read in the same `for-each-ref`; nothing is written, and it is bounded per clone, never evicting a walk the request in hand reads, guarded for the worker threads, and not kept at all in a shallow clone, whose `shallow` file in the git directory says its history stops short), so after the first
request a read walks nothing and a new release walks once. A walk that fails is never kept and never read as
"not shipped": that release is read by its tag name alone, as before, and `releases_reason` on the response says
which ones, in a sentence (also logged), and so does a read of the cards' hashes that failed -- those cards are then not recognised as shipped; nothing on the page draws it. The CLI says the same words (`consts.json` `rituals.releaseWalkFailed` and `releaseHashesUnread`, `{tags}` the failed tags joined with a comma and a space, the two joined with one space, `""` when every read answered): `Backlog` prints them as a plain note under its table, `Backlog -AsJson` carries them as `releases_reason`, and `Releases` prints them under its header and carries them as `releasesReason`. The CLI reads such a release as the agent does -- it holds nothing known, so a card that shipped only there reads as in no release -- and now says so. A squash bullet is read in any case, as the CLI reads it, so a hand-written `Squash-Merged to` counts. With no clone found, or one git cannot read, `releases` is empty and no line carries a
word -- what it says for a release the Releases read does not know. It is read whether or not Team Agile is
on: the state is the release's. A closed GitHub milestone has no word of its own.

The rule is the CLI's `Get-P20ReleaseStates` (`Scripts/Read-Releases.ps1`) and the agent's `release_states`
(`agent/core/parsers.py`), held to one table, `Tests/fixtures/parsers/release-states.json`, whose cards state
the Releases read's `shipped`. The agent reads that state from the clone (`card_commit_hashes`, `card_shipped`,
`release_hash_read`), the CLI Backlog through Releases' own helpers (`Get-P20BacklogPlanCards`), and the hashes a
card names are held to `Tests/fixtures/parsers/card-commit-hashes.json` from both halves, so a card named for a
later release that an earlier tag already holds no longer makes that release the one in progress on the Backlog,
and a waiting card carried into it stays where its own line puts it. `Backlog -AsJson` prints the route's keys but `releases`; it carries `carried_from` and `carried_line` as the route does.

### A card carried from a tagged release

A card is planned for a release by its release line, and a release can be tagged without it. The Releases tab
carries such a card into the lowest ordinary plan in progress, marked `Carried from <tag>`; the Backlog does the same, by the
same rule, so the two tabs agree. It is derived on every read and never written: the card file is not touched, and
its release line still names the release it was planned for.

- **Which cards.** A card in `current/` or `backlog/` -- always open -- whose own release line names a release tag
  passed: a release tag of its own major at or above it, on any line, tagged itself or not (a `v1.0.5` below a newest
  `v1.1.0` that was never cut counts), or any release tag in the next major (`v2.0.0` passes every `1.x` plan; a tag two majors up passes nothing). A plan marked `**Maintenance:** yes` is passed only by a release tag on its own `major.minor` line. What it is carried into is the lowest ordinary plan in progress -- never a plan marked `**Maintenance:** yes`, so where the next release is such a plan the carried go to the plan after it, and where no ordinary plan is in progress they stay where their line puts them -- which a card a release tag already holds
  does not name ([the state](#the-releases-state-on-the-group-line)). That is Releases' CARRIED rule, `Invoke-P20ReleasePlan` (`Scripts/Read-Releases.ps1`), and the
  agent's `release_plan_carried` (`agent/core/parsers.py`).
- **Where it sits.** A group is a group however it came to exist: where the carry puts a card into a release in
  progress that no card in `backlog/` names, the group exists all the same, and holds every member it would hold
  if a waiting card named it -- the cards in `current/` whose release line names it, in their ranked place from
  its order file or unranked, marked in play, as in any other group. How a group came to exist changes nothing
  about which cards it holds (`release_carry_into` in `agent/core/parsers.py` and `Get-P20BacklogCarryInto`, read
  before the rows are). In the release in progress's group -- the lowest plan not passed,
  by the same rule as [the group line's state](#the-releases-state-on-the-group-line) -- not ranked there (it is not
  in that release's order file), first among that group's unranked rows, the oldest plan first and then by file
  name. That is the one difference from Releases, which lists the carried before every other card of the release;
  here the ranked rows stay at the top, so ranks read 1..n. The row's `release` is that group; `carried_from` is the plan its line names and
  `carried_line` the mark, `Carried from <tag>`, in the words of `consts.json` `rituals.releaseCarried` (one string
  for the Releases read's `carriedLine` and this row). The page draws it as the Releases tab does, an outline,
  rounded, informative badge. The Reorder controls skip it. The CLI's `Backlog` does the same (`Get-P20BacklogCarried`,
  `Scripts/Read-Backlog.ps1`): its table shows `v1.2.0 (Carried from v1.1.0)` in the Release column, and `-AsJson`
  carries `carried_from` and `carried_line`. `-Milestone` (and the route's `?milestone=`) matches the group a row ends
  in -- `v1.2.0` keeps a card carried into it and `v1.1.0` does not return it -- and is applied after the carry.
- **What does not move.** A card whose line is empty, names a release not yet tagged (planned, or the release in
  progress itself), or names a title that is no release tag; a row placed only by a wrapped GitHub milestone, and
  an open issue no card holds -- Releases carries by a card's own line and fills a plan from its own wrapped
  milestones only; and every row where the clone's tags are unknown (no clone on this machine) or there is no tag
  at all.
- **No release in progress.** Where every plan is already tagged, Releases carries the card under no tag, with a
  sentence ("No plan for the next release yet..."). The Backlog has no group of that kind, so the card stays in
  the release its line names, as before; `Plan <id> -Milestone v<next>` starts the plan and the card moves.

`Tests/fixtures/parsers/backlog-carry.json` holds the halves to one table: the agent's group for each row
(`Tests/test_backlog_carry.py`), the CLI Backlog's (`Tests/Test-Backlog.ps1`), and Releases' carried cards and the
release they go into (`Tests/Test-Releases.ps1`).

### The Backlog list

On a connected GitHub Space, Home has a **Backlog** tab after the Board (`/ranked`): this table
([the web UI](../modules/ado.md#the-web-ui)). Each release is a group, its ranked cards numbered from 1, then the
cards it does not rank and the issues its milestone placed; then **Cards with no release**, oldest first, as
lines -- the card's number and title, its state and age (`Active · 9 days ago`) at the end, and its `⋯` menu; then
**Issues with no card**, newest first, ten to a page (the pager with the eleventh, centred under the table as every list page centres its own). A row shows its rank, `#n` (or the card's id) and title,
the type, the priority (the column headed `Pri`) or `—`, the card's state or `No card yet`, the day it was opened, and **Open on GitHub**.
The header counts what is ranked, what waits for a release and the issues with no card, and offers a Sort (Rank,
then Opened newest, Type, Priority and Title) -- any sort but Rank is a view, says so in a dashed line, and has
**Back to rank order**. Where Team Agile is on, it links to Triage with the count of issues nobody has yet.
A card whose release was tagged without it sits in the release in progress with a `Carried from <tag>` badge
([a card carried](#a-card-carried-from-a-tagged-release)).
A release's hint reads `ranked`, or `nothing ranked yet`, after the release's state where the read knows one:
`v1.12.0 · in progress · ranked`, `planned`, or `shipped` (the Releases tab's own names, lowercased, in the same
muted text -- [The release's state](#the-releases-state-on-the-group-line)). An issue with no card shows `—` for
its type: the read does not carry one.

The list opens read-only. **Reorder**, first in the header, turns ranking on and reads **Done** while it is on
(a toggle, `aria-pressed`); under any sort but Rank it cannot be pressed, and the sort's dashed line adds
"Ranking works in rank order only." In Reorder each ranked card's rank becomes a select of its release's places,
1 to N, and picking one moves the card there; a grip before the title drags it within its release, with a line
across the table where it will land (a row in another release has no grip and takes no drop), and Alt+Up and
Alt+Down on the grip move it a place; and a `⋯` menu holds **Move to top**, **Move up**, **Move down** and **Move
to bottom**. A row a GitHub milestone placed, and an issue with no card, has no rank to move: ranks live on
cards, in the order file.

Every move is **held five seconds** before it is written. The row is drawn in its new place at once, tinted, and
a strip above the groups says what moved and counts down -- `Moved #693 to 2 in v1.11.0. · saves in 4s` -- with
**Undo**. Several moves held are one line that names the newest and counts the rest:
`Moved #693 to 2 in v1.11.0. · saves in 4s · 1 more held`. Undo takes back the newest held move alone. While an
older one is still held the strip goes on to it, with its own countdown and the tail if more remain, and the page
says `Undone. #693 is back where it was.`; the last one undone says `Undone. Nothing was written.` When the hold
ends the move is
written as `Plan <card> -Rank <n>` through the bridge, the strip says `Saving…` and then ends `Saved.`; a refusal
puts back that move alone -- a newer move held in the same release stays where it was put, and is still written
-- and says the verb's sentence on the strip, `#693 not moved: <sentence>`. A move held when the
page is left is written then, and one refused after it has gone is said above whatever page is open. A rank is
a line of the hub's order file and never a tracker write, so a misdrop costs nothing outside ToolKit.

The page also places an item with no release in one. Such a row's last control is a `⋯` menu in
place of the link, which moves inside it, last: **Choose its release…** on a card, **Make a card and choose its
release…** on an issue with no card. Either opens a picker under the row -- the release, then **Plan it** or
**Make the card and plan it**, then **Cancel** -- whose releases are the list's own release groups, in its
order, the first chosen. **Plan it** closes the picker and moves the row to the bottom of that release at
once, held as a move is (`Planned #642 in v1.11.0.`), and Undo puts it back. When the hold ends it is `Plan
<card> -Milestone "<release>"` through the bridge, so the card lands at the bottom of that release's order. An
issue with no card gets its card first, `NewPrompt <n> -ReadOnly`, since ranks live on cards: the card lands in
`backlog/`, and `-ReadOnly` because placing an issue is not taking it, so nothing is assigned on GitHub. A
refusal at either step puts the row back and says the verb's sentence on the strip; where the card was made and
`Plan` refused, the next read shows it as a card with no release.

Back from Team Agile's Triage, a green line above the groups says how many issues were routed there since the
list last looked and the release those now in one sit in -- `Back from Triage: 4 issues routed, 2 of them in
v1.11.0, marked new.`, `both in v1.11.0` or `all 3 in v1.11.0` when every one landed, `in a release` when they
landed in more than one, and `none in a release` when none did. They arrive placed by their milestone, not
ranked, so the line says which release and never where in its order. Those rows wear a small filled `new` mark
in place of their milestone mark, until **Dismiss**. The list reads the tracker again first,
since `Route` wrote it. What Triage routed is held in the page's memory alone, so nothing of it survives a
reload. Where reading the tracker again fails, no line is drawn.

### Why rank

A rank is a decision made **once, ahead of time**: which of a release's cards is pulled next. Without one, the
choice is made again every time someone is free, by whoever is looking, from whatever they remember -- and the
oldest, loudest or easiest card wins. With one, the choice is already made:

- **It says what makes the tag.** A release ships when its tag is cut, and the cards near the top are the ones
  it was planned around. When time runs out, what slips is the bottom of the list, and everyone knew that in
  advance.
- **Leads and builders read the same order.** The lead ranks; a builder takes rank 1. Nobody has to ask what is
  next, and two people do not start the same thing.
- **It is cheap to change.** The order is a file in the hub, never the tracker, so re-ranking costs nothing
  outside ToolKit and a wrong move is put back the same way.

### A short walk-through

On a GitHub Space with a few cards in `backlog/`:

1. `Plan <id> -Milestone v1.2.0` on three cards: the Backlog tab shows a `v1.2.0` group, the cards ranked 1, 2
   and 3 in the order you planned them -- each joins at the bottom.
2. Press **Reorder** and pick `1` in the third card's rank select (or `Plan <id> -Rank top` in a terminal): it
   reads 1 at once, the other two 2 and 3, and five seconds later the strip says `Saved.` That is the whole act
   of ranking -- the next free hand takes rank 1. Pick again and press **Undo** inside the five seconds: nothing
   is written.
3. Sort by **Opened newest**: the dashed line says it is a view. **Back to rank order** puts the ranks back, and
   nothing was written.
4. A card with no release sits under **Cards with no release**; `Plan <id> -Milestone v1.2.0` moves it in, and
   so does its row's **Choose its release…** on the list.
5. If the Space's order file for `v1.2.0` says `**GitHub milestone:** Sprint 4`, an open issue in Sprint 4 with
   no card shows in the `v1.2.0` group with the `from GitHub milestone` mark; `NewPrompt <n>` makes its card. An
   issue in no release has **Make a card and choose its release…** on its row instead.

## A plan: a release named for its tag

Before its tag, a release is a **plan**: the cards aimed at one target tag, in order. A release whose title is a
release tag -- a version with or without its `v`, `[v]<major>.<minor>.<patch>`, nothing after it, the rule a git tag is read by --
is a plan; any other title reads exactly as it does above, and is no plan. Nothing new is written for it:
`Plan <id> -Milestone v1.7.0` writes the card's `**Release:** v1.7.0` line and appends it to
`releases/v1-7-0.md` (the title slugged as every title is), headed `# v1.7.0`, with its `**Theme:**`,
`**Created:**` and `## Order` as above. No file is migrated.

```markdown
# v1.7.0

**Theme:** the standup sees the work
**Created:** 2026-11-02

## Order

- K7M2
- 141
```

What the plan is worked out to be, each time it is read, by `Releases` from the Space's clone
([Team Agile](../modules/solitaire-agile.md#releases-what-shipped-read-from-git)):

| Read | From |
| --- | --- |
| **the next release** | the lowest plan not passed (no release tag of its own major at or above it and none in the next major; with no tag, the lowest plan), named by a card's line or by an order file's heading; the Releases tab opens on it, named for its tag |
| **its cards** | every card in `current/`, `backlog/` and `archive/` whose release line names it, in the order this file gives and then unranked by `**Created:**` -- the order rule above, read over the archive too, because a finished card is part of the release |
| **each card's state, and the progress** | the one state rule ([the card](cards.md#state-is-derived-never-stored)), and the `Done` cards of all of them |
| **carried** | a card whose line names a passed plan shows first in the lowest ordinary plan in progress (never a maintenance plan), marked `Carried from <tag>`, when it is still open in `current/` or `backlog/`, whatever it shipped in, or archived with a commit in no release yet |
| **a shipped release, by its plan** | each release tag's cards in three groups: **planned and shipped**, **planned and carried forward** and **shipped without being planned** -- read from these same release lines as they stand, with no plan file kept from the day it was cut (below) |
| **the plans after it** | every plan above the next release, in version order, each its own page on the Releases tab after the next one's, `Planned`: its cards and the GitHub milestones it wraps read by the same rule, its own `-rc` tags as its checkpoints (`v2.0.0-rc.1` is `v2.0.0`'s), nothing carried in unless it is the lowest ordinary plan in progress -- where the next release is a maintenance plan the carried sit on the ordinary plan after it -- and no notes, suggested version or dates |

A plan's title is read from an order file only where the rule above finds that file for that title, and from a
card's line only where the card has not shipped. A plan is **passed** when a release tag of its own major version is at or above it, on any line, or any release
tag exists in the next major (`v2.0.0` passes every `1.x` plan), and the cards naming a passed plan are carried.
A stray far-ahead tag two majors up (`v10.0.0` typed for `v1.10.0`) passes no `1.x` plan; one in the same or the
next major does ([Known gaps](../KNOWN-GAPS.md#a-stray-tag-in-the-same-major-version-passes-the-plans-below-it)).
A maintenance plan -- its file carries `**Maintenance:** yes` -- is judged within its own `major.minor`
line only, so a `v1.7.1` so marked stays in progress after `v1.8.0` is tagged or `v2.0.0` is cut, and its page counts
commits, notes and the suggested version from its own line's newest tag (`v1.7.0`; the newest tag below the plan where the line has none), suggesting patch releases only. A plan is its version: `1.9.0`
and `v1.9.0` are one plan, shown under its plan file's spelling, else the spelling of the first card that names it -- "first" being the first by card file name, compared ordinally, ties in the order read (`current/`, then `backlog/`, then `archive/`), over every card of `current/`, `backlog/` and `archive/` that has not shipped. The Backlog groups its rows by the same rule over the same cards: cards naming `1.9.0` and `v1.9.0` are one group, titled the same way. Where one version has several plan files, `releases/` is read before `milestones/`, then by file name, ordinal, and `Plan` writes into the one that exists; only that file wraps GitHub milestones, and the release it names is the plan's shown title. A card whose line is not a release tag is a member of a plan only by its exact text, and `Plan <id> -Milestone 1.9.0` on a card already planned into `v1.9.0` rewrites the line and keeps its rank. A checkpoint (`-rc`,
with or without the `v`) is no release tag and passes nothing.

**Carried is derived, and never written.** When a tag is cut nothing runs: the next read sees the tag, the plan
it named becomes the record of what shipped, and the cards the tag did not contain read as carried. A carried
card's own line still names the plan it was aimed at, and its order file still lists it; `Plan <id> -Milestone
<the next tag>` moves it, when a person wants the line to say so.

**A shipped release keeps its plan the same way.** Nothing is stored when a tag is cut, and the order file
lives in the hub, not in the repository the tag is in, so there is no copy of the plan "as it was" to read.
What a shipped release was planned to hold is read from the cards' release lines as they stand -- which is
exactly what the plan was, because no verb moves a line when a tag is cut. A card is **planned for** a release
`T` when its line names a version above the release tag cut before `T` -- the highest version below `T`'s among the tags cut before `T`, by when it was tagged -- and at or below `T` (`T` itself, or a plan
the tags up to `T` pass, the tags cut at or before `T`, a maintenance plan only on its own line; `1.9.0` and `v1.9.0` are one version), or when it was **carried into** `T` (never a maintenance release): its line names a plan at or below the release
before `T`, and it was carried past that release by the carried rule and had shipped in none. Those are the cards
the Releases tab listed while `T` was being built. A patch tagged after a later release (`v1.7.1` after `v1.8.0`) is never
the release before that later one, so a card open on its line is planned for the later release and not marked carried from the
patch; the patch itself builds on the release below it (`v1.7.0`), so its own cards are planned for it and a card of
`v1.7.0` that it shipped is carried into it. A card has shipped "by" a release when it shipped in a tag cut at or before that release, not
in a lower version. A tag's time is its own moment -- an annotated tag's time, a lightweight tag's commit -- and tags at one moment, or a
set where any tag has no readable date, are read in version order. Then:

| Group | A card that |
| --- | --- |
| planned and shipped | is planned for `T`, and shipped in `T` (a card carried into `T` keeps its `Carried from <tag>`) |
| planned and carried forward | is planned for `T`, did not ship in `T` or before it, and is carried past `T` by the carried rule: still open, or archived with a commit only a later release holds (its `Shipped in <tag>` beside it) or none does yet |
| shipped without being planned | shipped in `T`, and was not planned for it |

A card planned for `T` that shipped in an earlier release, or archived with no commit here, is in none of the
three: it has nothing left to ship; where that leaves every card planned for `T` in no group, the release says
why -- `Every card planned for <tag> shipped in an earlier release.`, `... was archived with nothing to ship.`, or
both -- so it does not read as unplanned. The first release has no tag before it, so every card whose line names a
version at or below it, which the tags up to it pass, is planned for it. A release no card was planned for has no groups at all -- there is no
plan to compare against -- and its cards are one flat list with no heading, each row drawn as the groups draw
theirs. The order file orders the release in progress; a
shipped release's groups are in file order, the carried in the order the release in progress gives them. A
shipped release also shows the theme of its plan: the `**Theme:**` line of the order file titled with its tag.

## A plan wraps GitHub milestones

A plan may name the GitHub milestones it wraps, one line each, anywhere in its order file -- by convention
under the theme:

```markdown
# v1.7.0

**Theme:** the standup sees the work
**GitHub milestone:** Sprint 4
**GitHub milestone:** Sprint 5
**Created:** 2026-11-02

## Order

- K7M2
- 412
- 141
```

Each `**GitHub milestone:** <title>` line names one milestone by its title on GitHub, exactly. The lines are read
by the card-line rule: every one, in file order, the value trimmed, each title once; a placeholder (`(none)`)
or an empty value names nothing (`Get-P20ReleaseGitHubMilestones`, `Scripts/Get-MilestoneOrder.ps1`). The
stamp is `consts.json`'s `stamps.githubMilestone`: the `Releases` read reads the file for it, and the Backlog's
release rule reads it in both halves ([The tracker half](#the-tracker-half-each-cards-issue-and-the-issues-with-no-card)).
**The line is written by hand**: no verb writes it yet, and `Plan` leaves
it where it is ([No verb writes a plan's GitHub milestone line](../KNOWN-GAPS.md#no-verb-writes-a-plans-github-milestone-line)). Nothing here writes the tracker -- the milestone is GitHub's, created on GitHub, and an issue is
put in it with `Route -Milestone`.

`## Order` may then list an issue's number as well as a card's id: `- 412` ranks issue 412 where it stands. An
id the order file lists that is neither a member card nor a wrapped issue is skipped, as before. What the plan
reads from the tracker -- each milestone's issues, open and closed, in the plan's one list, joined to a card on
the id -- is [Team Agile's Releases read](../modules/solitaire-agile.md#releases-what-shipped-read-from-git).

**A shipped release lists the milestones it reached**, whether or not a plan wrapped them: every GitHub
milestone whose last issue closed in the release's window, by the reached rule the Milestones panel uses --
every issue closed, and at least one. The window runs from the moment the release tag before it, in time, was
cut to its own moment -- for a lightweight tag, the last second of the day its `CHANGELOG.md` heading dates
the release, in its commit's own offset, capped at the next release's moment and never before its own
commit, else its commit's time; an annotated tag keeps its own time -- so a milestone reached earlier than its plan said shows under the release where it was
actually reached, and under no other. A milestone with no issues is never reached; one reached since the newest
tag is under no shipped release yet. The read and its rule are
[Team Agile's](../modules/solitaire-agile.md#releases-what-shipped-read-from-git).

## Not on an Azure DevOps Space

On a Space whose tracker is Azure DevOps the board belongs to the organisation and keeps its own order, so
ToolKit keeps none: `Plan -Rank` refuses (exit 2, "ranking lives in Azure DevOps; `MyWork` lists what is
assigned to you"), `Plan -Milestone` writes the card's line and no order file, and the disk reader returns
nothing there. There is no Backlog either: the company's backlog is in Azure DevOps, and a card there is work
assigned to you, in `current/` until it is archived. `Backlog` refuses (exit 2, "this Space's backlog is in
Azure DevOps; `MyWork` lists what is assigned to you") and `GET /api/backlog` is a 404 with the same sentence.

## Not yet

The order is read by the CLI and the agent, and `Backlog` prints it. The plans' orders are drawn: Team Agile's
Releases tab draws the next release's plan and each plan after it, their cards in order
([A plan](#a-plan-a-release-named-for-its-tag)), and a GitHub Space's Backlog tab draws every release's order
and ranks it in Reorder ([The Backlog list](#the-backlog-list)). On a local Space no page draws a release that
is no plan. `Plan` never writes the tracker -- a
GitHub milestone's description is not a release's order, and mirroring the file into it is not built. A plan
reads the GitHub milestones it wraps, and no verb writes the `**GitHub milestone:**` line yet.

Known gap: [A release's order is not drawn](../KNOWN-GAPS.md#a-releases-order-is-not-drawn).
