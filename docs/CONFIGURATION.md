# Configuration

Every setting the product reads: the three files it lives in, the one verb that writes it, and
which settings belong to the machine, the Space, the hub or the team. Read it to change a setting, to
add a Space, or to find out why a value is what it is. [Quick start](QUICKSTART.md) sets the two keys
a new machine needs; this is everything else.

**The word is Space.** ToolKit has Spaces to manage your GitHub issues, ADO work items, and
custom cards -- one Space per context, each a folder of cards in your hub, each with an address
that decides which tracker it talks to (or none). The product says Space everywhere a person
reads (D-G13), and so do the config keys --
`activeSpace`, `spaces[]`, `spaces.<slug>.status` -- with the older spelling still read and never
written ("The container's keys", below). Where this document says "org" it is naming Azure DevOps's organisation, the address a Space
may carry, not the container.

**`tkConfig` is the one writer.** It reads every setting and says which file it
came from, it writes the ones that are yours, and it refuses the ones that are
not -- so nothing has to be edited by hand, and the web UI's settings drawer
is a form over this verb rather than a second implementation ([the web UI overview](ARCHITECTURE.md#the-web-ui)).

```powershell
tkConfig                                  # every setting, with its source
tkConfig -Set email=you@example.com       # one machine key
tkConfig -Set features.growth=true        # one feature flag
tkConfig -Set spaces.acme.status=archive    # one org, in the hub
tkConfig -Set email=you@example.com,features.growth=true   # several pairs, comma-separated (-Set cannot be repeated)
tkConfig -Unset email                     # drop a local override
tkConfig -Schema                          # what may be set, and where it lands
```

Hand-editing still works and is still documented below -- the files are plain
JSON and nothing hides them. The verb exists because three files, two shapes of
`spaces` and a set of keys that belong to somebody else is more than a README
should have to hold in a reader's head.

Three files, and the split is the whole of it:

| File | Committed? | Holds | Written by |
| --- | --- | --- | --- |
| `config.default.json` | yes | Orgs, command definitions, defaults. Shared. | a commit, never `tkConfig` |
| `config.local.json` | **no** (gitignored) | Your machine: paths, active org, prefix, `email`, your feature flags. | `tkConfig -Set <key>=<value>` |
| `<promptsRoot>/hub.json` | it is your hub's | **Your orgs**, the hub-root folder names, `storeSync`. | `tkConfig -Set spaces.<slug>.<field>=<value>` |

A fourth file sits beside `hub.json` and is **not configuration**: `<promptsRoot>/org.json`, the hub's
org chart -- positions, who reports to whom, which model or person sits in each seat. It is data the
tool reads, written by `Staff` or by hand, and `Config` does not write it; see [The org chart in the hub](#the-org-chart-in-the-hub).

`config.default.json` ships a **template** org, not a real one -- no ADO URL, no tenant, no
email. Nothing that identifies a person or an organisation is committed. Your real values go in
`config.local.json`, which patches the shipped org by slug:

```json
{
  "activeSpace": "azure-demo",
  "promptsRoot": "C:/ws/my-prompts",
  "quietStart": true,
  "spaces": {
    "azure-demo": {
      "name": "Contoso",
      "org": "https://dev.azure.com/your-ado-org",
      "tenant": "00000000-0000-0000-0000-000000000000",
      "projects": [
        { "name": "YourProject", "repo": "your-repo", "defaultBranch": "main" }
      ]
    }
  }
}
```

The older spelling, `activeOrg` and `orgs`, is still read ("The container's keys", below).

**The `org` address also decides the TRACKER.** A board carries one address, and the address names
which tracker would answer for it: blank is none (a local board), a `github.com` host is GitHub, and every other address is Azure DevOps. There is no `tracker` key to set; the rule
is `Scripts/Resolve-Tracker.ps1` and the agent's `tracker()`, held together by one shared table,
and `/env` serves the answer. Whether the tracker is CONTACTED is a separate question -- the Space's
`status` and the tier decide that.

**An Azure DevOps address is `https://`.** Your Azure DevOps token goes only to the Space's own
address, only when the address reads as Azure DevOps by the rule above, and only over https. A verb
that would send it anywhere else (a GitHub or blank address, an `http://` one, one with no scheme, or
one carrying a user name and password) stops with that sentence and sends nothing; the sentence names
the address with any user name and password taken out. The host is not
listed, so Azure DevOps Server on your company's own name works. The rule is `Test-P20AdoTokenUrl` in
`Scripts/Get-AdoToken.ps1`, and every request's headers go through it; every request's address is built
on the Space's address, so nothing read from a card chooses where the token goes. `Test-Portability`'s
Clause 18 holds both at every request.

The patch is sparse -- name any field you want to change and the rest of the shipped entry stands.
This is enforced, not just convention: the Portability suite fails the build if a real org URL,
tenant id or email reaches `config.default.json`.

## What `tkConfig` writes, and where

A setting has a **scope**, and the scope decides the file. `tkConfig -Schema` prints the whole
table; this is the shape of it:

| Scope | Keys | Goes to |
| --- | --- | --- |
| **machine** | `email`, `branchUser`, `activeSpace`, `promptsRoot`, `wsRoot`, `agenticExtensionPath`, `commandPrefix`, `storeSync`, `quietStart`, `suppressDeprecationHints`, `menuResetTimestamp` (the stamp `{prefix}Menu -Reset` writes through this command; `-Schema` names it and `-List` leaves it out), `isDemoDismissed`, `firstRun.welcome`, `firstRun.poet`, `deck.archived`, `web.agentPort`, `web.corsOrigins`, `limits.inPlay`, `burn.weekStarts`, `burn.cacheHours`, `ai.model`, `features.<flag>`, `aliases.<Name>.path` / `.description` / `.display`, `spaceCheckouts.<slug>.path`, `managerWorkflow.communication.recipients.<key>.type` / `.display` / `.webhookEnv`, `startWork.prompts.<kind>` (one per kind the shipped config's `startWork.prompts` names) | `config.local.json`, created as a sparse patch if it is not there |
| **org** | `spaces.<slug>.name` / `.status` / `.orgType` / `.org` / `.tenant` / `.promptsFolder` / `.projects` / `.laneNames.<lane>` (`backlog`, `active`, `inProgress`, `codeReview`, `done`) / `.howIWork` / `.features.sprintAwareness` / `.features.suggestions` / `.features.trainingHoursPerQuarter` / `.features.teamSize` / `.communication.recipients.<key>.type` / `.display` / `.webhookEnv` | the hub's `hub.json` -- or `config.local.json`'s `spaces.<slug>` patch with **`-Local`** |
| **hub** | `storeSync`, `folders.<name>` | the hub's `hub.json`, and only with **`-Hub`** |
| **default** | `commands`, `workItemTypes`, `cliVersion`, `managerWorkflow` (all of it but its recipients) | nowhere. These are the team's, and a `-Set` on one is refused by name |

Things worth knowing before you use it:

- **A Teams recipient is declared here, a field at a time** -- `type` (`channel`, `chat` or `person`,
  from `consts.json`'s `communication` block; any other word is refused naming the three), `display`, and
  `webhookEnv`, the NAME of the variable that holds the webhook (`TEAMS_WEBHOOK_<NAME>`, never a URL,
  which is refused and not echoed). `managerWorkflow.communication.recipients.<key>.*` is the engineer's,
  the same in every Space; `spaces.<slug>.communication.recipients.<key>.*` is one Space's. Every other
  `managerWorkflow` key stays the team's and is refused as such, not as unknown. `-Unset` of a
  recipient's last field removes the recipient. [Communication](modules/communication.md#getting-a-webhook-url)
  has the walk.

- **A slug nobody has declared is how you add an org** -- and `tkNewSpace` is the easy way to do it
  ([Adding a Space](#adding-a-space), below), writing these same keys. `tkConfig -Set spaces.acme.name=Acme` appends
  an entry to `hub.json` carrying the two fields both loaders require -- `slug` and `promptsFolder`
  -- with `status: local`, so nothing contacts ADO until you give it a URL and say so. A slug the
  SHIPPED config declares (`azure-demo`, the Azure demo) is not new: `-Set spaces.azure-demo.org=<url>` writes a
  sparse patch -- `slug`, the shipped `promptsFolder` and the field you set -- that both loaders
  deep-merge over the shipped Space, so it keeps its name and its shipped status. Since the three demo
  Spaces shipped, that status is `local`, so an address set this way is not contacted until the Space is made active:
  `tkConnect azure-demo -Address <url>` writes both at once (an address implies active, D-W14), and is the
  Azure demo's one door. A machine that patched the address in before then reads `local` afterwards and
  needs that one `Connect` (or `-Set spaces.azure-demo.status=active -Hub`).
- **The Azure demo's slug was once `test`, and the old slug still works.** A machine's
  `hub.json` entry under `test` that carries no `name` -- the patch the two bullets above describe --
  is read as `azure-demo`, keeping its `promptsFolder`, so a connected Example's cards stay in
  `<hub>/test/`. A `config.local.json` patch under `spaces.test`, an `activeSpace` of `test`, and a
  slug typed to `SwitchSpace`, `Connect` or `Config` mean `azure-demo` too, and the verb says the new
  name once. One rule: an old slug means its new Space while no Space is declared under the old one --
  so a hub that declares its own `test` with a `name` keeps it. The map is `consts.json`
  `spaces.renamed`; `Resolve-P20RenamedSlug` and `renamed_slug` read it, held to one table,
  `Tests/fixtures/space-renamed/table.json`. Nothing moves a folder: a hub copied by `tkStart` before
  the rename keeps the Azure demo's sample cards in `test/`, which the shipped `azure-demo` (folder
  `azure-demo/`) no longer reads -- move them by hand if you want them there.
- **A Space is retired or removed, and its cards are never deleted.** Retiring one is `-Set
  spaces.<slug>.status=archive`, the value the web shell already renders as the retrospective view;
  removing one is `-Unset spaces.<slug> -Hub`, which takes its whole entry out of `hub.json` (refused
  for the Space you are in and for one `config.default.json` ships), and `-Unset spaces.<slug>` drops
  this machine's patch for it. `tkRetireSpace` and `tkRemoveSpace` are the verbs that run these
  ([Retiring or removing a Space](#retiring-or-removing-a-space), below). `-Unset` will not take a
  required FIELD away, even with `-Hub`.
- **A Space's `projects` is a field like the others.** The PR, work-item and dashboard reads iterate
  `projects`, and `NewPR` reads `defaultBranch` from it. `tkConfig -Set spaces.<slug>.projects="Name/repo;
  Other/repo2" -Hub` writes it, or a JSON array of `{ name, repo, defaultBranch }`; `tkConnect <slug>
  -Projects` is the wizard's writer, and the Configuration card takes the same text. A Space with
  none shows empty accounting cards, and the cards say so in their `reason` line.
- **Everything is validated before anything is written.** A `-Set` with a bad value, an unknown key
  or a key that belongs to `config.default.json` refuses with a stated reason, exit 2, and no file
  touched -- including the other pairs in the same run.
- **Every write is atomic and byte-stable**: a temp file renamed over the target, UTF-8 with no BOM,
  LF, two-space indent, the same on PowerShell 5.1 and 7. A half-written `config.local.json` is a
  toolkit that will not load, and `ConvertTo-Json` is two different formats on the two hosts. Byte
  stability also covers a key `-Set` was not asked to touch: PowerShell 7's `ConvertFrom-Json` reads
  an ISO-8601-looking string (`errorsAckedAt`, the stamp `{prefix}Log -Errors` writes) as a
  `[datetime]`, which would otherwise come back out re-serialised in .NET's own format. The reader
  passes `-DateKind String` where the parameter exists (7.3+) so every string round-trips as itself.

## A `config.local.json` that will not parse

A hand-edited file with a stray comma or a missing brace does not stop the toolkit; it makes the
machine behave as if the file were absent, so the shipped defaults answer (prefix, hub root, Space,
flags). That used to happen without a word. Now the module prints one warning,
`Failed to parse config.local.json (<the parser's message>). Using defaults only.`, and says it
**once per process**: the loader at import is the first to say it, and every other reader of the file
(the prefix, the hub root, the agentic extension path, the help ports, the menu's scores and the
recent-errors count) calls the same helper, `Write-P20ConfigParseWarning` in
`Scripts/Write-ConfigParseWarning.ps1`, which remembers the file in the process rather than in a
module variable. The readers still fall back to the defaults; fix the file and open a new shell. A
child `pwsh` (the web bridge, a test runner) is its own process and says it once for itself.

The agent behaves the same way: it starts on the defaults, keeps answering, and `GET /api/env` carries a
failing `configLoaded` check (the "Settings files" row) whose detail names the file and the parser's message. Fix the file and the
next request reads it again; no restart is needed. `POST /api/switch-mode` answers 409 with the same
sentence rather than overwrite a file it could not read.

That is every reader in the tree, not a list of six: the agent port, the Space lifecycle
read, the other scripts that look at the file when no module is loaded (`SwitchSpace`'s status,
`Connect`, `SendTeams`, `NewGrowth`, the review generator, the weekly billing script, the
prerequisites check) go through the helper too, the last few through `Read-P20LocalConfigJson`,
which returns `$null` for a file it cannot parse. A reader that **writes** the file does not fall
back, it refuses: `Menu -Reset`, `Log -Ack` and `SwitchSpace <slug>` print the warning and a stated
`Error:` saying nothing was changed, and leave the file's bytes alone, rather than write one key over
a file they could not read. `Config -Set` already refused a file that is not valid JSON and still
does. `tkTestToolkit -Config` holds the list: it walks every script's syntax tree, finds each
`ConvertFrom-Json` over `config.local.json`, and fails naming the file and line when its `catch`
neither calls the helper nor states a refusal, so a new reader cannot be added quietly. The same
file spelled with `/` or `\` counts as one file for the once-only rule.

When those three DO write, they write the way `Config` does: `Menu -Reset` sets `menuResetTimestamp` through
`Config` itself, and `SwitchSpace` and `Log -Ack` through its writer (`Write-ConfigJson` in
`Scripts/Write-ConfigJson.ps1`), so the file is UTF-8 with no BOM, LF, two-space indent and atomic on
both hosts, and a date-looking string comes back out as the string it was. The same syntax-tree walk
fails naming the file and line of any other write into `config.local.json` -- `Set-Content`,
`Add-Content`, `Out-File`, a `[System.IO.File]` write or a redirection -- in `utilities.psm1`, `Scripts/`
or `Config/`.

**When a write cannot replace the file.** The writer puts the new bytes in a temp file beside the target,
named for the process and the write (`config.local.json.<pid>.<id>.p20tmp`, so two writers never share one),
then replaces the target with it. On Windows the replacement is refused while another process has the target
open, as the agent can for the length of a read, so it is tried again after 50, 100, 200 and 400 ms (about
three quarters of a second in all). If it still cannot be done, the temp file is removed, the target is left
byte for byte as it was, and `Config -Set` exits 2 with `Could not write <path> (<reason>); the file is as it was.`
-- the sentence `Staff` says for `org.json`, which both take from one function, and the replacement `Staff` makes of `org.json` is this same one (`Install-P20TempFile`), retries and refusal included. `Config -Set` writes
`config.local.json` and then `hub.json` when a call changes both, so when the second cannot be written the
refusal adds `<path> was already written.` for the first. Where a failed replacement has taken the old file away and
left the new bytes in the temp file, the writer moves them into place, so a file is never lost -- but only a temp file that holds exactly the bytes it meant to write, never one cut short; if even that
fails it keeps the temp file, names it in the reason and says `there is still no file`. `*.p20tmp` is in the
package's `.gitignore`. A writer killed between the write and the rename leaves its temp file where it was made, so one can appear beside `hub.json` or `org.json` in the hub, from a settings save or a `Staff` save; the hub's own `.gitignore` is the hub's, so `Sync` leaves every untracked `*.p20tmp` out of what it stages and commits instead, and does not delete it (a temp file git already tracks is committed like any tracked file). `Sync` relies on git's default pathspec handling, so a shell that sets `GIT_LITERAL_PATHSPECS` or `GIT_GLOB_PATHSPECS` changes what it leaves out. Nothing is half written; run the command again once whatever holds the file lets go. `Sync` rewrites a `hub.json` still spelled `orgs` through the same writer; if it is refused there, `Sync` finishes its link repair and push, then names the file that was not updated, last, and exits 2; the next `Sync` tries again.

A file that **does** parse but holds a value that is not a date -- `menuResetTimestamp` (the menu's
scores) or `errorsAckedAt` (the error indicator) -- is not called unparseable. The warning names the
key and the value, `config.local.json's errorsAckedAt is not a date (nope). Ignoring it.`, once per
process per key, and the menu goes on without that marker.

## A module flag and an open shell

The agent and the web UI read a `features.*` flag on the next request. A shell does not: it registers
its verbs, its menu and its inventory when the module is imported, so a window that was open when you
flipped the flag keeps listing (and answering) the old set. It sees the flag in a new window, or after
the module is re-imported into it -- `tkUpdate` and `tkStart` both do that. `tkConfig -Set features.<name>=...`
ends with one line saying so. The other documents that say "no restart" mean the agent and the web UI
and link here.

Almost nothing needs a restart. The agent re-reads config on every request that touches it, and
`PUT /api/config` clears its two 45-second caches -- the ADO reachability probe and the resolved
identity -- after a successful write. The exceptions are `web.agentPort` and `web.corsOrigins`,
which are bound when the agent starts; `tkConfig` says so when you change one.

**`ai.model` is the provider profile**: the one model id every model call sends --
`AddPRReview` in the CLI, and the agent's `suggest` (a draft reply on the PR Comments page) and
`rewrite` (the notes tidy-up) routes, and Team Agile's standup dress (the worker sentences the
played view speaks, re-said in standup language and guarded so no fact is added). `config.default.json` ships a value; `tkConfig -Set
ai.model=<id>` overrides it on this machine, and `GET /api/env` reports the one in force as
`aiModel`. The KEY is not a setting: `ANTHROPIC_API_KEY` in the environment (or `CLAUDE_API_KEY`,
the fallback name `.env.example` documents), never a file this tool writes. The agent reads the SDK
lazily, so a machine without `anthropic` installed still starts and those two routes decline by
name (412) until `pip install -r agent/requirements.txt`. The standup is never refused for it: the
dress's decline is the same sentence, written to the usage log (`INFO`), its `spoken` is null and the
prose stands. With a key set, every new standup (a new set of groups) asks the model once; there is
no separate switch.

**`web.agentPort` is a port, 1 to 65535.** `tkConfig -Set web.agentPort=<n>` refuses anything else and writes
nothing. A file that already holds a negative, too large or non-numeric value still loads (a `0` there reads as unset, as ever); `tkAgent` and `tkWeb` then refuse when they need the port, though `-Stop` never does, saying
`web.agentPort is <n>, which is not a port.` with the range in the hint, where a port nowhere in configuration is
`web.agentPort is not set`. The same rule is read by `tkSendTeams` (it refuses, as `tkAgent` does), by the inventory (the Web UI row reads `off` with the same sentence, and never refuses), by the script-rendered help (it keeps the shipped default) and by `web/vite.config.ts`, which ignores a `P20_AGENT_PORT` that is not a port and throws the same sentence for a configured one; a `0` is unset everywhere.

**`web.agentPort` reaches the whole product.** One resolver, `Scripts/Get-AgentPort.ps1`
-- `config.default.json` patched by `config.local.json`, last read wins -- is what `tkAgent` listens
on and what `tkWeb` hands to the two proxies that point at the agent and cannot read config: before
it launches Vite or `docker compose`, `tkWeb` exports the port under the contract's variable name
(`consts.json` `env.agentPort`, `P20_AGENT_PORT`); `web/vite.config.ts` reads that variable for the
dev proxy, and `web/docker-compose.yml` passes it into the nginx image, whose entrypoint writes it
into `nginx.conf.template`. `npm run dev` typed by hand reads the same two config files itself, so it
agrees with `tkAgent -Status`; a `docker compose up` typed by hand with nothing exported gets the
shipped default. So `tkAgent -Port <n>`, the launcher's own advice on a port conflict, gives a web UI
that reaches its agent.

**The container is handed the port at START, never at BUILD.** nginx does the
production proxying, so the number is substituted into its config by the image's entrypoint; the
builder stage does not have it and must not need it. `web/vite.config.ts` therefore resolves the
port only when Vite is SERVING -- `defineConfig` takes its function form and the proxy block is
spread in for `command === "serve"` alone, because the image copies `consts.json` and `web/` but no
config file, and a build that asked for the port would refuse.

- **`promptsRoot`** -- where your prompt files live. This is *not* this repo. Point it at your own
  prompt store: another git repo, a synced folder, anywhere on disk. The tool reads and writes
  `current/` and `archive/` beneath it.
- **`activeSpace`** -- which Space every command scopes to: any declared slug, whether `config.default.json`
  ships it or the hub's `hub.json` declares it ([The hub declares its orgs](#the-hub-declares-its-orgs)). Change it
  with `tkSwitchSpace <slug>`; check it with `tkSwitchSpace Status`. `tkConfig -Set activeSpace=<slug>` for a
  slug this machine does not know is refused with exit 2, naming the Spaces it does know and how to add one;
  `-Schema` still lists those Spaces as the values the key takes. With no Spaces declared at all, any value is
  accepted as typed.
- **`isDemoDismissed`** -- `false` shipped. Every org that SHIPS is marked `"example": true` -- a
  property, not its slug: `azure-demo` / "Azure demo" (once "Example", and slug `test`) in `config.default.json`, and the sample hub's
  `demo` / "Demo" and `github-demo` / "GitHub demo" in `samples/hub/hub.json` (the owner:
  "whatever ships ... follow the same pattern"; the demo Spaces are
  [the add-on's](modules/ado.md#the-demo-spaces-one-per-grain)). Set this `true` (Settings: **Hide Demo**) and those orgs are left out of every list a
  person picks an org from: the web's switcher, Settings, the Reviews page's org chips (all read `/env`'s
  `config.spaces`, which the agent filters). The switcher leaves off one more: a **retired** Space (`status: archive`,
  `tkRetireSpace`), whatever this is set to. That list is `/env`'s `config.switcherSpaces` (slugs) and
  `tkSwitchSpace Status`; `config.spaces` keeps the retired Space, so its cards, reviews and row under
  Archive stay. Nothing is **removed from config**, `tkSwitchSpace azure-demo` (or a retired Space) still
  works, and the org you are IN is always shown. The switcher rule is `Select-P20SwitcherSpaces`
  (`Scripts/Select-OfferedSpaces.ps1`) and `switcher_spaces` in `agent/core/config.py`, on top of the offered
  rule (`Select-P20OfferedSpaces`, `offered_spaces`); the switcher rule is held to one
  table, `Tests/fixtures/offered-orgs/table.json`. `tkStart` does not set it. Not an opt-in surface, so
  it has no row in the inventory.
- **`commandPrefix`, and the name in `aliases.<name>`** -- become part of a command. A prefix is a
  letter, then letters or digits (`tk`, `ab2`): it starts every verb, so it takes no `-` or `_`. An
  alias name is a letter, then letters, digits, `-` or `_`. `{prefix}Config -Set` refuses anything else,
  and names it. A file edited by hand is checked when it is read: a bad prefix falls back to the shipped
  one and a bad alias is skipped, each with a warning. An alias key written with the prefix (`tkHome`) is
  read as the bare name; `-Set aliases.Home.path` renames it and `-Unset aliases.Home.path` removes the
  field from whichever spelling holds it ([CLI](CLI.md), "Navigation shortcuts").
- **`branchUser`** -- branch name prefix. Defaults to your OS username.
- **`email`** -- who "me" is, for the ADO lookups that filter by a person:
  `MyPRs`, `Dashboard`, `MyWork`, and the agent's `/api/prs`, `/api/dashboard` and
  `/api/work-items`. **Set it, and you will not depend on the fallback.** With it empty, both
  halves take `branchUser` when it is an address, and otherwise ask `az account show --query user.name -o tsv` -- which is right when you are
  signed in and slow when you are not, and a machine that has never signed in (`az login --allow-no-subscriptions`) then has no
  identity at all. It is per machine by construction: `config.local.json` is gitignored and
  `config.default.json` ships `""` and must (the Portability suite fails the build over a real
  address). The System card's **Identity** row shows the address and whether it came from
  `config`, `branchUser` or `az`, and each of the three routes says so in place of an empty list
  rather than rendering a config gap as "no pull requests".
- **`quietStart`** -- suppress the import banner.
- **`storeSync`** -- `git` or `none`, and **the shipped value is `none`**: the tool writes files
  into a directory and has no opinion about what you do with it. `none` is why `Archive` can print
  `Archived. Store is not git (storeSync='none') -- nothing committed` and still have done its job,
  and why `Sync` on such a hub has nothing to commit and says so rather than failing. State
  derivation never reads git, so the *workflow* loses nothing -- and neither does
  **Daily**, which is built from the cards' own `**Created:**` / `**Closed:**` dates and uses git only
  to say which of those days a card was touched. Review generation is different: it
  reads `git log`, and cards created before the `**Closed:**` stamp existed can only be
  dated from history -- so set this to `git`, and keep the history, if you intend to generate
  reviews over an existing corpus. `config.default.json`'s `_storeSync` note is the same text.
  A hub that is not a repository is a **first-class** case, not a degraded one: `tkStatus` asks git
  once, skips it entirely, dates every card from the filesystem, and **exits 0** rather than leaving
  `$LASTEXITCODE` at git's own 128, so a script checking the code sees no failure.
  **It is also the one key the hub itself may declare** ([below](#the-hub-declares-its-orgs)):
  whether the store is a git repository is a fact about the *hub*, not about the machine reading
  it, so a hub kept in sync across two machines needs no per-machine switch. The order is the orgs'
  order -- `config.default.json`, then the hub's `hub.json`, then `config.local.json` -- so a
  machine that must never push sets `none` here and leaves the hub alone.
  Under `git` the web app syncs too: [Syncing the hub from the web app](#syncing-the-hub-from-the-web-app).

## Syncing the hub from the web app

Under `storeSync: git` every write the web app makes into the hub is already a commit, the same as
the command line's, and the one step left is the push and the pull -- `{prefix}Sync`. The web app takes
that step with the same verb, and says how far the hub is from its remote. Two states, the inventory's
`storeSync` row (`{prefix}Env`, "Optional surfaces"): **on** for `git`, **off** for anything else. There
is no "not configured": the shipped config answers `none`.

**The System page's Environment panel** has a **Store sync** card, whose `›` opens the setting.

- **on** (`git`): the row says how far the hub is from its remote, and **Sync the hub** runs the `Sync`
  verb through the bridge (`POST /api/cmd/Sync`) and shows what the verb printed, in its own words --
  what was pulled and pushed, or its refusal when the pull conflicts or the remote cannot be reached. A
  conflict is not resolved from the browser: the verb aborts the rebase and leaves the hub as it was, and
  the terminal resolves it.
- **off** (`none`): the row says the hub syncs by whatever carries its folder -- a synced drive, a
  share -- and draws no button and no numbers.

**Ahead and behind are not known the same way.**

- **Ahead** is local -- the commits this clone has that its remote-tracking branch does not -- and needs
  no network. `/api/env` reports it in `hubSync.ahead`, read by `Scripts/Get-HubSyncState.ps1` and held
  for 45 seconds, the tier probe's window; the bridge forgets it after any verb runs, so a write is
  counted on the next read.
- **Behind** is known only after a `git fetch`, so it is always shown with the time of that fetch:
  `behind by 2, checked 10:42`. Before the first fetch the card says **not checked against the remote
  yet** -- never "in step", which only a fetch can say. A fetch happens in two places and nowhere else:
  **once when the System page opens**, and **as part of Sync the hub**. Nothing fetches on a timer.
  The fetch is `POST /api/hub-sync/check` (`?refresh=1` from Sync the hub); a second opening inside 45
  seconds of the last fetch is answered from it.
- **A failed fetch keeps what was known.** The last count and its time stay on screen, and the card says
  the latest check failed, with git's own sentence -- a remote unreachable for a minute does not wipe a
  count that was true a minute ago.

Every git call this makes is the CLI half's -- `Scripts/Get-HubSyncState.ps1`, through
`Invoke-P20TrackerRead` -- so it reads the same on Windows PowerShell 5.1 as on 7, a hub whose path holds a
space and ends in a separator included. The hub must be the
root of its repository, the same question `Sync` asks before it writes; a hub with no upstream branch
says so in git's words.

**The foot line.** The cards that write into the hub -- the Studio's **Spaces** and **Hub Designs**,
**Reminders**, and the **Reviews** -- draw one shared line at their foot while the hub is ahead or
behind, or has not been checked, or its last check failed: `The hub is ahead by 1 and behind by 2,
checked 10:42. Sync on the System page`. It is absent under any `storeSync` but `git`, and absent once a
fetch has found the hub in step. It only **reads** the state `/api/env` already carries; it never asks
for a fetch of its own.

## `spaces[].features.trainingHoursPerQuarter` -- the quarter's training requirement

A whole number of hours, and one of the keys a Space may set under `features` (the
list is `consts.json` `features.spaceScoped`). Org-scoped because it is a fact about one engagement: a
client may require eight hours a quarter and another nothing. **Unset means no requirement, and nothing is
shown** -- the Growth page has no line, `GET /api/growth` answers `trainingQuarter: null`, and `tkEnv`
lists it as `not configured`. Set, the Growth page (with `features.growth` on) reads "Q3: 6 of 8 hours,
two weeks left": the hours of complete trainings dated in the current calendar quarter against the
number. `tkConfig -Set spaces.<slug>.features.trainingHoursPerQuarter=8 -Hub`, or the Space's section in
Settings. A number is read off the Space; the merged `features` map (`/api/env`) holds flags only. The
rules of the sum are in [`docs/modules/growth.md`](modules/growth.md#the-quarter-line).

## `burn.weekStarts` -- when the burn's week starts

A day and a 24-hour time, local: **`Friday 05:00` by default** (`config.default.json`'s `burn` block), when
the plan's allocation resets. Per machine (`config.local.json`); `tkConfig -Set burn.weekStarts="Monday 09:00"`
moves it. The day is an English day name in any case and the time `H:mm` or `HH:mm`, written back the way it
reads -- `monday 9:00` is stored as `Monday 09:00`; anything else (`Fri 05:00`, `Friday 24:00`, `Friday`) is
refused by `Config -Set` naming the key, and a value written by hand that `Burn` cannot read makes `Burn`
refuse, exit 2, with a hint naming the key and the file. One parser, `Scripts/ConvertFrom-WeekStart.ps1`,
serves both.

`Burn`'s **This week** starts there, and so does the rule for another machine's day record -- it counts toward
the week it starts in ([usage](hub/usage.md#today-and-this-week)). The System page's burn tile and
`GET /api/usage/burn` show the CLI's answer, which names the setting it was read under (`weekStarts`); the
agent never reads the key -- its hour-long cache is keyed by the config files, so a change is read at once.
It is not an optional surface and has no inventory row: it ships with a value and turns nothing on, like
`ai.model`.

## `burn.cacheHours` -- how long a reading is current

A whole number of hours from 1 to 168: **4 by default** (`config.default.json`'s `burn` block). Per machine
(`config.local.json`); `tkConfig -Set burn.cacheHours=6`. A plan reading typed with `Burn -Reading` is taken
as current for this long: the burndown's last line says `*cached as of <the reading's time>` and
`renews <that time plus burn.cacheHours>`, and past it `renewal due since`. Nothing is hidden, refused or
coloured when a reading is due -- an old reading is not an error. Anything that is not a whole number from 1
to 168 is refused by `Config -Set` naming the key, and a value written by hand that `Burn` cannot read makes
`Burn` refuse, exit 2, naming the key and the file. One reader, `Get-P20BurnCacheHours`
(`Scripts/Read-BurnReadings.ps1`), serves both.

The CLI and the agent read it the same way by construction: the agent never reads the key, it serves
`Burn -AsJson`'s `burndown` ([usage](hub/usage.md#the-weekly-burndown)), whose `cacheHours` and `renewsAt` are
the verb's. Its cache is keyed by the config files, so a change is read at once. No inventory row, like
`burn.weekStarts`.

The plan itself -- `burn.product` (`claude`) and `burn.buckets` (`general`, General; `premium`, Premium
(Fable)) -- is the team's configuration beside it, like `workItemTypes`: a plan's buckets are the plan's, so
they are edited in the file rather than through `Config -Set`.

## `limits.inPlay` -- the WIP line

One whole number of 1 or more, per machine (`config.local.json`; `tkConfig -Set limits.inPlay=5`). **Unset
means no line at all** -- the opt-in rule -- and so does zero, a negative or anything that is not a whole
number. Set, `Status` opens with `in play: 4` at or under the number and `in play: 7 of 5` past it, and the
web board's Active column head carries the same count and goes amber past it. The count is the cards in
`current/` in every lane (Active, In Progress, Code Review); `backlog/` and `archive/` are not counted.

**It is a line the product says, never a gate.** Nothing refuses, nothing blocks a pull or a move, nothing
hides a card -- "limit doesn't mean slow it down, it means more focus." The web reads the number from
`GET /api/env` (`config.inPlayLimit`, `null` when unset) and keeps no reader of its own. `tkEnv` lists it
under "Optional surfaces" as `WIP limit`: `on` with the number, `not configured` while it is unset. The
shipped file carries an empty `limits` block and nothing in it.

## `spaceCheckouts.<slug>.path` -- a Space's checkout on this machine

Where a Space's own repository is cloned **on this machine**: `tkConfig -Set spaceCheckouts.toolkit.path=~/Repos/toolkit`,
or the **This Space's checkout** row in Settings (the drawer lists the Space you are in; another Space's is set by
its key). A folder anywhere inside the clone will do; the path is absolute or starts with `~`, and a separator
at its end is ignored (`C:\My Repos\product\` reads as `C:\My Repos\product`; a drive root stays as written).
Keyed by the Space's slug, and the slug must be a declared Space.

**It is this machine's, and only ever this machine's.** It is written to `config.local.json` and nowhere else:
`-Hub` with it is refused, and a `spaceCheckouts` block in `config.default.json` or `hub.json` is read by
nobody. The hub syncs between machines whose clones of the same repository sit in different folders, so a path
in `hub.json` would be wrong everywhere but where it was typed.

**What it turns on.** A move is a `git mv` in a clone, so without one the Design tab's rows only open a design,
read from GitHub. With a checkout named, and its `origin` the Space's repository, the tab reads that clone
instead, and a product design's menu offers the same moves a hub design's does (**Graduate to a spec**,
**Archive as shipped**, **Archive as dropped**, **Complete**), each running `MoveDesign -Space <slug>` through
the bridge. The verb **stages the move in that clone and never commits**: a product's history is the engineer's.
The dialog shows what was staged and the commit line the verb suggests, and the tab re-reads.

**What the tab reads, with it.** The listing, **Search inside** and the reading room read the clone's
**working tree** -- the four folders on disk, on whatever branch it has checked out -- so a staged move shows
on the re-read, before anything is committed, and a design only that branch carries is listed and found. The
card's foot says which source was read: the clone and its branch, or the repository on GitHub. Without the
setting, or with one that is not a clone of the Space's repository, the tab reads GitHub's default branch as it
always has, and its search is GitHub's code search.

**One resolver.** `Resolve-P20SpaceCheckout` (`Scripts/Resolve-SpaceCheckout.ps1`) is the one thing that finds a
Space's clone, and this setting is its first candidate, before the folder you stand in and the nav shortcuts'
paths -- so `MoveDesign -Hub -Space <slug> -To Complete` checks `-Doc` in the configured checkout too. A
candidate counts only when its `origin` names the Space's repository; a setting that points at another clone is
passed over and said. On a GitHub Space that repository is `owner/name`, from the address or its one `projects[]`
repo. On an **Azure DevOps** Space it is the organisation the address names (`https://dev.azure.com/<org>` or
`https://<org>.visualstudio.com`), the one `projects[]` entry's name, and that entry's `repo` (the project's own
name where it has none) -- and a clone's `origin` is that repository in any form Azure DevOps gives it:
`https://dev.azure.com/<org>/<project>/_git/<repo>`, `https://<org>.visualstudio.com/[DefaultCollection/]<project>/_git/<repo>`,
or `git@ssh.dev.azure.com:v3/<org>/<project>/<repo>` and `<org>@vs-ssh.visualstudio.com:v3/<org>/<project>/<repo>`
(either ssh remote also as a URL, `ssh://git@ssh.dev.azure.com/v3/<org>/<project>/<repo>`, with or without the user and a port),
the host in any case and a trailing `.git` optional. A Space with several projects names no single repository, so
it has no clone to find. The patterns are `consts.json` `regex.adoOrigin*` and `regex.adoOrg*`. The agent searches the same places for the Design tab and the Backlog's release lines
(`agent/core/checkout.py`, on every `GET /api/design`, as `checkout`): this setting, then the nav shortcuts' paths
by name, then `<wsRoot>/<repo>` -- every candidate but the folder you stand in, which means nothing to the agent.
So a clone the CLI finds through a nav shortcut is the one the web UI reads too, with this setting unset. The path
and origin rules (GitHub's and Azure DevOps's) and the search order are one table both halves assert,
`Tests/fixtures/space-checkout/table.json`.
What counts as absolute is the platform's, so the table's absolute-path rows carry `os` (`posix` for `/srv/clones/r`,
`windows` for `C:\clones\r`) and each suite runs the rows for the platform it is on; the `~` and relative rows run everywhere.

Unset, a product row keeps its one link out, **Open on GitHub**, and the Design tab's foot names this setting;
set to a folder that is not a clone of the Space's repository, the foot says why. `tkEnv` lists it under
"Optional surfaces" as `Space checkouts`: `on` with how many are set and where the Space you are in is,
`not configured` while none is. Its question is `How do I move a product's designs from the Design tab?`.

## `spaces[].laneNames` -- what this org calls its lanes

Five org fields, display only: `laneNames.backlog`, `.active`, `.inProgress`, `.codeReview`, `.done`. The board and
the list print them; the state stored in a card, compared by every verb and served as `status` is always
the contract's word (`consts.json` `status`), and the CLI's `Status` prints those. Org-scoped like
`sprintAwareness`, because which words fit is a fact about the org: a client's ADO board wants "Code
Review", and the sample hub's Demo ships `To do / Doing / Waiting / Done` for someone with no team and
no tracker. An org that says nothing is called by the five contract words, so an existing ADO org is
untouched. `tkConfig -Set spaces.<slug>.laneNames.codeReview=Waiting -Hub`, or the org's section in
Settings; a lane that is not one of the five is refused (`planned` among them: the planned lane is
`backlog`, the folder's own word).

## `firstRun.welcome` -- the first-run banner

A machine setting, `false` in the shipped config. `tkStart` sets it `true` when it copies the sample hub,
and Home then shows a banner offering the deck *Introducing ToolKit*; the banner's **Get Started**
and its close **x** both set it `false` again, through `Config`, and that is the end of it. `/env` serves it
as `config.firstRunWelcome`. It shows only while the deck module is on. `tkConfig -Set
firstRun.welcome=true` brings the banner back, and so does turning off **Hide Overview Deck** in Settings,
which draws this key inverted. [`docs/modules/deck.md`](modules/deck.md), "The first-run
banner".

## `firstRun.poet` -- the Prompt Poet's offer

A machine setting, `true` in the shipped config, for the Home banner that offers the deck *The Prompt
Poet Works the Board*. It shows only on the shipped Azure demo Space (`azure-demo`, `consts.json`
`spaces.azureDemo`) **while it is still the sample** -- `local`, with no address of its own -- and only
while the deck module is on; the banner's **Get Started** and its close
**x** both set it `false` through `Config`, and that is the end of it. `/env` serves it as
`config.firstRunPoet`. Its default differs from `firstRun.welcome`'s on purpose: that one is about a
fresh install, so `tkStart` turns it on, while this one is about the Space, so a person who switches to
the sample Space next month still gets the offer once, and `tkStart` leaves it alone. While
`firstRun.welcome` is on the Introducing ToolKit banner shows and this one waits. The moment the sample is
connected the offer is gone: `Connect azure-demo -Address <url>` keeps the slug but gives it an address
and makes it active, so it is the person's own organisation; `Connect -As` takes a new slug; and any
other Azure DevOps Space shows nothing. `tkConfig -Set firstRun.poet=true`, or turning off **Hide Prompt Poet Deck** in Settings,
brings it back. [`docs/modules/deck.md`](modules/deck.md), "The first-run banner".

## `deck.archived` -- the decks this machine has put away

A machine setting: a JSON array of deck ids, empty in the shipped config. A deck's page puts a deck
away with **Archive** and brings it back with **Unarchive**, each one `PUT /api/config` -> `Config -Set`
through the bridge, and the Decks card leaves the decks on the list out of its default list and shows
them under its **archived** filter. The deck file is never edited: a deck's own `state` is the studio's,
and this list is only where this machine keeps the ones it is done with. `/env` serves it as
`config.deckArchived`; Settings shows it as **Archived decks**. By hand:
`tkConfig -Set '{"deck.archived":["the-toolkit"]}'`, and `tkConfig -Unset deck.archived` clears it.
[`docs/modules/deck.md`](modules/deck.md), "A deck's page".

## `features.studio` -- retired: the Studio has no switch

The Studio is part of the core, from the first run (D-S13, which
amends D-S1): its tab, its agent routes and its verbs -- `NewDesign`, `StampDesign`, `MoveDesign`, `NewSpace`,
`RetireSpace`, `RemoveSpace` and `HowWeWork` -- are there on every
machine, like the cards. There is no `features.studio` any more. A line left in a machine's
`config.local.json` -- `true` or `false` -- is ignored by all three halves and is never an error.
`tkConfig -Set features.studio=...` (and `-Unset`) is refused, exit 2, with one sentence: `The Studio is
part of the core and has no switch: features.studio is not a setting any more, and a line left in
config.local.json is ignored.` The sentence lives in `Get-P20RetiredConfigKeys`
(`Scripts/Get-ConfigSchema.ps1`), the table of keys that used to be settings: a retired key is answered
with what became of it rather than with `Unknown setting`. [`docs/modules/studio.md`](modules/studio.md)
is the Studio end to end.

## `features.solitaireAgile` -- Team Agile

The engineer's switch for Team Agile ([`docs/modules/solitaire-agile.md`](modules/solitaire-agile.md)): top-level, never a
Space's, off until set -- and the module is on only where this switch is on **and** the Space
you are in answers **With agents** (`spaces[].howIWork`, the next section). There, `tkStandup` prints today's standup for the Space you are in -- what is
waiting on you, then one block per worker label -- the agent serves it at `GET /api/ritual/standup`, and
the web UI has its tab; `tkTriage` lists the open issues by milestone (`GET /api/ritual/triage`, and a Triage page under the tab), and `tkRoute` is its one write -- a label, an assignee or a milestone on the tracker, or, for a card with no issue behind it, the card's one `**Assigned:**` line (`tkRoute <id> -Assign me`). Anywhere else it is absent in every half: no verb, a 404, no tab. `tkConfig -Set
features.solitaireAgile=true`, or the module's switch in Settings; the "How do I…" question's **Change** goes
to it. The words it prints are `consts.json`
`rituals.text`; its slots and vocabulary are `Config/ceremonies.json` and `Config/standup-vocabulary.json`.
[`docs/modules/solitaire-agile.md`](modules/solitaire-agile.md) is the add-on end to end.

## `startWork.prompts` -- which prompt the hand-off carries

Team Agile's `StartWork <id>` prints a hand-off block that ends with an `agentic/` prompt
([`docs/modules/solitaire-agile.md`](modules/solitaire-agile.md), "StartWork: the hand-off block").
Which prompt is **configuration, not contract** -- a team's prompts are its own -- so it is a table in
`config.default.json`, one row per kind: a card's type with the spaces removed (`Bug`, `Task`,
`UserStory`, `Feature`, `Spike`) or `issue`, for a GitHub issue no card carries. A value is a path
relative to the Toolkit package, or absolute; an `agentic/<name>` row goes through the one prompt lookup,
so a tuned copy in `agenticExtensionPath` wins. An `agentic/org/<role>` row names a role, and is found where a
position's role is ([the org chart](hub/org.md#where-a-positions-prompt-is-found)): the hub's `agentic/org/`,
then the hub's `agentic/`, then the toolkit's `agentic/org/`, after a tuned copy in `agenticExtensionPath` --
so a hub's own role wins. The shipped rows all name `agentic/org/build.prompt.md`, the builder's role, which
starts the work on a card that already exists and hands over to `pr-ship` when the code is ready. A row, or a
`-Prompt`, naming `agentic/build.prompt.md`, where the builder's brief was before it became a role, still
finds it; no `design` row ships, because no design prompt does.

```powershell
tkConfig -Set startWork.prompts.Bug=agentic/my-bug-fix.prompt.md     # one row, in config.local.json
tkConfig -Set startWork.prompts.Meeting=agentic/meeting.prompt.md    # a kind the shipped table lacks
tkStartWork 23A3 -Prompt agentic/new-issue.prompt.md                # another prompt, for one call
```

`Config` writes the one row to `config.local.json` and the other rows stay the shipped ones (rows merge
one by one). A kind with no row, or a row whose file is not there, makes `StartWork` refuse with the key
named (`startWork.prompts.<kind>`). The block's WORDS -- its head line and three headings -- are the
contract instead, `consts.json` `startWork.text`, because the web shows what the CLI typed. So is
`startWork.launchEnvFlag` (`startWorkLaunch`): the name of the top-level boolean `GET /api/env` carries for
`StartWork <id> -Launch`, which the agent serves and the copy box reads before it draws its second button,
**Launch** -- absent reads as off.

The Azure DevOps sign-in is the contract too, `consts.json` `signIn`: `azCommand` (`az login --allow-no-subscriptions`), the one command `Setup`, `Env`, `Connect` and the web's sign-in strip say, and `envField` (`azSignIn`), the name of the object `GET /api/env` carries for the strip ([`docs/modules/ado.md`](modules/ado.md#signing-in)). It is said and checked, never run. The same block holds the rule for a refused sign-in, which `Env`'s ADO Add-on row and the agent's `/env` (`checks.adoReachable`) both read the tier probe's answer by: `refusalCodeRegex` (`TF400813`, `AADSTS<digits>`), `refusalStatusRegex` (a 401 said as a status -- `HTTP 401`, `HTTP Error 401`, `status code 401`, `(401)`, `401 Unauthorized`, `401 Client Error`, `status code 'Unauthorized'` -- never any 401 in the words, nor a bare `Unauthorized`) with its label `refusalStatusLabel`, `refusalPageRegex` (the sign-in page: a `<title>` that starts `Sign in`, a `<!doctype html>` anywhere, or a body that starts with `<html`) with `refusalPageLabel`, and the row's sentence: `refusalDetail`, `refusalNextStep` and `refusalDoc`. `refusalPageRegex` is the one rule for the page, read ignoring case by every reader -- the probe's reading of `az`'s words and the REST path's reading of a response body (`Invoke-P20AdoRest`) alike. `connectedDetail` (`connected ({org})`) and `unreachableDetail` (`unreachable ({org})`) are the row's sentence when the organization answered and when it did not -- `Env`'s ADO Add-on and GitHub Add-on rows (a GitHub owner in `{org}`), `/env`'s `checks.adoReachable`, and the line the web's tracker card reads from it. `refusalNextStep` names the sign-in command as `{azCommand}`, filled from `azCommand` where each half fills its `{slug}` and `{doc}`, so the command is typed once and no sentence retypes it. The tier says it too: `tierTwoLabel` is `Env`'s Tier 2 line (`Working from your cards (Tier 2) -- {why}`), and `refusalTierWhy` its reason when the sign-in was refused (`{space} is active but Azure DevOps refused the sign-in ({code})`) -- `/env`'s `tierLabel` reads both, so the two halves' labels for a refused sign-in are one sentence. `Tests/fixtures/ado-refusal/table.json` holds both halves to one table.

## `startWorkLaunch` -- whether `StartWork -Launch` can start a session

`StartWork <id> -Launch` hands the block to a session in a new worktree
([`docs/modules/solitaire-agile.md`](modules/solitaire-agile.md), "The launch: the block, handed to
a session"). Whether it can is an optional surface with **no key to set**: it is DERIVED, the way the
Teams webhook's row is -- `on` where `claude` is on the PATH, `not configured` where it is not, never
`off`, because nothing was answered. `tkEnv` and `tkMenu -All` name it as **StartWork launch**
(`Scripts/Get-OptionalSurfaces.ps1`), with its question, "Can it start the work in a session for me?",
and `GET /api/env` carries the same answer at the top level as `startWorkLaunch` (a boolean, asked of
the agent's own PATH, which the bridge's child inherits) so the Team Agile page can offer the second
button only where it would work. The block itself works either way. Which model a size starts is not a
setting either: the size label is the model's name, `sonnet` or `opus`, and `fable` -- the owner's own
seat -- never launches.

## `claudeUsage` -- whether `Burn -Log` has session files to read

`Burn -Log` writes the day's Claude Code usage into the hub's `usage/` ([the record](hub/usage.md)). Whether
there is anything to read is an optional surface with **no key to set**: it is DERIVED, like the
`startWorkLaunch` row -- `on` where Claude Code's projects folder is on this machine, `not configured` where it
is not, never `off`. `tkEnv` and `tkMenu -All` name it as **Claude Code usage**, with its question, "What did
my Claude Code sessions use today?". The folder is `CLAUDE_CONFIG_DIR`'s `projects/` when that variable is
set -- it is Claude Code's own, for moving its configuration folder, and this tool only reads it -- and
`~/.claude/projects` otherwise. The prices a cost is derived from are not a setting either: they are one
table in the package, `Config/claude-prices.json`, dated.

## `spaces[].howIWork` -- how you work in this Space

**How do you want to work in `<Space>`?** is the Space's answer, not the person's: nobody works one
way all the time, so a learning Space is worked alone and a product Space with agents. It is a
Space-scoped switch, like `sprintAwareness`, and the tracker the Space's address names
(`Scripts/Resolve-Tracker.ps1`) says which answers there are:

| The Space's tracker | The answer | Asked? |
| --- | --- | --- |
| GitHub | `agents` (With agents -- Team Agile on for this Space) or `alone` (Alone -- no background rituals), as stored; **`alone` until someone answers** | yes -- the one case a tracker cannot tell |
| Azure DevOps | `team` (On a team in Azure) -- their board holds the rituals; Team Agile is off here | no: derived, never stored |
| none (your own cards) | `alone` | no: derived -- connect a tracker to unlock working with agents |

`tkConfig -Set spaces.<slug>.howIWork=agents -Hub` (or `=alone`), or the Settings drawer's "How do I…"
section, whose radios run that line through `PUT /api/config`; the drawer's Configuration row for the key
is a select that opens on **Default** -- plain, because unset is derived rather than one value -- and
Default is `tkConfig -Unset spaces.<slug>.howIWork -Hub`. The schema allows `alone` and `agents`
only -- `team` is what an Azure DevOps address means, and writing it is refused like any unknown value; a
value stored on a Space whose tracker decides is ignored, never an error. The tracker is the ADDRESS's, so a
GitHub Space that is still `local` is asked too, and its standup fills from its cards.

The rule is one function per half -- `Scripts/Resolve-HowIWork.ps1` and `agent/core/config.py`'s
`how_i_work()` -- held to one table, `Tests/fixtures/how-i-work/table.json`, and applied once where the
flags are resolved (`Get-P20Features`, `load_config`): `features.solitaireAgile` comes out `true` only where
the switch is on and the answer is `agents`, so the module loader, `Menu`, the bridge's table, the agent's
routes and `/env`'s `features` all read one answer. `/env` also serves `howIWork` -- `answer`, `source`
(`derived`, `chosen` or `default`), `tracker`, `locked`, and the `switch` as set -- which the Settings
control draws from. Switching Space re-evaluates: per request in the agent and the web UI, at the
re-import `SwitchSpace` does in a shell. The inventory row reads `on (chosen: with agents in <slug>)`,
`off (derived: ...)` or `off (chosen: alone in <slug>)`, and `not configured` for a GitHub Space nobody
has answered.

**The orchestrating answer has a file.** A Space answered `agents` can have its team written down:
`tkHowWeWork <slug>` writes `<space folder>/agentic/how-we-work.md` in the hub from the shipped template --
the seats, the loop, and the hand-off, relay and stand-in rules, as roles and never as models or machines --
once, and never over a file that is there; `tkStartWork` quotes it as how we work in that Space, and the
Studio's Prompts card lists it under **Your hub**. For `alone` and `team` there is no file to write, and the
verb says so ([the command reference](CLI.md#the-studio-spaces-and-design-notes)). Picking **With agents** in
the Settings drawer runs the verb through the bridge once the answer is set, unless the Prompts listing already
carries the note, and shows its `How we work here: <path>` line or its refusal
([Studio](modules/studio.md#the-verbs)).

## `spaces[].features.suggestions` -- whether Team Agile suggests your next move

A boolean, and a Space-scoped switch (like `sprintAwareness` and `howIWork`): whether the chair's
reading ends on one derived next move -- the item, the rule that chose it and the command that acts on it
-- in place of `Next: nothing is waiting on you.` It rides Team Agile, so it means something only where
Team Agile is on, and there **unset is on**; `false` turns the line back to today's
([the suggestion](modules/solitaire-agile.md#the-suggestion-one-next-move-derived)). It is declared in
`consts.json` `features.spaceScoped`, so a top-level `features.suggestions` is ignored and the merged map
`/env` serves carries the Space's value when it sets one.

```powershell
tkConfig -Set spaces.<slug>.features.suggestions=false -Hub   # no suggestion in this Space
tkConfig -Unset spaces.<slug>.features.suggestions -Hub       # back to the default: on where Team Agile is on
```

One rule per half -- `Test-P20SuggestionsOn` (`Scripts/Suggest-Rules.ps1`) and `suggestions_on()`
(`agent/solitaire/suggest.py`), the `switch` rows of `Tests/fixtures/suggestion/table.json`. The inventory
row, `Suggestions`, reads `not configured` where Team Agile is on and nothing is set (on, by default),
`on` where it is set true, and `off` where it is set false or Team Agile is off in that Space -- each
with the line that changes it, under the question "Can it tell me what to do next?".

## `spaces[].features.teamSize` -- how many are in the standup

A number, Space-scoped (like `trainingHoursPerQuarter`): how many people are in Team Agile's standup in
this Space, **the chair included** -- one of **3, 6 or 9** (`consts.json` `rituals.teamSizes`), so 2, 5
or 8 members sit. **Unset is 9** (`rituals.teamSizeDefault`), the whole 3x3 grid, and so is any stored
value that is not one of the three -- a hand-edited 4, a string, a fraction -- so a typo never empties a
room. **The size is the team**: every seat it counts is filled, and the empty desks are only the windows
past it. The seats go to the engineer, then the Space's labelled workers with work, then the idle ones,
each in label order; workers past the size are absent, and seats still open are filled by invented cast
members, who report made-up status. The round -- `Standup -Grain work` -- speaks the room; the detail,
the counts and the brief keep every worker and never an invented one
([the team size](modules/solitaire-agile.md#the-team-size-who-is-in-the-room)).

| `teamSize` | In the room, on a Space with no worker labels | Empty desks |
| --- | --- | --- |
| 3 | the chair, the engineer, one invented cast member | 6 |
| 6 | the chair, the engineer, four invented cast members | 3 |
| 9, or unset | the chair, the engineer, seven invented cast members | 0 |

```powershell
tkConfig -Set spaces.<slug>.features.teamSize=3 -Hub   # three in the room: the chair and two members
tkConfig -Set spaces.<slug>.features.teamSize=4 -Hub   # refused (exit 2): "... is one of: 3, 6, 9 -- got '4'."
tkConfig -Unset spaces.<slug>.features.teamSize -Hub   # back to nine
```

In the settings drawer's Configuration section the row is labelled by its question, "How many are in
my standup in \<Space>?" (the Space's name filled in), with the key under it, and is a select:
**Default (9)**, then 3, 6 and 9. Default runs the `-Unset` line above, and the row reads `unset` again,
as on a new Space. The 9 is `consts.json` `rituals.teamSizeDefault`, not a word the page types.

`Config -Set` is the one writer: the schema row is an `int` with allowed values (`int(3|6|9)` in
`Config -Schema`), so any other number is a stated refusal whose hint names the three, and nothing is
written. It is declared in `consts.json` `features.spaceScoped`, so the hub keeps it on the Space's entry
and a top-level `features.teamSize` is ignored; being a number, it is not folded into the merged flag map
`/env` serves -- the standup reads it off the Space and says it back as `team.size`. One rule per half --
`Get-P20TeamSize` (`Scripts/Resolve-TeamSize.ps1`) and `team_size()` (`agent/solitaire/standup.py`), the
`sizes` rows of `Tests/fixtures/rituals/standup-team.json`; who sits where is its `room` rows, over the
cast in `consts.json` `rituals.room`. The inventory row, `Team size`, rides Team Agile
as the `Suggestions` row does: `off`, with `rides Team Agile, which is off in <slug>`, where Team Agile is
off in that Space (the switch off, or the Space's `howIWork` not `agents`); where it is on, `on` with the
number once one of the three is set and `not configured` while nothing is (the room is nine), under
the question "How many are in my standup in \<Space>?"; the settings drawer draws that question as four
radios, live on a GitHub Space: **Default (9)** first, checked while the size is unset and writing
`Config -Unset spaces.<slug>.features.teamSize -Hub`, then 3, 6 and 9, each writing the size through
`PUT /api/config` with `-Hub`.

## `features.ado` is not like the other flags

Every other flag under `features` is a module's on / off switch, off until someone sets it. **`features.ado`
has three answers, and the usual one is ABSENT**: unset, Azure DevOps follows the org you are in -- on
in an org whose `status` is `active` AND whose address names Azure DevOps (`Scripts/Resolve-Tracker.ps1`),
off in a `local` or `archive` one, and off on a connected GitHub Space, which is `active` too but whose
tracker is GitHub. So the machine `tkStart` leaves (in Demo, which is `local`) shows no ADO verbs, someone
in their client's org sees exactly what they always saw, with no key to set and nothing to migrate, and a
GitHub Space's inventory reads `GitHub issues on` beside `Azure DevOps off (follows the org you are in:
<slug>'s tracker is GitHub)` rather than two trackers on. Set it to say otherwise: `false` hides ADO even
in an active org; `true` shows it even in a local one, or on a GitHub Space, which is how the old menu
comes back.

It decides what is **shown** -- `Setup`'s `az` checks, the opt-in inventory's state, `/env`'s `ado`
block. Nothing is unregistered: an ADO verb typed by name still answers, with its tier sentence -- and
`Menu`'s tracker rows stay on a connected GitHub Space, where the same verbs answer through `gh`. One
rule, `Scripts/Test-AdoEnabled.ps1`, over three inputs; [the add-on's
document](modules/ado.md#the-switch-and-its-scope) states it. Cards have no such flag and never will.

## The contract file

There is a **third** committed file beside those two, and it is not configuration:
**`consts.json`** at the package root. It holds the literals that cross a half boundary -- the
strings and patterns the CLI, the agent and the web UI must agree on to the character:
`**Closed:**` and `**Created:**`, the `PR URL:` line, the `## PR Review Comments` heading, the
state names `Backlog` / `Active` / `In Progress` / `Code Review` / `Done`, the `current`, `archive` and
`backlog` folder names (`backlog/` is a Space's third card folder: cards planned, not yet in play -- [the
card](hub/cards.md), "State is derived, never stored"), and `releases`, the Space's folder of release
orders (`folders.releases`: one file per release, `releases/<slug>.md`, written by `Plan` alone and
read by `Get-P20MilestoneOrder` and `milestone_order()` -- [releases](hub/milestones.md)) beside `milestones`, its older name, read
forever and never migrated (`folders.milestones`; `Select-P20ReleaseOrderFile` and `release_order_file()` read `releases/` first),
a card's release line, `stamps.release` (`**Release:**`), beside `stamps.milestone` (`**Milestone:**`), its older name, read forever
and edited in place ([the card](hub/cards.md#milestone-and-sprint-two-lines)), the `reviews/` file name and its `+` slug-set separator, the two regexes that derive a
card's state, **the shape of a card's id** (`regex.cardId`: a work item number, or the
four-character id of a card with no work item -- at least one letter and one digit, no look-alike
characters, uppercase; see [The workflow](CLI.md#the-workflow) and [the card](hub/cards.md), "The filename"),
**which files are cards** (`cardFiles.kinds`: `.prompt.md` and `.md`, so a `.txt` log or a PDF carrying an id is not one; `cardFiles.primaryKind`, `.prompt.md`, the kind a verb writes; `cardFiles.notSuffixes`, `.notes.md`, a note about a card, never one) and **which files are never cards** (`cardFiles.backupSuffixes`: `~`, `.orig`, `.bak`, `.rej`, `.swp` and `.tmp`,
the endings of a backup copy a merge tool or an editor leaves beside a card, and a picture Cover can attach is never one either: `assets.coverExtensions` is the one list of image types, read for this too, so adding a type to it also stops a file of that type counting as a card -- [the card](hub/cards.md), "The filename"),
and **which feature flags are the org's** (`features.spaceScoped`, today `["sprintAwareness", "trainingHoursPerQuarter", "suggestions", "teamSize"]`: the
flags read from `spaces[].features` rather than the top-level block -- `SpaceScopedFeatures` in
`utilities.psm1`, `SPACE_FEATURES` in `agent/core/config.py` and `FEATURES.spaceScoped` in
`web/src/shell/consts.ts` all read this list, so a new org-scoped flag is added in one place
and the three consts suites say so), and **which repo files a GitHub Space's Docs tab reads**
(`docs.readme`, `docs.root`, `docs.segment`: `README.md`, the markdown under `docs/`, and what one
path segment may look like -- the agent's `/api/docs` routes refuse every other path and the web's
link resolver opens exactly these in the reading room), and **a design's identity**
(`design.idKey`, `design.idRegex`, `design.states`, `design.outcomes`: the frontmatter key a
design's id lives under, its shape -- a UUID v4, lowercase, hyphenated -- and the state and outcome
words of the design lifecycle ([the state rule](hub/design.md), "State -- derived, never stored"); `NewDesign` and
`StampDesign` write the id, see [`design/` in the hub](hub/design.md)), and **the line a card names its
design with** (`tokens.design`, `tokens.spec`, `design.cardLineRegex`: `> Design: [<title>](<link>) <id>`,
which `NewPrompt -Design` writes, and the corpus's hand-written `> Spec:` form, read as written -- the CLI's
`Get-P20CardDesign` and the agent's `card_design` read it by one table, see [the card](hub/cards.md)),
and **the Studio's Prompts card's read** (`studio.promptsRoute`, which the agent mounts and the web asks,
see [the Studio](modules/studio.md#the-web-ui)), and **the Spaces card's one read of every GitHub Space's
ledger** (`studio.ledgerRoute`, the same, see [the Studio](modules/studio.md#the-routes)),
and **the sentences Daily refuses a window with** (`billing.text`: `halfWindow`, `notADay` and
`backwards` -- the billing script, the CLI's `Daily` and `GET /api/billing` say the same one, see
[the CLI](CLI.md#the-third-line-billable)),
and **the halves a test run
covers** (`tests.halves`, `agent`, `cli`, `web` in the order `tkTest` runs them, and `tests.legacyHalf`,
what a `test-summary.<machine>.json` entry with no `half` is read as: the CLI runner and `tkTest` write
the tag, `agent/core/log.py` serves it and the Health card draws it -- [Testing](TESTING.md)),
and **where a machine keeps its test history** (`tests.summaryFile` and `tests.resultsFile`, the two files'
names; `tests.historyBase`, `historyFallback` and `historyPath`, the per-platform folder outside every
checkout; `env.testHistoryDir`, `P20_TEST_HISTORY_DIR`, the override the test runners set: `Scripts/Get-TestHistoryDir.ps1`
and `agent/core/log.py` compute it by one rule, held to `Tests/fixtures/test-history/paths.json` --
[Testing, "Where the record lives"](TESTING.md#where-the-record-lives)),
and **the line a card names the agent that worked it with, and the map its id is read through**
(`stamps.agent`, `**Agent:** <model id>`, beside `**Assigned:**`; `models.file`, `Config/models.json`: a row
per known model id with its provider, family and display name, which every reader of the line takes from it
rather than from the id -- see [the card](hub/cards.md#the-agent-line)). Like the price table, the map is
not a setting: adding a model is one row in the package's file,
and **the package's own repository** (`repository.url`: what the agent compares a Space's repository with when the package has no git origin to read, so ToolKit connected to itself still reads as itself on the Prompts card -- a checkout's origin wins when it is there),
and **how a card's agent is worked out** (`models.file`, the model map `Config/models.json`; `models.agentSources`,
`["line", "assigned", "trailer", "none"]`, the order the sources are tried in, so changing the order is one edit here -- the
worker label is a source a caller may ask for by passing an order that names it, and the shipped order does not read it;
and `regex.coAuthorTrailer`, a commit's `Co-Authored-By` trailer with the key in any case -- `Resolve-P20CardAgent`
and `resolve_card_agent` read all three, see [the card](hub/cards.md), "How a card's agent is worked out"),
and **what `Land` did with the issue** (`regex.landClose`: the last line a landing prints, `[RESULT] close=closed`
or `[RESULT] close=skipped reason=<sentence>`, which the web's result line reads so it says an item closed only
when `Land` closed it -- see [the CLI](CLI.md), `Land`),
and **the ids that are not a model** (`models.notModels`, `["<synthetic>"]`: the id Claude Code writes on a line no
model produced, which the usage reader does not count and the model object -- `Get-P20ModelObject`, `model_object` --
answers no object for),
and **the product's version** (`version`, the one top-level value that is not a group: `Env` prints it
in its first block, `GET /api/env` serves it and the System page's Environment card shows it).
Two files carry a copy because they must hold their own literal -- `ModuleVersion` in
`Prompt20Toolkit/Prompt20Toolkit.psd1`, which `Update-ToolkitManifest.ps1` writes from this key, and
`version` in `web/package.json` -- and the three consts suites fail naming the file that disagrees.
A bump is one edit here, one in `web/package.json` and a regenerated manifest; a partial one is red.
JSON, because it is the one format all three read with no new dependency:
`ConvertFrom-Json` on the PowerShell 5.1 floor (through `Scripts/Get-Consts.ps1`), `json.load` in
`agent/core/consts.py`, and a build-time `import` in `web/src/shell/consts.ts` through the
`@consts` alias, so nothing is fetched at runtime.

The line between the two kinds of file is worth keeping: **`config.default.json` is what a team may
change** -- orgs, commands, `workItemTypes` -- and **`consts.json` is what nobody may change alone.**
`**Closed:**` was typed in three languages and eleven files, and the commit-bullet regex exists
twice on purpose; either one edited on its own is a card that silently stops being read. Literals
only one half ever types stay where they are, per `AGENTS.md`'s "One place for magic strings", and
the templates keep their literal text because they are documents a person reads rather than
parsers. Three suites guard it, one per side -- `tkTestToolkit -Consts`, `Tests/test_consts.py`,
`web/src/shell/consts.test.ts` -- each stating the value it resolved for every key and grepping its
own half for a retyped copy. Each also walks every string under `regex` and every key ending in `Regex`
and fails, naming the key, on `\d` or `\D`: a shared pattern reads digits as `[0-9]`, because those
classes read every script's digits in .NET and Python and only ASCII in JavaScript.

**The two files hold `spaces` in two different shapes, on purpose.** In `config.default.json` it is
an **array** -- the list of orgs, each entry carrying its own `slug`. In `config.local.json` it is
an **object keyed by slug**, because it is a patch onto one of those entries rather than a second
list. A local `spaces` written as an array matches nothing and is ignored; both the PowerShell
module and the agent **warn** when they find one, naming the shape they wanted.

So a new org is added to the **array** in `config.default.json` -- `slug`, `org` (the ADO URL),
`tenant`, `promptsFolder` -- or, for your own orgs, to **`hub.json` in the hub**, below. Anything
about it that is yours rather than the team's goes in `config.local.json` under `spaces.<slug>`, where
`slug` is the key and therefore not a field inside it. Per-org `tenant` means an org on a different
Azure AD tenant is a config edit, not a code change.

## Adding a Space

**`tkNewSpace`, or the + on the Studio's Spaces card** -- the same verb, the + runs it through the
bridge ([Studio](modules/studio.md)). You need to know only which repository you want:

```powershell
tkNewSpace -Repo you/juggling-engine                 # a GitHub repository -> Space 'juggling-engine', "Juggling Engine", active
tkNewSpace acme -Address https://dev.azure.com/acme  # an Azure DevOps organisation, active; then tkConnect acme -Discover for its projects
tkNewSpace notes                                     # your own cards, no tracker, local
tkNewSpace -Discover                                 # your repositories (gh), each with the line that adds it
tkNewSpace -Discover -Owner acme                     # an organisation's repositories; -Owner collaborator: the ones shared with you
tkNewSpace -Discover -Repo someone/their-project     # one repository, its PUBLIC or PRIVATE read before it is added
tkNewSpace -Repo someone/their-project               # a repository you do not own -- any one the gh login can read
```

A repository you do not own -- a project you contribute to, or an organisation's -- is a Space like any
other. It is marked `READ-ONLY` while the account can read it and not write to it, and its
`PUBLIC` is said: a write there is in someone else's house. The New Space dialog offers the same owners
above its list, and a full `owner/name` typed into its search is a row of its own, its Public or Private
read before it is added -- or `Visibility unknown` and `not visible to this login` when the `gh` login
cannot see it. A list is read to 1000 repositories; past that it says so, and a repository beyond them is
typed as `owner/name`.

It writes the Space **through `Config`** -- these are exactly the lines it runs, and typing them
yourself still works:

```powershell
tkConfig -Set spaces.juggling-engine.name="Juggling Engine" -Hub
tkConfig -Set spaces.juggling-engine.status=active -Hub
tkConfig -Set spaces.juggling-engine.promptsFolder=juggling-engine -Hub
tkConfig -Set spaces.juggling-engine.org=https://github.com/you/juggling-engine -Hub
```

-- and then makes `<hub>/<slug>/current` and `archive`. A folder already there is **adopted, never
touched**, and the output counts its cards: removing a Space does not delete its folder, so adding it
again brings the cards back. It does not switch you into the new Space; its last line is the
`tkSwitchSpace <slug>` that does. `-WhatIf` prints every key and the folder and writes nothing; the
refusals (a slug or folder already taken, a repository that is already a Space, a slug that is not a
slug) are one sentence each. The whole contract is [`docs/CLI.md`](CLI.md#the-studio-spaces-and-design-notes), "The Studio: Spaces and design notes".

## Retiring or removing a Space

Two different things, and the product names both. Each is a verb, and each is in the `...` of
the Space's row on the Studio's Spaces card, which runs it through the bridge after showing the verb's
own `-WhatIf` -- never on the avatar menu's Space list.

| | **Retire** -- the engagement is over, keep the record | **Remove** -- it should never have been a Space, or it is truly gone |
| --- | --- | --- |
| The verb | `tkRetireSpace <slug>` | `tkRemoveSpace <slug> [-Force]` |
| What `Config` writes | `-Set spaces.<slug>.status=archive -Hub` (and `-Unset spaces.<slug>.status` when this machine overrides the status) | `-Unset spaces.<slug> -Hub`, and `-Unset spaces.<slug>` when this machine has a patch for it |
| The Space afterwards | still declared, `status: archive`: under **Archive** on the Spaces card, its tracker never asked | not declared: gone from every list, `/env` and `SwitchSpace` |
| Its folder and cards | stay, and stay readable | **stay, exactly as they were**; the output says where, how many, and the line that brings them back |
| Undo | `tkConfig -Set spaces.<slug>.status=<what it was> -Hub` -- the output names it | `tkNewSpace <folder>` with its `-Repo` or `-Address` -- the output names it; the folder is adopted untouched |
| Refused | a slug that is not declared | a slug that is not declared; the Space you are in (switch first); a Space `config.default.json` ships -- the team's, which can be hidden (`isDemoDismissed`) or retired, not removed |

```powershell
tkRetireSpace acme -WhatIf      # the Config line, and the folder that stays
tkRetireSpace acme
tkRemoveSpace side-notes -WhatIf  # the keys that would go, the folder that would stay, its cards counted
tkRemoveSpace side-notes
```

**Removing never deletes a card.** Deleting the folder is a person's act, in their own file manager, on
purpose -- the rule that protects `current/`. A Space with cards in `current/` asks before it is removed,
naming the count; a caller that cannot answer (the bridge, a script) needs `-Force`, which the web's
confirm sends once the person has seen the count. Both verbs take `-WhatIf` and refuse in one sentence,
exit 2. The whole contract is [`docs/CLI.md`](CLI.md#the-studio-spaces-and-design-notes).

## The hub declares its orgs

`config.default.json` is committed and shared, so a real org URL cannot go in it -- the Portability
suite fails the build over exactly that. For a team's fork, adding the org to the committed array is
right. For one engineer whose orgs are private, it is not: the org belongs with the engineer's data,
and the engineer's data is the hub. The owner's rule: *"data separate from software."*

So a hub may declare its own orgs, in an optional `hub.json` at `promptsRoot`:

```jsonc
// <promptsRoot>/hub.json -- yours, never in this repo
{
  "hub": 1,
  "storeSync": "git",                           // git | none -- a fact about the hub
  "spaces": [                                   // the older `orgs` is still read
    {
      "slug": "acme",
      "name": "Acme Engineering",
      "status": "active",                       // active | local | archive
      "orgType": "engagement",                  // engagement | portfolio | internal
      "org": "https://dev.azure.com/acme",
      "tenant": "00000000-0000-0000-0000-000000000000",
      "promptsFolder": "acme",
      "projects": [
        { "name": "Platform", "repo": "platform", "defaultBranch": "main" }
      ],
      "features": { "sprintAwareness": true }
    }
  ],
  "folders": {                                  // hub-root siblings; omit any to keep the default
    "growth": "growth", "manager": "manager", "reviews": "reviews",
    "resume": "resume", "agentic": "agentic"
  }
}
```

**The order is: `config.default.json`'s orgs, then the hub's merged by slug -- a hub entry with a
shipped slug deep-merges over it, a new slug is appended -- then `config.local.json`'s `spaces.<slug>`
patches, last.** So the team's list, then yours, then this machine's.

`hub.json` declares **orgs, folder names and `storeSync`, and nothing else**. `activeSpace`, `promptsRoot`,
`email`, `branchUser`, `wsRoot`, `web`, `commands` and the top-level `features` block are the
machine's and stay in config; a copy of one here is ignored with a warning naming the key. The same
line divides the feature flags: an org-scoped flag (`sprintAwareness`, [the web UI overview](ARCHITECTURE.md#the-shell-owns-the-chrome-a-module-owns-the-rest)) works on a hub org exactly as on a shipped
one, while an engineer's flag there is ignored and told where it belongs.

`folders` names the hub-root siblings the modules read -- `growth/`, `manager/`, `reviews/`,
`resume/`, `agentic/`, `reminders/` (the Organize add-on's), `design/` and `spec/` (the hub's designs
and specs, the same four folders a product keeps, [`hub/design.md`](hub/design.md)), and `usage/` (the
day's Claude Code usage, [`hub/usage.md`](hub/usage.md)). Omit a key and it
keeps its default, which is its own name.

`storeSync` is the same argument applied to a scalar: whether the store is a repository is the
hub's fact, so one hub kept in sync from two machines declares it once, in the file both share. A value that is neither `git` nor `none` warns and the configured value
stands.

Nothing about this is required. **A hub with no `hub.json` declares nothing** and the other two files
decide everything, a malformed
one is a warning naming the path rather than a crash, and an org entry without `slug` or
`promptsFolder` is skipped with a warning rather than half-applied. `tkSetup`, `tkEnv` and
`GET /api/env` each report whether a manifest was read and how many orgs it declared.

**You do not have to write one by hand.** `tkConfig` creates and maintains it: `-Set
spaces.<slug>.<field>` writes an org (appending the entry, with its required fields, when the slug is
new), and `-Set folders.<name>` or `-Set storeSync` with **`-Hub`** writes the other two things a
hub may declare. The web UI's settings drawer (the avatar opens it) does the same through `PUT /api/config`, which
runs this verb. Hand-editing still works -- it is a small JSON file in your own hub -- and the
schema above is what the verb will accept.

**There is no `config.local.example.json`, and "copy config.default.json" is the wrong advice.**
The shipped file is the whole table -- every org, every command, every help string -- and a private
copy of it silently stops tracking the committed one. On a machine with no local config, the import prints a two-line note instead -- not set up yet, then
`tkStart` for a sample hub or this document for your own -- and no patch.

Confirm the machine is set up correctly:

```powershell
tkSetup      # validates prerequisites and reports what is missing
tkEnv        # machine, OS, tier, hub, active org, az identity, and what the tier allows
```

### The org chart in the hub

`org.json` is a second file at the hub root, beside `hub.json` -- `consts.json` `org.file`, the one name
the CLI, the agent and the web all read it from. `hub.json` stays as it is (orgs, folder names and
`storeSync`, "and nothing else"): positions and seats are not a Space's declaration, so they have a file of
their own rather than a key a manifest would have to learn. It is found where the hub is (`PROMPTS_ROOT`,
else `promptsRoot`), is read as UTF-8, and is validated whole before anything is drawn. Its shape, each
field, the states and the checks are [`docs/hub/org.md`](hub/org.md), and its JSON Schema is
[`Config/org.schema.json`](../Config/org.schema.json); `OrgChart` prints it, `Staff` is its one writer (hand edits keep working), and it is read
only where Team Agile is on ([the scope](hub/org.md#the-scope----where-it-is-and-is-not-there)). No key in
any config file turns it on: a file at the hub root is all it takes, and the inventory names it either way
(`tkEnv`, the **Org chart** row).

## The container's keys: `spaces` and `activeSpace`

The container is a **Space** (the GitHub spec's D-G13). Its keys are `spaces` -- an array in
`config.default.json` and `hub.json`, an object keyed by slug in `config.local.json` -- and
`activeSpace`.

**The files are written in this spelling, and the older one is still read.** `Config -Set`, the web's
`PUT /api/config` behind it, and `SwitchSpace` put `spaces` and `activeSpace` on disk; a file that
still says `orgs` or `activeOrg` comes out saying the new name where the old one stood, its values
intact. `Sync` does the same for the hub's `hub.json` once, on the machine that pulled it, and
commits it as `sync: hub.json says spaces`. The sample hub `Start` copies says `spaces`.

**The keys a person types say Space too**: `Config -Set spaces.<slug>.status=…`, `activeSpace=…`, the
schema's rows and the web's `spaces.<slug>.laneNames.<key>`. The older typed spelling --
`orgs.<slug>.x`, `activeOrg` -- is still accepted, lands on the same row, and is answered with the new
name once; `SwitchOrg` still answers as `SwitchSpace` with the same one-time hint the Item family's old
names carry.

**The old spelling is read in exactly one place per half**: `ConvertTo-P20SpaceKeys` in
`Scripts/Resolve-HubConfig.ps1`, applied at every place a config file is parsed, and `space_keys` in
`agent/core/config.py`. Both map `orgs` / `activeOrg` onto the new names and DROP them, so nothing
downstream ever sees the old key, and a file that carries both is read by the new spelling. The
agent-web contract is `spaceStatus`, `config.activeSpace`, `config.spaces`, `hub.spaces` and consts'
`features.spaceScoped`; the CLI's in-memory config is `$global:P20Config.Spaces`, `.ActiveSpace` and
`.HubSpaceCount`, its helpers `Merge-SpacePatch`, `ConvertTo-P20HubSpace`, `Select-P20OfferedSpaces`
and `Get-P20SpaceFieldSchema`, and the agent's `space_keys` and `offered_spaces`. `Setup` names a file
that still says the old word, as a note with the verbs that will rewrite it; the two array-shape
warnings say `spaces`; `Env` and `Setup` say "N Spaces declared".

Pinned by `-HubJson` (the canonicaliser at the unit: old-only, both, blank, and the write side),
`Tests/fixtures/hub-parity-spaces` (the parity fixture spelled the new way, resolved by both suites to
the same answer as `hub-parity`), `-Setup` (the note) and `Tests/test_switch_space.py` (a switch
a -> b -> a through the agent leaves `config.local.json` saying `activeSpace` alone).

## Overrides from the environment

Three keys can be answered **per process** from the environment instead of from a file. Each one
wins over the files, in both halves -- the module (`Scripts/Resolve-HubConfig.ps1`) and the agent
(`load_config` / `hub_root` in `agent/core/config.py`) -- and each one replaces exactly the key it
names: the rest of `config.local.json` (a Space patch, the port, the prefix, your email) still
applies.

| Variable | Stands in for | Value |
| --- | --- | --- |
| `PROMPTS_ROOT` (`consts.json` `env.promptsRoot`) | `promptsRoot` | A path; relative resolves against the package, as in the file. On Windows the CLI reads an 8.3 short path (`C:\Users\RUNNER~1\...`) in its long form, from either source |
| `P20_ACTIVE_SPACE` (`consts.json` `env.activeSpace`) | `config.local.json`'s `activeSpace` | A Space slug. One nobody declared falls back the way an unknown slug in the file does |
| `P20_FEATURES` (`consts.json` `env.features`) | `config.local.json`'s top-level `features` block -- **replaced, not patched** | A JSON object: `{"growth":true,"communication":true}`. `{}` is "no flag set", the file with no `features` block; `config.default.json`'s flags still stand under it. Anything that is not a JSON object is a warning and is ignored, so a typo falls back to the file rather than switching every module off |

They exist for one caller: **`Web -Dev -Fixture`**, which starts the agent against a temporary copy
of `Tests/fixtures/hub` for `npm run smoke` with all three set, plus the test-run marker and no
`TEAMS_WEBHOOK_*` ([the command reference](CLI.md#the-other-two-halves)), so a smoke run never
rewrites this machine's `config.local.json` and there is no restore to forget. The agent's bridge
children inherit them, so a verb the browser runs reads the same Space and flags the agent does, and
`/api/surfaces` -- the CLI resolver in a child `pwsh` -- agrees with `/api/env`. Nothing writes them:
they are a launcher's, not a setting. **`Config` reads them the way every other verb does.** The
active Space it lists and writes Space rows for is `P20_ACTIVE_SPACE` when that is set, then
`config.local.json`'s `activeSpace`, then the shipped one -- the one reader,
`Get-P20ActiveSpaceOverride` in `Scripts/Resolve-HubConfig.ps1`, that the module and the other verbs
use -- so `Config -List` shows that Space's rows, and its `activeSpace` row says `env`, as the
`promptsRoot` row does under `PROMPTS_ROOT`. The settings drawer reads `Config -List` through
`GET /api/config`, so in fixture mode it shows the fixture's Space. One consequence to know: while
`P20_ACTIVE_SPACE` is set, a Space switch still writes `activeSpace` to the file but does not take
effect in that process -- the override wins, which is what it is for. Without it, a shell that was open when another one wrote `activeSpace` (the GUI's switch, `Config -Set`) acts on the new Space from its next verb: the module compares the write times of `config.local.json` and `hub.json` before each verb and re-imports when either moved. `PROMPTS_ROOT` and `P20_ACTIVE_SPACE` are part of the same comparison, so one exported into a shell that had already loaded the toolkit (a profile that imports it at startup) is seen on the next verb exactly as a changed file is -- `Env`'s `Hub` check and its `Your hub` row then name one hub, and the verb acts on it, saying `Hub changed to <path> since this shell loaded (it was <path>); re-read.` once. All three names are in the
contract (`env.promptsRoot`, `env.activeSpace`, `env.features`): the two newer ones because both halves
type them, and `PROMPTS_ROOT` because every test runner removes it for the run by that name.

One more name is in that block and is not a setting: `P20_STANDUP_AS_OF` (`env.standupAsOf`) is the
instant `Standup` reads the clock as, and it is read only while the test-run marker
(`env.testRunMarker`) is set, so it does nothing in a shell you work in. `Tests/Test-Rituals.ps1`
sets it for the children it starts, and every test runner removes it for the run with the two
overrides above ([Testing](TESTING.md)).

## The agent's cache

The agent keeps one thing on disk that is not a setting and not the hub's: what it has already read
through the tracker and can prove has not changed, or that it holds for a stated time. These readers write
there. The Design tab's: each design or spec file's parsed row (id, title, description, its stamps, its Docs
and thread lines; never the body), and the body of a note once it has been opened -- each keyed by the file's
**blob sha**, a hash of its bytes, so nothing in it can go stale: a note that changes has a new sha and is
read again ([the design lifecycle](hub/design.md)). The Studio's Spaces card's: each GitHub Space's
ledger -- its issue counts, newest runs and repository visibility -- held for 600 seconds and keyed by the
Space's repositories and status, so a foyer opened twice in ten minutes, or after an agent restart, reads
GitHub once ([the Studio](modules/studio.md#the-routes)). And the standup's dressed sentences, keyed by a hash
of the model, the register and the facts the model was given, so a sentence is re-dressed only when its facts
change ([Team Agile](modules/solitaire-agile.md), "The agentic layer"). And the current Claude Code burn,
`burn-1/current.json`: one file, `Burn -AsJson`'s last answer with the hub it was read against and when, served
for an hour, keyed by the hub, the config files (so `Config -Set burn.weekStarts` is a miss at once) and the typed
plan readings' files (so `Burn -Reading` is too), and never past the answer's own next midnight or week start, nor
past its burndown's `renewsAt` ([usage](hub/usage.md#today-and-this-week)).
`agent/core/disk_cache.py` owns the place:

| Where | When |
| --- | --- |
| `P20_AGENT_CACHE_DIR` (`consts.json` `env.agentCacheDir`) | when it is set -- the test runners (`Tests/Test-Toolkit.ps1`, `Tests/conftest.py`) point it at a scratch folder, so no suite writes the real one |
| `%LOCALAPPDATA%\ToolKit\Cache` | Windows |
| `~/Library/Caches/ToolKit` | macOS |
| `$XDG_CACHE_HOME/toolkit`, else `~/.cache/toolkit` | elsewhere |

Never the hub -- it is your record, and it may be synced between machines -- and never the package, whose
tree `Update` refuses to move while it is dirty. Under it, `rows/<reader>.json` holds the parsed rows (the
reader's name carries a version, bumped when what it parses changes), `bodies/<sha>` the opened bodies, and
`ledger-4/<slug>.json` each GitHub Space's ledger with the time it was read (the folder's version is bumped
when the ledger's shape changes), and `standup-dress-1/<hash>.json` the dressed replies.
`rows/`, `bodies/` and `standup-dress-1/` are **capped by one rule**, applied when something is written: a record or file unseen for
30 days goes, and past 3000 records the oldest-unseen go first (`AGENT_CACHE_MAX_AGE_DAYS` and
`AGENT_CACHE_MAX_RECORDS` in `agent/core/config.py`; not settings -- nothing to configure). "Seen" is when it
was last written or served. In `rows/` a row carries a stamp in its file's `seen` map, refreshed by a warm
read at most once a day; in `bodies/` and `standup-dress-1/` it is the file's modification time, set by the
write and touched on a disk hit. `ledger-4/` is held to the Spaces instead: on a write, the file of any
Space no longer in the config is dropped. `burn-1/` is one file, replaced on every read, so it needs no cap.
A prune that cannot run leaves the cache as it was.
Delete the folder whenever you like: the next read fetches what it needs again. `Config` does not know the
variable; like the other overrides it is a launcher's, not a setting.

## Settings by workflow: the questions, and the one list behind them

Every optional surface carries a QUESTION in the person's words -- "Can it post to Teams for me?", "Where do my cards live?" -- and the
questions are one file, **`Config/settings-workflows.json`**, read by all three halves (D-W1, D-W8):

- **The CLI** reads it in `Scripts/Get-SettingsWorkflows.ps1` and puts the question on every row of the
  inventory (`Scripts/Get-OptionalSurfaces.ps1`), so `tkEnv`'s "Optional surfaces" block and
  `tkMenu -All`'s "Opt in by configuration" block print the question first (D-W10). Two of the
  inventory's rows exist for it: **Your hub** (`promptsRoot`, first -- D-W7; `on` only when someone SAID
  where the hub is) and **Spaces** (`spaces`, how many and which you are in).
- **The agent** serves `GET /api/surfaces`: the inventory with its states and the entries, read by
  running the CLI's `Get-P20SurfaceInventory` in a child PowerShell -- the state of a surface is
  computed by the CLI's resolver and by nothing else (D-W2). Cached briefly; a config write through
  `PUT /api/config` invalidates it.
- **The web** imports the same file through the `@workflows` alias and draws the settings drawer's
  first section, **How do I…** -- each question, a sentence, the CLI's state word as a chip, and the
  door -- and draws the tips at the foot of Home from the entries that carry a `tip`, while every
  surface of the entry reads `not configured` (never `off`: an answered no is respected, D-W3).

**An entry** is `{ id, question, sentence, surfaces[], door, anchor?, route?, space?, metBy?, tip? }`. `surfaces` are inventory
keys (`features.growth`, `email`, `TEAMS_WEBHOOK_*`, `tracker.github`); one question may cover two (meetings and
reminders, D-W9). **The door is one of three** (D-W4): `change` opens the drawer at `anchor` (`{slug}`
is the active Space); `walk` is a journey -- the connect wizard, below -- offered as *Set it up* when
the entry names an anchor or a route, and otherwise shown as its sentence; `sentence` is the whole
answer, for the environment variables this tool never writes.

**An entry that asks** carries `answers`, `answerKey` and `why` too -- two do today, **How do you want to
work in {space}?** ([`spaces[].howIWork`](#spaceshowiwork----how-you-work-in-this-space)) and **How many
are in my standup in {space}?** ([`spaces[].features.teamSize`](#spacesfeaturesteamsize----how-many-are-in-the-standup)). `{space}`
in a question is the Space you are in, by name ("this Space" when none is known), in the CLI's inventory
and in the drawer alike. Each answer is a `label`, the `value` it writes to `answerKey` (`{slug}` the
active Space) with `-Hub`, its `sentence`, and the trackers it is `live` on; `why` is one sentence per
tracker saying why the others are disabled. The drawer draws every answer -- one the Space cannot make is
disabled, never hidden -- checks, for How do you want to work?, the one `/env`'s `howIWork` names, and for
any other the value the active Space's own entry holds at `answerKey` (none while it is unset; that
entry's answers are live by `/env`'s `tracker`), and on a pick shows it at once with a
tiny **Saving…** spinner beside the group, the other answers locked and the group `aria-busy` while
`Config -Set` runs; a refusal puts the pick back and shows the CLI's sentence. The entry's door
still goes to its `anchor` -- for How do you want to work?, Team Agile's own switch. Only that entry's
pick of *With agents* also runs `HowWeWork`, and only it says when the answer waits on the switch.

**An entry that names a `space`** is about that one Space -- the demo Spaces, one per grain
([the add-on's demo Spaces](modules/ado.md#the-demo-spaces-one-per-grain)) -- and its tip is not
read against the inventory. A journey (an entry with a `route`) tips while that Space is declared and
still `local`, and connecting it retires the tip. So does any declared Space that is `active` on the tracker the
entry's `metBy` names (`ado` or `github`, the tracker /env derives from the Space's address): the goal is "have a
Space on that tracker", and any one meets it. `metBy` is read by the web alone; the CLI and agent pass it through
untouched. Its walk goes to that Space when it is declared and to
the one you are in when it is not, so the same question still walks your own Space on a hub without the
demos. Any other such entry tips while you are in its Space (the Demo's). A Space that **Hide Demo**
leaves out of the list is not declared, so its tip goes too. These tips come first in the rotation,
`connect-github` first of all, then `connect-azure` and the Demo's. The two connect
entries are the old single `connect` entry split by grain (D-W17). `tracker.github` is the inventory's **GitHub issues**
row: `on` once a Space whose address is GitHub is `active`, else `not configured` -- the shipped GitHub
demo has an address and is `local` until connected.

**Held both ways.** `tkTestToolkit -Environment` runs the real resolver and fails naming the key if an
inventory row has no question or an entry names a key the inventory does not have;
`web/src/shell/settingsWorkflows.test.ts` holds the web's half (every module the registry declares
has a question, and no entry names a module the web does not know); `Tests/test_surfaces.py` holds
the route and, when PowerShell is present, the same parity from the agent's side. Adding a surface to
`Get-OptionalSurfaces.ps1` without an entry turns both CLI and agent suites red.

**The journeys: `Connect <slug>`.** A row whose door is *Walk me through it* opens the
connect wizard -- `/connect/<slug>` in the web, `tkConnect <slug>` in a terminal -- four steps, each named as
whose it is (D-W13): the address is yours and we write it through `Config` (an address implies active, D-W14);
signing in is yours, said with the exact command and checked, never run; discovery is ours, and what you pick
is written as `spaces.<slug>.projects` on an Azure DevOps Space or as the repo-grained ADDRESS on a GitHub
Space -- because a Space's grain follows its tracker (D-W17): an Azure DevOps Space is an organisation with
projects inside it, a GitHub Space is one repo, and a Space with no address is your cards alone; sprint
awareness is the last step. A GitHub address names its repository by its third path part, less a trailing `.git` (a clone URL, in any case) and anything from `?` or `#` on; the CLI and the agent read it through the same rule, held by `Tests/fixtures/tracker/repo-names.json`. Step 1 is done when the Space has an address AND is connected to it: a
Space that ships with an address and stays `local` (the GitHub demo) shows the address with "local until
you connect it", and saving it -- the same `-Address`, or **Connect** on the page -- makes it active.
`Connect azure-demo -As <slug>` graduates the shipped Azure demo -- or any demo Space -- into your own Space
(D-W15): declared from its settings, its folder moved, made active. **`spaces.<slug>.projects`** is the
field discovery writes: `Name/repo; Other/repo2` or a JSON array of `{ name, repo, defaultBranch }`,
through `Config -Set ... -Hub` like every Space field.
