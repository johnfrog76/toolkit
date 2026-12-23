<#
.SYNOPSIS
    The Backlog: the Space's waiting cards as one ranked table.
.DESCRIPTION
    Prints the cards in the active Space's backlog/ -- rank, id, type, release,
    tags, age and title -- in the Backlog's order, with each release's cards in
    play in their ranked place, marked 'in play', so the ranks read 1, 2, 3 (Scripts/Read-Backlog.ps1;
    docs/hub/milestones.md, "The Backlog: the order as a table"): release by
    release, ranked by the release's file, then the cards with no release.
    -Milestone (the release), -Tag and -Type filter (AND, ignoring case); a filtered row keeps its
    rank, because the rank is the release's, not the table's.

    A card whose release line names a release already tagged in the Space's clone on this machine
    (its local tags, never fetched) is carried, as the Releases verb carries it: it sits in the release in
    progress, unranked and first among that release's unranked cards, with 'Carried from <tag>'
    beside the release, and -Milestone matches the release it sits in. Its file is not touched.
    With no clone, no tag or no release in progress, nothing is carried.

    Read-only, and a folder read: it works offline and with no tracker. Plan -Rank
    moves a card in its release's order; Move <id> -To Active puts it in play.

    On an Azure DevOps Space there is no backlog in ToolKit -- the company's is in
    Azure DevOps, and a card there is work assigned to you -- so it refuses (exit 2)
    and names MyWork.

    A release whose commits could not be read (its range read failed, or the clone could not be
    asked about some cards' hashes) is never a quiet "not shipped": a note under the table says
    which, in consts.json rituals.releaseWalkFailed / releaseHashesUnread, and those releases are
    read by their tag names alone.

    -AsJson prints what GET /api/backlog serves (agent/ado/backlog.py), for the web's
    Backlog list: the same rows, joined to the Space's open GitHub issues by
    Get-P20BacklogIssues -- each row's issue number, severity, the day it was opened,
    the card's state and its release (the card's line, else the release whose order
    file wraps the issue's GitHub milestone; a carried card's, the release in progress, with
    carried_from and carried_line) -- and the open issues no card holds, then releases_reason,
    the same sentence as the note ("" when every read answered). The route's releases, the group
    line's state words, is the page's alone and is not printed.
    That one asks the tracker: one gh read, on a connected GitHub Space
        gh issue list --repo <repo> --state open --limit <n> --json number,title,state,labels,milestone,createdAt,url
    and where it cannot, `tracker` says why and the rows still come.
.PARAMETER Milestone
    Only the cards in this release, matched ignoring case.
.PARAMETER Tag
    Only the cards carrying this tag, matched ignoring case.
.PARAMETER Type
    Only the cards of this type -- Task, Bug, "User Story" (or UserStory) --
    matched ignoring case and spaces.
.PARAMETER AsJson
    Print the rows and the open issues as JSON, GET /api/backlog's shape.
.PARAMETER Help
    Show usage.
.EXAMPLE
    {cliPrefix}Backlog
.EXAMPLE
    {cliPrefix}Backlog -Milestone "M2 -- 1.2.0" -Tag docs
.NOTES
    PowerShell 5.1 compatible (ASCII dashes only).
#>
[CmdletBinding()]
param(
    [string]$Milestone,

    [string]$Tag,

    [string]$Type,

    [switch]$AsJson,

    [switch]$Help
)

. (Join-Path $PSScriptRoot 'Initialize-CliFallbacks.ps1')

if ($Help) {
    $p = Get-CliPrefix
    Write-Host ""
    Write-Host "  ${p}Backlog                          The Space's waiting cards, ranked" -ForegroundColor Cyan
    Write-Host "  ${p}Backlog -Milestone ""<title>""     Only the cards in one release" -ForegroundColor Cyan
    Write-Host "  ${p}Backlog -Tag <tag>               Only the cards carrying a tag" -ForegroundColor Cyan
    Write-Host "  ${p}Backlog -Type <type>             Only one type: Task, Bug, UserStory, ..." -ForegroundColor Cyan
    Write-Host "  ${p}Backlog -AsJson                  The rows and the open issues as JSON" -ForegroundColor Cyan
    Write-Host "  ${p}Backlog -Help                    Show this help" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  The cards in backlog/, release by release: releases with an order file" -ForegroundColor Gray
    Write-Host "  first, by the day it was made, then the rest by title; inside one, its order." -ForegroundColor Gray
    Write-Host "  A release's cards in play sit in their place, marked 'in play'. Cards with" -ForegroundColor Gray
    Write-Host "  no release come last, oldest first. Rank is the place in the release's" -ForegroundColor Gray
    Write-Host "  order, the count '${p}Plan <id> -Rank' uses; a card the order does not list" -ForegroundColor Gray
    Write-Host "  yet has none. The filters go together and never change a rank." -ForegroundColor Gray
    Write-Host "  Read-only, and it works offline. On an Azure DevOps Space it refuses: the" -ForegroundColor Gray
    Write-Host "  backlog is the board's there, and '${p}MyWork' lists what is assigned to you." -ForegroundColor Gray
    Write-Host ""
    return
}

