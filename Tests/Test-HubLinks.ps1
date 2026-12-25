<#
.SYNOPSIS
    A link in the hub -- followed inside the hub, not followed out of it, the
    same in the terminal as on the web.
.DESCRIPTION
    Holds docs/hub/README.md, "The hub's folders are read in place, by one rule in both halves", in two layers.

    1. The rule     Scripts/Resolve-HubLink.ps1 over the shared table
                    Tests/fixtures/hub-links/table.json, which
                    Tests/test_hub_links.py asserts through the agent's
                    is_hub_file and hub_files: a file row through
                    Get-P20HubLinkState, a folder row through Get-P20HubFiles,
                    a write row through Write-CardText itself -- refused, with
                    nothing created or changed out of the hub, when the write
                    would land there (a broken link's target included). Links
                    are made in the order their targets exist, and a broken
                    link is made to a target that is removed after, so Windows
                    PowerShell 5.1, which will not link to nothing, makes them.
    2. The verbs    typed in a fresh shell over a scratch copy of the package
                    and of samples/hub (AGENTS.md: a suite that runs a script
                    directly does not test the verb): Status for a Space whose
                    current/ is a link, inside the hub and out of it -- the
                    table's verbs.status rows, which the agent's board answers
                    too; OrgChart for a linked org.json -- verbs.orgChart, which
                    the Org route answers too; Archive refusing an archive/
                    linked out of the hub, exit 2, moving nothing; and Move
                    refusing a card whose current/ is linked out.

    Last, where the disk ignores letter case, Status and Move typed with
    promptsRoot spelled in another case: a relative link and an absolute link
    to a card inside the hub are both read, and a link out of it is not.

    Every link case skips BY NAME, with the host's own error, where a link
    cannot be made; the letter-case rows skip by name where the disk respects
    case, and the two-folder rows where it ignores case.

    Run:  pwsh -File Tests/Test-HubLinks.ps1
    Or:   {cliPrefix}TestToolkit -HubLinks
#>
param([switch]$Help)

if ($Help) { Get-Help $MyInvocation.MyCommand.Path -Detailed; return }

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Get-TestHost.ps1')
$pkgRoot = Split-Path $PSScriptRoot -Parent
$script:passed = 0
$script:failed = 0
$script:skipped = 0

function Assert-True($label, $cond, $detail = '') {
    if ($cond) { $script:passed++; Write-Host "  PASS  $label" -ForegroundColor Green }
    else { $script:failed++; Write-Host "  FAIL  $label$(if ($detail) { " -- $($detail.ToString().Trim())" })" -ForegroundColor Red }
}
function Assert-Equal($label, $expected, $actual, $detail = '') {
    if ("$expected" -ceq "$actual") { $script:passed++; Write-Host "  PASS  $label" -ForegroundColor Green }
    else { $script:failed++; Write-Host "  FAIL  $label -- expected '$expected', got '$actual'$(if ($detail) { "`n        $($detail.ToString().Trim())" })" -ForegroundColor Red }
}
function Write-Skip([string]$Label, [string]$Why) {
    $script:skipped++
    Write-Host "  SKIP  $Label -- $Why" -ForegroundColor Yellow
}

$utf8 = New-Object System.Text.UTF8Encoding($false)
$tempBase = [System.IO.Path]::GetTempPath()
$root = Join-Path $tempBase ("p20-hublinks-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$table = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot 'fixtures/hub-links/table.json')) | ConvertFrom-Json
. (Join-Path $pkgRoot 'Scripts/Resolve-HubLink.ps1')
. (Join-Path $pkgRoot 'Scripts/Write-CardText.ps1')

function New-Link([string]$Link, [string]$Target) {
    # A symbolic link at $Link holding $Target as written: a relative target is
    # taken from the link's own folder, on 5.1 (which resolves it from the
    # current location) as on 7. Returns '' or why it could not be made.
    $parent = Split-Path $Link -Parent
    New-Item -ItemType Directory -Path $parent -Force | Out-Null
    Push-Location -LiteralPath $parent
    try {
        New-Item -ItemType SymbolicLink -Path $Link -Value $Target -ErrorAction Stop | Out-Null
        return ''
    }
    catch { return $_.Exception.Message }
    finally { Pop-Location }
}
function New-RelativeFileLink([string]$Link, [string]$Target) {
    # A file link at $Link whose target stays RELATIVE on every host, made with
    # the shipped maker: Windows PowerShell 5.1's New-Item stores a relative
    # -Value as an absolute path, and a fixture like that would never reach the
    # relink path at all. The target takes this platform's separator. A link
    # that still comes back rooted is a failure of the fixture, said as one.
    New-Item -ItemType Directory -Path (Split-Path $Link -Parent) -Force | Out-Null
    $t = $Target -replace '/', [string][System.IO.Path]::DirectorySeparatorChar
    try { New-P20HubLink -Path $Link -Target $t }
    catch { return $_.Exception.Message }
    $back = Get-P20LinkTarget -Path $Link
    if ([System.IO.Path]::IsPathRooted($back)) {
        Assert-True "the fixture link $Link holds a relative target" $false "it came back as $back"
        return "the fixture link came back rooted ($back)"
    }
    return ''
}
function New-RowLinks($Row, [string]$Base) {
    # The row's links, each made once its target is there: a chain is built
    # from its far end, and a broken link's target is made first and removed
    # after. Returns '' or the host's own error for the first link it could
    # not make.
    $made = @()
    foreach ($rel in @($Row.broken)) {
        if (-not $rel) { continue }
        $p = Join-Path $Base $rel
        New-Item -ItemType Directory -Path (Split-Path $p -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllText($p, '', $utf8)
        $made += $p
    }
    $pending = New-Object System.Collections.ArrayList
    foreach ($pair in @($Row.links)) { [void]$pending.Add($pair) }
    $why = ''
    while ($pending.Count -gt 0 -and -not $why) {
        $next = $null
        foreach ($pair in $pending) {
            $target = $pair[1].Replace('{base}', $Base)
            $link = Join-Path $Base $pair[0]
            $at = $target
            if (-not [System.IO.Path]::IsPathRooted($target)) { $at = Join-Path (Split-Path $link -Parent) $target }
            if (Test-Path -LiteralPath $at) { $next = $pair; break }
        }
        if (-not $next) { $next = $pending[0] }
        $why = New-Link -Link (Join-Path $Base $next[0]) -Target ($next[1].Replace('{base}', $Base))
        $pending.Remove($next)
    }
    foreach ($p in $made) { Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue }
    return $why
}
function Get-Expected($Row) {
    # The row's answer on this host: one value, or one per platform. Windows
    # PowerShell 5.1 has no $IsWindows, so the OS variable decides.
    $f = $Row.followed
    if ($f -is [System.Management.Automation.PSCustomObject]) {
        if ($env:OS -eq 'Windows_NT') { return [bool]$f.windows }
        return [bool]$f.default
    }
    return [bool]$f
}
function Test-Printed([string]$All, [string]$Text) {
    # Does the verb's output carry $Text? The console may wrap a long warning
    # line (Windows PowerShell 5.1 wraps at its width), so whitespace is not
    # compared; every other character of the sentence and the path must be
    # there, separators in the host's own form, case ignored where the host's
    # paths ignore it.
    $sep = [string][System.IO.Path]::DirectorySeparatorChar
    $have = ($All -replace '\s', '').Replace('/', $sep).Replace('\', $sep)
    $want = ($Text -replace '\s', '').Replace('/', $sep).Replace('\', $sep)
    $cmp = [System.StringComparison]::Ordinal
    if ($sep -eq '\') { $cmp = [System.StringComparison]::OrdinalIgnoreCase }
    return ($have.IndexOf($want, $cmp) -ge 0)
}
function Get-Snapshot([string]$Dir) {
    return ((@(Get-ChildItem -LiteralPath $Dir -Recurse -Force | Sort-Object FullName | ForEach-Object {
                    if ($_.PSIsContainer) { "$($_.FullName)|dir" } else { "$($_.FullName)|$([System.IO.File]::ReadAllText($_.FullName))" }
                })) -join "`n")
}
function New-Layout([string]$Base) {
    if (Test-Path -LiteralPath $Base) { Remove-Item -LiteralPath $Base -Recurse -Force }
    foreach ($rel in @($table.layout.files)) {
        $p = Join-Path $Base $rel
        New-Item -ItemType Directory -Path (Split-Path $p -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllText($p, "# $rel`n", $utf8)
    }
    foreach ($rel in @($table.layout.folders)) { New-Item -ItemType Directory -Path (Join-Path $Base $rel) -Force | Out-Null }
}

Write-Host ""
Write-Host "  A link in the hub -- one rule for both halves" -ForegroundColor Cyan
Write-Host "  ---------------------------------------------" -ForegroundColor DarkGray
Write-Host ""

# -- No row can reach a real tracker ------------------------------------------
# A signed-in machine answers `az` and `gh` for real. Every child this suite starts inherits
# a PATH with stub az and gh first (Tests/Get-TestHost.ps1): each logs what it was asked and
# exits 1. A row that wants a tracker scripts its own. The last assertion reads the log.
$script:trackerStubs = New-P20TrackerStubs -Prefix 'p20-hublinks-notracker-'
try {
    Write-Host "-- The tracker stubs are first on PATH for every child --" -ForegroundColor Cyan
    $null = Invoke-P20TestHost -NonInteractive -Command "az account show; gh auth status"
    $probed = @(Get-P20TrackerStubCalls $script:trackerStubs)
    Assert-True 'a child asking az and gh reaches the stubs, not a real tracker' ($probed.Count -eq 2 -and $probed[0] -match '^az account show' -and $probed[1] -match '^gh auth status') ($probed -join ' | ')
    Clear-P20TrackerStubCalls $script:trackerStubs
    New-Item -ItemType Directory -Path $root -Force | Out-Null
    # The real path, so {base} in a link names the folder the disk sees.
    $base = Resolve-P20RealPath -Path (Join-Path $root 'rows')
    if (-not $base) { New-Item -ItemType Directory -Path (Join-Path $root 'rows') -Force | Out-Null; $base = Resolve-P20RealPath -Path (Join-Path $root 'rows') }

    # -- 1. The rule over the shared table -------------------------------------------
    Write-Host "-- The rule, over Tests/fixtures/hub-links/table.json ------" -ForegroundColor Cyan
    Assert-True 'the table has rows' (@($table.rows).Count -ge 15) "$(@($table.rows).Count) rows"
    foreach ($row in $table.rows) {
        New-Layout $base
        # The disk ignores letter case when HUB is the layout's hub.
        $blind = [System.IO.Directory]::Exists((Join-Path $base 'HUB'))
        if ($row.PSObject.Properties['caseBlindDisk'] -and $row.caseBlindDisk -and -not $blind) {
            Write-Skip $row.case 'this disk respects letter case'
            continue
        }
        if ($row.PSObject.Properties['posixOnly'] -and $row.posixOnly -and $env:OS -eq 'Windows_NT') {
            Write-Skip $row.case 'a name on Windows cannot hold a backslash'
            continue
        }
        if ($row.PSObject.Properties['caseSensitiveDisk'] -and $row.caseSensitiveDisk -and $blind) {
            Write-Skip $row.case 'this disk ignores letter case'
            continue
        }
        if ($row.PSObject.Properties['files']) {
            foreach ($rel in @($row.files)) {
                # Path.Combine, not Join-Path: on macOS and Linux a backslash is
                # a character in a name, and Join-Path would split on it.
                $p = [System.IO.Path]::Combine($base, $rel)
                [void][System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($p))
                [System.IO.File]::WriteAllText($p, "# $rel`n", $utf8)
            }
        }
        $why = New-RowLinks -Row $row -Base $base
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        $rootPath = Join-Path $base $row.root
        $path = Join-Path $base $row.path
        if ($row.kind -eq 'file') {
            $followed = ((Get-P20HubLinkState -Path $path -Root $rootPath) -eq 'ok')
        }
        elseif ($row.kind -eq 'within') {
            $followed = (Test-P20PathWithin -Path ([System.IO.Path]::Combine($base, [string]$row.path)) -Root ([System.IO.Path]::Combine($base, [string]$row.root)))
        }
        elseif ($row.kind -eq 'write') {
            $outBefore = Get-Snapshot (Join-Path $base 'out')
            $saved = $global:P20Config
            $global:P20Config = @{ PromptsRoot = $rootPath }
            $refusal = ''
            try { Write-CardText -Path $path -Content "written`n" -New; $followed = $true }
            catch { $followed = $false; $refusal = $_.Exception.Message }
            finally { $global:P20Config = $saved }
            if (-not $followed) {
                Assert-True "$($row.case): the refusal names the link" ($refusal -like '*is a link that leads out of the hub; nothing was written.') $refusal
                Assert-True "$($row.case): nothing out of the hub is created or changed" ((Get-Snapshot (Join-Path $base 'out')) -ceq $outBefore)
            }
        }
        else {
            $names = @((Get-P20HubFiles -Folder $path -Root $rootPath -Quiet).Files | ForEach-Object { $_.Name })
            $followed = ($names -contains 'card.prompt.md')
        }
        $want = Get-Expected $row
        Assert-Equal "$($row.case): followed is $want" ([string]$want) ([string]$followed)
    }

    Assert-Equal 'no hub to measure against: nothing is outside' 'ok' (Get-P20HubLinkState -Path (Join-Path $base 'hub/note.md') -Root '')
    Assert-Equal 'a path that is not there is missing' 'missing' (Get-P20HubLinkState -Path (Join-Path $base 'hub/nothing.md') -Root (Join-Path $base 'hub'))
    Assert-Equal 'the sentence names the path' 'X is a link that leads out of the hub; not followed.' (Format-P20OutOfHubLine -Path 'X')

    # -- 2. The verbs, typed in a fresh shell --------------------------------------
    Write-Host ""
    Write-Host "-- The verbs, typed ------" -ForegroundColor Cyan
    $pkgDir = Join-Path $root 'pkg'
    $hubDir = Join-Path $base 'vhub'
    $outDir = Join-Path $base 'vout'
    New-Item -ItemType Directory -Path $pkgDir, $outDir -Force | Out-Null
    foreach ($file in @('utilities.psm1', 'config.default.json', 'consts.json')) { Copy-Item (Join-Path $pkgRoot $file) $pkgDir -Force }
    foreach ($folder in @('Scripts', 'Config', 'Prompt20Toolkit', 'templates', 'agentic')) { Copy-Item (Join-Path $pkgRoot $folder) $pkgDir -Recurse -Force }
    Copy-Item (Join-Path $pkgRoot 'samples/hub') $hubDir -Recurse -Force
    # The GitHub demo Space answered "with agents", so Team Agile -- and OrgChart -- is on.
    $hubJsonPath = Join-Path $hubDir 'hub.json'
    $hubJson = [System.IO.File]::ReadAllText($hubJsonPath) | ConvertFrom-Json
    $space = $null
    foreach ($s in @($hubJson.spaces)) { if ($s.slug -eq 'github-demo') { $space = $s } }
    if ($space.PSObject.Properties['howIWork']) { $space.howIWork = 'agents' } else { $space | Add-Member -NotePropertyName howIWork -NotePropertyValue 'agents' }
    [System.IO.File]::WriteAllText($hubJsonPath, ($hubJson | ConvertTo-Json -Depth 10), $utf8)
    [System.IO.File]::WriteAllText((Join-Path $pkgDir 'config.local.json'),
        "{ `"promptsRoot`": `"$($hubDir -replace '\\', '/')`", `"activeSpace`": `"github-demo`", `"quietStart`": true, `"features`": { `"solitaireAgile`": true } }", $utf8)
    $spaceDir = Join-Path $hubDir ([string]$space.promptsFolder)
    if (-not $space.promptsFolder) { $spaceDir = Join-Path $hubDir 'github-demo' }
    $currentDir = Join-Path $spaceDir 'current'

    # Env, NewItem and the rest probe the tracker. The child answers az and gh itself, signed out, before PATH is
    # asked, so a row is about the hub and never about what this machine is signed into; a row may define its own after.
    $invoke = {
        param([string]$Snippet)
        $pkg = $pkgDir -replace "'", "''"
        $text = @"
`$env:PSModulePath = '$pkg'
Remove-Item Env:PROMPTS_ROOT, Env:P20_ACTIVE_SPACE, Env:P20_FEATURES -ErrorAction SilentlyContinue
Get-ChildItem Env: | Where-Object { `$_.Name -like 'TEAMS_WEBHOOK_*' } | ForEach-Object { Remove-Item "Env:\`$(`$_.Name)" -ErrorAction SilentlyContinue }
function global:az { `$global:LASTEXITCODE = 1 }
function global:gh { `$global:LASTEXITCODE = 1 }
Import-Module '$pkg/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null
$Snippet
"EXIT=`$LASTEXITCODE"
"@
        $runner = Join-Path $root ("run-" + [guid]::NewGuid().ToString('N').Substring(0, 8) + ".ps1")
        [System.IO.File]::WriteAllText($runner, $text, $utf8)
        $out = Invoke-P20TestHost -File $runner -NonInteractive
        Remove-Item $runner -Force -ErrorAction SilentlyContinue
        $all = (($out | ForEach-Object { $_.ToString() }) -join "`n")
        $code = ''
        $m = [regex]::Matches($all, 'EXIT=(\d*)')
        if ($m.Count) { $code = $m[$m.Count - 1].Groups[1].Value }
        return [pscustomobject]@{ All = $all; Exit = $code }
    }
    $replaceCurrent = {
        param([string]$Target)
        $item = Get-Item -LiteralPath $currentDir -Force -ErrorAction SilentlyContinue
        if ($item) {
            if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { $item.Delete() }
            else { Remove-Item -LiteralPath $currentDir -Recurse -Force }
        }
        return (New-Link -Link $currentDir -Target $Target)
    }

    # Status, against the board's answer (the table's verbs.status rows).
    $elsewhere = Join-Path $hubDir 'elsewhere'
    $outFolder = Join-Path $outDir 'folder'
    New-Item -ItemType Directory -Path $elsewhere, $outFolder -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $elsewhere 'card.prompt.md'), "# Inside the hub`n", $utf8)
    # A backup copy beside the card carries its name and is not listed by Status or Dashboard.
    [System.IO.File]::WriteAllText((Join-Path $elsewhere 'card.prompt.md.orig'), "# Inside the hub`n", $utf8)
    [System.IO.File]::WriteAllText((Join-Path $outFolder 'card.prompt.md'), "# Out of the hub`n", $utf8)
    [System.IO.File]::WriteAllText((Join-Path $outFolder 'card.prompt.md.orig'), "# Out of the hub`n", $utf8)
    # So is a picture Cover can attach.
    [System.IO.File]::WriteAllText((Join-Path $elsewhere 'card-diagram.png'), "not a card", $utf8)
    [System.IO.File]::WriteAllText((Join-Path $outFolder 'card-diagram.png'), "not a card", $utf8)
    foreach ($row in $table.verbs.status) {
        $target = ([string]$row.current).Replace('{base}/out/folder', $outFolder)
        $why = & $replaceCurrent $target
        if ($why) { Write-Skip "Status: $($row.case)" "a link could not be made: $why"; continue }
        $ran = & $invoke 'tkStatus'
        $files = @([regex]::Matches($ran.All, '(?m)^\s*File:\s+(.+)$') | ForEach-Object { Split-Path $_.Groups[1].Value.Trim() -Leaf })
        Assert-Equal "Status: $($row.case): the cards the board serves" (@($row.cards) -join ',') (($files | Sort-Object) -join ',') $ran.All
        $named = Test-Printed $ran.All "$currentDir is a link that leads out of the hub; not followed."
        Assert-Equal "  says so by name exactly when the folder leads out" ([string](@($row.cards).Count -eq 0)) ([string]$named) $ran.All
        # Dashboard's card list is the same list, in its local view.
        $ran = & $invoke 'tkDashboard'
        if (-not $ran.All.Contains('== Active Prompts ==')) {
            Write-Skip "Dashboard: $($row.case)" 'Dashboard showed its full tracker view, not the local card list'
            continue
        }
        $listed = @(@('card.prompt.md') | Where-Object { [regex]::IsMatch($ran.All, "(?m)^\s+$([regex]::Escape($_))\s+modified") })
        Assert-Equal "Dashboard: $($row.case): the cards the board serves" (@($row.cards) -join ',') ($listed -join ',') $ran.All
        Assert-Equal "Dashboard: $($row.case): a backup copy beside a card is not listed" 'False' ([string]($ran.All.Contains('card.prompt.md.orig'))) $ran.All
        Assert-Equal "Dashboard: $($row.case): a picture beside a card is not listed" 'False' ([string]($ran.All.Contains('card-diagram.png'))) $ran.All
        Assert-Equal '  says so by name exactly when the folder leads out' ([string](@($row.cards).Count -eq 0)) ([string](Test-Printed $ran.All "$currentDir is a link that leads out of the hub; not followed.")) $ran.All
    }

    # Archive: an archive/ linked out of the hub is not moved into.
    $why = & $replaceCurrent '../elsewhere'
    $archiveDir = Join-Path $spaceDir 'archive'
    $card = 'Task901-linked-archive.prompt.md'
    if (-not $why) {
        if (Test-Path -LiteralPath $archiveDir) { Remove-Item -LiteralPath $archiveDir -Recurse -Force }
        $outArchive = Join-Path $outDir 'archive'
        New-Item -ItemType Directory -Path $outArchive -Force | Out-Null
        $why = New-Link -Link $archiveDir -Target $outArchive
    }
    if ($why) { Write-Skip 'Archive into an archive/ linked out of the hub' "a link could not be made: $why" }
    else {
        [System.IO.File]::WriteAllText((Join-Path $elsewhere $card), "# Task 901`n", $utf8)
        $ran = & $invoke 'tkArchive 901'
        Assert-Equal 'Archive into an archive/ linked out of the hub: exit 2' '2' $ran.Exit $ran.All
        Assert-True '  names the folder and says it is not followed' (Test-Printed $ran.All "$archiveDir is a link that leads out of the hub; not followed.") $ran.All
        Assert-True '  the card stays where it was' (Test-Path -LiteralPath (Join-Path $elsewhere $card))
        Assert-True '  and nothing arrives out of the hub' (@(Get-ChildItem -LiteralPath (Join-Path $outDir 'archive') -Force).Count -eq 0)
    }

    # Archive and Move: a card whose current/ is linked out of the hub is not found.
    $why = & $replaceCurrent $outFolder
    if ($why) { Write-Skip 'Archive and Move with current/ linked out of the hub' "a link could not be made: $why" }
    else {
        [System.IO.File]::WriteAllText((Join-Path $outFolder 'Task902-out.prompt.md'), "# Task 902`n", $utf8)
        foreach ($verb in @('tkArchive 902', 'tkMove 902 -To InProgress')) {
            $before = [System.IO.File]::ReadAllText((Join-Path $outFolder 'Task902-out.prompt.md'))
            $ran = & $invoke $verb
            Assert-Equal "$verb with current/ linked out of the hub: exit 2" '2' $ran.Exit $ran.All
            Assert-True '  names current/ as a link that leads out of the hub' (Test-Printed $ran.All "$currentDir is a link that leads out of the hub; not followed.") $ran.All
            Assert-True '  and the card out of the hub is untouched' ((Test-Path -LiteralPath (Join-Path $outFolder 'Task902-out.prompt.md')) -and ([System.IO.File]::ReadAllText((Join-Path $outFolder 'Task902-out.prompt.md')) -ceq $before))
        }
    }

    # OrgChart, against the Org route's answer (the table's verbs.orgChart rows).
    $orgPath = Join-Path $hubDir 'org.json'
    $chart = [System.IO.File]::ReadAllText($orgPath)
    New-Item -ItemType Directory -Path (Join-Path $hubDir 'data') -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $hubDir 'data/org.json'), $chart, $utf8)
    [System.IO.File]::WriteAllText((Join-Path $outDir 'org.json'), $chart, $utf8)
    foreach ($row in $table.verbs.orgChart) {
        if (Test-Path -LiteralPath $orgPath) { (Get-Item -LiteralPath $orgPath -Force).Delete() }
        $why = New-Link -Link $orgPath -Target ($row.orgJson.Replace('{base}/out', $outDir))
        if ($why) { Write-Skip "OrgChart: $($row.case)" "a link could not be made: $why"; continue }
        $ran = & $invoke 'tkOrgChart'
        Assert-Equal "OrgChart: $($row.case): found is $($row.found), as the Org route answers" ([string][bool]$row.found) ([string]($ran.Exit -eq '0' -and $ran.All.Contains('Org chart:'))) $ran.All
        if (-not $row.found) {
            Assert-Equal '  exit 2' '2' $ran.Exit $ran.All
            Assert-True '  names org.json as a link that leads out of the hub' (Test-Printed $ran.All "$orgPath is a link that leads out of the hub; not followed.") $ran.All
        }
    }

    # The hub's designs, against the Design tab's reader (the table's
    # verbs.design rows): MoveDesign -Hub finds the note titled Linked idea,
    # by its id, or does not, and names the link when it does not; Env's design row counts it.
    $linkedIdea = "---`nid: 6f1c2a9e-0d4b-4c1e-9a77-1b2c3d4e5f60`n---`n`n# Linked idea`n"
    $hubDesign = Join-Path $hubDir 'design'
    $toVerbPath = {
        param([string]$Rel)
        return ($Rel.Replace('{base}/out', $outDir) -replace '^hub(?=/|$)', ($hubDir -replace '\\', '/'))
    }
    $resetDesign = {
        $item = Get-Item -LiteralPath $hubDesign -Force -ErrorAction SilentlyContinue
        if ($item -and ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { $item.Delete(); $item = $null }
        if (-not $item) { New-Item -ItemType Directory -Path $hubDesign -Force | Out-Null }
        $old = Join-Path $hubDesign 'linked.md'
        if (Test-Path -LiteralPath $old) { (Get-Item -LiteralPath $old -Force).Delete() }
    }
    foreach ($folder in @($elsewhere, $outDir)) {
        New-Item -ItemType Directory -Path (Join-Path $folder 'design') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $folder 'idea.md'), $linkedIdea, $utf8)
        [System.IO.File]::WriteAllText((Join-Path $folder 'design/linked-idea.md'), $linkedIdea, $utf8)
    }
    foreach ($row in $table.verbs.design) {
        & $resetDesign
        $link = & $toVerbPath ([string]$row.link[0])
        if ($row.link[0] -eq 'hub/design') { Remove-Item -LiteralPath $hubDesign -Recurse -Force }
        $why = New-Link -Link $link -Target (& $toVerbPath ([string]$row.link[1]))
        if ($why) { Write-Skip "MoveDesign -Hub: $($row.case)" "a link could not be made: $why"; continue }
        $ran = & $invoke "tkMoveDesign 6f1c2a9e-0d4b-4c1e-9a77-1b2c3d4e5f60 -To Archive -Hub -WhatIf"
        $named = Test-Printed $ran.All "$link is a link that leads out of the hub; not followed."
        if ($row.shown) {
            Assert-True "MoveDesign -Hub: $($row.case): found, as the Design tab lists it (exit $($ran.Exit))" ($ran.Exit -eq '0' -and $ran.All.Contains('Would move')) $ran.All
            Assert-True '  and names no link' (-not $named) $ran.All
        }
        else {
            Assert-True "MoveDesign -Hub: $($row.case): not found, as the Design tab does not list it (exit $($ran.Exit))" ($ran.Exit -eq '2' -and $ran.All.Contains("No design named '6f1c2a9e-0d4b-4c1e-9a77-1b2c3d4e5f60'")) $ran.All
            Assert-True '  names the link as leading out of the hub' $named $ran.All
            # NewPrompt -Design does not offer it; NewItem -FromDesign does not
            # read it, so its text never reaches the tracker (gh stubbed, Tier 1).
            $ran = & $invoke "tkNewPrompt -Title 'From a design' -Design 6f1c2a9e-0d4b-4c1e-9a77-1b2c3d4e5f60"
            Assert-True "NewPrompt -Design: $($row.case): no design, the link named (exit $($ran.Exit))" ($ran.Exit -eq '2' -and (Test-Printed $ran.All "$link is a link that leads out of the hub; not followed.")) $ran.All
            $noteName = 'linked.md'
            if ($row.link[0] -eq 'hub/design') { $noteName = 'linked-idea.md' }
            $ran = & $invoke "function global:gh { 'GH-CALLED'; `$global:LASTEXITCODE = 1 }; `$global:P20Env = [pscustomobject]@{ Tier = 1; Tracker = 'github' }; tkNewItem -FromDesign $noteName"
            Assert-True "NewItem -FromDesign: $($row.case): refused naming the note, the tracker never asked (exit $($ran.Exit))" ($ran.Exit -eq '2' -and (Test-Printed $ran.All "$(Join-Path $hubDesign $noteName) is a link that leads out of the hub; not followed.") -and -not $ran.All.Contains('GH-CALLED')) $ran.All
        }
        $ran = & $invoke 'tkEnv'
        Assert-Equal "Env: $($row.case): the design row says a file leads out of the hub exactly when it is not read" ([string](-not $row.shown)) ([string]$ran.All.Contains('leading out of the hub not read')) $ran.All
    }
    & $resetDesign

    # StampDesign -Hub: a note that is a link out of the hub is named and left
    # alone; one that is a link inside the hub is stamped through the link.
    $unstampedIn = Join-Path $elsewhere 'unstamped-in.md'
    $unstampedOut = Join-Path $outDir 'unstamped-out.md'
    foreach ($t in @($unstampedIn, $unstampedOut)) { [System.IO.File]::WriteAllText($t, "# $(Split-Path $t -Leaf)`n", $utf8) }
    $why = New-Link -Link (Join-Path $hubDesign 'stamp-in.md') -Target $unstampedIn
    if (-not $why) { $why = New-Link -Link (Join-Path $hubDesign 'stamp-out.md') -Target $unstampedOut }
    if ($why) { Write-Skip 'StampDesign -Hub with a note linked in and one linked out' "a link could not be made: $why" }
    else {
        $ran = & $invoke 'tkStampDesign -Hub'
        Assert-Equal 'StampDesign -Hub with a note linked in and one linked out: exit 0' '0' $ran.Exit $ran.All
        Assert-True '  stamps the note inside the hub, through its link' ([System.IO.File]::ReadAllText($unstampedIn).Contains('id: ')) $ran.All
        Assert-True '  leaves the note out of the hub as it was' ([System.IO.File]::ReadAllText($unstampedOut) -ceq "# unstamped-out.md`n") $ran.All
        Assert-True '  and names it' (Test-Printed $ran.All "$(Join-Path $hubDesign 'stamp-out.md') is a link that leads out of the hub; not followed.") $ran.All
        foreach ($l in @('stamp-in.md', 'stamp-out.md')) { (Get-Item -LiteralPath (Join-Path $hubDesign $l) -Force).Delete() }
    }

    # MoveDesign's moves (the table's verbs.moveDesign rows, the terminal's
    # alone): under -Hub, nothing is moved into a design/archive/ linked out of
    # the hub; without it, a Space's checkout outside the hub is not the hub's.
    $localBase = "`"promptsRoot`": `"$($hubDir -replace '\\', '/')`", `"activeSpace`": `"github-demo`", `"quietStart`": true, `"features`": { `"solitaireAgile`": true }"
    $localPath = Join-Path $pkgDir 'config.local.json'
    $archiveLink = Join-Path $hubDesign 'archive'
    $note = "---`nid: 0b8e9f3a-5c2d-4e7f-8a1b-2c3d4e5f6a7b`n---`n`n# Archive me`n"
    foreach ($row in $table.verbs.moveDesign) {
        if ($row.hub) {
            $item = Get-Item -LiteralPath $archiveLink -Force -ErrorAction SilentlyContinue
            if ($item) {
                if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { $item.Delete() }
                else { Remove-Item -LiteralPath $archiveLink -Recurse -Force }
            }
            $target = ([string]$row.archive).Replace('{base}/out', $outDir)
            $at = $target
            if (-not [System.IO.Path]::IsPathRooted($target)) { $at = Join-Path $hubDesign $target }
            New-Item -ItemType Directory -Path $at -Force | Out-Null
            $why = New-Link -Link $archiveLink -Target $target
            if ($why) { Write-Skip "MoveDesign: $($row.case)" "a link could not be made: $why"; continue }
            # A broken link is made to a folder removed after, so 5.1 makes it too.
            $broken = ($row.PSObject.Properties['broken'] -and $row.broken)
            if ($broken) { Remove-Item -LiteralPath $at -Recurse -Force }
            $source = Join-Path $hubDesign 'archive-me.md'
            [System.IO.File]::WriteAllText($source, $note, $utf8)
            $before = 0
            if (-not $broken) { $before = @(Get-ChildItem -LiteralPath $at -Force).Count }
            $ran = & $invoke "tkMoveDesign 0b8e9f3a-5c2d-4e7f-8a1b-2c3d4e5f6a7b -To Archive -Hub"
            if ($row.moved) {
                Assert-Equal "MoveDesign: $($row.case): exit 0" '0' $ran.Exit $ran.All
                Assert-True '  the note is in the archive, inside the hub' ((Test-Path -LiteralPath (Join-Path $at 'archive-me.md')) -and -not (Test-Path -LiteralPath $source)) $ran.All
            }
            else {
                Assert-Equal "MoveDesign: $($row.case): exit 2" '2' $ran.Exit $ran.All
                Assert-True '  names the folder as leading out of the hub' (Test-Printed $ran.All "$archiveLink is a link that leads out of the hub; not followed.") $ran.All
                Assert-True '  the note stays where it was, unchanged' ((Test-Path -LiteralPath $source) -and [System.IO.File]::ReadAllText($source) -ceq $note) $ran.All
                if ($broken) { Assert-True '  and nothing is made where the link points' (-not (Test-Path -LiteralPath $at)) $ran.All }
                else { Assert-Equal '  and nothing arrives out of the hub' ([string]$before) ([string]@(Get-ChildItem -LiteralPath $at -Force).Count) $ran.All }
                $ranWhatIf = & $invoke "tkMoveDesign 0b8e9f3a-5c2d-4e7f-8a1b-2c3d4e5f6a7b -To Archive -Hub -WhatIf"
                Assert-Equal '  refused the same under -WhatIf' '2' $ranWhatIf.Exit $ranWhatIf.All
                Remove-Item -LiteralPath $source -Force
            }
            (Get-Item -LiteralPath $archiveLink -Force).Delete()
        }
        else {
            # A clone of the demo Space's repository, outside the hub, named in
            # spaceCheckouts.github-demo.path: the road the Design tab's product rows take.
            $checkout = Join-Path $outDir 'checkout'
            New-Item -ItemType Directory -Path (Join-Path $checkout 'design') -Force | Out-Null
            [System.IO.File]::WriteAllText((Join-Path $checkout 'design/archive-me.md'), $note, $utf8)
            $git = Invoke-P20TestGit -C $checkout init -q
            if ($git.Code -ne 0) { Write-Skip "MoveDesign: $($row.case)" "git could not make a repository: $($git.Err)"; continue }
            $null = Invoke-P20TestGit -C $checkout config core.autocrlf false
            $null = Invoke-P20TestGit -C $checkout remote add origin ([string]$space.org + '.git')
            $null = Invoke-P20TestGit -C $checkout add -A
            $null = Invoke-P20TestGit -C $checkout -c user.name=Test -c user.email=test@example.com -c commit.gpgsign=false commit -q -m one
            [System.IO.File]::WriteAllText($localPath,
                "{ $localBase, `"spaceCheckouts`": { `"github-demo`": { `"path`": `"$($checkout -replace '\\', '/')`" } } }", $utf8)
            $ran = & $invoke "tkMoveDesign 0b8e9f3a-5c2d-4e7f-8a1b-2c3d4e5f6a7b -To Archive -Space github-demo"
            [System.IO.File]::WriteAllText($localPath, "{ $localBase }", $utf8)
            Assert-Equal "MoveDesign: $($row.case): exit 0" '0' $ran.Exit $ran.All
            Assert-True '  the note is in the checkout''s design/archive/' ((Test-Path -LiteralPath (Join-Path $checkout 'design/archive/archive-me.md')) -and $ran.All.Contains('Staged, not committed')) $ran.All
            Assert-True '  and no link is named' (-not $ran.All.Contains('leads out of the hub')) $ran.All
        }
    }

    # Burn's readings, against the Burn route's readings key (the table's
    # verbs.burn rows): a readings file that is a link counts when it stays in
    # the hub, and is named and not counted when it leads out.
    $readingsDir = Join-Path $hubDir 'usage/readings'
    New-Item -ItemType Directory -Path $readingsDir -Force | Out-Null
    $reading = '{ "readings": 1, "machine": "linked", "entries": [ { "at": "2026-07-12T12:00:00.000Z", "buckets": { "general": 10 } } ] }'
    foreach ($folder in @($elsewhere, $outDir)) { [System.IO.File]::WriteAllText((Join-Path $folder 'readings.json'), $reading, $utf8) }
    $noSessions = Join-Path $root 'no-claude'
    New-Item -ItemType Directory -Path (Join-Path $noSessions 'projects') -Force | Out-Null
    $burnEnv = "`$env:CLAUDE_CONFIG_DIR = '$($noSessions -replace "'", "''")'`n"
    foreach ($row in $table.verbs.burn) {
        $linkPath = Join-Path $readingsDir '2026-07-10-linked.json'
        if (Test-Path -LiteralPath $linkPath) { (Get-Item -LiteralPath $linkPath -Force).Delete() }
        $why = New-Link -Link $linkPath -Target (([string]$row.target).Replace('{base}/out', $outDir))
        if ($why) { Write-Skip "Burn: $($row.case)" "a link could not be made: $why"; continue }
        $ran = & $invoke ($burnEnv + "tkBurn -AsJson -At '2026-07-14 09:10'")
        $j = $null
        $start = $ran.All.IndexOf('{')
        $end = $ran.All.LastIndexOf('}')
        if ($start -ge 0 -and $end -gt $start) { try { $j = $ran.All.Substring($start, $end - $start + 1) | ConvertFrom-Json } catch { $j = $null } }
        $counted = ($null -ne $j -and @($j.burndown.readings).Count -gt 0)
        Assert-Equal "Burn: $($row.case): the reading counts exactly when the route lists it" ([string][bool]$row.shown) ([string]$counted) $ran.All
        $ran = & $invoke ($burnEnv + "tkBurn -At '2026-07-14 09:10'")
        Assert-Equal '  says so by name exactly when the file leads out' ([string](-not $row.shown)) ([string](Test-Printed $ran.All "$linkPath is a link that leads out of the hub; not followed.")) $ran.All
    }

    # Burn's day records, by the same rule: another machine's record that is a
    # link counts toward the week when it stays in the hub, and is named and
    # not counted when it leads out.
    $usageDir = Join-Path $hubDir 'usage'
    $dayIn = Join-Path $elsewhere 'day-in.json'
    $dayOut = Join-Path $outDir 'day-out.json'
    [System.IO.File]::WriteAllText($dayIn, '{ "date": "2026-07-13", "machine": "inside-box", "byModel": [] }', $utf8)
    [System.IO.File]::WriteAllText($dayOut, '{ "date": "2026-07-13", "machine": "outside-box", "byModel": [] }', $utf8)
    $why = New-Link -Link (Join-Path $usageDir '2026-07-13-inside-box.json') -Target $dayIn
    if (-not $why) { $why = New-Link -Link (Join-Path $usageDir '2026-07-13-outside-box.json') -Target $dayOut }
    if ($why) { Write-Skip "Burn: another machine's day records linked in and out" "a link could not be made: $why" }
    else {
        $ran = & $invoke ($burnEnv + "tkBurn -At '2026-07-14 09:10'")
        Assert-True "Burn: another machine's day record linked inside the hub counts" $ran.All.Contains('inside-box (1 day record(s)') $ran.All
        Assert-True '  one linked out of the hub does not' (-not $ran.All.Contains('outside-box (')) $ran.All
        Assert-True '  and is named' (Test-Printed $ran.All "$(Join-Path $usageDir '2026-07-13-outside-box.json') is a link that leads out of the hub; not followed.") $ran.All
    }

    # -- The 1:1, growth, review and resume verbs ----------------------------------
    # Typed with the growth and communication modules on, over the table's
    # meetings, growth, reviews and resume rows -- the same rows the agent's
    # 1:1, Growth, Reviews and Resume pages answer -- then its moves rows.
    [System.IO.File]::WriteAllText($localPath,
        "{ $localBase, `"features`": { `"solitaireAgile`": true, `"communication`": true, `"growth`": true, `"organize`": true } }", $utf8)
    $slug = 'github-demo'
    $toEntryPath = {
        param([string]$Rel)
        return ((& $toVerbPath ($Rel.Replace('{slug}', $slug))) -replace '/', [string][System.IO.Path]::DirectorySeparatorChar)
    }
    $clearEntry = {
        param([string]$Path)
        $item = Get-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
        if (-not $item) { return }
        if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { $item.Delete() }
        elseif ($item.PSIsContainer) { Remove-Item -LiteralPath $Path -Recurse -Force }
        else { Remove-Item -LiteralPath $Path -Force }
    }
    $makeEntryRow = {
        # The row's link, made after its target: a file holding $Text, or a
        # folder holding the entry. Returns '' or why the link could not be made.
        param($Row, [string]$Text)
        $link = & $toEntryPath ([string]$Row.link[0])
        $target = (([string]$Row.link[1]).Replace('{slug}', $slug)).Replace('{base}/out', $outDir)
        & $clearEntry $link
        New-Item -ItemType Directory -Path (Split-Path $link -Parent) -Force | Out-Null
        $end = $target
        if (-not [System.IO.Path]::IsPathRooted($target)) { $end = Join-Path (Split-Path $link -Parent) $target }
        if ($Row.PSObject.Properties['folder'] -and $Row.folder) {
            $inside = Join-Path $end (([string]$Row.entry) -replace '/', [string][System.IO.Path]::DirectorySeparatorChar)
            New-Item -ItemType Directory -Path (Split-Path $inside -Parent) -Force | Out-Null
            [System.IO.File]::WriteAllText($inside, $Text, $utf8)
        }
        else {
            New-Item -ItemType Directory -Path (Split-Path $end -Parent) -Force | Out-Null
            [System.IO.File]::WriteAllText($end, $Text, $utf8)
        }
        return (New-Link -Link $link -Target $target)
    }
    $sessionText = [System.IO.File]::ReadAllText((Join-Path $pkgRoot 'samples/hub/manager/current/2026-01-22.md'))
    $growthText = [System.IO.File]::ReadAllText((Join-Path $pkgRoot 'samples/hub/growth/current/training-2026-03-02-distributed-systems-fundamentals.prompt.md'))

    foreach ($row in $table.verbs.meetings) {
        $why = & $makeEntryRow $row $sessionText
        if ($why) { Write-Skip "MeetingAgenda: $($row.case)" "a link could not be made: $why"; continue }
        $ran = & $invoke 'tkMeetingAgenda -Date 2026-07-06'
        $entryPath = Join-Path (& $toEntryPath 'hub/manager/current') ([string]$row.entry)
        if ($row.found) {
            Assert-True "MeetingAgenda: $($row.case): read, as the 1:1 page lists it (exit $($ran.Exit))" ($ran.All.Contains('Agenda (') -and $ran.All.Contains('2026-07-06') -and -not $ran.All.Contains('No session for')) $ran.All
        }
        else {
            Assert-True "MeetingAgenda: $($row.case): no session, as the 1:1 page lists none" $ran.All.Contains('No session for 2026-07-06') $ran.All
            Assert-True '  and names it as leading out of the hub' (Test-Printed $ran.All "$entryPath is a link that leads out of the hub; not followed.") $ran.All
        }
        & $clearEntry (& $toEntryPath ([string]$row.link[0]))
    }
    New-Item -ItemType Directory -Path (& $toEntryPath 'hub/manager/current') -Force | Out-Null

    foreach ($row in $table.verbs.growth) {
        $why = & $makeEntryRow $row $growthText
        if ($why) { Write-Skip "NewGrowth -Close: $($row.case)" "a link could not be made: $why"; continue }
        $ran = & $invoke "tkNewGrowth -Close $([string]$row.entry) -WhatIf"
        $named = (& $toEntryPath ([string]$row.link[0]))
        if ($row.found) {
            Assert-True "NewGrowth -Close: $($row.case): found, as the Growth page lists it (exit $($ran.Exit))" ($ran.Exit -eq '0' -and $ran.All.Contains('[WhatIf]')) $ran.All
        }
        else {
            Assert-True "NewGrowth -Close: $($row.case): not found, as the Growth page does not list it (exit $($ran.Exit))" ($ran.Exit -eq '2' -and $ran.All.Contains('No growth item matches')) $ran.All
            Assert-True '  and names it as leading out of the hub' (Test-Printed $ran.All "$named is a link that leads out of the hub; not followed.") $ran.All
        }
        & $clearEntry $named
    }
    New-Item -ItemType Directory -Path (& $toEntryPath 'hub/growth/current') -Force | Out-Null

    foreach ($row in $table.verbs.reviews) {
        $why = & $makeEntryRow $row "# Review`n"
        if ($why) { Write-Skip "WorkReview: $($row.case)" "a link could not be made: $why"; continue }
        $ran = & $invoke "tkWorkReview $slug/2026-01-01_2026-03-31 -Archive -WhatIf"
        if ($row.found) {
            Assert-True "WorkReview: $($row.case): found, as the Reviews page reads it (exit $($ran.Exit))" ($ran.Exit -eq '0' -and $ran.All.Contains('What if')) $ran.All
        }
        else {
            Assert-True "WorkReview: $($row.case): not found, as the Reviews page does not read it (exit $($ran.Exit))" ($ran.Exit -eq '2' -and $ran.All.Contains('no review')) $ran.All
        }
        & $clearEntry (& $toEntryPath ([string]$row.link[0]))
    }

    foreach ($row in $table.verbs.resume) {
        $why = & $makeEntryRow $row "# Resume`n"
        if ($why) { Write-Skip "UpdateResume: $($row.case)" "a link could not be made: $why"; continue }
        $ran = & $invoke 'tkUpdateResume -NoPush'
        $named = Test-Printed $ran.All "$(& $toEntryPath ([string]$row.link[0])) is a link that leads out of the hub; not followed."
        if ($row.found) {
            Assert-True "UpdateResume: $($row.case): read, as the Resume page serves it" ((-not $named) -and $ran.All.Contains('Changes in')) $ran.All
        }
        else {
            Assert-True "UpdateResume: $($row.case): refused naming it, as the Resume page serves nothing (exit $($ran.Exit))" ($ran.Exit -eq '2' -and $named) $ran.All
        }
    }

    # The moves (the table's moves rows, the terminal's alone): nothing leaves
    # the hub, and nothing moves into an archive folder linked out of it or
    # through a broken link.
    foreach ($row in $table.verbs.moves) {
        $archiveAt = & $toEntryPath ([string]$row.archive[0])
        $target = ([string]$row.archive[1]).Replace('{base}/out', $outDir)
        $end = $target
        if (-not [System.IO.Path]::IsPathRooted($target)) { $end = Join-Path (Split-Path $archiveAt -Parent) $target }
        & $clearEntry $archiveAt
        New-Item -ItemType Directory -Path $end -Force | Out-Null
        $why = New-Link -Link $archiveAt -Target $target
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        $broken = ($row.PSObject.Properties['broken'] -and $row.broken)
        if ($broken) { Remove-Item -LiteralPath $end -Recurse -Force }
        if ($row.verb -eq 'meetingAgenda') {
            $source = Join-Path (& $toEntryPath 'hub/manager/current') '2026-07-07.md'
            [System.IO.File]::WriteAllText($source, $sessionText, $utf8)
            $call = 'tkMeetingAgenda -Date 2026-07-07 -Close'
            $leaf = '2026-07-07.md'
        }
        elseif ($row.verb -eq 'newGrowth') {
            $source = Join-Path (& $toEntryPath 'hub/growth/current') 'training-2026-07-07-close-me.prompt.md'
            [System.IO.File]::WriteAllText($source, $growthText, $utf8)
            $call = 'tkNewGrowth -Close training-2026-07-07-close-me.prompt.md'
            $leaf = 'training-2026-07-07-close-me.prompt.md'
        }
        else {
            $folder = & $toEntryPath "hub/reviews/{slug}/2026/2026-04-01_2026-06-30"
            New-Item -ItemType Directory -Path $folder -Force | Out-Null
            $source = Join-Path $folder 'review.md'
            [System.IO.File]::WriteAllText($source, "# Review`n", $utf8)
            $call = "tkWorkReview $slug/2026-04-01_2026-06-30 -Archive"
            $leaf = "$slug/2026/2026-04-01_2026-06-30/review.md"
        }
        $ran = & $invoke $call
        if ($row.moved) {
            Assert-Equal "$($row.case): exit 0" '0' $ran.Exit $ran.All
            Assert-True '  the record is in the archive, inside the hub' ((Test-Path -LiteralPath (Join-Path $end $leaf)) -and -not (Test-Path -LiteralPath $source)) $ran.All
        }
        else {
            Assert-Equal "$($row.case): exit 2" '2' $ran.Exit $ran.All
            Assert-True '  names the archive folder as leading out of the hub' (Test-Printed $ran.All "$archiveAt is a link that leads out of the hub; not followed.") $ran.All
            Assert-True '  the record stays where it was' (Test-Path -LiteralPath $source) $ran.All
            if ($broken) { Assert-True '  and nothing is made where the link points' (-not (Test-Path -LiteralPath $end)) $ran.All }
            else { Assert-Equal '  and nothing arrives out of the hub' '0' ([string]@(Get-ChildItem -LiteralPath $end -Force).Count) $ran.All }
            if (Test-Path -LiteralPath $source) { Remove-Item -LiteralPath $source -Force }
        }
        & $clearEntry $archiveAt
    }

    # Archiving a file that is a relative link (the table's archiveRelinks rows,
    # the terminal's alone): the link left in the archive folder is aimed at the
    # same file from that folder's real path, so the record is still read and
    # stamped -- through the link, with the target file carrying the stamp.
    $relinkAt = {
        param([string]$Rel)
        if ($Rel.StartsWith('hub/github-demo/')) { return (Join-Path $spaceDir ($Rel.Substring('hub/github-demo/'.Length) -replace '/', [string][System.IO.Path]::DirectorySeparatorChar)) }
        return (& $toEntryPath $Rel)
    }
    $relinkDesign = "---`nid: 7a1d4c2e-3b5f-4e60-9a81-2b3c4d5e6f70`n---`n`n# Relink me`n"
    & $clearEntry $currentDir
    New-Item -ItemType Directory -Path $currentDir -Force | Out-Null
    foreach ($row in $table.verbs.archiveRelinks) {
        $linkAt = & $relinkAt ([string]$row.link[0])
        $targetText = [string]$row.link[1]
        $endAt = Join-Path (Split-Path $linkAt -Parent) $targetText
        if ($row.PSObject.Properties['end']) { $endAt = Join-Path $hubDir (([string]$row.end) -replace '/', [string][System.IO.Path]::DirectorySeparatorChar) }
        if ($row.PSObject.Properties['archive']) { $archiveAt = & $relinkAt ([string]$row.archive[0]) }
        elseif ($row.verb -eq 'moveDesign') { $archiveAt = Join-Path (Split-Path $linkAt -Parent) 'archive' }
        else { $archiveAt = Join-Path (Split-Path (Split-Path $linkAt -Parent) -Parent) 'archive' }
        & $clearEntry $archiveAt
        $archiveEnd = $archiveAt
        $why = ''
        if ($row.PSObject.Properties['archive']) {
            $archiveEnd = Join-Path (Split-Path $archiveAt -Parent) ([string]$row.archive[1])
            New-Item -ItemType Directory -Path $archiveEnd -Force | Out-Null
            $why = New-Link -Link $archiveAt -Target ([string]$row.archive[1])
        }
        if (-not $why) {
            if ($row.verb -eq 'moveDesign') { $text = $relinkDesign }
            elseif ($row.verb -eq 'meetingAgenda') { $text = $sessionText }
            elseif ($row.verb -eq 'newGrowth') { $text = $growthText }
            elseif ($row.verb -eq 'reminders') { $text = "# Relink me`n`n---`n`n**Source:** demo`n**Created:** 2026-09-24`n" }
            else { $text = "# Task 903`n" }
            & $clearEntry $linkAt
            New-Item -ItemType Directory -Path (Split-Path $endAt -Parent) -Force | Out-Null
            [System.IO.File]::WriteAllText($endAt, $text, $utf8)
            if ($row.PSObject.Properties['via']) {
                foreach ($v in @($row.via)) {
                    $viaAt = & $relinkAt ([string]$v[0])
                    & $clearEntry $viaAt
                    New-Item -ItemType Directory -Path (Join-Path (Split-Path $viaAt -Parent) ([string]$v[1])) -Force | Out-Null
                    if (-not $why) { $why = New-Link -Link $viaAt -Target ([string]$v[1]) }
                }
            }
            if (-not $why) { $why = New-RelativeFileLink -Link $linkAt -Target $targetText }
        }
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; & $clearEntry $archiveAt; continue }
        if ($row.verb -eq 'moveDesign') { $call = 'tkMoveDesign 7a1d4c2e-3b5f-4e60-9a81-2b3c4d5e6f70 -To Archive -Hub' }
        elseif ($row.verb -eq 'meetingAgenda') { $call = 'tkMeetingAgenda -Date 2026-07-07 -Close' }
        elseif ($row.verb -eq 'newGrowth') { $call = 'tkNewGrowth -Close training-2026-07-07-relink-me.prompt.md' }
        elseif ($row.verb -eq 'reminders') { $call = 'tkReminders R7M2 -Archive' }
        else { $call = 'tkArchive 903' }
        $ran = & $invoke $call
        Assert-Equal "$($row.case): exit 0" '0' $ran.Exit $ran.All
        $arrived = @(Get-ChildItem -LiteralPath $archiveEnd -Force -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer })
        Assert-True '  the link is in the archive, and the old one is gone' (($arrived.Count -eq 1) -and -not (Test-Path -LiteralPath $linkAt) -and -not [bool](Get-Item -LiteralPath $linkAt -Force -ErrorAction SilentlyContinue)) $ran.All
        if ($arrived.Count -eq 1) {
            $moved = $arrived[0]
            Assert-True '  and it is still a link, with a relative target' ((($moved.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) -and -not [System.IO.Path]::IsPathRooted((Get-P20LinkTarget -Path $moved.FullName))) $ran.All
            Assert-True '  it resolves to the file it reached before' ((Resolve-P20RealPath -Path $moved.FullName) -eq (Resolve-P20RealPath -Path $endAt)) $ran.All
            $read = [System.IO.File]::ReadAllText($moved.FullName)
            Assert-True '  and the record reads, stamped through the link' ($read.Contains('**Closed:**') -and [System.IO.File]::ReadAllText($endAt).Contains('**Closed:**')) $ran.All
        }
        & $clearEntry $archiveAt
        if ($row.PSObject.Properties['archive']) { & $clearEntry $archiveEnd }
        & $clearEntry $endAt
        if ($row.PSObject.Properties['via']) { foreach ($v in @($row.via)) { & $clearEntry (& $relinkAt ([string]$v[0])) } }
    }

    # A host that cannot make the link refuses before anything moves. Through the
    # verb: an archive folder with no write permission (skipped where the mode
    # means nothing, and for root); at the helper, on every host: the link-making
    # call shadowed with the error Windows gives without the privilege.
    $isRoot = $false
    if ($env:OS -ne 'Windows_NT') { $isRoot = ((& id -u) -eq '0') }
    if ($env:OS -eq 'Windows_NT') { Write-Skip 'A relative link moved into a read-only archive folder, typed' 'a folder mode means nothing on Windows' }
    elseif ($isRoot) { Write-Skip 'A relative link moved into a read-only archive folder, typed' 'root writes anywhere' }
    else {
        foreach ($case in @(
                @{ What = 'Archive'; Link = 'hub/github-demo/current/Task903-relink-me.prompt.md'; Target = '../../elsewhere/relink-card.prompt.md'; Archive = 'hub/github-demo/archive'; Call = 'tkArchive 903'; Text = "# Task 903`n" },
                @{ What = 'MeetingAgenda -Close'; Link = 'hub/manager/current/2026-07-07.md'; Target = '../../elsewhere/relink-session.md'; Archive = 'hub/manager/archive'; Call = 'tkMeetingAgenda -Date 2026-07-07 -Close'; Text = $sessionText })) {
            $linkAt = & $relinkAt $case.Link
            $archiveAt = & $relinkAt $case.Archive
            & $clearEntry $archiveAt
            & $clearEntry $linkAt
            $endAt = Join-Path (Split-Path $linkAt -Parent) $case.Target
            New-Item -ItemType Directory -Path (Split-Path $endAt -Parent), $archiveAt -Force | Out-Null
            [System.IO.File]::WriteAllText($endAt, $case.Text, $utf8)
            $why = New-RelativeFileLink -Link $linkAt -Target $case.Target
            if ($why) { Write-Skip "$($case.What) into a read-only archive folder" "a link could not be made: $why"; continue }
            $targetBefore = Get-P20LinkTarget -Path $linkAt
            & chmod 0555 $archiveAt
            try { $ran = & $invoke $case.Call }
            finally { & chmod 0755 $archiveAt }
            Assert-Equal "$($case.What) into a read-only archive folder: exit 2" '2' $ran.Exit $ran.All
            Assert-True '  says the link could not be made in its new folder' (Test-Printed $ran.All "$linkAt is a relative link, and a link to it could not be made in its new folder:") $ran.All
            Assert-True '  the source link is where it was, unchanged' ((Get-P20LinkTarget -Path $linkAt) -ceq $targetBefore) $ran.All
            Assert-True '  and nothing is in the archive folder' (@(Get-ChildItem -LiteralPath $archiveAt -Force).Count -eq 0) $ran.All
            & $clearEntry $linkAt
            & $clearEntry $endAt
            & $clearEntry $archiveAt
        }
    }
    $helperDir = Join-Path $base 'helper'
    New-Item -ItemType Directory -Path (Join-Path $helperDir 'hub/cur'), (Join-Path $helperDir 'hub/arch'), (Join-Path $helperDir 'hub/else') -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $helperDir 'hub/else/f.md'), "x`n", $utf8)
    $why = New-RelativeFileLink -Link (Join-Path $helperDir 'hub/cur/f.md') -Target '../else/f.md'
    $helperTargetBefore = Get-P20LinkTarget -Path (Join-Path $helperDir 'hub/cur/f.md')
    if ($why) { Write-Skip 'Move-P20HubFile with the link-making call refused by the host' "a link could not be made: $why" }
    else {
        $hubFile = Join-Path $pkgRoot 'Scripts/Resolve-HubLink.ps1'
        $probe = @"
`$ErrorActionPreference = 'Stop'
. '$($hubFile -replace "'", "''")'
function New-P20HubLink { throw 'A required privilege is not held by the client.' }
function Write-CliError { param([string]`$Message, [string]`$Hint) "REFUSED: `$Message" }
Move-P20HubFile -Source '$((Join-Path $helperDir 'hub/cur/f.md') -replace "'", "''")' -Destination '$((Join-Path $helperDir 'hub/arch/f.md') -replace "'", "''")' -Root '$((Join-Path $helperDir 'hub') -replace "'", "''")'
'NOT REFUSED'
"@
        $runner = Join-Path $root 'helper-run.ps1'
        [System.IO.File]::WriteAllText($runner, $probe, $utf8)
        $out = @(Invoke-P20TestHost -File $runner -NonInteractive)
        $code = $LASTEXITCODE
        $all = (($out | ForEach-Object { $_.ToString() }) -join "`n")
        Assert-True 'Move-P20HubFile with the host refusing the link: stated, and names the privilege error' ($all.Contains('REFUSED:') -and $all.Contains('could not be made in its new folder: A required privilege is not held by the client.') -and -not $all.Contains('NOT REFUSED')) $all
        Assert-Equal '  exit 2' '2' ([string]$code) $all
        Assert-True '  the source link is intact and nothing is in the archive' ((Get-P20LinkTarget -Path (Join-Path $helperDir 'hub/cur/f.md')) -ceq $helperTargetBefore -and $helperTargetBefore -and @(Get-ChildItem -LiteralPath (Join-Path $helperDir 'hub/arch') -Force).Count -eq 0) $all
    }

    # The creates and the -DryRun close, each refused before anything is made
    # or moved: MeetingAgenda -Plan with manager/current/ linked out of the hub,
    # NewGrowth -Title with growth/current/ linked out, and MeetingAgenda -Close
    # -DryRun into a manager/archive/ linked out.
    $refusals = @(
        @{ Folder = 'hub/manager/current'; Call = 'tkMeetingAgenda -Date 2026-07-08 -Plan'; What = 'MeetingAgenda -Plan with manager/current/ linked out of the hub' },
        @{ Folder = 'hub/growth/current'; Call = "tkNewGrowth -Title 'Linked out' -Type goal"; What = 'NewGrowth with growth/current/ linked out of the hub' },
        @{ Folder = 'hub/manager/archive'; Call = 'tkMeetingAgenda -Date 2026-07-09 -Close -DryRun'; What = 'MeetingAgenda -Close -DryRun into a manager/archive/ linked out of the hub'; Source = '2026-07-09.md' }
    )
    foreach ($r in $refusals) {
        $at = & $toEntryPath $r.Folder
        $saved = Join-Path $root ('saved-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        $item = Get-Item -LiteralPath $at -Force -ErrorAction SilentlyContinue
        if ($item -and ($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) { Move-Item -LiteralPath $at -Destination $saved }
        else { & $clearEntry $at }
        $outTarget = Join-Path $outDir ('refuse-' + [guid]::NewGuid().ToString('N').Substring(0, 6))
        New-Item -ItemType Directory -Path $outTarget -Force | Out-Null
        $why = New-Link -Link $at -Target $outTarget
        if ($why) { Write-Skip $r.What "a link could not be made: $why" }
        else {
            if ($r.Source) { [System.IO.File]::WriteAllText((Join-Path (& $toEntryPath 'hub/manager/current') $r.Source), $sessionText, $utf8) }
            $ran = & $invoke $r.Call
            Assert-Equal "$($r.What): exit 2" '2' $ran.Exit $ran.All
            Assert-True '  names the folder as leading out of the hub' (Test-Printed $ran.All "$at is a link that leads out of the hub; not followed.") $ran.All
            Assert-Equal '  and nothing is made out of the hub' '0' ([string]@(Get-ChildItem -LiteralPath $outTarget -Force).Count) $ran.All
            if ($r.Source) { Remove-Item -LiteralPath (Join-Path (& $toEntryPath 'hub/manager/current') $r.Source) -Force -ErrorAction SilentlyContinue }
        }
        & $clearEntry $at
        if (Test-Path -LiteralPath $saved) { Move-Item -LiteralPath $saved -Destination $at }
        else { New-Item -ItemType Directory -Path $at -Force | Out-Null }
    }

    # WorkReview -Delete: a review folder holding a link is not deleted, -WhatIf
    # too, and what the link points at is untouched.
    $delFolder = & $toEntryPath 'hub/reviews/{slug}/2026/2026-07-01_2026-09-30'
    New-Item -ItemType Directory -Path $delFolder -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $delFolder 'review.md'), "# Review`n", $utf8)
    $keep = Join-Path $outDir 'keep-me'
    New-Item -ItemType Directory -Path $keep -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $keep 'precious.md'), "# Keep`n", $utf8)
    $why = New-Link -Link (Join-Path $delFolder 'attachments') -Target $keep
    if ($why) { Write-Skip 'WorkReview -Delete of a review folder holding a link' "a link could not be made: $why" }
    else {
        foreach ($call in @("tkWorkReview $slug/2026-07-01_2026-09-30 -Delete -WhatIf", "tkWorkReview $slug/2026-07-01_2026-09-30 -Delete")) {
            $ran = & $invoke $call
            Assert-Equal "$($call -replace '^tk', ''): a review folder holding a link is refused, exit 2" '2' $ran.Exit $ran.All
            Assert-True '  the review and what the link points at are untouched' ((Test-Path -LiteralPath (Join-Path $delFolder 'review.md')) -and (Test-Path -LiteralPath (Join-Path $keep 'precious.md'))) $ran.All
        }
        (Get-Item -LiteralPath (Join-Path $delFolder 'attachments') -Force).Delete()
    }

    # PublishWorkReview -Preview, which the Reviews page shows through the
    # bridge: a changed file that is a link out of the hub is not shown.
    $git = Invoke-P20TestGit -C $hubDir init -q
    if ($git.Code -ne 0) { Write-Skip 'PublishWorkReview -Preview with a file linked out of the hub' "git could not make a repository: $($git.Err)" }
    else {
        $previewDir = & $toEntryPath 'hub/reviews/{slug}'
        New-Item -ItemType Directory -Path $previewDir -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $previewDir 'preview-in.md'), "# In`n", $utf8)
        [System.IO.File]::WriteAllText((Join-Path $outDir 'preview-out.md'), "# Out of the hub`n", $utf8)
        $why = New-Link -Link (Join-Path $previewDir 'preview-out.md') -Target (Join-Path $outDir 'preview-out.md')
        if ($why) { Write-Skip 'PublishWorkReview -Preview with a file linked out of the hub' "a link could not be made: $why" }
        else {
            $ran = & $invoke 'tkPublishWorkReview -Preview'
            Assert-True 'PublishWorkReview -Preview shows the review file in the hub' $ran.All.Contains('preview-in.md') $ran.All
            Assert-True '  and not the one linked out of the hub, nor its text' (-not $ran.All.Contains('preview-out.md') -and -not $ran.All.Contains('Out of the hub')) $ran.All
        }
        Remove-Item -LiteralPath (Join-Path $hubDir '.git') -Recurse -Force
    }
    [System.IO.File]::WriteAllText($localPath, "{ $localBase }", $utf8)

    # -- NewMeeting and NewWorkReview (the table's newMeeting and newWorkReview
    # rows, the terminal's alone: the agent answers with the same verbs) --------
    [System.IO.File]::WriteAllText($localPath,
        "{ $localBase, `"features`": { `"solitaireAgile`": true, `"communication`": true, `"growth`": true } }", $utf8)
    $managerAt = & $toEntryPath 'hub/manager'
    $managerSaved = Join-Path $root 'manager-saved'
    if (Test-Path -LiteralPath $managerAt) { Move-Item -LiteralPath $managerAt -Destination $managerSaved }
    foreach ($row in $table.verbs.newMeeting) {
        & $clearEntry $managerAt
        New-Item -ItemType Directory -Path (Join-Path $managerAt 'current'), (Join-Path $managerAt 'archive') -Force | Out-Null
        $link = & $toEntryPath ([string]$row.link[0])
        & $clearEntry $link
        $target = ([string]$row.link[1]).Replace('{base}/out', $outDir)
        $end = $target
        if (-not [System.IO.Path]::IsPathRooted($target)) { $end = Join-Path (Split-Path $link -Parent) $target }
        if (Test-Path -LiteralPath $end) { Remove-Item -LiteralPath $end -Recurse -Force }
        New-Item -ItemType Directory -Path $end -Force | Out-Null
        $why = New-Link -Link $link -Target $target
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        $ran = & $invoke 'tkNewMeeting -Date 2026-07-20'
        if ($row.made) {
            Assert-Equal "$($row.case): exit 0" '0' $ran.Exit $ran.All
            Assert-True '  the session is made, in the folder inside the hub' (Test-Path -LiteralPath (Join-Path $end '2026-07-20.md')) $ran.All
        }
        else {
            Assert-Equal "$($row.case): exit 2" '2' $ran.Exit $ran.All
            Assert-True '  names the link as leading out of the hub' (Test-Printed $ran.All "$link is a link that leads out of the hub; not followed.") $ran.All
            Assert-Equal '  and nothing is made out of the hub' '0' ([string]@(Get-ChildItem -LiteralPath $end -Force).Count) $ran.All
        }
        & $clearEntry $link
    }
    # Its carry-forward reads earlier sessions by the same rule: one in
    # archive/ that is a link out of the hub is not the session it carries from.
    & $clearEntry $managerAt
    New-Item -ItemType Directory -Path (Join-Path $managerAt 'current'), (Join-Path $managerAt 'archive') -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $managerAt 'archive/2026-07-01.md'), $sessionText, $utf8)
    [System.IO.File]::WriteAllText((Join-Path $outDir 'prior-session.md'), $sessionText, $utf8)
    $why = New-Link -Link (Join-Path $managerAt 'archive/2026-07-10.md') -Target (Join-Path $outDir 'prior-session.md')
    if ($why) { Write-Skip 'NewMeeting carries from an earlier session in the hub only' "a link could not be made: $why" }
    else {
        $ran = & $invoke 'tkNewMeeting -Date 2026-07-21'
        $made = Join-Path $managerAt 'current/2026-07-21.md'
        $text = ''
        if (Test-Path -LiteralPath $made) { $text = [System.IO.File]::ReadAllText($made) }
        Assert-True 'NewMeeting carries from the latest earlier session in the hub, not one linked out of it' ($ran.Exit -eq '0' -and $text.Contains('Carried from 2026-07-01') -and -not $text.Contains('2026-07-10')) $ran.All
    }
    & $clearEntry $managerAt
    if (Test-Path -LiteralPath $managerSaved) { Move-Item -LiteralPath $managerSaved -Destination $managerAt }

    # NewWorkReview reads a Space's archived card into the review only where
    # the hub's rule takes it; one linked out of the hub is named and left out.
    $cardArchive = Join-Path $spaceDir 'archive'
    & $clearEntry $cardArchive
    New-Item -ItemType Directory -Path $cardArchive -Force | Out-Null
    $reviewCard = "# Task 913: A card for the review`n`n**Created:** 2026-07-02`n**Closed:** 2026-07-03`n"
    foreach ($row in $table.verbs.newWorkReview) {
        $cardLink = Join-Path $cardArchive 'Task913-review-card.prompt.md'
        & $clearEntry $cardLink
        $target = ([string]$row.target).Replace('{base}/out', $outDir)
        $end = $target
        if (-not [System.IO.Path]::IsPathRooted($target)) { $end = Join-Path $cardArchive $target }
        New-Item -ItemType Directory -Path (Split-Path $end -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllText($end, $reviewCard, $utf8)
        $why = New-Link -Link $cardLink -Target $target
        if ($why) { Write-Skip "NewWorkReview: $($row.case)" "a link could not be made: $why"; continue }
        $reviewsAt = & $toEntryPath 'hub/reviews/{slug}/2026/2026-07-01_2026-07-31'
        if (Test-Path -LiteralPath $reviewsAt) { Remove-Item -LiteralPath $reviewsAt -Recurse -Force }
        $ran = & $invoke "tkNewWorkReview -StartDate 2026-07-01 -EndDate 2026-07-31 -Slugs $slug"
        # The answer is JSON (the agent reads it through the bridge): its review,
        # and outside_hub naming what was left out.
        $j = $null
        $start = $ran.All.IndexOf('{')
        $end = $ran.All.LastIndexOf('}')
        if ($start -ge 0 -and $end -gt $start) { try { $j = $ran.All.Substring($start, $end - $start + 1) | ConvertFrom-Json } catch { $j = $null } }
        $inReview = ($null -ne $j -and "$($j.review)".Contains('A card for the review'))
        Assert-Equal "NewWorkReview: $($row.case): in the review exactly when the rule takes it" ([string][bool]$row.included) ([string]$inReview) $ran.All
        # Left out and nothing else to review, the verb refuses (exit 2) and its message names the link;
        # otherwise the answer's outside_hub does.
        $line = Format-P20OutOfHubLine -Path $cardLink
        $named = if ($null -ne $j) { @($j.outside_hub) -contains $line } else { $ran.All.Contains($line) -and $ran.Exit -eq '2' -and @([regex]::Matches($ran.All, '(?m)^Error: ')).Count -eq 1 }
        Assert-Equal '  outside_hub names it exactly when it is left out' ([string](-not $row.included)) ([string]$named) $ran.All
        & $clearEntry $cardLink
    }
    [System.IO.File]::WriteAllText($localPath, "{ $localBase }", $utf8)

    # -- Standup, NewPrompt, GetPRComments and the card counts (the table's
    # standup, newPrompt, getPRComments and spaceCards rows, the terminal's
    # alone: the agent answers with the same verbs) -----------------------------
    [System.IO.File]::WriteAllText($localPath,
        "{ $localBase, `"features`": { `"solitaireAgile`": true, `"organize`": true } }", $utf8)
    $resetCurrent = {
        & $clearEntry $currentDir
        New-Item -ItemType Directory -Path $currentDir -Force | Out-Null
    }
    $makeTarget = {
        # The row's target as a path, made as a file holding $Text; its folder is made.
        param([string]$Target, [string]$From, [string]$Text)
        $t = $Target.Replace('{base}/out', $outDir)
        $at = $t
        if (-not [System.IO.Path]::IsPathRooted($t)) { $at = Join-Path $From $t }
        New-Item -ItemType Directory -Path (Split-Path $at -Parent) -Force | Out-Null
        [System.IO.File]::WriteAllText($at, $Text, $utf8)
        return @{ Target = $t; At = $at }
    }

    # Standup -Remind: the standup's open reminder is found only where the hub's
    # rule takes it; one linked out of the hub is named, and a second is added.
    $remindersCurrent = & $toEntryPath 'hub/reminders/current'
    foreach ($row in $table.verbs.standup) {
        & $clearEntry $remindersCurrent
        New-Item -ItemType Directory -Path $remindersCurrent -Force | Out-Null
        $ran = & $invoke 'tkStandup -Remind 09:00'
        $made = @(Get-ChildItem -LiteralPath $remindersCurrent -Filter '*.md' -File)
        Assert-True "$($row.case): -Remind makes the standup's reminder (exit $($ran.Exit))" ($ran.Exit -eq '0' -and $made.Count -eq 1) $ran.All
        if ($made.Count -ne 1) { continue }
        $name = $made[0].Name
        $moved = & $makeTarget ([string]$row.target) $remindersCurrent ([System.IO.File]::ReadAllText($made[0].FullName))
        Remove-Item -LiteralPath $made[0].FullName -Force
        $why = New-Link -Link (Join-Path $remindersCurrent $name) -Target $moved.Target
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        $before = [System.IO.File]::ReadAllText($moved.At)
        $ran = & $invoke 'tkStandup -Remind 10:30'
        $after = [System.IO.File]::ReadAllText($moved.At)
        $count = @(Get-ChildItem -LiteralPath $remindersCurrent -Filter '*.md' -File -Force).Count
        $named = Test-Printed $ran.All "$(Join-Path $remindersCurrent $name) is a link that leads out of the hub; not followed."
        if ($row.followed) {
            Assert-True "$($row.case): the reminder is rewritten in place, no second one (exit $($ran.Exit))" ($ran.Exit -eq '0' -and $count -eq 1 -and $after -cne $before -and $after.Contains('10:30')) $ran.All
            Assert-True '  and no link is named' (-not $named) $ran.All
        }
        else {
            Assert-True "$($row.case): not found, so a second reminder is added (exit $($ran.Exit))" ($ran.Exit -eq '0' -and $count -eq 2) $ran.All
            Assert-True '  the file out of the hub is unchanged' ($after -ceq $before) $ran.All
            Assert-True '  and says nothing of the link, which Reminders names' (-not $named) $ran.All
        }
    }
    & $clearEntry $remindersCurrent

    # NewPrompt for an id: a card in current/ that is a link out of the hub is
    # not a card the board shows, so it is not "already here".
    $backlogAt = Join-Path $spaceDir 'backlog'
    foreach ($row in $table.verbs.newPrompt) {
        & $resetCurrent
        & $clearEntry $backlogAt
        $linkName = 'K7M2-linked-card.prompt.md'
        $linked = & $makeTarget ([string]$row.target) $currentDir "# Task K7M2: A linked card`n"
        $why = New-Link -Link (Join-Path $currentDir $linkName) -Target $linked.Target
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        $ran = & $invoke "tkNewPrompt -Title 'A linked card' -Id K7M2"
        $others = @(@(Get-ChildItem -LiteralPath $spaceDir -Recurse -File -Filter '*K7M2*.prompt.md' -Force -ErrorAction SilentlyContinue) |
                Where-Object { $_.Name -ne $linkName -and $_.DirectoryName -ne (Split-Path $linked.At -Parent) })
        $named = Test-Printed $ran.All "$(Join-Path $currentDir $linkName) is a link that leads out of the hub; not followed."
        if ($row.found) {
            Assert-True "$($row.case): says the card is already there, writes nothing (exit $($ran.Exit))" ($ran.Exit -eq '0' -and $ran.All.Contains('is already in') -and $others.Count -eq 0) $ran.All
            Assert-True '  and names no link' (-not $named) $ran.All
        }
        else {
            Assert-True "$($row.case): not stopped, a card is written (exit $($ran.Exit))" ($ran.Exit -eq '0' -and -not $ran.All.Contains('is already in') -and $others.Count -eq 1) $ran.All
            Assert-True '  the file out of the hub is unchanged' ([System.IO.File]::ReadAllText($linked.At) -ceq "# Task K7M2: A linked card`n") $ran.All
            Assert-True '  and the link is named' $named $ran.All
        }
        & $clearEntry $backlogAt
    }
    & $resetCurrent

    # Standup reads and -Remind sets name no unrelated reminder linked out of the
    # hub (Reminders does), and -AsJson stays JSON with nothing after it.
    foreach ($row in $table.verbs.standupNoise) {
        & $clearEntry $remindersCurrent
        New-Item -ItemType Directory -Path $remindersCurrent -Force | Out-Null
        $other = & $makeTarget ([string]$row.target) $remindersCurrent "# Unrelated`n"
        $why = New-Link -Link (Join-Path $remindersCurrent 'Q7R2-unrelated.md') -Target $other.Target
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        $ran = & $invoke 'tkStandup -AsJson'
        $body = $ran.All -replace '(?m)\r?\n?EXIT=\d*\s*$', ''
        $parsed = $null
        try { $parsed = $body | ConvertFrom-Json } catch { $parsed = $null }
        Assert-True "Standup -AsJson: $($row.case): the output is JSON and nothing else (exit $($ran.Exit))" ($ran.Exit -eq '0' -and $null -ne $parsed) $ran.All
        Assert-True '  and names no link' (-not $ran.All.Contains('leads out of the hub')) $ran.All
        $ran = & $invoke 'tkStandup -Remind 09:00'
        Assert-True "Standup -Remind: $($row.case): sets the reminder (exit $($ran.Exit))" ($ran.Exit -eq '0') $ran.All
        Assert-True '  and names no link' (-not $ran.All.Contains('leads out of the hub')) $ran.All
    }
    & $clearEntry $remindersCurrent

    # NewPrompt -Title: the planned card's own name is a link out of the hub, or a
    # broken one -- refused before anything is written, the link named.
    $plannedName = ''
    & $resetCurrent
    & $clearEntry $backlogAt
    $ran = & $invoke "tkNewPrompt -Title 'Planned card' -Id P7Q2"
    $madePlanned = @(Get-ChildItem -LiteralPath $spaceDir -Recurse -File -Filter '*P7Q2*.prompt.md' -ErrorAction SilentlyContinue)
    if ($madePlanned.Count -eq 1) { $plannedName = $madePlanned[0].Name; $plannedDir = $madePlanned[0].DirectoryName; Remove-Item -LiteralPath $madePlanned[0].FullName -Force }
    foreach ($row in $table.verbs.newPromptPlanned) {
        if (-not $plannedName) { Write-Skip $row.case 'the planned name could not be learned'; continue }
        $linkPath = Join-Path $plannedDir $plannedName
        & $clearEntry $linkPath
        $t = ([string]$row.target).Replace('{base}/out', $outDir)
        New-Item -ItemType Directory -Path $outDir -Force | Out-Null
        [System.IO.File]::WriteAllText($t, "# Out of the hub`n", $utf8)
        $why = New-Link -Link $linkPath -Target $t
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        $broken = ($row.PSObject.Properties['broken'] -and $row.broken)
        if ($broken) { Remove-Item -LiteralPath $t -Force }
        $ran = & $invoke "tkNewPrompt -Title 'Planned card' -Id P7Q2"
        Assert-Equal "$($row.case): exit 2" '2' $ran.Exit $ran.All
        Assert-True '  names the link as leading out of the hub, and says nothing was written' ((Test-Printed $ran.All "$linkPath is a link that leads out of the hub; not followed.") -and $ran.All.Contains('Nothing was written')) $ran.All
        if ($broken) { Assert-True '  and nothing is made where the link points' (-not (Test-Path -LiteralPath $t)) $ran.All }
        else { Assert-True '  and the file out of the hub is unchanged' ([System.IO.File]::ReadAllText($t) -ceq "# Out of the hub`n") $ran.All }
        & $clearEntry $linkPath
        if (Test-Path -LiteralPath $t) { Remove-Item -LiteralPath $t -Force }
    }
    & $resetCurrent
    & $clearEntry $backlogAt

    # GetPRComments: the card for the issue a pull request closes is found among
    # the cards the board shows (gh stubbed: PR 5 closes issue 8, no comments).
    $ghStub = @'
function global:gh {
    $a = @($args | ForEach-Object { "$_" })
    $path = @($a | Where-Object { $_ -like 'repos/*' })[0]
    $global:LASTEXITCODE = 0
    if ($path -like '*/pulls/5') { return '{"number":5,"title":"Fix it","html_url":"https://github.com/johnfrog76/recipe-box-demo/pull/5","head":{"ref":"someone/unrelated"},"body":"Fixes #8"}' }
    if ($path) { return '[]' }
    $global:LASTEXITCODE = 1
    return 'gh: Not Found (HTTP 404)'
}
$global:P20Env = [pscustomobject]@{ Tier = 1; Tracker = 'github' }
'@
    foreach ($row in $table.verbs.getPRComments) {
        & $resetCurrent
        $linkName = '8-linked-card.prompt.md'
        $linked = & $makeTarget ([string]$row.target) $currentDir "# Bug 8: A linked card`n"
        $why = New-Link -Link (Join-Path $currentDir $linkName) -Target $linked.Target
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        $ran = & $invoke "$ghStub`ntkGetPRComments 5 -Repository johnfrog76/recipe-box-demo"
        $named = Test-Printed $ran.All "$(Join-Path $currentDir $linkName) is a link that leads out of the hub; not followed."
        Assert-Equal "$($row.case): the card is matched exactly when the rule takes it" ([string][bool]$row.matched) ([string]$ran.All.Contains('Matched prompt file: 8-linked-card')) $ran.All
        Assert-Equal '  and the link is named exactly when it is not followed' ([string](-not $row.matched)) ([string]$named) $ran.All
        if (-not $row.matched) { Assert-True '  the file out of the hub is unchanged' ([System.IO.File]::ReadAllText($linked.At) -ceq "# Bug 8: A linked card`n") $ran.All }
    }
    & $resetCurrent

    # GetPRComments' first match, the card whose PR URL line names the pull request.
    foreach ($row in $table.verbs.getPRCommentsByUrl) {
        & $resetCurrent
        $linkName = '8-linked-card.prompt.md'
        $cardText = "# Bug 8: A linked card`n`nPR URL: https://github.com/johnfrog76/recipe-box-demo/pull/5`n"
        $linked = & $makeTarget ([string]$row.target) $currentDir $cardText
        $why = New-Link -Link (Join-Path $currentDir $linkName) -Target $linked.Target
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        $ran = & $invoke "$ghStub`ntkGetPRComments 5 -Repository johnfrog76/recipe-box-demo"
        $named = Test-Printed $ran.All "$(Join-Path $currentDir $linkName) is a link that leads out of the hub; not followed."
        Assert-Equal "$($row.case): the card is matched exactly when the rule takes it" ([string][bool]$row.matched) ([string]($ran.All.Contains('The card names it: 8-linked-card') -or $ran.All.Contains('Matched prompt file: 8-linked-card'))) $ran.All
        Assert-Equal '  and the link is named exactly when it is not followed' ([string](-not $row.matched)) ([string]$named) $ran.All
        if (-not $row.matched) { Assert-True '  the file out of the hub is unchanged' ([System.IO.File]::ReadAllText($linked.At) -ceq $cardText) $ran.All }
    }
    & $resetCurrent

    # The card counts RetireSpace and NewSpace print (RemoveSpace and HowWeWork
    # call the same counter, and RemoveSpace refuses the Space you are in): counted the
    # way the board lists, so a card or a folder that leads out is not counted.
    $adoptedAt = Join-Path $hubDir 'adopted-space'
    foreach ($row in $table.verbs.spaceCards) {
        & $resetCurrent
        [System.IO.File]::WriteAllText((Join-Path $currentDir 'Task950-real.prompt.md'), "# Task 950`n", $utf8)
        if ($row.PSObject.Properties['current']) {
            $folderTarget = ([string]$row.current).Replace('{base}/out/folder', $outFolder)
            $why = & $replaceCurrent $folderTarget
        }
        else {
            $linked = & $makeTarget ([string]$row.card) $currentDir "# Task 951`n"
            $why = New-Link -Link (Join-Path $currentDir 'Task951-linked.prompt.md') -Target $linked.Target
        }
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        $want = "$($row.counted) current, "
        $ran = & $invoke 'tkRetireSpace github-demo -WhatIf'
        Assert-True "RetireSpace: $($row.case): counts $($row.counted) in current/ (exit $($ran.Exit))" ($ran.Exit -eq '0' -and $ran.All.Contains($want)) $ran.All
        # NewSpace adopts a folder with the same layout under another slug.
        & $clearEntry $adoptedAt
        New-Item -ItemType Directory -Path (Join-Path $adoptedAt 'archive') -Force | Out-Null
        $adoptedCurrent = Join-Path $adoptedAt 'current'
        if ($row.PSObject.Properties['current']) { $why = New-Link -Link $adoptedCurrent -Target $folderTarget.Replace('../elsewhere', $elsewhere) }
        else {
            New-Item -ItemType Directory -Path $adoptedCurrent -Force | Out-Null
            [System.IO.File]::WriteAllText((Join-Path $adoptedCurrent 'Task950-real.prompt.md'), "# Task 950`n", $utf8)
            $why = New-Link -Link (Join-Path $adoptedCurrent 'Task951-linked.prompt.md') -Target $linked.Target.Replace('../../elsewhere', $elsewhere)
        }
        if ($why) { Write-Skip "NewSpace: $($row.case)" "a link could not be made: $why" }
        else {
            $ran = & $invoke 'tkNewSpace adopted-space -WhatIf'
            Assert-True "NewSpace: $($row.case): adopts with $($row.counted) in current/ (exit $($ran.Exit))" ($ran.Exit -eq '0' -and $ran.All.Contains($want)) $ran.All
        }
        & $clearEntry $adoptedAt
    }
    & $resetCurrent
    [System.IO.File]::WriteAllText($localPath, "{ $localBase }", $utf8)

    # -- The last terminal readers (#710): Archive's count of earlier rounds,
    # NewPrompt's round notice, CloseItem's lookup, ReplyPR on Azure DevOps,
    # Standup's card rows, the milestone order and Cover -----------------------
    $resetArchive = {
        & $clearEntry $archiveDir
        New-Item -ItemType Directory -Path $archiveDir -Force | Out-Null
    }

    # Archive: an earlier round of the card that is a link out of the hub is not
    # one the board shows, so it is not counted -- the card is archived plainly.
    foreach ($row in $table.verbs.archiveRounds) {
        & $resetCurrent
        & $resetArchive
        $linkPath = Join-Path $archiveDir 'Task960-old-title.prompt.md'
        $linked = & $makeTarget ([string]$row.target) $archiveDir "# Task 960: old`n"
        $why = New-Link -Link $linkPath -Target $linked.Target
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        [System.IO.File]::WriteAllText((Join-Path $currentDir 'Task960-new-title.prompt.md'), "# Task 960: new`n", $utf8)
        $ran = & $invoke 'tkArchive 960'
        $plain = Test-Path -LiteralPath (Join-Path $archiveDir 'Task960-new-title.prompt.md')
        $round2 = Test-Path -LiteralPath (Join-Path $archiveDir 'Task960-new-title-r2.prompt.md')
        $named = Test-Printed $ran.All "$linkPath is a link that leads out of the hub; not followed."
        Assert-Equal "Archive: $($row.case): exit 0" '0' $ran.Exit $ran.All
        if ($row.counted) {
            Assert-True '  the card is archived as round 2, the earlier round counted' ($round2 -and -not $plain) $ran.All
            Assert-True '  and no link is named' (-not $named) $ran.All
        }
        else {
            Assert-True '  the card is archived plainly, the link not counted' ($plain -and -not $round2) $ran.All
            Assert-True '  the link is named' $named $ran.All
            Assert-True '  and the file out of the hub is unchanged' ([System.IO.File]::ReadAllText($linked.At) -ceq "# Task 960: old`n") $ran.All
        }
    }
    & $resetCurrent
    & $resetArchive

    # NewPrompt: the round notice reads the earlier rounds by the same rule (the
    # relink pass reads them through the same function).
    foreach ($row in $table.verbs.newPromptRounds) {
        & $resetCurrent
        & $resetArchive
        & $clearEntry $backlogAt
        $linkPath = Join-Path $archiveDir 'K7M3-old-title.prompt.md'
        $linked = & $makeTarget ([string]$row.target) $archiveDir "# Task K7M3: old`n"
        $why = New-Link -Link $linkPath -Target $linked.Target
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        $ran = & $invoke "tkNewPrompt -Title 'New title' -Id K7M3"
        Assert-Equal "NewPrompt: $($row.case): exit 0" '0' $ran.Exit $ran.All
        Assert-Equal '  says it is round 2 exactly when the earlier round is counted' ([string][bool]$row.counted) ([string]$ran.All.Contains('Round 2 of this card')) $ran.All
        & $clearEntry $backlogAt
    }
    & $resetCurrent
    & $resetArchive

    # CloseItem with no id: the one card in current/ that has a work item, found
    # only when the board shows it (WhatIf, gh stubbed: the transition is not run).
    foreach ($row in $table.verbs.closeItem) {
        & $resetCurrent
        $linkPath = Join-Path $currentDir '960-linked-card.prompt.md'
        $linked = & $makeTarget ([string]$row.target) $currentDir "# Bug 960: A linked card`n"
        $why = New-Link -Link $linkPath -Target $linked.Target
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        $ran = & $invoke "$ghStub`ntkCloseItem -Comment 'Done.' -WhatIf"
        $named = Test-Printed $ran.All "$linkPath is a link that leads out of the hub; not followed."
        if ($row.found) {
            Assert-True "CloseItem: $($row.case): auto-detects the work item" $ran.All.Contains('Auto-detected work item ID 960') $ran.All
            Assert-True '  and names no link' (-not $named) $ran.All
        }
        else {
            Assert-Equal "CloseItem: $($row.case): exit 2" '2' $ran.Exit $ran.All
            Assert-True '  says no card in current/ has a work item' $ran.All.Contains('No card in current/ has a work item to close') $ran.All
            Assert-True '  and names the link' $named $ran.All
        }
    }
    & $resetCurrent

    # ReplyPR on an Azure DevOps Space (the demo Space's address swapped for the
    # run; az and Invoke-RestMethod stubbed): the card whose PR URL line names
    # the pull request is matched only when the board shows it.
    $adoStub = @'
function global:az {
    $global:LASTEXITCODE = 0
    if ($args[0] -eq 'account' -and $args[1] -eq 'get-access-token') { return 'stub-token' }
}
function global:Invoke-RestMethod {
    param($Uri, $Headers, $Method, $Body)
    return [pscustomobject]@{ id = 1 }
}
$global:P20Env = [pscustomobject]@{ Tier = 1; Tracker = 'ado' }
'@
    $hubJsonText = [System.IO.File]::ReadAllText($hubJsonPath)
    $adoHub = [System.IO.File]::ReadAllText($hubJsonPath) | ConvertFrom-Json
    foreach ($s in @($adoHub.spaces)) {
        if ($s.slug -eq 'github-demo') {
            $s.org = 'https://dev.azure.com/acme-org'
            $s.status = 'active'
            $s | Add-Member -NotePropertyName projects -NotePropertyValue @(@{ name = 'P'; repo = 'R'; defaultBranch = 'main' }) -Force
        }
    }
    [System.IO.File]::WriteAllText($hubJsonPath, ($adoHub | ConvertTo-Json -Depth 10), $utf8)
    foreach ($row in $table.verbs.replyPR) {
        & $resetCurrent
        $linkName = '8-linked-card.prompt.md'
        $cardText = "# Bug 8: A linked card`n`nPR URL: https://dev.azure.com/acme-org/P/_git/R/pullrequest/5`n"
        $linked = & $makeTarget ([string]$row.target) $currentDir $cardText
        $why = New-Link -Link (Join-Path $currentDir $linkName) -Target $linked.Target
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        $ran = & $invoke "$adoStub`ntkReplyPR 5 1342 -Reply 'Fixed.' -Project P -Repository R"
        $named = Test-Printed $ran.All "$(Join-Path $currentDir $linkName) is a link that leads out of the hub; not followed."
        $matchedCard = ($ran.All.Contains('8-linked-card.prompt.md') -and -not $ran.All.Contains('no card in current/ names PR #5'))
        Assert-Equal "ReplyPR: $($row.case): the card is matched exactly when the rule takes it" ([string][bool]$row.matched) ([string]$matchedCard) $ran.All
        Assert-Equal '  and the link is named exactly when it is not followed' ([string](-not $row.matched)) ([string]$named) $ran.All
        if (-not $row.matched) { Assert-True '  the file out of the hub is unchanged' ([System.IO.File]::ReadAllText($linked.At) -ceq $cardText) $ran.All }
    }
    [System.IO.File]::WriteAllText($hubJsonPath, $hubJsonText, $utf8)
    & $resetCurrent

    # Standup -AsJson: a card in current/ is a row only when the board shows it,
    # and the output stays JSON with nothing after it (Status names the link).
    foreach ($row in $table.verbs.standupRows) {
        & $resetCurrent
        $linkName = '961-linked-card.prompt.md'
        $linked = & $makeTarget ([string]$row.target) $currentDir "# Bug 961: Standup linked card`n"
        $why = New-Link -Link (Join-Path $currentDir $linkName) -Target $linked.Target
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        $ran = & $invoke 'tkStandup -AsJson'
        $body = $ran.All -replace '(?m)\r?\n?EXIT=\d*\s*$', ''
        $parsed = $null
        try { $parsed = $body | ConvertFrom-Json } catch { $parsed = $null }
        Assert-True "Standup -AsJson: $($row.case): the output is JSON and nothing else (exit $($ran.Exit))" ($ran.Exit -eq '0' -and $null -ne $parsed) $ran.All
        # Windows PowerShell 5.1's ConvertTo-Json writes two spaces after a colon, 7 writes one.
        Assert-Equal '  the card is a row exactly when the rule takes it' ([string][bool]$row.shown) ([string]($body -match '"ref":\s+"961"')) $ran.All
        Assert-True '  and names no link' (-not $ran.All.Contains('leads out of the hub')) $ran.All
    }
    & $resetCurrent

    # The milestone order: the Space's open cards and its milestone files, read
    # as the board lists them (Plan -Rank reads the same two).
    $milestoneDir = Join-Path $spaceDir 'milestones'
    foreach ($row in $table.verbs.milestoneOrder) {
        & $resetCurrent
        & $clearEntry $milestoneDir
        New-Item -ItemType Directory -Path $milestoneDir -Force | Out-Null
        $linkedCard = & $makeTarget ([string]$row.card) $currentDir "# Bug 962: A linked card`n`n**Milestone:** R1`n"
        $why = New-Link -Link (Join-Path $currentDir '962-linked-card.prompt.md') -Target $linkedCard.Target
        $linkedFile = & $makeTarget ([string]$row.milestone) $milestoneDir "# R2`n`n## Order`n"
        if (-not $why) { $why = New-Link -Link (Join-Path $milestoneDir 'r2.md') -Target $linkedFile.Target }
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        $spaceArg = $spaceDir -replace "'", "''"
        $scriptArg = (Join-Path $pkgDir 'Scripts/Get-MilestoneOrder.ps1') -replace "'", "''"
        $ran = & $invoke ". '$scriptArg'; 'IDS=' + ((Get-P20SpaceOpenCards -SpaceDir '$spaceArg' | ForEach-Object { `$_.Id }) -join ','); 'TITLES=' + ((Get-P20SpaceMilestoneOrders -SpaceDir '$spaceArg' | ForEach-Object { `$_.Title }) -join ',')"
        Assert-Equal "Open cards: $($row.case): the card is listed exactly when the rule takes it" ([string][bool]$row.shown) ([string]$ran.All.Contains('IDS=962')) $ran.All
        Assert-Equal "Milestone files: $($row.case): its title, and its card's, are read exactly when the rule takes them" ([string][bool]$row.shown) ([string]($ran.All.Contains('R1') -and $ran.All.Contains('R2'))) $ran.All
        Assert-True '  and no link is named' (-not $ran.All.Contains('leads out of the hub')) $ran.All
    }
    & $clearEntry $milestoneDir
    & $resetCurrent

    # Cover: a name already in the card's picture folder is taken whatever holds it -- a link inside the
    # hub, a link out of it, a broken one -- so the new picture is the next free name. It is refused only
    # when the chosen destination would be written through a folder that leads out of the hub; and the
    # cleanup after -Remove never deletes a folder that is a link.
    $assetsDir = Join-Path $spaceDir 'assets'
    $assetsKey = Join-Path $assetsDir 'K7M4'
    $srcPng = Join-Path $outDir 'src/after.png'
    New-Item -ItemType Directory -Path (Split-Path $srcPng -Parent) -Force | Out-Null
    [System.IO.File]::WriteAllBytes($srcPng, [byte[]](0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A) + (New-Object byte[] 24))
    $srcArg = $srcPng -replace "'", "''"
    foreach ($row in $table.verbs.cover) {
        & $resetCurrent
        & $clearEntry $assetsDir
        [System.IO.File]::WriteAllText((Join-Path $currentDir 'K7M4-cover-card.prompt.md'), "# Task K7M4: A cover card`n", $utf8)
        $why = ''
        $keyTarget = ''
        $keyEnd = ''
        if ($row.PSObject.Properties['keyFolder']) {
            $keyTarget = ([string]$row.keyFolder).Replace('{base}/out', $outDir)
            $keyEnd = $keyTarget
            if (-not [System.IO.Path]::IsPathRooted($keyTarget)) { $keyEnd = Join-Path $assetsDir $keyTarget }
            New-Item -ItemType Directory -Path $keyEnd -Force | Out-Null
            if ($row.PSObject.Properties['other']) { [System.IO.File]::WriteAllText((Join-Path $keyEnd ([string]$row.other)), 'keep', $utf8) }
            New-Item -ItemType Directory -Path $assetsDir -Force | Out-Null
            $why = New-Link -Link $assetsKey -Target $keyTarget
        }
        else {
            $targets = @()
            foreach ($pair in @($row.files)) {
                $t = ([string]$pair[1]).Replace('{base}/out', $outDir)
                $at = $t
                if (-not [System.IO.Path]::IsPathRooted($t)) { $at = Join-Path $assetsKey $t }
                New-Item -ItemType Directory -Path (Split-Path $at -Parent) -Force | Out-Null
                [System.IO.File]::WriteAllText($at, 'taken', $utf8)
                if (-not $why) { $why = New-Link -Link (Join-Path $assetsKey ([string]$pair[0])) -Target $t }
                $targets += $at
            }
            if ($row.PSObject.Properties['broken'] -and $row.broken) { foreach ($at in $targets) { Remove-Item -LiteralPath $at -Force } }
        }
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        $ran = & $invoke "tkCover K7M4 '$srcArg'"
        if ($row.picture) {
            $copied = Test-Path -LiteralPath (Join-Path $assetsKey ([string]$row.picture))
            Assert-True "Cover: $($row.case): the picture is $($row.picture) (exit $($ran.Exit))" ($ran.Exit -eq '0' -and $copied) $ran.All
            if ($row.PSObject.Properties['files']) {
                $unchanged = $true
                foreach ($pair in @($row.files)) {
                    $t = ([string]$pair[1]).Replace('{base}/out', $outDir)
                    $at = $t
                    if (-not [System.IO.Path]::IsPathRooted($t)) { $at = Join-Path $assetsKey $t }
                    if ((Test-Path -LiteralPath $at) -and ([System.IO.File]::ReadAllText($at) -cne 'taken')) { $unchanged = $false }
                }
                Assert-True '  and nothing a link points at was changed' $unchanged $ran.All
            }
        }
        else {
            $link = $assetsKey
            Assert-Equal "Cover: $($row.case): exit 2" '2' $ran.Exit $ran.All
            Assert-True '  the link is named' (Test-Printed $ran.All "$link is a link that leads out of the hub; not followed.") $ran.All
            Assert-True '  and nothing is copied out of the hub' (@(Get-ChildItem -LiteralPath $keyEnd -Force).Count -eq 0) $ran.All
        }
        if ($row.PSObject.Properties['linkStays'] -and $row.linkStays) {
            $ran = & $invoke 'tkCover K7M4 -Remove'
            $stillLink = ($null -ne (Get-Item -LiteralPath $assetsKey -Force -ErrorAction SilentlyContinue)) -and
                (([System.IO.File]::GetAttributes($assetsKey) -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)
            Assert-True "Cover -Remove: $($row.case): the picture is removed (exit $($ran.Exit))" ($ran.Exit -eq '0' -and -not (Test-Path -LiteralPath (Join-Path $keyEnd ([string]$row.picture)))) $ran.All
            Assert-True '  the folder that is a link stays' $stillLink $ran.All
            Assert-True '  and so does the other picture it holds' ((Test-Path -LiteralPath (Join-Path $keyEnd ([string]$row.other))) -and (Test-Path -LiteralPath (Join-Path $assetsKey ([string]$row.other)))) $ran.All
        }
    }
    & $clearEntry $assetsDir
    & $resetCurrent

    # Archive: the name it would archive to, or a round past it, held by a link out of the hub or a
    # broken one is taken: nothing throws, and the card is archived as the next round past every name.
    foreach ($row in $table.verbs.archiveCollisions) {
        & $resetCurrent
        & $resetArchive
        $linkPath = Join-Path $archiveDir ([string]$row.name)
        $linked = & $makeTarget ([string]$row.target) $archiveDir "# Task 963: held`n"
        $why = New-Link -Link $linkPath -Target $linked.Target
        if ($why) { Write-Skip $row.case "a link could not be made: $why"; continue }
        if ($row.PSObject.Properties['broken'] -and $row.broken) { Remove-Item -LiteralPath $linked.At -Force }
        if ($row.PSObject.Properties['plain'] -and $row.plain) { [System.IO.File]::WriteAllText((Join-Path $archiveDir 'Task963-same.prompt.md'), "# Task 963: earlier`n", $utf8) }
        [System.IO.File]::WriteAllText((Join-Path $currentDir 'Task963-same.prompt.md'), "# Task 963: same`n", $utf8)
        # An unrelated card's round linked out of the hub is not this card's to name.
        $other = & $makeTarget '{base}/out/other.prompt.md' $archiveDir "# Task 964`n"
        $why = New-Link -Link (Join-Path $archiveDir 'Task964-other.prompt.md') -Target $other.Target
        $ran = & $invoke 'tkArchive 963'
        Assert-Equal "Archive: $($row.case): exit 0" '0' $ran.Exit $ran.All
        Assert-True "  the card is archived as $($row.archived), and nothing throws" ((Test-Path -LiteralPath (Join-Path $archiveDir ([string]$row.archived))) -and -not $ran.All.Contains('already exists') -and -not $ran.All.Contains('Exception')) $ran.All
        Assert-True '  the link is left as it was' ($null -ne (Get-Item -LiteralPath $linkPath -Force -ErrorAction SilentlyContinue)) $ran.All
        if (-not $why) { Assert-True "  and says nothing of an unrelated card's link" (-not $ran.All.Contains('Task964-other')) $ran.All }
        if (-not ($row.PSObject.Properties['broken'] -and $row.broken)) { Assert-True '  and what it points at is unchanged' ([System.IO.File]::ReadAllText($linked.At) -ceq "# Task 963: held`n") $ran.All }
    }
    & $resetCurrent
    & $resetArchive

    # A sibling folder whose name holds a backslash is beside the hub, not in
    # it: Move handed a card's path there, through -AllowPath, touches nothing.
    if ($env:OS -eq 'Windows_NT') {
        Write-Skip 'Move with a path in a sibling folder whose name holds a backslash' 'a name on Windows cannot hold a backslash'
    }
    else {
        $evilCard = $hubDir + '\evil' + $currentDir.Substring($hubDir.Length) + '/Task906-beside.prompt.md'
        [void][System.IO.Directory]::CreateDirectory([System.IO.Path]::GetDirectoryName($evilCard))
        [System.IO.File]::WriteAllText($evilCard, "# Task 906`n", $utf8)
        $quoted = $evilCard -replace "'", "''"
        $ran = & $invoke "tkMove '$quoted' -To InProgress"
        Assert-True "Move with a path in a sibling folder whose name holds a backslash: refuses (exit $($ran.Exit))" ($ran.Exit -ne '0') $ran.All
        Assert-True '  and the card beside the hub is untouched' ([System.IO.File]::ReadAllText($evilCard) -ceq "# Task 906`n") $ran.All
    }

    # A hub root typed in another letter case, on a disk that ignores case:
    # Status lists a card that is a relative link and one that is an absolute
    # link written in the real case, both inside the hub, and not one that
    # leads out of it; Move finds the absolute one by id and writes through it.
    $hubUpper = Join-Path $base 'VHUB'
    if (-not [System.IO.Directory]::Exists($hubUpper)) {
        Write-Skip 'Status and Move with promptsRoot typed in another letter case' 'this disk respects letter case'
    }
    else {
        $item = Get-Item -LiteralPath $currentDir -Force -ErrorAction SilentlyContinue
        if ($item) {
            if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) { $item.Delete() }
            else { Remove-Item -LiteralPath $currentDir -Recurse -Force }
        }
        New-Item -ItemType Directory -Path $currentDir -Force | Out-Null
        $relTarget = Join-Path $elsewhere 'Task903-relative.prompt.md'
        $absTarget = Join-Path $elsewhere 'Task904-absolute.prompt.md'
        $outTarget = Join-Path $outFolder 'Task905-out.prompt.md'
        foreach ($t in @($relTarget, $absTarget, $outTarget)) { [System.IO.File]::WriteAllText($t, "# $(Split-Path $t -Leaf)`n", $utf8) }
        $why = New-Link -Link (Join-Path $currentDir 'Task903-relative.prompt.md') -Target '../../elsewhere/Task903-relative.prompt.md'
        if (-not $why) { $why = New-Link -Link (Join-Path $currentDir 'Task904-absolute.prompt.md') -Target $absTarget }
        if (-not $why) { $why = New-Link -Link (Join-Path $currentDir 'Task905-out.prompt.md') -Target $outTarget }
        if ($why) { Write-Skip 'Status and Move with promptsRoot typed in another letter case' "a link could not be made: $why" }
        else {
            [System.IO.File]::WriteAllText((Join-Path $pkgDir 'config.local.json'),
                "{ `"promptsRoot`": `"$($hubUpper -replace '\\', '/')`", `"activeSpace`": `"github-demo`", `"quietStart`": true, `"features`": { `"solitaireAgile`": true } }", $utf8)
            $ran = & $invoke 'tkStatus'
            $files = @([regex]::Matches($ran.All, '(?m)^\s*File:\s+(.+)$') | ForEach-Object { Split-Path $_.Groups[1].Value.Trim() -Leaf })
            Assert-Equal 'Status, promptsRoot typed in another letter case: a relative and an absolute link inside are listed, the one out is not' 'Task903-relative.prompt.md,Task904-absolute.prompt.md' (($files | Sort-Object) -join ',') $ran.All
            Assert-True '  names the link that leads out of the hub' (Test-Printed $ran.All "$(Join-Path $currentDir 'Task905-out.prompt.md') is a link that leads out of the hub; not followed.") $ran.All
            $ran = & $invoke 'tkMove 904 -To InProgress'
            Assert-Equal 'Move 904, promptsRoot typed in another letter case: exit 0' '0' $ran.Exit $ran.All
            Assert-True '  writes through the absolute link to the card inside the hub' ([System.IO.File]::ReadAllText($absTarget).Contains('**Started:**')) $ran.All
        }
    }
    Write-Host "-- No row reached a tracker --" -ForegroundColor Cyan
    $reached = @(Get-P20TrackerStubCalls $script:trackerStubs)
    Assert-True 'no child of this suite called az or gh past its own stubs' ($reached.Count -eq 0) ($reached -join ' | ')
}
catch {
    $script:failed++
    Write-Host "  FAIL  the suite threw: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "        $($_.ScriptStackTrace)" -ForegroundColor DarkGray
}
finally {
    Remove-P20TrackerStubs $script:trackerStubs
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""
$total = $script:passed + $script:failed
if ($script:skipped -gt 0) { Write-Host "  Skipped: $($script:skipped), each named above" -ForegroundColor Yellow }
Write-Host "  Results: $($script:passed)/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
if ($script:failed -gt 0) { exit 1 }
exit 0
