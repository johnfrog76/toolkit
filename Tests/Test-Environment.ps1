<#
.SYNOPSIS
    Env's optional-surface inventory, run THROUGH THE WRAPPER the way a user runs it.
.DESCRIPTION
    `{cliPrefix}Env` is `Get-P20Environment`, and that wrapper invokes
    `Scripts/Get-Environment.ps1` from INSIDE the module. The script then calls
    back into the module's global accessors -- `Get-P20NavAliases`,
    `Get-P20Features`, `Get-CliPrefix` -- and that is a different scope chain
    from the one every other suite exercised: function -> the running script's
    scope -> module scope. A `$script:` read inside a global function binds to
    the NEAREST script scope, which in that shape is the .ps1's and not the
    module's, so the nav table came back null and the org-scoped feature list
    came back empty. Env printed `not configured` for three configured
    shortcuts and `off` for an org whose hub.json says sprintAwareness is true,
    while `Menu -All` on the same data in the same session was right.

    The suites were green through all of it because they exercised the script or
    the function, never the wrapper. So this one runs the wrapper.

    Three clauses, narrowing:

      1. The user's call shape. `{prefix}Env` in a clean child shell, against a
         scratch package and a scratch hub: the Navigation shortcuts row reads
         `on -- 1 configured` and Sprint awareness reads `on`.
      2. The two call shapes agree. The whole "Optional surfaces" block printed
         by the in-module shape and by a direct run of the script are byte-equal
         -- by construction, not by two paths that happen to agree today
         (the issue's item 3: one resolver, one call shape).
      3. The accessors themselves, with the shadow case forced. A probe script
         deliberately assigns $NavAliases, $activeSpace, $SpaceScopedFeatures,
         $defaultConfig and $localConfig of its own, then asks the accessors.
         Direct and in-module answers must match. This is the cheap guard: it
         fails the moment an accessor goes back to reading module state through
         a name an intervening script can shadow.

    NOTHING here reads the real hub or the engineer's config.local.json. Every
    run builds its own package and its own hub under the temp directory, points
    PROMPTS_ROOT and P20_USAGE_LOG_DIR at them, and clears the Teams webhook
    variables so the inventory's last row is the same on every machine.

    Neither `az` nor `gh` is ever really called: the child shell defines one of
    each that returns nothing and a non-zero exit code before the module is
    imported, so the environment probe takes its "not logged in" path without a
    network call or a real credential being read. As a second wall, stub az and
    gh sit first on PATH for the whole suite and log what they are asked; the
    last assertion fails if any row reached them. Section 7 scripts its own
    stand-ins ahead of those, because it is about what a child would run.

    Run:  pwsh -File Tests/Test-Environment.ps1
#>
[CmdletBinding()]
param([switch]$Help)

if ($Help) {
    Write-Host ""
    Write-Host "  Test-Environment -- Env's optional surfaces, through the wrapper" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "  Wrapper      {prefix}Env reports configured surfaces as on"
    Write-Host "  Agreement    the in-module and direct call shapes print one identical block"
    Write-Host "  Accessors    the shadow case: a script's own variables cannot change the answer"
    Write-Host "  Import       no gh or az call on import; the tier probed once, on first need"
    Write-Host ""
    return
}

$ErrorActionPreference = 'Stop'

$testDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pkgRoot = Split-Path $testDir -Parent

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
        Write-Host "  FAIL  $Name" -ForegroundColor Red
        if ($Detail) { Write-Host "        $Detail" -ForegroundColor DarkYellow }
        $script:errors += "$Name -- $Detail"
    }
}

# -- The sandbox ---------------------------------------------------------------
# A scratch COPY of the package plus a scratch HUB beside it. The hub is what
# makes this test possible at all: sprintAwareness is the one ORG-scoped flag,
# so it can only be turned on by an org, and an org with a private flag belongs
# in hub.json rather than in the committed config.
$sandboxRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-env-" + [guid]::NewGuid().ToString('N').Substring(0, 12))
$pkgDir = Join-Path $sandboxRoot 'package'
$hubDir = Join-Path $sandboxRoot 'hub'
$logDir = Join-Path $sandboxRoot 'logs'

function New-EnvSandbox {
    New-Item -ItemType Directory -Path $pkgDir -Force | Out-Null
    New-Item -ItemType Directory -Path $hubDir -Force | Out-Null
    New-Item -ItemType Directory -Path $logDir -Force | Out-Null

    foreach ($file in @('utilities.psm1', 'config.default.json', 'consts.json')) {
        Copy-Item (Join-Path $pkgRoot $file) $pkgDir -Force
    }
    Copy-Item (Join-Path $pkgRoot 'Scripts') $pkgDir -Recurse -Force
    Copy-Item (Join-Path $pkgRoot 'Config')  $pkgDir -Recurse -Force

    # The hub declares one org, and that org declares the one org-scoped flag.
    # status 'local' keeps the tier decision away from ADO on top of the stub az.
    $hubJson = @'
{
  "hub": 1,
  "orgs": [
    {
      "slug": "envtest",
      "name": "Env Test",
      "status": "local",
      "promptsFolder": "envtest",
      "features": { "sprintAwareness": true }
    },
    { "slug": "envgh", "name": "Env GitHub", "status": "local", "promptsFolder": "envgh", "org": "https://github.com/acme/widgets", "howIWork": "agents" },
    { "slug": "envfresh", "name": "Env Fresh", "status": "local", "promptsFolder": "envfresh", "org": "https://github.com/acme/fresh" },
    { "slug": "envado", "name": "Env Azure", "status": "local", "promptsFolder": "envado", "org": "https://dev.azure.com/acme", "howIWork": "agents" }
  ]
}
'@
    [System.IO.File]::WriteAllText((Join-Path $hubDir 'hub.json'), $hubJson,
        (New-Object System.Text.UTF8Encoding($false)))
    New-Item -ItemType Directory -Path (Join-Path $hubDir 'envtest') -Force | Out-Null

    # The machine's half: the hub, the active Space, and ONE nav shortcut with a
    # path. The shipped aliases carry empty paths, so one configured path is
    # what turns the Navigation row from 'not configured' into 'on -- 1 configured'.
    $local = [ordered]@{
        quietStart  = $true
        promptsRoot = $hubDir
        activeOrg   = 'envtest'
        aliases     = [ordered]@{
            Home = [ordered]@{ path = $hubDir; display = $true; description = 'The scratch hub' }
        }
        # A second Teams recipient, beside the shipped manager: the Teams
        # delivery row names both, from the one reader SendTeams' gate 2 uses.
        managerWorkflow = [ordered]@{
            communication = [ordered]@{ recipients = [ordered]@{ mom = [ordered]@{ type = 'chat'; display = 'Mom' } } }
        }
    }
    [System.IO.File]::WriteAllText((Join-Path $pkgDir 'config.local.json'),
        ($local | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))
}

# -- What the child shell does before it imports anything ----------------------
# Five things, and each one is a way this suite could otherwise read or write
# something that belongs to the engineer:
#
#   PSModulePath    limited to the scratch package, so a toolkit installed on
#                   the machine cannot answer for {prefix}Env (Test-ExitCodes
#                   makes the same point at length).
#   PROMPTS_ROOT    the scratch hub. The runner exports an empty scratch hub for
#                   child suites, which this suite clears or overrides, and that override WINS over configured
#                   promptsRoot, so leaving it alone would point this run at a
#                   hub with no hub.json and the sprint row would read off for
#                   the wrong reason.
#   P20_USAGE_LOG   the scratch logs folder, so a run appends nothing to the
#                   engineer's usage log.
#   az, gh          stubs that produce no output and a non-zero exit code.
#                   Get-Environment.ps1 probes `az account show` and `gh auth
#                   status`; a suite must not run a real one, and a machine that happens to be logged
#                   in must not print different rows from one that is not.
#   TEAMS_WEBHOOK_* cleared, so the Teams row is the same on every machine.
function New-ChildPreamble {
    $pkg = $pkgDir -replace "'", "''"
    $hub = $hubDir -replace "'", "''"
    $log = $logDir -replace "'", "''"
    return @"
`$env:PSModulePath = '$pkg'
`$env:PROMPTS_ROOT = '$hub'
`$env:P20_USAGE_LOG_DIR = '$log'
Get-ChildItem Env: | Where-Object { `$_.Name -like 'TEAMS_WEBHOOK_*' } |
    ForEach-Object { Remove-Item "Env:\`$(`$_.Name)" -ErrorAction SilentlyContinue }