$cfg = $global:P20Config
$promptsRoot = $cfg.PromptsRoot
. (Join-Path $PSScriptRoot 'Resolve-HubConfig.ps1')
if (-not (Test-P20HubRoot $promptsRoot)) {
    Write-CliError -Message (Get-P20HubMissingMessage $promptsRoot)
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}

. (Join-Path $PSScriptRoot 'Get-Consts.ps1')
. (Join-Path $PSScriptRoot 'Get-PromptFileStatus.ps1')
. (Join-Path $PSScriptRoot 'Resolve-CardName.ps1')
. (Join-Path $PSScriptRoot 'Resolve-Tracker.ps1')
. (Join-Path $PSScriptRoot 'Move-CardFolder.ps1')
. (Join-Path $PSScriptRoot 'Invoke-TrackerRead.ps1')
. (Join-Path $PSScriptRoot 'Resolve-SpaceCheckout.ps1')
. (Join-Path $PSScriptRoot 'Ritual-Common.ps1')
. (Join-Path $PSScriptRoot 'Read-Backlog.ps1')

$p = Get-CliPrefix

if ((Resolve-P20Tracker -OrgUrl ([string]$cfg.Org)) -eq 'ado') {
    Write-CliError -Message "this Space's backlog is in Azure DevOps; ${p}MyWork lists what is assigned to you." `
        -Hint "A card on an Azure DevOps Space is work assigned to you, and lives in current/ until it is archived. '${p}Status' lists those cards."
    exit 2  # stated refusal
}

$folders = Get-PromptFolders
$spaceDir = Split-Path $folders.Current -Parent
$today = (Get-Date).ToString('yyyy-MM-dd')

if ($AsJson) {
    # -- GET /api/backlog's shape: the rows, joined to the tracker's open issues --
    . (Join-Path $PSScriptRoot 'Invoke-TrackerRead.ps1')
    . (Join-Path $PSScriptRoot 'Ritual-Common.ps1')
    . (Join-Path $PSScriptRoot 'Triage-Rules.ps1')
    $parts = Read-P20SpaceBacklog -SpaceDir $spaceDir -Today $today -WorkItemTypes (Get-P20WorkItemTypes -Config $cfg) -Parts
    $resolvedSpace = Resolve-P20RitualSpace -Space '' -Config $cfg
    $tracker = [ordered]@{ ok = $false; reason = '' }
    $issues = @()
    $kind = Resolve-P20Tracker -OrgUrl ([string]$resolvedSpace.org)
    if ($kind -ne 'github') {
        $tracker.reason = Format-P20TrackerReason -Key 'trackerNotGitHub' -Values @{ ritual = 'the backlog' }
    }
    elseif ($resolvedSpace.status -eq 'local' -or $resolvedSpace.status -eq 'archive') {
        $tracker.reason = Format-P20TrackerReason -Key 'trackerNotAsked' -Values @{ status = $resolvedSpace.status }
    }
    else {
        $target = Resolve-P20TrackerRepo -OrgUrl ([string]$resolvedSpace.org) -Projects $resolvedSpace.projects -CliPrefix $p
        if ($target.Reason) {
            $tracker.reason = Get-P20TrackerRepoReason -Target $target
        }
        elseif (-not (Find-P20NativeTool 'gh')) {
            $tracker.reason = Format-P20TrackerReason -Key 'trackerGhMissing'
        }
        else {
            $got = Invoke-P20RitualGh -Repo $target.Repo -Arguments @('issue', 'list', '--repo', $target.Repo, '--state', 'open',
                '--limit', [string](Get-P20Consts).ghReads.openIssues, '--json', 'number,title,state,labels,milestone,createdAt,url')
            if ($got.ok) { $issues = @($got.value); $tracker.ok = $true }
            else { $tracker.reason = $got.reason }
        }
    }
    $triageRow = (Get-P20TriageRow).Row
    $severities = @($triageRow.severities | ForEach-Object { [string]$_ })
    $clone = Get-P20BacklogClone -Space $resolvedSpace -CliPrefix $p
    $cloneTags = Read-P20BacklogTags -Root $clone
    $shipRead = Get-P20BacklogShipRead -Plans $parts.CardPlans -Root $clone -Tags $cloneTags
    $joined = Get-P20BacklogRead -Cards $parts.Cards -Files $parts.Files -Today $today -Issues $issues -Severities $severities -Formerly $triageRow.formerly `
        -CardPlans $shipRead.cards -Tags $cloneTags -Milestone $Milestone -Tag $Tag -Type $Type
    # releases_reason is the route's key and words: "" when every release read answered. The route's
    # other state key, releases, is the page's group-line words, which only the page draws.
    $out = [ordered]@{
        space           = [string]$resolvedSpace.slug
        count           = @($joined.Rows).Count
        rows            = @(@($joined.Rows) | ForEach-Object { ConvertTo-P20BacklogJsonRow $_ })
        issues          = @(@($joined.Issues) | ForEach-Object { ConvertTo-P20BacklogJsonIssue $_ })
        severities      = @($severities)
        tracker         = $tracker
        releases_reason = [string]$shipRead.reason
    }
    Write-Output (ConvertTo-Json -InputObject $out -Depth 6)
    exit 0
}
# The cards a release tag was cut without sit in the release in progress, marked, as Releases
# carries them: the clone's tags are read when the Space has one (none fetched), and are unknown
# otherwise, so nothing is carried.
$parts = Read-P20SpaceBacklog -SpaceDir $spaceDir -Today $today -WorkItemTypes (Get-P20WorkItemTypes -Config $cfg) -Parts
$shownSpace = Resolve-P20RitualSpace -Space '' -Config $cfg
$clone = Get-P20BacklogClone -Space $shownSpace -CliPrefix $p
$cloneTags = Read-P20BacklogTags -Root $clone
$shipRead = Get-P20BacklogShipRead -Plans $parts.CardPlans -Root $clone -Tags $cloneTags
$rows = @((Get-P20BacklogRead -Cards $parts.Cards -Files $parts.Files -Today $today `
            -CardPlans $shipRead.cards `
            -Tags $cloneTags -Milestone $Milestone -Tag $Tag -Type $Type).Rows)

