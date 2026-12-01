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

try {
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

    $invoke = {
        param([string]$Snippet)
        $pkg = $pkgDir -replace "'", "''"
        $text = @"
`$env:PSModulePath = '$pkg'
Remove-Item Env:PROMPTS_ROOT, Env:P20_ACTIVE_SPACE, Env:P20_FEATURES -ErrorAction SilentlyContinue
Get-ChildItem Env: | Where-Object { `$_.Name -like 'TEAMS_WEBHOOK_*' } | ForEach-Object { Remove-Item "Env:\`$(`$_.Name)" -ErrorAction SilentlyContinue }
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
    [System.IO.File]::WriteAllText((Join-Path $outFolder 'card.prompt.md'), "# Out of the hub`n", $utf8)
    foreach ($row in $table.verbs.status) {
        $target = ([string]$row.current).Replace('{base}/out/folder', $outFolder)
        $why = & $replaceCurrent $target
        if ($why) { Write-Skip "Status: $($row.case)" "a link could not be made: $why"; continue }
        $ran = & $invoke 'tkStatus'
        $files = @([regex]::Matches($ran.All, '(?m)^\s*File:\s+(.+)$') | ForEach-Object { Split-Path $_.Groups[1].Value.Trim() -Leaf })
        Assert-Equal "Status: $($row.case): the cards the board serves" (@($row.cards) -join ',') (($files | Sort-Object) -join ',') $ran.All
        $named = Test-Printed $ran.All "$currentDir is a link that leads out of the hub; not followed."
        Assert-Equal "  says so by name exactly when the folder leads out" ([string](@($row.cards).Count -eq 0)) ([string]$named) $ran.All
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
}
catch {
    $script:failed++
    Write-Host "  FAIL  the suite threw: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "        $($_.ScriptStackTrace)" -ForegroundColor DarkGray
}
finally {
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""
$total = $script:passed + $script:failed
if ($script:skipped -gt 0) { Write-Host "  Skipped: $($script:skipped), each named above" -ForegroundColor Yellow }
Write-Host "  Results: $($script:passed)/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
if ($script:failed -gt 0) { exit 1 }
exit 0
