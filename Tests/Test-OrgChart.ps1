<#
.SYNOPSIS
    OrgChart -- the org's tree from the hub's org file, typed (Team Agile).
.DESCRIPTION
    Holds the contract in docs/hub/org.md in four layers.

    1. The reader     Scripts/Read-OrgChart.ps1 over the shared table
                      Tests/fixtures/org/table.json -- the agent's reader reads
                      the same file. One row per input the file's rules
                      distinguish: a valid tree shaped like ours, a second
                      tree chosen by activeTree and by -Tree, the unknown keys
                      said and the notes not, a renamed agentic folder, the
                      whole shape (a title over an older name, a seat's
                      roleTitle, session and merge, the retired keys read and
                      not drawn, each new field by its type), and
                      every way the file can be wrong -- unreadable, no trees,
                      an entry with no id, no or unknown activeTree, a repeated
                      id (trees, positions, seats), a reportsTo that names
                      nothing, a loop, no root or several, a prompt found in
                      each of the three folders a role is looked up in (the
                      hub's roles, the hub's agentic folder, the toolkit's
                      roles) and the hub's winning over the toolkit's, a prompt
                      in none of them, an unknown -Tree. Each ok
                      case says the response it returns (compared as JSON) and
                      the lines the CLI prints; each failure says its kind and
                      its sentence.
    2. The verb       OrgChart typed in a fresh shell over a scratch copy of
                      the package and of samples/hub (AGENTS.md: a suite that
                      runs a script directly does not test the verb). Off means
                      absent: with Team Agile off there is no verb. On: -Help,
                      the command table, the autoload manifest not naming it
                      (a module verb); the text and -AsJson byte-for-byte
                      against the table, -Tree, the unknown-key warnings; every
                      refusal -- no hub, no file, an invalid file, an unknown
                      tree -- exits 2 with the sentence and writes nothing;
                      and nothing in the hub changes on any run.
    3. The surfaces   the Org chart row: off where Team Agile is off, not
                      configured with no file, on with the tree's name and its
                      seats, and off with the sentence when the file is there
                      and invalid; and the sample hub's own org.json is valid.
    4. The schema     Config/org.schema.json with Test-Json -Schema: the sample
                      hub's org.json as a file, each preset as one tree, what it
                      refuses and what it lets through. PowerShell 7 only:
                      Windows PowerShell 5.1 has no Test-Json, so there it is a
                      named SKIP, and Tests/test_org.py validates the same files.

    5. Staff          the one writer, typed: -Preset and -Activate, then -Seat --
                      one seat of the tree in use or of a draft, the role on
                      the position, the owner a person, an empty value taking
                      a key away, -IfMatch with the file's own hash and with a
                      stale one, and every refusal, each writing nothing.

    Run:  pwsh -File Tests/Test-OrgChart.ps1
    Or:   {cliPrefix}TestToolkit -OrgChart
#>
param([switch]$Help)

if ($Help) { Get-Help $MyInvocation.MyCommand.Path -Detailed; return }

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Get-TestHost.ps1')
$pkgRoot = Split-Path $PSScriptRoot -Parent
$fixtures = Join-Path $PSScriptRoot 'fixtures/org'
$script:passed = 0
$script:failed = 0

