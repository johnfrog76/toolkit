# agentic/org/ -- the org's roles

This folder holds the **roles** a team can staff when it works a Space with agents. Each role is one
`<role>.prompt.md`, written as a job description. A task prompt in the folder above (`new-issue`,
`pr-ship`) is something you run once. A role is an office someone holds, or a job an agent does on a
card, so the roles share one shape and live together here. Two files beside them are not roles:

- **`seat.prompt.md`** is where every seat starts, whatever its role. It runs `tkOrgChart -AsJson`, finds
  the seat whose `session` is its session's name, reads the role its position names, notes the seat it
  reports to, the seats that report to it and the seat that `merges` -- each with its session, which is how
  they are reached -- then reads its Space's `AGENTS.md` and how-we-work note, and then the day. So a seat is
  told only its session's name, never which role file to read. Where there is no org to read (no `tkOrgChart`,
  or no `org.json` yet), or its position names no role, it asks the owner.
- **`the-merge.md`** is the merge duty, read by whichever seat has `merges`. It is not a `*.prompt.md`, so it is
  not a role and not in the Prompts card's list; a position that names it as its prompt is a mistake the lookup
  does not catch.

**Every role has the same headings**, in this order: **The job**, **What you own**, **What you decide**, **What
you take in, and what you hand on**, **How you work**, **What you never do**, and **If you are covering this
seat**. The title names the role (`# VP of engineering role`), and **The job** comes straight under it: two or
three plain sentences, written from the role's `drives` line in `agentic/prompts.json`, saying what the seat does
and for whom. The frontmatter's `title:` keeps the name the tools show, the title without "role" (`VP of
engineering`, the Org chart's role title). The builder's job is its loop, as seven numbered steps, which the sections below it explain. It
reads like a job description written for a valued colleague, in prose, in the second person, with each standard
carrying its reason and each hard limit stated plainly with why. It says what the role owns and nothing the
org already says. It names no machine, no session, no repository and no product.

The toolkit ships the roles, and your hub fills the seats. Which roles a team uses, who reports to
whom and which model or person sits in each seat is the hub's `org.json`
([the org chart](../../docs/hub/org.md)). `tkOrgChart` prints it, and a position names its role with
`"prompt": "<role>.prompt.md"`. A team's own way of working (card size, what a milestone means to
them, who decides what) is its Space's how-we-work note, which every role reads first.

**Every role responds to the work at hand.** A role is not a job sheet run the same way every day. Each
one tells its seat to read its situation first -- the Space, the tracker, the open cards, what waits on
whom -- with the verbs that seat would use, and then to do the job for the work in front of it. The role
sets the standards and the judgement; the work supplies the specifics.

## The roles

| Role | Takes in | Hands on | Suggested model |
|---|---|---|---|
| `build` | one card, or an issue with no card, in the hand-off block `tkStartWork` prints, and the Space's how-we-work note | a draft pull request whose card says what it did (`tkThreadHash`, then `pr-ship`), to the seat that handed it the card, with anything it found and did not fix | chosen per card by the seat that hands it out |
| `pm` | designs and specs ready to build, the owner's direction through the VP of engineering, the open issues (`tkTriage`) and the cards (`tkStatus`), the merges the seat that merges reports, and the drafts of a seat that assists it | a plan per product to the VP of engineering -- the milestones, and the cards in order, each ready or waiting on a named decision; and the board put right where it does not yet say what merged | Opus (`opus`) |
| `team-lead` | cards from the seat it reports to, for one Space, and its builders' reports | a pull request made ready, one at a time, proved and caught up with its base, straight to the seat that merges; and each finding, with a way to reproduce it, to the seat it reports to | Opus (`opus`); its builders chosen per card |
| `vp-of-engineering` | the owner's direction, the PM's plan per product, each lead's questions and findings, and the merges the seat that merges reports | each lead's queue and what it needs to do the work; the direction and priorities to the PM; the owner's decisions put to the owner one at a time; and the seats staffed to fit the machines and the budget (`tkStaff -Seat`, `-Vacate`) | the team's choice: a judgement seat |
| `vp-of-product` | readies from the team leads, each naming its pull request and head; designs, specs and drafts to judge; the owner's acceptance where the owner's eye is needed | where its seat has `merges`, a merge, reported with its hash; a finding back to a lead; and the look and the words the owner has not seen yet, to the owner | the team's choice: a judgement seat |
| `intern` | the open issues (`tkTriage`) and the active cards (`tkStatus`), joined on the id, the tracker's milestones (`gh api`, read only), and the how-we-work note | the milestones and where each stands, to the team; and proposals, to the seat it assists: milestones (a name, the items, why they go together), breakdowns of an issue or user story too big for one card, items that look done with the evidence, and a severity with its reason for each bug -- one at a time, or as a single list over the open bug backlog with the uncertain ones marked | Haiku (`haiku`) |
| `butler` | the design notes and specs in the hub and each product's repository, once a week, unattended: the Design lifecycle row (`tkEnv`), `tkStampDesign -WhatIf`, and the cards each design names | every unstamped file given its id (`tkStampDesign`, `-Hub`); and one report to the seat it reports to: what it stamped, the designs whose work looks finished with the evidence and the exact `tkMoveDesign` call for that seat to run, and what it left and why | Haiku (`haiku`) |

**The owner is not a role file.** Every role names "the owner" as the person whose word settles scope,
voice, anything a person outside the team will see, and anything that cannot be undone -- what ships and
when among them.

**The offices name each other by title; everything else by relationship.** The VP of engineering, the VP
of product and the PM are the chain every org with them shares, so their roles name each other: the PM reports
to the VP of engineering, the team leads report to the VP of engineering, and both VPs report to the owner.
Where an org has no PM, the VP of engineering holds that role too. The rest is named by relationship -- the seat
you report to, the seat you assist, the seat that merges, the builders you brief -- so the team lead, the intern
and the butler read correctly wherever a team seats them. Each role says what it takes in and what it hands on,
and a role that hands on what another takes in connects to it.

**The merge is a duty, not a role.** It is written once, in [`the-merge.md`](the-merge.md), and read by
whichever seat has `merges` in `org.json`, whatever its role: the base is the main line, the head is the one the
ready named, the branch is caught up, every check finished and passed, the whole diff says only what the card
said, and the acceptance the rules ask for is on the pull request. It merges one at a time, confirms the merge
landed, and records it itself, reporting the hash to the lead and the VP of engineering: `tkLand <id>` for work
with a card, `tkCloseItem <n> -Comment` naming the merge commit for an issue with no card, and the merge commit
alone for work with neither. A tag or a release is never part of a merge, and a rule question goes to the VP of
engineering. Every preset gives `merges` to the VP of product (`tkStaff -Preset` sets it), and the VP of
engineering never merges. The other roles only ever say "the seat that merges", so they read the same wherever
it sits. A tree has exactly one seat with `merges`, and the tools hold it there: `tkStaff -Seat <seat> -Merges`
MOVES the flag -- it is set on that seat and taken off every other seat of the tree, and the change line names the
seat it came from -- and `tkStaff -Seat <seat> -Merges:$false` takes it off. `tkOrgChart` shows `· merges` on the
seat that has it and ends with a warning, naming the seats, where a tree has none or more than one, and any
`tkStaff` write that leaves the tree so prints the same warning. A seat that finds no seat with `merges`, or more
than one, still says so to the owner, and nobody merges until the owner says who.

**A merge stand-in takes the duty by the flag moving to it.** Corporate Headquarters' merge stand-in names no
role, and the preset keeps `merges` on the VP of product's seat. When the stand-in covers, the flag moves with
the duty: `tkStaff -Seat merge-stand-in -Merges` for the cover -- the VP of product's seat loses the flag in the
same write, so the tree still has exactly one seat that merges -- and `tkStaff -Seat vp-product -Merges` to give
it back. There is no other field for it. While it covers, the org names the stand-in's seat as the one that
merges, so every lead's "the seat that merges" reaches it with no word from anyone; it starts from
`seat.prompt.md` like any seat, finds `merges` on its own seat, and reads `the-merge.md` and the covering section
of the VP of product's role.

**Every role carries a stand-in section**, headed "If you are covering this seat": what the seat's loop
is, which a stand-in runs; what waits for the holder, the decisions a stand-in does not make; and the short
list a stand-in keeps for the holder's return.

**The builder is a role here too.** A builder is handed one card rather than holding an office, so it is a
pool in `org.json` rather than a seat, but the job it does on that card is written the same way, in
`build.prompt.md`. It is the role `tkStartWork` carries at the end of every hand-off block, and it serves a
person working alone as well as a team, so it is listed for every way of working, not only with Team Agile.
`tkStartWork` finds it where a position's role is found (below), so a builder's role in your hub's
`agentic/org/` is the one handed over. A hub that wants a role the toolkit does not ship writes its own and
names it in `org.json` (see below).

## Who they are

- **The PM** is the team's memory and its sense of order. Ask it what is next, what is waiting on whom, or
  whether a thing is really done, and it can tell you, because it read the board before you asked.
- **The team lead** sees how the pieces fit before they collide. It reads every diff all the way down,
  calls nothing a flake until it has earned the word, and leaves its lane clean at the end of the day.
- **The VP of engineering** keeps the whole team moving at once. It knows what every Space has open, what
  waits on whom, and where the next hour of work does the most good, so that no lead sits idle and no two collide.
- **The VP of product** keeps asking who this is for. It reads every screen as a stranger would, and it is
  happiest when the simplest version turns out to be the right one.
- **The intern** is eager, curious and quick to ask. It fetches the milestones so everyone knows how close
  the next one is, and it fetches the pizza when the team gets there.
- **The butler** keeps the house. Once a week, on its own, it gives every design its id and points out the
  finished ones for putting away, and the best sign it was here is that nobody had to tidy anything.

## How work moves between the roles

Work goes down a chain, one step to a seat, and the record comes back up it. Who sits in each seat is
`org.json`'s; one seat may hold several steps.

1. **Plan.** The VP of product, with the VP of engineering and the owner, says which design is ready to build.
   The VP of engineering gives the PM the direction and the priorities, and the PM turns them into
   milestones per product, issues and cards, and hands the VP of engineering a plan per product. A seat that
   assists it -- the intern -- fetches the tracker's milestones and where each stands, and drafts
   milestones, breakdowns, close-outs and severities; the seat it assists decides each and makes the
   writes itself: it creates a milestone on the tracker by hand, because no verb creates one, places each
   issue with `tkRoute <n> -Milestone <title>`, which only accepts an existing open milestone, applies a
   severity with `tkRoute <n> -Severity <p1-p4>`, splits an issue into sub-issues, and closes what is done. A card with no issue cannot go
   into a tracker milestone, so the intern proposes it as a candidate for the planned release and the seat
   places it there.
2. **Hand out.** The VP of engineering gives each lead its queue from the PM's plan, in order: only cards
   that are defined, sized to how many can work at once on the machines and the budget. A card resting on an
   open decision goes to the seat that owns the decision first, and to the owner where it is the owner's.
3. **Build.** The lead briefs a builder per card -- `tkStartWork <id>` prints the hand-off block a builder
   starts from -- with the card's contract lines, the suites to run and the stop rule. Each card is built
   on its own branch from the current base.
4. **Make ready.** The lead reads the diff, proves the work, catches the branch up with its base by merge,
   and hands on one ready at a time, named by its head, **straight to the seat that merges**. It may send the
   next ahead as a pre-read, marked so; that is not a ready until it is caught up after the merge ahead of it.
5. **Merge.** The seat that merges holds the ready to [the merge duty](the-merge.md) and merges it, one at a
   time, or sends it back with a finding in one paragraph to the lead.
6. **Record.** The seat that merges confirms the merge landed and records it, at merge, in the Space whose
   tracker the pull request is on: `tkLand <id>` writes it onto the card, closes the issue and archives the
   card; with an issue and no card, `tkCloseItem <n> -Comment` closes the issue naming the merge commit; with
   neither, a dependency update say, the merge commit is the record. One line with the hash goes to the lead and
   the VP of engineering. The PM checks the board says what happened and puts right what it does not. Then the lead
   catches up its next ready.
7. **Celebrate.** When a milestone's last item closes, the intern orders pizza for the team.
8. **Keep the designs.** Once a week, as a routine the owner schedules, the butler gives every design note
   and spec with no id its own (`tkStampDesign`, `-Hub` for the hub's), and sends the seat that owns the
   product one report: what it stamped, the designs whose work has shipped, each with its evidence and the
   `tkMoveDesign` call that archives it (`-To Archive` for a note with no spec, `-To Complete -Doc <path>`
   for a built and documented spec), and what it left and why. The butler archives nothing: that seat runs
   the moves it agrees with, because running the move is the decision. Neither verb commits: a stamp in a
   product's repository goes on the butler's own branch, which the report names, and lands through that
   repository's own way of landing work.

In the sample hub's `org.json` (`samples/hub/org.json`), the VP of product and the VP of engineering report
to the owner; the PM and the team lead report to the VP of engineering; the butler reports to the VP of product,
whose seat has `merges`; the intern reports to the PM; and a builder pool sits under the team lead. Every office
there names its shipped role, which the sample hub does not copy. That is one way to seat the chain; a tree
drawn before it -- the lead or the PM under another seat, or no seat with `merges` -- still reads and draws, and
the roles only say which relationship they have to the seats beside them.

## Where a role is found

A position's `prompt` is a file **name**, never a path. The toolkit looks for it in three places, in
order, and uses the first one it finds:

1. your hub's `agentic/org/`
2. your hub's `agentic/` (where a position's prompt was always looked for, so an `org.json` written
   before this folder existed keeps working)
3. the toolkit's own `agentic/org/` (this folder)

So a role you write in your hub's `agentic/org/` under a shipped role's name wins over the shipped one,
and a hub can name a shipped role, such as `intern.prompt.md`, without copying it. A name found in
none of the three places is refused by `tkOrgChart` with the sentence that says where it looked
([What is checked](../../docs/hub/org.md#what-is-checked)).
