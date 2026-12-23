<#
.SYNOPSIS
    Route -- answer triage's three questions for one issue, as real labels and a milestone (the Team Agile add-on).

.DESCRIPTION
    Team Agile's first WRITE (D-TA2, D-TA3, D-TA4; docs/modules/solitaire-agile.md,
    "The verbs"). Each switch given is ONE gh write on the Space's repo, in this
    order, and nothing else is written -- not the hub, not a store (D-TA2;
    -Assign on a card, below, and -Seat's line on the issue's card are the
    hub's one-line writes):

      -Size <label>        gh issue edit <n> --repo <repo> --add-label <size> --remove-label <the other sizes>
      -Assign me           gh issue edit <n> --repo <repo> --add-assignee @me
      -Milestone <title>   gh issue edit <n> --repo <repo> --milestone <title>
      -Severity <pN>       gh issue edit <n> --repo <repo> --add-label <pN> --remove-label <the other severities the issue carries>
      -DeepWater           gh issue edit <n> --repo <repo> --add-label deep-water

    -Seat <position>[.<seat>] says who takes an issue by its seat in the org chart
    (docs/hub/org.md), addressed as Staff -Seat addresses one: <position>.<seat>,
    or the position alone where it has one seat -- or, where it has several, the
    one seat whose space is the Space being routed. A model's seat is its family
    (Config/models.json, looked up, never parsed), and the write is that
    family's -Size write, which also takes you off as assignee; the owner's
    seat -- the root position's -- is the -Assign me write, which also removes
    every size label. Either way it is ONE gh write, and the issue's own card
    (its number, in current/ or backlog/) gets one footer line through
    Set-P20CardLine: `**Assigned:** <family|me> (seat <address>)`, which the
    readers split by consts.json regex.assignedSeat. An issue with no card yet
    is routed all the same, and the verb says no line was written.

    A size IS a worker label (D-TA3): a label on the repo whose description
    starts "Routed to" -- read with gh label list, so the sizes are whatever the
    repo carries. The severities and the deep-water label are
    Config/ceremonies.json's triage row. A milestone is one of the repo's OPEN
    milestones, by title (gh api repos/<repo>/milestones), matched ignoring case
    and written with the tracker's own spelling.

    A severity or deep-water label the repo does not have is created first
    (gh label create, with the colour and description in the triage row's
    labels) and then applied; no other missing label is created. -Severity
    removes only the other severities the issue carries.

    -DeepWater only adds the label. Deep water gets two moves (D-TA4) -- assign
    a worker or split -- and the verb prints them as its hint; it makes neither for
    you.

    -Assign says WHO takes it (D-AR10), on the tracker's own field where it has
    one. On a GitHub issue, -Assign me makes you the assignee and -Assign <size>
    IS the -Size write -- one worker label, the others removed. On a CARD -- an
    id of its own (K7M2), or any card in a Space with no tracker or a local one
    -- it writes one footer line through Set-P20CardLine (Write-CardText's
    bytes), and nothing else: -Assign me writes `**Assigned:** me` (the person,
    consts.json stamps.assigned), and -Assign <size> writes `**Agent:** <id>`
    (stamps.agent) -- who is working it, or did -- with the size's current id
    from the model map (consts.json models.file, its current block; a size is a
    family alias, not an id). The card holds ONE Agent line: a second -Assign
    <size> rewrites it, and the Assigned line is left as it is. A size with no
    current id in the map is refused. A card's sizes are the repo's worker
    labels on a connected GitHub Space; a Space with no connected GitHub
    repository has none to read, so there -Assign <size> is refused and a card
    takes -Assign me alone. fable is the owner's own seat, a size like the others.

    -WhatIf runs the reads (so every refusal still happens) and prints every gh
    write it would make -- or the card line -- and makes none.

    Stated refusals (exit 2): no issue number or card id; no switch; a severity
    that is not one of the ceremony's; an undeclared -Space; a Space whose
    tracker is not GitHub (an Azure DevOps Space refuses -Assign too), or is
    local or archived for an issue; a repo that is ambiguous; gh missing; a size
    that is not a worker label on the repo; -Assign and -Size that disagree; a
    milestone that is not one of its open milestones (the hint lists them); a gh
    write that fails; on a card, any switch but -Assign, a value that is neither
    me nor a size, a size in a Space with no connected GitHub repository (no
    worker labels to read), a size with no current id in the model map, or an
    id no card in current/ carries. With -Seat: -Assign as well (both say who),
    a -Size that is not the seat's family, a card id, no org.json or one the
    reader refuses, an address that names no seat (the hint lists them), a
    position of several seats none or more than one of which serves the Space,
    a pool, a vacant seat, a person's seat other than the owner's (org.json
    keeps a person's name, not a login), a model the map does not know, a
    family that is not a worker label on the repo, and an issue number more
    than one card carries.

.PARAMETER Number
    The issue's number on the Space's repo (a leading # is allowed), or with
    -Assign a card's id or filename.
.PARAMETER Size
    A worker label on the repo -- sonnet, opus or fable in this house.
.PARAMETER Assign
    Who takes it: me, or a size (a worker label).
.PARAMETER Seat
    A seat of the org chart in use, as Staff -Seat names one: <position>.<seat>,
    or <position> alone.
.PARAMETER Milestone
    An open milestone's title.
.PARAMETER Severity
    p1, p2, p3 or p4 -- one at a time; the others are removed. The earlier
    spelling (sev1 to sev4) is read as the same priority; only the new name is written.
.PARAMETER DeepWater
    Add the deep-water label.
.PARAMETER Space
    A declared Space's slug, to write to instead of the one you are in.
.PARAMETER WhatIf
    Print the gh writes and make none.

.EXAMPLE
    {cliPrefix}Route 132 -Size opus -Milestone "Team Agile V1" -Severity p3
.EXAMPLE
    {cliPrefix}Route 140 -DeepWater -WhatIf
.EXAMPLE
    {cliPrefix}Route 4 -Assign me
.EXAMPLE
    {cliPrefix}Route K7M2 -Assign sonnet
.EXAMPLE
    {cliPrefix}Route 132 -Seat team-lead -Severity p2 -Milestone "Team Agile V1"

.NOTES
    PowerShell 5.1 compatible (ASCII dashes only).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $false, Position = 0)]
    [string]$Number,
    [Parameter(Mandatory = $false)]
    [string]$Size,
    [Parameter(Mandatory = $false)]
    [string]$Assign,
    [Parameter(Mandatory = $false)]
    [string]$Seat,
    [Parameter(Mandatory = $false)]
    [string]$Milestone,
    [Parameter(Mandatory = $false)]
    [string]$Severity,
    [Parameter(Mandatory = $false)]
    [switch]$DeepWater,
    [Parameter(Mandatory = $false)]
    [string]$Space,
    [Parameter(Mandatory = $false)]
    [switch]$WhatIf,
    [Parameter(Mandatory = $false)]
    [switch]$Help
)

