<#
.SYNOPSIS
    Releases -- which release each card shipped in, and which cards each release
    shipped, read from git (the Team Agile add-on).

.DESCRIPTION
    A release is a tag on main, and what shipped in it is derived from git each
    time, never stored (docs/modules/solitaire-agile.md, "Releases: what shipped,
    read from git"). This verb reads the Space's own clone on this machine
    (Resolve-P20SpaceCheckout: spaceCheckouts.<slug>.path first) -- its LOCAL
    tags, never a fetch -- and the Space's cards in current/ and archive/, and
    answers both questions at once: each release tag, newest first, with the
    cards it shipped, and each card's shipped-in. Each release also carries its
    GitHub Release page and its changelog entry count (its section of
    CHANGELOG.md at the tag), and one release IN PROGRESS follows the newest
    tag: the commits since it on the clone's local main, the compare view, and
    the entries waiting in changelog.d/ on main, and the version it suggests:
    the newest tag bumped by the largest kind waiting there (removed major, added
    minor, changed or fixed patch) -- a suggestion, never a tag. The release in progress is
    named for its plan where a release's order file is titled with the next tag,
    and lists the plan's cards -- current/, backlog/ and archive/ -- in order with
    each one's state, the cards a cut tag did not contain carried in first. A plan
    whose order file names GitHub milestones (`**GitHub milestone:** <title>`, one
    line each) lists their issues in the same list, each labelled with its
    milestone, an issue a card is joined to on its id shown once as the card, and
    carries each milestone's progress; gh is read for that alone, and a tracker
    that does not answer is one sentence while the cards still show.

    The read is a timeline. A shipped release also carries its notes -- its
    section of CHANGELOG.md at its tag, under Added, Changed, Removed and Fixed --
    and its checkpoints: each vX.Y.Z-rc.N tag goes in X.Y.Z's box -- the release
    where vX.Y.Z is tagged, else the plan for X.Y.Z, next or later, else the lowest
    release above it, else the release in progress -- with the cards first shipped
    at it that its box shipped. Every plan above the next release is a later plan,
    in version order, Planned, with its cards, wrapped milestones and checkpoints
    and no dates. Each shipped release also carries its cards by what was planned
    for it -- planned and shipped, planned and carried forward, shipped without
    being planned, from the cards' release lines as they stand -- and the GitHub
    milestones reached in its window (every issue closed, the last between the
    release before it in time and its own tag). The repository's milestones are
    listed once for the whole read -- the plans' wrapped milestones are taken from
    the same answer -- and a tracker that does not answer is one sentence, printed
    once under the releases. -Card and -CardsOnly ask gh nothing: the cards'
    shipped-in is git's alone. The rule is Scripts/Read-Releases.ps1's.

    Each missing part is a sentence and exit 0, never an error: a Space that is
    not on GitHub, a Space with no clone here (naming spaceCheckouts.<slug>.path),
    a clone with no release tags (then the release in progress is the whole of
    main), a tag with no CHANGELOG.md, a main with no changelog.d/, a clone
    with no local main. A card with no commit bullet at all reads
    "No commit" and is never dropped. The output always says the tags may be
    behind the remote, and when the clone last fetched (its FETCH_HEAD). A card
    whose bullets name only commits the clone does not have reads "Commits not
    in this clone", never "No commit".

    The refusals, exit 2: a -Space nobody declared, and a -Card that names no
    card of the Space in its current/, backlog/ or archive/.

    Writes nothing: not the hub, not the clone, not the tracker.

.PARAMETER Space
    A declared Space's slug, to read instead of the one you are in.
.PARAMETER Card
    One card, by its id or its file name: print only its line. Read from the
    Space's current/, backlog/ and archive/; a card in backlog/ has its line too.
.PARAMETER CardsOnly
    Read only what the cards need -- each card's shipped-in, from git -- and ask
    the tracker nothing: no GitHub milestone is read, so the plans' and the
    releases' milestones come back empty. What the agent passes for a card page's
    "Shipped in" line; -Card implies it.
.PARAMETER AsJson
    Print what GET /api/ritual/releases serves -- text included -- as JSON.

.EXAMPLE
    {cliPrefix}Releases
.EXAMPLE
    {cliPrefix}Releases -Card K7M2
.EXAMPLE
    {cliPrefix}Releases -Space toolkit -AsJson

.NOTES
    PowerShell 5.1 compatible (ASCII dashes only).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $false)]
    [string]$Space,
    [Parameter(Mandatory = $false)]
    [string]$Card,
    [Parameter(Mandatory = $false)]
    [switch]$CardsOnly,
    [Parameter(Mandatory = $false)]
    [switch]$AsJson,
    [Parameter(Mandatory = $false)]
    [switch]$Help
)

