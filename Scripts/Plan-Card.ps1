<#
.SYNOPSIS
    Plans a card into a release, a sprint, or both -- the write side of a card's two
    planning lines.
.DESCRIPTION
    A card carries its release and its sprint on two footer lines, each its own
    (docs/hub/cards.md, "Milestone and sprint: two lines"): the release line and
    `**Sprint:**`. -Milestone writes the first, -Sprint the second, through
    `Set-P20CardLine`: a line is replaced in place if the card already carries one, or
    inserted directly above `**Created:**` if not. A card can be in both at once. The
    -Milestone switch keeps its older name.

    The release line a card gets for the first time is `**Release:**`. A card written
    before that carries `**Milestone:**`, the line's older name: it is read forever
    (Get-P20CardReleaseLine) and edited where it is -- a write replaces that line in
    place and never adds a second -- so no card is migrated.

    Before the two were separate, ONE `**Sprint:**` line held a sprint OR a release, and
    a card with no release line still reads its release from that line
    (Get-P20CardMilestone) -- files outlive their templates. So each write keeps the OTHER
    reading as it was:

      - -Milestone never touches the sprint line;
      - -Sprint on a card with no milestone line first writes one carrying the release
        the card read before -- its old sprint line's value, or `(none)` -- so setting a
        sprint never moves a card out of (or into) a release;
      - a write that leaves both readings as they were writes nothing.

    A release is also an ORDER: one small file per release,
    `<Space>/releases/<slug>.md` (docs/hub/milestones.md), whose `## Order` bullets
    are the rank. A hub written before the folder had that name keeps its files in
    `<Space>/milestones/`, read forever: an existing file is edited where it is
    (Select-P20ReleaseOrderFile), and only a new one goes in releases/. This verb is
    that file's one writer. -Milestone appends the card's id to the bottom of its
    release's order (creating the file in releases/ if there is none) and takes it out of the order of the
    release it left; -Remove takes it out of the order with the line;
    -Rank top|up|down|<n> moves it within its release's order, one line removed and one inserted, and never touches a
    card. On an Azure DevOps Space the board keeps the order: -Rank refuses and no
    order file is written.

    -Remove takes the card out of both, deleting both lines -- what -Remove always did
    to the one line. -Remove -Only Milestone or -Remove -Only Sprint takes it out of one
    and keeps the other reading as it was, by the same rule.

    Sprints and releases are opt-in at every grain (AGENTS.md): no card is forced into
    one. The title is written WHOLE, verbatim -- never truncated. (The agent's card model
    shortens the sprint to ~20 characters for board display; that is a display-time
    shortening of what it reads, not something this verb does.)

    This is purely a LOCAL, card-side write. It never touches the tracker: the existing
    `-Sprint` switch on `NewItem` / `EditItem` is a different thing entirely -- it sets a
    milestone on the work item itself, through `gh` / `az`. This verb writes lines in one
    file and calls nothing else.

    A card is looked for in current/ and backlog/, and never pulled into play: a backlog
    card's whole value is being planned into a release BEFORE it is pulled into play, so
    this verb writes the lines exactly where the card already sits.
.PARAMETER Card
    The card's ID, or its filename. An ID matches that id and no other.
.PARAMETER Milestone
    The release title, written whole into the card's release line -- `**Release:**`,
    or the `**Milestone:**` line an older card already carries. Goes with -Sprint; not with
    -Remove.
.PARAMETER Sprint
    The sprint title, written whole into `**Sprint:**`. Goes with -Milestone; not with
    -Remove.
.PARAMETER Rank
    Move the card within its release's order: top, up, down, or a position
    counted from 1 among the cards the order ranks. A card the order does not list
    yet joins it at the bottom first. Refuses on a card with no release, and on
    an Azure DevOps Space.
.PARAMETER Remove
    Take the card out of its release and its sprint -- both lines are deleted. With
    -Only, out of one of them.
.PARAMETER Only
    With -Remove: `Milestone` (the release line) or `Sprint`, the one line to take the card out of.
