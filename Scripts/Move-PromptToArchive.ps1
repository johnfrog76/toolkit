<#
.SYNOPSIS
    Moves a prompt file from current/ to archive/ and commits the change.
.DESCRIPTION
    Tab-completes against files in the current/ folder. Moves the file,
    stages both the delete and the add, and commits with a standard message.
    Use -WhatIf to preview without making changes.
.EXAMPLE
    {cliPrefix}Archive US-316615-plg-one-more-end-to-end-testing.prompt.md
.EXAMPLE
    {cliPrefix}Archive 316615        # by ID -- matches id 316615 and nothing else
.EXAMPLE
    {cliPrefix}Archive -List         # show files available to archive
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory = $false, Position = 0)]
    [string]$File,

    [Parameter(Mandatory = $false)]
    [switch]$List,

    [Parameter(Mandatory = $false)]
    [switch]$Relink,

    [Parameter(Mandatory = $false)]
    [switch]$Help
)

. (Join-Path $PSScriptRoot 'Initialize-CliFallbacks.ps1')


$cfg = $global:P20Config
$promptsRoot = $cfg.PromptsRoot

# The contract is exactly "no longer in current/". Committing is a
# convenience for stores that happen to be git, and nothing is ever read back from
# git -- so a synced folder, a share, or no backup at all loses none of the
# contract. Set at script scope: the round-rename path and the plain move path
# both need it, and only one of them runs.
$storeIsGit = ($cfg.StoreSync -eq 'git')
# Test-P20HubRoot and the one "hub not found" sentence live here, and this file
# is dot-sourced rather than reached through the module because this script also
# runs with no module in the session (a test sandbox, `pwsh -File`).
. (Join-Path $PSScriptRoot 'Resolve-HubConfig.ps1')
if (-not (Test-P20HubRoot $promptsRoot)) {
    Write-CliError -Message (Get-P20HubMissingMessage $promptsRoot)
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}

$folders = Get-PromptFolders
$currentDir = $folders.Current
# The stamp has one writer, and it is not this file any more: MeetingAgenda -Close
# retires a 1:1 session the same way, and agent/ado/reporting.py reads the result.
. (Join-Path $PSScriptRoot 'Add-ClosedStamp.ps1')

$archiveDir = $folders.Archive
# A card is archived from current/ OR backlog/: a planned card can be retired
# without ever being in play, and the Closed stamp is written the same way.
. (Join-Path $PSScriptRoot 'Move-CardFolder.ps1')
$backlogDir = Get-P20BacklogFolder -Folders $folders

# The one card-filename rule -- what counts as an id, and which prefixes may sit
# in front of it. Shared with NewPrompt's next-id scan so the two cannot
# disagree about which card "139" is.
. (Join-Path $PSScriptRoot 'Resolve-CardName.ps1')

# The links a card carries back into the package. Archive already rewrites the
# file on the way past (the Closed stamp), and it is the one verb that CHANGES a
# card's folder -- so it is where a frozen relative path gets recomputed.
#
. (Join-Path $PSScriptRoot 'Repair-CardLinks.ps1')

# git runs through the one helper that keeps stderr as text on both hosts: a
# raw `git ... 2>&1` under $ErrorActionPreference = 'Stop' throws on Windows
# PowerShell 5.1 before the exit code can be read.
. (Join-Path $PSScriptRoot 'Invoke-TrackerRead.ps1')

function Show-Help {
    Write-Host @"

Move-P20PromptToArchive - Move a prompt from current/ to archive/ and commit

USAGE:
    $(Get-CliPrefix)Archive <ID>
    $(Get-CliPrefix)Archive <filename>
    $(Get-CliPrefix)Archive -List
    $(Get-CliPrefix)Archive -Relink
    $(Get-CliPrefix)Archive -WhatIf <ID>

PARAMETERS:
    -File <string>    The card's ID (all digits -- matches that id and no
                      other), or a filename. A name that is not an exact
                      filename may still match one card by partial name;
                      the match is named before anything moves.
    -List             Show files in current/ and backlog/ that can be archived
    -Relink           Rewrite every card's package links in current/ and
                      archive/ from where the hub and the package are now,
                      and archive nothing
    -WhatIf           Preview what would happen without making changes
    -Help             Show this help message

