<#
.SYNOPSIS
    MoveDesign -- move a design along its road (the Studio, core).

.DESCRIPTION
    The design lifecycle's one verb (L3). A design is one id, a note and at
    most one spec, and its state is read from WHERE the files are
    (docs/hub/design.md, "State -- derived, never stored") -- so moving it is moving its
    files, and this is the one thing that does:

      -To Spec      scaffolds spec/<stem>.spec.md from templates/Spec.template.md
                    with the note's id, description and thread; the description
                    is also the body of its lead section. The note stays.
      -To Archive   moves the note to design/archive/, stamps **Closed:** and
                    **Outcome:** shipped -- or dropped with -Dropped, which
                    needs -Reason: an idea that never made it is only worth
                    keeping with why. On a design in the Spec state, -Dropped
                    archives the spec AND the note together, as -To Complete
                    does, with no -Doc (nothing was built); both get **Closed:**
                    and **Outcome:** dropped. Without -Dropped a live spec
                    refuses -To Archive.
      -To Complete  moves the spec to spec/archive/ and the note to
                    design/archive/ in one go, stamps **Closed:** on both and
                    writes `> Docs: <path>` into the spec. -Doc is the gate:
                    a spec is not complete until the durable part has a home.
                    On a design whose spec is already archived and whose note
                    is still live, it moves the note after its spec, with no
                    -Doc, stamping **Closed:** with the spec's own date; the
                    spec is not touched, and -To Archive refuses that design.

    Every move appends one dated, self-contained line to the NOTE's `## Journey`
    (D-DL18): what date, what repository, what file path -- the path after the
    move included -- so the note tells its own story pasted into a phone.

    WHERE. By default the git root of the CURRENT directory, named on the
    first line of output, which must hold design/. In a repo it STAGES (git mv,
    git add) and never commits: a product's history is the engineer's. -Space
    <slug> alone works in THAT Space's own repository instead, in its checkout
    on this machine (Resolve-P20SpaceCheckout: spaceCheckouts.<slug>.path
    first, then the folder you stand in, then a nav shortcut's path) -- the
    road the Design tab's product rows take through the bridge, which always
    runs in the package. It stages there too and never commits. -Hub works on
    the hub's folders instead, and -Hub -Space <slug> on that Space's own
    design/ and spec/ inside the hub; in the hub it follows storeSync the way
    Archive does. Never guessed.

    It never overwrites, in either folder. Edits go through Write-CardText (the
    file keeps its endings); the scaffolded spec is created with -New. -WhatIf
    prints every move and stamp and touches nothing. Every refusal is one
    sentence and exit 2 (AGENTS.md, "The refusal contract").

.PARAMETER Name
    The design: a note's or spec's file name (with or without .md), the stem
    both share, or its id -- any unique prefix of four or more characters.

.PARAMETER To
    Spec, Archive or Complete.

.PARAMETER Dropped
    With -To Archive: the idea never made it. Needs -Reason.

.PARAMETER Reason
    Appended to the journey line of any move; required with -Dropped.

.PARAMETER Doc
    With -To Complete: where the durable part landed (not needed once the spec is archived: its `> Docs:` line says; if given, it must agree), a path in the same tree --
    or, with -Hub -Space, in the Space's own repository: checked in a clone of
    it on this machine (spaceCheckouts.<slug>.path, else the folder you stand
    in, else a nav shortcut's path, else <wsRoot>/<repo>), taken as written
    with a Note: line when there is no clone here.

.PARAMETER Hub
    Work on the hub's folders instead of the current repository.

.PARAMETER Space
    With -Hub: that declared Space's own design/ and spec/ inside the hub.
    Without -Hub: that Space's own repository, in its checkout on this machine.

.PARAMETER WhatIf
    Print every move and stamp; write nothing.

.EXAMPLE
    {cliPrefix}MoveDesign board-ideas -To Spec
.EXAMPLE
    {cliPrefix}MoveDesign a-second-room -To Archive -Dropped -Reason "The Lounge already does this."
.EXAMPLE
    {cliPrefix}MoveDesign ee925272 -To Complete -Doc docs/hub/design.md
.EXAMPLE
    {cliPrefix}MoveDesign board-ideas -To Archive -Hub -WhatIf
.EXAMPLE
    {cliPrefix}MoveDesign board-ideas -To Spec -Space toolkit

.NOTES
    PowerShell 5.1 compatible (ASCII dashes only).
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $false, Position = 0)]
    [string]$Name,
    [Parameter(Mandatory = $false)]
    [ValidateSet('Spec', 'Archive', 'Complete', '')]
    [string]$To = '',
    [Parameter(Mandatory = $false)]
    [switch]$Dropped,
    [Parameter(Mandatory = $false)]
    [string]$Reason = '',
    [Parameter(Mandatory = $false)]
    [string]$Doc = '',
    [Parameter(Mandatory = $false)]
    [switch]$Hub,
    [Parameter(Mandatory = $false)]
    [string]$Space = '',
    [Parameter(Mandatory = $false)]
    [switch]$WhatIf,
    [Parameter(Mandatory = $false)]
    [switch]$Help
)

$repoRoot = Split-Path -Parent $PSScriptRoot

. (Join-Path $PSScriptRoot 'Initialize-CliFallbacks.ps1')
. (Join-Path $PSScriptRoot 'Invoke-TrackerRead.ps1')

if ($Help) {
    $p = Get-CliPrefix
    Write-Host ""
    Write-Host "  ${p}MoveDesign -- move a design along its road" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  Usage:" -ForegroundColor Yellow
    Write-Host "    ${p}MoveDesign <name|id> -To Spec|Archive|Complete [-Dropped] [-Reason <text>] [-Doc <path>] [-Hub] [-Space <slug>] [-WhatIf]"
    Write-Host ""
    Write-Host "  Spec scaffolds the spec beside the note; Archive moves the note to design/archive/ (shipped,"
    Write-Host "  or dropped with -Dropped -Reason, which on a Spec archives the spec and the note together); Complete archives the spec and the note together and"
    Write-Host "  needs -Doc <path> (a note left live after its spec was archived follows it, with no -Doc). Every move writes one line into the note's ## Journey. In a repo it"
    Write-Host "  stages and never commits; -Space <slug> stages in that Space's checkout on this machine"
    Write-Host "  (spaceCheckouts.<slug>.path); -Hub works on the hub's folders and follows storeSync."
    Write-Host ""
    return
}

