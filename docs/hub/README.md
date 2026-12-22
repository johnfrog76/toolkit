# The hub -- what is in it, and which document owns each shape

The hub is a folder of plain files, and the files ARE the data: there is no database, and nothing here
needs the Toolkit installed to be read. It lives wherever `promptsRoot` says -- never inside the Toolkit's
own checkout -- and it need not be a git repository (`storeSync`, [Configuration](../CONFIGURATION.md)).

```text
<promptsRoot>/
  hub.json                  the hub's own orgs, folder names and storeSync   (optional)
  org.json                  the org chart: positions, seats, who sits where   (optional; read by OrgChart)
  .gitattributes            LF line endings for every text file, on every machine  (Start writes it)
  <promptsFolder>/          ONE PER ORG -- its cards
    current/  backlog/  archive/   in play, planned, done
    assets/<card key>/      a card's pictures -- cover.png, before.png (Cover)
    releases/<slug>.md      a release's order, one file per release (Plan -Rank); an older hub's milestones/
    agentic/how-we-work.md  how the Space is worked, when it is worked with agents (HowWeWork)
  growth/                   trainings, presentations, goals        -- the engineer's, not an org's
    current/  archive/
  manager/                  1:1 sessions                           -- the engineer's
    current/  archive/
  reviews/                  generated work reviews, by org set and date range
  resume/                   resume.md
  reminders/                reminders                              -- the engineer's
    current/  archive/
  reference/                documents kept for reading             -- the engineer's, read by Organize
    current/
  design/                   design notes that belong to no product yet -- the engineer's (Studio)
    archive/
  spec/                     the hub's specs, the four-folder road a product keeps too
    archive/
  agentic/                  the hub's own agentic workflow prompts, if it keeps any
  usage/                    the day's Claude Code usage, one record per day per machine (Burn -Log)
    readings/               the plan's typed weekly readings, one file per week per machine (Burn -Reading)
```