EXAMPLES:
    $(Get-CliPrefix)Archive 316615
    $(Get-CliPrefix)Archive US-316615-plg-one-more-end-to-end-testing.prompt.md
    $(Get-CliPrefix)Archive -List
    $(Get-CliPrefix)Archive -WhatIf 316615

IDS ARE NOT SUBSTRINGS:
    An all-digit argument is an ID and matches only the card whose id is
    exactly that number -- the same rule NewPrompt uses to find the next free
    id. "$(Get-CliPrefix)Archive 39" on a hub holding Task139 archives nothing
    and says so, where it used to move and commit Task139
    (issues: bug-archive-matches-an-id-as-a-substring).

ROUND HISTORY:
    When a prompt is archived more than once, prior rounds are preserved
    via -rN suffixes instead of being overwritten:

      First archive:  file moves to archive/ with its original name.
      Second archive: the existing archived file is renamed to
                      <name>-r1 in a separate "round history" commit,
                      and the incoming file is archived as <name>-r2.
      Third+:         the incoming file gets the next -rN
                      (e.g. -r3, -r4, ...).
"@
    return
}

if ($Help) { Show-Help; return }

# List mode: the cards in play, then the planned ones -- both can be archived.
if ($List) {
    foreach ($pair in @(@('current', $currentDir), @('backlog', $backlogDir))) {
        $listed = @()
        if ($pair[1] -and (Test-Path -LiteralPath $pair[1])) {
            # Exactly what Archive <name> will take: a card file, never a picture or a backup copy.
            $listPattern = Get-P20CardIdPattern -WorkItemTypes (Get-P20WorkItemTypes -Config $cfg)
            $listed = @((Get-P20HubFiles -Folder $pair[1] -Root $promptsRoot).Files | Where-Object { Test-P20CardFileName -Name $_.Name -Pattern $listPattern } | Select-Object -ExpandProperty Name)
        }
        $folderLabel = Split-Path $pair[1] -Leaf
        if ($listed.Count -eq 0) {
            Write-Host "No files in $folderLabel/." -ForegroundColor Yellow
        }
        else {
            Write-Host "Files in $folderLabel/ ($($listed.Count)):" -ForegroundColor Cyan
            $listed | ForEach-Object { Write-Host "  $_" }
        }
    }
    return
}

# A bare call moved nothing, so it may not report success. It used to warn and
# return with the exit code untouched, which through the bridge reads exactly
# like an archive that worked.
# Relink mode. A card's `> Template:` and `ado-comments workflow` links are
# relative paths from the card to the package, so moving either one breaks every
# card written before the move. Archive fixes the card it moves; this fixes a
# whole hub at once, which is what a reorganisation needs.
if ($Relink) {
    $total = 0
    # Every org the hub declares, not only the active one (Get-P20CardFolders).
    $cardFolders = Get-P20CardFolders -Root $promptsRoot -Spaces $cfg.Spaces `
        -CurrentName (Split-Path $currentDir -Leaf) -ArchiveName (Split-Path $archiveDir -Leaf) `
        -BacklogName (Split-Path $backlogDir -Leaf) -Also @($currentDir, $archiveDir, $backlogDir)
    foreach ($folder in $cardFolders) {
        $total += Repair-P20FolderLinks -Folder $folder -Rebuild
    }
    if ($total -eq 0) {
        Write-Host "Package links are already correct -- nothing rewritten." -ForegroundColor Gray
    }
    else {
        Write-Host "Refreshed package links in $total card(s)." -ForegroundColor Green
    }
    return
}