$filters = @()
if ($Milestone) { $filters += "release '$Milestone'" }
if ($Tag) { $filters += "tag '$Tag'" }
if ($Type) { $filters += "type '$Type'" }
$scope = ''
if ($filters.Count -gt 0) { $scope = " -- " + ($filters -join ', ') }

Write-Host ""
if ($rows.Count -eq 0) {
    if ($filters.Count -gt 0) {
        Write-Host "  No card in backlog/ matches$scope." -ForegroundColor Gray
    }
    else {
        Write-Host "  backlog/ is empty: every card is in play or done." -ForegroundColor Gray
        Write-Host "  '${p}NewPrompt -Title ""...""' with no -Now puts a card there." -ForegroundColor Gray
    }
    Write-Host ""
    exit 0
}

function Format-Cell {
    # A cell at most $Width wide, cut with an ASCII '...' (5.1 consoles).
    param([string]$Text, [int]$Width)
    if ($Text.Length -le $Width) { return $Text }
    return $Text.Substring(0, $Width - 3) + '...'
}

$playing = @($rows | Where-Object { $_.InPlay }).Count
$waiting = $rows.Count - $playing
$noun = 'cards'
if ($waiting -eq 1) { $noun = 'card' }
$also = ''
if ($playing -gt 0) { $also = ", $playing in play" }
Write-Host "  Backlog -- $waiting $noun waiting$also$scope" -ForegroundColor Cyan
Write-Host ""
$cells = @($rows | ForEach-Object {
        $rank = ''
        if ($null -ne $_.Rank) { $rank = [string]$_.Rank }
        $age = ''
        if ($null -ne $_.Age) { $age = "$($_.Age)d" }
        $state = ''
        if ($_.InPlay) { $state = 'in play' }
        @{
            Rank      = $rank
            State     = $state
            Id        = [string]$_.Id
            Type      = Format-Cell ([string]$_.Type) 12
            Release   = (Format-Cell ([string]$_.Release) 24) + $(if ($_.CarriedLine) { " ($($_.CarriedLine))" } else { '' })
            Tags      = Format-Cell (@($_.Tags) -join ', ') 20
            Age       = $age
            Title     = [string]$_.Title
        }
    })
$columns = @('Rank', 'State', 'Id', 'Type', 'Release', 'Tags', 'Age', 'Title')
$width = @{}
foreach ($col in $columns) {
    $width[$col] = $col.Length
    foreach ($c in $cells) { if ($c[$col].Length -gt $width[$col]) { $width[$col] = $c[$col].Length } }
}
$line = { param($c) '  ' + (($columns | ForEach-Object { if ($_ -eq 'Title') { $c[$_] } else { $c[$_].PadRight($width[$_]) } }) -join '  ') }
$header = @{}
foreach ($col in $columns) { $header[$col] = $col }
Write-Host (& $line $header) -ForegroundColor DarkGray
foreach ($c in $cells) { Write-Host (& $line $c) }
Write-Host ""
# A release whose commits could not be read is said, plainly: its cards read by its tag name alone.
if ([string]$shipRead.reason) {
    Write-Host "  $($shipRead.reason)" -ForegroundColor Gray
    Write-Host ""
}
exit 0