.EXAMPLE
    {cliPrefix}Plan K7M2 -Milestone "M2 -- 1.2.0"
    {cliPrefix}Plan K7M2 -Sprint "Sprint 9"
    {cliPrefix}Plan K7M2 -Rank top
    {cliPrefix}Plan K7M2 -Remove -Only Sprint
    {cliPrefix}Plan K7M2 -Remove
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [string]$Card,

    [string]$Milestone,

    [string]$Sprint,

    [string]$Rank,

    [switch]$Remove,

    [string]$Only,

    [switch]$Help
)

. (Join-Path $PSScriptRoot 'Initialize-CliFallbacks.ps1')

if ($Help) {
    $p = Get-CliPrefix
    Write-Host ""
    Write-Host "  ${p}Plan <id|file> -Milestone ""<title>""   Plan the card into a release" -ForegroundColor Cyan
    Write-Host "  ${p}Plan <id|file> -Sprint ""<title>""      Put the card in a sprint (with -Milestone, both at once)" -ForegroundColor Cyan
    Write-Host "  ${p}Plan <id|file> -Rank top|up|down|<n>   Move it within its release's order" -ForegroundColor Cyan
    Write-Host "  ${p}Plan <id|file> -Remove                 Take it out of its release and its sprint" -ForegroundColor Cyan
    Write-Host "  ${p}Plan <id|file> -Remove -Only Sprint    Take it out of one (-Only Milestone for the release), keep the other" -ForegroundColor Cyan
    Write-Host "  ${p}Plan -Help                             Show this help" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  Writes the card's release and sprint, its Release and Sprint footer lines, each" -ForegroundColor Gray
    Write-Host "  its own, through Set-P20CardLine. An older card's Milestone line is its release" -ForegroundColor Gray
    Write-Host "  line, edited in place. A card with no release line reads its release" -ForegroundColor Gray
    Write-Host "  from its Sprint line, as it always did; -Sprint keeps that release on its own line." -ForegroundColor Gray
    Write-Host "  Titles are written whole, never truncated. This never touches the tracker --" -ForegroundColor Gray
    Write-Host "  NewItem / EditItem have their own -Sprint, which sets a milestone through gh / az." -ForegroundColor Gray
    Write-Host "  Found in current/ or backlog/, and never pulled into play: a backlog card is" -ForegroundColor Gray
    Write-Host "  planned into a release before it is ever pulled into play." -ForegroundColor Gray
    Write-Host "  A release's order is one file, releases/<slug>.md beside current/ (an older" -ForegroundColor Gray
    Write-Host "  hub's milestones/<slug>.md is edited where it is): -Milestone adds the card at" -ForegroundColor Gray
    Write-Host "  its bottom, -Rank moves it, -Remove takes it out. On an Azure" -ForegroundColor Gray
    Write-Host "  DevOps Space the board keeps the order: -Rank refuses, and no order file is written." -ForegroundColor Gray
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
. (Join-Path $PSScriptRoot 'Set-CardLine.ps1')
. (Join-Path $PSScriptRoot 'Move-CardFolder.ps1')
. (Join-Path $PSScriptRoot 'Get-MilestoneOrder.ps1')
# A release is its version: the order file of 1.9.0 is v1.9.0's (Select-P20PlanOrderFile).
if (-not (Test-Path Function:\Select-P20PlanOrderFile)) { . (Join-Path $PSScriptRoot 'Read-Releases.ps1') }

$p = Get-CliPrefix

if (-not $Card) {
    Write-CliError -Message "no card given." `
        -Hint "Pass the card's ID or filename and a release: '${p}Plan <id> -Milestone ""M2""'. '${p}Status' lists the cards."
    exit 2  # stated refusal
}

$which = ''
if ($PSBoundParameters.ContainsKey('Only')) {
    if (-not $Remove) {
        Write-CliError -Message "'-Only' goes with '-Remove'." `
            -Hint "'${p}Plan <id> -Remove -Only Milestone' or '-Only Sprint' takes the card out of one of the two."
        exit 2  # stated refusal
    }
    $which = @('Milestone', 'Sprint') | Where-Object { $_ -ieq $Only } | Select-Object -First 1
    if (-not $which) {
        Write-CliError -Message "'-Only $Only' is not a line Plan writes." `
            -Hint "Pass '-Only Milestone' or '-Only Sprint'; '-Remove' alone takes the card out of both."
        exit 2  # stated refusal
    }
}

if (-not $Milestone -and -not $Sprint -and -not $Remove -and -not $Rank) {
    Write-CliError -Message "no release or sprint given." `
        -Hint "Pass '-Milestone ""<title>""' (the release) or '-Sprint ""<title>""' (or both) to plan the card, '-Rank top|up|down|<n>' to move it in its release's order, or '-Remove' to take it out of them."
    exit 2  # stated refusal
}
if ($Rank -and $Remove) {
    Write-CliError -Message "'-Rank' and '-Remove' do not go together." `
        -Hint "'-Remove' takes the card out of its release and its order; '-Rank' moves it within the order."
    exit 2  # stated refusal
}
if ($PSBoundParameters.ContainsKey('Rank') -and "$Rank".Trim() -notmatch '^(?i:top|up|down|[1-9][0-9]*)$') {
    Write-CliError -Message "'-Rank $Rank' is not a place in an order." `
        -Hint "Pass '-Rank top', '-Rank up', '-Rank down' or a position counted from 1, as in '-Rank 3'."
    exit 2  # stated refusal
}
if (($Milestone -or $Sprint) -and $Remove) {
    Write-CliError -Message "'-Remove' and '-Milestone' / '-Sprint' do not go together." `
        -Hint "Plan the card into a release or a sprint, or take it out of one -- not both in the same call."
    exit 2  # stated refusal
}
$folders = Get-PromptFolders
$backlogDir = Get-P20BacklogFolder -Folders $folders
$types = Get-P20WorkItemTypes -Config $cfg

# current/ and backlog/: a card is planned into a release wherever it already sits -- a
# backlog card is never pulled into play by this verb, because being planned before being
# pulled into play is the whole point (AGENTS.md: a backlog card's value is being planned).
# -AllowPath: a card's full path is that card, whichever Space is active.
$cardPattern = Get-P20CardIdPattern -WorkItemTypes $types
$resolved = Resolve-P20CardArgument -Argument $Card -Folder @($folders.Current, $backlogDir) -WorkItemTypes $types -AllowPath -PromptsRoot $promptsRoot
$found = @($resolved.Match | Where-Object { Test-P20CardFileName -Name $_.Name -Pattern $cardPattern })
if ($resolved.UnknownRepo) {
    Write-P20UnknownRepositoryRefusal -Result $resolved -Argument $Card -Command 'Plan'
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}
if ($found.Count -eq 0) {
    if ($resolved.IsId) {
        Write-CliError -Message "No card with id '$Card' in current/ or backlog/." `
            -Hint "'$Card' has the shape of an ID, and an ID is not a partial name. A card in archive/ is already Done. Run '${p}Status' to see the cards."
    }
    else {
        Write-CliError -Message "No card matching '$Card' in current/ or backlog/." -Hint "Run '${p}Status' to see the cards."
    }
    exit 2  # stated refusal
}
if ($found.Count -gt 1) {
    Write-CliError -Message "'$Card' matches $($found.Count) cards: $(Format-P20CardMatchList -Result $resolved -Match $found)." `
        -Hint (Get-P20RepositoryHint -Result $resolved -Command 'Plan' -Default "Pass the full filename of the one you mean.")
    exit 2  # stated refusal
}

$file = $found[0]
$c = Get-P20Consts
$sprintStamp = [string]$c.stamps.sprint
# What a milestone line says when the card is in no milestone and its sprint line must
# not be read as one -- a placeholder, which every reader reads as none.
$noMilestone = '(none)'
$label = Get-P20CardId -Name $file.Name -Pattern $cardPattern
if (-not $label) { $label = $file.Name }

# A milestone's order lives beside the card folders of the card's own Space.
$spaceDir = Split-Path (Split-Path $file.FullName -Parent) -Parent

# On an Azure DevOps Space the board owns the order, and ToolKit keeps none: -Rank
# refuses, and no order file is written by any switch (docs/hub/milestones.md).
# The rule is the card's own Space's, because the order is written beside it: a
# path into another Space reads that Space's tracker, not the active one's.
$cardOrg = [string]$cfg.Org
$cardFolder = Split-Path $spaceDir -Leaf
foreach ($space in @($cfg.Spaces)) {
    if (-not $space) { continue }
    $folder = [string]$space.promptsFolder
    if (-not $folder) { $folder = [string]$space.slug }
    if ($folder -and [string]::Equals((Split-Path $folder -Leaf), $cardFolder, [System.StringComparison]::OrdinalIgnoreCase)) {
        $cardOrg = [string]$space.org
        break
    }
}
$keepsOrder = (Resolve-P20Tracker -OrgUrl $cardOrg) -ne 'ado'
if ($Rank -and -not $keepsOrder) {
    Write-CliError -Message "ranking lives in Azure DevOps; ${p}MyWork lists what is assigned to you." `
        -Hint "On an Azure DevOps Space the board keeps a release's order. '${p}Plan <id> -Milestone' still writes the card's line."
    exit 2  # stated refusal
}
$cardId = Get-P20CardId -Name $file.Name -Pattern $cardPattern

