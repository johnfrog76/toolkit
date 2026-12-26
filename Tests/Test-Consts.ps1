<#
.SYNOPSIS
    consts.json parses on the 5.1 floor, this half reads it, and no script
    retypes a literal that lives in it.
.DESCRIPTION
    consts.json at the package root holds the literals that cross a HALF
    boundary -- the strings and patterns the CLI, the agent and the web UI must
    agree on to the character. Three suites guard it, one per side: this file,
    Tests/test_consts.py and web/src/shell/consts.test.ts. Together they are the
    parity check: each half states the value it resolved for every key, so a
    value that stops agreeing fails somewhere rather than drifting.

    The EXPECTED table below is deliberately hand-written rather than read from
    the file. A test that reads the same file it is testing asserts only that
    JSON parsing works; the point is that changing the contract makes a person
    say so out loud, in three languages.

    Run:  pwsh -File Tests/Test-Consts.ps1
    Or:   {cliPrefix}TestToolkit -Consts
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pkgRoot = Split-Path $scriptDir -Parent
$constsPath = Join-Path $pkgRoot 'consts.json'
$readerPath = Join-Path $pkgRoot 'Scripts/Get-Consts.ps1'

# ── Test harness ──────────────────────────────────────────────────────────────

$script:passed = 0
$script:failed = 0
$script:errors = @()

# Byte-level writes for a card or session the verb under test reads or has just
# written. A host cmdlet (Set-Content / Add-Content -Encoding UTF8) opens the file
# with its own encoding detection and, on Windows PowerShell 5.1, throws "Stream was
# not readable" when something still holds it; the tool itself writes cards as
# BOM-less UTF-8 (AGENTS.md, "One byte contract for a card").
function Write-FixtureText {
    param([string]$Path, [string]$Text)
    [System.IO.File]::WriteAllText($Path, $Text + [Environment]::NewLine, (New-Object System.Text.UTF8Encoding $false))
}
function Add-FixtureText {
    param([string]$Path, [string]$Text)
    [System.IO.File]::AppendAllText($Path, $Text, (New-Object System.Text.UTF8Encoding $false))
}

function Assert-True {
    param([string]$TestName, [bool]$Condition, [string]$Detail = '')
    if ($Condition) {
        $script:passed++
        Write-Host "  PASS  $TestName" -ForegroundColor Green
    }
    else {
        $script:failed++
        $msg = "  FAIL  $TestName"
        if ($Detail) { $msg += " -- $Detail" }
        $script:errors += $msg
        Write-Host $msg -ForegroundColor Red
    }
}

function Assert-Equal {
    param([string]$TestName, $Expected, $Actual)
    if ($Expected -eq $Actual) {
        $script:passed++
        Write-Host "  PASS  $TestName" -ForegroundColor Green
    }
    else {
        $script:failed++
        $msg = "  FAIL  $TestName -- expected [$Expected] got [$Actual]"
        $script:errors += $msg
        Write-Host $msg -ForegroundColor Red
    }
}

Write-Host ""
Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host "  consts.json -- the contract file" -ForegroundColor Cyan
Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

# ── The values, as this half must resolve them ────────────────────────────────
# MUST match Tests/test_consts.py's EXPECTED and web/src/shell/consts.test.ts.

