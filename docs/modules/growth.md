# The growth module

The growth module keeps an engineer's professional development and the career
record it feeds: **trainings**, **presentations** and **goals** as files in the
hub, **work reviews** generated from the cards a period touched, and the
**resume**. It is for the engineer who wants the year-end review and the resume
to come from the record rather than from memory. This document is for anyone
working on the module, and it stands alone.

Opt-in. Off by default in the committed config, and off means absent: no verb,
no menu line, no route, no nav entry, no card. An install that does not want it
cannot tell it is there.

---

## Contents

- [The flag, and why it is the engineer's](#the-flag-and-why-it-is-the-engineers)
- [What the module owns](#what-the-module-owns)
- [Turning it on](#turning-it-on)
- [The verbs](#the-verbs)
- [D-CM: how any module contributes commands](#d-cm-how-any-module-contributes-commands)
- [The routes](#the-routes)
- [The web UI](#the-web-ui)
- [The file shape](#the-file-shape)
- [How a review decides what is in it](#how-a-review-decides-what-is-in-it)
- [The tests](#the-tests)
- [Known gaps](#known-gaps)

---

## The flag, and why it is the engineer's

`features.growth`, at the **top level** of `config.default.json` or
`config.local.json`. Never inside an `spaces[]` entry.

```jsonc
{
  "features": { "growth": true }
}
```

A feature flag has a scope, and the default scope is the person. A training you
took does not stop having happened when you switch org, and a resume is not an
engagement's -- so if this flag lived on an org, Growth would appear and
disappear as you moved between an active engagement and an archived one. The
exceptions are the Space-scoped switches, which describe one Space:
`sprintAwareness`, the ADO core's own flag for one org's board, and
`suggestions`, both read from `spaces[].features`.

One more key lives on the Space, and it is a number rather than a flag:
`spaces[].features.trainingHoursPerQuarter`, the hours of training a Space's
engagement requires each calendar quarter. It is the Space's because a different
client may require nothing, and it is not folded into the merged `features` map
(flags only); see "The quarter line", below.

Both halves answer this the same way and are held to it:

| Half | Implementation |
| --- | --- |
| CLI | `Get-P20Features` in `utilities.psm1` |
| Agent | `SPACE_FEATURES` / `effective_features` in `agent/core/config.py` |
| Web UI | `/api/env`'s `features` map, which the agent builds with the above |

`Get-P20Features -CommittedOnly` answers the same question about
`config.default.json` alone. One caller: the autoload alias discovery. See
[Autoload](#autoload).

---

## What the module owns

Three **hub-root** folders -- siblings of the per-org folders, not children of
one, for the same reason the flag is engineer-scoped. These are their default
names; a hub renames any of them in `hub.json`'s `folders`
([Configuration](../CONFIGURATION.md)):

```text
<promptsRoot>/
  growth/current/   trainings, presentations, goals in flight
  growth/archive/   the finished ones
  reviews/<slug-set>/<year>/<start>_<end>/review.md
  reviews/archive/<slug-set>/<year>/<start>_<end>/   a review put away (tkWorkReview -Archive)
  resume/resume.md
```

Every path is resolved from `promptsRoot`, never from where the package sits.
`PROMPTS_ROOT` in the environment is an explicit override and wins -- one rule,
one implementation per half: `hub_root()` in `agent/core/config.py`, and
`Get-P20PromptsRoot` in `Scripts/Resolve-HubConfig.ps1`, which the module's
`$global:P20Config.PromptsRoot` is set from and which every growth and
communication script calls instead of reading the config files for itself. The
two halves must not disagree about where the store is.

`pr-comments/` is the one thing this module writes that is **org**-scoped:
reviewing a colleague's PR happens inside one engagement, so `LogPeerReview`
writes under `<promptsRoot>/<promptsFolder>/pr-comments/`.

---

## Turning it on

```jsonc
// config.local.json -- gitignored, per machine
{
  "promptsRoot": "/path/to/your/hub",
  "features": { "growth": true }
}
```

Then, in a fresh shell:

```powershell
Import-Module ./Prompt20Toolkit/Prompt20Toolkit.psd1 -Force
tkMenu -All          # the six verbs appear under Growth and Reviews
tkNewGrowth -Help
```

and for the web half:

```powershell
tkWeb -Dev           # the agent and the dev server
```

`/growth` lists what is in the hub's `growth/current/`, `/skills` renders
`resume/resume.md`, and the Growth nav entry is there. Switch the flag off and
all three are gone, with no restart of anything but the shell (an open shell keeps its verbs until it re-imports: [Configuration](../CONFIGURATION.md), "A module flag and an open shell").

### Autoload

A module verb **is not in the autoload manifest**, which is generated from the
committed config where every module flag is off, so it resolves after
`Import-Module` rather than in a profile-less shell. A flag set only in
`config.local.json` never reaches the manifest: the alias-discovery shell reads
`Get-P20Features -CommittedOnly`. The whole rule is
[Module verbs and autoload](README.md#module-verbs-and-autoload).

---

## The verbs

Six, contributed through D-CM from `Config/growth.commands.psd1`. Aliases carry
whatever prefix is configured; `tk` below.

### `tkNewGrowth`

Writes a growth artifact into `growth/current/`.

```text
tkNewGrowth -Close <file> [-WhatIf]             # archive: growth/current/ -> growth/archive/, stamped **Closed:**
tkNewGrowth -Complete <file> [-WhatIf]          # a goal's Outcome Status line -> Achieved, nothing else
tkNewGrowth -Title <string> [-Type training|presentation|goal] [-Date YYYY-MM-DD]
            [-DueDate YYYY-MM-DD (required for a training)] [-Provider <string>]
            [-Hours <string>] [-Notes <string>] [-WhatIf] [-Help]
```

| Flag | Notes |
| --- | --- |
| `-Type` | `training` (default), `presentation`, `goal` |
| `-Title` | required; becomes the filename slug, lowercased and hyphenated, 40 chars |
| `-Date` | today if omitted; the start date for a training, the event date for a talk |
| `-DueDate` | **required for a training**; a goal's end of period; a talk has none |
| `-Provider`, `-Hours` | trainings only. `-Hours` defaults to `TBD` |
| `-Notes` | one line of context: Description / Context & Intent / Why This Matters |
| `-Close <file>` | archive an item (below) |
| `-Complete <file>` | complete a goal (below) |
| `-WhatIf` | name the file that would be created, moved or written, and write nothing |

Exits 0 on success and on "already there"; 2 (a stated refusal) on a missing
title, a bad date, a training with no due date, or an unconfigured hub. Script:
`Scripts/New-GrowthItem.ps1`.

**`-Close <file>` archives an item**, from the terminal or the browser: *Archive* on
a `Goals` row, and in the header of the item's own page (the row vocabulary's word for the
move to the archive; it said *Retire*), runs the same verb through the bridge (`POST /api/cmd/NewGrowth`,
argv `buildGrowthCloseParams`) behind the house's one confirm
(`shared/ConfirmDialog`): **Are you sure?**, `Archive goal "<title>"?` (or `training`, `presentation`,
the item's own kind), **Cancel** and **Archive**; afterwards the Goals panel says `Archived goal
"<title>".` -- from the item's page too, which hands the sentence back as it returns. *Complete* asks
`Complete goal "<title>"?` with **Cancel** and **Complete**, and the panel or the page says `Completed
goal "<title>".` The item moves to `growth/archive/` and is stamped
`**Closed:**` by the shared writer -- the module closes its own data, since
`Archive` is org-scoped and a hub-root sibling is invisible to it. Archive is offered
whether or not the item is complete; from the page, it returns to the Growth page.

**`-Complete <file>` completes a goal**: the first `**Status**` line under the
heading that starts `## Outcome` -- the line the reader keys on, found by the reader's
own rule ([docs/hub/growth.md](../hub/growth.md), "How a reader decides what state an
item is in") -- is rewritten as `Achieved` through `Set-P20CardLine`, the shared
in-place line writer, so the file keeps its line endings and every other byte. The goal
stays in `growth/current/` until it is archived. A goal already reading `Completed` or
`Achieved` answers "Already complete" and exit 0; a training or a presentation, a goal
with no Status line under its outcome, or one whose label also starts an earlier line, is
a stated refusal (exit 2) that writes nothing. In the browser it is *Complete* -- the
row vocabulary's `complete` -- on a goal's row and in its page's header, behind the
same confirm (argv `buildGrowthCompleteParams`), and it is offered only while the agent
does not already read the goal as complete (`canComplete` in
`web/src/modules/growth/GoalActions.tsx`, reading the derived `status` the agent
serves). Both moves are drawn by one component, `GoalActions`, so the row and the page
offer the same thing; with the growth module off there is no row, no page and no verb.

**A new item from the browser is the same verb.** The `Goals` card's New Growth
Item dialog runs `POST /api/cmd/NewGrowth` (argv `buildNewGrowthParams`), so the
browser and the terminal write one file with one writer, and opens the new item
by the name on the `FILE:` line the verb prints. A refusal -- a bad date, a
training with no due date -- is the bridge's `status: error`, and the dialog
shows the verb's own sentence. An item already in `growth/current/` is never
written over: the verb answers "Already there", and the dialog shows that and
stays open.

### `tkNewWorkReview`

Writes a review **scaffold** from local history.

```text
tkNewWorkReview -StartDate YYYY-MM-DD -EndDate YYYY-MM-DD [-Slugs "a,b"] [-Help]
```

Scans `<org>/archive/`, `<org>/current/` and hub-root `growth/` for markdown
committed in the window, reads each file's title, sprint and checklist progress,
groups by folder, and writes
`reviews/<slug-set>/<year>/<start>_<end>/review.md`. `-Slugs` is comma-joined;
the output folder is the **sorted** set joined by `+`, so `"b,a"` and `"a,b"`
write to the same place. Omitted, it uses the active Space.

**It never writes over a review.** The prose pass writes into this same `review.md`, so a
second run for a range is a stated refusal (exit 2; a 400 from the route), and the file is left as
it is -- unless it is still the scaffold this verb wrote, untouched: the frontmatter carries
`generator: scaffold` and a `scaffold:` fingerprint of the body, and a file whose body still
matches is written again with the history as it reads now. An edit, a write-up, or a scaffold
from before the fingerprint is refused. There is no switch: to start an edited range over,
move or delete the file, as with a card.

Answers in JSON on stdout -- `{ review, file_path, files_scanned, files_included }`
-- because the agent parses it. It therefore never prints prose on the success path.
Every refusal is the contract's: one `Error:` and a `Hint:`, exit 2, logged as an error
and not as a success, no JSON on stdout and nothing written. They are a date left out
(the hint gives an example), a date that is not `YYYY-MM-DD`, a date that is not on the calendar (`2026-02-30`; the agent's route answers 400 with the same sentence), an end date before the
start, a hub that is not configured, a range with no work or no readable file (the
message then names any link the scan left out because it leads out of the hub), a review
folder that would land outside the hub, and a review that already exists and has been
edited or written up. Through the bridge each is a non-zero exit with the sentence on
stderr and the bridge's refusal exit code, which `POST /review/generate` answers as a 400 whose `detail` is that sentence (a verb that threw is a 500).

Any date on the calendar is accepted, `0001-01-01` and `9999-12-31` included. git reads a year only between 1970 and 2099, so the window it is asked for is held to those years: a range reaching past either end is read as far as git can see.

`PROMPTS_REVIEWS_DIR` redirects the physical write while `file_path` stays the
logical `reviews/...` path. That is how the suite runs it against a scratch hub.
Script: `Scripts/Generate-Review.ps1`.

### `tkPublishWorkReview`

```text
tkPublishWorkReview [-NoPush] [-Preview] [-Help]
```

Stages `reviews/`, commits `chore: update review (YYYY-MM-DD)`, then syncs.
`-NoPush` commits without syncing. `-Preview` emits the pending diff as JSON for
the web UI instead of committing. A commit git refuses (a pre-commit hook, say)
is a stated refusal: git's own first line and a hint that the files are already
written, then exit 2. A `Sync` that refuses after the commit is the verb's own
refusal too: `Sync`'s sentence, said once, then exit 2; the commit
stays. Script: `Scripts/Update-Review.ps1`.

### `tkWorkReview`

Puts a review away: archive it, or delete a draft that should never have existed.

```text
tkWorkReview <slug-set>/<start>_<end> -Archive | -Delete [-WhatIf] [-Help]
```

A review is a **folder**, not one file -- `review.md` always, and `summary.md` once the prose pass
has run -- so the verb takes the folder's name the way a person reads it: the Spaces joined with `+`
(a set: `second+first` names the same folder as `first+second`), then the range. The year folder
is found, not typed. An archived review is named with `archive/` in front.

| Switch | What it does |
| --- | --- |
| `-Archive` | moves the whole folder to `reviews/archive/<slug-set>/<year>/<start>_<end>/` and stamps `**Closed:** YYYY-MM-DD` into **its `review.md`** |
| `-Delete` | removes the folder and every file in it. A real deletion, not a move |
| `-WhatIf` | names the folder (and, for `-Archive`, where it would go; for `-Delete`, the files in it) and writes nothing |

**The stamp goes in `review.md`.** It is the one file every review has from the moment it is
generated, the file `consts.json`'s `reviews.fileName` names, and the file every reader identifies a
review by (`_scan_reviews`); `summary.md` is optional and moves untouched. No marker file is added.
The line comes from the one shared writer, `Scripts/Add-ClosedStamp.ps1`, appended in the file's own
line ending, and never rewritten -- the same stamp an archived card carries. The module closes its own
data: `Archive` is org-scoped and cannot see `reviews/`.

**`storeSync` decides the commit.** With `storeSync: git` the move is staged and committed --
`review: archive <slug-set>/<range>` or `review: delete <slug-set>/<range>` -- with the review's own
paths as the pathspec, so anything else a person had staged stays staged and out of it; `tkSync`
pushes it. A review that was never committed is moved or removed with nothing to commit. With any
other `storeSync` nothing is committed and the verb says so.

Archiving a review that is already archived is a report, exit 0. An archive that would land on an
archived review of the same range and Spaces is refused -- nothing in the archive is overwritten;
delete one of the two first. Every refusal (no move, both moves, a name that is not
`<slug-set>/<start>_<end>`, a review that is not there) is exit 2 and writes nothing.
`NewWorkReview` and `PublishWorkReview` are untouched by it. Script: `Scripts/Set-WorkReview.ps1`.

### `tkUpdateResume`

```text
tkUpdateResume [-NoPush] [-Preview] [-Help]
```

The same three for `resume/`, and the same exit 2 when the commit, or the `Sync`
after it, is refused.
Script: `Scripts/Update-Resume.ps1`.

### `tkLogPeerReview`

```text
tkLogPeerReview <PullRequestId> [-Title <string>] [-Notes <string>] [-Help]
```

Writes `pr-comments/reviewed-YYYY-MM-DD-PR<id>.md` under the active Space. This is
the half of review work that otherwise leaves no trace in your own record: the
PR carries your comments, and nothing else says you spent the afternoon on it.
The year-end review reads these, and counts one file as one review. **Nothing
overwrites a record:** a second `LogPeerReview` of the same PR the same day adds
its `Notes:` (and a `Title:`, where the first had none) to the record already
there, and one with nothing to add leaves it as it is. A missing id or an unusable prompt store is a
stated refusal (exit 2). Script: `Scripts/Write-PeerReviewLog.ps1` --
a script rather than a function body in `utilities.psm1`, so file writing stays
out of the command table's own file and within reach of the suites.

---

## D-CM: how any module contributes commands

Growth contributes its verbs (`NewGrowth`, `NewWorkReview`, `PublishWorkReview`,
`WorkReview`, `LogPeerReview`, `UpdateResume`) the way every module does:
`Config/growth.commands.psd1` is the data file (`Feature = 'growth'`, the
`Commands` rows, `Order`, `Help`), and `Config/growth.commands.ps1` holds one
wrapper per row, in the pattern of the core wrappers in `utilities.psm1`:

```powershell
function global:New-P20GrowthItem {
    [CmdletBinding()]
    param(
        [ValidateSet('training', 'presentation', 'goal')]
        [string]$Type = 'training',
        [string]$Title,
        # ... the rest of the verb's parameters ...
        [switch]$Help
    )
    $inv = Resolve-InvokedCommand $MyInvocation.InvocationName 'NewGrowth'
    if ($Help) { Show-CommandHelp 'NewGrowth'; return }
    $pkgRoot = (Get-P20ModuleState).PackageRoot
    Invoke-ToolkitScript -Path "$($pkgRoot)/Scripts/New-GrowthItem.ps1" -Parameters $PSBoundParameters `
        -Name $inv.Name -Prefix $inv.Prefix -Detail $Type
}
```

The package root is read inside the function, from `(Get-P20ModuleState).PackageRoot`,
never from a free `$repoRoot`: a `function global:` reached from a script the module
launched resolves a free name against that script (AGENTS.md, "Traps worth knowing").
`Invoke-ToolkitScript` is the one guard every wrapper goes through, so the refusal
contract holds for a module verb as it does for a core one. `Resolve-InvokedCommand` reads the prefix back
off the alias the user actually typed, so nothing names it. The contract -- the
data file's keys, why it is a plain hashtable, what the loader does and in which
order, and how to add a module -- is
[How a module contributes commands (D-CM)](README.md#how-a-module-contributes-commands-d-cm).

---

## The routes

**Every hub route reads a file the same way.** The growth, review and resume routes take each hub file from its folder's own listing, so a link in the hub that leads out of the hub -- to a file or to a folder -- is not served: it answers as a file that is not there, and a list does not show it ([`agent/README.md`](../../agent/README.md), "Every hub route reads a file the same way"). The verbs read by the same rule: `NewGrowth -Close` and `-Complete` do not find such an item and name it, and `NewGrowth` does not create one there; `WorkReview` does not find a review whose `review.md` leads out of the hub, or whose slug-set, year or range folder is a link at all -- the Reviews page's listing never enters one -- so it is never archived or deleted from here, and `-Delete` refuses a review folder that holds a link, `-WhatIf` too, since a recursive remove on Windows PowerShell 5.1 would empty what the link points at; `NewWorkReview` reads a Space's card into the review only where the rule takes it, names each one it leaves out in its answer's `outside_hub` list (in the refusal's message, when nothing is left to review), and refuses (`Error:`, exit 2) to write a review whose folder leads out of the hub; `PublishWorkReview -Preview` and `UpdateResume -Preview` show no file that leads out of the hub, and `UpdateResume` refuses a `resume.md` that does. `NewGrowth -Close` and `WorkReview -Archive` refuse to move into an archive folder that leads out of the hub, or is a broken link, before they move anything ([the hub](../hub/README.md), "The hub's folders are read in place, by one rule in both halves").

Mounted by `agent/growth/__init__.py`'s `growth_router()`, which declares the
gate once on the router rather than repeating it per route -- a route added
later is gated by existing.

| Route | Reads / writes | Serves |
| --- | --- | --- |
| `GET /api/growth` | `growth/current/` for the list; `growth/current/` and `growth/archive/` for the quarter line; and the active Space's `trainingHoursPerQuarter` | Goals card, and the quarter line |
| `GET /api/growth/{filename}` | one file from `growth/current/` | GoalDetailPage |
| `GET /api/resume` | `resume/resume.md`; answers `content`, `last_modified` and the file's absolute `path` | SkillsPage |
| `GET /api/resume-preview` | `UpdateResume -Preview`, via the bridge | SkillsPage |
| `GET /api/reviews` | `reviews/`, scoped to the active Space | ReviewArchive |
| `GET /api/reviews/{folder}` | one `review.md`; answers `title`, `period`, `content` and the file's absolute `path`. `?archived=true` reads `reviews/archive/` | ReviewPage (ADO) |
| `GET /api/review-preview` | `PublishWorkReview -Preview`, via the bridge | ReviewPage (ADO) |
| `POST /api/review/generate` | `NewWorkReview`, via the bridge | ReviewArchive |

All Tier 2 or lower: files on disk, no ADO, no network.

**The gate is 404, not 403, and it is checked per request.** Absent, not
forbidden -- "off means absent" is the rule the whole shell is built on, and a
403 says something different: that the route exists and you may not have it. Per
request rather than at mount time because config is re-read on every request
everywhere else in this agent; gating at import would make this the one flag in
the system that needs a restart, while `/env` -- which the web UI gates on --
would already be reporting the new value.

**Writes go through the bridge.** `POST /review/generate`, `/review-preview` and
`/resume-preview` call `bridge._run` with the function from the CLI's own
command table, parameters as argv. There is no second `pwsh -Command` builder
beside the bridge with its own quoting: a comma-separated slug list needs no
hand-added quotes to survive argv.

**`GET /api/engagement/{slug}/reviews` is in `agent/ado/reporting.py`, and gated all the same.** It
carries the module's own dependency, so with the flag off it is a 404, and the engagement summary's
review count is 0.

**`GET /api/engagement/{slug}/skills` is NOT here.** It counts tags across one
org's `archive/` -- card data -- and it already lives in `agent/ado/reporting.py`.
Moving it would buy a tidier folder and a worse boundary. `SkillsSnapshot`
is this module's component and is its only caller. `_scan_reviews` and the two
slug-set readers are in that file too, for the same reason: the engagement
reporting card was their first caller. `agent/growth/reviews.py` imports them
rather than keeping a second copy.

---

## The web UI

`web/src/modules/growth/index.tsx` exports the module:

```ts
id: "growth", feature: "growth"
routes:  /growth, /growth/goals/:filename, /skills
nav:     Growth   (matches /growth* and /skills)
cards:   none
```

and two components by name, `ReviewArchive` and `SkillsSnapshot`, which the ADO
module's archive-mode home imports (`web/src/modules/ado/index.tsx`). A module
may import another module's card; it may not fork one. They are gated there on
the same flag their routes are, so an install without growth shows the two ADO
cards and nothing breaks. The ADO module's **Space** card on Home follows the same flag for its
**Reviews** tile: work reviews are growth's, so with growth off, or not configured, the card draws
no Reviews tile rather than one that can only read 0 (`summaryTiles.ts`; [`docs/SCENARIOS.md`](../SCENARIOS.md),
"The Space summary's tiles, by the growth flag").

`api.growth.ts` injects the endpoints into the shell's single slice and adds its
tag types -- `Growth`, `Resume`, `Reviews` -- with `enhanceEndpoints`, so the
shell never learns the names of a module's tags. `growthApi.util.invalidateTags`
is what the refresh buttons dispatch; the shell's `api` object does not know
those tags exist.

`GrowthPage` is `ReviewArchive` + `Goals`, under the quarter line when there is one.

**Both panels are list panels** (`ListPanel`, [`web/COMPONENTS.md`](../../web/COMPONENTS.md)): one
fixed height beside each other and the deck launcher, every entry the same height with its text cut
by an ellipsis, one **Open** button and the rest in the entry's `...` menu, and a page in the foot
sized to the room the list has. Neither file draws an entry or a pager of its own; the dialogs they
open are files beside them (`NewGrowthDialog.tsx`, `ReviewDialogs.tsx`). **Goals** splits its list
with a row of status chips -- All, New, Active, Complete, each with its count -- and an entry shows
the item's status beside its title, its facts as the file has them on the line under it (a
training's provider and hours, then the dates), and its type and due date on the last line.
**Reviews** splits its list with a row of chips -- All, Reviews, Resume, Archived -- and narrows the
reviews to one Space with the **Space** select in its header; the resume is the engineer's and not
a Space's, so it shows while no Space is picked. What a review is and how one is made is the panel's
info icon, beside its title.

**A review's entry** shows its Spaces as badges -- one per Space, by the Space's name -- and a
summary that is the review's first line of prose, never its frontmatter (it used to print the raw
`orgs: [...]` line), as plain words on two lines at most. Its menu offers the row vocabulary's **Archive** and **Delete**, each
`WorkReview` through the bridge (`POST /api/cmd/WorkReview`, argv `buildWorkReviewParams`, the
review's name from the row's `review` field). Archive runs at once, as the vocabulary's archive does
on a row that only moves a file; Delete asks first, through the house's one confirm
(`shared/ConfirmDialog`): **Are you sure?**, `Delete review "<range>" for <Spaces>? Its files are
removed, not archived.`, **Cancel** and **Delete** -- the range and the Spaces, because the same range can
exist for two slug-sets. Afterwards the panel says `Deleted review "<range>" for <Spaces>.` A refused Archive is said
once, on the panel over the list, in the verb's own words; a refused Delete stays in the confirm. A legacy review with no slug-set folder has no name the verb takes, so its entry has
no menu. **Archived reviews are their own chip**: the default list (`GET
/api/engagement/{slug}/reviews`) never reads `reviews/archive/`, and the *Archived* chip
reads only it (`?archived=true`), where an entry offers Delete and opens the review as before. The 1:1s are the communication
module's ([`communication.md`](communication.md)).

`ReviewArchive` -- the **Reviews** card -- writes into the hub (a generated review is a file in
`reviews/`), so under `storeSync: git` it draws the one shared hub-sync foot line (`HubSyncLine`,
`web/src/modules/ado/`) while the hub is ahead of its remote or behind it, not checked yet, or its
last check failed, and nothing once a fetch has found it in step or under any other `storeSync`. It
reads `/env` and never fetches; [`docs/CONFIGURATION.md`, "Syncing the hub from the web app"](../CONFIGURATION.md#syncing-the-hub-from-the-web-app).

The deck launcher is on this page too, and `GrowthPage` does not know it: the
page renders `useShellSlot("growth")`, and the **deck** module fills that slot with its launcher
when `features.deck` is on. A presentation is a growth item and a deck is what a presentation
produces, so this is where it belongs -- but growth imports nothing from `modules/deck`, and with
the deck flag off the slot is empty and the page is exactly the two cards above
([`deck.md`](deck.md)).

### The quarter line

A quarterly training requirement is the Space's rule, stated once:

```text
tkConfig -Set spaces.<slug>.features.trainingHoursPerQuarter=8 -Hub     # whole hours; -Local for this machine only
```

Unset (the default) means **no requirement, and nothing is shown**: `GET /api/growth` answers
`trainingQuarter: null`, the page draws no line, and the CLI's inventory (`tkEnv`, `tkMenu -All`) lists the
key as `not configured`. Set, the agent adds up the trainings in `growth/current/` and `growth/archive/` and answers

```json
{
  "quarter": "Q3 2026", "hours": 6, "required": 8, "daysLeft": 14, "planned": 4,
  "past": [
    { "quarter": "Q2 2026", "hours": 8, "met": true },
    { "quarter": "Q1 2026", "hours": 4, "met": false },
    { "quarter": "Q4 2025", "hours": 9, "met": true },
    { "quarter": "Q3 2025", "hours": 0, "met": false }
  ]
}
```

and the top of `/growth` reads **"Q3: 6 of 8 hours, two weeks left"** (with `, 4 planned` when there are
planned hours). The rules, one each:

- **The quarter is the calendar quarter of today** (Q1 January to March ... Q4 October to December).
  `daysLeft` runs to its last day.
- **A training counts on its END date** -- `due_date`, which is what `_parse_due_date` already reads out of
  `## Date(s)` (the end of a range) or an explicit `## Due Date`. A training with no date, or `TBA`, is
  **not counted**. The quarter's first and last days are inside it.
- **`hours` are the hours of `complete` trainings** and `planned` the hours of `new` and `active` ones,
  so a person sees what is banked and what is booked. `## Hours` is read for its number (`8`, `2.5`,
  `8 hours`); text with none is no hours. Goals and presentations are not training.
- **The archive counts toward what is banked.** A `complete` training in `growth/archive/` (where
  `NewGrowth -Close` puts it, with its Status unchanged) is banked in the quarter its end date falls in, so
  archiving a finished training does not take its hours away. An archived training that is not `complete`
  is neither banked nor planned. A filename in both folders is counted once, from `current/`. The archive
  feeds this sum only: the Growth page's list (`GET /api/growth` `items`) and `GET /api/growth/{filename}`
  read `growth/current/` and nothing else.
- **`past` is the four quarters before today's, newest first**, across a year boundary. Each counts banked
  hours by the same rule, from both folders; it has no planned hours. A quarter with no training is 0.
- **`met` is judged against today's requirement** (`hours` at least `required`). The hub keeps no history of
  the number, so changing `trainingHoursPerQuarter` changes what earlier quarters are judged against.
- The key is a positive whole number. Zero, a negative, a string or a flag is no requirement.

After the current quarter, on the same line and past a thin divider, the page lists the earlier ones, such as
**"Q2: 8 of 8"**, **"Q1: 4 of 8"**, **"Q4 2025: 9 of 8"**: a quarter carries its year only when it is not the
current one. A met quarter has a small check, and a screen reader hears ", met" or ", not met"; a quarter
that fell short is the plain number, with no warning colour. An info icon ends the list, and its tooltip
reads "Completed trainings count in the quarter they end in. 8 hours a quarter meets the requirement.",
with the Space's own number. The list wraps under the current quarter as one group, and the divider is then not drawn. From an agent that
sends no `past`, the page draws the current quarter alone.

The line is plain text, not a tile: the Growth page has no StatTile to share a style with.

**ReviewPage stays an ADO card** (spec D-RP (a)) and reads two of the routes
above. Its header is Back, the review's own title (its first H1; the period if it has none) and `FilePath` with
the `path` the route returns; its tags, its kind (`Review`) and its `generated` date are the first rows of the
table at the top of the body, and the review keeps its own H1, read as a level-2 heading. The Pending view shows
no single document: it keeps its "Pending Review" title and its `Review` badge, and has no single file, so no path. `SkillsPage` wears the same header with a
`Resume` badge, the title "Resume", `FilePath` and, after it, the last-modified stamp. With growth off they are 404 and the page shows "No reviews yet" without
an error -- verified in a browser, not assumed.

---

## The file shape

[docs/hub/growth.md](../hub/growth.md) is the contract, and it is neither
consumer's source. `tkNewGrowth` is its one writer -- the browser's create runs
the same verb through the bridge -- and writes it UTF-8 with no BOM and LF,
through `Write-CardText -New`, because the file is the record and a person opens
it in an editor. The agent's reader is held to it by `Tests/test_growth.py`.

A change to the shape is a breaking change: the verb, the reader's fixtures and
that document change in the same sitting.

**How an item's status is read** -- from the file's own words, never stored beside it:

| Type | Read from | Rule |
| --- | --- | --- |
| Training | the first line under `## Status` | `Not Started` -> **new**; starts `Complet` or `Achiev` -> **complete**; anything else -> **active** |
| Presentation | `- **Delivered**:` in a section whose heading STARTS WITH `## Outcome` | `Yes` -> **complete**; otherwise **active** |
| Goal | `- **Status**:` in a section whose heading STARTS WITH `## Outcome` | the training's three words |

The heading is matched by how it starts on purpose: files outlive their templates, and a talk written up
from an earlier one heads the section `## Outcome` where today's heads it `## Outcome & Follow-Up`.
Matching the current text exactly read a delivered talk as "Active".
Every
row above is pinned, case by case, in `Tests/test_growth_status.py`; the long version is
[`docs/hub/growth.md`](../hub/growth.md).

---

## How a review decides what is in it

**A card is in a review when it was open at some point in the window**: `**Created:**` on or before
the end date, and not `**Closed:**` before the start date. The card's own dates decide, not git: a
commit touching a card is not the same as having worked on it -- a reorganisation, a link refresh or
a stamp backfill touches every card it lands on -- and a hub that is not a git repository has no
commits to read.

| | |
| --- | --- |
| **A stamped file** | judged by its dates. A commit that touched it proves nothing, in either direction |
| **A file with no `**Created:**`** | falls back to git -- "touched in the window" -- so nothing a hub's history could find is lost. `growth/` items and pre-move history at the hub root come this way |
| **Completed or Active** | as of the **end of the window**, not as of today. A card open all through May and archived in June is *active* in a May review, though it sits in `archive/` now |
| **The bullet** | says what happened inside the window: `opened 05-04, closed 05-15`. Nothing, for dates outside it |
| **Dotfiles** | never work items. An editor's stray `.US-316614-....prompt.md` was once listed as completed work |
| **The JSON** | `selected_by_stamps` and `selected_by_git`, counted over the items that are in the review |

Cards written before the stamps existed get them from `Scripts/Backfill-CardStamps.ps1`
([The CLI](../CLI.md#the-two-dates-a-card-carries-and-the-cards-that-never-got-them)), which also
dates the plain `.md` plans and explorations an org's `archive/` holds, since a review lists those
as work too.

The Review suite holds both paths: its unstamped fixture cards go through git, and a stamped hub
runs twice -- as a repository whose history is deliberately misleading, and with no git at all --
with the same bullets word for word.

---

## The tests

| Suite | What it guards |
| --- | --- |
| `tkTestToolkit -ModuleCommands` | D-CM end to end: off means absent, the prefix is data, help comes from the module's own file, a colliding name refuses the module whole, a malformed or `[ordered]` data file is skipped by path, `Order` decides registration order, a data file cannot run code, and a locally-enabled module stays out of the autoload manifest; and `NewGrowth -Close` / `-Complete` against a scratch hub: Complete rewrites only the goal's Outcome Status line, byte for byte, `-WhatIf` writes nothing, and a training or a goal with no Status line is a stated refusal |
| `tkTestToolkit -Review` | `Generate-Review.ps1` against a scratch git hub: the bare-date regression, what the scan includes and excludes, the scaffold's sections, multi-org slug sets, edge cases, and the publish preview |
| `pytest Tests/test_growth.py` | the routes against the fixture hub, the 404 gate, and the heading reader: an empty provider is `None`, not the writer's `---`, and a file made from the template reads its comments as nothing |
| `tkTestToolkit -WorkReview` | `WorkReview` typed in a fresh shell over a scratch git hub: off means no verb, `-Help` names both moves, `-WhatIf` writes nothing, `-Archive` moves the folder with `**Closed:**` in `review.md`, `-Delete` removes it, `storeSync: git` commits that review's paths only, every refusal exit 2 |
| `pytest Tests/test_reviews_multi_org.py` | a review folder's membership is split-on-`+` SET membership, not a substring search; `reviews/archive/` is off the default scan and the only thing `archived=True` reads; a summary is never the frontmatter |
| `npm test -- ReviewArchive.rows` | a review's entry offers Archive and Delete through `WorkReview`, a refused Archive said on the panel, Delete only after the confirm naming the range and Spaces, and archived reviews only under the Archived chip |
| `npm test -- filters.names` | Goals' status chips and Reviews' chips are named groups, and Reviews' Space select has a name |
| `npm test -- GoalActions` | a goal's row and page offer Complete and Archive while it is not complete and Archive alone once it is; a training or a talk keeps Archive alone; Complete asks, then runs `NewGrowth -Complete <file>`, and Archive `NewGrowth -Close <file>` |
| `npm test -- Goals.create` | the New Growth Item dialog runs `NewGrowth` through the bridge with the dialog's fields as argv, opens the file the verb names, and keeps a refusal or an "Already there" in the dialog; its primary button names the kind chosen -- **Create training**, **Create goal**, **Create presentation** |
| `npm test -- registry.growth` | the module contributes routes and nav only when the flag is true, and no home cards of its own |
| `pytest Tests/test_growth_status.py` | the status rules in "The file shape", one row per input the rule distinguishes |
| `npm run smoke` | with everything off, no Growth nav, no growth page, no growth data fetched, no page errors |

Each suite's count is in [Testing](../TESTING.md). Two clauses are worth singling out, because each is a bug that would otherwise
be invisible until it mattered:

- **the bare-date regression.** `git log --after=2026-05-11` means "after
  2026-05-11 at the current wall-clock time", so the same scan returned
  different files in the morning and the evening. The script pins
  `T00:00:00` / `T23:59:59` and the suite asserts it still does.
- **substring membership.** A review folder named `first+second` must surface
  for `first` and `second` and nobody else, and `first` must not drag in
  `firstclass`. A substring implementation passes every happy-path example and
  quietly puts one engagement's review in another's list.

---

## Known gaps

| # | Gap | What you see | Known gap |
| --- | --- | --- | --- |
| GR5 | The hub keeps no history of `trainingHoursPerQuarter`, so a past quarter is judged against today's number | Changing the requirement changes the checks on past quarters | [A past quarter is judged against today's requirement](../KNOWN-GAPS.md#a-past-quarter-is-judged-against-todays-requirement) |

### True by design

This one is a choice, not an omission, and is not on [Known gaps](../KNOWN-GAPS.md):

| # | Choice | What you see |
| --- | --- | --- |
| GR3 | `ReviewPage` ownership settled as (a): it stays an ADO card and this module serves its routes | `/review` says "No reviews yet" when growth is off. Not an error, and not a bug |
