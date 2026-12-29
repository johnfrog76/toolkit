# Azure DevOps -- the add-on, end to end

**Azure DevOps is something you plug in.** The product is cards -- files in a hub, a board, a record of
your days -- and it runs with no tracker at all. The Azure DevOps add-on ties a card to a work item and a
pull request, so that work done once is accounted for in two places: the card for the engineer, the
board for the organisation. This document is for anyone working on that add-on, and it stands alone:
everything a person or an agent needs is here or one link away, in the order every add-on's document
follows ([the modules guide](README.md#what-an-add-ons-document-must-contain)).

"We love ADO. We
support ADO. We can turn off ADO and use our cards."

> **A naming trap, first.** Folders called `ado` hold MORE than Azure DevOps: `agent/ado/` and
> `web/src/modules/ado/` also hold the card core (the status route, Daily, the board, the Environment
> card). The name is from when the product was an ADO tool; the rename is roadmap phase 8. **Being in a
> folder called `ado` does not make something part of this add-on** -- the tables below say what is.

## Contents

1. [The switch, and its scope](#the-switch-and-its-scope)
2. [What the add-on owns](#what-the-add-on-owns)
3. [Turning it on](#turning-it-on)
4. [The verbs](#the-verbs)
5. [The routes](#the-routes)
6. [The web UI](#the-web-ui)
7. [What it writes into a card](#what-it-writes-into-a-card)
8. [Tiers: what happens when ADO does not answer](#tiers-what-happens-when-ado-does-not-answer)
9. [The tests](#the-tests)
10. [Known gaps](#known-gaps)

## The switch, and its scope

Two questions, two answers, and they are not the same thing.

**Is THIS ORG connected?** -- `spaces[].status`, per Space, in `hub.json` (or the machine's patch):

| Status | Means | Azure DevOps is |
| --- | --- | --- |
| `active` | the org talks to ADO | probed, and used when it answers |
| `local` | the org works from its cards, by choice | never contacted |
| `archive` | a finished engagement, kept for looking back | never contacted |

**Is ADO part of what this machine SHOWS?** -- derived, one rule in each half
(`Scripts/Test-AdoEnabled.ps1`, `ado_enabled()` in `agent/core/config.py`, held together by
`Tests/fixtures/ado-enabled/table.json`):

```text
ON   when  features.ado is true
     or    features.ado is absent AND the ACTIVE org's status is "active"
           AND its tracker is Azure DevOps ("ado", Scripts/Resolve-Tracker.ps1 / tracker())
OFF  otherwise
```

It follows the org you are in. `features.ado` is the engineer's flag (top-level, `config.local.json`)
and its usual answer is ABSENT; set it to say otherwise. A connected GitHub Space is `active` too, and
its tracker is GitHub, so Azure DevOps reads **off** there -- the inventory's row says why, `follows the
org you are in: <slug>'s tracker is GitHub`, beside `GitHub issues on` -- and a Space that is `active`
with no address is off the same way. It decides what is shown -- `Setup`'s `az` checks, the inventory's
row, `/env`'s `ado` block, the New card dialog's tabs -- and **unregisters nothing**: an ADO verb typed by
name still answers, with its tier sentence ([Known gaps](#known-gaps)). `Menu`'s rows are the TRACKER
verbs, shown wherever there is a tracker to answer them: where Azure DevOps is on, and on a connected
GitHub Space, where they answer through `gh`.
[Configuration](../CONFIGURATION.md#featuresado-is-not-like-the-other-flags) has the long version.

## What the add-on owns

| Half | Azure DevOps's | NOT Azure DevOps's, though it sits beside it |
| --- | --- | --- |
| CLI | eleven verbs and the work-item form of `NewPrompt` (below), the `Scripts/` they run, the tier check | `NewPrompt -Title`, `Archive`, `Billable`, `Status`, `Sync`, `ThreadHash` |
| Agent | `ado/accounting.py` -- `/prs`, `/work-items`, `/dashboard`, `/dashboard/pipelines/{project}`; the identity those filter by | `ado/status.py`, `ado/reporting.py` (Daily, engagement), `ado/pr_comments.py` (reads files), `ado/bridge.py` |
| Web | `MyWork`, `MyPRs`, `Dashboard`, the work-item tab of the New card dialog, *Open on Azure DevOps* and *Create PR* on a card, the repo filter, `ConnectAdoCard` | `Board`, `PromptStatus`, `PromptDetailPage`, `Billing` (Daily), `EnvCard`, `ConfigSettings` |
| A card | the `**ADO Link:**` line, the `PR URL:` line, the review rounds | everything else ([the card](../hub/cards.md)) |

## Turning it on

Nothing to install in the Toolkit. On the machine: the Azure CLI (`az`), signed in (`az login --allow-no-subscriptions`, [below](#signing-in)), with the
`azure-devops` extension. Then one action, in one place:

```powershell
tkConfig -Set spaces.<slug>.org=https://dev.azure.com/<your-org> -Hub
tkConfig -Set spaces.<slug>.status=active -Hub
tkSwitchSpace <slug>
tkSetup                       # states the tier; az problems are said here
```

or in the web UI: the avatar, Settings, the organisation -- its **Tracker address** and **Status**.
Optional per org: `tenant` (when the org is not in your default directory) and `projects` (which
projects the PR, work-item and dashboard reads cover -- `tkConfig -Set "spaces.<slug>.projects=Name/repo; Other/repo2" -Hub`,
the same text in the Settings row, or `tkConnect <slug> -Discover` then `-Projects`).
`email` in `config.local.json` is who "me" is; unset, it falls back to the `az` account.

### Signing in

Signing in is **yours**: it is said and checked, never run. The one command is
`az login --allow-no-subscriptions` -- an Azure DevOps organisation needs a tenant sign-in, not an Azure
subscription, and a plain `az login` fails for an account that has none. It lives in one place,
`consts.json` `signIn.azCommand`, and every shipped hint reads it: `Setup`'s and `Env`'s `az login`
rows, `Connect`'s step 2 (and the web's connect page, which shows what the verb says), `Status -Board`'s
refusal, the agent's identity sentence, and a refused sign-in's next step, whose `{azCommand}` each half
fills from it. A 403 from Azure DevOps ("Access denied") and a token `az`
could not give (`Run 'az login' first.`) say `az login` as they always did; a sign-in Azure DevOps
refuses is the next section's.

The web says it in one short strip, **Sign in to Azure DevOps**, above the page on every page you work
from (the shell's, not a module's; `web/src/shell/SignInStrip.tsx`): the command, **Copy**, and **Check
again**, which asks for `GET /api/env?refresh=1` -- the System card's own refresh -- so the strip goes
once you have signed in. It is shown in **one** state only: an `active` Space whose address names Azure
DevOps, with `az` installed and not signed in. Not on a `local` or archived Space (nothing asks `az`), not
on a GitHub Space, not when `az` is missing (the Environment card says install it), not when signed in.
The agent decides, so the web re-derives nothing: `/env` carries `azSignIn` (the field's name is
`consts.json` `signIn.envField`) as `{needed, installed, signedIn, command}`, probed by `az account show`
behind the same 45-second cache as the reachability probe (`agent/core/signin.py`). The strip is
informational -- a neutral surface and a status role, never the error colour: being signed out is a next
step, not a failure. The app never signs in for you.

Team Agile's chair does not name signing in as its suggested next move on an Azure DevOps Space: Team
Agile is not on there, because an Azure DevOps Space's answer to "How do you want to work?" is `team`,
derived and locked, and the module is on only where the answer is `agents`
([the suggestion](solitaire-agile.md#the-suggestion-one-next-move-derived)). The strip is the next move
there.

### Signing in with a personal Microsoft account

A personal Microsoft account -- an `@outlook.com` or `@gmail.com` sign-in -- in an organization backed by a
Microsoft Entra directory is the case where signing in works for one half of the tool and not the other:

- **The token.** `az account get-access-token`, which every verb's REST call uses, gives a token Azure DevOps
  accepts, so `GetPRComments`, `NewPR` and `NewItem` can work.
- **The `az devops` extension** still presents the account's older Microsoft-account identity and is refused
  with `TF400813 ... not authorized`. Signing out of the extension does not change that. A **personal access
  token** does: create one for the account in the organization, then store it with
  `az devops login --organization <org>`, which keeps it in the operating system's keychain. The toolkit
  never stores or reads a token itself.
- **The tenant.** If the Space pins a directory (`spaces.<slug>.tenant`) the account is not a member of,
  the token request fails with `AADSTS50020`. Set the tenant to one the account is in, or remove it.

Set a machine up in this order:

1. Make a personal access token for the account at `https://dev.azure.com/<org>/_usersSettings/tokens`
   (User settings, then Personal access tokens), with the scopes the verbs use: Work Items (Read & write)
   and Code (Read & write). Name it after the machine.
2. `az logout`
3. `az login --allow-no-subscriptions`
4. `az devops login --organization https://dev.azure.com/<org>`, then paste the token when asked. It is
   kept in the operating system's keychain.
5. Check: `{prefix}Env` shows the ADO Add-on row as `connected (<org>)`. A refused sign-in shows there instead, naming its code.

**Each machine gets its own token.** A token is stored in that machine's keychain and Sync does not carry
it. Making one per machine, named for it, means a lost machine's token can be revoked alone.

**A refused sign-in says so.** Every Azure DevOps REST call a verb makes goes through one rule
(`Invoke-P20AdoRest`, `Scripts/Get-AdoToken.ps1`): it sends `X-TFS-FedAuthRedirect: Suppress`, so the
service answers a refused identity in words rather than with a redirect to its sign-in page, and it reads a
401, a redirect, a page of HTML where JSON was asked for, or a `TF400813` / `AADSTS<digits>` code in an
error body as a refusal -- never as an empty answer. The sign-in page is one rule wherever it is read, a
response body here and `az`'s words below alike (`consts.json` `signIn.refusalPageRegex`, read ignoring
case): a `<title>` that starts `Sign in`, a `<!doctype html>` anywhere, or a body that starts with `<html`.
The verb exits 2 with `Azure DevOps refused the sign-in
(<code>) for <what was asked>.` and a hint naming the three ways through above ("Sign-in refused" under
[the CLI reference's errors](../CLI.md#errors)). The verbs that reach Azure DevOps through `az` rather than
the REST API -- `MyWork`, `MyPRs`, `EditItem`, `Land` and the work-item read in `NewPrompt <id>` -- say a
refusal the same way when what `az` printed quotes one: `Azure DevOps refused the sign-in (<code>) for <what
was read>. az said: <its words>`, the same hint, exit 2. They read `az`'s words by `Env`'s rule, below
(`Get-P20AzReadRefusal` asks `Get-P20AdoProbeRefusal`); a failure that quotes no refusal reads as it always
did. `Env`'s **ADO Add-on** row does the same with what its
`az devops` probe was told -- `refused the sign-in (<org>, TF400813) -- sign in again (az login
--allow-no-subscriptions), check spaces.<slug>.tenant, or az devops login with a personal access token` -- rather than `unreachable`, and
`Setup` points here. The web UI says the same: the agent's tier probe reads what `az devops` was told by the
same rule -- a `TF400813` or `AADSTS<digits>` code, a 401 said as a status (never a 401 that is only a number
in the words), or the sign-in page -- and `GET /api/env`'s `checks.adoReachable` carries the row's sentence and
`refusal: {code, nextStep}`. The web UI shows the state and the code, never the next step: the System page's
Azure DevOps card reads `Refused the sign-in (<org>, <code>)` with one link under it, `How to sign in again`, to
this section; the summary `Azure DevOps refused the sign-in (<code>)`; and the tier pill's and the Dashboard
badge's tooltips end `refused the sign-in (<code>)`. The codes, the patterns and the sentences are `consts.json`
`signIn`'s, and `Tests/fixtures/ado-refusal/table.json` holds the CLI and the agent to one table.

### The demo Spaces: one per grain

A Space's grain follows its tracker (D-W17), and the toolkit ships one Space per grain to try it on --
each an invitation, none required, each with a tip at the foot of Home (`Config/settings-workflows.json`,
the entries that name a `space`):

| Space | Slug | Ships as | What it is |
| --- | --- | --- | --- |
| **Demo** | `demo` | `local`, no address | the out-of-the-box Space `tkStart` lands in: RecipeBox's cards, no tracker, no login. Its tip: "This is the Demo Space: cards with no tracker. Everything works from the files." |
| **GitHub demo** | `github-demo` | `local`, address `https://github.com/johnfrog76/recipe-box-demo` | the same product tracked on a small PUBLIC repo, declared by `samples/hub/hub.json` (a real address cannot go in `config.default.json`, Portability Clause 2a) with four cards linked to its issues. Its tip, `connect-github`, walks `/connect/github-demo`: sign in with `gh` and keep the demo repo, or give it your own |
| **Azure demo** | `azure-demo` | `local`, no address | "Example" renamed and made honest: the Azure DevOps on-ramp. There is no public Azure DevOps organisation to point at, so it is *ready for yours*: `tkConnect azure-demo -Address https://dev.azure.com/<org>` (or `/connect/azure-demo`) is its one door, writing the address and making it active; then `az login`, said and checked, never run. Until then it is two sample cards in `samples/hub/azure-demo/` and is never probed. Its tip, `connect-azure`: "Set up an Azure DevOps-linked Space. Give the Azure demo your organisation's address and sign in with az." |

**GitHub is offered first wherever a tracker is offered** (the owner's call, D-G16) -- order, not capability: Azure DevOps stays a fully supported tracker, and the connect wizard, the Quick start and the tips name GitHub before it.

**The Azure demo's slug was once `test`, and the old slug still answers.** A machine whose
`hub.json` or `config.local.json` still patches `spaces.test`, or whose `activeSpace` says `test`, reads
it as `azure-demo` -- a nameless hub entry keeps its `promptsFolder`, so a connected Example's cards stay
in `<hub>/test/` -- and `tkSwitchSpace test`, `tkConnect test` and `tkConfig -Set spaces.test.<field>`
take the old slug and say the new one once. The rule and its table are in
[Configuration](../CONFIGURATION.md) ("The Azure demo's slug was `test`"). A machine that set
the old Example's address through `Config` before it became the Azure demo reads `local`: one `tkConnect azure-demo -Address
<url>` makes it active again.

**The GitHub demo ships `local` on purpose.** A cold machine has no `gh` login, and an `active` Space that cannot be
probed fails the System page's tracker check -- "GitHub did not answer", its card moved to the top of the
Environment panel -- the first thing a new user would see. Local, it is never probed: the tracker card
reads `Not configured`, not counted as a check, the Board shows its cards, and the connect
wizard's step 1 reads "local until you connect it" with the address already filled in. Saving it
(`tkConnect github-demo -Address https://github.com/johnfrog76/recipe-box-demo`, or **Connect** on the page)
makes it active; step 2 is `gh auth login`, said and checked, never run. The tip retires itself then.

**The repo is seeded once, by its owner**: `samples/seed-recipe-box.ps1` reads
`samples/recipe-box.seed.json` -- four files (a README, a design note, a spec, a docs page), the house
labels, three milestones and a dozen issues -- and writes them through `gh`, skipping anything already
there. No suite runs it and nothing in the toolkit writes to GitHub to set it up. Until it has run, a
connected GitHub demo answers every read with one sentence -- `johnfrog76/recipe-box-demo: gh cannot read
this repository -- it does not exist yet, or it is private to an account this gh login is not` -- in
the card's `reason` line, never an error (`gh_repo_reason` in `agent/ado/accounting.py`).

## The verbs

Twelve verbs are on `$script:ModuleState.AdoCommands` in `utilities.psm1` -- eleven of them this add-on's, and `LogPeerReview`,
which is growth's -- plus ONE FORM of a twelfth of the add-on's: `NewPrompt <id>` needs ADO, `NewPrompt -Title` does not, so
the verb itself is not on the list. Ten of the twelve
check the tier ONCE, before running, and say what is unavailable and why -- never a silent empty result,
never a raw API error. `Dashboard` has its own Tier 2 view of local cards and repo status, and `LogPeerReview` has no tier check at all.

The table below has the eleven that are the add-on's, and the `NewPrompt <id>` form; the twelfth name on the list is `LogPeerReview`, a growth verb that logs a review of a colleague's pull request and is org-scoped. Being on the list does one thing: `Menu` leaves its row out where no tracker is shown, and marks it `(unavailable)` at Tier 2 or 3. It is not a tier check on the verb itself.

| Verb | Does | Touches a card? |
| --- | --- | --- |
| `NewPrompt <id>` | scaffolds a card from a work item, with its comments (the `-Title` form needs no ADO and is not part of this add-on); with no `az` token to read the comments it refuses (exit 2, naming `az login`) and writes nothing | creates it |
| `NewItem <title> [-Type]` | creates a work item from the terminal | no |
| `MyWork` | work items assigned to you | no |
| `MyPRs` | your active pull requests across the org | no |
| `Dashboard` | PRs across projects, assigned items with staleness, recent pipeline runs | no |
| `NewPR [<card>]` | the ship-it step: opens the PR, moves the work item to Code Review, comments on it, writes `PR URL:` into the card. Named by id from outside the code repository, the card's `ADO Link` and `## Branch` answer; a project it cannot tell is refused, never guessed; `-WhatIf` calls nothing | writes `PR URL:` |
| `PublishPR [<card>]` | the ship flow's second stage: flips the card's draft pull request to ready (`PATCH` with `{"isDraft":false}`, the token `NewPR` takes). A card with no `PR URL:` line, a pull request already ready and a GitHub pull request (`gh pr ready <url>`) are refused; `-WhatIf` prints the call and sends nothing | writes `PR published: <url>` under `PR URL:`, once |
| `GetPRComments [<pr>]` | fetches review threads and appends them to the card; append-only, safe to re-run. Never asks a boards-only project (`hasRepo: false`): with no `-Project` it reads the pull request where Azure DevOps says it lives, or searches only projects with a repository for a branch, and refuses naming `-Project` and `-Repository` when it cannot tell; the web's "Fetch PR comments" sends the row's project and repository ([CLI](../CLI.md), "Which project `GetPRComments` reads, on Azure DevOps"). On a GitHub Space it answers through `gh` -- inline comments, the conversation tab and review summaries; the card's `PR URL:` names the repository ([CLI](../CLI.md), "On a GitHub board") | writes `PR URL:` if absent; appends rounds |
| `ReplyPR <pr> <thread> [-Comment <n>] [-Reply "..."]` | posts a reply to a thread, optionally setting its status, and fills that thread's `Reply:` slot and its `Posted:` line in the card; with `-Reply` left off it posts the reply already drafted in the slot, and a thread whose `Posted:` line has a value is refused; `-Comment <n>` names which round's block of the thread is filled, and the PR Comments page passes it. On a GitHub Space it answers through `gh`: `fixed` / `closed` resolve the thread, `active` reopens it, and `byDesign` / `pending` / `wontFix`, which GitHub has no word for, are refused before anything is posted ([CLI](../CLI.md), "Answering on a GitHub board") | fills the slot |
| `AddPRReview <pr>` | an AI code review as inline comments; needs `ANTHROPIC_API_KEY`; run it from the PR's own repository. On a GitHub Space no checkout is needed: the diff comes from GitHub and the findings are one review ([CLI](../CLI.md), "AI review (optional)") | no |
| `CloseItem <id> -Comment "..."` | closes or resolves the work item; `-WhatIf` prints the transition without calling ADO | no |
| `EditItem <id>` | changes what the item says or wears (title, description, sprint, assignee, tags); on a GitHub Space `-Pin` / `-Unpin` are the tracker's own pin (`gh issue pin` / `unpin`, three per repository; a fourth is refused as "GitHub pins three issues per repository; unpin one first"), and on Azure DevOps they are a stated refusal -- a work item has no pin; `-WhatIf` prints the edit | no |

**Two ledgers.** The card is the engineer's record; ADO is the organisation's. `NewPR` posts to both.
**Nothing reconciles them automatically**: `Archive` moves the file and does not touch ADO, so Done here
is not Closed there -- run `CloseItem` too, or, once the pull request is merged, `Land`, which runs
`CloseItem` and `Archive` as they are after recording the merge commit on the card. `Land` is not on the
add-on's list: it asks whichever tracker the card's `PR URL:` names, and a card with no issue behind it
still lands. [The CLI reference](../CLI.md#command-reference) has every
switch.

## The routes

**Every hub route reads a file the same way.** The card routes (`/status`, `/status/{filename}`, `/backlog`, `/pr-comments`), the engagement cards' counts and the stress files take each hub file from its folder's own listing, so a link in the hub that leads out of the hub -- to a file or to a folder -- is not served: it answers as a file that is not there, and a list does not show it ([`agent/README.md`](../../agent/README.md), "Every hub route reads a file the same way"). The terminal's verbs follow the same rule: `Status`, `Backlog` and every verb that finds a card by id or name read no card through such a link and name it, and `Archive` does not move a card into an `archive/` that is one ([the hub](../hub/README.md), "The hub's folders are read in place, by one rule in both halves").

| Route | Tier | Reads |
| --- | --- | --- |
| `GET /api/prs` | 1 | ADO via `az`, filtered by the resolved identity; each row carries `role` (`Author` or `Reviewer`, the words in `consts.json` `prRoles`), `reviewers` (name, unique name, Azure DevOps's vote and whether they declined, from the same `az repos pr list` row), `has_declined` on each reviewer, `my_vote` (the signed-in user's own vote, or null when none of the reviewers is them: matched by Azure DevOps identity id -- taken from the `createdBy` of a pull request of yours in the same reads, else one `az devops invoke` read of the connection data per organisation, cached -- or by unique name equal to the identity, ignoring case: either rule matches), `my_declined`, `is_draft`, and `open_threads` (open threads in the card that fetched its review comments, or null when none has) |
| `GET /api/status` | 2+ | the Card model; on a GitHub Space at Tier 1 each card also carries `pinned` -- its issue is in the repository's pinned set, asked once per repo by `gh api graphql` and dropped when `EditItem` runs; at Tier 2, on Azure DevOps and with no tracker `gh` is not asked and `pinned` is false |
| `GET /api/backlog` | 2+ | the Backlog's rows, a folder read ([releases](../hub/milestones.md#the-backlog-the-order-as-a-table)), and each release's state from the Space's clone's local tags; on an Azure DevOps Space a **404** naming `MyWork` -- the company's backlog is in Azure DevOps, so ToolKit shows none, and `Backlog` refuses the same way |
| `GET /api/work-items` | 1 | ADO via `az` (WIQL); on a GitHub Space `gh issue list`, with `?state=open\|closed\|all` and `?all=1` as the Issues tab's two agent axes; a gh row carries `pinned`, GitHub's own `isPinned` |
| `GET /api/issue-report`, `GET /api/milestones` | 1, GitHub only | the Stats tab: the report read from the Studio ledger's entry for the Space ([the Studio](studio.md)) -- no `gh` call of its own -- and `gh api .../milestones?state=all` with `reached` derived -- every issue closed and at least one -- through the core's one kept milestones read (`accounting.kept_milestone_rows`, a minute per repo, shared with Team Agile's `GET /api/ritual/milestones`, read again on `?refresh=1` and forgotten when a verb runs through the bridge) |
| `GET /api/design`, `GET /api/design/{folder}/{name}` | 1, GitHub only | the repo's `design/` and `spec/` via `gh api .../contents` (Studio S2); an owner-grained address is a 400. The list also carries `checkout`: the active Space's clone on this machine, searched on every request -- `spaceCheckouts.<slug>.path`, then the nav shortcuts' paths, then `<wsRoot>/<repo>`, each checked against the repo (`space`, `key`, `path`, `root`, `ready`, `source` -- `configured` or `found` --, `reason`; `agent/core/checkout.py`), which decides whether a row offers `MoveDesign`'s roads ([Studio](studio.md), "The web UI"). One document carries `file_path`, its absolute path on this machine where it was read from the Space's ready checkout, else `""` |
| `GET /api/docs`, `GET /api/docs/{path}`, `GET /api/docs/asset/{path}` | 1, GitHub only | the repo's `README.md` and `docs/` tree, one document (with `issues`, the repository's issues on github.com, or `""` when it has them turned off; and `file_path`, its absolute path on this machine where the Space's checkout is ready here and holds it, else `""`), one image's bytes -- via `gh api .../contents`, the same gate and cache as `/api/design` (D-S12); an image past the 1 MB the contents route inlines is read from `gh api .../git/blobs/<sha>`, up to 10 MB, and past that is a 413 with a sentence; a document path that is not `README.md` or a `.md` under `docs/`, an image path that is not an image, or any path with a `..` in it, is a 404 before `gh` is asked |
| `GET /api/dashboard` | 1 | ADO via `az`, plus local repo health |
| `GET /api/dashboard/pipelines/{project}` | 1 | ADO via `az` |
| `POST /api/cmd/{name}` | the verb's own | the bridge: runs any verb in the CLI's command table, so the verbs above are callable from the browser with no backend change |

The Sprint tab's three routes -- `GET /api/stress-status`, `GET /api/stress-sprint-activity` and
`GET /api/stress-repos` -- are gated on the Space's `features.sprintAwareness` and answer as off
without reading anything where it is off. With it on, all three read the hub-root stress log
one way, and no shape of it fails one of them (`stress-repos` takes only its default repository from
it): a log that is missing, unreadable or not an object, or that names another Space, no Space,
or another repository than the one asked for, is not used, and both routes say why in `detail`, in
the same sentence; the activity route then draws the repository's committed history in its own
window. Days left comes from the sprint's end date on the day it is read -- the log's, else the
Space's `sprint.endDate` -- and from the log's stored number only when no date is known; with
neither the card shows no countdown. [The agent's README](../../agent/README.md) has the detail.

A Tier-1 route on a machine below Tier 1 answers with an empty list and a `reason` when the gap is one
the reader can close (no identity), and with the honest empty otherwise. At Tier 1 the same field says
why an empty list is empty when something failed: an org with no `projects` (the reason names the slug
and `hub.json`), or the first `az` call that failed -- a timeout, a missing `az` (on Windows, where `az` runs through the shell, one the PATH lookup does not find is just as missing, and gets the install sentence rather than the sign-in one), stderr, output that is
not JSON or is JSON but not a list (an error object), or exit 0 with no output at all, which is a read that
did not happen and never an empty answer (an empty answer is `[]`). A list with rows in it carries no reason;
a row in it with no id (`id` on a work item, `pullRequestId` on a pull request) is skipped, with a `WARN` line
in the Log, and the rest are listed; a pipeline run with no `id` is skipped the same way. `/work-items`, `/prs`,
`/dashboard` and `/dashboard/pipelines/{project}` also say WHETHER the read failed, in
`ok`: `false` when the list -- on `/dashboard`, both its counts -- is empty because the tracker did not answer,
`true` for every answer that was read, an explained empty one such as no `projects` included. The GitHub path of `/work-items` sets `ok` the same way -- false only when a `gh` read failed and left no items -- and the web acts on it for Azure DevOps only. The four routes' reason for a failed `az` read is what to
do next -- "Azure DevOps didn't answer. Check you're signed in (`az login --allow-no-subscriptions`), then
refresh.", or the install sentence when there is no `az` -- and the command, its project and its exit code
go to the Log. `/prs` also says WHICH projects did not answer, in `unanswered`: each project whose
repository read failed, once, in the Space's order, empty when every project answered -- so a list with
rows, which carries no reason, can still say what it is short of. `/work-items` has no such field: it
makes ONE org-wide query, as `MyWork` does -- the WIQL names no project, so every project would answer
the same set, and a row's project is the row's own -- asked of the first project with a repository (else
the first named). One failed project could not be told apart, so its read either answered or failed. The shared table `Tests/fixtures/ado-read/table.json` holds each answer and its verdict, and
both halves assert it; `Tests/test_ado_read.py` runs all four routes over it. The Build panel draws a failed
pipelines read as *Could not load the builds* with the agent's sentence, plainly rather than in the error
tone (the same unanswered state My Work and My Pull Requests draw), since a read that answered nothing degrades the panel and loses nothing; an answer with no runs is
*No builds yet*. The Build panel reads none of `/dashboard`'s own `ok`, `reason`, `pr_count` and
`work_item_count`: they come from the pull-request and work-item reads, not from the builds, and `MyPRs` and
`MyWork` already draw those reads' failure from their own routes. The two counts are drawn nowhere; they are
the route's parity with `tkDashboard`'s counts, which `VERIFY.md` compares. Where the tier dropped because Azure DevOps refused the sign-in, all four routes also carry
`refusal: {code, nextStep}` -- the shape of `/env`'s `checks.adoReachable.refusal`, through one path,
`resolve_tier_refusal` (`agent/core/tier.py`) -- and `null` otherwise; `Tests/test_ado_refusal.py` runs
each over the refused rows of `Tests/fixtures/ado-refusal/table.json`. `GET /api/env` serves
`ado: { enabled, explicit }`, the tier, the org's status and the identity. It gates no route.

## The web UI

- **Home, List view** -- *My Work* and *My Pull Requests* (Tier 1), *PR Comments* (Tier 2: it reads files).
  Each list has four states besides its rows: **empty** -- `No ADO work items assigned to you` (or `No
  active pull requests`), with the route's reason under it when it has one, drawn plainly; **unanswered** --
  the route answered `ok: false`, so `Could not load the ADO work items` (or `Could not load your pull
  requests`), plainly, with a cloud-off icon and a polite status rather than an alert, the reason as its one
  sentence and no tool output (a backtick span in it drawn as inline code, the backticks gone); **not set
  up** -- the route answered 503, the Space having no address to ask, so `Azure DevOps is not set up`, the
  plain empty state; and **unreachable** -- the agent itself did not answer, the same title as unanswered
  with `Azure DevOps did not answer. Nothing was read.`, grey and announced as an alert. Unanswered, not set
  up or unreachable, nothing was read: the header's count pill is left out rather than reading 0. My Pull
  Requests has one more,
  **short** -- rows from the repositories that answered, and `unanswered` naming the projects whose
  repository did not: the rows, and one quiet line under the list, in the neutral tone, naming each,
  `YourProject didn't answer; its pull requests aren't shown.` It heads the notes under the rows, above
  the open-threads note, and stays under the empty state when a filter hides every row; a list where
  every project answered has none. My Work has no such line: its one org-wide read
  either answered or failed.
  **Focus opens on what is live.** My Work opens on **Active**, the state name the Agile and CMMI
  processes give work being worked on, and My Pull Requests on **Needs you**, the first of its four choices (Needs you, Author, Reviewer, All
  roles), across every repository the Space lists. Both are axes of the tab's search-and-filters bar (below),
  **Work state** and **PR role**; no panel has a dropdown of its own. A pull request needs you when you are a reviewer who has
  not voted yet -- unless it is a draft or you declined to review it -- or you are its author and either a
  reviewer voted waiting for author or rejected, or the card that fetched its review comments
  (`GetPRComments`) has open threads; a draft stays under that author rule. The votes, the declines and
  the draft flag come from the list read the panel already makes -- `az repos pr list` answers them for
  every reviewer -- and the threads from the cards in `current/`, read again when comments are fetched or
  a thread is answered; a pull request of yours whose comments were never fetched is not
  counted by thread, and one quiet line says how many that leaves out. Both choices are in Focus's address
  (`?workState=`, `?prRole=`), never written while they are the default: a bare Focus link opens on the
  defaults, a changed choice survives a reload and travels with a link, and a Space switch resets it.
  Emptied by its default, a panel says so -- `Nothing needs you right now`, `Nothing active right now` --
  with how many the All choice holds and a button that sets the bar's axis to All and moves the focus to
  the bar's Filters button; emptied by the project filter first,
  it keeps the filter's own state. Your own vote is found by identity id, so a reviewer listed under an alias or a `DOMAIN\user`
  is still you (see `GET /api/prs`, below). Known gaps: [My Work opens on Active even where the process has no Active state](../KNOWN-GAPS.md#my-work-opens-on-active-even-where-the-process-has-no-active-state), and
  [Needs you falls back to the unique name where your identity id cannot be read](../KNOWN-GAPS.md#needs-you-falls-back-to-the-unique-name-where-your-identity-id-cannot-be-read).
  A My Work row whose work item already has a card in this Space wears a **card** chip, with a document icon, beside its type,
  and its menu's **Make a card** reads **Open card**, which opens the card's page; a row with no card
  keeps Make a card. A GitHub Space's Issues tab does the same for an issue with a card. The match is by
  id -- the id in the card's filename, read with the one card-id rule, so card 1410 is not work item
  141 -- over the cards in the Space's `current/` and `backlog/` (a `current/` card first where two share an
  id); an archived card does not count. On a GitHub Space the card's issue link must also name the row's
  repository, since one Space may read several; a card with no issue link matches nothing, and its row
  keeps Make a card, which returns the card as before. It reads
  the card list Active Cards already holds, so nothing new is fetched (`web/README.md`, "A row whose item
  already has a card says so").
  A PR Comments page answers a thread in place: an open thread with no reply in the card gets a
  reply box, **Suggest a reply** drafts one through the agent's model route when `ANTHROPIC_API_KEY`
  is set (the box says so when it is not), and **Post reply** runs `ReplyPR` through the bridge --
  the tracker gets the reply, the card's `Reply:` slot gets it through `Write-CardText`, and the
  page re-reads the card. The status box opens on **no change**, which sends no `-Status`, as
  `ReplyPR` does; a thread is marked fixed only when someone picks it, and a model's suggested status is
  marked "(suggested)" in the box and sent only once picked. A post counts as resolving the thread only when the status sent closes it (`fixed`, `wontFix`, `closed`, `byDesign`); otherwise the page says "Reply posted" and the thread stays open and counted. A reply triaged in the file (a decision and a reply, no `Posted:` day yet) reads Triaged, and **Resolve** posts it through `ReplyPR` with the status its decision calls for, read from the decision's leading word (`**take** (deferred)` and `taking` are `take`; a decision it does not recognise is fixed) -- `take` and `modify` fixed, `reject` won't fix on Azure DevOps and closed on GitHub, so Resolve always resolves the thread -- after which the card reads Resolved; a thread whose reply was posted offers no Resolve. Comments are listed oldest first, Comment 1
  on top. The page leads with them: the how-to is one line that opens in place, open by itself only on
  the first visit in a browser; each comment is headed by where it is -- the file's name and line, the
  full path in its tooltip, or "General comment" for one on no file -- and carries one status mark,
  Needs triage, Triaged or Resolved, with the tracker's thread status in its tooltip. The agent writes
  no card here; the native `save` route was retired.
  For an org with no ADO, Home is the board alone and these are absent; `ConnectAdoCard` and the quiet
  line under the board are the way in (`homeTabPlan` in `web/src/modules/ado/homeTabs.ts`, [the web README](../../web/README.md#the-board)).
- **The New card dialog** -- a *From a work item* tab beside *New card*, and the default where ADO is
  reachable. Where ADO is not in use there are no tabs at all.
- **On a card** -- an **ado** badge first in its meta line (a GitHub-born card wears **gh**, a custom card
  nothing: the card model's `tracker`, from the card's own link), *Open on Azure DevOps* (last in the menu), *Create PR*, the project tag, and the repo filter (which matches the
  project the ADO link names -- the path segment before `_workitems` -- never the name appearing elsewhere in it; a card with no Azure DevOps link stays in view under every repository). The first two are ABSENT on a card with
  no work item, and on every card while ADO is off; *Create PR* is disabled, with the reason, until the
  card records a commit (`web/src/modules/ado/cardActions.ts`, [the web README](../../web/README.md#the-board)).
  No menu item says **Land**, here or on a GitHub board: a card's *Archive (move to Done)*, in the list
  and on the board, asks the board's Done question (`Archive card "<title>"?`, Cancel or Archive), then
  asks `Land -WhatIf` whether the pull request merged (`az repos pr show` here): merged, `Land` runs
  through `POST /api/cmd/Land` -- the merge recorded, the work item closed, the card archived; otherwise
  the card is archived and its work item stays open, and the result line says which. It says the
  work item closed only when `Land`'s last line says it closed it (`[RESULT] close=closed`); where `Land`
  skipped the close -- the work item already closed, or a Space with no tracker -- it says why, in `Land`'s
  own words (`Archived "<title>". Work item #141 is already closed.`; a work item in another done state
  is named by it, lowercased: `... is already resolved.`).
- **Backlog, on a GitHub Space** -- the Home tab after the Board (`/ranked`; `HOME_TABS` and `homeTabPlan`
  hold its place in one entry each, so it can move): what comes next, in order. One table per release, its
  ranked cards numbered from 1 and then the rest; then **Cards with no release**, oldest first, a line a card
  (its number and title, then its state and age at the end, and its `⋯` menu); then **Issues
  with no card**, newest first and paged, ten to a page -- `GET /api/backlog`, the CLI's `Backlog -AsJson`
  ([releases](../hub/milestones.md#the-backlog-list)). A row placed by its issue's GitHub milestone, through an
  order file's `**GitHub milestone:**` line, wears a dashed `from GitHub milestone` mark. A card whose release
  line names a release already tagged is carried, as the Releases tab carries it: it sits in the release in
  progress, unranked and first among that release's unranked cards (ranks still read 1..n from the top; the one
  difference from the Releases tab, which lists the carried before all), with the Releases tab's own `Carried from <tag>` badge, its file untouched, and a group a carry alone made holds the cards in play that name it, as any group does
  ([a card carried](../hub/milestones.md#a-card-carried-from-a-tagged-release)). A release's line says
  its state before `ranked` where the read knows one -- `v1.12.0 · in progress · ranked`, `planned`, `shipped` --
  in the same muted hint (`releases` on the read, from the clone's local tags by the Releases rule, whether or
  not Team Agile is on, and a release named only by cards whose commits a tag already holds is no plan; `releases_reason` on the same response names a release whose commits could not be read, or a read of the cards' hashes that failed -- nothing on the page draws it, and the CLI's `Backlog` says the same sentence; [the release's state](../hub/milestones.md#the-releases-state-on-the-group-line)). The header carries the
  purpose behind its info icon, the count line, a Sort select (any sort but Rank shows the dashed "a view"
  line and **Back to rank order**, and "Ranking works in rank order only."), the Triage link with its count
  only where Team Agile is on -- Team Agile's triage read is not asked for otherwise -- and Refresh (outlined,
  the Backlog's own, not the shared `RefreshButton`), which writes anything held and reads the tracker again. It opens read-only; **Reorder**, first in the header (`aria-pressed`,
  reading **Done** while on, not pressable under any sort but Rank), turns ranking on: each ranked card's rank
  becomes a select of its release's places, a grip (`Move #<n>`) drags it within its release onto a 2px
  `zoneHot` line where it will land -- the shared `useDropTarget`, taking only its own release's drag -- and
  carries Alt+Up and Alt+Down, and a `⋯` menu moves it with **Move to top**, **Move up**, **Move down** and
  **Move to bottom** (the vocabulary's Move). Every move, and the picker's placing below, is held five seconds
  (`useHeldSends`, and `HoldLine`'s strip form above the groups: `Moved #693 to 2 in v1.11.0. · saves in 4s`,
  `· 1 more held` after it while more are held, then **Undo**, which takes back the newest held move alone:
  `Undone. #693 is back where it was.` while another is still held, `Undone. Nothing was written.` for the last,
  then `Saving…` and `Saved.`); the row is drawn in its new place at
  once, in the `zoneHotFill` tint, and the write is `Plan <card> -Rank <n>` through `POST /api/cmd/Plan`
  (`buildRankParams`) -- the hub's order file, never the tracker. A refusal puts back that move alone -- a newer
  move held in its release stays in view and is still written -- and says `#<n> not moved: <sentence>` on the
  strip. The other write places
  an item with no release: on such a row a `⋯` menu (`CardActions`) takes the link's place, the link moving
  inside it, last, and offers **Choose its release…** on a card or **Make a card and choose its release…** on an
  issue with no card. Either opens a picker under the item (under a card's line, or in a row of its own under an issue) -- the release select (the
  list's release groups, the first chosen), **Plan it** or **Make the card and plan it**, and **Cancel** -- one
  picker at a time; it opens on the select, Esc is Cancel, and Cancel gives the focus back to the row's menu.
  **Plan it** closes the picker, moves the item to the bottom of that release at once and holds it (`Planned
  #<n> in <release>.`), the focus going to the moved row's link; when the hold ends the write is `Plan <card>
  -Milestone "<release>"` through `POST /api/cmd/Plan`, after `NewPrompt <n> -ReadOnly` through `POST
  /api/cmd/NewPrompt` for an issue with no card (`buildMakeCardParams`). A refusal at either step puts the row
  back and says the verb's sentence on the strip; a re-read that remounts a row while the focus is in its
  picker puts the focus back on the same control. Back from Team Agile's Triage, a line (`role="status"`) above the groups, in the success tone
  (`colorStatusSuccessBackground1`, a solid `colorStatusSuccessBorder1` edge, its words and **Dismiss** in
  `colorStatusSuccessForeground1`), says how many issues Triage routed since the list last looked and the
  release those in one now sit in (`backFromTriageLine`: `Back from Triage: 4 issues routed, 2 of them in
  v1.11.0, marked new.`; `both in` or `all 3 in` when every one landed; `in a release` across releases; `none in
  a release`) -- they arrive placed by their milestone, never ranked on arrival -- the landed rows wear a
  small filled `new` mark (the `markNew` roles) in place of their milestone mark, and **Dismiss** clears both; the list reads the tracker again first and counts from that
  answer, and says nothing where the read fails. What Triage routed is
  kept in the page's memory (`triageReturn.ts`) and survives no reload. Its cards are a folder read, so it is there at every tier of a connected GitHub Space; where the
  tracker does not answer, the foot says why and the cards still show. At 768-1024 px the Type and Opened
  columns fold under the title. A local Space and an Azure DevOps one have no such tab: no strip entry, and
  nothing reads the route.
- **Design, on a GitHub Space** (Studio S2, D-S11) -- the Home tab after Issues,
  Board, Backlog and Stats: the product repo's `design/` and `spec/` folders, read through the tracker
  (`GET /api/design`, `gh api repos/{owner}/{repo}/contents/...`), the note first and the spec beside
  it. A row shows the title (a leading `#` heading, else the line under `## Title`, else the file's name -- `docs/hub/design.md`, "How the title is read"), the frontmatter
  `description`, the folder, and the thread its `> GitHub:` line names; it opens a reading room at
  `/design/{folder}/{name}` -- the house reading page, the document and then its thread in one viewer. Its header
  is the title, the shared **Copy the file path** control (the file in the Space's checkout on this
  machine; **Copy the file link** when it was read from GitHub) and its controls; the description, the tags, the
  folder, the day it closed and its outcome, the id and the repository are the table at the top of the body, and
  the document keeps its own H1, read as a level-2 heading.
  Gated by the tracker and Tier 1, nothing else: no flag, and an ADO or local Space has no such tab.
  The address must name a repo; an owner-grained one is refused with a sentence. The page's search
  and Filters panel narrow the list by text over the titles and by kind (design note | spec); the header says
  what is set.
- **Docs, on a GitHub Space** (D-S12) -- the last Home tab: what the product IS, beside
  Design's what it will be. It lands on the repo's `README.md` in the reading room, with everything
  under `docs/` folded above it as the fallback index (`GET /api/docs`, then
  `GET /api/docs/README.md`); one document's room is `/docs/<path>` (`/docs/docs/CLI.md`). The
  README's relative links are the drawers, and ONE resolver in the shared viewer decides where each
  goes (`web/src/shared/docLinks.ts`): a relative link to `README.md` or a `.md` under `docs/` opens
  that document in the room with its `#anchor` kept; a link to a design note or a spec opens the
  Design room; a `#anchor` scrolls, to the id github.com gives the heading; a relative image (an `<img src>`, or a `<picture>` `<source srcset>` candidate) --
  under `docs/`, beside the README, in a folder of its own, climbing above `docs/` with `../`, or
  written from the repository root as `/assets/x.png` -- comes through `GET /api/docs/asset/<path>`,
  so a private repository's pictures load without a GitHub sign-in in the browser; a path that would
  climb out of the repository is never asked for. An image up to 1 MB comes inline from the contents
  route, a larger one from its blob by sha, and the ceiling is **10 MB**: past it the room shows a
  broken image and the agent answers 413 with the size, because a picture in a document is rarely
  past a few MB and the bytes cross a pipe as base64 -- open that one on GitHub. A `#N` in a
  document's prose opens issue N of the Space's repository in the issue room (`/issue/N`), as does
  a link to that issue's github.com address; a `#N` inside a code span, a code block or a link's own
  text stays text, and so does every `#N` when the repository has its issues turned off (the
  agent's `issues` is `""`). An absolute link, or a relative one to anything else
  (`AGENTS.md`, `VERIFY.md`), leaves in a new tab -- on github.com, saying so on hover. The Design
  room reads its documents through the same resolver, its images included; its `#N` mentions stay
  text. Which paths are docs is the contract's
  (`consts.json` `docs`), so the room never links to a path the agent refuses. Same gate as Design:
  GitHub, Tier 1, an address that names a repo; no flag. The page's search and Filters panel narrow the folded `docs/`
  tree -- and only that, never the README -- by text over titles and paths and by folder, the folders
  the tree actually has.
- **The search-and-filters bar** -- ToolKit's card filters wherever cards are
  drawn; the Project axis (the org's projects, matched on a card's ADO link) on an Azure DevOps Space only.
  **Every tab of an Azure DevOps Space leads with the bar**, above the tab strip, as a GitHub Space's
  does; there is no drawer and no toggle at the top right. On a page 900px or wider (`PANEL_GRID_MIN_WIDTH_PX`,
  where the panels go to two columns) the bar has 16px more room below it than inside it, so the search row and
  its open drawer read as their own group above the tabs; nothing inside the bar moves. **Focus**: the search ("Card id, title or file"), then Filters, whose card holds **Type**,
  **Tracker link** (a Space that mixes linked and custom cards), **Project**, **Card lane** (every
  lane the Space's Board draws but Done, in the Board's order, at 0 where no card is in it; a card is
  counted and kept in the lane the Board draws it in, so a Backlog-state card, drawn in Active on an
  Azure DevOps Space, is under Active, and its lane badge in Active Cards reads Active -- and an old link's `?lane=Backlog` reads as All there), **Work state** (My Work: Active, the other states, All states) and **PR role** (My Pull
  Requests: Needs you, Author, Reviewer, All roles) -- each default drawn selected, each choice counted
  and a zero dimmed, a chip for each choice off its default, and the count on Active Cards, My Work and
  My Pull Requests reads "2 of 9" while it is narrowed (PR Comments keeps its "N open"). **The Board**
  (and a local Space's Board): the same search, and Filters with **Type**, **Tracker link** (a mixed
  Space only), **Project** and **Card lane**, the axes its drawer's rows were, then the Board's own
  **Release**, **Sprint** and **Tag** -- each drawn only while some card carries one, counted over all
  the cards, a tag matched ignoring case. They were dropdowns on the Board's own row; no filter on the
  Board lives outside the bar now. **Sprint** and **Actions**
  keep the bar with Filters and the search disabled. Every choice is in the address -- `?type=`,
  `?link=`, `?project=`, `?lane=` for the card filters and `?release=`, `?sprint=`, `?tag=` for the
  Board's own (`web/src/shell/cardFilters.ts`; `release`, never the Issues' `?milestone=`), `?workState=` and
  `?prRole=` for Focus's own -- never written at its default, so a view survives a reload and travels
  with a link, and a choice made on the Board is in force on Focus (the Board's release, sprint and tag
  are ignored there -- not shown, not counted, not cleared by Focus's Clear all -- and still in the
  address on the way back). A value no card carries reads as All. The Board's Clear all and a Space
  switch take them out. While a choice or the search keeps cards back, each lane's head count reads
  "1 of 3" -- the cards shown of that lane's cards -- as Focus's panels do; with nothing in force it is
  the number alone, and Done keeps no count.
  A GitHub Space's page leads with the bar too, above its tab strip on every tab: a search box, a Filters button and, opened by it, a card. On the Issues tab
  the card holds the issue filters -- Status, Assignee, Model, Type, Priority, Milestone -- each choice off
  its default is a removable chip beside the button with Clear all, the list's count reads "11 of 154"
  while it is narrowed, and every choice is in the address (`?state=closed&kind=bug&q=auth`), so a view
  survives a refresh and travels with a link; the search covers the issue's number, title and labels.
  The Board's card holds the card filters as axes, as an Azure DevOps Space's Board does -- **Type**,
  **Tracker link** (a mixed Space only) and **Card lane** (Backlog first, at 0 while nothing is planned), with no Project (a `?project=` there reads as All, even where the Space declares projects), then **Release**, **Sprint** and **Tag** where a card carries one -- each choice off its default a
  chip, every choice in the address (`?type=`, `?link=`, `?lane=`, `?release=`, `?sprint=`, `?tag=`), so it survives a reload, travels with a
  link and goes with you from tab to tab; a Space switch takes it out. Its lane counts read "1 of 3"
  while it is narrowed, as on an Azure DevOps Space. Design and Docs put their one row
  in the card as they were; Stats keeps the bar with Filters disabled. The Issues list shows what is set
  in one line.
  On Focus the type row reaches Active Cards, My Work and PR Comments: a work item matches by its own type,
  read through the configured type table (`workItemTypes`), and a PR Comments row by its card's type, from
  the card list Active Cards holds. My Pull Requests is left out on purpose, because a pull request has no
  type; it keeps its search and project filters. A chip that empties a panel leaves it in its "filtered"
  empty state. That state names the search and every filter that hides a row, by the bar's label and
  value: `No work items with Type "Meeting"`, or `No work items matching "login" with Work state
  "Resolved"`; a search alone reads `No work items matching "login"`, as it always did. While a type is
  chosen the row stays drawn, even once no card has that type, so the filter can always be cleared.
  Because a type narrows three panels that count different things, Focus's Type chips carry no number,
  All included; each panel's header reads "N of M" while it is narrowed. The Board's Type chips, which
  narrow the cards alone, keep their counts.
  A card with no ADO repository -- no link, or a GitHub issue link -- belongs to none of those projects and is never hidden by the Project filter; only a card whose ADO link names a different project is filtered out. A link names a project in its project part -- `https://dev.azure.com/<org>/<project>/_workitems/edit/<id>`, or `https://<org>.visualstudio.com/<project>/_workitems/...`, a collection before it or not -- read percent-decoded (`Acme%20Project` is `Acme Project`) and compared ignoring case, as Azure DevOps names projects; so a card linked to `AppX` is not `App`'s, and a link with no `_workitems` part names no project and stays in view. Project's counts are cards, by that same rule: All is every card, and a project counts what choosing it shows -- its own cards and every card with no ADO repository.
  `drawerSections` in `homeTabs.ts` decides, per tab; [SCENARIOS](../SCENARIOS.md) has the grid. The
  bar is drawn on every tab of a strip: on a tab with no sections (Stats, Sprint, Actions) its Filters button is disabled, with
  the tooltip `No filters on this tab`, so the strip never changes height between tabs. Design's kind and
  Docs' folder are axes of the same bar (`docFilterAxes.ts`), labelled **Kind** and **Folder** in the
  panel's grid like every other row, and declared as the `kind` and `folder` sections.
- **Stats, on a GitHub Space** -- the Issue Report, then **GitHub milestones**, then Deploys. The
  milestones card is the **GitHub milestones panel** (`MilestonesPanel.tsx`), the one panel Team Agile's
  Releases tab draws too ([solitaire-agile](solitaire-agile.md#milestones-the-tab-and-the-award)), so a
  milestone reads the same in both places. It is a compact list panel: one tile row above the list
  (reached, in flight, issues left), then one card item per GitHub milestone -- the title and its stage
  badge (`in flight`, `reached`, `not reached`, `no issues yet`), a bar of closed over total in the release roles
  (`progressTrack`, `progressFill`) with `5 of 8` beside it and `5 of 8 closed` as its name, `GitHub milestone`,
  the due day when one is set (`due 15 November 2026`), and **Open on GitHub**, its one action (named `Open on GitHub: <title>`, so a list of them is told apart).
  **Reached** is derived, the way a card's state is: every issue closed and at least one issue; a reached
  milestone GitHub still shows open says **reached, not closed** -- the one thing left to do on the tracker
  -- and a closed one wears its closed day. A milestone closed on GitHub with issues still open reads
  **not reached**, in a neutral tint; it counts in neither the reached nor the in-flight tile, and its open
  issues still count in issues left. In flight first (most complete at the top), then reached, then not
  reached (newest closed first), then empty, paged like every list panel. Refresh reads past the agent's kept read (`GET
  /api/milestones?refresh=1`) and refetches the Releases tab with it (one store tag, `MILESTONES_TAG`);
  a Refresh that could not read shows the error with its reason, never the kept rows as new. Read only: a milestone is made and closed on GitHub. The words stay the
  tracker's: the panel is labelled as GitHub's and never as a release, the toolkit's own word.
- **Sprint Velocity** -- a card on Home's **Sprint** tab, drawn only where sprint awareness is on for the
  Space (`spaces[].features.sprintAwareness`, off by default and the Space's own). It shows what the hub's
  recorded files hold -- `stress-log.json` at the hub root and `stress-history.<repo>.json` in the Space's
  folder -- beside the sprint name and end date set in the Space's configuration. Nothing in the product
  records those files yet: with none in the hub the card shows the configured sprint and no numbers, and
  it never reads the tracker's iterations.
- **Dashboard** -- a card on Home's **Sprint** tab (not a page of its own), drawn only at Tier 1 on an
  active Azure DevOps Space, so the board has to be answering: after Engagement Summary and Work Breakdown,
  and after Sprint Velocity where sprint awareness is on. It is the terminal's morning view --
  pull requests across projects, assigned items with staleness, recent pipeline runs.
- **Settings** -- the org's address, tenant and status; the **Azure DevOps** row (`features.ado`), whose
  switch shows what is in effect when unset.

Known gap: [Create PR on Azure DevOps needs the branch pushed](../KNOWN-GAPS.md#create-pr-on-azure-devops-needs-the-branch-pushed).

## What it writes into a card

Four things, and only these ([the card](../hub/cards.md) is the whole model):

| In the card | Written by | Effect |
| --- | --- | --- |
| `**ADO Link:** https://...` in the footer | `NewPrompt <id>` | the card is `linked`; offline it reads `(not linked -- ...)` |
| `PR URL: https://...` | `NewPR`, `GetPRComments` | **the gate into Code Review** -- the line, not the comments |
| `## PR Review Comments`, one block per round | `GetPRComments` | the PR Comments card and page; not state |
| `PR published: https://...`, directly under `PR URL:` | `PublishPR` | a record that the draft was published; not state, and nothing reads it but `PublishPR`, which does not write it twice |

`Land` adds one more line, `- <hash> #<n> squash-merged to <base> <date>` under `Commits:`, on a card
whose pull request is merged -- on either tracker, so it is the card's own record rather than this
add-on's ([the card](../hub/cards.md), "The landed bullet").

Take all four away and a card is still a card: that is the whole meaning of "plug-in".

## Tiers: what happens when ADO does not answer

| Tier | Means | This add-on |
| --- | --- | --- |
| 1 | `az` present, signed in, ADO reachable, org `active` | everything |
| 2 | repo and git, no ADO -- or an org that is `local` / `archive` | ten verbs say what is unavailable and why, `Dashboard` shows a local view, and `LogPeerReview` (it needs the hub, not a tracker) runs; the Tier-1 routes are empty; **cards, the board, Daily and Sync are unaffected** |
| 3 | repo or git missing | `Menu` and the tests |

An `archive` or a `local` org is never probed, so its tracker row is not a check at all: `/env` marks it
`info: true` and the System page's Environment panel does not count it ("All 6 checks pass" where an
active Space has seven), and `tkEnv` prints it as a note (`[--]`) rather than a pass. Both name this
add-on's row -- **ADO Add-on** in `tkEnv`; on the panel, the Space's tracker by name (**Azure DevOps**,
**GitHub**), or **Tracker** on a Space with none -- and say, per org status:

| Org | `/env` row and `tkEnv` | Environment panel: tracker card | Panel pill (`envPill`) | Dashboard badge (`envBadge`) |
| --- | --- | --- | --- | --- |
| `local` | `not configured (expected)`, information | `Not configured`, plain, not counted | **Local**, neutral | **Local**, green |
| `archive` | `not contacted -- archived`, information | `Not contacted · archived`, plain, not counted | **Archive**, neutral | **Archive**, neutral |
| `active`, answered | `connected (<org>)`, a passing check | `Connected · <org>` | **Full**, green | **Full**, green |
| `active`, sign-in refused | `refused the sign-in (<org>, <code>) -- <next step>`, a failing check, in both; `/env`'s row also carries `refusal: {code, nextStep}` | promoted to the top with a warning dot, its line plain: `Refused the sign-in (<org>, <code>)`, the state alone, with one link under it, `How to sign in again`, to [the section on signing in](#signing-in-with-a-personal-microsoft-account); the summary `<Tracker> refused the sign-in (<code>)` beside a warning mark; the next step is the CLI's alone | **Local**, neutral, its tooltip `... refused the sign-in (<code>)` | **Offline**, yellow, its tooltip `... refused the sign-in (<code>)` |
| `active`, no answer | `unreachable (<org>)`, a failing check | promoted to the top with a warning dot, its line plain: `Did not answer · <org>`, the summary `<Tracker> did not answer` beside a warning mark | **Local**, neutral | **Offline**, yellow |

With the sign-in refused, the tier says why in the same words in both halves: `tkEnv`'s Tier line and
`/env`'s `tierLabel` read `Working from your cards (Tier 2) -- '<slug>' is active but Azure DevOps refused
the sign-in (<code>)`, from `consts.json` `signIn.tierTwoLabel` and `signIn.refusalTierWhy`, and the shared
table holds each refused row's label.

The panel's pill states the tier and never carries a warning or the error colour -- **Minimal** is
neutral too; a failure's colour is its own card's (`web/README.md`, the System panels). A tracker that
did not answer or refused the sign-in is a **warning**, not an error: someone else's service is away, and
nothing on this machine is broken. Its card's dot and the summary's `!` mark are the warning colour
(Fluent's `colorStatusWarningForeground1`, held to 3:1 against the tile at its worst point in every theme), and
its line and the summary's title are drawn in their usual text colours. The error colour is kept for losing the
agent -- `Could not read this machine's environment` -- and for a failure on this machine, such as a hub folder
that is not there. The Dashboard's
badge keeps its words and colours: there, only an `active` org that tried and failed is a warning. **The invariant:** losing the
tracker degrades the workflow; it must never break the record.

On Tier 1, every verb that calls the Azure DevOps API asks `az` for a token first, through one helper
(`Scripts/Get-AdoToken.ps1`), and with one rule: `az` exiting non-zero, or printing no token, is a
stated refusal naming `az login`, before anything is read or written. A 403 from Azure DevOps gets the
same sign-in advice wherever it is explained, and a refused sign-in -- a 401, the sign-in page, a
`TF400813` or `AADSTS<digits>` code -- is stated by the one rule every REST call goes through
([Signing in with a personal Microsoft account](#signing-in-with-a-personal-microsoft-account)). The
messages are in [the CLI reference](../CLI.md#errors), under "Not authenticated", "Sign-in refused" and
"Access denied".

Known gap: [Azure DevOps verbs are hidden, not gone](../KNOWN-GAPS.md#azure-devops-verbs-are-hidden-not-gone).

## The tests

| Suite | Holds |
| --- | --- |
| `tkTestToolkit -Setup` (`Tests/Test-Setup.ps1`) | the on/off rule over the shared table; `Setup` and `Menu` on machines with and without ADO, `az` taken off the PATH |
| `Tests/test_ado_enabled.py` | the agent's copy of the rule over the SAME table; what `/env` serves |
| `Tests/test_env_org_state.py` | "never asked" is not a failure |
| `Tests/test_signin.py`, `web/src/shell/SignInStrip.test.tsx` | the sign-in strip: `azSignIn` per Space and `az` state -- a row each -- and the strip's render, its neutral style and the one thing it never does; the grid row is in `web/src/shell/scenarios.test.tsx` |
| `Tests/test_identity.py`, `test_env_probe.py` | who "me" is, with `az` stubbed; `/env` neither blocks on the probe nor repeats it |
| `tkTestToolkit -PullRequest -CloseWorkItem -PRComments` | the PR description parser, the transition rule and ADO's error messages, the actionable-thread filter; `-CloseWorkItem` also holds the token helper on both PowerShells -- `az` failing with error text, or printing nothing, is a refusal and never a token; `-PRComments` holds the sign-in rule over a table of response shapes (JSON with and without threads, 401, a 302 and a 203 with the sign-in page, `TF400813`, `AADSTS50020`, 403, 404, a network failure), both hosts' error shapes, and `GetPRComments` typed against each with the REST call stubbed, plus a Space whose first project is boards-only, where no call may name that project |
| `tkTestToolkit -Environment` | `Env`'s tracker row and Tier line when `az devops` is refused with `TF400813` or `AADSTS50020`, and when it fails without a code; and the probe's rule and each refused row's tier label over `Tests/fixtures/ado-refusal/table.json`, which `Tests/test_ado_refusal.py` runs the agent's `/env` (its tracker row and `tierLabel`) and the four tier-resolving routes' `refusal` over too |
| `tkTestToolkit -MyWork` (`Tests/Test-MyWork.ps1`) | a refused sign-in named by every verb that reads through `az`: the rule over every failed-read row of `Tests/fixtures/ado-refusal/table.json`, then `MyWork`, `MyPRs`, `EditItem` (its read and its edit), `Land` and `NewPrompt <id>` typed with `az` answering `TF400813`, `AADSTS50020`, a network failure and words that merely contain 401 -- a refusal exits 2 with its code, a failure with none reads as it did |
| `tkTestToolkit -Land` (`Tests/Test-Land.ps1`) | `Land` typed with `gh`, `az` and the REST calls stubbed: a merged Azure DevOps pull request read through `az repos pr show`, the work item closed through `CloseItem`'s PATCH with a comment naming the commit, a re-run that asks first and posts nothing, an abandoned pull request refused; the GitHub path the same way |
| `web`: `cliBridge.test.ts`, `homeTabs.test.ts`, `cardActions.test.ts`, `useArchiveCard.test.tsx` | the exact argv each dialog sends; which view of Home an org gets; no Land item on any card, and what a card's Archive runs -- `Land` when its pull request merged, `Archive` otherwise |
| `VERIFY.md` | the verbs that cannot be automated, because they need a real board -- the manual runbook |

**No suite calls Azure DevOps.** `az` is stubbed or absent in every one, by design: a signed-in machine
must not be able to pass a failing assertion.

## Known gaps

- **Hidden, not gone.** With ADO not in use its verbs leave `Menu` but stay registered; the bridge will
  still run them and the routes still exist. Unregistering belongs to M5 -- the rename, in
  [the roadmap](../ROADMAP.md). Known gap: [Azure DevOps verbs are hidden, not gone](../KNOWN-GAPS.md#azure-devops-verbs-are-hidden-not-gone).
- **Create PR needs the branch pushed.** On an Azure DevOps board, *Create PR* in the browser runs in the
  Toolkit's own folder rather than in a clone of the card's repository, so the card's branch must already
  be pushed ([The web UI](#the-web-ui)). Known gap: [Create PR on Azure DevOps needs the branch pushed](../KNOWN-GAPS.md#create-pr-on-azure-devops-needs-the-branch-pushed).

[Known gaps](../KNOWN-GAPS.md) is the list for the whole
product; these are the ones that belong to this add-on.