. (Join-Path $PSScriptRoot 'Initialize-CliFallbacks.ps1')

if ($Help) {
    $p = Get-CliPrefix
    Write-Host ""
    Write-Host "  ${p}Releases -- which release each card shipped in, read from git" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  Usage:" -ForegroundColor Yellow
    Write-Host "    ${p}Releases [-Space <slug>] [-Card <id>] [-CardsOnly] [-AsJson]"
    Write-Host ""
    Write-Host "  Each release tag (<major>.<minor>.<patch>, with or without a leading v) with the cards it shipped, from the Space's clone on this machine. Never fetches; writes nothing."
    Write-Host ""
    return
}

. (Join-Path $PSScriptRoot 'Get-Consts.ps1')
. (Join-Path $PSScriptRoot 'Resolve-Tracker.ps1')
. (Join-Path $PSScriptRoot 'Invoke-TrackerRead.ps1')
. (Join-Path $PSScriptRoot 'Resolve-SpaceCheckout.ps1')
. (Join-Path $PSScriptRoot 'Ritual-Common.ps1')
. (Join-Path $PSScriptRoot 'Resolve-HubLink.ps1')
. (Join-Path $PSScriptRoot 'Resolve-CardName.ps1')
. (Join-Path $PSScriptRoot 'Write-CardText.ps1')
. (Join-Path $PSScriptRoot 'Read-Backlog.ps1')
. (Join-Path $PSScriptRoot 'Read-Releases.ps1')

$p = Get-CliPrefix
$cfg = $global:P20Config
# Not $space: PowerShell variables are case-insensitive, and $space is the
# -Space parameter (the $help/[switch]$Help trap in AGENTS.md).
$resolvedSpace = Resolve-P20RitualSpace -Space $Space -Config $cfg
$slug = [string]$resolvedSpace.slug
$spaceLabel = [string]$resolvedSpace.spaceName
if (-not $spaceLabel) { $spaceLabel = $slug }

$read = [ordered]@{
    space          = $slug
    repo           = ''
    ok             = $false
    reason         = ''
    hint           = ''
    checkout       = ''
    checkoutSource = ''
    fetchedAt      = $null
    stale          = ''
    releasesReason = ''
    next           = $null
    later          = @()
    tags           = @()
    cards          = @()
    text           = ''
}

# Why the milestones the releases reached were not read, where they were not: the
# text says it once (Format-P20ReleasesText -ReachedWhy).
$reachedWhy = ''
$emit = {
    $read.text = Format-P20ReleasesText -Read $read -Card $Card -ReachedWhy $reachedWhy
    if ($AsJson) { Write-Output ($read | ConvertTo-Json -Depth 8) }
    else { Write-Output $read.text }
    exit 0
}

