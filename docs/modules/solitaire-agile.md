# Team Agile -- the add-on, end to end

> **Three names, on purpose**: **Team Agile** is what the person sees -- the
> tab, the menu heading, the settings question. **`solitaireAgile`** is the module's id and flag, the
> engine's name, and it stays in every identifier, path and key. The **Ritual Engine** is the
> generator inside it that turns the tracker into a ceremony.

**Team Agile is a team's own rituals, with the real tracker as the board and a cast that is not
people.** The engineer is the bottleneck, not the agents, and the one thing this add-on exists to show
is **what is waiting on the human**. Its first ritual is the **standup**: the human's queue at the top,
then one block per worker -- Fable, Opus, Sonnet, whatever the Space's labels route to -- with
yesterday, today and blockers, each line a real issue with its number, or two made-up items when a worker has nothing on the tracker -- what the day held around the
work ("Fought the VPN and certificates most of the day; I'm in now."), never anything the tracker would show. The generator is the **Ritual Engine**. The contract is
[the file shape, and how a standup is read](#the-file-shape-and-how-a-standup-is-read), below.

Its second ritual, and its **first write**, is **triage** (V1;
D-TA2 to D-TA5): the open issues grouped by milestone, the ones in **no** milestone first because nobody
has placed them, and for each issue three questions -- which milestone, how severe, which size. The
size **is** the worker label (D-TA3: `sonnet` small, `opus` medium, `fable` with `deep-water` large), and
every answer is one `Route` -- a real label or milestone written on the tracker through `gh`, never a
file here.

Its third move is the **hand-off** (AR-1 of the agent in the room): `StartWork <id>` prints ONE
markdown block -- how we work in this Space, the card (or the issue) and the prompt for its kind -- so a
fresh agent in your editor starts the work with no further briefing. The Team Agile page shows the
same block in a copy box. It reads three things that already exist and writes none of them
([StartWork: the hand-off block](#startwork-the-hand-off-block)).

This document stands alone: everything a person or an agent needs to work on Team Agile is here or
one link away. It follows the standard every add-on's document follows
([the modules guide](README.md#what-an-add-ons-document-must-contain)).

**The ceremonies keep no state** (D-TA2). A standup or a triage is derived from what the tracker says
now; nothing here has a store of its own -- not a ritual log, not the time of the last standup, not a
triage answer (an answer IS the label it wrote). **The ritual happens
anyway** (principle 3): no tracker, a fresh install, a day with nothing in flight -- it still fires, and
says why its slots are empty.

## Contents

1. [The switch, and its scope](#the-switch-and-its-scope)
2. [What it owns](#what-it-owns)
3. [Turning it on](#turning-it-on)
4. [The verbs](#the-verbs)
5. [The routes](#the-routes)
6. [The web UI](#the-web-ui)
7. [The loop, as a drive-through](#the-loop-as-a-drive-through)
8. [StartWork: the hand-off block](#startwork-the-hand-off-block)
9. [The team size: who is in the room](#the-team-size-who-is-in-the-room)
10. [The suggestion: one next move, derived](#the-suggestion-one-next-move-derived)
11. [The PM Corner: the line, the chevron, the confetti](#the-pm-corner-the-line-the-chevron-the-confetti)
12. [Milestones: the tab and the award](#milestones-the-tab-and-the-award)
13. [Releases: what shipped, read from git](#releases-what-shipped-read-from-git)
14. [The Releases tab: one release per page](#the-releases-tab-one-release-per-page)
15. [The file shape, and how a standup is read](#the-file-shape-and-how-a-standup-is-read)
16. [The tests](#the-tests)
17. [Known gaps](#known-gaps)

## The switch, and its scope

Two keys, two scopes. The SWITCH is `features.solitaireAgile`, top-level in `config.local.json`,
**the engineer's** -- no Space can set it, and unset means off. The ANSWER is the Space's:
`spaces[].howIWork`, **How do you want to work in \<Space>?** Team Agile is on only where the switch is on
**and** the Space you are in answers `agents`. The tracker the Space's address names says which answers
there are: a GitHub Space is asked (*With agents* or *Alone*, Alone until someone answers); an Azure DevOps
Space is *On a team in Azure* -- their board holds the rituals, so Team Agile is off there -- and a Space
with no tracker is *Alone*; both derived, never asked. One rule per half, `Scripts/Resolve-HowIWork.ps1`
and `how_i_work()` in `agent/core/config.py`, one table, `Tests/fixtures/how-i-work/table.json`, applied
where the flags are resolved, so every half reads one answer
([`docs/CONFIGURATION.md`](../CONFIGURATION.md#spaceshowiwork----how-you-work-in-this-space)). Switching
Space re-evaluates it -- per request in the agent and the web UI, at `SwitchSpace`'s re-import in a shell.
The word on the flag is the working id; the owner locks it with the tab's name (the spec's open items).

**Off means absent**, in every half -- switched off, or on in a Space that does not work with agents: no
`Standup`, `Triage`, `Route`, `StartWork` or `OrgChart` verb, no row in `Menu`, no `-Help`, no bridge entry, no route (**404, not
403**, its detail naming whichever is off), no tab, no nav entry, nothing fetched and no bytes. The one
thing visible is its NAME, in the `Opt in by configuration` block of `Menu -All` and `Env`, under the
question "How do you want to work in \<Space>?": `Team Agile module  on (chosen: with agents in <slug>)`,
`off (derived: on a team in Azure ...)`, `off (derived: alone ...)`, `off (chosen: alone in <slug>)`, or
`not configured` for a GitHub Space nobody has answered -- each with the line that changes it.

**The Modules card says so too.** On System > Overview, Team Agile's tile has its switch disabled and drawn off
wherever the Space's answer is `team` or `alone` -- derived on Azure DevOps or with no tracker, or chosen on GitHub --
with the line "Off in this Space" (the whole sentence, "..., where you work alone" or "..., where you work as a
team", is the tile's description) and the reason in the card's info-icon tooltip. The flag stays global, turned on
from a Space answered `agents`, and the card's count is of the modules on in the Space you are in. A GitHub Space nobody
has answered keeps a live switch and "Waits on how you work". The CLI's inventory is unchanged.

**The org chart rides this switch, and that has a consequence worth saying plainly.** `OrgChart`
([The org](../ORG.md); its file, [`docs/hub/org.md`](../hub/org.md)) reads one hub file, `org.json`, which is the engineer's and sits at the
hub root -- but the view of it is Team Agile's, so in a Space where Team Agile is off (the switch is off, or the Space is
answered `alone`, or it is on Azure DevOps or has no tracker) there is **no `OrgChart` verb**, even with a
valid `org.json` in the hub. That is the module rule working, not a missing file: to see the chart from a
Space, answer it `agents`. The file is not hidden by it -- the inventory's `Org chart` row names it under the
question "Who sits in which seat in my org?", `off` with its reason where Team Agile is off, `not configured`
with no file, `on` with the tree's name and its seats, and `off` with the sentence when the file is there and fails its checks.

A third key rides on top, also the Space's: `spaces[].features.suggestions`, the off switch for
[the suggestion](#the-suggestion-one-next-move-derived). Unset is on wherever Team Agile is on; `false`
turns the chair's `Next:` line back to `Next: nothing is waiting on you.` It gates no verb and no route --
it only decides whether the standup carries a suggestion -- and its inventory row, `Suggestions`, says
`not configured` (on by default), `on`, or `off` (switched off, or Team Agile off in that Space), with
the line that changes it.

A fourth, the Space's too, is a number: `spaces[].features.teamSize`, **How many are in my standup in
\<Space>?** -- 3, 6 or 9, the room's windows with the chair counted, unset 9
([the team size](#the-team-size-who-is-in-the-room)). It gates nothing either: it is how many people
are in the room -- who of the Space's members are present today, and how many invented cast members
fill the seats they leave -- and so who speaks in the round. Its inventory row, `Team size`, rides
Team Agile as `Suggestions` does: `off` with `rides Team Agile, which is off in <slug>` where Team Agile is
off in that Space (the switch off, or the Space's answer not `agents`); where it is on, `on` with the
number, or `not configured` while it is unset (the room is then nine) -- each with the line that
changes it; `Config -Set spaces.<slug>.features.teamSize=<3|6|9> -Hub` is the one writer, and refuses any
other number by name.

## Why a GitHub Space

Team Agile reads a GitHub Space and says so on its `Tracker` line for any other. That is the shape, not
a gap. "ADO is human orchestration and GitHub Issues lends itself to agent
orchestration -- acknowledge this fact and embrace it." An Azure DevOps Space is a human team's board:
the organisation's sprints, its ceremonies, its people, and the card is the engineer's own record inside
it. The standup there is the one the humans hold in their own room, and this product serves that team
with the card, the 1:1 and the Teams message (the communication module). A GitHub Space is where the
tracker can be the team: the routing labels are the roster, the agents work in worktrees, a second seat merges what a lead made ready,
and the rituals tell that process back. Team Agile is that Space's feature by nature. The design card
holds the decision (D-TA19) and the reasoning behind it. A LOCAL Space -- no
tracker address, or one whose status is `local` -- has a standup over its CARDS, with the engineer as
its one worker, and an active GitHub Space reads its cards beside its issues, joined on the id
([the two sources, joined](#the-two-sources-joined)); an Azure DevOps Space still does not, and its
`Tracker` line says why.

## What it owns

| Half | Team Agile's | Not Team Agile's, though it sits beside it |
| --- | --- | --- |
| CLI | `Config/solitaireAgile.commands.psd1` + `.ps1` (seven wrappers); `Scripts/Get-Releases.ps1` (the `Releases` verb: which Space, its clone, its cards, the text or the response) and `Scripts/Read-Releases.ps1` (its one rule: what a release tag is, which hash stands for a card, shipped in, the git reads, the plan -- which release is next, its cards and the carried -- and the version the release in progress suggests); `Scripts/Get-OrgChart.ps1` (the `OrgChart` verb: the hub, the file, the text or the response) and `Scripts/Read-OrgChart.ps1` (its one reader, which the inventory row, `Staff` and the suite use too); `Scripts/Set-Staff.ps1` (the `Staff` verb: the org file's one writer, through `Write-CardText` and the `ConvertTo-P20ConfigJson` serializer of `Scripts/Write-ConfigJson.ps1`); `Scripts/Start-Work.ps1` (the hand-off block: the id through `Resolve-P20CardArgument`, else the Space's issue; the Space's note or its `howIWork` sentence, `Get-P20HowIWorkSentence` in `Scripts/Resolve-HowIWork.ps1`; the kind's prompt); `Scripts/Get-Standup.ps1` (the verb: which Space, which source, the two `gh` reads or the card read, the printing); `Scripts/Standup-Rules.ps1` (the issues, cards and joined fills and the rendering, pure; the source rule; the card reader); `Scripts/Suggest-Rules.ps1` (the suggestion: the nearest milestone, the rule, the joined list as its items, the switch, pure); `Scripts/Resolve-TeamSize.ps1` (the room's size, a Space's `features.teamSize` read the one way, shared with the inventory row); `Scripts/Get-Triage.ps1` and `Scripts/Triage-Rules.ps1` (triage's read, and its grouping and text, pure); `Scripts/Set-Route.ps1` (the one write: one `gh issue edit` per switch); `Scripts/Ritual-Common.ps1` (the skeleton the three verb scripts share -- which Space, and the two-reads-to-`@{ ok; value }` gh layer Standup and Triage call; Route keeps its own gh-call shape but shares the Space resolution); the inventory row (from the psd1) and its question in `Config/settings-workflows.json`; the menu heading `Team Agile` (category `rituals`) | `Scripts/Resolve-Tracker.ps1` -- which repo a GitHub Space means, shared with every GitHub verb; the card rules a standup reads cards through -- `Resolve-CardName.ps1` (the id), `Get-PromptFileStatus.ps1` (the state, and `Test-P20CardBillable`) |
| Agent | `agent/solitaire/standup.py` and `triage.py` -- one gated router, with `suggest.py` the suggestion's rule beside them, `GET /api/ritual/standup` and `GET /api/ritual/triage`, **reads only**; `org.py`, `GET /api/ritual/org`, the org chart's reader (a mirror of `Read-OrgChart.ps1`) on the same router, which reads the hub's `org.json` and no tracker; `releases.py`, `GET /api/ritual/releases`, which runs the CLI's `Releases -AsJson` through the bridge and serves what it printed -- no rule of its own; a triage answer reaches the tracker only as `POST /api/cmd/Route`, the bridge | `space_scope` in `agent/ado/accounting.py`, the `?space=` rule `/issue-report` uses; `card_id` and the state rule in `agent/core/parsers.py` |
| Web | `web/src/modules/solitaireAgile/` -- the descriptor, the Standup \| Triage \| Releases \| Org strip (`RitualPage.tsx`), the standup page, the Triage page, the hand-off's copy box (`StartWorkBox.tsx`, a `lazyPart`), a card page's "Shipped in" line (`ShippedInLine.tsx`, a `lazyPart` in the card page's `CARD_LINE_SLOT`), the suggestion's dismiss (`suggestDismiss.ts`), and `stage/`: the cast's scenes, drawn in the refined cast (`cast.tsx`, `refined.tsx`), the room (`seats.ts`), the empty desk (`RefinedDesk.tsx`, its eight drinks and their deal in `EmptyDesk.tsx`), the generated deck and the played route | the shell; the deck engine (`web/src/modules/deck/engine/`) and its second resolver `GeneratedDeckHost.tsx`, which the played view borrows |
| Data | `Config/ceremonies.json` (the standup's slots, queue kinds, registers and `kinds` -- the bug and feature kinds a dressed sentence may count by; triage's three question slots, its severities `p1`-`p4` and the `formerly` map of their earlier spellings, its `deepWaterLabel` and the words of its text) and `Config/standup-vocabulary.json` (`phrasebook`, `nothing`, `nothingToday`, `excuses`, `fakeWork`, and `verbs`, the standup register's words offered to the model), read by both halves, never typed in code (D-SA2) | the model profile, `agent/core/model.py` (`ai.model`, `ANTHROPIC_API_KEY`), which the dress calls through and the PR review and the notes tidy-up share |
| Contract | `consts.json` `regex.assignedSeat`, the seat `Route -Seat` writes after who takes a card on its `**Assigned:**` line, split off by both halves' readers; `consts.json` `org.file`, the org chart's file name (read by all three halves), `org.rolesFolder`, the roles folder a position's prompt is looked up in (`agentic/org/`, the CLI and the agent), and `org.presetsFolder`, where the package keeps the org presets (the agent serves them, `Staff -Preset` copies one); `org.steps`, `org.roles` and `org.roleDefaults`, the default models `Staff` fills with and the seat dialog starts a vacant seat on, `org.portraits` and `org.portraitSeats`, the ids a seat's portrait may be and the one rule naming the seats that take one, and `org.changedSince`, the words of `Staff -Seat`'s `-IfMatch` refusal the dialog finds; and `rituals.orgRoute`; `consts.json` `rituals`: the route, `triageRoute`, the two data files, `workerLabelPrefix`, `walkLabel`, `labelWidth`, every fixed word of the text (the suggestion's among them, `rituals.text.suggest*`, with `rituals.suggestShapes` and `rituals.suggestExclusions`); `consts.json` `features.spaceScoped`'s `suggestions` and `teamSize`; `consts.json` `rituals.teamSizes` (3, 6, 9) and `rituals.teamSizeDefault` (9); `consts.json` `startWork.text`: the hand-off block's head line and three section headings | -- |
| Configuration | `config.default.json` `startWork.prompts`: which `agentic/` prompt the hand-off carries for each kind, set with `Config -Set startWork.prompts.<kind>=<path>` | the prompts themselves, `agentic/`, which are the package's -- the org's roles among them, `agentic/org/` ([the roles](../../agentic/org/README.md)): `seat.prompt.md`, the entry every seat starts from (its seat found by its session's name in `OrgChart -AsJson`), and `the-merge.md`, the merge duty read by whichever seat has `merges`; the PM, which reports to the VP of engineering, the team lead, which sends its readies straight to the seat that merges, the VP of engineering, which the leads and the PM report to and which never merges, the VP of product, which holds the merge in every preset, the intern, which fetches the tracker's milestones and drafts milestones, breakdowns, close-outs and severities for the seat it assists, and the butler, which stamps the designs once a week and reports the finished-looking ones for its seat to archive -- listed in the Studio only where Team Agile is on |
| Hub | one file -- `Staff` WRITES `org.json` at the hub root, and no other verb writes to the hub's root; `Route` writes to the TRACKER, and a card's one footer line (`-Assign` on a card, `-Seat` on an issue's card); `Route -Seat` READS `org.json`; a local Space's standup READS its `current/` and `archive/`; `StartWork` READS a card in `current/` and the Space's `agentic/how-we-work.md` when it has one -- the Studio's `HowWeWork` writes it; `OrgChart` READS `org.json` at the hub root and, to check a `prompt`, the hub's `agentic/org/`, the hub's agentic folder and the toolkit's `agentic/org/`, in that order ([where a position's prompt is found](../hub/org.md#where-a-positions-prompt-is-found)); `Staff` writes `org.json` and nothing else ([the one writer](../hub/org.md#the-one-writer-staff)) | the cards, which are the card verbs' |

The cast is the tracker's labels, not a list in code: **a worker is a label whose description starts
`Routed to`** (`rituals.workerLabelPrefix`), and the worker's name is the text after it up to ` -- `.
`Routed to Opus -- the crash-through volume` is Opus. The walk label is `verify-close`.

## Turning it on

```powershell
tkConfig -Set features.solitaireAgile=true
tkConfig -Set spaces.<slug>.howIWork=agents -Hub   # a GitHub Space: work it with agents
tkMenu -All            # Team Agile lists tkStandup; the Opt in block reads: Team Agile module  on (chosen: with agents in <slug>)
tkStandup
tkTriage               # the open issues by milestone, unplaced first
tkRoute 140 -Size opus -Priority p2 -WhatIf
```

Or in the web UI: the Settings drawer's "How do I…" section asks **How do you want to work in \<Space>?**
 with three radios, each with its sentence -- *With agents* (Team Agile on for this Space: the
standup and triage over the repository's issues), *Alone* (no background rituals: solo coding, or a course
in your own codebase), *On a team in Azure*. On a GitHub Space the first two can be picked and a pick runs
`Config -Set spaces.<slug>.howIWork=<answer> -Hub` through the bridge (`PUT /api/config`): *With agents*
and the tab appears, *Alone* and it goes. On an Azure DevOps Space *On a team in Azure* is checked and
locked ("Their board holds the rituals; Team Agile is off here."); with no tracker *Alone* is
("Connect a tracker to unlock working with agents."). A choice the Space cannot make is drawn disabled
with its reason, never hidden. The pick shows at once -- a tiny **Saving…** spinner beside the group, the
other answers locked, the group `aria-busy` -- for the seconds `Config -Set` takes through the bridge, and a
refusal puts it back with the CLI's sentence. The row's **Change** goes to the switch itself; with
*With agents* chosen and the switch off, a line under the radios says the answer waits for it.

The standup reads the Space you are in. It needs a GitHub Space (`tkConnect <slug> -Address
https://github.com/<owner>/<repo>`) and `gh` signed in, and labels whose descriptions route to a worker:

```bash
gh label create opus --description "Routed to Opus -- the crash-through volume"
```

The module's verbs are not in the autoload manifest (it is generated from the committed config, where
every module is off), so it answers once any `tk*` command has loaded the module.

## The verbs

| Verb | Does | Touches a file |
| --- | --- | --- |
| `Standup [-Space <slug>] [-AsJson] [-Brief] [-Grain <detail\|work\|brief>] [-Since <yyyy-MM-dd>] [-Remind <HH:mm>] [-Days <Mon,Tue,...>] [-Walk]` | prints today's standup for the Space you are in, or the declared Space `-Space` names, read without switching into it. `-AsJson` prints the response the agent serves, `text`, `work` and `brief` included -- the bridge's shape and the parity test's. `-Brief` prints only the chair's reading (below) and, being a read, does not re-arm the reminder. `-Grain` picks the register of detail ([the work grain](#the-work-grain)): `detail`, the default, is the text as it always printed; `work` is the ritual's grain, spoken as standup prose ([the prose](#the-prose)); `brief` is `-Brief`. A word that is not a grain, or `-Brief` with another grain, is a stated refusal (exit 2). `-Since <yyyy-MM-dd>` widens yesterday back to that day ([what moved](#what-moved-and-the-window)) -- not `-Days`, which is the reminder's cadence; a day that is not one, or is after today, or `-Since` with `-Remind`, is a stated refusal. With nothing waiting on you, the brief's last line is [the suggestion](#the-suggestion-one-next-move-derived), and `-AsJson` carries every candidate as `suggestions` and the first as `suggestion`. The work grain is the round of the room, as many people as the Space's team size says: the workers present today, the engineer first, then the invented cast members that fill the seats left ([the team size](#the-team-size-who-is-in-the-room)); `detail` and `brief` keep every worker and never an invented one, and `-AsJson` carries each worker's `present`, each speaker's `cast` and the room's `team.size` | none |
| `Triage [-Space <slug>] [-AsJson]` | prints the Space's open issues grouped by milestone -- no milestone first, then most open first -- each milestone under its context line, each issue one line: number, title, who has it ([who](#who-takes-it)) -- `me`, `@<login>`, its worker (its size), or `nobody` -- severity or `--`, `deep-water` marked. `-AsJson` is the route's shape | none |
| `Route <n\|id> [-Size <label>] [-Assign <me\|size>] [-Seat <position[.seat]>] [-Milestone <title>] [-Priority <p1\|p2\|p3\|p4>] [-DeepWater] [-Space <slug>] [-WhatIf]` | answers triage's questions for issue `<n>`: **one `gh issue edit` per switch given**, in that order. `-Assign` says who takes it ([who](#who-takes-it)), and so does `-Seat`, by a seat of the org chart ([by seat](#by-seat-route--seat)): a model's seat is its family's `-Size` write, the owner's is the `-Assign me` write, and the issue's card gets the seat on its `**Assigned:**` line. On a card with no issue behind it, `-Assign` is the one switch: `-Assign me` writes the card's `**Assigned:** me` line, and `-Assign <size>` writes (or rewrites) its one `**Agent:**` line with the size's current model id. `-WhatIf` prints every write and makes none | none for an issue -- it writes the tracker -- but `-Seat`'s one line on the issue's card; a card's `**Assigned:**` or `**Agent:**` line |
| `StartWork <id> [-Clip] [-Prompt <path>] [-Space <slug>] [-Launch] [-WhatIf]` | prints the hand-off block for a card in `current/`, or for the Space's GitHub issue `<id>` when no card carries it ([below](#startwork-the-hand-off-block)). `-Clip` puts it on the clipboard and says so in one line; `-Prompt` carries another prompt for this call. `-Launch` hands the same block to a session in a new worktree of the Space's repository, the model from the item's size, and returns with its PID and log ([-Launch](#the-launch-the-block-handed-to-a-session)); `-WhatIf` prints what a launch would run | none -- it reads. With `-Launch`, in the repository you stand in: a worktree under `.claude/worktrees/`, three `*.log` files in its git folder (`git rev-parse --git-path startwork`, never the working tree), and `/.claude/worktrees/` added to its local exclude file unless a rule already ignores it |
| `OrgChart [-Tree <id>] [-AsJson]` | prints the org as a tree from the hub's `org.json`, one line per seat -- `Position · model [space] (session)`, indented by level, a seat's own `roleTitle` in place of the position's title and `· merges` after the seat that holds the merge; a vacant seat says `vacant`, the owner's line shows the person, a position with no seats is a pool shown once with its default-model text; no machine is printed. The text ends with one count, `staffed: <n> of <seats>` -- a pool counting no seat, a seat staffed where it names a model or a person ([the count](../hub/org.md#positions-seats-and-the-three-shapes)). `-Tree` prints another tree of the file by id; `-AsJson` prints the response the agent serves at `GET /api/ritual/org`, less the fields only the agent adds (the prompt fields and a seat's `modelName`) ([the shape](../hub/org.md#the-response)). The file is checked whole first, and a failing one is refused with the sentence ([what is checked](../hub/org.md#what-is-checked)); no hub configured and no `org.json` are refused too, all exit 2. A read like `StartWork`'s | no -- one file in, nothing written |
| `Staff [-Preset <S\|M\|L>] [-Tree <id>] [-Title <text>] [-Owner <name>] [-VpEngineering <model>] [-VpProduct <model>] [-Seat <position[.seat]>] [-Vacate] [-Activate] [-WhatIf]` | the org file's one writer ([the one writer](../hub/org.md#the-one-writer-staff)). `-Preset S\|M\|L` saves a tree from the preset of that size -- creating `org.json` when there is none -- with `preset` set and the default models filled in as model ids (the VP of engineering and the team leads Opus, the VP of product Fable with `merges: true`, the intern and the butler Haiku, every builder pool's line Sonnet, each by the role a position names; the rest vacant); `-VpEngineering`, `-VpProduct`, `-Owner` and `-Title` change those. A saved tree is a draft: `-Activate <tree-id>`, alone, is the one way to choose the tree in use. Its id is `-Tree`, else the preset's id, then `-2`, `-3`; an existing id, a fourth tree, an unknown `-Activate` id, a model not in the map and a file that fails its checks are refused, exit 2, writing nothing. `-Seat <position>.<seat>` -- or the position's id alone where it has one seat -- staffs one seat, and `-Seat ... -Vacate` takes its model and session away and nothing else, never on the owner's seat ([the one writer](../hub/org.md#the-one-writer-staff)). Every other tree, key and note is kept; the result is checked with `OrgChart`'s checks before it lands; two-space JSON, UTF-8 with no BOM, through `Write-CardText`. `-WhatIf` prints the file and writes nothing | yes -- `org.json` at the hub root, and nothing else |
| `Releases [-Space <slug>] [-Card <id>] [-CardsOnly] [-AsJson]` | prints the release in progress after the newest tag (its commits since that tag on the clone's local default branch -- `origin/HEAD`'s, else `main`, else `master` -- and the changelog entries waiting in `changelog.d/` and under `## [Unreleased]`; nothing counted, and one sentence, when the branch is behind that tag) -- named for its plan's tag where an order file is titled with one, with the plan's theme, its progress and its cards in order, each with its state, the cards a cut tag did not contain carried in first, where the plan is the lowest ordinary one in progress and never a maintenance plan, whose page counts from the newest tag of its own line ([the plan](#releases-what-shipped-read-from-git)) -- then each release tag of the Space's clone on this machine, newest version first, with its day, its changelog entry count and the cards it shipped, then the cards not in a release yet, the cards whose commits the clone does not have and the cards with no commit; `-Card` prints one card's line, from its `current/`, `backlog/` or `archive/` -- `Shipped in v1.7.0`, `Not in a release yet`, `Commits not in this clone` or `No commit` ([Releases](#releases-what-shipped-read-from-git)). `-Card` and `-CardsOnly` ask the tracker nothing. Local tags only, never a fetch, and it always says the tags may be behind the remote and when the clone last fetched. No clone here, a clone with no release tags and a Space that is not on GitHub are each a sentence and exit 0; an undeclared `-Space` and a `-Card` that names no card are refused, exit 2. `-AsJson` prints what `GET /api/ritual/releases` serves | no -- the clone and the cards are read, nothing written |

**The walk list** (`Standup -Walk`). The PC's morning as one printout: the standup's title line, then
one block per open `verify-close` issue by number, each the line the standup prints (`  Walk       #<n> <title>`) <!-- markdownlint-disable-line MD038 -- the span shows the printed line with its indent, which is the point -->
with, indented under it, the Gate 12 row of `VERIFY.md` (read from the package root) whose text names that
issue as `#<n>` -- verbatim and wrapped as the file wraps it, because it is written for a person -- or the line
`  no VERIFY row -- close on the issue's own words`. An empty list prints the title and `Nothing is waiting on you.`; <!-- markdownlint-disable-line MD038 -- the span shows the printed line with its indent, which is the point -->
a tracker that does not answer prints the `Tracker` line, exit 0. `-AsJson` carries `walk[]` of `number`,
`title`, `url`, `verifyRow` (null when no row names it) and nothing else of the standup. `-Walk` is a read, not
attending: it does not re-arm the reminder, and `-Walk -Remind` is a stated refusal (exit 2). It writes nothing.

Two `gh` reads on the Space's ONE repo (the same rule every GitHub verb uses -- a repo-grained address,
or exactly one repo in the Space's projects), and, while [the suggestion](#the-suggestion-one-next-move-derived)
is on, a third, `gh api user -q .login` -- who "me" is, best effort, the read Triage makes:

```text
gh label list --repo <repo> --limit <n> --json name,description
gh issue list --repo <repo> --state all --limit <n> --json number,title,state,labels,closedAt,url,milestone,body,createdAt,assignees
```

`<n>` is `consts.json` `ghReads` (`labels`, `allIssues` for the standup, `openIssues` for Triage), read by
the CLI and the agent alike.

`milestone` and `body` are the work grain's: an item groups by its milestone, else by the design card
its body names. `createdAt` and `assignees` are the suggestion's: an item's age, and who has it.

**Triage's reads**: `gh label list` as above, then `gh issue list --repo <repo> --state open --limit <n>
--json number,title,state,labels,assignees,milestone,url`, then `gh api user -q .login` -- who "me" is,
best effort: when `gh` cannot say, an issue assigned to you reads `@<login>` and the triage still answers.
The agent's read asks for `body,createdAt` too, for the page's card ([the web UI](#the-web-ui)); the CLI's
`Triage` prints no body and does not ask for one.
**Route's writes**, each its own call, nothing else:

```text
-Size opus          gh issue edit <n> --repo <repo> --add-label opus --remove-label fable,sonnet
-Assign me          gh issue edit <n> --repo <repo> --add-assignee @me
-Milestone "<t>"    gh issue edit <n> --repo <repo> --milestone "<t>"
-Priority p2      gh issue edit <n> --repo <repo> --add-label p2 --remove-label p1,p3
-DeepWater          gh issue edit <n> --repo <repo> --add-label deep-water
-Seat team-lead     gh issue edit <n> --repo <repo> --add-label opus --remove-label fable,sonnet --remove-assignee @me
-Seat owner         gh issue edit <n> --repo <repo> --add-assignee @me --remove-label fable,opus,sonnet
```

The sizes are the repo's worker labels, read with `gh label list` before a `-Size` write; the milestone is
one of the repo's OPEN milestones (`gh api repos/<repo>/milestones -f state=open`), matched ignoring case
and written with the tracker's spelling; the severities and `deep-water` are `Config/ceremonies.json`'s.
**Deep water gets two moves** (D-TA4) -- assign Fable or split into sized children, the parent kept open.
**A missing triage label is created first.** A repository that has never had `p1`, `p2`, `p3`, `p4` or `deep-water`
cannot take them from `gh issue edit`, so `Route -Priority` and `-DeepWater` read the repo's labels and, for one it
lacks, run `gh label create <name> --repo <repo> --color <hex> --description <text>` just before the write that
uses it, then apply it; a second call creates nothing. The colour and description sit beside the name in
`Config/ceremonies.json`, `triage.labels` (a map name -> `{color, description}`, additive to `severities` and
`deepWaterLabel`, which stay the names), and only a label named there is ever created: a severity the setting names
with no definition, missing on the repo, is refused by name with nothing written. `-WhatIf` prints the
`gh label create` line it would run and runs none. `-Priority` removes only the other priorities the issue
carries (read with `gh issue view <n> --json labels`), so a label the repo does not have is never asked of `gh`.
`-DeepWater` adds the label and nothing more; Route prints the two moves as its hint
(`Route <n> -Size fable`, or split: `NewItem -Parent <n> -Title <text>` once per piece), and makes neither.
A split piece is a **sub-issue** of the deep-water issue: `NewItem -Parent <n>` on a GitHub Space creates
the issue, then adds it through GitHub's sub-issues route (`POST repos/<repo>/issues/<n>/sub_issues`,
by the new issue's id); where GitHub refuses that route on the repository, it appends a `- [ ] #<new>`
task-list line to the parent's body instead, and says which it did. The parent is read first, so a wrong
number creates nothing ([`NewItem`](../CLI.md#command-reference)).

### Who takes it

Who takes an item is the tracker's own field where it has one (D-AR10). On a GitHub issue a **person** is
the assignee -- `Route <n> -Assign me` runs `gh issue edit <n> --add-assignee @me` -- and the **crew** is
the worker label `-Size` already writes, so `-Assign <size>` IS the `-Size` write, byte for byte (D-TA3:
the label is the size). `fable` is the owner's own seat, never a crew builder; it is a size like the others
here. `-Assign` and `-Size` that name different sizes are a stated refusal.

How it is said differs by half. The web's Triage card says a worker size as a size, `size: <worker
name>` (`size: Sonnet`), because the label is the size of model the issue needs, not someone who has
taken it; `me` and `@<login>` read as they are. The CLI's `Triage` line keeps the bare size (`sonnet`):
it is the word `Route -Size` and `-Assign <size>` take, and the line is the text the CLI and the agent
assert byte for byte, which the page does not draw.

On a **card** -- a card with an id of its own (`K7M2`), or any card in a Space with no tracker or a
`local` one -- there is no issue to write, so `Route <id> -Assign me|<size>` writes ONE footer line
through `Set-P20CardLine` and `Write-CardText` -- the card's own line endings kept, an unchanged card not
written -- and nothing else. **`me` is the person**: `**Assigned:** me` (`consts.json` `stamps.assigned`),
above `**Created:**`. **A size is the model**: `**Agent:** <id>` (`stamps.agent`), under the Assigned line
when there is one, else above `**Created:**`, where `<id>` is the size's current id in the model map
(`Config/models.json`'s `current` block, `Get-P20ModelForSize`): a size is a family alias, not an id. The
Agent line means who is working it, or did. Route writes it at the hand-off; the lead rewrites it whenever
the work changes hands, and confirms it at sign-off ([cards](../hub/cards.md#the-agent-line)). A card
holds one Agent line, so a second `-Assign <size>` rewrites it, and the Assigned line is left as it is.
Route still refuses a size that has no `current` entry, exit 2, naming the map. The card is found the way every verb finds one (`Resolve-P20CardArgument`:
an id is never a partial name; a partial name from the bridge is refused). Its sizes are the repo's worker
labels on a connected GitHub Space (the list `-Size` reads), and there is no second list (D-AR10): in a
Space with no connected GitHub repository there are no worker labels to read, so a card there takes
`-Assign me` alone and `-Assign <size>` is a stated refusal saying so. A card takes `-Assign` alone; any other switch
is a stated refusal. `-WhatIf` prints the line it would write. Both halves read the lines back --
`card_assigned`, `Get-P20CardAssigned` and `card_agent`, `Get-P20CardAgent` -- as the card model's
`assigned` and `agent` ([cards](../hub/cards.md)). A card routed before this rule may carry a size on its
Assigned line; that is legacy.

### By seat: Route -Seat

`Route <n> -Seat <position>[.<seat>]` says who takes an issue by its **seat in the org chart in use**
(`org.json`, [the org chart](../hub/org.md)). The address is `Staff -Seat`'s, read by the same rule
(`Resolve-P20OrgSeatAddress`): `<position>.<seat>`, or the position's id alone where it has one seat. Where a
position has **a seat per Space** -- each seat's `space` naming one, as a team lead's do -- the position alone
means the one seat whose `space` is the Space being routed (the one you are in, or `-Space`'s); none, or more
than one, is refused naming the seats.

The seat decides the write, and it is **one `gh issue edit`**:

- **A model's seat** routes to the model's family -- looked up in `Config/models.json`, never parsed: an id's
  row gives its family, and a family the map's `current` block names (`opus`) is itself -- and the write is
  that family's `-Size` write -- the worker label added, the other sizes removed -- with `--remove-assignee @me`
  in the same call: the builder takes it, so you no longer have it.
- **The owner's seat** -- the root position's -- is the `-Assign me` write, `--add-assignee @me`, the signed-in
  user, with `--remove-label` naming every worker label on the repo (read with `gh label list` first) in the same
  call: you take it, so no builder has it.

So a seat that changes hands leaves one answer on the tracker, never two, and Triage's who rule (the assignee
first) agrees with the card. A label or an assignee the issue does not have is removed without complaint, as
`-Size` has always removed the sizes it does not carry.

`-Priority`, `-Milestone` and `-DeepWater` go in the same call, each its own write, in the usage's order. After
the writes, the issue's **own card** -- the card whose id is the issue's number, in `current/` or `backlog/`
(`Resolve-P20CardArgument`: an id is never a partial name) -- gets one footer line through `Set-P20CardLine` and
`Write-CardText`, above `**Created:**`, its line endings kept: `**Assigned:** opus (seat team-lead.alpha)` for a
model's seat (the size as the tracker spells its label), `**Assigned:** me (seat owner.owner)` for the owner's.
The card holds one Assigned line, so a second `-Seat` rewrites it, and an unchanged line is not written. Both
halves read it back -- who takes it as `assigned` (`opus`, `me`), the seat as `assigned_seat` -- by `consts.json`
`regex.assignedSeat` ([cards](../hub/cards.md)), so every Assigned line written before reads as it did. An issue
with no card yet is routed all the same, and Route says no line was written. When a later write fails (the
milestone, the severity or deep water), the card's line is not written, and the hint names the writes made and
the line not written. `-WhatIf` prints the `gh` writes and
the card's line, and makes none.

**`-Seat` refuses** (`Error:`, `Hint:`, exit 2, nothing written), each before any write: `-Seat` with `-Assign`
(both say who); a `-Size` that is not the seat's family, or any `-Size` beside the owner's seat; a card id rather
than an issue number; no `org.json` in the hub, or one its reader refuses; an address that names no seat (the
hint lists the tree's seats); a pool; a vacant seat (the hint is `Staff -Seat <seat> -Model <family>`); **a
person's seat other than the owner's** -- `org.json` keeps a seat's `person` as a name, not a GitHub login, so
there is no one to assign; a seat whose model the map does not know; a family that is not a worker label on the
repo (the hint lists the sizes); and an issue number two cards carry.

Triage says who has each issue, one rule a half (`Get-P20TriageWho`, `who()`): its first assignee --
`me` (`consts.json` `rituals.assignMe`) when that is the signed-in `gh` user, `@<login>` otherwise -- else
its size, else nobody. A group's `routed` counts the items someone has: an assignee or a worker label.

An Azure DevOps Space is untouched: `Route -Assign` there is the same "not GitHub" refusal as every other
switch, card or issue.

**Route refuses** (`Error:`, `Hint:`, exit 2, nothing written): no number (or, with `-Assign`, no card
id); no switch; a priority that is not `p1`-`p4` (or its earlier spelling); an undeclared `-Space`; a Space that is not GitHub,
or is `local` or `archive` (for an issue); a repo that is ambiguous; `gh` missing; a size that is not a
worker label on the repo (the hint lists them); `-Assign` and `-Size` that disagree; a milestone that is
not open there (the hint lists them); a `gh` write that fails (the hint names the writes before it); on a
card, any switch but `-Assign`, a value that is neither `me` nor a size (the hint lists them), a size where there is no connected GitHub
repository to read worker labels from, or an id no
card in `current/` carries. The reads that check an answer run under `-WhatIf` too, so a refusal is the
same with or without it.

After those reads and before the first write -- `-WhatIf` included -- Route asks the repository's
visibility once (`gh api repos/<owner>/<name>`) and, when it is public, prints `[!] This repository is
public` ([CLI](../CLI.md), "A write to a public repository says so"). It asks nothing.

A Space with no address, or a `local` or `archive` one, makes no `gh` call at all: it reads its own
`current/` and `archive/` in the hub ([the two sources, joined](#the-two-sources-joined)). An active
GitHub Space makes its two `gh` reads and reads those folders too.

**Not answering is not a refusal.** An Azure DevOps Space (`rituals.text.adoTracker`: "Azure DevOps is
the human team's board, ...", D-TA19), a Space whose repo is ambiguous, `gh` missing, or `gh` failing --
each prints the standup with the chair's two lines and the reason on its `Tracker` line, and exits 0.
The one stated refusal (`Error:`, `Hint:`, exit 2) is a `-Space` nobody declared.
`Triage` behaves the same: its title, then a `Tracker` line saying why.

**The `Tracker` line is one sentence in both halves.** Every reason a tracker read can fail has a key
under `consts.json` `rituals.text`, and the terminal and the page write the line from it, so
`Standup` and the Team Agile page (and `Triage` and its page) say the same thing for the same
failure. The CLI words it in `Scripts/Ritual-Common.ps1` (`Format-P20TrackerReason`), the agent in
`agent/solitaire/tracker.py` (`tracker_reason`). `Tests/fixtures/rituals/tracker-reasons.json` holds
both to one table, a row per reason, and each suite drives its own `gh` reader with the row's failure.

| Reason | Key | The `Tracker` line | Which half |
| --- | --- | --- | --- |
| An Azure DevOps Space | `adoTracker` | Azure DevOps is the human team's board, and its standup is the one the team holds; ... | both |
| The Space is not on GitHub | `trackerNotGitHub` | This Space's tracker is not GitHub -- triage reads a GitHub Space's issues. | both (triage, and the Releases tab; the standup reads such a Space's cards instead) |
| A local or archive Space | `trackerNotAsked` | This Space is local, so its tracker is not asked. | the CLI's `Triage` (the agent's tier check answers for it) |
| The tier is below 1 | `trackerTier` | The tracker is not reachable from here (tier 2). | the agent (the CLI does not probe the tier) |
| No repository | `trackerNoRepo` | This GitHub Space names no repository -- give its address a repository, or add one to its projects. | both |
| Several repositories | `trackerManyRepos` | Issue numbers are per-repository, and this board has 2: widgets, gadgets. | the CLI (the agent reads every repository) |
| `gh` is not installed | `trackerGhMissing` | gh is not installed, so the tracker was not asked. | both |
| `gh` failed or did not finish | `trackerGhNoAnswer` | gh did not answer for acme/widgets: HTTP 401: Bad credentials (...) | both; the error is gh's first stderr line, else what stopped the read (the agent names the exception, the CLI gives its message) |
| `gh` failed and said nothing | `trackerGhSilent` | gh did not answer for acme/widgets | both |
| The repository is not there for this login | `trackerRepoUnreadable` | gh cannot read acme/widgets -- it does not exist yet, or it is private to an account this gh login is not | both: gh's first stderr line holds a `ghReads.repoMissing` word |
| `gh` answered something that is not JSON | `trackerNotJson` | gh answered for acme/widgets with something that is not JSON | both |
| The reader itself raised | `trackerReadFailed` | The tracker read failed: ValueError: boom | the agent |

The rules for when a read is refused are not changed by the sentences: the agent still probes the
tier before it asks `gh`, so on a machine whose `gh` is not signed in the page can say the tier
sentence where the terminal says `gh`'s own refusal.

## The routes

**Every hub route reads a file the same way.** The standup's cards, the org chart (`org.json`) and its positions' prompts take each hub file from its folder's own listing, so a link in the hub that leads out of the hub -- to a file or to a folder -- is not served: it answers as a file that is not there, and a list does not show it ([`agent/README.md`](../../agent/README.md), "Every hub route reads a file the same way"). `OrgChart` follows the same rule in the terminal: an `org.json` that is such a link is no file there either, and the refusal names it ([the hub](../hub/README.md), "The hub's folders are read in place, by one rule in both halves").

| Route | Gate | Reads | Writes |
| --- | --- | --- | --- |
| `GET /api/ritual/standup?space=<slug>&since=<yyyy-MM-dd>&refresh=1` | `features.solitaireAgile` per request, with the active Space's answer applied (**404** unless the switch is on and the Space you are in works with agents; the detail names which is off); `space` scoped like `/api/issue-report` (an undeclared slug 404); `since` widens yesterday's window as `Standup -Since` does, and a `since` that is not a day, or is after today, is a **422** naming it; `refresh=1` reads the tracker again past the kept read ([below](#one-tracker-read-kept-a-minute)) | the same two `gh` reads as `Standup` (the issues with `milestone`, `body` and `createdAt`), and `gh api user` while the suggestion is on, through the same data files, kept a minute -- or, for a local Space, its cards. | nothing |
| `GET /api/ritual/triage?space=<slug>&refresh=1` | the same | `gh label list`, `gh issue list --state open` with `milestone` and `assignees`, and `gh api user` (who "me" is, best effort), kept a minute and shared with the standup | nothing |
| `GET /api/ritual/milestones?space=<slug>&refresh=1` | the same | one `gh api --method GET --paginate repos/{owner}/{repo}/milestones -f state=all -F per_page=100` per repo (every page, past the first hundred) and one paginated read of its issues that have a milestone, for the counts (pull requests left out) -- the ado core's own reader -- kept a minute ([Milestones](#milestones-the-tab-and-the-award)) | nothing |
| `GET /api/ritual/org?tree=<id>` | the same -- **404** where the module is off, the detail naming which is off. No `space`: the file is the engineer's | `org.json` at the hub root and, for each position's `prompt`, that prompt in the hub's agentic folder (`promptTitle`, `promptRef`, `promptDescription`, through the Studio's one prompt record). A missing file is 404 `missing` (or `no-hub`), an invalid one 409 with its `kind`, an unknown `tree` 422 ([the response and its answers](../hub/org.md#the-response)) | nothing |
| `GET /api/ritual/org/presets` | the same -- **404** where the module is off. No hub needed: the presets are the package's | the three presets the toolkit ships in `samples/org-presets/` (`rituals.orgPresetsRoute`), each with its chart in the response shape above and its prompt fields ([Org presets](../hub/org.md#org-presets)); a file that does not read as a preset is left out and said in the log | nothing |
| `GET /api/ritual/releases?space=<slug>&card=<id>` | the same -- **404** where the module is off; an unknown `space` is **404** naming it before anything runs | the CLI's `Releases -AsJson`, run through the bridge's runner as the burn route runs `Burn -AsJson` (`rituals.releasesRoute`): the Space's clone and its cards. A missing part is `ok` false and the verb's sentence, **200**; `card` is passed to the verb as `-Card:<card>` (the rows whose `id` or `file` is exactly it, each folder kept, `backlog/` included: a planned card with no commit is 200 with its `noCommit` row, where the route once answered 404), and one that names nothing is the verb's stated refusal, **404** with its sentence; any other failure of the verb, with a `card` or without, is **502** ([Releases](#releases-what-shipped-read-from-git)) | nothing |
| `POST /api/cmd/Route` | the bridge: `Route` is in the CLI's command table only while the flag resolves on -- the switch on and the Space answered `agents` | -- | what `Route` writes, and nothing else |
| `POST /api/cmd/StartWork` | the bridge, the same way: off, the call is `rejected`; a stated refusal is `status: error` with the verb's sentence | the card (or `gh issue view`), the Space's note or answer, the prompt | nothing -- with `-Launch`, what the launch writes, in the repository the agent runs in |
| `GET /api/env`, `startWorkLaunch` | none -- a top-level boolean of the shell's one round trip | whether `claude` is on the agent's PATH (D-AR13) | nothing |

No route of this module's builds the hand-off block (D-AR6): the CLI is its one implementation, and the
bridge is how the page asks for it.

### One tracker read, kept a minute

Each `gh` answer the two routes read -- a repo's labels, its issues in a state, the signed-in login, the
standup's dates read ([What moved, and the window](#what-moved-and-the-window)) -- is
kept in the agent's memory for 60 seconds (`READ_TTL_SECONDS` in `agent/solitaire/tracker.py`, the design
list's `LIST_TTL_SECONDS`), and the standup and triage share them. A second GET inside the minute -- the
standup re-mounted after attending, the Triage page opened after the standup -- starts no subprocess.
Triage's open issues are served from the standup's all-states read while that read is fresh and complete
(fewer rows than its limit, so every issue is in it; the limits are `ISSUE_LIMIT_OPEN` and `ISSUE_LIMIT_ALL` in `agent/core/config.py`, which `_gh_issues` builds its `--limit` from and `tracker.py` imports): the open ones, in `gh`'s order, to the open read's
limit, without the bodies triage does not ask for -- the rows `gh issue list --state open` would answer.
A failed read is never kept.

Three things read again: `?refresh=1` -- the Triage page's Refresh sends it; the standup page has no
Refresh, and its route takes the same parameter --, the minute running out, and any verb run through the
bridge (`POST /api/cmd/{name}`), because a `Route` moves a label and the next read has to see it. Nothing
about the answer changes: the same reads, made fewer times. Measured on the studio Space (18 open issues):
the standup's second GET 2.4 s and three `gh` calls before, under 0.01 s and none after; triage after the
standup 1.8 s and three calls before, none after.

The response is the spec's ("The M0 build contract"): `ceremony`, `register` (`real`), `asOf`, `since`, `space`,
`source` (`issues`, `cards`, or `none` when `tracker.ok` is false), `tracker` (`ok`, `reason`, and `workerLabels`: how many worker labels the tracker answered, 0 where none was read), `chair`
(`open`, `close`, and `walked` -- the walk items closed inside the window, by number, what the chair's
turn says it walked), `team` (`size`: the room's windows, the chair included -- the Space's `features.teamSize`
as [the team size](#the-team-size-who-is-in-the-room) reads it, 9 when unset), `queue` (`walk`, `decide`, `look`), `workers` (the record: EVERY labelled worker in label order, then on a GitHub or a local Space the engineer -- the card tile, always there --, each `label`, `name`, `yesterday`,
`today`, `blockers`, `empty`, `excuse` -- the empty worker's status sentence, the first of `status`, kept for a reader that knows only this field; the name is historical --, `status`, the empty worker's two made-up items `[yesterday, today]`, `[]` for a worker with something to say, and `present`, whether it is in the room today), `work` (the work grain: `queue` -- each kind's groups --,
`workers` -- the round, in seat order: the PRESENT members, the engineer first, then the invented cast members that fill the seats left, each `label`, `name`, the three slots' groups, `cast` (true for an invented member) and `prose`, its turn: `turnOpen`, its
sentences (for a slot it has nothing in, that slot's fixed line -- or, for yesterday, the open items it worked
inside the window; an idle worker's two made-up items), `proseBlockersNone` when nothing blocks it, `turnClose` --,
`queueProse`, the queue's sentences, `chairProse`, the chair's own turn (in the same frame and its
own first person -- a yesterday, a today, `No blockers.` -- never the queue's sentences again; empty
when no tracker answered), and `text`, the prose; a group is `name`, `by`, `count`, `refs`,
`phrase`), `spoken` (the dress, [the agentic layer](#the-agentic-layer): `model`, `workers` -- each
`label` and `prose`, the worker's sentences as the stage says them --, `dressed`, `refused`; null when no
model answered, and the agent's alone: `Standup -AsJson` has no such key, because the CLI calls no
model), `text` and `brief` (the chair's reading), and `counts` -- what moved in the window
([below](#what-moved-and-the-window)): `workers`, each `label`, `name`, `closed`, `started`, `inProgress`,
`commits`, and `total`, the same with `label` and `name` `""`; `suggestions` and `suggestion`
([the suggestion](#the-suggestion-one-next-move-derived)) -- every candidate in the rule's order and the
first, each `ref`, `number`, `id`, `kind` (`issue` or `card`), `shape`, `sentence`, `command` and `line`;
`[]` and null with the Space's switch off; `corner` ([the PM Corner](#the-pm-corner-the-line-the-chevron-the-confetti)),
null with it off; and `agenda` ([the page](#the-page)), `moved` and `waiting`, the agent's alone like
`spoken`. Every item has seven keys -- `number`, `id`,
`title`, `url`, `path`, `motion` (`closed`, `started` or `inProgress`, `consts.json` `rituals.motions`) and
`commits` (a walk item also `worker`): an issue's `id` is null and its `path` `""`; a card's `number`
is null and its `url` `""`. `tracker.ok` false still answers 200 with the ritual. `Standup -AsJson`
prints the same shape.

Triage's response: `ceremony` (`triage`), `space`, `tracker` (`ok`, `reason`), `slots` (the three
questions, from `ceremonies.json`), `severities`, `deepWaterLabel`, `sizes` (each `label` and `name` --
the repo's worker labels), `groups` (each `milestone` -- `""` for none -- `open`, `routed`, `unrouted`,
`context`, `issues`, each issue `number`, `title`, `url`, `worker`, `size`, `assignee` (the first
assignee's login, `""` for none), `who` (`me`, `@<login>`, the size, or `""` -- nobody), `severity`,
`deepWater`, and from the agent alone `type`, `opened` and `excerpt` -- below) and `text`. `Triage -AsJson`
prints the same shape without those three. An issue's `type` is its `bug` or `enhancement` label (`""` for
neither, the rule the Releases and studio ledgers read types by); `opened` is gh's `createdAt` (`""` when absent);
`excerpt` is how its body starts as plain text -- entities read first, then comments, code blocks, script
and style blocks (a closed one; an unclosed tag goes alone), images, headings, rules, tags, link targets and reference definitions and markdown marks
taken out, whitespace folded -- cut on a word to `EXCERPT_CHARS` (`agent/solitaire/triage.py`) with an
ellipsis, `""` for no body. Only the body's first stretch is read, so its cost does not grow with the body.
The body itself never leaves the agent.
`Tests/fixtures/rituals/triage.json`'s `expected.card` and `Tests/test_triage.py`'s excerpt table hold them.

## The web UI

`web/src/modules/solitaireAgile/` adds a **Team Agile** tab at `/solitaire-agile`, after the Studio's
and before the Lounge's, while `features.solitaireAgile` is on. Off: no route, no nav entry, nothing fetched
and no bytes -- the descriptor imports no component (the page is a `lazyPart`), and the smoke's off mode
asserts that no module source and no `/api/ritual` request was made. The page reads
`GET /api/ritual/standup?space=<active Space>` -- the route from `consts.json` `rituals.route`, through
`@consts` -- and opens on **the Agenda**, the response's `agenda` as two lanes of tiles ([the page](#the-page)).
The three tabs after it show the response's `text` verbatim: the first line (the ceremony and its date) as the
card's header, every line after it in a monospace block with its padding and line breaks kept, and each
`#<n>` the response names (the walk queue and every worker's three slots) linked to that issue's `url`.
The header reads `Standup — <date>`, an em dash as the other tabs write theirs (the read's `text` keeps
the terminal's `Standup -- <date>`, and Copy copies it). Header, a line break and body are `text` byte for
byte once the title's `--` is put back, and the page test says so. The tab strip is
**Agenda | Detail | Work | Brief**: Agenda first and the default, then the three grains
([the work grain](#the-work-grain)). The tab is remembered per browser (`usePersistedValue`, key
`p20.solitaireAgile.tab`), and so is the last grain read (key `p20.solitaireAgile.grain`, `Detail` the
default): Work shows `work.text`, Brief shows `brief` as the body (and drops the small brief above it),
each verbatim; a response from an agent that predates `work` shows Detail for it. Beside Play, **Copy**
(Daily's pattern: `copyText`, "Copied!" for a moment) puts the grain on the clipboard exactly as the
response gives it -- the grain on screen, or, on the Agenda, the last grain read (`text` in a fresh
browser): the same text Copy carried before the Agenda existed. The text and the brief are drawn on the
three text tabs only, never on the Agenda. When nothing waits and the Space's switch is on, the brief's last line is [the suggestion](#the-suggestion-one-next-move-derived), drawn as a row of its own with its action and a dismiss -- under the brief on the text tabs, and on the Agenda as its first line after the sentence, above the lanes. At the head of the page, above the card, sits [the PM Corner](#the-pm-corner-the-line-the-chevron-the-confetti): one line, its chevron, and, when a milestone is reached, a link to the Releases tab. The other thing
to click is **Play**, quiet, in the header (V1, below), and beside it **Team size**, the door to the room's size: it opens the settings drawer at the **How many are in my standup in \<Space>?** entry's own anchor (`spaces.<slug>.features.teamSize`, [the team size](#the-team-size-who-is-in-the-room)) -- the drawer is the one writer, so the page has no control of its own. An issue's popover names the worker it is routed to by the plate that worker wears on the stage today, `PERSONA (label)`, or the worker's own `plate` when the response gives one (`StandupPage.workerChip`, the stage's own deal), and names none for a worker out today. With `tracker.ok` false the page still draws the ritual -- the chair's lines and the
`Tracker` reason -- and when the agent does not answer it says so as an error, never as an empty standup.
`StandupPage.test.tsx` builds the response from `Tests/fixtures/rituals/standup.json` and asserts the
page's text against the same golden files the CLI and the agent assert; `registry.solitaireAgile.test.tsx`
holds the gate and the nav order.

**Triage** is the tab's second page, at `/solitaire-agile/triage`. The tab keeps ONE nav entry,
lit on both pages, and carries a **Standup | Triage | Releases | Org** strip of in-page tabs, each an address
(`RitualPage.tsx`, Home's shape; the standup page is drawn inside it unchanged). The page reads
`GET /api/ritual/triage?space=<active Space>` (`rituals.triageRoute`) and asks about **one issue at a
time**, in the read's order -- the group with no milestone first. The order is taken once, from the first
read, so an answer that moves an issue to another milestone does not change which issue is in front of
you. The header reads `Triage — <space>`, an em dash as the other tabs write theirs (the read's `text` keeps
the terminal's `--`), then, beside it, the card's group line: its milestone and its counts,
`No milestone · 0 unrouted, 2 routed`. The counts move on the drop: a card held for a seat or the pool
moves from unrouted to routed (when nobody had it), and one held for Close leaves its count, at once; Undo
or a refused send moves them back. They are worked out from what is held or on its way
(`useHeldSends`), with the read's own counts underneath, until a fresh read after the send says so itself.
On its right are the pending pill, **Undo** and Refresh, each 32px high; there is no count of cards left.
The page is drawn to the Theme vocabulary board's Triage, every colour a theme token or role.

The issue is an **index card** (`TriageCard.tsx`, named `Issue #<n>: <title>`) on a stack: up to two
offset edges behind it say more cards wait, none for the last. Its face: the number, the `type` as an
outlined pill, the `deep-water` pill when the issue carries it, `opened <age>` (from `opened`), who has it at the right when someone does (`me`, `@<login>`, or a worker size
as `size: <worker name>`, `size: Sonnet`; [who](#who-takes-it) -- `nobody` is not drawn), and the grip, the card's own six-dot glyph at the
row's end; the title, in full; the `excerpt`, clamped to four lines; and **Open on GitHub**. A field the read
does not carry is left out, and nothing keeps a fixed height, so a short issue makes a short card. The whole
card shows the grab cursor, and the grabbing one while it is dragged. Its paper, line and edges are the
theme's paper roles (`web/src/shell/themeRoles.ts`), its shadow Fluent's. Under a dashed rule on the card, two of the three
questions:

- **Priority** -- `p1`, `p2`, `p3`, `p4` (the read's `severities`) as stamps (`web/src/shared/StampToggle.tsx`,
  the stamp roles: a thin dashed `stampIdle` outline at rest; pressed, a 2px solid `stampInk` border on
  `stampInkTint`, tilted two degrees), the issue's own pressed. `Route` takes no severity off, so pressing the pressed stamp
  sends the same label again and changes nothing.
- **Target release** -- a plain select of the Space's OPEN milestones (disabled when the Space has
  none), from `GET /api/milestones`, `Unscheduled` first for none, then the milestones A to Z, case
  ignored and numbers by value (`v1.9.0` before `v1.10.0`). The issue's own milestone is always among them, even closed or before the list has
  come, so the picker never reads `Unscheduled` for an issue that has one. `Route` takes no milestone
  off, so choosing `Unscheduled` writes nothing.

Each is ONE `POST /api/cmd/Route` the moment it is chosen, and the card stays in front.

The third question -- who takes it -- is the stage around the card (`TriageTargets.tsx`, its rule in
`triageSeats.ts`). At desktop width it is three columns, 22px apart and each its own height: **Skip** on
the left (190px, at least 240px high), the centre column (540px) -- the card, **Close** under it at the
card's width, then a centred line naming the drag and every key, `Drag the card to a seat, or press 1–N ·
← skip · ↓ close · ⌘Z undo` (Ctrl+Z off a Mac; `← next` once the card in front is sorted, below), N the seats that have a key, then Split with the status line
beside it -- and the seats on the right (300px). At 1024px and under, Skip and the centre column stay side by
side and the seats go under them, a grid of three. Every target is a real button and a drop target for the
card, and reads as one at rest: a 1.5px dashed `zoneRest` outline on no fill, a 10px radius. The seats show
their keys:

- **The seats**, under the heading `Hand off to a seat`: one button per position of the org chart in use,
  read from `GET /api/ritual/org` (no second reader of `org.json`), in the tree's order. Each shows the
  seat's initials in a neutral disc -- two letters: on a seat a person holds, the person's (`Example User`
  EU, one word its first two letters); on any other, the first letters of the title's first two words, the
  small words skipped (`VP of engineering` VE, `Design lead` DL, `Builder pool` BP) -- the position's title, who sits there (`Example User`,
  `Opus 5.5`, `Opus 5.5 · toolkit`) and its key, `1` to `6`; a seventh or later target has no key. Its name
  is its text ("Design lead, Opus 5.5"). A position with a seat per Space shows the seat whose `space` is
  the active Space. Pressing one is `Route <n> -Seat <position>.<seat>` -- [by seat](#by-seat-route--seat),
  always the full address, so the CLI never has to choose the seat. The owner's seat routes as
  `-Assign me`. A seat that cannot take a card is drawn all the same, so the keys never renumber as the org
  is staffed: disabled but focusable, drawn in the disabled stroke and colour, its reason in a tooltip --
  `No one sits here yet. Staff it on the Org tab.` for a vacant seat, `Route can't assign a person yet: the
  org keeps a name, not a GitHub login.` for a person's seat other than the owner's, and a position with
  no seat for the active Space says that. Its key does nothing. With no org chart in use (the read's 404,
  `missing` or `no-hub`) the column says `No org chart is in use.` and `Choose one on the Org tab.`; a read
  that fails any other way says `Couldn't read the org chart, so the seats aren't shown.` in the failed-read
  tone, announced and never red, and never says there is no chart. Either way the builder pool stands alone
  on key `1`, and Skip and Close work.
- **The builder pool**, last: `Builder pool`, `Sonnet by default`. Pressing it asks, on a line under the
  pool, `Build with` **Sonnet** (the default, first, filled), **Opus** or **Fable · deep water**, and **Cancel**;
  the focus goes to Sonnet, and Esc or Cancel closes the question and gives the focus back to the pool.
  The answers are `Route <n> -Size sonnet`, `-Size opus` and `-Size fable -DeepWater` -- deep water is a
  size, the large one (D-TA3), so it is the pool's third answer rather than a stamp. An answer whose
  worker label the repo does not carry (the read's `sizes`) is disabled with that reason. While the
  question is open the digit and arrow keys are off, so `1` cannot route to the owner by mistake.
- **Split**, deep water's second move (D-TA4), which the board does not draw, sits under the keys line: it
  opens the new-issue dialog (the same door as **New GitHub Issue**) with this issue filled in as its
  **Parent issue**. Each create there is one `POST /api/cmd/NewItem` with `-Parent <n>`, and the dialog
  shows the verb's answer -- `Linked: #<new> is a sub-issue of #<n>`, or the task-list line it used
  instead. It keeps the parent after a create, so the next piece has it too. Split writes nothing itself,
  the dialog and its reads are mounted only while it is open, and the page's keys are off while it is.
- **Skip** writes nothing: the card goes to the back of the deck for this visit; a reload restores the
  read's order. Its zone says so in words, centred: a chevron, `Skip`, `Back of the deck.`, `Nothing
  changes on GitHub.` as one wrapping line, and `or press ←`. The button's name is `Skip`, the sentence its
  description. Once a severity or a release has been saved on the card in front from this page, the card is
  **sorted** and the zone reads **Next** with `Keeps what you chose. Back of the deck.` -- its name `Next`, that
  sentence its description, and `← next` on the line under the card. Sending it on still writes nothing: what
  was chosen was written when it was chosen. The page keeps which cards it sorted, and what it saved on each,
  until it is left; a refused answer sorts nothing.
- **Close** is one row: a dismiss icon, `Close` and `a duplicate, or won't do · or press ↓`. Pressed, it opens one line under it, `Close #<n> as` **Duplicate**, **Won't do** and **Cancel**, the
  focus on Duplicate and Esc for Cancel. A choice is the registered close verb through the bridge,
  `CloseItem <n> -Comment <words> -Reason NotPlanned` -- `NotPlanned` closes a GitHub issue as not planned
  -- with a comment written for a stranger, since GitHub shows it: `Closed in triage as a duplicate.` or
  `Closed in triage: not planned.`

**The keys**: `1`-`6` press a seat, `←` skips and `↓` opens Close. They are listened for while the Triage
page is mounted and nowhere else, and never while a field, a select, a dialog or an open question has the
focus, or while a write is on its way. A held key's repeats are ignored, so holding `3` routes one card,
not the next one too. Until the org read settles the seats are a small spinner labelled
`Reading the org chart…` and the digits do nothing
(Skip and Close still answer), so a key never changes meaning under you; a chart that reads with no seated
position says `The org chart in use has no seats to route to.`, and the pool alone takes `1`.

**The hold, and Undo.** A seat, a pool answer or a Close choice is **held** five seconds before it is
sent (`web/src/shared/useHeldSends.ts`, `HOLD_MS`), the way a mail client holds a message with an Undo:
`Route` and `CloseItem` have no reverse, so the take-back comes before anything is sent. The card leaves the
deck at once and the next comes up with the focus (the card is named `Issue #<n>: <title>` and takes the
focus by script). The header's pending pill (`web/src/shared/HoldLine.tsx`) counts down the newest held
card: `#217 → Design lead · p2 · Small fixes · sends in 4s` -- the severity and the release only when set
-- or `#217 → Builder pool, Opus · ...` or `#217 → Close as a duplicate · ...`, then `· 2 more held` after it when
several are. A screen reader hears it twice, from a polite live region: as it starts (`#217 to Design lead,
sends in 5 seconds. Undo with Command Z.`, Ctrl Z off a Mac) and as it ends (`Sent.`, or `Undone. #217 is
back on top.`), never every second. **Undo** is always drawn, enabled while something is held, its tooltip
`Undo the last card (⌘Z / Ctrl+Z)`; it, and ⌘Z or Ctrl+Z on this page (never in a field, whose undo is its
own), put the newest held card back on top of the deck with its stamps, and nothing is sent; several held
undo newest first. Once nothing is held Undo is disabled but focusable, and after a send its tooltip says
`#217 has gone to GitHub. Undo works only while a card is held.`; an undo pressed a moment too late -- the
card on its way, or sent within the last five seconds -- takes nothing back and is heard as `Too late: #217
has gone to GitHub.` **Leaving sends what is held**: moving to another page sends at once, and closing or
reloading the tab sends on `pagehide` with `keepalive`, so the request outlives the page -- and so does the
page going hidden (`visibilitychange`), because a tablet's browser can discard a background tab with no
`pagehide`; a card leaves the queue as its send starts, so the two events together send it once. Refresh
sends what is held first, and a card held or on its way is never dealt again. **A refused send** turns the
pill to the error form -- its icon and `#217 not sent: <the verb's sentence>` (its leading `Error:` left off)
in the danger colour, on a row of its own and wrapped at tablet width, with a Dismiss that hands the focus to Undo, or to the card when nothing else is held -- said once to a screen
reader, and the card comes back. Where it comes back depends on what the person is doing: with the pool's
or Close's question open, Split open, or a field focused, it goes second, under the card in front, and the
focus stays where it is, the pill naming it; otherwise it goes on top with the focus. A key pressed in the
moment a refused card lands on top (`LANDED_GRACE_MS`, about a reaction time) acts on the card that was in
front, the one the person saw: a seat key or `←` takes it, and `↓` and the pool's key, which ask about the
card in front, do nothing. A send refused after the page was left has no page to say it, so the shell says
it, above whatever page is open, in an error message with Dismiss (`web/src/shell/notices.tsx`). The stamps and the release are not held: each is one `Route` at once, as before, every target
disabled while it is on its way. A saved one says what was saved on the status line under the card, in the
words the sorted line uses -- `p2 saved.`, `Small fixes saved.` -- and not the verb's own line, which is
about routing and would say `Routed` when nobody was given the issue; a refused one shows the verb's sentence
under the card in an error message with Dismiss. Skip is never held, because it writes nothing; it says `#217 skipped.` on the status line under
the card, or for a sorted card names what was saved on it, the severity and the release, whichever were
chosen: `#377 sorted: p2 · Small fixes ✓`.

**Dragging.** The card itself can be dragged (`application/x-toolkit-issue`, so the Board's lanes never
take it and its targets never take a Board card; a drag that starts on a stamp, the release or the link is
not a drag of the card). Picked up, it lifts in place -- `rotate(-2.5deg) translateY(-10px) scale(1.02)`,
the deeper shadow, over 180 ms; the shadow alone under reduced motion -- and every target that can take it
is outlined 1.5px dashed in `zoneArmed`. The one under it turns 1.5px solid `zoneHot` on `zoneHotFill`
(`web/src/shared/DropTarget.tsx`'s behaviour, shared with the Board's lanes, which count enter against
leave so a child never flickers the highlight); a seat's disc goes to the paper and grows a little, and the
seat's hint is added as a third line in `onTint`, 12px on a 16px line, at most two lines with an ellipsis, so the box grows by
two lines at most. Every way a drag ends -- a drop on any
target, Esc, a drop outside, the card handed off by a key mid-drag, a refused send bringing it back --
leaves the card flat and every target at rest. **The hint says what the role takes on**, by one rule for
every seat and the pool: the role file's front-matter `description`, which the org read serves as the
position's `promptDescription` ([the response](../hub/org.md#the-response)); else the position's `defaultModel`
line, which the presets write as a sentence on a seat with no role (`runs the full test suites before a merge`);
else nothing -- no text is made up. A `defaultModel` line the seat's second line already says -- the line, or
its model's name, as whole words in it, case and spaces aside -- is not drawn, so nothing is said twice: the
pool's `sonnet` under `Sonnet by default` says nothing, a preset's `one per card, briefed by the lead` is said.
At rest the whole hint is the button's description (`aria-description`), for a keyboard and a screen reader. A
seat that cannot take a card -- vacant, a person's other than the owner's, or a position with no seat in the
Space -- shows its reason in a tooltip on hover and focus, and never draws the hint, because it takes no drop;
a screen reader hears its description as the reason and then the role's hint, from two nodes the page does not
draw that the button's `aria-describedby` names in that order (the tooltip itself is not wired to the button, so
neither sentence is read twice). A seat that cannot take a card stays grey and refuses the drop. A drop does
what a press does: a seat or a pool answer is held, the pool and Close open their question first, Skip
skips. The card let go of fades out in place over 200 ms. Dragging is never the only way: every target is
a button and every one has its key, which is the whole of triage from the keyboard or a touch screen.

When the visit has handed off every card the page says `The deck is empty.` with `Every card in the
deck is routed or closed.`, the header keeps the group line of the last card's group with its final counts
(`No milestone · 0 unrouted, 4 routed`), and the focus goes to Refresh, which deals the deck again from a fresh read -- from that
read's own answer, never the one the page already holds, with the page loading until it comes, and the focus
then on the card dealt, or on Refresh when none is; if the agent does not answer, the deck there was comes back
with `The agent did not answer. Nothing was read again.` Undo is still there beside it. A `Route` the verb wrote -- a seat, the pool, a stamp or a release -- is noted once it
is sent, in the page's memory only, for the Backlog list's line back from Triage ([the web UI](ado.md#the-web-ui)); nothing of it survives a reload, and a close is not noted. With no tracker the page says `Triage reads a GitHub Space` and the reason, and asks
nothing. `TriagePage.test.tsx` builds the read from `Tests/fixtures/rituals/triage.json` and asserts the
deck, the header's group line and the keys line, the card's face and stack, the stamps' pressed state,
every seat, the pool's and Close's exact argv from a click and from a key once the hold ends, Skip writing
nothing, Skip's and Close's words, the disabled seats and their reasons, the hold (nothing sent inside it,
Undo and ⌘Z or Ctrl+Z newest first, an undo too late said so, leaving sending what is held and `pagehide`
sending the `Route` with keepalive, Refresh sending it first, a refusal on the pill with the card back on top,
second while a question or a field is busy, a key in the moment it lands acting on the card that was seen,
one after the page was left said by the shell, and Dismiss handing the focus on), Refresh dealing from its own read and giving the deck back when that read
does not come, the drag (the lift, every zone lit, the zone under the card, the hint as a
third line, a vacant seat refusing, a drop held like a press, a drag from a stamp refused), where the focus
goes, Split opening the new-issue dialog with the card in front as its parent, no org chart and a failed org
read told apart, and the keys doing nothing in a field, in the dialog or off the page; the shared pieces
are held by their own tests (below); `RitualPage.test.tsx` holds the strip.

**Releases** is the third page, at `/solitaire-agile/releases`, and the strip reads **Standup | Triage |
Releases | Org**. The tab was named Milestones until it was renamed, and its old address, `/solitaire-agile/milestones`,
redirects to the new one so a bookmark still lands on it. It opens with the releases, one per page, each a
fieldset, on the release in progress ([its own section](#the-releases-tab-one-release-per-page)). Below them
it shows the Space's GitHub milestones, and says so: the panel's subtitle and every row read "GitHub
milestone". That is [a section too](#milestones-the-tab-and-the-award): one row per GitHub milestone with its
bar, and the award dialog -- the one place the module throws confetti.

**Org** is the last page, at `/solitaire-agile/org`, and the strip reads **Standup | Triage | Releases |
Org**. It is a chunk of its own, fetched when the tab is first opened, and like its siblings it is there only
where Team Agile is on. It reads `GET /api/ritual/org` (`rituals.orgRoute`; [the response](../hub/org.md#the-response))
and draws the tree it is given, in the refined cast: one office a position, a row a level from the owner down,
each position centred over the ones that report to it, joined by lines. The office walls are coloured by level,
the cast-skin mock's five colours (owner, the VPs, the PM, the leads, the builders; a deeper level takes the
builders'). Each office reads, top to bottom: its **sign**, the office's title -- the one seat's own `roleTitle`
where it has one (`Alpha lead`), else the position's title; a room of seats or a pool, the position's -- with **View**
beside it where the position has a role; the **card**, a bust in the office's door, a picture and never a link; and
the **plate** under it, who sits there -- the model by the model map's `name` (`Opus 5.5`), which the agent looks up
and serves as the seat's `modelName`, never parsed from the id and an id with no row shown as written -- with the
Space the seat serves under it when the file says (in a room of seats, a seat's own `roleTitle` first). The sign
and the plate keep their heights on every view, and every plate one least width, so nothing moves when a seat is
staffed or emptied; a long title clamps with an ellipsis, the whole of it in the tooltip, before View would wrap.
The seat's session is on hover, in the plate's tooltip (`POSITION · model, space. Session: lead-session`), never in its text.
No machine is ever drawn: the file's retired `machines`, `machine` and `active` are not served. The heading is the
tree's title (an older file's `name`). A position with several seats, the team
lead's, is a row of cards in one office; a position with no seats is a pool, one wider card with a few faces,
`pool` on its plate and its default-model line; the owner's seat is a person, its plate the name, with no model. A
staffed seat is in colour; a vacant one's plate reads `vacant` and it has an empty desk in its door
(`stage/EmptyDesk.tsx`, the desk the standup's room drew before it took the refined cast)
-- the chair pushed back, the desk and a steaming mug, on the level's wall dimmed -- the size of a staffed card,
its mug picked from the seat's id so the same seat always has the same one. **View** -- a small subtle Fluent
`Button`, a link, named `View the <role> role` by the prompt's title (`promptTitle`) -- opens the prompt in the
Studio's reading room (`promptPath(promptRef)`), on every office with a role, previews included; the owner, the
pool and a prompt the room does not list have none. Nothing else on the chart is a link. The faces are the web's choice, never the file's:
`orgChart.ts` maps a position's id to its faces, as the mock staffs it, and a position it does not name takes
its level's. With no `org.json` the page says `No org chart yet` and the agent's sentence; a file that fails its
checks (409) is said plainly too, `The org chart could not be read` and its sentence; a tree the file does not have (422, `unknown-tree`) is said plainly in
the page's own words, `That org chart is not in the file` and `The chart asked for is not one of the trees in the
hub's org.json. Nothing was drawn.`, decided by the kind and never the agent's sentence, which is the
terminal's (the page asks for a saved tree by the id the route listed, so it meets this only if the file changes under it); no answer is `Could not read the org chart`, the one state drawn as an error: the error tone is kept for the agent being away or failing, and a thing to know about the file is not one. The page draws no
merge yet; its writes are `Staff`'s, below. `OrgPage.test.tsx` and `orgChart.test.ts` draw the shared
table's charts (`Tests/fixtures/org/charts/`).

Two dropdowns at the right of the panel's header, each with its visible label (**View** and **Active**, 1rem apart),
keep looking at an org apart from which org is in use, the way a repository's branch switcher sits beside its
default branch:

- **View** picks the org shown. It lists the hub's **saved orgs** first -- every tree of `org.json`, from the
  route's `trees` ([the response](../hub/org.md#the-response)) -- each with its **state** beside its title in muted
  text, the secondary text a Fluent option carries: **Active**, **Draft** (saved, never in use) or **Inactive** (in
  use before; [an org's state](../hub/org.md#an-orgs-state)) -- then the **org presets** (`GET
  /api/ritual/org/presets`; [Org presets](../hub/org.md#org-presets)) as previews: **Executive Suite (S)**,
  **Branch Office (M)** and **Corporate Headquarters (L)**, each named by its title without a leading "The", and
  its size. A saved org other than the active one is read by `GET /api/ritual/org?tree=<id>`. With no org saved
  yet, View opens on the **Executive Suite (Small)**, the simplest; with one, on the active org. A file that does
  not read opens on **Your org**, with the sentence that says why, and still offers the presets.
  The choice is kept in the page's address as `?view=org:<tree-id>` or `?view=preset:<id>`, so Back from a role
  prompt, a reload and a link all open on the same view. A choice replaces the current history entry instead of
  adding one, so Back still leaves the page in one step. An address naming a tree or a preset that does not exist,
  or any other value, opens on the default view, with no error. `OrgPage.test.tsx`, "the view is kept in the
  address", holds it.
- **Active**, beside it, appears only once there is a saved org to choose. It lists the saved orgs only, never a
  preset, and has no None. Picking one runs `Staff -Activate <tree-id>` through the bridge (`POST /api/cmd/Staff`),
  with no confirmation, since one pick undoes it; the page then reads the file again and shows that org.

The panel's heading is the org shown: its title (`Org chart` while there is no chart), with its size beside it as a
badge in words (`Small`, `Medium`, `Large`, from the file's `S`, `M`, `L` by one mapping), the one badge the page
draws -- the heading in the panel headings' own `Subtitle2`. When the org shown is not the active one, **one line
under the heading** says so, and nothing else marks it: `A draft. Your active org is <title>.` on a saved draft,
`Inactive. Your active org is <title>.` on a saved org that was in use before, `A preview. Your active org is <title>.` on a preset, and `A preview. Nothing is saved yet.` on a preset when the hub
has no org. Under it is the org's description, where it has one, in Fluent's `Body2` (16px, the step at 1rem), its
lines kept near 78 characters; then its chart, in the same offices and art, its open seats as empty desks. With no
preset served there is no dropdown and the page is the hub's chart alone, as before.

**Use this org**, beside the line on a preset, opens the steps (`UseOrgDialog.tsx`): a Fluent `Dialog` with three
questions, each already answered with its default, so any can be skipped, none comes before another, and Cancel
leaves with nothing written -- who you are (the owner's name, `You`), the VP of engineering's model and the VP of product's,
each offering Opus, Fable and Sonnet in that order, Sonnet marked `not recommended`, with Opus chosen for the VP of
engineering and Fable for the VP of product. The choices and
defaults are `consts.json` `org.steps`, which `Staff -Preset` fills with too. A dialog and not a wizard because every
question is in view at once: there is no order to follow and no step to be held at. **Save** is the page's one
write of a tree: `Staff -Preset <S|M|L> -Owner ... -VpEngineering ... -VpProduct ...` through the bridge. It saves a
**draft**, and the dialog says so ("your active org stays ..."); the hub's first org is the only one, so it is the
one in use, and the dialog says that instead. The page then reads the file again and shows the saved org. A write
the verb refuses (`status: error`) is shown as the verb's own sentence, plainly -- in the dialog for a save, under
the heading for Active; the agent away is the one error. The page itself has no route that writes: every write is
`Staff`'s. `Staff` takes no lock, so the page runs one write at a time: while a save or an Active pick is in
flight, **Use this org**, the dialog's **Save** and **Active** are all disabled, and the dialog's Cancel, Close and
Escape wait for its save to finish, so Cancel never leaves a save half-asked. A saved org other than the active one
is read by its own `?tree=` read, a draft or an inactive org alike: while it loads the page says so, and a read that
fails says why in the page's own words. The line under the heading sits in a polite live region, and each refusal in
a status region, both always mounted, so a change is announced.

**The seat dialog.** On a saved org -- active, a draft or inactive, never a preview -- each seat's plate carries
a small subtle button beside who sits there: **Assign** on a vacant seat (`vacant · Assign`), **Change** on a
staffed one (`Opus 5.5 · Change`), named for the seat (`Assign VP of engineering`, `Change VP of engineering, Opus
5.5`, `Change Owner, Sam`). It opens the seat dialog (`SeatDialog.tsx`), a Fluent `Dialog` that asks the fewest
questions, each already answered: the **model**, radios each named for its family's current model by the
route's `familyNames` (`Opus 5.5`, `Fable 5.2`; the page types no version) -- a VP's three, `consts.json`
`org.steps`' families, those outside the position's `recommend` marked `(not recommended)`, so `Sonnet 5.5 (not
recommended)`; any other seat every family the route serves (`families`) -- starting on the seat's own
(`modelFamily`), or on a vacant seat on its position's default: the `defaultModel` line where the file states one,
else its role's (`org.steps` for the VPs, `org.roleDefaults` for the rest, by `org.roles`), else none. A seat
holding a model that is not its family's current one -- an older id, another provider's, one the map does not
know -- has it first as a choice of its own, by the map's name for it (`Opus 5`) or as written, chosen; kept, Save
sends no `-Model`, and picking its family's current model is a change that does. Then the **session name**; on a
team lead's seat (`org.roles.teamLead`) a **Space**, a dropdown of the Spaces `/env` lists, `None` first; and
**Use a different title**, a small link-style button (`aria-expanded`, `aria-controls`) that opens the **role
title**'s field in place, filled with the position's title and taking the focus -- open from the start where the
position's title already differs from its role's (`promptTitle`). The title is sent only where it differs from
the position's. Where a position has several seats, the open field says that its role name and title change for
all of them. The owner's seat asks for the **name**. A seat that takes a portrait -- the one rule is `consts.json`
`org.portraitSeats` ([A seat's portrait](../hub/org.md#a-seats-portrait)), today every seat -- also
shows its **portrait**: a 32px preview of the face it draws in a row directly under the dialog's title (an image named `<seat>'s portrait`; the title heading stays the dialog's whole accessible name), and a quiet **Change portrait** link after it, the same link style as **Use a different title**. The link opens the picker as **a second dialog** over this one, which stays open beneath it, titled `Choose a portrait for <seat>`, with **Cancel** and a primary **Use this portrait**. Choosing in it writes nothing: confirming closes the picker, returns the focus to the link and updates the preview at once, the portrait travels with the seat dialog's own **Save**, and cancelling the seat dialog discards it. The owner's dialog has no inline picker; it uses the same link and picker. The picker is one roving radio group named `Portrait` for a screen reader: one tab stop, on the chosen tile (the dialog's focus lands there), the arrow keys move the choice, and Space or Enter chooses, with no visible label (the grid speaks
for itself), drawn as a grid of uniform picture tiles with one gap between rows and columns and a little room on every side -- 0.5rem on the left, a few pixels kept free on the right, and Fluent's
`spacingVerticalS` above the first row and below the last, where the dialog's scrolling content would otherwise cut it -- so
a tile's outline, and a taken tile's lock, are never clipped at the dialog's edge (`PortraitPicker.tsx`, one component that takes the seat it edits -- its address, its
portrait, its own default face -- and nothing that is the owner's). A tile carries no caption: its name is in a Fluent
`Tooltip`, shown on hover and on keyboard focus, and is the radio's accessible name. **Default** comes first, drawn as
the face the seat draws with no portrait; then the cast's people, `org.portraits` in its order; then, last, the
candidate characters of `org.portraitCandidates` while it lists any (Robot, Alien and Kubernetes wizard as this is
written). The radios are the browser's own, hidden behind their tiles, so the arrow keys move the choice and Tab enters
and leaves the group as one stop. Hover, the chosen tile and keyboard focus share one outline -- the brand stroke, 2px,
off the tile by 2px -- and the chosen tile keeps it at rest, so the choice is a shape and not a colour alone, and the
native checked state carries it for a screen reader. A portrait another seat reserves -- its chosen portrait, or an executive seat's default face, staffed or vacant,
the route's `reserves`, read and never worked out again ([A seat's portrait](../hub/org.md#a-seats-portrait)) -- is
**locked**: its picture faded and a small lock over its top corner, drawn plainly with no error tone. Its
radio is `aria-disabled` rather than disabled, so the pointer and the arrow keys still reach it and its tooltip, while
choosing it changes nothing; its tooltip reads `In use by VP of product`, on hover and on keyboard focus, drawn below the tile so it never covers the dialog's title; its accessible name is the portrait's alone (`Designer`) and the same words are its description, so a screen reader says the name, the radio, that it is unavailable, then `In use by VP of product`. An executive seat's **Default** tile draws its executive face, so it is locked the same way while another seat has chosen that face, and Staff refuses `-Portrait ''` there for the same reason. The portrait the seat already stores is never locked against it. While a save is in flight the link is disabled, as the rest of the form is. Choosing another sends `-Portrait <id>`, and Default `-Portrait ''`, in the same one Save. The chosen
portrait is drawn on the seat's card; the name and the title are as they were. **Save** sends only what differs from the file --
`Staff -Seat <position>.<seat> -Tree <id> ... -IfMatch <etag>` through the bridge, the tree the page shows and the
route's `etag` -- and a Save that changes nothing closes with nothing written. A value that starts with a dash
travels joined to its name (`-Person:-Sam`), so the binder never reads it as a switch -- the seat's address too
(`-Seat:-p.s`), since a hand-written file may start an id with a dash. On a seat that is not the owner's and has a
model or a session to take away -- a vacant seat that still names a session among them -- the row of **Use a
different title** also holds **Vacate this seat**, the same quiet link-style button at its right. It asks before it
writes, in its own place on that row: `Vacate PM?` with two small buttons, **Vacate** (named `Vacate PM`) and
**Keep** (named `Keep PM staffed`), which takes the focus. Keep, or Escape, puts the link back with the focus on it,
and whatever was typed in the dialog stays. Vacate runs `Staff -Seat <position>.<seat> -Tree <id> -Vacate -IfMatch
<etag>`, the same one write with the same conflict, refusal and away handling: while it is in flight that button
reads `Vacating...`, Save keeps its word, and nothing closes. It takes the seat's model and session away and nothing
else, and the focus lands on the seat's button, Assign now. It is drawn in the neutral ink, never the danger
colour: emptying a seat is a choice. It is not drawn on the owner's seat, or on a seat a person holds alone. When
the file changed since
the page read it, the verb refuses (`org.changedSince`), and the dialog says `The org changed since you opened it.
Reload to see it.`, plainly, with a **Reload** button that reads the org again and closes the dialog; any other
refusal is the verb's sentence, plainly; the agent away is the one error. It is one of the page's Staff writes, so
it waits on the same flag: while a write is in flight, Assign and Change are disabled, and the dialog's Save,
Vacate this seat, Cancel, Close and Escape wait. `OrgPage.test.tsx`, "the seat dialog", holds it; `npm run smoke:org` Assigns a seat
in a browser and reads `org.json` back, and runs axe over the saved org and the dialog.

**Zoom.** In the panel's header, just left of the View dropdown and 1rem from it, a small
Fluent `Toolbar` of real buttons, **Zoom out**, **Zoom in** and **Fit to width**, with the percentage beside them in
a polite live region (`Zoom 75%`), the way a map's zoom control and a design tool's percentage sit over their
canvas. Zoom scales only the chart's own layer, a CSS `transform: scale()` on its inner box from its top left; the
box's scroll area is the scaled size, so the box pans on both axes and the page never scrolls sideways. The box is
at most 70% of the window's height, so the header, the org's line and the controls stay in view over a pan. The
chart opens at the scale that fits its box's width, capped at 100% -- a tree that fits looks exactly as it did, and
a Large tree opens whole -- and keeps fitting as the window resizes until you zoom by hand; **Fit to width** goes
back to that. The buttons step by 10% between 25% and 200% (a fitted 73% steps to 80% or 70%), each disabled at
its end. The controls are always there, the same on every tree. There are no zoom keys: Ctrl and Cmd with + and -
stay the browser's. The rules are `orgZoom.ts`, pure, held by `orgZoom.test.ts`; `OrgPage.test.tsx`, "the zoom",
draws them.

### The page

The Team Agile page opens on **the Agenda**: the standup's two questions -- what moved, and what is
waiting on you -- as tiles you can act on. Under the tab strip, one sentence says what it is:

> Here you can see the work items you can in fact kick off now, with the Work it now button.

Beside it, a **Cards | List** toggle, remembered per browser (`usePersistedValue`, key
`p20.solitaireAgile.agendaView`), cards the default. Under the sentence, when the chair has one, comes
[the suggestion](#the-suggestion-one-next-move-derived)'s row -- the same row the text tabs draw, the
line verbatim, its action and its dismiss. It is the Agenda's first line, above the lanes, and it is
where a pick that no lane carries is named: an unrouted issue, with its `route it?` and **Open Triage**.
The brief's other lines (they say "closed yesterday") stay on the text tabs. Under it, two lanes:

- **Since `<day>`** -- the standup's own window, its first day the long way (`Since Friday 23
  October`, from the response's `since`): what moved in it, the issues closed and the cards archived, as
  the board draws Done. Its tiles carry **no action**.
- **Waiting on you** (`rituals.text.queueHeading`, the brief's own phrase): a card in `current/` that is
  Active (nothing started) or in Code Review, and an open issue that is routed -- someone has it, by the
  [who](#who-takes-it) rule, and it is not someone else's -- or on the walk. The
  [suggestion's](#the-suggestion-one-next-move-derived) order, so the top tile is the pick when the pick
  can be started; an unrouted pick is not on the lanes -- the suggestion row above them names it --
  and the top tile is then the first candidate that can be started. Then what that rule sets aside as
  waiting or in flight. Each tile carries **one** button: **Work it now**, which opens the same
  hand-off box `StartWork` builds ([StartWork](#startwork-the-hand-off-block)), or, on a tile waiting on a
  review or a merge (Code Review, or the walk), **Review it** -- the card's page, or the issue on the
  tracker when there is no card.

**Readiness is not a flag.** A card is on the Agenda because it is in `current/` -- pulled from
`backlog/` by `Move -To Active` or by its first commit -- or because its issue is routed on the tracker.
A `backlog/` card never appears. A card **In Progress** is in somebody's hands, not waiting, and is not
on the Agenda at all: the board is where its lane means something.

**A tile looks like a board card and is the Agenda's own.** It borrows the board's pieces --
`BoardCover` (`web/src/modules/ado/CardCover.tsx`), and `CardName` and `CardProgress`
(`web/src/modules/ado/CardFace.tsx`), the same pieces the board's tile now draws with -- but not the
board's tile, which carries the lane drag and the action menu. An issue with no card is the same tile with
no cover and no progress, so cards and issues stand side by side from one renderer. Each tile is the
cover, the title (a card's opens its page), the ref (`#<n>` opens the issue popover; a card's id its own
surface), the progress, the one button or none, and **one line of fact with a long date** -- no lane
badge, and no relative day: no "yesterday", no "today".

| The tile | Its fact line | Dated from |
| --- | --- | --- |
| an issue that closed in the window | `Closed Saturday 24 October` | its `closedAt`, in the standup's own offset |
| a card archived in the window | `Archived Saturday 24 October` | its `**Closed:**` day |
| a card in Code Review (or an issue whose card is) | `In review since Thursday 22 October` | the card's `**Review:**` day; with none (a `PR URL:` line alone), `In review` |
| an Active card (or an issue whose card is) | `Active since Friday 23 October` | the card's `**Created:**` day |
| an open issue with no card | `Open since Tuesday 20 October` | its `createdAt` |

**The list** is the same two groups as compact rows -- the ref, the title, the fact line and the same
one button -- for those who like it.

**The agent derives it; the page draws it.** `agenda` in the response is `moved` and `waiting`, each a
list of tiles: `ref`, `number`, `id`, `kind` (`issue` or `card`), `title`, `url`, `path`, `file` (the
card's filename while it is in `current/`, what the card page opens; `""` otherwise), `lane` (`consts.json`
`status`, `""` for an issue with no card), `day` (`yyyy-MM-dd`, `""` when the record has none), `review`,
`cover`, `checked`, `total` and `progress` -- `agent/solitaire/agenda.py`, over the same read the text is
rendered from, no second `gh` call and no second folder walk. It is the agent's alone, like `spoken`:
the CLI's `Standup` prints text, and `Standup -AsJson` has no such key. The page re-derives no lane; it
words the fact (`web/src/modules/solitaireAgile/agenda.ts`). With the tracker not answering, both lanes
are empty and say so (`Nothing moved.`, `Nothing is waiting on you.`).

### The played view

**Play** opens `/deck/ritual/standup` from any of the page's tabs, the Agenda's included: the same standup, read from the same route (RTK's cache, so
nothing is fetched twice), played on **the stage** -- the Wasteland's Remote Standup, its nine tiles in
their composition, every time (D-TA17). The route is this module's,
chromeless like any deck, and it plays **with `features.deck` off**: the page, the stage and the deck
engine are one lazy chunk fetched when Play is pressed.

- **The atoms, by copy.** `stage/cast.tsx` carries the Remote Standup's `ZoomTile`, the two
  bubbles (below), the nine webcam scenes and the keyframes from a private repository, the way the trailer came over
  -- with no dependency on that repo, and without the cast's bios, dossiers and lines: every word a tile
  says is the Ritual Engine's. **The drawings are the refined cast's.** Each of the nine people is the bust
  `shared/refinedFaces.tsx` draws for the same id, the one the Org page and the landing page draw, so the
  team lead is one drawing on every tab. The props in a window -- the desk and its mugs, the terminal, the
  monitors, the flask, the treadmill and its console, the raised hand, the beanbag -- are drawn by the same
  rules (`stage/refined.tsx`): soft shapes, no outlines, one shade on the right side, light from the top left
  and one soft drop shadow, on the window's tint lit the same way. A bust stands in the box the stage has
  always given one (`Bust`), so each head is where `HEADS` says it is and the bubble's placement is unchanged;
  a readout that is text (the desk motor's, the terminal, the roadmap's) sits clear of the face. Under `prefers-reduced-motion: reduce` the stage is still: no tile pops,
  no steam rises, the speech bubble is simply there, and the thought cloud does not float.
- **Bubbles** (`stage/cast.tsx`, `stage/geometry.ts`). Two surfaces on one white ground. The **speech
  bubble** is open for the speaking tile, its tail at the speaker's FACE -- the head position each scene
  has (`HEADS` in `stage/geometry.ts`, marked in the tile as `tile-<seat>-face`; an empty desk has none).
  It is placed by the stage's own rule, not by the popover engine, because the rule is about what it must
  keep off: a bubble may lie over another window's background or props, but **never over any face** --
  another member's, the chair's or its own speaker's -- **nor any plate** (the name at every window's
  bottom left), nor its own window's `...` button. The stage measures the grid of windows (the title
  row is not part of it), every face (`faceBox`, the head and the top of the shoulders around its anchor)
  and every plate, and `placeBubble` tries the sides in order -- above the face, then beside it (after,
  before), then below -- sliding along each to clear the keep-out areas, inside the grid with an 8px
  margin (`BUBBLE_MARGIN`); when no side is clean it takes the side with the least overlap. The tail sits on the edge that faces the
  speaker, at the head. The bubble is laid out unseen until it is placed, and placed again when the
  stage changes size. The played stage is drawn for desktop browsers: from 576px wide up it is laid
  out at its own size, never scaled, and the bubble placement is not held at phone width, where the deck
  engine shrinks the whole stage with a transform. `stage/geometry.test.ts` holds the rule as a table over the nine windows and a
  short and a long turn at the stage's usual size: every row clean. The bubble is small: as wide as its
  lines need, up to 260px and never wider than its window (`SPEECH_MAX_WIDTH`), its text 0.6rem, and it
  shows a turn's **first four lines**, the last ending in an ellipsis (`SPEECH_MAX_LINES`), no scrollbar.
  The voice (the slide's Say lines) says the whole turn.
  The **copy panel** beside the stage (the deck engine's right-hand column, what the stage leaves) does not repeat them: it is the
  speaker's character -- the title, the persona and the motto, the Wasteland's own words carried in
  `CAST` -- and, on a worker's slide, the worker's label, the one real noun. The motto is who the
  character is, never a status, so nothing on the slide claims work the tracker did not say.
  The **thought bubble** is unchanged: the same surface as a cloud with the dotted trail, opened by the
  tile's `...` button (a real button, so click, Enter and Space), closed by Escape and by the deck
  advancing (a thought is keyed by its slide, though its window is not). It lists the detail behind the sentence -- each
  slot with its items, each `#n` an issue popover -- on a member with work and on the chair with a
  queue; an idle member and an empty desk have none. A card's id there opens the same surface but goes
  nowhere, so it is not drawn as a link: it is the size and colour of the words beside it, underlined
  dotted at rest and solid on hover, and keyboard focus draws Fluent's own underline -- the same on an
  Agenda tile or row (`IssuePopover.tsx`). Both bubbles are white paper on a stage drawn
  under a dark theme, so a bubble sets the link and brand foreground tokens for its own contents from
  Fluent's light theme (`BUBBLE_LINK_TOKENS`, `stage/cast.tsx`): an issue number in a thought is the
  light theme's dark blue at rest, on hover and pressed, each at 4.5:1 or more on the white. It sets the
  two focus strokes from the same theme (`BUBBLE_FOCUS_TOKENS`), so a link reached by the keyboard is
  underlined in the light theme's dark focus colour rather than the dark theme's white; Fluent's focus
  style itself is unchanged. The
  popover an issue number opens is not inside the bubble and keeps the deck player's theme, whose links
  read at 4.5:1 on the popover in every state ([the deck module](deck.md)). The speech
  bubble's place keeps off its own window's button.
  The voice reads the slide's notes, never either bubble, so narration and duration are unchanged.
- **The room stays mounted for the round.** Every slide carries one `contentKey` (the deck engine's opt-in,
  `docs/modules/deck.md`, "Audiobook decks"), so the engine keeps the stage from slide to slide, and the
  windows are keyed by cast id alone. A window is one DOM node for the whole round: it plays its entrance
  (`rs-pop`) once, when the room first loads, and its steam, bob and smoke are never restarted. When the
  speaker changes, only the windows of whoever stops and starts change -- the frame, the called mark, the
  bubble. A speech bubble and a thought are keyed by their slide, so each bubble arrives with its own
  entrance (`rs-bubble`) even when one window speaks on two slides running, and is measured and placed for
  that slide alone.
- **Who is talking** (`stage/cast.tsx` `ZoomTile`, `stage/standupDeck.tsx` `Tile`). A tile has one of
  four looks, and **every window is in full colour** on every slide: nothing on the stage is black and white
  and nothing is dimmed, so a look is a frame, a mark or a dot, never a filter. One tile is framed, ever.
  **Speaking** -- its bubble is open (`data-speaking="true"`,
  `data-look="speaking"`): a 3px outline in the active theme's brand primary (`outlineOffset: -3px`, so
  the grid does not move; its own `stage-frame` element over the tile, because an outline on the tile itself is
  painted under the picture), and the green name-dot. **Called** -- on a call slide, the member the chair
  has just named (`data-look="called"`): its green dot, and the **called mark** -- a 3px
  dashed ring in the speaker's green, inset 7px from the window's edge (`stage-called-mark`) -- but no
  frame and no bubble. The mark is what tells the called window apart, on any tint; the slide has one
  window framed and one marked, and you see who is about to
  answer. **Named** -- a face
  that is there and not speaking: the chair and every other present member (`data-look="named"`): its green
  dot, the signal light, and neither frame nor mark. **An empty desk** -- a grey
  dot, never lit (`data-look="ghost"`, the look's name from when it was dimmed): the drink on the desk is
  what says nobody is there. The frame's colour is the stage's own green, `pf.green` -- the colour of the register badge at the top right and of the speaker's name-dot -- handed to the tiles as the CSS variable `--sa-speaker`. It is never a theme's brand token: the room is the engine's default dark whatever the app wears, and the frame is the same on every theme. There is no pulse, so reduced motion has none to
  still.
- **The room** (`stage/seats.ts`). Nine windows, always (`ROOM_WINDOWS`; `MEMBER_SEATS` is the room less
  the chair's window). The windows, their plates, the chair's window, the windows three labels keep and
  the engineer's are the shared room, `consts.json` `rituals.room`, which the stage reads and never
  types: the terminal's `Standup` and the agent seat the same room from it
  ([the team size](#the-team-size-who-is-in-the-room)). The chair keeps its own window, `CHAIR · PM`. The
  other eight are the member windows, in grid order -- `DEV-HERO`, `OPS-DEV`, `MINIMALIST`, `NEW HIRE`,
  `AI VIBEMANCER`, `ULTRAWIDE OVERLORD`, `QA ALCHEMIST`, `DESIGNER`. The stage seats **the round** the
  response carries (`work.workers`): the engineer first, the labelled workers with work, the labelled
  workers with nothing routed, then the invented cast members that fill the seats the size still counts,
  and they speak in that order whichever window each sits in. A member is plated `PERSONA (label)`, or by
  the worker's own `plate` when the response gives one (a member a card names whose family keeps no window:
  `GROK`); an
  invented cast member sits in the window its cast id names and wears its persona alone, `OPS-DEV`. A
  window is a member's own when its label keeps it (`KEPT_WINDOWS`: `fable` sits in `DEV-HERO`'s window,
  `opus` in `AI VIBEMANCER`'s, `sonnet` in `MINIMALIST`'s) or is itself a cast id, so a persona and its
  tagline never change with who else is in the room. The engineer -- the member the Space's own slug
  names, where cards fill the standup -- takes the engineer's window when no member owns it. Every other
  seated member takes the free windows in grid order, the engineer first and then the labels in the
  response's order. A window whose owner is in the response but out today stays empty, so no other face
  takes it and nobody moves when that member is back; only when the free windows run out does a member
  take such a window, so nobody seated is ever dropped. A kept window whose label the Space does not have
  is an ordinary window. No window is a role, and a face does not change window because its work changed.
  A response with no work grain, or whose round does not account for exactly its present workers (an
  agent that predates the room), is seated by its record: the workers it marks `present` -- every worker
  from an agent that predates `present` -- in its order, capped at the room. **Every other window is an empty desk** (`stage/RefinedDesk.tsx`): a
  flat-backed chair pushed back, a shut laptop and a steaming drink on that window's tint, in full colour --
  the room's light is off, which is a wash in the drawing and no filter -- plated `EMPTY DESK`, never lit,
  never a bubble, never a slide. The drinks are the eight the stage has always had (`stage/EmptyDesk.tsx`
  `MUG_LOOKS`: classic, tall, enamel, straw, espresso, stripes, heart, teabag), and the steam moves as it
  always has. The desks in one room each get a different mug, dealt by
  `dealMugLooks(day, desks)` in window order, `day` the standup's day of the year (1-based, from `asOf`'s
  own date, as the fill counts it), so the same day always deals the same mugs. An absent worker is silent
  and unseen: no window, no line, no name. The web never reads the team-size setting: a Space sized three
  draws two speakers and six desks because the response's round has two. Grid order, top row first:
  `DEV-HERO`, `OPS-DEV`, `MINIMALIST`; `NEW HIRE`, `AI VIBEMANCER`, `ULTRAWIDE OVERLORD`; `QA ALCHEMIST`,
  the chair, `DESIGNER`.
- **The script** (`stage/standupDeck.tsx`). The round of the room, in this order: the **board** (the
  plate is the standup's first line; the chair reads what is waiting on you, or -- the tracker's alarm --
  the tracker's reason; no other window lights for it), the **chair** opening with its phrasebook line,
  then for each present member in seat order **the call** -- the chair says the member's name and a full
  stop (`Fable.`, from the worker's name), the member's window named, listening -- and **the turn** -- the
  member's window lit and speaking --, then **the chair's own status**, last, and the chair's phrasebook
  **close**. The call is a slide of its own because a slide has one speaker: the chair speaks it, and the
  member answers on the next. Every slide carries the ritual's plate and **`REGISTER · REAL`** (D-TA13).
  The plate, and the deck's title, are the text's first line as the Standup tab's header writes it,
  `Standup — <date>` (`standupTitle`, through `pageTitle`).
  The deck plays at the **work grain**, spoken as prose: a bubble is one line a SENTENCE, and the voice
  one `Say` line a sentence -- `Good morning.`, `Yesterday I closed two in Team Agile (#<n>, #<n>).`,
  `No blockers.`, `That's it for me.` -- read as written from the response's `work.queueProse`, each work
  row's `prose`, the member's turn in the frame the text says it in, and `work.chairProse`, the chair's
  own turn -- or, for a worker the model dressed, that worker's `spoken` sentences: the stage reads
  `spoken` when present and `work` otherwise ([the agentic layer](#the-agentic-layer)) -- so the
  engine's narration and its length estimate work as for any deck; an empty slot says nothing, an empty
  queue is `Nothing is waiting on you.` **A member with nothing gives status too** (D-TA11, as it now
  reads: the mug is a window with nobody in it, and an idle member keeps their face): its turn is its two
  made-up items, yesterday then today, in the same frame, so the stage says what `Standup -Grain work`
  prints. The chair's status from an agent that predates `work.chairProse` is the board again, as the
  stage closed before; with the tracker down its turn is empty, as the text prints none, and the chair
  has the board, the open and the close. An idle member from an agent whose `prose` has no turn for it
  says its made-up items as they came (the pair, or the one sentence of an agent older still), and a
  response without `work` plays one `Say` line a slot, item by item. **No face is silent**: every window
  that draws a face has a slide where it speaks. The narrator reads a slide's title before its lines, so
  a call and a turn carry no title: the call is heard as the chair saying `Fable.` and nothing else, and
  the turn after it begins `Good morning.` -- the name is said once. Slide ids are
  `standup-<date>-<part>` -- `queue`, `chair-open`, `call-<label>`, `<label>`, `chair-status`,
  `chair-close` -- and survive a rebuild.
- **Audiobook mode, at any width.** The deck sets the engine's `audiobook` hint (docs/modules/deck.md,
  "Audiobook decks") and its host opens it in Audiobook mode, narrating, on the viewer's bar, with
  **previous and next either side of the play ring**, so a tile can be skipped without leaving the
  mode; the gear's **Voice** sheet turns it to Paging and back, for as long as the room is open.
- **The voice.** No clip can exist for a sentence the tracker wrote this morning, so the browser's
  `speechSynthesis` reads each slide's title and `Say` lines (D-TA7's fallback, V1's only voice). With no
  voice -- no speech API, or one that offers no voices -- the player opens saying **No audio** where the
  sound sits (its tooltip and accessible name: "Audio is not configured"), from the first slide, and the
  standup still runs: each slide lives for its estimated read
  time and moves on. While the browser's voice list is still loading, a slide waits up to 1.5 seconds
  (`VOICES_WAIT_MS`) before it starts, rather than speaking on a guess. A voice that fails on a slide is not that: the bar says **Didn't play** with **Try
  again**, and the slide waits on the press (docs/modules/deck.md, "When the deck cannot be heard").
- **Mute**. The viewer's bar's sound button (at any width, at the bar's right end) -- and the
  **Voice** sheet's Narration switch, which is the same setting,
  `aria-pressed` when muted, tooltip "Mute narration" / "Unmute narration". Muted, `speechSynthesis` is
  handed nothing -- not even `cancel()` -- and no clip is requested; the bubbles are unchanged and each
  slide keeps the clock it has with no speech API (read time plus the dwell), so the deck still
  advances. The choice is remembered per browser (`localStorage` key `toolkit-narration-muted`,
  `NARRATION_MUTED_STORAGE_KEY`; `"1"` muted) and read before the first slide, so a muted player never
  speaks on open; a browser that refuses storage plays unmuted and mutes for the session. The default is
  unmuted. The standup never calls `/narrate` (no clip resolves for it), so there is no neural voice to
  fetch lazily: muting spares only the browser's voice.

### The chair's reading

`Standup -Brief` prints a few lines and nothing else, and the agent's response carries the same
string as `brief`; the page shows it above the prose as small lines, and Copy still copies `text`
only. Those lines are in the UI's proportional font, so the page writes an em dash for each spaced
`--` in them (`standupText.ts`, `proseLine`), as the header does; the monospace body and Copy keep
the text as it came. No model: every sentence is a count or a derived fact, the fixed words are `consts.json`
`rituals.text` (the `brief*` keys), and `Format-P20StandupBrief` / `render_brief` are held to the
goldens `standup-<case>.brief.txt` (an `expected.brief` entry per case, in both fixtures).

```text
Since Thursday 1 October 2026: 2 closed, 2 in progress.
Waiting on you: 2 walks, all on the PC.
Fable: 1 closed yesterday, 1 open, none in flight, 1 blocker.
Opus: 1 closed yesterday, 1 open, none in flight, no blockers.
Sonnet: nothing today.
In flight is not yet known: every routed issue reads as open.
Next: the walks -- 2 on the PC.
```

**The counts line opens it**: the window's first day and what moved in it, in total
([what moved](#what-moved-and-the-window)) -- `Since <day>: <n> closed, <n> started, <n> in progress, <n>
commits.`, a part said only when it is not zero, `nothing moved` when all are. Then one line per queue kind
that has items ("Nothing is waiting on you." when none); one line per worker
(open is today plus blockers; an empty worker is "nothing today"; a worker whose open items began in the
window adds `<n> started`, and one whose cards thread commits adds `<n> commits` -- the per-worker
counts; under a wider window a worker's closes are `<n> closed`, not "closed yesterday"); then one line about
what the brief could not read, chosen by the tracker, never by who is in the room (it takes "no worker labels" from the tracker's own count, `tracker.workerLabels`, not from who is seated, so a member a card seats does not hide it): on a GitHub Space with worker
labels, the in-flight sentence while the running state is unbuilt, because every routed issue reads as open; on one
with none, `No worker labels in this Space.`, after the engineer's line, since nothing is routed for the sentence to
describe (the engineer is always a member, so the list is never empty); and "Next", the rule -- the kind
with the most items (ties go to the ceremony's queue order) and who they wait on. With nothing waiting,
"Next" is [the suggestion](#the-suggestion-one-next-move-derived) where there is one, else
`Next: nothing is waiting on you.` A GitHub Space's
walks are `verify-close` issues, so they wait on "the PC"; a local Space's cards in Code Review wait
on "you", and say neither "all on the PC" nor "none in flight". A joined GitHub Space reads as a
GitHub Space, except that a card on its walk puts the walks on "you" (and drops "all on the PC"), its
card tile says no "none in flight", and its `Check` lines follow the workers. With the tracker not
answering, the brief is the one `Tracker` line.

## The loop, as a drive-through

The whole module is a drive-through, and that is the shortest way to explain it. You pull up to the
menu board, give your order at the speaker, the ticket goes to the kitchen, the kitchen cooks without
you, and you collect at the window. Each piece is a verb or a page:

| The drive-through | Team Agile |
| --- | --- |
| The menu board: what the house serves, what is waiting | the standup and triage: `Standup`, `Triage`, their routes and tabs |
| The speaker: you give your order | `Route`: a label, a size, an assignee on the issue. That is the ticket |
| The ticket, carried to the kitchen | `StartWork`: the block, the card and the prompt, handed to a cold agent. The page's Start button is the speaker: it copies the block through the bridge, or starts the session where [the launch](#the-launch-the-block-handed-to-a-session) is on |
| The kitchen, cooking without you | the launched session, in a worktree of the Space's repository, on the machine running the agent |
| The window: you drive up and collect | the pull request. The card moves to Code Review when its PR URL lands, and the tracker carries the rest |

So pressing Start on the page is not a second workflow beside the verbs. It is the speaker on the same
lane. What the picture also shows is the piece the lane does not have yet: nobody calls your number. The
session is detached, its result is a log and a pull request, and the page does not say that an order is
up; you find out by looking. That window screen, one line per order, cooking or ready, is a
[known gap](#known-gaps).

## StartWork: the hand-off block

Three moves make the loop: triage the backlog, make the issues, start the work. The first two are
`Triage`/`Route` and `NewItem`; the third is `StartWork`. It prints **one markdown block** a fresh agent
in your editor can start from without a question -- how we work in this Space, the work, and the prompt
for its kind -- each under a heading that names the file it came from, so the agent can re-read the
original:

```markdown
# Start work: Task 23A3 -- Route the remaining raw git calls

## How we work in Widgets (hub.json: spaces[widgets].howIWork = agents)
You work with agents here: the repository's GitHub issues are the backlog, ...

## The work: Task 23A3 (widgets/current/Task23A3-route-the-remaining-raw-git-calls.prompt.md)
<the card's text, whole>

## The prompt (agentic/org/build.prompt.md)
<the prompt's text, whole>
```

**Nothing before it and nothing after it** on stdout, LF-joined, so `tkStartWork 23A3 | pbcopy` (or
`| clip` on Windows) and `> file` carry exactly the block; `-Clip` does the copy itself and prints one
line. The head line and the three heading shapes are the contract's, `consts.json` `startWork.text`
(`head`, `howWeWork`, `work`, `prompt`) -- the CLI types them, the copy box finds the block's title by
the head line's shape. It writes nothing anywhere.

**The input** is resolved the one way every verb resolves one, `Resolve-P20CardArgument`
(`Scripts/Resolve-CardName.ps1`): a card in the Space's `current/`, an id matching that id only
(`StartWork 39` never assembles `Task139-...`), a filename, or -- in a terminal -- a partial name, which
is named on a line of its own before the block. Then, for a work-item number no card in `current/`
carries, the Space's GitHub issue of that number (`gh issue view <n> --json
number,title,state,labels,milestone,body,url` on the Space's one repo). On a GitHub Space, `StartWork <repo>#<n>` (or `<owner>/<repo>#<n>`) reads issue `n` from the repository it names, as
`NewPrompt` does, checked against the repositories of the Space asked for (`-Space`); the block's heading carries
`<repo>#<n>`. A bare number (`12` or `#12`) on a Space that reads more than one repository is refused with
`Name the repository: {prefix}StartWork <repo>#<n>, where <repo> is one of: ...`. With `-Launch`, the named repository is
the one the clone's origin must be. Refused, each with `Error:`,
`Hint:` and exit 2: no id; an id or a name that matches nothing; a card in `archive/` (it is Done -- a
fresh `NewPrompt` brings the work back); a card in `backlog/` (it is planned, not in play -- the hint
names `Move <id> -To Active`, because starting is the person's decision); a closed issue; a number that is a pull request; an Azure DevOps
Space (its board holds the rituals); a local Space or one with no tracker, asked for a number no card
carries; an undeclared `-Space`; and, for a non-interactive caller such as the bridge, a partial name.

**Section one, how we work.** The Space's own note, `<promptsFolder>/agentic/how-we-work.md` in the hub
(`consts.json` `startWork.howWeWorkNote`), when it has one -- the heading then names that path
(`widgets/agentic/how-we-work.md`). The Studio's `HowWeWork <slug>` writes it for a Space worked with
agents ([the hub's `agentic/`](../hub/README.md#how-we-work----a-spaces-agentic)); a `how-we-work.md` a
person put at the Space's folder root, where this section looked before that verb existed, is still read
when the written one is not there. Until a Space has one, it is ONE sentence derived
from `spaces[].howIWork` through the same table that gates the module (`Scripts/Resolve-HowIWork.ps1`,
`Get-P20HowIWorkSentence`), and the heading names the key and its answer,
`hub.json: spaces[<slug>].howIWork = <answer>`. A section that said "not written yet" would be a block
that fails its own purpose, so it always assembles.

**Section two, the work.** A card goes in **whole, as written** -- read the way `Status` reads it, never
from a parsed model -- so its commit bullets, its `PR URL:` line and its footer stamps (`**Sprint:**`
uncut, however long the milestone's title) travel with it. The one transform is the terminator rule:
CRLF reads as LF, so a card written on Windows gives the same block as one written on a Mac. Its heading
names the card's path relative to the hub. An issue's heading names its URL, and its text is rendered as a
card renders what came from the tracker: `# Issue #<n>: <title>`, `Tags:` (the labels, joined by a semicolon and a space),
`**Sprint:**` (the milestone), then the body.

**Section three, the prompt**, chosen by the item's kind from `config.default.json` `startWork.prompts`
-- configuration, not contract, because a team's prompts are its own (D-AR4). The kind is the card's
type, read from its filename by the `workItemTypes` table (its key with the spaces removed: `Bug`, `Task`,
`UserStory`, `Feature`, `Spike`), or `issue`. A path is relative to the Toolkit package, or absolute; an
`agentic/<name>` row goes through the one prompt lookup, so a tuned copy in `agenticExtensionPath` wins
here as everywhere; an `agentic/org/<role>` row is found where a position's role is, so a hub's own role
wins ([`docs/CONFIGURATION.md`](../CONFIGURATION.md#startworkprompts----which-prompt-the-hand-off-carries)).
The shipped rows hand every kind to the builder's role, `agentic/org/build.prompt.md`: read the card under
**The work**, take its branch from current main, do what it says, thread each commit with `tkThreadHash`,
fill Summary, Described Changes and Implementation Details as you go, and when the code is ready run
`pr-ship`. Not `new-bug` or `new-user-story`, which create an item and a card the item being started
already has; not `pr-ship` itself, which assumes the code is done. No `design` row ships, because no
design prompt does. A team changes a row with
`tkConfig -Set startWork.prompts.Bug=agentic/<name>.prompt.md`, and adds a kind the same way
(`startWork.prompts.Meeting=...`); `-Prompt <path>` carries another prompt for one call. A kind with no
row, or a row whose file is not there, is a stated refusal naming `startWork.prompts.<kind>`.

**The page.** On the standup's [Agenda](#the-page), every tile waiting on you to start it -- an issue or
a card -- carries **Work it now**. It opens the copy box (`StartWorkBox.tsx`, a `lazyPart`: its chunk is
fetched the first time a tile asks), which makes **one** `POST /api/cmd/StartWork` with the item's number or id and shows the
block verbatim in a monospace region, the block's own head as the dialog's title, and one button,
**Copy**. A refusal shows the sentence the verb stated and nothing else; an agent that does not answer
says so. No agent runs in the browser (D-AR1): the block is text you carry to your editor.

**Proving it.** `Tests/fixtures/start-work/` holds a Space's answer, a card (with commit bullets, a
`PR URL:` line and footer stamps), an issue's `gh` answer and the two expected blocks byte for byte, each
up to the prompt's heading: the prompt section is the shipped `agentic/org/build.prompt.md` itself, appended by
every reader, so the golden and the prompt cannot drift. `tkTestToolkit -StartWork` types the verb in a fresh shell against them -- the card in LF and again
in CRLF -- and `Tests/test_bridge.py` runs it through `POST /api/cmd/StartWork` and compares the same
file. Whether a cold agent really starts without a question is a person's judgement, so it is a gate row
in `VERIFY.md`, "The cold-agent walk".

### The launch: the block, handed to a session

`StartWork <id> -Launch` is the secondary action (D-AR12): the same block, handed to a session that
starts the work where it gets done -- a worktree of the Space's own repository, which is the shape a
crew builder is given. Run it from a clone of that repository:

```text
> tkStartWork 4 -Launch
Launched Issue #4 on sonnet: PID 48213.
  worktree: /src/widgets/.claude/worktrees/startwork-4-20261021-142807
  log:      /src/widgets/.git/startwork/startwork-4-20261021-142807.log
```

It checks, in this order, and each check that fails is a stated refusal (`Error:`, `Hint:`, exit 2) that
starts nothing:

1. **The repository you stand in is the Space's**: `git rev-parse --show-toplevel` answers, and its
   `origin` (https or ssh) names the same `owner/repo` as the Space's GitHub address. A Space with no
   GitHub address has nowhere to launch.
2. **`claude` is on the PATH** -- the optional surface `startWorkLaunch` below. The hint says the block
   works without it.
3. **The item has a crew size**, read the way the rituals read who has it ([who](#who-takes-it)): an
   issue's labels; a card's worker -- its `**Agent:**` line's family, else its `**Assigned:**` line -- else a size in its `Tags:`, else -- for a card whose id
   is an issue number, which `Route` sizes on the tracker -- that issue's labels. The size label IS the
   model on the command line: `sonnet` or `opus`. **Never a Fable builder**: `fable` is the owner's own
   seat (D-AR10, `rituals.suggestOwnerSeat`) and is refused, as are an item assigned to you (`me`), an item
   with no size, and a size with no model; the hint is to route it (`Route <id> -Assign sonnet`) or work
   it yourself from the block.
4. **`git worktree add --detach .claude/worktrees/startwork-<ref>-<stamp>`** succeeds (a repository with no
   commit has nothing to check out).

Then it writes the block to `startwork-<ref>-<stamp>.block.log` **in the repository's own git folder**
-- `git rev-parse --git-path startwork`, so `.git/startwork/` in a clone and `.git/worktrees/<name>/startwork/`
from a linked worktree -- and starts `claude --print --model <size> --output-format stream-json --verbose`
in the worktree **with that file as its stdin**: `claude --print` reads its prompt there, and a prompt of
many lines does not cross a joined command line whole on any host. Its output goes to
`startwork-<ref>-<stamp>.log` and its stderr to `.err.log` beside the block. None of the three is ever in
the working tree, whatever the repository's own `.gitignore` says: the block is the card whole and the log
is the session's stream, and the repository is any product's. **The block is removed once the session has
it open**: on macOS and Linux the launcher's session leader unlinks it right after opening it, so the
session reads every byte through its descriptor; on Windows the launcher removes it as soon as Windows
allows, and where a running session still holds it, the launch says so and the next launch removes it
after that session ends. A launch that fails to start removes it at once. The worktrees folder is kept
out of `git status` by one line, `/.claude/worktrees/`, added to the repository's LOCAL exclude file
(`git rev-parse --git-path info/exclude`, never the committed `.gitignore`) unless a rule already ignores
it. It prints the PID, the worktree and the log, and **returns without waiting**. `-WhatIf` runs every
check and prints the exclude line it would add, the worktree add, the block file, the exact `claude`
command and the log, and adds, writes and starts nothing. `StartWork` without `-Launch` writes nothing
anywhere, as before. `-Clip` with `-Launch`,
and `-WhatIf` without it, are refused. The session's environment is the shell's, minus any
`TEAMS_WEBHOOK_*`: a session never sends.

**The launcher is `Scripts/Start-Detached.ps1`'s `Start-DetachedProcess`, and nothing else**, because a
session is a long-lived child: started any other way on Windows it inherits the caller's pipes, and
`pwsh -c 'tkStartWork <id> -Launch' | cat` would wait for the session to end ([the command reference,
"Both launchers return, including through a pipe"](../CLI.md#the-other-two-halves)). Through it, the
call returns as soon as the session has started -- on every host.

**`startWorkLaunch`, the optional surface** (D-AR13). DERIVED, like the Teams webhook's row: `on` where
`claude` is on the PATH, `not configured` otherwise, named by `tkEnv` and `tkMenu -All` as **StartWork
launch** with its question, "Can it start the work in a session for me?". `GET /api/env` carries the
same answer as a top-level boolean, `startWorkLaunch`, so the page offers a launch only where it would
work; the copy box works either way. The standup's delegate suggestion reads the same answer
([the suggestion](#the-suggestion-one-next-move-derived)): where the launch is on, its Next line ends in
`StartWork <n> -Launch`.

**Proving it.** `tkTestToolkit -StartWork` builds scratch clones (the Space's, with a commit; another
repository's; the Space's with no commit) and puts a stub `claude` first on the PATH: `-WhatIf` and its
output; the model from each place a size is read; every refusal above, `fable` on a card and on an issue
and no size among them, each leaving no worktree and no log. Off Windows it launches for real: read
through a pipe, the verb returns while the stub session lives on, and the log's first message is the
block `StartWork` prints, whole. What only Windows or a real `claude` can show is in `VERIFY.md`, Gate 12
("StartWork -Launch").

## The team size: who is in the room

The standup is a room of nine windows, the Zoom grid, and the chair (the PM) always has one. The
Space says how many people are in it: `spaces[].features.teamSize`, one of **3, 6 or 9**
(`consts.json` `rituals.teamSizes`), the chair counted. Unset, or any value that is not one of the
three (a hand-edited 4, a string, a fraction), reads **9** (`rituals.teamSizeDefault`).

**The size is the team.** A size of 9 is nine people in the room and no empty desk; every seat the
size counts is filled, and the empty desks are only the windows past it -- `9 - size`: 0, 3 or 6.
The seats after the chair's are filled in this order, until the size is reached:

1. **the engineer** -- you, the card tile, named for the Space. Always, with or without work;
2. **the labelled workers with work** -- anything in yesterday, today or blockers, which is to say
   `empty` is false -- in label order;
3. **the labelled workers with nothing routed**, in label order;
4. **invented cast members**, in the cast's grid order.

**The engineer and a labelled worker are told apart by what they are, not by their label.** A Space
whose slug is also one of its tracker's worker labels (a Space called `opus` on a repository with an
`opus` label) has two members that share a name: the engineer, and the worker that label routes to.
Both sit and both report, at every size with a seat for each, under the same name they wear today. The
fill keys a member by its kind and its label together, in both halves, so the second of the pair never
reads as absent. The stage does the same: the engineer is the record's last member of that name, the
card tile, and each keeps its own window.
The brief reads each member's counts by the member's place in the record, not by its name, so two
members of one name each report their own cards started and commits.

Whoever is past the size is **absent** today, and nobody reports for them. So four workers with work
and a size of 3 seat the chair and two of them, and an idle engineer still sits ahead of three working
labels. Work first loses the least among the labels: absence falls on the idle before anyone with
something to report.

**An invented cast member fills a seat nobody takes.** It is one of the stage's own cast: its label is
its cast id (`ops-dev`), its name the plate (`OPS-DEV`), and it is marked `cast: true`. It has no work,
so its turn is two made-up items, as an idle member's is. It is in the **round** only -- never in the
record, so the detail, the brief and the counts never name it.

### Where the room's members come from

**Planned work stays with its label; once a card exists, the card decides.** An open issue with a worker
label and no card is routed work not yet started: it stays with the label's worker, as their item for
today, and a worker label seats its worker as it always has, idle or not. A card -- one joined to an issue,
or one of its own -- is reported by the member its agent names, by the one reader of a card's agent
([the card](../hub/cards.md#how-a-cards-agent-is-worked-out)) in the shipped order: its `**Agent:**` line,
else an older card's `**Assigned:** <size>` (a size, in any case, reads as that family's current model, a team's own
worker such as `backend` as written), else the `Co-Authored-By` trailers of the commits its bullets name
-- read in [the dates read](#what-moved-and-the-window), on a connected GitHub Space only
([A card's commit trailers are read from GitHub only](../KNOWN-GAPS.md#a-cards-commit-trailers-are-read-from-github-only)) -- else nobody,
and the engineer reports it. The worker label is never passed: a card on a `sonnet`-labelled issue whose
commits credit Opus is Opus's to report, and one that names nobody is the engineer's.

| Who the card names | Who reports it |
| --- | --- |
| a family a worker label routes to (`opus` and the `opus` label, compared ignoring case) | that labelled worker |
| any other family (`grok`), or an id the map does not know (`acme-coder-1`), or a worker name (`backend`) | a member of its own, labelled with it, named with its first letter in capitals (`Grok`, `Backend`) -- an id the map does not know is named as written (`acme-coder-1`) |
| nobody | the engineer |

**The members are derived from the cards.** The room's members are the labelled workers, as before,
plus one member for each family the cards in play name that no worker label routes to: two ids of one
family (`claude-opus-5`, `claude-opus-5-5`) are one `opus` member, and each card keeps its exact id. A
member that is not a labelled worker exists only while a card in play names it. The record is the
labelled workers and those members in label order, then the engineer; seating is the rule below,
unchanged. A member a card names sits in its family's kept window when it has one; any other is dealt
the next free window and wears its family in capitals on its plate (`GROK`, `ACME-CODER-1`, `BACKEND`):
the worker row's `plate`, `""` for everyone else, which the agent serves, `Standup -AsJson` prints and
the stage shows.

One rule per half: `New-P20StandupCardRoute`, `Get-P20StandupCardMember`, `New-P20StandupCardMember`
and `Get-P20StandupMemberTiles` in `Scripts/Standup-Rules.ps1`; `_CardMembers`, `card_member` and
`_member_tiles` in `agent/solitaire/standup.py`. Held by `standup-team.json`'s cases below: a card with an
Agent line, one whose agent comes only from its trailers, one with neither, one whose issue is labelled
for another model, a labelled issue with no card, a family with no kept window, an unknown id, two cards of
one family, and an older card's Assigned size and Assigned `backend`.

**The cast is shared data**, `consts.json` `rituals.room`: `windows`, the nine windows in grid order,
each a cast `id` and the `plate` its persona wears; `chair`, the cast id whose window is the chair's
(`pm`); `kept`, the windows three labels keep (`fable` `dev-hero`, `opus` `vibemancer`, `sonnet`
`minimalist`); and `engineer`, the engineer's window (`dev-hero`). Who sits where:

- A window is a member's **own** when its label is a key of `kept`, or is itself a member window's cast
  id (a label `qa` sits in `qa`). A seated member sits in its own window; an absent one keeps it empty,
  so nobody moves when it is back.
- **The engineer** takes `rituals.room.engineer` unless a member of the record owns that window: a
  label's kept window wins over the engineer's.
- Everyone else is dealt the free windows in grid order -- the engineer first, then the labels in label
  order -- and takes a window an absent member keeps only when the free ones run out.
- An invented member sits in the window its cast id names, so it skips a window anyone has taken or
  keeps.

### The room's rules

These hold whatever else changes in the fill, the lines or the art. Each is asserted from both halves
over every `room` row and every case of `Tests/fixtures/rituals/standup-team.json` -- `tkTestToolkit
-Rituals` and `Tests/test_rituals.py` (`TheRoomsRules`) -- by one helper named for the rule.

1. **The standup always runs**, even on a day with no work: the `idle-room`, `idle-room-3` and
   `idle-room-6` cases are such a day at 9, 3 and 6, and each still has every turn and the chair's.
2. **The size picked is the size seen**: the round's members and the chair are exactly 3, 6 or 9
   (`assert_the_size_seen_is_the_size_picked`, `$ruleSizeSeen`).
3. **Everyone speaks, every day**: members with work report it, and an idle member's turn is its two
   made-up items, never trimmed, checked in the rendered work grain (`assert_everyone_speaks`, `$ruleEveryoneSpeaks`).
4. **The empty desks are only the windows past the size**: 0 at 9, 3 at 6, 6 at 3
   (`assert_the_desks_are_past_the_size`, `$ruleDesks`).
5. **The engineer's seat is the owner's**: whenever the fill has an engineer it sits first in the
   round, never invented, under the Space's name (`assert_the_engineer_sits`, `$ruleEngineer`).

The engineer in a room with no labels, at each size:

| Size | In the room | Empty desks |
| --- | --- | --- |
| 3 | the chair; the engineer; one invented cast member (`OPS-DEV`) | 6 |
| 6 | the chair; the engineer; four invented cast members | 3 |
| 9 | the chair; the engineer; seven invented cast members | 0 |

**The record is not the round.** The fill keeps EVERY member of the record on the response -- the
labelled workers in label order, then the engineer -- and marks each `present: true|false`; the
response carries the room as `team: { size }`. Then:

| Reads | Who |
| --- | --- |
| **The round** -- the work grain (`Standup -Grain work`, `work.workers`, `work.text`), the dress | the room: the seated members, then the invented cast members; an absent member has no line, not even its name |
| **The record** -- the detail grain (`text`), the brief's count lines (`counts`, `brief`), the Agenda | every labelled worker and the engineer, present or not; never an invented member |

**The turns go in seat order**: the engineer, the labelled workers with work, the labelled workers with
nothing routed, the invented cast members, and the chair last.

The record reads as it always has, with one row more: on a GitHub Space the engineer is always in it.
With no card in play it is idle, and its rows are the made-up `Status` pair an idle labelled worker
has; the brief says `<Space>: nothing today.`

An absent member is silent in this build: nothing in the round names the absence. The two made-up
items are picked by place, `(d + i) mod len`: `i` is a member's place in the record (the labels in
label order, then the engineer), present or not, so changing the size never changes what a member
says; the invented members take the places after the record's last, and the chair's own made-up
yesterday the place after theirs. A full idle room -- eight members with nothing to say -- is sixteen
different lines on any day of the year, and the chair's is none of them. One rule per half:
`Get-P20StandupRoomSeats` and `Set-P20StandupRoom` (`Scripts/Standup-Rules.ps1`, with
`Get-P20TeamSize` in `Scripts/Resolve-TeamSize.ps1`) and `room_seats`, `seat_room` and `team_size` in
`agent/solitaire/standup.py`; **one table**, `Tests/fixtures/rituals/standup-team.json` -- its `sizes`
(a stored value in, the room out), its `seats` (labels only: who sits), its `room` rows (who sits, the
window each speaker sits in, and the desks left) and twenty cases end to end with their detail, work and
brief goldens, `standup-team-<case>*.txt` -- the ten of the team size, and the ten of
[where the members come from](#where-the-rooms-members-come-from), each with every worker's `plate`, what the
one reader says of each card (`agents`) and each member's window (`windows`). The `room` rows carry every seat, and the stage is the
table's third reader: `stage/seats.test.ts` gives each row to the stage as the response would carry it
and holds every speaker to the window the row names.

**The stage seats the same room.** The played view draws the round: the engineer and the labelled
workers in their windows, each invented cast member in its own, and an empty desk only in the windows
past the size -- none at nine, three at six, six at three
([the played view](#the-played-view)).

The setting is written by `Config -Set spaces.<slug>.features.teamSize=<3|6|9> -Hub`, which refuses any
other number by name (exit 2), and asked in the settings drawer as **How many are in my standup in
\<Space>?**, four radios -- live on a GitHub Space, where Team Agile's standup runs --, each a pick
through `PUT /api/config` ([`docs/CONFIGURATION.md`](../CONFIGURATION.md)): **Default (9)** first,
checked while the size is unset, then 3, 6 and 9. Default is `Config -Unset
spaces.<slug>.features.teamSize -Hub`, the way back to unset; the 9 is `consts.json`
`rituals.teamSizeDefault`. The drawer's Configuration section offers the same: its row for the setting,
labelled by the same question, is a select of **Default (9)**, 3, 6 and 9. The web never reads the
setting for the standup: the response says the size and who is present, and the stage draws that.

## The suggestion: one next move, derived

The chair's reading ends on one next move, never invented: a real item, the rule that chose it, and the
command that acts on it, so anyone reading the rule reproduces the pick by hand (D-AR7 to D-AR9 of the
agent-in-the-room spec). It replaces ONLY the `Next: nothing is waiting on you.` line, and only when
nothing waits -- "Waiting on you" is the chair's obligation and stays first; the suggestion is an offer.

```text
Next: #141 is opus-sized and well defined -- send it to the crew? (tkStartWork 141)
```

**Signing in is not a suggestion here.** A signed-out Azure DevOps Space does not make signing in the chair's
next move, because Team Agile cannot be on in one: an Azure DevOps Space's answer to "How do you want to
work?" is `team`, derived and locked, and the module is on only where the answer is `agents`
([the switch](#the-switch-and-its-scope)). The sign-in is said where it can be: the shell's
"Sign in to Azure DevOps" strip, with the command to copy ([`ado.md`](ado.md#signing-in)).

**The input** is the open work of the Space as the standup joins it: an open issue is one item, and a
card in `current/` whose id is that issue's number adds its lane (Active without one); a card with an id
of its own is its own item; a not-billable card is an item that is excluded first, and one whose id is an
issue's number still joins it -- only its lane is left out ([who applies the billing filter](#the-join)). An issue's severity and
size are its labels (the triage ceremony's `p1`-`p4`, or an earlier spelling of one, the worker labels), who has it is the triage rule
([who](#who-takes-it): its first assignee -- `me` when that is the signed-in `gh` user, `@<login>` otherwise
-- else its size; the standup asks `gh api user` once per call, the read Triage makes, and only while the
suggestion is on), its milestone and due date are the tracker's, its age is
`createdAt`. A card's severity and size are on its `Tags:` line, who has it is its worker -- its `**Agent:**`
line's family, else its `**Assigned:**` line -- (else its size), its release is its release line read WHOLE -- `**Release:**`, else an older card's `**Milestone:**` -- or, on a card with none, its
`**Sprint:**` line, as every card read before the two were separate -- and its age is its `**Created:**` day
([cards](../hub/cards.md#what-the-suggestion-reads)). A title's open count is its billable items, once
per id.

**A GitHub milestone or a release.** The rule joins the two by title: an issue's GitHub milestone and a
card's release with the same title are one destination, and the order below treats them as one. The words
say which it is. A title is a **GitHub milestone** when any item in the joined list has it from GitHub: an
open issue's milestone, or a card made from an issue that the read does not hold, whose `**Sprint:**` line
carries that issue's milestone title (no release line, its own link a GitHub issue -- the
`github` column of `Tests/fixtures/parsers/card-milestone.json`, read by `Test-P20CardMilestoneFromGitHub`
and `card_milestone_from_github`). Every other title is a **release**, the card's own. An issue and a card
that name one title make it a GitHub milestone: the tracker has a milestone of that name, so the word is
true.

**The exclusions, in order** (`consts.json` `rituals.suggestExclusions`): not billable; waiting on you --
on the queue (a `verify-close` issue, a card in Code Review); in flight -- In Progress or Code Review;
theirs -- an issue assigned to someone who is not you (`@<login>`; when `gh` cannot say who you are, every
assignee is someone else, so a suggestion is never someone else's work); dismissed on this surface in this
session.

**The order**: severity (`p1`, `p2`, `p3`, `p4`, then none); then the **nearest destination** -- the
title, a GitHub milestone or a release, with the fewest open items, a tie by the earlier due date (one with
no due date after every one with one), then the title, ordinal; an item with neither after every item with
one; then age, the oldest created day first; a tie by the id, ordinal. The nearest destination is one function a half
(`Get-P20NearestMilestones`, `nearest_milestones`) over the table's `nearest` rows, so the order of its
three keys is one sentence here and one row there: to put the due date first, change this sentence and
that row together.

**The sentence**, by how you work in the Space and who has the item (`rituals.text.suggest*`):

| How you work | Who | Shape | Sentence | Command |
| --- | --- | --- | --- | --- |
| `alone`, or `agents` with it yours: `me`, or sized `fable` -- the owner's own seat, never the crew (D-AR10; `rituals.suggestOwnerSeat`) | -- | start | `23A3 is the last open card in release B -- start it?` | `StartWork 23A3` |
| `agents` | a crew size, and the item has a milestone or a release | delegate | `#4 is sonnet-sized and well defined -- send it to the crew?` | `StartWork 4`; `StartWork 4 -Launch` where [the launch](#the-launch-the-block-handed-to-a-session) is on (`rituals.text.suggestCommandLaunch`) |
| `agents` | a crew size, and neither | place | `#5 is sonnet-sized but has no milestone -- place it?` on an issue; `K7M2 is opus-sized but has no release -- place it?` on a card (`suggestPlaceCard`) | `Route 5 -Milestone <title>` on an issue; `Plan K7M2 -Milestone <title>` on a card, which writes its release line |
| `agents` | nobody | route | `#4 is the oldest open p2 in milestone B and nobody has it -- route it?` | `Route 4 -Assign <me\|size>` |
| any | nothing left after the exclusions | -- | `Next: nothing is waiting on you.` (today's line) | -- |

The launch is an input of the rule, not something it looks up: `suggest(items, how, dismissed, launch)` in the
agent and `Select-P20Suggestion -Launch` in the CLI take it, so the rule stays pure and the table's rows carry
a `launch` field. The caller asks the one question `/env` and the inventory ask -- `start_work_launch()`
(`agent/core/config.py`) and `Test-P20StartWorkLaunch` (`Scripts/Test-StartWorkLaunch.ps1`, which the
inventory's row reads too): `claude` on the PATH. Only the delegate shape changes; the start, place and
route commands are the same with it on.

"Well defined" is not a judgement: a size label and a destination. The reason clause is one of three
shapes: `the last open <card|issue> in milestone <m>` when the item's title has one open item (it),
`the oldest open <sev|card|issue> in milestone <m>` when it has more, and `the oldest open
<sev|card|issue>` with neither -- the severity when the item has one, else its noun. For a release the
first two say `release <m>` instead (`suggestWhyLastRelease`, `suggestWhyRelease`). The chair's
line is `Next: <sentence> (<prefix><command>)`.

**Where it shows.** `Standup -Brief` (and every brief the standup carries), and the Team Agile page's
chair's reading, which draws the line as a row of its own: the line verbatim but for its em dash
(`Next: #141 is opus-sized and well defined — send it to the crew? (tkStartWork 141)`), its action -- **Work
it now**, the same words as the Agenda's tiles, opens [the hand-off box](#startwork-the-hand-off-block) for a start or a delegation, **Open
Triage** for a route or a place -- and a dismiss. The dismiss is per surface, per item, per session: the page keeps
the dismissed refs in `localStorage` (`p20.solitaireAgile.suggest.dismissed`, under a session id kept in
`sessionStorage`), every read and write wrapped so a browser that refuses storage still draws the line
and holds a dismiss for the page's life; the next candidate's line takes the dismissed one's place, and
with none left the line is today's. The CLI has no dismiss -- a line in a terminal is already gone.
[The PM Corner](#the-pm-corner-the-line-the-chevron-the-confetti) is the second surface, and reads the same
pick inside the nearest destination. [The Agenda](#the-page) draws the same row as its first line, above its lanes,
and orders its **Waiting on you** lane by the same rule, so the top tile is the pick when the pick can be
started; an unrouted pick is named only by the row.

**The switch** is `spaces[].features.suggestions` ([the switch](#the-switch-and-its-scope)). Off, or on
an Azure DevOps Space, or with the tracker not answering, the standup carries no suggestion and the
chair's line is today's.

`Tests/fixtures/suggestion/table.json` is the one table, asserted from `tkTestToolkit -Rituals` against
`Scripts/Suggest-Rules.ps1` and from `Tests/test_rituals.py` against `agent/solitaire/suggest.py`: the
nearest destination, every shape the rule distinguishes, the delegation with the launch off and on (a `p1` beats a nearer milestone; two in one
release pick the older; one left beats three left; a card whose title is its issue's GitHub milestone says
milestone; no milestone sorts last; a crew-sized item on an
`agents` Space is a delegation and a `fable`-sized one a start; a sized issue with no milestone, and a sized card
with no release, is placed in one; an unrouted item is a route; in flight, not billable, waiting-on-you and someone else's excluded; the empty Space; a dismissed item yields the next), the switch, and three chair's readings
end to end whose goldens (`suggestion-<case>.brief.txt`) `Tests/regenerate_joined_goldens.py` writes.

## The PM Corner: the line, the chevron, the confetti

One derived line at the head of the Team Agile page, and the last line of `Standup -Brief`: where the
Space is going, how much is left, and the one item to start (AR-4 of the agent-in-the-room spec; D-AR11,
D-AR14). It is the suggestion's second surface -- the same switch, the same read and the same pick -- so
nothing in it is a second rule.

```text
Corner: 3 more issues to get milestone B - start #5 now > (tkStartWork 5)
```

**The destination** (D-AR11) is a GitHub milestone or a release, by the suggestion's rule ([a GitHub
milestone or a release](#the-suggestion-one-next-move-derived)). An issue names its milestone on the tracker; a card names its release on its
release line (`**Release:**`, else `**Milestone:**`) -- or, with none, its `**Sprint:**` line
([cards](../hub/cards.md#milestone-and-sprint-two-lines)) -- read WHOLE through the one card reader each half has -- never the card model's
`sprint`, which cuts the value to eighteen characters for the board, so a long title would split one
destination into two ([cards](../hub/cards.md#what-the-suggestion-reads)).

**The line**, in order (`consts.json` `rituals.text.corner*`, shapes `rituals.cornerShapes`):

| Shape | When | Line |
| --- | --- | --- |
| `reached` | an item that names a title closed in the standup's window -- an issue's `closedAt`, an archived card's `**Closed:**` day, the window `Standup -Since` widens -- and nothing open names it any more; the latest close first, then the title | `milestone B reached` when a closed item had it from GitHub, else `release B reached` -- and, on the page, `: see Releases` |
| `oneLeft` | the nearest destination among the suggestion's candidates has one open item | `one more issue #9 to get milestone Later - start it now`, or `one more card 23A3 to get release B - start it now` -- `card` or `issue` by the pick |
| `manyLeft` | it has more | `3 more issues to get milestone B - start #5 now`, or `2 more cards to get release B - start K7M2 now` -- `cards`, `issues`, or `items` for a mix |
| `nothingInReach` | no candidate names either | `no milestone or release in reach - place an issue with Route or a card with Plan` |

Each of the first three shapes has two sentences, `cornerOneLeft` and `cornerOneLeftRelease` and so on:
the milestone one where the title is a GitHub milestone by the suggestion's rule, the release one
otherwise. The shape is the same either way, so the page treats both alike.

**On the page** the line is written as a sentence, in the UI's proportional font: a capital first letter,
an em dash for the hyphen that joins its clauses, and a full stop --
`3 more issues to get milestone B — start #5 now.`,
`No milestone or release in reach — place an issue with Route or a card with Plan.`,
`Milestone B reached: see Releases.` (`corner.ts`, `cornerSentence`). Only the last ` - ` is the join, so
a hyphen in a milestone's name stays, and a reached line has none. `Standup -Brief`, the brief the agent
serves and what Copy copies keep the line as above.

The nearest destination is the suggestion's own (`Get-P20NearestMilestones`, `nearest_milestones` -- fewest
open, then the earlier due date, then the title), taken over the suggestion's candidates, and the id is the
suggestion's first candidate inside it. The remaining count is the joined list's open count for that
title: its open issues plus the open cards that name it (the one card reader), **once per id** -- a card
that tracks an issue is that issue's row. An item in flight still counts toward what is left; it is never
the pick, because the suggestion excludes it.

**The command** is `StartWork <arg>`, and the suggestion's choice where the suggestion has one to make:
a pick the suggestion would send to the crew -- the delegate shape, on a Space that works with `agents` --
names `StartWork <arg> -Launch` where [the launch](#the-launch-the-block-handed-to-a-session) is on
(`rituals.text.suggestCommandLaunch`), exactly as the Next line does. So when the two lines share a pick,
they name one command for it:

```text
Next: #5 is opus-sized and well defined -- send it to the crew? (tkStartWork 5 -Launch)
Corner: 3 more issues to get milestone B - start #5 now > (tkStartWork 5 -Launch)
```

Every other shape -- a start on a Space worked `alone`, an item that is yours, one nobody has sized --
keeps the plain `StartWork <arg>`, with the launch on or off. How the Space works and the launch are
inputs of the rule, as they are of the suggestion's: `corner(items, closed, how, launch)` in the agent and
`Get-P20CornerLine -HowIWork -Launch` in the CLI, handed the same two answers the suggestion was
(`start_work_launch()`, `Test-P20StartWorkLaunch`). Neither changes the destination, the pick or the count.

**The brief** prints `Corner: <line> > (<prefix><command>)` when the line has a pick, else
`Corner: <line>`, as its LAST line, after the Next line -- its own line, never in place of another.

**The route** is the standup's own: `GET /api/ritual/standup` carries `corner` -- `shape`, `milestone`,
`remaining`, `ref`, `number`, `id`, `kind`, `noun`, `line`, `command` (unprefixed, `""` with no pick) and
`brief` (the brief's line) -- and `Standup -AsJson` the same. There is no `/api/ritual/corner`: the line is
derived from the read the standup already makes, so a second route would be a second read of the same
issues. Null with the switch off, on an Azure DevOps Space, or with the tracker not answering.

**On the page** the Corner is a `lazyPart` (`PmCorner.tsx`) drawn at the head of the Team Agile page,
above the standup's card: the line verbatim, and, when it names a pick, the chevron (`>`,
`rituals.text.cornerChevron`; its accessible name is `Work it now: <ref>`, the Agenda tiles' words), which opens [the hand-off box](#startwork-the-hand-off-block) -- the same
`POST /api/cmd/StartWork` every **Work it now** makes. Where the launch exists (`/env`'s
`startWorkLaunch`, true -- the name is `consts.json` `startWork.launchEnvFlag`), the box offers a second button, **Launch**, which sends the same verb with
`-Launch`; absent or false -- every agent today -- the box has one button. The brief below stops above the
Corner's line, because the Corner is drawn at the head; **Copy** still copies the brief exactly as the agent
rendered it.

**The Corner does not celebrate.** It used to throw confetti over the page when its line read reached,
and confetti with nothing around it to say why read as a glitch. Now a reached line ends in
`: see Releases`, a link to the Releases tab, and the award dialog there is the module's one
celebration ([Milestones: the tab and the award](#milestones-the-tab-and-the-award)). The line itself --
the agent's, and the brief's last line -- is unchanged.

`Tests/fixtures/rituals/corner.json` is the one table, asserted from `tkTestToolkit -Rituals` against
`Scripts/Corner-Rules.ps1` and from `Tests/test_rituals.py` against `agent/solitaire/corner.py`: its rows
start from the raw read (gh's issues, and each card as its file's lines), so the join, the window and the
whole `**Sprint:**` line are exercised -- one left, several left (issues, and cards in a release), reached by
an issue, by a card and by a card made from an issue, a card made from an issue the read does not hold (a
milestone) beside the same card with its own release line (a release), closed
before the window, closed in it with one still open, nothing in reach, a card and its issue counted once, a
card and an issue in one milestone whose title is longer than twenty characters, in flight counted but not
picked, the pick inside the nearest destination rather than the suggestion's own, and a delegation with the
launch off and on beside the two that stay a plain start with it on (a Space worked alone, an item nobody
has sized); and four chair's readings end to end -- one with the launch on, where the Next line and the
Corner end in the same `-Launch` -- whose goldens (`corner-<case>.brief.txt`) `Tests/regenerate_joined_goldens.py` writes.

## Milestones: the tab and the award

Where the work is going, and the one place Team Agile celebrates getting there. The Releases tab (named Milestones until it was renamed; the route, the reader and the
section's anchor keep the older name) is the
module's third page, after Triage and before Org, under the same one nav entry; off, it is absent like the
rest -- no route, no strip entry, nothing fetched, and `GET /api/ritual/milestones` a **404**.

**The read.** `GET /api/ritual/milestones?space=<slug>&refresh=1` (`consts.json` `rituals.milestonesRoute`,
`agent/solitaire/milestones.py`) answers `ceremony` (`milestones`), `space`, `tracker` (`ok`, `reason`) and
`milestones`. Each row is the ado core's own milestone -- the shape `GET /api/milestones` serves the Stats
tab's GitHub milestones card, from the same kept read (`accounting.kept_milestone_rows`): `title`, `number`, `repo`,
`url`, GitHub's `state`, its `open` and `closed` counts, `due`, `closed_at`, `created_at` and `updated_at`
(days, `""` when unset) and `reached`. There is no second milestone rule: `reached` is the core's
`milestone_reached` -- **every issue closed, and at least one issue**, whatever GitHub's own state says. So
a milestone closed on GitHub with an issue reopened in it is not reached, and one nobody closed on GitHub
is. The panel reads a closed milestone with open issues as `not reached`, and it is never awarded. **The counts are issues, and pull requests are not counted.** GitHub's own `open_issues` and
`closed_issues` include a milestone's pull requests, so the read counts for itself: one paginated read of
the repository's issues that have a milestone (`gh api --method GET --paginate repos/{owner}/{repo}/issues
-f milestone=* -f state=all -F per_page=100`), a pull request left out, grouped by milestone -- the way a
plan's wrapped milestone is counted below. That read has a 120 s timeout; a repository with issues turned
off (HTTP 410) has none to count, so each of its milestones reads 0 of 0 and none is reached, and a read that
times out or fails shows the not-read sentence rather than an empty card. A milestone with two issues and one pull request reads 2 of 2 on
the Stats card, on this tab and in a plan, and is reached in all of them or in none. The tab reads no card: a card's release line feeds the suggestion and the PM Corner above, through
the one card reader, and never these counts, which are the tracker's own issues. What the route adds is Team Agile's shape around it: the module's gate, `?space=`, the tracker state
the ceremonies answer with (any repo that fails fails the read, with its reason, never a raise). The read
itself is the core's, **one kept read for both routes**: `accounting.kept_milestone_rows` keeps each repo's
rows a minute, so one `gh` call answers this route and `GET /api/milestones` alike; `?refresh=1` on either
reads again and keeps the new answer for both; a failed read is never kept; and a verb through the bridge
forgets it -- `accounting.forget_milestones`, called first, before the bridge imports Team Agile, so the
core's forget never depends on the module (the rituals' `tracker.forget` calls it too). The browser keeps
ONE answer to match: both pages' reads provide one store tag, the core's `MILESTONES_TAG`
(`ado/milestones.ts`), and either page's Refresh, and every write that can move an issue between
milestones -- `NewItem`, `EditItem`, `CloseItem`, `Route` -- invalidates it, so the two pages refetch
together and never hold different moments. The query travels as `-f`/`-F` fields, never in the URL.

**A milestone with no issues is never reached.** 0 of 0 is not an achievement: an empty milestone reads
`no issues yet`, open or closed on the tracker, and is never awarded.

**The tab.** Under the releases ([one per page](#the-releases-tab-one-release-per-page)), the tab draws the
core's **GitHub milestones panel** (`ado/MilestonesPanel.tsx`) -- the same
panel the Stats tab's card draws, so a milestone reads the same in both places (#321). The module imports
the core's panel; the core imports nothing of the module, so with Team Agile off none of this tab's code is
loaded. The panel is titled `GitHub milestones` and every row says `GitHub milestone`, so it never claims
to be a release, the toolkit's own word. The page draws its own level-one heading, `Releases`, visually
hidden (the strip already says it), as Standup, Triage and Org each draw theirs. Where
the repository has no milestones and a release frame is on the page, the panel is not drawn
([below](#the-releases-tab-one-release-per-page)); the Stats card's empty state reads `No GitHub milestones
yet`: GitHub milestones are made on GitHub, and each one shows there with how far along it is. A compact list panel, paged like every list: one tile row (reached, in flight,
issues left), then one card item per GitHub milestone, in the shared order (`ado/milestones.ts`: in flight,
most complete first; then reached, the one GitHub still shows open first; then not reached, newest closed
first; then empty) -- the title and a
state badge, a bar of closed over total in the release roles (the tracker's own two numbers, `5 of 8` beside
it and `5 of 8 closed` its name), the due day where there is one, `reached, not closed` or the day GitHub
closed it, and **Open on GitHub**, its one action (named `Open on GitHub: <title>`, so a list of them is told apart). The badge is one of five words: `in flight`, `reached`,
`awarded` (a reached milestone whose award this browser has shown, with a trophy in the `trophyReached`
role), `not reached` (closed on GitHub with issues still open, in a neutral tint; it counts in neither the
reached nor the in-flight tile) and `no issues yet`. `awarded` is the one thing only this tab can say: it answers the panel's
`stageOf`, and the Stats card, which never does, reads `reached`. Refresh reads past the kept read; a
Refresh that could not read (`tracker.ok` false in its answer, or no answer) shows the read's error with
its reason, never the kept rows as though they were new. The link's accessible name carries the
milestone -- `Open on GitHub: M2` -- while the visible words stay **Open on GitHub**.

**The award.** When a milestone is reached and the person next opens the tab, a dialog opens for it:
`Congratulations: <title> reached!`, one line of what it took -- `12 issues closed, 1 October 2026 to
24 October 2026.`, from the day it was made to the day it was reached (GitHub's close, else its last
change: the last issue closing) --, a gold trophy, and the confetti, once, over the whole app as it opens.
Close it and the tab is there with that milestone marked `awarded`. A visit owes **one** dialog: when
several reached milestones are waiting (a browser that first looks at a Space with a backlog), it names all
of them, oldest reached first, the order the work was done in -- `Congratulations: A, B and C reached!` (`A`
for one, `A and B` for two) -- with each milestone's own line of what it took under it, and one burst of
confetti. Nothing is awarded unseen, and nothing is shown twice. The decision is taken once, when the tab first reads its list: a milestone reached while you watch is
awarded on your next visit.

It fires **once per Space and milestone per browser**. The mark is `celebrate.ts`'s -- `localStorage`, every
read and write wrapped, a refusal held in the page's memory -- under its own key,
`p20.solitaireAgile.milestones.awarded`, each id `<space slug>:<repository>#<milestone number>`, built and
read by `awardKey` in `award.ts` alone (a title can be renamed on the tracker, and two repositories can share
one). A mark written as `<space slug>:<milestone title>` by an earlier version is still read as awarded. The
marks are set before the dialog's first paint -- the shown one and the backlog behind it -- so closing it by
the button, Escape or leaving, a revisit, or a refetch of the list never shows it again. The mark is this
browser's, kept per site address: a dev server on another port, or `127.0.0.1` where it was `localhost`, is a
fresh store and shows the award again. (The PM
Corner's old confetti mark, `p20.solitaireAgile.corner.reached`, is no longer read: nobody has seen an
award yet.) Under `prefers-reduced-motion` the dialog opens and nothing rains.

**The confetti** (D-AR14) belongs to the whole app, and it is mounted once: `shell/ConfettiProvider.tsx`
wraps the app near its root (`shell/main.tsx`) and draws the burst there, over the whole viewport, outside
every page's and dialog's tree -- on a layer of its own just above Fluent's portals (`CONFETTI_LAYER` in `shell/layers.ts`), so it
falls over an open dialog and its backdrop, and never takes a click. A caller does not mount anything -- it throws, through the `useConfetti()`
hook (`hooks/useConfetti.ts`), which returns `throwConfetti()`. One call is one burst; a call while a burst
is still raining is absorbed into it; under `prefers-reduced-motion` a call does nothing. The burst is still
one wrapper over the `react-confetti` package, `shared/Confetti.tsx` -- the viewport's size, `recycle` off, a
burst that rains out in a few seconds -- and the award dialog (`AwardDialog.tsx`) is the one caller, throwing
once when it opens. Tests hold all three: the package is imported by the wrapper alone, the wrapper is
mounted by the provider alone, and the dialog is the one file that calls the hook. No bytes until something
throws: the wrapper and the package are the provider's `lazyPart`, fetched with the first burst, so with Team
Agile off -- nothing to throw -- and under reduced motion, they are never fetched. The provider itself is a
context and a counter, shell code with no package behind it.

**The picture is a gold trophy**, `Trophy.tsx`: an inline SVG -- a cup with two handles, a stem and a plinth --
in the 200 px box, no raster and no package, with `A gold trophy` as its accessible name. It is the gold
podium trophy the studio drew for its bowling decks, ported as a picture of its own in the studio's geometry
and golds; the golds are named once in the file and are the same in every theme, and the deep gold outlines the
cup and the plinth so the shape still reads on a dark dialog. `AWARD_PICTURE` in `AwardDialog.tsx` names it.

`Tests/fixtures/rituals/milestones.json` is the one table: gh's own rows in (open with and without a due
date, every issue closed while GitHub shows it open, every issue closed and closed on GitHub, closed on
GitHub with an issue still open, empty open and empty closed) and both routes' rows out -- this one and
the Stats card's `GET /api/milestones` --, asserted from `Tests/test_ritual_milestones.py` (with one `gh`
call serving both inside the minute), drawn by `MilestonesPage.test.tsx`, and drawn by both pages side by
side in `MilestonesPanel.shared.test.tsx`, which holds them to one panel.

## Releases: what shipped, read from git

A release is a tag on main. Once the tag exists, what shipped in it is proved from git rather than typed:
**nothing about what shipped is stored**, in the card or anywhere else, and the toolkit cuts no tag -- a
person tags, and the next read sees it. `Releases` answers both questions at once: each release with the
cards it shipped, and each card with the release it shipped in.

**One read, the CLI's.** `Scripts/Get-Releases.ps1` is the verb and `Scripts/Read-Releases.ps1` its one rule;
`GET /api/ritual/releases` (`agent/solitaire/releases.py`) runs `Releases -AsJson` through the bridge's runner
and serves what it printed, so which hash, which tag and every sentence exist once. `?card=` is passed as `-Card:<card>` -- the rows whose `id` or `file` is exactly it, each folder kept, never a partial name -- and a card that names nothing is the verb's stated refusal, which the bridge marks with its own exit code, so the route answers it as a 404 carrying the sentence and a thrown failure as a 502. Both
are Team Agile's, absent wherever it is off.

**One part of the rule is mirrored: a release title's state.** The Backlog's group line says a release's state
-- in progress, planned, shipped -- in the Releases tab's own words, and the Backlog is the tracker's core, read
whether or not Team Agile is on, so it cannot run this verb. The state rule is therefore a pure function in
both halves: `Get-P20ReleaseStates` in `Read-Releases.ps1`, over `Select-P20NextPlan`, `Select-P20LaterPlans`
and the release tags, and `release_states` in `agent/core/parsers.py`, its words `rituals.releaseStates` and
the tag's shape `regex.releaseTag` in `consts.json`. One table holds the two,
`Tests/fixtures/parsers/release-states.json`, asserted by `tkTestToolkit -Releases` and
`Tests/test_release_states.py`. The step that drops the release line of a card a tag already shipped is in both:
the CLI has its state from the git read above, and the agent reads each card's commit bullets and asks the clone
(`release_hash_read`: one `rev-list <tag> ^<previous release>` per release, kept in the agent's memory by the tags'
object ids so a request walks only a release it has not seen, and one `rev-list --no-walk --ignore-missing` per hundred
hashes; a walk that fails is named in the response's `releases_reason` and read by its tag name alone), by the same rule (`card_shipped`); the bullets are held to `Tests/fixtures/parsers/card-commit-hashes.json`.
It reads the tags in the clone the same resolver order finds, less the folder you stand in:
`spaceCheckouts.<slug>.path`, the nav shortcuts' paths, then `<wsRoot>/<repo>`; with no clone found the Backlog
says no state ([milestones](../hub/milestones.md#the-releases-state-on-the-group-line)).

**Where it reads.** The Space's own clone on this machine, found by the one checkout resolver
(`Scripts/Resolve-SpaceCheckout.ps1`): `spaceCheckouts.<slug>.path` first, then the folder you stand in, the
nav shortcuts' paths and `<wsRoot>/<repo>`, each counted only when its `origin` is the Space's repository.
Any GitHub Space with a clone here qualifies. It reads the clone's **local tags and never fetches**, so the
answer can be behind the remote, and it always says so with when the clone last fetched -- the last write of
its `FETCH_HEAD` (the worktree's own, else the repository's), or `never fetched`:

```text
Tags are this clone's own and may be behind the remote: last fetched 2026-12-03 16:24.
```

**The rules** (`Read-Releases.ps1`; the suite holds each with a row):

- **A release tag** is a local tag named `v<major>.<minor>.<patch>` or `<major>.<minor>.<patch>` and nothing
  more (`consts.json` `regex.releaseTag`; the `v` is optional, so a repository that tags `1.7.0` is read as one
  that tags `v1.7.0`, and a plan named `1.8.0` is a plan). A prerelease tag
  (`v1.7.0-rc.1`, `1.7.0-rc.1`) and any other tag are not releases. Releases are listed by version, never by name or date,
  so `v1.10.0` is newer than `v1.9.0`.
- **A checkpoint** is a tag named `v<major>.<minor>.<patch>-rc.<n>` and nothing more (`Test-P20CheckpointTag`):
  `v1.7.0-rc.1` is one, `v1.7.0-rc1` and `v1.7.0-beta.1` are not. It is never a release and never the base the
  suggested version counts from; it is a point inside one. On one line with the releases, a release's
  checkpoints come before it by their number (`-rc.2` before `-rc.12`), after the release before it
  (`Get-P20TagOrder`). **A checkpoint goes in its own release's box:** `vX.Y.Z-rc.N` belongs to `X.Y.Z` --
  to that release where `vX.Y.Z` is tagged; else to the plan for `X.Y.Z` where it is the next release or a
  later plan (so a Planned page can hold checkpoints too); else to the lowest release tag above it; else to the
  release in progress. So `v2.0.0-rc.1` is the plan `v2.0.0`'s, never `v1.3.0`'s because `v1.3.0` is next.
- **Which hashes stand for a card.** The bullets `Land` writes, `- <hash> #<n> squash-merged to <base> <day>`
  (`Format-P20SquashBullet` in `Scripts/Add-CommitBullet.ps1`, which `Land` writes with and
  `Get-P20CardSquashHashes` reads back), when the clone has any of them. Otherwise the card's other commit
  bullets (`regex.commitBullet`, anywhere in the card) that the clone has. A hash the clone does not have -- a
  branch commit gone with its branch -- is skipped, and a hash cited in prose is not a bullet at all.
- **Shipped in.** Each of those hashes is in an earliest release -- ancestors before descendants, then by version
  (a tag whose commit another tag reaches is earlier; tags with no ancestry either way, or on one commit, go by version);
  the card shipped in the
  **latest** of them, because a card ships when its last commit ships -- so the order its bullets are written
  in decides nothing, and an older hash noted again at the foot of a card does not pull it back a release.
  While any of them is in no release yet, the card reads `Not in a release yet` (`Get-P20CardRelease`).
  **A release's cards** are the cards whose shipped-in is that release.
- **Also shipped in.** A card's release is the latest of its commits' first releases, and where that release
  does not hold every commit of the card -- a fix on main in `v2.0.0` and its backport, a different commit,
  cherry-picked to a maintenance branch in `v1.9.1`, both on the card -- the card names the others too:
  `Shipped in v2.0.0, also v1.9.1`, and with more `Shipped in v2.0.0, also v1.8.4, v1.9.1`. For each commit the
  card's release misses, the release that first holds it is added, each once, in the cut order (ancestors before
  descendants, then by version). **Every commit of the card counts**, the squash bullets `Land` writes and the plain
  bullets `ThreadHash` writes alike -- the release is decided by the squash bullets where there are any, the also by all of
  them, so a fix landed and its backport threaded reads `also` too. **Holds means reachable from the release's tag**, not first in it: a commit
  that first shipped in an earlier release the card's release reaches, or in a base the two lines share, is held
  and adds nothing, and a commit in no release adds nothing -- the card is then `Not in a release yet`, as before.
  The list is the card row's `alsoIn` (`[]` when none) in `Releases -AsJson` and the route, and the card's `line`
  already says it (`Get-P20CardAlsoIn`). **Nothing else moves**: `shippedIn`, a release's cards and a plan row's
  `Shipped in <tag>` are read as they were, so a card whose commits are in releases that reach one another reads
  exactly what it read before.
- **First shipped at a checkpoint.** The same rule, run with the checkpoints as boundaries beside the releases:
  each hash is in its earliest tag, release or checkpoint, and the card is the latest of those. Where that is a
  checkpoint, the card is that checkpoint's; where it is a release tag, the card was not whole until the release
  itself, and no checkpoint holds it (`Invoke-P20Checkpoints`). So a card whose commits are in `-rc.1` and
  `-rc.2` is `-rc.2`'s, and one with a commit after `-rc.2` and before `v1.7.0` is in no checkpoint, though it
  shipped in `v1.7.0`. A card's shipped-in, and a release's cards, are read from the releases alone, unchanged.
  **A checkpoint lists only a card its box shipped**: on a release's page, a card whose shipped-in is that
  release; on the release in progress's or a plan's, a card in no release yet. A commit on a branch tagged
  `v1.1.0-rc.1` that `v1.1.0` -- cut from main without it -- does not contain ships in whichever later release
  does, and `v1.1.0`'s checkpoint does not list its card.
- **A card is its folder and its file.** `NewPrompt` may put a fresh card in `current/` under the name of an
  archived round; the two are two cards, each with its own line, and the release keeps the archived one.
  `-Card <id>` prints each -- a round still in `backlog/` too -- and the JSON tells them apart by `folder`.
- **A card with no commit bullet at all** reads `No commit` (state `noCommit`). **A card whose bullets name
  only hashes the clone does not have** had commits -- branch commits gone with their branch, or never fetched
  -- so it reads `Commits not in this clone` (state `notInClone`): never `No commit`, which would be
  false, and never `Not in a release yet`, which the clone cannot say. One whose hash no release contains yet
  reads `Not in a release yet`. None is ever dropped.

The cards are the Space's `current/` and `archive/`, each file taken by the hub's link rule
(`Get-P20HubFiles`) and kept only where the one id rule finds an id (`Get-P20CardId`), so a dated PR-comment
record is not a card. An archived card's rounds (`-r1`, `-r2`) are each a card.

**The git reads**, every one through `Invoke-P20TrackerRead`: one `git for-each-ref` for the tags; one
`git log --simplify-by-decoration --topo-order --tags` for which tags reach which, and one
`git rev-list <release> --not <the releases read before it that no other one reaches>` per release tag
(`Read-P20ReleaseFirstIn`). The tags are read in one order, **ancestors before descendants, then by version**: a tag
whose commit another tag reaches is read first, and tags with no ancestry either way (a patch branch and the line it
left) or on one commit go by version, as before. Each commit is listed once and kept with the earliest release in that
order that holds it, and a card's release is the latest of its commits' in the same order (`Get-P20CardRelease` reads the
`cut` place `Read-P20ReleaseFirstIn` stamps on each tag row), so the two never disagree. A patch tagged after a later minor
on the same line (v1.7.0, v1.8.0, v1.7.1) reaches the minor, so it holds nothing the minor held; a maintenance branch
tagged v1.9.1 that shares a commit with the line that went on to v2.0.0 keeps the shared commit, as it did by version.
Where the ancestry read itself fails, no ancestry is known and every tag goes by version, as it did before.
The agent reads only the union of the releases, which this order does not change;
and one `git rev-list --no-walk --ignore-missing` per hundred card hashes to learn which the clone has. The
cost is a process per release and one `git log` for the ancestry (read once, and shared with the also rule below), and the lines read are the repository's commits once rather than once per
release: over eleven release tags and about two hundred cards the verb answers in about one and a half
seconds after the import, the range reads a quarter of a second of it. **The also rule asks git only what the ancestry cannot say**: a commit whose first release the card's release does not reach.
Those questions are grouped by pair of releases (the first release and the card's). A pair with up to four commits
(`Get-P20HoldsPairThreshold`) costs one `git merge-base --is-ancestor` per commit; a larger pair costs one
`git rev-list <first> --not <release>`, which lists what the first release has and the card's lacks -- **its output grows with
how far apart the two lines are**: a few commits where a patch branch left a line lately, a whole line's worth where they
parted long ago -- and the list is dropped as soon as the pair's commits are answered. So the processes are at most four
per pair of releases asked about, and never more than the commits asked, and what is kept is a yes or no per commit and release. Where the clone has a checkpoint, the
same range read runs once more over the releases and the checkpoints together, one `rev-list` per tag; a
clone with none pays nothing for it. Each release's notes add one
`git show <tag>:CHANGELOG.md` per tag, and the release in progress up to nine, below: the
default branch (one `symbolic-ref`, then a `rev-parse` per branch tried, at most two), `merge-base
--is-ancestor`, `rev-list --count`, `ls-tree`, `grep -c`, one `grep -e ^` for the notes' lines and one `show` of `CHANGELOG.md`.

**A release's page and notes.** Each release tag carries its GitHub Release,
`https://github.com/<owner>/<repo>/releases/tag/<tag>`, built from the Space's repository address, and its
**changelog entry count**: the lines that start with a dash and a space under its `## [x.y.z]` heading of
`CHANGELOG.md` **as it stood at the tag** (`git show <tag>:CHANGELOG.md` -- a release folds its entries in
before it is tagged), up to the next level-two heading. A wrapped entry's indented lines and the `### Added`
headings are not entries (`Get-P20ChangelogEntryCount`). `entries` is the number and `entriesLine` its words
(`3 changelog entries`, `1 changelog entry`, `no changelog entries`); a tag with no `CHANGELOG.md`, or a file
with no section for it, has `entries` null and says so in `entriesLine` -- a state, never an error. **Its notes**
(`notes`) are the same section's entries, read from the same `git show`, grouped as the notes so far are (below):
each under its `###` heading, in the fold's order -- `Added`, `Changed`, `Removed`, `Fixed`, then a heading
written by hand, then `Other` -- a wrapped entry joined into one (`ConvertTo-P20ReleaseNotes -Section <x.y.z>`).
No section, no notes. A heading or an entry inside a fenced code block (three or more backticks or tildes, closed by
a fence of the same character at least as long) is never read, for the count, the notes and a lightweight tag's
window end alike: one rule, `Get-P20ChangelogProseLines`.

**The release in progress** (`next`) is everything after the newest release tag on the clone's **local
default branch** -- nothing is fetched -- and with no tag at all the whole branch (`Read-P20NextRelease`).
**The branch** (`Resolve-P20ReleaseBranch`, `branch`) is the one `origin/HEAD` names (`git symbolic-ref
--short refs/remotes/origin/HEAD`, its `origin/` taken off), else `main`, else `master` -- the first that
is a local branch; null when none is. It has no tag yet, so its `label` is the changelog's own word,
`Unreleased`; `since` is the newest tag (null with none).

- **The tag must be on the branch.** A `git fetch --tags` without a pull leaves the newest tag on commits
  the branch lacks, and counting `<tag>..<branch>` would read no commits and count notes that already
  shipped. So `git merge-base --is-ancestor <tag> <branch>` comes first; when the tag is not on it, `behind`
  is true, nothing is counted, and `commitsLine` is the one sentence: `this clone's main is behind v1.11.0,
  so the release in progress cannot be read until main is pulled`.
- **`commits`** is `git rev-list --count <tag>..<branch>` (or the branch's whole count), and `commitsLine`
  its words.
- **`entries`** counts the entries waiting, the way a shipped release's are counted: the lines that start
  with a dash and a space in `changelog.d/`'s `*.md` files on the branch, the folder's own `README.md` (in any
  case) and a name starting with `.` not among them -- the files the fold skips --, so a file holding two entries counts two (`git ls-tree <branch>:changelog.d` for whether the
  folder is there, one `git grep -c` for the lines); **plus** the entries written by hand under `##
  [Unreleased]` in the branch's `CHANGELOG.md`, which the fold keeps and so the shipped count will include.
  `entriesLine` is its words.
- **A read that fails is never a 0.** A `rev-list --count` or `merge-base` that fails, a `git grep` exit
  other than 0 (lines) or 1 (none), or a `CHANGELOG.md` that is there and cannot be read leaves the count
  null and says `the commits could not be counted` or `the changelog entries could not be counted`.
- **`url`** is the compare view, `https://github.com/<owner>/<repo>/compare/<tag>...<branch>`, or the
  branch's commits with no tag; and `closing` is its last line. With no branch found, both name `main`.

| The release in progress | `commitsLine` | `entriesLine` | `closing` |
| --- | --- | --- | --- |
| after a tag | `12 commits since v1.10.0` (`1 commit since ...`, `no commits since ...`) | `4 changelog entries` | `From v1.10.0 to the tip of main. The tag moves this release to Shipped.` |
| no release tag | `7 commits on main, and no release tag yet` | the same | `From the first commit to the tip of main. The tag moves this release to Shipped.` |
| the default branch is `master` | `3 commits since v1.0.0`, read on master | the same | `From v1.0.0 to the tip of master. ...` |
| no `changelog.d/` and no `[Unreleased]` entry on the branch | as above | `no changelog.d/ on main` | as above |
| the newest tag not on the branch (fetched, not pulled) | `this clone's main is behind v1.11.0, so the release in progress cannot be read until main is pulled` | empty | as above |
| a count that could not be read | `the commits could not be counted` | `the changelog entries could not be counted` | as above |
| no default branch, `main` or `master` here | `no local main or master branch in this clone` (or the branch `origin/HEAD` names) | `no local branch to read changelog.d/ from` | as above |

**The plan: the next release, named for its tag** (#324). Before its tag, a release is a plan: the cards aimed
at one target tag, in order. A plan is a release -- the order file and the card's `**Release:**` line
([Releases -- the order file](../hub/milestones.md)) -- whose title is a release tag, `[v]<major>.<minor>.<patch>`
by the same rule as a tag (`Test-P20ReleaseTag`). `Plan <id> -Milestone v1.11.0` makes one: the card's line
says `v1.11.0`, and its order file is `releases/v1-11-0.md` with `# v1.11.0` as its heading -- the file and its
`## Order` keep their shape, and nothing is migrated. Any other release (`M2 -- 1.2.0`) reads as it always has,
and is no plan. The rule is `Invoke-P20ReleasePlan` (`Read-Releases.ps1`), pure, and the route serves what the
verb printed, so it exists once.

- **A plan's title** comes from an order file whose `#` heading names it and which the one rule finds for that
  title ([Where the order file is](../hub/milestones.md#where-the-order-file-is) -- a file headed `# v1.11.0` at
  another title's slug is no plan), or from the release line of a card that has not shipped. A card that shipped
  in an earlier tag does not, alone, make its plan.
- **A plan is passed** (`Test-P20PlanPassed`; `release_passed` in the agent) when a release tag of its own
  **major version** at or above it exists, on any line (`v1.0.5`, never cut, is passed by `v1.1.0`), or when
  any release tag exists in the **next** major (`v2.0.0` passes every `1.x` plan left behind, and `v1.0.0`
  passes a `v0.9.0` plan). A tag two or more majors up passes nothing, so a stray far-ahead tag (`v10.0.0` typed
  for `v1.10.0`) moves no `1.x` plan. A
  pre-release tag (`v1.9.0-rc.1`, `1.9.0-rc.1`) is no release tag and passes nothing, so a checkpoint never closes
  out the plan it is on the way to. **Maintenance, opt in:** a plan file (`releases/<slug>.md`, or the older
  `milestones/<slug>.md`) that carries the line `**Maintenance:** yes` (`consts.json` `stamps.maintenance`, the
  value compared ignoring case; any other value, or no line, is an ordinary plan) is judged within its own
  `major.minor` line only: it is passed when a release tag on that line is at or above it, so a `v1.7.1` so
  marked stays in progress after `v1.8.0` is tagged, and the next major does not pass it. The line is written by
  hand: `Plan` does not write it and has no switch for it. **A plan is its version:** `1.9.0` and `v1.9.0` are
  one plan wherever a plan is compared -- in progress, carried, the plan file's marker -- shown under the
  spelling of its plan file where it has one, else of the first card that names it -- "first" being the first by card file name, compared ordinally (a card with no file name after those that have one, ties in the order read: `current/`, then `backlog/`, then `archive/`, each by file name). The cards are every card of `current/`, `backlog/` and `archive/` that has not shipped, in the Releases read and in the Backlog's groups alike, so a plan has one title in both. Of several plan files for one version, `releases/` is read before the older `milestones/`, then by file name, ordinal, and the first is the plan's; `Plan -Milestone 1.9.0` writes into the file that exists for `v1.9.0` rather than a second beside it. So a `# v1.7.1` file marked
  maintenance covers a card that names `1.7.1`.
- **The next release** is the lowest plan that is not passed (with no tag, the lowest plan), and the Releases tab
  opens on it. A plan above every tag of its own major, with no tag in the next major, is therefore the
  plan with the lowest version above the newest tag, as it always read; a stray tag two majors up moves nothing. A
  stray tag in the **same** major (`v1.100.0` typed for `v1.10.0`) still passes every untagged plan below it, and
  one in the **next** major (`v2.0.0` typed for `v1.20.0`) passes every `1.x` plan below it
  ([Known gaps](../KNOWN-GAPS.md#a-stray-tag-in-the-same-major-version-passes-the-plans-below-it)).
  A maintenance plan counts its page -- commits, compare link, notes -- from the newest tag of its own `major.minor` line; where that line has no tag yet, from the newest release tag below the plan (a `v1.7.1` with tags `v1.6.0` and `v1.8.0` counts from `v1.6.0`), and with no tag below it, from the start of the branch, as an ordinary plan does. Its suggested version only ever bumps the patch of its own line: the next `x.y.(z+1)` after the newest tag on the line, or `x.y.0` where the line has none; where the waiting entries would call for more (an added or removed entry) the line says `a maintenance line takes patch releases only`.
- **The plans after it** (`later`) are every plan above the next release that is not passed, in version order
  (`Invoke-P20LaterPlans`), each filled by the next release's own rule: its cards whose release line names it,
  in its order file's order, each with its state and its `Shipped in` line where it has one, its progress, and
  the GitHub milestones it wraps, read the way the next release's are. Only the lowest **ordinary** plan in progress
  (not marked `**Maintenance:** yes`) takes the carried in -- a maintenance plan takes none, so where the next
  release is a `v1.7.1` so marked the carried go to the `v1.9.0` after it -- and a later plan has no notes so far, no suggested version and no dates: nothing
  of it is tagged. A plan no card names says `No card names v2.0.0 yet.`
- **Its cards** are the cards of `current/`, `backlog/` and `archive/` whose release line names it, in the order
  file's order and then the unranked by `**Created:**` -- the one order rule (`Get-P20MilestoneOrder`), read over
  every folder here because a finished card is part of the release. An id several files share is one card: the
  open one before an archived round, then the later round by its number (`-r10` after `-r9`), then the later
  file name.
- **Each card's state** is the one state rule's word -- `Backlog`, `Active`, `In Progress`, `Code Review`,
  `Done` ([State is derived](../hub/cards.md#state-is-derived-never-stored)) -- and **the progress** is the
  `Done` cards of all of them: `1 of 4 cards done`. A card that has shipped also carries its `Shipped in <tag>`
  line beside its state, so a member that shipped in an earlier tag never reads as plain `Done`.
- **Carried is derived, never written.** The cards naming a passed plan are carried: a card whose line names a
  plan with a release tag of its own major at or above it (a marked maintenance plan: on its own `major.minor`
  line) is carried into the lowest ordinary plan in progress (never a maintenance plan) when it is still open in `current/` or `backlog/`, whatever it shipped in, or when it is
  archived and a commit of it is in no release yet. An archived card that shipped, or that has no commit here,
  is not carried. A carried card shows first, marked `Carried from <the plan's tag>`, oldest plan first. Its own
  line is not touched: nothing writes when a tag is cut, and the next read sees it. A plan passed over --
  `v1.0.5` never cut when `v1.1.0` was -- carries its cards the same way.
- **The notes so far** are the entries waiting to be folded, read at the same branch as their count, with no
  checkout: one `git grep -e ^ <branch> -- changelog.d/` for the folder's lines, each `*.md` file the fold does
  not skip an entry file, its kind the `<id>.<kind>.md` name's read by the fold's own file-name rule
  (`Get-P20ChangelogFileName`, `Scripts/Get-ChangelogKinds.ps1`) -- the kind in any case, so `214.Added.md` is
  listed under `Added` exactly where the fold will put it; and the entries written by hand under
  `## [Unreleased]` in the branch's `CHANGELOG.md`, which the count already counts, each under its `###`
  heading. An entry is a line that starts with a dash and a space -- the lines the count counts -- with the
  indented lines under it joined on. They are grouped under the headings the fold will put them under, in the
  fold's order: `Added`, `Changed`, `Removed`, `Fixed`, from the one table the fold itself reads
  (`Get-P20ChangelogKinds`, `Scripts/Get-ChangelogKinds.ps1`); then a heading written by hand that is none of those,
  as written; then `Other`, for an entry with no heading, or in a file the fold would refuse (a kind it has no
  heading for, a name that is not `<id>.<kind>.md`). Inside a heading, the
  entries written by hand come first, as the fold leaves them (`ConvertTo-P20ReleaseNotes`).

In the JSON, `next` carries `tag` (the plan's tag, null with none), `theme` (the order file's `**Theme:**`, `""`
when unset or left `(not set)`), `planFile` (`releases/v1-11-0.md`, `""` with no file), `cards` (each `id`,
`file`, `folder`, `title`, `status` -- the state word -- `shippedIn` and `shippedLine`, the verb's `Shipped in
v1.10.0` or null and `""`, `carriedFrom`, the plan's tag or null, and `carriedLine`, the verb's `Carried from
v1.10.0` or `""`), `done`, `total` and `progressLine`, `notes` (each `kind`, `heading` and `entries`, empty
where nothing waits or the count could not be read), `suggested` (the suggested version, below), and
`planLine`, why no planned card is listed:

| The next release | `planLine` |
| --- | --- |
| no plan, nothing carried | `No plan for the next release yet: <prefix>Plan <id> -Milestone <major>.<minor>.<patch>, with or without a leading v, starts one.` |
| no plan, cards carried | `No plan for the next release yet. The cards below were carried from releases already tagged; <prefix>Plan <id> -Milestone <major>.<minor>.<patch>, with or without a leading v, starts a plan.` |
| a plan no card names, nothing carried | `No card names v1.11.0 yet.` |
| a plan no card names, cards carried | `No card names v1.11.0 yet. The cards below were carried from releases already tagged.` |
| a plan with cards | `""` |

A plan names the release: `label` is its tag, so the tab's legend reads `v1.11.0` where it read `Unreleased`.
In the text, as on the tab, the plan's lines come in one order: the theme, the progress, `planLine`, the cards,
then the notes.

**A plan wraps GitHub milestones.** A plan may name one or more GitHub milestones, one
`**GitHub milestone:** <title>` line each in its order file ([the order file](../hub/milestones.md#a-plan-wraps-github-milestones)),
and the release then holds two kinds of thing in **one ordered list**: its own candidates, the cards whose
release line names it, and each wrapped milestone's issues, open and closed. "Milestone" on its own is always
GitHub's; the release is the plan. The rule is `Invoke-P20ReleasePlan` again, and the read behind it
`Read-P20PlanMilestones` (`Read-Releases.ps1`):

- **The tracker is only read.** `Releases` asks `gh` only where a plan it draws -- the next release or a later
  plan -- names a milestone, once for all of them, through
  `Invoke-P20TrackerRead` with every query as `gh api -f`/`-F` fields, never in the path: one read of the
  repository's milestones, every page of them (`gh api --method GET --paginate repos/<repo>/milestones -f
  state=all -F per_page=100 --jq map(tojson)[]`, so a title past the first hundred is still found), then one
  read per wrapped milestone of its issues (`gh api --method GET --paginate repos/<repo>/issues -f
  milestone=<number> -f state=all -F per_page=100`), a pull request left out. A plan that names none asks
  nothing, and reads exactly as before.
- **A source chip says where a row came from, and only where that is news.** A card the plan holds by its
  release line alone -- the default -- has no chip, so a plan that wraps nothing reads as it always did. A row a
  wrapped milestone brought has one chip, the milestone's title (`Sprint 4`), named for what it is
  (`GitHub milestone: Sprint 4`). A card joined to a milestone's issue has that chip and a second, `release line`
  (named `Release line: <tag>`), which says its tag only when the line names another release than the plan's:
  `release line v2.0.0`. Every word is the verb's (`Get-P20ReleasesWords`); the terminal prints the same chips.
- **Joined on the id.** An issue whose number is a card's id -- the join the standup, the suggestion and the
  Corner use, from the one helper, and with no billing filter here ([The join](#the-join)) -- is **that card's row, once**: the card's title and state, the issue's
  number and page, the milestone's chip and the `release line` chip. The card's release line and the issue's
  GitHub milestone are two owners with no mirror: when they disagree -- the card's line names `v1.3.0`, its
  issue sits in a milestone the `v1.2.0` plan wraps -- the row shows, its chip says `release line v1.3.0`, it is
  **not counted** in the `v1.2.0` plan's progress (its line puts it in another release), and nothing is
  rewritten.
- **The order.** The order file's own order wins for every entry it lists, card or issue (`- 412` ranks issue
  412); then the cards it does not list, by `**Created:**`; then the issues it does not list, by milestone in the
  plan's order, then by number. Carried cards still come first; a carried card whose issue a wrapped milestone
  holds is in the list once, as that row -- first, with its `Carried from <tag>` mark, its issue's number and
  page, and the milestone's chip (its mark already names its release line, so no `release line` chip).
- **An issue's state** is the tracker's, `Open` or `Closed`, and the plan's progress stays its cards':
  `1 of 4 cards done` counts the cards whose own release line names this plan and the cards carried into it --
  never an issue, and never a joined card whose line names another release. Each milestone's own progress is its issues closed of all of them, `2 of 4 issues
  closed` (`1 of 1 issue closed`, `no issues yet`), reached when every issue is closed and there is at least one
  -- the rule the Milestones panel uses.
- **When the tracker cannot be read** -- `gh` not installed, signed out or not answering, or a Space that is
  `local` or `archive` and so not asked -- the plan's cards still show, with no chip, and one sentence says so,
  ending at its full stop: `The GitHub milestones this plan wraps were not read, so only its cards show.` The
  reason, in gh's own words (`gh is not installed here`), travels apart from it, in `milestonesWhy`, and is said
  on the line under it -- the one not-read rule, which a shipped release's reached milestones follow too. A
  title the repository has no milestone for is listed in the frame with `No GitHub milestone titled <title> in
  <repo>.`, the others read as usual. Never an error, never a silent gap. A Space that is not on GitHub has no
  Releases read at all, so it never gets this far.

**The Sprint fallback stays.** A card with no release line still reads its release from its `**Sprint:**` line
(`Get-P20CardMilestone`, `card_milestone()`), and on a card made from a GitHub issue that line carries the
issue's milestone title -- so a card whose issue sits in a milestone titled like a tag (`v1.7.0`) is read as a
member of the `v1.7.0` plan. That rule is not changed for wrapping, for two reasons: **files outlive their
templates** -- every card written before the release line existed reads its release from that line, and
dropping the fallback would move those cards out of their releases -- and **the suggestion shares the rule**:
its nearest destination reads the same title from the same reader ([The suggestion](#the-suggestion-one-next-move-derived)),
so the two would stop agreeing. What stops a card being counted twice is the join: a card the Sprint line puts
in the plan and whose issue a wrapped milestone holds is one row, with both chips.

In the JSON, each row of `next.cards` also carries `kind` (`card`, or `issue` for an issue no card is joined
to), `issue` (the GitHub issue's number, or null), `url` (its page, or `""`), `state` (an issue row's `open` or `closed` on the tracker, the word a reader
compares on while `status` keeps the verb's `Open` or `Closed`; null on a card's row) and `sources` (the chips
above, each `{kind, text, name}` -- `kind` `milestone` or `release`, `text` the chip, `name` its accessible
name -- empty on a card held by its line alone); `next.milestones` lists each wrapped milestone -- `title`, `found`,
`number`, `url`, `done`, `total`, `reached` and `line` -- and `next.milestonesLine` is the sentence when the
tracker was not read, else `""`, and `next.milestonesWhy` gh's words for why (a later plan's the same). In the text an issue goes by `#<n>`, each chip's text follows its row after ` -- ` (`#412  Open  Listed first
-- Sprint 4`, `502  Active  Aimed at another release  -- Sprint 4  -- release line v2.0.0`),
and the milestones follow the cards under `GitHub milestones`, each with its line.
`Tests/fixtures/rituals/release-timeline.json` holds the timeline's rules -- which names are checkpoints and
their order beside the releases; one release with two checkpoints and one cut since it, each with the cards first
shipped at it (a card whole at `-rc.1`, one at `-rc.2` by its later commit, one by its squash bullet, one whole
only at the release, one not yet); a branch `-rc` tag its release did not contain, whose card is in no checkpoint;
each `-rc` tag in its own box -- a release's, the next release's, a later plan's, the lowest release above it, or
the release in progress; a shipped release's notes; and the plans after the next -- asserted by
`tkTestToolkit -Releases` and by `Tests/test_ritual_releases.py`, which holds the route to serve each unchanged.
`Tests/fixtures/rituals/plan-milestones.json` holds the rule, one row per input it distinguishes -- no
milestone, one, two, an issue that is also a card, a release line and a milestone that disagree, an issue the
order file orders, a closed issue, the tracker unread, a title the repository lacks, a carried card whose
issue is wrapped -- asserted by
`tkTestToolkit -Releases` and by `Tests/test_ritual_releases.py`, which holds the route to serve each unchanged.

**A shipped release, by what was planned for it** (`Invoke-P20ShippedGroups`). Each release tag's cards are
also read in three groups, from the cards' release lines as they stand and git's answer -- nothing is stored,
and no verb moves a line when a tag is cut, so the lines are the plan as it was (the order file is the hub's,
not the repository's, so there is no copy of it at the tag to read). For a release `T`, with `P` the highest-versioned release
tag below `T`'s among those cut before it **in time** (a tag's own moment: an annotated tag's time, a lightweight tag's commit; tags at
one moment, or a set where any tag has no readable date, fall back to version order) and "the tags up to `T`"
the ones cut at or before it:

- **Planned for `T`**: a card whose release line names a version above `P` and at or below `T` -- `T`, or a plan
  the tags up to `T` pass (a plan marked `**Maintenance:** yes` is not planned for a release above its own
  `major.minor` line) -- versions compared by number, so a line `1.9.0` is planned for the tag `v1.9.0` -- and a card **carried into `T`**: its line at or below `P`, carried past `P` by
  the one carried rule, where `T` is not a maintenance release (nothing is carried into a maintenance plan) (`Test-P20CardCarried`, the rule the release in progress uses) and in no release by
  `P`. These are the cards the release in progress listed while `T` was being built -- a patch tagged after a later
  release (`v1.7.1` after `v1.8.0`) is never the release before it, so a card open on its line is planned for the
  later release, not marked carried from the patch, while the patch's own line is planned for the patch and a card of the line below it that it shipped is carried into it -- with one difference, on purpose: an open card that already shipped by `P` (in a tag cut at or before `P`, not merely a lower version) is not planned for `T`, though the release in progress
  still lists it (below). The first release has no `P`: every line at or below it that the tags up to it pass is its plan.
- **Planned and shipped** (`plannedShipped`): planned for `T`, and shipped in `T`. A card carried into `T`
  keeps its `Carried from <tag>`.
- **Planned and carried forward** (`carried`): planned for `T`, shipped neither in `T` nor before it, and
  carried past `T` by the same rule -- still open in `current/` or `backlog/`, or archived with a commit only a
  later release holds (it keeps its `Shipped in <tag>`) or none does yet. Once per id (a card's open round
  stands for it, as in the plan), never where a round of it shipped in `T`, in the order the release in progress
  gives the carried: by the plan it came from, then by file name. Each keeps its state.
- **Shipped without being planned** (`unplanned`): shipped in `T`, and not planned for it.

The first and the last are exactly `T`'s cards, in file order. A card planned for `T` that shipped in an
earlier release, or archived with no commit here, is in none of the three: it has nothing left to ship. One
rule, two readers of it: the release in progress carries what the newest release carries forward, but for an
open card that already shipped -- the release in progress keeps it, with its `Shipped in <tag>` (open work
never disappears there), while a shipped release never carries a card past the release that shipped it.
**A release no card was planned for has no groups.** There is no plan to compare against -- a release cut
before planning, say -- so `plannedShipped` and `carried` are `null`, `unplanned` is every card it shipped, as
the groups' own rows, and they are drawn as the one flat list with no heading; nothing says no card was
planned. **Where cards were planned and neither planned group
holds one**, the groups stay and `plannedLine` says why, so the release does not read as unplanned:
`Every card planned for <tag> shipped in an earlier release.`, `Every card planned for <tag> was archived with
nothing to ship.`, or `Every card planned for <tag> shipped in an earlier release or was archived with nothing
to ship.` where it was both; else `""`.

**The theme of the plan a shipped release had.** Each release tag carries `theme`, from the order file titled
with its tag (the one rule that finds the release in progress's, `Select-P20ReleaseOrderFile`), or `""` with
none; the text prints `Theme: <theme>` under the release's line, and the tab draws it before its cards, where
the release in progress draws its own.

**The GitHub milestones a shipped release reached** (`Select-P20ReachedMilestones`). Every GitHub milestone of
the repository, whatever a plan wraps, read once for the whole read (`Read-P20RepoMilestones`, read-only,
through `Invoke-P20TrackerRead`): one read of the milestones, every page, and, where there is any, one read of
every issue that has a milestone, open and closed (`gh api --method GET --paginate repos/<repo>/issues -f
milestone=* -f state=all -F per_page=100`), each to its milestone by number, a pull request left out, each
issue's `closed_at` kept. Where there is a release tag, the plans' wrapped milestones are taken from that same
answer (`Select-P20PlanMilestones`), so one `Releases` read lists the milestones once; with no tag, the plans'
own read stands. **`-Card` and `-CardsOnly` ask the tracker nothing**: a card's line is git's alone, so neither
milestone read is made, and the plans' and the releases' milestones come back empty. The agent passes
`-Card` for a read with `?card=` -- a card page's "Shipped in" line.

- **Reached** is the Milestones panel's rule, applied as a plan's milestone row applies it
  (`ConvertTo-P20PlanMilestoneRow`): every issue closed, and at least one. A milestone with no issues is never
  reached, and never listed.
- **When**: its last issue's close, the latest `closed_at` of its issues.
- **The window**: a release's runs from the moment the release tag before it **in time** was cut, not
  included, to its own moment, included (each tag's `creatordate`, read with its day and object type by the
  one `for-each-ref`; a lightweight tag's own moment is its commit's, and its window
  ends by its changelog heading, below). The first release in time has no start. Windows go by
  time, not by version, so a patch tagged on an older line after a newer release (`v1.0.1` cut after
  `v1.1.0`) has a window of its own and none overlaps: a milestone is listed under one release and **no
  other**, whatever its title says or a plan wrapped -- one reached earlier than planned is listed where it
  was reached. One reached since the newest tag is under no shipped release.
- **When the tracker cannot be read** -- or the Space is `local` or `archive` and so not asked -- each shipped
  release's `milestonesLine` says so in a sentence that ends at its full stop, `The GitHub milestones reached in
  this release were not read.`, and `milestonesWhy` carries the reason in gh's own words (`gh did not answer`),
  which the tab draws on a muted caption line of its own under it, never inside the sentence. Its groups, which
  are git's, still show. The text says it once, under the releases rather than under each: `The GitHub
  milestones the releases reached were not read.`, then the reason on the next line. The tracker is not asked
  where there is no release tag.
- **A lightweight tag's window end.** A lightweight tag (`git tag vx.y.z`) records no moment of its own, only
  its commit's, and a release's issues are often closed after that commit merges. So its window ends at the
  last second (23:59:59) of the day its release is dated in `CHANGELOG.md`: the `## [x.y.z] - yyyy-MM-dd`
  heading of the tag's own version (`v1.2.0` and `1.2.0` are one release, in the tag and the heading;
  `Get-P20ChangelogReleaseDay`), read from the tagged commit's tree (`git show refs/tags/<tag>:CHANGELOG.md`,
  either line ending; a heading inside a fenced code block is not one). The day ends in **the offset the
  tagged commit carries** (`-08:00`, `+05:30`; the one `Get-P20DayEnd` turns a day and an offset into a
  moment), so it is the last second local to whoever cut the release, compared in UTC. The end is
  **capped at the next tag's own moment**, taking tags in time order (its commit's time, or an annotated tag's
  own), and is **never before its own commit**. So a same-day `v1.7.0` and `v1.7.1` on different commits each
  keep the milestones closed up to their own end, and a lightweight end never passes a later tag
  (`Set-P20TagWindowEnds`). A tag whose commit has no `CHANGELOG.md`, no heading for its version or a heading
  whose date is not a day ends at its commit's time, as it always did. **An annotated tag keeps its own time**
  (`%(objecttype)` is `tag`), and its heading is not read. The GitHub Release's publish time is not used: it
  is GitHub's alone and can lag the cut. Two tags on one commit share one moment, so the lower version's
  window ends there and the other's runs on to its own end; with no headings the lower version takes every
  milestone and the other's window is empty. So does a later tag cut the same day as a capped lightweight
  release, when it is annotated or has no heading of its own: the release before it keeps the milestones
  closed up to the later tag's moment, and the later one lists none. Two windows with the same end keep the
  tags' own time order, so a patch tagged later the same day keeps a window of its own
  ([Known gaps](../KNOWN-GAPS.md#two-release-tags-on-one-commit-share-one-moment)).
  Each tag's `CHANGELOG.md` is one `git show` however many readers want it (the window and the release's
  notes share it), and `-Card` and `-CardsOnly`, which compute no milestone, read none for a window.

`Tests/fixtures/rituals/release-timeline.json`'s `shippedGroups` holds the groups -- three releases, a card in
each group, a card carried into a release and out of the next, a plan passed over, a card shipped early, one
shipped and left open, one dropped with nothing to ship, a card's two rounds, a release with no plan, and
releases whose planned cards are each in no group (shipped earlier, archived with nothing to ship, both) -- and
its `reachedMilestones` the windows: a milestone reached before the first tag, one by its last close, one
reached earlier than planned, one in a patch's window, one at a tag's very moment, one after the newest tag,
one still open and one with no issues; and the tracker unread; and its `reachedMilestones.windowEnds` where a
window ends: a lightweight tag with a dated heading (CRLF, and the tag's other spelling), with none, with a
heading for another version, with no changelog at its commit, one inside a code fence, an annotated tag whose
heading is ignored, a heading dated before its commit, a date that is not a day, a same-day pair on different
commits, a day-end that would pass a later tag, commits at `-08:00`, `+02:00`, `+05:30` and on a
daylight-saving change day, and two tags on one commit with and without headings. Both are asserted by `tkTestToolkit -Releases` and by `Tests/test_ritual_releases.py`.

**The suggested version** (#327). The release in progress suggests its number from the kinds of the
`changelog.d/` entries waiting to fold. The base is the newest release tag -- the one the read already counts
from, so an `-rc` checkpoint never is -- and the bump is set by the largest kind waiting:

| Waiting in `changelog.d/` | The bump | From `v1.2.3` |
| --- | --- | --- |
| any `removed` entry | major | `v2.0.0` |
| otherwise any `added` entry | minor | `v1.3.0` |
| otherwise `changed` or `fixed` entries only | patch | `v1.2.4` |

- **Only `changelog.d/` counts.** The kinds are the file names' (`<id>.<kind>.md`), each dash line one entry, by
  the fold's own table (`Get-P20ChangelogKinds`) and its own file-name rule (`Get-P20ChangelogFileName`: the kind
  in any case, `README.md` in any case never an entry), counted by `Get-P20EntryKindCounts`; a file the fold
  would refuse counts toward no kind. `Tests/fixtures/changelog/file-names.json` is the table of names both the
  fold's suite and this one assert. Entries written by hand
  under `## [Unreleased]` in `CHANGELOG.md` are listed in the notes so far, under their `###` headings, but are
  not counted toward the suggestion, on purpose: a hand-written breaking or removed entry is the owner's to
  weigh.
- **A 0.x tag follows the same rule.** An added entry after `v0.4.2` suggests `v0.5.0`, and a removed entry
  suggests `v1.0.0`. A tag with no `v` (`1.2.3`) is a release like any other and is the base, the suggestion
  spelled as the tag is (`1.2.3` suggests `1.3.0`), and the tags are sorted by version before the newest is taken.
- **A breaking change is the owner's call.** Nothing marks an entry as breaking, so a `changed` entry that
  breaks something still suggests a patch; the number is the owner's to raise, and nothing on the tab or in the
  terminal asks.
- **A suggestion only.** Nothing tags, folds or publishes; choosing the number and cutting the tag stay a
  person's job.
- **The rule exists once**, `Get-P20SuggestedVersion` (`Read-Releases.ps1`), pure; the route passes it
  through and the tab draws its line. `Tests/fixtures/rituals/suggested-version.json` holds it, one row per
  input it distinguishes, asserted by `tkTestToolkit -Releases` and by `Tests/test_ritual_releases.py`.

`next.suggested` carries `version` (`v1.3.0`, or null), `bump` (`major`, `minor` or `patch`, or null), `counts`
(the waiting entries by kind -- `added`, `changed`, `removed`, `fixed` -- or null where they were not counted)
and `line`, the one sentence the terminal and the tab both print, under the release in progress's first line:

| The release in progress | `suggested.line` |
| --- | --- |
| a tag, and entries waiting | `Suggested version: v1.3.0 (minor, from 2 added entries)` -- each kind with entries, in the fold's order: `from 1 added, 1 changed and 2 fixed entries`, `from 1 fixed entry` |
| no release tag to count from | `No suggested version: there is no release tag to count from.` |
| a tag, and `changelog.d/` holds no entry | `No suggested version: nothing is waiting in changelog.d/.` |
| no `changelog.d/` on the branch, the branch behind its tag, a count that could not be read | `""`: the read's own line already says why, and nothing is printed or drawn |

**The text**, then **the JSON**:

```text
Releases -- toolkit
Read from /Users/you/Repos/toolkit, the clone of johnfrog76/toolkit on this machine. Nothing is fetched.
Tags are this clone's own and may be behind the remote: last fetched 2026-12-03 16:24.

v1.3.0  Planned
  Theme: the timeline
  0 of 1 cards done
    Z3K8  Backlog  Draw each release's checkpoints
v1.2.0  2 commits since v1.1.0  2 changelog entries
  Suggested version: v1.2.0 (minor, from 1 added and 1 fixed entries)
  Theme: the plan comes first
  1 of 3 cards done
    P4Q7  Active  Not tagged yet  -- Carried from v1.1.0
    141  Done  Name the plan for its tag  -- Shipped in v1.1.0
    Q2W8  Backlog  Open on the next release
  Checkpoint v1.2.0-rc.1  2026-12-02  1 card
    P4Q7  Not tagged yet
  Release notes so far
    Added
      - A release can be planned for its tag.
    Fixed
      - The Releases tab keeps its place.
  From v1.1.0 to the tip of main. The tag moves this release to Shipped.
v1.1.0  2026-11-20  2 cards  3 changelog entries
  Theme: the board reads back
  Planned and shipped  1 card
    K7M2  Landed by Land
  Planned and carried forward  1 card
    P4Q7  Active  Not tagged yet
  Shipped without being planned  1 card
    102  Behind the rc tag
  Checkpoint v1.1.0-rc.1  2026-11-19  1 card
    102  Behind the rc tag
  Release notes
    Added
      - One thing.
      - Another.
    Fixed
      - A fix.
  GitHub milestones
    Sprint 4  3 of 3 issues closed  -- reached 2026-11-18
v1.0.0  2026-10-01  no cards  no [1.0.0] section in CHANGELOG.md at v1.0.0

Not in a release yet  1 card
  P4Q7  Not tagged yet

Commits not in this clone  1 card
  104  Its hash is not here

No commit  1 card
  103  A card with no commit
```

The text reads back from the future: each plan after the next release, the furthest first, as `<tag>  Planned`
with its plan's lines and its checkpoints; then the release in progress; then each release, newest first. Inside a release, its
cards, then each checkpoint (`Checkpoint <tag>  <day>  <n> cards`, oldest first, the cards first shipped at it
under it), then its notes -- `Release notes` on a shipped release, `Release notes so far` on the release in
progress, where the checkpoints come after the plan. A shipped release's cards are its three groups, each
headed with its count and only where it has a card -- the carried with their state -- under `Theme: <theme>`
where the plan it had names one, and after the verb's line where every card planned for it is in no group; a
release no card was planned for keeps the one flat list, with no heading and no sentence. Its milestones come
last, under `GitHub milestones`, each with its line and when it was reached. Where the tracker was not read,
no release says so: one sentence under the releases does, with gh's words on the line after it.

`-AsJson` (what the route serves) carries `space`, `repo`, `ok`, `reason` and `hint` (a missing part's
sentence and the key that fixes it), `checkout` and `checkoutSource` (`configured` or `found`), `fetchedAt`
(local time with its offset, or null), `stale` (the line above), `releasesReason` (a release whose commits could not be read -- its range read failed, or the clone could not be asked about some cards' hashes -- said in `consts.json`'s `rituals.releaseWalkFailed` and `releaseHashesUnread` words, also printed under the header; `""` when every read answered; the release is read by its tag name alone, as the Backlog route's `releases_reason` says it), `next` (the release in progress, below; null
where the read could not happen), `later` (the plans after it, in version order, each `tag`, `theme`,
`planFile`, `planLine`, `cards`, `done`, `total`, `progressLine`, `milestones`, `milestonesLine` and `milestonesWhy`, as `next`
carries its plan, and its own `checkpoints`; empty with none), `tags` (each `tag`, `date`, its `cards` by `id`, `file`, `folder` and
`title`, its `url` -- the tag's GitHub Release -- its `entries` and `entriesLine`, its `notes` (each `kind`,
`heading`, `entries`), its `checkpoints` (each `tag`, `date` and `cards` by `id`, `file`, `folder` and
`title`, oldest first), its groups `plannedShipped`, `carried` and `unplanned` (each row a plan card's, below)
(where no card was planned for it the first two `null` and `unplanned` every card it shipped) and `plannedLine`, its plan's `theme`, and its `milestones` (each a
plan milestone's fields, below, with `reachedAt`, ISO 8601 UTC, and `reachedLine`, `reached 2026-11-18`),
`milestonesLine` and `milestonesWhy` (gh's words, apart from the sentence), newest first; `next` also carries its plan, above, and its `checkpoints`), `cards` (each `id`, `file`, `title`, `folder`, `state` -- `shipped`,
`unreleased`, `notInClone` or `noCommit` -- `shippedIn`, `alsoIn` (the other releases, `[]` when none), `hash`, `hashSource` -- `squash` or `bullet` -- and `line`, the
sentence a card's page shows) and `text`. `-Card <id>` narrows `cards` to that card (every round of it).

**`-Card` reads `current/`, `backlog/` and `archive/`**, the folders the plan lists cards from, so a card
still waiting in `backlog/` answers with its line (`No commit`, where it has none) rather than a refusal; the
whole read's `cards` stays `current/` and `archive/`. An id that names no card in any of the three is refused,
exit 2. `?card=` on the route filters that whole read, so it does not find a backlog card yet.

`-Card` and `-CardsOnly` read no GitHub milestone, so every `milestones` is empty and every line `""`.

**Each missing part is a sentence, exit 0**, and `ok` false in the JSON:

| Where | It says |
| --- | --- |
| no clone of the Space's repository here | `No release can be read here: <the resolver's reason>.` and `Name the clone with <prefix>Config -Set spaceCheckouts.<slug>.path=<the folder of your clone>.` |
| a Space on Azure DevOps | `Releases are read for a GitHub Space, and <Space>'s tracker is Azure DevOps, so there is no repository to read.` |
| a Space with no tracker address, or one naming no single repository | `<Space> has no tracker address ...` / `<Space>'s address names no single repository (...) ...` |
| a clone with no release tag | `No release tags yet: the clone has no tag named <major>.<minor>.<patch>, with or without a leading v.` -- and its cards still listed |

**On a card's page** -- only where Team Agile is on -- the header's file line carries it, beside **Copy the
file path**: `Copy the file path · Shipped in v1.1.0`, a separator and a tag icon (both hidden from a screen
reader) before the card's `line`, in plain secondary text. It is the verb's sentence, one per state and the
same in the terminal and the browser -- `Shipped in vX.Y.Z`, `Shipped in vX.Y.Z, also vA.B.C` where a backport
shipped on another line, `Not in a release yet`, `Commits not in this
clone`, `No commit` -- and it shows on load. Where the header is narrow it wraps to its own line under the
header, never into the document. It comes from the page's `CARD_LINE_SLOT`, which the header draws as
`DetailHeader`'s `fileTrail` (`ShippedInLine.tsx`; the slot is in `web/src/shell/slots.ts`), matched by the card's folder and its file -- the page hands the line both, the
folder read from the path the agent serves, so a fresh card in `current/` never shows its archived namesake's
release. The page reads `GET /api/ritual/releases` once for the Space you are in and every
card's page shares it, kept with the house's cache time. While the read runs, where it cannot happen (no clone
here), or for a card it does not list (a planned card in `backlog/`), nothing is drawn, the separator
included: `Releases` in a terminal says why. Off, the slot is empty and nothing is fetched.

## The Releases tab: one release per page

The Releases tab opens with the releases, drawn from `GET /api/ritual/releases` -- the same read every card
page's "Shipped in" line shares, kept with the house's cache time (`ReleasesPager.tsx`). **One release per
page**, each a fieldset (`ReleaseFieldset.tsx`), as a timeline: the shipped releases oldest first, then the
release in progress, then each plan after it in version order -- and **the tab opens on the release in
progress**, never on a later plan. A checkpoint is never a page: it is a line inside its release. The look is the owner's, accepted on 2026-12-01: the releases design note's
"The look" in the hub.

- **The fieldset.** A border with padding, the release's name and a state pill knocked out of the top border
  as the legend: `Unreleased` and `In progress` for the release in progress, in the brand border
  (`colorBrandStroke1`); the tag and `Shipped` for a shipped release, in a quiet neutral border
  (`colorNeutralStroke2`); a plan after the next release's tag and a `Planned` pill, in the same neutral
  stroke drawn dashed, quieter than the brand border, because nothing of it is tagged. The release in
  progress's legend is the verb's `label`: its plan's tag where a plan is titled with one (`v1.11.0` and
  `In progress`), else `Unreleased`, which promises no tag nobody chose.
- **The line under the legend.** For a shipped release, `Tagged <day>` (a day as the GitHub milestones panel
  writes one, `30 November 2026`) and its `entriesLine`; for the release in progress, its `commitsLine` and
  `entriesLine`. Last, the shared **Open on GitHub** control (`ROW.external`, the one every row uses), to the
  tag's GitHub Release or to the compare view, named for the release -- `Open on GitHub: v1.10.0`,
  `Open on GitHub: Unreleased` -- so the visible words stay **Open on GitHub**. A later plan has no line at
  all: no date, no count and no link, since nothing of it is on GitHub yet. Each missing part is its own
  words in its place: `no CHANGELOG.md at v1.0.0`, `no changelog.d/ on main`, `no local main or master
  branch in this clone`, and a branch behind its newest tag says so in one sentence, with no counts.
- **The suggested version**, on the release in progress alone, one line directly under that line, in the
  same secondary text: the verb's `suggested.line`, exactly -- `Suggested version: v1.3.0 (minor, from 2 added
  entries)`, or why there is none -- so the terminal and the browser say the same thing. Where the line is
  `""`, nothing is drawn. A shipped release shows none. There is no mark, control or prompt for a breaking
  change: that is the owner's call (**The suggested version**, under
  [Releases: what shipped, read from git](#releases-what-shipped-read-from-git)).
- **The plan**, on the release in progress and on each later plan, between the line and the GitHub milestones frame
  (`ReleasePlan` in `ReleaseFieldset.tsx`), in the text's order: `Theme: <theme>` where the order file has one;
  a bar in the `progressTrack` and `progressFill` roles with the verb's `1 of 4 cards done` beside it (named
  `<tag>: 1 of 4 cards done`); the verb's `planLine`, where there is one, in plain secondary text; then the
  cards in the plan's order, an ordered list named `Cards in <tag>` (with `role="list"`, as `ListPanel`'s, so it
  keeps its role unbulleted), one row each -- the id, the title, `Carried from <tag>` and `Shipped in <tag>` in
  outline badges where they apply, and the state in a tint badge, named as the board names it for this org
  (`useLaneLabel`, so a Space that names its lanes reads `Doing` for `In Progress`) and coloured as the board
  colours it (`laneBadgeColor` in `ado/laneNames.ts`, the one mapping the Status page's cards use: `In
  Progress` success, `Code Review` warning, the rest informative; never the danger tone). A comma a screen
  reader hears and nobody sees sits between the parts, so the row is read as `141, Open on the next release,
  Code Review`, never as one run of words. With no plan, or a plan no card names, and nothing carried: the
  sentence, and no bar and no list. A later plan draws the same, its `planLine` `No card names <tag> yet.`
  where no card names it, and never a carried card. A shipped release draws no plan.
- **A shipped release's cards**, where the plan would be: its three groups, in the verb's order, each only
  where it has a card -- a level-two heading, the group's name and its count after a dot in quieter text
  (`Planned and shipped · 2 cards`, `Planned and carried forward · 1 card`, `Shipped without being planned ·
  1 card`), over an ordered list named `<group> in <tag>` (`Planned and shipped in v1.10.0`), one row a card
  drawn as a plan's row is: the id, the title, `Carried from <tag>` and `Shipped in <tag>` in outline badges
  where they apply, and the state in its tint badge. A large gap (`spacingVerticalL`) between one group and the
  next makes the groups read as blocks; the first follows the theme, or the line above, at the section's own
  spacing, so no gap on the page is larger than the one between two groups. Above them, the verb's `plannedLine` in muted text where every card planned for
  the release is in no group (`Every card planned for <tag> shipped in an earlier release.`); with no card
  shipped, `No card shipped in <tag>.`, plain, and the carried group still under it where there is one. A
  release no card was planned for draws the one flat list named `Cards shipped in <tag>`, with no heading and
  no sentence, each row the groups' own row with its state badge -- one tab draws a shipped card one way. A
  read from an agent that predates the groups draws that list with the id and the title alone. Before the
  cards, `Theme: <theme>` where the plan the release had names one, where the release in progress draws its
  own.
- **The checkpoints**, on any page that holds one, after its cards or its plan and before the notes and the
  GitHub milestones frame: a region named `Checkpoints`, with that as its level-two heading, then one row a
  checkpoint, oldest first, in two columns every row shares -- first the `-rc` tag, `Tagged <day>` and the
  verb's count (`1 card`, `2 cards`, `no cards`), sized to the widest; then the cards first shipped at it, each
  its id and title, separated by commas, wrapping inside their own column. So the tags make one left edge and the
  cards another, and a row that fits reads as one line. Below 600 pixels the cards drop to their own line,
  indented under the tag. Each checkpoint is on its own release's or plan's page (the rule above). With none,
  nothing is drawn.
- **The notes so far**, after the checkpoints on the release in progress: a region named `Release notes so
  far` with that as its level-two heading, then each kind's heading at level three -- `Added`, `Changed`,
  `Removed`, `Fixed`, in the fold's order, then any other -- over a bulleted list of its entries, each the
  entry's own words. Where nothing waits, nothing is drawn; the count stays on the line under the legend.
  **A shipped release's notes** are drawn the same way, named `Release notes`: its own section of
  `CHANGELOG.md` at its tag. With no section, nothing is drawn, and the line under the legend says why. A later
  plan has no notes.
- **The GitHub milestones frame.** Inside every release, labelled `GitHub milestones`. On the release in
  progress it holds the milestones its plan wraps ([A plan wraps GitHub milestones](#releases-what-shipped-read-from-git)),
  in a list named `GitHub milestones in <tag>` (with `role="list"`, as the plan's, so it stays a list in Safari
  and VoiceOver), one row each (`ReleaseMilestoneRow`): a trophy tile -- locked, in the `trophyLocked` role with a padlock
  badge, named `Locked`; or reached, gold in the `trophyReached` role (a deeper gold on a light theme, about
  3.5:1, and a pale one on a dark theme, about 10:1), named `Reached` -- the GitHub milestone's name, the verb's
  `n of m issues closed`, a bar in the `progressTrack` and `progressFill` roles (named `<name>: n of m issues
  closed`), and Open on GitHub, named for the milestone. A title the repository has no milestone for is its name
  and the verb's `No GitHub milestone titled <title> in <repo>.`, with no bar and no link, and its tile's place
  kept so the names stay aligned but drawn empty and hidden from a screen reader -- no trophy, no padlock, no
  `Locked`, because a trophy, even a locked one, claims the milestone exists. When the tracker was
  not read the frame holds the verb's sentence, plain and ending at its full stop, and gh's own words
  (`milestonesWhy`) on a caption line under it in the third neutral foreground -- the one not-read rule, the
  shipped release's the same. A plan that wraps none says `No GitHub milestone is
  attached to this release yet.` (a later plan the same). **On a shipped release** the frame holds the GitHub
  milestones reached in its window, drawn the same way, each reached, its count followed by when (`5 of 5
  issues closed, reached 2026-11-26`); with none, `No GitHub milestone was reached in this release.`, and where
  the tracker was not read, the same: the verb's sentence, then gh's words on the caption line. A read that does not say which milestones there are --
  an agent that predates them -- draws no frame on a shipped release, rather than claim none was reached. The `**GitHub milestone:**` line a plan reads is
  written by hand
  ([No verb writes a plan's GitHub milestone line](../KNOWN-GAPS.md#no-verb-writes-a-plans-github-milestone-line)).
- **The plan's issues**, in the same list as its cards: an issue no card is joined to reads `#<n>` as
  plain text, then its title as a link to the issue on GitHub in a new tab (named `<title> (opens issue #<n> on
  GitHub in a new tab)`), and the tracker's `Open` or `Closed` in a quiet badge (the Done check where the row's
  `state` is `closed`); a card's title is not a link. A row's source chips are outline, neutral badges, their text
  cut with an ellipsis past a width. Only a chip whose text IS cut off -- measured in the page, the way the list's
  rows measure theirs, and again whenever it resizes -- is a tab stop with the whole text in the shared tooltip
  and a name that says what it is (`GitHub milestone: <title>`, `Release line: <tag>`); a chip that shows all of
  its text is a plain badge. A card held by its release line alone wears none.
- **The panel below the releases** is drawn only when it has something to say. When the milestones read
  answered, the repository has no milestones at all, and the releases read answered ok with a release
  drawn (so a release's own frame is on the page), the full GitHub milestones panel is not drawn and leaves no
  gap: that frame is the one place that says so. While either read is waiting, or when either failed (or a
  Refresh did, or there is no release to draw), the panel is drawn as ever, with `No GitHub milestones yet`
  where it is empty; while the milestones read is out it is one line (the title, a spinner and `Reading the
  GitHub milestones...`), so the page does not jump when the read answers with none. With no milestones
  the panel's Refresh goes with it: the tab re-reads them through the Stats tab's Refresh, through a write
  that moves an issue, or when you come back after the kept read has gone stale. The Stats tab's card is unchanged.
- **The release in progress ends** with the verb's `closing`: `From <last tag> to the tip of main. The tag
  moves this release to Shipped.`, or `From the first commit ...` with no tag.
- **Paging.** Under the fieldset, a navigation landmark (`Releases, one per page`): **Previous** and **Next**,
  each named for the neighbouring release -- `Previous: v1.9.0`, `Next: Unreleased`, `Next: v1.12.0` -- with `i of n` between
  them, said politely when it changes. At either end the button reads `Previous` or `Next` and is disabled
  but still focusable (Fluent's `disabledFocusable`), so paging to an end keeps the keyboard where it was.
- **Stale tags.** Under the pager, the read's own line: the tags are the clone's and may be behind the
  remote, with when the clone last fetched (`never fetched` where it has not). The tab has no fetch action:
  a read stays a read.

A read that could not happen (`ok` false: no clone of the Space's repository here, a Space not on GitHub)
shows the verb's sentence and its hint, plain, and no release or pager. An agent that answered that the read
failed (a 502 or a 503) is said plainly, `Could not read the releases` with the agent's detail (else `The
agent answered 503, and nothing was read.`); only an agent that did not answer at all is an error, `Could
not read the releases` and `The agent did not answer. Nothing was read.` Below the releases, the GitHub milestones panel is unchanged
([Milestones: the tab and the award](#milestones-the-tab-and-the-award)). Off, none of it is there and
nothing is fetched. Every colour is a token: Fluent's for the borders and text, and a #701 role, by name,
for the trophy and the bar. The words the browser adds are in `releases.ts`; every count and sentence is the
verb's. `Tests/fixtures/rituals/releases.json` is the table, each count in it the entries its notes list as the
verb's are (`tkTestToolkit -Releases` holds every read to that): `Tests/test_ritual_releases.py` holds the route
to serve each read in it unchanged, and `ReleasesPager.test.tsx` and `ReleaseFieldset.test.tsx` draw them --
the suggested version's line among them, drawn where the read has one and nowhere on a shipped release.

## The reminder to attend

D-TA15: the one ask-shaped thing the feature has is Organize's bell, and it is opt-in twice -- Organize's
flag, then `Standup -Remind <HH:mm> [-Days Mon,Tue,...]`. The switch writes ONE Organize reminder through
Organize's own verbs (`NewReminder`; a second `-Remind` rewrites it through `Reminders <id> -Due -Ref`,
never a second file): title `Standup`, source `standup`, the cadence on its `**Ref:**` line (`09:00
Mon-Fri`), due at the first time in the cadence still ahead. **Attending re-arms it**: when `Standup` runs,
or the page shows the standup (it posts once to `POST /api/ritual/standup/attend`, which runs the same two
Organize verbs through the bridge), today's reminder is archived and the next working day's in the cadence
is written -- once a day; Friday's next is Monday's. Organize grows no recurrence, no file and no config
key: the reminder IS the state. Archiving it in Organize stops the cycle, since attending only re-arms an
open one. Without `features.organize` the switch is a stated refusal naming the key; the attend route
answers 200 with `action: "off"`. The drawer's Team Agile section (`StandupRemindSettings`, anchor
`standup.remind`) sets the same thing through `POST /api/cmd/Standup`; the Team Agile question in
`Config/settings-workflows.json` names it in its sentence -- the inventory and the questions are one to
one, so the reminder is not a surface of its own. The cadence rule is one shared table, `Tests/fixtures/rituals/remind.json`,
held by `tkTestToolkit -StandupRemind` and `Tests/test_standup_remind.py`; `GET /api/ritual/standup/remind`
reads the reminder's state for the drawer. `docs/modules/organize.md` names the `standup` source.

## The file shape, and how a standup is read

Team Agile keeps no file of its own in the hub, so it has no file shape of its own -- its one hub write is
a card's `**Assigned:**` or `**Agent:**` footer line ([who](#who-takes-it); [cards](../hub/cards.md)); a standup reads the cards'
([the two sources, joined](#the-two-sources-joined)). What regresses is the **slot rule**, and it is
read the same in both halves (`Scripts/Standup-Rules.ps1`, `agent/solitaire/standup.py`), held by one table:

| Rule | Reading |
| --- | --- |
| the window | `since` is local midnight at the start of the previous WORKING day (Mon-Fri) relative to `asOf`, in `asOf`'s offset: Friday's is Thursday; Monday's, Saturday's and Sunday's are Friday. No timestamp is kept (D-SA3). **Or a wider one**: `Standup -Since <yyyy-MM-dd>` (`?since=`) moves it back to that day's local midnight, in `asOf`'s offset -- yesterday's lower bound only; today and the blockers are what is open now ([what moved](#what-moved-and-the-window)) |
| a worker | a label whose description starts with `workerLabelPrefix`; the name is after it, up to ` -- `, trimmed. Ordered by label name. An issue's worker is its FIRST such label |
| yesterday | closed, with the worker label, `closedAt` in `[since, asOf]` |
| today | open, with the worker label and NOT `verify-close` |
| blockers | open, with the worker label AND `verify-close`; rendered with `(verify-close)` (with a leading space) after the title |
| the queue | `walk` is every open issue with `verify-close`, worker or none, by number; `decide` and `look` are empty in M0 |
| nowhere | an open issue with neither a worker label nor `verify-close` |
| case | a worker label, the walk label and a timeline event's label are matched ignoring case, as GitHub's label names are, and answered as the configured name: an issue labelled `Opus` has the worker `opus`, `Verify-Close` is on the walk, and the standup prints the configured spelling, never the issue's. It is Triage's rule (its `case` row); the agent reads it through the one `configured_label` in `agent/core/parsers.py`, which Triage calls too. Both halves hold it to the `label-case` row of `standup.json` and the `worker-label-other-case` row of `standup-dates.json` |
| empty | a worker with all three slots empty has two made-up items, `status: [yesterday, today]`: `nothing[(d + i) mod len]` and `nothingToday[(d + i) mod len2]`, `d` the day of the year of `asOf` (1-based), `i` the worker's position (0-based) -- so two idle workers on one day say different lines, and the same day always reads the same. `excuse` is the first of the two; the detail text shows both, one `Status` row each (`text.mug`; the key's name is historical), yesterday's then today's, as a slot repeats its label for each item. At the work grain the worker says both, yesterday then today, in the frame every turn is said in, then `No blockers.` ([the prose](#the-prose)); a worker with work in any slot says only its real slots, never a made-up item beside a real one. `nothing` is the yesterday form, written `Yesterday I ...` ("Yesterday I cleaned up my local branches and my disk."), `nothingToday` the intent form ("Today I'll tidy the cables under my desk."); the two lengths share no factor (a test says so), so the pair does not repeat in step, and no sentence is in both families. A line of either is a whole sentence, first person and plausible, about the day around the work (the environment, tools, hardware, the desk, learning, meetings, admin), and claims NO TRACKER WORK: never a pull request, review, merge, commit, bug, fix to code, card, issue, ticket, deploy, test run or release. Both suites refuse a line that names one, by one word list (`Tests/fixtures/rituals/standup-nothing-banned.json`) |
| the chair | opens on `phrasebook[d mod len]`, closes on `phrasebook[(d + 1) mod len]`; `walked` is every issue with `verify-close`, worker or none, CLOSED with `closedAt` in `[since, asOf]`, by number -- what the human walked, and the chair's real yesterday ([the prose](#the-prose)) |
| no fake work | the real register never reads `fakeWork` (D-SA5), nor `excuses` (the nonsense register's, since the empty worker reports status) |
| what moved | each slot item's `motion`: `closed` in yesterday; in today and the blockers, `started` when its card began in the window, else `in progress`; and `commits`, its card's distinct hashes ([below](#what-moved-and-the-window)) |
| the counts | per worker and in total, each item by its motion and the distinct commits its cards thread -- a hash once however many cards thread it; the brief's first line |

**The text**, LF-joined, every fixed word from `consts.json` `rituals.text`, slot labels padded to
`labelWidth` (9) then two spaces:

```text
Standup -- Friday 2 October 2026
"Can we not adjust scope."

Waiting on you
  Walk       #<n> Verify the Studio tab draws on the PC
  Walk       #<n> Verify the clock fix on Windows

Fable
  Yesterday  #<n> Port the cast atoms
  Today      nothing in flight
  Blockers   #<n> Verify the Studio tab draws on the PC (verify-close)
Opus
  Yesterday  #<n> Rename the slug
  Today      #<n> Build the foyer counts
  Blockers   no blockers
Sonnet
  Status     "Yesterday I took a course module on the cloud platform."
  Status     "Today I'll set up the password manager on my phone."

"Let's circle back."
```

With no tracker, a `Tracker` line replaces both the queue and the blocks; with no worker labels,
`No worker labels in this Space.` replaces the blocks. The date is `dddd d MMMM yyyy` in the invariant
culture. The golden files in `Tests/fixtures/rituals/` are the law where this sketch and they disagree.

### What moved, and the window

A line naming `#155` should say whether it was closed or only started, and the standup should say how
much moved -- a sense of velocity, derived, nothing stored. **Every slot item carries a motion** (`motion`
in the response, which the counts sum), and **its line says what that adds to its slot**, after the ref
(`rituals.text.itemMotion`, `{ref} ({motion}) {title}`): `started`, and its card's commits when it has
any. `closed` under Yesterday and `in progress` under Today or Blockers are what the slot's label
already says, so a line does not repeat them:

| The item | Its motion | Its line |
| --- | --- | --- |
| in yesterday (an issue closed, a card archived, in the window) | `closed` | `#153 Close the books`, or with commits `#153 (2 commits) Close the books` |
| in today or the blockers, its card -- its own, or the card an issue's number names -- began in the window | `started` | `#151 (started) Count the commits`, or `#151 (started, 2 commits) ...` |
| in today or the blockers, otherwise | `inProgress` | `#154 Read the label`, or `#152 (1 commit) Fold the window` |
| an open issue with no card, given its worker label or assigned in the window | `started` | `#171 (started) Read the timeline` -- an issue alone has no commits |
| an issue with no card, otherwise | `closed` or `inProgress` | no parenthesis |

**Began** is the card's `**Started:**` day (`Move -To InProgress` writes it), else its `**Created:**` day
-- the card's own footer, read with its lane. A card decides its issue's start: its footer is the job
record, so an issue whose card began before the window stays in progress whatever its timeline says.
**An issue with no card began** when its timeline first says so: the earliest of a worker label being
added (its name matched ignoring case) and the issue being assigned (a label that routes to no worker does not count), read in the dates
read below. It is `started` when that falls in the window, else in progress. Where the dates read was
not made or did not answer, an issue alone is closed or in progress, as it was before the read existed.

**The dates read.** On a GitHub Space the standup makes one more read after the issues: one `gh api
graphql` call per repo, with the query in a file and the owner and name as fields. It asks two things at
once, as aliased fields: for each hash the standup counts, the commit it names
(`object(expression: "<hash>")` -- an abbreviated hash resolves, and its `authoredDate` is read), and for
each open issue with no card that reads in progress, its labelled and assigned events
(`timelineItems(itemTypes: [LABELED_EVENT, ASSIGNED_EVENT], first: 50)`). It is asked for what the fill
counted and nothing else, so a Space with no card and no lone routed issue makes no call. One call holds
at most 50 aliases; a standup that needs more makes one call per 50. The agent asks every repo of the
Space for every hash (a card does not say which repo it was committed to) and each issue of its own repo;
the CLI reads its one repo. The answer is kept for the minute like every other read
([One tracker read, kept a minute](#one-tracker-read-kept-a-minute)). An Azure DevOps Space and a cards
Space make no dates read, and their counts are what they were.

**The trailers ride the same call.** The standup also reads the `Co-Authored-By` trailers of the commits a
card names, for the reader of a card's agent ([the card](../hub/cards.md), "How a card's agent is worked
out"). It asks only for the cards the fill places that have no `**Agent:**` line -- a card in a slot, and
each card joined to an issue in the read (the open issues and the ones closed in the window), never the
whole archive -- their bullets' hashes, distinct by seven characters (`Get-P20StandupTrailerAsks`,
`trailer_asks`). Each is one more alias in the same query, after the commits and the issues:
`t<i>: object(expression: "<hash>") { ... on Commit { oid authoredDate message } }`. A hash asked for its
date and its trailers is asked once, as a `t` alias, which dates it too; the 50-alias limit counts them
all; with no such hash the query is the one above, unchanged. The parse returns `messages`, a resolved
hash's first seven characters, lower case, to its message -- the shape the reader takes -- and skips a
hash GitHub could not resolve. A standup with trailers to read and no date to ask still makes the call,
and fills again with the messages alone: with no date asked, every bullet counts. A failed read keeps today's standup. The
messages are held beside the commit dates and passed to the joined fill, where a card with no Agent line
and no Assigned worker is reported by the model its commits credit
([where the room's members come from](#where-the-rooms-members-come-from)).

**Commits** are the card's `- <hash>` bullets -- the same lines that put it In Progress
(`regex.commitBullet`, the lane rule's own pattern, which captures the hash), so counting them is no
new read and no second pattern. A hash is compared by its first seven characters, lowercase: a short and a full hash of one commit
are one. A card with no bullets counts none; an issue with no card counts none; a not-billable card is
not a row and adds nothing to one, its commits included.

**Only commits authored in the window count.** A bullet has no date, so the date is the repository's:
the dates read gives each hash its `authoredDate`, and a hash counts when that falls in `[since, asOf]`.
Authored, not committed: a rebase resets the committer date and leaves the authored one, the clock Daily
already bills by. A card worked over three weeks counts only the commits of the window on the day it
closes. A hash the read cannot date -- not in the repository, ambiguous, or naming something that is not
that commit -- is **undated**: not counted, and never guessed, but said after the commits on the counts
line, `5 commits (2 undated)` (`rituals.text.countsUndated`; `undated` in each count). Where no dates read
was made -- a cards Space, or a dates read that failed -- every bullet counts, as it did before the read.

```text
Fable
  Yesterday  #153 (2 commits) Close the books
  Today      #154 Read the label
Opus
  Today      #151 (started, 2 commits) Count the commits
  Today      #152 (1 commit) Fold the window
```

**The counts** (`counts` in the response) sum the slots per worker and in total -- closed, started, in
progress and commits -- and **a hash is counted once however many cards thread it**, per worker and in
the total. The brief opens on the total ([the chair's reading](#the-chairs-reading)):
`Since Thursday 1 October 2026: 2 closed, 2 started, 2 in progress, 5 commits.`, or with hashes the
dates read could not date, `... 3 commits (2 undated).` The counts are the
page's, at the top -- the brief sits above every grain -- and not the stage's: the played view speaks
the work grain, one sentence a group, and the dress guard holds every number a sentence says to the
group's own; a velocity line there would be a number the group does not carry.

**A window, not only yesterday.** `Standup -Since <yyyy-MM-dd>` (`?since=` on the route) moves
yesterday's lower bound back to that day: every issue closed and every card archived since then is
listed, once -- an issue and the card joined to it are one row -- and the counts sum the window. Today and
the blockers are unchanged by it: they are what is open now. The slot keeps its label (`Yesterday`); the
counts line names the day, and a worker's brief line says `<n> closed` rather than "closed yesterday".
The default stays the previous working day (D-SA3). `-Days` is not this: it is the reminder's cadence.

`Tests/fixtures/rituals/standup-joined.json` holds it: the `counts` case (each motion, commits per item,
a hash two cards thread counted once), `not-billable-counts` (a not-billable card absent from the
counts) and `window-three-days` (a three-day window with a close on each day, listed and counted once, and a
close the day before the window not), with `expected.motions` and `expected.counts`; card rows carry
`begun` and `commits`, as `read_cards` / `Get-P20StandupCards` read them. The dates read's cases carry
`commitDates` and `issueStarts`: `commits-window` (commits before the window and after `asOf` dropped,
undated ones said), `issue-labelled-in-window` (an issue alone reads `started`),
`issue-assigned-before-window` (in progress, and a card's own start winning over its issue's timeline)
and `dates-not-read` (the same cards with no dates read: every bullet counts).
`Tests/fixtures/rituals/standup-dates.json` holds the query, line for line, and the parse of an answer
into the two maps: an abbreviated hash, a missing object, an oid that is not the hash, a label that routes
to no worker, the earliest of a label and an assignment, and a timeline with neither.

Known gap: [The terminal's standup dates a commit from one repository, the page from every repository of the Space](../KNOWN-GAPS.md#the-terminals-standup-dates-a-commit-from-one-repository-the-page-from-every-repository-of-the-space).

### The two sources, joined

**Issues and cards**. Both are records of work done: the card is the job record, the tracker the
product record. A GitHub Space that is `active` reads BOTH -- its issues, and the CARDS in its own
`current/` and `archive/` in the hub -- joined on the id. A Space with no tracker address, or one whose
status is `local` or `archive`, has only its cards, so the ritual happens whatever the board is made
of. Which source a Space gets is one pure rule of its address and status (`Get-P20StandupSource` in
`Scripts/Standup-Rules.ps1`, `standup_source` in `agent/solitaire/standup.py`):

| The Space | Source | What you see |
| --- | --- | --- |
| GitHub, `active` | `both` | the standup above, joined with the Space's cards ([below](#the-join)) |
| no address (any status), or GitHub `local` / `archive` | `cards` | the cards' standup ([below](#the-cards-alone)) |
| Azure DevOps (any status) | `none` | the chair's lines and `Tracker  Azure DevOps is the human team's board, ...` (`rituals.text.adoTracker`, D-TA19) -- no card is read |

The module itself is on only in a Space answered *With agents* -- a GitHub Space -- so the cards
source is what a GitHub Space that is still `local` reads, and what `-Space <slug>` (or `?space=`) reads
for a Space with no address while you stand in one that works with agents. A Space with no tracker, as the
Space you are in, answers *Alone* and has no standup of its own. `"issues"` is what the issues fill says
on its own; no Space chooses it any more, and an agent that predates the join still answers it.

**Which cards a standup mentions.** Every card in play, unless it is checked not billable: a card that
says `**Billable:** no` (`stamps.billable`, written by `Billable -No`) is not a standup row and adds
nothing to one -- the rule Daily applies, read by the same reader (`card_billable` in
`agent/core/parsers.py`, `Test-P20CardBillable` in `Scripts/Get-PromptFileStatus.ps1`). No line means
billable.

#### The join

The join is keyed on the card's id, by the one id rule (`Resolve-CardName.ps1`, `card_id()`): a tracker
number, or an id of the card's own.

**One join, one billing filter, and who applies it.** Every reader that joins a card to its GitHub issue does
it through ONE helper, and the helper does not ask about billing: `Join-P20CardsToIssues`
(`Scripts/Resolve-CardName.ps1`) and `join_cards_to_issues` (`agent/core/parsers.py`), over the one id rule,
`Get-P20CardIssueNumber` / `card_issue_number` -- an id of ASCII digits, written as the number is, that an
issue of the read has, to the whole signed 64-bit range the card-id rule accepts (the helper reads an id past 2147483647 like any other, and its keys are `[long]` in the CLI; the readers around it still take an issue number as 32-bit, which is GitHub's own range); a short id (`K7M2`) names no issue. Whether a not-billable card counts is a separate,
named step, the billing filter -- `Select-P20BillableCards` (`Scripts/Get-PromptFileStatus.ps1`, beside
`Test-P20CardBillable`) and `billable_cards` (`agent/core/parsers.py`) -- which a reader calls, or does not,
on purpose:

| Reader | Applies the billing filter | Why |
| --- | --- | --- |
| The standup (`Get-P20StandupCardsInPlay`, `cards_in_play`) | yes, before the join | A not-billable card is not a standup row and adds nothing to one -- Daily's rule |
| The suggestion (`Get-P20SuggestionItems`, `suggest_items`) | yes, for the issue's lane only | A not-billable card still joins, so it is never an item of its own beside its issue; the issue's lane comes from the billable cards that name it |
| The Corner's closed list (`Get-P20CornerClosed`, `corner_closed`) | no, on the join | The issue stands for the card, billable or not; the closed list's own billable checks are on the items no issue stands for |
| Releases (`Invoke-P20ReleasePlan`, CLI only) | no | It reads what shipped: "not billable" is about cost and time, not about what a release held |

`Tests/fixtures/rituals/card-issue-join.json` pins the table, from both halves for the first three and from
`tkTestToolkit -Releases` for the last (Releases has no Python half).

| The card | In the standup |
| --- | --- |
| its id is the number of an issue in the read | **ONE row, the issue's** -- title, labels, milestone and slot are the tracker's, placed as the issues fill places them. **Who reports it is the card's**: the member its agent names, else the engineer ([where the members come from](#where-the-rooms-members-come-from)), never the issue's worker label. The card adds what only it knows: its lane (`links[]`: `number`, `id`, `lane`, `path`; the lane read the way `Status` reads it, Done in `archive/`) |
| ... archived, and the issue is open | the issue's row, and one `Check` line: `#<n> <title> -- the card is archived, but the issue is still open.` (`rituals.text.checkCardArchived`) |
| ... in `current/`, and the issue is closed | the issue's row, and one `Check` line: `#<n> <title> -- the issue is closed, but the card is not archived.` (`rituals.text.checkIssueClosed`) |
| ... the issue is open with no worker label, so the issues fill gives it no slot at all | the card -- when it is itself in `current/` -- is **its own row**, reported by the member its agent names or **under you**, in the slot its lane maps to, exactly as a card of its own is (the next row): named by its id, `Today  160 Fix the loader with no route` for a card in progress, and on the walk too in Code Review. It is one row, never two, and the link is still in `links[]`. A routed issue's card is unaffected: it follows its issue |
| an id of its own, or a number the read has no issue for | **its own row**, reported by the member its agent names, else **under you**: one tile labelled with the Space's slug and named for it, in the slot its lane maps to ([the cards alone](#the-cards-alone)), after the worker tiles. The tile is the engineer and is always there: with no card to say it is idle, as a labelled worker with nothing routed is. Its Code Review cards follow the issues on the walk |
| not billable | nothing |

**When the two disagree, it is said, and nothing is written.** The `Check` lines (`checks[]`, by issue
number) come after the worker tiles in every grain -- the detail as rows under the `Check` label, the
work grain and the brief as `Check: <sentence>` lines -- and `Route` stays the one write, to the
tracker. Rounds share an id (`-r1`, `-r2`): the one in `current/` is the card, else the archived one closed
last, so an earlier round is never "archived while the issue is open". With no card in play the joined
standup is the issues' alone, byte for byte; with the tracker not answering it is the `Tracker` line and
no card. Daily is unchanged. The texts of a standup change only where a card is in play: an issue with no
card reads as it did.

```text
  Check      #142 Port the cast atoms -- the card is archived, but the issue is still open.
  Check      #143 Rename the slug -- the issue is closed, but the card is not archived.
```

`Tests/fixtures/rituals/standup-joined.json` holds the shapes -- a linked card and an open issue, a linked
card archived while its issue is open, an issue closed while its card is in `current/`, a card in progress
whose open issue has no worker label (with its detail, work and brief goldens), a card of its own,
an issue alone, a not-billable card -- and all of them on one day, and the three of
[what moved](#what-moved-and-the-window). Its goldens (`standup-joined-<case>.txt`, `.work.txt`, `.brief.txt`) --
and `standup.json`'s and `standup-cards.json`'s -- are generated by
`python3 Tests/regenerate_joined_goldens.py` (Windows: `py -3`; `--check` to compare) and never typed. Both suites assert
every row.

#### The cards alone

A card's state is the card rules' own ([`docs/hub/cards.md`](../hub/cards.md#state-is-derived-never-stored)),
read the way `Status` reads it, and it maps to a slot like this:

| The card | Slot |
| --- | --- |
| in `archive/`, its `**Closed:**` day in `[since, asOf]` (compared as days) | **yesterday** |
| in `current/`, In Progress | **today** |
| in `current/`, Code Review | **today**, AND the walk queue -- the local form of "what waits on you" |
| in `current/`, Active | nowhere -- not started |
| in `archive/` with no `**Closed:**` line, or closed before `since` | nowhere |
| a file the one id rule finds no id in (a dated PR-comment record, a note) | not a card; skipped |
| a card that says `**Billable:** no` | nowhere -- not a standup row |

**The engineer, and whoever the cards name.** A local Space has no worker labels, so a card is reported by
the member its agent names -- its `**Agent:**` line, else an older card's Assigned worker; no trailers,
since nothing here reads the tracker -- else by the engineer
([where the members come from](#where-the-rooms-members-come-from)). With no card naming anyone the standup
has one tile, the engineer's: labelled with the Space's slug and named with its display name (the slug
when it has none). `blockers` is always
empty -- a card carries no walk label -- and a day with nothing in either slot is two made-up items
(the same two made-up items, picked by the tile's position among the workers -- the first, so `nothing[d mod len]` and `nothingToday[d mod len2]`). The engineer takes the first seat, and invented cast members fill the others the Space's size counts ([the team size](#the-team-size-who-is-in-the-room)). Within a slot, cards are in file-name order. **The text
is the same rendering**, with the card's id (what `Get-P20CardId` returns: `K7M2`, `139` -- the id every
verb takes) where an issue has `#<number>`, and no link:

```text
Standup -- Friday 2 October 2026
"Can we not adjust scope."

Waiting on you
  Walk       139 Write the docs
  Walk       144 Read the board

Widgets
  Yesterday  198 Fix the export
  Yesterday  Q3R9 Photo import
  Today      K7M2 Wire the board
  Today      139 Write the docs
  Today      144 Read the board
  Blockers   no blockers

"Let's circle back."
```

A card's title is its heading's: the part after the first colon when the part before it ends with the
card's id (`# Task 139: Write the docs` is `Write the docs`), else the whole heading, else the filename.
`Tests/fixtures/rituals/standup-cards.json` holds the mapping, the source rule and the title rule as
tables, with `standup-cards-<name>.txt` beside it; both suites assert every row.

### The work grain

**Two views, two registers of detail** (D-TA20). The text above is the
ledger: every item, every number, every link -- right for exploring, and nobody can give or hear a
standup like that. The ritual speaks at the grain of the WORK: each worker's slot items are grouped by
what they belong to, and each group is one phrase with the count behind it. Sixteen issues become a
few sentences. No model groups anything: every noun is a milestone's title, a design card's name, a
card's type or the titles' own words, and every count is derived (the real register's rule). The rule
is one, in both halves (`Group-P20StandupWork` and `Format-P20StandupWork` in `Scripts/Standup-Rules.ps1`,
`group_work` and `render_work` in `agent/solitaire/standup.py`), held by `Tests/fixtures/rituals/standup-work.json`:

| Step | An item belongs to | `by` |
| --- | --- | --- |
| 1 | its milestone's title | `milestone` |
| 2 | the design card its body names: a `> GitHub:` thread of up to nine digits (`rituals.workThreadRegex`), named by that issue's head when the read has it, else `#<n>`; else a `design/<note>.md` (`rituals.workDesignRegex`), its stem title-cased (`team-agile` is `Team Agile`) | `design` |
| 3 | a card's type, from its heading (`# Task 139: ...` is `Task`) -- a card's row only | `type` |
| 4 | what is left in the slot, by the titles' common stem: each title's head (`rituals.workHeadRegex` -- a one-word tag like `Bug:` dropped, cut at ` -- ` or `: `); heads that share their first two words or more group under the words they all share (`Design lifecycle L1: ...` and `Design lifecycle L2: ...` are `Design lifecycle`), a trailing small word (`rituals.workSmallWordRegex`: `the`, `of`) not counted; a head alone names itself | `stem` <!-- markdownlint-disable-line MD038 -- the span shows a separator with the spaces the pattern cuts at --> |

Groups with the same name, ignoring case, are one group, named as first seen -- so a milestone and a
design card both called Team Agile are one. Most items first; a tie keeps the slot's order. A group's
phrase is `rituals.text.work<Slot>` for the slot's first group (`{name}, {n} closed` for yesterday,
`{name}, {n}` for today, `{name}, {n} to walk` for blockers and the walk queue) and `workGroup`
(`{name}, {n}`) for the rest; `{n}` is `rituals.numberWords[n]`, digits past twelve. The queue's kinds
are grouped the same way. The phrase is the group's data; what the work text SAYS is the groups spoken
as prose ([the prose](#the-prose)). It keeps the long form's frame -- the title, the chair's
lines, the `Tracker` line when nothing answered -- with one line for the queue, one turn per worker
PRESENT today ([the team size](#the-team-size-who-is-in-the-room): an absent worker has no line) and
the chair's own turn last; an empty slot beside a filled one says its fixed line, and a worker with
nothing at all says its two made-up items ([the prose](#the-prose), "The round of the room"). This table's
`friday` case, in a room of nine:

```text
Standup -- Friday 2 October 2026
"Can we not adjust scope."

Waiting on you to walk #<n>, Verify the Studio tab draws on the PC. Also to walk one in Phase 6: #<n>, Verify the clock fix on Windows. Also to walk #<n>, Verify the clock on Windows.

Fable: Good morning. Yesterday I closed two in Design lifecycle (#<n>, #<n>). I also closed #<n>, Rename the slug. Today I'm on two in Team Agile (#<n>, #<n>). I'm also on two more: #<n> and Design lifecycle L3. Blocked on #<n>, Verify the Studio tab draws on the PC. That's it for me.
Opus: Good morning. Yesterday I closed three in Team Agile (#<n>, #<n>, #<n>). I also closed one in the Studio: #<n>, Count the foyer rows. Today I'm on two in Team Agile (#<n>, #<n>). No blockers. That's it for me.
Sonnet: Good morning. Yesterday I took a course module on the cloud platform. Today I'll set up the password manager on my phone. No blockers. That's it for me.

Good morning. Yesterday I watched a couple of React tutorials to get my head into the new stack. Today I'll walk #<n>, #<n> and #<n>. No blockers. That's it for me.

"Let's circle back."
```

The room here is nine, so five invented cast members speak between Sonnet and the chair, each with two
made-up items of its own ([the team size](#the-team-size-who-is-in-the-room)); their lines are left out above.

**The grain is configurable** (`rituals.grains`: `detail`, `work`, `brief`): `Standup -Grain <grain>`
in the terminal (`detail` the default, `brief` the same as `-Brief`), a per-browser setting on the page
(detail the default), and the played view always plays at `work`. The response carries the grouped
form as `work` beside `text` and `brief`; `standup-work-<case>.txt` are the goldens of its text, and
`standup-team-<case>.work.txt` the goldens of a round with an absent worker. A model
may DRESS a worker's sentence for the stage, never add to it ([the agentic layer](#the-agentic-layer)).

**Triage's rule**, read the same in both halves (`Scripts/Triage-Rules.ps1`, `agent/solitaire/triage.py`),
held by `Tests/fixtures/rituals/triage.json`:

| Rule | Reading |
| --- | --- |
| which issues | the OPEN ones; a closed issue in the read is read past |
| the groups | by milestone title; the group with NO milestone first (when it has any), then the milestones by open count, most first, a tie by title (ordinal) |
| inside a group | by number |
| worker, size | the issue's FIRST worker label (the standup's rule); the label is the size, the name is the worker |
| severity | the first of the issue's labels, in its own order, that `ceremonies.json` names a severity |
| deep water | the issue carries `deepWaterLabel` |
| case | every label above is matched ignoring case, as GitHub's label names are, and answered as the configured name: `P2` reads as `p2`, `Opus` as the size `opus`, `Deep-Water` as deep water; a label that only contains a name (`sev22`) matches nothing. Both halves hold it to the `label-case` case of the shared table |
| earlier spelling | a severity label in its earlier spelling (`sev2`) reads as the configured one (`p2`): see [the priorities](#the-priorities-p1-to-p4-and-the-names-they-had) |
| routed | carries a worker label; `unrouted` is `open - routed` |

### The priorities: p1 to p4, and the names they had

Triage's severities are priorities: `p1` (blocks work, fix first), `p2` (fix soon), `p3` (fix when convenient)
and `p4` (someday), in `Config/ceremonies.json`'s `triage.severities`, each with its colour and description
under `triage.labels`. The names are the ceremony's, so a team that wants others edits that one row.

**They were `sev1` to `sev4`, and a card or an issue that still says so keeps reading right.** The row carries
`triage.formerly`, a map of each configured name to the spelling it had before (`"p1": "sev1"`, through
`"p4": "sev4"`; a name with no entry had none, and a row with no map reads the configured names only). Every
reader that matches a severity applies it -- the issue's labels and a card's `Tags:` line alike, in both halves
(`Get-P20TriageLabel`, `configured_label`) -- so a label in the earlier spelling, in any case, is answered as
the configured name: `sev2` and `SEV2` read as `p2`. The map's own names are compared ignoring case too, and
answered as the row spells them. The first label that is either spelling wins, in the issue's own order. A tag
that names neither is untouched. The agent hands the web the configured names only: the labels of
`GET /api/work-items` and of an issue's page say `p2` where GitHub says `sev2` (an issue that carries both
spellings is served the one `p2`), so no page matches an earlier spelling itself.

**Only the configured name is written.** `Route -Priority` takes either spelling (`-Severity` is another name
for the switch) and adds the configured one (`-Priority sev2` adds `p2`), and removes the priorities the issue
carries in either spelling, so a `sev1` label the issue wore leaves with it. `EditItem -AddTag` and
`-RemoveTag`, which the issue page's picker sends, follow the same rules through the same helpers
(`Scripts/Triage-Rules.ps1`): a priority added is written as the configured name and created from the row's
colour and description where the repository lacks it, and one removed is taken off in whichever spelling the
issue carries, and not asked of `gh` when it carries none. The Triage page sends the configured names. A
repository's old `sev1` to `sev3` labels are not renamed or deleted -- that is the repository's to do on
GitHub. `Tests/fixtures/rituals/severity-names.json` is the one table both halves read
(`tkTestToolkit -Triage`, `Tests/test_triage.py`): each name, each earlier spelling, case variants, a tag that
is no severity, and a row's own spelling of the map.

```text
Triage -- toolkit

No milestone -- 2 open, 1 routed, 1 unrouted
  #<n> Split the drawer  (--, p2)
  #<n> Port the cast atoms  (Opus, p3)

Phase 6: ledgers -- 3 open, 2 routed, 1 unrouted
  #<n> Re-plumb the bridge  (Fable, p1, deep-water)
  #<n> Ledger counts  (--, --)
```

No open issue prints `Nothing is open.`; no tracker prints the standup's `Tracker` line. The words are
`ceremonies.json`'s `triage.text`; the goldens `triage-<name>.txt` are the law.

### The prose

**Standup language from the issues' facts** (the spec's D-SA10). "what is said
going around the room is not proper standup language and needs standup prose generated from the issues".
The work grain fixes the GRAIN; the prose fixes the REGISTER. After the grouping, a sentence step speaks
each group as one standup sentence -- a grammar over the groups, no model. One rule in both halves
(`Get-P20StandupProseSentence` in `Scripts/Standup-Rules.ps1`, `prose_sentence` in
`agent/solitaire/standup.py`), held by `Tests/fixtures/rituals/standup-prose.json`. A sentence is
`rituals.text.proseSentence` (`{lead} {body}.`):

| Part | Which | Words (`rituals.text`) |
| --- | --- | --- |
| lead | a slot's (or queue kind's) first group | `proseYesterday` "Yesterday I closed", `proseToday` "Today I'm on", `proseBlockers` "Blocked on", `proseWalk` "Waiting on you to walk" (`proseDecide`, `proseLook` beside it) |
| lead | every group after it | the same key with `Also`: "I also closed", "I'm also on", "Also blocked on", "Also to walk" |
| body | a group of one whose name IS its item's clause (a stem group, mostly) | `proseBare`: `{item}` -- `#<n>, Rename the slug` |
| body | a group of one | `prose<Slot>One`, else `proseOne`: `{n} in {name}: {item}` -- `one in the Studio: #<n>, Count the foyer rows`; today's is `proseTodayOne`, `{name}: {item}` -- `the Studio: #<n>, the archived-repository mark` |
| body | a group of more | `prose<Slot>Many`, else `proseMany`: `{n} in {name} ({refs})` -- `two in Team Agile (#<n>, #<n>)` |
| item | the one item of a group of one | `proseItem`: `{ref}, {clause}` -- the ref (`#<n>`, or a card's id) and the title TRIMMED TO ITS CLAUSE: its head by `rituals.workHeadRegex` (a one-word tag dropped, cut at ` -- ` or `: `), as written <!-- markdownlint-disable-line MD038 -- the span shows a separator with the spaces the pattern cuts at --> |
| refs | a group of more | its refs in the slot's order, joined by `proseRefSeparator` (`, `) <!-- markdownlint-disable-line MD038 -- the span shows a separator with the spaces the pattern cuts at --> |
| fold | today's groups after the first, when there are two or more | ONE sentence, not one a group: the `Also` lead and `proseTodayFold`, `{n} more: {names}` -- `two more: #<n> and Design lifecycle L3`; `{n}` the number of groups, `{names}` their names joined by `proseNameSeparator` (`, `), the last by `proseNameLast` (` and `), and no ref <!-- markdownlint-disable-line MD038 -- the spans show separators with their spaces --> |
| fold | past `rituals.proseFoldNames` (4) of them | `proseTodayFoldCount`, `{n} more designs` -- `I'm also on seven more designs.` |
| close | a worker with something to say and no blockers | `proseBlockersNone`, "No blockers." |
| unsaid | a worker with something to say and nothing yesterday | `proseYesterdayWorked`, "Yesterday I worked on {refs}." -- the open items it worked inside the window, named as the chair names its walks; past `proseFoldNames` (4) `proseYesterdayWorkedMany`, "Yesterday I worked on {n} items."; with none, `proseYesterdayNone`, "Yesterday I picked up where I left off." |
| unsaid | a worker with something to say and nothing today | `proseTodayNone`, "Today I'll pick up the next item from the board." |
| turn | every speaker's status, a worker's or the chair's | `turnOpen`, "Good morning.", before its sentences; `turnClose`, "That's it for me.", after them |

**The also-ons fold** (D-SA9: a group and a count, never a list). A worker on eight things
today would otherwise say "I'm also on ..." seven times, and the bubble outgrows its tile. So today's
first group is said as above -- `Today I'm on #<n>, flights.` -- and everything after it is one
sentence: `I'm also on three more: workflow settings, the Studio and card family marks.`, or past four,
`I'm also on seven more designs.` The folded sentence carries no issue numbers; the thought bubble, which
lists the detail behind the sentence, keeps every one. Only a slot with a `prose<Slot>Fold` template
folds, and only `today` has one: yesterday's closes, the blockers and the queue are said a group a
sentence. A dressed stage is handed the folded sentence as one sentence (its facts: the names it says,
the count of its groups, no ref of its own) and holds it to the same guard; nothing else in the dress
changes. `standup-prose.json`'s `folds` table pins the edges -- one, two, four and five groups after the
first, eight in all, digits past twelve, a group named by a thread (`#<n>`), and the slots that never
fold -- and its `eight-groups` case is the worker it was written for.

`{n}` is `rituals.numberWords`, digits past twelve; a name is compared with its clause ignoring case.
Placeholders are filled in one pass, so a title that contains `{n}` is said as written. The queue's
sentences are its kinds' in the ceremony's order, and a queue item routed to nobody is spoken there and
in no worker's line. Every noun, number and clause is the tracker's; every other word is the contract's.

**The round of the room.** Everyone there gives status, in one frame: `Good morning.`, what they did
yesterday, what they will do today, `No blockers.` (or what blocks them), `That's it for me.` Every
member's turn has a yesterday and a today, and the rule is three lines:

- **Real facts where there are any.** A slot with work in it says that work, in the sentences above.
- **A fixed honest line where a slot has none beside a real one.** Nothing today beside a real
  yesterday (it closed something, nothing is in flight) says `Today I'll pick up the next item from the
  board.` Nothing yesterday beside real work says, first, a real fact the fill already holds, if there is
  one: the open items of that member's (today's and the blockers') whose work began inside the window --
  their motion is `started`: a card's `**Started:**` day, else its `**Created:**` day, or on a GitHub
  Space an issue's timeline -- or whose card threads a commit authored inside it, which is known only
  where the dates were read ([what moved, and the window](#what-moved-and-the-window)): `Yesterday I
  worked on #<n>.`, the refs named as the chair names its walks and counted past `proseFoldNames`
  (`Yesterday I worked on five items.`). With no such fact it says `Yesterday I picked up where I left
  off.` An issue merely in progress today is not a yesterday, and a commit nobody dated is not one
  either. A member whose only items are blockers has neither a yesterday nor a today, so it says both
  lines, beside its real blocker.
- **The made-up lists only for a member with nothing at all.** A member with nothing in any slot fills
  yesterday and today with its two made-up items (`status`: `nothing`, then `nothingToday`, which is
  written `Today I'll ...`); no other member ever says one.

`standup-prose.json` holds it from both suites: its `unsaid` table (`prose_unsaid`,
`Get-P20StandupProseUnsaid`), its `itemWorked` table (the real-yesterday fact, `item_worked`,
`Test-P20StandupItemWorked`), and the cases `one-slot` (blockers only, yesterday only, today only),
`worked` (a card's start, a dated commit beside an undated one and one outside the window, five
timelines) and `cards-worked` (a card's start beside commits nobody dated):

```text
Standup -- Friday 2 October 2026
"Can we not adjust scope."

Waiting on you to walk one in Phase 6: #<n>, Verify the export on the PC.

Fable: Good morning. Yesterday I picked up where I left off. Today I'll pick up the next item from the board. Blocked on one in Phase 6: #<n>, Verify the export on the PC. That's it for me.
Opus: Good morning. Yesterday I closed #<n>, Rename the export. Today I'll pick up the next item from the board. No blockers. That's it for me.
Sonnet: Good morning. Yesterday I picked up where I left off. Today I'm on Phase 7: #<n>, Trim the menu. No blockers. That's it for me.

Good morning. Yesterday I watched a couple of React tutorials to get my head into the new stack. Today I'll walk #<n>. No blockers. That's it for me.

"Let's circle back."
```

The room here is nine, so five invented cast members speak between Sonnet and the chair, each with two
made-up items of its own ([the team size](#the-team-size-who-is-in-the-room)); their lines are left out above.

Each speaker's line opens with its name: the chair
calls each member by name, in seat order -- the engineer, the labelled workers with work, the idle
ones, then the invented cast members ([the team size](#the-team-size-who-is-in-the-room)) -- and the
member answers. The chair gives its own status
LAST, in the same frame and in its own first person, and never says the board's sentences again: the
opening line has already read the queue (D-TA6), so the chair says what it did and what it will do.
Its **yesterday** is what you walked: the issues carrying `verify-close` that were CLOSED inside the
window (`chair.walked`, the issues read the fill already holds -- no other call),
`Yesterday I walked #<n> and #<n>.` (`text.chairYesterday`, the refs joined as a name list; past `proseFoldNames` of them
the count, `Yesterday I did five walks.`). With nothing walked it is a made-up line, `nothing[(d + n)
mod len]`, `n` the number of members -- the record's and the invented cast members' -- so the place
after the last, and it is never a member's line that day. A cards Space has no walk to close (its walk is a card in Code Review), so its chair's yesterday is
always the made-up line. Its **today** is what waits, kind by kind in the ceremony's order:
`Today I'll walk #<n> and #<n>, and decide #<n>.` (`text.chairToday` over `text.chair<Kind>`, each
kind's refs in its groups' order, the clauses joined by `chairClauseSeparator` and the last by
`chairClauseLast`; past `proseFoldNames` refs a kind is counted, `do seven walks`), or with nothing
waiting `Today I'll keep the board moving.` Then `No blockers.` and `That's it for me.` The chair's
words never say "you". The chair's turn has no name before it, as its opening and closing lines have none. The response carries the
sentences -- `work.queueProse`, each work row's `prose` (the turn) and `work.chairProse` -- and
`work.text` is them: one line for the queue (or `Nothing is waiting on you.`), one a worker, then the
chair's turn:

```text
Standup -- Friday 2 October 2026
"Can we not adjust scope."

Waiting on you to walk two in Phase 6 (#<n>, #<n>). Also to walk #<n>, Verify the Studio tab draws on the PC.

Fable: Good morning. Yesterday I picked up where I left off. Today I'm on the Studio: #<n>, the archived-repository mark. I'm also on #<n>, Rename the slug. Blocked on #<n>, Verify the Studio tab draws on the PC. That's it for me.
Opus: Good morning. Yesterday I closed two in Team Agile (#<n>, #<n>). I also closed one in the Studio: #<n>, Count the foyer rows. Today I'm on two in Team Agile (#<n>, #<n>). No blockers. That's it for me.
Sonnet: Good morning. Yesterday I took a course module on the cloud platform. Today I'll set up the password manager on my phone. No blockers. That's it for me.

Good morning. Yesterday I watched a couple of React tutorials to get my head into the new stack. Today I'll walk #<n>, #<n> and #<n>. No blockers. That's it for me.

"Let's circle back."
```

The room here is nine, so five invented cast members speak between Sonnet and the chair, each with two
made-up items of its own ([the team size](#the-team-size-who-is-in-the-room)); their lines are left out above.

`Standup -Grain work` prints it, the page's Work grain shows it (each `#<n>` linked, as in the detail
text), and the played view speaks each sentence as a `Say` line. `standup-prose.json`'s `sentences`
table pins every shape row for row -- one item named or bare, several, the first group and the rest, each
slot and the walk queue, a count past twelve, a clause found by its head -- its `chairYesterday` and
`chairToday` tables the chair's two sentences, row for row (none walked, one, two, `proseFoldNames` and
one past it; each queue kind, several kinds, a crowd counted), its `unsaid` and `itemWorked` tables
the fixed lines and the real-yesterday fact -- and its nine cases (`friday`, `quiet`, `no-tracker`, `cards`,
`eight-groups`, `walked`, `one-slot`, `worked`, `cards-worked`) the sentences, the chair's turn and the goldens
`standup-prose-<case>.txt`: closed and in review (a walk; a card in Code Review), a blocked item, a
queue item routed to nobody, a worker with nothing to say, a slot with nothing beside one with
something, a queue with nothing, walk items closed in the window (`walked`, the one case whose chair has a
real yesterday), and a yesterday said from work begun or committed in the window (`worked`, `cards-worked`).

### The agentic layer

**A model dresses the prose, and may never add a fact** (D-SA11). "use proper stand up language -- 'wire-up', 'plumbing for',
'smashed 10 bugs'." The prose above is the FLOOR and the fallback; in the agent only, after the read,
`dress_standup` (`agent/solitaire/standup.py`) hands each worker sentence that speaks a group to the model
-- through the provider profile every model call uses (`agent/core/model.py`: the model is `ai.model`,
the key `ANTHROPIC_API_KEY` from the environment) -- and gets one sentence back per group, in the first
person, in the register's words. Each one is held by **the guard**; the first check it fails is the
reason the prose sentence is said instead. Nothing else changes: `text`, `brief` and `work` (its `text`
included) are byte for byte what they were, the register stays `real` -- dressed facts are still facts --
and the response gains `spoken` beside `work`, which the played view reads when present.

What the model is given, per sentence (`dress_facts`): an `id`, the worker's name, the slot, the prose
sentence (`floor`), the group's `name`, `count` and `refs`, each ref's title, and `kinds` -- how many of
the group's items are bugs or features: an issue is of a kind when it carries the kind's label (matched ignoring case), a card when
its type is the kind's type (`Config/ceremonies.json` `standup.kinds`: `bug`/`Bug` is bugs,
`enhancement`/`Feature` is features). Its vocabulary is the `verbs` family of
`Config/standup-vocabulary.json` ("wired up", "plumbing for", "smashed", "landed", "chased",
"unblocked") -- the only family it is shown: never `fakeWork`, `excuses`, `nothing`, `nothingToday` or `phrasebook`, and a test says
so. Not dressed: the queue's sentences and the chair's turn (the chair's, not a worker's first person), the
turn's frame (`Good morning.`, `No blockers.`, `That's it for me.`), a slot's fixed line and the
yesterday said from work in the window (no group speaks them), an idle worker's made-up items. A
fact's `id` is the worker's label and the sentence's place in its turn (`opus/1`; place 0 is the opener).

**The guard** -- `dress_guard` in the agent, `Test-P20StandupDress` in `Scripts/Standup-Rules.ps1`, one
rule held by `Tests/fixtures/rituals/standup-dress.json` from both suites. The checks are `consts.json`
`rituals.dressGuards`, in the order they run:

| Guard | Refuses a sentence that |
| --- | --- |
| `empty` | is blank, or more than one line |
| `ref-added` | says a ref (`dressRefRegex`: an issue's `#n`, or a card-id-shaped word like `K7M2`) that is not one of the group's -- `and #<n>` |
| `ref-dropped` | leaves out a ref of the group |
| `number` | says a number (`dressNumberRegex`, or a `numberWords` word) that is not the count, a kind count, or a number in the facts' own words ("Phase 6") -- "four" for three |
| `count-dropped` | is about a group of two or more and does not say its count |
| `kind` | says a kind ("bug", "features") the group has none of, or after a number that is not that kind's count -- "smashed three bugs" when one of the three is a bug |
| `name-dropped` | leaves out the group's name (a group of one named by its own clause may re-say the clause) |
| `name` | says a capitalised word (`dressNameRegex`) that is not sentence-initial, not the first person's `I` (`dressPronounRegex`), and not a word of the facts -- an invented milestone or card |

The line between WORK and COLOUR is the issue's (the owner's comment: "ate 20g of protein and smashed 10
bugs"): anything that names work -- a number, a ref, a name, a kind count -- must be in the facts; the
persona's colour is not checked, because a number glued to a unit (`20g`) is no number and a lowercase
word is no name. `Ate 20g of protein, then I wired up three in Team Agile (#<n>, #<n>, #<n>).` stands.

**When no model answers, the prose stands -- never silence.** No key (or no SDK): the profile's stated
decline (`No model key: set ANTHROPIC_API_KEY ...`, the sentence the 412s of the other model routes
carry) is written to the usage log as `INFO`, `spoken` is null, and the stage speaks `work`. A model that
fails, or takes longer than 30 seconds, is a `WARN` line and the same null. A reply that is not a JSON
object of id to sentence is every sentence refused. **A sentence is re-dressed only when its facts
change.** The reply is kept by a hash of the model id, the register and the facts -- each sentence's
prose among them -- in memory (sixty-four standups) and on disk in the agent's cache (`core/disk_cache.py`,
under `standup-dress-1/`), so the same facts are dressed once, an agent restart asks nothing it has asked
before, and a changed fact or a changed `ai.model` asks again. The guard runs on a kept reply exactly as on a
fresh one: a kept sentence the guard now refuses is the prose. A decline or a failed call is not kept. The model's words are never pinned by a test; the guard and the prompt are the contract, and no
test calls a model -- the route's tests stub it unavailable by default.

The gate is the house's: `features.solitaireAgile` (the route) and the key. No new switch and no new
surface: the key's row in the `Opt in by configuration` inventory (`ANTHROPIC_API_KEY`, "AI code review")
names the dressed standup among what the key turns on. The CLI never calls a model: `Standup -Grain work`
prints the prose, and the guard is in the CLI so the contract is held from both halves.

**Where the dressed text shows, and why only there**. The dress is the played view's alone, on
purpose. The guard checks a single worker sentence against the facts of the one group it speaks; it has no
rule for a whole standup. So `spoken` holds only those sentences, and everything that carries the standup as
a document keeps the derived prose, which is true by construction:

| Surface | Reads | Why |
| --- | --- | --- |
| The played view (the stage) | `spoken` for a worker the model dressed, else `work` | a sentence is heard once, in the register, and a refused one costs nothing |
| The page's Work grain, Copy, `Standup -Grain work` | `work` (the prose), never `spoken` | they are the record a person pastes or a script reads, so they must be the same words on every machine, key or not; the CLI calls no model |
| The queue's sentences, the chair's turn, the turn's frame, a slot's fixed line, an idle worker's made-up items | the prose, always | they are never sent to the model |

What turns the dress off, and what the reader sees then. In each case the stage speaks the prose, and the
standup is complete and correct; nothing on screen says a dress was skipped.

- **No model key** (or no SDK): `spoken` is null for the whole standup. The reason, the profile's decline
  sentence, goes to the usage log as `INFO` and nowhere else; `GET /api/env`'s `anthropicConfigured` is the
  one place the response side says whether a key is there. A model that fails or takes over 30 seconds is the
  same null, with a `WARN` line.
- **The guard refuses a group's sentence**: only that group falls back to the prose, and the others in the
  same standup stay dressed. `spoken.refused` counts them, but the stage does not show the count, so a played
  standup can mix dressed and plain sentences.
- **A persona's proper noun**: the `name` guard reads a name by its capital, so a capitalised word that is
  not in the facts ("Dev-Hero") is refused as an invented name and that group is said as prose. Lower-case
  colour ("ate 20g of protein") passes.

## The tests

| Suite | Holds |
| --- | --- |
| `tkTestToolkit -Rituals` | every case of `Tests/fixtures/rituals/standup.json` and of `standup-cards.json` (the cards alone: the one worker's slots and the walk queue by card id, the source and title tables, the card reader over real folders, a not-billable card nowhere) and of `standup-joined.json` (the two sources joined: every shape's walk, each worker's slots by ref, the `Check` lines and the links, the together case's detail, work and brief goldens and their JSON round trip, no card in play reading as the issues alone, the tracker down, rounds of one id; what moved: each item's motion and commits, the counts per worker and in total, the counts and window cases' goldens, the window rule and the hash rule in words) -- `since`, the day of the year, the chair's two lines, the queue, each worker's slots by number, `empty` and the two made-up items (`status`, and `excuse` its first, by the tables' `nothingIndex` and `nothingTodayIndex`) -- and the rendered text against `standup-<name>.txt` and the chair's reading against `standup-<name>.brief.txt`, byte for byte, with `Standup -Brief` typed in a fresh shell printing that reading alone and `-AsJson` carrying it; the same object read back from JSON rendering the same text; no `fakeWork` line in any case; no `nothing` or `nothingToday` line holding a word of `standup-nothing-banned.json` (#451, the same list both suites read), each family more than one line with none twice, no sentence in both, and their lengths sharing no factor; `-AsJson` carrying an idle worker's `status` pair; off is no verb, no function, no bridge entry and no `Menu -All` line; **`Standup` typed in a fresh shell** with only this package's manifest and `gh` stubbed as a function answering the friday case: the text the rule renders for now, the queue, the blocks, the window, `-AsJson` round-tripping to the same text, `gh` failing and an ADO Space each a `Tracker` line with exit 0 (ADO's the contract's sentence; every row of `tracker-reasons.json`, the same rows the agent asserts, its line from its key and from the reader that words it), a local Space filling from its scratch cards line for line with `source: cards` in `-AsJson`, the GitHub Space with `source: both` and, with scratch cards in its folder, the joined standup line for line (a card of its own under the Space's tile, a `Check` line for a card whose issue is closed, a not-billable card nowhere, the hub untouched), an undeclared `-Space` a stated refusal, `-Since` widening yesterday (an issue closed a month ago said, closed; the brief's counts line naming the day) and a day after today, a word that is not a day and `-Since -Remind` each a stated refusal, `-Help`, and the hub untouched; the work grain over `standup-work.json`, the same rows `Tests/test_rituals.py` asserts -- every group (name, `by`, count, refs, phrase) of the queue and of each worker's slots, the `heads`, `keys`, `types` and `counts` tables, `standup-work-<case>.txt` byte for byte and again after a JSON round trip, `Get-P20StandupGrainText`; the prose over `standup-prose.json`, the same rows the agent asserts -- every `sentences` row, each case's queue sentences, each worker's turn in order, the chair's own turn (`chair`), in its own voice -- every `chairYesterday` and `chairToday` row, `chair.walked`, never a queue sentence again and never "you" -- and each idle worker's turn (its two made-up items in the frame), `standup-prose-<case>.txt` byte for byte and again after a JSON round trip; the dress guard over `standup-dress.json`, the same rows the agent asserts -- every row's reason, every group's prose sentence passing its own guard, every guard of `rituals.dressGuards` with a row, the `verbs` family and the two `kinds`, and the reply that names a ref the group lacks keeping the prose for that group; and typed, `Standup -Grain work` printing the rule's work text for now and `-AsJson` carrying it, `-Grain detail` the standup as it always printed, `-Grain brief` the same as `-Brief`, and a word that is not a grain or `-Brief -Grain work` a stated refusal |
| `Tests/test_rituals.py` | the agent's issues, cards and joined fills and the rendering over the same three tables and goldens (the joined goldens also against `Tests/regenerate_joined_goldens.py`'s output); every `nothing` and `nothingToday` line against `standup-nothing-banned.json` (#451) -- no tracker word, more than one line, none twice -- no sentence in both families, their lengths sharing no factor, and the pick by position in the issues fill and the cards tile alike; the work grain over `standup-work.json` -- every group of the queue and of each worker's slots, the `heads`, `keys`, `types` and `counts` tables, `standup-work-<case>.txt` byte for byte, the JSON round trip, the work grain's own phrases; the prose over `standup-prose.json` -- every `sentences` row, each case's queue and worker sentences, the chair's own turn and its `chairYesterday` and `chairToday` rows (never a queue sentence again, never "you", `chair.walked`), every turn in the frame and an idle worker's turn its two made-up items, `standup-prose-<case>.txt` byte for byte, the JSON round trip, the prose's own sentences, no word that is not the contract's or the tracker's; the dress over `standup-dress.json` -- every row, every guard with a row, the rows its issue asked for (a ref the group lacks refused, "20g of protein" kept), the reply that names one, and around it with the model STUBBED: the facts are the workers' group sentences and nothing else, the kinds counted from labels and a card's type, the prompt offering the `verbs` and no other family (`nothing` and `nothingToday` included), a model that answers dressed and guarded, the same groups dressed once, no key / a failing model / a reply that is not JSON all the prose, nothing to dress asking nothing; the route with no key answering `spoken: null` and `work` unchanged, and with a stubbed model `spoken` beside `work` with `text`, `brief` and the register untouched; the route asking `gh` for `milestone`, `body` and `createdAt` and answering `work`; the Agenda (`TheAgenda`) -- what moved once each and dated in the standup's offset, waiting as Active cards, Code Review and routed issues and never In Progress, not billable, unrouted, someone else's or in `backlog/`, a card's face and file, the suggestion's pick first, nothing with no tracker, a cards Space its cards -- and the route carrying `agenda` with every tile's fields; `read_cards` over real folders (with each card's type, body and billable, and its `begun` day and commit hashes); what moved over `standup-joined.json` -- each item's motion and commits, the counts, the counts line opening the brief, the window rule, the hash rule; the route's `?since=` widening the window and a `since` that is not a day before today a 422 naming it; a local Space's route filling from its cards with no `gh` call; a GitHub Space's route joining its cards to its issues (`checks`, `links`, a card of its own on the Space's tile, a not-billable card nowhere, the hub unwritten); an ADO Space's `adoTracker` reason; why the tracker was not read over `tracker-reasons.json` -- every tracker key with a row, each row's line from its key, the `gh` reader over a stubbed `run_read` for every `gh` row and a missing `gh`, and the checks before `gh` (not GitHub, the tier, no repository, a reader that raised); 404 off; one tracker read per minute (QP33): two standups, two triages, and triage after the standup each one read, Refresh and a verb through the bridge reading again, a failed read not kept, an all-states read at its limit not answering for triage, the kept limits the reader's; the dress kept by its facts -- identical facts with no model call, across a restart from disk, a changed fact or model asked again, the guard run on a kept reply |
| `tkTestToolkit -Rituals`, `Tests/test_rituals.py` -- the PM Corner | `Tests/fixtures/rituals/corner.json` from both halves: every row from the raw read through each half's card reader, the join and the window (shape, milestone, remaining, pick, noun, line, command), every shape of `rituals.cornerShapes` reached by a row, the long milestone read whole (and the card model's `sprint` not it), the launch rows (a delegation's command with it off and on, differing in nothing else), and the four `briefs` cases end to end -- `corner-<case>.brief.txt` byte for byte, the Corner the last line, its command the suggestion's where the two share a delegated pick, again after a JSON round trip; typed, `Standup -Brief` ending on the Corner's line; the agent's route carrying `corner` (its fields, a shape of the contract, the brief's last line), none with the Space's switch off and none on an Azure DevOps Space |
| `web/src/modules/solitaireAgile/PmCorner.test.tsx`, `celebrate.test.ts` | the Corner: the line as a sentence (`cornerSentence`'s rows, a hyphen in a name kept), the chevron opening the hand-off for the pick (a card by its id), no chevron for reached or nothing in reach; reached ending in `: see Releases.`, a link that goes to the tab; NO confetti -- not on first sight, not on the transition to reached, nothing marked; the mark held in memory when storage throws |
| `Tests/test_ritual_milestones.py` | `GET /api/ritual/milestones` over `Tests/fixtures/rituals/milestones.json`: gh's rows in and the route's out, `reached` by shape (open, every issue closed with GitHub open and closed, closed on GitHub with one open, empty open and closed -- never reached), due dates with and without, the bar the issues' count (a pull request counted nowhere); the `gh` argv with fields and no `&` or `?`; one read a minute and `?refresh=1` reading again; no space the active one, an ADO Space and tier below 1 a tracker reason with `gh` never asked, `gh` failing a reason and not kept, an unknown Space a 404 naming it, the hub unwritten; 404 off |
| `web/src/modules/solitaireAgile/MilestonesPage.test.tsx`, `RitualPage.test.tsx` | the tab over the same table: the Stats card's order, each bar's value the tracker's closed over total, the due date where there is one, the state words; the award rule as a table (every milestone's state, marked and not -- an empty one never awarded); the award: the first reached with no mark opens its dialog with the title, the line and the gold trophy by its accessible name (the only drawing in the box), one burst at the app's root and NOT inside the dialog, closing it opening the next, then both `awarded` and marked, a new visit no dialog and no burst; leaving mid-award never shows that one again; another Space's milestone its own; reduced motion the dialog and no rain; no tracker, no milestones, the agent away; and the confetti's one caller -- no file but `AwardDialog.tsx` imports `Confetti.tsx`, none but it imports `react-confetti`. The strip: three tabs, each an address; `registry.solitaireAgile.test.tsx` holds the old `/milestones` address redirecting to `/releases`. Dialog queries are awaited and by role, as a screen reader reaches them; a query that says there is no dialog passes `hidden: true`, so it means none in the tree at all |
| `web/src/shell/ConfettiProvider.test.tsx`, and `MilestonesPage.test.tsx`'s "one mount, one hook, one caller" | the root's burst: a throw draws one, a throw while it rains is absorbed, the next throw after it ends is a fresh burst, reduced motion draws nothing, and with no provider the hook is a no-op; the package imported by `shared/Confetti.tsx` alone, the wrapper mounted (as a lazy part) by `shell/ConfettiProvider.tsx` alone, the provider mounted once in `shell/main.tsx`, and `AwardDialog.tsx` the one file that calls `useConfetti()` |
| `tkTestToolkit -Triage` | every case of `Tests/fixtures/rituals/triage.json` -- the groups in order, each group's counts, context and numbers, each issue's worker, size, who, severity and deep-water, the sizes -- and the text against `triage-<name>.txt` byte for byte, again after a JSON round trip; the who rule; `Tests/fixtures/parsers/assigned-lines.json` through `Get-P20CardAssigned` and `Get-P20CardAssignedSeat`; off is no `Triage`, no `Route`, no `-Assign`, no bridge entry; `Triage` typed with `gh` stubbed (who: `me`, `@<login>`, `nobody`); **`Route` typed with `gh` stubbed as a function that writes down every call**: the exact `gh issue edit` argv for each switch, alone and all four in order, `-Assign me` (`--add-assignee @me`, and under `-WhatIf` printed and not made), `-Assign <size>` the `-Size` write byte for byte, `-WhatIf` writing nothing, the two moves printed, every refusal exit 2 with one `Error:` block and no write, the hub untouched; `-Assign` on a card -- the `**Assigned:**` line above `**Created:**`, LF and CRLF kept, no BOM, an unchanged card not written, the sizes from the repo, a local Space's card taking `-Assign me` alone, and its refusals (a size with no repository to read labels from among them); `Route -Seat` by a table over a scratch `org.json` -- a known seat, the per-Space seat, a position of one seat, the owner's seat (`--add-assignee @me`, every size removed; a model's seat removes `@me`), a `-Size` that agrees, and a severity and a milestone in the same call -- each the exact `gh issue edit` argv, a single write for `-Seat` alone, and the issue's card's `**Assigned:** <size\|me> (seat <address>)` line above `**Created:**` read back by both readers (LF in `current/`, CRLF in `backlog/`, no BOM), `-WhatIf` writing nothing, a re-route each way leaving one answer, a later write that fails naming the card line not written, an issue with no card routed and said, and sixteen refusals (an unknown position or seat, a vacant seat, a person's seat, a pool, several seats none serving the Space, a model the map does not know, a family that is no worker label, `-Seat` with `-Assign` or a disagreeing `-Size`, a card id, two cards, a local Space, no `org.json`, an unreadable one) each exit 2 with no write and no card touched |
| `tkTestToolkit -Releases` | the rule over a table -- what a release tag is, tags by version, a version too large to parse skipped, which hashes stand for a card (`Land`'s squash bullets first, their writer and reader agreeing, else the other bullets the clone has) and the latest of their earliest releases, a fresh `current/` card beside an archived one of its name kept as two, a tag's cards; and `Releases` typed in a fresh shell over a scratch clone built with git (a lightweight, an annotated, an `-rc` and a non-release tag) and a scratch hub: the text and `-AsJson` card by card, a squash hash the clone lacks falling to a bullet, a card whose hashes the clone lacks reading `Commits not in this clone` and a card with no commit bullet reading `No commit`, `FETCH_HEAD` absent and present, `-Card` by id (the archived round and the fresh card of its name both), by file and an archived card's rounds, the range read listing each commit once with its earliest release, an older hash written last not pulling a card back a release, a partial id exit 2, no clone here, an Azure DevOps Space and a clone with no release tags each a sentence and exit 0, an undeclared `-Space` exit 2, off no verb, the hub and the clones untouched and nothing fetched; a release's notes -- the `CHANGELOG.md` count over a table (wrapped lines and `###` headings not counted, `1.1.0` not `1.10.0`, either line ending, no section none and an empty one 0), `changelog.d/`'s entries by their dash lines (a file holding two counting two, its `README.md` and a file that is not `.md` not counted), which file names count over the shared table `Tests/fixtures/changelog/file-names.json` the fold's suite asserts too, the GitHub Release and compare addresses -- and, typed, each tag's address and its count at the tag (one with no section for it saying so), the release in progress after the last tag (its commits on local main, its waiting entries, the compare view, its closing line), the whole of main with no tag and no `changelog.d/`, and a clone with neither main nor master and a tag with no `CHANGELOG.md`, each a sentence; the default branch read from `origin/HEAD` else `main` else `master` (a clone whose `origin/HEAD` names master read on master though main is there), a tag fetched that main lacks reading behind with no counts, the entries under `## [Unreleased]` counted with `changelog.d/`'s, every read that fails (`rev-list`, `merge-base`, `git grep` past exit 1, an unreadable `CHANGELOG.md`) a null count and a sentence -- git stood in for by a table of answers --, and the shared fixture's `shipped` read holding the verb's keys and types; and the suggested version over the shared table `Tests/fixtures/rituals/suggested-version.json`, one row per input the rule distinguishes (removed, added, fixed only, changed only, mixed, no entries, no tag, an rc tag newer than the release tag, entries not read, a tag with no `v`, a 0.x tag with an added and with a removed entry, tags out of version order), typed in the text and `-AsJson`, and a failed or behind read suggesting nothing |
| `Tests/test_ritual_releases.py` | `GET /api/ritual/releases`: one reader, `Releases -AsJson` through the bridge by the command table's function, `space` passed through as `-Space` and `card` as `-Card`, an unknown Space 404 before anything runs, a missing part served 200 with the verb's sentence (a card asked or not), a card found by its id or its exact file with every folder's row, a card that names nothing or only part of a name 404 (the verb's stated refusal), a thrown failure of the verb with a card 502, a stated refusal without one 400, a tag's card carrying its folder, a verb that fails or prints no JSON 502, a verb not in the table 503; each release's `url`, `entries` and `entriesLine` and `next`, the release in progress, served whole, null counts with their sentences, and an older verb's answer without them still read; every read of `Tests/fixtures/rituals/releases.json` served unchanged, and every row of `Tests/fixtures/rituals/suggested-version.json` passed through as `next.suggested`; 404 with the switch off and in a Space that works alone, no verb run; the hub unwritten |
| `web/src/modules/solitaireAgile/ReleasesPager.test.tsx`, `ReleaseFieldset.test.tsx` | the Releases tab's releases over `Tests/fixtures/rituals/releases.json`: one per page, opening on the release in progress (`n of n`), Previous and Next named for the neighbouring releases and disabled at the ends, paging back and forward; each fieldset's legend (`Unreleased` and `In progress`, a tag and `Shipped`), its state, its line (`Tagged <day>` or the commits, the entries, each missing part in its words), Open on GitHub named for the release with its address, the closing line on the release in progress alone; the stale line; no tag, no branch, a branch behind its tag (one sentence), no clone here (the verb's sentence, no release, no pager), the agent answering a 502 or 503 (plain, its detail) and the agent away (an error); an end button disabled and still focused after paging to it; an older agent with no `next`; the empty GitHub milestones frame and its sentence; a frame with milestones a `role="list"` list, one row each; and the milestone row with the table's `milestones` -- locked (its tile `Locked`, the padlock) and reached (`Reached`, none), `n of m cards`, the bar's value and name, and its link |
| `web/src/modules/solitaireAgile/ShippedInLine.test.tsx`, `web/src/modules/ado/PromptDetailPage.slot.test.tsx` | the card page's line: the verb's line for each state, one row each (shipped, not in a release yet, its commits not in this clone, no commit), a fresh `current/` card and the archived round of its name told apart by folder, nothing without a folder, nothing for a card the read does not list, a read that could not happen or has not answered; the card page handing each slot element the card's folder and file name, and drawing nothing with no module filling it |
| `tkTestToolkit -Rituals`, `Tests/test_rituals.py` -- the suggestion | who "me" is (the viewer's assignee `me` and a candidate, another's `@<login>` excluded `theirs`, no viewer every assignee theirs; the route asking `gh api user` once with the suggestion on, never with it off); `Tests/fixtures/suggestion/table.json` from both halves: every `nearest` row (the order and the nearest), every `rows` row (the candidates in order, the pick, its shape, sentence and command, each excluded ref with the first exclusion it met), every shape and every exclusion of the contract reached by a row, every `switch` row, and the three `briefs` cases end to end -- the joined fill, the suggestion attached, the candidates, the pick and `suggestion-<case>.brief.txt` byte for byte (with something waiting the Next line is the queue's; switched off it is today's), again after a JSON round trip; the card reader's milestone (whole), Created day, Tags and Assigned, and `Tests/fixtures/parsers/card-milestone.json` through both halves' readers; typed, `Standup -AsJson` carrying the rule's candidates with each line naming the prefixed command, the brief's Next line staying the queue's while walks wait, and `spaces.<slug>.features.suggestions=false` in the hub leaving no candidate; the agent's route carrying `suggestions` (the fields, the order, the line) and none with the Space's switch off |
| `tkTestToolkit -Rituals`, `Tests/test_rituals.py` -- the team size | `Tests/fixtures/rituals/standup-team.json` from both halves: every `sizes` row (a stored `teamSize` read as the room -- 3, 6 and 9 themselves, unset, another number, a string, a boolean and a fraction 9 -- and whether it was set), the sizes and the default the contract's, every `seats` row (labels only -- who sits: fewer members than seats, the work-first order with an idle member earlier in label order absent while a working one later sits, the first idle taking a seat the working leave, more members with work than seats, nine in the full grid, a room of six, none), and every `room` row -- who sits, each speaker's window and the desks left: the three walk rows (no labels, the engineer with work, at 3, 6 and 9), no labels with an idle engineer at each size, two and one members short of the size and exactly the size, working and idle labels together, an idle engineer ahead of three working labels, more workers with work than the size, a kept window an invented member skips, a kept window beating the engineer's, a label that is a cast id, an absent label keeping its window, a family with no kept window dealt the next free one, and a fill with no engineer -- with every seat the size counts filled, the desks the windows past it, and no window or label shared; [the room's rules](#the-rooms-rules) over every `room` row and every case, one helper each -- the size seen is the size picked, everyone speaks in the rendered work grain (an idle member its made-up pair), the desks only the windows past the size, the engineer first under the Space's name -- and a day with no work a case at every size; the ten cases end to end -- `team.size`, every worker of the record kept with its `empty` and `present`, the round the seated in seat order then the invented cast members, the counts every worker and never an invented one, an invented member named in the work and in neither the detail nor the brief, and the detail, work and brief against `standup-team-<case>*.txt` byte for byte, the work again after a JSON round trip; the ten cases of where the members come from -- each worker's `plate`, the one reader's answer for each card and its source, and each member's window by the room's own rule; a full idle room never repeating a made-up line on any day of a year, the chair's among them; an absent worker's made-up items unmoved by the size; the cards fill seating the engineer and filling the room; typed, `spaces.<slug>.features.teamSize=3` in the hub giving `team.size` 3, every worker kept, two present and the round those two -- the engineer, then the first worker with work --, and no `teamSize` the room of nine with everyone present and the invented filling the seats left; the agent's route carrying `team`, each worker's `present` and each speaker's `cast` -- in a room of three the engineer and Fable in `work`, Opus and Sonnet absent from it and kept in `text` and the brief |
| `tkTestToolkit -Rituals`, `Tests/test_rituals.py` -- the model object | `Tests/fixtures/rituals/standup-sessions.json`'s `lookup` rows from both halves, `Get-P20ModelObject` and `model_object`: an id and a session id in, `{id, sessionId, name, family, known}` out, its name and family looked up in `Config/models.json` and never parsed from the id -- a known id and a retired one the map keeps read from the map's own row, so a row added later moves nothing; an unknown id, one holding a family word and one in other letter case, named as written with no family; and no object (`$null`, `None`) for `<synthetic>` (`consts.json` `models.notModels`), an empty id and a missing one. The later readers add their sections to the same file |
| `Tests/test_triage.py` | the agent's grouping, who and text over the same table and goldens, the goldens the regeneration script's; the route's `gh` calls (with `assignees`, then `gh api user`); a viewer `gh` cannot name; ADO and tier below 1 a `Tracker` line; 404 off |
| `tkTestToolkit -StartWork` | the hand-off block, typed in a fresh shell over a scratch hub built from `Tests/fixtures/start-work/`: off is no verb and no bridge entry; `StartWork 23A3` is `expected-card.md` byte for byte, and so is the card in CRLF, the id in lower case and the full filename; `39` never assembles `Task139`; a `how-we-work.md` switches section one's heading to its path -- `agentic/how-we-work.md`, which `HowWeWork` writes, over one at the Space's folder root, which is still read alone; issue 41, which no card carries, is `expected-issue.md` with one `gh issue view`; `-Prompt` absolute and package-relative; a partial name named in a terminal and refused for a non-interactive caller; and every refusal exit 2 with one `Error:` block and the hub untouched -- no row for the kind (naming `startWork.prompts.Meeting`), a row whose file is missing, a `-Prompt` that is no file, no id, nothing matching, an archived card, a closed issue, a pull request, an Azure DevOps Space, an undeclared `-Space`. And `-Launch`, from scratch clones with a stub `claude` first on the PATH: `-WhatIf` prints the worktree add, the block file, the exact command and the log and leaves nothing; the model from the `**Assigned:**` line, the Tags, an issue's label and the issue behind a numbered card; `fable` on a card and on an issue, no size, `me`, a size with no model, no git repository, another repository's origin, a failed worktree add, no `claude`, `-Clip` with `-Launch` and `-WhatIf` alone each refused with nothing started; off Windows the launch itself, read through a pipe -- back while the stub lives on, and the log's first message the block, whole |
| `tkTestToolkit -OrgChart` | the org chart: the reader over `Tests/fixtures/org/table.json` (a case per row of [what is checked](../hub/org.md#what-is-checked) and per way a valid file reads, which `Tests/test_org.py` holds the agent's reader to as well), `OrgChart` typed in a fresh shell over a scratch copy of `samples/hub` (off is no verb, the text and `-AsJson` against the table, the whole shape's title, `roleTitle`, session and merge, every refusal exit 2 writing nothing), the `Org chart` inventory row's four states, `samples/hub/org.json` valid, and the schema (`Config/org.schema.json`) validating the sample hub's file and the three presets with `Test-Json -Schema` -- a named skip on Windows PowerShell 5.1 |
| `Tests/test_org.py` | `GET /api/ritual/org` and the agent's reader over the same `Tests/fixtures/org/table.json`: every case read by the reader and through the route -- the chart as JSON, key order aside, once the route's `promptTitle`, `promptRef`, `promptDescription` and each seat's `modelName` are taken off, the prompt's title and description checked against the row's `routeFields`, `modelName` checked where the row states it; each failure's `kind`, its sentence and its status (404 `missing` and `no-hub`, 409 for an invalid file, 422 for an unknown `tree`); the reader alone (a byte order mark, `NaN`, a number as an id, exact key names, a seat with both a model and a person, a very deep tree, siblings in file order); the prompt fields (front matter, heading, file name, none, the description from the front matter alone and null without one, a file the room does not list, the extension folder's copy, a renamed agentic folder, the same title as the Studio's row); the gate (the switch off, the Space answered `alone`: 404 and the file never read); nothing written to the hub; the sample hub; the presets -- the three in `samples/org-presets/`, smallest first, each passing every check with only shipped roles, a field the reader does not know read fine, a file that is no preset left out, the route needing no `org.json` and 404 with the switch off; the schema (`Config/org.schema.json`) with `jsonschema`, the sample hub's file and each preset as a tree valid, what it refuses and what it lets through; and `modelName`, the model map's name by id, by family and as written |
| `web/src/modules/solitaireAgile/OrgPage.test.tsx`, "the presets", "with no org saved yet (Small First)", "with saved orgs: View and Active", "Use this org: the steps" | View: the saved orgs first and the active one by default, then the presets smallest first, each named by its title without a leading "The" and its size; with no org saved, the Executive Suite (Small) preview, `A preview. Nothing is saved yet.` and no Active dropdown; a file that does not read opening on Your org with its sentence; the heading the org's title, or `Org chart` with no chart; a preset's title, size badge, description and chart; the line under the heading on a draft and on a preview, and none on the active org. Active: the saved orgs only, the active one chosen, no None; a pick running `Staff -Activate <id>` with no confirmation and showing that org, the active one writing nothing, a refusal's sentence said plainly and the agent away the one error. The steps: three questions answered with their defaults (`You`, Opus, Fable; Sonnet `(not recommended)`), the draft or first-org note, Cancel writing nothing, Save running `Staff -Preset S -Owner ... -VpEngineering ... -VpProduct ...` and then showing the saved draft, and a refusal kept in the dialog, plainly. `cliBridge.test.ts` pins the two argv builders |
| `Tests/test_bridge.py`, "StartWorkThroughTheBridge" | `StartWork` in the bridge's table with Team Agile on and `rejected` with it off; through the bridge, `expected-card.md` byte for byte; a refusal `status: error` with the verb's sentence |
| `web/src/modules/solitaireAgile/StartWorkBox.test.tsx` | the copy box: one `StartWork` call, `expected-card.md` shown verbatim with its head as the title, Copy copying exactly the block, a refusal shown as the verb's sentence with no Copy, the agent away said so; no **Launch** while `/env` does not say `startWorkLaunch` is true, and with it, one more `StartWork` call with `-Launch` and what it printed or refused with |
| `tkTestToolkit -Consts`, `Tests/test_consts.py`, `web/src/shell/consts.test.ts` | the `startWork.text` headings; the `rituals` values (`triageRoute`, `milestonesRoute`, `grains`, `numberWords`, the four `work*Regex` patterns, the `work*` phrases and the `prose*` words among them, the dress's `dressGuards` and four `dress*Regex` patterns, and what moved's `motions`, the `itemMotion`, `motion*`, `commit*` and `counts*` words, and the room's `teamSizes` and `teamSizeDefault`), stated from all three halves; the turn's `turnOpen` and `turnClose`; `{n} to walk`, `No blockers.`, `Good morning.`, `That's it for me.` and `Yesterday I closed` never retyped in the CLI's scripts or the agent; `Waiting on you`, `nothing in flight` and `Routed to` never retyped in the CLI's scripts |
| `web/src/modules/solitaireAgile/TriagePage.test.tsx` | the Triage page over `Tests/fixtures/rituals/triage.json` ([the web UI](#the-web-ui)): the deck, the header's group line, the card and its stamps, every seat's, the pool's and Close's argv once the hold ends, the hold and Undo (newest first, ⌘Z or Ctrl+Z, never in a field), leaving and Refresh sending what is held, a refusal on the pending pill with the card back on top, the drag (lift, lit zones, the zone under the card, the hint as a third line, a vacant seat refusing, a drop held like a press), each seat's hint (the role's description, else the `defaultModel` line, else none; not said twice; the shared org table's rows) drawn under the card and said at rest, Skip's and Close's words, and the keys |
| `web/src/modules/solitaireAgile/api.triageKeepalive.test.ts` | a `Route` and a `CloseItem` sent with `keepalive` reach the `Request` with it, and `fetch` is called within the same task, before any timer -- so a send made on `pagehide` leaves before the page does; a plain send asks for none |
| `web/src/shared/useHeldSends.test.ts`, `HoldLine.test.tsx`, `DropTarget.test.tsx` | the shared pieces, with fake timers: a write held `HOLD_MS` and sent once, an undo inside the hold sending nothing, undo newest first, unmount, `pagehide` and the page going hidden (with keepalive) sending what is held and nothing twice, a refusal or a throw restoring the item with its reason and one after unmount handed to `onRefusedAway`, an undo just too late a `late` event; the pill's countdown and `n more held`, the live region speaking at the start and the end only, Undo always drawn and disabled when nothing is held, the refusal's error form and Dismiss handing the focus to Undo or to the page, the too-late words; the drop target lit only by its own type, a child never flickering it, refusing when disabled, put out by a drag that ends elsewhere |
| `web/src/modules/ado/Board.done.test.tsx` | also the Board's lanes on the shared drop target: Done lit under a card and not flickered by its children, and never by a drag of another kind such as Triage's card |
| `web/src/modules/solitaireAgile/StandupPage.test.tsx` | the page over the shared fixture and goldens (above); the Agenda -- a fresh page on it with its one sentence and no text, the two lanes and their headings (`Since Thursday 1 October`, `Waiting on you`), no action on what moved, one button a waiting tile with the suggestion's pick first, the suggestion row the first line after the sentence and above the lanes with no brief (a dismiss bringing an unrouted pick and its Open Triage), no Yesterday or Today word and no lane badge, each tile's fact and long date, a card's cover and progress and an issue's neither, **Work it now** one `StartWork` call with the number (a card by its id) and none before it is pressed, **Review it** a card's page or the walked issue, the cards / list toggle remembered with the list the same groups and buttons, **Copy and Play carrying exactly the text they carried before**, **Team size** beside them opening the drawer at the team-size entry's anchor, the worker chip reading the stage's deal (`PERSONA (label)`, none for a worker out today) (`standup-friday.txt` read from disk, and a stored Work or Brief grain), the tab remembered, an agent with no `agenda` both lanes empty; the counts line the first line at the top of the page, and an item's motion in the text; the grain: three tabs from `rituals.grains` after the Agenda, Detail the grain by default, Work showing `work.text` (`standup-prose-friday.txt`, the prose) verbatim and Copy copying it, Brief the brief as the body once, the choice remembered by the browser, a stored word that is not a grain read as Detail; the chair's suggestion over `suggestion-suggested.brief.txt` -- the Next line as its own row, its **Work it now** (the tiles' label) making one `StartWork` call with the number, a dismiss yielding the next (a route's action Open Triage) and holding for the session, none left the line today's, another session nothing dismissed, a browser that refuses storage still drawing it, the Brief grain showing it once, no row while something waits or with the switch off; the PM Corner over `corner-many-left.brief.txt` and `corner-reached.brief.txt` -- at the head of the page, the brief below stopping above its line while the suggestion still stands, the chevron one `StartWork` call, the Brief grain without the Corner's line and Copy the brief as it came, reached one burst and a fresh draw none, no Corner when the response has none |
| `web/src/modules/solitaireAgile/stage/geometry.test.ts` | where a speech bubble goes: over the nine windows at the stage's usual size, every face, plate and the speaker's button modelled from `HEADS`, a short and a long turn for each window placed clean -- no face, no plate, no button, inside the grid with its margin --, the side and size each one takes as a table, a short turn above the speaker wherever the window over it leaves room, the sides tried in order and a bubble slid along a side to clear a keep-out, nothing found when every side is blocked and the least overlap the last resort, the tail at the face |
| `web/src/modules/solitaireAgile/stage/seats.test.ts` | the stage as the third reader of `Tests/fixtures/rituals/standup-team.json`: the stage's windows, chair and kept windows are `consts.json` `rituals.room`'s, and the cast's drawings are the room's windows in the same order under the same plates; every `room` row given to the stage as the response carries it -- the record with who is present, the round in turn order -- seats each speaker in the window the row names, leaves the row's desks, and plates a member `PERSONA (label)` and an invented cast member its persona alone; every end-to-end case's round in turn order with each invented member in its own window and no window shared, and each member in the window its case names wearing the worker's own `plate` when the response gives one (`GROK`), else `PERSONA (label)`; a response with no work grain, or whose round names a stranger or leaves a present member out, seated by its record |
| `web/src/modules/solitaireAgile/stage/standupDeck.test.tsx` | the room: nine windows (`ROOM_WINDOWS`, the cast's count and the largest `rituals.teamSizes`), the eight member windows in cast order, the day of the year as the fill counts it (every `standup.json` case's `dayOfYear`), a kept label (`KEPT_WINDOWS`) in its own persona's window whatever its case or order and every other label by position in the free windows, a kept label out today leaving its window empty so no face moves, a kept window the Space has no label for dealt like any other, eight present never dropped (the windows absent kept labels left taken last), the desks' mugs `dealMugLooks` in window order, a face not moving when its work changes, only the present seated and an older agent's everyone capped at the room; the deck from the shared fixture's `friday` and `no-tracker` cases: the round in order with its ids (the board, the open, a call and a turn per member, the chair's status, the close), the call the member's name with its window called -- in colour, unframed -- and heard once (no title read before it, none before the turn), the board lighting the chair alone, the plates (`CHAIR · PM`, `PERSONA (label)`, `EMPTY DESK`) and no role word on any slide, an idle member keeping its face and saying its pair, never async, nine windows and the register on every slide, reduced motion; the copy panel the speaker's character -- title, persona with the label, motto; the four looks -- every window in full colour on every slide (no picture and no plate filtered, nothing greyed or dimmed), one framed speaker a slide, the called member marked, every other face named, every desk an empty desk with the drink the day dealt it and the grey dot, never lit, with no face anchor, bubble or thought; every face the refined cast's bust for its window's cast id; the round through the engine's own `SlideRenderer` -- one content key on every slide, every window the same DOM node from slide to slide with no entrance replayed, the new speaker framed with a bubble and the old one neither, a new bubble with its entrance when one window speaks twice running, a thought not left open, and nothing finite on the stage but the two entrances; the called mark on the called window and on no other; the bubble laid out unseen until placed, at main's size (up to 260px, never wider than its window, four lines), and the faces and plates it keeps off marked on the stage; the thought bubble's button and placement as they were, and a link in it wearing the light theme's link and brand foreground tokens as the surface sets them, each at 4.5:1 or more on the bubble's white, and its focus strokes the light theme's;  at the work grain over `standup-prose.json`: the queue's sentences, each turn as the agent wrote it, the chair's own status last and never the board again, the tracker down leaving the chair no status; dressed, from `standup-dress.json`'s reply: a dressed worker's sentences, an undressed one's prose, `spoken: null` the prose, the board, calls, chair's status and an idle member never dressed; **no silent face** -- every face has a slide where it speaks and every desk none, with a mug of its own, over the owner's demo room (the chair, two members with tracker work, three idle each with its own pair, three desks), a Space with no worker labels on the issues (the chair alone, eight desks) and on its cards (the engineer's tile a member), `standup-team.json`'s `absent` case (two members, six desks, the absent never named), ten labels marked present by the fill and from an older agent (eight sit), and a response with no `work` |
| `web/src/modules/solitaireAgile/stage/RefinedDesk.test.tsx` | the room's empty desk in the refined cast: every drink the deal can hand it drawn, each differently and with no outline on its body; the flat-backed chair; full colour on the window's tint with no filter that greys or dims; two desks sharing no ids; one picture to a screen reader; the steam on the clocks and under the rule it has always had, still drawn when stilled (`stage/EmptyDesk.test.tsx` holds the deal and the Org page's desk) |
| `web/src/modules/solitaireAgile/stage/StandupPlay.test.tsx`, `web/src/modules/deck/engine/DeckPlayer.audiobook.test.tsx`, `web/src/modules/deck/GeneratedDeckHost.mute.test.tsx` | the mute, the played route's loading, error and Audiobook states; the audiobook hint at desktop width with prev and next either side of the ring, the browser voice, No audio from the first slide with the deck still advancing, a voiceless engine never handed a line and never showing a failure, a mixed deck's clipless slides on their clock, a voice list that arrives late, a speech error held with Try again, muted as neither state, and a deck without the hint untouched |
| `tkTestToolkit -Environment`, `Tests/test_surfaces.py` | its inventory row has its question; the Space's answer over `Tests/fixtures/how-i-work/table.json` -- every row and every gate row -- and, typed in a fresh shell with the switch on, a GitHub Space answered with agents (`on`, `Standup` a verb), one nobody answered (`not configured`), an Azure DevOps Space and one with no tracker (`off`, derived, no verb), each with the line that changes it, and the question naming the Space |
| `Tests/test_how_i_work.py` | the agent's half of the same table; `load_config` serving the gated flag and `howIWork` with the switch as set, Space by Space, a local patch answering too, and the routes' 404 naming the answer or the switch |
| `tkTestToolkit -Config` | `spaces.<slug>.howIWork=agents -Hub` lands on the Space's hub entry and nowhere else; `team` and an unknown answer are stated refusals naming `alone` and `agents`; `-Unset` takes it off; `spaces.<slug>.features.suggestions=false -Hub` lands on the Space's features as a boolean and nowhere else; `spaces.<slug>.features.teamSize=3 -Hub` lands there as the number 3 and nowhere else, 4, 0, 12 and `nine` are stated refusals naming `3, 6, 9` that leave the stored size as it was, and `-Unset` takes it off |
| `tkTestToolkit -Environment` -- the suggestion's row and the team size's | the `Suggestions` row's three states: Team Agile on and nothing set `not configured`, set true `on`, set false `off`, Team Agile off `off` -- each with the line that changes it; the `Team size` row: Team Agile off `off` whatever is stored, saying it rides Team Agile; Team Agile on, unset `not configured` (nine in the room), 3 and 6 `on` with the number, a stored 4 `not configured` saying it is not a size -- each with `spaces.<slug>.features.teamSize=<3\|6\|9> -Hub`; every inventory row with its question, both renderers one block |
| `web/src/shell/HowDoI.test.tsx`, `registry.solitaireAgile.test.tsx`, `web/src/shell/scenarios.test.tsx` | How do you want to work in \<Space>?: the three radios in their words, by tracker -- GitHub two live and Azure disabled with its reason, Azure DevOps and no tracker selected and locked with theirs; a pick writing `spaces.<slug>.howIWork` with `-Hub` through the one writer; the Saving state -- the pick at once, `Saving…`, `aria-busy`, the others locked, all gone on success; a refusal reverting; the line when the switch is off; only `With agents` mounts the tab. How many are in my standup in \<Space>?: four radios, Default (9) first and checked while the size is unset, then 3, 6 and 9, a stored size checked, a pick writing `spaces.<slug>.features.teamSize` with `-Hub` and asking for no how-we-work note, Default unsetting it with `-Hub` (6 then Default round-trips), and on Azure DevOps every size disabled with its reason; `settingsWorkflows.test.ts` holds its answers to `rituals.teamSizes` |
| `tkTestToolkit -Menu` | each verb's description, category and three-places switch parity -- the module's verbs held by the same script / wrapper / usage check as the core's, whether or not the flag is on |

**By hand**, in a GitHub Space answered with agents whose repo has worker labels: `tkStandup` lists every open `verify-close`
issue under `Waiting on you`, each worker label as a block, and an issue closed this morning under
Yesterday; `tkStandup -AsJson` parses and its `text` is the same lines; with the flag off, or in a Space
answered alone, `tkStandup` is not a command. From there, a Space with no tracker (`tkStandup -Space demo`
on the sample hub): `tkStandup` names the Space as
the one tile, a card in Code Review under `Waiting on you` and `Today`, and a card archived today under
`Yesterday`. `tkTriage` shows the issues in no milestone first; `tkRoute <n> -Size opus -WhatIf`
prints one `gh issue edit` and changes nothing (VERIFY.md, Gate 12, "Triage and Route, against a real
repository", is the real write).

## Known gaps

Each of these is a block on [Known gaps](../KNOWN-GAPS.md), with its issue:

- **Nobody calls your number.** A launched session is detached: its result is its log and, when it gets
  there, a pull request on the tracker. The page has no window screen, one line per order saying cooking
  or ready ([the drive-through](#the-loop-as-a-drive-through)); you look at the tracker or the log
  ([A launched session does not report back to the page](../KNOWN-GAPS.md#a-launched-session-does-not-report-back-to-the-page)).
- **The bell and Home's tips do not suggest yet.** They are the suggestion's later surfaces, behind the
  same switch; the chair's line and [the PM Corner](#the-pm-corner-the-line-the-chevron-the-confetti) are the two built
  ([The bell and Home's tips carry no suggestion](../KNOWN-GAPS.md#the-bell-and-homes-tips-carry-no-suggestion)).
- **No verb writes a plan's GitHub milestone line.** A plan reads the milestones its order file names, and a
  shipped release lists the ones reached in its window, but the `**GitHub milestone:**` line is written by hand
  ([No verb writes a plan's GitHub milestone line](../KNOWN-GAPS.md#no-verb-writes-a-plans-github-milestone-line)).
- **Two release tags on one commit share one moment.** The lower version takes the milestones and the other
  shows none ([Two release tags on one commit share one moment](../KNOWN-GAPS.md#two-release-tags-on-one-commit-share-one-moment)).
- **The celebration's mark is per browser.** Another browser, or one whose site data was cleared, celebrates a
  reached milestone once more on first sight
  ([A reached milestone celebrates once per browser](../KNOWN-GAPS.md#a-reached-milestone-celebrates-once-per-browser)).
- **The guard reads names by their capital**. A capitalised word that is not in the facts is
  refused, so a persona's proper noun ("Dev-Hero") sends the prose instead, and an invented name written
  in lower case is not caught; numbers, refs and kind counts are checked exactly. A group whose own name is
  a kind noun ("Bugs") with no item of that kind can never be dressed -- its prose fails the kind guard too
  ([The dress guard reads names by their capital](../KNOWN-GAPS.md#the-dress-guard-reads-names-by-their-capital)).
- **The dress is remembered by its facts, on disk**: a reply the guard refused is kept like any other,
  so the same facts are not re-asked until they change. Nothing prunes the folder -- one small file per
  set of facts the model was asked about, in the agent's cache, which may be deleted whenever you like
  ([The dress guard reads names by their capital](../KNOWN-GAPS.md#the-dress-guard-reads-names-by-their-capital)).
- **A `Route` typed in a terminal is not seen at once.** The agent forgets its kept tracker reads when a
  verb runs through the bridge, but a verb typed in a terminal never reaches it: the pages show the change
  when the minute runs out, or at once on the Triage page's Refresh
  ([A Route typed in a terminal reaches the page a minute later](../KNOWN-GAPS.md#a-route-typed-in-a-terminal-reaches-the-page-a-minute-later)).
- **The played view is a first cut.** One tile a worker label: "a worker is many" (`QA DEV (Opus 1)`)
  waits on the agent half knowing its running instances. The faces are the deck series' cast, dealt by
  position; a cast of their own is later. No neural voice (V2's `/narrate`); the browser's
  voice is whatever the machine has, and an authored fifteen seconds a tile is not imposed -- a slide
  lasts as long as its lines take to read, plus the engine's dwell. No Media Session (lock-screen play,
  pause, next). The nonsense register's door is not drawn on the stage. An absent member is not named
  aloud: the chair does not yet say who is out today
  ([The played standup is a first cut](../KNOWN-GAPS.md#the-played-standup-is-a-first-cut)).
- **The prose reads no age, no pull request and no assignee**. The issue's grammar names more
  facts than the read carries: "blocked" also means a review older than N days, and "yesterday" also
  items that moved to review since the last standup. Nothing new is read from the tracker, and the read
  has no time an issue entered review and no age, so *blocked* is the blockers slot (an open, routed
  `verify-close` issue -- waiting on your walk), *yesterday* is the closed-in-the-window slot, and a
  `blocked` label is not read. A clause is the title's head as written -- not lower-cased, so a title
  that starts with a capital keeps it (`#<n>, Rename the slug`)
  ([The standup's prose reads no age, pull request or assignee](../KNOWN-GAPS.md#the-standups-prose-reads-no-age-pull-request-or-assignee)).
- **The dates read is GitHub's, and the CLI's covers one repo.** Commit dates and issue timelines come
  from a GitHub repository ([what moved](#what-moved-and-the-window)); a cards Space, an Azure DevOps
  Space, or a dates read that failed counts every bullet and reads an issue alone as `in progress`. A
  timeline is read to its first 50 labelled and assigned events. On a Space of several repos the terminal
  and the page can date different commits ([The terminal's standup dates a commit from one repository, the page from every repository of the Space](../KNOWN-GAPS.md#the-terminals-standup-dates-a-commit-from-one-repository-the-page-from-every-repository-of-the-space)).
- **A card's trailers are read on a connected GitHub Space only.** The co-author trailers that say which
  model a card's commits credit ride the standup's dates read, so a cards Space, an Azure DevOps Space or a
  dates read that failed reads a card's Agent line and its Assigned worker alone, and a card that names
  neither is the engineer's. Nothing is read from a local checkout
  ([A card's commit trailers are read from GitHub only](../KNOWN-GAPS.md#a-cards-commit-trailers-are-read-from-github-only),
  [#503](https://github.com/johnfrog76/toolkit/issues/503)).
- **`decide` and `look` are always empty.** Their labels are an open item of the spec; only `walk` is
  filled ([The standup's decide and look queues are empty](../KNOWN-GAPS.md#the-standups-decide-and-look-queues-are-empty)).
- **One repo per Space.** A Space spanning several repos says so on its `Tracker` line rather than
  merging them
  ([The terminal's standup refuses a Space with several repositories](../KNOWN-GAPS.md#the-terminals-standup-refuses-a-space-with-several-repositories)).
- **Several repos in one Space.** The verb says so on its `Tracker` line; the route merges labels by name
  and concatenates issues, and fails the whole read if any repo's read fails. Issue numbers from two
  repos could collide. Both are M0 choices; one rule belongs in the contract
  ([The terminal's standup refuses a Space with several repositories](../KNOWN-GAPS.md#the-terminals-standup-refuses-a-space-with-several-repositories)).
- **A VP's position with no role file is not an executive.** An executive is recognised by its role file, so a
  hand-written VP position that names none draws its level's face and reserves no portrait
  ([A VP's position with no role file is not an executive](../KNOWN-GAPS.md#a-vps-position-with-no-role-file-is-not-an-executive)).

### True by design

These are how the rituals read, on purpose, and are not on that list:

- **A launch is proved on macOS here, and walked on Windows.** The pipe returning on Windows PowerShell
  5.1, the model a real `claude` runs, and a real session's first message being the block are `VERIFY.md`
  rows (Gate 12, "StartWork -Launch"); the suite's launch half runs off Windows only.
- **The Corner's destinations in reach are the suggestion's candidates.** A milestone or a release whose every open item is
  in flight, waiting on you or someone else's has nothing to start, and the Corner moves on to the next
  one with something to start, or reads `no milestone or release in reach`.
- **Reached lasts the standup's window.** `milestone B reached` (or `release B reached`) reads while the last close is inside
  yesterday's window (or the one `-Since` widens); after it, the line moves on to the next destination.
- **A reached release still points at the Releases tab.** The page adds `: see Releases` to every
  reached line, and the Releases tab shows the Space's GitHub milestones, not the hub's releases, so a
  release reached by cards alone has no row there. The tab's name and the toolkit's word for its own
  plan are both "release" today.
- **A shared title reads as a milestone.** An issue in GitHub milestone `B` and a card whose release
  is `B` are one destination, and the line says `milestone B`, because the tracker has a milestone of
  that name.
- **Only the played view is dressed** (why, and what the reader sees when it is off, under
  [the agentic layer](#the-agentic-layer), "Where the dressed text shows"). `spoken` is the agent's and the stage's: `Standup -Grain work`
  and the page's Work grain show the prose, Copy copies it, and the queue's sentences, the chair's turn, the turn's
  frame, a slot's fixed line and an idle worker's made-up items are never sent to the model. The decline when no key is set is written to the usage
  log, not into the response -- `spoken: null` says only that nothing was dressed, and `GET /api/env`'s
  `anthropicConfigured` says whether a key is there.
- **Triage's milestones are the Space you are in.** The page's picker reads `GET /api/milestones`, which
  is the active Space's; the page itself asks about the active Space too, so the two agree. Neither takes
  another Space's slug, because a ritual reads the Space you are in, as every other page does.
- **Not on Azure DevOps, by design.** An ADO Space answers `rituals.text.adoTracker` on its `Tracker`
  line (D-TA19: ADO is the human team's board, and its standup is the one the team holds). A local Space
  fills from its cards.
- **The work grain's nouns are the tracker's own words**. A design note is named from its file stem
  (`team-agile.md` is `Team Agile`), not from its heading, which the read does not fetch; a
  `> GitHub:` thread outside the read (closed long ago, another repo) is named `#<n>`; a card's type
  noun is as its heading spells it (`Bug, two closed`, not "two bugs"); and the common stem is lexical --
  two titles that mean the same work but start with different words are two groups. The prose
  says these nouns as they are: `#<n>` for a thread the read does not hold (`I'm also on two more:
  #<n> and Design lifecycle L3.`), `one in Bug` for a card's type.
- **The counts are not spoken on the stage.** The counts line is the page's and the brief's: the played
  view speaks the work grain, whose dress guard holds every number to its group's own, so velocity is
  read, not heard.
- **A window keeps the slot's name.** Under `-Since` the `Yesterday` slot holds the whole window; the
  counts line names its first day, the brief says `<n> closed`, and the detail and work grains still say
  `Yesterday`.
- **A card's type is not a worker.** A local Space has no worker labels, so a card is the engineer's unless
  its `**Agent:**` line (or an older card's Assigned worker) names someone, and then it seats that member
  ([the cards alone](#the-cards-alone)); with no card naming anyone the standup is one tile. A card cannot
  be a blocker (there is no walk label on a card).
- **The card read is every file in `archive/`.** Each archived card is read for its `**Closed:**` day on
  every standup; a hub with thousands of archived cards pays for it.
- **Only the issue read's rows are candidates.** The suggestion reads the standup's read, capped like it:
  the same `consts.json` `ghReads` numbers in the CLI and the agent, so the terminal and the page suggest from the same issues.
- **The reads are capped, and alike.** Both halves read up to `consts.json` `ghReads` -- 500 open
  issues, 500 issues in every state and 500 labels, one number per read, read by the CLI's scripts and the
  agent. A repo past a cap loses its oldest issues from that read in both halves, and neither says so.
