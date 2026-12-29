<#
.SYNOPSIS
    Exit-code smoke tests for the toolkit CLI surface (docs/CLI.md, "Errors").
.DESCRIPTION
    Asserts the exit-code contract on representative commands:
      - A successful invocation exits 0.
      - A failing invocation exits non-zero (no command exits 0 after an error).

    Each command is run in an isolated child pwsh so we observe a real process
    exit code, not the in-proc $LASTEXITCODE.

    SAFETY: the success path only invokes commands that provably short-circuit on
    -Help (so no real, side-effecting logic runs). Today that is the daily and
    test categories. As -Help reaches every function, add the
    remaining categories to $safeHelpByCategory below — the assertion is free.

    Run:  pwsh -File toolkit/Tests/Test-ExitCodes.ps1
    Or:   {cliPrefix}TestToolkit -ExitCodes
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
# Package root is the parent of Tests/, from this file's own location:
# works wherever the package sits and needs no repo around it.
$pkgRoot  = Split-Path $scriptDir -Parent
$modPath = Join-Path ($pkgRoot) 'utilities.psm1'

# The command namespace under test, read from config rather than typed -- the
# same shape Test-Menu and Test-Autoload use. Typing it is how this suite came
# to run the LEGACY toolkit's MyPRs, TestToolkit and Log: names this package
# does not
# define, which resolved out of the LEGACY toolkit installed on the machine. The
# suite reported 15/15 by asserting the exit-code contract of a different
# product, and on a clean machine the success cases would have failed and the
# failure case passed vacuously, because command-not-found also exits non-zero.
#
. (Join-Path (Join-Path $pkgRoot 'Scripts') 'Resolve-CliPrefix.ps1')
. (Join-Path $PSScriptRoot 'Get-TestHost.ps1')
$cfgPrefix = Resolve-P20ConfigPrefix -PackageRoot $pkgRoot

# Every child gets a hub of its own: an empty folder under the system temp, named per run
# and removed in the finally at the foot of this file. A child that is not handed its own
# hub (the cases below that build one say so with PROMPTS_ROOT in -Environment) resolves
# the one this folder is, never whatever the runner or the machine's config names.
$script:scratchHub = Join-Path ([System.IO.Path]::GetTempPath()) "exitcode-scratchhub-$([guid]::NewGuid())"
New-Item -ItemType Directory -Path $script:scratchHub -Force | Out-Null
# The long form of the path, as the product resolves a hub, so a child's answer compares equal on a short temp path.
$script:scratchHub = [string](Get-Item -LiteralPath $script:scratchHub -Force).FullName
$script:scratchHubLine = "`$env:PROMPTS_ROOT = '$($script:scratchHub -replace "'", "''")'"

try {

# ── Test harness ──────────────────────────────────────────────────────────────

$script:passed = 0
$script:failed = 0
$script:errors = @()

function Assert-True {
    param([string]$TestName, [bool]$Condition)
    if ($Condition) {
        $script:passed++
        Write-Host "  PASS  $TestName" -ForegroundColor Green
    }
    else {
        $script:failed++
        $msg = "  FAIL  $TestName"
        $script:errors += $msg
        Write-Host $msg -ForegroundColor Red
    }
}

# What makes the child shell honest.
#
# Every assertion below is about THIS package's commands, and a command resolves
# from whatever is on $env:PSModulePath before it resolves from nothing. A
# toolkit installed on the machine -- this package's own autoload shim, or an
# unrelated one advertising the same names -- therefore answers first, and the
# suite passes without the checkout under test ever being asked.
#
# -NoProfile does NOT prevent that: module auto-loading reads PSModulePath, not
# the profile. Nor does setting the variable in the PARENT shell, because pwsh
# prepends the user and system module paths at startup, so a child inherits them
# back. It has to be set INSIDE the child, before the first command resolves --
# which is exactly what this line does. The package's own directory stays on the
# path so its shim is still reachable; nothing else is.
function Get-IsolationLine {
    $escaped = $pkgRoot -replace "'", "''"
    return "`$env:PSModulePath = '$escaped'"
}

# Run a snippet in an isolated child pwsh after importing the module; return the
# process exit code. -Strict sets ErrorActionPreference=Stop so non-terminating
# errors propagate to a non-zero exit (models the failure half of the contract).
function Invoke-ChildExitCode {
    param([string]$Snippet, [switch]$Strict)

    # Windows PowerShell 5.1 turns a native command's stderr line into a terminating
    # error record under 'Stop'. The child's stderr is text here and its code is
    # what is asserted, so the call runs under 'Continue'; the assignment is local to
    # this function and ends with it.
    $ErrorActionPreference = 'Continue'
    $pref = if ($Strict) { "`$ErrorActionPreference = 'Stop'" } else { '' }
    $body = @"
$pref
$($script:scratchHubLine)
$(Get-IsolationLine)
Import-Module '$modPath' -DisableNameChecking -Force *> `$null
$Snippet
"@
    $tmp = [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), "exitcode-$([guid]::NewGuid()).ps1")
    Set-Content -Path $tmp -Value $body -Encoding UTF8
    try {
        & pwsh -NoProfile -File $tmp *> $null
        $code = $LASTEXITCODE
        $null = Write-P20RuntimeCrash -ExitCode $code
        return $code
    }
    finally {
        Remove-Item $tmp -Force -ErrorAction SilentlyContinue
    }
}

# Same child, but the OUTPUT matters as well as the code -- the refusal contract
# is as much about what is NOT printed as about what the process exits with.
function Invoke-ChildRun {
    param([string]$Snippet, [hashtable]$Environment = @{}, [string]$Shell = 'pwsh')

    # 5.1 reads a native stderr line as a terminating error under 'Stop';
    # local to this function, see Invoke-ChildExitCode.
    $ErrorActionPreference = 'Continue'

    # The shipped Space answers, whatever the machine's config.local.json makes
    # active: the variable consts.json names under env.activeSpace replaces
    # activeSpace for this child only. A caller's own -Environment may override it.
    $spaceVar = (Get-Content (Join-Path $pkgRoot 'consts.json') -Raw | ConvertFrom-Json).env.activeSpace
    $envMap = @{ $spaceVar = 'azure-demo'; PROMPTS_ROOT = $script:scratchHub }
    foreach ($k in $Environment.Keys) { $envMap[$k] = $Environment[$k] }
    $envLines = ''
    foreach ($k in $envMap.Keys) { $envLines += "`$env:$k = '$(([string]$envMap[$k]) -replace "'", "''")'`n" }
    $body = @"
$envLines
$(Get-IsolationLine)
Import-Module '$modPath' -DisableNameChecking -Force *> `$null
$Snippet
"@
    $tmp = [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), "exitcode-$([guid]::NewGuid()).ps1")
    Set-Content -Path $tmp -Value $body -Encoding UTF8
    try {
        # -Shell names the child's executable: 'powershell' is Windows PowerShell 5.1.
        $out = (& $Shell -NoProfile -File $tmp 2>&1 | ForEach-Object { "$_" }) -join "`n"
        $code = $LASTEXITCODE
        $crash = Write-P20RuntimeCrash -ExitCode $code
        if ($crash) { $out = (@($out, $crash) | Where-Object { $_ }) -join "`n" }
        return [pscustomobject]@{ Output = $out; ExitCode = $code }
    }
    finally {
        Remove-Item $tmp -Force -ErrorAction SilentlyContinue
    }
}

# Two probe scripts, one per half of the contract: one that states its refusal
# and exits 2, and one that fails silently. They are driven through the real
# guard (Invoke-ToolkitScript, module-scoped, reached with & $module { ... })
# rather than through a verb, so the assertion is about the contract and not
# about whichever command happens to implement it today.
$script:probeDir = Join-Path ([System.IO.Path]::GetTempPath()) "exitcode-probe-$([guid]::NewGuid())"
New-Item -ItemType Directory -Path $script:probeDir -Force | Out-Null
$script:statedProbe = Join-Path $script:probeDir 'stated.ps1'
$script:silentProbe = Join-Path $script:probeDir 'silent.ps1'
Set-Content -Path $script:statedProbe -Encoding UTF8 -Value @'
Write-CliError -Message 'the card is not in current/.' -Hint 'zzArchive -List shows the candidates.'
exit 2
'@
Set-Content -Path $script:silentProbe -Encoding UTF8 -Value @'
exit 3
'@
# A third: a script that THROWS -- a terminating error under Stop, the shape of
# NewSpace's Move-Item on a Windows 8.3 short path. It leaves no exit code.
$script:throwsProbe = Join-Path $script:probeDir 'throws.ps1'
Set-Content -Path $script:throwsProbe -Encoding UTF8 -Value @'
$ErrorActionPreference = 'Stop'
throw 'An object at the specified path C:\Folder\ZZ~1 does not exist.'  # export:example
'@