# -- Which repository, and its clone here -----------------------------------------
$kind = Resolve-P20Tracker -OrgUrl ([string]$resolvedSpace.org)
if ($kind -ne 'github') {
    if ($kind -eq 'ado') { $read.reason = Format-P20ReleasesWord 'notGitHub' @{ space = $spaceLabel; kind = 'Azure DevOps' } }
    else { $read.reason = Format-P20ReleasesWord 'noTracker' @{ space = $spaceLabel } }
    & $emit
}
$target = Resolve-P20TrackerRepo -OrgUrl ([string]$resolvedSpace.org) -Projects $resolvedSpace.projects -CliPrefix $p
if (-not $target.Repo) {
    $read.reason = Format-P20ReleasesWord 'noRepo' @{ space = $spaceLabel; why = ([string]$target.Reason).TrimEnd('.') }
    & $emit
}
$read.repo = [string]$target.Repo
$checkoutKey = Get-P20SpaceCheckoutKey -Slug $slug
$checkout = Resolve-P20SpaceCheckout -OrgUrl ([string]$resolvedSpace.org) -Projects $resolvedSpace.projects `
    -Configured (Get-P20ConfiguredCheckout -Slug $slug) -ConfiguredKey $checkoutKey `
    -Candidates (Get-P20SpaceCheckoutCandidates)
if (-not $checkout.Root) {
    $read.reason = Format-P20ReleasesWord 'noCheckout' @{ reason = [string]$checkout.Reason }
    $read.hint = Format-P20ReleasesWord 'noCheckoutHint' @{ prefix = $p; key = $checkoutKey }
    & $emit
}
$root = [string]$checkout.Root
$read.checkout = $root
$read.checkoutSource = [string]$checkout.Source

# -- When the clone last fetched: its FETCH_HEAD, read and never refreshed ----------
$fetched = Get-P20ReleasesFetchedAt -Root $root
if ($null -ne $fetched) {
    $read.fetchedAt = $fetched.ToString('yyyy-MM-ddTHH:mm:sszzz', [System.Globalization.CultureInfo]::InvariantCulture)
    $read.stale = Format-P20ReleasesWord 'fetched' @{ when = $fetched.ToString('yyyy-MM-dd HH:mm', [System.Globalization.CultureInfo]::InvariantCulture) }
}
else { $read.stale = Format-P20ReleasesWord 'neverFetched' }

# -- The Space's cards: current/, backlog/ and archive/, by the hub's rules --------
$hubRoot = ''
if ($cfg) { $hubRoot = [string]$cfg.PromptsRoot }
$folderName = [string]$resolvedSpace.promptsFolder
if (-not $folderName) { $folderName = $slug }
$folders = (Get-P20Consts).folders
$currentDir = ''
$backlogDir = ''
$archiveDir = ''
if ($hubRoot) {
    $currentDir = Join-Path (Join-Path $hubRoot $folderName) ([string]$folders.current)
    $backlogDir = Join-Path (Join-Path $hubRoot $folderName) ([string]$folders.backlog)
    $archiveDir = Join-Path (Join-Path $hubRoot $folderName) ([string]$folders.archive)
}
# The folders a card is read from, in the order its lines are said.
$cardFolders = @(@([string]$folders.current, $currentDir), @([string]$folders.backlog, $backlogDir), @([string]$folders.archive, $archiveDir))
$linkRoot = Get-P20HubLinkRoot
$types = Get-P20WorkItemTypes -Config $cfg
$pattern = Get-P20CardIdPattern -WorkItemTypes $types

$only = $null
if ($Card) {
    # An id, or a file's exact name; never a partial name. An id may match more
    # than one file -- an archived card keeps every round (-r1, -r2), and a
    # fresh card in current/ may share an archived one's name -- and each is
    # said. A card is its folder and its file, so each folder is asked alone --
    # backlog/ too, where a planned card waits, as the plan lists it.
    $only = @()
    $fuzzy = $false
    foreach ($pair in $cardFolders) {
        if (-not $pair[1]) { continue }
        $found = Resolve-P20CardArgument -Argument $Card -Folder @($pair[1]) -WorkItemTypes $types -PromptsRoot $linkRoot
        if ($found.UnknownRepo) {
            Write-P20UnknownRepositoryRefusal -Result $found -Argument $Card -Command 'Releases'
            exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
        }
        if ($found.Fuzzy) { $fuzzy = $true }
        foreach ($m in @($found.Match)) { if ($m) { $only += ($pair[0] + '/' + [string]$m.Name) } }
    }
    if ($only.Count -eq 0 -or $fuzzy) {
        Write-CliError -Message (Format-P20ReleasesWord 'unknownCard' @{ card = $Card; space = $spaceLabel; folders = ('{0}/, {1}/ or {2}/' -f $folders.current, $folders.backlog, $folders.archive) }) -Hint (Format-P20ReleasesWord 'unknownHint')
        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
    }
}

