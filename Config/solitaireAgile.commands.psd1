<#
    The Solitaire Agile add-on's contribution to the CLI surface (build-plan D-CM).

    Solitaire Agile is a team's own rituals with the real tracker as the board
    and a cast that is not people (docs/modules/solitaire-agile.md). M0 is
    the standup as text: the human's queue, then one block per worker label,
    filled from the Space's GitHub issues by the Ritual Engine. Both halves or
    neither: the flag gives this verb AND the agent's GET /api/ritual/standup
    and the web tab.

    Standup writes nothing -- not to the hub, not to the tracker. The ceremonies
    keep no state (D-TA2): every line is derived from what the tracker says now.

    V1 adds triage: Triage reads the open issues by milestone, and Route
    is the module's first WRITE -- each answer a real label or milestone on the
    tracker through gh, never anything in the hub.

    AR-1 (the agent in the room) adds StartWork: the hand-off block, one
    read of three files that already exist -- how we work in the Space, the
    card or issue, the kind's agentic prompt -- printed for a cold agent.
    It writes nothing; the web's copy box runs it through the bridge.

    OrgChart prints the org's tree -- positions, who reports to whom, which
    model or person sits in each seat -- from the hub's org file
    (docs/hub/org.md). It rides Team Agile, so it is absent wherever Team
    Agile is off, and it writes nothing.

    Staff is the org file's one writer: -Preset saves a tree from one of the
    package's presets, with the default models filled in, as a draft;
    -Seat staffs one seat of a saved tree; -Activate chooses the tree in use. It rides Team Agile like OrgChart, and writes only org.json.

    Releases reads what shipped from git: each release tag of the Space's
    clone on this machine with the cards it shipped, and each card's
    shipped-in. Local tags only, never a fetch; it writes nothing.

    Commands is a PLAIN hashtable: Import-PowerShellDataFile, the only reader
    the loader uses, refuses a type cast such as [ordered].