function global:az { `$global:LASTEXITCODE = 1 }
function global:gh { `$global:LASTEXITCODE = 1 }
Import-Module '$pkg/utilities.psm1' -Force -DisableNameChecking
"@
}

function Invoke-InChild {
    <# Run a snippet in a clean child shell against the sandbox; return all of it. #>
    param([Parameter(Mandatory)][string]$Snippet)
    $runner = Join-Path $sandboxRoot ("run-" + [guid]::NewGuid().ToString('N').Substring(0, 8) + ".ps1")
    [System.IO.File]::WriteAllText($runner, ((New-ChildPreamble) + "`n" + $Snippet + "`n"),
        (New-Object System.Text.UTF8Encoding($false)))
    $out = & pwsh -NoProfile -File $runner 2>&1
    return (($out | ForEach-Object { $_.ToString() }) -join "`n")
}

function Get-Marked {
    <# The text between two markers a child printed, trimmed line by line. #>
    param([string]$Text, [string]$Name)
    $lines = $Text -split "`r?`n"
    $collecting = $false
    $out = @()
    foreach ($line in $lines) {
        if ($line -match "^$Name-END$") { $collecting = $false; continue }
        if ($collecting) { $out += $line.TrimEnd() }
        if ($line -match "^$Name-BEGIN$") { $collecting = $true }
    }
    return ($out -join "`n")
}

Write-Host ""
Write-Host "  Env -- the optional-surface inventory through the wrapper" -ForegroundColor Cyan
Write-Host "  ------------------------------------------------" -ForegroundColor DarkGray
Write-Host ""

# No row can reach a real tracker: stub az and gh first on PATH for every child, and the last
# assertion reads their log. The stand-ins of section 7 script their own answers ahead of these.
. (Join-Path $testDir 'Get-TestHost.ps1')
$script:trackerStubs = New-P20TrackerStubs -Prefix 'p20-env-notracker-'
try {

Write-Host "-- The tracker stubs are first on PATH for every child --" -ForegroundColor Cyan
$null = Invoke-P20TestHost -NonInteractive -Command "az account show; gh auth status"
$probed = @(Get-P20TrackerStubCalls $script:trackerStubs)
Assert-True 'a child asking az and gh reaches the stubs, not a real tracker' ($probed.Count -eq 2 -and $probed[0] -match '^az account show' -and $probed[1] -match '^gh auth status') ($probed -join ' | ')
Clear-P20TrackerStubCalls $script:trackerStubs

New-EnvSandbox

# -- 1. The user's call shape --------------------------------------------------
Write-Host "  Through the wrapper" -ForegroundColor Magenta

$envOut = Invoke-InChild 'tkEnv'

Assert-True 'the report reaches the Optional surfaces block' `
    ($envOut -match 'Optional surfaces') $envOut

# Which build this is, in the first block: consts.json's version, read through
# the contract and never typed in the script.
$contractVersion = [string]((Get-Content (Join-Path $pkgRoot 'consts.json') -Raw -Encoding UTF8 | ConvertFrom-Json).version)
Assert-True "the first block names the version, consts.json's ($contractVersion)" `
    ($contractVersion -and ($envOut -match ('(?m)^\s*Version:\s+' + [regex]::Escape($contractVersion) + '\s*$'))) $envOut

# The row, whole: title, state and the count. `not configured` here is the bug
# this suite exists for, and `on` with no count would mean the nav table arrived
# but the paths did not.
Assert-True 'a configured nav shortcut reads on through the wrapper' `
    ($envOut -match 'Navigation shortcuts\s+on -- 1 configured') $envOut
Assert-True 'and the row does not claim the category is unconfigured' `
    ($envOut -notmatch 'Navigation shortcuts\s+not configured') $envOut

# sprintAwareness is org-scoped, so this row also proves Get-P20Features
# reached the ACTIVE ORG through the wrapper, not just the two config files.
Assert-True "an org's sprintAwareness reads on through the wrapper" `
    ($envOut -match "Sprint awareness\s+on -- this org's board") $envOut
Assert-True 'and the row is not reported off' `
    ($envOut -notmatch 'Sprint awareness\s+off') $envOut

# The prefix resolves through the wrapper too -- same hazard, same fix.
Assert-True 'the config line names the active Space, not a placeholder' `
    ($envOut -match 'spaces\.envtest\.features\.sprintAwareness=true') $envOut
Assert-True 'and no repair hint teaches the old orgs.<slug> key path' `
    ($envOut -notmatch 'Config -Set orgs\.') $envOut

# The Teams delivery row names the recipients declared -- the shipped one and
# this machine's -- by key, and no variable is set, so it is not configured.
Assert-True 'the Teams delivery row names the declared recipients' `
    ($envOut -match 'Teams delivery\s+not configured -- gate 2 of a Teams send; recipients: manager, mom') $envOut

# A row that is genuinely off must still read off: the fix must not have made
# everything look configured.
Assert-True 'a surface that really is off still reads off' `
    ($envOut -match 'Growth module\s+off') $envOut

# The tier line says WHY, and a local org is not a failure: it is never probed,
# so nothing about it is "unavailable" or "not logged in" in red.
#
Assert-True 'the tier line names the org and says it works from its cards' `
    ($envOut -match "Tier:\s+Working from your cards \(Tier 2\) -- 'envtest' works from its cards") $envOut
Assert-True 'a local org is never reported as unreachable or logged out' `
    ($envOut -notmatch 'ADO Add-on\s+unreachable' -and $envOut -notmatch '\[X\]\s+az login') $envOut
# The az rows print only where az is installed.
if (Get-Command az -ErrorAction SilentlyContinue) {
    # A note, not a pass: a check that cannot run is information (#689), as /env marks it.
    Assert-True 'a local org reads the ADO Add-on as a note: not configured, and expected' `
        ($envOut -match '\[--\]\s+ADO Add-on\s+not configured \(expected\)') $envOut
}

# -- 1b. The hub row: configured, and not configured -------------------
# "The hub resolved" is not "a hub was configured": with no promptsRoot anywhere
# the module falls back to the folder above the package, which exists on every
# machine, and the row used to tick green on it while the Optional surfaces block
# below it said "not configured". Same test as Start's, so the two cannot differ.
Assert-True 'a configured hub is an [ok] row carrying its path' `
    ($envOut -match '\[ok\]  Hub {2,}\S') $envOut
Assert-True 'and it is not called unconfigured' `
    ($envOut -notmatch '\[--\]  Hub {2,}') $envOut

$localFile = Join-Path $pkgDir 'config.local.json'
$localKept = [System.IO.File]::ReadAllText($localFile)
$unset = Get-Content -LiteralPath $localFile -Raw | ConvertFrom-Json
$unset.PSObject.Properties.Remove('promptsRoot')
[System.IO.File]::WriteAllText($localFile, ($unset | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding($false)))
try {
    $runner = Join-Path $sandboxRoot 'run-unset-hub.ps1'
    $pkgQ = $pkgDir -replace "'", "''"
    $logQ = $logDir -replace "'", "''"
    $unsetScript = @"
`$env:PSModulePath = '$pkgQ'
Remove-Item Env:\PROMPTS_ROOT -ErrorAction SilentlyContinue
`$env:P20_USAGE_LOG_DIR = '$logQ'
Get-ChildItem Env: | Where-Object { `$_.Name -like 'TEAMS_WEBHOOK_*' } |
    ForEach-Object { Remove-Item "Env:\`$(`$_.Name)" -ErrorAction SilentlyContinue }
function global:az { `$global:LASTEXITCODE = 1 }
function global:gh { `$global:LASTEXITCODE = 1 }
Import-Module '$pkgQ/utilities.psm1' -Force -DisableNameChecking
tkEnv
"@
    [System.IO.File]::WriteAllText($runner, $unsetScript, (New-Object System.Text.UTF8Encoding($false)))
    $unsetOut = (& pwsh -NoProfile -File $runner 2>&1 | ForEach-Object { $_.ToString() }) -join "`n"
}
finally {
    [System.IO.File]::WriteAllText($localFile, $localKept, (New-Object System.Text.UTF8Encoding($false)))
}
Assert-True 'with no hub configured the Hub row reads not configured, and says to run Start' `
    ($unsetOut -match '\[--\]  Hub {2,}not configured -- run tkStart') $unsetOut
Assert-True 'it is a note, not a green tick or a red cross' `
    ($unsetOut -notmatch '\[ok\]  Hub {2,}' -and $unsetOut -notmatch '\[X\]  Hub {2,}') $unsetOut