$repoRoot = Split-Path -Parent $PSScriptRoot

. (Join-Path $PSScriptRoot 'Initialize-CliFallbacks.ps1')

$p = Get-CliPrefix
$usage = "${p}Route <n|id> [-Size <label>] [-Assign me|<size>] [-Seat <position>[.<seat>]] [-Milestone <title>] [-Severity p1|p2|p3|p4] [-DeepWater] [-Space <slug>] [-WhatIf]"

if ($Help) {
    Write-Host ""
    Write-Host "  ${p}Route -- answer triage's three questions for one issue" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  Usage:" -ForegroundColor Yellow
    Write-Host "    $usage"
    Write-Host ""
    Write-Host "  One gh write per switch: a size (a worker label), an assignee, a milestone, a severity, deep-water."
    Write-Host "  -Assign me takes the issue yourself; -Assign <size> is -Size. On a card with no issue behind it,"
    Write-Host "  -Assign me writes one **Assigned:** me line, and -Assign <size> writes (or rewrites) the card's"
    Write-Host "  one Agent line with the size's current model id. -Seat names a seat of the org chart: a model's"
    Write-Host "  seat is its family's -Size write, the owner's is -Assign me, and the issue's card gets one"
    Write-Host "  **Assigned:** <who> (seat <address>) line. -WhatIf prints the writes and makes none."
    Write-Host ""
    return
}

. (Join-Path $PSScriptRoot 'Triage-Rules.ps1')
. (Join-Path $PSScriptRoot 'Resolve-Tracker.ps1')
. (Join-Path $PSScriptRoot 'Invoke-TrackerRead.ps1')
. (Join-Path $PSScriptRoot 'Ritual-Common.ps1')

$row = (Get-P20TriageRow -PackageRoot $repoRoot).Row
$severities = @($row.severities | ForEach-Object { [string]$_ })
$deepLabel = [string]$row.deepWaterLabel
# Each triage label's colour and description, beside its name (ceremonies.json).
$labelDefs = $row.labels

# -- What was asked, before anything is read ------------------------------------
$n = ([string]$Number).Trim().TrimStart('#')
$isNumber = ($n -match '^\d+$')
# -Assign is the one answer a card takes, so with it the argument may be a
# card's id or filename; without it, Route writes an issue and wants a number.
if (-not $isNumber -and -not ($Assign -and $Number)) {
    $what = 'Route needs an issue number.'
    if ($Number) { $what = "'$Number' is not an issue number." }
    Write-CliError -Message $what -Hint "Usage: $usage"
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}
if ($isNumber) { $n = [string]([int64]$n) }
if (-not $Size -and -not $Assign -and -not $Seat -and -not $Milestone -and -not $Severity -and -not $DeepWater) {
    Write-CliError -Message "Nothing to route: give -Size, -Assign, -Seat, -Milestone, -Severity or -DeepWater." `
        -Hint "${p}Triage shows each open issue's answers so far. Usage: $usage"
    exit 2
}
# Who (D-AR10): "me" is its own answer; anything else is a size, checked below
# against the sizes there are.
$meWord = [string](Get-P20Consts).rituals.assignMe
$assignMe = $false
$assignValue = ''
if ($Assign) {
    $assignValue = $Assign.Trim()
    if ($assignValue -ieq $meWord) { $assignMe = $true; $assignValue = $meWord }
}
# -Seat and -Assign both say who takes it, so the two together are refused
# rather than one of them guessed at.
if ($Seat -and $Assign) {
    Write-CliError -Message "-Seat $Seat and -Assign $Assign both say who takes it." `
        -Hint "Give one: -Seat names a seat of the org chart, -Assign names me or a size."
    exit 2
}
$sev = ''
if ($Severity) {
    # The earlier spelling (sev2) names the same severity as the configured one (p2);
    # either way only the configured name is written.
    $sev = Get-P20TriageLabel -Names @($Severity.Trim()) -Wanted $severities -Formerly $row.formerly
    if (-not $sev) {
        Write-CliError -Message "'$Severity' is not a severity." -Hint "One of: $($severities -join ', ')."
        exit 2
    }
}

