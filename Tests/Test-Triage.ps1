<#
.SYNOPSIS
    Team Agile's triage -- the grouping rule over the shared table, the
    golden texts byte for byte, and Triage and Route typed in a fresh shell.

.DESCRIPTION
    1. The table     Tests/fixtures/rituals/triage.json, every case: the groups
                     in order (no milestone first, then most open, a tie by
                     title), each group's counts, context line and issue
                     numbers, each issue's worker, size, severity and
                     deep-water mark, the sizes -- the same table
                     Tests/test_triage.py asserts against the agent.
    2. The goldens   the rendered text against triage-<name>.txt, byte for byte
                     (LF); every case rendered again from its own JSON round trip.
    3. Off           with features.solitaireAgile unset there is no Triage and
                     no Route, and nothing for the bridge to call.
    4. Triage typed  in a fresh shell -- the package's own manifest imported by
                     path, gh stubbed as a function answering the mixed case:
                     the text the rule renders, -AsJson, an Azure DevOps Space's
                     Tracker line (exit 0), an undeclared -Space refused.
    5. Route typed   the exact gh argv each switch writes, in order, and with
                     all four at once; -WhatIf writes nothing; the deep-water
                     hint names the two moves; every refusal exits 2 with one
                     Error block and no gh write; the hub untouched. -Seat by
                     a table over an org.json: the one gh write a seat makes,
                     the issue's card's **Assigned:** line, and its refusals.

    Run:  pwsh -File Tests/Test-Triage.ps1
#>
param([switch]$Help)

if ($Help) { Get-Help $MyInvocation.MyCommand.Path -Detailed; return }

$ErrorActionPreference = 'Stop'
# Children start in the host this suite runs in (Tests/Get-TestHost.ps1).
. (Join-Path $PSScriptRoot 'Get-TestHost.ps1')
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pkgRoot = Split-Path -Parent $scriptDir

$script:passed = 0
$script:failed = 0
$script:errors = @()

function Assert-True {
    param([string]$Name, [bool]$Condition, [string]$Detail = '')
    if ($Condition) {
        $script:passed++
        Write-Host "  PASS  $Name" -ForegroundColor Green
    }
    else {
        $script:failed++
        $msg = "  FAIL  $Name"
        if ($Detail) { $msg += " -- $Detail" }
        Write-Host $msg -ForegroundColor Red
        $script:errors += $msg
    }
}

Write-Host ""
Write-Host "  Triage -- Team Agile's first write" -ForegroundColor Cyan
Write-Host "  -----------------------------------------------------" -ForegroundColor DarkGray
Write-Host ""

. (Join-Path $pkgRoot 'Scripts/Get-Consts.ps1')
. (Join-Path $pkgRoot 'Scripts/Triage-Rules.ps1')
$row = (Get-P20TriageRow -PackageRoot $pkgRoot).Row

$fixtureDir = Join-Path $scriptDir 'fixtures/rituals'
$fixture = [System.IO.File]::ReadAllText((Join-Path $fixtureDir 'triage.json')) | ConvertFrom-Json
$cases = @($fixture.cases)
Assert-True 'the table is read: six cases' ($cases.Count -eq 6) "$($cases.Count) cases"
Assert-True 'ceremonies.json declares triage''s three questions' ((@($row.slots) -join ',') -eq 'milestone,severity,size')
Assert-True 'and its severities and the deep-water label' ((@($row.severities) -join ',') -eq 'p1,p2,p3,p4' -and [string]$row.deepWaterLabel -eq 'deep-water')

# -- The severity names, one table with the agent: either spelling, any case -------
$names = [System.IO.File]::ReadAllText((Join-Path $fixtureDir 'severity-names.json')) | ConvertFrom-Json
Assert-True 'the names table holds the shipped severities and their earlier spellings' (((@($names.severities) -join ',') -ceq (@($row.severities) -join ',')) -and ((($names.formerly | ConvertTo-Json -Compress)) -ceq (($row.formerly | ConvertTo-Json -Compress)))) (($row.formerly | ConvertTo-Json -Compress))
$badNames = @()
foreach ($nc in @($names.cases)) {
    $wanted = @($row.severities); $former = $row.formerly
    if ($nc.PSObject.Properties['severities']) { $wanted = @($nc.severities) }
    if ($nc.PSObject.Properties['formerly']) { $former = $nc.formerly } elseif ($nc.PSObject.Properties['severities']) { $former = $null }
    $got = Get-P20TriageLabel -Names @($nc.labels) -Wanted $wanted -Formerly $former
    if ($got -cne [string]$nc.want) { $badNames += "$($nc.name): got [$got] want [$($nc.want)]" }
}
Assert-True "every row of the severity names table reads as the configured name ($(@($names.cases).Count) rows)" ($badNames.Count -eq 0) ($badNames -join ' | ')

# -- 1. The table, 2. the goldens -------------------------------------------------
foreach ($case in $cases) {
    $name = [string]$case.name
    $exp = $case.expected
    Write-Host ""
    Write-Host "-- $name --" -ForegroundColor Cyan
    $t = Invoke-P20TriageFill -Labels @($fixture.labels) -Issues @($case.issues) -Tracker $case.tracker -Space ([string]$case.space) -Viewer ([string]$case.viewer) -PackageRoot $pkgRoot

    $wantGroups = @($exp.groups)
    $gotGroups = @($t.groups)
    $wantOrder = (@($wantGroups | ForEach-Object { [string]$_.milestone })) -join '|'
    $gotOrder = (@($gotGroups | ForEach-Object { [string]$_.milestone })) -join '|'
    Assert-True "${name}: the groups, in order: [$wantOrder]" ($gotGroups.Count -eq $wantGroups.Count -and $gotOrder -ceq $wantOrder) "got [$gotOrder]"
    $groupsMatch = $true
    $detail = ''
    for ($i = 0; $i -lt [Math]::Min($gotGroups.Count, $wantGroups.Count); $i++) {
        $g = $gotGroups[$i]
        $w = $wantGroups[$i]
        $gotNums = (@($g.issues | ForEach-Object { [int]$_.number })) -join ','
        $wantNums = (@($w.issues | ForEach-Object { [int]$_ })) -join ','
        if ($g.open -ne [int]$w.open -or $g.routed -ne [int]$w.routed -or $g.unrouted -ne [int]$w.unrouted -or $g.context -cne [string]$w.context -or $gotNums -ne $wantNums) {
            $groupsMatch = $false
            $detail += "[$($w.milestone): got $($g.open)/$($g.routed)/$($g.unrouted) '$($g.context)' $gotNums] "
        }
    }
    Assert-True "${name}: each group's counts, context line and issue numbers" $groupsMatch $detail

    $issuesMatch = $true
    $detail = ''
    $seen = 0
    foreach ($g in $gotGroups) {
        foreach ($iss in @($g.issues)) {
            $seen++
            $w = $exp.issues.([string]$iss.number)
            if ($null -eq $w -or $iss.worker -cne [string]$w.worker -or $iss.size -cne [string]$w.size -or $iss.who -cne [string]$w.who -or $iss.severity -cne [string]$w.severity -or [bool]$iss.deepWater -ne [bool]$w.deepWater) {
                $issuesMatch = $false
                $detail += "[#$($iss.number): $($iss.worker)/$($iss.size)/$($iss.who)/$($iss.severity)/$($iss.deepWater)] "
            }
        }
    }
    $wantSeen = @($exp.issues.PSObject.Properties).Count
    Assert-True "${name}: each issue's worker, size, who, severity and deep-water ($wantSeen issues)" ($issuesMatch -and $seen -eq $wantSeen) "$detail seen $seen"
    Assert-True "${name}: the sizes are the repo's worker labels" (((@($t.sizes | ForEach-Object { $_.label })) -join ',') -ceq ((@($exp.sizes)) -join ','))

    $text = Format-P20TriageText -Triage $t -PackageRoot $pkgRoot
    $golden = [System.IO.File]::ReadAllText((Join-Path $fixtureDir ([string]$exp.text)))
    Assert-True "${name}: the text is $($exp.text), byte for byte" ($text -ceq $golden) ("`n--- got ---`n$text--- want ---`n$golden")
    $back = ($t | ConvertTo-Json -Depth 8) | ConvertFrom-Json
    $again = Format-P20TriageText -Triage $back -PackageRoot $pkgRoot
    Assert-True "${name}: the JSON round trip renders the same text" ($again -ceq $text) $again
}

# -- Who has it: the rule, and a card's **Assigned:** line (D-AR10) ---------------
Write-Host ""
Write-Host "-- Who: the rule, and the card's line by the shared table" -ForegroundColor Cyan
Assert-True 'an assignee who is the viewer is me, ignoring case' ((Get-P20TriageWho -Assignee 'johnfrog76' -Size 'opus' -Viewer 'JOHNFROG76') -ceq 'me')
Assert-True 'another assignee is @login, over a size' ((Get-P20TriageWho -Assignee 'octo-crew' -Size 'opus' -Viewer 'johnfrog76') -ceq '@octo-crew')
Assert-True 'no assignee: the size; neither: nobody' ((Get-P20TriageWho -Assignee '' -Size 'sonnet' -Viewer 'x') -ceq 'sonnet' -and (Get-P20TriageWho -Assignee '' -Size '' -Viewer 'x') -ceq '')
. (Join-Path $pkgRoot 'Scripts/Get-PromptFileStatus.ps1')
$assignedTable = [System.IO.File]::ReadAllText((Join-Path $scriptDir 'fixtures/parsers/assigned-lines.json')) | ConvertFrom-Json
Assert-True 'the **Assigned:** table has its rows' (@($assignedTable.rows).Count -ge 9)
foreach ($arow in @($assignedTable.rows)) {
    $eol = "`n"
    if ($arow.crlf) { $eol = "`r`n" }
    $text = (@($arow.lines) -join $eol) + $eol
    $got = Get-P20CardAssigned -Content $text
    $wantSeat = ''
    if ($arow.PSObject.Properties['seat']) { $wantSeat = [string]$arow.seat }
    $gotSeat = Get-P20CardAssignedSeat -Content $text
    Assert-True "Get-P20CardAssigned: $($arow.name)" ($got -ceq [string]$arow.expected -and $gotSeat -ceq $wantSeat) "got '$got', seat '$gotSeat'"
}
Assert-True 'the table holds Route -Seat''s lines' (@($assignedTable.rows | Where-Object { $_.PSObject.Properties['seat'] -and [string]$_.seat }).Count -ge 5)