. (Join-Path $PSScriptRoot 'Resolve-HubConfig.ps1')
. (Join-Path $PSScriptRoot 'Write-CardText.ps1')
. (Join-Path $PSScriptRoot 'Add-ClosedStamp.ps1')
. (Join-Path $PSScriptRoot 'Read-DesignTree.ps1')
. (Join-Path $PSScriptRoot 'Resolve-Tracker.ps1')
. (Join-Path $PSScriptRoot 'Resolve-SpaceCheckout.ps1')
$consts = Get-P20Consts
$states = @($consts.design.states)          # Design, Spec, Complete, Archived
$stateDesign = [string]$states[0]; $stateSpec = [string]$states[1]; $stateComplete = [string]$states[2]
$outcomes = @($consts.design.outcomes)       # shipped, dropped
$archiveName = [string]$consts.folders.archive
$outcomeStamp = [string]$consts.stamps.outcome
$createdStamp = [string]$consts.stamps.created
$docsLine = [string]$consts.design.docsLine
$threadLineWord = [string]$consts.studio.threadLine
$prefix = Get-CliPrefix

# -- What was asked ------------------------------------------------------------------
if ([string]::IsNullOrWhiteSpace($Name)) {
    Write-CliError -Message 'MoveDesign needs the design to move: a note or spec name, the stem, or its id.' `
        -Hint "${prefix}MoveDesign <name|id> -To Spec|Archive|Complete"
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}
if (-not $To) {
    Write-CliError -Message 'MoveDesign needs -To: Spec, Archive or Complete.' `
        -Hint "${prefix}MoveDesign $Name -To Spec"
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}
if ($Dropped -and $To -ne 'Archive') {
    Write-CliError -Message '-Dropped belongs to -To Archive: an idea that never made it is archived, not graduated or completed.'
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}
if ($Dropped -and [string]::IsNullOrWhiteSpace($Reason)) {
    Write-CliError -Message 'A dropped idea is only worth keeping with why: -Dropped needs -Reason <text>.' `
        -Hint "${prefix}MoveDesign $Name -To Archive -Dropped -Reason `"...`""
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}

# A declared Space by slug: -Hub -Space names its folder in the hub, -Space
# alone its own repository. Either way, a slug nobody declared is refused.
$spaceEntry = $null
$spaceLabel = ''
if ($Space) {
    $declared = @()
    if ($global:P20Config -and $global:P20Config.Spaces) { $declared = @($global:P20Config.Spaces) }
    $spaceEntry = $declared | Where-Object { [string]$_.slug -eq $Space } | Select-Object -First 1
    if (-not $spaceEntry) {
        $tail = 'with -Hub, its folder in the hub'
        if (-not $Hub) { $tail = 'its repository' }
        Write-CliError -Message "No Space '$Space' is declared, so there is no $tail to move a design in." `
            -Hint "${prefix}Env lists the Spaces; -Hub without -Space works on the hub's root design/ and spec/."
        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
    }
    $spaceLabel = [string]$spaceEntry.name
    if (-not $spaceLabel) { $spaceLabel = [string]$spaceEntry.slug }
}

# -- Where: the repository we stand in, or the hub -----------------------------------
$base = ''; $designDir = ''; $specDir = ''; $where = ''; $repoName = ''; $inRepo = $false
if ($Hub) {
    $promptsRoot = Get-P20PromptsRoot -PackageRoot $repoRoot
    if (-not (Test-P20HubRoot $promptsRoot)) {
        Write-CliError -Message (Get-P20HubMissingMessage $promptsRoot)
        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
    }
    $promptsRoot = ConvertTo-P20LongPath -Path (Resolve-Path -LiteralPath $promptsRoot).Path
    Write-Host "Hub: $promptsRoot"
    $base = $promptsRoot
    $where = 'the hub'
    $repoName = 'the hub'
    if ($Space) {
        $match = $spaceEntry
        $folder = [string]$match.promptsFolder
        if (-not $folder) { $folder = [string]$match.slug }
        $base = Join-Path $promptsRoot $folder
        $designDir = Join-Path $base 'design'
        $specDir = Join-Path $base 'spec'
        $where = "the hub's $folder/"
        $repoName = "the hub ($folder)"
    }
    else {
        $designDir = Get-P20HubFolder -Name 'design' -PromptsRoot $promptsRoot -PackageRoot $repoRoot
        $specDir = Get-P20HubFolder -Name 'spec' -PromptsRoot $promptsRoot -PackageRoot $repoRoot
    }
}
else {
    $top = ''
    if ($Space) {
        # The Space's own repository, in its checkout on this machine: the one
        # resolver, its configured path first. Nothing is cloned or fetched --
        # with no checkout here there is nothing to stage in, and a commit
        # through the API would write the engineer's history for them.
        $checkoutKey = Get-P20SpaceCheckoutKey -Slug ([string]$spaceEntry.slug)
        $checkout = Resolve-P20SpaceCheckout -OrgUrl ([string]$spaceEntry.org) -Projects $spaceEntry.projects `
            -Configured (Get-P20ConfiguredCheckout -Slug ([string]$spaceEntry.slug)) -ConfiguredKey $checkoutKey `
            -Candidates (Get-P20SpaceCheckoutCandidates)
        if (-not $checkout.Root) {
            Write-CliError -Message "The $spaceLabel Space has no checkout here to move a design in: $($checkout.Reason)." `
                -Hint "${prefix}Config -Set $checkoutKey=<the folder of your clone>"
            exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
        }
        $top = $checkout.Root
    }
    else {
        try { $top = "$((Invoke-P20TrackerRead 'git' @('rev-parse', '--show-toplevel')).Out)".Trim() } catch { $top = '' }
    }
    if (-not $top) {
        Write-CliError -Message "$((Get-Location).Path) is not inside a git repository." `
            -Hint "Run it from the repository whose design/ holds the design, or use -Hub for the hub's."
        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
    }
    $top = ConvertTo-P20LongPath -Path (Resolve-Path -LiteralPath $top).Path
    if ($Space) { Write-Host "Git root: $top (the $spaceLabel Space's checkout)" }
    else { Write-Host "Git root: $top" }
    if (-not (Test-Path -LiteralPath (Join-Path $top 'design') -PathType Container)) {
        Write-CliError -Message "$top has no design/ folder." `
            -Hint "A product keeps its designs in design/ with spec/ beside it; use -Hub for the hub's."
        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
    }
    $base = $top; $inRepo = $true
    $designDir = Join-Path $top 'design'
    $specDir = Join-Path $top 'spec'
    $where = 'this repository'
    if ($Space) { $where = "the $spaceLabel Space's repository" }
    # The name a journey line calls this repository by: owner/repo from the
    # origin remote when there is one, else the folder's name.
    $repoName = Split-Path -Leaf $top
    try {
        $origin = "$((Invoke-P20TrackerRead 'git' @('-C', $top, 'remote', 'get-url', 'origin')).Out)".Trim()
        $m = [regex]::Match($origin, '[:/]([^/:]+)/([^/]+?)(?:\.git)?/?$')
        if ($m.Success) { $repoName = "$($m.Groups[1].Value)/$($m.Groups[2].Value)" }
    } catch { $null = $_ }
}