$typeNames = @($types.Keys | ForEach-Object { [string]$_ })
$cards = @()
# Every card the plan reads -- backlog/ too, where a planned card waits with no
# commit -- with its release line, its Created day and the one state rule's word.
$planCards = @()
foreach ($pair in $cardFolders) {
    if (-not $pair[1] -or -not (Test-Path -LiteralPath $pair[1])) { continue }
    foreach ($f in @((Get-P20HubFiles -Folder $pair[1] -Root $linkRoot).Files | Where-Object { Test-P20CardFileName -Name $_.Name -Pattern $pattern })) {
        $id = Get-P20CardId -Name $f.Name -Pattern $pattern
        $content = Read-CardText -Path $f.FullName
        $heading = Get-P20CardHeading $content
        $title = [string](Split-P20CardHeading -Heading $heading -TypeNames $typeNames).Name
        if (-not $title) { $title = $f.Name }
        $planCards += , @{
            id        = $id
            file      = $f.Name
            title     = $title
            folder    = $pair[0]
            release   = (Get-P20CardMilestone $content)
            created   = (Get-P20CardCreated $content)
            status    = (Get-PromptFileStatus -Content $content -Folder $pair[0])
            state     = 'noCommit'
            shippedIn = ''
        }
        # What shipped reads current/ and archive/: a card in backlog/ has no commit,
        # and is read for it only when -Card names it, so its line can be said.
        if ($pair[0] -eq [string]$folders.backlog -and -not ($only -and $only -contains ($pair[0] + '/' + $f.Name))) { continue }
        $cards += , @{
            id      = $id
            file    = $f.Name
            title   = $title
            folder  = $pair[0]
            squash  = @(Get-P20CardSquashHashes -Content $content)
            bullets = @(Get-P20CardBulletHashes -Content $content)
        }
    }
}

# -- Git: the release tags, each one's commits, and which card hashes are here --------
# Each tag's CHANGELOG.md is read once, for its notes and, where milestones are computed
# (not -Card or -CardsOnly), for a lightweight tag's window end.
$changelogCache = @{}
$refs = Read-P20TagRefs -Root $root -Windows:(-not ([bool]$CardsOnly -or [bool]$Card)) -Cache $changelogCache
$tags = @($refs.tags)
$checkpoints = @($refs.checkpoints)
$readStatus = New-P20ReleaseReadStatus
$ancestry = Read-P20TagAncestry -Root $root
$firstIn = Read-P20ReleaseFirstIn -Root $root -Tags $tags -Status $readStatus -Merged $ancestry
$asked = @()
foreach ($c in $cards) { $asked += @($c.squash) + @($c.bullets) }
$known = Find-P20RepoHashes -Root $root -Hashes $asked -Status $readStatus
# A range or a hash read that failed is said, never a quiet "not shipped": the release is read by its tag name alone.
$read.releasesReason = Format-P20ReleaseReadReason -Status $readStatus

# Where a card's release misses one of its commits, the release that holds it is named too: asked of the tags' ancestry, then of one rev-list a release.
$holds = $null
if ($tags.Count -gt 1 -and $cards.Count -gt 0) { $holds = New-P20ReleaseHolds -Root $root -Merged $ancestry }
$fill = Invoke-P20ReleasesFill -Cards $cards -Tags $tags -FirstIn $firstIn -Known $known -Holds $holds -AlsoFor $only