# -- Which Space ----------------------------------------------------------------
# Scripts/Ritual-Common.ps1 holds the rule, shared with Standup and Triage.
$cfg = $global:P20Config
# A name that is not $space: PowerShell variables are case-insensitive, so
# $space would be the same variable as the -Space PARAMETER above (the
# $help/[switch]$Help trap in AGENTS.md, same shape) and the assignment would
# coerce the resolved object into that parameter's [string] type.
$resolvedSpace = Resolve-P20RitualSpace -Space $Space -Config $cfg
$org = $resolvedSpace.org
$status = $resolvedSpace.status
$projects = $resolvedSpace.projects
$trackerKind = Resolve-P20Tracker -OrgUrl $org

# A CARD is the target when -Assign names one: an id of its own (not a number),
# or any card in a Space whose tracker is not written -- none, or local. An
# Azure DevOps Space is never a target (the board holds the rituals there).
$cardMode = [bool]$Assign -and $trackerKind -ne 'ado' -and (-not $isNumber -or $trackerKind -eq 'none' -or $status -eq 'local')

if (-not $cardMode -and $trackerKind -ne 'github') {
    Write-CliError -Message "Route writes a GitHub issue's labels and milestone, and this Space's tracker is not GitHub." `
        -Hint "Triage and Route are GitHub-only for now; on Azure DevOps, ${p}EditItem changes a work item."
    exit 2
}

# -- A card: one **Assigned:** line for me, one **Agent:** line for a size ------
if ($cardMode) {
    if ($Size -or $Milestone -or $Severity -or $DeepWater) {
        Write-CliError -Message 'A card takes only -Assign: -Size, -Milestone, -Severity and -DeepWater write a GitHub issue.' `
            -Hint "Route the card's issue by its number on a connected GitHub Space, or give -Assign alone."
        exit 2
    }
    . (Join-Path $PSScriptRoot 'Resolve-HubConfig.ps1')
    . (Join-Path $PSScriptRoot 'Resolve-CardName.ps1')
    . (Join-Path $PSScriptRoot 'Set-CardLine.ps1')
    if (-not (Get-Command Get-P20ModelForSize -ErrorAction SilentlyContinue)) {
        . (Join-Path $PSScriptRoot 'Get-PromptFileStatus.ps1')
    }
    $hubRoot = ''
    if ($cfg) { $hubRoot = [string]$cfg.PromptsRoot }
    if (-not (Test-P20HubRoot $hubRoot)) {
        Write-CliError -Message (Get-P20HubMissingMessage $hubRoot)
        exit 2
    }
    $spaceRoot = $hubRoot
    if ($resolvedSpace.promptsFolder) { $spaceRoot = Join-Path $hubRoot ([string]$resolvedSpace.promptsFolder) }
    $currentDir = Join-Path $spaceRoot ([string](Get-P20Consts).folders.current)
    $types = Get-P20WorkItemTypes -Config $cfg
    $resolved = Resolve-P20CardArgument -Argument ([string]$Number).Trim() -Folder $currentDir -WorkItemTypes $types
    $found = @($resolved.Match | Where-Object { $_.Name -like '*.md' })
    if ($resolved.UnknownRepo) {
        Write-P20UnknownRepositoryRefusal -Result $resolved -Argument $Number -Command 'Route'
        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
    }
    if ($found.Count -eq 0) {
        if ($resolved.IsId) {
            Write-CliError -Message "No card with id '$Number' in current/." `
                -Hint "'$Number' has the shape of an ID, and an ID is not a partial name. Run '${p}Status' to see the cards."
        }
        else {
            Write-CliError -Message "No card matching '$Number' in current/." -Hint "Run '${p}Status' to see the cards."
        }
        exit 2
    }
    if ($found.Count -gt 1) {
        Write-CliError -Message "'$Number' matches $($found.Count) cards in current/: $(Format-P20CardMatchList -Result $resolved -Match $found)." `
            -Hint (Get-P20RepositoryHint -Result $resolved -Command 'Route' -Default 'Pass the full filename of the one you mean.')
        exit 2
    }
    if ($resolved.Fuzzy) {
        # A partial name is a convenience in a terminal, said before the write;
        # a caller that cannot read that line (the bridge) is refused.
        if ($env:TOOLKIT_QUIET_STARTUP) {
            Write-CliError -Message "'$Number' is not a card in current/; it matches '$($found[0].Name)' only by partial name." `
                -Hint "Pass the card's id or its full filename."
            exit 2
        }
        Write-Host "Matched '$Number' -> $($found[0].Name)" -ForegroundColor Cyan
    }
    $file = $found[0]

    # The sizes are the repo's worker labels -- the list -Size reads -- and
    # nothing else (D-AR10: no second list). A Space with no connected GitHub
    # repository has no labels to read, so there a card takes -Assign me alone.
    $sizes = @()
    $sizeSource = ''
    if (-not $assignMe) {
        if ($trackerKind -ne 'github' -or $status -eq 'local' -or $status -eq 'archive') {
            Write-CliError -Message "'$Assign' cannot be checked as a size: this Space has no connected GitHub repository, so there are no worker labels to read." `
                -Hint "On a card here -Assign takes $meWord alone. A size is a worker label on a connected GitHub Space's repository."
            exit 2
        }
        $target = Resolve-P20TrackerRepo -OrgUrl $org -Projects $projects -CliPrefix $p
        if ($target.Reason) {
            Write-CliError -Message $target.Reason -Hint $target.Hint
            exit 2
        }
        if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
            Write-CliError -Message 'gh is not installed, so the sizes could not be read and nothing was written.' -Hint 'Install the GitHub CLI and run gh auth login.'
            exit 2
        }
        $got = Invoke-P20TrackerRead 'gh' @('label', 'list', '--repo', $target.Repo, '--limit', ([string](Get-P20Consts).ghReads.labels), '--json', 'name,description')
        $labels = @()
        # Enumerated, as Read-P20RouteJson does below: 5.1's ConvertFrom-Json hands
        # a JSON array on as ONE object, so @(... | ConvertFrom-Json) was an array
        # holding the array, and every size read as one label named all of them.
        if ($got.Code -eq 0) {
            try {
                $parsed = ConvertFrom-Json -InputObject (@($got.Out) -join "`n")
                $labels = @(foreach ($x in $parsed) { if ($null -ne $x) { $x } })
            }
            catch { $labels = @() }
        }
        else {
            $why = @($got.Err | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ }) | Select-Object -First 1
            if (-not $why) { $why = 'gh returned an error' }
            Write-CliError -Message "gh could not read its labels for $($target.Repo): $why" -Hint 'Nothing was written. gh auth status says whether gh is signed in.'
            exit 2
        }
        $sizes = @(Get-P20StandupWorkers -Labels $labels -Prefix ([string](Get-P20Consts).rituals.workerLabelPrefix) | ForEach-Object { [string]$_.label })
        $sizeSource = "the worker labels on $($target.Repo)"
    }
    $value = $meWord
    if (-not $assignMe) {
        $value = @($sizes | Where-Object { $_ -ieq $assignValue }) | Select-Object -First 1
        if (-not $value) {
            $known = @($meWord) + @($sizes)
            Write-CliError -Message "'$Assign' is neither $meWord nor a size." -Hint "-Assign takes one of: $($known -join ', ') ($sizeSource)."
            exit 2
        }
    }
    # Who takes it, on a card (#466): me is the person, on the **Assigned:** line;
    # a size is the model that will work it, on the **Agent:** line -- the size's
    # current id from the model map (a size is a family alias, not an id). The
    # one Agent line is REWRITTEN when the work changes hands; Assigned is left
    # as it is. A size the map has no current id for is refused.
    $assignedStamp = [string](Get-P20Consts).stamps.assigned
    $stamp = $assignedStamp
    $lineValue = $value
    $insertAfter = @()
    if (-not $assignMe) {
        $lineValue = Get-P20ModelForSize -Size $value -PackageRoot $repoRoot
        if (-not $lineValue) {
            $mapFile = [string](Get-P20Consts).models.file
            Write-CliError -Message "'$value' has no current model in $mapFile, so Route cannot say which model works the card, and nothing was written." `
                -Hint "Give the size a current id in ${mapFile}'s current block, or -Assign $meWord."
            exit 2
        }
        $stamp = [string](Get-P20Consts).stamps.agent
        $insertAfter = @('^' + [regex]::Escape($assignedStamp))
    }
    $label = Get-P20CardId -Name $file.Name -Pattern (Get-P20CardIdPattern -WorkItemTypes $types)
    if (-not $label) { $label = $file.Name }
    if ($WhatIf) {
        Write-Output "  [WhatIf] $($file.Name): $stamp $lineValue"
        Write-Output "  [WhatIf] No changes were made."
        exit 0
    }
    $changed = Set-P20CardLine -Path $file.FullName -Stamp $stamp -Value $lineValue -InsertAfter $insertAfter
    $verb = 'Assigned'
    if (-not $assignMe) { $verb = 'Routed' }
    if ($changed) { Write-Output "$verb $label to ${value}: $stamp $lineValue ($($file.Name))." }
    else { Write-Output "$label already says $stamp $lineValue -- nothing written." }
    exit 0
}

if ($status -eq 'local' -or $status -eq 'archive') {
    Write-CliError -Message "This Space is $status, so its tracker is not written." `
        -Hint "Connect it first: ${p}Connect <slug>."
    exit 2
}
$target = Resolve-P20TrackerRepo -OrgUrl $org -Projects $projects -CliPrefix $p
if ($target.Reason) {
    Write-CliError -Message $target.Reason -Hint $target.Hint
    exit 2
}
$repo = $target.Repo
if (-not (Get-Command gh -ErrorAction SilentlyContinue)) {
    Write-CliError -Message 'gh is not installed, so nothing was written.' -Hint 'Install the GitHub CLI and run gh auth login.'
    exit 2
}

# -- The reads that make the answers checkable ----------------------------------
function Invoke-P20RouteGh {
    # One gh call -> @{ ok; out; reason }. stderr's first line is the reason.
    # The call itself is Invoke-P20TrackerRead's; this only shapes its answer.
    param([string[]]$Arguments)
    try { $read = Invoke-P20TrackerRead 'gh' $Arguments }
    catch { return @{ ok = $false; out = ''; reason = "gh did not answer ($($_.Exception.Message))" } }
    $code = $read.Code
    $stdout = @($read.Out) -join "`n"
    $stderr = @($read.Err | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ })
    if ($code -ne 0) {
        $why = 'gh returned an error'
        if ($stderr.Count -gt 0) { $why = $stderr[0] }
        return @{ ok = $false; out = $stdout; reason = $why }
    }
    return @{ ok = $true; out = $stdout; reason = '' }
}