$expected = [ordered]@{
    # The package's own repository: the agent's fallback for a Space that is
    # this package itself when a copy has no git origin to read.
    'repository.url'          = 'https://github.com/johnfrog76/toolkit'
    'stamps.closed'           = '**Closed:**'
    'stamps.created'          = '**Created:**'
    'stamps.billable'         = '**Billable:**'
    # Who takes a card with no issue behind it (D-AR10): Route -Assign writes it.
    'stamps.assigned'         = '**Assigned:**'
    # The meeting record an agenda line came from: NewPrompt -From writes it.
    'stamps.from'             = '**From:**'
    # A card's two planning lines, each its own: Plan -Milestone and Plan -Sprint write them.
    # The release line's older name, milestone, is read forever and edited in place.
    'stamps.release'          = '**Release:**'
    'stamps.milestone'        = '**Milestone:**'
    # An order file's line naming a GitHub milestone the release wraps.
    'stamps.githubMilestone'  = '**GitHub milestone:**'
    'stamps.maintenance'      = '**Maintenance:**'
    'stamps.sprint'           = '**Sprint:**'
    # Who did the work on a card an agent worked: its model id, beside the Assigned line.
    'stamps.agent'            = '**Agent:**'
    'stamps.started'          = '**Started:**'
    'stamps.outcome'          = '**Outcome:**'
    'stamps.review'           = '**Review:**'
    'tokens.prUrl'            = 'PR URL:'
    'tokens.prReviewHeading'  = '## PR Review Comments'
    'tokens.previousRound'    = '> Previous round:'
    # The design a card names:
    # NewPrompt -Design writes the first; the corpus wrote the second by hand.
    'tokens.design'           = '> Design:'
    'tokens.spec'             = '> Spec:'
    # The card's Tags: line: Tag writes it, the suggestion and the board's filter read it.
    'tokens.tags'             = 'Tags:'
    # Land writes the bullet, the CLI's Releases read and the agent's Backlog read it back.
    'tokens.squashPhrase'     = 'squash-merged to'
    'tokens.posted'           = 'Posted:'
    'tokens.publishedLabel'   = 'Published:'
    'regex.prUrlLine'        = '(?m)^PR URL:\s*https://'
    'regex.prReviewHeading'   = '(?m)^##\s+PR Review Comments'
    'regex.commitBullet'      = '(?m)^\s*-\s+`?([0-9a-f]{7,})`?'
    'regex.startedLine'       = '(?m)^\*\*Started:\*\*'
    'regex.reviewLine'        = '(?m)^\*\*Review:\*\*'
    'regex.sessionName'       = '^(?:([a-z0-9]+(?:-[a-z0-9]+)*)-)?([0-9]{4}-[0-9]{2}-[0-9]{2})\.md$'
    'regex.cardId'            = '(?:[0-9]+|(?=[A-Z0-9]{0,3}[0-9])(?=[A-Z0-9]{0,3}[A-Z])[ACDEFGHJKMNPQRTUVWXY234679]{4})'
    'status.backlog'          = 'Backlog'
    'status.active'           = 'Active'
    'status.inProgress'       = 'In Progress'
    'status.codeReview'       = 'Code Review'
    'status.done'             = 'Done'
    'folders.current'         = 'current'
    'folders.archive'         = 'archive'
    'folders.backlog'         = 'backlog'
    'reviews.fileName'        = 'review.md'
    'reviews.slugSetSeparator' = '+'
    # A list travels as its elements joined with a comma, so the table stays flat.
    'features.spaceScoped'      = 'sprintAwareness,trainingHoursPerQuarter,suggestions,teamSize'
    'env.activeSpace'         = 'P20_ACTIVE_SPACE'
    'env.promptsRoot'         = 'PROMPTS_ROOT'
    'env.agentCacheDir'       = 'P20_AGENT_CACHE_DIR'
    'env.testHistoryDir'      = 'P20_TEST_HISTORY_DIR'
    'env.features'            = 'P20_FEATURES'
    'env.agentPort'           = 'P20_AGENT_PORT'
    'env.teamsWebhookPrefix'  = 'TEAMS_WEBHOOK_'
    'env.testRunMarker'       = 'P20_TEST_RUN'
    'env.standupAsOf'         = 'P20_STANDUP_AS_OF'
    'agent.bindHost'          = '127.0.0.1'
    'agent.apiPrefix'         = '/api'
    'agent.responseHeaders'   = 'Content-Security-Policy=default-src ''self''; script-src ''self''; style-src ''self'' ''unsafe-inline''; img-src ''self'' data: blob: https:; media-src ''self'' blob:; frame-src ''self''; frame-ancestors ''none''; object-src ''none''; base-uri ''none'',X-Frame-Options=DENY,X-Content-Type-Options=nosniff,Referrer-Policy=no-referrer'
    'agent.framablePrefix'    = '/lounge/'
    'agent.framableHeaders'   = 'Content-Security-Policy=default-src ''self''; script-src ''self''; style-src ''self'' ''unsafe-inline''; img-src ''self'' data: blob: https:; media-src ''self'' blob:; frame-src ''self''; frame-ancestors ''self''; object-src ''none''; base-uri ''none'',X-Frame-Options=SAMEORIGIN'
    'stamps.sent'             = 'Sent to'
    'stamps.due'              = '**Due:**'
    'stamps.source'           = '**Source:**'
    'stamps.ref'              = '**Ref:**'
    # A card's pictures: the two
    # footer lines Cover writes and both readers parse, the Space's folder they
    # point into, and what Cover accepts. A list travels comma-joined.
    'stamps.cover'            = '**Cover:**'
    'stamps.before'           = '**Before:**'
    'folders.assets'          = 'assets'
    # A release's order: one file per release, beside the card folders; milestones is its older name, read forever.
    'folders.releases'        = 'releases'
    'folders.milestones'      = 'milestones'
    'assets.coverExtensions'  = 'png,jpg,jpeg,webp,gif'
    'assets.coverMaxBytes'    = '5242880'
    'regex.dueLine'           = '(?m)^\*\*Due:\*\*[ \t]*([0-9]{4}-[0-9]{2}-[0-9]{2})(?:T([0-9]{2}:[0-9]{2})(?::([0-9]{2}))?(Z|[+-][0-9]{2}:[0-9]{2})?)?'
    # A card's Tags: line splits on a comma or an Azure DevOps semicolon.
    'regex.tagSeparator'      = '[,;]'
    # The shapes of an Azure DevOps git remote and of its address (the checkout resolver, both halves).
    'regex.adoOriginHttps'         = '^https://(?:[^/@\s]+@)?dev\.azure\.com/([^/\s]+)/([^/\s]+)/_git/([^/\s?#]+?)(?:\.git)?/?$'
    'regex.adoOriginVisualStudio'  = '^https://(?:[^/@\s]+@)?([^/.@\s]+)\.visualstudio\.com/(?:DefaultCollection/)?([^/\s]+)/_git/([^/\s?#]+?)(?:\.git)?/?$'
    'regex.adoOriginSsh'           = '^(?:ssh://(?:[^/@\s]+@)?(?:ssh\.dev\.azure\.com|vs-ssh\.visualstudio\.com)(?::[0-9]+)?/|(?:ssh://)?[^/@\s]+@(?:ssh\.dev\.azure\.com|vs-ssh\.visualstudio\.com):)v3/([^/\s]+)/([^/\s]+)/([^/\s]+?)(?:\.git)?/?$'
    'regex.adoOrgDev'              = '^https?://(?:[^/@\s]+@)?dev\.azure\.com/([^/\s]+)'
    'regex.adoOrgVisualStudio'     = '^https?://(?:[^/@\s]+@)?([^/.@\s]+)\.visualstudio\.com(?:[/:]|$)'
    # A commit's Co-Authored-By trailer, the key in any case: group 1 the name (Get-P20CommitCoAuthors).
    'regex.coAuthorTrailer'        = '(?mi)^[ \t]*Co-Authored-By:[ \t]*([^<\r\n]*?)[ \t]*<[^>\r\n]*>'
    # Land's last line: what became of its issue step, read by the web UI's result line.
    'regex.landClose'              = '(?m)^\[RESULT\] close=(closed|skipped)(?: reason=([^\r\n]*))?\r?$'
    # A card's Assigned value that ends in a seat (Route -Seat): group 1 who, group 2 the seat.
    'regex.assignedSeat'           = '^(.*?)[ \t]*\(seat[ \t]+([^()\r\n]+?)[ \t]*\)$'
    # A release tag (Releases, and the Backlog's group line): [v]<major>.<minor>.<patch> alone.
    'regex.releaseTag'             = '^v?(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
    'reminders.buckets'       = 'overdue,today,upcoming'
    'reminders.snooze'        = '1h,tomorrow,nextweek'
    # A Teams recipient's type: gate 2 checks the first list; the schema offers both.
    'communication.webhookRecipientTypes'  = 'channel,chat'
    'communication.deferredRecipientTypes' = 'person'
    # The three halves a test run covers: Test and the CLI runner write
    # them into the machine's test summary; the agent serves them.
    'tests.halves'            = 'agent,cli,web'
    'tests.legacyHalf'        = 'cli'
    # Where a machine keeps its test history: one folder per machine, outside
    # every checkout (Scripts/Get-TestHistoryDir.ps1; agent/core/log.py).
    'tests.summaryFile'       = 'test-summary.{machine}.json'
    'tests.resultsFile'       = 'test-results.{machine}.log'
    'tests.historyBase'       = 'windows=LOCALAPPDATA,linux=XDG_STATE_HOME'
    'tests.historyFallback'   = 'windows=AppData/Local,macos=Library/Application Support,linux=.local/state'
    'tests.historyPath'       = 'windows=ToolKit/TestHistory,macos=ToolKit/TestHistory,linux=toolkit/test-history'
    # The Docs tab's two roots: the agent's path rule and the web's link
    # resolver read them; the CLI states them so the contract is three-sided.
    'docs.readme'             = 'README.md'
    'docs.root'               = 'docs'
    'docs.segment'            = '^[A-Za-z0-9_][A-Za-z0-9._-]*$'
    # The public landing page's deployed address (GitHub Pages) -- a different
    # thing with a similar name: not a Docs-tab file. The app's Home foot reads it.
    'docs.landingUrl'         = 'https://johnfrog76.github.io/toolkit/'
    # A shipped Space's old slug -> its new one. A map travels as its
    # old=new pairs joined with a comma, so the table stays flat.
    'spaces.renamed'          = 'test=azure-demo'
    # The shipped Azure demo Space's slug: the web offers the Prompt Poet deck on it.
    'spaces.azureDemo'        = 'azure-demo'
    # Whether a GitHub Space's repository is public: the three words the
    # agent serves and Env, SwitchSpace Status and the writing verbs print, and
    # the one line a write to a public repository carries.
    'visibility.public'       = 'public'
    'visibility.private'      = 'private'
    'visibility.unknown'      = 'unknown'
    'visibility.publicLine'   = 'This repository is public'
    # The Studio's design notes (S2b): NewDesign names its files by noteName and
    # Promote writes threadLine; the agent reads both, the web opens noteName.
    'studio.noteName'         = '^[A-Za-z0-9][A-Za-z0-9._-]*\.md$'
    'studio.threadLine'       = '> GitHub:'
    'studio.promoteLabel'     = 'design'
    # The Studio's Prompts card: the agent's read the web asks.
    'studio.promptsRoute'     = '/api/studio/prompts'
    # The Spaces card's one read of every GitHub Space's ledger.
    'studio.ledgerRoute'      = '/api/studio/ledger'
    'studio.threadRegex'      = '(?m)^>\s*GitHub:\s*(https://github\.com/([^/\s]+)/([^/\s]+)/issues/([0-9]{1,9}))\s*$'
    # The design lifecycle's identity (L1): the frontmatter key, the id's shape and
    # the state and outcome words. NewDesign and StampDesign write them; lists
    # travel comma-joined.
    'design.idKey'            = 'id'
    'design.idRegex'          = '^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
    'design.states'           = 'Design,Spec,Complete,Archived'
    'design.outcomes'         = 'shipped,dropped'
    'design.docsLine'         = '> Docs:'
    'design.docsRegex'        = '(?m)^>[ \t]*Docs:[ \t]*(\S[^\r\n]*?)[ \t]*\r?$'
    'design.cardLineRegex'    = '(?m)^>[ \t]*(Design|Spec):[ \t]*(?:\[([^\]\r\n]*)\]\(([^)\r\n]*)\))?[ \t]*([^\r\n]*?)[ \t]*\r?$'
    # Solitaire Agile's Ritual Engine: the standup the CLI's Standup and
    # the agent's GET /api/ritual/standup both render, word for word. text is a
    # map and travels as its key=value pairs joined with a comma, so the table
    # stays flat; Tests/fixtures/rituals/ holds the goldens the words make.
    'rituals.route'             = '/api/ritual/standup'
    'rituals.triageRoute'       = '/api/ritual/triage'
    'rituals.milestonesRoute'   = '/api/ritual/milestones'
    'rituals.releasesRoute'     = '/api/ritual/releases'
    'rituals.orgRoute'          = '/api/ritual/org'
    'rituals.orgPresetsRoute'   = '/api/ritual/org/presets'
    'rituals.assignMe'          = 'me'
    'rituals.ceremoniesFile'    = 'Config/ceremonies.json'
    'rituals.vocabularyFile'    = 'Config/standup-vocabulary.json'
    'rituals.workerLabelPrefix' = 'Routed to'
    'rituals.walkLabel'         = 'verify-close'
    'rituals.labelWidth'        = '9'
    # The reminder to attend: an Organize reminder with this source and
    # title, its cadence written in these day names; the routes are the agent's.
    'rituals.attendRoute'       = '/api/ritual/standup/attend'
    'rituals.remindRoute'       = '/api/ritual/standup/remind'
    'rituals.remindSource'      = 'standup'
    'rituals.remindTitle'       = 'Standup'
    'rituals.remindDays'        = 'Mon-Fri'
    'rituals.weekdays'          = 'Mon,Tue,Wed,Thu,Fri,Sat,Sun'
    # The work grain (D-TA20): the three grains, the counts as the voice
    # says them, and the four patterns the grouping reads.
    'rituals.grains'             = 'detail,work,brief'
    'rituals.numberWords'        = 'zero,one,two,three,four,five,six,seven,eight,nine,ten,eleven,twelve'
    'rituals.workHeadRegex'      = '^(?:[A-Za-z]+:\s+)?(.+?)(?:\s+--\s+|:\s+|$)'
    'rituals.workThreadRegex'    = '(?m)^>\s*GitHub:\s*<?(?:https://github\.com/[^/\s>]+/[^/\s>]+/issues/|#)([0-9]{1,9})(?![0-9])'
    'rituals.workDesignRegex'    = 'design/([A-Za-z0-9][A-Za-z0-9_-]*)\.md'
    'rituals.workSmallWordRegex' = '^[a-z]{1,3}$'
    # The also-ons fold (D-SA9): the most groups a folded sentence names.
    'rituals.proseFoldNames'     = '4'
    # The dress (D-SA11): the guard's checks, in the order they run, and
    # the four patterns it reads a model's sentence with.
    'rituals.dressGuards'        = 'empty,ref-added,ref-dropped,number,count-dropped,kind,name-dropped,name'
    'rituals.dressRefRegex'      = '#[0-9]+|(?<![\w#])(?=[A-Z0-9]{0,3}[0-9])(?=[A-Z0-9]{0,3}[A-Z])[ACDEFGHJKMNPQRTUVWXY234679]{4}(?!\w)'
    'rituals.dressNumberRegex'   = '(?<![\w#])[0-9]+(?!\w)'
    'rituals.dressNameRegex'     = '(?<![\w''-])[A-Z][A-Za-z0-9''-]*'
    'rituals.dressPronounRegex'  = '^I(?:''[a-z]+)?$'
    # What moved: a slot item's motion, and the hash its card's bullet threads.
    'rituals.motions'            = 'closed,started,inProgress'
    # A release title's state (Get-P20ReleaseStates, release_states).
    'rituals.releaseStates'      = 'inProgress,planned,shipped'
    # The mark on a card a tag was cut without (Releases' carriedLine, the Backlog's row).
    'rituals.releaseCarried'     = 'Carried from {tag}'
    # A card's state once a release tag holds its commits: it names no plan.
    'rituals.releaseCardShipped' = 'shipped'
    # What a release read says when a range or a hash read failed (Releases, Backlog, the agent's releases_reason).
    'rituals.releaseWalkFailed'  = 'The commits of {tags} could not be read, so a card that shipped there is not recognised; those releases are read by their tag names alone.'
    'rituals.releaseHashesUnread' = 'The clone could not be asked about some cards'' commits, so those cards are not recognised as shipped.'
    'rituals.suggestShapes'      = 'start,delegate,route,place'
    'rituals.suggestOwnerSeat'   = 'fable'
    'rituals.cornerShapes'       = 'oneLeft,manyLeft,reached,nothingInReach'
    # The standup room's sizes, the chair included, and what unset reads as.
    'rituals.teamSizes'          = '3,6,9'
    'rituals.teamSizeDefault'    = '9'
    # The standup's room: the nine windows in grid order (a cast id and its plate),
    # the chair's, the windows three labels keep, and the engineer's. A nested
    # object travels as PowerShell writes it.
    'rituals.room'               = 'windows=@{id=dev-hero; plate=DEV-HERO} @{id=ops-dev; plate=OPS-DEV} @{id=minimalist; plate=MINIMALIST} @{id=new-hire; plate=NEW HIRE} @{id=vibemancer; plate=AI VIBEMANCER} @{id=ultrawide; plate=ULTRAWIDE OVERLORD} @{id=qa; plate=QA ALCHEMIST} @{id=pm; plate=PM (TREADMILL)} @{id=designer; plate=DESIGNER},chair=pm,kept=@{fable=dev-hero; opus=vibemancer; sonnet=minimalist},engineer=dev-hero'
    'rituals.suggestExclusions'  = 'notBillable,waiting,inFlight,theirs,dismissed'
    # StartWork's hand-off block (D-AR5): the head line and the three section
    # headings the CLI types and the web's copy box finds; Tests/fixtures/start-work/
    # holds the block they make.
    'startWork.launchEnvFlag'   = 'startWorkLaunch'
    'startWork.howWeWorkNote'   = 'agentic/how-we-work.md'
    'startWork.howWeWorkLine'   = 'How we work here: {path}'
    # The gh read limits both halves share: Standup, Triage and Route, and the agent's two ritual routes.
    'ghReads.openIssues'        = '500'
    'ghReads.allIssues'         = '500'
    'ghReads.labels'            = '500'
    'ghReads.repoMissing'       = 'could not resolve to a repository,not found (http 404),http 404'
    # Claude Code usage: /env's flag (and the inventory row's key), and the burn route.
    'usage.envFlag'             = 'claudeUsage'
    # The bridge's refusal contract: Invoke-CommandScript.ps1 and bridge.ps1 read the id, bridge.ps1 and the agent the exit code.
    'bridge.refusalErrorId'     = 'P20StatedRefusal'
    'bridge.refusalExitCode'    = '3'
    # The Azure DevOps sign-in: the one command the hints say, and /env's field for the strip.
    'signIn.azCommand'          = 'az login --allow-no-subscriptions'
    'signIn.envField'           = 'azSignIn'
    # A refused sign-in, as the probe's words say it: Env's tracker row and the agent's /env read one rule.
    'signIn.refusalCodeRegex'   = '\b(TF400813|AADSTS[0-9]+)\b'
    'signIn.refusalStatusRegex' = '(?:\bHTTP(?:/[0-9.]+)?:? |\bHTTP Error |\b[Ss]tatus(?: [Cc]ode)?:? ''?|\()401\b|\b401 (?:[Ss]tatus|Unauthorized|\(Unauthorized\)|Client Error)|\b[Ss]tatus code ''?Unauthorized\b'
    'signIn.refusalStatusLabel' = 'HTTP 401'
    # The one sign-in page rule, the probe's and the REST path's, applied ignoring case.
    'signIn.refusalPageRegex'   = '<title>\s*sign in|<!doctype\s+html|^\s*<html'
    'signIn.refusalPageLabel'   = 'the sign-in page'
    'signIn.refusalDoc'         = 'docs/modules/ado.md, "Signing in with a personal Microsoft account"'
    'signIn.refusalNextStep'    = 'sign in again ({azCommand}), check spaces.{slug}.tenant, or az devops login with a personal access token -- {doc}'
    'signIn.refusalDetail'      = 'refused the sign-in ({org}, {code}) -- {nextStep}'
    # The tracker row when the org answered and when it did not: Env's ADO and GitHub rows and the agent's /env.
    'signIn.connectedDetail'    = 'connected ({org})'
    'signIn.unreachableDetail'  = 'unreachable ({org})'
    # The Tier line, and its reason for a refused sign-in: Env's Tier line and the agent's /env tierLabel say one sentence.
    'signIn.refusalTierWhy'     = '{space} is active but Azure DevOps refused the sign-in ({code})'
    'signIn.tierTwoLabel'       = 'Working from your cards (Tier 2) -- {why}'
    'usage.burnRoute'           = '/api/usage/burn'
    # The statuses a reply may set, per tracker: ReplyPR's GitHub refusal and the PR Comments status box read them.
    'replyStatuses.ado'         = 'fixed,active,pending,byDesign,wontFix,closed'
    'replyStatuses.github'      = 'fixed,closed,active'
    # The role words on a pull request in GET /api/prs: accounting.py writes them, the My Pull Requests code reads them.
    'prRoles.author'            = 'Author'
    'prRoles.reviewer'          = 'Reviewer'
    'usage.readingsFolder'      = 'readings'
    # The endings of a backup copy of a card file, never a card: Test-P20BackupFileName reads them.
    'cardFiles.backupSuffixes'  = '~,.orig,.bak,.rej,.swp,.tmp'
    # The card kinds, the primary one and the note endings that are never a card: Test-P20CardFileName reads them.
    'cardFiles.kinds'           = '.prompt.md,.md'
    'cardFiles.primaryKind'     = '.prompt.md'
    'cardFiles.notSuffixes'     = '.notes.md'
    # The words a cost line puts before the models it leaves out: Write-BurnLog.ps1 and the burn tile read them.
    'usage.unpricedPhrase'      = 'not counting'
    # The org chart's hub file: Read-OrgChart.ps1 reads (Get-P20Consts).org.file.
    'org.file'                  = 'org.json'
    # The role prompts' folder inside an agentic folder: Read-OrgChart.ps1 reads (Get-P20Consts).org.rolesFolder.
    'org.rolesFolder'           = 'org'
    # Where the package keeps the org presets: Set-Staff.ps1 reads (Get-P20Consts).org.presetsFolder.
    'org.presetsFolder'         = 'samples/org-presets'
    # The Org tab's "Use this org" steps and Staff -Preset's VP defaults: Set-Staff.ps1 reads (Get-P20Consts).org.steps.
    'org.steps'                 = 'owner=You,vpEngineering=opus,vpProduct=fable,families=opus fable sonnet,recommended=opus fable'
    # The role files asked about by name, every other role's default family, and -IfMatch's refusal: Set-Staff.ps1 reads (Get-P20Consts).org.roles, .roleDefaults and .changedSince.
    'org.roles'                 = 'vpEngineering=vp-of-engineering.prompt.md,vpProduct=vp-of-product.prompt.md,teamLead=team-lead.prompt.md'
    'org.changedSince'          = 'changed since you read it'
    'org.roleDefaults'          = 'team-lead.prompt.md=opus,intern.prompt.md=haiku,butler.prompt.md=haiku'
    # The portrait ids a seat may carry: Set-Staff.ps1 and Read-OrgChart.ps1 read (Get-P20Consts).org.portraits.
    'org.portraits'             = 'minimalist,pm,dev-hero,designer,ultrawide,ops-dev,new-hire,vibemancer,qa'
    # The candidate characters, offered after every person while listed (may be emptied).
    'org.portraitCandidates'    = 'robot,alien,kubernetes-wizard'
    # The executive seats and the face each draws with no portrait: Read-OrgChart.ps1 reads (Get-P20Consts).org.executivePortraits.
    'org.executivePortraits'    = 'root=owner,vpEngineering=ultrawide,vpProduct=designer'
    # The one rule naming the seats that take a portrait (all, root, or a key of org.roles): Set-Staff.ps1 and Read-OrgChart.ps1 read it. Today it is every seat.
    'org.portraitSeats'         = 'all'
    # The model map a card's Agent id is looked up in: Get-P20ModelInfo reads (Get-P20Consts).models.file.
    'models.file'               = 'Config/models.json'
    # The order a card's agent is worked out in: Resolve-P20CardAgent reads (Get-P20Consts).models.agentSources.
    'models.agentSources'       = 'line,assigned,trailer,none'
    # The ids no model produced: Get-P20ModelObject and the usage reader read (Get-P20Consts).models.notModels.
    'models.notModels'          = '<synthetic>'
    # Daily's window: the billing script, Daily and GET /api/billing refuse a
    # window in these words (Scripts/Resolve-BillingWindow.ps1 is the rule).
    'billing.text'              = 'halfWindow=-Since and -Until go together: pass both (YYYY-MM-DD), or neither for this week.,notADay={name} ''{value}'' is not a day: yyyy-MM-dd.,backwards=-Since {since} is after -Until {until}.'
    'startWork.text'            = 'head=# Start work: {kind} {id} -- {title},howWeWork=## How we work in {space} ({source}),work=## The work: {kind} {id} ({source}),prompt=## The prompt ({source})'
    'rituals.text'              = 'title=Standup -- {date},dateFormat=dddd d MMMM yyyy,queueHeading=Waiting on you,queueEmpty=Nothing is waiting on you.,walk=Walk,tracker=Tracker,yesterday=Yesterday,today=Today,blockers=Blockers,mug=Status,yesterdayEmpty=nothing closed,todayEmpty=nothing in flight,blockersEmpty=no blockers,blockerSuffix= (verify-close),noWorkers=No worker labels in this Space.,adoTracker=Azure DevOps is the human team''s board, and its standup is the one the team holds; Team Agile reads a GitHub Space''s issues and cards, or a local Space''s cards.,trackerNotGitHub=This Space''s tracker is not GitHub -- {ritual} reads a GitHub Space''s issues.,trackerNotAsked=This Space is {status}, so its tracker is not asked.,trackerTier=The tracker is not reachable from here (tier {tier}).,trackerNoRepo=This GitHub Space names no repository -- give its address a repository, or add one to its projects.,trackerManyRepos=Issue numbers are per-repository, and this board has {n}: {repos}.,trackerGhMissing=gh is not installed, so the tracker was not asked.,trackerGhNoAnswer=gh did not answer for {repo}: {error},trackerGhSilent=gh did not answer for {repo},trackerRepoUnreadable=gh cannot read {repo} -- it does not exist yet, or it is private to an account this gh login is not,trackerNotJson=gh answered for {repo} with something that is not JSON,trackerReadFailed=The tracker read failed: {error},check=Check,checkCardArchived={item} -- the card is archived, but the issue is still open.,checkIssueClosed={item} -- the issue is closed, but the card is not archived.,briefWalkOne=walk,briefWalkMany=walks,briefDecideOne=decision,briefDecideMany=decisions,briefLookOne=look,briefLookMany=looks,briefAllPc=all on the PC,briefWhoPc=the PC,briefWhoYou=you,briefClosed={n} closed yesterday,briefClosedNone=nothing yesterday,briefOpen={n} open,briefOpenNone=nothing open,briefInFlight=none in flight,briefBlocker={n} blocker,briefBlockers={n} blockers,briefWorkerNone=nothing today,briefInFlightUnknown=In flight is not yet known: every routed issue reads as open.,briefNext=Next: the {kind} -- {n} on {who}.,briefNextNone=Next: nothing is waiting on you.,suggestNext=Next: {sentence} ({command}),suggestStart={ref} is {why} -- start it?,suggestDelegate={ref} is {size}-sized and well defined -- send it to the crew?,suggestRoute={ref} is {why}{nobody} -- route it?,suggestNobody= and nobody has it,suggestPlace={ref} is {size}-sized but has no milestone -- place it?,suggestPlaceCard={ref} is {size}-sized but has no release -- place it?,suggestWhyLast=the last open {noun} in milestone {milestone},suggestWhyLastRelease=the last open {noun} in release {milestone},suggestWhyMilestone=the oldest open {kind} in milestone {milestone},suggestWhyRelease=the oldest open {kind} in release {milestone},suggestWhyOldest=the oldest open {kind},suggestNounCard=card,suggestNounIssue=issue,suggestCommandStart=StartWork {arg},suggestCommandLaunch=StartWork {arg} -Launch,suggestCommandRoute=Route {arg} -Assign <me|size>,suggestCommandPlace=Route {arg} -Milestone <title>,suggestCommandPlaceCard=Plan {arg} -Milestone <title>,cornerOneLeft=one more {noun} {ref} to get milestone {milestone} - start it now,cornerOneLeftRelease=one more {noun} {ref} to get release {milestone} - start it now,cornerManyLeft={n} more {noun} to get milestone {milestone} - start {ref} now,cornerManyLeftRelease={n} more {noun} to get release {milestone} - start {ref} now,cornerReached=milestone {milestone} reached,cornerReachedRelease=release {milestone} reached,cornerNothingInReach=no milestone or release in reach - place an issue with Route or a card with Plan,cornerNounCards=cards,cornerNounIssues=issues,cornerNounItems=items,cornerChevron=>,cornerBrief=Corner: {line},cornerBriefCommand=Corner: {line} {chevron} ({command}),workYesterday={name}, {n} closed,workToday={name}, {n},workBlockers={name}, {n} to walk,workWalk={name}, {n} to walk,workGroup={name}, {n},proseSentence={lead} {body}.,proseYesterday=Yesterday I closed,proseYesterdayAlso=I also closed,proseToday=Today I''m on,proseTodayAlso=I''m also on,proseBlockers=Blocked on,proseBlockersAlso=Also blocked on,proseBlockersNone=No blockers.,proseYesterdayNone=Yesterday I picked up where I left off.,proseYesterdayWorked=Yesterday I worked on {refs}.,proseYesterdayWorkedMany=Yesterday I worked on {n} items.,proseTodayNone=Today I''ll pick up the next item from the board.,turnOpen=Good morning.,turnClose=That''s it for me.,chairYesterday=Yesterday I walked {refs}.,chairYesterdayMany=Yesterday I did {n} walks.,chairToday=Today I''ll {body}.,chairTodayNone=Today I''ll keep the board moving.,chairWalk=walk {refs},chairWalkMany=do {n} walks,chairDecide=decide {refs},chairDecideMany=make {n} decisions,chairLook=look at {refs},chairLookMany=look at {n} items,chairClauseSeparator=, ,chairClauseLast=, and ,proseWalk=Waiting on you to walk,proseWalkAlso=Also to walk,proseDecide=Waiting on you to decide,proseDecideAlso=Also to decide,proseLook=Waiting on you to look at,proseLookAlso=Also to look at,proseOne={n} in {name}: {item},proseTodayOne={name}: {item},proseMany={n} in {name} ({refs}),proseBare={item},proseItem={ref}, {clause},proseRefSeparator=, ,proseTodayFold={n} more: {names},proseTodayFoldCount={n} more designs,proseNameSeparator=, ,proseNameLast= and ,itemMotion={ref} ({motion}) {title},motionStarted=started,commitOne={n} commit,commitMany={n} commits,countsTotal=Since {date}: {counts}.,countsNone=nothing moved,countsSeparator=, ,countsClosed={n} closed,countsStarted={n} started,countsInProgress={n} in progress,countsUndated=({n} undated)'
}