# -- The design --------------------------------------------------------------------
# In the hub, by the hub's link rule (Scripts/Resolve-HubLink.ps1): a note,
# or a folder, that is a link leading out of the hub is not read, as the
# Design tab does not read it. A repository or a Space's checkout is outside
# the hub by design and is read as the disk gives it.
$hubRootForRule = ''
if ($Hub) { $hubRootForRule = $promptsRoot }
$tree = Read-P20DesignTree -DesignDir $designDir -SpecDir $specDir -Base $base -HubRoot $hubRootForRule
$designs = @($tree.Designs)
$wanted = $Name.Trim()
$wantedLower = $wanted.ToLowerInvariant()
$stemOf = {
    param([string]$FileName)
    $s = $FileName
    if ($s.ToLowerInvariant().EndsWith('.md')) { $s = $s.Substring(0, $s.Length - 3) }
    if ($s.ToLowerInvariant().EndsWith('.spec')) { $s = $s.Substring(0, $s.Length - 5) }
    return $s
}
# The one rule for what a person meant (Read-DesignTree.ps1), shared with NewPrompt -Design.
$found = @(Select-P20Design -Designs $designs -Name $wanted)
# A file the disk would not hand over was skipped by the reader. Aimed at --
# by name, or as the other half of the design named -- it cannot be moved, and
# that is a stated refusal; any other is named in one line and the move goes on.
$aimedDesign = $null
if ($found.Count -eq 1) { $aimedDesign = $found[0] }
$aimed = Select-P20SkippedFile -Skipped @($tree.Skipped) -Name $wanted -Design $aimedDesign
if ($null -ne $aimed) {
    Write-CliError -Message "$($aimed.Path) could not be read ($($aimed.Reason)), so it cannot be moved." `
        -Hint 'Give the file its read permission back, then move it.'
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}
# The halves are paired by id, and an unreadable file's id is unknown: a design
# missing a half cannot be moved while the other half's folder holds one.
$unpaired = @(Select-P20UnpairedSkipped -Skipped @($tree.Skipped) -Design $aimedDesign)
if ($unpaired.Count -gt 0) {
    $half = 'spec'
    if ($null -eq $aimedDesign.Note) { $half = 'note' }
    $names = (@($unpaired | ForEach-Object { "$($_.Path) ($($_.Reason))" })) -join ', '
    Write-CliError -Message "'$($aimedDesign.Title)' ($($aimedDesign.Short)) has no $half that could be read, and $names could not be read, so whether it is this design's $half cannot be checked." `
        -Hint 'Give the file its read permission back, then move it.'
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}
Write-P20SkippedNotes -Skipped @($tree.Skipped)
Write-P20OutOfHubNotes -Paths @($tree.OutOfHub)
if ($found.Count -gt 1) {
    $list = ($found | ForEach-Object { "$($_.Short) $($_.Title)" }) -join '; '
    Write-CliError -Message "'$Name' names $($found.Count) designs in ${where}: $list." `
        -Hint 'Give more of the id, or the file name.'
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}
if ($found.Count -eq 0) {
    $unshown = @($tree.NotShown | Where-Object {
        $leaf = Split-Path -Leaf $_.Path
        ($leaf.ToLowerInvariant() -eq $wantedLower) -or ((& $stemOf $leaf).ToLowerInvariant() -eq (& $stemOf $wanted).ToLowerInvariant())
    })
    if ($unshown.Count -gt 0) {
        $u = $unshown[0]
        if ($u.Reason -eq 'no id') {
            Write-CliError -Message "$($u.Path) is not a design yet: it carries no id." `
                -Hint "${prefix}StampDesign$(if ($Hub) { ' -Hub' }) gives it one; then move it."
        }
        else {
            Write-CliError -Message "$($u.Path) is not shown as a design: $($u.Reason)." `
                -Hint 'Give one of the files a fresh id, then move it.'
        }
        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
    }
    Write-CliError -Message "No design named '$Name' in $where." `
        -Hint "A design is a note in design/ or a spec in spec/ (or their archives); name its file, its stem, or its id."
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}
$design = $found[0]
$title = $design.Title
$note = $design.Note
$spec = $design.Spec
# Half completed: the spec is archived and the note is still live. The note
# follows its spec; it is neither shipped nor dropped.
$halfCompleted = [bool]($note -and -not $note.Archived -and $spec -and $spec.Archived)
$today = Get-Date -Format 'yyyy-MM-dd'

$rel = { param([string]$Path) return ($Path -replace '\\', '/') }
$full = { param([string]$RelPath) return (Join-Path $base ($RelPath -replace '/', [IO.Path]::DirectorySeparatorChar)) }
$reasonTail = ''
if (-not [string]::IsNullOrWhiteSpace($Reason)) {
    $reasonTail = ' ' + $Reason.Trim()
    if (-not $reasonTail.EndsWith('.')) { $reasonTail += '.' }
}