function Read-P20RouteJson {
    param([string[]]$Arguments, [string]$What)
    $got = Invoke-P20RouteGh -Arguments $Arguments
    if (-not $got.ok) {
        Write-CliError -Message "gh could not read $What for ${repo}: $($got.reason)" -Hint 'Nothing was written. gh auth status says whether gh is signed in.'
        exit 2
    }
    try { $parsed = ConvertFrom-Json -InputObject $got.out }
    catch {
        Write-CliError -Message "gh answered with something that is not JSON when asked for $What." -Hint 'Nothing was written.'
        exit 2
    }
    $list = New-Object System.Collections.ArrayList
    foreach ($x in $parsed) { if ($null -ne $x) { [void]$list.Add($x) } }
    return , $list.ToArray()
}

function Read-P20RouteJsonLines {
    # A paginated read, one JSON object a line (`gh api --paginate ... --jq
    # 'map(tojson)[]'`): every page, so a repository past one page is read to its
    # last. Same refusals as Read-P20RouteJson.
    param([string[]]$Arguments, [string]$What)
    $got = Invoke-P20RouteGh -Arguments $Arguments
    if (-not $got.ok) {
        Write-CliError -Message "gh could not read $What for ${repo}: $($got.reason)" -Hint 'Nothing was written. gh auth status says whether gh is signed in.'
        exit 2
    }
    $list = New-Object System.Collections.ArrayList
    foreach ($line in @($got.out -split "`r?`n")) {
        $text = ([string]$line).Trim()
        if (-not $text) { continue }
        try { $one = ConvertFrom-Json -InputObject $text }
        catch {
            Write-CliError -Message "gh answered with something that is not JSON when asked for $What." -Hint 'Nothing was written.'
            exit 2
        }
        if ($null -ne $one) { [void]$list.Add($one) }
    }
    return , $list.ToArray()
}

