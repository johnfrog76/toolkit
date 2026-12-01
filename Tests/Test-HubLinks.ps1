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
                    Get-P20HubLinkState, a folder row through Get-P20HubFiles.
                    Plus the CLI's own: a hub root typed in another letter case
                    on a disk that ignores case still holds an absolute link to
                    a file inside it.
    2. The verbs    typed in a fresh shell over a scratch copy of the package
                    and of samples/hub (AGENTS.md: a suite that runs a script
                    directly does not test the verb): Status for a Space whose
                    current/ is a link, inside the hub and out of it -- the
                    table's verbs.status rows, which the agent's board answers
                    too; OrgChart for a linked org.json -- verbs.orgChart, which
                    the Org route answers too; Archive refusing an archive/
                    linked out of the hub, exit 2, moving nothing; and Move
                    refusing a card whose current/ is linked out.

    Every link case skips BY NAME on a host that cannot make a symbolic link.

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
        $why = ''
        foreach ($pair in @($row.links)) {
            $why = New-Link -Link (Join-Path $base $pair[0]) -Target ($pair[1].Replace('{base}', $base))
            if ($why) { break }
        }
        if ($why) { Write-Skip $row.case "this host cannot create a symbolic link ($why)"; continue }
        $rootPath = Join-Path $base $row.root
        $path = Join-Path $base $row.path
        if ($row.kind -eq 'file') {
            $followed = ((Get-P20HubLinkState -Path $path -Root $rootPath) -eq 'ok')
        }
        else {
            $names = @((Get-P20HubFiles -Folder $path -Root $rootPath -Quiet).Files | ForEach-Object { $_.Name })
            $followed = ($names -contains 'card.prompt.md')
        }
        Assert-Equal "$($row.case): followed is $($row.followed)" ([string][bool]$row.followed) ([string]$followed)
    }

    # The CLI's own: the hub root typed in another letter case.
    New-Layout $base
    $why = New-Link -Link (Join-Path $base 'hub/space/current/abs.md') -Target (Join-Path $base 'hub/note.md')
    $upper = Join-Path $base 'HUB'
    if ($why) { Write-Skip 'a hub root typed in another letter case' "this host cannot create a symbolic link ($why)" }
    elseif (-not (Test-Path -LiteralPath $upper)) { Write-Skip 'a hub root typed in another letter case' 'this disk respects letter case, so HUB is another folder' }
    else {
        Assert-Equal 'a hub root typed in another letter case: an absolute link to a file inside is followed' 'ok' `
            (Get-P20HubLinkState -Path (Join-Path $upper 'space/current/abs.md') -Root $upper)
        Assert-Equal '  and a link out of it is still not' 'outside' `
            (& { $null = New-Link -Link (Join-Path $base 'hub/space/current/out.md') -Target (Join-Path $base 'out/note.md'); Get-P20HubLinkState -Path (Join-Path $upper 'space/current/out.md') -Root $upper })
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
        if ($why) { Write-Skip "Status: $($row.case)" "this host cannot create a symbolic link ($why)"; continue }
        $ran = & $invoke 'tkStatus'
        $files = @([regex]::Matches($ran.All, '(?m)^\s*File:\s+(.+)$') | ForEach-Object { Split-Path $_.Groups[1].Value.Trim() -Leaf })
        Assert-Equal "Status: $($row.case): the cards the board serves" (@($row.cards) -join ',') (($files | Sort-Object) -join ',') $ran.All
        $named = $ran.All.Contains('is a link that leads out of the hub; not followed.')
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
    if ($why) { Write-Skip 'Archive into an archive/ linked out of the hub' "this host cannot create a symbolic link ($why)" }
    else {
        [System.IO.File]::WriteAllText((Join-Path $elsewhere $card), "# Task 901`n", $utf8)
        $ran = & $invoke 'tkArchive 901'
        Assert-Equal 'Archive into an archive/ linked out of the hub: exit 2' '2' $ran.Exit $ran.All
        Assert-True '  names the folder and says it is not followed' ($ran.All.Contains("$archiveDir is a link that leads out of the hub; not followed.")) $ran.All
        Assert-True '  the card stays where it was' (Test-Path -LiteralPath (Join-Path $elsewhere $card))
        Assert-True '  and nothing arrives out of the hub' (@(Get-ChildItem -LiteralPath (Join-Path $outDir 'archive') -Force).Count -eq 0)
    }

    # Archive and Move: a card whose current/ is linked out of the hub is not found.
    $why = & $replaceCurrent $outFolder
    if ($why) { Write-Skip 'Archive and Move with current/ linked out of the hub' "this host cannot create a symbolic link ($why)" }
    else {
        [System.IO.File]::WriteAllText((Join-Path $outFolder 'Task902-out.prompt.md'), "# Task 902`n", $utf8)
        foreach ($verb in @('tkArchive 902', 'tkMove 902 -To InProgress')) {
            $before = [System.IO.File]::ReadAllText((Join-Path $outFolder 'Task902-out.prompt.md'))
            $ran = & $invoke $verb
            Assert-Equal "$verb with current/ linked out of the hub: exit 2" '2' $ran.Exit $ran.All
            Assert-True '  names current/ as a link that leads out of the hub' ($ran.All.Contains('current is a link that leads out of the hub; not followed.')) $ran.All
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
        if ($why) { Write-Skip "OrgChart: $($row.case)" "this host cannot create a symbolic link ($why)"; continue }
        $ran = & $invoke 'tkOrgChart'
        Assert-Equal "OrgChart: $($row.case): found is $($row.found), as the Org route answers" ([string][bool]$row.found) ([string]($ran.Exit -eq '0' -and $ran.All.Contains('Org chart:'))) $ran.All
        if (-not $row.found) {
            Assert-Equal '  exit 2' '2' $ran.Exit $ran.All
            Assert-True '  names org.json as a link that leads out of the hub' ($ran.All.Contains("$orgPath is a link that leads out of the hub; not followed.")) $ran.All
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