# -- The journey: one dated, self-contained line per move (D-DL18) -----------------
function Add-P20JourneyLine {
    param([string]$Path, [string]$NoteRel, [string]$Line, [string]$Thread)
    $raw = [System.IO.File]::ReadAllText($Path)
    $text = $raw -replace "`r`n", "`n"
    if ($text.Length -gt 0 -and $text[0] -eq [char]0xFEFF) { $text = $text.Substring(1) }
    $lines = [System.Collections.Generic.List[string]]::new()
    foreach ($l in ($text -split "`n")) { $lines.Add($l) }
    # Trailing empty element from a final newline: keep the file's shape.
    $heading = -1
    for ($i = 0; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -match '^##\s+Journey\s*$') { $heading = $i; break }
    }
    if ($heading -lt 0) {
        # The first line is the design's birth, dated from **Created:** when the
        # note has one -- added by the first move, so a note tells the whole road.
        $created = $today
        $cm = [regex]::Match($text, '(?m)^' + [regex]::Escape($createdStamp) + '[ \t]*([0-9]{4}-[0-9]{2}-[0-9]{2})')
        if ($cm.Success) { $created = $cm.Groups[1].Value }
        $first = "- $created $stateDesign`: written as $NoteRel in $repoName."
        if ($Thread) { $first += " Thread: $Thread" }
        $section = @('## Journey', '', $first, $Line, '')
        # Above the note's footer: its **Created:** line, or -- a note that never
        # had one -- the first stamp the move itself wrote (**Closed:**, **Outcome:**).
        $at = -1
        $footer = @($createdStamp, [string]$consts.stamps.closed, $outcomeStamp)
        for ($i = 0; $i -lt $lines.Count; $i++) {
            $hit = $false
            foreach ($f in $footer) { if ($lines[$i].StartsWith($f)) { $hit = $true } }
            if ($hit) { $at = $i; break }
        }
        if ($at -ge 0) {
            if ($at -gt 0 -and $lines[$at - 1].Trim() -ne '') { $section = @('') + $section }
            $lines.InsertRange($at, [string[]]$section)
        }
        else {
            while ($lines.Count -gt 0 -and $lines[$lines.Count - 1].Trim() -eq '') { $lines.RemoveAt($lines.Count - 1) }
            $lines.AddRange([string[]](@('') + $section[0..($section.Count - 2)]))
            $lines.Add('')
        }
    }
    else {
        # Append after the section's last bullet, before the next heading.
        $last = $heading
        for ($i = $heading + 1; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match '^##\s') { break }
            if ($lines[$i] -match '^\s*-\s') { $last = $i }
        }
        if ($last -eq $heading) {
            $lines.InsertRange($heading + 1, [string[]]@('', $Line))
        }
        else {
            $lines.Insert($last + 1, $Line)
        }
    }
    Write-CardText -Path $Path -Content ($lines -join "`n")
}

function Add-P20OutcomeLine {
    param([string]$Path, [string]$Word)
    $content = [System.IO.File]::ReadAllText($Path)
    if ((Get-P20StampValue -Text $content -Stamp $outcomeStamp) -ne '') { return }
    $filled = Set-P20BareTokenValue -Content $content -Token $outcomeStamp -Pattern ([regex]::Escape($outcomeStamp)) -Value $Word
    if ($null -ne $filled) { Write-CardText -Path $Path -Content $filled; return }
    $eol = "`n"
    if ($content -match "`r`n") { $eol = "`r`n" }
    if ($content -and -not $content.EndsWith("`n")) { $content += $eol }
    $content += "$outcomeStamp $Word$eol"
    Write-CardText -Path $Path -Content $content
}

# -- A line already in the file must agree with the move ----------------------------
# Add-P20OutcomeLine and Add-P20DocsLine leave a line the file already has, which
# is right -- so a move that says something else would print, and journal, a write
# it did not make. The move is refused before anything is moved or stamped.
function Test-P20OutcomeAgrees {
    # The stamp's leading word against the move's word, case-insensitively, so a
    # pre-written dated `Shipped` agrees with shipped. No stamp agrees.
    param([string]$FileRel, [string]$Word)
    $text = [System.IO.File]::ReadAllText((& $full $FileRel)) -replace "`r`n", "`n"
    # The first line that carries a value: a bare first line reads as absent, but a
    # later line that says something else is still a contradiction.
    $value = ''
    $lineRx = '(?m)^' + [regex]::Escape($outcomeStamp) + '[^\S\r\n]*([^\r\n]*?)[^\S\r\n]*\r?$'
    foreach ($lm in [regex]::Matches($text, $lineRx)) {
        $v = $lm.Groups[1].Value.Trim()
        if ($v -ne '') { $value = $v; break }
    }
    if ($value -eq '') { return }
    $first = ($value -split '\s+')[0].TrimEnd('.', ',', ':', ';')
    if ($first -ieq $Word) { return }
    Write-CliError -Message "$FileRel already says ``$outcomeStamp $value``, and this move would stamp $Word." `
        -Hint 'Change or remove that line by hand, or move the design the way it says.'
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}

function Test-P20DocsAgree {
    # The spec's `> Docs:` path against -Doc, after separators are normalised.
    param([string]$FileRel, [string]$DocRel)
    $text = [System.IO.File]::ReadAllText((& $full $FileRel)) -replace "`r`n", "`n"
    $value = Get-P20DocsValue -Text $text
    if ($value -eq '') { return }
    $have = ((& $rel $value).TrimStart('/'))
    if ($have.StartsWith('./')) { $have = $have.Substring(2) }
    if ($have -ceq $DocRel) { return }
    Write-CliError -Message "$FileRel already says ``$docsLine $value``, and -Doc names $DocRel." `
        -Hint 'Change or remove that line by hand, or name the document it says.'
    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
}

function Add-P20DocsLine {
    # `> Docs: <path>` under the spec's title, a blank line either side -- the
    # place the thread line sits -- else first in the body after the
    # frontmatter, never above it; left alone when the spec already has one.
    # The placement is Add-P20DocsLineText's (Read-DesignTree.ps1), beside the
    # title rule it reads; the file keeps its endings through Write-CardText.
    param([string]$Path, [string]$DocPath)
    $current = [System.IO.File]::ReadAllText($Path)
    if ((Get-P20DocsValue -Text ($current -replace "`r`n", "`n")) -ne '') { return }
    $filled = Set-P20BareTokenValue -Content $current -Token $docsLine -Pattern ('>[ \t]*' + [regex]::Escape(($docsLine -replace '^>\s*', ''))) -Value $DocPath
    if ($null -ne $filled) { Write-CardText -Path $Path -Content $filled; return }
    Write-CardText -Path $Path -Content (Add-P20DocsLineText -Text $current -DocsLine "$docsLine $DocPath")
}