# -- A seat of the org chart: who takes it, and the issue's card ----------------
# -Seat names a seat as Staff -Seat does (Resolve-P20OrgSeatAddress, one rule),
# in the tree in use. A model's seat routes to its family -- the -Size write; the
# owner's seat is the -Assign me write. The issue's card, where it has one, gets
# the seat on its **Assigned:** line. Everything is read and checked here, before
# any gh write, so a refusal writes nothing.
$seatAddress = ''
$seatFamily = ''
$seatCard = $null
if ($Seat) {
    . (Join-Path $PSScriptRoot 'Resolve-HubConfig.ps1')
    if (-not (Test-Path Function:\Read-P20OrgChart)) { . (Join-Path $PSScriptRoot 'Read-OrgChart.ps1') }
    if (-not (Test-Path Function:\Get-P20ModelInfo)) { . (Join-Path $PSScriptRoot 'Get-PromptFileStatus.ps1') }
    if (-not (Test-Path Function:\Resolve-P20CardArgument)) { . (Join-Path $PSScriptRoot 'Resolve-CardName.ps1') }
    $seatHub = ''
    if ($cfg) { $seatHub = [string]$cfg.PromptsRoot }
    if (-not (Test-P20HubRoot $seatHub)) {
        Write-CliError -Message (Get-P20HubMissingMessage $seatHub)
        exit 2
    }
    $orgFile = Get-P20OrgFileName
    $chart = Read-P20OrgChart -PromptsRoot $seatHub -PackageRoot $repoRoot
    if ($chart.Status -eq 'missing') {
        Write-CliError -Message "There is no $orgFile in the hub, so -Seat $Seat names no seat." `
            -Hint "${p}Staff -Preset S|M|L saves an org from a preset (docs/hub/org.md)."
        exit 2
    }
    if ($chart.Status -ne 'ok') {
        Write-CliError -Message "$($chart.Message)" -Hint "${p}OrgChart says what is wrong with $orgFile; nothing was written."
        exit 2
    }
    # The reader has checked the file; the address is resolved over the tree in
    # use as the file holds it, the shape Staff's own resolution reads.
    $orgDoc = ConvertFrom-Json -InputObject (Get-Content -LiteralPath $chart.Path -Raw -Encoding UTF8)
    $orgTreeId = [string]$chart.ActiveTree
    # Get-P20OrgItems hands its array back whole, so it is enumerated with
    # foreach, never piped (a pipe would see the array as one item).
    $orgTree = $null
    foreach ($candidateTree in (Get-P20OrgItems (Get-P20OrgField $orgDoc 'trees'))) {
        if ((Get-P20OrgText (Get-P20OrgField $candidateTree 'id')) -ceq $orgTreeId) { $orgTree = $candidateTree; break }
    }
    $orgPositions = Get-P20OrgItems (Get-P20OrgField $orgTree 'positions')
    $found = Resolve-P20OrgSeatAddress -Positions $orgPositions -Address $Seat.Trim()
    if ($found.Kind -eq 'several-seats') {
        # A position with a seat per Space: the position alone means the seat
        # that serves the Space being routed.
        $spaceSlug = [string]$resolvedSpace.slug
        $serving = New-Object System.Collections.Generic.List[object]
        foreach ($candidateSeat in (Get-P20OrgItems (Get-P20OrgField $found.Position 'seats'))) {
            if ($spaceSlug -and (Get-P20OrgText (Get-P20OrgField $candidateSeat 'space')) -eq $spaceSlug) { $serving.Add($candidateSeat) }
        }
        if ($serving.Count -eq 1) {
            $found = [pscustomobject]@{ Kind = 'ok'; Position = $found.Position; Seat = $serving[0]; Seats = @() }
        }
        else {
            $why = "none of them serves the Space '$spaceSlug'"
            if ($serving.Count -gt 1) { $why = "$($serving.Count) of them serve the Space '$spaceSlug'" }
            Write-CliError -Message "'$Seat' is a position of $(@($found.Seats).Count) seats in the tree '$orgTreeId', and $why, so it does not say which. Its seats: $(@($found.Seats) -join ', ')." `
                -Hint "Name one as <position>.<seat>: '${p}Route $n -Seat $(@($found.Seats)[0])'."
            exit 2
        }
    }
    if ($found.Kind -eq 'pool') {
        Write-CliError -Message "'$Seat' is a pool in the tree '$orgTreeId': a position with no seats, so there is no seat to route to." `
            -Hint "${p}OrgChart prints the tree; a pool's builders are routed by size (-Size)."
        exit 2
    }
    if ($found.Kind -ne 'ok') {
        $names = New-Object System.Collections.Generic.List[string]
        foreach ($position in $orgPositions) {
            foreach ($candidate in (Get-P20OrgItems (Get-P20OrgField $position 'seats'))) {
                $names.Add((Format-P20OrgSeatAddress (Get-P20OrgText (Get-P20OrgField $position 'id')) (Get-P20OrgText (Get-P20OrgField $candidate 'id'))))
            }
        }
        Write-CliError -Message "'$Seat' is not a seat of the tree '$orgTreeId'." `
            -Hint "Seats: $($names -join ', '). A seat is named <position>.<seat>, or <position> where the position has one seat."
        exit 2
    }
    $seatPositionId = Get-P20OrgText (Get-P20OrgField $found.Position 'id')
    $seatAddress = Format-P20OrgSeatAddress $seatPositionId (Get-P20OrgText (Get-P20OrgField $found.Seat 'id'))
    $isOwnerSeat = -not (Get-P20OrgText (Get-P20OrgField $found.Position 'reportsTo'))
    $seatModel = Get-P20OrgText (Get-P20OrgField $found.Seat 'model')
    $seatPerson = Get-P20OrgText (Get-P20OrgField $found.Seat 'person')
    if ($isOwnerSeat) {
        # The owner's seat is you: the signed-in user, as -Assign me.
        $assignMe = $true
    }
    elseif ($seatModel) {
        # The seat's family, looked up and never parsed: an id's row in the model
        # map, else a family the map's current block names (docs/hub/org.md).
        $info = Get-P20ModelInfo -Id $seatModel -PackageRoot $repoRoot
        if ($info.known) { $seatFamily = [string]$info.family }
        else {
            $currentId = Get-P20ModelForSize -Size $seatModel -PackageRoot $repoRoot
            if ($currentId) { $seatFamily = [string](Get-P20ModelInfo -Id $currentId -PackageRoot $repoRoot).family }
        }
        if (-not $seatFamily) {
            $mapFile = [string](Get-P20Consts).models.file
            Write-CliError -Message "The seat $seatAddress sits '$seatModel', which $mapFile does not know, so it has no family to route to." `
                -Hint "Staff the seat with a model the map knows ('${p}Staff -Seat $seatAddress -Model <family>'), or give the model a row in $mapFile."
            exit 2
        }
        if ($Size -and $Size.Trim() -ine $seatFamily) {
            Write-CliError -Message "-Seat $seatAddress routes to $seatFamily, and -Size $Size disagrees." `
                -Hint "On an issue -Seat writes its family's size: give one of them."
            exit 2
        }
        $Size = $seatFamily
    }
    elseif ($seatPerson) {
        Write-CliError -Message "The seat $seatAddress is $seatPerson's, a person's, and $orgFile keeps a seat's person as a name, not a GitHub login, so Route cannot assign it." `
            -Hint "A seat's 'person' is not an assignee. -Seat routes the owner's seat (as -Assign me) and a model's seat (as its size)."
        exit 2
    }
    else {
        Write-CliError -Message "The seat $seatAddress is vacant: nobody sits in it to take the issue." `
            -Hint "'${p}Staff -Seat $seatAddress -Model <family>' staffs it; ${p}OrgChart prints the tree."
        exit 2
    }
    if ($assignMe -and $Size) {
        # The owner's seat says who; a size beside it says a builder too.
        Write-CliError -Message "-Seat $seatAddress is the owner's seat, and -Size $Size names a builder as well." `
            -Hint "Give one: the owner's seat is -Assign me, a size is a model's seat."
        exit 2
    }

    # The issue's own card -- its number as the card's id, never a partial
    # name -- in current/ or backlog/. None is fine: the issue is routed, and
    # the verb says no line was written. More than one is refused.
    $seatSpaceRoot = $seatHub
    if ($resolvedSpace.promptsFolder) { $seatSpaceRoot = Join-Path $seatHub ([string]$resolvedSpace.promptsFolder) }
    $seatFolders = @(
        (Join-Path $seatSpaceRoot ([string](Get-P20Consts).folders.current)),
        (Join-Path $seatSpaceRoot ([string](Get-P20Consts).folders.backlog))
    )
    $seatTypes = Get-P20WorkItemTypes -Config $cfg
    $seatMatch = Resolve-P20CardArgument -Argument $n -Folder $seatFolders -WorkItemTypes $seatTypes
    $seatCards = @($seatMatch.Match | Where-Object { $_.Name -like '*.md' })
    if ($seatCards.Count -gt 1) {
        Write-Host "Cards carrying #${n}:" -ForegroundColor Yellow
        $seatCards | ForEach-Object { Write-Host "  $($_.Name)" }
        Write-CliError -Message "#$n is carried by $($seatCards.Count) cards in current/ and backlog/, so -Seat does not know which to write." `
            -Hint 'Nothing was written. A card has one file; move or archive the one that is not in play.'
        exit 2
    }
    if ($seatCards.Count -eq 1) { $seatCard = $seatCards[0] }
}