if (-not $File) {
    Write-CliError -Message "no card given." `
        -Hint "Pass the card's ID, or run '$(Get-CliPrefix)Archive -List' to see the candidates."
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}

# Find matching file(s).
#
# An all-digit argument is an ID and is matched as one: only the card whose id
# is exactly that number, read with the shared card-name rule (an optional type
# prefix, the id, then the dash that starts the slug). There is no substring
# fallback for digits -- that fallback is what made `Archive 39` move and commit
# Task139 on a hub with short ids, and the only sign was a "Moved:" line naming
# a card nobody typed.
#
# Anything else is a FILENAME: exact first, then a partial match, and a partial
# match is named out loud before anything moves.
#
# -ErrorAction SilentlyContinue: a hub whose current/ has not been created yet is
# "nothing matched", which the refusal below states properly -- not a raw
# Get-ChildItem error record in front of it.
# One rule for "what did they mean?", shared with every verb that takes a card:
# Resolve-P20CardArgument. An id -- a work item number, or the four-character id
# of a card with no work item, typed in any case -- matches that id and NEVER
# falls to a partial name. It used to be '^\d+$' here.
# current/ and backlog/, named on purpose: a planned card is archived as one in play is.
# -AllowPath: a card's full path is that card, whichever Space is active; its
# archive/ is then the one beside it, in its own Space (below).
$resolved = Resolve-P20CardArgument -Argument $File -Folder @($currentDir, $backlogDir) `
    -WorkItemTypes (Get-P20WorkItemTypes -Config $cfg) -AllowPath -PromptsRoot $promptsRoot
if ($resolved.IsPath) {
    $archiveDir = Get-P20SiblingCardFolder -Folder (@($resolved.Match)[0].DirectoryName) -Name (Split-Path ($archiveDir.TrimEnd('/', '\')) -Leaf)
}
$isId = $resolved.IsId
$fuzzy = $resolved.Fuzzy
$match = $resolved.Match

# Already in archive/? Then the job is done: say where, and exit 0. Archive may
# be idempotent because it touches no tracker -- moving a file that has already
# moved changes nothing anywhere -- so the board's drop onto Done from a stale
# view reports success and the refetch confirms it.
#
# THE BOUNDARY: this is for verbs whose whole effect is local. CloseItem and
# NewPR act on Azure DevOps, where "it already happened" is not something this
# tool can know from a file -- do not extend this to them by analogy.
# An id, or an exact filename, counts; a partial name never does.
if (-not $match) {
    $archivedHit = Resolve-P20CardArgument -Argument $File -Folder $archiveDir `
        -WorkItemTypes (Get-P20WorkItemTypes -Config $cfg) -AllowPath -PromptsRoot $promptsRoot
    $archived = @(Select-P20CardFiles -Files $archivedHit.Match -WorkItemTypes (Get-P20WorkItemTypes -Config $cfg) -Exact:$archivedHit.IsPath)
    if ($archived.Count -gt 0 -and -not $archivedHit.Fuzzy) {
        $rootForRel = ($promptsRoot -replace '\\', '/').TrimEnd('/')
        foreach ($a in $archived) {
            $rel = $a.FullName -replace '\\', '/'
            if ($rel.StartsWith($rootForRel + '/', [System.StringComparison]::OrdinalIgnoreCase)) { $rel = $rel.Substring($rootForRel.Length + 1) }
            Write-Host "[=] Already archived: $rel" -ForegroundColor DarkGray
        }
        exit 0
    }
}

if ($resolved.UnknownRepo) {
    Write-P20UnknownRepositoryRefusal -Result $resolved -Argument $File -Command 'Archive'
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}
if ($isId -and -not $match) {
    Write-CliError -Message "No card with id '$File' in current/ or backlog/." `
        -Hint "'$File' has the shape of an ID, and an ID is not a partial name. Run '$(Get-CliPrefix)Archive -List' to see the candidates."
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}

# Neither of these moved anything, so neither may report success. They used to
# write a raw error record (or a warning) and return with the exit code
# untouched, so `$LASTEXITCODE` stayed 0 and the bridge told the browser the card
# had been archived.
if (-not $match) {
    Write-CliError -Message "No file matching '$File' found in current/ or backlog/." `
        -Hint "Run '$(Get-CliPrefix)Archive -List' to see the candidates."
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}
if (@($match).Count -gt 1) {
    Write-CliError -Message "'$File' matches $(@($match).Count) files in current/ and backlog/: $(Format-P20CardMatchList -Result $resolved -Match @($match))." `
        -Hint (Get-P20RepositoryHint -Result $resolved -Command 'Archive' -Default "Be more specific, or run '$(Get-CliPrefix)Archive -List' to see the candidates.")
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}

# One card matched something the caller did not type in full. In a terminal that
# is a convenience and the target is named first, so the "Moved:" line is never
# the first time the user learns which card this was. Through the bridge there
# is nobody to read it -- TOOLKIT_QUIET_STARTUP is how a non-interactive caller
# says so (AGENTS.md, "The refusal contract") -- so an inexact match refuses
# rather than guessing on the browser's behalf.
if ($fuzzy) {
    if ($env:TOOLKIT_QUIET_STARTUP) {
        Write-CliError -Message "'$File' is not a card in current/ or backlog/; it matches '$(@($match)[0].Name)' only by partial name." `
            -Hint "Pass the card's ID or its full filename."
        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
    }
    Write-Host "Matched '$File' -> $(@($match)[0].Name)" -ForegroundColor Cyan
}

$sourcePath = $match.FullName
$fileName = $match.Name

$destPath = Join-Path $archiveDir $fileName
$currentRel = $sourcePath.Replace('\', '/')
$archiveRel = $destPath.Replace('\', '/')
$rootNorm = $promptsRoot.Replace('\', '/').TrimEnd('/')
# The two folders a move touches -- the one the card leaves (current/ or
# backlog/) and archive/ -- relative to the hub root. git is staged with
# these (directory pathspecs), never with the card's own paths: a card that was
# never committed has no tracked path in current/, and an exact pathspec that
# matches nothing makes the whole `git add` abort.
$currentDirRel = (Split-Path $sourcePath -Parent).Replace('\', '/')
$archiveDirRel = $archiveDir.Replace('\', '/')
if ($currentDirRel.StartsWith($rootNorm, [System.StringComparison]::OrdinalIgnoreCase)) {
    $currentDirRel = $currentDirRel.Substring($rootNorm.Length).TrimStart('/')
}
if ($archiveDirRel.StartsWith($rootNorm, [System.StringComparison]::OrdinalIgnoreCase)) {
    $archiveDirRel = $archiveDirRel.Substring($rootNorm.Length).TrimStart('/')
}
if ($currentRel.StartsWith($rootNorm, [System.StringComparison]::OrdinalIgnoreCase)) {
    $currentRel = $currentRel.Substring($rootNorm.Length + 1)
}
if ($archiveRel.StartsWith($rootNorm, [System.StringComparison]::OrdinalIgnoreCase)) {
    $archiveRel = $archiveRel.Substring($rootNorm.Length + 1)
}

# --- Round-aware archive: preserve prior rounds instead of overwriting ---
# A card is a file by the card-file rule, so its extension is whatever it has: .prompt.md is the
# tool's own, and a card kept as .txt or with no extension is archived under its own name too.
if ($fileName -match '^(.+?)(\.prompt\.md)$') {
    $baseName = $Matches[1]
    $ext = $Matches[2]
}
else {
    $ext = [System.IO.Path]::GetExtension($fileName)
    $baseName = $fileName.Substring(0, $fileName.Length - $ext.Length)
}
# Round history counts archived copies named .prompt.md or .md, whatever the card in hand is called.
# A card with another extension also counts the earlier rounds of its own name, so a second round of
# it never lands on the first.
$roundCounted = '\.(prompt\.)?md$'

# A hub whose org folder has never archived anything has no archive/ yet --
# which is every hub, the first time. Create it HERE, before the round scan
# reads it: the scan used to run first and wrote a red Get-ChildItem error to
# the console on a first archive, then succeeded anyway. Under -WhatIf nothing
# is created and the scan below finds no prior rounds, which is the truth.
# The hub's link rule (Scripts/Resolve-HubLink.ps1, through Write-CardText.ps1):
# an archive/ that is a link leading out of the hub is not moved into.
if ((Get-P20HubLinkState -Path $archiveDir -Root $promptsRoot -Folder) -eq 'outside') {
    Write-CliError -Message (Format-P20OutOfHubLine -Path $archiveDir) `
        -Hint "Make $(Split-Path $archiveDir -Leaf)/ a folder inside the hub, or a link to one, and run '$(Get-CliPrefix)Archive $File' again."
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}
if (-not $WhatIfPreference -and -not (Test-Path -LiteralPath $archiveDir)) {
    New-Item -ItemType Directory -Path $archiveDir -Force | Out-Null
}
# A card that is a relative link is made again in archive/: ask the host before an
# earlier round is renamed, so a refusal leaves nothing moved.
Assert-P20HubFileMovable -Source $sourcePath -Destination (Join-Path $archiveDir $fileName) -Root (Get-P20HubLinkRoot)

# Find existing rounds in archive for this card: the same stem (strip any -rN
# suffix), OR the same card id under a different slug. A card whose title was
# edited on the board between rounds has a different file name, and by name
# alone it archived plainly beside its earlier round -- two unrelated files to
# anything that counts rounds.
# The id rule is the one every verb reads ids with.
$stem = if ($baseName -match '^(.+)-r\d+$') { $Matches[1] } else { $baseName }
$roundIdPattern = Get-P20CardIdPattern -WorkItemTypes (Get-P20WorkItemTypes -Config $cfg)
$thisCardId = Get-P20CardId -Name $fileName -Pattern $roundIdPattern
$existingRounds = @()
$archiveNames = @(Get-P20FolderEntryNames -Folder $archiveDir)
$takenNames = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
foreach ($n in $archiveNames) { [void]$takenNames.Add($n) }
$belongsToCard = {
    param([string]$Name)
    ($Name -match "^$([regex]::Escape($stem))(-r\d+)?$([regex]::Escape($ext))$") -or
    ($thisCardId -and $Name -match $roundCounted -and
        (Get-P20CardId -Name ($Name -replace '-r\d+(?=\.(prompt\.)?md$)', '') -Pattern $roundIdPattern) -eq $thisCardId)
}
# This card's names on disk, whatever holds them: a round that is a link leading out of the hub, or
# a broken one, is not read or renamed below, but its name is taken, so it is never the destination
# and the next round counts past it.
$cardNames = @($archiveNames | Where-Object { & $belongsToCard $_ })
if ($archiveNames.Count -gt 0) {
    # By the hub's link rule (Scripts/Resolve-HubLink.ps1, loaded through Write-CardText.ps1): an
    # earlier round that is a link leading out of the hub is not read. Listed quietly: only a name
    # that belongs to THIS card is named, below.
    $ruleFiles = @((Get-P20HubFiles -Folder $archiveDir -Root (Get-P20HubLinkRoot) -Quiet).Files)
    $existingRounds = @($ruleFiles | Where-Object { & $belongsToCard $_.Name })
    $ruleNames = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($f in $ruleFiles) { [void]$ruleNames.Add($f.Name) }
    foreach ($n in $cardNames) {
        if (-not $ruleNames.Contains($n)) { Write-Warning (Format-P20OutOfHubLine -Path (Join-Path $archiveDir $n)) }
    }
}

if (($existingRounds -and $existingRounds.Count -gt 0) -or $takenNames.Contains($fileName)) {
    # Determine the highest round number any of this card's names holds
    $maxRound = 0
    foreach ($n in $cardNames) {
        if ($n -match '-r(\d+)') {
            $round = [int]$Matches[1]
            if ($round -gt $maxRound) { $maxRound = $round }
        }
    }
    # A plain name nothing the rule reads holds is still a round 1 before this one.
    if ($maxRound -lt 1 -and $cardNames.Count -gt 0 -and $takenNames.Contains($fileName)) { $maxRound = 1 }

    # If an existing round has no round suffix, rename it to -r1 -- under ITS
    # OWN stem, so an earlier round keeps the title it was archived with.
    # On the NAME: BaseName only strips '.md', so '-r1.prompt' would read as plain.
    $plainRounds = @($existingRounds | Where-Object { $_.Name -notmatch '-r\d+(\.prompt)?\.md$' -and $_.Name -notmatch ('-r\d+' + [regex]::Escape($ext) + '$') })
    $plainArchive = $null
    $plainStem = $stem
    $plainExt = $ext
    if ($plainRounds.Count -gt 0) {
        $plainArchive = $plainRounds[0].FullName
        if ($plainRounds[0].Name -match '^(.+?)(\.prompt\.md|\.md)$') {
            $plainStem = $Matches[1]
            $plainExt = $Matches[2]
        }
        elseif ($ext -and $plainRounds[0].Name.EndsWith($ext, [System.StringComparison]::Ordinal)) {
            $plainStem = $plainRounds[0].Name.Substring(0, $plainRounds[0].Name.Length - $ext.Length)
        }
        else { $plainStem = $plainRounds[0].Name }
    }
    $renameFailure = $null
    if ($plainArchive -and (Test-Path -LiteralPath $plainArchive)) {
        $r1Name = "$plainStem-r1$plainExt"
        if ($takenNames.Contains($r1Name)) {
            Write-CliError -Message "$r1Name is already in $archiveDir, held by something this card's earlier round cannot be renamed over." `
                -Hint "Nothing was moved. Rename or remove $r1Name (a link out of the hub, or a broken one, holds it), then run '$(Get-CliPrefix)Archive $File' again."
            exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
        }
        $r1Path = Join-Path $archiveDir $r1Name
        $r1Rel = $r1Path.Replace('\', '/')
        if ($r1Rel.StartsWith($rootNorm, [System.StringComparison]::OrdinalIgnoreCase)) {
            $r1Rel = $r1Rel.Substring($rootNorm.Length + 1)
        }
        Write-Host "Renaming prior archive to $r1Name (preserving round 1)" -ForegroundColor Yellow
        $plainRel = $plainArchive.Replace('\', '/')
        if ($plainRel.StartsWith($rootNorm, [System.StringComparison]::OrdinalIgnoreCase)) {
            $plainRel = $plainRel.Substring($rootNorm.Length + 1)
        }
        Push-Location -LiteralPath $promptsRoot
        try {
            Rename-Item -LiteralPath $plainArchive -NewName $r1Name
            if ($storeIsGit) {
                # archive/ as a directory: the prior round may never have been committed.
                $null = Invoke-P20TrackerRead 'git' @('add', '-A', '--', $archiveDirRel)
                # Same failure path as the main archive commit below: a hook or a lock that
                # refuses it is a stated refusal, not a staged rename nobody hears about.
                $renameCommit = Invoke-P20TrackerRead 'git' @('commit', '-m', "archive: rename $($plainRounds[0].Name) to $r1Name (round history)")
                foreach ($line in $renameCommit.Lines) { Write-Host $line }
                if ($renameCommit.Code -ne 0) {
                    $renameFailure = "git commit failed: $(@($renameCommit.Lines | Where-Object { $_ })[0])"
                }
            }
        }
        finally { Pop-Location }
        if ($renameFailure) {
            Write-CliError -Message "The earlier archive was renamed to $r1Name (round history), but the rename is not committed -- $renameFailure. $fileName was not archived." `
                -Hint "The rename is already done and staged, and the card is still in current/. Fix what git refused (a hook, a lock), then run '$(Get-CliPrefix)Archive' again."
            exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
        }
        if ($maxRound -lt 1) { $maxRound = 1 }
    }

    # New file gets the next round number
    $nextRound = $maxRound + 1
    while ($takenNames.Contains("$stem-r$nextRound$ext")) { $nextRound++ }
    $fileName = "$stem-r$nextRound$ext"
    $destPath = Join-Path $archiveDir $fileName
    $archiveRel = $destPath.Replace('\', '/')
    if ($archiveRel.StartsWith($rootNorm, [System.StringComparison]::OrdinalIgnoreCase)) {
        $archiveRel = $archiveRel.Substring($rootNorm.Length + 1)
    }
    Write-Host "Archiving as round $nextRound -> $fileName" -ForegroundColor Cyan
}

if ($PSCmdlet.ShouldProcess("$fileName", "Move to archive and commit")) {
    # archive/ was created above the round scan, which reads it; this is the
    # belt to that braces. Without either, Move-Item fails non-terminating, the
    # "Moved:" line below still prints, and the card silently stays in
    # current/ -- found through the web bridge against the fixture hub.
    if (-not (Test-Path -LiteralPath $archiveDir)) {
        New-Item -ItemType Directory -Path $archiveDir -Force | Out-Null
    }
    Move-P20HubFile -Source $sourcePath -Destination $destPath -Root (Get-P20HubLinkRoot)
    Write-Host "Moved: $currentRel -> $archiveRel" -ForegroundColor Green

    # Stamp the closed date into the file. The commit below records "when"
    # too, but that is an external dependency of exactly the kind that docs/hub/cards.md, "State is derived, never stored",
    # exists to avoid -- an archived corpus should stay readable, and billable,
    # with no git at all. Stamped before staging so it lands in the same commit.
    Add-ClosedDate -Path $destPath

    # The card just changed folder, so its links to the package may have changed
    # depth with it. Today current/ and archive/ sit at the same depth and
    # nothing moves -- which is exactly why this has to be computed rather than
    # assumed, on a hub whose shape is a convention and not a guarantee.
    $null = Repair-P20CardLinks -Path $destPath

    # Stage and commit
    Push-Location -LiteralPath $promptsRoot
    try {
        if (-not $storeIsGit) {
            Write-Host "Archived. Store is not git (storeSync='$($cfg.StoreSync)') -- nothing committed." -ForegroundColor DarkGray
        }
        else {
            $gitFailure = $null
            # The card may have crossed a lane just before this, uncommitted: Land
            # puts a backlog card in play (backlog/ to current/) and then archives
            # it. Its old path in the other lane is staged too, so the commit
            # records the whole move and leaves the hub clean -- only that path,
            # only when git still tracks it and it is gone from disk, so no other
            # card's change rides along.
            $pathspecs = @($currentDirRel, $archiveDirRel)
            foreach ($lane in @($currentDir, $backlogDir)) {
                if (-not $lane) { continue }
                $laneRel = $lane.Replace('\', '/')
                if ($laneRel.StartsWith($rootNorm, [System.StringComparison]::OrdinalIgnoreCase)) {
                    $laneRel = $laneRel.Substring($rootNorm.Length).TrimStart('/')
                }
                if ($laneRel -eq $currentDirRel) { continue }
                $oldPath = "$laneRel/$fileName"
                if (Test-Path -LiteralPath (Join-Path $lane $fileName)) { continue }
                $tracked = Invoke-P20TrackerRead 'git' @('ls-files', '--', $oldPath)
                if ($tracked.Code -eq 0 -and ($tracked.Out -join '').Trim()) { $pathspecs += $oldPath }
            }
            $add = Invoke-P20TrackerRead 'git' (@('add', '-A', '--') + $pathspecs)
            if ($add.Code -ne 0) {
                $gitFailure = "git add failed: $(@($add.Lines | Where-Object { $_ })[0])"
            }
            else {
                # Nothing staged (the move left no difference git can see) is not a failure.
                $staged = Invoke-P20TrackerRead 'git' (@('diff', '--cached', '--quiet', '--') + $pathspecs)
                if ($staged.Code -eq 0) {
                    Write-Host "Nothing to commit." -ForegroundColor DarkGray
                }
                else {
                    $commit = Invoke-P20TrackerRead 'git' @('commit', '-m', "archive: move $fileName to archive")
                    foreach ($line in $commit.Lines) { Write-Host $line }
                    if ($commit.Code -ne 0) {
                        $gitFailure = "git commit failed: $(@($commit.Lines | Where-Object { $_ })[0])"
                    }
                    else {
                        Write-Host "Committed." -ForegroundColor Green
                    }
                }
            }
        }
    }
    finally {
        Pop-Location
    }
    if ($gitFailure) {
        Write-CliError -Message "$fileName was moved to archive/, but it is not committed -- $gitFailure" `
            -Hint "The file is already in archive/. Commit it yourself (git add -A; git commit) or run '$(Get-CliPrefix)Sync'."
        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
    }
}