function Add-P20BlankBeforeStamp {
    # A spec ends in prose, so the **Closed:** stamp a completion appends wants a
    # blank line before it. A file whose last line is already a stamp
    # (a note's footer) is left alone: the stamps stack, as they do on a card.
    # So is a file that already has a line for every stamp the move writes:
    # nothing is appended to it.
    param([string]$Path, [string[]]$Stamps)
    $current = [System.IO.File]::ReadAllText($Path)
    $missing = @($Stamps | Where-Object { $current -notmatch ('(?m)^' + [regex]::Escape($_)) })
    if ($missing.Count -eq 0) { return }
    $eol = "`n"
    if ($current -match "`r`n") { $eol = "`r`n" }
    $trimmed = $current.TrimEnd("`r", "`n")
    if ($trimmed -eq '') { return }
    $last = ($trimmed -split "`n")[-1].Trim()
    if ($last.StartsWith('**')) { return }
    if ($current.EndsWith($eol + $eol)) { return }
    Write-CardText -Path $Path -Content ($trimmed + $eol + $eol)
}

function Get-P20ClosedDayFor {
    # The day a file will carry after the move: its own when it has one, else -Day.
    param([string]$FileRel, [string]$Day)
    $have = Get-P20ClosedValue -Content ([System.IO.File]::ReadAllText((& $full $FileRel)))
    if ($have) { return $have }
    return $Day
}