# -Assign <size> on an issue IS the -Size write (D-AR10, D-TA3: the label is the size).
if ($Assign -and -not $assignMe) {
    if ($Size -and $Size.Trim() -ine $assignValue) {
        Write-CliError -Message "-Assign $assignValue and -Size $Size disagree." -Hint "On an issue -Assign <size> is the -Size write: give one of them."
        exit 2
    }
    $Size = $assignValue
}

$sizeLabel = ''
$otherSizes = @()
if ($Size) {
    $labels = Read-P20RouteJson -What 'its labels' -Arguments @('label', 'list', '--repo', $repo, '--limit', ([string](Get-P20Consts).ghReads.labels), '--json', 'name,description')
    $workers = @(Get-P20StandupWorkers -Labels $labels -Prefix ([string](Get-P20Consts).rituals.workerLabelPrefix))
    $match = @($workers | Where-Object { [string]$_.label -ieq $Size.Trim() }) | Select-Object -First 1
    if (-not $match) {
        $known = @($workers | ForEach-Object { [string]$_.label })
        $hint = "A size is a worker label: one whose description starts '$((Get-P20Consts).rituals.workerLabelPrefix)'. $repo has none."
        if ($known.Count -gt 0) { $hint = "Sizes on ${repo}: $($known -join ', ')." }
        $what = "'$Size' is not a worker label on $repo."
        if ($seatFamily) { $what = "The seat $seatAddress routes to $seatFamily, and '$Size' is not a worker label on $repo." }
        Write-CliError -Message $what -Hint $hint
        exit 2
    }
    $sizeLabel = [string]$match.label
    $otherSizes = @($workers | ForEach-Object { [string]$_.label } | Where-Object { $_ -cne $sizeLabel })
}
# The owner's seat takes the issue from every builder: its one write removes
# every size, as a model's seat's write removes you. So a seat that changes
# hands leaves one answer on the tracker, never two.
$allSizes = @()
if ($seatAddress -and $assignMe) {
    $labels = Read-P20RouteJson -What 'its labels' -Arguments @('label', 'list', '--repo', $repo, '--limit', ([string](Get-P20Consts).ghReads.labels), '--json', 'name,description')
    $allSizes = @(Get-P20StandupWorkers -Labels $labels -Prefix ([string](Get-P20Consts).rituals.workerLabelPrefix) | ForEach-Object { [string]$_.label })
}