# -- Each release's page and notes, and the release in progress after the last tag ---
foreach ($t in @($fill.tags)) {
    $notes = Read-P20ReleaseNotes -Root $root -Tag ([string]$t.tag) -Cache $changelogCache
    $t['url'] = Get-P20ReleaseUrl -Repo $read.repo -Tag ([string]$t.tag)
    $t['entries'] = $notes.entries
    $t['entriesLine'] = [string]$notes.line
    $t['notes'] = [object[]]@($notes.notes)
}

# -- The plan: the next release's order file and cards, and the cards carried into it --
$stateOf = @{}
foreach ($fc in @($fill.cards)) { $stateOf[[string]$fc.folder + '/' + [string]$fc.file] = $fc }
foreach ($pc in $planCards) {
    $at = [string]$pc.folder + '/' + [string]$pc.file
    if ($stateOf.ContainsKey($at)) { $pc.state = [string]$stateOf[$at].state; $pc.shippedIn = [string]$stateOf[$at].shippedIn }
}
$orderFiles = @{}
if ($hubRoot) { $orderFiles = Read-P20ReleaseOrderFiles -SpaceDir (Join-Path $hubRoot $folderName) -Quiet }
# The GitHub milestones: the ones every drawn plan wraps (its **GitHub milestone:**
# lines -- the next release's and each later plan's) and the ones each shipped
# release reached. The tracker is only read, and asked once: where there is a
# release tag, every milestone with its issues (Read-P20RepoMilestones), the plans'
# taken from that same answer; with no tag, the plans' alone. A Space that is local
# or archived is not asked, as Triage does not ask it -- and -Card or -CardsOnly
# asks nothing, its answer being the cards'.
$tracker = $null
$repoMilestones = $null
$wraps = @(Get-P20PlanMilestones -Cards $planCards -Files $orderFiles -Tags $tags)
$cardsOnlyRead = [bool]$CardsOnly -or [bool]$Card
if (-not $cardsOnlyRead -and ($wraps.Count -gt 0 -or $tags.Count -gt 0)) {
    $spaceStatus = [string]$resolvedSpace.status
    if ($spaceStatus -eq 'local' -or $spaceStatus -eq 'archive') {
        $notAsked = @{ ok = $false; why = (Format-P20ReleasesWord 'whyNotAsked' @{ space = $spaceLabel; status = $spaceStatus }); milestones = @() }
        if ($wraps.Count -gt 0) { $tracker = $notAsked }
        if ($tags.Count -gt 0) { $repoMilestones = $notAsked }
    }
    elseif ($tags.Count -gt 0) {
        $repoMilestones = Read-P20RepoMilestones -Repo $read.repo
        if ($wraps.Count -gt 0) { $tracker = Select-P20PlanMilestones -Read $repoMilestones -Titles $wraps }
    }
    else { $tracker = Read-P20PlanMilestones -Repo $read.repo -Titles $wraps }
}
# The release in progress is counted from the newest tag of its own line where it is a
# maintenance plan (v1.7.1 from v1.7.0, though v1.8.0 is tagged), else from the newest tag.
$nextTitle = Select-P20NextPlan -Cards $planCards -Files $orderFiles -Tags $tags
$nextMaintenance = ''
if ($nextTitle -and (Test-P20PlanMaintenance -Title $nextTitle -Files $orderFiles)) { $nextMaintenance = $nextTitle }
$read.next = Read-P20NextRelease -Root $root -Repo $read.repo -Tags @(Select-P20NextLineTags -Cards $planCards -Files $orderFiles -Tags $tags) -AllTags $tags -Maintenance $nextMaintenance
$plan = Invoke-P20ReleasePlan -Cards $planCards -Files $orderFiles -Tags $tags -Prefix $p -Tracker $tracker -Repo $read.repo
foreach ($key in @($plan.Keys)) { $read.next[$key] = $plan[$key] }
# A planned release goes by its tag; with none it keeps the changelog's word.
if ($plan.tag) { $read.next.label = [string]$plan.tag }
# The plans after the next release, in version order, each filled by the same rule.
$read.later = [object[]]@(Invoke-P20LaterPlans -Cards $planCards -Files $orderFiles -Tags $tags -Prefix $p -Tracker $tracker -Repo $read.repo)