# -- In the hub, a move stays in the hub ---------------------------------------------
# Each move this verb is about to make, and each file it is about to create,
# asked of the hub's link rule before the first of them: a file is not moved
# out of the hub, or into a folder that leads out of it, and nothing is written
# first and refused after. Only under -Hub; a repository is outside the hub by
# design.
function Assert-P20DesignMovesInHub {
    param([object[]]$Moves = @(), [string[]]$Creates = @())
    if (-not $Hub) { return }
    $checks = @()
    foreach ($m in @($Moves)) { if ($m) { $checks += , @((& $full $m[0]), (& $full $m[1])) } }
    foreach ($c in @($Creates)) { if ($c) { $checks += , @('', (& $full $c)) } }
    foreach ($c in $checks) {
        $state = Get-P20HubMoveState -Source $c[0] -Destination $c[1] -Root $promptsRoot
        if ($state.State -eq 'outside') {
            Write-CliError -Message (Format-P20OutOfHubLine -Path $state.Path) `
                -Hint 'Nothing was moved. Make it a folder in the hub, or move the design by hand.'
            exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
        }
        # A note that is a relative link is made again in its new folder: ask the host
        # before anything moves, so "nothing was moved" is true.
        if ($c[0]) { Assert-P20HubFileMovable -Source $c[0] -Destination $c[1] -Root $promptsRoot }
    }
}

# -- Staging: a repo stages and never commits; the hub follows storeSync -----------
$staged = @()
function Move-P20DesignFile {
    param([string]$FromRel, [string]$ToRel)
    $from = & $full $FromRel
    $to = & $full $ToRel
    $toDir = Split-Path -Parent $to
    if (-not (Test-Path -LiteralPath $toDir -PathType Container)) { New-Item -ItemType Directory -Path $toDir -Force | Out-Null }
    if ($Hub) {
        # A note that is a relative link is made again in its new folder, aimed
        # at the same file, so it still resolves and the stamps can write.
        Move-P20HubFile -Source $from -Destination $to -Root $promptsRoot
        $script:staged += $FromRel
        $script:staged += $ToRel
        return
    }
    $tracked = $false
    if ($inRepo) {
        Push-Location -LiteralPath $base
        try { $tracked = ((Invoke-P20TrackerRead 'git' @('ls-files', '--error-unmatch', '--', $FromRel)).Code -eq 0) }
        finally { Pop-Location }
    }
    if ($tracked) {
        Push-Location -LiteralPath $base
        try { $null = Invoke-P20TrackerRead 'git' @('mv', '--', $FromRel, $ToRel) } finally { Pop-Location }
        if (-not (Test-Path -LiteralPath $to)) { Move-Item -LiteralPath $from -Destination $to }
    }
    else {
        Move-Item -LiteralPath $from -Destination $to
    }
    $script:staged += $FromRel
    $script:staged += $ToRel
}

function Complete-P20Staging {
    param([string]$Summary)
    $paths = @($staged | Select-Object -Unique)
    if ($inRepo) {
        Push-Location -LiteralPath $base
        try { foreach ($p in $paths) { $null = Invoke-P20TrackerRead 'git' @('add', '-A', '--', $p) } } finally { Pop-Location }
        Write-Host "Staged, not committed. Suggested:" -ForegroundColor DarkGray
        Write-Host "  git commit -m `"design: $Summary`"" -ForegroundColor DarkGray
        return
    }
    $storeSync = 'none'
    if ($global:P20Config -and $global:P20Config.StoreSync) { $storeSync = [string]$global:P20Config.StoreSync }
    if ($storeSync -ne 'git') {
        Write-Host "Moved. Store is not git (storeSync='$storeSync') -- nothing committed." -ForegroundColor DarkGray
        return
    }
    $gitFailure = $null
    Push-Location -LiteralPath $promptsRoot
    try {
        # Stage by directory: a moved file's old path is gone from disk, and a
        # pathspec git no longer knows would fail a per-file add.
        $dirs = @()
        foreach ($p in $paths) {
            $abs = & $full $p
            $hubRel = $abs.Substring($promptsRoot.TrimEnd('\', '/').Length).TrimStart('\', '/') -replace '\\', '/'
            $dir = Split-Path -Parent $hubRel
            if (-not $dir) { $dir = '.' }
            $dirs += ($dir -replace '\\', '/')
        }
        $dirs = @($dirs | Select-Object -Unique)
        $add = Invoke-P20TrackerRead 'git' (@('add', '-A', '--') + $dirs)
        if ($add.Code -ne 0) {
            $gitFailure = "git add failed: $(@($add.Lines | Where-Object { $_ })[0])"
        }
        else {
            # Nothing staged (the move left no difference git can see) is not a failure.
            $staged = Invoke-P20TrackerRead 'git' (@('diff', '--cached', '--quiet', '--') + $dirs)
            if ($staged.Code -eq 0) {
                Write-Host 'Nothing to commit.' -ForegroundColor DarkGray
            }
            else {
                $commit = Invoke-P20TrackerRead 'git' @('commit', '-m', "design: $Summary")
                foreach ($line in $commit.Lines) { Write-Host $line }
                if ($commit.Code -ne 0) {
                    $gitFailure = "git commit failed: $(@($commit.Lines | Where-Object { $_ })[0])"
                }
                else { Write-Host 'Committed.' -ForegroundColor Green }
            }
        }
    }
    finally { Pop-Location }
    if ($gitFailure) {
        Write-CliError -Message "The design was moved, but it is not committed -- $gitFailure" `
            -Hint "The files are already moved in the hub. Commit them yourself (git add -A; git commit) or run '$(Get-CliPrefix)Sync'."
        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
    }
}

# One voice for what the verb does and what it would do: `Would move ...`
# under -WhatIf, `Move ...` when it is real.
function Say {
    param([string]$Verb, [string]$Rest)
    if ($WhatIf) { Write-Host "Would $Verb $Rest" }
    else { Write-Host ($Verb.Substring(0, 1).ToUpperInvariant() + $Verb.Substring(1) + ' ' + $Rest) }
}

# -- The move ------------------------------------------------------------------------
switch ($To) {
    'Spec' {
        if (-not $note) {
            Write-CliError -Message "'$title' ($($design.Short)) has no note to graduate: it is a spec standing alone."
            exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
        }
        if ($spec) {
            Write-CliError -Message "'$title' already carries its id in $($spec.Path): it is $($design.State)."
            exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
        }
        if ($note.Archived) {
            Write-CliError -Message "'$title' is $($design.State): a note in design/$archiveName/ does not graduate." `
                -Hint 'Move it back into design/ by hand first, if it is alive again.'
            exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
        }
        $stem = & $stemOf $note.Name
        $specRel = "$(& $rel ((Split-Path -Leaf $specDir)))/$stem.spec.md"
        $specPath = & $full $specRel
        if (Test-Path -LiteralPath $specPath) {
            Write-CliError -Message "$specRel already exists. Not overwriting it." `
                -Hint 'Give it the note''s id by hand if it is the spec, or move it aside.'
            exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
        }
        $templatePath = Join-Path (Join-Path $repoRoot 'templates') 'Spec.template.md'
        if (-not (Test-Path -LiteralPath $templatePath)) {
            Write-CliError -Message "The spec template is missing: $templatePath" -Hint 'The package is incomplete; update or re-clone it.'
            exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
        }
        $text = Get-Content -LiteralPath $templatePath -Raw -Encoding UTF8
        # One line: a block-scalar description carries line breaks, and the spec's frontmatter line is quoted on one.
        $desc = (([string]$design.Description) -replace '\s*\r?\n\s*', ' ').Trim().Replace('"', "'")
        # The thread line sits under the lead section with a blank line either side,
        # the place the note carries it; with no thread the slot goes, blank line and all.
        $text = $text -replace "`r`n", "`n"
        if ($design.Thread) { $text = $text.Replace("{THREAD}`n", "$threadLineWord $($design.Thread)`n") }
        else { $text = $text.Replace("{THREAD}`n`n", '').Replace("{THREAD}`n", '') }
        $text = $text.Replace('{ID}', $design.Id).Replace('{DESCRIPTION}', $desc).Replace('{TITLE}', $title)
        # The lead section carries the note's description in full, as the note's
        # own does; a note with none leaves the template's placeholder.
        $text = Set-P20DesignLeadText -Text $text -Description $desc
        $line = "- $today $stateSpec`: became $specRel in $repoName.$reasonTail"
        Assert-P20DesignMovesInHub -Creates @($specRel)
        Say 'scaffold' "$specRel from templates/Spec.template.md ($($design.Short))"
        Say 'append' "to $($note.Path): $line"
        if (-not $WhatIf) {
            # The spec folder appears with the first graduation, made here the way
            # Move-P20DesignFile makes an archive folder.
            $specDirNow = Split-Path -Parent $specPath
            if (-not (Test-Path -LiteralPath $specDirNow -PathType Container)) { New-Item -ItemType Directory -Path $specDirNow -Force | Out-Null }
            Write-CardText -Path $specPath -Content $text -New
            Add-P20JourneyLine -Path (& $full $note.Path) -NoteRel $note.Path -Line $line -Thread $design.Thread
            $staged += $specRel; $staged += $note.Path
            Complete-P20Staging -Summary "$title graduates to $specRel"
        }
    }
    'Archive' {
        if ($halfCompleted) {
            Write-CliError -Message "'$title' followed its spec, which is already archived, so the note cannot be archived as shipped or dropped." `
                -Hint "${prefix}MoveDesign $Name -To Complete moves the note after its spec."
            exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
        }
        if ($Dropped -and $spec -and -not $spec.Archived -and $design.State -eq $stateSpec) {
            # A dropped Spec: the spec and its note archive together, as -To Complete
            # does, with no -Doc -- nothing was built. Both carry Closed and Outcome.
            $word = [string]$outcomes[1]
            $label = $word.Substring(0, 1).ToUpperInvariant() + $word.Substring(1)
            $specDest = "$(& $rel ((Split-Path -Leaf $specDir)))/$archiveName/$($spec.Name)"
            if (Test-Path -LiteralPath (& $full $specDest)) {
                Write-CliError -Message "$specDest already exists. Not overwriting it."
                exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
            }
            $noteDest = ''
            if ($note -and -not $note.Archived) {
                $noteDest = "$(& $rel ((Split-Path -Leaf $designDir)))/$archiveName/$($note.Name)"
                if (Test-Path -LiteralPath (& $full $noteDest)) {
                    Write-CliError -Message "$noteDest already exists. Not overwriting it."
                    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
                }
            }
            Test-P20OutcomeAgrees -FileRel $spec.Path -Word $word
            if ($noteDest) { Test-P20OutcomeAgrees -FileRel $note.Path -Word $word }
            $notePathAfter = ''
            if ($noteDest) { $notePathAfter = $noteDest } elseif ($note) { $notePathAfter = $note.Path }
            $line = "- $today $label`:$reasonTail"
            if ($notePathAfter) { $line += " This note is now $notePathAfter and the spec is $specDest, in $repoName." }
            else { $line += " The spec is now $specDest in $repoName." }
            $noteMove = $null
            if ($noteDest) { $noteMove = @($note.Path, $noteDest) }
            Assert-P20DesignMovesInHub -Moves (@(, @($spec.Path, $specDest)) + @(, $noteMove))
            Say 'move' "$($spec.Path) -> $specDest"
            if ($noteDest) { Say 'move' "$($note.Path) -> $noteDest" }
            Say 'stamp' "$specDest with $($consts.stamps.closed) $(Get-P20ClosedDayFor $spec.Path $today) and $outcomeStamp $word"
            if ($noteDest) { Say 'stamp' "$noteDest with $($consts.stamps.closed) $(Get-P20ClosedDayFor $note.Path $today) and $outcomeStamp $word" }
            if ($notePathAfter) { Say 'append' "to $notePathAfter`: $line" }
            if (-not $WhatIf) {
                Move-P20DesignFile -FromRel $spec.Path -ToRel $specDest
                Add-P20BlankBeforeStamp -Path (& $full $specDest) -Stamps $consts.stamps.closed, $outcomeStamp
                Add-ClosedDate -Path (& $full $specDest)
                Add-P20OutcomeLine -Path (& $full $specDest) -Word $word
                if ($noteDest) {
                    Move-P20DesignFile -FromRel $note.Path -ToRel $noteDest
                    Add-ClosedDate -Path (& $full $noteDest)
                    Add-P20OutcomeLine -Path (& $full $noteDest) -Word $word
                }
                if ($notePathAfter) {
                    Add-P20JourneyLine -Path (& $full $notePathAfter) -NoteRel $note.Path -Line $line -Thread $design.Thread
                    $staged += $notePathAfter
                }
                Complete-P20Staging -Summary "$title archived ($word, spec and note)"
            }
        }
        else {
            if (-not $note) {
                Write-CliError -Message "'$title' ($($design.Short)) has no note to archive: it is a spec standing alone." `
                    -Hint '-To Complete archives a spec, with -Doc <path>.'
                exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
            }
            if ($note.Archived) {
                Write-CliError -Message "'$title' is already in $($note.Path)."
                exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
            }
            if ($spec -and -not $spec.Archived) {
                Write-CliError -Message "'$title' is $stateSpec`: its spec $($spec.Path) is live, so the note does not archive alone." `
                    -Hint "${prefix}MoveDesign $Name -To Complete -Doc <path> archives both; -To Archive -Dropped -Reason <text> drops both."
                exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
            }
            $destRel = "$(& $rel ((Split-Path -Leaf $designDir)))/$archiveName/$($note.Name)"
            if (Test-Path -LiteralPath (& $full $destRel)) {
                Write-CliError -Message "$destRel already exists. Not overwriting it."
                exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
            }
            $word = [string]$outcomes[0]
            if ($Dropped) { $word = [string]$outcomes[1] }
            $label = $word.Substring(0, 1).ToUpperInvariant() + $word.Substring(1)
            Test-P20OutcomeAgrees -FileRel $note.Path -Word $word
            if ($Dropped) { $line = "- $today $label`:$reasonTail This note is now $destRel in $repoName." }
            else { $line = "- $today $label`: shipped as written.$reasonTail This note is now $destRel in $repoName." }
            Assert-P20DesignMovesInHub -Moves @(, @($note.Path, $destRel))
            Say 'move' "$($note.Path) -> $destRel"
            Say 'stamp' "$destRel with $($consts.stamps.closed) $(Get-P20ClosedDayFor $note.Path $today) and $outcomeStamp $word"
            Say 'append' "to $destRel`: $line"
            if (-not $WhatIf) {
                Move-P20DesignFile -FromRel $note.Path -ToRel $destRel
                $dest = & $full $destRel
                Add-ClosedDate -Path $dest
                Add-P20OutcomeLine -Path $dest -Word $word
                Add-P20JourneyLine -Path $dest -NoteRel $note.Path -Line $line -Thread $design.Thread
                Complete-P20Staging -Summary "$title archived ($word)"
            }
        }
    }
    'Complete' {
        if ($halfCompleted) {
            # The spec was completed with its docs; only the note is left behind.
            # Nothing is asked of -Doc, and the spec is not touched.
            $specText = [System.IO.File]::ReadAllText((& $full $spec.Path)) -replace "`r`n", "`n"
            if (-not [string]::IsNullOrWhiteSpace($Doc)) {
                if ((Get-P20DocsValue -Text $specText) -eq '') {
                    Write-CliError -Message "$($spec.Path) is already archived and names no document, so -Doc has nowhere to go." `
                        -Hint "${prefix}MoveDesign $Name -To Complete, with no -Doc, moves the note after its spec."
                    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
                }
                Test-P20DocsAgree -FileRel $spec.Path -DocRel ((& $rel $Doc.Trim()).TrimStart('/'))
            }
            $closedMatch = [regex]::Match($specText, '(?m)^' + [regex]::Escape([string]$consts.stamps.closed) + '[ \t]*([0-9]{4}-[0-9]{2}-[0-9]{2})')
            $closedDay = ''
            if ($closedMatch.Success) { $closedDay = $closedMatch.Groups[1].Value }
            $noteDest = "$(& $rel ((Split-Path -Leaf $designDir)))/$archiveName/$($note.Name)"
            if (Test-Path -LiteralPath (& $full $noteDest)) {
                Write-CliError -Message "$noteDest already exists. Not overwriting it."
                exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
            }
            if ($closedDay) { $followed = "followed its spec, which was completed on $closedDay." }
            else { $followed = 'followed its spec, which has no Closed date.' }
            $line = "- $today $stateComplete`: $followed$reasonTail This note is now $noteDest and the spec is $($spec.Path), in $repoName."
            $stampDay = $closedDay
            if (-not $stampDay) { $stampDay = $today }
            Assert-P20DesignMovesInHub -Moves @(, @($note.Path, $noteDest))
            if (-not $closedDay) {
                Write-Host "Note: $($spec.Path) has no $($consts.stamps.closed) line, so the note is stamped with today, $today." -ForegroundColor Yellow
            }
            Say 'move' "$($note.Path) -> $noteDest"
            Say 'stamp' "$noteDest with $($consts.stamps.closed) $(Get-P20ClosedDayFor $note.Path $stampDay)"
            Say 'append' "to $noteDest`: $line"
            if (-not $WhatIf) {
                Move-P20DesignFile -FromRel $note.Path -ToRel $noteDest
                Add-ClosedDate -Path (& $full $noteDest) -Date $closedDay
                Add-P20JourneyLine -Path (& $full $noteDest) -NoteRel $note.Path -Line $line -Thread $design.Thread
                Complete-P20Staging -Summary "$title complete; the note follows its spec"
            }
        }
        else {
            if (-not $spec -or $spec.Archived -or $design.State -ne $stateSpec) {
                Write-CliError -Message "'$title' is $($design.State), not $stateSpec`: only a design whose spec is live completes." `
                    -Hint 'A note alone archives with -To Archive; a Complete design is already in both archives.'
                exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
            }
            if ([string]::IsNullOrWhiteSpace($Doc)) {
                Write-CliError -Message "'$title' is not complete until its durable part has a home: -Doc <path> names the document it landed in." `
                    -Hint "${prefix}MoveDesign $Name -To Complete -Doc docs/<file>.md"
                exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
            }
            $docRel = (& $rel $Doc.Trim()).TrimStart('/')
            if ($spaceEntry -and $Hub) {
                # -Hub -Space: the hub holds the design, the Space's own repository
                # holds the docs it landed in (docs/hub/design.md, "The file", the
                # `> Docs:` row).
                # So -Doc is looked for in a clone of that repository on this
                # machine; with no clone here there is nothing to check it against,
                # and it is taken as written, said once.
                $checkout = Resolve-P20SpaceCheckout -OrgUrl ([string]$spaceEntry.org) -Projects $spaceEntry.projects `
                    -Configured (Get-P20ConfiguredCheckout -Slug ([string]$spaceEntry.slug)) `
                    -ConfiguredKey (Get-P20SpaceCheckoutKey -Slug ([string]$spaceEntry.slug)) `
                    -Candidates (Get-P20SpaceCheckoutCandidates)
                if ($checkout.Root) {
                    $docAt = Join-Path $checkout.Root ($docRel -replace '/', [IO.Path]::DirectorySeparatorChar)
                    if (-not (Test-Path -LiteralPath $docAt -PathType Leaf)) {
                        Write-CliError -Message "-Doc $docRel does not exist in $($checkout.Repo), the $spaceLabel Space's repository, checked out at $($checkout.Root)." `
                            -Hint 'The docs land first, in the Space''s repository; the spec completes after.'
                        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
                    }
                    Write-Host "Doc: $docRel in $($checkout.Repo) at $($checkout.Root)"
                }
                else {
                    Write-Host "Note: -Doc $docRel is taken as written, not checked: for the $spaceLabel Space, $($checkout.Reason)." -ForegroundColor Yellow
                }
            }
            elseif (-not (Test-Path -LiteralPath (& $full $docRel) -PathType Leaf)) {
                Write-CliError -Message "-Doc $docRel does not exist in $where." `
                    -Hint 'The docs land first; the spec completes after.'
                exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
            }
            $specDest = "$(& $rel ((Split-Path -Leaf $specDir)))/$archiveName/$($spec.Name)"
            if (Test-Path -LiteralPath (& $full $specDest)) {
                Write-CliError -Message "$specDest already exists. Not overwriting it."
                exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
            }
            $noteDest = ''
            if ($note -and -not $note.Archived) {
                $noteDest = "$(& $rel ((Split-Path -Leaf $designDir)))/$archiveName/$($note.Name)"
                if (Test-Path -LiteralPath (& $full $noteDest)) {
                    Write-CliError -Message "$noteDest already exists. Not overwriting it."
                    exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
                }
            }
            Test-P20DocsAgree -FileRel $spec.Path -DocRel $docRel
            $notePathAfter = ''
            if ($noteDest) { $notePathAfter = $noteDest } elseif ($note) { $notePathAfter = $note.Path }
            $line = "- $today $stateComplete`: built. The docs are $docRel.$reasonTail"
            if ($notePathAfter) { $line += " This note is now $notePathAfter and the spec is $specDest, in $repoName." }
            else { $line += " The spec is now $specDest in $repoName." }
            $noteMove = $null
            if ($noteDest) { $noteMove = @($note.Path, $noteDest) }
            Assert-P20DesignMovesInHub -Moves (@(, @($spec.Path, $specDest)) + @(, $noteMove))
            Say 'move' "$($spec.Path) -> $specDest"
            if ($noteDest) { Say 'move' "$($note.Path) -> $noteDest" }
            $specDay = Get-P20ClosedDayFor $spec.Path $today
            $noteDay = $specDay
            if ($noteDest) { $noteDay = Get-P20ClosedDayFor $note.Path $today }
            if ($noteDay -eq $specDay) { Say 'write' "'$docsLine $docRel' into $specDest and stamp both with $($consts.stamps.closed) $specDay" }
            else { Say 'write' "'$docsLine $docRel' into $specDest and stamp it with $($consts.stamps.closed) $specDay and $noteDest with $($consts.stamps.closed) $noteDay" }
            if ($notePathAfter) { Say 'append' "to $notePathAfter`: $line" }
            if (-not $WhatIf) {
                Move-P20DesignFile -FromRel $spec.Path -ToRel $specDest
                Add-P20DocsLine -Path (& $full $specDest) -DocPath $docRel
                Add-P20BlankBeforeStamp -Path (& $full $specDest) -Stamps $consts.stamps.closed
                Add-ClosedDate -Path (& $full $specDest)
                if ($noteDest) {
                    Move-P20DesignFile -FromRel $note.Path -ToRel $noteDest
                    Add-ClosedDate -Path (& $full $noteDest)
                }
                if ($notePathAfter) {
                    $noteOrigRel = $note.Path
                    Add-P20JourneyLine -Path (& $full $notePathAfter) -NoteRel $noteOrigRel -Line $line -Thread $design.Thread
                    $staged += $notePathAfter
                }
                Complete-P20Staging -Summary "$title complete; docs in $docRel"
            }
        }
    }
}

if ($WhatIf) { Write-Host 'Nothing was written (-WhatIf).' -ForegroundColor DarkGray }
else {
    Write-Host "Moved: '$title' -> $To." -ForegroundColor Green
    if (Get-Command Write-ToolkitLog -ErrorAction SilentlyContinue) {
        Write-ToolkitLog -Type CMD -Source "$($prefix)MoveDesign" -Detail "$($design.Short) -> $To"
    }
}
exit 0