#>
@{
    Feature  = 'solitaireAgile'

    Commands = @{
        'Standup' = 'Get-P20Standup'
        'Triage'  = 'Get-P20Triage'
        'Route'   = 'Set-P20Route'
        'StartWork' = 'Get-P20StartWork'
        'OrgChart' = 'Get-P20OrgChart'
        'Staff'    = 'Set-P20Staff'
        'Releases' = 'Get-P20Releases'
    }
    Order = @('Standup', 'Triage', 'Route', 'StartWork', 'OrgChart', 'Staff', 'Releases')

    Help     = @{
        'Standup' = @{
            category    = 'rituals'
            description = 'Today''s standup, filled from the tracker'
            notes       = @(
                'The queue first -- every open issue labelled verify-close is yours to walk -- then one block per worker: a label whose description starts "Routed to <Name> -- ...". Yesterday is what closed since the previous working day began, Today what is open, Blockers what is open and waiting on you.',
                'A worker with nothing at all on the tracker reports two made-up items about its day, one Status row each (the vocabulary''s `nothing` and `nothingToday` families); the chair''s lines come from the phrasebook. Neither claims any work (Config/standup-vocabulary.json).',
                'GitHub Spaces only. With no tracker -- an Azure DevOps or local Space, gh missing or not answering -- the standup still happens, and its Tracker line says why the slots are empty.',
                '-Space reads a declared Space other than the one you are in. -AsJson prints the response the agent''s GET /api/ritual/standup serves, text included. Nothing is written to the tracker.',
                '-Brief prints only the chair''s reading, a few lines and no model: what waits on you by kind, each worker as closed / open / in flight / blockers, and the one thing next. -AsJson carries it as brief. Reading is not attending, so -Brief does not re-arm the reminder.',
                '-Remind <HH:mm> [-Days ...] sets the reminder to attend: ONE Organize reminder, source standup, its cadence (time and days, Monday to Friday unless -Days says otherwise) on its own Ref line, due the next time in the cadence. A second -Remind rewrites it rather than adding one. Needs features.organize.',
                '-Walk prints only the walk list, by issue number: each verify-close issue and, under it, the VERIFY.md Gate 12 row that names it (or "no VERIFY row -- close on the issue''s own words"). The PC''s morning as one printout; -AsJson carries walk[] of number, title, url, verifyRow. It is a read, not attending (it does not re-arm the reminder), and it does not go with -Remind.',
                '-Grain detail|work|brief picks the register of detail: detail is the text above, every item and its number; work is the ritual''s grain, each worker''s items grouped by milestone, else the design card the issue names, else the titles'' common stem, spoken as standup prose, one sentence a group, no model, each worker''s turn in one frame ("Opus: Good morning. Yesterday I closed two in Team Agile (#<n>, #<n>). Today I''ll pick up the next item from the board. No blockers. That''s it for me.") -- always a yesterday and a today: real facts where there are any, else a fixed line for that slot ("Yesterday I worked on #<n>." for an open item begun or committed in the window, else "Yesterday I picked up where I left off."; "Today I''ll pick up the next item from the board."), the made-up items only for a worker with nothing at all -- the chair''s own status last, in its own words: what it walked and what it will walk; brief is -Brief''s reading. The played view speaks the work grain. -AsJson carries all three (text, work, brief).',
                'Each item says what moved, after its number: closed (yesterday''s), started or in progress (today''s and the blockers'') -- started is a card whose **Started:** day, else its **Created:** day, is in the window; an issue with no card says closed or in progress -- and its card''s commits ("#143 (closed, 2 commits) Rename the slug"). The brief opens on the counts line: what moved since the window began, closed, started, in progress and commits, a hash counted once however many cards thread it; each worker''s brief line adds its own.',
                '-Since <yyyy-MM-dd> widens yesterday back to that day: every issue closed and every card archived since then is said, and the counts sum the window. Today and the blockers are what is open now. The default is the previous working day. Not -Days, which is the reminder''s cadence; a day that is not one, or is after today, is a stated refusal, and it does not go with -Remind.',
                'Attending re-arms it: Standup (or the Team Agile page) archives the open standup reminder and writes the next day''s in the cadence, once a day, through Organize''s own verbs. To stop it, archive it in Organize.'
            )
            usage       = '{cliPrefix}Standup [-Space <slug>] [-AsJson] [-Brief] [-Grain <detail|work|brief>] [-Since <yyyy-MM-dd>] [-Remind <HH:mm>] [-Days <Mon,Tue,...>] [-Walk] [-Help]'
            examples    = @(
                '{cliPrefix}Standup',
                '{cliPrefix}Standup -Space toolkit',
                '{cliPrefix}Standup -AsJson',
                '{cliPrefix}Standup -Walk',
                '{cliPrefix}Standup -Brief',
                '{cliPrefix}Standup -Grain work',
                '{cliPrefix}Standup -Since 2026-10-12 -Brief',
                '{cliPrefix}Standup -Remind 09:00',
                '{cliPrefix}Standup -Remind 17:30 -Days Mon,Wed,Fri'
            )
        }
        'Triage' = @{
            category    = 'rituals'
            description = 'The open issues by milestone, unplaced first'
            notes       = @(
                'The issues in no milestone first, because nobody has placed them; then each milestone, most open first, with its context line: N open, M routed, K unrouted -- routed meaning someone has it.',
                'Each issue is one line: its number and title, then who has it -- me (assigned to you), @<login> (assigned to someone else), its worker (the size -- the worker label IS the size), or nobody -- its priority label, -- where it has none, and the deep-water mark.',
                'GitHub Spaces only. An Azure DevOps or local Space, or gh not answering, prints a Tracker line saying why and exits 0. -AsJson prints what the agent''s GET /api/ritual/triage serves. Nothing is written; Route answers.'
            )
            usage       = '{cliPrefix}Triage [-Space <slug>] [-AsJson] [-Help]'
            examples    = @(
                '{cliPrefix}Triage',
                '{cliPrefix}Triage -Space toolkit -AsJson'
            )
        }
        'Route' = @{
            category    = 'rituals'
            description = 'Answer triage''s questions, or say who takes it'
            notes       = @(
                'One gh write per switch on the Space''s repo: -Size adds that worker label and removes the other sizes; -Assign me makes you the assignee (gh issue edit --add-assignee @me), and -Assign <size> is the -Size write; -Milestone sets an OPEN milestone by title; -Priority (p1 to p4; -Severity is another name for it) adds that label and removes the other priorities the issue carries; -DeepWater adds deep-water.',
                'A size is a worker label on the repo (sonnet, opus, fable here; fable is the owner''s own seat). Deep water gets two moves -- assign Fable or split -- and Route prints them; it makes neither.',
                '-Seat <position>[.<seat>] says who takes an issue by its seat in the org chart in use (org.json), addressed as Staff -Seat addresses one; a position alone is its one seat, or, where it has a seat per Space, the seat serving the Space. A model''s seat is the -Size write of its family (Config/models.json) and takes you off as assignee; the owner''s seat is the -Assign me write and removes every size label -- one gh write either way, so a re-route leaves one answer. The issue''s card, in current/ or backlog/, gets one **Assigned:** <size|me> (seat <address>) line; with no card the issue is routed and the verb says so.',
                'On a card -- an id of its own (K7M2), or any card in a Space with no tracker or a local one -- -Assign me writes one **Assigned:** me line in the card''s footer, and -Assign <size> writes (or rewrites) its one **Agent:** line -- who is working it, or did -- with the size''s current model id from Config/models.json, and nothing else. A card''s sizes are the repo''s worker labels on a connected GitHub Space; with no connected repository there are no labels to read, so a card there takes -Assign me alone.',
                'Refused, with nothing written: no number, no switch, an unknown priority, size or milestone (the hint lists the known ones), -Assign and -Size that disagree, -Seat with -Assign, or with a -Size that is not its family, a seat that is unknown (the hint lists the seats), vacant, a pool or a person''s other than the owner''s, a seat''s model the map does not know, an undeclared -Space, a Space that is not GitHub (an Azure DevOps Space refuses -Assign too), a card given any switch but -Assign, a size with no current entry in the model map. -WhatIf prints every write and makes none. Nothing is written to the hub but a card''s **Assigned:** or **Agent:** line.'
            )
            usage       = '{cliPrefix}Route <n|id> [-Size <label>] [-Assign <me|size>] [-Seat <position[.seat]>] [-Milestone <title>] [-Priority <p1|p2|p3|p4>] [-DeepWater] [-Space <slug>] [-WhatIf] [-Help]'
            examples    = @(
                '{cliPrefix}Route 132 -Size opus -Priority p3',
                '{cliPrefix}Route 132 -Milestone "Team Agile V1" -WhatIf',
                '{cliPrefix}Route 140 -DeepWater',
                '{cliPrefix}Route 4 -Assign me -WhatIf',
                '{cliPrefix}Route K7M2 -Assign sonnet',
                '{cliPrefix}Route 132 -Seat team-lead -Priority p2 -WhatIf'
            )
        }
        'StartWork' = @{
            category    = 'rituals'
            description = 'One block a cold agent can start the work from'
            notes       = @(
                'Prints one markdown block and nothing else: how we work in this Space, the card (or the issue) and its prompt, each under a heading that names the file it came from. Pipe it to the clipboard or a file, or paste it into a fresh editor chat.',
                'How we work is the Space''s agentic/how-we-work.md when it has one (HowWeWork writes it), else one sentence derived from spaces[].howIWork. The card goes in whole, as written -- its commits, PR URL: and footer lines with it. A number no card in current/ carries is the Space''s GitHub issue of that number: its title, labels, milestone and body.',
                'The prompt is the kind''s row in startWork.prompts (Config -Set startWork.prompts.<kind>=<path>); -Prompt <path> carries another one for this call. A kind with no row, or a row whose file is missing, is refused naming the key.',
                'Refused, with nothing written: no id, an id that matches nothing (an id is never a partial name), an archived card or a closed issue, an Azure DevOps Space, a partial name from the bridge, an undeclared -Space. -Clip puts the block on the clipboard and says so in one line.',
                '-Launch hands the same block to a session: from a clone of the Space''s repository (its origin is the Space''s GitHub address), with claude on the PATH, it adds a worktree under .claude/worktrees/, starts claude there on the block (as its stdin, from startwork-<ref>-<stamp>.block.log) with the model the item''s size names (sonnet or opus) and its output to startwork-<ref>-<stamp>.log at the repository root, prints the PID and the log, and returns. Sized fable (the owner''s own seat), assigned to you, or no size: refused, with the hint to route it. -WhatIf prints the commands and starts nothing.'
            )
            usage       = '{cliPrefix}StartWork <id> [-Clip] [-Prompt <path>] [-Space <slug>] [-Launch] [-WhatIf] [-Help]'
            examples    = @(
                '{cliPrefix}StartWork 23A3',
                '{cliPrefix}StartWork 23A3 -Clip',
                '{cliPrefix}StartWork 4 -Prompt agentic/new-issue.prompt.md',
                '{cliPrefix}StartWork 23A3 -Launch -WhatIf'
            )
        }
        'OrgChart' = @{
            category    = 'rituals'
            description = 'The org''s tree: who sits in each seat'
            notes       = @(
                'One line per seat -- the position (or the seat''s own roleTitle), a middle dot, the model as the file writes it, then [space] and (session), and a middle dot and merges on the seat that holds the merge -- indented by level. A vacant seat -- one with no model and no person -- says vacant; the owner''s line shows the person and no model; a position with no seats is a pool, one line with its default-model text. No machine is printed. The text ends with an empty line and the count, staffed: <n> of <seats> -- every seat of every position, the owner''s too, a pool counting none, and a seat staffed when it names a model or a person. An org has exactly one seat that merges: where the tree has none or more than one, the text ends with one more line, Warning: and a sentence naming the seats and the Staff call that fixes it. The positions are the hub''s org file (org.json at the hub root, beside hub.json; docs/hub/org.md), one tree of it in use.',
                '-Tree <id> prints another tree of the file by id. -AsJson prints the tree as the agent serves it, less the fields only the agent adds: the active tree''s id, and the tree with its title, size, descriptions, room and preset and its positions in tree order, each with its level, prompt, reports-to, default model, recommend and seats, a seat''s state derived (staffed when a model or a person is named, vacant when neither is), and the tree''s merging -- the addresses of the seats that hold the merge, in tree order -- and mergingWarning, the warning''s sentence, or null where exactly one seat merges.',
                'Reads one file and writes nothing; Staff is the file''s writer. The file is checked first -- a duplicate id, a reportsTo that names no position, a loop, not exactly one root, a prompt that is not a file in the hub''s agentic folder -- and a file that fails is a stated refusal naming what is wrong. No hub configured, or no org file in it, is refused too. A key the tool does not read is ignored with a warning.'
            )
            usage       = '{cliPrefix}OrgChart [-Tree <id>] [-AsJson] [-Help]'
            examples    = @(
                '{cliPrefix}OrgChart',
                '{cliPrefix}OrgChart -AsJson',
                '{cliPrefix}OrgChart -Tree branch'
            )
        }
        'Releases' = @{
            category    = 'rituals'
            description = 'Which release each card shipped in, read from git'
            notes       = @(
                'A release is a tag named <major>.<minor>.<patch>, with or without a leading v, in the Space''s clone on this machine -- spaceCheckouts.<slug>.path, else the folder you stand in, a nav shortcut or <wsRoot>/<repo> (the one checkout resolver). A prerelease tag (v1.7.0-rc.1) is not a release. Local tags only: it never fetches, and it always says the tags may be behind the remote and when the clone last fetched (its FETCH_HEAD), or that it never has.',
                'Which hashes stand for a card: the bullets Land writes, - <hash> #<n> squash-merged to <base> <day>, when the clone has any; otherwise its other commit bullets the clone has. A hash the clone does not have is skipped. Each is in its earliest release, by version; the card shipped in the LATEST of those, because a card ships when its last commit ships, and in none while any of them is in none. A release''s cards are the cards it shipped first. A card is its folder and its file: a fresh card in current/ beside an archived round of its name is two cards.',
                'Prints each release newest first with its date and its cards, then the cards not in a release yet (a hash the clone has, in no release), then the cards whose commits are not in this clone (bullets, none the clone has), then the cards with no commit (no commit bullet at all) -- never dropped. -Card <id> prints that card''s line alone, for each card of that id: Shipped in v1.7.0, Not in a release yet, Commits not in this clone, or No commit.',
                'Each missing part is a sentence and exit 0: a Space that is not on GitHub, no clone of its repository here (naming spaceCheckouts.<slug>.path), a clone with no release tags. Refused, exit 2: an undeclared -Space, a -Card that names no card of the Space''s current/ or archive/ (an id is never a partial name). -AsJson prints what the agent''s GET /api/ritual/releases serves, text included. -CardsOnly reads only what the cards need and asks the tracker nothing, so no GitHub milestone is read (the agent passes it for a card page''s Shipped in line); -Card implies it. Writes nothing.'
            )
            usage       = '{cliPrefix}Releases [-Space <slug>] [-Card <id>] [-CardsOnly] [-AsJson] [-Help]'
            examples    = @(
                '{cliPrefix}Releases',
                '{cliPrefix}Releases -Card K7M2',
                '{cliPrefix}Releases -Space toolkit -AsJson'
            )
        }
        'Staff' = @{
            category    = 'rituals'
            description = 'Save an org, staff a seat, or choose the one in use'
            notes       = @(
                '-Preset S|M|L saves a tree in the hub''s org file (org.json at the hub root; docs/hub/org.md) from the preset of that size, creating the file when there is none. The tree carries preset: <the preset''s id>, and the default models, each stored as a model id from Config/models.json (a family resolves through its current block): the VP of engineering and the team leads Opus, the VP of product Fable with merges: true on its seat, the intern and the butler Haiku, and every builder pool''s line Sonnet (each default by the role a position names, not its id). The PM, the test runner and the merge stand-in start vacant.',
                '-VpEngineering and -VpProduct put another model in those two seats (a family or a model id). -Owner names the owner, the root''s seat, a person and never a model ("You" otherwise). -Title names the tree in place of the preset''s title.',
                'The tree''s id is -Tree, else the preset''s id, then <id>-2 and <id>-3. An id that is already a tree is refused, never overwritten, and so is a fourth tree. A saved tree is a draft: -Preset never changes the tree in use, and -Activate <tree-id> is the one way to choose it (not with -Preset). The first tree of a new file is the only one, so it is the one in use; adding a second to a file that names none in use names the one that was, never the draft.',
                '-Seat <position>.<seat> -- or the position''s id alone, where the position has exactly one seat (refused, naming its seats, where it has more) -- edits one seat of a saved tree, active or not: the tree in use, or the one -Tree names. -Model (a family or a model id, stored as the id), -Person, -Session (the session''s name), -Space (a Space the toolkit knows, a team lead''s) and -Merges are the seat''s own; -RoleName (the role file) and -RoleTitle are the position''s, so they change every seat of it. The owner''s seat, the root''s, takes -Person and -Portrait only: -Model on it is refused. An empty value takes that key away. It prints one line, <position>.<seat>: <before> -> <after> -- each id quoted, ''x.y''.''z'', where either holds a dot -- and a call that changes nothing writes nothing.',
                'An org has exactly one seat that merges (docs/hub/org.md, "The merge: one seat"). -Merges gives the seat the merge by MOVING it: the flag is set on this seat and taken off every other seat of the same tree that holds it, and the change line ends (the merge moved from <seat>), naming each -- so one call brings a tree from none or two merging seats to exactly one, where a refusal would take two calls and pass through none. -Merges:$false takes the flag off this seat alone. A stand-in covers the merge the same way: Staff -Seat <stand-in> -Merges for the cover, then Staff -Seat <holder> -Merges to give it back. Any write that leaves the tree with no merging seat or more than one prints OrgChart''s warning on the line after its change line, -WhatIf''s included.',
                '-Vacate empties the seat: it takes the seat''s model and its session away, and nothing else -- a person, the seat''s Space, its own role title, its merge and every other key stay, so a seat with a person still reads staffed. It goes alone: with -Model, -Person or -Session it is refused as a contradiction, and beside -Space, -RoleName, -RoleTitle, -Merges or -Portrait as a second change (a portrait is kept, as a person is). The owner''s seat is never vacated. A seat with no model and no session writes nothing. -IfMatch and -WhatIf work with it as with any -Seat edit.',
                '-Portrait <id> chooses a seat''s picture on the Org page, on a seat consts.json org.portraitSeats names -- today every seat -- and an id is refused on any other, naming the seats that take one: one of consts.json org.portraits -- the cast''s people (minimalist, pm, dev-hero, designer, ultrawide, ops-dev, new-hire, vibemancer, qa) and the candidate characters of consts.json org.portraitCandidates while it lists any. An id that is not one of those portraits is refused, naming them. A chosen portrait is unique across the tree: an id another seat of it reserves -- its own portrait, else, for an executive, its face (consts.json org.executivePortraits), whether the seat is staffed or vacant -- is refused, naming that seat; the id the seat already stores is a re-choice and writes nothing. Any write after which a portrait would be reserved by two or more seats, and by more than before -- a -RoleName that gives a position a VP''s role file included -- is refused the same way, naming the seats. -Portrait '''' takes the key away on any seat, so a hand-written portrait the reader ignores can be removed: the seat''s own default picture. The seat''s name and its position''s title do not change with it. OrgChart prints it after the seat''s line.',
                '-IfMatch <sha256> is the SHA-256 of the org file''s bytes as you read them (the Org page sends the etag GET /api/ritual/org served): a file that has changed since is refused, and nothing is written. Without it, -Seat edits the file as it is now.',
                'Every write keeps every other tree, key and note in its order, is checked with OrgChart''s own checks before it lands, and goes out as two-space JSON, UTF-8 with no BOM -- a created file LF, an edited one with its own line ending. -WhatIf prints the file it would write and writes nothing. A refusal writes nothing. Hand edits to the file keep working.'
            )
            usage       = '{cliPrefix}Staff [-Preset <S|M|L>] [-Tree <id>] [-Title <text>] [-Owner <name>] [-VpEngineering <model>] [-VpProduct <model>] [-Seat <position[.seat]>] [-Model <model>] [-Person <name>] [-Session <name>] [-Space <slug>] [-RoleName <file>] [-RoleTitle <text>] [-Portrait <id>] [-Merges] [-Vacate] [-IfMatch <sha256>] [-Activate] [-WhatIf] [-Help]'
            examples    = @(
                '{cliPrefix}Staff -Preset S -Owner Sam',
                '{cliPrefix}Staff -Preset M -Tree branch -VpProduct opus -WhatIf',
                '{cliPrefix}Staff -Seat vp-engineering.vp-engineering -Model opus -Session desk-one',
                '{cliPrefix}Staff -Seat merge-stand-in -Merges',
                '{cliPrefix}Staff -Seat owner.owner -Person Sam',
                '{cliPrefix}Staff -Seat owner -Portrait new-hire',
                '{cliPrefix}Staff -Seat vp-product -Model fable',
                '{cliPrefix}Staff -Seat vp-engineering -Vacate',
                '{cliPrefix}Staff -Activate branch'
            )
        }
    }
}