function Invoke-Guard {
    param([string]$ProbePath, [hashtable]$Environment = @{})
    $snippet = @"
`$m = Get-Module | Where-Object { `$_.Path -eq '$modPath' } | Select-Object -First 1
& `$m { param(`$p) Invoke-ToolkitScript -Path `$p -Name 'zzProbe' -Prefix 'zz' } '$ProbePath'
Write-Host "LASTEXITCODE=`$LASTEXITCODE"
exit `$LASTEXITCODE
"@
    return Invoke-ChildRun $snippet -Environment $Environment
}

Write-Host ""
Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host "  Exit-Code Smoke Tests" -ForegroundColor Cyan
Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

# -- The child shell is isolated -----------------------------------------------
# The positive control for Get-IsolationLine. Without it every assertion below
# is worth nothing: the names would resolve from whichever toolkit the machine
# has installed, and a suite that tests the wrong product looks exactly like a
# suite that passes.

Write-Host "-- The child shell can load nothing but this package -" -ForegroundColor Cyan

$isolation = Invoke-ChildRun "Write-Host `"MODULEPATH=`$env:PSModulePath`"; Write-Host `"FOREIGN=`$((Get-Module -ListAvailable | Where-Object { `$_.Path -notlike '$pkgRoot*' }).Count)`""
Assert-True "the child's module path is this package and nothing else" `
    ($isolation.Output -match ("(?m)^MODULEPATH=" + [regex]::Escape($pkgRoot) + "\s*$")) $isolation.Output
Assert-True "no module outside the package is loadable in the child" `
    ($isolation.Output -match 'FOREIGN=0') $isolation.Output

# A child the suite starts resolves the scratch hub, not the checkout's configured promptsRoot.
# The probe prints a verdict and never the path it compared against.
$hubSnippet = "Write-Host ('HUBISSCRATCH=' + ([string]`$global:P20Config.PromptsRoot -eq '$($script:scratchHub -replace "'", "''")'))"
$hubProbe = Invoke-ChildRun $hubSnippet
Assert-True "a child resolves the suite's scratch hub, not the configured promptsRoot" ($hubProbe.Output -match '(?m)^HUBISSCRATCH=True\s*$') $hubProbe.Output
$hubPlain = Invoke-ChildRun $hubSnippet -Environment @{ TOOLKIT_QUIET_STARTUP = '1' }
Assert-True "...also when the case passes its own environment" ($hubPlain.Output -match '(?m)^HUBISSCRATCH=True\s*$') $hubPlain.Output

Write-Host ""

# ── Success: -Help exits 0 (one safe command per covered category) ────────────

Write-Host "── Success paths (-Help exits 0) ──────────────────────" -ForegroundColor Cyan

# Only commands that provably short-circuit on -Help — see SAFETY note above.
$safeHelpByCategory = [ordered]@{
    daily = "${cfgPrefix}MyPRs"
    test  = "${cfgPrefix}TestToolkit"
}

foreach ($entry in $safeHelpByCategory.GetEnumerator()) {
    $cmd = $entry.Value
    $code = Invoke-ChildExitCode "$cmd -Help"
    Assert-True "[$($entry.Key)] $cmd -Help exits 0 (got $code)" ($code -eq 0)
}

Write-Host ""

# ── Failure: a bad invocation exits non-zero ──────────────────────────────────

Write-Host "── Failure path (bad invocation exits non-zero) ───────" -ForegroundColor Cyan

$failCode = Invoke-ChildExitCode "${cfgPrefix}MyPRs -NoSuchParam_ZZ" -Strict
Assert-True "Unknown parameter exits non-zero (got $failCode)" ($failCode -ne 0)

Write-Host ""

# ── A stale native exit code is not this verb's failure ──────────────────────
# Import runs the environment probe, whose az call fails against the committed
# template org and leaves $LASTEXITCODE = 1 in the session. Every wrapper guard
# reads that variable after its script returns, so before the reset every
# first verb after Import-Module reported "exit code 1" for a failure it never
# had. Log -Days runs no native command,
# so with a stale code planted the only way it can exit non-zero is the guard.

Write-Host "── Stale `$LASTEXITCODE does not fail a native-free verb ─" -ForegroundColor Cyan

$staleCode = Invoke-ChildExitCode "`$global:LASTEXITCODE = 1; ${cfgPrefix}Log -Days 1" -Strict
Assert-True "${cfgPrefix}Log after a planted exit code 1 exits 0 (got $staleCode)" ($staleCode -eq 0)

Write-Host ""

# ── The refusal contract: exit 2 is "I already said why" ─────────────────────
# AGENTS.md, "The refusal contract". Before it, a script that refused with a good
# sentence got a second, generic block under it -- "Error: exit code 1" -- which
# said less than the line above and pointed at tkLog for details the user
# already had.

Write-Host "── A stated refusal (exit 2) prints ONE block ─────────" -ForegroundColor Cyan

$stated = Invoke-Guard $script:statedProbe
Assert-True "stated refusal keeps the script's own message" ($stated.Output -match 'Error: the card is not in current/\.')
Assert-True "stated refusal keeps the script's own hint" ($stated.Output -match 'zzArchive -List')
Assert-True "stated refusal adds no second 'exit code' block" ($stated.Output -notmatch 'exit code')
Assert-True "stated refusal prints exactly one Error: line" ((@([regex]::Matches($stated.Output, '(?m)^Error: ')).Count) -eq 1)
Assert-True "stated refusal leaves `$LASTEXITCODE = 2" ($stated.Output -match 'LASTEXITCODE=2')
Assert-True "stated refusal exits 2 (got $($stated.ExitCode))" ($stated.ExitCode -eq 2)

Write-Host ""

Write-Host "── A silent failure still gets the generic block ──────" -ForegroundColor Cyan

$silent = Invoke-Guard $script:silentProbe
Assert-True "a non-zero exit with nothing stated is explained" ($silent.Output -match 'Error: exit code 3')
Assert-True "the generic block still points at the log" ($silent.Output -match 'zzLog -Errors')
Assert-True "the silent failure exits non-zero (got $($silent.ExitCode))" ($silent.ExitCode -ne 0)
Assert-True "the silent failure keeps its own code (got $($silent.ExitCode))" ($silent.Output -match 'LASTEXITCODE=3')

Write-Host ""

Write-Host "── A script that throws is a failure, never exit 0 ────" -ForegroundColor Cyan

# The guard printed the error and left $LASTEXITCODE at the 0 it had reset
# it to, so NewSpace said "Error: ..." and reported success.
$threw = Invoke-Guard $script:throwsProbe
Assert-True "a throw is stated with its own message" ($threw.Output -match 'Error: An object at the specified path') $threw.Output
Assert-True "a throw prints exactly one Error: line" ((@([regex]::Matches($threw.Output, '(?m)^Error: ')).Count) -eq 1) $threw.Output
Assert-True "a throw leaves `$LASTEXITCODE = 2" ($threw.Output -match 'LASTEXITCODE=2') $threw.Output
Assert-True "a throw exits 2 (got $($threw.ExitCode))" ($threw.ExitCode -eq 2)
$threwBridged = Invoke-Guard $script:throwsProbe -Environment @{ TOOLKIT_QUIET_STARTUP = '1' }
Assert-True "a throw is re-raised for a non-interactive caller" ($threwBridged.ExitCode -ne 0)
Assert-True "the re-raise carries the throw's message" ($threwBridged.Output -match 'An object at the specified path')

Write-Host ""

# A non-interactive caller (the agent sets TOOLKIT_QUIET_STARTUP) cannot read
# $LASTEXITCODE across the process boundary -- bridge.ps1 exits on whether the
# FUNCTION threw. The guard re-raises a stated refusal for one of those, so
# POST /api/cmd/{name} answers `error` rather than `success`.

Write-Host "── A stated refusal reaches a non-interactive caller ──" -ForegroundColor Cyan

$bridged = Invoke-Guard $script:statedProbe -Environment @{ TOOLKIT_QUIET_STARTUP = '1' }
Assert-True "the refusal is re-raised for a non-interactive caller" ($bridged.ExitCode -ne 0)
Assert-True "the re-raise carries the stated sentence" ($bridged.Output -match 'the card is not in current/')

# And it says WHICH it was: a stated refusal is raised with the error id consts.json
# names (bridge.refusalErrorId), which bridge.ps1 turns into bridge.refusalExitCode so
# the agent can answer a caller's mistake with a 400 and a bug with a 500. A throw that
# stated nothing carries no such id.
$refusalId = [string]((Get-Content (Join-Path $pkgRoot 'consts.json') -Raw -Encoding UTF8 | ConvertFrom-Json).bridge.refusalErrorId)
# A child in the host this suite runs in (Invoke-P20TestHost: powershell.exe under 5.1, pwsh under 7), isolated
# as Invoke-ChildRun is: the scratch hub and the shipped Space, the module path limited to this package.
function Invoke-HostChild {
    param([string]$Snippet, [hashtable]$Environment = @{})
    $ErrorActionPreference = 'Continue'
    $spaceVar = (Get-Content (Join-Path $pkgRoot 'consts.json') -Raw -Encoding UTF8 | ConvertFrom-Json).env.activeSpace
    $envMap = @{ $spaceVar = 'azure-demo'; PROMPTS_ROOT = $script:scratchHub }
    foreach ($k in $Environment.Keys) { $envMap[$k] = $Environment[$k] }
    $envLines = ''
    foreach ($k in $envMap.Keys) { $envLines += "`$env:$k = '$(([string]$envMap[$k]) -replace "'", "''")'`n" }
    $body = "$envLines`n$(Get-IsolationLine)`n$Snippet"
    $out = (@(Invoke-P20TestHost -NonInteractive -Command $body) | ForEach-Object { "$_" }) -join "`n"
    return [pscustomobject]@{ Output = $out; ExitCode = $LASTEXITCODE }
}
function Get-RaisedErrorId {
    param([string]$Body)
    $snippet = @"
Import-Module '$modPath' -DisableNameChecking -Force *> `$null
`$m = Get-Module | Where-Object { `$_.Path -eq '$modPath' } | Select-Object -First 1
try { & `$m { $Body } } catch { Write-Host "RAISEDID=`$(`$_.FullyQualifiedErrorId)" ; Write-Host "RAISEDMSG=`$(`$_.Exception.Message)" }
exit 0
"@
    return (Invoke-HostChild $snippet -Environment @{ TOOLKIT_QUIET_STARTUP = '1' }).Output
}
$idStated = Get-RaisedErrorId "Invoke-ToolkitScript -Path '$($script:statedProbe)' -Name 'zzProbe' -Prefix 'zz'"
Assert-True "a stated refusal is raised with the refusal id" ($idStated -match ('(?m)^RAISEDID=' + [regex]::Escape($refusalId) + '\s*$')) $idStated
Assert-True "and the raised message is the stated sentence alone" ($idStated -match '(?m)^RAISEDMSG=the card is not in current/\.\s*$') $idStated
$idThrew = Get-RaisedErrorId "Invoke-ToolkitScript -Path '$($script:throwsProbe)' -Name 'zzProbe' -Prefix 'zz'"
Assert-True "a throw that stated nothing is raised without it" ($idThrew -match '(?m)^RAISEDID=' -and $idThrew -notmatch [regex]::Escape($refusalId)) $idThrew
$idSilent = Get-RaisedErrorId "Invoke-ToolkitScript -Path '$($script:silentProbe)' -Name 'zzProbe' -Prefix 'zz'"
Assert-True "a silent non-zero exit is raised without it" ($idSilent -match '(?m)^RAISEDID=' -and $idSilent -notmatch [regex]::Escape($refusalId)) $idSilent
$idWrapper = Get-RaisedErrorId "Write-WrapperRefusal -Name 'zzProbe' -Message 'the wrapper says no.' -Hint 'try again.'"
Assert-True "a wrapper's own refusal is raised with the refusal id" ($idWrapper -match ('(?m)^RAISEDID=' + [regex]::Escape($refusalId) + '\s*$')) $idWrapper

# bridge.ps1 itself, typed as the agent types it: a refusal, a throw, a function it cannot
# find and a call with no name are four different exit codes, and the refusal's is the one
# consts.json states.
$bridgePs1 = Join-Path $pkgRoot 'agent/ado/bridge.ps1'
$refusalCode = [int]((Get-Content (Join-Path $pkgRoot 'consts.json') -Raw -Encoding UTF8 | ConvertFrom-Json).bridge.refusalExitCode)
$bridgeSpaceVar = (Get-Content (Join-Path $pkgRoot 'consts.json') -Raw -Encoding UTF8 | ConvertFrom-Json).env.activeSpace
function Invoke-BridgeChild {
    # The child gets the argv shape the agent sends: <host> -NoProfile -NonInteractive -File bridge.ps1 <tokens>, every
    # token its own argument. A token written into a -Command string would be quoted, and a quoted '-Path' is a value,
    # not a name. bridge.ps1 imports this tree's manifest by path, as it does for the agent.
    param([string[]]$Arguments)
    $envMap = @{ $bridgeSpaceVar = 'azure-demo'; PROMPTS_ROOT = $script:scratchHub }
    $saved = @{}
    foreach ($k in $envMap.Keys) { $saved[$k] = [Environment]::GetEnvironmentVariable($k); [Environment]::SetEnvironmentVariable($k, [string]$envMap[$k]) }
    try {
        $out = (@(Invoke-P20TestHost -NonInteractive -File $bridgePs1 -Arguments @($Arguments)) | ForEach-Object { "$_" }) -join "`n"
        $code = $LASTEXITCODE
    }
    finally {
        foreach ($k in $envMap.Keys) {
            if ($null -eq $saved[$k]) { Remove-Item -Path "Env:$k" -ErrorAction SilentlyContinue }
            else { [Environment]::SetEnvironmentVariable($k, $saved[$k]) }
        }
    }
    return @{ Code = $code; Out = $out }
}
$bRefuse = Invoke-BridgeChild @('Move-P20PromptToArchive', 'zz-no-such-card-zz')
Assert-True "bridge.ps1 exits with the refusal code for a stated refusal (got $($bRefuse.Code))" ($bRefuse.Code -eq $refusalCode) $bRefuse.Out
Assert-True "and the sentence is on its stderr" ($bRefuse.Out -match 'zz-no-such-card-zz') $bRefuse.Out
$bThrow = Invoke-BridgeChild @('Invoke-ToolkitScript', '-Path', $script:throwsProbe, '-Name', 'zzProbe', '-Prefix', 'zz')
Assert-True "bridge.ps1 exits 1 for a function that threw (got $($bThrow.Code))" ($bThrow.Code -eq 1) $bThrow.Out
Assert-True "and it is the probe's own message in its output, not a binding error" ($bThrow.Out -match 'An object at the specified path' -and $bThrow.Out -notmatch 'Cannot (process|convert)') $bThrow.Out
$bMissing = Invoke-BridgeChild @('No-Such-Function-Here')
Assert-True "bridge.ps1 exits 127 for a function it cannot find (got $($bMissing.Code))" ($bMissing.Code -eq 127) $bMissing.Out
Assert-True "and it names the function it could not find" ($bMissing.Out -match 'No-Such-Function-Here') $bMissing.Out
$bNone = Invoke-BridgeChild @()
Assert-True "bridge.ps1 exits 2 for no function name (got $($bNone.Code))" ($bNone.Code -eq 2) $bNone.Out
Assert-True "and it says no function name was given" ($bNone.Out -match 'no function name given') $bNone.Out
Assert-True "the refusal code is none of bridge.ps1's own" (@(0, 1, 2, 127) -notcontains $refusalCode)

# -- A leftover native exit code is not a failure ------------------------------
# A script that tolerates a failing native command and ends without an `exit` leaves that
# command's code behind. Only an `exit` with a non-zero code makes $? false, so the guard
# reads $? first: the run is a success, the code is reset, and a WARN line names the script
# and the code. Every row goes through the real guard.

function Invoke-GuardHost {
    param([string]$ProbePath, [hashtable]$Environment = @{}, [string]$GuardFile = '')
    $load = if ($GuardFile) { ". `$g; " } else { '' }
    $snippet = @"
Import-Module '$modPath' -DisableNameChecking -Force *> `$null
`$m = Get-Module | Where-Object { `$_.Path -eq '$modPath' } | Select-Object -First 1
& `$m { param(`$g, `$p) $load Invoke-ToolkitScript -Path `$p -Name 'zzProbe' -Prefix 'zz' } '$GuardFile' '$ProbePath'
Write-Host "LASTEXITCODE=`$LASTEXITCODE"
exit `$LASTEXITCODE
"@
    return Invoke-HostChild $snippet -Environment $Environment
}

Write-Host "-- A leftover native exit code is a success, logged --" -ForegroundColor Cyan

$script:staleProbe = Join-Path $script:probeDir 'leftover.ps1'
Set-Content -Path $script:staleProbe -Encoding UTF8 -Value @'
& git -C (Join-Path ([System.IO.Path]::GetTempPath()) 'zz-no-such-folder-zz') status *> $null
'@
$script:exit5Probe = Join-Path $script:probeDir 'exit5.ps1'
Set-Content -Path $script:exit5Probe -Encoding UTF8 -Value 'exit 5'
$script:usageLogDir = Join-Path $script:probeDir 'usage-log'
New-Item -ItemType Directory -Path $script:usageLogDir -Force | Out-Null
function Get-ScratchUsageLog {
    return ((@(Get-ChildItem -LiteralPath $script:usageLogDir -Filter 'usage.*.log' -ErrorAction SilentlyContinue) |
        ForEach-Object { [System.IO.File]::ReadAllText($_.FullName) }) -join "`n")
}
function Reset-ScratchUsageLog {
    @(Get-ChildItem -LiteralPath $script:usageLogDir -Filter 'usage.*.log' -ErrorAction SilentlyContinue) |
        ForEach-Object { [System.IO.File]::Delete($_.FullName) }
}
$logEnv = @{ P20_USAGE_LOG_DIR = $script:usageLogDir }

Reset-ScratchUsageLog
$leftover = Invoke-GuardHost $script:staleProbe -Environment $logEnv
Assert-True "a leftover code then success exits 0 (got $($leftover.ExitCode))" ($leftover.ExitCode -eq 0)
Assert-True "a leftover code prints no Error: block" ($leftover.Output -notmatch 'Error:|exit code')
Assert-True "a leftover code leaves `$LASTEXITCODE = 0" ($leftover.Output -match 'LASTEXITCODE=0')
$leftoverLog = Get-ScratchUsageLog
Assert-True "a leftover code is logged as a WARN line naming the script and the code" ($leftoverLog -match '(?m)\tWARN\t[^\t]*\tzzProbe\tleftover\.ps1 ended with a leftover exit code [1-9]\d*')
Assert-True "a leftover code still writes the CMD line" ($leftoverLog -match '(?m)\tCMD\t[^\t]*\tzzProbe\t')

# The wrappers join a script's path with backslashes; the line names the file alone, on every host.
# Only a host whose separator is / can show the old reading: elsewhere the row guards against a return.
Reset-ScratchUsageLog
$script:bsProbe = "$($script:probeDir)\bsdir\leftover-bs.ps1"
New-Item -ItemType File -Path $script:bsProbe -Force | Out-Null
Copy-Item -LiteralPath $script:staleProbe -Destination $script:bsProbe -Force
$null = Invoke-GuardHost $script:bsProbe -Environment $logEnv
Assert-True "the WARN detail names the file alone for a path joined with backslashes" ((Get-ScratchUsageLog) -match '(?m)\tWARN\t[^\t]*\tzzProbe\tleftover-bs\.ps1 ended with a leftover exit code')

Reset-ScratchUsageLog
$stated2 = Invoke-GuardHost $script:statedProbe -Environment $logEnv
Assert-True "exit 2 is still a stated refusal (got $($stated2.ExitCode))" ($stated2.ExitCode -eq 2 -and $stated2.Output -match 'Error: the card is not in current/\.' -and $stated2.Output -notmatch 'exit code')
Assert-True "a stated refusal writes no leftover WARN line" ((Get-ScratchUsageLog) -notmatch '\tWARN\t')

$exit5 = Invoke-GuardHost $script:exit5Probe -Environment $logEnv
Assert-True "exit 5 is still a failure that said nothing" ($exit5.Output -match 'Error: exit code 5' -and $exit5.ExitCode -eq 5)
Assert-True "exit 5 writes no leftover WARN line" ((Get-ScratchUsageLog) -notmatch '\tWARN\t')

# Mutation: the guard with its $? read removed, driven the same way, must fail the first row.
$guardSource = [System.IO.File]::ReadAllText((Join-Path (Join-Path $pkgRoot 'Scripts') 'Invoke-CommandScript.ps1'))
$guardMutant = $guardSource.Replace('$ranClean = $?', '$ranClean = $false')
Assert-True "the mutant differs from the guard" ($guardMutant -ne $guardSource)
$mutantPath = Join-Path $script:probeDir 'mutant-guard.ps1'
[System.IO.File]::WriteAllText($mutantPath, $guardMutant)
$mutated = Invoke-GuardHost $script:staleProbe -Environment $logEnv -GuardFile $mutantPath
Assert-True "without the `$? read a leftover code is reported as a failure" ($mutated.ExitCode -ne 0 -and $mutated.Output -match 'Error: exit code')

# Delegation: a script that runs a child script ending in exit 2 and does not pass the code on
# finishes cleanly, so the guard reads the code as a leftover. Passing it on keeps the refusal.
$script:childRefuse = Join-Path $script:probeDir 'child-refuse.ps1'
Set-Content -Path $script:childRefuse -Encoding UTF8 -Value 'exit 2'
$script:outerDrops = Join-Path $script:probeDir 'outer-drops.ps1'
Set-Content -Path $script:outerDrops -Encoding UTF8 -Value "& '$($script:childRefuse -replace "'", "''")'"
$script:outerPasses = Join-Path $script:probeDir 'outer-passes.ps1'
Set-Content -Path $script:outerPasses -Encoding UTF8 -Value ("& '$($script:childRefuse -replace "'", "''")'" + "`nexit `$LASTEXITCODE")
Reset-ScratchUsageLog
$dropped = Invoke-GuardHost $script:outerDrops -Environment $logEnv
Assert-True "a child's exit 2 that the outer script does not pass on reads as success (got $($dropped.ExitCode))" ($dropped.ExitCode -eq 0 -and $dropped.Output -notmatch 'Error:')
Assert-True "...with a WARN line naming the script" ((Get-ScratchUsageLog) -match '(?m)\tWARN\t[^\t]*\tzzProbe\touter-drops\.ps1 ended with a leftover exit code 2')
Reset-ScratchUsageLog
$passed2 = Invoke-GuardHost $script:outerPasses -Environment $logEnv
Assert-True "a child's exit 2 passed on with exit `$LASTEXITCODE is still a stated refusal (got $($passed2.ExitCode))" ($passed2.ExitCode -eq 2)
Assert-True "...and writes no leftover WARN line" ((Get-ScratchUsageLog) -notmatch '\tWARN\t')

# The bridge: a success reached through the leftover rule is not re-raised.
# The parameter names are bare tokens, as bridge.py passes them: a quoted '-Path' is a positional string.
Reset-ScratchUsageLog
$bLeftRun = Invoke-HostChild "& '$($bridgePs1 -replace "'", "''")' Invoke-ToolkitScript -Path '$($script:staleProbe -replace "'", "''")' -Name zzProbe -Prefix zz; exit `$LASTEXITCODE" -Environment $logEnv
Assert-True "bridge.ps1 exits 0 for a success reached through the leftover rule (got $($bLeftRun.ExitCode))" ($bLeftRun.ExitCode -eq 0)
Assert-True "and it raises no Error: block" ($bLeftRun.Output -notmatch 'Error:|exit code')
Assert-True "and the guard ran the probe: its WARN line is in the scratch log" ((Get-ScratchUsageLog) -match '(?m)\tWARN\t[^\t]*\tzzProbe\tleftover\.ps1 ended with a leftover exit code')

Write-Host ""


# ── The Tier-1 gate is a stated refusal, and -Help is never behind it ────────
# Every ADO verb asks Test-AdoAvailable first. It used to print a page of one
# person's setup ("available on your work laptop"), return with exit 0 -- so the
# bridge reported success -- and stand in front of -Help on four verbs.
#The tier is
# forced through $global:P20Env, which Get-CurrentTier reads before probing.

Write-Host "── A Tier-2 refusal is stated, exits 2, and names the cause ──" -ForegroundColor Cyan

$tier2Env = "`$global:P20Env = @{ Tier = 2; OrgStatus = 'local'; ActiveSpace = 'demo'; GitInstalled = `$true; RepoFound = `$true; AzCliInstalled = `$false; AzAuthenticated = `$false; AdoReachable = `$false }"
$refused = Invoke-ChildRun "$tier2Env`n${cfgPrefix}NewPR`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
Assert-True "the documented sentence: <command> needs ADO (Tier 1); currently Tier <n>." ($refused.Output -match "Error: ${cfgPrefix}NewPR needs ADO \(Tier 1\); currently Tier 2\.")
Assert-True "the cause is the hint" ($refused.Output -match "Hint:.*'demo' is local, so Azure DevOps is not contacted")
Assert-True "nobody's laptop is named" ($refused.Output -notmatch 'work laptop')
Assert-True "one Error: line, no generic block" ((@([regex]::Matches($refused.Output, '(?m)^Error: ')).Count) -eq 1 -and $refused.Output -notmatch 'exit code')
Assert-True "it leaves `$LASTEXITCODE = 2" ($refused.Output -match 'LASTEXITCODE=2')
Assert-True "and exits 2 (got $($refused.ExitCode))" ($refused.ExitCode -eq 2)

$bridgedTier = Invoke-ChildRun "$tier2Env`n${cfgPrefix}MyWork`nexit 0" -Environment @{ TOOLKIT_QUIET_STARTUP = '1' }
Assert-True "a non-interactive caller sees the refusal as a failure" ($bridgedTier.ExitCode -ne 0)
Assert-True "and is handed the sentence" ($bridgedTier.Output -match "${cfgPrefix}MyWork needs ADO \(Tier 1\)")

# A GitHub board's refusal names GitHub and gh, never ADO and az -- telling its
# user they need ADO would name a product this board never contacts
# (the sentence above stays pinned for ADO).
$tier2Gh = "`$global:P20Env = @{ Tier = 2; OrgStatus = 'active'; ActiveSpace = 'gh'; GitInstalled = `$true; RepoFound = `$true; Tracker = 'github'; GhCliInstalled = `$false; GhAuthenticated = `$false; TrackerReachable = `$false; AzCliInstalled = `$false; AzAuthenticated = `$false; AdoReachable = `$false }"
$refusedGh = Invoke-ChildRun "$tier2Gh`n${cfgPrefix}MyWork`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
Assert-True "a GitHub board's sentence: needs GitHub (Tier 1)" ($refusedGh.Output -match "Error: ${cfgPrefix}MyWork needs GitHub \(Tier 1\); currently Tier 2\.")
Assert-True "its cause names the gh CLI" ($refusedGh.Output -match 'Hint:.*the gh CLI is not installed')
Assert-True "and ADO is not mentioned" ($refusedGh.Output -notmatch 'needs ADO|az login')
Assert-True "it still exits 2 (got $($refusedGh.ExitCode))" ($refusedGh.ExitCode -eq 2)

Write-Host ""
Write-Host "── -Help answers on a Tier-2 machine ──────────────────" -ForegroundColor Cyan

foreach ($verb in @('NewPR', 'PublishPR', 'GetPRComments', 'ReplyPR', 'NewAdoItem', 'MyPRs')) {
    $help = Invoke-ChildRun "$tier2Env`n${cfgPrefix}$verb -Help`nexit `$LASTEXITCODE"
    Assert-True "${cfgPrefix}$verb -Help prints help, not the refusal (exit $($help.ExitCode))" ($help.ExitCode -eq 0 -and $help.Output -notmatch 'needs ADO' -and $help.Output -match "${cfgPrefix}$verb")
}

Write-Host ""

# ── The PR scripts state their refusals with exit 2 ──────────────────────────
# The sweep that converted fifteen sites missed the PR family; each printed its
# sentence and then got the wrapper's "Error: exit code 1" under it.
#Tier forced to
# 1 so the wrapper reaches the script; the script refuses before any ADO call.

Write-Host "── The PR scripts refuse with ONE block and exit 2 ────" -ForegroundColor Cyan

# Tier 1 is a connected Azure DevOps org, so the Space gets an organisation address
# too: the shipped azure-demo has none, and a token is never built for a blank one.
$tier1Env = "`$global:P20Env = @{ Tier = 1; OrgStatus = 'active'; ActiveSpace = 'azure-demo'; GitInstalled = `$true; RepoFound = `$true; AzCliInstalled = `$true; AzAuthenticated = `$true; AdoReachable = `$true }; `$global:P20Config.Org = 'https://dev.azure.com/YOUR-ADO-ORG'"
$outside = [System.IO.Path]::GetTempPath() -replace "'", "''"

$reply = Invoke-ChildRun "$tier1Env`n${cfgPrefix}ReplyPR`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
Assert-True "ReplyPR with no id states the refusal" ($reply.Output -match 'Error: -PullRequestId is required\.')
Assert-True "ReplyPR's hint is the usage line" ($reply.Output -match "Hint:\s+Usage: ${cfgPrefix}ReplyPR")
Assert-True "ReplyPR prints one block and exits 2 (got $($reply.ExitCode))" ($reply.Output -notmatch 'exit code' -and (@([regex]::Matches($reply.Output, '(?m)^Error: ')).Count) -eq 1 -and $reply.ExitCode -eq 2)

$newPr = Invoke-ChildRun "$tier1Env`nSet-Location '$outside'`n${cfgPrefix}NewPR`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
Assert-True "NewPR outside a repository states the refusal" ($newPr.Output -match 'Error: Not in a git repository, and no card was named\.')
Assert-True "NewPR prints one block and exits 2 (got $($newPr.ExitCode))" ($newPr.Output -notmatch 'exit code' -and (@([regex]::Matches($newPr.Output, '(?m)^Error: ')).Count) -eq 1 -and $newPr.ExitCode -eq 2)

# The same, from a caller that holds 'Stop' (a profile, a parent script). NewPR's git
# reads go through Invoke-P20TrackerRead, so the script's own sentence prints and a
# redirected stderr line never becomes a NativeCommandError (the throw is 5.1-only;
# CI proves that host, this case holds the contract on pwsh).
$newPrStop = Invoke-ChildRun "$tier1Env`nSet-Location '$outside'`n`$ErrorActionPreference = 'Stop'`n${cfgPrefix}NewPR`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
Assert-True "NewPR outside a repository under a Stop caller states its own refusal" ($newPrStop.Output -match 'Error: Not in a git repository, and no card was named\.')
Assert-True "NewPR under a Stop caller prints no NativeCommandError and exits 2 (got $($newPrStop.ExitCode))" ($newPrStop.Output -notmatch 'NativeCommandError|fatal: not a git repository' -and $newPrStop.Output -notmatch 'exit code' -and $newPrStop.ExitCode -eq 2)

$review = Invoke-ChildRun "$tier1Env`nRemove-Item Env:ANTHROPIC_API_KEY -ErrorAction SilentlyContinue`nRemove-Item Env:CLAUDE_API_KEY -ErrorAction SilentlyContinue`n${cfgPrefix}AddPRReview 1`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
Assert-True "AddPRReview with no key states the refusal" ($review.Output -match "Error: ${cfgPrefix}AddPRReview needs ANTHROPIC_API_KEY; it is not set\.")
Assert-True "AddPRReview's missing key is exit 2, not a bare return (got $($review.ExitCode))" ($review.Output -match 'LASTEXITCODE=2' -and $review.ExitCode -eq 2)

# The branch's PR search asks each project in turn. A 404 is "not in this project"
# and the search goes on; a 401 or 403 is the token or the permission, and reading
# it as "no PR" sent the user to look for a PR that exists. A 401 is a refused
# sign-in, stated by the one rule every Azure DevOps call goes through
# (Invoke-P20AdoRest, Scripts/Get-AdoToken.ps1); a 403 is the script's own words. az, git and the
# REST call are stubbed in the child, so no org is called.
$prSearchStub = @'
$env:ANTHROPIC_API_KEY = 'sk-ant-stub'
function global:az { $global:LASTEXITCODE = 0; 'stub-token' }
function global:git { $global:LASTEXITCODE = 0; 'user/371-stub' }
function global:Invoke-RestMethod {
    param($Uri, $Headers, $Method)
    $ex = New-Object System.Exception 'stubbed REST failure'
    $ex | Add-Member -NotePropertyName Response -NotePropertyValue ([pscustomobject]@{ StatusCode = __STATUS__ })
    throw $ex
}
'@
foreach ($code in @(401, 403)) {
    $stub = $prSearchStub.Replace('__STATUS__', "$code")
    $auth = Invoke-ChildRun "$tier1Env`n$stub`n${cfgPrefix}AddPRReview`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
    $searchSaid = "Error: Azure DevOps refused the PR search in '[^']+' \(HTTP $code\)\."
    if ($code -eq 401) { $searchSaid = "Error: Azure DevOps refused the sign-in \(HTTP 401\) for the PR search in '[^']+'\." }
    Assert-True "AddPRReview search: HTTP $code states the refusal with the status and az login" ($auth.Output -match $searchSaid -and $auth.Output -match 'az login')
    Assert-True "AddPRReview search: HTTP $code is not read as 'No open PR found'" ($auth.Output -notmatch 'No open PR found')
    Assert-True "AddPRReview search: HTTP $code prints one block and exits 2 (got $($auth.ExitCode))" ($auth.Output -notmatch 'exit code' -and (@([regex]::Matches($auth.Output, '(?m)^Error: ')).Count) -eq 1 -and $auth.ExitCode -eq 2)
}
if (Get-Command powershell.exe -ErrorAction SilentlyContinue) {
    # Windows PowerShell 5.1 reads the status as an enum off a different response type.
    $auth51 = Invoke-ChildRun "$tier1Env`n$($prSearchStub.Replace('__STATUS__', '401'))`n${cfgPrefix}AddPRReview`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE" -Shell 'powershell'
    Assert-True "AddPRReview search: HTTP 401 under Windows PowerShell 5.1 states the refusal and exits 2 (got $($auth51.ExitCode))" ($auth51.Output -match "refused the sign-in \(HTTP 401\) for the PR search in '[^']+'" -and $auth51.Output -notmatch 'No open PR found' -and $auth51.ExitCode -eq 2)
}
$stub404 = $prSearchStub.Replace('__STATUS__', '404')
$notHere = Invoke-ChildRun "$tier1Env`n$stub404`n${cfgPrefix}AddPRReview`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
Assert-True "AddPRReview search: HTTP 404 still means not in this project, so the search ends at 'No open PR found'" ($notHere.Output -match "Error: No open PR found for branch 'user/371-stub'\." -and $notHere.Output -notmatch 'refused the PR search')
Assert-True "AddPRReview search: HTTP 404 is one block and exit 2 (got $($notHere.ExitCode))" ((@([regex]::Matches($notHere.Output, '(?m)^Error: ')).Count) -eq 1 -and $notHere.ExitCode -eq 2)

# The PR-details fetch is the second call in the same script. It knew only 403, so a
# 401 fell through to "Could not fetch PR" with the raw exception instead of the az
# login advice. It reads the status through Get-P20AdoHttpStatus (Scripts/Get-AdoToken.ps1).
foreach ($code in @(401, 403)) {
    $stub = $prSearchStub.Replace('__STATUS__', "$code")
    $det = Invoke-ChildRun "$tier1Env`n$stub`n${cfgPrefix}AddPRReview -PullRequestId 4242`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
    $detSaid = "Access denied \(HTTP $code\)"
    if ($code -eq 401) { $detSaid = 'Error: Azure DevOps refused the sign-in \(HTTP 401\) for PR #4242\.' }
    Assert-True "AddPRReview details: HTTP $code gives the access advice naming the status and az login" ($det.Output -match $detSaid -and $det.Output -match 'az login')
    Assert-True "AddPRReview details: HTTP $code is not the raw 'Could not fetch PR' sentence" ($det.Output -notmatch 'stubbed REST failure')
    Assert-True "AddPRReview details: HTTP $code is one stated block and exit 2 (got $($det.ExitCode))" ($det.Output -notmatch 'exit code' -and $det.ExitCode -eq 2)
}
if (Get-Command powershell.exe -ErrorAction SilentlyContinue) {
    $det51 = Invoke-ChildRun "$tier1Env`n$($prSearchStub.Replace('__STATUS__', '401'))`n${cfgPrefix}AddPRReview -PullRequestId 4242`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE" -Shell 'powershell'
    Assert-True "AddPRReview details: HTTP 401 under Windows PowerShell 5.1 states the refused sign-in and exits 2 (got $($det51.ExitCode))" ($det51.Output -match 'refused the sign-in \(HTTP 401\) for PR #4242' -and $det51.ExitCode -eq 2)
}
$det404 = Invoke-ChildRun "$tier1Env`n$stub404`n${cfgPrefix}AddPRReview -PullRequestId 4242`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
Assert-True "AddPRReview details: HTTP 404 is unchanged -- Could not fetch PR with the exception text" ($det404.Output -match 'Could not fetch PR #4242\. stubbed REST failure' -and $det404.Output -notmatch 'Access denied' -and $det404.ExitCode -eq 2)

Write-Host ""

# -- NewPR from the Toolkit's own folder: the card answers, nothing is guessed --
# The bridge runs every verb with its cwd at the package root. NewPR used to take
# the Toolkit's branch and remote from there, fall back to the FIRST configured
# project with a warning, and was stopped only because the browser's work item id
# failed Test-Path as -File.
#
# A scratch hub under the shipped 'azure-demo' Space, whose one project is YourProject.

Write-Host "── NewPR from the Toolkit's folder reads the card ─────" -ForegroundColor Cyan

$prHub = Join-Path ([System.IO.Path]::GetTempPath()) "exitcode-prhub-$([guid]::NewGuid())"
$prCurrent = Join-Path $prHub 'azure-demo/current'
New-Item -ItemType Directory -Path $prCurrent -Force | Out-Null
$linked = @(
    '# US-119: Import flow', '',
    '**ADO Link:** https://dev.azure.com/YOUR-ADO-ORG/YourProject/_workitems/edit/119', '',
    '## Branch', 'you/119/import-flow', '',
    '## Described Changes', '- The import flow.', ''
) -join "`n"
[System.IO.File]::WriteAllText((Join-Path $prCurrent 'US-119-import-flow.prompt.md'), $linked)
$legacy = @(
    '# US-120: Legacy address', '',
    '**ADO Link:** https://YOUR-ADO-ORG.visualstudio.com/YourProject/_workitems/edit/120', '',
    '## Branch', 'you/120/legacy', ''
) -join "`n"
[System.IO.File]::WriteAllText((Join-Path $prCurrent 'US-120-legacy-address.prompt.md'), $legacy)
$prose = @(
    '# US-121: Prose first', '',
    '- The ADO Link used to read https://acme.visualstudio.com/Legacy/_workitems/edit/9', '',
    '**ADO Link:** https://dev.azure.com/YOUR-ADO-ORG/YourProject/_workitems/edit/121', '',
    '## Branch', 'you/121/prose', ''
) -join "`n"
[System.IO.File]::WriteAllText((Join-Path $prCurrent 'US-121-prose-first.prompt.md'), $prose)
$unlinked = @(
    '# Spike-K7M2: A finding', '',
    '**ADO Link:** (not linked)', '',
    '## Branch', 'you/K7M2-a-finding', ''
) -join "`n"
[System.IO.File]::WriteAllText((Join-Path $prCurrent 'Spike-K7M2-a-finding.prompt.md'), $unlinked)
$orgOnly = @(
    '# US-122: Org only', '',
    '**ADO Link:** https://dev.azure.com/YOUR-ADO-ORG/_workitems/edit/122', '',
    '## Branch', 'you/122/org-only', ''
) -join "`n"
[System.IO.File]::WriteAllText((Join-Path $prCurrent 'US-122-org-only.prompt.md'), $orgOnly)
$prEnv = @{ PROMPTS_ROOT = $prHub }
$atToolkit = "Set-Location '$($pkgRoot -replace "'", "''")'"
try {
    $byId = Invoke-ChildRun "$tier1Env`n$atToolkit`n${cfgPrefix}NewPR 119 -WhatIf`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE" -Environment $prEnv
    Assert-True "NewPR 119 -WhatIf from the Toolkit's folder exits 0 (got $($byId.ExitCode))" ($byId.ExitCode -eq 0)
    Assert-True "the id resolved to the card" ($byId.Output -match 'US-119-import-flow\.prompt\.md')
    Assert-True "the project and repo are the card's ADO Link's" ($byId.Output -match 'Repo: YourProject / your-repo')
    Assert-True "the source branch is the card's ## Branch, not the Toolkit's" ($byId.Output -match 'Branch: you/119/import-flow -> main')
    Assert-True "nothing was guessed" ($byId.Output -notmatch 'first configured project')
    Assert-True "-WhatIf says nothing was done" ($byId.Output -match 'no pull request was opened')

    $legacyRun = Invoke-ChildRun "$tier1Env`n$atToolkit`n${cfgPrefix}NewPR 120 -WhatIf`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE" -Environment $prEnv
    Assert-True "NewPR 120 -WhatIf, a visualstudio.com ADO Link, reads the card's project (got $($legacyRun.ExitCode))" ($legacyRun.ExitCode -eq 0 -and $legacyRun.Output -match 'Repo: YourProject / your-repo')
    $proseRun = Invoke-ChildRun "$tier1Env`n$atToolkit`n${cfgPrefix}NewPR 121 -WhatIf`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE" -Environment $prEnv
    Assert-True "prose above the footer does not choose the project (got $($proseRun.ExitCode))" ($proseRun.ExitCode -eq 0 -and $proseRun.Output -match 'Repo: YourProject / your-repo' -and $proseRun.Output -notmatch 'Legacy')

    $orgRun = Invoke-ChildRun "$tier1Env`n$atToolkit`n${cfgPrefix}NewPR 122 -WhatIf`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE" -Environment $prEnv
    Assert-True "an org-only ADO Link names no project, so NewPR falls back as it always did (got $($orgRun.ExitCode))" ($orgRun.Output -match 'Error: Could not tell which Azure DevOps project' -and $orgRun.ExitCode -eq 2 -and $orgRun.Output -notmatch 'YOUR-ADO-ORG')

    $noLink = Invoke-ChildRun "$tier1Env`n$atToolkit`n${cfgPrefix}NewPR K7M2 -WhatIf`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE" -Environment $prEnv
    Assert-True "a card with no ADO Link refuses rather than guessing a project" ($noLink.Output -match 'Error: Could not tell which Azure DevOps project')
    Assert-True "the hint names -Project and -Repository" ($noLink.Output -match 'Hint:.*-Project and -Repository')
    Assert-True "one block, exit 2 (got $($noLink.ExitCode))" ((@([regex]::Matches($noLink.Output, '(?m)^Error: ')).Count) -eq 1 -and $noLink.ExitCode -eq 2)

    $missing = Invoke-ChildRun "$tier1Env`n$atToolkit`n${cfgPrefix}NewPR 404 -WhatIf`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE" -Environment $prEnv
    Assert-True "an id with no card is a stated refusal, exit 2 (got $($missing.ExitCode))" ($missing.Output -match "Error: No card with id '404' in current/" -and $missing.ExitCode -eq 2)

    $bare = Invoke-ChildRun "$tier1Env`n$atToolkit`n${cfgPrefix}NewPR -WhatIf`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE" -Environment $prEnv
    Assert-True "no card named, in the Toolkit's folder: refused, exit 2 (got $($bare.ExitCode))" ($bare.ExitCode -eq 2 -and $bare.Output -match '(?m)^Error: ')
    Assert-True "and the Toolkit's branch is never offered as the source" ($bare.Output -notmatch 'Branch: ')

    # GetPRComments' fallback is the same shape: with no id and no branch it took
    # the cwd's branch, and in the Toolkit's folder that is toolkit's.
    $comments = Invoke-ChildRun "$tier1Env`n$atToolkit`n${cfgPrefix}GetPRComments`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE" -Environment $prEnv
    Assert-True "GetPRComments with nothing, in the Toolkit's folder: refused before any lookup (exit $($comments.ExitCode))" ($comments.ExitCode -eq 2 -and $comments.Output -match "Error: .*the Toolkit's own checkout")
    Assert-True "and it never says it detected the Toolkit's branch" ($comments.Output -notmatch 'Detected branch:')
}
catch {
    Assert-True "the cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-Item $prHub -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host ""

# -- NewPR on a GitHub Space: gh's refusal is said under 'Stop' ----------------
# NewPR sets $ErrorActionPreference = 'Stop' itself before its GitHub flow, so
# the child sets no preference of its own. A raw gh call with its stderr
# redirected there THROWS on Windows PowerShell 5.1 at the first stderr line,
# before the exit code is read, so the stated refusal ("is not on GitHub") was
# never printed and the guard's generic block said gh's sentence instead. pwsh 7 reads the same line as text, so only the 5.1 run can tell.
# gh is a real executable here -- a script first on PATH, not a PowerShell
# function -- because the trap is a native command's. It writes one line to
# stderr and exits 1 for every call, and writes each call down.

Write-Host "-- NewPR on a GitHub Space: the branch probe's refusal --" -ForegroundColor Cyan

$ghHub = Join-Path ([System.IO.Path]::GetTempPath()) "exitcode-ghhub-$([guid]::NewGuid())"
$ghBin = Join-Path $ghHub 'bin'
$ghCalls = Join-Path $ghHub 'gh-calls.log'
New-Item -ItemType Directory -Path (Join-Path $ghHub 'widgets/current'), $ghBin -Force | Out-Null
$ghHubJson = '{ "hub": 1, "spaces": [ { "slug": "widgets", "name": "Widgets", "status": "active", "promptsFolder": "widgets", "org": "https://github.com/acme/widgets" } ] }'
[System.IO.File]::WriteAllText((Join-Path $ghHub 'hub.json'), $ghHubJson)
$ghCard = @(
    '# Task K7M2: A widget', '',
    '**ADO Link:** (not linked)', '',
    '## Branch', 'you/K7M2-a-widget', '',
    '## Described Changes', '- The widget.', ''
) -join "`n"
[System.IO.File]::WriteAllText((Join-Path $ghHub 'widgets/current/TaskK7M2-a-widget.prompt.md'), $ghCard)
$onWindows = ($PSVersionTable.PSEdition -eq 'Desktop') -or $IsWindows
if ($onWindows) {
    $ghStub = "@echo off`r`necho %* >> `"$ghCalls`"`r`necho gh: Not Found (HTTP 404) 1>&2`r`nexit /b 1`r`n"
    [System.IO.File]::WriteAllText((Join-Path $ghBin 'gh.cmd'), $ghStub)
}
else {
    $ghStub = "#!/bin/sh`necho `"`$*`" >> '$ghCalls'`necho 'gh: Not Found (HTTP 404)' >&2`nexit 1`n"
    $ghStubPath = Join-Path $ghBin 'gh'
    [System.IO.File]::WriteAllText($ghStubPath, $ghStub)
    & chmod +x $ghStubPath
}
$ghEnv = @{ PROMPTS_ROOT = $ghHub }
$ghEnv[(Get-Content (Join-Path $pkgRoot 'consts.json') -Raw | ConvertFrom-Json).env.activeSpace] = 'widgets'
$ghTier = "`$global:P20Env = @{ Tier = 1; OrgStatus = 'active'; ActiveSpace = 'widgets'; GitInstalled = `$true; RepoFound = `$true }"
$ghPath = "`$env:PATH = '$($ghBin -replace "'", "''")' + [System.IO.Path]::PathSeparator + `$env:PATH"
$ghSnippet = "$ghTier`n$ghPath`nSet-Location '$outside'`n${cfgPrefix}NewPR K7M2`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
try {
    $shells = @('pwsh')
    if (Get-Command powershell.exe -ErrorAction SilentlyContinue) { $shells += 'powershell' }
    foreach ($sh in $shells) {
        Remove-Item $ghCalls -Force -ErrorAction SilentlyContinue
        $gr = Invoke-ChildRun $ghSnippet -Environment $ghEnv -Shell $sh
        $probed = if (Test-Path $ghCalls) { [System.IO.File]::ReadAllText($ghCalls) } else { '' }
        Assert-True "[$sh] the branch probe reached the stubbed gh" ($probed -match 'api repos/acme/widgets/branches/') $probed
        Assert-True "[$sh] NewPR says the branch is not on GitHub" ($gr.Output -match "Error: Branch 'you/K7M2-a-widget' is not on GitHub \(acme/widgets\)") $gr.Output
        Assert-True "[$sh] and its hint is to push the branch" ($gr.Output -match 'Hint:.*git push -u origin you/K7M2-a-widget') $gr.Output
        Assert-True "[$sh] one block, exit 2 (got $($gr.ExitCode))" ((@([regex]::Matches($gr.Output, '(?m)^Error: ')).Count) -eq 1 -and $gr.ExitCode -eq 2) $gr.Output
        Assert-True "[$sh] no NativeCommandError, and not gh's own sentence as the error" ($gr.Output -notmatch 'NativeCommandError' -and $gr.Output -notmatch 'Error: .*HTTP 404') $gr.Output
    }
}
catch {
    Assert-True "the NewPR GitHub cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-Item $ghHub -Recurse -Force -ErrorAction SilentlyContinue }

# -- NewPR -AutoComplete on a GitHub Space: a refused auto-merge only warns ----
# gh is a real executable again, a shim over a script that answers each call the
# way a repository that allows no auto-merge does: the branch is there, the pull
# request is made, the auto-merge and the repository read are refused.
Write-Host "-- NewPR -AutoComplete on a GitHub Space: the refused auto-merge --" -ForegroundColor Cyan

$amHub = Join-Path ([System.IO.Path]::GetTempPath()) "exitcode-amhub-$([guid]::NewGuid())"
$amBin = Join-Path $amHub 'bin'
New-Item -ItemType Directory -Path (Join-Path $amHub 'widgets/current'), $amBin -Force | Out-Null
[System.IO.File]::WriteAllText((Join-Path $amHub 'hub.json'), $ghHubJson)
$amCardPath = Join-Path $amHub 'widgets/current/TaskK7M2-a-widget.prompt.md'
$amStub = @'
$a = @($args)
if ($a[0] -eq 'api' -and "$($a[1])" -like 'repos/*/branches/*') { exit 0 }
if ($a[0] -eq 'api') { [Console]::Error.WriteLine('gh: HTTP 502'); exit 1 }
if ($a[0] -eq 'repo') { 'main'; exit 0 }
if ($a[0] -eq 'pr' -and $a[1] -eq 'create') { 'https://github.com/acme/widgets/pull/55'; exit 0 }
if ($a[0] -eq 'pr' -and $a[1] -eq 'merge') { [Console]::Error.WriteLine('gh: auto-merge is not allowed for this repository'); exit 1 }
[Console]::Error.WriteLine('gh: unexpected call'); exit 1
'@
[System.IO.File]::WriteAllText((Join-Path $amBin 'gh.ps1'), $amStub)
if ($onWindows) { [System.IO.File]::WriteAllText((Join-Path $amBin 'gh.cmd'), "@echo off`r`npwsh -NoProfile -File `"%~dp0gh.ps1`" %*`r`nexit /b %ERRORLEVEL%`r`n") }
else {
    $amShim = Join-Path $amBin 'gh'
    [System.IO.File]::WriteAllText($amShim, "#!/bin/sh`nexec pwsh -NoProfile -File `"`$(dirname `"`$0`")/gh.ps1`" `"`$@`"`n")
    & chmod +x $amShim
}
$amEnv = @{ PROMPTS_ROOT = $amHub }
$amEnv[(Get-Content (Join-Path $pkgRoot 'consts.json') -Raw | ConvertFrom-Json).env.activeSpace] = 'widgets'
$amPath = "`$env:PATH = '$($amBin -replace "'", "''")' + [System.IO.Path]::PathSeparator + `$env:PATH"
$amSnippet = "$ghTier`n$amPath`nSet-Location '$outside'`n${cfgPrefix}NewPR K7M2 -AutoComplete`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
try {
    foreach ($sh in $shells) {
        [System.IO.File]::WriteAllText($amCardPath, $ghCard)
        $am = Invoke-ChildRun $amSnippet -Environment $amEnv -Shell $sh
        Assert-True "[$sh] NewPR -AutoComplete with the auto-merge refused: the warning, the PR is live, exit 0 (got $($am.ExitCode))" ($am.ExitCode -eq 0 -and $am.Output -match 'auto-merge could not be enabled' -and $am.Output -match 'PR #55 is live' -and $am.Output -match 'LASTEXITCODE=0') $am.Output
        Assert-True "[$sh] and no Error: and no exit code block" ($am.Output -notmatch '(?m)^Error: ' -and $am.Output -notmatch 'exit code') $am.Output
    }
}
catch {
    Assert-True "the NewPR -AutoComplete cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { }

# A card linked to an issue: the pull request is made and the comment on the issue is refused.
$amIssueCard = $ghCard -replace '\*\*ADO Link:\*\* \(not linked\)', '**ADO Link:** https://github.com/acme/widgets/issues/7' -replace 'Task K7M2', 'Task 7'
# Here gh is a function, not the shim: the pull request's body and the comment
# carry a line break, which a .cmd stand-in on Windows could never be handed
# (the reader refuses it before cmd.exe reads it), while the real gh, an
# executable, takes it. The reader answers a function before a program.
$amIssueGh = @'
function global:gh {
    $a = @($args)
    $global:LASTEXITCODE = 0
    if ($a[0] -eq 'api' -and "$($a[1])" -like 'repos/*/branches/*') { return }
    if ($a[0] -eq 'repo') { return 'main' }
    if ($a[0] -eq 'pr' -and $a[1] -eq 'create') { return 'https://github.com/acme/widgets/pull/55' }
    if ($a[0] -eq 'issue' -and $a[1] -eq 'comment') { [Console]::Error.WriteLine('gh: HTTP 403'); $global:LASTEXITCODE = 1; return }
    [Console]::Error.WriteLine('gh: unexpected call'); $global:LASTEXITCODE = 1
}
'@
$amIssueSnippet = "$ghTier`n$amPath`n$amIssueGh`nSet-Location '$outside'`n${cfgPrefix}NewPR 7`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
try {
    foreach ($sh in $shells) {
        Remove-Item (Join-Path $amHub 'widgets/current/*') -Force -ErrorAction SilentlyContinue
        [System.IO.File]::WriteAllText((Join-Path $amHub 'widgets/current/Task7-a-widget.prompt.md'), $amIssueCard)
        $ic = Invoke-ChildRun $amIssueSnippet -Environment $amEnv -Shell $sh
        Assert-True "[$sh] NewPR on a card linked to an issue, the comment on the issue refused: the warning, the PR is live, exit 0 (got $($ic.ExitCode))" ($ic.ExitCode -eq 0 -and $ic.Output -match 'Failed to comment on issue #7' -and $ic.Output -match 'PR #55 is live' -and $ic.Output -match 'LASTEXITCODE=0' -and $ic.Output -notmatch '(?m)^Error: ' -and $ic.Output -notmatch 'exit code') $ic.Output
    }
}
catch {
    Assert-True "the NewPR issue-comment case ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
Remove-Item $amHub -Recurse -Force -ErrorAction SilentlyContinue

Write-Host ""

# -- NewPR from the Toolkit's folder finds the card's own checkout ------------
# The browser's Create PR runs NewPR in the Toolkit's folder. On a GitHub board,
# a clone of the board's repository at <wsRoot>/<repo> (WS_ROOT here, as the
# module exports it) is the card's own checkout: NewPR moves into it and works
# as if run there -- the card's ## Branch when it names one, else the checkout's
# branch when that branch leads back to this card -- and an unpushed branch is
# said in the checkout's own terms. A clone whose origin is some other
# repository is never taken for it. gh is stubbed as above (every call fails),
# so the branch probe always answers "not on GitHub"; -WhatIf stops before it.

Write-Host "-- NewPR finds the card's own checkout at wsRoot --" -ForegroundColor Cyan

$coHub = Join-Path ([System.IO.Path]::GetTempPath()) "exitcode-cohub-$([guid]::NewGuid())"
$coBin = Join-Path $coHub 'bin'
$coWs = Join-Path $coHub 'ws'
$coClone = Join-Path $coWs 'widgets'
$coCards = Join-Path $coHub 'widgets/current'
New-Item -ItemType Directory -Path $coCards, $coBin, $coClone -Force | Out-Null
[System.IO.File]::WriteAllText((Join-Path $coHub 'hub.json'), '{ "hub": 1, "spaces": [ { "slug": "widgets", "name": "Widgets", "status": "active", "promptsFolder": "widgets", "org": "https://github.com/acme/widgets" } ] }')
$coCardPath = Join-Path $coCards 'TaskK7M2-a-widget.prompt.md'
$withBranch = @('# Task K7M2: A widget', '', '**ADO Link:** (not linked)', '', '## Branch', 'you/K7M2-a-widget', '', '## Described Changes', '- The widget.', '') -join "`n"
$noBranch = @('# Task K7M2: A widget', '', '**ADO Link:** (not linked)', '', '## Branch', '(TBD)', '', '## Described Changes', '- The widget.', '') -join "`n"
if ($onWindows) {
    [System.IO.File]::WriteAllText((Join-Path $coBin 'gh.cmd'), "@echo off`r`necho gh: Not Found (HTTP 404) 1>&2`r`nexit /b 1`r`n")
}
else {
    $coGh = Join-Path $coBin 'gh'
    [System.IO.File]::WriteAllText($coGh, "#!/bin/sh`necho 'gh: Not Found (HTTP 404)' >&2`nexit 1`n")
    & chmod +x $coGh
}
$coGit = { param([string[]]$GitArgs) $null = Invoke-P20TestGit -C $coClone -c user.name=t -c user.email=t@t @GitArgs }
$null = Invoke-P20TestGit init -q -b main $coClone
& $coGit @('remote', 'add', 'origin', 'https://github.com/acme/widgets.git')
[System.IO.File]::WriteAllText((Join-Path $coClone 'README.md'), "widgets`n")
& $coGit @('add', '-A')
& $coGit @('commit', '-q', '-m', 'init')
$coEnv = @{ PROMPTS_ROOT = $coHub; WS_ROOT = $coWs }
$coEnv[(Get-Content (Join-Path $pkgRoot 'consts.json') -Raw | ConvertFrom-Json).env.activeSpace] = 'widgets'
$coPath = "`$env:PATH = '$($coBin -replace "'", "''")' + [System.IO.Path]::PathSeparator + `$env:PATH"
$coRun = { param([string]$NewPrArgs) Invoke-ChildRun "$ghTier`n$coPath`n$atToolkit`n${cfgPrefix}NewPR $NewPrArgs`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE" -Environment $coEnv }
$coCheckoutLine = "In the card's code checkout: .*widgets \(acme/widgets\)"
try {
    # The card names its branch; the clone holds it, never pushed.
    [System.IO.File]::WriteAllText($coCardPath, $withBranch)
    & $coGit @('branch', 'you/K7M2-a-widget')
    $r = & $coRun 'K7M2'
    Assert-True "NewPR from the Toolkit's folder moves into the card's checkout at wsRoot" ($r.Output -match $coCheckoutLine) $r.Output
    Assert-True "an unpushed branch is said in the checkout's terms: in the checkout, never pushed" ($r.Output -match "Error: Branch 'you/K7M2-a-widget' is not on GitHub \(acme/widgets\)" -and $r.Output -match 'Hint:.*in the card''s checkout at .*widgets but was never pushed: git -C ".*widgets" push -u origin you/K7M2-a-widget') $r.Output
    Assert-True "one block, exit 2 (got $($r.ExitCode))" ((@([regex]::Matches($r.Output, '(?m)^Error: ')).Count) -eq 1 -and $r.ExitCode -eq 2) $r.Output

    # The checkout is on main; the card's ## Branch still decides, and a branch the clone does not hold says so.
    & $coGit @('branch', '-D', 'you/K7M2-a-widget')
    $r = & $coRun 'K7M2'
    Assert-True "the card's ## Branch is the source, not the checkout's main" ($r.Output -match "The checkout is on 'main'; the branch is the card's own: you/K7M2-a-widget") $r.Output
    Assert-True "a branch the checkout does not hold is said as such" ($r.Output -match 'Hint:.*not in the card''s checkout at .*widgets either') $r.Output

    # The card names no branch: the checkout's branch answers only when it leads back to this card.
    [System.IO.File]::WriteAllText($coCardPath, $noBranch)
    $r = & $coRun 'K7M2 -WhatIf'
    Assert-True "no ## Branch and a checkout on main: refused, naming the checkout's branch (exit $($r.ExitCode))" ($r.Output -match "Error: The card names no branch under ## Branch, and its checkout at .*widgets is on 'main', which is not this card's branch\." -and $r.ExitCode -eq 2) $r.Output
    Assert-True "and nothing was resolved as the source branch" ($r.Output -notmatch '\[\*\] Branch: ') $r.Output
    & $coGit @('checkout', '-q', '-b', 'you/K7M2-a-widget')
    $r = & $coRun 'K7M2 -WhatIf'
    Assert-True "no ## Branch, checkout on this card's branch: -WhatIf resolves it and exits 0 (got $($r.ExitCode))" ($r.ExitCode -eq 0 -and $r.Output -match "the checkout's branch is this card's: you/K7M2-a-widget") $r.Output
    Assert-True "the repo is the checkout's origin and the branch the checkout's" ($r.Output -match 'Repo: acme / widgets' -and $r.Output -match 'Branch: you/K7M2-a-widget -> ') $r.Output

    # A folder of the right name whose origin is another repository is not the card's checkout: today's path, unchanged.
    [System.IO.File]::WriteAllText($coCardPath, $withBranch)
    & $coGit @('remote', 'set-url', 'origin', 'https://github.com/someone-else/widgets.git')
    $r = & $coRun 'K7M2'
    Assert-True "a clone of another repository at wsRoot is not taken for the card's checkout" ($r.Output -notmatch "In the card's code checkout") $r.Output
    Assert-True "and NewPR reads the card, as before, with the plain push hint" ($r.Output -match "Not in the card's code repository -- the branch is the card's own: you/K7M2-a-widget" -and $r.Output -match 'Hint:\s+Push it from the code repository: git push -u origin you/K7M2-a-widget') $r.Output

    # No wsRoot at all: the same.
    & $coGit @('remote', 'set-url', 'origin', 'https://github.com/acme/widgets.git')
    $coEnv.WS_ROOT = ''
    $r = & $coRun 'K7M2'
    Assert-True "with no wsRoot, NewPR reads the card as before" ($r.Output -notmatch "In the card's code checkout" -and $r.Output -match "the branch is the card's own: you/K7M2-a-widget" -and $r.ExitCode -eq 2) $r.Output
}
catch {
    Assert-True "the checkout cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-Item $coHub -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host ""

# -- ReplyPR typed on its success path: the reply lands in the card -----------
# The refusal above reaches the script's first lines. The success path is the
# wrapper's call into Send-PRReply.ps1 and that script's call into
# Set-P20CardReply, and a suite that dot-sources either one directly stays green
# when the wiring between them breaks. az and the REST calls are stubbed in the
# child (global functions, as in the PR search cases), so no org is called; the
# card sits in a scratch hub and names the pull request on its PR URL line.

Write-Host "── ReplyPR typed: the reply is posted and recorded ────" -ForegroundColor Cyan

$replyHub = Join-Path ([System.IO.Path]::GetTempPath()) "exitcode-replyhub-$([guid]::NewGuid())"
$replyCurrent = Join-Path $replyHub 'azure-demo/current'
New-Item -ItemType Directory -Path $replyCurrent -Force | Out-Null
$replyCardPath = Join-Path $replyCurrent 'US-119-import-flow.prompt.md'
$replyCardText = @(
    '# US-119: Import flow', '',
    'PR URL: https://dev.azure.com/YOUR-ADO-ORG/YourProject/_git/your-repo/pullrequest/4242', '',
    '## PR Review Comments (PR 4242)', '',
    '### Comment 1 (Thread 777)',
    'Comment: This null check looks wrong.',
    'Reply: ',
    'Status: active', ''
) -join "`n"
[System.IO.File]::WriteAllText($replyCardPath, $replyCardText)
$replyStub = @'
$global:StubCalls = @()
function global:az { $global:LASTEXITCODE = 0; 'stub-token' }
function global:Invoke-RestMethod {
    param($Uri, $Headers, $Method, $Body)
    $global:StubCalls += "$Method $Uri"
    if ($Method -eq 'Get') { return [pscustomobject]@{ repository = [pscustomobject]@{ name = 'your-repo'; project = [pscustomobject]@{ name = 'YourProject' } } } }
    if ($Method -eq 'Post') { return [pscustomobject]@{ id = 2 } }
    return $null
}
'@
$replyTail = "`n'LASTEXITCODE=' + `$LASTEXITCODE`n`$global:StubCalls | ForEach-Object { 'STUB ' + `$_ }`nexit `$LASTEXITCODE"
try {
    $replyCmd = "${cfgPrefix}ReplyPR 4242 777 -Reply 'Done in abc1234.' -Status fixed"
    $shells = @('pwsh')
    if (Get-Command powershell.exe -ErrorAction SilentlyContinue) { $shells += 'powershell' }
    foreach ($sh in $shells) {
        [System.IO.File]::WriteAllText($replyCardPath, $replyCardText)
        $ok = Invoke-ChildRun "$tier1Env`n$replyStub`n$replyCmd$replyTail" -Environment @{ PROMPTS_ROOT = $replyHub } -Shell $sh
        $after = [System.IO.File]::ReadAllText($replyCardPath)
        Assert-True "[$sh] ReplyPR typed with a stubbed tracker exits 0 (got $($ok.ExitCode))" ($ok.ExitCode -eq 0 -and $ok.Output -match 'LASTEXITCODE=0')
        Assert-True "[$sh] the reply was posted through the stubbed tracker, then the status patched" ($ok.Output -match 'STUB Post \S+/threads/777/comments' -and $ok.Output -match 'STUB Patch \S+/threads/777\?')
        Assert-True "[$sh] the card's Reply: slot carries the reply" ($after -match '(?m)^Reply: Done in abc1234\.$')
        Assert-True "[$sh] the card's Status: line carries the status" ($after -match '(?m)^Status: fixed$' -and $after -notmatch '(?m)^Status: active$')
        Assert-True "[$sh] the card says it recorded the reply" ($ok.Output -match 'Recorded in US-119-import-flow\.prompt\.md')
        # A pull request no card names, run outside a git repository: the branch lookup fails and is a handled case.
        $noRepo = Join-Path ([System.IO.Path]::GetTempPath()) "exitcode-norepo-$([guid]::NewGuid())"
        New-Item -ItemType Directory -Path $noRepo -Force | Out-Null
        $noRepoQ = $noRepo -replace "'", "''"
        $nr = Invoke-ChildRun "$tier1Env`n$replyStub`nSet-Location -LiteralPath '$noRepoQ'`n${cfgPrefix}ReplyPR 9999 777 -Reply 'Done.' -Status fixed$replyTail" -Environment @{ PROMPTS_ROOT = $replyHub } -Shell $sh
        Remove-Item $noRepo -Recurse -Force -ErrorAction SilentlyContinue
        Assert-True "[$sh] ReplyPR for a pull request no card names, outside a git repository: posted, exit 0, no Error:" ($nr.ExitCode -eq 0 -and $nr.Output -match 'LASTEXITCODE=0' -and $nr.Output -match 'no card in current/ names PR #9999' -and $nr.Output -notmatch '(?m)^Error: ' -and $nr.Output -notmatch 'exit code') $nr.Output
    }
    # -Comment, typed: a thread that appears in two rounds, the reply stamped into the named block.
    & {
        $roundsCard = {
            param($eol, $round2Lines = @('Reply: ', 'Posted: '))
            (@('# US-119: Import flow', '',
                'PR URL: https://dev.azure.com/YOUR-ADO-ORG/YourProject/_git/your-repo/pullrequest/4242', '',
                '## PR Review Comments (PR 4242)', '',
                '### Comment 1 (Thread 777)', 'Comment: round one', 'Reply: ', 'Posted: ', 'Status: active', '', '---', '',
                '### Comment 2 (Thread 777)', 'Comment: round two') + @($round2Lines) + @('Status: active', '', '---', '',
                '### Comment 3 (Thread 888)', 'Comment: elsewhere', 'Reply: ', 'Posted: ', 'Status: active', '') -join $eol)
        }
        foreach ($sh in $shells) {
            foreach ($eol in @("`n", "`r`n")) {
                $eolName = if ($eol -eq "`n") { 'LF' } else { 'CRLF' }
                $before = & $roundsCard $eol
                [System.IO.File]::WriteAllText($replyCardPath, $before)
                $ok = Invoke-ChildRun "$tier1Env`n$replyStub`n${cfgPrefix}ReplyPR 4242 777 -Comment 2 -Reply 'Round two done.' -Status fixed$replyTail" -Environment @{ PROMPTS_ROOT = $replyHub } -Shell $sh
                $after = [System.IO.File]::ReadAllText($replyCardPath)
                $b1 = $after.Substring(0, $after.IndexOf('### Comment 2'))
                $b2 = $after.Substring($after.IndexOf('### Comment 2'), $after.IndexOf('### Comment 3') - $after.IndexOf('### Comment 2'))
                Assert-True "[$sh/$eolName] -Comment 2 exits 0 (got $($ok.ExitCode))" ($ok.ExitCode -eq 0) $ok.Output
                Assert-True "[$sh/$eolName] the reply and status are in Comment 2's block" ($b2 -match 'Reply: Round two done\.' -and $b2 -match 'Status: fixed' -and $b2 -match 'Posted: \d{4}-\d\d-\d\d')
                Assert-True "[$sh/$eolName] Comment 1's block is as it was" ($b1 -ceq $before.Substring(0, $before.IndexOf('### Comment 2')))
                Assert-True "[$sh/$eolName] the card keeps its line endings" ($(if ($eol -eq "`r`n") { ($after -replace "`r`n", '') -notmatch "`n" } else { $after -notmatch "`r" }))
            }
            $before = & $roundsCard "`n"
            $noReplyLine = & $roundsCard "`n" @('Posted: ')
            foreach ($case in @(
                    @{ Name = 'an unknown number'; Args = '-Comment 9'; Card = $before; Pattern = 'does not name a comment of thread 777: the card has no Comment 9\.' },
                    @{ Name = "another thread's number"; Args = '-Comment 3'; Card = $before; Pattern = 'belongs to thread 888' },
                    @{ Name = 'zero'; Args = '-Comment 0'; Card = $before; Pattern = '-Comment 0 is not a comment number\.' },
                    @{ Name = 'a negative number'; Args = '-Comment -1'; Card = $before; Pattern = '-Comment -1 is not a comment number\.' },
                    @{ Name = 'a block with no Reply: line'; Args = '-Comment 2'; Card = $noReplyLine; Pattern = 'Comment 2 \(thread 777\) has no Reply: line' })) {
                [System.IO.File]::WriteAllText($replyCardPath, $case.Card)
                $bad = Invoke-ChildRun "$tier1Env`n$replyStub`n${cfgPrefix}ReplyPR 4242 777 $($case.Args) -Reply 'x'$replyTail" -Environment @{ PROMPTS_ROOT = $replyHub } -Shell $sh
                Assert-True "[$sh] $($case.Name): one Error block, exit 2, nothing posted" ($bad.ExitCode -eq 2 -and (@([regex]::Matches($bad.Output, '(?m)^Error: ')).Count) -eq 1 -and $bad.Output -match $case.Pattern -and $bad.Output -notmatch 'STUB Post') $bad.Output
                Assert-True "[$sh] $($case.Name): the card is unchanged" ([System.IO.File]::ReadAllText($replyCardPath) -ceq $case.Card)
            }
            # A named block already posted: the refusal names the comment.
            $posted = & $roundsCard "`n" @('Reply: done', 'Posted: 2026-12-01')
            [System.IO.File]::WriteAllText($replyCardPath, $posted)
            $again = Invoke-ChildRun "$tier1Env`n$replyStub`n${cfgPrefix}ReplyPR 4242 777 -Comment 2 -Reply 'x'$replyTail" -Environment @{ PROMPTS_ROOT = $replyHub } -Shell $sh
            Assert-True "[$sh] a posted named block: exit 2, names the comment and the day, nothing posted" ($again.ExitCode -eq 2 -and $again.Output -match 'Comment 2 \(thread 777\) was already posted on 2026-12-01\.' -and $again.Output -notmatch 'STUB Post') $again.Output
            # No card names the PR: -Comment cannot be checked, so nothing is posted.
            Remove-Item -LiteralPath $replyCardPath -Force
            $nocard = Invoke-ChildRun "$tier1Env`n$replyStub`n${cfgPrefix}ReplyPR 4242 777 -Comment 2 -Reply 'x'$replyTail" -Environment @{ PROMPTS_ROOT = $replyHub } -Shell $sh
            Assert-True "[$sh] -Comment with no card: one Error block, exit 2, nothing posted" ($nocard.ExitCode -eq 2 -and (@([regex]::Matches($nocard.Output, '(?m)^Error: ')).Count) -eq 1 -and $nocard.Output -match 'No card was found to check -Comment 2 against\.' -and $nocard.Output -notmatch 'STUB Post') $nocard.Output
            # No -Comment: the first open block of the thread, as before.
            [System.IO.File]::WriteAllText($replyCardPath, $before)
            $old = Invoke-ChildRun "$tier1Env`n$replyStub`n${cfgPrefix}ReplyPR 4242 777 -Reply 'Plain.'$replyTail" -Environment @{ PROMPTS_ROOT = $replyHub } -Shell $sh
            $after = [System.IO.File]::ReadAllText($replyCardPath)
            Assert-True "[$sh] no -Comment: the reply is posted and lands in the first open block of the thread" ($old.ExitCode -eq 0 -and $old.Output -match 'STUB Post \S+/threads/777/comments' -and $after.IndexOf('Reply: Plain.') -lt $after.IndexOf('### Comment 2') -and $after.IndexOf('Reply: Plain.') -gt 0) $old.Output
        }
    }
}
catch {
    Assert-True "the ReplyPR cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-Item $replyHub -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host ""

# -- Every script: a red [!] is a refusal written the old way ----------------
# The cases above SAMPLE the contract, and a sample is how CloseWorkItem kept four
# refusals that printed a red [!] line and returned 0 -- the bridge said success
# and the log said ok.
# This SWEEPS: a red "[!]" line in any script under Scripts/ or Config/ is a
# refusal that is not Write-CliError. A yellow [!] is a notice and is allowed.

Write-Host "── No script refuses with a red [!] ───────────────────" -ForegroundColor Cyan

$oldRefusals = @()
foreach ($dir in @('Scripts', 'Config')) {
    foreach ($ps1 in @(Get-ChildItem (Join-Path $pkgRoot $dir) -Filter '*.ps1' -File)) {
        $n = 0
        foreach ($line in [System.IO.File]::ReadAllLines($ps1.FullName)) {
            $n++
            if ($line -match 'Write-Host\s+"\[!\].*-ForegroundColor\s+Red') { $oldRefusals += "$dir/$($ps1.Name):$n" }
        }
    }
}
Assert-True "no red [!] refusal in any script ($($oldRefusals.Count): $($oldRefusals -join ', '))" ($oldRefusals.Count -eq 0)

# And the converted ones, run: each is ONE block and exit 2.
$close = Invoke-ChildRun "$tier1Env`n${cfgPrefix}CloseWorkItem 12345`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
Assert-True "CloseWorkItem with no -Comment: stated, one block, exit 2 (got $($close.ExitCode))" ($close.Output -match 'Error: -Comment is required\.' -and (@([regex]::Matches($close.Output, '(?m)^Error: ')).Count) -eq 1 -and $close.Output -notmatch 'exit code' -and $close.ExitCode -eq 2)
$adoItem = Invoke-ChildRun "$tier1Env`n${cfgPrefix}NewAdoItem -Points -1 -Title x`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
Assert-True "NewAdoItem with bad -Points: stated, one block, exit 2 (got $($adoItem.ExitCode))" ($adoItem.Output -match 'Error: -Points must be a positive number\.' -and (@([regex]::Matches($adoItem.Output, '(?m)^Error: ')).Count) -eq 1 -and $adoItem.ExitCode -eq 2)

Write-Host ""
Write-Host "── A project az rejects is named, never 'exit code 1' ─" -ForegroundColor Cyan
# On the Example org's placeholder project, MyPRs printed "No active
# PRs found." and then the wrapper's reasonless "Error: exit code 1" -- the
# failed `az` call's code leaking out of a script that returned. az is a
# function here: it rejects YourProject the way ADO does and answers [] for
# anything else, so nothing leaves this machine.
$azStub = @'
function global:az {
    if ($args -contains 'YourProject') {
        Write-Error "TF200016: The following project does not exist: YourProject."
        $global:LASTEXITCODE = 1
        return
    }
    $global:LASTEXITCODE = 0
    '[]'
}
function global:Resolve-P20Identity { return 'me@example.com' }
$global:P20Config.Org = 'https://dev.azure.com/SomeOrg'
'@
$onlyPlaceholder = "$azStub`n`$global:P20Config.Projects = @(@{ name = 'YourProject'; repo = 'your-repo' })"
$mixed = "$azStub`n`$global:P20Config.Projects = @(@{ name = 'YourProject'; repo = 'your-repo' }, @{ name = 'RealProject'; repo = 'real-repo' })"

$r = Invoke-ChildRun "$tier1Env`n$onlyPlaceholder`n${cfgPrefix}MyPRs`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
Assert-True "#9: no project answered -- stated, naming the project, exit 2 (got $($r.ExitCode))" ($r.Output -match 'Error: No configured project answered in https://dev.azure.com/SomeOrg \(YourProject\)' -and $r.ExitCode -eq 2)
Assert-True "#9: ...with az's own reason on the project's line" ($r.Output -match "Project 'YourProject' \(repo 'your-repo'\) did not answer.*TF200016")
Assert-True "#9: ...one Error block, no generic 'exit code', no 'No active PRs found.'" ((@([regex]::Matches($r.Output, '(?m)^Error: ')).Count) -eq 1 -and $r.Output -notmatch 'exit code' -and $r.Output -notmatch 'No active PRs found')

$r = Invoke-ChildRun "$tier1Env`n$mixed`n${cfgPrefix}MyPRs`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
Assert-True "#9: one project wrong, one right -- the wrong one is named" ($r.Output -match "Project 'YourProject'.*did not answer")
# A failed read with no PR found anywhere is a failed read, as the agent's /prs
# reads it: the right project answering [] does not make "No active PRs found."
# true. Rows beside a failure still print (Test-MyWork.ps1 holds that row).
Assert-True "#9: ...no PR found anywhere, so a stated refusal naming the wrong one: exit 2, one Error, never 'No active PRs found.' (got $($r.ExitCode))" ($r.Output -match 'Error: Not every configured project answered in https://dev.azure.com/SomeOrg \(YourProject\)' -and (@([regex]::Matches($r.Output, '(?m)^Error: ')).Count) -eq 1 -and $r.Output -notmatch 'No active PRs found' -and $r.ExitCode -eq 2)

# -- az's JSON list is read through a variable, so 5.1 does not see one object --
# Windows PowerShell 5.1 writes a JSON array as ONE object; @($json | ConvertFrom-Json)
# made the whole list one pull request -- which the table hides, but the sort order and the reviewer de-duplication do not. The child is run in pwsh 7 AND, where the machine
# has it, in Windows PowerShell 5.1 -- whichever shell this suite itself runs in.
$prStub = @'
function global:az {
    $global:LASTEXITCODE = 0
    if ($args -contains '--reviewer') {
        if ($env:P20_TEST_ONE_PR) { return '[]' }
        return '[{"pullRequestId":101,"title":"first","creationDate":"2026-10-01T10:00:00Z"},{"pullRequestId":103,"title":"third","creationDate":"2026-10-03T10:00:00Z"}]'
    }
    if ($env:P20_TEST_ONE_PR) { return '[{"pullRequestId":101,"title":"first","creationDate":"2026-10-01T10:00:00Z"}]' }
    return '[{"pullRequestId":101,"title":"first","creationDate":"2026-10-01T10:00:00Z"},{"pullRequestId":102,"title":"second","creationDate":"2026-10-02T10:00:00Z"}]'
}
function global:Resolve-P20Identity { return 'me@example.com' }
$global:P20Config.Org = 'https://dev.azure.com/SomeOrg'
$global:P20Config.Projects = @(@{ name = 'RealProject'; repo = 'real-repo' })
'@
foreach ($shell in @('pwsh', 'powershell')) {
    if (-not (Get-Command $shell -ErrorAction SilentlyContinue)) { continue }
    $r = Invoke-ChildRun "$tier1Env`n$prStub`n${cfgPrefix}MyPRs" -Shell $shell
    $ix = @(101, 102, 103 | ForEach-Object { $r.Output.IndexOf("PR #${_}: ") })
    Assert-True "#186 [$shell]: two lists from az are three links -- 101 once (it is the author's), 102, 103" ((@([regex]::Matches($r.Output, 'PR #\d+: ')).Count) -eq 3 -and ($ix -notcontains -1))
    Assert-True "#186 [$shell]: ...sorted by role then newest first: 102, 101 (author), then 103 (reviewer) -- not one array sorted as one item" ($ix[1] -lt $ix[0] -and $ix[0] -lt $ix[2])
    $r = Invoke-ChildRun "`$env:P20_TEST_ONE_PR = '1'`n$tier1Env`n$prStub`n${cfgPrefix}MyPRs" -Shell $shell
    Assert-True "#186 [$shell]: a one-PR list is still one link" ((@([regex]::Matches($r.Output, 'PR #\d+: ')).Count) -eq 1 -and $r.Output -match 'PR #101: ')
}

$r = Invoke-ChildRun "$tier1Env`n$onlyPlaceholder`n${cfgPrefix}Dashboard`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE"
Assert-True "#9: Dashboard completes and exits 0 when a project does not answer (got $($r.ExitCode))" ($r.Output -match 'Dashboard complete' -and $r.ExitCode -eq 0)
Assert-True "#9: ...with no generic 'exit code' block after it" ($r.Output -notmatch 'exit code \d')
Assert-True "#9: ...and the pipeline section names the project it could not read" ($r.Output -match 'YourProject -- did not answer')

# -- Dashboard reads a pipeline-runs answer by what it is, not by its exit code alone --
# One row per answer az can give with exit 0: nothing, text that is not JSON, a JSON
# object (an error body), an empty list, a list of runs. The first three are a read that
# failed and say so; the last two are a project with no runs and one with runs. A bad
# project is followed by a good one, so each row also proves the run goes on.
$runsStub = @'
function global:az {
    $global:LASTEXITCODE = 0
    if ($args -contains 'pipelines') {
        if ($args -contains 'BadProject') {
            switch ($env:P20_TEST_RUNS) {
                'empty'  { return }
                'text'   { return 'ERROR: not json at all' }
                'object' { return '{"message":"TF400813: not authorized"}' }
                'none'   { return '[]' }
                'runs'   { return '[{"id":7,"definition":{"name":"build-main"},"result":"succeeded","status":"completed","sourceBranch":"refs/heads/main","finishTime":"2026-10-01T10:00:00Z"}]' }
            }
        }
        return '[]'
    }
    '[]'
}
function global:Resolve-P20Identity { return 'me@example.com' }
$global:P20Config.Org = 'https://dev.azure.com/SomeOrg'
$global:P20Config.Projects = @(@{ name = 'BadProject'; repo = 'bad-repo' }, @{ name = 'GoodProject'; repo = 'good-repo' })
'@
$runRows = @(
    @{ Answer = 'empty';  Warns = $true;  Shows = $false }
    @{ Answer = 'text';   Warns = $true;  Shows = $false }
    @{ Answer = 'object'; Warns = $true;  Shows = $false }
    @{ Answer = 'none';   Warns = $false; Shows = $false }
    @{ Answer = 'runs';   Warns = $false; Shows = $true }
)
foreach ($row in $runRows) {
    $r = Invoke-ChildRun "$tier1Env`n$runsStub`n${cfgPrefix}Dashboard`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE" -Environment @{ P20_TEST_RUNS = $row.Answer }
    $warned = $r.Output -match 'BadProject -- did not answer in https://dev.azure.com/SomeOrg; its pipeline runs are not shown\.'
    Assert-True "Dashboard, runs answer '$($row.Answer)': the project is $(if ($row.Warns) { 'named as not answering' } else { 'not named as failing' })" ($warned -eq $row.Warns)
    Assert-True "Dashboard, runs answer '$($row.Answer)': runs $(if ($row.Shows) { 'are' } else { 'are not' }) shown" (($r.Output -match 'build-main') -eq $row.Shows)
    Assert-True "Dashboard, runs answer '$($row.Answer)': no terminating error, completes, exit 0 (got $($r.ExitCode))" ($r.Output -match 'Dashboard complete' -and $r.Output -notmatch 'ConvertFrom-Json|Exception' -and $r.ExitCode -eq 0)
}

# Below Tier 1 the dashboard is the local view, and it asks no tracker: the tier
# is the one $global:P20Env holds. Its error count reads the log the toolkit
# writes, usage.<machine>.log in the log directory.
$dashLog = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-dashlog-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $dashLog -Force | Out-Null
try {
    $recent = (Get-Date).AddHours(-1).ToString('yyyy-MM-ddTHH:mm:ss')
    $old = (Get-Date).AddDays(-3).ToString('yyyy-MM-ddTHH:mm:ss')
    [System.IO.File]::WriteAllText((Join-Path $dashLog 'usage.elsewhere.log'), "$recent`tERR`tme`ttkNewPR`tsomething failed`n$old`tERR`tme`ttkNewPR`tlong ago`n$recent`tCMD`tme`ttkStatus`tran`n")
    $tier2Env = "`$global:P20Env = @{ Tier = 2; OrgStatus = 'local'; ActiveSpace = 'azure-demo'; GitInstalled = `$true; RepoFound = `$true; AzCliInstalled = `$false; AzAuthenticated = `$false; AdoReachable = `$false }"
    $askNothing = "function global:az { 'AZ-WAS-ASKED' }`nfunction global:gh { 'GH-WAS-ASKED' }"
    $r = Invoke-ChildRun "$tier2Env`n$askNothing`n${cfgPrefix}Dashboard`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE" -Environment @{ P20_USAGE_LOG_DIR = $dashLog }
    Assert-True "Dashboard at Tier 2, typed: the local view, exit 0 (got $($r.ExitCode))" ($r.Output -match '\[Local Mode\]' -and $r.Output -match 'ADO unavailable' -and $r.Output -match 'Dashboard complete' -and $r.ExitCode -eq 0)
    Assert-True "...and no tracker is asked" ($r.Output -notmatch 'AZ-WAS-ASKED|GH-WAS-ASKED' -and $r.Output -notmatch '\[Pull Requests\]')
    Assert-True "...and the error count is the log's: one in the last 24 hours, the older one left out" ($r.Output -match '1 error in last 24h')
}
catch {
    Assert-True "the Tier 2 Dashboard cases ran to the end without a terminating error: $($_.Exception.Message)" $false
}
finally { Remove-Item -LiteralPath $dashLog -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host ""

# -- A script run with no module states its reason the module's way -----------
# Run on its own, a script takes Get-CliPrefix and Write-CliError from
# Scripts/Initialize-CliFallbacks.ps1. Each script once carried its own copy, and
# some of the copies stopped recording $global:P20StatedError -- so a refusal
# from one of them printed its sentence and then lost it. Edit-WorkItem.ps1 was
# one; here it is run in a child with no module imported at all, refusing on its
# own parameter check, and the child reads the global back in the same process.

Write-Host "-- A script run on its own records its stated reason --" -ForegroundColor Cyan

$standaloneScript = (Join-Path (Join-Path $pkgRoot 'Scripts') 'Edit-WorkItem.ps1') -replace "'", "''"
$standaloneBody = @"
$($script:scratchHubLine)
$(Get-IsolationLine)
& '$standaloneScript' 42
`$code = `$LASTEXITCODE
Write-Host "STATED=`$global:P20StatedError"
Write-Host "MODULE=`$(@(Get-Module utilities, Prompt20Toolkit).Count)"
exit `$code
"@
$standaloneTmp = [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), "exitcode-standalone-$([guid]::NewGuid()).ps1")
Set-Content -Path $standaloneTmp -Value $standaloneBody -Encoding UTF8
try {
    foreach ($sh in @('pwsh', 'powershell')) {
        if (-not (Get-Command $sh -ErrorAction SilentlyContinue)) { continue }
        $ErrorActionPreference = 'Continue'
        $alone = (& $sh -NoProfile -File $standaloneTmp 2>&1 | ForEach-Object { "$_" }) -join "`n"
        $aloneCode = $LASTEXITCODE
        $ErrorActionPreference = 'Stop'
        Assert-True "[$sh] standalone Edit-WorkItem.ps1 with no edit switch: no module was loaded" ($alone -match '(?m)^MODULE=0\s*$')
        Assert-True "[$sh] ...it refuses with exit 2 (got $aloneCode)" ($aloneCode -eq 2)
        Assert-True "[$sh] ...in one Error: block with its Hint:" ((@([regex]::Matches($alone, '(?m)^Error: ')).Count) -eq 1 -and $alone -match '(?m)^Error: Nothing to change: no edit switch was given\.' -and $alone -match '(?m)^Hint:  Pass at least one of -Title')
        Assert-True "[$sh] ...and `$global:P20StatedError carries the sentence" ($alone -match '(?m)^STATED=Nothing to change: no edit switch was given\.\s*$')
    }
}
catch {
    Assert-True "the standalone cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}
finally { Remove-Item $standaloneTmp -Force -ErrorAction SilentlyContinue }

# -- A message or a hint may run to several lines, indented under its label ---
# Write-CliError prints a one-line message and a one-line hint exactly as it
# always has; one with newlines prints ONE label and each further line indented
# seven spaces, under the text. The stated reason ($global:P20StatedError, the
# log's ERR line, the sentence a non-interactive caller is handed) is the
# message's FIRST line: the sentence, not the cause under it. The module's copy
# and the fallback a script takes with no module loaded print the same bytes
# for every shape.

Write-Host "-- A message or a hint may run to several lines --" -ForegroundColor Cyan

$fallbackPath = (Join-Path (Join-Path $pkgRoot 'Scripts') 'Initialize-CliFallbacks.ps1') -replace "'", "''"
$hintProbe = @'
function Show-HintProbe([string]$Tag, [string]$Hint, [string]$Message = 'the probe refused.') {
    $global:P20StatedError = $null
    $rec = @(Write-CliError -Message $Message -Hint $Hint 6>&1 | ForEach-Object { "$_" })
    foreach ($l in $rec) { Write-Output "$Tag|$l" }
    Write-Output "$Tag|STATED=$global:P20StatedError"
}
Show-HintProbe 'ONE' 'zzArchive -List shows the candidates.'
Show-HintProbe 'MANY' ("First line of the hint:`n  https://example.test/org`nLast line.")
Show-HintProbe 'CRLF' ("First line.`r`nSecond line.")
Show-HintProbe 'MSG' 'Run the fix.' ("The probe refused.`nBecause of the cause.")
Show-HintProbe 'MSGCRLF' '' ("The probe refused.`r`nBecause of the cause.`r`n  And its detail.")
'@
$hintExpected = @{
    ONE     = @('Error: the probe refused.', 'Hint:  zzArchive -List shows the candidates.', 'STATED=the probe refused.')
    MANY    = @('Error: the probe refused.', 'Hint:  First line of the hint:', '         https://example.test/org', '       Last line.', 'STATED=the probe refused.')
    CRLF    = @('Error: the probe refused.', 'Hint:  First line.', '       Second line.', 'STATED=the probe refused.')
    MSG     = @('Error: The probe refused.', '       Because of the cause.', 'Hint:  Run the fix.', 'STATED=The probe refused.')
    MSGCRLF = @('Error: The probe refused.', '       Because of the cause.', '         And its detail.', 'STATED=The probe refused.')
}
try {
    $moduleRun = Invoke-ChildRun "$hintProbe`nWrite-Output ""FROM=`$((Get-Command Write-CliError).Module.Name)"""
    $fallbackTmp = [System.IO.Path]::Combine([System.IO.Path]::GetTempPath(), "exitcode-hint-$([guid]::NewGuid()).ps1")
    Set-Content -Path $fallbackTmp -Encoding UTF8 -Value @"
$($script:scratchHubLine)
$(Get-IsolationLine)
. '$fallbackPath'
$hintProbe
Write-Output "MODULE=`$(@(Get-Module utilities, Prompt20Toolkit).Count)"
"@
    try {
        # In the host this suite runs in, so under 5.1 the fallback renders on 5.1.
        $fallbackOut = (Invoke-P20TestHost -File $fallbackTmp | ForEach-Object { "$_" }) -join "`n"
    }
    finally { Remove-Item $fallbackTmp -Force -ErrorAction SilentlyContinue }

    Assert-True 'the module copy answered (Write-CliError came from the module)' ($moduleRun.Output -match '(?m)^FROM=utilities\s*$') $moduleRun.Output
    Assert-True 'the fallback copy answered (no module was loaded)' ($fallbackOut -match '(?m)^MODULE=0\s*$') $fallbackOut
    foreach ($copy in @(@{ Name = 'module'; Out = $moduleRun.Output }, @{ Name = 'fallback'; Out = $fallbackOut })) {
        foreach ($tag in @('ONE', 'MANY', 'CRLF', 'MSG', 'MSGCRLF')) {
            $got = @($copy.Out -split "`r?`n" | Where-Object { $_.StartsWith("$tag|") } | ForEach-Object { $_.Substring($tag.Length + 1) })
            $want = $hintExpected[$tag]
            Assert-True "[$($copy.Name)] Write-CliError, $($tag): prints exactly the expected lines, and the stated reason is the message's first line" (($got -join "`n") -ceq ($want -join "`n")) ("got:`n" + ($got -join "`n"))
        }
        Assert-True "[$($copy.Name)] a multi-line hint carries one Hint: label" (@($copy.Out -split "`r?`n" | Where-Object { $_ -like 'MANY|Hint:*' }).Count -eq 1) $copy.Out
        Assert-True "[$($copy.Name)] a multi-line message carries one Error: label" (@($copy.Out -split "`r?`n" | Where-Object { $_ -like 'MSG|Error:*' }).Count -eq 1) $copy.Out
    }
    $pick = { param($text) @($text -split "`r?`n" | Where-Object { $_ -match '^(ONE|MANY|CRLF|MSG|MSGCRLF)\|' }) -join "`n" }
    Assert-True 'the module copy and the fallback copy print the same bytes for every message and hint' ((& $pick $moduleRun.Output) -ceq (& $pick $fallbackOut)) ''

    # Through the guard: the log's ERR line and the re-raise a non-interactive
    # caller reads carry the first line, never the cause under it.
    $multiProbe = Join-Path $script:probeDir 'stated-multi.ps1'
    Set-Content -Path $multiProbe -Encoding UTF8 -Value @'
Write-CliError -Message "the card is not in current/.`nThe cause, on a line of its own." -Hint 'zzArchive -List shows the candidates.'
exit 2
'@
    $multiLog = Join-Path ([System.IO.Path]::GetTempPath()) "guard-log-$([guid]::NewGuid())"
    New-Item -ItemType Directory -Path $multiLog -Force | Out-Null
    try {
        $multi = Invoke-Guard $multiProbe -Environment @{ P20_USAGE_LOG_DIR = $multiLog }
        $logText = ''
        foreach ($f in @(Get-ChildItem -Path $multiLog -Filter 'usage.*.log' -ErrorAction SilentlyContinue)) { $logText += [System.IO.File]::ReadAllText($f.FullName) }
        $errLines = @($logText -split "`n" | Where-Object { $_ -match "`tERR`t" })
        Assert-True 'a multi-line stated refusal exits 2 with one Error: and the cause indented under it' ($multi.ExitCode -eq 2 -and (@([regex]::Matches($multi.Output, '(?m)^Error: ')).Count) -eq 1 -and $multi.Output -match '(?m)^Error: the card is not in current/\.\r?\n {7}The cause, on a line of its own\.') $multi.Output
        Assert-True "a multi-line stated refusal's ERR line carries the first line, and not the cause" ($errLines.Count -eq 1 -and $errLines[0] -match "`tthe card is not in current/\.\s*$" -and $logText -notmatch 'The cause') $logText
    }
    finally { Remove-Item $multiLog -Recurse -Force -ErrorAction SilentlyContinue }
    $multiBridged = Invoke-Guard $multiProbe -Environment @{ TOOLKIT_QUIET_STARTUP = '1' }
    Assert-True 'a multi-line stated refusal is re-raised for a non-interactive caller with its first line' ($multiBridged.ExitCode -ne 0 -and $multiBridged.Output -match 'the card is not in current/') $multiBridged.Output

    # The wrapper's own writer follows the same rule: it prints the whole message,
    # and the log and the re-raise carry the first line only.
    $wrapProbe = @"
`$m = Get-Module | Where-Object { `$_.Path -eq '$modPath' } | Select-Object -First 1
`$msg = if (`$env:WRAP_SINGLE) { 'the wrapper refused.' } else { "the wrapper refused.`nThe cause, on a line of its own." }
try { & `$m { param(`$t) Write-WrapperRefusal -Name 'zzWrap' -Message `$t -Hint 'zzHelp shows usage.' } `$msg } catch { Write-Host "RAISED=[`$(`$_.Exception.Message)]" }
Write-Host "LASTEXITCODE=`$LASTEXITCODE"
"@
    foreach ($variant in @('multi', 'single')) {
        $wrapLog = Join-Path ([System.IO.Path]::GetTempPath()) "wrap-log-$([guid]::NewGuid())"
        New-Item -ItemType Directory -Path $wrapLog -Force | Out-Null
        try {
            $wenv = @{ P20_USAGE_LOG_DIR = $wrapLog; TOOLKIT_QUIET_STARTUP = '1' }
            if ($variant -eq 'single') { $wenv.WRAP_SINGLE = '1' }
            $wrapped = Invoke-ChildRun $wrapProbe -Environment $wenv
            $logText = ''
            foreach ($f in @(Get-ChildItem -Path $wrapLog -Filter 'usage.*.log' -ErrorAction SilentlyContinue)) { $logText += [System.IO.File]::ReadAllText($f.FullName) }
            $errLines = @($logText -split "`n" | Where-Object { $_.Trim() })
            Assert-True "a $variant-line wrapper refusal exits 2" ($wrapped.Output -match 'LASTEXITCODE=2') $wrapped.Output
            Assert-True "a $variant-line wrapper refusal's usage-log entry is one line carrying the sentence" ($errLines.Count -eq 1 -and $errLines[0] -match "`tERR`t" -and $errLines[0] -match "`tzzWrap`tthe wrapper refused\.\s*$") $logText
            Assert-True "a $variant-line wrapper refusal is re-raised with the sentence alone" ($wrapped.Output -match '(?m)^RAISED=\[the wrapper refused\.\]\s*$') $wrapped.Output
            if ($variant -eq 'multi') {
                Assert-True 'a multi-line wrapper refusal prints one Error: label with the cause indented under it' ((@([regex]::Matches($wrapped.Output, '(?m)^Error: ')).Count) -eq 1 -and $wrapped.Output -match '(?m)^Error: the wrapper refused\.\r?\n {7}The cause, on a line of its own\.') $wrapped.Output
                Assert-True 'a multi-line wrapper refusal keeps the cause out of the log and the re-raise' ($logText -notmatch 'The cause' -and $wrapped.Output -notmatch 'RAISED=\[[^\]]*The cause') $logText
            }
            else {
                Assert-True 'a single-line wrapper refusal prints as before' ($wrapped.Output -match '(?m)^Error: the wrapper refused\.\s*$' -and $wrapped.Output -match '(?m)^Hint:\s+zzHelp shows usage\.') $wrapped.Output
            }
        }
        finally { Remove-Item $wrapLog -Recurse -Force -ErrorAction SilentlyContinue }
    }

    # A message whose first line is empty or blank has no sentence of its own: the
    # wrapper's writer states what the guard states for a script (the same fallback),
    # and the log and the re-raise carry that one sentence.
    $blankProbe = Join-Path $script:probeDir 'stated-blank.ps1'
    Set-Content -Path $blankProbe -Encoding UTF8 -Value @'
Write-CliError -Message "`nthe cause only."
exit 2
'@
    $blankWrap = @"
`$m = Get-Module | Where-Object { `$_.Path -eq '$modPath' } | Select-Object -First 1
`$msg = "`$env:WRAP_FIRST`nthe cause only."
try { & `$m { param(`$t) Write-WrapperRefusal -Name 'zzProbe' -Message `$t } `$msg } catch { Write-Host "RAISED=[`$(`$_.Exception.Message)]" }
Write-Host "LASTEXITCODE=`$LASTEXITCODE"
"@
    foreach ($first in @('', '  ')) {
        $label = if ($first) { 'whitespace-only' } else { 'empty' }
        $blankLog = Join-Path ([System.IO.Path]::GetTempPath()) "blank-log-$([guid]::NewGuid())"
        New-Item -ItemType Directory -Path $blankLog -Force | Out-Null
        try {
            $benv = @{ P20_USAGE_LOG_DIR = $blankLog; TOOLKIT_QUIET_STARTUP = '1'; WRAP_FIRST = $first }
            $bw = Invoke-ChildRun $blankWrap -Environment $benv
            $wLog = ''
            foreach ($f in @(Get-ChildItem -Path $blankLog -Filter 'usage.*.log' -ErrorAction SilentlyContinue)) { $wLog += [System.IO.File]::ReadAllText($f.FullName) }
            $wLines = @($wLog -split "`n" | Where-Object { $_.Trim() })
            Assert-True "a wrapper refusal with an $label first line exits 2 with one Error: block" ($bw.Output -match 'LASTEXITCODE=2' -and (@([regex]::Matches($bw.Output, '(?m)^Error: ')).Count) -eq 1) $bw.Output
            # The script path, for the same first line, is the reference.
            Remove-Item (Join-Path $blankLog '*') -Force -ErrorAction SilentlyContinue
            Set-Content -Path $blankProbe -Encoding UTF8 -Value "Write-CliError -Message `"$first``nthe cause only.`"`nexit 2"
            $bs = Invoke-Guard $blankProbe -Environment @{ P20_USAGE_LOG_DIR = $blankLog; TOOLKIT_QUIET_STARTUP = '1' }
            $sLog = ''
            foreach ($f in @(Get-ChildItem -Path $blankLog -Filter 'usage.*.log' -ErrorAction SilentlyContinue)) { $sLog += [System.IO.File]::ReadAllText($f.FullName) }
            $sLines = @($sLog -split "`n" | Where-Object { $_.Trim() })
            $detail = { param($l) ($l -split "`t")[-1].Trim() }
            Assert-True "an $label first line: one ERR line in the log, same sentence as a script's refusal" ($wLines.Count -eq 1 -and $sLines.Count -eq 1 -and (& $detail $wLines[0]) -ceq (& $detail $sLines[0]) -and (& $detail $wLines[0]) -ne 'the cause only.') "wrapper: $wLog`nscript: $sLog"
            $raised = [regex]::Match($bw.Output, '(?m)^RAISED=\[(.*)\]\s*$').Groups[1].Value
            Assert-True "an $label first line: the re-raise carries the logged sentence" ($raised.Trim() -ceq (& $detail $wLines[0])) $bw.Output
        }
        finally { Remove-Item $blankLog -Recurse -Force -ErrorAction SilentlyContinue }
    }
}
catch {
    Assert-True "the multi-line hint cases ran to the end without a terminating error -- $($_.Exception.Message)" $false
}

# -- Scripts that refuse are reached through the guard ------------------------
# ThreadHash and SwitchSpace used to run their script bare: the refusal printed,
# nothing was logged, a terminal run could still read exit 2 but the bridge
# (which exits on whether the FUNCTION threw) reported success, and SwitchSpace
# of a Space that does not exist printed a notice and returned 0. Each case runs
# a terminal call (exit 2, one Error block, one ERR line in the usage log) and a
# bridge-style call (TOOLKIT_QUIET_STARTUP: a throw carrying the sentence).

Write-Host "-- ThreadHash and SwitchSpace refuse through the guard --" -ForegroundColor Cyan

$guardCases = @(
    @{ Verb = 'ThreadHash'; Call = "${cfgPrefix}ThreadHash -File __no-such-card__.prompt.md -Hash deadbee"; Sentence = 'No card matching' },
    @{ Verb = 'SwitchSpace'; Call = "${cfgPrefix}SwitchSpace nope"; Sentence = 'Unknown Space: nope' }
)
foreach ($case in $guardCases) {
    foreach ($shell in @('pwsh', 'powershell')) {
        if ($shell -eq 'powershell' -and -not (Get-Command powershell.exe -ErrorAction SilentlyContinue)) { continue }
        $logDir = Join-Path ([System.IO.Path]::GetTempPath()) "guard-log-$([guid]::NewGuid())"
        New-Item -ItemType Directory -Path $logDir -Force | Out-Null
        try {
            $term = Invoke-ChildRun "$($case.Call)`n'LASTEXITCODE=' + `$LASTEXITCODE`nexit `$LASTEXITCODE" -Environment @{ P20_USAGE_LOG_DIR = $logDir } -Shell $shell
            $logText = ''
            foreach ($f in @(Get-ChildItem -Path $logDir -Filter 'usage.*.log' -ErrorAction SilentlyContinue)) { $logText += [System.IO.File]::ReadAllText($f.FullName) }
            $errLines = @($logText -split "`n" | Where-Object { $_ -match "`tERR`t" })
            $cmdLines = @($logText -split "`n" | Where-Object { $_ -match "`tCMD`t" })
            Assert-True "$($case.Verb) [$shell]: a terminal run exits 2 (got $($term.ExitCode))" ($term.ExitCode -eq 2 -and $term.Output -match 'LASTEXITCODE=2')
            Assert-True "$($case.Verb) [$shell]: one Error block, no generic 'exit code'" ((@([regex]::Matches($term.Output, '(?m)^Error: ')).Count) -eq 1 -and $term.Output -match $case.Sentence -and $term.Output -notmatch 'exit code')
            Assert-True "$($case.Verb) [$shell]: exactly one ERR line in the usage log, naming the verb, and no CMD line" ($errLines.Count -eq 1 -and $errLines[0] -match "$($case.Verb)" -and $cmdLines.Count -eq 0) $logText
        }
        finally { Remove-Item $logDir -Recurse -Force -ErrorAction SilentlyContinue }
    }
    $bridged = Invoke-ChildRun "$($case.Call)`nexit 0" -Environment @{ TOOLKIT_QUIET_STARTUP = '1' }
    Assert-True "$($case.Verb): a non-interactive caller sees a failure (got $($bridged.ExitCode))" ($bridged.ExitCode -ne 0)
    Assert-True "$($case.Verb): and is handed the sentence" ($bridged.Output -match $case.Sentence)
}

Write-Host ""

# ── A number a person types is checked by the wrapper ───────────────────────
# A [int] or [long] wrapper parameter handed 'abc' fails at binding: one raw red
# line, nothing logged, $LASTEXITCODE 0, and through the bridge the .NET message.
# A wrapper takes the number as a [string] and Resolve-P20NumberArguments checks it
# (AGENTS.md, "The refusal contract"). Every row is typed as the verb, in a fresh
# shell. The fifteen parameters a person types, each by the line that types it.

Write-Host "── A mistyped number states one refusal and exits 2 ───" -ForegroundColor Cyan

$numberRows = @(
    @{ Id = 'CloseItem Id'; Param = 'Id';        Call = 'CloseItem {0}';                  Noun = 'an item number';        Label = '<Id>';       Bound = ''; Type = 'Int64' }
    @{ Id = 'EditItem Id'; Param = 'Id';         Call = 'EditItem {0}';                   Noun = 'an item number';        Label = '<id>';       Bound = ' of 1 or more'; Type = 'Int64' }
    @{ Id = 'AddPRReview PrId'; Param = 'PullRequestId';    Call = 'AddPRReview {0}';                Noun = 'a pull request number'; Label = '<PrId>';     Bound = ''; Type = 'Int32' }
    @{ Id = 'GetPRComments PrId'; Param = 'PullRequestId';  Call = 'GetPRComments {0}';              Noun = 'a pull request number'; Label = '<PrId>';     Bound = ''; Type = 'Int32' }
    @{ Id = 'ReplyPR PrId'; Param = 'PullRequestId';        Call = 'ReplyPR {0} 5';                  Noun = 'a pull request number'; Label = '<PrId>';     Bound = ''; Type = 'Int32' }
    @{ Id = 'ReplyPR ThreadId'; Param = 'ThreadId';    Call = 'ReplyPR 5 {0}';                  Noun = 'a thread id';           Label = '<ThreadId>'; Bound = ''; Type = 'Int64' }
    @{ Id = 'ReplyPR Comment'; Param = 'Comment';     Call = 'ReplyPR 5 6 -Comment {0}';       Noun = 'a comment number';      Label = '-Comment';   Bound = ' of 1 or more'; Type = 'Int32' }
    @{ Id = 'LogPeerReview PrId'; Param = 'PullRequestId';  Call = 'Write-P20PeerReviewLog {0}';            Noun = 'a pull request number'; Label = '<PullRequestId>'; Bound = ''; Type = 'Int32'; Growth = $true }
    @{ Id = 'Land Pr'; Param = 'Pr';             Call = 'Land K7M2 -Pr {0}';              Noun = 'a pull request number'; Label = '-Pr';        Bound = ''; Type = 'Int32' }
    @{ Id = 'Log Days'; Param = 'Days';            Call = 'Log -Days {0}';                  Noun = 'a number of days';      Label = '-Days';      Bound = ''; Type = 'Int32' }
    @{ Id = 'Log Count'; Param = 'Count';           Call = 'Log -Count {0}';                 Noun = 'a number of lines';     Label = '-Count';     Bound = ''; Type = 'Int32' }
    @{ Id = 'Agent Port'; Param = 'Port';          Call = 'Agent -Port {0}';                Noun = 'a port';                Label = '-Port';      Bound = ''; Type = 'Int32' }
    @{ Id = 'NewItem Parent'; Param = 'Parent';      Call = 'NewItem -Title x -Parent {0}';   Noun = 'an item number';        Label = '-Parent';    Bound = ''; Type = 'Int64' }
    @{ Id = 'NewItem Priority'; Param = 'Priority';    Call = 'NewItem -Title x -Priority {0}'; Noun = 'a priority';            Label = '-Priority';  Bound = ''; Type = 'Int32' }
    @{ Id = 'NewItem Points'; Param = 'Points';      Call = 'NewItem -Title x -Points {0}';   Noun = 'a number of points';    Label = '-Points';    Bound = ' of 0 or more'; Type = 'Int32' }
)
Assert-True "the table holds the fifteen numbers a person types" ($numberRows.Count -eq 15)

# A growth wrapper is defined by the loader only where the module is on, and has
# no alias without it; the child loads its file into the module's own scope, the way
# the loader does, and types the function.
$numberHead = @"
`$m = Get-Module | Where-Object { `$_.Path -eq '$modPath' } | Select-Object -First 1
& `$m { . '$((Join-Path $pkgRoot 'Config/growth.commands.ps1') -replace "'", "''")' }
"@

$numShells = @('pwsh')
if (Get-Command powershell.exe -ErrorAction SilentlyContinue) { $numShells += 'powershell' }
$refuseByShell = @{}
foreach ($sh in $numShells) {
    $badValues = @('abc', '99999999999999999999')
    $refuseBody = $numberHead
    foreach ($row in $numberRows) {
        foreach ($bad in $badValues) {
            $call = $(if ($row.Growth) { '' } else { $cfgPrefix }) + ($row.Call -f $bad)
            $refuseBody += "`nWrite-Host 'ROW|$($row.Id)|$bad'`n`$global:LASTEXITCODE = 0`n$call`nWrite-Host ('RC=' + `$LASTEXITCODE)`nWrite-Host 'END'"
        }
    }
    $refuseRun = Invoke-ChildRun $refuseBody -Shell $sh
    $refuseBlocks = @{}
    $refuseByShell[$sh] = $refuseBlocks
    foreach ($m in [regex]::Matches($refuseRun.Output, '(?s)ROW\|([^|]+)\|(\S+)\r?\n(.*?)\r?\nEND')) {
        $refuseBlocks["$($m.Groups[1].Value)|$($m.Groups[2].Value)"] = $m.Groups[3].Value
    }
    foreach ($row in $numberRows) {
        foreach ($bad in $badValues) {
            $text = [string]$refuseBlocks["$($row.Id)|$bad"]
            $errors = @([regex]::Matches($text, '(?m)^Error: '))
            $hintLine = "Hint:  $($row.Label) takes a whole number$($row.Bound) -- for example "
            Assert-True "[$sh] $($row.Id) '$bad': one Error: line names the value and the noun" ($errors.Count -eq 1 -and $text.Contains("Error: '$bad' is not $($row.Noun).")) $text
            Assert-True "[$sh] $($row.Id) '$bad': one Hint: line says what the parameter takes" (@([regex]::Matches($text, '(?m)^Hint: ')).Count -eq 1 -and $text.Contains($hintLine)) $text
            Assert-True "[$sh] $($row.Id) '$bad': exits 2, and prints no raw binding error" ($text -match 'RC=2' -and $text -notmatch 'Cannot process argument|Cannot convert|exit code') $text
            Assert-True "[$sh] $($row.Id) '$bad': the hint never names the type's maximum" ($text -notmatch '2147483647|9223372036854775807|2,147') $text
        }
    }
    $refuseLog = Invoke-ChildRun "$numberHead`n${cfgPrefix}Log -Days abc`nClose-P20WorkItem abc`n${cfgPrefix}Log -Errors -Count 3" -Shell $sh
    Assert-True "[$sh] a refusal is logged as ERR with the stated sentence" ($refuseLog.Output -match "ERR\s+${cfgPrefix}Log\s+'abc' is not a number of days\.") $refuseLog.Output
    Assert-True "[$sh] a refusal reached by function name logs the prefixed verb" ($refuseLog.Output -match "ERR\s+${cfgPrefix}CloseItem\s+'abc' is not an item number\.") $refuseLog.Output

    # A non-interactive caller (the bridge) is handed the sentence as a failure.
    $bridgedNumbers = Invoke-ChildRun "$numberHead`n${cfgPrefix}GetPRComments abc`nexit 0" -Environment @{ TOOLKIT_QUIET_STARTUP = '1' } -Shell $sh
    Assert-True "[$sh] a non-interactive caller sees a mistyped number as a failure" ($bridgedNumbers.ExitCode -ne 0)
    Assert-True "[$sh] and is handed the stated sentence, not the .NET one" ($bridgedNumbers.Output -match "'abc' is not a pull request number" -and $bridgedNumbers.Output -notmatch 'Cannot process argument transformation')

    Write-Host ""
    Write-Host "── What bound before binds the same ───────────────────" -ForegroundColor Cyan

    # Each value converts as a typed [int] or [long] parameter converted it, which is the
    # reference run in the same child; the wrapper's own run is stubbed at the guard so
    # what the script would be handed is echoed: parameter, type and value. -5 is a number that
    # bound and is still the script's to judge.
    $goodValues = @(' 5 ', '0x10', '+5', '3.5', '-5')
$stub = @'
& $m { function script:Invoke-ToolkitScript { param($Path, $Parameters, $Name, $Prefix, $Detail, [switch]$NoSuccessLog)
    foreach ($k in @($Parameters.Keys)) { Write-Host ('ECHO|' + $k + '|' + $Parameters[$k].GetType().Name + '|' + $Parameters[$k]) } } }
function Get-Reference { param([string]$Type, [string]$Value)
    if ($Type -eq 'Int64') { & { param([long]$V) $V } $Value } else { & { param([int]$V) $V } $Value } }
'@
    $bindBody = "$tier1Env`n`$env:ANTHROPIC_API_KEY = 'unused-stubbed'`n$numberHead`n$stub"
    foreach ($row in $numberRows) {
        if ($row.Id -eq 'Agent Port') { continue }
        foreach ($good in $goodValues) {
            $call = $(if ($row.Growth) { '' } else { $cfgPrefix }) + ($row.Call -f ("'" + $good + "'"))
            $bindBody += "`nWrite-Host 'ROW|$($row.Id)|$good'`n$call`nWrite-Host 'END'"
            $bindBody += "`nWrite-Host ('REF|$($row.Id)|$good|' + (Get-Reference '$($row.Type)' '$good'))"
        }
    }
    $bindRun = Invoke-ChildRun $bindBody -Shell $sh
    $bindRefs = @{}
    foreach ($m in [regex]::Matches($bindRun.Output, '(?m)^REF\|([^|]+)\|([^|]*)\|(.*)\r?$')) { $bindRefs["$($m.Groups[1].Value)|$($m.Groups[2].Value)"] = $m.Groups[3].Value }
    $bindBlocks = @{}
    foreach ($m in [regex]::Matches($bindRun.Output, '(?s)ROW\|([^|]+)\|([^\r\n]*)\r?\n(.*?)\r?\nEND')) { $bindBlocks["$($m.Groups[1].Value)|$($m.Groups[2].Value)"] = $m.Groups[3].Value }
    foreach ($row in $numberRows) {
        if ($row.Id -eq 'Agent Port') { continue }
        foreach ($good in $goodValues) {
            $key = "$($row.Id)|$good"
            $want = "$($bindRefs[$key])"
            $text = [string]$bindBlocks[$key]
            # The parameter's own name is the one echoed whose value is the number.
            $echoes = @([regex]::Matches($text, "(?m)^ECHO\|$($row.Param)\|$($row.Type)\|(.*?)\r?$") | ForEach-Object { $_.Groups[1].Value })
            Assert-True "[$sh] $($row.Id) '$good' reaches the script as $($row.Type) $want, as it bound before" ($want -ne '' -and $echoes -contains $want) "reference [$want]; echoed [$($echoes -join ',')]; $text"
        }
    }
    # Agent -Port has no guard to stub (it starts the script itself), so the helper is asked directly.
    # -5 bound before and is the script's to judge for every other row; a port is bounded, so it is tried below.
    $portGood = @($goodValues | Where-Object { $_ -ne '-5' })
    $portBody = "$numberHead`n"
    foreach ($good in $portGood) {
        $portBody += "`n`$h = @{ Port = '$good' }; `$ok = & `$m { param(`$h) Resolve-P20NumberArguments `$h 'Agent' }  `$h`nWrite-Host ('PORT|$good|' + `$ok + '|' + `$h['Port'].GetType().Name + '|' + `$h['Port'])"
    }
    $portRun = Invoke-ChildRun $portBody -Shell $sh
    foreach ($good in $portGood) {
        $want = [string]([int]$good)
        Assert-True "[$sh] Agent Port '$good' converts as an [int] parameter did ($want)" ($portRun.Output -match [regex]::Escape("PORT|$good|True|Int32|$want")) $portRun.Output
    }
}

Write-Host ""
foreach ($sh in $numShells) {
    Write-Host "── A port outside 1 to 65535 is refused before the agent starts ──" -ForegroundColor Cyan
    # A refusal is typed as the verb (it never reaches the script); an accepted value is asked
    # of the helper, so no agent is started.
    $portCases = @(
        @{ V = '0'; Ok = $false }, @{ V = '-1'; Ok = $false }, @{ V = '65536'; Ok = $false }, @{ V = '70000'; Ok = $false },
        @{ V = '1'; Ok = $true }, @{ V = '65535'; Ok = $true }, @{ V = '4100'; Ok = $true })
    $rangeBody = $numberHead
    foreach ($c in $portCases) {
        if ($c.Ok) {
            $rangeBody += "`nWrite-Host 'ROW|$($c.V)|-'`n`$h = @{ Port = '$($c.V)' }; `$ok = & `$m { param(`$h) Resolve-P20NumberArguments `$h 'Agent' } `$h`nWrite-Host ('OK=' + `$ok + '|' + `$h['Port'])`nWrite-Host 'END'"
        }
        else {
            $rangeBody += "`nWrite-Host 'ROW|$($c.V)|-'`n`$global:LASTEXITCODE = 0`n${cfgPrefix}Agent -Port $($c.V)`nWrite-Host ('RC=' + `$LASTEXITCODE)`nWrite-Host 'END'"
        }
    }
    $rangeRun = Invoke-ChildRun $rangeBody -Shell $sh
    $rangeBlocks = @{}
    foreach ($m in [regex]::Matches($rangeRun.Output, '(?s)ROW\|([^|]+)\|-\r?\n(.*?)\r?\nEND')) { $rangeBlocks[$m.Groups[1].Value] = $m.Groups[2].Value }
    foreach ($c in $portCases) {
        $text = [string]$rangeBlocks[$c.V]
        if ($c.Ok) {
            Assert-True "[$sh] Agent -Port $($c.V): accepted, and handed on as the number" ($text -match "OK=True\|$([regex]::Escape($c.V))") $text
        }
        else {
            Assert-True "[$sh] Agent -Port $($c.V): refused with one Error and one Hint, exit 2" (
                $text.Contains("Error: '$($c.V)' is not a port.") -and
                $text.Contains('Hint:  -Port takes a whole number from 1 to 65535 -- for example -Port 4100.') -and
                @([regex]::Matches($text, '(?m)^Error: ')).Count -eq 1 -and @([regex]::Matches($text, '(?m)^Hint: ')).Count -eq 1 -and
                $text -match 'RC=2') $text
        }
    }
    # The wrapper's own range check, proved apart from the script's identical block: the helper
    # is asked directly, and a non-interactive caller is handed a throw (the bridge reads it).
    $helperBody = $numberHead
    foreach ($v in @('0', '65536', '1', '65535')) {
        $helperBody += "`n`$h = @{ Port = '$v' }; `$ok = & `$m { param(`$h) Resolve-P20NumberArguments `$h 'Agent' } `$h`nWrite-Host ('HELPER|$v|' + `$ok + '|' + `$h['Port'].GetType().Name + '|' + `$h['Port'])"
    }
    foreach ($v in @('', '   ')) {
        $helperBody += "`n`$h = @{ Port = '$v' }; `$ok = & `$m { param(`$h) Resolve-P20NumberArguments `$h 'Agent' } `$h`nWrite-Host ('BLANK|' + `$ok + '|' + `$h.ContainsKey('Port'))"
    }
    $helperRun = Invoke-ChildRun $helperBody -Shell $sh
    foreach ($v in @('0', '65536')) {
        Assert-True "[$sh] Resolve-P20NumberArguments refuses Agent Port '$v' itself" ($helperRun.Output -match [regex]::Escape("HELPER|$v|False|")) $helperRun.Output
    }
    foreach ($v in @('1', '65535')) {
        Assert-True "[$sh] Resolve-P20NumberArguments accepts Agent Port '$v' as the [int]" ($helperRun.Output -match [regex]::Escape("HELPER|$v|True|Int32|$v")) $helperRun.Output
    }
    Assert-True "[$sh] an empty or blank Agent Port is accepted and not forwarded (the configured port, as before)" (@([regex]::Matches($helperRun.Output, 'BLANK\|True\|False')).Count -eq 2) $helperRun.Output
    foreach ($v in @('0', '70000')) {
        $quiet = Invoke-ChildRun "$numberHead`ntry { ${cfgPrefix}Agent -Port $v; Write-Host 'NOTHROW' } catch { Write-Host ('THREW|' + `$_.Exception.Message) }`nexit 0" -Environment @{ TOOLKIT_QUIET_STARTUP = '1' } -Shell $sh
        Assert-True "[$sh] a non-interactive caller is thrown the stated sentence for Agent -Port $v" ($quiet.Output -match "THREW\|.*'$v' is not a port" -and $quiet.Output -notmatch 'NOTHROW') $quiet.Output
    }
    # An empty or blank -Port meant "the configured port" and still does: -Status only reports.
    foreach ($blank in @("''", "'   '")) {
        $blankRun = Invoke-ChildRun "$numberHead`n`$global:LASTEXITCODE = 0`n${cfgPrefix}Agent -Port $blank -Status`nWrite-Host ('RC=' + `$LASTEXITCODE)" -Shell $sh
        Assert-True "[$sh] Agent -Port $blank -Status is not refused: the configured port, exit 0" ($blankRun.Output -match 'RC=0' -and $blankRun.Output -notmatch 'is not a port|Error:' -and $blankRun.Output -match 'port') $blankRun.Output
    }
    $portLog = Invoke-ChildRun "$numberHead`n${cfgPrefix}Agent -Port 70000`n${cfgPrefix}Log -Errors -Count 3" -Shell $sh
    Assert-True "[$sh] a refused port is logged as ERR with the stated sentence" ($portLog.Output -match "ERR\s+${cfgPrefix}Agent\s+'70000' is not a port\.") $portLog.Output
}

Write-Host ""
foreach ($sh in $numShells) {
    Write-Host "── The bounds are the script's own ────────────────────" -ForegroundColor Cyan

    # A bound is worded in the hint only where the script already refuses it, and the
    # script's refusal stays the script's: 0 and 1 below are not the wrapper's to turn away.
    $boundBody = "$tier1Env`n$numberHead"
    $boundCases = @(
        @{ Id = 'EditItem 0';     Call = 'EditItem 0';                    Want = 'Error: Which work item\? An id is required\.' }
        @{ Id = 'Comment 0';      Call = 'ReplyPR 5 6 -Comment 0 -Reply x'; Want = 'Error: -Comment 0 is not a comment number\.' }
        @{ Id = 'Priority 9';     Call = 'NewItem -Title x -Priority 9';  Want = 'Error: -Priority must be between 1 and 4' }
        @{ Id = 'Points -1';      Call = 'NewItem -Title x -Points -1';   Want = 'Error: -Points must be a positive number' }
    )
    foreach ($case in $boundCases) {
        $boundBody += "`nWrite-Host 'ROW|$($case.Id)|-'`n$cfgPrefix$($case.Call)`nWrite-Host ('RC=' + `$LASTEXITCODE)`nWrite-Host 'END'"
    }
    $boundRun = Invoke-ChildRun $boundBody -Shell $sh
    $boundBlocks = @{}
    foreach ($m in [regex]::Matches($boundRun.Output, '(?s)ROW\|([^|]+)\|-\r?\n(.*?)\r?\nEND')) { $boundBlocks[$m.Groups[1].Value] = $m.Groups[2].Value }
    foreach ($case in $boundCases) {
        $text = [string]$boundBlocks[$case.Id]
        Assert-True "[$sh] $($case.Id): the script's own refusal still answers, once, with exit 2" ($text -match $case.Want -and @([regex]::Matches($text, '(?m)^Error: ')).Count -eq 1 -and $text -match 'RC=2') $text
    }
    foreach ($row in @($numberRows | Where-Object { $_.Bound })) {
        Assert-True "[$sh] $($row.Id): the hint words the bound the script refuses ($($row.Bound.Trim()))" ($refuseByShell[$sh]["$($row.Id)|abc"].Contains("takes a whole number$($row.Bound) --")) $refuseByShell[$sh]["$($row.Id)|abc"]
    }
    # Agent -Port is excluded: its range is worded in its own hint, on a number past the range, not on 'abc'.
    foreach ($row in @($numberRows | Where-Object { -not $_.Bound -and $_.Id -ne 'Agent Port' })) {
        Assert-True "[$sh] $($row.Id): nothing refuses a number below 1 today, so the hint states no bound" (-not ([regex]::Match($refuseByShell[$sh]["$($row.Id)|abc"], '(?m)^Hint: .*$').Value.Contains(' of '))) $refuseByShell[$sh]["$($row.Id)|abc"]
    }
}

Write-Host ""

Write-Host ""
}
catch {
    Assert-True "the suite ran to the end without a terminating error -- $($_.Exception.Message) $($_.InvocationInfo.PositionMessage)" $false
}
finally {
    Remove-Item $script:probeDir -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $script:scratchHub -Recurse -Force -ErrorAction SilentlyContinue }

# ── Summary ──────────────────────────────────────────────────────────────────

Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
$total = $script:passed + $script:failed
Write-Host "  Results: $($script:passed)/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
if ($script:errors.Count -gt 0) {
    Write-Host ""
    Write-Host "  Failures:" -ForegroundColor Red
    foreach ($e in $script:errors) { Write-Host $e -ForegroundColor Red }
}
Write-Host "═══════════════════════════════════════════════════════" -ForegroundColor Cyan
Write-Host ""

if ($script:failed -gt 0) { exit 1 }
exit 0