Assert-True 'and the Optional surfaces block on the same screen says the same thing' `
    ($unsetOut -match 'Your hub\s+not configured') $unsetOut
# -- 2. The two call shapes agree ---------------------------------------------
Write-Host ""
Write-Host "  One resolver, one call shape" -ForegroundColor Magenta

$compare = Invoke-InChild @'
function Get-SurfaceBlock([string]$text) {
    $lines = $text -split "`r?`n"
    $out = @()
    $started = $false
    foreach ($line in $lines) {
        if ($line -match 'Optional surfaces') { $started = $true }
        if (-not $started) { continue }
        if ($line -match 'commands unavailable') { break }
        $out += $line.TrimEnd()
    }
    return ($out -join "`n")
}
$envScript = Join-Path $PSScriptRoot 'package/Scripts/Get-Environment.ps1'
$direct = (& $envScript *>&1 | Out-String)
$m = Get-Module utilities
$inModule = (& $m ([scriptblock]::Create("& '$envScript' *>&1 | Out-String")))
"BLOCK-DIRECT-BEGIN"
Get-SurfaceBlock $direct
"BLOCK-DIRECT-END"
"BLOCK-MODULE-BEGIN"
Get-SurfaceBlock ($inModule | Out-String)
"BLOCK-MODULE-END"
'@

$directBlock = Get-Marked $compare 'BLOCK-DIRECT'
$moduleBlock = Get-Marked $compare 'BLOCK-MODULE'

Assert-True 'the direct call produces an Optional surfaces block' `
    ($directBlock -match 'Navigation shortcuts') $compare
Assert-True 'so does the in-module call' `
    ($moduleBlock -match 'Navigation shortcuts') $compare
Assert-True 'and the two blocks are identical' ($directBlock -eq $moduleBlock) `
    "direct:`n$directBlock`n---`nin-module:`n$moduleBlock"

# -- 3. The accessors, with the shadow forced ---------------------------------
# The cheap guard. Every name the accessors used to read through the scope chain
# is deliberately taken by the probe script, which is exactly what a module
# -launched script is free to do.
Write-Host ""
Write-Host "  The accessors, with the shadow case forced" -ForegroundColor Magenta

$probeBody = @'
$NavAliases = 'shadow'
$activeSpace = 'shadow'
$SpaceScopedFeatures = 'shadow'
$defaultConfig = 'shadow'
$localConfig = 'shadow'
$CommandPrefix = 'shadow'
$script:NavAliases = 'shadow'
$script:SpaceScopedFeatures = 'shadow'
$script:CommandPrefix = 'shadow'
$nav = Get-P20NavAliases
$features = Get-P20Features
$navType = 'null'
$navKeys = -1
$configured = -1
if ($null -ne $nav) {
    $navType = $nav.GetType().Name
    if ($nav -is [System.Collections.IDictionary]) {
        $navKeys = @($nav.Keys).Count
        $configured = @($nav.Keys | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$nav[$_].path) }).Count
    }
}
$sprint = 'absent'
if ($features -and $features.ContainsKey('sprintAwareness')) { $sprint = [string]$features['sprintAwareness'] }
"NAVTYPE=$navType NAVKEYS=$navKeys CONFIGURED=$configured SPRINT=$sprint PREFIX=$(Get-CliPrefix)"
'@
[System.IO.File]::WriteAllText((Join-Path $sandboxRoot 'probe.ps1'), $probeBody,
    (New-Object System.Text.UTF8Encoding($false)))

$probeOut = Invoke-InChild @'
$probe = Join-Path $PSScriptRoot 'probe.ps1'
"PROBE-DIRECT-BEGIN"
& $probe
"PROBE-DIRECT-END"
"PROBE-MODULE-BEGIN"
& (Get-Module utilities) ([scriptblock]::Create("& '$probe'"))
"PROBE-MODULE-END"
'@

$probeDirect = (Get-Marked $probeOut 'PROBE-DIRECT').Trim()
$probeModule = (Get-Marked $probeOut 'PROBE-MODULE').Trim()

Assert-True 'the probe answered in the direct shape' ($probeDirect -match 'NAVKEYS=') $probeOut
Assert-True 'the probe answered in the in-module shape' ($probeModule -match 'NAVKEYS=') $probeOut
Assert-True 'a script cannot shadow the nav table away' `
    ($probeDirect -eq $probeModule) "direct: $probeDirect`nin-module: $probeModule"
Assert-True 'the nav table is the real table, not whatever the script named' `
    ($probeModule -match 'NAVTYPE=Hashtable' -and $probeModule -notmatch 'NAVKEYS=-1') $probeModule
Assert-True 'one shortcut is configured in both shapes' `
    ($probeModule -match 'CONFIGURED=1') $probeModule
Assert-True "the org's flag is merged in both shapes" `
    ($probeModule -match 'SPRINT=True') $probeModule
Assert-True 'the prefix resolves in both shapes' `
    ($probeModule -match 'PREFIX=tk') $probeModule

# -- 4. The five swept functions, with the shadow forced -----------------
# The audit moved every `$script:` read out of the global functions and into
# $script:ModuleState. This is the assertion the issue asked for: each of the
# five runs in BOTH call shapes -- direct, and through the module the way a
# launched script reaches it -- with a probe that shadows every name they used
# to read, and answers the same. The deprecation hint proves the SHARED state:
# printed once in the direct shape, silent for the same alias in the module
# shape (it remembered), printed for a fresh alias there.
Write-Host ""
Write-Host "  The swept functions, with the shadow case forced" -ForegroundColor Magenta

$sweepProbe = @'
$script:Config = 'shadow'; $script:Commands = 'shadow'; $script:AdoCommands = 'shadow'
$script:CommandMap = 'shadow'; $script:DeprecatedAliases = 'shadow'; $script:ShownDeprecationHints = 'shadow'
$script:SkipNavAliases = 'shadow'; $script:ModuleCommandsLoaded = 'shadow'; $script:ModuleState = 'shadow'
$Config = 'shadow'; $Commands = 'shadow'; $CommandMap = 'shadow'; $ModuleState = 'shadow'
$toolkitRoot = Join-Path ([System.IO.Path]::GetTempPath()) 'no-such-toolkit'; $script:toolkitRoot = $toolkitRoot
$map = Get-P20CommandMap | ConvertFrom-Json
$mods = Get-P20ModuleCommands
$menu = (Get-P20Menu -Markdown *>&1 | Out-String)
$menuAll = (Get-P20Menu -All *>&1 | Out-String)
Register-PromptAlias -Prefix 'zq' -Commands @('Status') -Force *>$null
$alias = if (Get-Command zqStatus -ErrorAction SilentlyContinue) { 'registered' } else { 'missing' }
$hintA = (Write-P20DeprecationHint 'tkSwitchOrg' *>&1 | Out-String).Trim()
$hintB = (Write-P20DeprecationHint 'tkNewAdoItem' *>&1 | Out-String).Trim()
"MAPKEYS=$(@($map.PSObject.Properties.Name).Count) TIMEOUTS=$([bool]$map._timeouts) MODS=$($mods.Length -gt 1) MENULINES=$(@($menu -split "`n" | Where-Object { $_ -match '\S' }).Count) ALLVIEW=$([bool]($menuAll -match 'Opt in by configuration')) ALIAS=$alias HINTA=$([bool]($hintA -match 'deprecated')) HINTB=$([bool]($hintB -match 'deprecated'))"
'@
[System.IO.File]::WriteAllText((Join-Path $sandboxRoot 'sweep-probe.ps1'), $sweepProbe,
    (New-Object System.Text.UTF8Encoding($false)))

$sweepOut = Invoke-InChild @'
$probe = Join-Path $PSScriptRoot 'sweep-probe.ps1'
"SWEEP-DIRECT-BEGIN"
& $probe
"SWEEP-DIRECT-END"
"SWEEP-MODULE-BEGIN"
& (Get-Module utilities) ([scriptblock]::Create("& '$probe'"))
"SWEEP-MODULE-END"
'@
$sweepDirect = (Get-Marked $sweepOut 'SWEEP-DIRECT').Trim()
$sweepModule = (Get-Marked $sweepOut 'SWEEP-MODULE').Trim()

Assert-True 'the swept probe answered in the direct shape, with a command map, module commands, a menu and an alias' `
    ($sweepDirect -match 'MAPKEYS=[1-9]\d* TIMEOUTS=True MODS=True MENULINES=[1-9]\d* ALLVIEW=True ALIAS=registered') $sweepOut