# -- Who worked it: a card's **Agent:** line, and the model map ------------------
$agentTable = [System.IO.File]::ReadAllText((Join-Path $scriptDir 'fixtures/parsers/agent-lines.json')) | ConvertFrom-Json
Assert-True 'the **Agent:** table has its rows' (@($agentTable.rows).Count -ge 10)
foreach ($grow in @($agentTable.rows)) {
    $eol = "`n"
    if ($grow.crlf) { $eol = "`r`n" }
    $text = (@($grow.lines) -join $eol) + $eol
    $got = Get-P20CardAgent -Content $text
    $gotAssigned = Get-P20CardAssigned -Content $text
    Assert-True "Get-P20CardAgent: $($grow.name)" ($got -ceq [string]$grow.expected -and $gotAssigned -ceq [string]$grow.assigned) "got '$got', assigned '$gotAssigned'"
}
$modelsTable = [System.IO.File]::ReadAllText((Join-Path $scriptDir 'fixtures/parsers/models.json')) | ConvertFrom-Json
Assert-True 'the model map table has its rows' (@($modelsTable.rows).Count -ge 5)
foreach ($mrow in @($modelsTable.rows)) {
    $info = Get-P20ModelInfo -Id ([string]$mrow.id)
    $want = $mrow.expected
    $same = ($info.id -ceq [string]$want.id) -and ($info.known -eq [bool]$want.known) -and ($info.name -ceq [string]$want.name)
    foreach ($field in 'provider', 'family') {
        if ($null -eq $want.$field) { $same = $same -and ($null -eq $info.$field) }
        else { $same = $same -and ($info.$field -ceq [string]$want.$field) }
    }
    Assert-True "Get-P20ModelInfo: $($mrow.name)" $same "got $($info | ConvertTo-Json -Compress)"
}
Assert-True 'the size table has its rows' (@($modelsTable.sizes).Count -ge 4)
foreach ($srow in @($modelsTable.sizes)) {
    $gotId = Get-P20ModelForSize -Size ([string]$srow.size)
    Assert-True "Get-P20ModelForSize: $($srow.name)" ($gotId -ceq [string]$srow.expected) "got '$gotId'"
}
# A missing or invalid map is an EMPTY one: every id unknown, as written, nothing thrown.
# A scratch package root stands in; the real file is never touched.
$mapRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-models-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
try {
    New-Item -ItemType Directory -Path $mapRoot -Force | Out-Null
    foreach ($case in 'a missing', 'an invalid JSON') {
        if ($case -eq 'an invalid JSON') {
            $mapFile = Join-Path $mapRoot ([string](Get-P20Consts).models.file)
            New-Item -ItemType Directory -Path (Split-Path $mapFile -Parent) -Force | Out-Null
            [System.IO.File]::WriteAllText($mapFile, '{ not json', (New-Object System.Text.UTF8Encoding($false)))
        }
        $threw = $null
        $info = $null
        try { $info = Get-P20ModelInfo -Id 'claude-sonnet-5-5' -PackageRoot $mapRoot -ErrorAction Stop } catch { $threw = $_.Exception.Message }
        $unknown = ($null -eq $threw) -and $info -and (-not $info.known) -and ($info.name -ceq 'claude-sonnet-5-5') -and ($null -eq $info.provider) -and ($null -eq $info.family)
        Assert-True "Get-P20ModelInfo: $case map reads as empty, the id unknown, nothing thrown" $unknown "threw '$threw', got $($info | ConvertTo-Json -Compress)"
        $threw = $null
        $sizeId = 'unset'
        try { $sizeId = Get-P20ModelForSize -Size 'sonnet' -PackageRoot $mapRoot -ErrorAction Stop } catch { $threw = $_.Exception.Message }
        Assert-True "Get-P20ModelForSize: $case map resolves no size, nothing thrown" (($null -eq $threw) -and $sizeId -ceq '') "threw '$threw', got '$sizeId'"
    }
}
catch { Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message }
finally { Remove-Item -LiteralPath $mapRoot -Recurse -Force -ErrorAction SilentlyContinue }

# -- Who worked it, by its sources: line, trailer, label, none -------------------
# Tests/fixtures/parsers/agent-source.json, the table Tests/test_parsers.py
# asserts too, read against its OWN model map so it does not move with the shipped one.
$sourceTable = [System.IO.File]::ReadAllText((Join-Path $scriptDir 'fixtures/parsers/agent-source.json')) | ConvertFrom-Json
$fixtureModels = $sourceTable.models
Assert-True 'the agent-source table has its rows' (@($sourceTable.rows).Count -ge 22)
Assert-True 'models.agentSources is the shipped order, which never reads the label' ((@((Get-P20Consts).models.agentSources) -join ',') -ceq 'line,assigned,trailer,none')
$orderNames = @($sourceTable.rows | Where-Object { $_.PSObject.Properties['order'] } | ForEach-Object { @($_.order) -join ',' })
Assert-True 'the table runs rows under the order with the label after the trailer' ($orderNames -contains 'line,trailer,label,none')
Assert-True 'the table runs rows under the label-first order' ($orderNames -contains 'line,label,trailer,none')
$shippedRows = @($sourceTable.rows | Where-Object { -not $_.PSObject.Properties['order'] })
Assert-True 'the shipped order never answers label' (@($shippedRows | Where-Object { [string]$_.expected.source -ceq 'label' }).Count -eq 0)
Assert-True 'the shipped order leaves a passed label unread' (@($shippedRows | Where-Object { [string]$_.label -and [string]$_.expected.source -ceq 'none' }).Count -gt 0)
foreach ($srow in @($sourceTable.rows)) {
    $eol = "`n"
    if ($srow.crlf) { $eol = "`r`n" }
    $text = (@($srow.lines) -join $eol) + $eol
    $messages = $null
    if ($null -ne $srow.messages) {
        $messages = @{}
        foreach ($p in @($srow.messages.PSObject.Properties)) { $messages[$p.Name] = [string]$p.Value }
    }
    $current = $sourceTable.current
    if ($srow.PSObject.Properties['current']) { $current = $srow.current }
    if ($null -eq $current) { $current = @{} }
    $call = @{ Content = $text; Label = [string]$srow.label; Messages = $messages; Models = $fixtureModels; Current = $current }
    if ($srow.PSObject.Properties['order']) { $call['Order'] = [string[]]@($srow.order) }
    $got = Resolve-P20CardAgent @call
    $want = $srow.expected
    $same = ([string]$got.source -ceq [string]$want.source)
    foreach ($field in 'id', 'family') {
        if ($null -eq $want.$field) { $same = $same -and ($null -eq $got.$field) }
        else { $same = $same -and ([string]$got.$field -ceq [string]$want.$field) }
    }
    Assert-True "Resolve-P20CardAgent: $($srow.name)" $same "got $($got | ConvertTo-Json -Compress)"
}
foreach ($crow in @($sourceTable.coAuthors)) {
    # One array back, as Get-P20StandupCardHashes gives one: not wrapped again in @().
    $got = Get-P20CommitCoAuthors -Message ([string]$crow.message)
    $want = @($crow.expected | ForEach-Object { [string]$_ })
    Assert-True "Get-P20CommitCoAuthors: $($crow.name)" (($got -join '|') -ceq ($want -join '|') -and $got.Count -eq $want.Count) "got '$($got -join '|')'"
}
foreach ($brow in @($sourceTable.byCoAuthor)) {
    $got = Get-P20ModelByCoAuthor -Name ([string]$brow.name) -Models $fixtureModels
    if ($null -eq $brow.expected) { Assert-True "Get-P20ModelByCoAuthor: '$($brow.name)'" ($null -eq $got) "got '$got'" }
    else { Assert-True "Get-P20ModelByCoAuthor: '$($brow.name)'" ([string]$got -ceq [string]$brow.expected) "got '$got'" }
}
foreach ($lrow in @($sourceTable.gitLog)) {
    $got = ConvertFrom-P20GitMessages -Raw ([string]$lrow.raw)
    $wantKeys = @($lrow.expected.PSObject.Properties | ForEach-Object { $_.Name })
    $same = (@($got.Keys) -join ',') -ceq ($wantKeys -join ',')
    foreach ($k in $wantKeys) { $same = $same -and ([string]$got[$k] -ceq [string]$lrow.expected.$k) }
    Assert-True "ConvertFrom-P20GitMessages: $($lrow.name)" $same "got $($got | ConvertTo-Json -Compress)"
}
# The map read once: a missing or unreadable file is an empty map, never a throw.
$mapScratch = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-models-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path (Join-Path $mapScratch 'Config') -Force | Out-Null
$emptyMap = Get-P20ModelMap -PackageRoot $mapScratch
Assert-True 'Get-P20ModelMap: a missing map reads as empty' ($null -ne $emptyMap -and $emptyMap.Count -eq 0)
[System.IO.File]::WriteAllText((Join-Path $mapScratch ([string](Get-P20Consts).models.file)), '{ not json')
$brokenMap = Get-P20ModelMap -PackageRoot $mapScratch
Assert-True 'Get-P20ModelMap: an unreadable map reads as empty' ($null -ne $brokenMap -and $brokenMap.Count -eq 0)
Assert-True 'Get-P20ModelCurrent: an unreadable map has no current block' ((Get-P20ModelCurrent -PackageRoot $mapScratch).Count -eq 0)
[System.IO.File]::WriteAllText((Join-Path $mapScratch ([string](Get-P20Consts).models.file)), '{ "models": {}, "current": { "opus": "claude-opus-5-5" } }')
$sizedCurrent = Get-P20ModelCurrent -PackageRoot $mapScratch
Assert-True 'Get-P20ModelCurrent: the current block, size -> id' ($sizedCurrent.Count -eq 1 -and [string]$sizedCurrent['opus'] -ceq 'claude-opus-5-5')
Remove-Item -LiteralPath $mapScratch -Recurse -Force
$shipped = Get-P20ModelMap
Assert-True 'Get-P20ModelMap: the shipped map, in its order' ($shipped.Count -gt 0 -and @($shipped.Keys)[0] -ceq @((Get-Content -LiteralPath (Join-Path $pkgRoot 'Config/models.json') -Raw -Encoding UTF8 | ConvertFrom-Json).models.PSObject.Properties)[0].Name)
$trailerCard = "# Task K7M2: x`n`n- 1a2b3c4 one`n"
$trailerMsgs = @{ '1a2b3c4' = "One`n`nCo-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>" }
Assert-True 'Resolve-P20CardAgent: an empty map names no model' ([string](Resolve-P20CardAgent -Content $trailerCard -Messages $trailerMsgs -Models $emptyMap).source -ceq 'none')
Assert-True 'Resolve-P20CardAgent: the shipped map by default' ([string](Resolve-P20CardAgent -Content $trailerCard -Messages $trailerMsgs).source -ceq 'trailer')

# -- The scratch package and hub -------------------------------------------------
$scratch = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-triage-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$pkg = Join-Path $scratch 'pkg'
$hub = Join-Path $scratch 'hub'
$logDir = Join-Path $scratch 'log'
$ghLog = Join-Path $scratch 'gh-calls.log'
$utf8 = New-Object System.Text.UTF8Encoding($false)
$sep = [char]0x1F