# -- Each shipped release by what was planned, and the milestones reached in it ------
# The groups are the release lines as they stand and git's answer; the milestones the
# one tracker read's above.
$groups = Invoke-P20ShippedGroups -Cards $planCards -Tags $tags -Files $orderFiles -Archive ([string]$folders.archive)
if ($null -ne $repoMilestones -and -not $repoMilestones.ok) { $reachedWhy = [string]$repoMilestones.why }
$reached = Select-P20ReachedMilestones -Tracker $repoMilestones -Tags $tags -Repo $read.repo
foreach ($t in @($fill.tags)) {
    $g = $groups[[string]$t.tag]
    # A release no card was planned for has no planned groups ($null); its unplanned is
    # every card it shipped, the one flat list.
    foreach ($key in @('plannedShipped', 'carried', 'unplanned')) {
        $t[$key] = $null
        if ($null -ne $g[$key]) { $t[$key] = [object[]]@($g[$key]) }
    }
    $t['plannedLine'] = [string]$g.plannedLine
    # Its plan's theme: the order file titled with its tag, as the release in progress reads its own.
    $t['theme'] = ''
    $own = Select-P20PlanOrderFile -Files $orderFiles -Title ([string]$t.tag)
    if ($own.Exists) { $t['theme'] = [string](Get-P20CardLineValue -Content $own.Text -Stamp (Get-P20ReleaseThemeStamp)).Value }
    $t['milestones'] = [object[]]@($reached[[string]$t.tag].milestones)
    $t['milestonesLine'] = [string]$reached[[string]$t.tag].line
    $t['milestonesWhy'] = [string]$reached[[string]$t.tag].why
}

# -- The checkpoints: the -rc tags, each with the cards first shipped at it ----------
# The same rule over the releases and the checkpoints together; read only where
# there is a checkpoint, so a clone with none costs nothing more. Each goes in
# its own release's box, or its own plan's -- the next release's or a later one's.
$laterTags = @(@($read.later) | ForEach-Object { [string]$_.tag })
$byCheckpoint = @{ releases = @{}; next = @(); later = @{} }
if ($checkpoints.Count -gt 0) {
    $timeline = @(Get-P20TimelineTags -Tags $tags -Checkpoints $checkpoints)
    $timelineIn = Read-P20ReleaseFirstIn -Root $root -Tags $timeline
    $byCheckpoint = Invoke-P20Checkpoints -Cards $cards -Tags $tags -Checkpoints $checkpoints -Timeline $timeline -FirstIn $timelineIn -Known $known -ReleaseFirstIn $firstIn -NextTag ([string]$plan.tag) -Later $laterTags
}
foreach ($t in @($fill.tags)) {
    $t['checkpoints'] = [object[]]@()
    if ($byCheckpoint.releases.ContainsKey([string]$t.tag)) { $t['checkpoints'] = [object[]]@($byCheckpoint.releases[[string]$t.tag]) }
}
$read.next.checkpoints = [object[]]@($byCheckpoint.next)
foreach ($l in @($read.later)) {
    $l['checkpoints'] = [object[]]@()
    if ($byCheckpoint.later.ContainsKey([string]$l.tag)) { $l['checkpoints'] = [object[]]@($byCheckpoint.later[[string]$l.tag]) }
}
$read.ok = $true
$read.tags = [object[]]@($fill.tags)
$read.cards = [object[]]@($fill.cards)
if ($only) { $read.cards = [object[]]@($fill.cards | Where-Object { $only -contains ($_.folder + '/' + $_.file) }) }
& $emit