function Get-OrderPath {
    # The release's order file by the one rule (Select-P20ReleaseOrderFile), matched by
    # version where the title is a release tag (Select-P20PlanOrderFile: 1.9.0 finds
    # releases/v1-9-0.md): the one in releases/ or the older milestones/ whose heading names
    # it, edited where it is; else where a new one goes, releases/<slug>.md -- and whether a file at the
    # slug names a DIFFERENT release, or names none (no heading).
    param([string]$Title)
    $slug = ConvertTo-P20MilestoneSlug $Title
    $found = Select-P20PlanOrderFile -Files (Get-P20ReleaseOrderCandidates -SpaceDir $spaceDir -Title $Title) -Title $Title
    $path = if ($found.Key) { Join-Path $spaceDir $found.Key } else { '' }
    return @{ Slug = $slug; Key = [string]$found.Key; Path = $path; Exists = $found.Exists; Other = $found.Other; OtherKey = $found.OtherKey }
}

function Assert-OrderHasHeading {
    # A file at the release's slug with no '# ' heading is taken, and no reader would find the
    # order in it: refuse, naming it, before anything is written.
    param([string]$Title)
    $o = Get-OrderPath $Title
    if ($o.OtherKey -and -not $o.Other) {
        Write-CliError -Message "$($o.OtherKey) has no '# ' heading, so it is not read as the order of '$Title'." `
            -Hint "A release's order file is matched by its heading. Add '# $Title' to that file, or move it aside, then plan the card again."
        exit 2  # stated refusal
    }
}

function Update-Order {
    # The one write of a milestone's order: Add, Remove or Move the card's id.
    # Returns $true when the file changed. An unchanged file is not written.
    param([string]$Title, [string]$Action, [string]$To = '', [string[]]$Live = @())
    $o = Get-OrderPath $Title
    if (-not $o.Path -or $o.OtherKey) { return $false }
    if (Test-Path -LiteralPath $o.Path) {
        $text = [System.IO.File]::ReadAllText($o.Path)
        $next = Edit-P20MilestoneOrderText -Text $text -Id $cardId -Action $Action -To $To -Live $Live
        if ($next -ceq $text) { return $false }
        Write-CardText -Path $o.Path -Content $next
        return $true
    }
    if ($Action -eq 'Remove') { return $false }
    New-Item -ItemType Directory -Path (Split-Path $o.Path -Parent) -Force | Out-Null
    Write-CardText -Path $o.Path -Content (New-P20MilestoneOrderText -Title $Title -Id $cardId) -New
    return $true
}

function Read-PlanState {
    # The card's two readings now, whether it carries its own release line, and the
    # label that line has -- Release, or an older card's Milestone, which a write
    # edits in place -- else Release, the label a first write gives.
    param([string]$Path)
    $text = [System.IO.File]::ReadAllText($Path)
    $line = Get-P20CardReleaseLine $text
    return @{
        Milestone    = (Get-P20CardMilestone $text)
        Sprint       = (Get-P20CardSprint $text)
        HasMilestone = $line.Present
        Stamp        = $line.Stamp
        HasSprint    = (Get-P20CardLineValue -Content $text -Stamp $sprintStamp).Present
    }
}

function Remove-ReleaseLines {
    # Out of its release: every release line goes -- a Release line and an older
    # Milestone line both, so neither is left to be read. $true when one went.
    param([string]$Path)
    $gone = $false
    foreach ($stamp in @([string]$c.stamps.release, [string]$c.stamps.milestone)) {
        if (Set-P20CardLine -Path $Path -Stamp $stamp -Remove) { $gone = $true }
    }
    return $gone
}

$changed = $false
$state = Read-PlanState $file.FullName
$milestoneBefore = $state.Milestone

# A refusal is decided before anything is written.
if ($keepsOrder -and $cardId) {
    if ($Milestone) {
        $o = Get-OrderPath $Milestone
        if (-not $o.Slug) {
            Write-CliError -Message "'$Milestone' has no letter or digit to name its order file with." `
                -Hint "Give the release a title with a word in it."
            exit 2  # stated refusal
        }
        if ($o.OtherKey -and $o.Other) {
            Write-CliError -Message "$($o.OtherKey) is the order of '$($o.Other)', not '$Milestone'." `
                -Hint "Two release titles slug to the same file. Rename one release, on its cards and in that file's heading."
            exit 2  # stated refusal
        }
        Assert-OrderHasHeading $Milestone
    }
    # Every mode that would touch an order file refuses on a headingless one, before any write:
    # the release the card leaves, and the one a rank moves it in.
    if ($state.Milestone -and ($Remove -or $Milestone) -and (-not $Remove -or $which -ne 'Sprint') -and ($Milestone -cne $state.Milestone) `
            -and -not ($Milestone -and (Test-P20OrderMember -Line $Milestone -Title $state.Milestone))) {
        Assert-OrderHasHeading $state.Milestone
    }
    if ($Rank) {
        $rankTitle = if ($Milestone) { $Milestone } else { $state.Milestone }
        if ($rankTitle) { Assert-OrderHasHeading $rankTitle }
    }
    if ($Rank -and -not $Milestone -and -not $state.Milestone) {
        Write-CliError -Message "$label carries no release, so it is in no order to rank." `
            -Hint "Plan it into one first: '${p}Plan $label -Milestone ""<title>""', then '${p}Plan $label -Rank $Rank'."
        exit 2  # stated refusal
    }
}
if ($Rank -and -not $cardId) {
    Write-CliError -Message "$($file.Name) carries no card id, so it cannot stand in an order." `
        -Hint "An order lists cards by id; rename the file to the card's id shape, or plan a card that has one."
    exit 2  # stated refusal
}

function Sync-Order {
    # The card's milestone moved from $milestoneBefore to what it reads now: its id
    # leaves the old order and joins the new one at the bottom. -Milestone also adds
    # a card that already named the milestone, so an unranked card joins its order.
    if (-not $keepsOrder -or -not $cardId) { return }
    $now = (Read-PlanState $file.FullName).Milestone
    # The same plan in the other spelling (1.9.0 for v1.9.0) leaves the order alone: the id keeps its rank.
    $samePlan = ($milestoneBefore -and $now -and (Test-P20OrderMember -Line $now -Title $milestoneBefore))
    if ($milestoneBefore -and $milestoneBefore -cne $now -and -not $samePlan) {
        if (Update-Order -Title $milestoneBefore -Action Remove) {
            Write-Host "[+] $label left $milestoneBefore's order. ($((Get-OrderPath $milestoneBefore).Key))" -ForegroundColor Green
        }
    }
    if ($now -and (($now -cne $milestoneBefore -and -not $samePlan) -or $Milestone)) {
        if (Update-Order -Title $now -Action Add) {
            Write-Host "[+] $label is at the bottom of $now's order. ($((Get-OrderPath $now).Key))" -ForegroundColor Green
        }
    }
}

if ($Remove) {
    if (-not $which) {
        # Out of both: the two lines go, as the one line always went.
        if (Set-P20CardLine -Path $file.FullName -Stamp $sprintStamp -Remove) { $changed = $true }
        if (Remove-ReleaseLines $file.FullName) { $changed = $true }
        if ($changed) { Write-Host "[+] $label is out of its release and sprint. ($($file.Name))" -ForegroundColor Green }
        else { Write-Host "$label carries no release or sprint -- nothing written." -ForegroundColor Gray }
    }
    elseif ($which -eq 'Milestone') {
        if ($state.Milestone) {
            # A sprint line stays, and must not be read as the milestone: a placeholder
            # line says none. With no sprint either, the line simply goes.
            if ($state.Sprint) { $changed = Set-P20CardLine -Path $file.FullName -Stamp $state.Stamp -Value $noMilestone }
            else { $changed = Remove-ReleaseLines $file.FullName }
        }
        if ($changed) { Write-Host "[+] $label is out of its release. ($($file.Name))" -ForegroundColor Green }
        else { Write-Host "$label carries no release -- nothing written." -ForegroundColor Gray }
    }
    else {
        if ($state.HasSprint) {
            # The milestone an old card read from this line stays, on its own line.
            if (-not $state.HasMilestone -and $state.Milestone) {
                [void](Set-P20CardLine -Path $file.FullName -Stamp $state.Stamp -Value $state.Milestone)
            }
            $changed = Set-P20CardLine -Path $file.FullName -Stamp $sprintStamp -Remove
            # A placeholder milestone line was only there to keep the sprint line from
            # reading as a milestone; with the sprint gone, it goes too.
            $after = Read-PlanState $file.FullName
            if ($after.HasMilestone -and -not $after.Milestone) {
                [void](Remove-ReleaseLines $file.FullName)
            }
        }
        if ($changed) { Write-Host "[+] $label is out of its sprint. ($($file.Name))" -ForegroundColor Green }
        else { Write-Host "$label carries no sprint -- nothing written." -ForegroundColor Gray }
    }
    Sync-Order
    exit 0
}

if ($Milestone) {
    if ($state.Milestone -ceq $Milestone) {
        Write-Host "$label is already planned into $Milestone -- nothing written." -ForegroundColor Gray
    }
    else {
        [void](Set-P20CardLine -Path $file.FullName -Stamp $state.Stamp -Value $Milestone)
        Write-Host "[+] $label is planned into $Milestone. ($($file.Name))" -ForegroundColor Green
    }
    $state = Read-PlanState $file.FullName
}
if ($Sprint) {
    if ($state.Sprint -ceq $Sprint) {
        Write-Host "$label is already in sprint $Sprint -- nothing written." -ForegroundColor Gray
    }
    else {
        # A card with no milestone line reads its milestone from the sprint line: keep
        # what it read on a line of its own before the sprint line changes under it.
        if (-not $state.HasMilestone -and $state.Milestone -cne $Sprint) {
            $keep = $state.Milestone
            if (-not $keep) { $keep = $noMilestone }
            [void](Set-P20CardLine -Path $file.FullName -Stamp $state.Stamp -Value $keep)
        }
        [void](Set-P20CardLine -Path $file.FullName -Stamp $sprintStamp -Value $Sprint)
        Write-Host "[+] $label is in sprint $Sprint. ($($file.Name))" -ForegroundColor Green
    }
}
Sync-Order

if ($Rank) {
    # Positions count the cards the order ranks; the members are the Space's open
    # cards that name this milestone -- a stale line is never a step.
    $title = (Read-PlanState $file.FullName).Milestone
    $members = @(Get-P20SpaceOpenCards -SpaceDir $spaceDir -WorkItemTypes $types | Where-Object { Test-P20OrderMember ([string]$_.Milestone) $title } | ForEach-Object { [string]$_.Id })
    $o = Get-OrderPath $title
    $moved = Update-Order -Title $title -Action Move -To $Rank.Trim() -Live $members
    $text = ''
    if (Test-Path -LiteralPath $o.Path) { $text = [System.IO.File]::ReadAllText($o.Path) }
    $read = Get-P20MilestoneOrder -Text $text -Title $title -Cards @(Get-P20SpaceOpenCards -SpaceDir $spaceDir -WorkItemTypes $types)
    $place = [Array]::IndexOf([string[]]@($read.Ranked), [string]$cardId) + 1
    $of = @($read.Ranked).Count
    if ($moved) { Write-Host "[+] $label is #$place of $of in $title's order. ($($o.Key))" -ForegroundColor Green }
    else { Write-Host "$label is already #$place of $of in $title's order -- nothing written." -ForegroundColor Gray }
}
exit 0