$milestoneTitle = ''
if ($Milestone) {
    $rows = Read-P20RouteJsonLines -What 'its milestones' -Arguments @('api', '--method', 'GET', '--paginate', "repos/$repo/milestones", '-f', 'state=open', '-F', 'per_page=100', '--jq', 'map(tojson)[]')
    $titles = @($rows | ForEach-Object { [string]$_.title } | Where-Object { $_ })
    $milestoneTitle = @($titles | Where-Object { $_ -ieq $Milestone.Trim() }) | Select-Object -First 1
    if (-not $milestoneTitle) {
        $hint = "$repo has no open milestone. Make one on GitHub first."
        if ($titles.Count -gt 0) { $hint = "Open milestones on ${repo}: $($titles -join '; ')." }
        Write-CliError -Message "No open milestone '$Milestone' on $repo." -Hint $hint
        exit 2
    }
}

# -- The triage labels: which the repo lacks, which the issue carries -----------
# A label that is not on the repo cannot be added to an issue, so a severity or
# deep-water mark the repo lacks is created first -- from ceremonies.json's own
# definition, and only those. One that the setting names without a definition is
# refused. What is removed is only what the issue carries, so a label the repo
# does not have is never asked of gh.
$repoLabelNames = @()
$issueSeverities = @()
if ($sev -or $DeepWater) {
    if ($null -eq $labels) {
        $labels = Read-P20RouteJson -What 'its labels' -Arguments @('label', 'list', '--repo', $repo, '--limit', ([string](Get-P20Consts).ghReads.labels), '--json', 'name,description')
    }
    $repoLabelNames = @($labels | ForEach-Object { [string]$_.name })
}
if ($sev) {
    $issueRead = Read-P20RouteJson -What "#$n's labels" -Arguments @('issue', 'view', $n, '--repo', $repo, '--json', 'labels')
    $carried = @()
    if ($issueRead.Count -gt 0 -and $null -ne $issueRead[0].labels) { $carried = @($issueRead[0].labels | ForEach-Object { [string]$_.name }) }
    # Every severity the issue carries in either spelling goes, but the one being added.
    $issueSeverities = @($carried | Where-Object { $name = $_; $name -ine $sev -and (Get-P20TriageLabel -Names @($name) -Wanted $severities -Formerly $row.formerly) })
}
$creates = New-Object System.Collections.ArrayList
function Add-P20LabelCreate {
    param([string]$Name)
    if (@($repoLabelNames | Where-Object { $_ -ieq $Name }).Count -gt 0) { return }
    $def = $null
    if ($null -ne $labelDefs -and $labelDefs.PSObject.Properties[$Name]) { $def = $labelDefs.$Name }
    if ($null -eq $def) {
        Write-CliError -Message "The label '$Name' is not on $repo, and Route creates only the triage labels it has a definition for." `
            -Hint "Nothing was written. Create '$Name' on $repo, or add its colour and description under triage.labels in Config/ceremonies.json."
        exit 2
    }
    [void]$creates.Add(@{
            What = "label $Name created"
            Name = $Name
            Args = [string[]]@('label', 'create', $Name, '--repo', $repo, '--color', [string]$def.color, '--description', [string]$def.description)
        })
}

# -- The writes: one per switch -------------------------------------------------
$writes = New-Object System.Collections.ArrayList
$base = @('issue', 'edit', $n, '--repo', $repo)
if ($sizeLabel) {
    $w = $base + @('--add-label', $sizeLabel)
    if ($otherSizes.Count -gt 0) { $w += @('--remove-label', ($otherSizes -join ',')) }
    # A model's seat is the builder's, so it takes the issue off you: gh, like
    # --remove-label, removes an assignee who is not there without complaint.
    if ($seatAddress) { $w += @('--remove-assignee', '@me') }
    [void]$writes.Add(@{ What = "size $sizeLabel"; Args = [string[]]$w })
}
if ($assignMe) {
    # You take it: the assignee is gh's own @me, the signed-in user.
    $w = $base + @('--add-assignee', '@me')
    if ($allSizes.Count -gt 0) { $w += @('--remove-label', ($allSizes -join ',')) }
    [void]$writes.Add(@{ What = 'assignee @me'; Args = [string[]]$w })
}
if ($milestoneTitle) {
    [void]$writes.Add(@{ What = "milestone '$milestoneTitle'"; Args = [string[]]($base + @('--milestone', $milestoneTitle)) })
}
if ($sev) {
    Add-P20LabelCreate -Name $sev
    $w = $base + @('--add-label', $sev)
    if ($issueSeverities.Count -gt 0) { $w += @('--remove-label', ($issueSeverities -join ',')) }
    [void]$writes.Add(@{ What = "severity $sev"; Args = [string[]]$w })
}
if ($DeepWater) {
    Add-P20LabelCreate -Name $deepLabel
    [void]$writes.Add(@{ What = $deepLabel; Args = [string[]]($base + @('--add-label', $deepLabel)) })
}
# Each creation runs just before the first write that uses its label.
$ordered = New-Object System.Collections.ArrayList
foreach ($w in $writes) {
    foreach ($c in @($creates | Where-Object { $w.Args -contains $_.Name })) {
        if (-not $ordered.Contains($c)) { [void]$ordered.Add($c) }
    }
    [void]$ordered.Add($w)
}
$writes = $ordered

function Format-P20GhLine {
    param([string[]]$Arguments)
    $parts = @('gh') + @($Arguments | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } })
    return ($parts -join ' ')
}

$twoMoves = ''
if ($DeepWater -and $sizeLabel -cne 'fable') {
    $twoMoves = "Deep water gets two moves: assign Fable (${p}Route $n -Size fable) or split it into sized issues, each a sub-issue of #$n (${p}NewItem -Parent $n -Title <text>)."
}

# On stage: after the reads, before the writes and in -WhatIf -- one line
# when the repository is public. The reads above are unchanged and come first.
. (Join-Path $PSScriptRoot 'Get-RepoVisibility.ps1')
Write-P20PublicLine -Repo $repo

# The line the issue's card gets with -Seat: who takes it -- the size label as
# the tracker spells it, or me -- and the seat, which the readers split off by
# consts.json regex.assignedSeat.
$seatStamp = [string](Get-P20Consts).stamps.assigned
$seatValue = ''
if ($seatAddress) {
    $seatWho = $meWord
    if ($sizeLabel) { $seatWho = $sizeLabel }
    $seatValue = "$seatWho (seat $seatAddress)"
}

if ($WhatIf) {
    foreach ($w in $writes) { Write-Output "  [WhatIf] $(Format-P20GhLine $w.Args)" }
    if ($seatCard) { Write-Output "  [WhatIf] $($seatCard.Name): $seatStamp $seatValue" }
    elseif ($seatAddress) { Write-Output "  [WhatIf] No card carries #$n in current/ or backlog/, so no $seatStamp line would be written." }
    Write-Output "  [WhatIf] No changes were made."
    if ($twoMoves) { Write-Output $twoMoves }
    exit 0
}

$done = New-Object System.Collections.ArrayList
foreach ($w in $writes) {
    $got = Invoke-P20RouteGh -Arguments $w.Args
    if (-not $got.ok) {
        $hint = 'Nothing was written.'
        if ($done.Count -gt 0) {
            $hint = "Written before it: $($done -join ', '). The rest was not tried."
            if ($seatCard) { $hint += " The $((Get-P20Consts).stamps.assigned) line on $($seatCard.Name) was not written." }
        }
        $failed = "gh did not write the $($w.What) on #${n}: $($got.reason)"
        if ($w.Name -and $w.Args[0] -eq 'label') { $failed = "gh could not create the label $($w.Name) on ${repo}: $($got.reason)" }
        Write-CliError -Message $failed -Hint $hint
        exit 2
    }
    [void]$done.Add($w.What)
}

Write-Output "Routed #$n on ${repo}: $($done -join ', ')."
if ($seatAddress) {
    if ($seatCard) {
        if (-not (Test-Path Function:\Set-P20CardLine)) { . (Join-Path $PSScriptRoot 'Set-CardLine.ps1') }
        $changed = Set-P20CardLine -Path $seatCard.FullName -Stamp $seatStamp -Value $seatValue
        if ($changed) { Write-Output "Wrote $seatStamp $seatValue on $($seatCard.Name)." }
        else { Write-Output "$($seatCard.Name) already says $seatStamp $seatValue -- nothing written." }
    }
    else {
        Write-Output "No card carries #$n in current/ or backlog/, so no $seatStamp line was written."
    }
}
if ($twoMoves) { Write-Output $twoMoves }
exit 0