Assert-True 'the direct shape printed the deprecation hint the first time, for both aliases' `
    ($sweepDirect -match 'HINTA=True HINTB=True') $sweepDirect
Assert-True 'the module shape answered the same for the map, the module commands, the menu and the alias' `
    (($sweepModule -replace ' HINT.*$', '') -eq ($sweepDirect -replace ' HINT.*$', '')) "direct: $sweepDirect`nin-module: $sweepModule"
Assert-True 'and it REMEMBERED: the hints already shown were not shown again -- the shared state is reachable from a launched script' `
    ($sweepModule -match 'HINTA=False HINTB=False') $sweepModule

# -- The refusal contract, in both call shapes -----------------------------------
# A stated refusal is exit 2 and one block. The guard and the wrapper's own
# refusal read the code from a function, so a script the module launched sees 2
# and the guard does not mistake the script's exit 2 for a failure that said
# nothing (which printed a second "Error: exit code 2" block).
Write-Host ""
Write-Host "  A refusal, from a prompt and from a launched script" -ForegroundColor Magenta

$refusalProbe = @'
$rows = @(
    @{ Id = 'WRAP';   Run = { tkLog -Days abc } },
    @{ Id = 'SCRIPT'; Run = { tkArchive ZZZ9 } },
    @{ Id = 'LANE';   Run = { tkMove ZZZ9 -To Bogus } },
    @{ Id = 'THROW';  Run = { & (Get-Module utilities) { param($p) Invoke-ToolkitScript -Path $p -Name 'zzProbe' -Prefix 'zz' } (Join-Path $PSScriptRoot 'throw-stub.ps1') } }
)
foreach ($row in $rows) {
    $global:LASTEXITCODE = $null
    $text = (& $row.Run *>&1 | Out-String)
    $blocks = @($text -split "`r?`n" | Where-Object { $_ -match '^Error:' })
    "$($row.Id) CODE=[$LASTEXITCODE] BLOCKS=$($blocks.Count) GENERIC=$([bool]($text -match 'Error: exit code'))"
}
'@
[System.IO.File]::WriteAllText((Join-Path $sandboxRoot 'refusal-probe.ps1'), $refusalProbe,
    (New-Object System.Text.UTF8Encoding($false)))

[System.IO.File]::WriteAllText((Join-Path $sandboxRoot 'throw-stub.ps1'), "throw 'the stub threw on purpose'`n",
    (New-Object System.Text.UTF8Encoding($false)))
[System.IO.File]::WriteAllText((Join-Path $sandboxRoot 'refuse-stub.ps1'),
    "Write-CliError -Message 'the stub refused on purpose' -Hint 'none'`nexit 2`n",
    (New-Object System.Text.UTF8Encoding($false)))

# A non-interactive caller (the bridge) is told by a re-raise, so the sentence it
# gets has to be the stated one, with the exit code still 2.
$quietProbe = @'
$env:TOOLKIT_QUIET_STARTUP = '1'
foreach ($stub in @('throw', 'refuse')) {
    $global:LASTEXITCODE = $null
    $msg = 'NONE'
    try {
        & (Get-Module utilities) { param($p) Invoke-ToolkitScript -Path $p -Name 'zzProbe' -Prefix 'zz' } (Join-Path $PSScriptRoot "$stub-stub.ps1") *>&1 | Out-Null
    }
    catch { $msg = $_.Exception.Message }
    "QUIET-$stub CODE=[$LASTEXITCODE] MSG=[$msg]"
}
'@
[System.IO.File]::WriteAllText((Join-Path $sandboxRoot 'quiet-probe.ps1'), $quietProbe,
    (New-Object System.Text.UTF8Encoding($false)))

$refusalOut = Invoke-InChild @'
$probe = Join-Path $PSScriptRoot 'refusal-probe.ps1'
"REFUSAL-DIRECT-BEGIN"
& $probe
"REFUSAL-DIRECT-END"
"REFUSAL-MODULE-BEGIN"
& (Get-Module utilities) ([scriptblock]::Create("& '$probe'"))
"REFUSAL-MODULE-END"
'@
$refusalDirect = (Get-Marked $refusalOut 'REFUSAL-DIRECT').Trim()
$refusalModule = (Get-Marked $refusalOut 'REFUSAL-MODULE').Trim()
foreach ($shape in @(@('direct', $refusalDirect), @('through the module', $refusalModule))) {
    foreach ($id in @('WRAP', 'SCRIPT', 'LANE', 'THROW')) {
        $line = @($shape[1] -split "`n" | Where-Object { $_ -match "^$id " })
        Assert-True "a stated refusal ($id) leaves exit 2 and one block, $($shape[0])" `
            ($line.Count -eq 1 -and $line[0] -match 'CODE=\[2\] BLOCKS=1 GENERIC=False') "$($shape[0]): $($shape[1])`n$refusalOut"
    }
}

$quietOut = Invoke-InChild @'
"QUIET-DIRECT-BEGIN"
& (Join-Path $PSScriptRoot 'quiet-probe.ps1')
"QUIET-DIRECT-END"
"QUIET-MODULE-BEGIN"
& (Get-Module utilities) ([scriptblock]::Create("& '$(Join-Path $PSScriptRoot 'quiet-probe.ps1')'"))
"QUIET-MODULE-END"
'@
foreach ($shape in @(@('direct', 'QUIET-DIRECT'), @('through the module', 'QUIET-MODULE'))) {
    $text = Get-Marked $quietOut $shape[1]
    $throwLine = @($text -split "`n" | Where-Object { $_ -match '^QUIET-throw ' })
    $refuseLine = @($text -split "`n" | Where-Object { $_ -match '^QUIET-refuse ' })
    Assert-True "a script that throws re-raises its own sentence, exit 2, non-interactive, $($shape[0])" `
        ($throwLine.Count -eq 1 -and $throwLine[0] -match 'CODE=\[2\] MSG=\[the stub threw on purpose\]') "$text`n$quietOut"
    Assert-True "a stated refusal re-raises the stated sentence, not 'exit code 2', non-interactive, $($shape[0])" `
        ($refuseLine.Count -eq 1 -and $refuseLine[0] -match 'CODE=\[2\] MSG=\[the stub refused on purpose\]' -and $refuseLine[0] -notmatch 'exit code') "$text`n$quietOut"
}

Write-Host ""
# -- 5. The list and the inventory agree, both ways (settings by workflow, D-W1) --
# Every inventory key has a question; every entry names a key the inventory has;
# the JSON the agent reads carries both, with the same keys.
Write-Host ""
Write-Host "  The questions and the inventory, both ways" -ForegroundColor Magenta

$parityOut = Invoke-InChild @'
$json = Get-P20SurfaceInventory | ConvertFrom-Json
$keys = @($json.surfaces | ForEach-Object { $_.key })
$noQuestion = @($json.surfaces | Where-Object { -not $_.question } | ForEach-Object { $_.key })
$stale = @()
foreach ($e in $json.entries) { foreach ($k in @($e.surfaces)) { if ($keys -notcontains $k) { $stale += "$($e.id):$k" } } }
$doors = @($json.entries | Where-Object { $_.door -notin @('change','walk','sentence') } | ForEach-Object { $_.id })
$noAnchor = @($json.entries | Where-Object { $_.door -eq 'change' -and -not $_.anchor } | ForEach-Object { $_.id })
"KEYS=$($keys.Count) ENTRIES=$(@($json.entries).Count) NOQUESTION=$($noQuestion -join ',') STALE=$($stale -join ',') BADDOOR=$($doors -join ',') NOANCHOR=$($noAnchor -join ',') FIRST=$($keys[0]) ACTIVE=$($json.activeSpace)"
'@
$parityLine = ($parityOut -split "`n" | Where-Object { $_ -match '^KEYS=' } | Select-Object -Last 1)
Assert-True 'the inventory JSON answers with keys and entries' ($parityLine -match 'KEYS=[12][0-9] ENTRIES=[12][0-9]') $parityOut
Assert-True 'every inventory key has a question (a surface with no entry is the drift this guards)' ($parityLine -match 'NOQUESTION= ') $parityLine
Assert-True 'every entry names a key the inventory has (an entry with no surface is stale)' ($parityLine -match 'STALE= ') $parityLine
Assert-True 'every door is one of change / walk / sentence' ($parityLine -match 'BADDOOR= ') $parityLine
Assert-True 'every change door has an anchor (a walk may be a journey with no key, like Teams delivery)' ($parityLine -match 'NOANCHOR= ') $parityLine
Assert-True 'the hub is the first row (D-W7)' ($parityLine -match 'FIRST=promptsRoot') $parityLine
Assert-True 'Env prints the question before the row (D-W10)' ($envOut -match 'Where do my cards live[^\n]*\n\s*Your hub') $envOut