| Folder | What one file is | Scope | The shape's owner | Example |
| --- | --- | --- | --- | --- |
| `<org>/current`, `<org>/backlog`, `<org>/archive` | **a card** -- one piece of work; the product's core. `backlog/` holds the planned ones, not yet in play | the org | [`cards.md`](cards.md) | `samples/hub/demo/` |
| `<org>/assets/<card key>/` | a card's picture -- its cover, or the before of a before/after -- named by the card's `**Cover:**` / `**Before:**` line | the org, beside its cards | [`cards.md`](cards.md#a-cards-pictures----spaceassets) | `Tests/fixtures/parsers/covers.json` |
| `<org>/releases/<slug>.md` (an older hub's `<org>/milestones/<slug>.md`, read forever) | **a release's order** -- its title, a theme, and the card ids in rank order under `## Order`; a card's MEMBERSHIP stays on its own `**Release:**` line (an older card's `**Milestone:**` line). Written by `Plan` alone, a new file in `releases/` and an existing one where it is; none on an Azure DevOps Space. A release titled with a tag (`# v1.7.0`, file `v1-7-0.md`) is a **plan**, and the lowest plan its own line has not moved past is the next release ([A plan](milestones.md#a-plan-a-release-named-for-its-tag)) | the org, beside its cards | [`milestones.md`](milestones.md) | `Tests/fixtures/parsers/milestone-order.json`, `Tests/fixtures/parsers/card-release.json` |
| `<org>/agentic/how-we-work.md` | **the team's page** for a Space worked with agents -- the seats, the loop, the hand-off, relay and stand-in rules -- written once by `HowWeWork`, then the team's to edit; quoted by `StartWork`, listed on the Studio's Prompts card under **Your hub** | the org | [How we work -- a Space's `agentic/`](#how-we-work----a-spaces-agentic) below | `agentic/how-we-work.template.md` in the package |
| `growth/` | a training, a presentation or a goal | the engineer | [`growth.md`](growth.md) | `samples/hub/growth/`, `Tests/fixtures/hub/growth/` |
| `manager/` | one 1:1 session, through plan, prep and retro | the engineer | [`manager.md`](manager.md) | `Tests/fixtures/hub/manager/` |
| `reviews/` | `reviews/<slug-set>/<year>/<start>_<end>/review.md` -- a generated work review; `<slug-set>` is org slugs joined by `+`, and membership is SET membership, never a substring. `reviews/archive/` holds the ones put away, `**Closed:**` in their `review.md` ([growth](growth.md#a-review-put-away)) | the engineer | [the growth module](../modules/growth.md) (`NewWorkReview`); `consts.json` `reviews` | `samples/hub/reviews/` |
| `resume/` | `resume.md` | the engineer | [the growth module](../modules/growth.md) (`UpdateResume`) | `samples/hub/resume/` |
| `reminders/` | one reminder -- a note to yourself with a due date -- `current/` then `archive/` | the engineer | [`reminders.md`](reminders.md) | `samples/hub/reminders/`, `Tests/fixtures/hub/reminders/` |
| `reference/` | one reference document -- kept for reading, not for doing: a holiday list, a policy guide -- in `current/`; filed by hand, never written by a verb | the engineer | [`reference.md`](reference.md) | `samples/hub/reference/`, `Tests/fixtures/reference/` |
| `design/`, `design/archive/`, `spec/`, `spec/archive/` | one design note, or the spec it graduated to -- the same four folders a product's repo keeps, and the same state read from where the files are (Design, Spec, Complete, Archived) | the engineer | [`design.md`](design.md) | `Tests/fixtures/hub/design/`, `Tests/fixtures/design/states.json` |
| `agentic/` | one prompt of yours, `<name>.prompt.md` -- listed on the Studio's Prompts card under **Your hub**, on every machine | the engineer | [A prompt of yours](#a-prompt-of-yours----agentic) below; [`agentic/README.md`](../../agentic/README.md) | `agentic/` in the package -- the shipped ones are the same shape |
| `usage/` | `<yyyy-mm-dd>-<machine>.json` -- **the day's Claude Code usage** on one machine, read from Claude Code's own session files: tokens by model and by session, a cost derived from list prices. Written by `Burn -Log`, replaced whole on a re-run. And `readings/<week start>-<machine>.json` -- **the plan's weekly readings**, typed with `Burn -Reading`, appended | the engineer, per machine | [`usage.md`](usage.md) | `Tests/fixtures/usage/record.json` |
| `org.json` | **the org chart** -- one file, not a folder of them: the trees of positions the org has, who each reports to, and the model or person in each seat. Hand-edited and read-only to the tool; read by `OrgChart` where Team Agile is on | the hub, the engineer's view of it | [`org.md`](org.md) | `samples/hub/org.json`, `Tests/fixtures/org/table.json` |
| `hub.json` | the hub's manifest: its orgs, the nine folder names above, `storeSync`, and nothing else | the hub | [Configuration](../CONFIGURATION.md#the-hub-declares-its-orgs) | `samples/hub/hub.json` |

**Two scopes, and the difference is real.** A card belongs to an ORG: switch org and you see a different
board. Everything at the hub's root belongs to the ENGINEER: a training you took does not stop having
happened when an engagement ends, which is why `growth/` and `manager/` are siblings of the org folders
and not inside one, and why their feature flags cannot be set by an org.

**The folder names at the root are defaults, not constants** -- `hub.json`'s `folders` block renames them,
and both halves resolve each through one accessor (`hub_folder()` in the agent, `Get-P20HubFolder` in the
CLI). `current` and `archive` are constants (`consts.json` `folders`).

**The hub's folders are read in place, by one rule in both halves.** A link in the hub, to a file or to a
folder, is followed when it leads to somewhere inside the hub, and a hub reached through a link is read as it
is; a link that leads out of the hub is not followed. "Inside" is decided on real paths: every link along the
way resolved, in the entry and in each folder above it, and compared with the hub root resolved the same way.
The two are compared as written and, when that says no, again in the letter case the disk reports, each name
spelled as its folder lists it (`path_within` in the agent, `Test-P20PathWithin` in the terminal) -- so a
`promptsRoot` typed `.../HUB` for a folder named `hub`, on a disk that ignores case, still holds a link to a
file inside the hub, relative or absolute; on a disk that respects case, where `hub` and `Hub` can be two
folders, the one typed stays the hub. Windows compared ignoring case already. The agent applies it in every hub route (`is_hub_file` and `hub_files`, `agent/core/config.py`); the one file
read otherwise is `hub.json`, which is configuration. The terminal applies the same rule
(`Scripts/Resolve-HubLink.ps1`) in `Status`, `Dashboard`, `Backlog`, `Reminders` and `OrgChart`, in `Standup`'s reminders,
in the card counts of `RetireSpace`, `RemoveSpace` and `NewSpace`, in every verb
that finds a card by id or name -- `Archive`, `Move`, `ThreadHash` and the rest -- in the hub's designs as
`MoveDesign -Hub`, `StampDesign -Hub`, `NewPrompt -Design`, `NewItem -FromDesign` and the design rows of `Env` and `Menu -All` read
them, in `Burn`'s readings and day records, in the 1:1 sessions (`MeetingAgenda`, `NewMeeting`), and in the growth
items, work reviews and resume (`NewGrowth`, `WorkReview`, `NewWorkReview`, `PublishWorkReview -Preview`,
`UpdateResume`) -- a work review's
slug-set, year or range folder that is a link is never entered, wherever it leads, as the agent's listing never enters one; a verb that
meets such a link names it: `<path> is a link that leads out of the hub; not followed.` A design tree in a
repository or a Space's checkout is outside the hub by design and is read as the disk gives it. `NewPrompt`'s
check of `current/` and `GetPRComments` finding a card by its linked issue or its pull request take a card the
board shows and no other, and `NewPrompt` refuses to write a card whose own name is such a link. `ReplyPR` on
Azure DevOps and `CloseItem` find a card, `Standup`'s card rows and the milestone order read the cards, `Archive` counts
earlier rounds, `NewPrompt` and the relink pass find them, and `Cover` reads a card's picture folder, all the same way.
Every reader of the hub's cards goes through the rule, and `Test-Portability`'s Clause 25 holds new folder listings to it: it
fails on a direct folder listing in `Scripts/`, `Config/` or the module that is not on its allow-list, a frozen list of the
listings that are not of the hub and the deliberate ones (folder listings only, not single-file reads). The deliberate ones
list names, not contents: a new id's and an archived round's check of which names are taken, Cover's spelling of a key folder,
and the no-hub fallbacks. A verb that moves,
stamps or relinks a
card does not write through one either: `Archive` refuses an `archive/` that leads out of the hub,
`MoveDesign -Hub`, `MeetingAgenda -Close`, `NewGrowth -Close` and `WorkReview -Archive` refuse a move out of the
hub, into a folder that leads out of it or through a broken link before they move anything
(`Get-P20HubMoveState`), `MeetingAgenda -Plan`, `NewMeeting`, `NewGrowth` and `NewWorkReview` refuse to create a
record there -- `NewMeeting` before it makes any folder -- and
`Archive -Relink` and `Sync` skip a card folder that does, each naming it. A file that is a RELATIVE link to a
file inside the hub keeps resolving when it is moved into an archive folder: `Archive`, `MoveDesign -Hub`,
`MeetingAgenda -Close`, `NewGrowth -Close` and `Reminders -Archive` make the link again there, its target re-written relative to
the archive folder's real path (the folder may itself be a link inside the hub) by `Move-P20HubFile`, then remove the old one, so
the stamp that follows writes through it. An absolute target is moved as it is, and a host that cannot make a link refuses
before anything moves: `<path> is a relative link, and a link to it could not be made in its new folder: <why>`
(exit 2), asked before the verb changes anything (`Assert-P20HubFileMovable`: `MoveDesign -Hub` before it stamps the spec, `Archive`
before it renames an earlier round to `-r1`); the other reason it gives is `its target cannot be written relative to the archive
folder` (the folder is on another drive), and a link whose old copy cannot be removed is taken away again and refused
(`the old link could not be removed: <why>`). The link is made so its target stays relative on Windows PowerShell 5.1 as well
(`New-P20HubLink`), and one that comes back absolute is refused. No agent route moves a hub file; the rows are `verbs.archiveRelinks` in the table, asserted by the CLI suite alone. So a Space's card folder that is a link
to a folder elsewhere on the machine -- one Space's cards kept on another drive -- is read by neither half: keep
the folder in the hub, or put the whole hub where the folder is. `Tests/fixtures/hub-links/table.json` is the
one table of cases both suites assert.

**Three rules hold for every folder here:**

1. **Status is read from the file's own words, never stored beside it.** A card's state is derived from
   tokens in it; a growth item's from its Status or Delivered line; a session's from its stage. Each
   shape's document has the exact rule, and each rule has a table-driven test.
2. **Files outlive their templates.** A reader must accept what earlier templates wrote, not only the
   current one -- a presentation from April heads its outcome `## Outcome`, one from July
   `## Outcome & Follow-Up`, and both are read.
3. **One writer, one byte contract.** Everything the tool writes goes through `Write-CardText`: UTF-8, no
   BOM, LF for a file it creates, the file's own endings for one it edits. Nothing the tool creates
   overwrites a file that exists -- except a day's usage record, which is a reading of other files rather
   than a record of an event, and is regenerated whole ([`usage.md`](usage.md)).

## A prompt of yours -- `agentic/`

A file in the hub's `agentic/` is a prompt for your assistant, `<name>.prompt.md`, the shape the shipped
ones have ([`agentic/README.md`](../../agentic/README.md), "The shape of a prompt"). The Studio's Prompts
card reads every prompt into ONE record, whether it is ToolKit's, yours or the Space's, and the row shows
those four fields and nothing else:

| Field | Read from |
| --- | --- |
| title | the frontmatter's `title`, else the one `#` heading, else the file name |
| purpose | the frontmatter's `description` -- one sentence |
| owner | where the file lives -- a prompt here is **yours**. Worked out by the agent; a file never says it |
| category | the frontmatter's `category` line; `uncategorized` when there is none |

To give one a category, add the line to its frontmatter -- one of the vocabulary the shipped prompts use
(`ship`, `review`, `tracker`, `growth`, `meetings`, `rituals`, `design`) keeps it beside them:

```markdown
---
description: "Reconstruct last week from the cards and the commits."
category: growth
---

# Reconstruct a week
```

Nothing else is required. A prompt here has no index entry, so it is listed for every way of working, and
a copy under a shipped prompt's name in `agenticExtensionPath` runs instead of the shipped one
([`agentic/README.md`](../../agentic/README.md), "Tuning a prompt for one machine").

## How we work -- a Space's `agentic/`

A Space's own folder can hold one more file beside its cards: `agentic/how-we-work.md`
(`consts.json` `startWork.howWeWorkNote`), the page a session on that Space reads first. Only a Space whose
answer to **How do you want to work in `<Space>`?** is `agents` has one
([`spaces[].howIWork`](../CONFIGURATION.md#spaceshowiwork----how-you-work-in-this-space)) -- alone or on a
team there is no crew to write down.

- **Who writes it:** `tkHowWeWork <slug>`, once, from the package's `agentic/how-we-work.template.md` with
  the Space's name and tracker filled in, through `Write-CardText -New`. It is never written over: a second
  run is refused naming the path, so the page is the team's to edit from then on. To start it over, move or
  delete the file on purpose.
- **What it says:** roles and loops, never a model, a machine or a plan -- the seats (product,
  engineering, crew), the loop (card, branch, pull request with proof lines, merge on green, archive with
  the hash), and the hand-off, relay and stand-in rules. Frontmatter `description` and `category: rituals`,
  so the Prompts card reads it like a prompt of yours.
- **Who reads it:** `tkStartWork` quotes it whole as section one of the hand-off block, under
  `## How we work in <Space> (<space folder>/agentic/how-we-work.md)`; a `how-we-work.md` at the Space's
  folder root is still read when this one is not there. The Studio's Prompts card lists it under
  **Your hub** as `how-we-work`, for the Space you are in.
- **The repository's side:** `HowWeWork` prints one line to paste into the product repository's
  `AGENTS.md`, `How we work here: <path>`. ToolKit never writes into a product's repository.