Write-Host "-- It parses, on the 5.1 floor ------------------------" -ForegroundColor Cyan

Assert-True "consts.json is at the package root" (Test-Path $constsPath)
Assert-True "Scripts/Get-Consts.ps1 is beside it" (Test-Path $readerPath)

# ConvertFrom-Json WITHOUT -AsHashtable: Windows PowerShell 5.1 has no such
# switch, and this file must be readable there.
$raw = Get-Content -Path $constsPath -Raw -Encoding UTF8 | ConvertFrom-Json
Assert-True "it parses with plain ConvertFrom-Json" ($null -ne $raw)

. $readerPath
$c = Get-P20Consts
Assert-True "the reader returns the same tree" ($c.stamps.closed -eq $raw.stamps.closed)
Assert-True "a second call is the cached object" ([object]::ReferenceEquals($c, (Get-P20Consts)))

Write-Host ""
Write-Host "-- Every key resolves to the agreed value -------------" -ForegroundColor Cyan

foreach ($entry in $expected.GetEnumerator()) {
    $parts = $entry.Key.Split('.')
    $actual = $c.($parts[0]).($parts[1])
    if ($actual -is [array]) { $actual = ($actual -join ',') }
    elseif ($actual -is [System.Management.Automation.PSCustomObject]) {
        # A value that is itself a list of objects (rituals.room.windows) is written
        # object by object, the way PowerShell writes one: @{id=...; plate=...}.
        $actual = (@($actual.PSObject.Properties | ForEach-Object {
                    $value = $_.Value
                    if ($value -is [array]) {
                        $value = (@($value | ForEach-Object {
                                    if ($_ -is [System.Management.Automation.PSCustomObject]) { '@{' + ((@($_.PSObject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" })) -join '; ') + '}' }
                                    else { [string]$_ }
                                }) -join ' ')
                    }
                    "$($_.Name)=$value"
                }) -join ',')
    }
    Assert-Equal $entry.Key $entry.Value $actual
}

# The refused sign-in's next step names the command through {azCommand}: the
# command is typed once, in signIn.azCommand, and never retyped in a sentence.
Assert-True "signIn.refusalNextStep names the sign-in command through {azCommand}" ([string]$c.signIn.refusalNextStep).Contains('{azCommand}')
Assert-True "signIn.refusalNextStep does not retype az login" (-not ([string]$c.signIn.refusalNextStep).Contains('az login'))
. (Join-Path $pkgRoot 'Scripts/Get-AdoToken.ps1')
$filled = Get-P20AdoRefusalNextStep -Slug 'x'
Assert-True "the CLI's next step fills {azCommand} with signIn.azCommand" ($filled.StartsWith("sign in again ($($c.signIn.azCommand)), check spaces.x.tenant") -and -not $filled.Contains('{')) $filled

# The org-scoped flags: the module's state and the standalone reader's default
# both come from the file, not from a copy.
Assert-True "features.spaceScoped is a list" ($c.features.spaceScoped -is [array])
. (Join-Path $pkgRoot 'Scripts/Resolve-HubConfig.ps1')
$hubDir = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-consts-hub-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
New-Item -ItemType Directory -Path $hubDir -Force | Out-Null
try {
    Set-Content (Join-Path $hubDir 'hub.json') '{"orgs":[{"slug":"x","promptsFolder":"x","features":{"sprintAwareness":true,"growth":true}}]}'
    $manifest = Read-P20HubManifest -Root $hubDir -WarningAction SilentlyContinue
    $kept = @($manifest.Spaces[0].features.PSObject.Properties.Name)
    Assert-Equal "Read-P20HubManifest keeps exactly the contract's org-scoped flags by default" 'sprintAwareness' ($kept -join ',')
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally { Remove-Item $hubDir -Recurse -Force -ErrorAction SilentlyContinue }

# A key added to the file without a line above is a key nobody agreed to.
$found = @()
# A top-level key that is a value rather than a group: `version`, and nothing else.
$scalars = @()
foreach ($group in $c.PSObject.Properties) {
    if ($group.Name -eq '_README') { continue }
    if ($group.Value -isnot [System.Management.Automation.PSCustomObject]) {
        $scalars += $group.Name
        continue
    }
    foreach ($key in $group.Value.PSObject.Properties) {
        if ($key.Name -eq '_') { continue }
        $found += "$($group.Name).$($key.Name)"
    }
}
$missing = @($found | Where-Object { -not $expected.Contains($_) })
Assert-True "no key in consts.json is unaccounted for here" ($missing.Count -eq 0) ($missing -join ', ')
Assert-Equal "and none is listed that the file does not have" 0 (@($expected.Keys | Where-Object { $found -notcontains $_ }).Count)
Assert-Equal "the one top-level value is the version" 'version' ($scalars -join ',')

Write-Host ""
Write-Host "-- One version, and the two files that carry a copy ---" -ForegroundColor Cyan

# The product's version is typed once, here. The module manifest and the web
# package must carry their own literal (a data file and a package file cannot
# read another file), so each is held to the contract by name: a partial bump
# fails here, naming the file that was left behind.
# MUST match Tests/test_consts.py's and web/src/shell/consts.test.ts's.
$expectedVersion = '1.11.0'
Assert-Equal 'version' $expectedVersion ([string]$c.version)
Assert-True 'the version is three dotted numbers' ([string]$c.version -match '^\d+\.\d+\.\d+$') "got '$($c.version)'"

# A shared pattern reads digits as [0-9]: \d and \D read every script's digits in .NET and
# Python and only ASCII in JavaScript, so the halves would disagree.
$patternKeys = New-Object System.Collections.Generic.List[object]
$walkPatterns = {
    param($Node, [string]$Trail)
    if ($Node -is [string]) {
        $leaf = ($Trail -split '\.')[-1]
        if ($Trail.StartsWith('regex.') -or $leaf.EndsWith('Regex')) { $patternKeys.Add(@($Trail, $Node)) }
    }
    elseif ($Node -is [System.Management.Automation.PSCustomObject]) {
        foreach ($p in $Node.PSObject.Properties) {
            if ($p.Name -eq '_') { continue }
            & $walkPatterns $p.Value $(if ($Trail) { "$Trail.$($p.Name)" } else { $p.Name })
        }
    }
    elseif ($Node -is [System.Collections.IEnumerable]) {
        foreach ($item in $Node) { & $walkPatterns $item $Trail }
    }
}
& $walkPatterns $c ''
foreach ($pk in $patternKeys) {
    Assert-True "$($pk[0]) reads digits as [0-9], not \d or \D" ($pk[1] -cnotmatch '\\[dD]') "got '$($pk[1])'"
}
Assert-True 'the pattern walk found the shared patterns' ($patternKeys.Count -ge 20) "found $($patternKeys.Count)"

$manifestFile = Join-Path $pkgRoot 'Prompt20Toolkit/Prompt20Toolkit.psd1'
$manifestVersion = [string](Import-PowerShellDataFile -Path $manifestFile).ModuleVersion
Assert-True 'Prompt20Toolkit/Prompt20Toolkit.psd1 ModuleVersion is consts.json version' `
    ($manifestVersion -eq [string]$c.version) "Prompt20Toolkit/Prompt20Toolkit.psd1 says '$manifestVersion', consts.json says '$($c.version)'"

$packageFile = Join-Path $pkgRoot 'web/package.json'
$packageVersion = [string]((Get-Content -Path $packageFile -Raw -Encoding UTF8 | ConvertFrom-Json).version)
Assert-True 'web/package.json version is consts.json version' `
    ($packageVersion -eq [string]$c.version) "web/package.json says '$packageVersion', consts.json says '$($c.version)'"

# The manifest's generator writes the version FROM the contract: a literal in it
# would be a fourth copy, and the next regeneration would undo a bump.
$generatorText = Get-Content -Path (Join-Path $pkgRoot 'Prompt20Toolkit/Update-ToolkitManifest.ps1') -Raw -Encoding UTF8
Assert-True 'Update-ToolkitManifest.ps1 types no version of its own' `
    ($generatorText -notmatch "ModuleVersion\s*=\s*'\d") 'the generator carries a version literal; it must write consts.json version'

Write-Host ""
Write-Host "-- The patterns work in .NET too ----------------------" -ForegroundColor Cyan

# They travel as strings and each half compiles its own; these are .NET's.
Assert-True "prUrlLine matches a card with a PR" ("# Card`nPR URL: https://dev.azure.com/x" -match $c.regex.prUrlLine)
Assert-True "prUrlLine does not match a non-URL" (-not ("# Card`nPR URL: not-a-url" -match $c.regex.prUrlLine))
Assert-True "commitBullet matches a real bullet" ("Commits:`n- 80e2168 add grid" -match $c.regex.commitBullet)
Assert-True "commitBullet does not match the placeholder" (-not ("Commits:`n- (pending)" -match $c.regex.commitBullet))
$bulletHashes = @([regex]::Matches("- 80e2168 a`n- ``abcdef1234`` b`n- (pending)", $c.regex.commitBullet) | ForEach-Object { $_.Groups[1].Value })
Assert-Equal "commitBullet captures the hash in group 1" '80e2168,abcdef1234' ($bulletHashes -join ',')
$trailerNames = @([regex]::Matches("Fix`n`nCo-Authored-By: Claude Opus 5.5 <a@b>`r`nco-authored-by:  A Person  <p@q>`nCo-Authored-By: no email", $c.regex.coAuthorTrailer) | ForEach-Object { $_.Groups[1].Value.Trim() })
Assert-Equal "coAuthorTrailer reads the name in any case of the key, and needs the email" 'Claude Opus 5.5|A Person' ($trailerNames -join '|')
$seatParts = [regex]::Match('opus (seat team-lead.alpha)', $c.regex.assignedSeat)
Assert-Equal "assignedSeat splits who from the seat" 'opus|team-lead.alpha' ($seatParts.Groups[1].Value + '|' + $seatParts.Groups[2].Value)
Assert-True "assignedSeat does not match a value with no seat" (-not ('opus (for now)' -match $c.regex.assignedSeat))
Assert-True "releaseTag matches a release tag" ('v1.10.0' -cmatch $c.regex.releaseTag)
Assert-True "releaseTag matches a bare version, with no v" ('1.10.0' -cmatch $c.regex.releaseTag)
Assert-True "releaseTag does not match a checkpoint, with or without the v, or a capital V" (-not ('v1.10.0-rc.1' -cmatch $c.regex.releaseTag) -and -not ('1.10.0-rc.1' -cmatch $c.regex.releaseTag) -and -not ('V1.10.0' -cmatch $c.regex.releaseTag))
$idWhole = '^(?:' + $c.regex.cardId + ')$'
Assert-True "cardId matches a work item number" ('141' -cmatch $idWhole)
Assert-True "cardId matches the id of a card with no work item" ('K7M2' -cmatch $idWhole)
Assert-True "cardId is case-sensitive: a lowercase slug word is not an id" (-not ('k7m2' -cmatch $idWhole))
Assert-True "cardId needs a digit: TASK is a type prefix, not an id" (-not ('TASK' -cmatch $idWhole))
Assert-True "cardId has no look-alike characters: K7M0 is not an id" (-not ('K7M0' -cmatch $idWhole))

# The generator lives in one half (only the CLI makes an id); the SHAPE is the
# contract. 500 of them, and every one must be an id all three halves agree on.
. (Join-Path (Join-Path $pkgRoot 'Scripts') 'Resolve-CardName.ps1')
$generated = @(1..500 | ForEach-Object { New-P20CardId })
Assert-Equal "New-P20CardId: 500 asked for, 500 made" 500 @($generated | Where-Object { $_ }).Count
Assert-Equal "every generated id matches regex.cardId" 0 @($generated | Where-Object { $_ -cnotmatch $idWhole }).Count
Assert-Equal "none is all digits -- none can be mistaken for a work item number" 0 @($generated | Where-Object { $_ -match '^\d+$' }).Count
Assert-Equal "none is all letters -- none can be mistaken for a type prefix" 0 @($generated | Where-Object { $_ -cmatch '^[A-Z]+$' }).Count
Assert-True "500 draws are not all the same id" (@($generated | Sort-Object -Unique).Count -gt 450)
$idDir = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-ids-" + [System.Guid]::NewGuid().Guid.Substring(0, 8))
New-Item -ItemType Directory -Path $idDir -Force | Out-Null
try {
    Write-FixtureText (Join-Path $idDir 'TaskK7M2-taken.prompt.md') '# x'
    $script:draws = 0
    $forced = New-P20CardId -Folders @($idDir) -WorkItemTypes (Get-P20WorkItemTypes -Config $null) -Generator { $script:draws++; if ($script:draws -lt 3) { 'k7m2'.ToUpper() } else { 'Q4TN' } }
    Assert-Equal "an id already on a card is drawn again, ignoring case" 'Q4TN' $forced
    $never = New-P20CardId -Folders @($idDir) -WorkItemTypes (Get-P20WorkItemTypes -Config $null) -MaxTries 5 -Generator { 'K7M2' }
    Assert-True "and when every draw is taken it gives up with `$null rather than reusing one" ($null -eq $never)
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally { Remove-Item $idDir -Recurse -Force -ErrorAction SilentlyContinue }
Assert-True "prReviewHeading matches a round heading" ("## PR Review Comments -- Round 2 (PR 35)" -match $c.regex.prReviewHeading)
# The design line a card carries: .NET reads the same four groups the
# agent and the web do, CRLF included.
$dm = [regex]::Match("# T`r`n> Design: [Board ideas](../../design/board-ideas.md) ee925272-9564-4816-8944-e6b39c86339c`r`n", $c.design.cardLineRegex)
Assert-True "cardLineRegex reads a Design line's word, title, link and id in .NET" ($dm.Success -and $dm.Groups[1].Value -ceq 'Design' -and $dm.Groups[2].Value -eq 'Board ideas' -and $dm.Groups[3].Value -eq '../../design/board-ideas.md' -and $dm.Groups[4].Value -eq 'ee925272-9564-4816-8944-e6b39c86339c')
Assert-True "and a hand-written Spec line's words" ([regex]::Match('> Spec: [P.spec.md](../spec/P.spec.md) (D4)', $c.design.cardLineRegex).Groups[4].Value -eq '(D4)')

Write-Host ""
Write-Host "-- The state machine reads the contract ---------------" -ForegroundColor Cyan

# The state rule is its own file, dot-sourced here exactly as Status
# and Move dot-source it, so this asserts the shipped function rather than a copy.
. (Join-Path $pkgRoot 'Scripts/Get-PromptFileStatus.ps1')
Assert-True "Get-PromptFileStatus was found" ([bool](Get-Command Get-PromptFileStatus -ErrorAction SilentlyContinue))
Assert-Equal "a card with a PR URL reads codeReview" $c.status.codeReview (Get-PromptFileStatus -Content "PR URL: https://x")
Assert-Equal "a card with a commit bullet reads inProgress" $c.status.inProgress (Get-PromptFileStatus -Content "Commits:`n- 80e2168 add grid")
Assert-Equal "an empty card reads active" $c.status.active (Get-PromptFileStatus -Content "")
Assert-Equal "a card in backlog/ reads backlog, whatever its text says" $c.status.backlog (Get-PromptFileStatus -Content "PR URL: https://x" -Folder $c.folders.backlog)
Assert-Equal "a card in archive/ reads done" $c.status.done (Get-PromptFileStatus -Content "" -Folder $c.folders.archive)
Assert-Equal "a person's Started line reads inProgress" $c.status.inProgress (Get-PromptFileStatus -Content "$($c.stamps.started) 2026-09-22")
Assert-Equal "a person's Review line reads codeReview, over a commit" $c.status.codeReview (Get-PromptFileStatus -Content "- 80e2168 x`n$($c.stamps.review) 2026-09-22")

Write-Host ""
Write-Host "-- A repository's visibility reads the contract -------" -ForegroundColor Cyan

# gh's word as the contract's, and one Space from its repositories' --
# the same table Tests/test_visibility.py holds the agent's copy to.
. (Join-Path $pkgRoot 'Scripts/Get-RepoVisibility.ps1')
foreach ($row in @(
        @('PUBLIC', 'public'), @('public', 'public'), @('PRIVATE', 'private'),
        @('INTERNAL', 'private'), @('', 'unknown'), @('something-new', 'unknown'))) {
    Assert-Equal "gh's '$($row[0])' reads as $($row[1])" $row[1] (ConvertTo-P20Visibility $row[0])
}
Assert-Equal 'a Space is public when any repository is' 'public' (Merge-P20Visibility -Words @('private', 'public'))
Assert-Equal 'and when one is unknown beside a public one' 'public' (Merge-P20Visibility -Words @('public', 'unknown'))
Assert-Equal 'private when all are' 'private' (Merge-P20Visibility -Words @('private', 'private'))
Assert-Equal 'unknown when one did not answer and none is public' 'unknown' (Merge-P20Visibility -Words @('private', 'unknown'))
Assert-Equal 'unknown for a Space that names none' 'unknown' (Merge-P20Visibility)
Assert-Equal 'an Azure DevOps Space has no visibility, and gh is not asked' '' (Get-P20SpaceVisibility -OrgUrl 'https://dev.azure.com/acme' -Projects @())
Assert-Equal 'nor a Space with no tracker' '' (Get-P20SpaceVisibility -OrgUrl '' -Projects @())
Assert-Equal 'a GitHub Space not asked (-NoAsk) is unknown, never a guess' 'unknown' (Get-P20SpaceVisibility -OrgUrl 'https://github.com/acme/widgets' -Projects @() -NoAsk)

Write-Host ""
Write-Host "-- No script retypes a contract literal ---------------" -ForegroundColor Cyan

# Only the DISTINCTIVE literals are grep-able. 'Active', 'current' and 'archive'
# are ordinary English -- org statuses, folder words, prose -- so a text search
# for them would report noise rather than drift. Those keys are held by the
# parity assertions above instead, which is the stronger check: all three halves
# state the value they resolved.
#
# ALLOWLIST, and why each entry is on it:
#   Scripts/Get-Consts.ps1   the reader. It names keys, not values.
#   Tests/                   the tests, which must state the values to check them.
#   templates/               documents a person reads, not parsers (see consts.json).
# Comment lines are skipped everywhere rather than whole files being excused:
# explaining a literal is fine, comparing against one is not.
$guarded = [ordered]@{
    'stamps.closed'          = '**Closed:**'
    'stamps.created'         = '**Created:**'
    'tokens.prUrl'           = 'PR URL:'
    'tokens.prReviewHeading' = '## PR Review Comments'
    'tokens.posted'          = 'Posted:'
    'tokens.publishedLabel'  = 'Published:'
    'tokens.previousRound'   = '> Previous round:'
    # Read-DesignTree.ps1 builds and reads the line from tokens.design and
    # design.cardLineRegex, and nothing types it.
    'tokens.design'          = '> Design:'
    'regex.commitBullet'     = '[0-9a-f]{7,}'
    'reviews.fileName'       = 'review.md'
    'env.agentPort'          = 'P20_AGENT_PORT'
    'env.activeSpace'        = 'P20_ACTIVE_SPACE'
    'env.features'           = 'P20_FEATURES'
    # Get-Standup.ps1 and Hide-RunOverrides.ps1 read the name from (Get-P20Consts).env.standupAsOf.
    'env.standupAsOf'        = 'P20_STANDUP_AS_OF'
    'stamps.due'             = '**Due:**'
    'stamps.cover'           = '**Cover:**'
    'stamps.before'          = '**Before:**'
    'stamps.outcome'         = '**Outcome:**'
    # New-PromptFromWorkItem.ps1 writes the line from (Get-P20Consts).stamps.from.
    'stamps.from'            = '**From:**'
    # Plan-Card.ps1 and the reader build the line from (Get-P20Consts).stamps.release and stamps.milestone.
    'stamps.release'         = '**Release:**'
    'stamps.milestone'       = '**Milestone:**'
    # Get-P20CardAgent builds the line's pattern from (Get-P20Consts).stamps.agent.
    'stamps.agent'           = '**Agent:**'
    # Get-P20ModelInfo reads the map's path from (Get-P20Consts).models.file.
    'models.file'            = 'Config/models.json'
    # Get-P20CommitCoAuthors reads the trailer's pattern from (Get-P20Consts).regex.coAuthorTrailer.
    'regex.coAuthorTrailer'  = 'Authored-By:'
    # Test-P20ReleaseTag reads the release tag's shape from (Get-P20Consts).regex.releaseTag.
    'regex.releaseTag'       = '\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
    # The standup's distinctive words: Scripts/Standup-Rules.ps1 reads them
    # from rituals.text and rituals.workerLabelPrefix, and nothing types them.
    'rituals.text.queueHeading'  = 'Waiting on you'
    'rituals.text.todayEmpty'    = 'nothing in flight'
    'rituals.workerLabelPrefix'  = 'Routed to'
    # The work grain's phrases: Standup-Rules.ps1 reads them from rituals.text.
    'rituals.text.workBlockers'  = '{n} to walk'
    # The prose: Standup-Rules.ps1 reads its sentences from rituals.text.
    'rituals.text.proseBlockersNone' = 'No blockers.'
    # A slot with nothing beside one with something: Standup-Rules.ps1 reads the lines from rituals.text.
    'rituals.text.proseYesterdayNone' = 'Yesterday I picked up where I left off.'
    'rituals.text.proseTodayNone'    = 'Today I''ll pick up the next item from the board.'
    # The turn's frame: Standup-Rules.ps1 reads it from rituals.text.
    'rituals.text.turnOpen'          = 'Good morning.'
    'rituals.text.turnClose'         = 'That''s it for me.'
    # The chair's own turn: Standup-Rules.ps1 reads it from rituals.text.
    'rituals.text.chairTodayNone'    = 'Today I''ll keep the board moving.'
    'rituals.text.proseYesterday'    = 'Yesterday I closed'
    # The line a write to a public repository carries: Get-RepoVisibility.ps1
    # prints it from visibility.publicLine, and nothing types it.
    'visibility.publicLine'      = 'This repository is public'
    # The /env field for StartWork's launch: a script that names it reads
    # (Get-P20Consts).startWork.launchEnvFlag.
    'startWork.launchEnvFlag'    = 'startWorkLaunch'
    # The Space's how-we-work note: HowWeWork and StartWork read
    # (Get-P20Consts).startWork.howWeWorkNote.
    'startWork.howWeWorkNote'    = 'agentic/how-we-work.md'
    # The Claude Code usage row's key IS /env's flag: Get-OptionalSurfaces.ps1
    # reads (Get-P20Consts).usage.envFlag.
    'usage.envFlag'              = 'claudeUsage'
    # The sign-in command: every hint that says it reads (Get-P20Consts).signIn.azCommand.
    'signIn.azCommand'           = 'az login --allow-no-subscriptions'
    # A refused sign-in's next step and its doc: Get-AdoToken.ps1 reads (Get-P20Consts).signIn.refusalNextStep and .refusalDoc.
    'signIn.refusalNextStep'     = 'or az devops login with a personal access token'
    'signIn.refusalDoc'          = 'Signing in with a personal Microsoft account"'
    'signIn.refusalCodeRegex'    = 'TF400813|AADSTS'
    # The Tier line and a refused sign-in's reason: Get-AdoToken.ps1 reads (Get-P20Consts).signIn.tierTwoLabel and .refusalTierWhy.
    'signIn.tierTwoLabel'        = 'Working from your cards (Tier 2) --'
    'signIn.refusalTierWhy'      = 'is active but Azure DevOps refused'
    # The tracker row's answered and unanswered sentences: Get-AdoToken.ps1 and Get-Environment.ps1 read
    # (Get-P20Consts).signIn.connectedDetail and .unreachableDetail.
    'signIn.connectedDetail'     = 'connected ('
    'signIn.unreachableDetail'   = 'unreachable ('
    # The cost line's unpriced phrase: Write-BurnLog.ps1 reads (Get-P20Consts).usage.unpricedPhrase.
    'usage.unpricedPhrase'       = 'not counting'
    # A release read's two sentences: Format-P20ReleaseReadReason reads them from (Get-P20Consts).rituals.
    'rituals.releaseWalkFailed'   = 'could not be read, so a card that shipped there is not recognised'
    'rituals.releaseHashesUnread' = 'could not be asked about some cards'' commits'
    # The org chart's file name: Scripts read (Get-P20Consts).org.file.
    'org.file'                   = 'org.json'
    # Daily's window sentence: Resolve-BillingWindow.ps1 reads it from
    # (Get-P20Consts).billing.text, and nothing types it. notADay is not guarded:
    # the standup's own -Since refusal says a sentence of the same shape.
    'billing.text.halfWindow'    = '-Since and -Until go together'
    # The gh read limits: Get-Standup.ps1 and Get-Triage.ps1 read (Get-P20Consts).ghReads.
    'ghReads.limitArgument'      = "'--limit', '500'"
    # The Tracker line's sentences: Ritual-Common.ps1 reads them through
    # Format-P20TrackerReason, and the ritual verbs type none.
    'rituals.text.trackerGhMissing' = 'so the tracker was not asked'
    'rituals.text.trackerNotGitHub' = "reads a GitHub Space's issues"
    'ghReads.repoMissing'        = 'could not resolve to a repository'
    # The usage reader and Get-P20ModelObject read the ids no model produced from models.notModels.
    'models.notModels'           = '<synthetic>'
}
$allowed = @('Scripts/Get-Consts.ps1')

$scripts = @(Get-ChildItem -Path (Join-Path $pkgRoot 'Scripts') -Filter '*.ps1' -File) +
           @(Get-Item (Join-Path $pkgRoot 'utilities.psm1'))

foreach ($g in $guarded.GetEnumerator()) {
    $offenders = @()
    foreach ($file in $scripts) {
        $rel = 'Scripts/' + $file.Name
        if ($file.Name -eq 'utilities.psm1') { $rel = 'utilities.psm1' }
        if ($allowed -contains $rel) { continue }
        $n = 0
        $inBlockComment = $false
        foreach ($line in (Get-Content -Path $file.FullName -Encoding UTF8)) {
            $n++
            $code = $line.Trim()
            # Comment-based help (<# ... #>) is documentation, and a doc block is
            # where a literal SHOULD be spelled out: it is what a reader needs to
            # recognise the line in a card. Only code is guarded.
            if ($code.StartsWith('<#')) { $inBlockComment = $true }
            if ($inBlockComment) {
                if ($code.Contains('#>')) { $inBlockComment = $false }
                continue
            }
            if ($code.StartsWith('#')) { continue }
            if ($line.Contains($g.Value)) { $offenders += "${rel}:$n" }
        }
    }
    Assert-True "$($g.Key) is read, not retyped" ($offenders.Count -eq 0) ($offenders -join ', ')
}

Write-Host ""
Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
$total = $script:passed + $script:failed
Write-Host "  Results: $($script:passed)/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
if ($script:errors.Count -gt 0) {
    Write-Host ""
    Write-Host "  Failures:" -ForegroundColor Red
    foreach ($e in $script:errors) { Write-Host $e -ForegroundColor Red }
}
Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

if ($script:failed -gt 0) { exit 1 }
exit 0