function Invoke-Verb {
    # A fresh shell per call: gh replaced by a function that logs every call
    # (args joined with U+001F, one line each) and answers from the scratch
    # files, then the package's own manifest and nothing else (AGENTS.md, "One
    # toolkit per shell"). P20_TEST_GH_EDIT_FAILS makes every issue edit fail;
    # P20_TEST_GH_PUBLIC makes the repository answer PUBLIC, PRIVATE otherwise.
    param([string]$Snippet, [bool]$On = $true, [switch]$EditFails, [switch]$Public, [string]$FailOn = '', [string]$IssueLabels = '', [string]$DropLabels = '')
    $features = '{}'
    if ($On) { $features = '{ "solitaireAgile": true }' }
    [System.IO.File]::WriteAllText((Join-Path $pkg 'config.local.json'),
        "{ `"promptsRoot`": `"$($hub -replace '\\', '/')`", `"activeSpace`": `"widgets`", `"quietStart`": true, `"features`": $features }", $utf8)
    if (Test-Path -LiteralPath $ghLog) { Remove-Item -LiteralPath $ghLog -Force }
    $q = { param($p) $p -replace "'", "''" }
    $fails = ''
    if ($EditFails) { $fails = "`$env:P20_TEST_GH_EDIT_FAILS = '1'`n" }
    if ($Public) { $fails += "`$env:P20_TEST_GH_PUBLIC = '1'`n" }
    if ($FailOn) { $fails += "`$env:P20_TEST_GH_EDIT_FAILS_ON = '$FailOn'`n" }
    if ($IssueLabels) { $fails += "`$env:P20_TEST_GH_ISSUE_LABELS = '$IssueLabels'`n" }
    if ($DropLabels) { $fails += "`$env:P20_TEST_GH_DROP_LABELS = '$DropLabels'`n" }
    $body = $fails + @"
`$env:PSModulePath = '$(& $q $pkg)'
`$env:PROMPTS_ROOT = ''
`$env:P20_USAGE_LOG_DIR = '$(& $q $logDir)'
Get-ChildItem Env: | Where-Object { `$_.Name -like 'TEAMS_WEBHOOK_*' } | ForEach-Object { Remove-Item "Env:\`$(`$_.Name)" -ErrorAction SilentlyContinue }
function global:gh {
    [System.IO.File]::AppendAllText('$(& $q $ghLog)', ((@(`$args | ForEach-Object { [string]`$_ })) -join [char]0x1F) + "``n")
    if (`$args[0] -eq 'issue' -and `$args[1] -eq 'edit' -and `$env:P20_TEST_GH_EDIT_FAILS) { `$global:LASTEXITCODE = 1; Write-Error 'GraphQL: Could not resolve to an issue'; return }
    if (`$args[0] -eq 'issue' -and `$args[1] -eq 'edit' -and `$env:P20_TEST_GH_EDIT_FAILS_ON -and (@(`$args) -contains `$env:P20_TEST_GH_EDIT_FAILS_ON)) { `$global:LASTEXITCODE = 1; Write-Error 'GraphQL: Could not resolve to a milestone'; return }
    `$global:LASTEXITCODE = 0
    `$createdFile = '$(& $q (Join-Path $scratch 'created.txt'))'
    if (`$args[0] -eq 'label' -and `$args[1] -eq 'create') { [System.IO.File]::AppendAllText(`$createdFile, [string]`$args[2] + "``n"); return '' }
    if (`$args[0] -eq 'label' -and `$args[1] -eq 'list') {
        `$all = @(foreach (`$x in (Get-Content -Raw -LiteralPath '$(& $q (Join-Path $scratch 'labels.json'))' | ConvertFrom-Json)) { `$x })
        `$made = @(); if (Test-Path -LiteralPath `$createdFile) { `$made = @(Get-Content -LiteralPath `$createdFile) }
        `$drop = @(); if (`$env:P20_TEST_GH_DROP_LABELS) { `$drop = @(`$env:P20_TEST_GH_DROP_LABELS -split ',') }
        `$kept = @(`$all | Where-Object { `$drop -notcontains [string]`$_.name -or `$made -contains [string]`$_.name })
        return (ConvertTo-Json -InputObject ([object[]]`$kept) -Depth 4)
    }
    if (`$args[0] -eq 'issue' -and `$args[1] -eq 'view') {
        `$mine = @(); if (`$env:P20_TEST_GH_ISSUE_LABELS) { `$mine = @(`$env:P20_TEST_GH_ISSUE_LABELS -split ',' | ForEach-Object { [ordered]@{ name = `$_ } }) }
        return (ConvertTo-Json -InputObject ([ordered]@{ labels = [object[]]`$mine }) -Depth 4)
    }
    if (`$args[0] -eq 'issue' -and `$args[1] -eq 'list') { return (Get-Content -Raw -LiteralPath '$(& $q (Join-Path $scratch 'issues.json'))') }
    if (`$args[0] -eq 'api' -and `$args[1] -eq 'user') { return 'johnfrog76' }
    if (`$args[0] -eq 'api' -and `$args.Count -eq 2 -and `$args[1] -eq 'repos/acme/widgets') { if (`$env:P20_TEST_GH_PUBLIC) { return '{"visibility":"PUBLIC"}' }; return '{"visibility":"PRIVATE"}' }
    if (`$args[0] -eq 'api') { return (Get-Content -Raw -LiteralPath '$(& $q (Join-Path $scratch 'milestones.json'))') }
    return ''
}
Import-Module '$(& $q $pkg)/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null 6>`$null
'<<<'
$Snippet
'>>>'
'EXIT=' + `$LASTEXITCODE
"@
    $runner = Join-Path $scratch ("run-" + [guid]::NewGuid().ToString('N').Substring(0, 8) + '.ps1')
    [System.IO.File]::WriteAllText($runner, $body, $utf8)
    $out = (Invoke-P20TestHost -NonInteractive -File $runner | ForEach-Object { "$_" }) -join "`n"
    $inner = ''
    $m = [regex]::Match($out, '(?s)<<<\n(.*?)\n?>>>')
    if ($m.Success) { $inner = $m.Groups[1].Value }
    $code = ''
    $mc = [regex]::Match($out, 'EXIT=(\d*)')
    if ($mc.Success) { $code = $mc.Groups[1].Value }
    $calls = @()
    if (Test-Path -LiteralPath $ghLog) {
        $calls = @([System.IO.File]::ReadAllText($ghLog) -split "`n" | Where-Object { $_ })
    }
    # The module's own tier probe, run on the verb's first need (Get-Environment.ps1: gh
    # auth status, gh api user, gh api users/<owner>), is not the verb's: the log holds
    # the VERB's reads and writes.
    $sep = [string][char]0x1F
    $calls = @($calls | Where-Object { -not ($_.StartsWith('auth') -or $_.StartsWith("api${sep}user")) })
    return [pscustomobject]@{ All = $out; Inner = $inner; Exit = $code; Calls = $calls }
}

function Get-Edits {
    # The issue edits a run made, each as one space-joined line.
    param($Run)
    return @($Run.Calls | Where-Object { $_.StartsWith("issue${sep}edit${sep}") } | ForEach-Object { $_.Replace([string]$sep, ' ') })
}

function Test-OneRefusal {
    # A stated refusal: exit 2, ONE Error block, no generic 'exit code' block, no gh write.
    param($Run)
    return ($Run.Exit -eq '2' -and (@([regex]::Matches($Run.All, '(?m)^Error: ')).Count -eq 1) -and $Run.All -notmatch 'exit code' -and (Get-Edits $Run).Count -eq 0)
}

function Get-HubSnapshot {
    return ((@(Get-ChildItem -LiteralPath $hub -Recurse -Force -File | ForEach-Object { $_.FullName + '|' + $_.Length + '|' + $_.LastWriteTimeUtc.Ticks })) -join "`n")
}

try {
    New-Item -ItemType Directory -Path $pkg, $logDir, (Join-Path $hub 'widgets/current') -Force | Out-Null
    foreach ($item in @('utilities.psm1', 'config.default.json', 'consts.json')) { Copy-Item (Join-Path $pkgRoot $item) $pkg -Force }
    foreach ($folder in @('Scripts', 'Config', 'Prompt20Toolkit', 'templates')) { Copy-Item (Join-Path $pkgRoot $folder) $pkg -Recurse -Force }
    [System.IO.File]::WriteAllText((Join-Path $hub 'hub.json'), @'
{
  "hub": 1,
  "spaces": [
    { "slug": "widgets", "name": "Widgets", "status": "active", "promptsFolder": "widgets", "org": "https://github.com/acme/widgets", "howIWork": "agents" },
    { "slug": "board",   "name": "Board",   "status": "active", "promptsFolder": "board",   "org": "https://dev.azure.com/acme-org" },
    { "slug": "sandbox", "name": "Sandbox", "status": "local",  "promptsFolder": "sandbox", "org": "https://github.com/acme/sandbox" }
  ]
}
'@, $utf8)

    # What the stub answers: the mixed case's labels and OPEN issues in gh's own
    # shape (labels as objects), and two open milestones.
    $mixed = @($cases | Where-Object { $_.name -eq 'mixed' })[0]
    $ghIssues = @(foreach ($iss in @($mixed.issues | Where-Object { $_.state -eq 'OPEN' })) {
            [ordered]@{
                number    = [int]$iss.number
                title     = [string]$iss.title
                state     = 'OPEN'
                labels    = [object[]]@(@($iss.labels) | ForEach-Object { [ordered]@{ name = [string]$_ } })
                assignees = [object[]]@(@($iss.assignees) | Where-Object { $null -ne $_ } | ForEach-Object { if ($_ -is [string]) { [ordered]@{ login = $_ } } else { [ordered]@{ login = [string]$_.login } } })
                milestone = $iss.milestone
                url       = [string]$iss.url
            }
        })
    $ghLabels = @($fixture.labels | ForEach-Object { [ordered]@{ name = [string]$_.name; description = [string]$_.description } })
    $ghMilestones = @(
        [ordered]@{ title = 'Phase 6: ledgers'; number = 6; state = 'open' },
        [ordered]@{ title = 'Going public'; number = 7; state = 'open' },
        [ordered]@{ title = 'Past the first page'; number = 8; state = 'open' }
    )
    [System.IO.File]::WriteAllText((Join-Path $scratch 'labels.json'), (ConvertTo-Json -InputObject ([object[]]$ghLabels) -Depth 4), $utf8)
    [System.IO.File]::WriteAllText((Join-Path $scratch 'issues.json'), (ConvertTo-Json -InputObject ([object[]]$ghIssues) -Depth 5), $utf8)
    [System.IO.File]::WriteAllText((Join-Path $scratch 'milestones.json'), ((@($ghMilestones | ForEach-Object { ConvertTo-Json -InputObject $_ -Depth 3 -Compress })) -join "`n"), $utf8)

    # -- 3. Off means absent -----------------------------------------------------
    Write-Host ""
    Write-Host "-- Off: no verbs ---------------------------------------" -ForegroundColor Cyan
    $off = Invoke-Verb "'TRIAGE=' + [bool](Get-Command tkTriage -ErrorAction SilentlyContinue); 'ROUTE=' + [bool](Get-Command tkRoute -ErrorAction SilentlyContinue); 'MAP=' + (Get-P20CommandMap)" -On $false
    Assert-True 'with the flag off Triage and Route do not exist' ($off.Inner -match 'TRIAGE=False' -and $off.Inner -match 'ROUTE=False') $off.All
    $offAssign = Invoke-Verb "'FN=' + [bool](Get-Command Set-P20Route -ErrorAction SilentlyContinue); try { tkRoute 4 -Assign me -WhatIf } catch { 'REFUSED=' + `$_.FullyQualifiedErrorId }" -On $false
    Assert-True 'and there is no -Assign to call: no Route function, the verb not recognised' ($offAssign.Inner -match 'FN=False' -and $offAssign.Inner -match 'REFUSED=CommandNotFoundException' -and $offAssign.All -notmatch 'add-assignee') $offAssign.All
    Assert-True 'and the bridge has neither to call' ($off.Inner -notmatch '"Triage"' -and $off.Inner -notmatch '"Route"') $off.Inner

    $on = Invoke-Verb "'MAP=' + (Get-P20CommandMap); tkMenu -All"
    Assert-True 'with the flag on the bridge can call both' ($on.Inner -match '"Triage"' -and $on.Inner -match '"Route"') $on.Inner
    Assert-True 'and Menu -All lists both' ($on.Inner -match '(?m)^\s+tkTriage\s' -and $on.Inner -match '(?m)^\s+tkRoute\s') $on.Inner

    # -- 4. Triage, as typed --------------------------------------------------------
    Write-Host ""
    Write-Host "-- Triage, as typed -------------------------------------" -ForegroundColor Cyan
    $before = Get-HubSnapshot
    $r = Invoke-Verb 'tkTriage'
    $golden = [System.IO.File]::ReadAllText((Join-Path $fixtureDir 'triage-mixed.txt'))
    $want = $golden.Replace('Triage -- toolkit', 'Triage -- widgets').TrimEnd([char]10)
    Assert-True 'Triage exits 0 and prints the mixed golden, for this Space' ($r.Exit -eq '0' -and $r.Inner -ceq $want) ("`n--- got ---`n$($r.Inner)`n--- want ---`n$want")
    Assert-True 'it reads the labels, then the OPEN issues with their milestones and assignees' ($r.Calls.Count -eq 2 -and $r.Calls[0].StartsWith("label${sep}list${sep}--repo${sep}acme/widgets") -and $r.Calls[1] -match "state${sep}open" -and $r.Calls[1] -match 'milestone' -and $r.Calls[1] -match 'assignees') ($r.Calls -join ' / ')
    Assert-True 'who has each issue: me for the viewer gh names, @login for another, nobody' ($r.Inner -match '#140 Split the drawer  \(me, p2\)' -and $r.Inner -match '#143 Ledger counts  \(@octo-crew, --\)' -and $r.Inner -match '#147 Lounge bells  \(nobody, p2\)') $r.Inner
    Assert-True 'and writes nothing to the hub' ((Get-HubSnapshot) -ceq $before)

    $j = Invoke-Verb 'tkTriage -AsJson'
    $parsed = $null
    try { $parsed = $j.Inner | ConvertFrom-Json } catch { $parsed = $null }
    Assert-True '-AsJson prints the route''s shape' ($null -ne $parsed -and $parsed.ceremony -eq 'triage' -and $parsed.space -eq 'widgets' -and @($parsed.groups).Count -eq 4 -and [string]@($parsed.groups)[0].milestone -eq '') $j.All
    if ($parsed) {
        Assert-True '-AsJson''s text is the text the verb prints' (([string]$parsed.text).TrimEnd([char]10) -ceq $r.Inner)
        Assert-True '-AsJson names the sizes and the severities the page offers' ((@($parsed.sizes | ForEach-Object { $_.label }) -join ',') -eq 'fable,opus,sonnet' -and (@($parsed.severities) -join ',') -eq 'p1,p2,p3,p4')
    }

    $ado = Invoke-Verb 'tkTriage -Space board'
    Assert-True 'an Azure DevOps Space: a Tracker line, exit 0, gh never asked' ($ado.Exit -eq '0' -and $ado.Inner -match '(?m)^  Tracker {4}This Space''s tracker is not GitHub' -and $ado.Calls.Count -eq 0) $ado.All
    $bad = Invoke-Verb 'tkTriage -Space nowhere'
    Assert-True 'an undeclared -Space is a stated refusal' ($bad.Exit -eq '2' -and $bad.All -match "No Space 'nowhere' is declared" -and (@([regex]::Matches($bad.All, '(?m)^Error: ')).Count -eq 1)) $bad.All

    # -- 5. Route, as typed -----------------------------------------------------------
    Write-Host ""
    Write-Host "-- Route, as typed --------------------------------------" -ForegroundColor Cyan
    $base = 'issue edit 132 --repo acme/widgets'
    $r = Invoke-Verb 'tkRoute 132 -Size opus'
    Assert-True '-Size: adds the worker label and removes the other sizes, one write' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq "$base --add-label opus --remove-label fable,sonnet") (((Get-Edits $r) -join ' / ') + "`n" + $r.All)
    Assert-True '-Size: the sizes are read from the repo''s labels first' ($r.Calls.Count -ge 1 -and $r.Calls[0].StartsWith("label${sep}list${sep}--repo${sep}acme/widgets")) ($r.Calls -join ' / ')
    Assert-True 'and the verb says what it wrote' ($r.Inner -match 'Routed #132 on acme/widgets: size opus\.') $r.Inner

    $r = Invoke-Verb "tkRoute '#132' -Size OPUS"
    Assert-True 'a size in any case, a number with its #: the label''s own spelling' (((Get-Edits $r) -join '/') -ceq "$base --add-label opus --remove-label fable,sonnet") (((Get-Edits $r) -join ' / ') + "`n" + $r.All)

    $r = Invoke-Verb "tkRoute 132 -Milestone 'phase 6: LEDGERS'"
    Assert-True '-Milestone: one write, the tracker''s spelling, one argv element' ($r.Exit -eq '0' -and @($r.Calls | Where-Object { $_ -ceq "issue${sep}edit${sep}132${sep}--repo${sep}acme/widgets${sep}--milestone${sep}Phase 6: ledgers" }).Count -eq 1 -and (Get-Edits $r).Count -eq 1) (($r.Calls -join ' / ') + "`n" + $r.All)
    Assert-True '-Milestone: the open milestones are read first' (@($r.Calls | Where-Object { $_ -ceq "api${sep}--method${sep}GET${sep}--paginate${sep}repos/acme/widgets/milestones${sep}-f${sep}state=open${sep}-F${sep}per_page=100${sep}--jq${sep}map(tojson)[]" }).Count -eq 1) ($r.Calls -join ' / ')

    # Every page is read: the gh stub answers one object a line, as `--jq 'map(tojson)[]'` does
    # over several pages, and a title from the last of them is accepted.
    $r = Invoke-Verb "tkRoute 132 -Milestone 'past the first PAGE'"
    Assert-True '-Milestone: a title from a later page is accepted, in the tracker''s spelling' ($r.Exit -eq '0' -and @($r.Calls | Where-Object { $_ -ceq "issue${sep}edit${sep}132${sep}--repo${sep}acme/widgets${sep}--milestone${sep}Past the first page" }).Count -eq 1) (($r.Calls -join ' / ') + "`n" + $r.All)
    Assert-True '-Milestone: the read is paginated' (@($r.Calls | Where-Object { $_.Contains("${sep}--paginate${sep}repos/acme/widgets/milestones") }).Count -eq 1) ($r.Calls -join ' / ')

    $r = Invoke-Verb 'tkRoute 132 -Priority P2' -IssueLabels 'p1,p3'
    Assert-True '-Priority: adds that one and removes the other two the issue carries, one write' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq "$base --add-label p2 --remove-label p1,p3") (((Get-Edits $r) -join ' / ') + "`n" + $r.All)
    # The one read every write makes is the repository's visibility,
    # after the reads and before the write; nothing else is read for a severity.
    Assert-True '-Priority reads the repo''s labels and the issue''s own, and nothing else' (@($r.Calls | Where-Object { $_ -cne "api${sep}repos/acme/widgets" -and -not $_.StartsWith("issue${sep}edit${sep}") }).Count -eq 2 -and $r.Calls[0].StartsWith("label${sep}list${sep}--repo${sep}acme/widgets") -and $r.Calls[1].StartsWith("issue${sep}view${sep}132${sep}--repo${sep}acme/widgets")) ($r.Calls -join ' / ')
    Assert-True 'and the write asks the repository''s visibility once, after the reads' (@($r.Calls | Where-Object { $_ -ceq "api${sep}repos/acme/widgets" }).Count -eq 1) ($r.Calls -join ' / ')

    $r = Invoke-Verb 'tkRoute 132 -DeepWater'
    Assert-True '-DeepWater: adds the label, one write' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq "$base --add-label deep-water") (((Get-Edits $r) -join ' / ') + "`n" + $r.All)
    Assert-True 'and prints the two moves: Fable or split' ($r.Inner -match 'two moves' -and $r.Inner -match 'tkRoute 132 -Size fable' -and $r.Inner -match 'split') $r.Inner
    Assert-True 'and the split names its verb: NewItem with the issue as the parent' ($r.Inner -match 'tkNewItem -Parent 132 -Title') $r.Inner

    $r = Invoke-Verb "tkRoute 132 -Size fable -Milestone 'Going public' -Priority p1 -DeepWater" -IssueLabels 'p2,p3'
    $wantAll = @(
        "$base --add-label fable --remove-label opus,sonnet",
        "$base --milestone Going public",
        "$base --add-label p1 --remove-label p2,p3",
        "$base --add-label deep-water"
    ) -join '/'
    Assert-True 'all four at once: four writes, in the usage''s order' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq $wantAll) (((Get-Edits $r) -join ' / ') + "`n" + $r.All)
    Assert-True 'with -Size fable the two moves are not offered again' ($r.Inner -notmatch 'two moves') $r.Inner

    # On stage: a private repository prints no line; a public one prints
    # it once, before the write, and in -WhatIf too. Nothing is asked.
    Assert-True 'a private repository: no public line' ($r.All -notmatch 'This repository is public') $r.All
    $pub = Invoke-Verb 'tkRoute 132 -Priority p2' -Public
    Assert-True 'a public repository: the line, once, and the write still made' ($pub.Exit -eq '0' -and @([regex]::Matches($pub.All, 'This repository is public')).Count -eq 1 -and (Get-Edits $pub).Count -eq 1) $pub.All
    $pub = Invoke-Verb 'tkRoute 132 -Priority p2 -WhatIf' -Public
    Assert-True '-WhatIf on a public repository shows the line and writes nothing' ($pub.Exit -eq '0' -and $pub.All -match 'This repository is public' -and (Get-Edits $pub).Count -eq 0) $pub.All

    $r = Invoke-Verb "tkRoute 132 -Size sonnet -Priority p3 -WhatIf" -IssueLabels 'p1,p2'
    Assert-True '-WhatIf: no write at all, exit 0' ($r.Exit -eq '0' -and (Get-Edits $r).Count -eq 0) (($r.Calls -join ' / ') + "`n" + $r.All)
    Assert-True '-WhatIf prints every gh write it would make' ($r.Inner -match [regex]::Escape("[WhatIf] gh $base --add-label sonnet --remove-label fable,opus") -and $r.Inner -match [regex]::Escape("[WhatIf] gh $base --add-label p3 --remove-label p1,p2")) $r.Inner

    # The refusals: each exit 2, one Error block, no write.
    $refusals = [ordered]@{
        'no number'                         = @{ Snippet = 'tkRoute -Size opus'; Says = 'Route needs an issue number' }
        'a number that is not one'          = @{ Snippet = 'tkRoute abc -Size opus'; Says = "'abc' is not an issue number" }
        'no switch'                         = @{ Snippet = 'tkRoute 132'; Says = 'Nothing to route' }
        'a severity that is not one'        = @{ Snippet = 'tkRoute 132 -Priority sev9'; Says = "'sev9' is not a priority" }
        'a size that is not a worker label' = @{ Snippet = 'tkRoute 132 -Size haiku'; Says = "'haiku' is not a worker label on acme/widgets"; Hint = 'Sizes on acme/widgets: fable, opus, sonnet' }
        'an unknown milestone'              = @{ Snippet = "tkRoute 132 -Milestone 'Phase 9'"; Says = "No open milestone 'Phase 9'"; Hint = 'Open milestones on acme/widgets: Phase 6: ledgers; Going public; Past the first page' }
        'an undeclared -Space'              = @{ Snippet = 'tkRoute 132 -Size opus -Space nowhere'; Says = "No Space 'nowhere' is declared" }
        'an Azure DevOps Space'             = @{ Snippet = 'tkRoute 132 -Size opus -Space board'; Says = 'tracker is not GitHub' }
        'a local Space'                     = @{ Snippet = 'tkRoute 132 -Size opus -Space sandbox'; Says = 'This Space is local' }
    }
    foreach ($k in $refusals.Keys) {
        $case = $refusals[$k]
        $r = Invoke-Verb $case.Snippet
        $ok = (Test-OneRefusal $r) -and $r.All.Contains([string]$case.Says)
        if ($case.Hint) { $ok = $ok -and $r.All.Contains([string]$case.Hint) }
        Assert-True "refused, nothing written: $k" $ok (($r.Calls -join ' / ') + "`n" + $r.All)
    }
    $r = Invoke-Verb 'tkRoute 132 -Size opus -Priority p2' -EditFails
    Assert-True 'a gh write that fails is a stated refusal naming it' ($r.Exit -eq '2' -and $r.All -match 'gh did not write the size opus on #132' -and (@([regex]::Matches($r.All, '(?m)^Error: ')).Count -eq 1) -and $r.All -notmatch 'exit code') $r.All
    Assert-True 'and the writes after it are not tried' ((Get-Edits $r).Count -eq 1) ($r.Calls -join ' / ')


    # -- Missing triage labels: created first, only the toolkit's own --------------------
    Write-Host ""
    Write-Host "-- Route creates the triage labels it writes ------------" -ForegroundColor Cyan
    $labelDefs = (Get-P20TriageRow -PackageRoot $pkgRoot).Row.labels
    $createdFile = Join-Path $scratch 'created.txt'
    function Get-Creates { param($Run) return @($Run.Calls | Where-Object { $_.StartsWith("label${sep}create${sep}") }) }
    $sev3Create = "label${sep}create${sep}p3${sep}--repo${sep}acme/widgets${sep}--color${sep}$($labelDefs.p3.color)${sep}--description${sep}$($labelDefs.p3.description)"

    # The issue only carries p1, so the one remove names p1 and nothing the issue lacks.
    $r = Invoke-Verb 'tkRoute 132 -Priority p2' -IssueLabels 'p1'
    Assert-True '-Priority removes only the severity labels the issue carries' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq "$base --add-label p2 --remove-label p1") (((Get-Edits $r) -join ' / ') + "`n" + $r.All)
    $r = Invoke-Verb 'tkRoute 132 -Priority p2' -IssueLabels 'bug'
    Assert-True 'an issue carrying no severity: no remove at all' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq "$base --add-label p2") (((Get-Edits $r) -join ' / ') + "`n" + $r.All)

    $r = Invoke-Verb 'tkRoute 132 -Priority p3' -IssueLabels 'P2,bug'
    Assert-True 'a carried severity in another case is removed, in the issue''s own spelling' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq "$base --add-label p3 --remove-label P2") (((Get-Edits $r) -join ' / ') + "`n" + $r.All)
    $r = Invoke-Verb 'tkRoute 132 -Priority p3' -IssueLabels 'P3'
    Assert-True 'the chosen severity carried in another case is not removed' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq "$base --add-label p3") (((Get-Edits $r) -join ' / ') + "`n" + $r.All)
    # The earlier spelling is read as the same priority: asked for sev2, p2 is written, and a
    # carried label in either spelling goes (Tests/fixtures/rituals/severity-names.json is the one table).
    $r = Invoke-Verb 'tkRoute 132 -Severity sev2' -IssueLabels 'sev1,p3,bug'
    Assert-True '-Severity (the alias) sev2 writes only the new name, p2, and removes the carried sev1 and p3' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq "$base --add-label p2 --remove-label sev1,p3") (((Get-Edits $r) -join ' / ') + "`n" + $r.All)
    $r = Invoke-Verb 'tkRoute 132 -Priority P2' -IssueLabels 'sev2'
    Assert-True 'the chosen priority carried in its earlier spelling is removed, and p2 is added' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq "$base --add-label p2 --remove-label sev2") (((Get-Edits $r) -join ' / ') + "`n" + $r.All)
    $r = Invoke-Verb 'tkRoute 132 -Size opus -Priority p2' -IssueLabels 'p1'
    Assert-True '-Size with -Priority reads the repo''s labels once' ($r.Exit -eq '0' -and @($r.Calls | Where-Object { $_.StartsWith("label${sep}list${sep}") }).Count -eq 1) ($r.Calls -join ' / ')

    if (Test-Path -LiteralPath $createdFile) { Remove-Item -LiteralPath $createdFile -Force }
    $r = Invoke-Verb 'tkRoute 132 -Priority p2' -DropLabels 'p3' -IssueLabels 'p1'
    Assert-True 'a repo without p3: p2 is written, exit 0, nothing created' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq "$base --add-label p2 --remove-label p1" -and (Get-Creates $r).Count -eq 0) (($r.Calls -join ' / ') + "`n" + $r.All)

    $r = Invoke-Verb 'tkRoute 132 -Priority p3' -DropLabels 'p1,p2,p3,deep-water'
    Assert-True 'a repo without the labels: p3 is created with its colour and description, then applied' ($r.Exit -eq '0' -and (Get-Creates $r).Count -eq 1 -and $r.Calls -ccontains $sev3Create -and ((Get-Edits $r) -join '/') -ceq "$base --add-label p3" -and [array]::IndexOf($r.Calls, $sev3Create) -lt [array]::IndexOf($r.Calls, ($r.Calls | Where-Object { $_.StartsWith("issue${sep}edit${sep}") } | Select-Object -First 1))) (($r.Calls -join ' / ') + "`n" + $r.All)
    Assert-True 'and the verb says it created the label' ($r.Inner -match 'Routed #132 on acme/widgets: label p3 created, priority p3\.') $r.Inner
    $r = Invoke-Verb 'tkRoute 132 -Priority p3' -DropLabels 'p1,p2,p3,deep-water'
    Assert-True 'a second call creates nothing' ($r.Exit -eq '0' -and (Get-Creates $r).Count -eq 0 -and (Get-Edits $r).Count -eq 1) (($r.Calls -join ' / ') + "`n" + $r.All)

    if (Test-Path -LiteralPath $createdFile) { Remove-Item -LiteralPath $createdFile -Force }
    $r = Invoke-Verb 'tkRoute 132 -DeepWater' -DropLabels 'deep-water'
    $deepCreate = "label${sep}create${sep}deep-water${sep}--repo${sep}acme/widgets${sep}--color${sep}$($labelDefs.'deep-water'.color)${sep}--description${sep}$($labelDefs.'deep-water'.description)"
    Assert-True '-DeepWater on a repo without the label: created, then applied' ($r.Exit -eq '0' -and $r.Calls -ccontains $deepCreate -and ((Get-Edits $r) -join '/') -ceq "$base --add-label deep-water") (($r.Calls -join ' / ') + "`n" + $r.All)

    if (Test-Path -LiteralPath $createdFile) { Remove-Item -LiteralPath $createdFile -Force }
    $r = Invoke-Verb 'tkRoute 132 -Priority p3 -WhatIf' -DropLabels 'p3'
    Assert-True '-WhatIf lists the label it would create and the write, and creates nothing' ($r.Exit -eq '0' -and (Get-Creates $r).Count -eq 0 -and (Get-Edits $r).Count -eq 0 -and $r.Inner -match [regex]::Escape("[WhatIf] gh label create p3 --repo acme/widgets --color $($labelDefs.p3.color) --description") -and $r.Inner -match [regex]::Escape("[WhatIf] gh $base --add-label p3")) $r.Inner
    $r = Invoke-Verb 'tkRoute 132 -Priority p3 -WhatIf'
    Assert-True '-WhatIf on a repo that has the label lists no creation' ($r.Exit -eq '0' -and $r.Inner -notmatch 'label create') $r.Inner

    $r = Invoke-Verb 'tkRoute 132 -Priority p3' -DropLabels 'p3' -EditFails
    Assert-True 'a failed edit after a creation is one stated refusal that says the label was made' ($r.Exit -eq '2' -and (@([regex]::Matches($r.All, '(?m)^Error: ')).Count -eq 1) -and $r.All -match 'Written before it: label p3 created') $r.All

    # A severity the setting names with no label definition, missing on the repo, is refused by name.
    $shadowPkg = Join-Path $scratch 'ceremonies-backup.json'
    $cerPath = Join-Path $pkg 'Config/ceremonies.json'
    Copy-Item -LiteralPath $cerPath -Destination $shadowPkg -Force
    $cerObj = Get-Content -LiteralPath $cerPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $cerObj.triage.severities = @('p1', 'p2', 'p3', 'p4', 'p5')
    [System.IO.File]::WriteAllText($cerPath, (ConvertTo-Json -InputObject $cerObj -Depth 8), $utf8)
    $r = Invoke-Verb 'tkRoute 132 -Priority p5' -DropLabels 'p5'
    Assert-True 'a missing label that is not the toolkit''s own is refused naming it, nothing written' ((Test-OneRefusal $r) -and (Get-Creates $r).Count -eq 0 -and $r.All -match "'p5'") (($r.Calls -join ' / ') + "`n" + $r.All)
    Copy-Item -LiteralPath $shadowPkg -Destination $cerPath -Force

    # -- -Assign on an issue (D-AR10) -------------------------------------------------
    Write-Host ""
    Write-Host "-- Route -Assign: who takes an issue --------------------" -ForegroundColor Cyan
    $r = Invoke-Verb 'tkRoute 132 -Assign me'
    Assert-True '-Assign me: you become the assignee, one write' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq "$base --add-assignee @me") (((Get-Edits $r) -join ' / ') + "`n" + $r.All)
    Assert-True 'and it reads no labels and no milestones to do it' (@($r.Calls | Where-Object { $_.StartsWith("label${sep}") -or $_.Contains('milestones') }).Count -eq 0) ($r.Calls -join ' / ')
    Assert-True 'and says what it wrote' ($r.Inner -match 'Routed #132 on acme/widgets: assignee @me\.') $r.Inner
    $r = Invoke-Verb 'tkRoute 132 -Assign me -WhatIf'
    Assert-True '-Assign me -WhatIf prints the gh issue edit --add-assignee @me and makes no write' ($r.Exit -eq '0' -and (Get-Edits $r).Count -eq 0 -and $r.Inner.Contains("[WhatIf] gh $base --add-assignee @me")) (($r.Calls -join ' / ') + "`n" + $r.All)
    $sized = Invoke-Verb 'tkRoute 132 -Size sonnet'
    $r = Invoke-Verb 'tkRoute 132 -Assign Sonnet'
    Assert-True '-Assign <size> is the -Size write, byte for byte' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq ((Get-Edits $sized) -join '/') -and ((Get-Edits $r) -join '/') -ceq "$base --add-label sonnet --remove-label fable,opus") (((Get-Edits $r) -join ' / ') + "`n" + $r.All)
    $r = Invoke-Verb 'tkRoute 132 -Assign fable'
    Assert-True '-Assign fable is a size like the others (the owner''s own seat)' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq "$base --add-label fable --remove-label opus,sonnet") (((Get-Edits $r) -join ' / ') + "`n" + $r.All)
    $r = Invoke-Verb 'tkRoute 132 -Assign me -Size opus -Priority p2' -IssueLabels 'p1,p3'
    Assert-True '-Assign me with other answers: each its own write, size then assignee' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq "$base --add-label opus --remove-label fable,sonnet/$base --add-assignee @me/$base --add-label p2 --remove-label p1,p3") (((Get-Edits $r) -join ' / ') + "`n" + $r.All)

    $assignRefusals = [ordered]@{
        '-Assign and -Size that disagree'          = @{ Snippet = 'tkRoute 132 -Assign opus -Size sonnet'; Says = '-Assign opus and -Size sonnet disagree' }
        '-Assign a size that is not a worker label' = @{ Snippet = 'tkRoute 132 -Assign haiku'; Says = "'haiku' is not a worker label on acme/widgets" }
        '-Assign on an Azure DevOps Space'         = @{ Snippet = 'tkRoute 132 -Assign me -Space board'; Says = 'tracker is not GitHub' }
        '-Assign a card id on an Azure DevOps Space' = @{ Snippet = 'tkRoute K7M2 -Assign me -Space board'; Says = 'tracker is not GitHub' }
        '-Size on a local Space is still refused'  = @{ Snippet = 'tkRoute 132 -Size opus -Space sandbox'; Says = 'This Space is local' }
    }
    foreach ($k in $assignRefusals.Keys) {
        $case = $assignRefusals[$k]
        $r = Invoke-Verb $case.Snippet
        Assert-True "refused, nothing written: $k" ((Test-OneRefusal $r) -and $r.All.Contains([string]$case.Says)) (($r.Calls -join ' / ') + "`n" + $r.All)
    }
    Assert-True 'Route wrote nothing to the hub through all of it' ((Get-HubSnapshot) -ceq $before)

    # -- -Assign on a card: one **Assigned:** line ---------------------------------------
    Write-Host ""
    Write-Host "-- Route -Assign: who takes a card ----------------------" -ForegroundColor Cyan
    $cardLf = Join-Path $hub 'widgets/current/TaskK7M2-bench-notes.prompt.md'
    $cardText = "# Task K7M2: Bench notes`n`n## Summary`nRead the bench.`n`n---`n`n**Sprint:** (Not set)`n**Created:** 2026-10-17`n"
    [System.IO.File]::WriteAllText($cardLf, $cardText, $utf8)
    New-Item -ItemType Directory -Path (Join-Path $hub 'sandbox/current') -Force | Out-Null
    $cardCrlf = Join-Path $hub 'sandbox/current/141-sandbox-thing.prompt.md'
    [System.IO.File]::WriteAllText($cardCrlf, "# Bug 141: Sandbox thing`r`n`r`n---`r`n`r`n**Sprint:** (Not set)`r`n**Created:** 2026-10-17`r`n", $utf8)

    $r = Invoke-Verb 'tkRoute K7M2 -Assign me -WhatIf'
    Assert-True 'a card id: -WhatIf names the line and writes nothing' ($r.Exit -eq '0' -and $r.Inner.Contains('[WhatIf] TaskK7M2-bench-notes.prompt.md: **Assigned:** me') -and [System.IO.File]::ReadAllText($cardLf) -ceq $cardText) $r.All
    $r = Invoke-Verb 'tkRoute K7M2 -Assign me'
    $want = $cardText.Replace("**Created:**", "**Assigned:** me`n**Created:**")
    Assert-True 'a card id: -Assign me writes **Assigned:** me above Created, and nothing else' ($r.Exit -eq '0' -and [System.IO.File]::ReadAllText($cardLf) -ceq $want) ($r.All + "`n" + [System.IO.File]::ReadAllText($cardLf))
    Assert-True 'and no gh call, no issue edit' ((Get-Edits $r).Count -eq 0 -and @($r.Calls | Where-Object { $_.StartsWith("issue${sep}") }).Count -eq 0) ($r.Calls -join ' / ')
    Assert-True 'the card''s bytes: UTF-8 with no BOM, LF kept' ((([System.IO.File]::ReadAllBytes($cardLf))[0] -ne 0xEF) -and -not ([System.IO.File]::ReadAllText($cardLf)).Contains("`r"))
    Assert-True 'and the reader reads what Route wrote' ((Get-P20CardAssigned -Content ([System.IO.File]::ReadAllText($cardLf))) -ceq 'me')
    $r = Invoke-Verb 'tkRoute K7M2 -Assign me'
    Assert-True 'again: nothing written, said once' ($r.Exit -eq '0' -and $r.Inner -match 'already says' -and [System.IO.File]::ReadAllText($cardLf) -ceq $want) $r.All
    # A card kept under another name is routed like any other: the verb reads every card file.
    $cardTxt = Join-Path $hub 'widgets/current/TaskT7QD-kept-as-text.txt'
    [System.IO.File]::WriteAllText($cardTxt, "# Task T7QD: Kept as text`n`n---`n`n**Created:** 2026-10-17`n", $utf8)
    foreach ($suffix in '.orig', '~') { [System.IO.File]::WriteAllText($cardTxt + $suffix, "# Task T7QD: Backup`n`n---`n`n**Created:** 2026-10-17`n", $utf8) }
    $r = Invoke-Verb 'tkRoute T7QD -Assign me'
    Assert-True 'a .txt card: -Assign me writes **Assigned:** me into it, exit 0' ($r.Exit -eq '0' -and (Get-P20CardAssigned -Content ([System.IO.File]::ReadAllText($cardTxt))) -ceq 'me') ($r.All + "`n" + [System.IO.File]::ReadAllText($cardTxt))
    Assert-True 'with a .orig and a ~ copy beside it, Route did not touch either and did not refuse as ambiguous' ($r.Exit -eq '0' -and $r.All -notmatch '(?i)ambiguous|more than one' -and -not ([System.IO.File]::ReadAllText($cardTxt + '.orig') -match 'Assigned') -and -not ([System.IO.File]::ReadAllText($cardTxt + '~') -match 'Assigned')) $r.All
    Remove-Item -LiteralPath $cardTxt, ($cardTxt + '.orig'), ($cardTxt + '~') -Force
    # A size is the model that works the card (#466): the **Agent:** line, with the
    # size's current id from the model map; the **Assigned:** line is left as it is.
    $r = Invoke-Verb 'tkRoute K7M2 -Assign SONNET -WhatIf'
    Assert-True 'a size: -WhatIf names the Agent line with the size''s current id and writes nothing' ($r.Exit -eq '0' -and $r.Inner.Contains('[WhatIf] TaskK7M2-bench-notes.prompt.md: **Agent:** claude-sonnet-5-5') -and [System.IO.File]::ReadAllText($cardLf) -ceq $want) $r.All
    $r = Invoke-Verb 'tkRoute K7M2 -Assign SONNET'
    $wantAgent = $cardText.Replace("**Created:**", "**Assigned:** me`n**Agent:** claude-sonnet-5-5`n**Created:**")
    Assert-True 'a size writes **Agent:** <its current id> under Assigned, and Assigned is unchanged' ($r.Exit -eq '0' -and [System.IO.File]::ReadAllText($cardLf) -ceq $wantAgent) ($r.All + "`n" + [System.IO.File]::ReadAllText($cardLf))
    Assert-True 'and the sizes were read from the repo''s labels' (@($r.Calls | Where-Object { $_.StartsWith("label${sep}list${sep}--repo${sep}acme/widgets") }).Count -eq 1 -and (Get-Edits $r).Count -eq 0) ($r.Calls -join ' / ')
    Assert-True 'and the readers read what Route wrote' ((Get-P20CardAgent -Content ([System.IO.File]::ReadAllText($cardLf))) -ceq 'claude-sonnet-5-5' -and (Get-P20CardAssigned -Content ([System.IO.File]::ReadAllText($cardLf))) -ceq 'me')
    $r = Invoke-Verb 'tkRoute K7M2 -Assign opus'
    $wantOpus = $cardText.Replace("**Created:**", "**Assigned:** me`n**Agent:** claude-opus-5-5`n**Created:**")
    Assert-True 'a second size rewrites the Agent line: still one line, Assigned unchanged' ($r.Exit -eq '0' -and [System.IO.File]::ReadAllText($cardLf) -ceq $wantOpus -and ([regex]::Matches([System.IO.File]::ReadAllText($cardLf), '(?m)^\*\*Agent:\*\*')).Count -eq 1) ($r.All + "`n" + [System.IO.File]::ReadAllText($cardLf))
    $stamp0 = (Get-Item -LiteralPath $cardLf).LastWriteTimeUtc
    $r = Invoke-Verb 'tkRoute K7M2 -Assign opus'
    Assert-True 'the same size again: nothing written, said once' ($r.Exit -eq '0' -and $r.Inner -match 'already says' -and [System.IO.File]::ReadAllText($cardLf) -ceq $wantOpus -and (Get-Item -LiteralPath $cardLf).LastWriteTimeUtc -eq $stamp0) $r.All
    $r = Invoke-Verb 'tkRoute K7M2 -Assign me'
    Assert-True '-Assign me still writes Assigned only: the card says me already, so nothing moves' ($r.Exit -eq '0' -and $r.Inner -match 'already says \*\*Assigned:\*\* me' -and [System.IO.File]::ReadAllText($cardLf) -ceq $wantOpus) $r.All
    # A CRLF card on the connected Space keeps CRLF through the Agent write.
    $cardCrlfGh = Join-Path $hub 'widgets/current/TaskM4P7-crlf-card.prompt.md'
    $crlfText = "# Task M4P7: CRLF card`r`n`r`n---`r`n`r`n**Sprint:** (Not set)`r`n**Created:** 2026-10-17`r`n"
    [System.IO.File]::WriteAllText($cardCrlfGh, $crlfText, $utf8)
    $r = Invoke-Verb 'tkRoute M4P7 -Assign fable'
    Assert-True 'a CRLF card: the Agent line lands above Created, CRLF kept on every line' ($r.Exit -eq '0' -and [System.IO.File]::ReadAllText($cardCrlfGh) -ceq $crlfText.Replace("**Created:**", "**Agent:** claude-fable-5-2`r`n**Created:**") -and -not ([regex]::IsMatch([System.IO.File]::ReadAllText($cardCrlfGh), "(?<!`r)`n"))) ($r.All + "`n" + [System.IO.File]::ReadAllText($cardCrlfGh))
    # A worker size the map has no current id for is refused, and the card is not touched.
    $scratchMap = Join-Path $pkg ([string](Get-P20Consts).models.file)
    $mapBefore = [System.IO.File]::ReadAllText($scratchMap)
    try {
        $noFable = $mapBefore.Replace('"fable": "claude-fable-5-2", ', '')
        [System.IO.File]::WriteAllText($scratchMap, $noFable, $utf8)
        $cardBefore = [System.IO.File]::ReadAllText($cardLf)
        $r = Invoke-Verb 'tkRoute K7M2 -Assign fable'
        Assert-True 'a size with no current id in the model map is refused, exit 2, the card untouched' ((Test-OneRefusal $r) -and $r.All.Contains("'fable' has no current model in") -and [System.IO.File]::ReadAllText($cardLf) -ceq $cardBefore -and $noFable -ne $mapBefore) (($r.Calls -join ' / ') + "`n" + $r.All)
    }
    finally { [System.IO.File]::WriteAllText($scratchMap, $mapBefore, $utf8) }

    $r = Invoke-Verb 'tkRoute 141 -Assign me -Space sandbox'
    Assert-True 'a local Space: a numbered card takes -Assign me, no gh asked' ($r.Exit -eq '0' -and $r.Calls.Count -eq 0 -and [System.IO.File]::ReadAllText($cardCrlf).Contains("**Assigned:** me`r`n**Created:**")) ($r.All + "`n" + ($r.Calls -join ' / '))
    Assert-True 'and the CRLF card stays CRLF, every line' (-not ([regex]::IsMatch([System.IO.File]::ReadAllText($cardCrlf), "(?<!`r)`n")))

    $before = Get-HubSnapshot
    $cardRefusals = [ordered]@{
        'a value that is neither me nor a size'    = @{ Snippet = 'tkRoute K7M2 -Assign haiku'; Says = "'haiku' is neither me nor a size"; Hint = 'me, fable, opus, sonnet (the worker labels on acme/widgets)' }
        'a size with no repository to read labels from' = @{ Snippet = 'tkRoute 141 -Assign opus -Space sandbox'; Says = 'no connected GitHub repository, so there are no worker labels to read'; Hint = '-Assign takes me alone' }
        'a card given another switch'              = @{ Snippet = 'tkRoute K7M2 -Assign me -Size opus'; Says = 'A card takes only -Assign' }
        'an id no card carries'                    = @{ Snippet = 'tkRoute Q4TN -Assign me'; Says = "No card with id 'Q4TN' in current/" }
        'a card id with no -Assign'                = @{ Snippet = 'tkRoute K7M2 -Size opus'; Says = "'K7M2' is not an issue number" }
    }
    foreach ($k in $cardRefusals.Keys) {
        $case = $cardRefusals[$k]
        $r = Invoke-Verb $case.Snippet
        $ok = (Test-OneRefusal $r) -and $r.All.Contains([string]$case.Says)
        if ($case.Hint) { $ok = $ok -and $r.All.Contains([string]$case.Hint) }
        Assert-True "refused, nothing written: $k" $ok (($r.Calls -join ' / ') + "`n" + $r.All)
    }
    Assert-True 'the refused cards were not touched' ((Get-HubSnapshot) -ceq $before)

    # -- -Seat: who takes an issue, by its seat in the org chart -----------------------
    Write-Host ""
    Write-Host "-- Route -Seat: a seat of the org chart -----------------" -ForegroundColor Cyan
    $orgPath = Join-Path $hub 'org.json'
    $orgText = @'
{
  "trees": [
    {
      "id": "mine",
      "positions": [
        { "id": "owner", "title": "Owner", "seats": [ { "id": "owner", "person": "Sam" } ] },
        { "id": "vp-product", "title": "VP of product", "reportsTo": "owner",
          "seats": [ { "id": "vp-product", "model": "claude-fable-5-2", "merges": true } ] },
        { "id": "team-lead", "title": "Team lead", "reportsTo": "owner",
          "seats": [ { "id": "alpha", "model": "opus", "space": "widgets" }, { "id": "beta", "model": "claude-sonnet-5-5", "space": "board" } ] },
        { "id": "reviewer", "title": "Reviewer", "reportsTo": "owner",
          "seats": [ { "id": "one", "model": "claude-opus-5-5" }, { "id": "two", "model": "claude-sonnet-5-5" } ] },
        { "id": "pm", "title": "PM", "reportsTo": "owner", "seats": [ { "id": "pm", "person": "Robin" } ] },
        { "id": "test-runner", "title": "Test runner", "reportsTo": "owner", "seats": [ { "id": "test-runner" } ] },
        { "id": "intern", "title": "Intern", "reportsTo": "owner", "seats": [ { "id": "intern", "model": "claude-haiku-5-5" } ] },
        { "id": "guest", "title": "Guest", "reportsTo": "owner", "seats": [ { "id": "guest", "model": "house-model-9" } ] },
        { "id": "builder", "title": "Builder", "reportsTo": "team-lead", "defaultModel": "claude-sonnet-5-5", "seats": [] }
      ]
    }
  ]
}
'@
    [System.IO.File]::WriteAllText($orgPath, $orgText, $utf8)
    $card132 = Join-Path $hub 'widgets/current/132-ledger-counts.prompt.md'
    $card132Text = "# Bug 132: Ledger counts`n`n## Summary`nCount the ledger.`n`n---`n`n**Sprint:** (Not set)`n**Created:** 2026-12-12`n"
    [System.IO.File]::WriteAllText($card132, $card132Text, $utf8)
    # A model's seat takes the issue off you; the owner's seat takes off every size.
    $sizeOpus = "$base --add-label opus --remove-label fable,sonnet --remove-assignee @me"
    $ownerMe = "$base --add-assignee @me --remove-label fable,opus,sonnet"

    # The table: each -Seat input, what gh is asked to write, and the card's line.
    $seatRows = @(
        @{ Name = 'a known seat, <position>.<seat>'; Snippet = 'tkRoute 132 -Seat team-lead.alpha'; Edits = @($sizeOpus); Line = 'opus (seat team-lead.alpha)' },
        @{ Name = 'a per-Space seat: the position alone is the seat serving this Space'; Snippet = 'tkRoute 132 -Seat team-lead'; Edits = @($sizeOpus); Line = 'opus (seat team-lead.alpha)' },
        @{ Name = 'a position of one seat, by its id alone; a model id is looked up for its family'; Snippet = 'tkRoute 132 -Seat vp-product'; Edits = @("$base --add-label fable --remove-label opus,sonnet --remove-assignee @me"); Line = 'fable (seat vp-product.vp-product)' },
        @{ Name = 'the owner''s seat is -Assign me'; Snippet = 'tkRoute 132 -Seat owner'; Edits = @($ownerMe); Line = 'me (seat owner.owner)' },
        @{ Name = 'a -Size that agrees with the seat is the same one write'; Snippet = 'tkRoute 132 -Seat reviewer.one -Size OPUS'; Edits = @($sizeOpus); Line = 'opus (seat reviewer.one)' },
        @{ Name = 'with a severity and a milestone in the same call: each its own write, in the usage''s order'; Snippet = "tkRoute 132 -Seat team-lead.alpha -Priority p2 -Milestone 'going PUBLIC'"; Edits = @($sizeOpus, "$base --milestone Going public", "$base --add-label p2 --remove-label p1,p3"); Line = 'opus (seat team-lead.alpha)' }
    )
    foreach ($row in $seatRows) {
        [System.IO.File]::WriteAllText($card132, $card132Text, $utf8)
        $r = Invoke-Verb $row.Snippet -IssueLabels 'p1,p3'
        $wantCard = $card132Text.Replace('**Created:**', "**Assigned:** $($row.Line)`n**Created:**")
        $gotCard = [System.IO.File]::ReadAllText($card132)
        Assert-True "-Seat, $($row.Name): exit 0, the exact gh writes" ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq ($row.Edits -join '/')) (((Get-Edits $r) -join ' / ') + "`n" + $r.All)
        Assert-True "-Seat, $($row.Name): the card's **Assigned:** line, above Created" ($gotCard -ceq $wantCard) ($r.All + "`n" + $gotCard)
        Assert-True "-Seat, $($row.Name): the readers read it back" ((Get-P20CardAssigned -Content $gotCard) -ceq ($row.Line -replace ' \(seat .*$', '') -and (Get-P20CardAssignedSeat -Content $gotCard) -ceq ($row.Line -replace '^.*\(seat (.*)\)$', '$1')) $gotCard
    }
    $r = Invoke-Verb 'tkRoute 132 -Seat team-lead.alpha'
    Assert-True '-Seat alone is a single gh write' ((Get-Edits $r).Count -eq 1) ($r.Calls -join ' / ')
    Assert-True 'and says what it wrote, on the tracker and on the card' ($r.Inner -match 'Routed #132 on acme/widgets: size opus\.' -and $r.Inner.Contains('132-ledger-counts.prompt.md already says **Assigned:** opus (seat team-lead.alpha)')) $r.Inner
    $gotCard = [System.IO.File]::ReadAllText($card132)
    Assert-True 'the card''s bytes: written through Write-CardText, UTF-8 with no BOM, LF kept' ((([System.IO.File]::ReadAllBytes($card132))[0] -ne 0xEF) -and -not $gotCard.Contains("`r") -and @([regex]::Matches($gotCard, '(?m)^\*\*Assigned:\*\*')).Count -eq 1)
    # Another seat rewrites the one line; a CRLF card keeps CRLF.
    # Re-routing, each way: the new seat's one write takes the other answer away,
    # so the tracker and the card say the same thing.
    $r = Invoke-Verb 'tkRoute 132 -Seat owner'
    Assert-True 're-route from a model''s seat to the owner''s: one write, @me added and every size removed' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq $ownerMe) (((Get-Edits $r) -join ' / ') + "`n" + $r.All)
    Assert-True 'and the one Assigned line is rewritten to the owner''s seat' ([System.IO.File]::ReadAllText($card132) -ceq $card132Text.Replace('**Created:**', "**Assigned:** me (seat owner.owner)`n**Created:**")) ([System.IO.File]::ReadAllText($card132))
    $r = Invoke-Verb 'tkRoute 132 -Seat team-lead.alpha'
    Assert-True 're-route from the owner''s seat to a model''s: one write, the size added and @me removed' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq $sizeOpus) (((Get-Edits $r) -join ' / ') + "`n" + $r.All)
    Assert-True 'and the one Assigned line is rewritten to the model''s seat' ([System.IO.File]::ReadAllText($card132) -ceq $card132Text.Replace('**Created:**', "**Assigned:** opus (seat team-lead.alpha)`n**Created:**")) ([System.IO.File]::ReadAllText($card132))
    # A later write that fails: the seat's write was made, the card line was not, and the hint says both.
    [System.IO.File]::WriteAllText($card132, $card132Text, $utf8)
    $r = Invoke-Verb "tkRoute 132 -Seat team-lead.alpha -Milestone 'Going public'" -FailOn '--milestone'
    Assert-True 'a later write that fails: exit 2, the hint names the seat''s write and the card line not written' ($r.Exit -eq '2' -and $r.All.Contains('Written before it: size opus.') -and $r.All.Contains('The **Assigned:** line on 132-ledger-counts.prompt.md was not written.') -and [System.IO.File]::ReadAllText($card132) -ceq $card132Text) $r.All
    $card133 = Join-Path $hub 'widgets/backlog/133-crlf-ledger.prompt.md'
    New-Item -ItemType Directory -Path (Split-Path $card133 -Parent) -Force | Out-Null
    $card133Text = "# Bug 133: CRLF ledger`r`n`r`n---`r`n`r`n**Sprint:** (Not set)`r`n**Created:** 2026-12-12`r`n"
    [System.IO.File]::WriteAllText($card133, $card133Text, $utf8)
    $r = Invoke-Verb 'tkRoute 133 -Seat team-lead'
    Assert-True 'a card in backlog/, CRLF: the line lands above Created, CRLF kept on every line' ($r.Exit -eq '0' -and [System.IO.File]::ReadAllText($card133) -ceq $card133Text.Replace('**Created:**', "**Assigned:** opus (seat team-lead.alpha)`r`n**Created:**")) ($r.All + "`n" + [System.IO.File]::ReadAllText($card133))

    # -WhatIf: the reads, the gh lines and the card line printed; nothing written.
    [System.IO.File]::WriteAllText($card132, $card132Text, $utf8)
    $r = Invoke-Verb "tkRoute 132 -Seat team-lead -Priority p2 -WhatIf" -IssueLabels 'p1,p3'
    Assert-True '-Seat -WhatIf: no gh write, the card untouched, exit 0' ($r.Exit -eq '0' -and (Get-Edits $r).Count -eq 0 -and [System.IO.File]::ReadAllText($card132) -ceq $card132Text) (($r.Calls -join ' / ') + "`n" + $r.All)
    Assert-True '-Seat -WhatIf prints each gh write and the card line' ($r.Inner.Contains("[WhatIf] gh $sizeOpus") -and $r.Inner.Contains("[WhatIf] gh $base --add-label p2 --remove-label p1,p3") -and $r.Inner.Contains('[WhatIf] 132-ledger-counts.prompt.md: **Assigned:** opus (seat team-lead.alpha)')) $r.Inner

    # An issue with no card: routed all the same, and said.
    $r = Invoke-Verb 'tkRoute 140 -Seat team-lead.alpha'
    Assert-True 'an issue with no card: the one write, and the verb says no line was written' ($r.Exit -eq '0' -and ((Get-Edits $r) -join '/') -ceq 'issue edit 140 --repo acme/widgets --add-label opus --remove-label fable,sonnet --remove-assignee @me' -and $r.Inner -match 'No card carries #140') $r.All

    # The refusals: exit 2, one Error block, no gh write, the hub untouched.
    [System.IO.File]::WriteAllText($card132, $card132Text, $utf8)
    $twin = Join-Path $hub 'widgets/backlog/150-twin.prompt.md'
    [System.IO.File]::WriteAllText($twin, "# Bug 150: Twin`n`n**Created:** 2026-12-12`n", $utf8)
    [System.IO.File]::WriteAllText((Join-Path $hub 'widgets/current/150-twin.prompt.md'), "# Bug 150: Twin`n`n**Created:** 2026-12-12`n", $utf8)
    $before = Get-HubSnapshot
    $seatRefusals = [ordered]@{
        'an unknown position'                 = @{ Snippet = 'tkRoute 132 -Seat nowhere'; Says = "'nowhere' is not a seat of the tree 'mine'."; Hint = 'Hint:  Seats: owner.owner, vp-product.vp-product, team-lead.alpha' }
        'an unknown seat of a known position' = @{ Snippet = 'tkRoute 132 -Seat team-lead.gamma'; Says = "'team-lead.gamma' is not a seat of the tree 'mine'."; Hint = 'Hint:  Seats: owner.owner' }
        'a vacant seat'                       = @{ Snippet = 'tkRoute 132 -Seat test-runner'; Says = 'The seat test-runner.test-runner is vacant'; Hint = 'Staff -Seat test-runner.test-runner -Model' }
        'a person''s seat that is not the owner''s' = @{ Snippet = 'tkRoute 132 -Seat pm.pm'; Says = 'The seat pm.pm is Robin''s, a person''s'; Hint = "seat's 'person' is not an assignee" }
        'a pool'                              = @{ Snippet = 'tkRoute 132 -Seat builder'; Says = "'builder' is a pool in the tree 'mine'" }
        'several seats, none serving the Space' = @{ Snippet = 'tkRoute 132 -Seat reviewer'; Says = "none of them serves the Space 'widgets'"; Hint = 'reviewer.one' }
        'a model the map does not know'       = @{ Snippet = 'tkRoute 132 -Seat guest'; Says = "sits 'house-model-9', which Config/models.json does not know" }
        'a family that is no worker label'    = @{ Snippet = 'tkRoute 132 -Seat intern'; Says = "The seat intern.intern routes to haiku, and 'haiku' is not a worker label on acme/widgets"; Hint = 'Sizes on acme/widgets: fable, opus, sonnet' }
        '-Seat and -Assign together'          = @{ Snippet = 'tkRoute 132 -Seat owner -Assign me'; Says = '-Seat owner and -Assign me both say who takes it' }
        '-Seat and a -Size that disagree'     = @{ Snippet = 'tkRoute 132 -Seat team-lead.alpha -Size sonnet'; Says = '-Seat team-lead.alpha routes to opus, and -Size sonnet disagrees' }
        'the owner''s seat with a -Size'      = @{ Snippet = 'tkRoute 132 -Seat owner -Size opus'; Says = 'is the owner''s seat, and -Size opus names a builder as well' }
        'a card id'                           = @{ Snippet = 'tkRoute K7M2 -Seat owner'; Says = "'K7M2' is not an issue number" }
        'an issue two cards carry'            = @{ Snippet = 'tkRoute 150 -Seat owner'; Says = '#150 is carried by 2 cards' }
        'a local Space'                       = @{ Snippet = 'tkRoute 141 -Seat owner -Space sandbox'; Says = 'This Space is local' }
    }
    foreach ($k in $seatRefusals.Keys) {
        $case = $seatRefusals[$k]
        $r = Invoke-Verb $case.Snippet
        $ok = (Test-OneRefusal $r) -and $r.All.Contains([string]$case.Says)
        if ($case.Hint) { $ok = $ok -and $r.All.Contains([string]$case.Hint) }
        Assert-True "-Seat refused, nothing written: $k" $ok (($r.Calls -join ' / ') + "`n" + $r.All)
    }
    Remove-Item -LiteralPath $orgPath -Force
    $r = Invoke-Verb 'tkRoute 132 -Seat owner'
    Assert-True '-Seat refused, nothing written: no org.json in the hub' ((Test-OneRefusal $r) -and $r.All.Contains('There is no org.json in the hub') -and $r.All.Contains('Staff -Preset')) $r.All
    [System.IO.File]::WriteAllText($orgPath, '{ "trees": [] }', $utf8)
    $r = Invoke-Verb 'tkRoute 132 -Seat owner'
    Assert-True '-Seat refused, nothing written: an org.json the reader refuses' ((Test-OneRefusal $r) -and $r.All.Contains('has no trees')) $r.All
    [System.IO.File]::WriteAllText($orgPath, $orgText, $utf8)
    Assert-True 'the refused -Seat calls touched no card' ([System.IO.File]::ReadAllText($card132) -ceq $card132Text -and ((Get-HubSnapshot) -replace '(?m)^.*org\.json\|.*$', '') -ceq ($before -replace '(?m)^.*org\.json\|.*$', '')) ([System.IO.File]::ReadAllText($card132))

    $usage = Invoke-Verb 'tkRoute -Help'
    Assert-True 'Route -Help renders the usage' ($usage.Inner -match [regex]::Escape('Route <n|id> [-Size <label>] [-Assign <me|size>] [-Seat <position[.seat]>] [-Milestone <title>] [-Priority <p1|p2|p3|p4>] [-DeepWater] [-Space <slug>] [-WhatIf]')) $usage.Inner
    $usage = Invoke-Verb 'tkTriage -Help'
    Assert-True 'Triage -Help renders the usage' ($usage.Inner -match [regex]::Escape('Triage [-Space <slug>] [-AsJson]')) $usage.Inner
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally {
    Remove-Item $scratch -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host ""
$total = $script:passed + $script:failed
Write-Host "  Results: $script:passed/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
if ($script:failed -gt 0) {
    Write-Host ""
    foreach ($e in $script:errors) { Write-Host $e -ForegroundColor Red }
}
Write-Host ""
if (Get-Command Write-P20TestResult -ErrorAction SilentlyContinue) {
    Write-P20TestResult -Suite 'Triage' -Result $(if ($script:failed -eq 0) { 'pass' } else { 'fail' }) -Passed $script:passed -Total $total
}
if ($script:failed -gt 0) { exit 1 }
exit 0