# -- 6. How do you want to work in this Space? --------------------------------
# The rule over the table the agent's suite reads too, then the gate through the
# module: Team Agile's switch on everywhere, and the row and the resolved flag
# follow the Space you are in -- the Space's answer, not the person's.
Write-Host ""
Write-Host "  How do you want to work in this Space?" -ForegroundColor Magenta

. (Join-Path $pkgRoot 'Scripts/Resolve-HowIWork.ps1')
$howTable = Get-Content -LiteralPath (Join-Path $testDir 'fixtures/how-i-work/table.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$howWrong = @()
foreach ($row in @($howTable.rows)) {
    $got = Resolve-P20HowIWork -OrgUrl ([string]$row.org) -Stored ([string]$row.stored)
    if ($got.answer -ne $row.answer -or $got.source -ne $row.source -or $got.tracker -ne $row.tracker -or [bool]$got.locked -ne [bool]$row.locked) {
        $howWrong += "$($row.org)|$($row.stored) -> $($got.answer)/$($got.source)/$($got.tracker)/$($got.locked)"
    }
}
Assert-True "every row of the shared table ($(@($howTable.rows).Count))" ($howWrong.Count -eq 0 -and @($howTable.rows).Count -ge 10) ($howWrong -join '; ')
$gateWrong = @()
foreach ($row in @($howTable.gate)) {
    $f = @{}
    if ($null -ne $row.switch) { $f['solitaireAgile'] = [bool]$row.switch }
    $out = Invoke-P20HowIWorkGate -Features $f -Answer ([string]$row.answer)
    $on = $null
    if ($out.ContainsKey('solitaireAgile')) { $on = $out['solitaireAgile'] }
    if ("$on" -ne "$($row.on)") { $gateWrong += "switch=$($row.switch) answer=$($row.answer) -> $on" }
}
Assert-True 'every gate row of the shared table' ($gateWrong.Count -eq 0) ($gateWrong -join '; ')

# The suggestion's switch (spaces[].features.suggestions): its inventory row's
# three states, read off the active Space and Team Agile's resolved switch.
. (Join-Path $pkgRoot 'Scripts/Get-OptionalSurfaces.ps1')
$sugCases = @(
    @{ Name = 'Team Agile on, nothing set'; Features = @{ solitaireAgile = $true }; Space = [pscustomobject]@{ slug = 'gh' }; State = 'not configured'; Line = 'spaces.gh.features.suggestions=false -Hub' },
    @{ Name = 'Team Agile on, set true'; Features = @{ solitaireAgile = $true }; Space = [pscustomobject]@{ slug = 'gh'; features = [pscustomobject]@{ suggestions = $true } }; State = 'on'; Line = 'spaces.gh.features.suggestions=false -Hub' },
    @{ Name = 'Team Agile on, set false'; Features = @{ solitaireAgile = $true }; Space = [pscustomobject]@{ slug = 'gh'; features = [pscustomobject]@{ suggestions = $false } }; State = 'off'; Line = 'spaces.gh.features.suggestions=true -Hub' },
    @{ Name = 'Team Agile off'; Features = @{ solitaireAgile = $false }; Space = [pscustomobject]@{ slug = 'gh'; features = [pscustomobject]@{ suggestions = $true } }; State = 'off'; Line = 'spaces.gh.features.suggestions=true -Hub' }
)
foreach ($case in $sugCases) {
    $rowsNow = @(Get-P20OptionalSurfaces -Config @{ ActiveSpace = 'gh'; Spaces = @($case.Space) } -Features $case.Features -Prefix 'tk' -PackageRoot $pkgRoot)
    $sugRow = @($rowsNow | Where-Object { $_.key -eq 'suggestions' })[0]
    Assert-True "the Suggestions row, $($case.Name): $($case.State), and the line that changes it" ($sugRow -and $sugRow.state -ceq $case.State -and ([string]$sugRow.config).EndsWith($case.Line)) "$($sugRow.state) | $($sugRow.config) | $($sugRow.note)"
}

# The Web UI and agent row reads the port through the launchers' own resolver, over scratch
# config files: a value that is not a port is `off` with Agent's sentence, unset and 0 are
# `not configured` (0 reads as unset, so the shipped default would stand where the scratch
# default has none), and nothing throws.
$webPortRoot = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-env-webport-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $webPortRoot -Force | Out-Null
try {
    Copy-Item (Join-Path $pkgRoot 'Config') $webPortRoot -Recurse -Force
    foreach ($row in @(
            @{ D = $null; L = $null; State = 'not configured'; Note = 'start it with' },
            @{ D = '0'; L = $null; State = 'not configured'; Note = 'start it with' },
            @{ D = '4100'; L = $null; State = 'on'; Note = 'start it with' },
            @{ D = '4100'; L = '0'; State = 'on'; Note = 'start it with' },
            @{ D = '4100'; L = '65535'; State = 'on'; Note = 'start it with' },
            @{ D = '4100'; L = '65536'; State = 'off'; Note = 'web.agentPort is 65536, which is not a port.' },
            @{ D = '4100'; L = '-5'; State = 'off'; Note = 'web.agentPort is -5, which is not a port.' },
            @{ D = '4100'; L = '"abc"'; State = 'off'; Note = 'web.agentPort is abc, which is not a port.' },
            @{ D = '4100'; L = '4100.5'; State = 'off'; Note = 'web.agentPort is 4100.5, which is not a port.' },
            @{ D = '4100'; L = 'true'; State = 'off'; Note = 'web.agentPort is True, which is not a port.' })) {
        $defaultText = '{ "commandPrefix": "tk" }'
        if ($null -ne $row.D) { $defaultText = "{ `"commandPrefix`": `"tk`", `"web`": { `"agentPort`": $($row.D) } }" }
        [System.IO.File]::WriteAllText((Join-Path $webPortRoot 'config.default.json'), $defaultText, (New-Object System.Text.UTF8Encoding($false)))
        $localPath = Join-Path $webPortRoot 'config.local.json'
        Remove-Item $localPath -ErrorAction SilentlyContinue
        if ($null -ne $row.L) { [System.IO.File]::WriteAllText($localPath, "{ `"web`": { `"agentPort`": $($row.L) } }", (New-Object System.Text.UTF8Encoding($false))) }
        $webRow = $null
        $threw = ''
        try { $webRow = @(Get-P20OptionalSurfaces -Config @{ ActiveSpace = 'gh'; Spaces = @() } -Features @{} -Prefix 'tk' -PackageRoot $webPortRoot | Where-Object { $_.key -eq 'web' })[0] }
        catch { $threw = $_.Exception.Message }
        Assert-True "the Web UI row for a default of '$($row.D)' and a local port of '$($row.L)': $($row.State), and the inventory does not throw" ($threw -eq '' -and $webRow -and $webRow.state -ceq $row.State -and ([string]$webRow.note).StartsWith($row.Note)) "$threw | $($webRow.state) | $($webRow.note)"
    }
}
catch { Assert-True 'the Web UI port rows ran to the end' $false $_.Exception.Message }
finally { Remove-Item $webPortRoot -Recurse -Force -ErrorAction SilentlyContinue }

# The team size (spaces[].features.teamSize): a NUMBER the Space states. It rides
# Team Agile as the suggestion's row does: off, saying so, where Team Agile is off
# (the switch, or the Space's howIWork, resolved before the row is read); where it
# is on, on with the number or not configured (the room is then nine), and a value
# that is not a size reads unset and the note says so. Read off the active Space.
$teamCases = @(
    @{ Name = 'Team Agile off, nothing set'; TeamAgile = $false; Space = [pscustomobject]@{ slug = 'gh' }; State = 'off'; Note = 'rides Team Agile, which is off in gh' },
    @{ Name = 'Team Agile off, set 3'; TeamAgile = $false; Space = [pscustomobject]@{ slug = 'gh'; features = [pscustomobject]@{ teamSize = 3 } }; State = 'off'; Note = 'rides Team Agile, which is off in gh' },
    @{ Name = 'nothing set'; Space = [pscustomobject]@{ slug = 'gh' }; State = 'not configured'; Note = '9 in the room by default' },
    @{ Name = 'set 3'; Space = [pscustomobject]@{ slug = 'gh'; features = [pscustomobject]@{ teamSize = 3 } }; State = 'on'; Note = '3 in the room -- the chair and 2 members' },
    @{ Name = 'set 6'; Space = [pscustomobject]@{ slug = 'gh'; features = [pscustomobject]@{ teamSize = 6 } }; State = 'on'; Note = '6 in the room -- the chair and 5 members' },
    @{ Name = 'a stored 4'; Space = [pscustomobject]@{ slug = 'gh'; features = [pscustomobject]@{ teamSize = 4 } }; State = 'not configured'; Note = "'4' is not a team size (3, 6, 9), so the room is 9" }
)
foreach ($case in $teamCases) {
    $teamAgile = $true
    if ($case.ContainsKey('TeamAgile')) { $teamAgile = [bool]$case.TeamAgile }
    $rowsNow = @(Get-P20OptionalSurfaces -Config @{ ActiveSpace = 'gh'; Spaces = @($case.Space) } -Features @{ solitaireAgile = $teamAgile } -Prefix 'tk' -PackageRoot $pkgRoot)
    $teamRow = @($rowsNow | Where-Object { $_.key -eq 'teamSize' })[0]
    Assert-True "the Team size row, $($case.Name): $($case.State), its note, and the line that changes it" ($teamRow -and $teamRow.state -ceq $case.State -and ([string]$teamRow.note).StartsWith($case.Note) -and ([string]$teamRow.config).EndsWith('spaces.gh.features.teamSize=<3|6|9> -Hub')) "$($teamRow.state) | $($teamRow.config) | $($teamRow.note)"
}
Assert-True 'the Team size row asks its question, naming the Space' (@(Get-P20OptionalSurfaces -Config @{ ActiveSpace = 'gh'; Spaces = @([pscustomobject]@{ slug = 'gh'; name = 'GH' }) } -Features @{} -Prefix 'tk' -PackageRoot $pkgRoot | Where-Object { $_.key -eq 'teamSize' -and ([string]$_.question).StartsWith('How many are in my standup in ') }).Count -eq 1)

$howCases = @(
    @{ Space = 'envgh';    On = 'True';  Row = 'Team Agile module\s+on \(chosen: with agents in envgh\)'; Line = 'spaces\.envgh\.howIWork=alone -Hub' },
    @{ Space = 'envfresh'; On = 'False'; Row = 'Team Agile module\s+not configured \(nobody has answered for envfresh'; Line = 'spaces\.envfresh\.howIWork=agents -Hub' },
    @{ Space = 'envado';   On = 'False'; Row = 'Team Agile module\s+off \(derived: on a team in Azure'; Line = 'Connect envado -Address' },
    @{ Space = 'envtest';  On = 'False'; Row = 'Team Agile module\s+off \(derived: alone'; Line = 'Connect envtest -Address' }
)
foreach ($case in $howCases) {
    $howOut = Invoke-InChild @"
`$env:P20_ACTIVE_SPACE = '$($case.Space)'
`$env:P20_FEATURES = '{ "solitaireAgile": true, "growth": true }'
Import-Module "`$env:PSModulePath/utilities.psm1" -Force -DisableNameChecking
`$f = Get-P20Features
"FLAG=`$(`$f['solitaireAgile']) GROWTH=`$(`$f['growth']) VERB=`$([bool](Get-Command tkStandup -ErrorAction SilentlyContinue))"
tkMenu -All
"@
    Assert-True "$($case.Space): the resolved switch reads $($case.On), and no other flag moves" ($howOut -match "FLAG=$($case.On) GROWTH=True") $howOut
    Assert-True "$($case.Space): Standup is a verb only where Team Agile is on here" ($howOut -match "VERB=$($case.On)") $howOut
    Assert-True "$($case.Space): the inventory row says on, off or not configured and why" ($howOut -match $case.Row) $howOut
    Assert-True "$($case.Space): and its line is the one that changes it" ($howOut -match $case.Line) $howOut
}
# Switching Space re-evaluates it in a shell too: SwitchSpace re-imports the
# module, so Team Agile's verbs come with a Space that works with agents and go
# with one that does not. The sandbox's own config is switched and switched back.
$switchOut = Invoke-InChild @"
`$env:P20_FEATURES = '{ "solitaireAgile": true }'
Import-Module "`$env:PSModulePath/utilities.psm1" -Force -DisableNameChecking
"BEFORE=`$([bool](Get-Command tkStandup -ErrorAction SilentlyContinue))"
tkSwitchSpace envgh | Out-Null
"GH=`$([bool](Get-Command tkStandup -ErrorAction SilentlyContinue))"
tkSwitchSpace envtest | Out-Null
"AFTER=`$([bool](Get-Command tkStandup -ErrorAction SilentlyContinue))"
"@
Assert-True 'SwitchSpace re-evaluates: no Standup in envtest, Standup in envgh, none again back in envtest' `
    ($switchOut -match 'BEFORE=False' -and $switchOut -match 'GH=True' -and $switchOut -match 'AFTER=False') $switchOut

$questionOut = Invoke-InChild @'
$env:P20_ACTIVE_SPACE = 'envgh'
Import-Module "$env:PSModulePath/utilities.psm1" -Force -DisableNameChecking
tkMenu -All
'@
Assert-True 'the question names the Space you are in ({space})' ($questionOut -match 'How do you want to work in Env GitHub\?') $questionOut

# The refusal contract: exit 0 is success and nothing else is. Env reports and refuses nothing, so
# typed from a folder that is not a git repository -- where its git probe answers 128 -- it still
# leaves $LASTEXITCODE at 0, as it does inside one -- and so does the import, which runs Env -Startup (#248).
$exitOut = Invoke-InChild @"
Set-Location -LiteralPath '$($sandboxRoot -replace "'", "''")'
Import-Module "`$env:PSModulePath/utilities.psm1" -Force -DisableNameChecking
"IMPORT-EXIT=`$LASTEXITCODE"
tkEnv | Out-Null
"ENV-EXIT=`$LASTEXITCODE"
"@
Assert-True 'importing the module outside a git repository (Env -Startup) leaves $LASTEXITCODE at 0' ($exitOut -match '(?m)^IMPORT-EXIT=0\s*$') (($exitOut -split "`r?`n" | Select-String 'IMPORT-EXIT') -join ' ')
Assert-True 'Env typed outside a git repository leaves $LASTEXITCODE at 0' ($exitOut -match '(?m)^ENV-EXIT=0\s*$') (($exitOut -split "`r?`n" | Select-String 'ENV-EXIT') -join ' ')

# -- 6b. What the Azure DevOps probe was told: the shared table ----------------
# The tracker row's rule -- reachable, a refused sign-in with its code, or
# unreachable -- over the table Tests/test_ado_refusal.py reads for the agent's
# /env, so the terminal and the web UI name one refusal with one sentence. A 401
# is a status, never any 401 in the words; a success is never scanned.
Write-Host ""
Write-Host "  The Azure DevOps probe's answer (the shared table)" -ForegroundColor Magenta
. (Join-Path $pkgRoot 'Scripts/Get-AdoToken.ps1')
$refusalTable = Get-Content -LiteralPath (Join-Path $testDir 'fixtures/ado-refusal/table.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$refusalRan = 0
foreach ($row in @($refusalTable.rows)) {
    if ($row.PSObject.Properties['cli'] -and $row.cli) {
        Write-Host "  SKIP  the probe table, $($row.case): $($row.cli)" -ForegroundColor DarkGray
        continue
    }
    $refusalRan++
    $lines = @(@(([string]$row.stdout) -split "`r?`n") + @(([string]$row.stderr) -split "`r?`n") | Where-Object { $_ -ne '' })
    $outLines = @(([string]$row.stdout) -split "`r?`n" | Where-Object { $_ -ne '' })
    $verdict = Get-P20AdoProbeVerdict -ExitCode ([int]$row.exit) -Out $outLines -Lines $lines
    $wantCode = if ($null -eq $row.code) { '' } else { [string]$row.code }
    Assert-True "the probe table, $($row.case): reads $($row.read)$(if ($wantCode) { " ($wantCode)" })" `
        ($verdict.Read -ceq $row.read -and "$($verdict.Code)" -ceq $wantCode) "got $($verdict.Read) [$($verdict.Code)]"
    $detail = Format-P20AdoProbeDetail -OrgUrl ([string]$refusalTable.org) -Verdict $verdict -Slug ([string]$refusalTable.slug)
    Assert-True "the probe table, $($row.case): the row's sentence" ($detail -ceq $row.detail) "got [$detail]"
    if ($row.read -eq 'refused') {
        # The Tier line Env prints for this refusal: the agent's /env tierLabel is held to the same words.
        $tierLine = Format-P20TierTwoLabel -Why (Format-P20AdoRefusedTierWhy -Slug ([string]$refusalTable.slug) -Code ([string]$verdict.Code))
        Assert-True "the probe table, $($row.case): the tier label" ($tierLine -ceq $row.tierLabel) "got [$tierLine]"
    }
}
Assert-True 'the probe table ran its rows (all but the agent-only ones)' ($refusalRan -ge 10) "ran $refusalRan"

# -- 7. No network on import; the tier on first need ---------------------------
# Importing the module asks no tracker anything: a tool that loads it for one
# function must open no connection. The tracker's tools here are REAL commands
# on the PATH -- stand-ins that append their arguments to a log -- not the
# function the other sections define, because the claim is about what a child
# shell would actually run. The stand-in gh is signed in and knows its user but
# cannot see the owner, so the probe makes all three of its reads and lands on
# Tier 2: a verb that needs the tracker then refuses without a fourth call.
Write-Host ""
Write-Host "  No network on import; the tier on first need" -ForegroundColor Magenta

. (Join-Path $testDir 'Get-TestHost.ps1')
$liveHub = Join-Path $sandboxRoot 'live-hub'
$standIns = Join-Path $sandboxRoot 'stand-ins'
$noGhDir = Join-Path $sandboxRoot 'no-gh'
$callLog = Join-Path $sandboxRoot 'tracker-calls.log'
foreach ($dir in @($liveHub, $standIns, $noGhDir, (Join-Path $liveHub 'livegh'), (Join-Path $liveHub 'liveado'))) {
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
}
$liveJson = @'
{
  "hub": 1,
  "orgs": [
    { "slug": "livegh", "name": "Live GitHub", "status": "active", "promptsFolder": "livegh", "org": "https://github.com/acme/widgets" },
    { "slug": "liveado", "name": "Live Azure", "status": "active", "promptsFolder": "liveado", "org": "https://dev.azure.com/acme" }
  ]
}
'@
$utf8 = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText((Join-Path $liveHub 'hub.json'), $liveJson, $utf8)

$onWindows = ($IsWindows -or $PSVersionTable.PSEdition -eq 'Desktop')
function New-StandIn {
    <# A gh or az that logs `<tool> <args>`; gh answers as signed in, knowing its user and not the owner. #>
    param([string]$Dir, [string]$Tool)
    if ($onWindows) {
        $body = "@echo off`r`necho $Tool %*>>`"$callLog`"`r`n"
        if ($Tool -eq 'gh') {
            $body += "if `"%1 %2`"==`"auth status`" exit /b 0`r`nif `"%1 %2`"==`"api user`" (echo octo& exit /b 0)`r`n"
        }
        $body += "exit /b 1`r`n"
        [System.IO.File]::WriteAllText((Join-Path $Dir "$Tool.cmd"), $body, $utf8)
        return
    }
    $body = "#!/bin/sh`nprintf '%s\n' `"$Tool `$*`" >> '$callLog'`n"
    if ($Tool -eq 'gh') {
        $body += "case `"`$1 `$2`" in`n  'auth status') exit 0 ;;`n  'api user') echo octo; exit 0 ;;`nesac`n"
    }
    $body += "exit 1`n"
    $path = Join-Path $Dir $Tool
    [System.IO.File]::WriteAllText($path, $body, $utf8)
    & chmod +x $path
}
New-StandIn -Dir $standIns -Tool 'gh'
New-StandIn -Dir $standIns -Tool 'az'
New-StandIn -Dir $noGhDir -Tool 'az'
# The no-gh PATH still needs git, or the import reads Tier 3 for another reason.
$realGit = [string](Get-Command git -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
if ($onWindows) {
    [System.IO.File]::WriteAllText((Join-Path $noGhDir 'git.cmd'), "@`"$realGit`" %*`r`n", $utf8)
}
elseif ($realGit) {
    New-Item -ItemType SymbolicLink -Path (Join-Path $noGhDir 'git') -Target $realGit | Out-Null
}

function Invoke-LiveChild {
    <# A fresh child, in this host, with the stand-ins first on the PATH and one Space active. #>
    param([string]$Space, [string]$Snippet, [switch]$Quiet, [switch]$NoGh)
    $pathSep = [System.IO.Path]::PathSeparator
    $path = if ($NoGh) { $noGhDir } else { "$standIns$pathSep$env:PATH" }
    $quietLine = if ($Quiet) { "`$env:TOOLKIT_QUIET_STARTUP = '1'" } else { 'Remove-Item Env:\TOOLKIT_QUIET_STARTUP -ErrorAction SilentlyContinue' }
    $pkgQ = $pkgDir -replace "'", "''"
    $hubQ = $liveHub -replace "'", "''"
    $logQ = $logDir -replace "'", "''"
    $pathQ = $path -replace "'", "''"
    $callQ = $callLog -replace "'", "''"
    $body = @"
`$env:PSModulePath = '$pkgQ'
`$env:PROMPTS_ROOT = '$hubQ'
`$env:P20_ACTIVE_SPACE = '$Space'
`$env:P20_USAGE_LOG_DIR = '$logQ'
`$env:PATH = '$pathQ'
$quietLine
Get-ChildItem Env: | Where-Object { `$_.Name -like 'TEAMS_WEBHOOK_*' } |
    ForEach-Object { Remove-Item "Env:\`$(`$_.Name)" -ErrorAction SilentlyContinue }
`$callLog = '$callQ'
function Get-CallCount { if (Test-Path -LiteralPath `$callLog) { @(Get-Content -LiteralPath `$callLog -Encoding UTF8 | Where-Object { `$_ }).Count } else { 0 } }
Import-Module '$pkgQ/utilities.psm1' -Force -DisableNameChecking
"AFTER-IMPORT=`$(Get-CallCount)"
$Snippet
"@
    $runner = Join-Path $sandboxRoot ("live-" + [guid]::NewGuid().ToString('N').Substring(0, 8) + ".ps1")
    [System.IO.File]::WriteAllText($runner, $body, $utf8)
    if (Test-Path -LiteralPath $callLog) { Remove-Item -LiteralPath $callLog -Force }
    $out = Invoke-P20TestHost -File $runner -NonInteractive
    $calls = @()
    if (Test-Path -LiteralPath $callLog) {
        $calls = @([System.IO.File]::ReadAllText($callLog) -split "`r?`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    }
    return [pscustomobject]@{ Out = (($out | ForEach-Object { $_.ToString() }) -join "`n"); Calls = $calls }
}

# The banner is under test, so this section shows it: quietStart off for the run.
$liveLocalKept = [System.IO.File]::ReadAllText($localFile)
$liveLocal = $liveLocalKept | ConvertFrom-Json
$liveLocal.quietStart = $false
[System.IO.File]::WriteAllText($localFile, ($liveLocal | ConvertTo-Json -Depth 6), $utf8)
try {
    $ghImport = Invoke-LiveChild -Space 'livegh' -Snippet '"IMPORTED"'
    Assert-True 'importing on an active GitHub Space calls neither gh nor az' `
        ($ghImport.Out -match 'IMPORTED' -and $ghImport.Calls.Count -eq 0) "calls: $($ghImport.Calls -join ' | ')`n$($ghImport.Out)"
    Assert-True 'and with gh installed, the import line says nothing' `
        ($ghImport.Out -notmatch '\[\*\]|\[!\]') $ghImport.Out

    $adoImport = Invoke-LiveChild -Space 'liveado' -Snippet '"IMPORTED"'
    Assert-True 'importing on an active Azure DevOps Space calls neither az nor gh' `
        ($adoImport.Out -match 'IMPORTED' -and $adoImport.Calls.Count -eq 0) "calls: $($adoImport.Calls -join ' | ')`n$($adoImport.Out)"

    $noGh = Invoke-LiveChild -Space 'livegh' -NoGh -Snippet '"IMPORTED"'
    Assert-True 'with no gh on the PATH, the import line says so, from the PATH alone' `
        ($noGh.Out -match "\[\*\] 'livegh' is active but gh is not installed -- GitHub commands unavailable") $noGh.Out
    Assert-True 'and it still calls nothing' ($noGh.Calls.Count -eq 0) "calls: $($noGh.Calls -join ' | ')"

    $firstNeed = Invoke-LiveChild -Space 'livegh' -Snippet @'
tkMyWork *>&1 | Out-String
"AFTER-FIRST=$(Get-CallCount) TIER=$($global:P20Env.Tier)"
tkMyWork *>&1 | Out-String
"AFTER-SECOND=$(Get-CallCount)"
'@
    Assert-True 'nothing is probed until a verb needs the tier' ($firstNeed.Out -match '(?m)^AFTER-IMPORT=0\s*$') $firstNeed.Out
    Assert-True 'the first verb that needs it probes gh -- three calls -- and finds Tier 2' `
        ($firstNeed.Out -match '(?m)^AFTER-FIRST=3 TIER=2\s*$') $firstNeed.Out
    Assert-True 'those three are auth status, the user and the owner, in order' `
        (($firstNeed.Calls -join ' | ') -eq 'gh auth status | gh api user -q .login | gh api users/acme -q .login') ($firstNeed.Calls -join ' | ')
    Assert-True 'the second verb reads the cached tier and calls nothing' ($firstNeed.Out -match '(?m)^AFTER-SECOND=3\s*$') $firstNeed.Out
    Assert-True 'the verb refuses with the tier it found, and the cause' `
        ($firstNeed.Out -match 'tkMyWork needs GitHub \(Tier 1\); currently Tier 2' -and $firstNeed.Out -match 'GitHub did not answer') $firstNeed.Out
    Assert-True 'the probe on first need prints no banner of its own: the refusal says why, once' `
        ($firstNeed.Out -notmatch '\[\*\]') $firstNeed.Out

    $bridge = Invoke-LiveChild -Space 'livegh' -Quiet -Snippet @'
try { tkMyWork | Out-Null; "THREW=no" } catch { "THREW=$($_.Exception.Message)" }
"AFTER-FIRST=$(Get-CallCount)"
'@
    Assert-True 'a bridge child (TOOLKIT_QUIET_STARTUP) imports with no call either' ($bridge.Out -match '(?m)^AFTER-IMPORT=0\s*$') $bridge.Out
    Assert-True 'and its first verb gets the right tier: the stated refusal, re-raised, after the same three calls' `
        ($bridge.Out -match 'THREW=tkMyWork needs GitHub \(Tier 1\); currently Tier 2' -and $bridge.Out -match '(?m)^AFTER-FIRST=3\s*$') $bridge.Out

    $adoNeed = Invoke-LiveChild -Space 'liveado' -Snippet @'
tkMyWork *>&1 | Out-String
"AFTER-FIRST=$(Get-CallCount) TIER=$($global:P20Env.Tier)"
'@
    Assert-True 'on Azure DevOps the first verb asks az once, and nothing of gh' `
        ($adoNeed.Out -match '(?m)^AFTER-IMPORT=0\s*$' -and $adoNeed.Out -match '(?m)^AFTER-FIRST=1 TIER=2\s*$' -and ($adoNeed.Calls -join ' | ') -eq 'az account show --output json') `
        "calls: $($adoNeed.Calls -join ' | ')`n$($adoNeed.Out)"

    # The tracker row when Azure DevOps refuses the sign-in: az is signed in, and
    # its devops probe is refused in words. The row names the refusal and the next
    # step rather than "unreachable"; a failure that quotes no refusal still reads
    # unreachable. az is a function here, defined after the import, so it answers
    # before the stand-in on the PATH.
    foreach ($row in @(
            @{ Why = 'TF400813'; Said = 'ERROR: TF400813: The user is not authorized to access this resource.'; Code = 'TF400813' },
            @{ Why = 'AADSTS50020'; Said = 'ERROR: AADSTS50020: User account from identity provider does not exist in tenant.'; Code = 'AADSTS50020' },
            @{ Why = 'a failure that quotes no refusal'; Said = 'ERROR: Failed to establish a new connection.'; Code = $null })) {
        $snippet = @'
function global:az {
    $a = @($args | ForEach-Object { "$_" })
    if ($a[0] -eq 'account' -and $a[1] -eq 'show') { $global:LASTEXITCODE = 0; return '{"user":{"name":"someone@example.com"}}' }
    $global:LASTEXITCODE = 1
    Write-Error '__SAID__'
}
tkEnv *>&1 | Out-String -Width 4096
'@
        $refusedEnv = Invoke-LiveChild -Space 'liveado' -Snippet ($snippet.Replace('__SAID__', $row.Said))
        # Windows PowerShell 5.1 wraps Out-String at the console's width, which breaks
        # the row and the tier line across lines. Ask for a wide width, and match each
        # line on the output read as one run of words, so a wrap cannot split a match.
        $flatEnv = $refusedEnv.Out -replace '\s+', ' '
        if ($row.Code) {
            Assert-True "Env, Azure DevOps refusing the sign-in ($($row.Why)): the tracker row names the code and the next step" `
                ($flatEnv -match ('\[X\]\s+ADO Add-on\s+refused the sign-in \(acme, ' + $row.Code + '\) -- sign in again \(az login --allow-no-subscriptions\), check spaces\.liveado\.tenant, or az devops login with a personal access token -- docs/modules/ado\.md, "Signing in with a personal Microsoft account"')) $refusedEnv.Out
            # The tier line is the shared table's label for this code, word for word -- the agent's /env tierLabel.
            $wantTier = [string](@($refusalTable.rows | Where-Object { $_.code -ceq $row.Code -and $_.PSObject.Properties['tierLabel'] })[0].tierLabel)
            Assert-True "Env, Azure DevOps refusing the sign-in ($($row.Why)): never 'unreachable', and the tier line says why" `
                ($wantTier -and $flatEnv -notmatch 'ADO Add-on\s+unreachable' -and $flatEnv -match ('Tier: ' + [regex]::Escape($wantTier))) $refusedEnv.Out
        }
        else {
            Assert-True "Env, Azure DevOps, $($row.Why): the row still reads unreachable" `
                ($flatEnv -match '\[X\]\s+ADO Add-on\s+unreachable \(acme\)' -and $flatEnv -notmatch 'refused the sign-in') $refusedEnv.Out
        }
    }
}
finally {
    [System.IO.File]::WriteAllText($localFile, $liveLocalKept, $utf8)
}


Write-Host "-- No row reached a tracker --" -ForegroundColor Cyan
$reached = @(Get-P20TrackerStubCalls $script:trackerStubs)
Assert-True 'no child of this suite called az or gh past its own stubs' ($reached.Count -eq 0) ($reached -join ' | ')

$total = $script:passed + $script:failed

}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally {
    Remove-P20TrackerStubs $script:trackerStubs
    if (Test-Path $sandboxRoot) { Remove-Item -Recurse -Force $sandboxRoot -ErrorAction SilentlyContinue }
}
Write-Host "  Results: $script:passed/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
if ($script:failed -gt 0) {
    Write-Host ""
    foreach ($e in $script:errors) { Write-Host "  $e" -ForegroundColor Red }
}
Write-Host ""

if (Get-Command Write-P20TestResult -ErrorAction SilentlyContinue) {
    Write-P20TestResult -Suite 'Environment' -Result $(if ($script:failed -eq 0) { 'pass' } else { 'fail' }) `
        -Passed $script:passed -Total $total
}

if ($script:failed -gt 0) { exit 1 }
exit 0