function Assert-True($label, $cond, $detail = '') {
    if ($cond) { $script:passed++; Write-Host "  PASS  $label" -ForegroundColor Green }
    else { $script:failed++; Write-Host "  FAIL  $label$(if ($detail) { " -- $($detail.ToString().Trim())" })" -ForegroundColor Red }
}
function Assert-Equal($label, $expected, $actual, $detail = '') {
    if ("$expected" -ceq "$actual") { $script:passed++; Write-Host "  PASS  $label" -ForegroundColor Green }
    else { $script:failed++; Write-Host "  FAIL  $label -- expected '$expected', got '$actual'$(if ($detail) { "`n        $($detail.ToString().Trim())" })" -ForegroundColor Red }
}

$utf8 = New-Object System.Text.UTF8Encoding($false)
$root = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-orgchart-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$pkgDir = Join-Path $root 'pkg'
$hubDir = Join-Path $root 'hub'
$logDir = Join-Path $root 'log'
$casesDir = Join-Path $root 'cases'

function Read-Fixture([string]$Relative) {
    # A fixture's text, LF: a checkout that turned a file CRLF must not fail on its endings.
    return [System.IO.File]::ReadAllText((Join-Path $fixtures $Relative)).Replace("`r`n", "`n")
}
function Test-Prop($Object, [string]$Name) { return [bool]$Object.PSObject.Properties[$Name] }
function ConvertTo-Plain($Value) {
    # Whatever the reader built, as the plain objects ConvertFrom-Json makes of the same text.
    return (($Value | ConvertTo-Json -Depth 20) | ConvertFrom-Json)
}
function Compare-Json($Expected, $Actual, [string]$At = '$') {
    # '' when equal, else the first difference. Key order does not matter, array order does.
    if ($null -eq $Expected -or $null -eq $Actual) {
        if ($null -eq $Expected -and $null -eq $Actual) { return '' }
        return "$At`: expected '$Expected', got '$Actual'"
    }
    if ($Expected -is [System.Management.Automation.PSCustomObject]) {
        if ($Actual -isnot [System.Management.Automation.PSCustomObject]) { return "$At`: expected an object" }
        $want = @($Expected.PSObject.Properties.Name | Sort-Object)
        $have = @($Actual.PSObject.Properties.Name | Sort-Object)
        if (($want -join ',') -cne ($have -join ',')) { return "$At`: keys differ -- expected [$($want -join ',')], got [$($have -join ',')]" }
        foreach ($name in $want) {
            $diff = Compare-Json $Expected.$name $Actual.$name "$At.$name"
            if ($diff) { return $diff }
        }
        return ''
    }
    if ($Expected -is [System.Array]) {
        if ($Actual -isnot [System.Array]) { return "$At`: expected an array" }
        if ($Expected.Count -ne $Actual.Count) { return "$At`: expected $($Expected.Count) items, got $($Actual.Count)" }
        for ($i = 0; $i -lt $Expected.Count; $i++) {
            $diff = Compare-Json $Expected[$i] $Actual[$i] "$At[$i]"
            if ($diff) { return $diff }
        }
        return ''
    }
    if ($Expected.GetType() -ne $Actual.GetType() -or "$Expected" -cne "$Actual") { return "$At`: expected '$Expected', got '$Actual'" }
    return ''
}
function New-CaseHub($Case, $Table) {
    # The scratch hub a table row describes (the table's own header says how).
    $hub = Join-Path $casesDir $Case.name
    New-Item -ItemType Directory -Path $hub -Force | Out-Null
    if (Test-Prop $Case 'hubJson') { [System.IO.File]::WriteAllText((Join-Path $hub 'hub.json'), ($Case.hubJson | ConvertTo-Json -Depth 20), $utf8) }
    if (Test-Prop $Case 'org') { [System.IO.File]::WriteAllText((Join-Path $hub 'org.json'), ($Case.org | ConvertTo-Json -Depth 20), $utf8) }
    if (Test-Prop $Case 'orgText') { [System.IO.File]::WriteAllText((Join-Path $hub 'org.json'), [string]$Case.orgText, $utf8) }
    if (Test-Prop $Case 'orgFile') { [System.IO.File]::WriteAllText((Join-Path $hub 'org.json'), (Read-Fixture $Case.orgFile), $utf8) }
    $folder = 'agentic'
    if (Test-Prop $Case 'promptsFolder') { $folder = [string]$Case.promptsFolder }
    New-Item -ItemType Directory -Path (Join-Path $hub $folder) -Force | Out-Null
    $names = @($Table.prompts)
    if (Test-Prop $Case 'prompts') { $names = @($Case.prompts) }
    foreach ($name in $names) { [System.IO.File]::WriteAllText((Join-Path $hub "$folder/$name"), '', $utf8) }
    if (Test-Prop $Case 'promptFolders') {
        foreach ($name in @($Case.promptFolders)) { New-Item -ItemType Directory -Path (Join-Path $hub "$folder/$name") -Force | Out-Null }
    }
    $roles = [string](Get-P20Consts).org.rolesFolder
    if (Test-Prop $Case 'hubOrgPrompts') {
        New-Item -ItemType Directory -Path (Join-Path $hub "$folder/$roles") -Force | Out-Null
        foreach ($name in @($Case.hubOrgPrompts)) { [System.IO.File]::WriteAllText((Join-Path $hub "$folder/$roles/$name"), '', $utf8) }
    }
    return $hub
}
function New-CasePackage($Case) {
    # The scratch package a table row reads against: exactly its shippedPrompts in
    # agentic/<roles>/ and its shippedFlatPrompts in agentic/, so the real shipped
    # roles never decide a row.
    $pkg = Join-Path $casesDir "$($Case.name).pkg"
    $roles = [string](Get-P20Consts).org.rolesFolder
    New-Item -ItemType Directory -Path (Join-Path $pkg "agentic/$roles") -Force | Out-Null
    if (Test-Prop $Case 'shippedPrompts') {
        foreach ($name in @($Case.shippedPrompts)) { [System.IO.File]::WriteAllText((Join-Path $pkg "agentic/$roles/$name"), '', $utf8) }
    }
    if (Test-Prop $Case 'shippedFlatPrompts') {
        foreach ($name in @($Case.shippedFlatPrompts)) { [System.IO.File]::WriteAllText((Join-Path $pkg "agentic/$name"), '', $utf8) }
    }
    return $pkg
}
function Get-Snapshot([string]$Dir) {
    return ((@(Get-ChildItem -LiteralPath $Dir -Recurse -Force | Sort-Object FullName | ForEach-Object {
                    if ($_.PSIsContainer) { "$($_.FullName)|dir" } else { "$($_.FullName)|$([System.IO.File]::ReadAllText($_.FullName))" }
                })) -join "`n")
}
function Write-Config([bool]$TeamAgile) {
    # The machine's config: the scratch hub, the GitHub demo Space (answered agents in
    # the scratch hub.json), the module's switch.
    $features = '{}'
    if ($TeamAgile) { $features = '{ "solitaireAgile": true }' }
    [System.IO.File]::WriteAllText((Join-Path $pkgDir 'config.local.json'),
        "{ `"promptsRoot`": `"$($hubDir -replace '\\', '/')`", `"activeSpace`": `"github-demo`", `"quietStart`": true, `"features`": $features }", $utf8)
}
function Invoke-OrgChart {
    # -Direct skips the module: for the one refusal the verb cannot be typed for
    # (with no hub there is no Space answered agents, so Team Agile is off and
    # the verb is absent), the script itself is run in a shell of its own.
    param([string]$Snippet, [switch]$Direct)
    $importLine = "Import-Module '$($pkgDir -replace "'", "''")/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null"
    if ($Direct) { $importLine = '' }
    $pkg = $pkgDir -replace "'", "''"; $log = $logDir -replace "'", "''"
    $text = @"
`$env:PSModulePath = '$pkg'
`$env:PROMPTS_ROOT = ''
`$env:P20_USAGE_LOG_DIR = '$log'
Remove-Item Env:P20_ACTIVE_SPACE -ErrorAction SilentlyContinue
Get-ChildItem Env: | Where-Object { `$_.Name -like 'TEAMS_WEBHOOK_*' } | ForEach-Object { Remove-Item "Env:\`$(`$_.Name)" -ErrorAction SilentlyContinue }
$importLine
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
function Get-Section([string]$All, [string]$Name) {
    $m = [regex]::Match($All, "(?s)BEGIN:$([regex]::Escape($Name))\r?\n(.*?)END:$([regex]::Escape($Name))")
    return $m.Groups[1].Value.TrimEnd("`r", "`n")
}

Write-Host ""
Write-Host "  OrgChart -- the org's tree, from the hub's org file" -ForegroundColor Cyan
Write-Host "  ---------------------------------------------------" -ForegroundColor DarkGray
Write-Host ""

try {
    New-Item -ItemType Directory -Path $pkgDir, $logDir, $casesDir -Force | Out-Null
    foreach ($file in @('utilities.psm1', 'config.default.json', 'consts.json')) { Copy-Item (Join-Path $pkgRoot $file) $pkgDir -Force }
    foreach ($folder in @('Scripts', 'Config', 'Prompt20Toolkit', 'templates', 'agentic')) { Copy-Item (Join-Path $pkgRoot $folder) $pkgDir -Recurse -Force }
    # The org presets Staff -Preset copies from (consts.json org.presetsFolder).
    . (Join-Path $pkgRoot 'Scripts/Get-Consts.ps1')
    $presetsRel = [string](Get-P20Consts).org.presetsFolder
    New-Item -ItemType Directory -Path (Split-Path (Join-Path $pkgDir $presetsRel) -Parent) -Force | Out-Null
    Copy-Item (Join-Path $pkgRoot $presetsRel) (Join-Path $pkgDir $presetsRel) -Recurse -Force
    Copy-Item (Join-Path $pkgRoot 'samples/hub') $hubDir -Recurse -Force
    # The GitHub demo Space answered "with agents": Team Agile is on where the answer and the switch agree.
    $hubJsonPath = Join-Path $hubDir 'hub.json'
    $hubJson = [System.IO.File]::ReadAllText($hubJsonPath) | ConvertFrom-Json
    foreach ($space in @($hubJson.spaces)) {
        if ($space.slug -eq 'github-demo') {
            if (Test-Prop $space 'howIWork') { $space.howIWork = 'agents' } else { $space | Add-Member -NotePropertyName howIWork -NotePropertyValue 'agents' }
        }
    }
    [System.IO.File]::WriteAllText($hubJsonPath, ($hubJson | ConvertTo-Json -Depth 10), $utf8)
    Write-Config $true

    $table = Read-Fixture 'table.json' | ConvertFrom-Json
    . (Join-Path $pkgRoot 'Scripts/Read-OrgChart.ps1')

    # -- 1. The reader over the shared table ---------------------------------------------
    Write-Host "-- The reader, over Tests/fixtures/org/table.json ------" -ForegroundColor Cyan
    Assert-Equal 'the file name is the contract'  'org.json' (Get-P20OrgFileName)
    Assert-True 'the table has cases' (@($table.cases).Count -gt 20) "$(@($table.cases).Count) cases"
    foreach ($case in $table.cases) {
        $hub = New-CaseHub $case $table
        $casePkg = New-CasePackage $case
        $treeId = ''
        if (Test-Prop $case 'tree') { $treeId = [string]$case.tree }
        $read = Read-P20OrgChart -PromptsRoot $hub -PackageRoot $casePkg -TreeId $treeId
        $want = $case.expect
        Assert-Equal "$($case.name): status" $want.status $read.Status $read.Message
        if ($want.status -eq 'ok') {
            Assert-Equal "$($case.name): the tree in use" $want.activeTree $read.ActiveTree
            Assert-Equal "$($case.name): its seats" $want.seatCount $read.SeatCount
            Assert-Equal "$($case.name): warnings, in order" (@($want.warnings) -join "`n") (@($read.Warnings) -join "`n")
            $diff = Compare-Json (Read-Fixture $want.chart | ConvertFrom-Json) (ConvertTo-Plain $read.Chart)
            Assert-True "$($case.name): the response is the table's chart" ($diff -eq '') $diff
            Assert-Equal "$($case.name): the lines it prints" ((Read-Fixture $want.text).TrimEnd("`n")) ((Format-P20OrgChartLines -Chart $read.Chart) -join "`n")
        }
        else {
            Assert-Equal "$($case.name): kind" $want.kind $read.Kind
            if (Test-Prop $want 'messageStartsWith') {
                Assert-True "$($case.name): sentence" ($read.Message.StartsWith([string]$want.messageStartsWith)) $read.Message
            }
            else {
                Assert-Equal "$($case.name): sentence" $want.message $read.Message
            }
        }
    }
    # An org's state, derived, over the shared table Tests/fixtures/org/state.json.
    $stateTable = Read-Fixture 'state.json' | ConvertFrom-Json
    Assert-True 'the state table has cases' (@($stateTable.cases).Count -ge 5)
    foreach ($case in $stateTable.cases) {
        $stateHub = Join-Path $casesDir "state-$($case.name)"
        New-Item -ItemType Directory -Path $stateHub -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $stateHub 'org.json'), ($case.org | ConvertTo-Json -Depth 20), $utf8)
        $stateRead = Read-P20OrgChart -PromptsRoot $stateHub -PackageRoot (New-CasePackage $case)
        $want = (@($case.expect.states.PSObject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" })) -join ','
        $got = (@($stateRead.Trees | ForEach-Object { "$($_.id)=$($_.state)" })) -join ','
        Assert-Equal "state: $($case.name)" $want $got $stateRead.Message
        Assert-Equal "  active is the one pointer" (@($case.expect.states.PSObject.Properties | Where-Object { $_.Value -eq 'active' } | ForEach-Object { $_.Name }) -join ',') (@($stateRead.Trees | Where-Object { $_.active } | ForEach-Object { $_.id }) -join ',')
    }
    Assert-Equal 'activatedAt is a key the tool reads: no warning' 0 @((Read-P20OrgChart -PromptsRoot (Join-Path $casesDir 'state-active-and-a-draft')).Warnings).Count

    # No hub root at all, and a root that is not there, are a missing file, not a throw.
    Assert-Equal 'no hub root: missing' 'missing' (Read-P20OrgChart -PromptsRoot '').Status
    Assert-Equal 'a hub root that is not there: missing' 'missing' (Read-P20OrgChart -PromptsRoot (Join-Path $root 'nowhere')).Status
    # The file's bytes: a BOM is read through, and the reader writes nothing.
    $bomHub = Join-Path $casesDir 'bom'
    New-Item -ItemType Directory -Path $bomHub -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $bomHub 'org.json'), '{"trees":[{"id":"a","name":"Caf' + [char]0x00E9 + '","positions":[{"id":"x"}]}]}', (New-Object System.Text.UTF8Encoding($true)))
    $bom = Read-P20OrgChart -PromptsRoot $bomHub
    Assert-Equal 'a file with a BOM reads, and a non-ASCII name comes through as the title' ('Caf' + [char]0x00E9) $bom.Chart.tree.title
    $dot = [string][char]0x00B7
    Assert-True 'the plate is the position, a middle dot, then who sits there' ((Format-P20OrgChartLines -Chart $bom.Chart)[0] -ceq "x $dot no seats")

    # The count the text ends with (docs/hub/org.md, "Positions, seats, and the three shapes"):
    # every seat of every position is a seat -- an office's, the owner's -- and a pool has none;
    # a seat is staffed when it names a model or a person, the state the Org tab draws.
    $countRows = @(
        @{ Name = 'an office of two seats, one staffed by a model'; Positions = '{"id":"r","seats":[{"id":"o","person":"Sam"}]},{"id":"t","reportsTo":"r","seats":[{"id":"a","model":"opus"},{"id":"b"}]}'; Want = 'staffed: 2 of 3' }
        @{ Name = 'a person''s seat is staffed'; Positions = '{"id":"r","seats":[{"id":"o","person":"Sam"}]},{"id":"p","reportsTo":"r","seats":[{"id":"p","person":"Kim"}]}'; Want = 'staffed: 2 of 2' }
        @{ Name = 'a pool is no seat'; Positions = '{"id":"r","seats":[{"id":"o","person":"Sam"}]},{"id":"b","reportsTo":"r","defaultModel":"sonnet","seats":[]},{"id":"n","reportsTo":"r"}'; Want = 'staffed: 1 of 1' }
        @{ Name = 'a seat with a session and nothing else is vacant'; Positions = '{"id":"r","seats":[{"id":"o","person":"Sam"}]},{"id":"p","reportsTo":"r","seats":[{"id":"p","session":"desk-one"}]}'; Want = 'staffed: 1 of 2' }
        @{ Name = 'a tree of pools has no seat'; Positions = '{"id":"r"},{"id":"b","reportsTo":"r","defaultModel":"sonnet"}'; Want = 'staffed: 0 of 0' }
    )
    $countHub = Join-Path $casesDir 'count'
    New-Item -ItemType Directory -Path $countHub -Force | Out-Null
    foreach ($row in $countRows) {
        $countRead = Read-P20OrgText -Text ('{"trees":[{"id":"t","positions":[' + $row.Positions + ']}]}') -PromptsRoot $countHub -PackageRoot $pkgRoot
        # None of these trees has a seat that merges, so the text ends with that warning after the count.
        $countLines = @(foreach ($line in (Format-P20OrgChartLines -Chart $countRead.Chart)) { if (-not $line.StartsWith('Warning: ')) { $line } })
        Assert-Equal "the count: $($row.Name)" $row.Want $countLines[$countLines.Count - 1] $countRead.Message
        Assert-Equal '  after one empty line' '' $countLines[$countLines.Count - 2]
        $staffedSeats = @($countRead.Chart.tree.positions | ForEach-Object { @($_.seats) } | Where-Object { $_.state -eq 'staffed' }).Count
        Assert-Equal '  the same count as the seats the response calls staffed' $row.Want "staffed: $staffedSeats of $($countRead.SeatCount)"
    }
    $vacantLine = (Format-P20OrgChartLines -Chart (Read-P20OrgText -Text '{"trees":[{"id":"t","positions":[{"id":"r","title":"Owner","seats":[{"id":"o","person":"Sam"}]},{"id":"p","title":"PM","reportsTo":"r","seats":[{"id":"p","session":"desk-one"}]}]}]}' -PromptsRoot $countHub -PackageRoot $pkgRoot).Chart)[1]
    Assert-Equal 'a vacant seat that names a session says vacant, then its session' "  PM $dot vacant (desk-one)" $vacantLine

    # The seat address (Staff -Seat): <position>.<seat>, every dot tried, the first split that
    # names a real seat taken -- as before; else the whole address as a position's id, which
    # stands for its seat where it has exactly one. An id may hold a dot or start with a dash.
    $addressTree = '[{"id":"owner","seats":[{"id":"owner"}]},{"id":"vp-product","reportsTo":"owner","seats":[{"id":"vp-product"}]},' +
        '{"id":"lead","reportsTo":"owner","seats":[{"id":"alpha"},{"id":"beta"}]},{"id":"builder","reportsTo":"lead","seats":[]},' +
        '{"id":"x","reportsTo":"owner","seats":[{"id":"y"}]},{"id":"x.y","reportsTo":"owner","seats":[{"id":"z"}]},' +
        '{"id":"a.b","reportsTo":"owner","seats":[{"id":"only"}]},{"id":"-p","reportsTo":"owner","seats":[{"id":"s"}]}]' | ConvertFrom-Json
    $addressRows = @(
        @{ Address = 'vp-product.vp-product'; Want = 'ok vp-product.vp-product' }
        @{ Address = 'vp-product'; Want = 'ok vp-product.vp-product' }
        @{ Address = 'owner'; Want = 'ok owner.owner' }
        @{ Address = 'lead.beta'; Want = 'ok lead.beta' }
        @{ Address = 'lead'; Want = 'several-seats lead.alpha, lead.beta' }
        @{ Address = 'builder'; Want = 'pool' }
        @{ Address = 'builder.builder'; Want = 'unknown' }
        @{ Address = 'x.y'; Want = 'ok x.y' }
        @{ Address = 'x.y.z'; Want = 'ok x.y.z' }
        @{ Address = 'a.b'; Want = 'ok a.b.only' }
        @{ Address = 'a.b.only'; Want = 'ok a.b.only' }
        @{ Address = 'a'; Want = 'unknown' }
        @{ Address = 'lead.'; Want = 'unknown' }
        @{ Address = '.alpha'; Want = 'unknown' }
        @{ Address = '-p.s'; Want = 'ok -p.s' }
        @{ Address = '-p'; Want = 'ok -p.s' }
        @{ Address = '-WhatIf'; Want = 'unknown' }
        @{ Address = 'nope'; Want = 'unknown' }
        @{ Address = 'Lead'; Want = 'unknown' }
    )
    foreach ($row in $addressRows) {
        $found = Resolve-P20OrgSeatAddress -Positions $addressTree -Address $row.Address
        $got = $found.Kind
        if ($found.Kind -eq 'ok') { $got = "ok $(Get-P20OrgText (Get-P20OrgField $found.Position 'id')).$(Get-P20OrgText (Get-P20OrgField $found.Seat 'id'))" }
        if ($found.Kind -eq 'several-seats') { $got = "several-seats $(@($found.Seats) -join ', ')" }
        Assert-Equal "the seat address '$($row.Address)'" $row.Want $got
    }

    # -- 2. The verb, typed ----------------------------------------------------------------
    Write-Host ""
    Write-Host "-- The verb, typed in a fresh shell --------------------" -ForegroundColor Cyan
    Remove-Item -LiteralPath (Join-Path $hubDir 'org.json') -ErrorAction SilentlyContinue
    $orgPath = Join-Path $hubDir 'org.json'
    $hubBefore = Get-Snapshot $hubDir

    Write-Config $false
    $off = Invoke-OrgChart "if (Get-Command tkOrgChart -ErrorAction SilentlyContinue) { 'VERB=present' } else { 'VERB=absent' }; 'MAP=' + ((Get-P20CommandMap) -match 'OrgChart')"
    Assert-True 'Team Agile off: there is no OrgChart verb' ($off.All -match 'VERB=absent') $off.All
    Assert-True 'and none in the bridge''s command table' ($off.All -match 'MAP=False') $off.All
    Write-Config $true

    $reg = Invoke-OrgChart "'MAP=' + (Get-P20CommandMap); tkOrgChart -Help"
    Assert-True 'OrgChart is in the command table the bridge reads' ($reg.All -match '"OrgChart":\s*"Get-P20OrgChart"') $reg.All
    Assert-True '-Help prints the usage from config' ($reg.All.Contains('tkOrgChart [-Tree <id>] [-AsJson] [-Help]')) $reg.All
    $manifest = [System.IO.File]::ReadAllText((Join-Path $pkgRoot 'Prompt20Toolkit/Prompt20Toolkit.psd1'))
    Assert-True 'the autoload manifest does not name tkOrgChart (a module verb resolves after import)' ($manifest -notmatch "'tkOrgChart'")

    # The valid table row, typed: the text and the JSON the table states.
    $validCase = $table.cases | Where-Object { $_.name -eq 'valid' } | Select-Object -First 1
    [System.IO.File]::WriteAllText($orgPath, (Read-Fixture $validCase.orgFile), $utf8)
    foreach ($name in @($table.prompts)) {
        New-Item -ItemType Directory -Path (Join-Path $hubDir 'agentic') -Force | Out-Null
        [System.IO.File]::WriteAllText((Join-Path $hubDir "agentic/$name"), '', $utf8)
    }
    $hubWithFile = Get-Snapshot $hubDir
    $typed = Invoke-OrgChart "'BEGIN:text'; tkOrgChart; 'END:text'; 'BEGIN:json'; tkOrgChart -AsJson; 'END:json'; 'BEGIN:branch'; tkOrgChart -Tree branch 3>`$null; 'END:branch'; 'BEGIN:branchjson'; tkOrgChart -Tree branch -AsJson; 'END:branchjson'"
    $textOut = Get-Section $typed.All 'text'
    $wantText = "Org chart: Laptop and mini (main)`nTrees: main (active), branch (draft)`n`n" + (Read-Fixture 'text/valid.txt').TrimEnd("`n")
    Assert-Equal 'the text: a header with the title (an older file''s name), then one line per seat, byte for byte -- no machine' $wantText $textOut $typed.All
    Assert-Equal 'it exits 0' '0' $typed.Exit
    $jsonDiff = Compare-Json (Read-Fixture 'charts/valid.json' | ConvertFrom-Json) ((Get-Section $typed.All 'json') | ConvertFrom-Json)
    Assert-True '-AsJson is the table''s chart' ($jsonDiff -eq '') $jsonDiff
    $branchText = Get-Section $typed.All 'branch'
    Assert-Equal '-Tree prints the other tree and says it is not the one in use' ("Org chart: One machine (branch) -- not the tree in use (main)`nTrees: main (active), branch (draft)`n`n" + (Read-Fixture 'text/valid-tree-by-id.txt').TrimEnd("`n")) $branchText
    $branchDiff = Compare-Json (Read-Fixture 'charts/valid-tree-by-id.json' | ConvertFrom-Json) ((Get-Section $typed.All 'branchjson') | ConvertFrom-Json)
    Assert-True '-Tree -AsJson is the table''s chart for it' ($branchDiff -eq '') $branchDiff
    Assert-True 'the four runs wrote nothing to the hub: not a byte, not a file' ((Get-Snapshot $hubDir) -ceq $hubWithFile)

    # The whole shape, typed: the title in the header, a seat's roleTitle, its session and the merge.
    $shapeCase = $table.cases | Where-Object { $_.name -eq 'the-shape-complete' } | Select-Object -First 1
    [System.IO.File]::WriteAllText($orgPath, (Read-Fixture $shapeCase.orgFile), $utf8)
    $shaped = Invoke-OrgChart "'BEGIN:text'; tkOrgChart; 'END:text'"
    Assert-Equal 'the whole shape: the title in the header, then the table''s lines' ("Org chart: The Branch Office (branch-office)`n`n" + (Read-Fixture $shapeCase.expect.text).TrimEnd("`n")) (Get-Section $shaped.All 'text') $shaped.All
    Assert-True '  a seat''s roleTitle stands in for the position''s title, with its session' ($shaped.All.Contains("Alpha lead $([char]0x00B7) claude-opus-5-5 [alpha] (lead-session)")) $shaped.All
    Assert-True '  and the seat that holds the merge says so' ($shaped.All.Contains("(product-session) $([char]0x00B7) merges")) $shaped.All
    [System.IO.File]::WriteAllText($orgPath, (Read-Fixture $validCase.orgFile), $utf8)

    # Unknown keys: said as warnings, exit 0, the chart still printed.
    $keys = $table.cases | Where-Object { $_.name -eq 'unknown-keys-and-notes' } | Select-Object -First 1
    [System.IO.File]::WriteAllText($orgPath, ($keys.org | ConvertTo-Json -Depth 20), $utf8)
    $warned = Invoke-OrgChart "tkOrgChart 3>&1"
    Assert-Equal 'unknown keys: the chart is still printed, exit 0' '0' $warned.Exit
    foreach ($sentence in @($keys.expect.warnings)) {
        Assert-True "warned: $sentence" ($warned.All.Contains($sentence)) $warned.All
    }
    Assert-True 'an underscore key is a note and is not warned' (-not $warned.All.Contains('_note')) $warned.All

    # Refusals: exit 2, the sentence once, nothing written.
    Remove-Item -LiteralPath $orgPath -Force
    $refusals = @(
        @{ Name = 'no file'; Call = 'tkOrgChart'; Match = 'There is no org.json in the hub:'; Hint = 'docs/hub/org.md' }
        @{ Name = 'no file, -AsJson'; Call = 'tkOrgChart -AsJson'; Match = 'There is no org.json in the hub:'; Hint = 'samples/hub/org.json' }
    )
    foreach ($case in @('cycle', 'several-roots', 'duplicate-seat', 'unknown-active-tree')) {
        $row = $table.cases | Where-Object { $_.name -eq $case } | Select-Object -First 1
        $refusals += @{ Name = $case; Row = $row; Call = 'tkOrgChart'; Match = [string]$row.expect.message; Hint = 'docs/hub/org.md' }
    }
    $snapBefore = Get-Snapshot $hubDir
    foreach ($r in $refusals) {
        if ($r.Row) {
            [System.IO.File]::WriteAllText($orgPath, ($r.Row.org | ConvertTo-Json -Depth 20), $utf8)
            $snapBefore = Get-Snapshot $hubDir
        }
        $ran = Invoke-OrgChart $r.Call
        Assert-Equal "refused ($($r.Name)): exit 2" '2' $ran.Exit $ran.All
        Assert-True "refused ($($r.Name)): says why" ($ran.All.Contains($r.Match)) $ran.All
        Assert-True "refused ($($r.Name)): the hint points at the document" ($ran.All.Contains($r.Hint)) $ran.All
        Assert-True "refused ($($r.Name)): the sentence is said once" (([regex]::Matches($ran.All, [regex]::Escape($r.Match))).Count -eq 1) $ran.All
        Assert-True "refused ($($r.Name)): nothing written" ((Get-Snapshot $hubDir) -ceq $snapBefore)
    }
    # A prompt the valid file names that none of the three folders has. The toolkit ships a
    # team-lead role, so taking the hub's copy away would only fall through to it: the lead
    # names a role nobody ships instead.
    $validText = Read-Fixture $validCase.orgFile
    [System.IO.File]::WriteAllText($orgPath, $validText.Replace('"team-lead.prompt.md"', '"our-lead.prompt.md"'), $utf8)
    $snapBefore = Get-Snapshot $hubDir
    $noPrompt = Invoke-OrgChart 'tkOrgChart'
    Assert-Equal 'a prompt that is not in the agentic folder: exit 2' '2' $noPrompt.Exit $noPrompt.All
    Assert-True '  and names the position and the prompt' ($noPrompt.All.Contains("Position 'team-lead' in tree 'main' names the prompt 'our-lead.prompt.md', which is not a file in the hub's agentic/org/ or agentic/ folder or the toolkit's agentic/org/.")) $noPrompt.All
    Assert-True '  and writes nothing' ((Get-Snapshot $hubDir) -ceq $snapBefore)
    [System.IO.File]::WriteAllText($orgPath, $validText, $utf8)
    $unknownTree = Invoke-OrgChart 'tkOrgChart -Tree nope'
    Assert-Equal 'an unknown -Tree: exit 2' '2' $unknownTree.Exit
    Assert-True 'and says which trees there are' ($unknownTree.All.Contains("-Tree names 'nope', which is not a tree in org.json. Trees: main, branch.")) $unknownTree.All

    # No hub configured: nobody said where it is (no PROMPTS_ROOT, no promptsRoot in either file).
    [System.IO.File]::WriteAllText((Join-Path $pkgDir 'config.local.json'), '{ "quietStart": true }', $utf8)
    $noHub = Invoke-OrgChart ("& '" + (Join-Path $pkgDir 'Scripts/Get-OrgChart.ps1').Replace("'", "''") + "'") -Direct
    Assert-Equal 'no hub configured: exit 2' '2' $noHub.Exit $noHub.All
    Assert-True 'and the sentence says so' ($noHub.All.Contains('No hub is configured, so there is no org.json to read.')) $noHub.All
    Assert-True 'with the key and the file in the hint' ($noHub.All.Contains('Config -Set promptsRoot=<folder>') -and $noHub.All.Contains('docs/hub/org.md')) $noHub.All
    Write-Config $true

    # -- 3. The inventory row, and the sample -------------------------------------------------
    Write-Host ""
    Write-Host "-- The Org chart row, and the sample -------------------" -ForegroundColor Cyan
    . (Join-Path $pkgRoot 'Scripts/Get-OptionalSurfaces.ps1')
    $surfaceConfig = [pscustomobject]@{ PromptsRoot = $hubDir; ActiveSpace = 'github-demo'; Spaces = @() }
    $on = @{ solitaireAgile = $true }
    $offFeatures = @{ solitaireAgile = $false }
    function Get-Row($Features) {
        return (@(Get-P20OptionalSurfaces -Prefix 'tk' -PackageRoot $pkgRoot -Config $surfaceConfig -Features $Features) | Where-Object { $_.key -eq 'orgChart' } | Select-Object -First 1)
    }
    Remove-Item -LiteralPath $orgPath -Force
    $rowOff = Get-Row $offFeatures
    Assert-Equal 'Team Agile off: the row is off' 'off' $rowOff.state
    Assert-True '  and says it rides Team Agile' ($rowOff.note -match 'rides Team Agile, which is off in github-demo') $rowOff.note
    Assert-Equal 'Team Agile on, no file: not configured' 'not configured' (Get-Row $on).state
    Assert-True '  and says where it would go' ((Get-Row $on).note -match 'no org.json in the hub') (Get-Row $on).note
    [System.IO.File]::WriteAllText($orgPath, (Read-Fixture $validCase.orgFile), $utf8)
    $rowOn = Get-Row $on
    Assert-Equal 'a valid file: on' 'on' $rowOn.state
    Assert-Equal '  with the tree''s name, its seats and the verb' 'Laptop and mini, 7 seats; tkOrgChart prints it' $rowOn.note
    Assert-Equal 'a valid file with Team Agile off is still off' 'off' (Get-Row $offFeatures).state
    Assert-Equal 'the row carries its question' 'Who sits in which seat in my org?' $rowOn.question
    $cycleRow = $table.cases | Where-Object { $_.name -eq 'cycle' } | Select-Object -First 1
    [System.IO.File]::WriteAllText($orgPath, ($cycleRow.org | ConvertTo-Json -Depth 20), $utf8)
    $rowBad = Get-Row $on
    Assert-Equal 'a file that is there and invalid: off' 'off' $rowBad.state
    Assert-True '  with the sentence that says why' ($rowBad.note.Contains($cycleRow.expect.message)) $rowBad.note
    $oneSeat = Join-Path $casesDir 'one-seat'
    New-Item -ItemType Directory -Path $oneSeat -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $oneSeat 'org.json'), '{"trees":[{"id":"a","name":"Solo","positions":[{"id":"x","seats":[{"id":"s","person":"Sam"}]}]}]}', $utf8)
    $surfaceConfig.PromptsRoot = $oneSeat
    Assert-Equal 'one seat reads "1 seat"' 'Solo, 1 seat; tkOrgChart prints it' (Get-Row $on).note

    $sample = Read-P20OrgChart -PromptsRoot (Join-Path $pkgRoot 'samples/hub') -PackageRoot $pkgRoot
    Assert-Equal 'the sample hub''s org.json is valid' 'ok' $sample.Status $sample.Message
    Assert-Equal '  it names no warning' 0 @($sample.Warnings).Count
    Assert-True '  it holds the three shapes: a person, a vacant seat and a pool' (
        (@($sample.Chart.tree.positions | ForEach-Object { $_.seats } | Where-Object { $_.person }).Count -eq 1) -and
        (@($sample.Chart.tree.positions | ForEach-Object { $_.seats } | Where-Object { $_.state -eq 'vacant' }).Count -eq 1) -and
        (@($sample.Chart.tree.positions | Where-Object { @($_.seats).Count -eq 0 -and $_.defaultModel }).Count -eq 1))
    # Every office in the sample names a role the toolkit ships, and the sample hub copies none of them,
    # so each is found in the toolkit's agentic/org/. The owner is a person and the builder a pool:
    # neither names a role.
    $roles = [ordered]@{
        'vp-product' = @('vp-of-product.prompt.md', 'owner'); 'butler' = @('butler.prompt.md', 'vp-product')
        'vp-engineering' = @('vp-of-engineering.prompt.md', 'owner')
        'pm' = @('pm.prompt.md', 'vp-engineering'); 'team-lead' = @('team-lead.prompt.md', 'vp-engineering'); 'intern' = @('intern.prompt.md', 'pm')
    }
    foreach ($positionId in $roles.Keys) {
        $want = $roles[$positionId]
        $position = $sample.Chart.tree.positions | Where-Object { $_.id -eq $positionId } | Select-Object -First 1
        Assert-True "  its $positionId names the role the toolkit ships, $($want[0]), found in agentic/org/ (the sample hub has no copy)" (
            $position -and $position.prompt -eq $want[0] -and $position.reportsTo -eq $want[1] -and
            (Test-Path -LiteralPath (Join-Path $pkgRoot "agentic/org/$($want[0])") -PathType Leaf) -and
            -not (Test-Path -LiteralPath (Join-Path $pkgRoot "samples/hub/agentic/org/$($want[0])")))
    }
    $unroled = @($sample.Chart.tree.positions | Where-Object { $null -eq $_.prompt } | ForEach-Object { $_.id })
    Assert-Equal '  and only the owner and the builder pool name no role' 'owner,builder' ($unroled -join ',')
    $sampleRow = @(Get-P20OptionalSurfaces -Prefix 'tk' -PackageRoot $pkgRoot -Config ([pscustomobject]@{ PromptsRoot = (Join-Path $pkgRoot 'samples/hub'); ActiveSpace = 'github-demo'; Spaces = @() }) -Features $on) | Where-Object { $_.key -eq 'orgChart' } | Select-Object -First 1
    Assert-Equal '  the Org chart row over the sample: on, with its seats' 'on' $sampleRow.state $sampleRow.note
    Assert-Equal '  and the note counts them' 'My team, 8 seats; tkOrgChart prints it' $sampleRow.note

    # -- 4. The schema: Config/org.schema.json, validated for real ----------------------
    # docs/hub/org.md, "The schema". The sample hub's org.json is a file; each preset is one
    # tree, validated against the schema's tree. Test-Json -Schema is PowerShell 7's; Windows
    # PowerShell 5.1 has no Test-Json, and the agent suite (Tests/test_org.py) validates the
    # same files there with jsonschema.
    Write-Host ""
    Write-Host "-- The schema, Config/org.schema.json ------------------" -ForegroundColor Cyan
    if (-not (Get-Command Test-Json -ErrorAction SilentlyContinue)) {
        Write-Host "  SKIP  the schema cases: Windows PowerShell $($PSVersionTable.PSVersion) has no Test-Json (Tests/test_org.py validates the same files with jsonschema)" -ForegroundColor Yellow
    }
    else {
        $schemaText = [System.IO.File]::ReadAllText((Join-Path $pkgRoot 'Config/org.schema.json'))
        $schema = $schemaText | ConvertFrom-Json
        Assert-Equal 'the schema is draft 2020-12' 'https://json-schema.org/draft/2020-12/schema' $schema.'$schema'
        foreach ($def in $schema.'$defs'.PSObject.Properties) {
            Assert-True "  its $($def.Name) lets an unknown key through" ($def.Value.additionalProperties -eq $true)
        }
        # One part of the schema on its own: the file, or a tree (a preset is one tree).
        function Get-SchemaPart([string]$Part) {
            $one = $schemaText | ConvertFrom-Json
            $one.PSObject.Properties.Remove('oneOf')
            $one | Add-Member -NotePropertyName '$ref' -NotePropertyValue "#/`$defs/$Part" -Force
            return ($one | ConvertTo-Json -Depth 40)
        }
        $fileSchema = Get-SchemaPart 'file'
        $treeSchema = Get-SchemaPart 'tree'
        function Test-AgainstSchema([string]$Json, [string]$Schema) {
            $errs = $null
            $ok = $Json | Test-Json -Schema $Schema -ErrorAction SilentlyContinue -ErrorVariable errs
            return [pscustomobject]@{ Ok = [bool]$ok; Errors = (@($errs) | ForEach-Object { $_.ToString() }) -join '; ' }
        }
        $sampleText = [System.IO.File]::ReadAllText((Join-Path $pkgRoot 'samples/hub/org.json'))
        $r = Test-AgainstSchema $sampleText $fileSchema
        Assert-True 'the sample hub''s org.json is a valid file' $r.Ok $r.Errors
        $r = Test-AgainstSchema $sampleText $schemaText
        Assert-True '  and valid against the whole schema' $r.Ok $r.Errors
        $presetFiles = @(Get-ChildItem -LiteralPath (Join-Path $pkgRoot 'samples/org-presets') -Filter '*.json' | Sort-Object Name)
        Assert-Equal 'there are three presets' 3 $presetFiles.Count
        foreach ($file in $presetFiles) {
            $text = [System.IO.File]::ReadAllText($file.FullName)
            $r = Test-AgainstSchema $text $treeSchema
            Assert-True "the preset $($file.Name) is a valid tree" $r.Ok $r.Errors
            $r = Test-AgainstSchema $text $schemaText
            Assert-True "  and valid against the whole schema" $r.Ok $r.Errors
        }
        $r = Test-AgainstSchema (Read-Fixture 'docs/shape.json') $fileSchema
        Assert-True 'the table''s whole shape is a valid file' $r.Ok $r.Errors
        $refused = [ordered]@{
            'no trees'                    = @('{}', $fileSchema)
            'an empty trees'              = @('{"trees":[]}', $fileSchema)
            'a tree with no id'           = @('{"trees":[{"positions":[]}]}', $fileSchema)
            'two trees and no activeTree' = @('{"trees":[{"id":"a","positions":[]},{"id":"b","positions":[]}]}', $fileSchema)
            'a size that is not S, M, L'  = @('{"id":"t","positions":[],"size":"XL"}', $treeSchema)
            'a teamSize that is not 3/6/9' = @('{"id":"t","positions":[],"teamSize":4}', $treeSchema)
            'an activatedAt that is not a date' = @('{"id":"t","positions":[],"activatedAt":"26 November"}', $treeSchema)
            'a recommend that is text'    = @('{"id":"t","positions":[{"id":"p","recommend":"opus"}]}', $treeSchema)
            'a seat with no id'           = @('{"id":"t","positions":[{"id":"p","seats":[{"model":"m"}]}]}', $treeSchema)
            'a merges that is text'       = @('{"id":"t","positions":[{"id":"p","seats":[{"id":"s","merges":"yes"}]}]}', $treeSchema)
        }
        foreach ($name in $refused.Keys) {
            $r = Test-AgainstSchema $refused[$name][0] $refused[$name][1]
            Assert-True "it refuses $name" (-not $r.Ok) $refused[$name][0]
        }
        $loose = '{"_note":"","colour":"x","trees":[{"id":"t","region":"x","machines":["a"],"positions":[{"id":"p","budget":1,"seats":[{"id":"s","badge":1,"machine":"a","active":true}]}]}]}'
        $r = Test-AgainstSchema $loose $fileSchema
        Assert-True 'it lets through an unknown key and a note at every level, and the retired keys' $r.Ok $r.Errors
    }

    # -- 5. Staff: the org file's one writer, typed ---------------------------------------
    # docs/hub/org.md, "The one writer". Every case types the verb in a fresh shell over
    # the scratch copy of samples/hub, and reads the file back as bytes.
    Write-Host ""
    Write-Host "-- Staff, the one writer, typed in a fresh shell -------" -ForegroundColor Cyan
    . (Join-Path $pkgRoot 'Scripts/Write-ConfigJson.ps1')
    # The serializer Staff writes with, over a table: one text on 5.1 and 7 alike.
    $serial = @(
        @{ Name = 'null, booleans, numbers'; Value = [ordered]@{ a = $null; b = $true; c = $false; d = 6; e = 6.5 }; Want = "{`n  `"a`": null,`n  `"b`": true,`n  `"c`": false,`n  `"d`": 6,`n  `"e`": 6.5`n}" }
        @{ Name = 'empty array and object'; Value = [ordered]@{ a = @(); b = [ordered]@{} }; Want = "{`n  `"a`": [],`n  `"b`": {}`n}" }
        @{ Name = 'nesting, two spaces a level, the order given'; Value = [ordered]@{ z = @([ordered]@{ y = 'x' }); a = 1 }; Want = "{`n  `"z`": [`n    {`n      `"y`": `"x`"`n    }`n  ],`n  `"a`": 1`n}" }
        @{ Name = 'non-ASCII as itself, not \u-escaped'; Value = ('Caf' + [char]0x00E9 + ' ' + [char]0x00B7); Want = ('"Caf' + [char]0x00E9 + ' ' + [char]0x00B7 + '"') }
        @{ Name = 'quote, backslash, newline, tab and a control escaped'; Value = ("a`"b\c`nd`te" + [char]1); Want = '"a\"b\\c\nd\te\u0001"' }
        @{ Name = 'a one-element array stays an array'; Value = [ordered]@{ a = @('x') }; Want = "{`n  `"a`": [`n    `"x`"`n  ]`n}" }
    )
    foreach ($row in $serial) { Assert-Equal "the serializer: $($row.Name)" $row.Want (ConvertTo-P20ConfigJson $row.Value) }
    $roundTrip = '{"_note":"2026-11-26T10:00:00Z","n":[1,2],"o":{"k":"v"}}'
    $parsed = $null
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $parsed = $roundTrip | ConvertFrom-Json -DateKind String } else { $parsed = $roundTrip | ConvertFrom-Json }
    Assert-Equal 'the serializer: a parsed file comes back the same, a timestamp note as its text' "{`n  `"_note`": `"2026-11-26T10:00:00Z`",`n  `"n`": [`n    1,`n    2`n  ],`n  `"o`": {`n    `"k`": `"v`"`n  }`n}" (ConvertTo-P20ConfigJson $parsed)

    $map = [System.IO.File]::ReadAllText((Join-Path $pkgRoot 'Config/models.json')) | ConvertFrom-Json
    $idOf = @{ opus = [string]$map.current.opus; fable = [string]$map.current.fable; sonnet = [string]$map.current.sonnet; haiku = [string]$map.current.haiku }
    function Read-Org { return ([System.IO.File]::ReadAllText($orgPath) | ConvertFrom-Json) }
    function Get-OrgTree($Doc, [string]$Id) { return (@($Doc.trees) | Where-Object { $_.id -ceq $Id } | Select-Object -First 1) }
    function Get-OrgSeat($TreeObj, [string]$PositionId) { return (@(@($TreeObj.positions | Where-Object { $_.id -ceq $PositionId } | Select-Object -First 1).seats)) }
    function Get-OrgBytes { if (Test-Path -LiteralPath $orgPath) { return [System.IO.File]::ReadAllBytes($orgPath) } return @() }
    function Test-SameBytes($A, $B) { return ((@($A) -join ',') -ceq (@($B) -join ',')) }
    Remove-Item -LiteralPath $orgPath -Force -ErrorAction SilentlyContinue
    # What Staff must never write: the package's sample hub and presets (the real tree's,
    # and the scratch package's presets, which are the ones the verb reads), snapshot now.
    $neverWritten = @((Join-Path $pkgRoot 'samples/hub'), (Join-Path $pkgRoot $presetsRel), (Join-Path $pkgDir $presetsRel))
    $neverBefore = @($neverWritten | ForEach-Object { Get-Snapshot $_ })

    # Off means absent: with Team Agile off there is no Staff verb.
    Write-Config $false
    $staffOff = Invoke-OrgChart "if (Get-Command tkStaff -ErrorAction SilentlyContinue) { 'VERB=present' } else { 'VERB=absent' }; 'MAP=' + ((Get-P20CommandMap) -match 'Staff')"
    Assert-True 'Team Agile off: there is no Staff verb' ($staffOff.All -match 'VERB=absent') $staffOff.All
    Assert-True '  and none in the bridge''s command table' ($staffOff.All -match 'MAP=False') $staffOff.All
    Write-Config $true
    $staffReg = Invoke-OrgChart "'MAP=' + (Get-P20CommandMap); tkStaff -Help"
    Assert-True 'Staff is in the command table the bridge reads' ($staffReg.All -match '"Staff":\s*"Set-P20Staff"') $staffReg.All
    Assert-True '  and -Help prints its usage' ($staffReg.All.Contains('tkStaff [-Preset <S|M|L>] [-Tree <id>]')) $staffReg.All

    # -WhatIf with no file: the file it would write, and nothing on disk.
    $snap = Get-Snapshot $hubDir
    $dry = Invoke-OrgChart "tkStaff -Preset S -Owner Sam -WhatIf"
    Assert-Equal '-WhatIf: exit 0' '0' $dry.Exit $dry.All
    Assert-True '  says what it would write' ($dry.All.Contains('What if: Staff would write') -and $dry.All.Contains('"preset": "executive-suite"')) $dry.All
    Assert-True '  and writes nothing' ((Get-Snapshot $hubDir) -ceq $snap)

    # Create the file.
    $made = Invoke-OrgChart "tkStaff -Preset S -Owner Sam; 'BEGIN:chart'; tkOrgChart; 'END:chart'"
    Assert-Equal 'Staff -Preset S with no org.json: exit 0' '0' $made.Exit $made.All
    Assert-True '  it says what it saved, and that the only org is the one in use' ($made.All.Contains("Wrote $orgPath") -and $made.All.Contains("Saved 'executive-suite'") -and $made.All.Contains('it is the only org, so it is the one in use.')) $made.All
    $bytes = Get-OrgBytes
    Assert-True '  the file is there, UTF-8 with no BOM' ($bytes.Length -gt 3 -and -not ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF))
    $made1 = [System.Text.Encoding]::UTF8.GetString($bytes)
    Assert-True '  LF on create, ending in one newline' (-not $made1.Contains("`r") -and $made1.EndsWith("}`n") -and -not $made1.EndsWith("`n`n"))
    Assert-True '  two-space JSON' ($made1.StartsWith("{`n  `"trees`": [`n    {`n      `"id`": `"executive-suite`",`n      `"preset`": `"executive-suite`",")) $made1
    $doc = Read-Org
    Assert-True '  one tree and no activeTree: the one tree is the one in use' (@($doc.trees).Count -eq 1 -and -not $doc.PSObject.Properties['activeTree'])
    $today = (Get-Date).ToString('yyyy-MM-dd', [System.Globalization.CultureInfo]::InvariantCulture)
    Assert-Equal '  and it is stamped the day it became the one in use' $today (Get-OrgTree $doc 'executive-suite').activatedAt
    $t = Get-OrgTree $doc 'executive-suite'
    Assert-Equal '  the tree names its preset' 'executive-suite' $t.preset
    Assert-True '  the preset file''s own note is not copied' (-not $t.PSObject.Properties['_comment'])
    Assert-Equal '  the owner is the person -Owner named, and no model' 'Sam|' ("$((Get-OrgSeat $t 'owner')[0].person)|$((Get-OrgSeat $t 'owner')[0].model)")
    Assert-Equal '  the VP of engineering: current.opus, as an id' $idOf.opus (Get-OrgSeat $t 'vp-engineering')[0].model
    Assert-Equal '  the VP of product: current.fable, as an id' $idOf.fable (Get-OrgSeat $t 'vp-product')[0].model
    Assert-True '  and the VP of product''s seat holds the merge' ((Get-OrgSeat $t 'vp-product')[0].merges -eq $true)
    Assert-Equal '  the builder pool''s line: current.sonnet, as an id' $idOf.sonnet (@($t.positions | Where-Object { $_.id -eq 'builder' })[0].defaultModel)
    Assert-True '  and the result is a chart OrgChart reads' ((Get-Section $made.All 'chart').Contains("VP of product $dot $($idOf.fable) $dot merges")) $made.All

    # Hand edits survive, and an edited file keeps its own line ending.
    $hand = $made1.Replace("{`n  `"trees`"", "{`n  `"_note`": `"mine`",`n  `"trees`"").Replace("`"preset`": `"executive-suite`",", "`"preset`": `"executive-suite`",`n      `"colour`": `"teal`",").Replace("`n", "`r`n")
    [System.IO.File]::WriteAllText($orgPath, $hand, $utf8)
    $second = Invoke-OrgChart "tkStaff -Preset S -Title 'A second suite' 3>`$null"
    Assert-Equal 'a second tree from the same preset: exit 0' '0' $second.Exit $second.All
    $text2 = [System.IO.File]::ReadAllText($orgPath)
    Assert-True '  the edited CRLF file stays CRLF, with no bare LF' ($text2.Contains("`r`n") -and -not ($text2.Replace("`r`n", '').Contains("`n"))) $text2
    $doc = Read-Org
    Assert-Equal '  its id is the preset''s, then -2' 'executive-suite,executive-suite-2' (@($doc.trees | ForEach-Object { $_.id }) -join ',')
    Assert-Equal '  -Title names it' 'A second suite' (Get-OrgTree $doc 'executive-suite-2').title
    Assert-Equal '  the owner is the preset''s You without -Owner' 'You' (Get-OrgSeat (Get-OrgTree $doc 'executive-suite-2') 'owner')[0].person
    Assert-Equal '  two trees now, so activeTree names the first, and comes first; the note and the rest keep their order' 'activeTree,_note,trees' (@($doc.PSObject.Properties.Name) -join ',')
    Assert-Equal '  the first tree is still the one in use: the new one is a draft' 'executive-suite' $doc.activeTree
    Assert-True '  the draft carries no activatedAt' (-not (Get-OrgTree $doc 'executive-suite-2').PSObject.Properties['activatedAt'])
    Assert-True '  and the output says so' ($second.All.Contains("Saved 'executive-suite-2'") -and $second.All.Contains("as a draft; 'executive-suite' stays active.")) $second.All
    Assert-Equal '  a hand-made key in the first tree is kept' 'teal' (Get-OrgTree $doc 'executive-suite').colour

    # An id that is already a tree is refused, never overwritten.
    $before = Get-OrgBytes
    $dup = Invoke-OrgChart "tkStaff -Preset M -Tree executive-suite"
    Assert-Equal 'an existing tree id: exit 2' '2' $dup.Exit $dup.All
    Assert-True '  says why, naming the trees' ($dup.All.Contains("'executive-suite' is already a tree in org.json, and a tree is never overwritten. Trees: executive-suite, executive-suite-2.")) $dup.All
    Assert-True '  and writes nothing' (Test-SameBytes $before (Get-OrgBytes))

    # A third tree, with the VPs given: still a draft, and the tree in use stays.
    $third = Invoke-OrgChart "tkStaff -Preset M -Tree branch -VpEngineering claude-sonnet-5-5 -VpProduct opus 3>`$null; 'BEGIN:branch'; tkOrgChart -Tree branch 3>`$null; 'END:branch'"
    Assert-Equal 'a third tree: exit 0' '0' $third.Exit $third.All
    $doc = Read-Org
    $b3 = Get-OrgTree $doc 'branch'
    Assert-Equal '  the tree in use stays as it was' 'executive-suite' $doc.activeTree
    Assert-Equal '  -VpEngineering takes a model id as it is' 'claude-sonnet-5-5' (Get-OrgSeat $b3 'vp-engineering')[0].model
    Assert-Equal '  -VpProduct takes a family, stored as its id' $idOf.opus (Get-OrgSeat $b3 'vp-product')[0].model
    Assert-Equal '  the team lead''s seat is current.opus, by its role (team-lead.prompt.md), whatever its office is called' $idOf.opus (@((Get-OrgSeat $b3 'lead-team') | ForEach-Object { $_.model }) -join ',')
    Assert-Equal '  and the team''s own builder pool''s line is current.sonnet' $idOf.sonnet (@($b3.positions | Where-Object { $_.id -eq 'builders-team' })[0].defaultModel)
    Assert-True '  the test runner starts vacant' (-not (Get-OrgSeat $b3 'test-runner')[0].PSObject.Properties['model'])
    Assert-True '  OrgChart -Tree prints the draft, not the tree in use' ((Get-Section $third.All 'branch').StartsWith('Org chart: The Branch Office (branch) -- not the tree in use (executive-suite)')) $third.All

    # A fourth tree is refused, naming the three.
    $before = Get-OrgBytes
    $fourth = Invoke-OrgChart "tkStaff -Preset L"
    Assert-Equal 'a fourth tree: exit 2' '2' $fourth.Exit $fourth.All
    Assert-True '  names the three' ($fourth.All.Contains('org.json already holds 3 trees (executive-suite, executive-suite-2, branch): a file holds at most 3')) $fourth.All
    Assert-True '  and writes nothing' (Test-SameBytes $before (Get-OrgBytes))

    # -Activate alone.
    $act = Invoke-OrgChart "tkStaff -Activate executive-suite-2"
    Assert-Equal '-Activate <tree-id>: exit 0' '0' $act.Exit $act.All
    Assert-Equal '  it is the tree in use' 'executive-suite-2' (Read-Org).activeTree
    Assert-Equal '  and it is stamped the day it became so' $today (Get-OrgTree (Read-Org) 'executive-suite-2').activatedAt
    $states = Invoke-OrgChart "tkOrgChart 3>`$null"
    Assert-True '  OrgChart lists each tree with its state: the one replaced is inactive, the one never used a draft' ($states.All.Contains('Trees: executive-suite (inactive), executive-suite-2 (active), branch (draft)')) $states.All
    $before = Get-OrgBytes
    $again = Invoke-OrgChart "tkStaff -Activate executive-suite-2"
    Assert-True '  again: already in use, nothing written' ($again.Exit -eq '0' -and $again.All.Contains('nothing was written') -and (Test-SameBytes $before (Get-OrgBytes))) $again.All
    $actDry = Invoke-OrgChart "tkStaff -Activate branch -WhatIf"
    Assert-True '  -WhatIf: says so, and writes nothing' ($actDry.Exit -eq '0' -and $actDry.All.Contains('What if:') -and (Test-SameBytes $before (Get-OrgBytes))) $actDry.All

    # Refusals: exit 2, the sentence, nothing written.
    $staffRefusals = [ordered]@{
        'no switch'                          = @('tkStaff', 'Nothing to do: give -Preset S|M|L')
        'an unknown -Activate tree'          = @('tkStaff -Activate nope', "-Activate names 'nope', which is not a tree in org.json. Trees: executive-suite, executive-suite-2, branch.")
        'a size that is not a preset'        = @('tkStaff -Preset XL', "-Preset 'XL' is not a preset size. The presets are: S, M, L.")
        'a model that is not in the map'     = @('tkStaff -Preset S -Tree x -VpProduct gpt-9', "-VpProduct 'gpt-9' is not a model id or a family in Config/models.json.")
        '-Owner without -Preset'             = @('tkStaff -Activate branch -Owner Sam', '-Owner goes with -Preset')
        '-Activate with -Preset'             = @('tkStaff -Preset S -Tree x -Activate', '-Activate does not go with -Preset: a saved tree is a draft')
    }
    foreach ($name in $staffRefusals.Keys) {
        $before = Get-OrgBytes
        $ran = Invoke-OrgChart $staffRefusals[$name][0]
        Assert-Equal "Staff refused ($name): exit 2" '2' $ran.Exit $ran.All
        Assert-True "  says why, once" (([regex]::Matches($ran.All, [regex]::Escape($staffRefusals[$name][1]))).Count -eq 1) $ran.All
        Assert-True "  and writes nothing" (Test-SameBytes $before (Get-OrgBytes))
    }
    # An invalid file is refused before anything is changed.
    [System.IO.File]::WriteAllText($orgPath, ($cycleRow.org | ConvertTo-Json -Depth 20), $utf8)
    $before = Get-OrgBytes
    $bad = Invoke-OrgChart "tkStaff -Activate a"
    Assert-Equal 'Staff over an invalid file: exit 2' '2' $bad.Exit $bad.All
    Assert-True '  says the file is not valid now, with the reader''s sentence' ($bad.All.Contains('is not valid now, so nothing was written') -and $bad.All.Contains($cycleRow.expect.message)) $bad.All
    Assert-True '  and writes nothing' (Test-SameBytes $before (Get-OrgBytes))

    # The L preset's defaults, in a file of its own.
    Remove-Item -LiteralPath $orgPath -Force
    $large = Invoke-OrgChart "tkStaff -Preset L -Tree hq"
    Assert-Equal 'Staff -Preset L: exit 0' '0' $large.Exit $large.All
    $hq = Get-OrgTree (Read-Org) 'hq'
    Assert-Equal '  the intern and the butler: current.haiku' "$($idOf.haiku),$($idOf.haiku)" ("$((Get-OrgSeat $hq 'intern')[0].model),$((Get-OrgSeat $hq 'butler')[0].model)")
    Assert-True '  the PM, the test runner and the merge stand-in start vacant' (@('pm', 'test-runner', 'merge-stand-in' | ForEach-Object { (Get-OrgSeat $hq $_)[0].PSObject.Properties['model'] } | Where-Object { $_ }).Count -eq 0)
    Assert-Equal '  the preset''s own id is kept as its preset' 'corporate-headquarters' $hq.preset
    Assert-Equal '  each team''s lead is current.opus, one lead to a team' "$($idOf.opus),$($idOf.opus)" ("$((Get-OrgSeat $hq 'lead-team-1')[0].model),$((Get-OrgSeat $hq 'lead-team-2')[0].model)")
    Assert-Equal '  and each team''s own pool''s line current.sonnet' "$($idOf.sonnet),$($idOf.sonnet)" ((@('builders-team-1', 'builders-team-2' | ForEach-Object { $id = $_; @($hq.positions | Where-Object { $_.id -eq $id })[0].defaultModel })) -join ',')
    Assert-True '  and no team is bound to a Space: binding one is a later step' (@('lead-team-1', 'lead-team-2' | ForEach-Object { (Get-OrgSeat $hq $_)[0].PSObject.Properties['space'] } | Where-Object { $_ }).Count -eq 0)

    # -Activate on a one-tree file with no activeTree: that tree is already in use.
    $before = Get-OrgBytes
    $lone = Invoke-OrgChart "tkStaff -Activate hq"
    Assert-True '-Activate on the only tree of a file with no activeTree: already in use, exit 0, nothing written' (
        $lone.Exit -eq '0' -and $lone.All.Contains("'hq' is already the tree in use") -and $lone.All.Contains('nothing was written') -and (Test-SameBytes $before (Get-OrgBytes))) $lone.All
    # A -Tree that is not a plain word is refused, so the printed -Activate hint always types.
    $badId = Invoke-OrgChart "tkStaff -Preset S -Tree 'our org!'"
    Assert-True 'a -Tree that is not a plain word: exit 2, the sentence, nothing written' (
        $badId.Exit -eq '2' -and $badId.All.Contains("-Tree 'our org!' is not a plain word: a tree id is letters, digits, - and _.") -and (Test-SameBytes $before (Get-OrgBytes))) $badId.All
    # A VP's model given by id needs no default: a map whose current names no fable still saves it.
    $mapPath = Join-Path $pkgDir 'Config/models.json'
    $mapText = [System.IO.File]::ReadAllText($mapPath)
    $noFable = $mapText | ConvertFrom-Json
    $noFable.current.PSObject.Properties.Remove('fable')
    [System.IO.File]::WriteAllText($mapPath, ($noFable | ConvertTo-Json -Depth 10), $utf8)
    try {
        $given = Invoke-OrgChart "tkStaff -Preset S -Tree given -VpProduct claude-opus-5-5"
        Assert-Equal 'a VP model given, with no default for it in the map: exit 0' '0' $given.Exit $given.All
        Assert-Equal '  and the given model is the one stored' 'claude-opus-5-5' (Get-OrgSeat (Get-OrgTree (Read-Org) 'given') 'vp-product')[0].model
        $before = Get-OrgBytes
        $none = Invoke-OrgChart "tkStaff -Preset S -Tree none"
        Assert-True '  with none given, the missing default is refused, nothing written' ($none.Exit -eq '2' -and $none.All.Contains("the default 'fable' is not a model id or a family") -and (Test-SameBytes $before (Get-OrgBytes))) $none.All
    }
    finally { [System.IO.File]::WriteAllText($mapPath, $mapText, $utf8) }
    # A write that fails leaves the old file as it was: a hub folder nobody may write to.
    if ($IsWindows -or $env:OS -eq 'Windows_NT') {
        Write-Host "  SKIP  a failed write leaving org.json intact: a read-only folder does not refuse a new file on Windows; the macOS and Linux runs prove it" -ForegroundColor Yellow
    }
    else {
        $before = Get-OrgBytes
        & chmod 555 $hubDir
        try { $locked = Invoke-OrgChart "tkStaff -Activate given" }
        finally { & chmod 755 $hubDir }
        Assert-Equal 'a write that fails: exit 2' '2' $locked.Exit $locked.All
        Assert-True '  says it could not write, and that the file is as it was' ($locked.All.Contains("Could not write $orgPath") -and $locked.All.Contains('the file is as it was')) $locked.All
        Assert-True '  the old file is intact, byte for byte' (Test-SameBytes $before (Get-OrgBytes))
        Assert-True '  and no temp file is left beside it' (@(Get-ChildItem -LiteralPath $hubDir -Filter '*.p20tmp' -Force).Count -eq 0)
    }
    # org.json replaced the way a configuration file is: the shared step, refused, retried, unique.
    $onWin = ([System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT)
    $tmpLeft = { @(Get-ChildItem -LiteralPath $hubDir -Filter '*.p20tmp' -Force -ErrorAction SilentlyContinue) }
    $lockOnOrg = $null; $lockOffOrg = $null
    if (-not $onWin) {
        if (Get-Command chflags -ErrorAction SilentlyContinue) {
            $lockOnOrg = { param($f) & chflags uchg $f }; $lockOffOrg = { param($f) & chflags nouchg $f }
        }
        elseif ((Get-Command chattr -ErrorAction SilentlyContinue) -and ((& id -u) -eq '0')) {
            $lockOnOrg = { param($f) & chattr +i $f }; $lockOffOrg = { param($f) & chattr -i $f }
        }
    }
    if ($lockOnOrg) {
        $before = Get-OrgBytes
        & $lockOnOrg $orgPath
        try { $refused = Invoke-OrgChart "tkStaff -Preset S -Tree refused" }
        finally { & $lockOffOrg $orgPath }
        Assert-Equal 'org.json that cannot be replaced: Staff exits 2' '2' $refused.Exit $refused.All
        Assert-True '  with the shared sentence' ($refused.All -match 'Could not write .*org\.json .*; the file is as it was\.') $refused.All
        Assert-True '  and the shared hint' ($refused.All.Contains('Close the program that has it open, or check that its folder can be written, then run the same command again.')) $refused.All
        Assert-True '  org.json is byte-identical' (Test-SameBytes $before (Get-OrgBytes))
        Assert-True '  and no temp file is left' ((& $tmpLeft).Count -eq 0) ((& $tmpLeft).Name -join ', ')
    }
    else { Write-Host "  SKIP  org.json refused while its temp file can be made -- needs chflags (macOS, BSD) or chattr as root" -ForegroundColor Yellow }
    if ($onWin) {
        # Read the bytes immediately before the hold: earlier rows wrote this file.
        $before = Get-OrgBytes
        $holder = New-Object System.IO.FileStream($orgPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
        try { $heldRun = Invoke-OrgChart "tkStaff -Preset S -Tree held" }
        finally { $holder.Dispose() }
        Assert-Equal 'org.json held open for the whole run: Staff exits 2' '2' $heldRun.Exit $heldRun.All
        Assert-True '  with the sentence, the file byte-identical and no temp file left' ($heldRun.All -match 'the file is as it was\.' -and (Test-SameBytes $before (Get-OrgBytes)) -and (& $tmpLeft).Count -eq 0) $heldRun.All
        # Held briefly by a second process, and the replacement called in this one with known waits
        # (100, 100, 400 ms), so the retry is what lands the write, not the child's start-up time.
        $briefTarget = Join-Path $root 'brief-held.json'
        [System.IO.File]::WriteAllText($briefTarget, '{"v": 0}')
        $heldGo = Join-Path $root 'held.marker'; $releaseMark = Join-Path $root 'go.marker'
        $holdScript = Join-Path $root 'hold.ps1'
        [System.IO.File]::WriteAllText($holdScript, @'
param($Target, $Held, $Go)
$f = New-Object System.IO.FileStream($Target, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
[System.IO.File]::WriteAllText($Held, 'held')
while (-not (Test-Path -LiteralPath $Go)) { Start-Sleep -Milliseconds 10 }
Start-Sleep -Milliseconds 250
$f.Dispose()
'@, $utf8)
        $holderArgs = @('-NoProfile', '-NonInteractive', '-File', ('"' + $holdScript + '"'), ('"' + $briefTarget + '"'), ('"' + $heldGo + '"'), ('"' + $releaseMark + '"'))
        $holderProc = Start-Process -FilePath (Get-P20TestHost) -ArgumentList $holderArgs -PassThru -WindowStyle Hidden
        $briefMs = 0
        $briefSaid = ''
        try {
            $w = 0
            while (-not (Test-Path -LiteralPath $heldGo) -and $w -lt 200) { Start-Sleep -Milliseconds 50; $w++ }
            Assert-True 'the second process had the file open before the replacement began' (Test-Path -LiteralPath $heldGo)
            $briefTemp = New-P20ConfigTempPath -Path $briefTarget
            [System.IO.File]::WriteAllText($briefTemp, '{"v": 3}')
            [System.IO.File]::WriteAllText($releaseMark, 'release')
            $clock = [System.Diagnostics.Stopwatch]::StartNew()
            & {
                function Get-P20ConfigReplacePolicy { return @{ WaitsMs = @(100, 100, 400) } }
                try { Install-P20TempFile -Temp $briefTemp -Path $briefTarget -ExpectedBytes 8 } catch { $briefSaid = 'THREW: ' + $_.Exception.Message }
            }
            $briefMs = $clock.ElapsedMilliseconds
        }
        finally { if ($holderProc) { $null = $holderProc.WaitForExit(5000) } }
        Assert-True 'a file held for about 250 ms by another process: the replacement waits and the write lands' ([System.IO.File]::ReadAllText($briefTarget) -eq '{"v": 3}' -and -not $briefSaid) $briefSaid
        Assert-True '  after at least the first wait, so a retry happened' ($briefMs -ge 100) "$briefMs ms"
        Assert-True '  and no temp file is left' (-not (Test-Path -LiteralPath $briefTemp))
    }
    else { Write-Host "  SKIP  org.json held open with FileShare.Read, whole run and 250 ms -- a Windows sharing mode; runs on Windows PowerShell 5.1 and 7 there" -ForegroundColor Yellow }
    # The temp name is unique per write, beside the target.
    $t1 = New-P20ConfigTempPath -Path $orgPath
    $t2 = New-P20ConfigTempPath -Path $orgPath
    Assert-True 'a temp name is unique to each write, so two Staff runs never share one' ($t1 -ne $t2)
    Assert-True '  and sits beside org.json, named for the process' ((Split-Path -Parent $t1) -eq $hubDir -and $t1.EndsWith('.p20tmp') -and $t1.Contains(".$PID.")) $t1
    # The reason is the innermost exception's, not the wrapper's.
    $tempFile = New-P20ConfigTempPath -Path $orgPath
    [System.IO.File]::WriteAllText($tempFile, 'x')
    $wrapped = New-Object System.InvalidOperationException 'Exception calling "Move" with "2" argument(s): "wrapped"', (New-Object System.IO.IOException 'the disk said no')
    $said = ''
    try { Install-P20TempFile -Temp $tempFile -Path $orgPath -WriteFailure $wrapped } catch { $said = $_.Exception.Message }
    Assert-True 'a wrapped failure is said by its innermost message' ($said.Contains('(the disk said no)') -and -not $said.Contains('Exception calling')) $said
    Assert-True '  naming org.json and that the file is as it was' ($said.Contains("Could not write $orgPath") -and $said.Contains('the file is as it was.')) $said
    Assert-True '  and the temp file is removed' (-not (Test-Path -LiteralPath $tempFile))
    # An older file's tree in use with no stamp is stamped when Staff adds a tree beside it.
    [System.IO.File]::WriteAllText($orgPath, '{"trees":[{"id":"old","title":"Old","positions":[{"id":"root"}]}]}', $utf8)
    $beside = Invoke-OrgChart "tkStaff -Preset S"
    $old = Read-Org
    Assert-True 'a tree added beside an unstamped tree in use: the old tree is stamped, the new one is a draft' (
        $beside.Exit -eq '0' -and (Get-OrgTree $old 'old').activatedAt -eq $today -and -not (Get-OrgTree $old 'executive-suite').PSObject.Properties['activatedAt'] -and $old.activeTree -eq 'old') $beside.All

    # -Activate taking an unstamped tree out of use stamps it, so it reads inactive, not draft.
    [System.IO.File]::WriteAllText($orgPath, '{"activeTree":"a","trees":[{"id":"a","positions":[{"id":"root"}]},{"id":"b","positions":[{"id":"root"}]}]}', $utf8)
    $swap = Invoke-OrgChart "tkStaff -Activate b; 'BEGIN:trees'; tkOrgChart; 'END:trees'"
    $swapped = Read-Org
    Assert-True '-Activate taking an unstamped tree out of use stamps it, and the tree it puts in use' (
        $swap.Exit -eq '0' -and (Get-OrgTree $swapped 'a').activatedAt -eq $today -and (Get-OrgTree $swapped 'b').activatedAt -eq $today -and $swapped.activeTree -eq 'b') $swap.All
    Assert-True '  so OrgChart reads the one taken out of use as inactive' ((Get-Section $swap.All 'trees').Contains('Trees: a (inactive), b (active)')) $swap.All

    # -Activate with no org.json is refused, and creates nothing.
    Remove-Item -LiteralPath $orgPath -Force
    $noFile = Invoke-OrgChart "tkStaff -Activate hq"
    Assert-True '-Activate with no org.json: exit 2, the sentence, no file made' (
        $noFile.Exit -eq '2' -and $noFile.All.Contains('There is no org.json in the hub, so there is no tree to put in use.') -and -not (Test-Path -LiteralPath $orgPath)) $noFile.All

    # -- 6. Staff -Seat: one seat, and -IfMatch ------------------------------------------
    # docs/hub/org.md, "The one writer: Staff". The sample hub's tree (a two-seat team
    # lead office, the owner, the VPs) and an L tree as a draft beside it.
    Write-Host ""
    Write-Host "-- Staff -Seat, one seat, typed in a fresh shell -------" -ForegroundColor Cyan
    function Get-OrgHash {
        $sha = [System.Security.Cryptography.SHA256]::Create()
        try { return (-join ($sha.ComputeHash([System.IO.File]::ReadAllBytes($orgPath)) | ForEach-Object { $_.ToString('x2') })) } finally { $sha.Dispose() }
    }
    function Get-OrgPosition($TreeObj, [string]$PositionId) { return (@($TreeObj.positions | Where-Object { $_.id -ceq $PositionId } | Select-Object -First 1)[0]) }
    $noSeatFile = Invoke-OrgChart "tkStaff -Seat owner.owner -Person Sam"
    Assert-True '-Seat with no org.json: exit 2, the sentence, no file made' (
        $noSeatFile.Exit -eq '2' -and $noSeatFile.All.Contains('There is no org.json in the hub, so there is no seat to staff.') -and -not (Test-Path -LiteralPath $orgPath)) $noSeatFile.All
    Copy-Item (Join-Path $pkgRoot 'samples/hub/org.json') $orgPath -Force
    $l = Invoke-OrgChart "tkStaff -Preset L -Tree hq 3>`$null"
    Assert-Equal 'the scratch file: the sample tree in use, an L tree beside it as a draft' '0' $l.Exit $l.All

    $stampBefore = (Get-OrgTree (Read-Org) 'mine').activatedAt
    $before = Get-OrgBytes
    $seatDry = Invoke-OrgChart "tkStaff -Seat team-lead.github-demo -Model opus -Session lead-alpha -WhatIf 3>`$null"
    Assert-True '-Seat -WhatIf: exit 0, the change line, nothing written' (
        $seatDry.Exit -eq '0' -and $seatDry.All.Contains("team-lead.github-demo: Team lead $dot vacant [github-demo] -> Team lead $dot $($idOf.opus) [github-demo] (lead-alpha)") -and (Test-SameBytes $before (Get-OrgBytes))) $seatDry.All

    $seated = Invoke-OrgChart "tkStaff -Seat team-lead.github-demo -Model opus -Session lead-alpha 3>`$null"
    Assert-Equal '-Seat on the tree in use: exit 0' '0' $seated.Exit $seated.All
    Assert-True '  one change line, <position>.<seat>: <before> -> <after>' ($seated.All.Contains("team-lead.github-demo: Team lead $dot vacant [github-demo] -> Team lead $dot $($idOf.opus) [github-demo] (lead-alpha)")) $seated.All
    $doc = Read-Org
    $lead = @(Get-OrgSeat (Get-OrgTree $doc 'mine') 'team-lead') | Where-Object { $_.id -eq 'github-demo' }
    Assert-Equal '  the family is stored as its id' $idOf.opus $lead.model
    Assert-Equal '  the session is the seat''s' 'lead-alpha' $lead.session
    Assert-Equal '  the other seat of the office is as it was' 'opus|demo' ("$(@(@(Get-OrgSeat (Get-OrgTree $doc 'mine') 'team-lead') | Where-Object { $_.id -eq 'demo' })[0].model)|$(@(@(Get-OrgSeat (Get-OrgTree $doc 'mine') 'team-lead') | Where-Object { $_.id -eq 'demo' })[0].space)")
    Assert-True '  the sample''s note is kept, and a seat''s edit stamps no tree' ($doc.PSObject.Properties['_comment'] -and -not (Get-OrgTree $doc 'hq').PSObject.Properties['activatedAt'] -and (Get-OrgTree $doc 'mine').activatedAt -eq $stampBefore)
    Assert-Equal '  the tree in use is as it was' 'mine' $doc.activeTree

    $before = Get-OrgBytes
    $same = Invoke-OrgChart "tkStaff -Seat team-lead.github-demo -Model $($idOf.opus) -Session lead-alpha 3>`$null"
    Assert-True 'the same values again: exit 0, nothing changed, nothing written' (
        $same.Exit -eq '0' -and $same.All.Contains('nothing changed, so nothing was written') -and (Test-SameBytes $before (Get-OrgBytes))) $same.All

    # The role belongs to the position: one edit changes every seat of the office.
    $role = Invoke-OrgChart "tkStaff -Seat team-lead.demo -RoleTitle 'Lead' 3>`$null"
    $office = Get-OrgPosition (Get-OrgTree (Read-Org) 'mine') 'team-lead'
    Assert-True '-RoleTitle is the position''s title: both seats of the office read it' (
        $role.Exit -eq '0' -and $office.title -eq 'Lead' -and @($office.seats | Where-Object { $_.PSObject.Properties['roleTitle'] }).Count -eq 0) $role.All
    $roleName = Invoke-OrgChart "tkStaff -Seat team-lead.demo -RoleName pm.prompt.md 3>`$null"
    Assert-True '-RoleName is the position''s prompt, and the change line names it' (
        $roleName.Exit -eq '0' -and (Get-OrgPosition (Get-OrgTree (Read-Org) 'mine') 'team-lead').prompt -eq 'pm.prompt.md' -and $roleName.All.Contains('{team-lead.prompt.md} -> ') -and $roleName.All.Contains('{pm.prompt.md}')) $roleName.All
    $roleBack = Invoke-OrgChart "tkStaff -Seat team-lead.demo -RoleName team-lead.prompt.md 3>`$null"
    Assert-Equal '  and back again: the office is a team lead''s once more' 'team-lead.prompt.md' (Get-OrgPosition (Get-OrgTree (Read-Org) 'mine') 'team-lead').prompt $roleBack.All

    # An empty value takes the key away; -Merges MOVES the merge: set here, taken off the seat that had it.
    $hqBefore = (Get-OrgTree (Read-Org) 'hq') | ConvertTo-Json -Depth 20 -Compress
    $cleared = Invoke-OrgChart "tkStaff -Seat team-lead.demo -Session '' -Space '' -Merges 3>`$null"
    $demo = @(@(Get-OrgSeat (Get-OrgTree (Read-Org) 'mine') 'team-lead') | Where-Object { $_.id -eq 'demo' })[0]
    Assert-True 'an empty -Space takes the key away, and -Merges sets merges: true' (
        $cleared.Exit -eq '0' -and -not $demo.PSObject.Properties['space'] -and $demo.merges -eq $true) $cleared.All
    Assert-True '  and the merge moved: the VP of product''s seat no longer has the key, and the line names it' (
        -not (Get-OrgSeat (Get-OrgTree (Read-Org) 'mine') 'vp-product')[0].PSObject.Properties['merges'] -and $cleared.All.Contains('(the merge moved from vp-product.vp-product)') -and -not $cleared.All.Contains('Warning:')) $cleared.All
    $hqAfter = Get-OrgTree (Read-Org) 'hq'
    Assert-True '  a move on one tree leaves the other alone: hq keeps its merging seat, the tree as it was' (
        (Get-OrgSeat $hqAfter 'vp-product')[0].merges -eq $true -and ($hqAfter | ConvertTo-Json -Depth 20 -Compress) -ceq $hqBefore) $cleared.All

    # A draft is staffed by -Tree; the tree in use stays.
    $draft = Invoke-OrgChart "tkStaff -Seat pm.pm -Tree hq -Model fable 3>`$null"
    $doc = Read-Org
    Assert-True '-Tree staffs a draft: its seat changes, the tree in use stays' (
        $draft.Exit -eq '0' -and (Get-OrgSeat (Get-OrgTree $doc 'hq') 'pm')[0].model -eq $idOf.fable -and $doc.activeTree -eq 'mine' -and (Get-OrgSeat (Get-OrgTree $doc 'mine') 'pm')[0].model -eq 'opus') $draft.All

    # The owner is renamed, and is a person, never a model.
    $owner = Invoke-OrgChart "tkStaff -Seat owner.owner -Person Sam 3>`$null"
    Assert-True 'the owner renamed with -Person' ($owner.Exit -eq '0' -and (Get-OrgSeat (Get-OrgTree (Read-Org) 'mine') 'owner')[0].person -eq 'Sam' -and $owner.All.Contains("owner.owner: Owner $dot You -> Owner $dot Sam")) $owner.All
    $dash = Invoke-OrgChart "tkStaff -Seat owner.owner -Person '-Sam' 3>`$null"
    Assert-True '  a name that starts with a dash, quoted, is a name' ($dash.Exit -eq '0' -and (Get-OrgSeat (Get-OrgTree (Read-Org) 'mine') 'owner')[0].person -eq '-Sam') $dash.All

    # -IfMatch: the hash of the bytes as read.
    $hash = Get-OrgHash
    $matched = Invoke-OrgChart "tkStaff -Seat vp-engineering.vp-engineering -Session desk-one -IfMatch $($hash.ToUpperInvariant()) 3>`$null"
    Assert-True '-IfMatch with the file''s own hash (any case): exit 0, written' (
        $matched.Exit -eq '0' -and (Get-OrgSeat (Get-OrgTree (Read-Org) 'mine') 'vp-engineering')[0].session -eq 'desk-one') $matched.All
    $before = Get-OrgBytes
    $stale = Invoke-OrgChart "tkStaff -Seat vp-engineering.vp-engineering -Session other -IfMatch $hash"
    Assert-Equal '-IfMatch with the hash from before that write: exit 2' '2' $stale.Exit $stale.All
    Assert-True '  says the file changed, once' (([regex]::Matches($stale.All, [regex]::Escape('org.json changed since you read it; reload and try again.'))).Count -eq 1) $stale.All
    Assert-True '  and writes nothing' (Test-SameBytes $before (Get-OrgBytes))

    # org.json deleted after Staff read it, with -IfMatch: the race is stated, the temp file removed.
    # The script in this scratch package is patched for the row (it deletes the file just after the
    # temp is written), then put back.
    $staffScript = Join-Path $pkgDir 'Scripts/Set-Staff.ps1'
    $staffOriginal = [System.IO.File]::ReadAllText($staffScript)
    $seedLine = '        Write-CardText -Path $temp -Content $text' + "`n"
    $keepBytes = Get-OrgBytes
    $keepHash = Get-OrgHash
    try {
        Assert-True 'the row''s patch point is in the script' ($staffOriginal.Contains($seedLine))
        [System.IO.File]::WriteAllText($staffScript, $staffOriginal.Replace($seedLine, $seedLine + '        Remove-Item -LiteralPath $orgPath -Force' + "`n"), $utf8)
        $gone = Invoke-OrgChart "tkStaff -Seat vp-engineering.vp-engineering -Session gone -IfMatch $keepHash"
    }
    finally {
        [System.IO.File]::WriteAllText($staffScript, $staffOriginal, $utf8)
        if (-not (Test-Path -LiteralPath $orgPath)) { [System.IO.File]::WriteAllBytes($orgPath, $keepBytes) }
    }
    Assert-Equal 'org.json deleted after the read, with -IfMatch: exit 2' '2' $gone.Exit $gone.All
    Assert-True '  says the file changed, once' (([regex]::Matches($gone.All, [regex]::Escape('org.json changed since you read it; reload and try again.'))).Count -eq 1) $gone.All
    Assert-True '  and leaves no temp file' (@(Get-ChildItem -LiteralPath $hubDir -Filter '*.p20tmp' -Force).Count -eq 0)

    # Refusals: exit 2, the sentence once, nothing written.
    $seatRefusals = [ordered]@{
        '-Model on the owner''s seat'      = @('tkStaff -Seat owner.owner -Model opus', "The owner's seat takes -Person and -Portrait only: -Model does not go on it, because the owner is a person, never a model.")
        '-Session on the owner''s seat'    = @('tkStaff -Seat owner.owner -Session x', "The owner's seat takes -Person and -Portrait only: -Session does not go on it.")
        'an empty owner'                   = @("tkStaff -Seat owner.owner -Person ''", "-Person needs a name: the owner's seat always has a person, in your own words.")
        'a model not in the map'           = @('tkStaff -Seat pm.pm -Model gpt-9', "-Model 'gpt-9' is not a model id or a family in Config/models.json. Families: ")
        '-Space on a seat that is no team lead''s' = @('tkStaff -Seat pm.pm -Space demo', "-Space is for a team lead's seat, and 'pm.pm' is a PM's: its position's role is not team-lead.prompt.md.")
        'a Space nobody declared'          = @('tkStaff -Seat team-lead.demo -Space nope', "-Space 'nope' is not a Space the hub declares. Spaces: ")
        'a seat the tree does not have'    = @('tkStaff -Seat pm.nope -Model opus', "'pm.nope' is not a seat of the tree 'mine'. Seats: owner.owner, ")
        'a position nobody has, with no dot' = @('tkStaff -Seat nope -Model opus', "'nope' is not a seat of the tree 'mine'. A seat is named <position>.<seat>, or <position> where the position has one seat.")
        'a short address for an office of two seats' = @('tkStaff -Seat team-lead -Model opus', "'team-lead' is a position of 2 seats in the tree 'mine', so it does not say which. Its seats: team-lead.demo, team-lead.github-demo.")
        'a short address for a pool'       = @('tkStaff -Seat builder -Model opus', "'builder' is a pool in the tree 'mine': a position with no seats, so there is no seat to staff.")
        'a pool has no seat'               = @('tkStaff -Seat builder.builder -Model opus', "'builder.builder' is not a seat of the tree 'mine'.")
        'vacating the owner''s seat'       = @('tkStaff -Seat owner.owner -Vacate', "The owner's seat cannot be vacated: the owner is a person, and the seat always has one.")
        'vacating the owner by its short address' = @('tkStaff -Seat owner -Vacate', "The owner's seat cannot be vacated: the owner is a person, and the seat always has one.")
        '-Vacate with -Model'              = @('tkStaff -Seat pm.pm -Vacate -Model opus', '-Vacate and -Model contradict each other: -Vacate takes the seat''s model and session away, and -Model sets one.')
        '-Vacate with -Person'             = @('tkStaff -Seat pm.pm -Vacate -Person Kim', '-Vacate and -Person contradict each other: -Vacate keeps the seat''s person, and -Person changes it.')
        '-Vacate with -Session'            = @('tkStaff -Seat pm.pm -Vacate -Session desk-one', '-Vacate and -Session contradict each other: -Vacate takes the seat''s model and session away, and -Session sets one.')
        '-Vacate with an empty -Session'   = @("tkStaff -Seat pm.pm -Vacate -Session ''", '-Vacate and -Session contradict each other: -Vacate takes the seat''s model and session away, and -Session sets one.')
        '-Vacate with -Merges'             = @('tkStaff -Seat pm.pm -Vacate -Merges', '-Vacate takes away the model and the session and changes nothing else, so -Merges does not go with it.')
        '-Vacate with -RoleTitle'          = @('tkStaff -Seat pm.pm -Vacate -RoleTitle Lead', '-Vacate takes away the model and the session and changes nothing else, so -RoleTitle does not go with it.')
        '-Vacate without -Seat'            = @('tkStaff -Activate hq -Vacate', '-Vacate goes with -Seat: it changes the seat -Seat names.')
        'a tree the file does not have'    = @('tkStaff -Seat pm.pm -Tree nope -Model opus', "-Tree names 'nope', which is not a tree in org.json. Trees: mine, hq.")
        'nothing to change'                = @('tkStaff -Seat pm.pm', "Nothing to change in 'pm.pm': give -Model, -Person, -Session, -Space, -RoleName, -RoleTitle, -Merges, -Portrait or -Vacate.")
        'an -IfMatch that is no hash'      = @('tkStaff -Seat pm.pm -Model opus -IfMatch abc', "-IfMatch 'abc' is not a SHA-256: 64 hex digits")
        'a role file nobody has'           = @('tkStaff -Seat pm.pm -RoleName nope.prompt.md', "names the prompt 'nope.prompt.md', which is not a file in")
        '-Seat with -Preset'               = @('tkStaff -Seat pm.pm -Preset S', '-Seat does not go with -Preset: it edits one seat of a tree that is already saved.')
        '-Seat with -Activate'             = @('tkStaff -Seat pm.pm -Activate', '-Seat does not go with -Activate: it edits one seat of a tree that is already saved.')
        '-Model without -Seat'             = @('tkStaff -Activate hq -Model opus', '-Model goes with -Seat: it changes the seat -Seat names.')
        '-Merges:$false without -Seat'     = @('tkStaff -Activate hq -Merges:$false', '-Merges goes with -Seat: it changes the seat -Seat names.')
        '-Merges:$false on the owner''s seat' = @('tkStaff -Seat owner.owner -Merges:$false', "The owner's seat takes -Person and -Portrait only: -Merges does not go on it.")
        '-Owner with -Seat'                = @('tkStaff -Seat pm.pm -Owner Sam', '-Owner goes with -Preset: it fills the tree -Preset adds.')
    }
    foreach ($name in $seatRefusals.Keys) {
        $before = Get-OrgBytes
        $ran = Invoke-OrgChart "$($seatRefusals[$name][0]) 3>`$null"
        Assert-Equal "Staff -Seat refused ($name): exit 2" '2' $ran.Exit $ran.All
        Assert-True "  says why, once" (([regex]::Matches($ran.All, [regex]::Escape($seatRefusals[$name][1]))).Count -eq 1) $ran.All
        Assert-True "  and writes nothing" (Test-SameBytes $before (Get-OrgBytes))
    }
    # A declared Space is taken.
    $spaced = Invoke-OrgChart "tkStaff -Seat team-lead.demo -Space github-demo 3>`$null"
    Assert-True 'a Space the hub declares is the seat''s' ($spaced.Exit -eq '0' -and @(@(Get-OrgSeat (Get-OrgTree (Read-Org) 'mine') 'team-lead') | Where-Object { $_.id -eq 'demo' })[0].space -eq 'github-demo') $spaced.All
    # An edited CRLF file stays CRLF, and a hand-made key survives a seat's edit.
    $crlf = [System.IO.File]::ReadAllText($orgPath).Replace("`r`n", "`n").Replace("`"id`": `"mine`",", "`"id`": `"mine`",`n      `"colour`": `"teal`",").Replace("`n", "`r`n")
    [System.IO.File]::WriteAllText($orgPath, $crlf, $utf8)
    $kept = Invoke-OrgChart "tkStaff -Seat intern.intern -Model sonnet 3>`$null"
    $keptText = [System.IO.File]::ReadAllText($orgPath)
    Assert-True 'a seat''s edit of a CRLF file: CRLF kept, no bare LF, the hand-made key kept' (
        $kept.Exit -eq '0' -and $keptText.Contains("`r`n") -and -not ($keptText.Replace("`r`n", '').Contains("`n")) -and (Get-OrgTree (Read-Org) 'mine').colour -eq 'teal') $kept.All
    $keptBytes = Get-OrgBytes
    Assert-True '  and the bytes are UTF-8 with no BOM' (-not ($keptBytes[0] -eq 0xEF -and $keptBytes[1] -eq 0xBB -and $keptBytes[2] -eq 0xBF))


    # -- 7. Staff -Seat: what the review asked of it -------------------------------------
    Write-Host ""
    Write-Host "-- Staff -Seat: etag, change line, control characters, layout --" -ForegroundColor Cyan
    function Get-ChangeLine([string]$All, [string]$SeatName) {
        $m = [regex]::Match($All, "(?m)^$([regex]::Escape($SeatName)): (.*) -> (.*)$")
        if (-not $m.Success) { return $null }
        return @($m.Groups[1].Value.TrimEnd("`r"), $m.Groups[2].Value.TrimEnd("`r"))
    }

    # The etag rows both halves assert (Tests/fixtures/org/etag.json): -IfMatch takes the row's
    # hash for the row's bytes, and refuses any other row's.
    $etagTable = Read-Fixture 'etag.json' | ConvertFrom-Json
    $etagRows = @($etagTable.rows)
    foreach ($row in $etagRows) {
        $text = ([string]$etagTable.text).Replace("`r`n", "`n")
        if ($row.trailingNewline) { $text += "`n" }
        if ($row.lineEnding -eq 'crlf') { $text = $text.Replace("`n", "`r`n") }
        $bytes = New-Object System.Collections.Generic.List[byte]
        if ($row.bom) { $bytes.AddRange([byte[]](0xEF, 0xBB, 0xBF)) }
        $bytes.AddRange($utf8.GetBytes($text))
        [System.IO.File]::WriteAllBytes($orgPath, $bytes.ToArray())
        Assert-Equal "etag ($($row.name)): the fixture's hash is the SHA-256 of the row's bytes" $row.sha256 (Get-OrgHash)
        $other = @($etagRows | Where-Object { $_.name -ne $row.name })[0].sha256
        $took = Invoke-OrgChart "tkStaff -Seat owner.owner -Person Kim -IfMatch $($row.sha256) -WhatIf 3>`$null"
        Assert-Equal "  -IfMatch with it: exit 0" '0' $took.Exit $took.All
        $wrong = Invoke-OrgChart "tkStaff -Seat owner.owner -Person Kim -IfMatch $other 3>`$null"
        Assert-True "  -IfMatch with another row's hash: exit 2, changed since you read it" ($wrong.Exit -eq '2' -and $wrong.All.Contains('changed since you read it')) $wrong.All
        if ($row.bom -or $row.lineEnding -eq 'crlf') {
            $wrote = Invoke-OrgChart "tkStaff -Seat owner.owner -Person Kim -IfMatch $($row.sha256) 3>`$null"
            $after = [System.IO.File]::ReadAllBytes($orgPath)
            $afterText = [System.Text.Encoding]::UTF8.GetString($after)
            Assert-True "  an edit writes no BOM (the card byte contract) and keeps the line ending" (
                $wrote.Exit -eq '0' -and -not ($after[0] -eq 0xEF -and $after[1] -eq 0xBB -and $after[2] -eq 0xBF) -and
                ($afterText.Contains("`r`n") -eq ($row.lineEnding -eq 'crlf'))) $wrote.All
        }
    }

    # -IfMatch with no file: the no-file refusal comes first.
    Remove-Item -LiteralPath $orgPath -Force
    $gone = Invoke-OrgChart "tkStaff -Seat owner.owner -Person Kim -IfMatch $('0' * 64) 3>`$null"
    Assert-True '-IfMatch with no org.json: exit 2, says there is no file, not that it changed' (
        $gone.Exit -eq '2' -and $gone.All.Contains('There is no org.json in the hub, so there is no seat to staff.') -and -not $gone.All.Contains('changed since')) $gone.All

    # The change line shows every field the verb can set.
    Copy-Item (Join-Path $pkgRoot 'samples/hub/org.json') $orgPath -Force
    $withOwn = Read-Org
    foreach ($seatObj in @(@($withOwn.trees[0].positions | Where-Object { $_.id -eq 'team-lead' })[0].seats)) {
        if ($seatObj.id -eq 'demo') { $seatObj | Add-Member -NotePropertyName roleTitle -NotePropertyValue 'Demo lead' }
    }
    [System.IO.File]::WriteAllText($orgPath, ($withOwn | ConvertTo-Json -Depth 20), $utf8)
    $lineRows = @(
        @{ Field = 'model';      Seat = 'pm.pm';          Args = '-Model sonnet';            Want = $idOf.sonnet }
        @{ Field = 'person';     Seat = 'pm.pm';          Args = '-Person Kim';              Want = 'Kim' }
        @{ Field = 'session';    Seat = 'pm.pm';          Args = '-Session desk-pm';         Want = '(desk-pm)' }
        @{ Field = 'space';      Seat = 'team-lead.demo'; Args = '-Space github-demo';       Want = '[github-demo]' }
        @{ Field = 'role name';  Seat = 'pm.pm';          Args = '-RoleName intern.prompt.md'; Want = 'intern.prompt.md' }
        @{ Field = 'role title'; Seat = 'team-lead.demo'; Args = "-RoleTitle 'Team captain'"; Want = 'Team captain' }
        @{ Field = 'merges';     Seat = 'pm.pm';          Args = '-Merges';                  Want = "$dot merges" }
    )
    foreach ($row in $lineRows) {
        $ran = Invoke-OrgChart "tkStaff -Seat $($row.Seat) $($row.Args) 3>`$null"
        $pair = Get-ChangeLine $ran.All $row.Seat
        Assert-True "the change line shows a change of $($row.Field): before and after differ, the new value in the after" (
            $ran.Exit -eq '0' -and $pair -and $pair[0] -cne $pair[1] -and $pair[1].Contains($row.Want) -and -not $pair[0].Contains($row.Want)) $ran.All
    }

    # A typed value with a control character is refused, naming the field.
    $controls = @(
        @{ Name = 'a newline'; Expr = '"a$([char]10)b"' }
        @{ Name = 'a tab'; Expr = '"a$([char]9)b"' }
        @{ Name = 'another control character'; Expr = '"a$([char]1)b"' }
    )
    $fields = @(
        @{ Switch = 'Person'; Seat = 'owner.owner' }
        @{ Switch = 'Session'; Seat = 'pm.pm' }
        @{ Switch = 'RoleTitle'; Seat = 'pm.pm' }
    )
    foreach ($f in $fields) {
        foreach ($c in $controls) {
            $before = Get-OrgBytes
            $ran = Invoke-OrgChart "tkStaff -Seat $($f.Seat) -$($f.Switch) $($c.Expr) 3>`$null"
            Assert-True "-$($f.Switch) with $($c.Name): exit 2, naming the field, nothing written" (
                $ran.Exit -eq '2' -and $ran.All.Contains("-$($f.Switch) holds a control character") -and (Test-SameBytes $before (Get-OrgBytes))) $ran.All
        }
    }

    # Every character the binder reads as a dash, quoted, is a name.
    foreach ($code in @(0x2D, 0x2013, 0x2014, 0x2015)) {
        $ran = Invoke-OrgChart "tkStaff -Seat owner.owner -Person ([string][char]$code + 'WhatIf') 3>`$null"
        Assert-True ("a name that starts with U+{0:X4}, quoted, is the owner's name" -f $code) (
            $ran.Exit -eq '0' -and (Get-OrgSeat (Get-OrgTree (Read-Org) 'mine') 'owner')[0].person -ceq ([string][char]$code + 'WhatIf')) $ran.All
    }

    # The writer owns the layout: a hand-formatted file comes back in the writer's, with every
    # key, note, tree and order kept; a second identical edit writes nothing.
    $handText = "{ `"_note`": `"mine`", `"activeTree`": `"mine`", `"zKey`": 1,`n  `"trees`": [ { `"id`": `"mine`", `"_tree`": `"x`", `"positions`": [`n" +
        "    { `"id`": `"owner`", `"title`": `"Owner`", `"seats`": [ { `"id`": `"owner`", `"person`": `"You`", `"badge`": 2 } ] },`n" +
        "    { `"id`": `"pm`", `"title`": `"PM`", `"reportsTo`": `"owner`", `"budget`": 3, `"seats`": [ { `"_s`": `"n`", `"id`": `"pm`", `"model`": `"opus`" } ] }`n" +
        "  ], `"colour`": `"teal`" } ] }`n"
    [System.IO.File]::WriteAllText($orgPath, $handText, $utf8)
    function Get-KeyPaths($Value, [string]$At = '$') {
        $out = New-Object System.Collections.Generic.List[string]
        if ($Value -is [System.Management.Automation.PSCustomObject]) {
            foreach ($prop in $Value.PSObject.Properties) { $out.Add("$At.$($prop.Name)"); foreach ($x in (Get-KeyPaths $prop.Value "$At.$($prop.Name)")) { $out.Add($x) } }
        }
        elseif ($Value -is [System.Array]) { for ($i = 0; $i -lt $Value.Count; $i++) { foreach ($x in (Get-KeyPaths $Value[$i] "$At[$i]")) { $out.Add($x) } } }
        return , @($out.ToArray())
    }
    $keysBefore = (Get-KeyPaths ($handText | ConvertFrom-Json)) -join '|'
    $laid = Invoke-OrgChart "tkStaff -Seat pm.pm -Session desk-pm 3>`$null"
    $laidDoc = Read-Org
    $keysAfter = (Get-KeyPaths $laidDoc) -join '|'
    Assert-True 'the first -Seat edit of a hand-formatted file: exit 0, in the writer''s layout' ($laid.Exit -eq '0' -and [System.IO.File]::ReadAllText($orgPath).Contains("`n  `"trees`": [`n    {")) $laid.All
    Assert-Equal '  every key and note kept, in its order, and only the session added' ($keysBefore.Replace('$.trees[0].positions[1].seats[0].model', '$.trees[0].positions[1].seats[0].model|$.trees[0].positions[1].seats[0].session')) $keysAfter
    Assert-Equal '  the notes and unknown keys hold their values' 'mine|x|n|2|3|teal|1' ("$($laidDoc._note)|$($laidDoc.trees[0]._tree)|$($laidDoc.trees[0].positions[1].seats[0]._s)|$($laidDoc.trees[0].positions[0].seats[0].badge)|$($laidDoc.trees[0].positions[1].budget)|$($laidDoc.trees[0].colour)|$($laidDoc.zKey)")
    $before = Get-OrgBytes
    $again = Invoke-OrgChart "tkStaff -Seat pm.pm -Session desk-pm 3>`$null"
    Assert-True '  the same edit again writes nothing' ($again.Exit -eq '0' -and $again.All.Contains('nothing changed') -and (Test-SameBytes $before (Get-OrgBytes))) $again.All

    # -- 8. Staff -Seat -Vacate, the short address, a dash-led address -------------------
    Write-Host ""
    Write-Host "-- Staff -Seat -Vacate and the short address, typed ----" -ForegroundColor Cyan
    # A seat with every key the writer knows and two it does not, in the writer's layout,
    # the model and the session in the middle of it; a person's seat beside it.
    $full = [ordered]@{
        activeTree = 'mine'
        trees      = @([ordered]@{
                id = 'mine'; title = 'Vacate'; activatedAt = '2026-01-02'
                positions = @(
                    [ordered]@{ id = 'owner'; title = 'Owner'; seats = @([ordered]@{ id = 'owner'; person = 'Sam' }) }
                    [ordered]@{ id = 'lead'; title = 'Team lead'; prompt = 'team-lead.prompt.md'; reportsTo = 'owner'; seats = @(
                            [ordered]@{ _s = 'a note'; id = 'alpha'; roleTitle = 'Alpha lead'; model = $idOf.opus; badge = 7; session = 'desk-one'; space = 'github-demo'; merges = $true; person = 'Kim' }
                            [ordered]@{ id = 'beta'; model = $idOf.opus }
                        ) }
                    [ordered]@{ id = 'vp-product'; title = 'VP of product'; prompt = 'vp-of-product.prompt.md'; reportsTo = 'owner'; seats = @([ordered]@{ id = 'vp-product'; model = $idOf.opus; session = 'desk-two'; merges = $true }) }
                    [ordered]@{ id = 'builder'; title = 'Builder'; reportsTo = 'lead'; defaultModel = 'sonnet'; seats = @() }
                )
            })
    }
    $fullText = (ConvertTo-P20ConfigJson $full) + "`n"
    [System.IO.File]::WriteAllBytes($orgPath, $utf8.GetBytes($fullText))
    $before = Get-OrgBytes
    $vacDry = Invoke-OrgChart "tkStaff -Seat lead.alpha -Vacate -WhatIf 3>`$null"
    Assert-True '-Vacate -WhatIf: exit 0, says what it would do, writes nothing' (
        $vacDry.Exit -eq '0' -and $vacDry.All.Contains('What if:') -and (Test-SameBytes $before (Get-OrgBytes))) $vacDry.All
    $vac = Invoke-OrgChart "tkStaff -Seat lead.alpha -Vacate 3>`$null"
    Assert-Equal '-Vacate: exit 0' '0' $vac.Exit $vac.All
    Assert-True '  one change line: the model and the session gone, the person, Space and merge kept' (
        $vac.All.Contains("lead.alpha: Alpha lead (Team lead) $dot $($idOf.opus), Kim [github-demo] (desk-one) $dot merges -> Alpha lead (Team lead) $dot Kim [github-demo] $dot merges")) $vac.All
    $wantFull = [ordered]@{ activeTree = 'mine'; trees = @($full.trees[0]) }
    $alphaWant = $full.trees[0].positions[1].seats[0]
    $alphaWant.Remove('model'); $alphaWant.Remove('session')
    $wantText = (ConvertTo-P20ConfigJson $wantFull) + "`n"
    Assert-Equal '  the file: every key but the model and the session, byte for byte in the writer''s layout' $wantText ([System.IO.File]::ReadAllText($orgPath))
    $linesGone = @(Compare-Object @($fullText -split "`n") @(([System.IO.File]::ReadAllText($orgPath)) -split "`n") | Where-Object { $_.SideIndicator -eq '<=' } | ForEach-Object { $_.InputObject.Trim() } | Sort-Object)
    Assert-Equal '  and the two lines taken away are those two' ("`"model`": `"$($idOf.opus)`",|`"session`": `"desk-one`",") ($linesGone -join '|')
    $before = Get-OrgBytes
    $vacAgain = Invoke-OrgChart "tkStaff -Seat lead.alpha -Vacate 3>`$null"
    Assert-True '-Vacate on a seat with no model and no session: exit 0, nothing written' (
        $vacAgain.Exit -eq '0' -and $vacAgain.All.Contains('nothing changed, so nothing was written') -and (Test-SameBytes $before (Get-OrgBytes))) $vacAgain.All
    $chartAfter = Invoke-OrgChart "'BEGIN:text'; tkOrgChart; 'END:text'"
    $chartText = Get-Section $chartAfter.All 'text'
    Assert-True '  OrgChart: the person keeps the seat staffed, and the count says so' (
        $chartText.Contains("  Alpha lead $dot Kim [github-demo] $dot merges") -and $chartText.Contains("`nstaffed: 4 of 4")) $chartText

    # -IfMatch with -Vacate: a stale hash is refused; the file's own hash, by the short address, vacates.
    $stale = '0' * 64
    $before = Get-OrgBytes
    $vacStale = Invoke-OrgChart "tkStaff -Seat vp-product -Vacate -IfMatch $stale 3>`$null"
    Assert-True '-Vacate -IfMatch with a stale hash: exit 2, changed since, nothing written' (
        $vacStale.Exit -eq '2' -and $vacStale.All.Contains('changed since you read it') -and (Test-SameBytes $before (Get-OrgBytes))) $vacStale.All
    $vacShort = Invoke-OrgChart "tkStaff -Seat vp-product -Vacate -IfMatch $(Get-OrgHash) 3>`$null"
    Assert-True '-Vacate by the short address, with the file''s hash: exit 0, the change line names the whole address' (
        $vacShort.Exit -eq '0' -and $vacShort.All.Contains("vp-product.vp-product: VP of product $dot $($idOf.opus) (desk-two) $dot merges -> VP of product $dot vacant $dot merges")) $vacShort.All
    $vpSeat = (Get-OrgSeat (Get-OrgTree (Read-Org) 'mine') 'vp-product')[0]
    Assert-True '  the seat keeps its merge and loses its model and session' ($vpSeat.merges -eq $true -and -not $vpSeat.PSObject.Properties['model'] -and -not $vpSeat.PSObject.Properties['session'])
    $chartAfter = Invoke-OrgChart "'BEGIN:text'; tkOrgChart; 'END:text'"
    Assert-True '  OrgChart says vacant, and counts it' ((Get-Section $chartAfter.All 'text').Contains("VP of product $dot vacant $dot merges") -and (Get-Section $chartAfter.All 'text').Contains("`nstaffed: 3 of 4")) $chartAfter.All

    # The short address staffs too, and <position>.<seat> works as before.
    $short = Invoke-OrgChart "tkStaff -Seat vp-product -Model fable -Session desk-two 3>`$null"
    Assert-True 'the short address, where the position has one seat: exit 0, staffed' (
        $short.Exit -eq '0' -and (Get-OrgSeat (Get-OrgTree (Read-Org) 'mine') 'vp-product')[0].model -eq $idOf.fable -and $short.All.Contains('vp-product.vp-product: ')) $short.All
    $long = Invoke-OrgChart "tkStaff -Seat lead.beta -Session desk-three 3>`$null"
    Assert-True 'the whole address still staffs a seat of an office of two' ($long.Exit -eq '0' -and @(@(Get-OrgSeat (Get-OrgTree (Read-Org) 'mine') 'lead') | Where-Object { $_.id -eq 'beta' })[0].session -eq 'desk-three') $long.All
    $before = Get-OrgBytes
    $several = Invoke-OrgChart "tkStaff -Seat lead -Vacate 3>`$null"
    Assert-True 'the short address of an office of two: exit 2, naming its seats, nothing written' (
        $several.Exit -eq '2' -and $several.All.Contains('Its seats: lead.alpha, lead.beta.') -and (Test-SameBytes $before (Get-OrgBytes))) $several.All

    # -Vacate:$false is -Vacate absent: alone, nothing to change; beside a change, no contradiction.
    $before = Get-OrgBytes
    $vacFalse = Invoke-OrgChart "tkStaff -Seat lead.beta -Vacate:`$false 3>`$null"
    Assert-True '-Vacate:$false alone: exit 2, nothing to change, nothing written' (
        $vacFalse.Exit -eq '2' -and $vacFalse.All.Contains("Nothing to change in 'lead.beta': give -Model, -Person, -Session, -Space, -RoleName, -RoleTitle, -Merges, -Portrait or -Vacate.") -and (Test-SameBytes $before (Get-OrgBytes))) $vacFalse.All
    $vacFalseSet = Invoke-OrgChart "tkStaff -Seat lead.beta -Session desk-four -Vacate:`$false 3>`$null"
    Assert-True '-Vacate:$false beside -Session: the session is set, no contradiction' (
        $vacFalseSet.Exit -eq '0' -and @(@(Get-OrgSeat (Get-OrgTree (Read-Org) 'mine') 'lead') | Where-Object { $_.id -eq 'beta' })[0].session -eq 'desk-four') $vacFalseSet.All
    $vacFalseOff = Invoke-OrgChart "tkStaff -Activate mine -Vacate:`$false 3>`$null"
    Assert-True '-Vacate:$false without -Seat is no seat switch: -Activate answers as it would alone' (
        $vacFalseOff.Exit -eq '0' -and -not $vacFalseOff.All.Contains('-Vacate goes with -Seat')) $vacFalseOff.All
    # -Merges:$false is a change, not a switch absent: on a seat without the flag it changes nothing.
    $before = Get-OrgBytes
    $mergesFalse = Invoke-OrgChart "tkStaff -Seat lead.beta -Merges:`$false 3>`$null"
    Assert-True '-Merges:$false on a seat without the merge: exit 0, nothing changed, nothing written' (
        $mergesFalse.Exit -eq '0' -and $mergesFalse.All.Contains('nothing changed, so nothing was written') -and (Test-SameBytes $before (Get-OrgBytes))) $mergesFalse.All
    $mergesFalseVacate = Invoke-OrgChart "tkStaff -Seat lead.beta -Vacate -Merges:`$false 3>`$null"
    Assert-True '-Merges:$false beside -Vacate is a second change: exit 2, nothing written' (
        $mergesFalseVacate.Exit -eq '2' -and $mergesFalseVacate.All.Contains('so -Merges does not go with it') -and (Test-SameBytes $before (Get-OrgBytes))) $mergesFalseVacate.All

    # -- One seat merges (docs/hub/org.md, "The merge: one seat") ---------------------------
    # The tree here has two merging seats: lead.alpha and vp-product.vp-product.
    $two = Invoke-OrgChart "'BEGIN:text'; tkOrgChart 3>`$null; 'END:text'; 'BEGIN:json'; tkOrgChart -AsJson 3>`$null; 'END:json'"
    $twoText = Get-Section $two.All 'text'
    $twoWarning = "Warning: 2 seats in the tree 'mine' hold the merge (lead.alpha and vp-product.vp-product), and an org has exactly one: Staff -Seat <position>.<seat> -Merges moves it to one."
    Assert-True 'two merging seats: OrgChart ends with the warning, naming both' ($two.Exit -eq '0' -and $twoText.EndsWith("`nstaffed: 4 of 4`n$twoWarning")) $twoText
    $twoJson = (Get-Section $two.All 'json') | ConvertFrom-Json
    Assert-True '  and -AsJson carries the seats and the sentence' (
        (@($twoJson.tree.merging) -join ',') -ceq 'lead.alpha,vp-product.vp-product' -and ('Warning: ' + $twoJson.tree.mergingWarning) -ceq $twoWarning) (Get-Section $two.All 'json')

    # -WhatIf shows the move, from -> to, and writes nothing.
    $before = Get-OrgBytes
    $moveDry = Invoke-OrgChart "tkStaff -Seat lead.beta -Merges -WhatIf 3>`$null"
    Assert-True '-Merges -WhatIf: exit 0, the seat gaining it and the seats losing it, nothing written' (
        $moveDry.Exit -eq '0' -and $moveDry.All.Contains("What if: Staff would write $orgPath. lead.beta: Team lead $dot $($idOf.opus) (desk-four) -> Team lead $dot $($idOf.opus) (desk-four) $dot merges (the merge moved from lead.alpha and vp-product.vp-product)") -and -not $moveDry.All.Contains('Warning:') -and (Test-SameBytes $before (Get-OrgBytes))) $moveDry.All

    # Two -> one with Staff alone.
    $toOne = Invoke-OrgChart "tkStaff -Seat vp-product -Merges 3>`$null; 'BEGIN:text'; tkOrgChart; 'END:text'"
    $mineNow = Get-OrgTree (Read-Org) 'mine'
    Assert-True 'two -> one: -Merges on one of them moves the flag off the other, naming it' (
        $toOne.Exit -eq '0' -and $toOne.All.Contains("vp-product.vp-product: VP of product $dot $($idOf.fable) (desk-two) $dot merges -> VP of product $dot $($idOf.fable) (desk-two) $dot merges (the merge moved from lead.alpha)") -and -not $toOne.All.Contains('Warning:')) $toOne.All
    Assert-True '  the file: merges on the VP of product''s seat alone, the key gone from lead.alpha' (
        (Get-OrgSeat $mineNow 'vp-product')[0].merges -eq $true -and -not @(@(Get-OrgSeat $mineNow 'lead') | Where-Object { $_.id -eq 'alpha' })[0].PSObject.Properties['merges'])
    Assert-True '  and OrgChart ends with the count, no warning' ((Get-Section $toOne.All 'text').EndsWith("`nstaffed: 4 of 4")) (Get-Section $toOne.All 'text')
    $before = Get-OrgBytes
    $holds = Invoke-OrgChart "tkStaff -Seat vp-product -Merges 3>`$null"
    Assert-True '  the seat that already holds it alone: nothing changed, nothing written' ($holds.Exit -eq '0' -and $holds.All.Contains('nothing changed, so nothing was written') -and (Test-SameBytes $before (Get-OrgBytes))) $holds.All

    # One -> zero: allowed, and the write prints OrgChart's warning right after its change line.
    $zeroWarning = "Warning: No seat in the tree 'mine' holds the merge, and an org has exactly one: Staff -Seat <position>.<seat> -Merges gives it to one."
    $before = Get-OrgBytes
    $offDry = Invoke-OrgChart "tkStaff -Seat vp-product -Merges:`$false -WhatIf 3>`$null"
    $offDryLines = @($offDry.All -split "`r?`n")
    $offDryAt = [array]::IndexOf($offDryLines, @($offDryLines | Where-Object { $_.StartsWith('What if: ') })[0])
    Assert-True '-Merges:$false -WhatIf: the change and then the warning, nothing written' (
        $offDry.Exit -eq '0' -and $offDryAt -ge 0 -and $offDryLines[$offDryAt + 1] -ceq $zeroWarning -and (Test-SameBytes $before (Get-OrgBytes))) $offDry.All
    $off = Invoke-OrgChart "tkStaff -Seat vp-product -Merges:`$false 3>`$null; 'BEGIN:text'; tkOrgChart; 'END:text'"
    $offLines = @($off.All -split "`r?`n")
    $changeAt = [array]::IndexOf($offLines, "vp-product.vp-product: VP of product $dot $($idOf.fable) (desk-two) $dot merges -> VP of product $dot $($idOf.fable) (desk-two)")
    Assert-True '-Merges:$false takes the flag off: exit 0, the change line, then the warning on the next line' (
        $off.Exit -eq '0' -and $changeAt -ge 0 -and $offLines[$changeAt + 1] -ceq $zeroWarning) $off.All
    Assert-True '  the key is gone from the seat' (-not (Get-OrgSeat (Get-OrgTree (Read-Org) 'mine') 'vp-product')[0].PSObject.Properties['merges'])
    Assert-True '  and the warning is the one OrgChart prints, word for word' ((Get-Section $off.All 'text').EndsWith("`nstaffed: 4 of 4`n$zeroWarning")) (Get-Section $off.All 'text')
    $quiet = Invoke-OrgChart "tkStaff -Seat lead.beta -Session desk-five 3>`$null"
    Assert-True '  any write that leaves the tree with none says so too' ($quiet.Exit -eq '0' -and $quiet.All.Contains($zeroWarning)) $quiet.All

    # Zero -> one with Staff alone: a stand-in covering takes the flag, and gives it back the same way.
    $cover = Invoke-OrgChart "tkStaff -Seat lead.beta -Merges 3>`$null"
    Assert-True 'zero -> one: -Merges gives the seat the merge, with no warning and nothing moved' (
        $cover.Exit -eq '0' -and $cover.All.Contains("$dot merges") -and -not $cover.All.Contains('moved from') -and -not $cover.All.Contains('Warning:')) $cover.All
    $back = Invoke-OrgChart "tkStaff -Seat vp-product -Merges 3>`$null"
    $mineNow = Get-OrgTree (Read-Org) 'mine'
    Assert-True '  and given back: the flag moves home, off the seat that covered' (
        $back.Exit -eq '0' -and $back.All.Contains('(the merge moved from lead.beta)') -and (Get-OrgSeat $mineNow 'vp-product')[0].merges -eq $true -and -not @(@(Get-OrgSeat $mineNow 'lead') | Where-Object { $_.id -eq 'beta' })[0].PSObject.Properties['merges']) $back.All

    # -Activate of a tree with no merging seat: the warning right after the change line, -WhatIf's too.
    [System.IO.File]::WriteAllText($orgPath, '{"activeTree":"a","trees":[{"id":"a","positions":[{"id":"root","seats":[{"id":"root","person":"Sam"}]},{"id":"vp","reportsTo":"root","seats":[{"id":"vp","model":"opus","merges":true}]}]},{"id":"b","positions":[{"id":"root","seats":[{"id":"root","person":"Sam"}]},{"id":"vp","reportsTo":"root","seats":[{"id":"vp","model":"opus"}]}]}]}', $utf8)
    $bWarning = "Warning: No seat in the tree 'b' holds the merge, and an org has exactly one: Staff -Seat <position>.<seat> -Merges gives it to one."
    $before = Get-OrgBytes
    $actDry = Invoke-OrgChart "tkStaff -Activate b -WhatIf 3>`$null"
    $actDryLines = @($actDry.All -split "`r?`n")
    $actDryAt = [array]::IndexOf($actDryLines, "What if: Staff would write $orgPath. 'b' is now the tree in use.")
    Assert-True '-Activate -WhatIf of a tree with no merging seat: the change, then the warning, nothing written' (
        $actDry.Exit -eq '0' -and $actDryAt -ge 0 -and $actDryLines[$actDryAt + 1] -ceq $bWarning -and (Test-SameBytes $before (Get-OrgBytes))) $actDry.All
    $act = Invoke-OrgChart "tkStaff -Activate b 3>`$null"
    $actLines = @($act.All -split "`r?`n")
    $actAt = [array]::IndexOf($actLines, "'b' is now the tree in use.")
    Assert-True '-Activate of a tree with no merging seat: exit 0, the change line, then the warning' (
        $act.Exit -eq '0' -and $actAt -ge 0 -and $actLines[$actAt + 1] -ceq $bWarning -and (Read-Org).activeTree -ceq 'b') $act.All

    # Dotted ids: the change line names the position and the seat as resolved, each quoted
    # where either id holds a dot, plain <position>.<seat> where neither does.
    $dotted = [ordered]@{
        trees = @([ordered]@{
                id = 'dots'
                positions = @(
                    [ordered]@{ id = 'owner'; seats = @([ordered]@{ id = 'owner'; person = 'Sam' }) }
                    [ordered]@{ id = 'x'; reportsTo = 'owner'; seats = @([ordered]@{ id = 'y' }) }
                    [ordered]@{ id = 'x.y'; reportsTo = 'owner'; seats = @([ordered]@{ id = 'z' }) }
                    [ordered]@{ id = 'a.b'; reportsTo = 'owner'; seats = @([ordered]@{ id = 'only' }) }
                    [ordered]@{ id = 'p'; reportsTo = 'owner'; seats = @([ordered]@{ id = 'q.r' }) }
                )
            })
    }
    [System.IO.File]::WriteAllBytes($orgPath, $utf8.GetBytes((ConvertTo-P20ConfigJson $dotted) + "`n"))
    $dotRows = @(
        @{ Address = 'x.y'; Want = 'x.y: '; Position = 'x'; Seat = 'y' }
        @{ Address = 'x.y.z'; Want = "'x.y'.'z': "; Position = 'x.y'; Seat = 'z' }
        @{ Address = 'a.b'; Want = "'a.b'.'only': "; Position = 'a.b'; Seat = 'only' }
        @{ Address = 'p.q.r'; Want = "'p'.'q.r': "; Position = 'p'; Seat = 'q.r' }
    )
    foreach ($row in $dotRows) {
        $ran = Invoke-OrgChart "tkStaff -Seat '$($row.Address)' -Session 'desk-$($row.Seat)' 3>`$null"
        $set = @(@(Get-OrgSeat (Get-OrgTree (Read-Org) 'dots') $row.Position) | Where-Object { $_.id -eq $row.Seat })[0].session
        Assert-True "the address '$($row.Address)': the change line starts $($row.Want.Trim()) and the seat it names is the one written" (
            $ran.Exit -eq '0' -and ($ran.All -split "`n" | Where-Object { $_.StartsWith($row.Want) }).Count -eq 1 -and $set -eq "desk-$($row.Seat)") $ran.All
    }
    $again = Invoke-OrgChart "tkStaff -Seat 'x.y.z' -Session 'desk-z' 3>`$null"
    Assert-True '  and the nothing-changed line names it the same way' ($again.All.Contains("'x.y'.'z': ") -and $again.All.Contains('nothing changed')) $again.All
    [System.IO.File]::WriteAllBytes($orgPath, $utf8.GetBytes($fullText))

    # An address that starts with a dash the binder reads: joined to -Seat it binds as the
    # address, names no seat, and is a stated refusal that writes nothing -- never a switch.
    foreach ($code in @(0x2D, 0x2013, 0x2014, 0x2015)) {
        $before = Get-OrgBytes
        $ran = Invoke-OrgChart "tkStaff -Seat:([string][char]$code + 'WhatIf') -Model opus 3>`$null"
        Assert-True ("an address that starts with U+{0:X4}: exit 2, not a seat, no What if, nothing written" -f $code) (
            $ran.Exit -eq '2' -and $ran.All.Contains("WhatIf' is not a seat of the tree 'mine'.") -and -not $ran.All.Contains('What if:') -and (Test-SameBytes $before (Get-OrgBytes))) $ran.All
    }
    $before = Get-OrgBytes
    $bare = Invoke-OrgChart "tkStaff -Seat -WhatIf -Model opus 3>`$null"
    Assert-True 'a bare -Seat -WhatIf: the binder refuses the missing address, no What if, nothing written' (
        $bare.All.Contains('Seat') -and -not $bare.All.Contains('What if:') -and (Test-SameBytes $before (Get-OrgBytes))) $bare.All

    # -- 9. Staff -Seat -Portrait: a seat's portrait ------------------------------------------
    # docs/hub/org.md, "A seat's portrait". One list (consts.json org.portraits), one rule
    # naming the seats that take one (org.portraitSeats), and one table both halves assert
    # (Tests/fixtures/org/portraits.json): its ids, and a row per seat kind.
    Write-Host ""
    Write-Host "-- Staff -Seat -Portrait, a seat's portrait, typed ----" -ForegroundColor Cyan
    $portraitTable = Read-Fixture 'portraits.json' | ConvertFrom-Json
    Assert-True 'the owner''s own face is not a portrait id: no key is the default' (@(Get-P20OrgPortraits) -notcontains 'owner')
    $candidates = @(@((Get-P20Consts).org.portraitCandidates) | ForEach-Object { [string]$_ })
    Assert-Equal 'the portraits are the people, then the candidates while listed' ((@(@((Get-P20Consts).org.portraits) + $candidates)) -join ',') (@(Get-P20OrgPortraits) -join ',')
    foreach ($row in @($portraitTable.ids)) {
        # A candidate row is a portrait exactly while org.portraitCandidates lists it.
        $wantValid = [bool]$row.valid
        if ($row.PSObject.Properties['candidate']) { $wantValid = $candidates -ccontains ([string]$row.value).Trim() }
        Assert-Equal "a portrait ('$($row.value)'): valid is $wantValid" $wantValid (Test-P20OrgPortrait ([string]$row.value))
    }
    Assert-True 'every listed id is a row of the table' (@(Get-P20OrgPortraits | Where-Object { $id = $_; -not @($portraitTable.ids | Where-Object { $_.value -ceq $id -and ($_.valid -or $_.PSObject.Properties['candidate']) }) }).Count -eq 0)

    # The seat rows: the rule, the reader and the verb, for every seat kind of the table's tree.
    $tableTreeText = ConvertTo-P20ConfigJson ([pscustomobject]@{ trees = @($portraitTable.tree) })
    function Get-PortraitTreeWith([string]$Address, [string]$Value) {
        $doc = $tableTreeText | ConvertFrom-Json
        foreach ($position in @($doc.trees[0].positions)) {
            foreach ($one in @($position.seats)) {
                if ("$($position.id).$($one.id)" -ceq $Address) { $one | Add-Member -NotePropertyName portrait -NotePropertyValue $Value }
            }
        }
        return (ConvertTo-P20ConfigJson $doc)
    }
    # The rule itself, over the rule each row gives: an entry and a role file matched exactly.
    foreach ($row in @($portraitTable.rules)) {
        Assert-Equal "the rule [$(@($row.rule) -join ',')] for a $(if ($row.isRoot) { 'root' } else { "'$($row.prompt)'" }) seat: takes is $($row.takes)" ([bool]$row.takes) (Test-P20OrgTakesPortrait -IsRoot ([bool]$row.isRoot) -Prompt ([string]$row.prompt) -Rule @($row.rule))
    }
    # The seats that take one in the table's tree, as the rows say: what a refusal names.
    # The seat rows run under the rule as consts.json states it, and again under a narrower one
    # (the table's narrow rows): -Prefix sets the narrower rule in the shell Staff runs in.
    $runSeatRows = {
        param($Rows, [string]$Prefix)
        $takingSeats = (@($Rows | Where-Object { $_.takes } | ForEach-Object { [string]$_.seat } | Select-Object -Unique) -join ', ')
        $rowsRun = 0
        [System.IO.File]::WriteAllBytes($orgPath, $utf8.GetBytes($tableTreeText + "`n"))
        foreach ($row in $Rows) {
            $rowsRun++
            # Each row stands alone: the table's tree, as the earlier rows found it.
            [System.IO.File]::WriteAllBytes($orgPath, $utf8.GetBytes($tableTreeText + "`n"))
            if ($row.PSObject.Properties['present']) {
                # A hand-written portrait the seat holds first: the reader says it once, with how to remove it.
                $presentText = Get-PortraitTreeWith $row.seat ([string]$row.present)
                [System.IO.File]::WriteAllBytes($orgPath, $utf8.GetBytes($presentText + "`n"))
                $strayRead = Read-P20OrgText -Text $presentText -PromptsRoot $hubDir -PackageRoot $pkgRoot
                if (-not $row.takes) {
                    Assert-True "  ($($row.kind)) the reader says the stray one once, naming how to remove it" (
                        @($strayRead.Warnings).Count -eq 1 -and @($strayRead.Warnings)[0].EndsWith("Staff -Seat $($row.seat) -Tree portraits -Portrait '' removes it.")) (@($strayRead.Warnings) -join ' ')
                }
            }
            $positionObj = @($portraitTable.tree.positions | Where-Object { $_.id -ceq ([string]$row.seat).Split('.')[0] })[0]
            $isRootRow = -not [string]$positionObj.reportsTo
            Assert-Equal "the rule ($($row.kind)): takes a portrait is $($row.takes)" ([bool]$row.takes) (Test-P20OrgTakesPortrait -IsRoot $isRootRow -Prompt ([string]$positionObj.prompt))
            if ($row.outcome -ne 'refused-pool' -and [string]$row.value) {
                $readRow = Read-P20OrgText -Text (Get-PortraitTreeWith $row.seat $row.value) -PromptsRoot $hubDir -PackageRoot $pkgRoot
                $served = @($readRow.Chart.tree.positions | ForEach-Object { $pos = $_; @($_.seats) | Where-Object { $_.Contains('portrait') } | ForEach-Object { "$($pos.id).$($_.id)=$($_['portrait'])" } })
                if ($row.outcome -eq 'written') {
                    Assert-True "  the reader serves it on that seat alone, with no word" (($served -join ',') -ceq "$($row.seat)=$($row.value)" -and @($readRow.Warnings).Count -eq 0) (($served -join ',') + ' ' + (@($readRow.Warnings) -join ' '))
                }
                else {
                    Assert-True "  the reader serves none, reads the file, and says it once" ($readRow.Status -eq 'ok' -and $served.Count -eq 0 -and @($readRow.Warnings).Count -eq 1) (@($readRow.Warnings) -join ' ')
                }
            }
            $before = Get-OrgBytes
            $ran = Invoke-OrgChart "$Prefix tkStaff -Seat $($row.seat) -Portrait '$($row.value)' 3>`$null"
            $seatNow = $null
            foreach ($position in @((Read-Org).trees[0].positions)) { foreach ($one in @($position.seats)) { if ("$($position.id).$($one.id)" -ceq $row.seat) { $seatNow = $one } } }
            switch ($row.outcome) {
                'written' { Assert-True "  Staff writes it ($($row.kind), '$($row.value)')" ($ran.Exit -eq '0' -and $seatNow.portrait -ceq $row.value) $ran.All }
                'removed' { Assert-True "  Staff takes the key away ($($row.kind), empty): the seat's own default" ($ran.Exit -eq '0' -and -not $seatNow.PSObject.Properties['portrait']) $ran.All }
                default {
                    $words = @{ 'refused-id' = "-Portrait '$($row.value)' is not a portrait this tool draws."; 'refused-seat' = "-Portrait does not go on '$($row.seat)'"; 'refused-pool' = "is a pool" }[[string]$row.outcome]
                    Assert-True "  Staff refuses it ($($row.kind), '$($row.value)'): exit 2, says why once, writes nothing" (
                        $ran.Exit -eq '2' -and ([regex]::Matches($ran.All, [regex]::Escape($words))).Count -eq 1 -and (Test-SameBytes $before (Get-OrgBytes))) $ran.All
                    if ($row.outcome -eq 'refused-seat') {
                        Assert-True '    and names the seats that take one' ($ran.All.Contains("in the tree 'portraits', the seats that take one: $takingSeats.")) $ran.All
                    }
                }
            }
        }
        Assert-True "the seat rows ran ($rowsRun)" ($rowsRun -gt 0)
    }
    & $runSeatRows @($portraitTable.seats) ''
    $strayCount = @($portraitTable.narrow.seats | Where-Object { $_.PSObject.Properties['present'] -and -not $_.takes }).Count
    Assert-True 'the narrow rows hold a stray-portrait case and a refused-seat case' ($strayCount -gt 0 -and @($portraitTable.narrow.seats | Where-Object { $_.outcome -eq 'refused-seat' }).Count -gt 0)
    # The narrower rule, set where each half reads it: the copy of the package Staff runs from, and this
    # shell's own Get-P20Consts (which the reader here calls) -- both put back after.
    $narrowSeats = @($portraitTable.narrow.rule | ForEach-Object { "`"$_`"" }) -join ', '
    $copiedConsts = Join-Path $pkgDir 'consts.json'
    $constsBytes = [System.IO.File]::ReadAllBytes($copiedConsts)
    $narrowedText = [regex]::Replace([System.IO.File]::ReadAllText($copiedConsts), '"portraitSeats":\s*\[[^\]]*\]', "`"portraitSeats`": [$narrowSeats]")
    Assert-True 'the copy of consts.json states the narrower rule' ($narrowedText -ne [System.IO.File]::ReadAllText($copiedConsts))
    [System.IO.File]::WriteAllBytes($copiedConsts, $utf8.GetBytes($narrowedText))
    $narrowList = @($portraitTable.narrow.rule)
    function Get-P20Consts {
        param([string]$Path, [switch]$Refresh)
        $c = Get-Content -LiteralPath (Join-Path $pkgRoot 'consts.json') -Raw -Encoding UTF8 | ConvertFrom-Json
        $c.org.portraitSeats = $narrowList
        return $c
    }
    try { & $runSeatRows @($portraitTable.narrow.seats) '' }
    finally {
        [System.IO.File]::WriteAllBytes($copiedConsts, $constsBytes)
        . (Join-Path $pkgRoot 'Scripts/Get-Consts.ps1')
    }

    # Portraits are unique across the tree: what each seat reserves (a chosen portrait, an
    # executive's face), staffed or vacant, from both readers' one fact (the response's
    # reserves), and Staff refusing what another seat reserves.
    function Get-UniqueTree($Row) {
        $doc = $tableTreeText | ConvertFrom-Json
        $drop = @(); if ($Row.PSObject.Properties['drop']) { $drop = @($Row.drop) }
        $vacant = @(); if ($Row.PSObject.Properties['vacant']) { $vacant = @($Row.vacant) }
        $doc.trees[0].positions = @(@($doc.trees[0].positions) | Where-Object { $drop -cnotcontains $_.id })
        foreach ($position in @($doc.trees[0].positions)) {
            foreach ($one in @($position.seats)) {
                $address = "$($position.id).$($one.id)"
                if ($vacant -ccontains $address) { foreach ($k in @('model', 'person')) { $one.PSObject.Properties.Remove($k) } }
                $rowSeat = 'owner.owner'; if ($Row.PSObject.Properties['seat']) { $rowSeat = [string]$Row.seat }
                if ($address -ceq $rowSeat -and $Row.PSObject.Properties['present']) { $one | Add-Member -NotePropertyName portrait -NotePropertyValue ([string]$Row.present) -Force }
                if ($Row.PSObject.Properties['stored'] -and $Row.stored.PSObject.Properties[$address]) { $one | Add-Member -NotePropertyName portrait -NotePropertyValue ([string]$Row.stored.$address) -Force }
            }
            if ($Row.PSObject.Properties['role'] -and $Row.role.PSObject.Properties[[string]$position.id]) {
                $position | Add-Member -NotePropertyName prompt -NotePropertyValue ([string]$Row.role.([string]$position.id)) -Force
            }
        }
        return (ConvertTo-P20ConfigJson $doc)
    }
    foreach ($row in @($portraitTable.unique)) {
        $uniqueText = Get-UniqueTree $row
        $uniqueRead = Read-P20OrgText -Text $uniqueText -PromptsRoot $hubDir -PackageRoot $pkgRoot
        $shown = @($uniqueRead.Chart.tree.positions | ForEach-Object { $pos = $_; @($_.seats) | Where-Object { $_.Contains('reserves') } | ForEach-Object { "$($pos.id).$($_.id)=$($_['reserves'])" } } | Sort-Object) -join ','
        $wantShown = @($row.reserves.PSObject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" } | Sort-Object) -join ','
        Assert-Equal "unique ($($row.kind)): what each executive seat reserves" $wantShown $shown
        [System.IO.File]::WriteAllBytes($orgPath, $utf8.GetBytes($uniqueText + "`n"))
        $before = Get-OrgBytes
        $rowSeat = 'owner.owner'; if ($row.PSObject.Properties['seat']) { $rowSeat = [string]$row.seat }
        $ran = Invoke-OrgChart "tkStaff -Seat $rowSeat -Portrait '$($row.value)' 3>`$null"
        $rowPosition, $rowSeatId = $rowSeat.Split('.')
        $ownerNow = @(@((Read-Org).trees[0].positions | Where-Object { $_.id -ceq $rowPosition })[0].seats | Where-Object { $_.id -ceq $rowSeatId })[0]
        switch ($row.outcome) {
            'written' { Assert-True "  Staff writes it ($($row.kind))" ($ran.Exit -eq '0' -and $ownerNow.portrait -ceq ([string]$row.value).Trim()) $ran.All }
            'unchanged' { Assert-True "  Staff takes it, writing nothing ($($row.kind))" ($ran.Exit -eq '0' -and $ran.All.Contains('nothing changed') -and (Test-SameBytes $before (Get-OrgBytes))) $ran.All }
            'removed' { Assert-True "  Staff takes the key away ($($row.kind))" ($ran.Exit -eq '0' -and -not $ownerNow.PSObject.Properties['portrait']) $ran.All }
            'refused-duplicate' {
                Assert-True "  Staff refuses it by the after-write check ($($row.kind)): exit 2, naming both seats once, writing nothing" (
                    $ran.Exit -eq '2' -and ([regex]::Matches($ran.All, [regex]::Escape([string]$row.refusal))).Count -eq 1 -and (Test-SameBytes $before (Get-OrgBytes))) $ran.All
                $heldRead = Read-P20OrgText -Text $uniqueText -PromptsRoot $hubDir -PackageRoot $pkgRoot
                Assert-Equal "  and Find-P20OrgPortraitHolder names no seat for the empty value ($($row.kind))" '' ([string](Find-P20OrgPortraitHolder -Chart $heldRead.Chart -Portrait '' -Except $rowSeat -Stored ([string]$row.present)).Address)
            }
            'refused-id' {
                Assert-True "  Staff refuses it as no portrait ($($row.kind)): exit 2, writing nothing" (
                    $ran.Exit -eq '2' -and $ran.All.Contains("-Portrait '$(([string]$row.value).Trim())' is not a portrait this tool draws.") -and (Test-SameBytes $before (Get-OrgBytes))) $ran.All
            }
            default {
                Assert-True "  Staff refuses it ($($row.kind)): exit 2, naming the seat that reserves it, once, writing nothing" (
                    $ran.Exit -eq '2' -and ([regex]::Matches($ran.All, [regex]::Escape("-Portrait '$(([string]$row.value).Trim())' is taken: $($row.holder)"))).Count -eq 1 -and (Test-SameBytes $before (Get-OrgBytes))) $ran.All
            }
        }
    }

    # The invariant holds for every write, not only -Portrait: a role change cannot make two
    # executive seats reserve one face. (a) Take the VP of product's role away, give the owner
    # its face, give the role back: refused. (b) Give the PM the VP of engineering's role in one
    # call: refused. Each refusal writes nothing, with and without -IfMatch.
    [System.IO.File]::WriteAllBytes($orgPath, $utf8.GetBytes($tableTreeText + "`n"))
    $stepA = Invoke-OrgChart "tkStaff -Seat vp-product -RoleName pm.prompt.md 3>`$null; tkStaff -Seat owner -Portrait designer 3>`$null"
    Assert-True '(a) with the VP of product''s role taken away, the owner may take its face' (
        (Get-OrgSeat (Get-OrgTree (Read-Org) 'portraits') 'owner')[0].portrait -ceq 'designer') $stepA.All
    $dupWords = "This would leave 2 seats of the tree 'portraits' reserving the portrait 'designer': owner.owner (Owner) and vp-product.vp-product (VP of product)"
    foreach ($withMatch in @($false, $true)) {
        $before = Get-OrgBytes
        $match = ''; if ($withMatch) { $match = " -IfMatch $(Get-OrgHash)" }
        $back = Invoke-OrgChart "tkStaff -Seat vp-product -RoleName vp-of-product.prompt.md$match 3>`$null"
        Assert-True "(a) giving the role back would make a duplicate: exit 2, naming both seats and the portrait, nothing written (-IfMatch: $withMatch)" (
            $back.Exit -eq '2' -and ([regex]::Matches($back.All, [regex]::Escape($dupWords))).Count -eq 1 -and $back.All.Contains("Give owner.owner another portrait first") -and (Test-SameBytes $before (Get-OrgBytes))) $back.All
    }
    [System.IO.File]::WriteAllBytes($orgPath, $utf8.GetBytes($tableTreeText + "`n"))
    foreach ($withMatch in @($false, $true)) {
        $before = Get-OrgBytes
        $match = ''; if ($withMatch) { $match = " -IfMatch $(Get-OrgHash)" }
        $pmRole = Invoke-OrgChart "tkStaff -Seat pm -RoleName vp-of-engineering.prompt.md$match 3>`$null"
        Assert-True "(b) a second position under the VP of engineering's role: exit 2, naming both seats, nothing written (-IfMatch: $withMatch)" (
            $pmRole.Exit -eq '2' -and $pmRole.All.Contains("This would leave 2 seats of the tree 'portraits' reserving the portrait 'ultrawide': vp-engineering.vp-engineering (VP of engineering) and pm.pm (PM)") -and (Test-SameBytes $before (Get-OrgBytes))) $pmRole.All
        Assert-True '  and says what to do: the position that holds the role, or not this one' (
            $pmRole.All.Contains("Give the position vp-engineering another role first ('tkStaff -Seat vp-engineering.vp-engineering -RoleName <file>')") -and $pmRole.All.Contains("or do not give the position pm the role that reserves 'ultrawide'")) $pmRole.All
    }
    # Three seats are counted as three, listed with commas and one "and".
    $before = Get-OrgBytes
    $three = Invoke-OrgChart "tkStaff -Seat team-lead.alpha -RoleName vp-of-engineering.prompt.md 3>`$null"
    Assert-True 'a role that would give two more seats the face: the real count, a, b and c, nothing written' (
        $three.Exit -eq '2' -and $three.All.Contains("This would leave 3 seats of the tree 'portraits' reserving the portrait 'ultrawide': vp-engineering.vp-engineering (VP of engineering), team-lead.alpha (Team lead) and team-lead.beta (Team lead)") -and (Test-SameBytes $before (Get-OrgBytes))) $three.All
    # A dotted id: the hint names the seat as -Seat takes it, each id quoted.
    $dottedOrg = [ordered]@{ trees = @([ordered]@{ id = 'd'; positions = @(
                [ordered]@{ id = 'the.owner'; title = 'Owner'; seats = @([ordered]@{ id = 'o'; person = 'Sam'; portrait = 'designer' }) }
                [ordered]@{ id = 'vp'; title = 'VP of product'; prompt = 'pm.prompt.md'; reportsTo = 'the.owner'; seats = @([ordered]@{ id = 'vp'; model = 'opus' }) }
            ) }) }
    [System.IO.File]::WriteAllBytes($orgPath, $utf8.GetBytes((ConvertTo-P20ConfigJson $dottedOrg) + "`n"))
    $dottedRun = Invoke-OrgChart "tkStaff -Seat vp -RoleName vp-of-product.prompt.md 3>`$null"
    Assert-True "a dotted owner id: the refusal and its hint name it 'the.owner'.'o', as -Seat takes it" (
        $dottedRun.Exit -eq '2' -and $dottedRun.All.Contains("'the.owner'.'o' (Owner) and vp.vp (VP of product)") -and $dottedRun.All.Contains("Give 'the.owner'.'o' another portrait first ('tkStaff -Seat 'the.owner'.'o' -Portrait <id>'")) $dottedRun.All
    # A duplicate a hand edit left behind does not stop an unrelated write, nor one that keeps it as it is.
    $handDup = @($portraitTable.unique | Where-Object { $_.PSObject.Properties['role'] })[0]
    [System.IO.File]::WriteAllBytes($orgPath, $utf8.GetBytes((Get-UniqueTree $handDup) + "`n"))
    $unrelated = Invoke-OrgChart "tkStaff -Seat team-lead.alpha -Session desk-dup 3>`$null; tkStaff -Seat pm -Model sonnet 3>`$null"
    $dupTree = Get-OrgTree (Read-Org) 'portraits'
    Assert-True 'a hand-edited duplicate: an unrelated write and a write to a duplicated seat go through' (
        @(@(Get-OrgSeat $dupTree 'team-lead') | Where-Object { $_.id -eq 'alpha' })[0].session -ceq 'desk-dup' -and (Get-OrgSeat $dupTree 'pm')[0].model -ceq $idOf.sonnet) $unrelated.All
    $worse = Invoke-OrgChart "tkStaff -Seat team-lead.alpha -RoleName vp-of-engineering.prompt.md 3>`$null"
    Assert-True '  but a write that adds a seat to that duplicate is refused' ($worse.Exit -eq '2' -and $worse.All.Contains("reserving the portrait 'ultrawide'")) $worse.All

    # No later write breaks it: with the VP of product vacant, the owner cannot take its face,
    # so staffing the VP again leaves one designer in the tree, never two.
    $vacantRow = @($portraitTable.unique | Where-Object { $_.PSObject.Properties['vacant'] })[0]
    [System.IO.File]::WriteAllBytes($orgPath, $utf8.GetBytes((Get-UniqueTree $vacantRow) + "`n"))
    $restaff = Invoke-OrgChart "tkStaff -Seat owner -Portrait designer 3>`$null; tkStaff -Seat vp-product -Model fable 3>`$null; 'BEGIN:json'; tkOrgChart -AsJson 3>`$null; 'END:json'"
    $restaffed = (Get-Section $restaff.All 'json') | ConvertFrom-Json
    $designers = @($restaffed.tree.positions | ForEach-Object { @($_.seats) } | Where-Object { $_.PSObject.Properties['reserves'] -and $_.reserves -ceq 'designer' }).Count
    Assert-True 'a vacant VP keeps its face reserved: staffed again, the tree holds one designer' (
        $designers -eq 1 -and -not (Get-OrgSeat (Get-OrgTree (Read-Org) 'portraits') 'owner')[0].PSObject.Properties['portrait']) $restaff.All

    [System.IO.File]::WriteAllBytes($orgPath, $utf8.GetBytes($fullText))
    $before = Get-OrgBytes
    $picDry = Invoke-OrgChart "tkStaff -Seat owner -Portrait new-hire -WhatIf 3>`$null"
    Assert-True '-Portrait -WhatIf: exit 0, the change line, nothing written' (
        $picDry.Exit -eq '0' -and $picDry.All.Contains("owner.owner: Owner $dot Sam -> Owner $dot Sam $dot portrait: new-hire") -and (Test-SameBytes $before (Get-OrgBytes))) $picDry.All
    $pic = Invoke-OrgChart "tkStaff -Seat owner -Portrait new-hire -IfMatch $(Get-OrgHash) 3>`$null; 'BEGIN:text'; tkOrgChart 3>`$null; 'END:text'; 'BEGIN:json'; tkOrgChart -AsJson 3>`$null; 'END:json'"
    Assert-True '-Portrait by the short address, with -IfMatch: exit 0, one change line' (
        $pic.All.Contains("owner.owner: Owner $dot Sam -> Owner $dot Sam $dot portrait: new-hire")) $pic.All
    $ownerSeat = (Get-OrgSeat (Get-OrgTree (Read-Org) 'mine') 'owner')[0]
    Assert-True '  the owner''s seat carries the id, its name and its position''s title as they were' (
        $ownerSeat.portrait -ceq 'new-hire' -and $ownerSeat.person -ceq 'Sam' -and (Get-OrgPosition (Get-OrgTree (Read-Org) 'mine') 'owner').title -ceq 'Owner') ($ownerSeat | ConvertTo-Json -Compress)
    $samLine = [regex]::Match($fullText, '(?m)^( *)"person": "Sam"$')
    $picWant = $fullText.Replace($samLine.Value, $samLine.Value + ",`n" + $samLine.Groups[1].Value + '"portrait": "new-hire"')
    Assert-Equal '  the file: the one key added at the end of the seat, every other byte as it was' $picWant ([System.IO.File]::ReadAllText($orgPath))
    Assert-True '  OrgChart says it on the owner''s line' ((Get-Section $pic.All 'text').Contains("Owner $dot Sam $dot portrait: new-hire")) $pic.All
    $picJson = (Get-Section $pic.All 'json') | ConvertFrom-Json
    Assert-Equal '  and OrgChart -AsJson carries it on the owner''s seat' 'new-hire' ([string]@($picJson.tree.positions[0].seats)[0].portrait) (Get-Section $pic.All 'json')
    Assert-True '  and on no other seat' (@($picJson.tree.positions | Select-Object -Skip 1 | ForEach-Object { @($_.seats) } | Where-Object { $_.PSObject.Properties['portrait'] }).Count -eq 0)

    $before = Get-OrgBytes
    $picSame = Invoke-OrgChart "tkStaff -Seat owner.owner -Portrait new-hire 3>`$null"
    Assert-True 'the same portrait again: exit 0, nothing changed, nothing written' (
        $picSame.Exit -eq '0' -and $picSame.All.Contains('nothing changed, so nothing was written') -and (Test-SameBytes $before (Get-OrgBytes))) $picSame.All
    $picBoth = Invoke-OrgChart "tkStaff -Seat owner -Person Kim -Portrait ' vibemancer ' 3>`$null"
    Assert-True '-Person and -Portrait together on the owner: both written, the id trimmed' (
        $picBoth.Exit -eq '0' -and (Get-OrgSeat (Get-OrgTree (Read-Org) 'mine') 'owner')[0].portrait -ceq 'vibemancer' -and (Get-OrgSeat (Get-OrgTree (Read-Org) 'mine') 'owner')[0].person -ceq 'Kim') $picBoth.All
    $picGone = Invoke-OrgChart "tkStaff -Seat owner -Portrait '' 3>`$null; 'BEGIN:text'; tkOrgChart 3>`$null; 'END:text'"
    Assert-True "an empty -Portrait takes the key away: the default again" (
        $picGone.Exit -eq '0' -and -not (Get-OrgSeat (Get-OrgTree (Read-Org) 'mine') 'owner')[0].PSObject.Properties['portrait'] -and
        $picGone.All.Contains("owner.owner: Owner $dot Kim $dot portrait: vibemancer -> Owner $dot Kim") -and -not (Get-Section $picGone.All 'text').Contains('portrait')) $picGone.All

    # The change line names a portrait only where the reader draws it: a hand-written id the
    # tool does not draw, on any seat, is in neither side of it.
    $strayDoc = [System.IO.File]::ReadAllText($orgPath) | ConvertFrom-Json
    $strayTree = @($strayDoc.trees | Where-Object { $_.id -ceq 'mine' })[0]
    @(@($strayTree.positions | Where-Object { $_.id -ceq 'lead' })[0].seats | Where-Object { $_.id -ceq 'beta' })[0] | Add-Member -NotePropertyName portrait -NotePropertyValue 'mascot' -Force
    @(@($strayTree.positions | Where-Object { $_.id -ceq 'owner' })[0].seats)[0] | Add-Member -NotePropertyName portrait -NotePropertyValue 'New-hire' -Force
    [System.IO.File]::WriteAllBytes($orgPath, $utf8.GetBytes((ConvertTo-P20ConfigJson $strayDoc) + "`n"))
    foreach ($case in @(@{ Seat = 'lead.beta'; Args = '-Session desk-stray'; Name = 'lead.beta' }, @{ Seat = 'owner'; Args = '-Person Lee'; Name = 'owner.owner' })) {
        $strayRan = Invoke-OrgChart "tkStaff -Seat $($case.Seat) $($case.Args) 3>`$null; 'BEGIN:text'; tkOrgChart 3>`$null; 'END:text'"
        $strayPair = Get-ChangeLine $strayRan.All $case.Name
        Assert-True "the change line of $($case.Name) names no portrait the reader does not draw, as OrgChart draws none" (
            $strayRan.Exit -eq '0' -and $strayPair -and -not ($strayPair -join ' ').Contains('portrait') -and -not (Get-Section $strayRan.All 'text').Contains('portrait')) $strayRan.All
    }
    $strayGone = Invoke-OrgChart "tkStaff -Seat lead.beta -Portrait '' 3>`$null; tkStaff -Seat owner -Portrait '' 3>`$null"
    $strayAfter = @((Read-Org).trees | Where-Object { $_.id -ceq 'mine' })[0]
    Assert-True "-Portrait '' takes a stray portrait away, a seat's own and one the tool does not draw" (
        -not @(@($strayAfter.positions | Where-Object { $_.id -ceq 'lead' })[0].seats | Where-Object { $_.id -ceq 'beta' })[0].PSObject.Properties['portrait'] -and
        -not @(@($strayAfter.positions | Where-Object { $_.id -ceq 'owner' })[0].seats)[0].PSObject.Properties['portrait']) $strayGone.All

    $portraitList = (@(Get-P20OrgPortraits) -join ', ')
    $portraitRefusals = [ordered]@{
        'an id the tool does not draw'      = @('tkStaff -Seat owner -Portrait mascot', "-Portrait 'mascot' is not a portrait this tool draws. Portraits: $portraitList.")
        'an id in another case'             = @('tkStaff -Seat owner -Portrait New-hire', "-Portrait 'New-hire' is not a portrait this tool draws.")
        'the default face by name'          = @('tkStaff -Seat owner -Portrait owner', "-Portrait 'owner' is not a portrait this tool draws.")
        '-Portrait with -Vacate on the owner' = @('tkStaff -Seat owner -Vacate -Portrait new-hire', '-Vacate takes away the model and the session and changes nothing else, so -Portrait does not go with it.')
        '-Portrait with -Vacate elsewhere'  = @('tkStaff -Seat lead.alpha -Vacate -Portrait new-hire', '-Vacate takes away the model and the session and changes nothing else, so -Portrait does not go with it.')
        '-Portrait without -Seat'           = @('tkStaff -Activate mine -Portrait new-hire', '-Portrait goes with -Seat: it changes the seat -Seat names.')
        '-Model beside it on the owner'     = @('tkStaff -Seat owner -Portrait new-hire -Model opus', "The owner's seat takes -Person and -Portrait only: -Model does not go on it, because the owner is a person, never a model.")
        'a control character'               = @('tkStaff -Seat owner -Portrait "ro$([char]10)bot"', '-Portrait holds a control character')
    }
    foreach ($name in $portraitRefusals.Keys) {
        $before = Get-OrgBytes
        $ran = Invoke-OrgChart "$($portraitRefusals[$name][0]) 3>`$null"
        Assert-Equal "Staff -Portrait refused ($name): exit 2" '2' $ran.Exit $ran.All
        Assert-True "  says why, once" (([regex]::Matches($ran.All, [regex]::Escape($portraitRefusals[$name][1]))).Count -eq 1) $ran.All
        Assert-True "  and writes nothing" (Test-SameBytes $before (Get-OrgBytes))
    }
    $ownerOnly = Invoke-OrgChart "tkStaff -Seat owner 3>`$null"
    Assert-True 'nothing to change names -Portrait among the switches' ($ownerOnly.Exit -eq '2' -and $ownerOnly.All.Contains("Nothing to change in 'owner': give -Model, -Person, -Session, -Space, -RoleName, -RoleTitle, -Merges, -Portrait or -Vacate.")) $ownerOnly.All

    for ($i = 0; $i -lt $neverWritten.Count; $i++) {
        Assert-True "Staff never wrote $($neverWritten[$i].Replace($root, '<scratch>').Replace($pkgRoot, '<package>')): every file the same bytes as before its cases" ((Get-Snapshot $neverWritten[$i]) -ceq $neverBefore[$i])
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
Write-Host "  Results: $($script:passed)/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
if ($script:failed -gt 0) { exit 1 }
exit 0
