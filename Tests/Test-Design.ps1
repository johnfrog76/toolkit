<#
.SYNOPSIS
    The design lifecycle's reader, this half (L2; docs/hub/design.md, "The file"
    and "State -- derived, never stored").
.DESCRIPTION
    Three things, none of them a verb -- the verb is L3's MoveDesign, and it will
    refuse by the rule pinned here:

      - the STATE RULE, Resolve-P20DesignState, over the ONE table both halves
        assert (Tests/fixtures/design/states.json; Tests/test_design.py is the
        agent's side of it) -- state, outcome, mismatch and Closed, row for row;
      - the TITLE RULE, Get-P20DesignTitle, over the ONE table both halves
        assert (Tests/fixtures/design/titles.json; Tests/test_design.py is the
        agent's side) -- a leading `# `, else the line after `## Title`, else
        the file's name;
      - the TREE READER, Read-P20DesignTree, over a scratch tree: the four
        folders, grouping by id, a file with no id counted and not shown, two
        notes with one id a conflict, README.md skipped, CRLF read the same,
        the row's words (title, description, thread, Docs), road order, and
        the structure flags;
      - the SURFACES ROW, "Design lifecycle" in Get-P20OptionalSurfaces: `not
        configured` with no design/ or with nothing but a README in it, `on`
        when every file is stamped, `off` with the count when one is not --
        and its question;
      - a file that CANNOT BE READ: skipped and named by the tree read, counted
        by the row, named in one line by StampDesign and MoveDesign typed in a
        fresh shell, refused when MoveDesign, NewPrompt -Design or NewItem
        -FromDesign is aimed at it, and never guessed at as the other half of
        a design (StampDesign leaves its twin alone, MoveDesign refuses).

    Run:  pwsh -File Tests/Test-Design.ps1
    Or:   {cliPrefix}TestToolkit -Design
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pkgRoot = Split-Path $scriptDir -Parent

. (Join-Path $pkgRoot 'Scripts/Get-Consts.ps1')
. (Join-Path $pkgRoot 'Scripts/Resolve-HubConfig.ps1')
. (Join-Path $pkgRoot 'Scripts/Read-DesignTree.ps1')
. (Join-Path $PSScriptRoot 'Get-TestHost.ps1')

# -- Test harness --------------------------------------------------------------

$script:passed = 0
$script:failed = 0
$script:errors = @()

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
    if ("$Expected" -eq "$Actual") {
        $script:passed++
        Write-Host "  PASS  $TestName" -ForegroundColor Green
    }
    else {
        $script:failed++
        $msg = "  FAIL  $TestName -- expected '$Expected', got '$Actual'"
        $script:errors += $msg
        Write-Host $msg -ForegroundColor Red
    }
}

function Write-Lf {
    # UTF-8, no BOM, LF -- or CRLF when asked: the bytes a card has (AGENTS.md).
    param([string]$Path, [string]$Text, [switch]$Crlf)
    $dir = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $normal = $Text -replace "`r`n", "`n"
    if ($Crlf) { $normal = $normal -replace "`n", "`r`n" }
    [System.IO.File]::WriteAllText($Path, $normal, (New-Object System.Text.UTF8Encoding($false)))
}

$consts = Get-P20Consts
$closedStamp = [string]$consts.stamps.closed
$outcomeStamp = [string]$consts.stamps.outcome
$docsLine = [string]$consts.design.docsLine
$idKey = [string]$consts.design.idKey

$base = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-design-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $base -Force | Out-Null

try {
    # -- 1. The state rule over the shared table -----------------------------
    Write-Host ""
    Write-Host "-- Resolve-P20DesignState: the shared table --------------" -ForegroundColor Cyan

    $table = Get-Content (Join-Path $pkgRoot 'Tests/fixtures/design/states.json') -Raw | ConvertFrom-Json
    Assert-True 'the table has rows' (@($table.rows).Count -ge 7)
    foreach ($row in $table.rows) {
        $note = 'none'; if ($row.note) { $note = [string]$row.note }
        $spec = 'none'; if ($row.spec) { $spec = [string]$row.spec }
        $eol = "`n"; if ($row.crlf) { $eol = "`r`n" }
        $noteText = "# N$eol$eol" + (@($row.noteLines) -join $eol) + $eol
        $specText = "# S$eol$eol" + (@($row.specLines) -join $eol) + $eol
        $r = Resolve-P20DesignState -Note $note -Spec $spec -NoteText $noteText -SpecText $specText
        $e = $row.expected
        $expectedOutcome = ''; if ($e.outcome) { $expectedOutcome = [string]$e.outcome }
        Assert-Equal "$($row.name): state" $e.state $r.State
        Assert-Equal "$($row.name): outcome" $expectedOutcome $r.Outcome
        Assert-Equal "$($row.name): mismatch" ([bool]$e.mismatch) $r.Mismatch
        Assert-Equal "$($row.name): closed" ([string]$e.closed) $r.Closed
        if ($null -ne $e.PSObject.Properties['docs']) {
            Assert-Equal "$($row.name): docs" ([string]$e.docs) (Get-P20DocsValue -Text $specText)
        }
    }

    # -- 1b. The title rule over the shared table -----------------------------
    # Get-P20DesignTitle over the ONE table the agent's parse_doc asserts too
    # (Tests/fixtures/design/titles.json; Tests/test_design.py is its side).
    Write-Host ""
    Write-Host "-- Get-P20DesignTitle: the shared table -----------------" -ForegroundColor Cyan

    $titleTable = Get-Content (Join-Path $pkgRoot 'Tests/fixtures/design/titles.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-True 'the title table has its rows' (@($titleTable.rows).Count -ge 4)
    foreach ($row in @($titleTable.rows)) {
        $eol = "`n"
        if ($row.crlf) { $eol = "`r`n" }
        $text = (@($row.lines) -join $eol) + $eol
        Assert-Equal "title: $($row.name)" ([string]$row.expected) (Get-P20DesignTitle -Text $text -Name ([string]$row.file))
    }

    # -- 1c. The front-matter value rule over the shared table ----------------
    # Get-P20FrontValue over the ONE table the agent's _front asserts too
    # (Tests/fixtures/front-matter/table.json; Tests/test_front_matter.py is its side).
    Write-Host ""
    Write-Host "-- Get-P20FrontValue: the shared table ------------------" -ForegroundColor Cyan

    $frontTable = Get-Content (Join-Path $pkgRoot 'Tests/fixtures/front-matter/table.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-True 'the front-matter table has its rows' (@($frontTable.rows).Count -ge 30)
    foreach ($row in @($frontTable.rows)) {
        $expectedFront = @{}
        foreach ($prop in $row.front.PSObject.Properties) { $expectedFront[$prop.Name] = [string]$prop.Value }
        foreach ($key in @('description', 'title', 'id', 'category', 'name', 'some-key', 'other_key', 'positions')) {
            $got = Get-P20FrontValue -Text ([string]$row.text) -Key $key
            if ($expectedFront.ContainsKey($key)) {
                Assert-True "front: $($row.name) [$key]" (($null -ne $got) -and ([string]$got -ceq $expectedFront[$key])) "expected '$($expectedFront[$key])', got '$got'"
            }
            else {
                Assert-True "front: $($row.name) [$key] is null" ($null -eq $got)
            }
        }
    }

    # The lead section: both templates open with it under the title, and the
    # writers fill it from the description (docs/hub/design.md, "The file").
    Write-Host ""
    Write-Host "-- The lead section: the templates and its fill ----------" -ForegroundColor Cyan

    $leadHeading = Get-P20DesignLeadHeading
    foreach ($tpl in @('DesignNote.template.md', 'Spec.template.md')) {
        $tplText = (Get-Content (Join-Path $pkgRoot "templates/$tpl") -Raw -Encoding UTF8) -replace "`r`n", "`n"
        $heads = @([regex]::Matches($tplText, '(?m)^#{1,6} .*$') | ForEach-Object { $_.Value })
        Assert-Equal "${tpl}: the first heading after the title is the lead" $leadHeading $heads[1]
        $filled = Set-P20DesignLeadText -Text $tplText.Replace('{THREAD}', '> GitHub: u') -Description 'What it is. Why it matters.'
        Assert-True "${tpl}: the fill puts the description under the lead" ($filled.Contains("$leadHeading`n`nWhat it is. Why it matters.`n`n"))
        Assert-Equal "${tpl}: an empty description leaves the template's words" $tplText (Set-P20DesignLeadText -Text $tplText -Description '')
        $docs = (Add-P20DocsLineText -Text $filled -DocsLine '> Docs: d.md') -split "`n"
        $leadAt = [array]::IndexOf($docs, $leadHeading)
        Assert-Equal "${tpl}: a Docs line goes under the lead's paragraph" '> Docs: d.md' $docs[$leadAt + 4]
    }
    Assert-True 'the spec template keeps its version line below the lead' ((Get-Content (Join-Path $pkgRoot 'templates/Spec.template.md') -Raw -Encoding UTF8) -match "(?s)## What is it.*Version 0\.1.*## 1\. Problem")

    # -- 2. The tree reader --------------------------------------------------
    Write-Host ""
    Write-Host "-- Read-P20DesignTree: a scratch tree ---------------------" -ForegroundColor Cyan

    $tree = Join-Path $base 'repo'
    $idPair = 'aaaaaaaa-0000-4000-8000-000000000001'
    $idAlone = 'aaaaaaaa-0000-4000-8000-000000000002'
    $idDropped = 'aaaaaaaa-0000-4000-8000-000000000003'
    $idTwice = 'aaaaaaaa-0000-4000-8000-000000000004'
    $idSpecOnly = 'aaaaaaaa-0000-4000-8000-000000000005'
    $idLeft = 'aaaaaaaa-0000-4000-8000-000000000006'
    Write-Lf (Join-Path $tree 'design/pair.md') "---`n${idKey}: $idPair`ndescription: `"The pair's one line`"`n---`n`n# Feature: the pair`n`n> GitHub: https://github.com/o/r/issues/7`n`nBody.`n"
    Write-Lf (Join-Path $tree 'spec/pair.spec.md') "---`n${idKey}: $idPair`ndescription: `"not the row's line`"`n---`n`n# Pair (spec)`n"
    Write-Lf (Join-Path $tree 'design/alone.md') "---`n${idKey}: $idAlone`n---`n`n# A note alone`n" -Crlf
    Write-Lf (Join-Path $tree 'design/archive/dropped.md') "---`n${idKey}: $idDropped`n---`n`n# An idea that never made it`n`n$closedStamp 2026-11-20`n$outcomeStamp dropped`n"
    Write-Lf (Join-Path $tree 'design/unstamped.md') "# No id here`n"
    Write-Lf (Join-Path $tree 'design/README.md') "# Not a design`n"
    Write-Lf (Join-Path $tree 'design/twice-a.md') "---`n${idKey}: $idTwice`n---`n`n# Twice A`n"
    Write-Lf (Join-Path $tree 'design/twice-b.md') "---`n${idKey}: $idTwice`n---`n`n# Twice B`n"
    Write-Lf (Join-Path $tree 'spec/archive/built.spec.md') "---`n${idKey}: $idSpecOnly`ndescription: 'Built and documented'`n---`n`n# Built (spec)`n`n$docsLine docs/hub/built.md`n`n$closedStamp 2026-10-01`n"
    Write-Lf (Join-Path $tree 'design/left.md') "---`n${idKey}: $idLeft`n---`n`n# Left behind`n"
    Write-Lf (Join-Path $tree 'spec/archive/left.spec.md') "---`n${idKey}: $idLeft`n---`n`n# Left (spec)`n`n$closedStamp 2026-10-02`n"

    $read = Read-P20DesignTree -DesignDir (Join-Path $tree 'design') -SpecDir (Join-Path $tree 'spec') -Base $tree
    Assert-True 'structure: design/ is there' ([bool]$read.Structure.design)
    Assert-True 'structure: spec/ is there' ([bool]$read.Structure.spec)
    $by = @{}
    foreach ($d in $read.Designs) { $by[$d.Id] = $d }
    Assert-Equal 'five designs are shown' 5 @($read.Designs).Count
    Assert-Equal 'the states come in road order' 'Design,Spec,Complete,Complete,Archived' (@($read.Designs | ForEach-Object { $_.State }) -join ',')
    Assert-Equal 'within a state, by title' 'Built (spec),Left behind' (@($read.Designs | Where-Object { $_.State -eq 'Complete' } | ForEach-Object { $_.Title }) -join ',')

    $pair = $by[$idPair]
    Assert-Equal 'the pair is a Spec' 'Spec' $pair.State
    Assert-Equal 'its title is the note''s heading' 'Feature: the pair' $pair.Title
    Assert-Equal 'its description is the note''s, not the spec''s' "The pair's one line" $pair.Description
    Assert-Equal 'its thread is read' 'https://github.com/o/r/issues/7' $pair.Thread
    Assert-Equal 'its note path is relative, forward slashes' 'design/pair.md' $pair.Note.Path
    Assert-Equal 'its spec path too' 'spec/pair.spec.md' $pair.Spec.Path
    Assert-Equal 'the short id is eight characters' 'aaaaaaaa' $pair.Short
    Assert-True 'nothing is closed on a Spec' ($pair.Closed -eq '')

    $alone = $by[$idAlone]
    Assert-Equal 'a CRLF note alone is a Design' 'Design' $alone.State
    Assert-Equal 'and its title reads without a CR' 'A note alone' $alone.Title
    Assert-True 'it has no spec' ($null -eq $alone.Spec)
    Assert-Equal 'a note with no > GitHub: line has no thread' '' $alone.Thread

    $dropped = $by[$idDropped]
    Assert-Equal 'an archived note alone is Archived' 'Archived' $dropped.State
    Assert-Equal 'with its outcome' 'dropped' $dropped.Outcome
    Assert-Equal 'and its Closed date' '2026-11-20' $dropped.Closed
    Assert-True 'its note is marked archived' ([bool]$dropped.Note.Archived)

    $built = $by[$idSpecOnly]
    Assert-Equal 'an archived spec with no note is Complete' 'Complete' $built.State
    Assert-Equal 'its words come from the spec' 'Built and documented' $built.Description
    Assert-Equal 'its Docs line is read' 'docs/hub/built.md' $built.Docs
    Assert-Equal 'its Closed date is the spec''s' '2026-10-01' $built.Closed
    Assert-True 'it has no note' ($null -eq $built.Note)

    $left = $by[$idLeft]
    Assert-Equal 'a note left behind: the spec''s folder wins' 'Complete' $left.State
    Assert-True 'and the row says the two disagree' ([bool]$left.Mismatch)
    Assert-True 'the pair does not disagree' (-not [bool]$pair.Mismatch)

    Assert-Equal 'three files are not shown' 3 @($read.NotShown).Count
    $noId = @($read.NotShown | Where-Object { $_.Reason -eq 'no id' })
    Assert-Equal 'one of them has no id' 1 $noId.Count
    Assert-Equal 'and it is named by path' 'design/unstamped.md' $noId[0].Path
    $twice = @($read.NotShown | Where-Object { $_.Path -like 'design/twice-*' })
    Assert-Equal 'two notes with one id are both counted' 2 $twice.Count
    Assert-Equal 'with the reason naming the id' '2 notes carry the id aaaaaaaa' $twice[0].Reason
    Assert-True 'README.md is not a design and is not counted' (-not ($read.NotShown | Where-Object { $_.Path -like '*README*' }))
    Assert-True 'and the conflicting id is not among the designs' (-not $by.ContainsKey($idTwice))

    $noSpec = Join-Path $base 'nospec'
    Write-Lf (Join-Path $noSpec 'design/only.md') "---`n${idKey}: $idAlone`n---`n`n# Only`n"
    $read2 = Read-P20DesignTree -DesignDir (Join-Path $noSpec 'design') -SpecDir (Join-Path $noSpec 'spec')
    Assert-True 'a tree with no spec/ says so' (-not [bool]$read2.Structure.spec)
    Assert-Equal 'and still lists its notes' 1 @($read2.Designs).Count
    $empty = Join-Path $base 'empty'
    New-Item -ItemType Directory -Path $empty -Force | Out-Null
    $read3 = Read-P20DesignTree -DesignDir (Join-Path $empty 'design') -SpecDir (Join-Path $empty 'spec')
    Assert-True 'no folders at all: no structure, nothing shown, nothing counted' ((-not [bool]$read3.Structure.design) -and (@($read3.Designs).Count -eq 0) -and (@($read3.NotShown).Count -eq 0))

    # A note the public export has been over: its > GitHub: header and its Journey
    # Thread: lines are gone (the public tracker starts fresh), and a note made by
    # NewDesign has none until MoveDesign threads it. Both read as a design with no
    # thread, and nothing else in the row changes.
    $createdStamp = [string]$consts.stamps.created
    $exported = Join-Path $base 'exported'
    $idExported = 'aaaaaaaa-0000-4000-8000-000000000007'
    $exportedNote = "---`n${idKey}: $idExported`ndescription: `"Exported, no thread`"`n---`n`n# Feature: exported`n`n> **The living card.** Its spec is spec/exported.spec.md.`n`n## Journey`n`n- 2026-10-04 Design: written as design/exported.md in the repository.`n- 2026-10-05 Spec: became spec/exported.spec.md in the repository.`n`n$createdStamp 2026-10-04`n"
    Write-Lf (Join-Path $exported 'design/exported.md') $exportedNote
    Write-Lf (Join-Path $exported 'spec/exported.spec.md') "---`n${idKey}: $idExported`n---`n`n# Exported (spec)`n"
    $readE = Read-P20DesignTree -DesignDir (Join-Path $exported 'design') -SpecDir (Join-Path $exported 'spec') -Base $exported
    Assert-Equal 'an exported note is still a design' 1 @($readE.Designs).Count
    $ex = $readE.Designs[0]
    Assert-Equal 'it is read as a Spec, with its id' "Spec $idExported" "$($ex.State) $($ex.Id)"
    Assert-Equal 'its title and description are read' 'Feature: exported|Exported, no thread' "$($ex.Title)|$($ex.Description)"
    Assert-Equal 'its thread is empty, not an error' '' $ex.Thread
    Assert-Equal 'and nothing is left out of the row' 0 @($readE.NotShown).Count

    # -- 3. The surfaces row -------------------------------------------------
    Write-Host ""
    Write-Host "-- Get-P20OptionalSurfaces: the Design lifecycle row -----" -ForegroundColor Cyan

    . (Join-Path $pkgRoot 'Scripts/Get-OptionalSurfaces.ps1')
    $states = Get-P20SurfaceStates
    $hasGit = [bool](Get-Command git -ErrorAction SilentlyContinue)

    function Get-DesignRow {
        param([string]$In)
        Push-Location $In
        try { return (Get-P20OptionalSurfaces -Prefix 'tk' -PackageRoot $pkgRoot | Where-Object { $_.key -eq 'design' }) }
        finally { Pop-Location }
    }

    $plain = Join-Path $base 'plain'
    New-Item -ItemType Directory -Path $plain -Force | Out-Null
    $row = Get-DesignRow -In $plain
    Assert-True 'the row is in the inventory' ($null -ne $row)
    Assert-Equal 'its title' 'Design lifecycle' $row.title
    Assert-Equal 'outside a repository it is not configured' $states.Unset $row.state
    Assert-True 'and it carries its question' ([bool]$row.question) "question: '$($row.question)'"
    Assert-True 'the config line names StampDesign' ($row.config -like '*StampDesign*')

    if ($hasGit) {
        $stamped = Join-Path $base 'stamped'
        New-Item -ItemType Directory -Path $stamped -Force | Out-Null
        Push-Location $stamped
        try { $null = Invoke-P20TestGit init -q . } finally { Pop-Location }
        Write-Lf (Join-Path $stamped 'design/one.md') "---`n${idKey}: $idAlone`n---`n`n# One`n"
        $row = Get-DesignRow -In $stamped
        Assert-Equal 'a repository whose files are all stamped is on' $states.On $row.state
        Assert-True 'and the note counts its designs' ($row.note -like '1 designs*') "note: '$($row.note)'"

        Write-Lf (Join-Path $stamped 'spec/archive/old.spec.md') "# Old, unstamped`n"
        $row = Get-DesignRow -In $stamped
        Assert-Equal 'one unstamped file and the row is off' $states.Off $row.state
        Assert-True 'with the count in the note' ($row.note -like '1 file not stamped*') "note: '$($row.note)'"
        Assert-Equal 'and the config line is the stamp' 'tkStampDesign' $row.config

        # The folders with nothing but a README in them: a product that has not written its
        # first note has not answered, so the row is not configured, not `on` with 0 designs.
        $readmeOnly = Join-Path $base 'readme-only'
        New-Item -ItemType Directory -Path $readmeOnly -Force | Out-Null
        Push-Location $readmeOnly
        try { $null = Invoke-P20TestGit init -q . } finally { Pop-Location }
        Write-Lf (Join-Path $readmeOnly 'design/README.md') "# Design notes`n"
        Write-Lf (Join-Path $readmeOnly 'spec/README.md') "# Specs`n"
        $row = Get-DesignRow -In $readmeOnly
        Assert-Equal 'a repository whose design/ holds only a README is not configured' $states.Unset $row.state
        Assert-True 'and the note says there is nothing yet' ($row.note -like 'no designs in this repository yet*') "note: '$($row.note)'"
        Assert-True 'with the config line that starts one' ($row.config -like '*StampDesign*') "config: '$($row.config)'"

        $nodesign = Join-Path $base 'nodesign'
        New-Item -ItemType Directory -Path $nodesign -Force | Out-Null
        Push-Location $nodesign
        try { $null = Invoke-P20TestGit init -q . } finally { Pop-Location }
        $row = Get-DesignRow -In $nodesign
        Assert-Equal 'a repository with no design/ is not configured' $states.Unset $row.state
    }
    else {
        Write-Host "  SKIP  the repository cases need git on the PATH" -ForegroundColor Yellow
    }
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally {
    Remove-Item -LiteralPath $base -Recurse -Force -ErrorAction SilentlyContinue
}

# -- A design file that cannot be read -------------------------------------------
# One file in the hub's design/ the disk will not hand over: the tree read skips
# it and names it with the operating system's reason, the Design lifecycle row
# counts it, a design verb typed in a fresh shell names it in one line and
# finishes, and a verb aimed at it refuses. The agent's side is
# Tests/test_studio.py's TheUnreadableNote. The file is locked by removing its
# read permission on macOS and Linux, and on Windows (5.1 and 7) by holding it
# open with FileShare.None, which a chmod does not do there. Where neither stops
# a read (running as root), the cases are skipped by name.
Write-Host ""
Write-Host "-- An unreadable design file: the reason, with no path in it" -ForegroundColor Cyan
try {
    # The stripper over messages of every host's shape -- no file is locked for these.
    $mkErr = {
        param([string]$Message, [string]$Inner = '')
        if ($Inner) { return (New-Object System.UnauthorizedAccessException -ArgumentList $Message, (New-Object System.IO.IOException -ArgumentList $Inner)) }
        return (New-Object System.UnauthorizedAccessException -ArgumentList $Message)
    }
    $denied = 'Access to the path is denied'
    $given = '/h/design/x.md'
    Assert-Equal 'the path as given comes out' $denied (Get-P20UnreadableReason -Exception (& $mkErr "Access to the path '$given' is denied.") -Path $given)
    $given = 'h//design/../design/x.md'
    $full = [System.IO.Path]::GetFullPath($given)
    Assert-Equal 'a relative path with .. and a doubled separator, as .NET spells it, comes out' $denied (Get-P20UnreadableReason -Exception (& $mkErr "Access to the path '$full' is denied.") -Path $given)
    Assert-Equal 'a separator turned round comes out' $denied (Get-P20UnreadableReason -Exception (& $mkErr "Access to the path 'C:\Users\me\hub\design\x.md' is denied.") -Path 'C:/Users/me/hub/design/x.md')
    Assert-Equal 'an 8.3 name expanded comes out' 'The process cannot access the file because it is being used by another process' (Get-P20UnreadableReason -Exception (& $mkErr "The process cannot access the file 'C:\Program Files\hub\design\x.md' because it is being used by another process.") -Path 'C:\PROGRA~1\hub\design\x.md')
    Assert-Equal 'a bare drive-letter path comes out' 'Could not find a part of the path' (Get-P20UnreadableReason -Exception (& $mkErr 'Could not find a part of the path C:\hub\design\x.md.') -Path 'D:\elsewhere.md')
    Assert-Equal 'the innermost message is the operating system''s' 'Permission denied' (Get-P20UnreadableReason -Exception (& $mkErr "Access to the path '/h/x.md' is denied." 'Permission denied') -Path '/h/x.md')
    Assert-Equal 'a message that was nothing but the path leaves the type''s name' 'UnauthorizedAccessException' (Get-P20UnreadableReason -Exception (& $mkErr "'/h/x.md'") -Path '/elsewhere')
}
catch {
    Assert-True 'the reason cases ran to the end without a terminating error' $false $_.Exception.Message
}

Write-Host ""
Write-Host "-- An unreadable design file: skipped and named ---------" -ForegroundColor Cyan
$uBase = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-design-u-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$uIsWindows = ($PSVersionTable.PSEdition -eq 'Desktop') -or ($env:OS -eq 'Windows_NT')
$uModeType = 'System.IO.UnixFileMode' -as [type]
$uStreams = New-Object System.Collections.ArrayList
$uLockedPaths = New-Object System.Collections.ArrayList
$uLock = {
    param([string]$Path)
    if ($uIsWindows) {
        $fs = New-Object System.IO.FileStream -ArgumentList $Path, ([System.IO.FileMode]::Open), ([System.IO.FileAccess]::ReadWrite), ([System.IO.FileShare]::None)
        $null = $uStreams.Add($fs)
    }
    else {
        [System.IO.File]::SetUnixFileMode($Path, [Enum]::ToObject($uModeType, 0))
        $null = $uLockedPaths.Add($Path)
    }
}
try {
    $uWhy = ''
    if (-not $uIsWindows -and ($null -eq $uModeType -or $null -eq [System.IO.File].GetMethod('SetUnixFileMode', [type[]]@([string], $uModeType)))) {
        $uWhy = 'this PowerShell cannot set a file''s Unix mode'
    }
    $uHub = Join-Path $uBase 'hub'
    $pHub = Join-Path $uBase 'pairs'
    $hubJson = '{ "orgs": [ { "slug": "demo", "name": "Demo", "status": "local", "promptsFolder": "demo" } ] }'
    foreach ($h in @($uHub, $pHub)) {
        Write-Lf (Join-Path $h 'demo/current/.keep') ''
        Write-Lf (Join-Path $h 'hub.json') $hubJson
    }
    $idGood = 'bbbbbbbb-0000-4000-8000-000000000001'
    $idLocked = 'bbbbbbbb-0000-4000-8000-000000000002'
    Write-Lf (Join-Path $uHub 'design/good.md') "---`n${idKey}: $idGood`n---`n`n# A good note`n`n**Created:** 2026-11-01`n"
    $uLocked = Join-Path $uHub 'design/locked.md'
    Write-Lf $uLocked "---`n${idKey}: $idLocked`n---`n`n# Locked`n"
    # The pairs: a locked note with an id beside its spec with none (one stem),
    # and a locked note whose spec has another stem and the same id.
    $idFoo = 'aaaaaaaa-1111-4000-8000-000000000001'
    $idBar = 'cccccccc-0000-4000-8000-000000000003'
    $pFoo = Join-Path $pHub 'design/foo.md'
    $pBar = Join-Path $pHub 'design/bar.md'
    Write-Lf $pFoo "---`n${idKey}: $idFoo`n---`n`n# Foo`n"
    Write-Lf (Join-Path $pHub 'spec/foo.spec.md') "# Foo (spec)`n"
    Write-Lf $pBar "---`n${idKey}: $idBar`n---`n`n# Bar`n`n**Created:** 2026-11-01`n"
    Write-Lf (Join-Path $pHub 'spec/bar-final.spec.md') "---`n${idKey}: $idBar`n---`n`n# Bar (spec)`n"
    Write-Lf (Join-Path $pHub 'docs/bar.md') "# Bar`n"
    if (-not $uWhy) {
        foreach ($p in @($uLocked, $pFoo, $pBar)) { & $uLock $p }
        $stillReads = $true
        try { $null = [System.IO.File]::ReadAllText($uLocked); $stillReads = $true } catch { $stillReads = $false }
        if ($stillReads) { $uWhy = 'removing the read permission does not stop this process reading (running as root)' }
    }
    if ($uWhy) {
        Write-Host "  SKIP  the unreadable-file cases: $uWhy" -ForegroundColor Yellow
    }
    else {
        $uRead = Read-P20DesignTree -DesignDir (Join-Path $uHub 'design') -SpecDir (Join-Path $uHub 'spec') -Base $uHub
        Assert-Equal 'the tree read finishes and keeps the good note' 'A good note' (@($uRead.Designs | ForEach-Object { $_.Title }) -join ',')
        Assert-Equal 'it names one skipped file' 1 @($uRead.Skipped).Count
        Assert-Equal 'by its path relative to the hub' 'design/locked.md' ([string]@($uRead.Skipped)[0].Path)
        $uReason = [string]@($uRead.Skipped)[0].Reason
        Assert-True 'with the operating system''s reason' ([bool]$uReason) "reason: '$uReason'"
        Assert-True 'and no path in the reason' (-not $uReason.Contains('/') -and -not $uReason.Contains('\')) "reason: '$uReason'"
        Assert-True 'the skipped file is not among the files not shown' (-not (@($uRead.NotShown) | Where-Object { $_.Path -eq 'design/locked.md' }))
        Assert-Equal 'the line a verb prints for it' "Note: design/locked.md could not be read ($uReason); it was skipped." (Format-P20SkippedLine -Path 'design/locked.md' -Reason $uReason)

        . (Join-Path $pkgRoot 'Scripts/Get-OptionalSurfaces.ps1')
        $uPlain = Join-Path $uBase 'plain'
        New-Item -ItemType Directory -Path $uPlain -Force | Out-Null
        Push-Location $uPlain
        try { $uRow = Get-P20OptionalSurfaces -Prefix 'tk' -PackageRoot $pkgRoot -Config @{ PromptsRoot = $uHub } | Where-Object { $_.key -eq 'design' } }
        finally { Pop-Location }
        Assert-True 'the Design lifecycle row counts the file it could not read' ([string]$uRow.note -like '*the hub: 1 designs, 1 could not be read*') "note: '$($uRow.note)'"

        # The verbs, typed in a fresh shell over this package and a scratch hub.
        $uLog = Join-Path $uBase 'log'
        New-Item -ItemType Directory -Path $uLog -Force | Out-Null
        $uPrefix = (Get-Content (Join-Path $pkgRoot 'config.default.json') -Raw -Encoding UTF8 | ConvertFrom-Json).commandPrefix
        $uVerb = {
            param([string]$Hub, [string]$Commands)
            $q = { param([string]$s) $s -replace "'", "''" }
            $pre = "`$env:PSModulePath = '$(& $q $pkgRoot)'; `$env:PROMPTS_ROOT = '$(& $q $Hub)'; `$env:P20_ACTIVE_SPACE = 'demo'; `$env:P20_USAGE_LOG_DIR = '$(& $q $uLog)'; " +
                "Set-Location '$(& $q $uPlain)'; Import-Module '$(& $q $pkgRoot)/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null; "
            return ((Invoke-P20TestHost -NonInteractive -Command ($pre + $Commands + "; 'EXIT=' + `$LASTEXITCODE") | ForEach-Object { "$_" }) -join "`n")
        }
        $errorCount = { param([string]$Text) ([regex]::Matches($Text, 'Error:')).Count }
        $uNote = "Note: design/locked.md could not be read ($uReason); it was skipped."
        $out = & $uVerb $uHub "${uPrefix}StampDesign -Hub -WhatIf"
        Assert-True 'StampDesign names the file in one line and finishes' (($out -match 'EXIT=0') -and $out.Contains($uNote) -and ($out -match 'could not be read\.')) $out
        $out = & $uVerb $uHub "${uPrefix}MoveDesign good -To Spec -Hub -WhatIf"
        Assert-True 'MoveDesign names the file in one line and moves the good note' (($out -match 'EXIT=0') -and $out.Contains($uNote) -and $out.Contains('Would scaffold spec/good.spec.md')) $out
        $out = & $uVerb $uHub "${uPrefix}MoveDesign locked -To Spec -Hub -WhatIf"
        Assert-True 'MoveDesign aimed at the file refuses with the reason' (($out -match 'EXIT=2') -and $out.Contains("design/locked.md could not be read ($uReason), so it cannot be moved.") -and ((& $errorCount $out) -eq 1)) $out
        $out = & $uVerb $uHub "${uPrefix}NewPrompt -Now -Title 'Bound to it' -Design locked"
        $cards = @(Get-ChildItem -LiteralPath (Join-Path $uHub 'demo/current') -Filter '*.prompt.md' -File -ErrorAction SilentlyContinue)
        Assert-True 'NewPrompt -Design aimed at the file refuses and writes no card' (($out -match 'EXIT=2') -and $out.Contains("design/locked.md could not be read ($uReason). No card was written.") -and ((& $errorCount $out) -eq 1) -and ($cards.Count -eq 0)) $out
        # NewItem asks for a tracker that answers: Tier 1 is set and gh is a stub
        # that answers nothing, so no issue can be opened whatever happens.
        $out = & $uVerb $uHub "function global:gh { `$global:LASTEXITCODE = 1 }; `$global:P20Env = [pscustomobject]@{ Tier = 1; Tracker = 'github' }; ${uPrefix}NewItem -FromDesign locked.md"
        Assert-True 'NewItem -FromDesign of the file refuses with the reason' (($out -match 'EXIT=2') -and $out.Contains("design/locked.md could not be read ($uReason), so it cannot be promoted.") -and ((& $errorCount $out) -eq 1)) $out
        $out = & $uVerb $uHub "${uPrefix}Env"
        Assert-True 'Env finishes and its Design lifecycle row counts the file' (($out -match 'EXIT=0') -and ($out -match '1 could not be read')) $out

        # The pairs. A spec beside a note that has an id but cannot be read takes
        # no fresh id: the two would disagree for good once the note reads again.
        $out = & $uVerb $pHub "${uPrefix}StampDesign -Hub -WhatIf"
        Assert-True 'StampDesign leaves alone the spec whose note could not be read, and says so' (($out -match 'EXIT=0') -and $out.Contains('Note: spec/foo.spec.md was left alone: the other file of its design could not be read.') -and -not ($out -match 'would stamp spec/foo\.spec\.md')) $out
        # The halves pair by id, so a spec with another stem than its unreadable note
        # cannot be told to stand alone: the move is refused, and nothing moves.
        $out = & $uVerb $pHub "${uPrefix}MoveDesign cccc -To Complete -Doc docs/bar.md -Hub -WhatIf"
        Assert-True 'MoveDesign refuses a spec whose note may be the unreadable one' (($out -match 'EXIT=2') -and $out.Contains('cannot be checked') -and $out.Contains('design/bar.md') -and -not ($out -match 'Would move') -and ((& $errorCount $out) -eq 1)) $out
        Assert-True 'and the spec is where it was' (Test-Path -LiteralPath (Join-Path $pHub 'spec/bar-final.spec.md'))
    }
}
catch {
    Assert-True 'the unreadable-file cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally {
    # The lock off first: a file held open, or without its permission, cannot always be removed.
    foreach ($fs in @($uStreams)) { try { $fs.Dispose() } catch { $null = $_ } }
    foreach ($p in @($uLockedPaths)) {
        try { [System.IO.File]::SetUnixFileMode($p, [Enum]::Parse($uModeType, 'UserRead, UserWrite, GroupRead, OtherRead')) } catch { $null = $_ }
    }
    Remove-Item -LiteralPath $uBase -Recurse -Force -ErrorAction SilentlyContinue
}

# -- The design a CARD names (toolkit card C3) -------------------------------------
# Get-P20CardDesign over the ONE table the agent's card_design asserts too
# (Tests/fixtures/parsers/design-lines.json; Tests/test_parsers.py is its side).
# And the one rule for what a person typed, which MoveDesign and NewPrompt -Design ask.
Write-Host ""
Write-Host "-- A card's design line, by the shared table ----------" -ForegroundColor Cyan
try {
    $lineTable = Get-Content (Join-Path $pkgRoot 'Tests/fixtures/parsers/design-lines.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    Assert-True 'the table has its rows' (@($lineTable.rows).Count -ge 10)
    foreach ($row in @($lineTable.rows)) {
        $eol = "`n"
        if ($row.crlf) { $eol = "`r`n" }
        $text = (@($row.lines) -join $eol) + $eol
        $got = Get-P20CardDesign -Text $text
        if ($null -eq $row.expected) {
            Assert-True "$($row.name): names no design" ($null -eq $got) ($got | Out-String)
            continue
        }
        $e = $row.expected
        $same = $got -and ($got.Kind -ceq $e.kind) -and ($got.Title -ceq $e.title) -and ($got.Link -ceq $e.link) -and ($got.Id -ceq $e.id) -and ($got.Note -ceq $e.note)
        Assert-True "$($row.name)" $same ("got: " + ($got | Out-String).Trim())
    }
    $line = New-P20DesignLine -Title 'Board ideas: the [next] lane' -Link '../../design/board-ideas.md' -Id 'ee925272-9564-4816-8944-e6b39c86339c'
    Assert-Equal 'New-P20DesignLine writes the token, the title (a bracket made round), the link and the id' `
        '> Design: [Board ideas: the (next) lane](../../design/board-ideas.md) ee925272-9564-4816-8944-e6b39c86339c' $line
    $back = Get-P20CardDesign -Text $line
    Assert-True 'and the reader reads what the writer wrote' ($back -and $back.Id -eq 'ee925272-9564-4816-8944-e6b39c86339c' -and $back.Title -eq 'Board ideas: the (next) lane')

    $mk = {
        param([string]$Id, [string]$Note, [string]$Spec)
        $n = $null; $s = $null
        if ($Note) { $n = [pscustomobject]@{ Name = $Note } }
        if ($Spec) { $s = [pscustomobject]@{ Name = $Spec } }
        [pscustomobject]@{ Id = $Id; Note = $n; Spec = $s }
    }
    $pool = @(
        (& $mk 'ab12cd34-0000-4000-8000-000000000001' 'board-ideas.md' 'board-ideas.spec.md'),
        (& $mk 'ab12ef56-0000-4000-8000-000000000002' 'lanes.md' ''),
        (& $mk 'ee925272-9564-4816-8944-e6b39c86339c' '' 'stand-alone.spec.md'))
    Assert-Equal 'Select-P20Design: an id prefix of four names its design' 1 @(Select-P20Design -Designs $pool -Name 'ee92').Count
    Assert-Equal 'a prefix two ids share names both' 2 @(Select-P20Design -Designs $pool -Name 'ab12').Count
    Assert-Equal 'a stem names the design whose note or spec has it' 1 @(Select-P20Design -Designs $pool -Name 'board-ideas').Count
    Assert-Equal 'so does a spec''s file name, any case' 1 @(Select-P20Design -Designs $pool -Name 'Stand-Alone.Spec.md').Count
    Assert-Equal 'and a name nothing has names nothing' 0 @(Select-P20Design -Designs $pool -Name 'nothing').Count
}
catch {
    Assert-True 'the card-line cases ran to the end without a terminating error' $false $_.Exception.Message
}

# -- A Space's checkout on this machine (#146) --------------------------------------
# spaceCheckouts.<slug>.path: the resolver's first candidate. The path and origin
# rules over the table the agent asserts too (Tests/test_space_checkout.py), and
# the surfaces row with its question. The verb end to end is
# Tests/test_move_design.py's.
try {
    Write-Host ""
    Write-Host "-- spaceCheckouts: the shared table and the surfaces row -----" -ForegroundColor Cyan
    . (Join-Path $pkgRoot 'Scripts/Resolve-Tracker.ps1')
    . (Join-Path $pkgRoot 'Scripts/Resolve-SpaceCheckout.ps1')
    if (-not (Test-Path Function:\ConvertTo-P20BareAliasKey)) { . (Join-Path $pkgRoot 'Scripts/Resolve-CliPrefix.ps1') }
    $table = Get-Content -LiteralPath (Join-Path $pkgRoot 'Tests/fixtures/space-checkout/table.json') -Raw | ConvertFrom-Json
    # What counts as absolute is the platform's: a row that carries "os" runs only
    # there, a row without one runs everywhere, and any other value stops the suite.
    $here = 'posix'
    if ($env:OS -eq 'Windows_NT') { $here = 'windows' }
    foreach ($row in @($table.paths)) {
        if ($row.PSObject.Properties['os']) {
            if (@('posix', 'windows') -notcontains [string]$row.os) { throw "the paths row '$($row.written)' has os '$($row.os)'; it is posix, windows or absent" }
            if ([string]$row.os -ne $here) { continue }
        }
        if ($row.PSObject.Properties['home']) {
            $want = $HOME
            if ($row.home) { $want = Join-Path $HOME $row.home }
        }
        else { $want = [string]$row.expect }
        Assert-Equal "a path written '$($row.written)' reads as '$want'" $want (ConvertTo-P20CheckoutPath $row.written)
    }
    # A separator at the end of a folder path, with both of Windows's named so
    # its rows are read on every host. A root keeps its own.
    foreach ($row in @($table.trailing)) {
        Assert-Equal "a folder written '$($row.path)' is '$($row.expect)' without its trailing separator" ([string]$row.expect) (Remove-P20TrailingSeparator ([string]$row.path) -Separators @([char]'\', [char]'/'))
    }
    foreach ($row in @($table.origins)) {
        Assert-Equal "the remote '$($row.url)' names '$($row.repo)'" $row.repo (Get-P20GitHubOriginRepo -Url $row.url)
    }
    foreach ($row in @($table.adoOrigins)) {
        Assert-Equal "the Azure DevOps remote '$($row.url)' names '$($row.repo)'" $row.repo (Get-P20AdoOriginRepo -Url $row.url)
    }
    foreach ($row in @($table.targets)) {
        $got = Get-P20CheckoutTarget -OrgUrl $row.org -Projects @($row.projects)
        Assert-Equal "the Space at '$($row.org)' with $(@($row.projects).Count) project(s) is a clone of '$($row.repo)'" $row.repo ([string]$got.Repo)
    }
    foreach ($row in @($table.clones)) {
        $target = [string](Get-P20CheckoutTarget -OrgUrl $row.org -Projects @($row.projects)).Repo
        $origin = Get-P20OriginRepo -Url $row.origin -Tracker (Resolve-P20Tracker -OrgUrl $row.org)
        $hit = [bool]$target -and ($origin -ieq $target)
        Assert-Equal "a clone with origin '$($row.origin)' answers for '$($row.org)': $($row.match)" $row.match $hit
    }
    foreach ($row in @($table.matches)) {
        $same = [bool]$row.origin -and ($row.origin -ieq $row.space)
        Assert-Equal "origin '$($row.origin)' against '$($row.space)'" $row.match $same
    }
    # The search after the configured path: the nav shortcuts' paths by name,
    # then <wsRoot>/<repo name>. The folder you stand in comes first in the
    # CLI's own list and is not the agent's, so the rows leave it out.
    foreach ($row in @($table.search)) {
        if ($row.PSObject.Properties['os']) {
            if (@('posix', 'windows') -notcontains [string]$row.os) { throw "a search row has os '$($row.os)'; it is posix, windows or absent" }
            if ([string]$row.os -ne $here) { continue }
        }
        $nav = @{}
        foreach ($p in @($row.aliases.PSObject.Properties)) { $nav[$p.Name] = @{ path = [string]$p.Value } }
        $got = @(Get-P20NavAliasPaths -NavAliases $nav)
        $ws = Get-P20WsRootCandidate -WsRoot ([string]$row.wsRoot) -Repo ([string]$row.repo)
        if ($ws) { $got += $ws }
        $want = @($row.expect | ForEach-Object { [string]$_ })
        Assert-Equal "the search for '$($row.repo)' with wsRoot '$($row.wsRoot)' asks $($want -join ', ')" ($want -join '|') ($got -join '|')
    }
    foreach ($row in @($table.bareKeys)) {
        Assert-Equal "the nav key '$($row.key)' under prefix '$($row.prefix)' reads '$($row.expect)'" ([string]$row.expect) (ConvertTo-P20BareAliasKey -Key ([string]$row.key) -Prefix ([string]$row.prefix))
    }
    Assert-Equal 'the setting is spelled once' 'spaceCheckouts.prod.path' (Get-P20SpaceCheckoutKey -Slug 'prod')
    $cfg = @{ SpaceCheckouts = ('{"prod":{"path":"/srv/r"}}' | ConvertFrom-Json) }
    Assert-Equal 'Get-P20ConfiguredCheckout reads the Space''s path' '/srv/r' (Get-P20ConfiguredCheckout -Slug 'prod' -Config $cfg)
    Assert-Equal 'and another Space has none' '' (Get-P20ConfiguredCheckout -Slug 'other' -Config $cfg)

    # A real clone whose path holds a space, asked for with the platform's
    # separator at its end. Under Windows PowerShell 5.1 that is
    # `...\my clone\`, which the host wraps in quotes without doubling the last
    # backslash: unescaped, git reads the closing quote into the path and the
    # clone reads as not a clone. Test-P20CheckoutCandidate is handed the path as
    # written, so it is Invoke-P20TrackerRead's escaping that is on trial, not
    # the trim in ConvertTo-P20CheckoutPath. On every other host the row passes
    # either way; the ps51 job is where it can fail.
    . (Join-Path $pkgRoot 'Scripts/Invoke-TrackerRead.ps1')
    $cloneLeaf = "my clone $([guid]::NewGuid().ToString('N').Substring(0, 8))"
    $cloneRoot = Join-Path ([System.IO.Path]::GetTempPath()) $cloneLeaf
    try {
        $null = New-Item -ItemType Directory -Path $cloneRoot -Force
        $null = Invoke-P20TestGit -C $cloneRoot init --quiet
        $null = Invoke-P20TestGit -C $cloneRoot remote add origin https://github.com/o/r.git
        $asked = $cloneRoot + [System.IO.Path]::DirectorySeparatorChar
        $hit = Test-P20CheckoutCandidate -Path $asked -Repo 'o/r' -Tracker 'github'
        $edition = "$($PSVersionTable.PSEdition) $($PSVersionTable.PSVersion)"
        Assert-True "a clone in a folder with a space, asked for with a trailing separator, is found ($edition)" (([string]$hit.Top) -and ((Split-Path -Leaf ([string]$hit.Top)) -eq $cloneLeaf)) "asked '$asked'; top '$($hit.Top)'; why '$($hit.Why)'"
        $viaConfig = Resolve-P20SpaceCheckout -OrgUrl 'https://github.com/o/r' -Projects @() -Configured $asked -ConfiguredKey 'spaceCheckouts.prod.path' -WsRoot ''
        Assert-True 'and the same path as the configured checkout resolves to that clone' (($viaConfig.Source -eq 'configured') -and ((Split-Path -Leaf ([string]$viaConfig.Root)) -eq $cloneLeaf)) "root '$($viaConfig.Root)'; reason '$($viaConfig.Reason)'; configured '$($viaConfig.ConfiguredReason)'"
    }
    finally { Remove-Item -LiteralPath $cloneRoot -Recurse -Force -ErrorAction SilentlyContinue }

    . (Join-Path $pkgRoot 'Scripts/Get-OptionalSurfaces.ps1')
    $none = Get-P20OptionalSurfaces -Prefix 'tk' -PackageRoot $pkgRoot -Config @{ ActiveSpace = 'prod'; Spaces = @() } | Where-Object { $_.key -eq 'spaceCheckouts' }
    Assert-Equal 'the Space checkouts row reads not configured with none set' 'not configured' $none.state
    Assert-Equal 'and its line names the Space you are in' 'tkConfig -Set spaceCheckouts.prod.path=<folder>' $none.config
    Assert-True 'and it carries its question' ([bool]$none.question) "question: '$($none.question)'"
    $set = Get-P20OptionalSurfaces -Prefix 'tk' -PackageRoot $pkgRoot -Config @{ ActiveSpace = 'prod'; Spaces = @(); SpaceCheckouts = $cfg.SpaceCheckouts } | Where-Object { $_.key -eq 'spaceCheckouts' }
    Assert-Equal 'one set reads on' 'on' $set.state
    Assert-Equal 'and the note names where' '1 configured; prod is at /srv/r' $set.note
}
catch {
    Assert-True 'the spaceCheckouts cases ran to the end without a terminating error' $false $_.Exception.Message
}

Write-Host ""
Write-Host "=======================================================" -ForegroundColor Cyan
$total = $script:passed + $script:failed
Write-Host "  Results: $($script:passed)/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
if ($script:errors.Count -gt 0) {
    Write-Host ""
    Write-Host "  Failures:" -ForegroundColor Red
    foreach ($e in $script:errors) { Write-Host $e -ForegroundColor Red }
}
Write-Host "=======================================================" -ForegroundColor Cyan
Write-Host ""

if ($script:failed -gt 0) { exit 1 }
exit 0
