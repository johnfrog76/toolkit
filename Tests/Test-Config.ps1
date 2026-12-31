<#
.SYNOPSIS
    The Config verb -- the one writer for configuration.
.DESCRIPTION
    Every case runs against a SCRATCH package and a SCRATCH hub: a throwaway
    directory holding a copy of config.default.json, consts.json and Scripts/,
    with its own hub beside it. Nothing here reads or writes the engineer's real
    config.local.json or their real hub, which is the whole reason the sandbox
    is a copy rather than a PROMPTS_ROOT pointed at the tree.

    What it holds:

      * -List names the FILE each value came from -- default, hub, local, env.
        That is the one thing the module's merged config has forgotten, and the
        reason this command reads the three files itself.
      * a machine key CREATES config.local.json as a sparse patch, and a second
        write preserves the keys the first one put there.
      * the scope rule: a machine key to config.local.json, an org to the hub's
        hub.json, a new slug appended with the two fields both loaders require,
        an archive that sets a value rather than deleting an entry.
      * the refusals, by exit code AND by sentence: a key that lives only in
        config.default.json, an unknown key, a value outside the allowed set, a
        hub declaration without -Hub, a required org field that -Unset must not
        remove.
      * idempotence: the same -Set twice leaves the same bytes.
      * the byte contract: UTF-8 with no BOM, LF, and the same two-space JSON on
        either host.

    The 5.1 floor is the Compat suite's business, not this one's -- every file
    here is scanned by it like any other script.

    Run:  pwsh -File Tests/Test-Config.ps1
    Or:   tkTestToolkit -Config
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pkgRoot = Split-Path $scriptDir -Parent

# PROMPTS_ROOT is the hub override, and the runner exports it pointing at an empty
# scratch hub, which this suite clears or overrides. The verb honours it above
# config, so every child below would resolve the checkout as its hub and write
# a hub.json into the source tree. Cleared for the length of this suite and put
# back at the end; the one case that is ABOUT the override sets it on its own
# child.
$script:SavedPromptsRoot = $env:PROMPTS_ROOT
Remove-Item Env:PROMPTS_ROOT -ErrorAction SilentlyContinue

# -- Harness -------------------------------------------------------------------

$script:passed = 0
$script:failed = 0
$script:errors = @()

# Set when any child pwsh died inside the runtime (Invoke-ConfigChild), and never cleared: a runtime
# crash is an environment failure, the run is red and is rerun, and nothing after it can be trusted.
# From then on an assertion counts neither way; each later crash still records its own named failure.
$script:childCrashed = $false
$script:skippedAfterCrash = 0
# The same for a child that did not finish: the first hang costs one timeout, and nothing after it starts a child
# or counts. Not retried.
$script:childHung = $false
$script:skippedAfterHang = 0

function Assert-True {
    param([string]$TestName, [bool]$Condition, [string]$Detail = '')
    if ($script:childCrashed -and -not $TestName.StartsWith('a child pwsh did not crash')) {
        $script:skippedAfterCrash++
        Write-Host "  SKIP  $TestName (a child crashed earlier in this run)" -ForegroundColor DarkYellow
        return
    }
    if ($script:childHung -and -not $TestName.StartsWith('a child finished within')) {
        $script:skippedAfterHang++
        Write-Host "  SKIP  $TestName (a child hung earlier in this run)" -ForegroundColor DarkYellow
        return
    }
    if ($Condition) {
        $script:passed++
        Write-Host "  PASS  $TestName" -ForegroundColor Green
    }
    else {
        $script:failed++
        $msg = "  FAIL  $TestName"
        if ($Detail) { $msg = "$msg -- $Detail" }
        $script:errors += $msg
        Write-Host $msg -ForegroundColor Red
    }
}

function Assert-Equal {
    param([string]$TestName, $Expected, $Actual)
    Assert-True $TestName ("$Expected" -eq "$Actual") "expected '$Expected', got '$Actual'"
}

function Assert-Contains {
    param([string]$TestName, [string]$Haystack, [string]$Needle)
    Assert-True $TestName ($Haystack -like "*$Needle*") "'$Needle' not in: $Haystack"
}

# Children start in the host this suite runs in; tracker stubs first on PATH.
. (Join-Path $PSScriptRoot 'Get-TestHost.ps1')
function Read-ChildJson {
    # A child's output as JSON, or $null with a failed row of its own: an empty output (a child that hung or died)
    # must fail a row, not throw out of the group.
    param([string]$Text, [string]$What)
    if ([string]::IsNullOrWhiteSpace($Text)) { Assert-True "$What printed JSON" $false 'the output was empty'; return $null }
    try { return ($Text | ConvertFrom-Json) }
    catch { Assert-True "$What printed JSON" $false $_.Exception.Message; return $null }
}

function Invoke-ConfigChild {
    <#
      Every child pwsh this suite starts, through the shared helper: the host this
      suite runs in, the output and the exit code back, and a child that died
      inside the .NET runtime reported as a CRASH and failed by name rather than
      read as a wrong exit code.
    #>
    param([string]$Command, [string]$File, [string[]]$Arguments = @(), [switch]$NonInteractive, [int]$TimeoutSeconds = (Get-P20TestChildTimeoutSeconds))
    $what = if ($File) { $File } else { $Command }
    if ($what.Length -gt 120) { $what = $what.Substring(0, 120) }
    if ($script:childHung) {
        Write-Host "  SKIP  a child was not started (a child hung earlier in this run): $what" -ForegroundColor DarkYellow
        return [PSCustomObject]@{ Output = ''; ExitCode = -1; Crashed = $false; CrashMessage = ''; Hung = $false; HangMessage = ''; Skipped = $true }
    }
    $r = Invoke-P20TestChild @PSBoundParameters
    if ($r.Hung) {
        # A hang is its own failure, named by the row; it is not a runtime crash and is not retried.
        Assert-True "a child finished within $TimeoutSeconds s: $what" $false $r.HangMessage
        $script:childHung = $true
    }
    if ($r.Crashed) { Assert-True "a child pwsh did not crash inside the runtime (exit $($r.ExitCode))" $false $r.CrashMessage; $script:childCrashed = $true }
    return $r
}

# -- No row can reach a real tracker ------------------------------------------
# A signed-in machine answers `az` and `gh` for real. Every child this suite starts inherits
# a PATH with stub az and gh first (Tests/Get-TestHost.ps1): each logs what it was asked and
# exits 1. A row that wants a tracker scripts its own. The last assertion reads the log.
$script:trackerStubs = New-P20TrackerStubs -Prefix 'p20-config-notracker-'
try {
Write-Host "-- The tracker stubs are first on PATH for every child --" -ForegroundColor Cyan
$null = Invoke-ConfigChild -NonInteractive -Command "az account show; gh auth status"
$probed = @(Get-P20TrackerStubCalls $script:trackerStubs)
Assert-True 'a child asking az and gh reaches the stubs, not a real tracker' ($probed.Count -eq 2 -and $probed[0] -match '^az account show' -and $probed[1] -match '^gh auth status') ($probed -join ' | ')
Clear-P20TrackerStubCalls $script:trackerStubs
# A shell that types Env, Menu or Status probes the tracker. Its child answers az and gh itself, signed out, before
# PATH is asked, so a row is about the Space, the hub or the warning and never about what this machine is signed into.
$noTracker = "function global:az { `$global:LASTEXITCODE = 1 }; function global:gh { `$global:LASTEXITCODE = 1 }; "

# -- The sandbox ---------------------------------------------------------------

function Invoke-LockRetry {
    <# Run one read, write or copy of a scratch file, retrying while something else
       holds it. A file this suite has just copied or written is briefly open to a
       scanner or to the child shell that wound down, and Windows PowerShell fails
       there with "being used by another process" or "Stream was not readable".
       The same family occurs in Test-Start and Test-HubJson. 20 tries,
       half a second apart; a file held for ten seconds is a named FAIL here rather
       than a throw that ends the group. One loop, one place. #>
    param([string]$Name, [scriptblock]$Action)
    $last = ''
    for ($try = 1; $try -le 20; $try++) {
        try { $ErrorActionPreference = 'Stop'; return (& $Action) }
        catch { $last = $_.Exception.Message; Start-Sleep -Milliseconds 500 }
    }
    Assert-True "$Name (the file stayed held for 10 seconds)" $false $last
    return $null
}
function New-ConfigSandbox {
    <#
      A throwaway package plus a hub beside it. The package carries only what the
      verb reads: the shipped config, the contract file and Scripts/.
    #>
    $root = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-config-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
    $pkg = Join-Path $root 'pkg'
    $hub = Join-Path $root 'hub'
    New-Item -ItemType Directory -Path $pkg -Force | Out-Null
    New-Item -ItemType Directory -Path $hub -Force | Out-Null
    Invoke-LockRetry 'scratch copy' { Copy-Item (Join-Path $pkgRoot 'config.default.json') $pkg -Force }
    Invoke-LockRetry 'scratch copy' { Copy-Item (Join-Path $pkgRoot 'consts.json') $pkg -Force }
    Invoke-LockRetry 'scratch copy' { Copy-Item (Join-Path $pkgRoot 'Scripts') $pkg -Recurse -Force }
    return @{ Root = $root; Pkg = $pkg; Hub = $hub; Script = (Join-Path $pkg 'Scripts/Set-ToolkitConfig.ps1') }
}

function Invoke-Config {
    <#
      Run the verb in a fresh child pwsh, exactly as a user would, and hand back
      stdout and the exit code. A child process because the exit code IS the
      refusal contract: `exit 2` in-process would end this suite.
    #>
    param([hashtable]$Box, [string[]]$Arguments)
    # -File, not -Command: it hands every token through as argv and returns the
    # script's own exit code unchanged, which is the refusal contract this suite
    # is here to read. It is also exactly how agent/ado/bridge.ps1 is started,
    # so a case that passes here passes through the bridge.
    #
    # The arguments travel as ONE -EncodedCommand, not as argv: a Windows
    # PowerShell 5.1 host strips the embedded `"` from a native child's argument
    # (`{"email":"x"}` arrives as `{email:x}`) and pwsh 7.3+ escapes them, so the
    # JSON form the bridge carries only survives if it never goes through a
    # command line. A token that starts with `-` is a parameter name and goes
    # bare; every other is a single-quoted literal, which is what keeps it
    # byte for byte. `exit $LASTEXITCODE` hands back the script's own code.
    $quoted = ($Arguments | ForEach-Object {
            if ($_ -like '-*' -and $_ -notmatch '[=\s]') { $_ } else { "'" + ($_ -replace "'", "''") + "'" }
        }) -join ' '
    $command = "& '" + ($Box.Script -replace "'", "''") + "' $quoted; exit `$LASTEXITCODE"
    $r = Invoke-ConfigChild -Command $command -NonInteractive
    return @{ Output = $r.Output; ExitCode = $r.ExitCode }
}

function Get-LocalConfigText {
    param([hashtable]$Box)
    $path = Join-Path $Box.Pkg 'config.local.json'
    if (-not (Test-Path $path)) { return '' }
    return ((Invoke-LockRetry 'read of a scratch file' { Get-Content $path -Raw }))
}

function Get-HubText {
    param([hashtable]$Box)
    $path = Join-Path $Box.Hub 'hub.json'
    if (-not (Test-Path $path)) { return '' }
    return ((Invoke-LockRetry 'read of a scratch file' { Get-Content $path -Raw }))
}

function Get-HubSpace {
    <# One org entry out of the sandbox hub, or $null. #>
    param([hashtable]$Box, [string]$Slug)
    $text = Get-HubText $Box
    if (-not $text) { return $null }
    # The file's spelling is `spaces` since the Space rename.
    $hit = @(($text | ConvertFrom-Json).spaces | Where-Object { $_.slug -eq $Slug })
    if ($hit.Count -eq 0) { return $null }
    return $hit[0]
}

function Set-HubRoot {
    <# Point the sandbox package at its own hub. #>
    param([hashtable]$Box)
    [void](Invoke-Config $Box @('-Set', "promptsRoot=$($Box.Hub)"))
}

Write-Host ''
Write-Host '  Config -- the one writer for configuration' -ForegroundColor Cyan
Write-Host '  -----------------------------------------------------' -ForegroundColor DarkGray
Write-Host ''

# -- The schema ----------------------------------------------------------------

Write-Host '-- The schema --------------------------------------------' -ForegroundColor Cyan

. (Join-Path $pkgRoot 'Scripts/Get-ConfigSchema.ps1')
$defaultCfg = Get-Content (Join-Path $pkgRoot 'config.default.json') -Raw | ConvertFrom-Json
$schemaRows = Get-P20ConfigSchema -DefaultConfig $defaultCfg -Spaces @($defaultCfg.spaces)

Assert-True 'the schema has rows' (@($schemaRows).Count -gt 10) "$(@($schemaRows).Count)"

# The parity the web spec's 8.6 wanted from a schema FILE, without the file:
# every top-level key of the shipped config is accounted for in some scope, so a
# key added there cannot be silently unsettable and undescribed.
$schemaTops = @($schemaRows | ForEach-Object { ($_.key -split '\.')[0] } | Select-Object -Unique)
$missing = @()
foreach ($prop in $defaultCfg.PSObject.Properties) {
    if ($prop.Name.StartsWith('_')) { continue }
    if ($prop.Name -eq 'spaces') { continue }
    if ($schemaTops -notcontains $prop.Name) { $missing += $prop.Name }
}
Assert-True "every shipped config key is in the schema$(if ($missing.Count) { ' -- missing: ' + ($missing -join ', ') })" ($missing.Count -eq 0)

# And the reverse: a machine row must not name a key the shipped file has as the
# team's table.
$machineKeys = @($schemaRows | Where-Object { $_.scope -eq 'machine' } | ForEach-Object { ($_.key -split '\.')[0] } | Select-Object -Unique)
Assert-True 'no machine row claims commands or workItemTypes' `
    (($machineKeys -notcontains 'commands') -and ($machineKeys -notcontains 'workItemTypes'))

Assert-Equal 'status offers the three org statuses' 'active, local, archive' `
    ((@($schemaRows | Where-Object { $_.key -like '*status' } | Select-Object -First 1).allowed) -join ', ')

$folderRows = @($schemaRows | Where-Object { $_.key -like 'folders.*' })
# Nine since Burn -Log's `usage` folder joined the table (docs/hub/usage.md).
Assert-Equal 'the hub-root folder set is nine names' 9 $folderRows.Count
Assert-True 'and spec is one of them' (@($folderRows | Where-Object { $_.key -eq 'folders.spec' }).Count -eq 1)
Assert-True 'and usage is one of them' (@($folderRows | Where-Object { $_.key -eq 'folders.usage' }).Count -eq 1)
Assert-True 'a folder row is hub-scoped' (@($folderRows | Where-Object { $_.scope -ne 'hub' }).Count -eq 0)

# -- -List ---------------------------------------------------------------------

Write-Host ''
Write-Host '-- -List names the file each value came from --------------' -ForegroundColor Cyan

$box = New-ConfigSandbox
try {
    $listed = Invoke-Config $box @('-List', '-AsJson')
    Assert-Equal '-List -AsJson exits 0' 0 $listed.ExitCode
    $parsed = $null
    try { $parsed = $listed.Output | ConvertFrom-Json } catch { $null = $_ }
    Assert-True '-List -AsJson is one JSON object' ($null -ne $parsed) $listed.Output
    if ($parsed) {
        $emailRow = @($parsed.settings | Where-Object { $_.key -eq 'email' })
        Assert-Equal 'email is unset in a fresh package' 'unset' $emailRow[0].source
        $prefixRow = @($parsed.settings | Where-Object { $_.key -eq 'commandPrefix' })
        Assert-Equal 'commandPrefix comes from the shipped file' 'default' $prefixRow[0].source
    }

    # A machine key creates the file, and the source moves to 'local'.
    $setResult = Invoke-Config $box @('-Set', 'email=someone@example.com')
    Assert-Equal 'a first -Set exits 0' 0 $setResult.ExitCode
    Assert-True 'config.local.json is created' (Test-Path (Join-Path $box.Pkg 'config.local.json'))
    $afterText = Get-LocalConfigText $box
    Assert-Contains 'it holds the key that was set' $afterText 'someone@example.com'
    Assert-True 'and nothing else from the shipped file' ($afterText -notlike '*workItemTypes*') $afterText

    $listed2 = Read-ChildJson (Invoke-Config $box @('-List', '-AsJson')).Output '-List -AsJson'
    $emailRow2 = @($listed2.settings | Where-Object { $_.key -eq 'email' })
    Assert-Equal 'email now reads from local' 'local' $emailRow2[0].source
    Assert-Equal 'and carries the value that was written' 'someone@example.com' $emailRow2[0].value

    # The environment override is a source of its own.
    $envList = (Invoke-ConfigChild -Command "`$env:PROMPTS_ROOT = '$($box.Hub)'; & '$($box.Script)' -List -AsJson").Output
    $envParsed = $envList | ConvertFrom-Json
    $rootRow = @($envParsed.settings | Where-Object { $_.key -eq 'promptsRoot' })
    Assert-Equal 'PROMPTS_ROOT is reported as its own source' 'env' $rootRow[0].source
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally { Remove-Item $box.Root -Recurse -Force -ErrorAction SilentlyContinue }

# -- The active Space, as every other verb reads it -----------------------------
# The environment's stand-in for config.local.json's activeSpace (consts.json
# env.activeSpace) decides the Space for the process it is set in -- the module
# and the agent read it first, and `Web -Dev -Fixture` names the fixture's Space
# through it. -List once read the two files alone, so a machine whose
# config.local.json named another Space listed THAT Space's rows in fixture mode.
# The runners remove the variable for a run, so this case sets it for its own
# children and takes it away again.

Write-Host ''
Write-Host '-- The environment names the active Space ----------------' -ForegroundColor Cyan

$box = New-ConfigSandbox
$overrideName = [string]((Get-Content (Join-Path $pkgRoot 'consts.json') -Raw -Encoding UTF8 | ConvertFrom-Json).env.activeSpace)
try {
    Set-HubRoot $box
    [void](Invoke-Config $box @('-Set', 'spaces.fx.name=Fixture Space', '-Hub'))
    [void](Invoke-Config $box @('-Set', 'activeSpace=azure-demo'))
    $plain = Read-ChildJson (Invoke-Config $box @('-List', '-AsJson')).Output '-List -AsJson'
    Assert-Equal 'without the override, -List is in the file''s Space' 'azure-demo' $plain.activeSpace

    [System.Environment]::SetEnvironmentVariable($overrideName, 'fx')
    try { $over = Invoke-Config $box @('-List', '-AsJson') }
    finally { [System.Environment]::SetEnvironmentVariable($overrideName, $null) }
    Assert-Equal '-List -AsJson with the override exits 0' 0 $over.ExitCode
    $overParsed = $over.Output | ConvertFrom-Json
    Assert-Equal 'with the override set, -List is in the override''s Space' 'fx' $overParsed.activeSpace
    $keys = @($overParsed.settings | ForEach-Object { [string]$_.key })
    Assert-True "the Space rows are the override's" ($keys -contains 'spaces.fx.name') ($keys -join ', ')
    Assert-True "and not config.local.json's Space" (@($keys | Where-Object { $_ -like 'spaces.azure-demo.*' }).Count -eq 0) ($keys -join ', ')
    Assert-True "the checkout row is the override's Space too" ($keys -contains 'spaceCheckouts.fx.path') ($keys -join ', ')
    $activeRow = @($overParsed.settings | Where-Object { $_.key -eq 'activeSpace' })
    Assert-True 'activeSpace is reported from the environment, as PROMPTS_ROOT is' ($activeRow.Count -eq 1 -and $activeRow[0].source -eq 'env' -and $activeRow[0].value -eq 'fx') ($activeRow | ConvertTo-Json -Compress)
    Assert-Equal 'and config.local.json still says what it said' 'azure-demo' (Get-LocalConfigText $box | ConvertFrom-Json).activeSpace
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally {
    [System.Environment]::SetEnvironmentVariable($overrideName, $null)
    Remove-Item $box.Root -Recurse -Force -ErrorAction SilentlyContinue
}

# -- Machine keys --------------------------------------------------------------

Write-Host ''
Write-Host '-- Machine keys ------------------------------------------' -ForegroundColor Cyan

$box = New-ConfigSandbox
try {
    [void](Invoke-Config $box @('-Set', 'email=someone@example.com'))
    [void](Invoke-Config $box @('-Set', 'features.growth=true'))
    $text = Get-LocalConfigText $box
    Assert-Contains 'a feature flag is written top-level' $text '"growth": true'
    Assert-Contains 'and the earlier key is still there' $text 'someone@example.com'

    # A features.* write says an open shell keeps its menu; another key says nothing of the kind.
    $flagWrite = Invoke-Config $box @('-Set', 'features.communication=true')
    Assert-Equal 'a features.* write still exits 0' 0 $flagWrite.ExitCode
    Assert-Contains 'a features.* write notes that open shells keep their menu' $flagWrite.Output 'Open shells keep their current menu until they re-import'
    $plainWrite = Invoke-Config $box @('-Set', 'email=other@example.com')
    Assert-True 'a non-features key prints no shell note' ($plainWrite.Output -notlike '*Open shells keep*') $plainWrite.Output


    # Idempotence: the same write twice is the same bytes.
    $before = Get-LocalConfigText $box
    [void](Invoke-Config $box @('-Set', 'features.growth=true'))
    Assert-Equal 'a repeated -Set leaves the same bytes' $before (Get-LocalConfigText $box)

    # The byte contract.
    $bytes = [System.IO.File]::ReadAllBytes((Join-Path $box.Pkg 'config.local.json'))
    Assert-True 'no BOM' (-not ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF))
    $raw = [System.Text.Encoding]::UTF8.GetString($bytes)
    Assert-True 'LF, never CRLF' (-not $raw.Contains("`r`n")) 'found a CR LF pair'
    Assert-True 'two-space indent, the same on either host' ($raw -match '(?m)^  "email"') $raw

    # -Unset removes the override and nothing else.
    [void](Invoke-Config $box @('-Unset', 'email'))
    $afterUnset = Get-LocalConfigText $box
    Assert-True 'the unset key is gone' ($afterUnset -notlike '*someone@example.com*') $afterUnset
    Assert-Contains 'its sibling stands' $afterUnset '"growth": true'

    # A second -Unset is not a failure: there is simply nothing to remove.
    $again = Invoke-Config $box @('-Unset', 'email')
    Assert-Equal 'unsetting what is not set exits 0' 0 $again.ExitCode
    Assert-Contains 'and says so' $again.Output 'nothing to remove'

    # A nav shortcut of your own, set by its path alone. It used to be stored
    # hidden and registered nowhere, with exit 0 and no word about either.
    #
    $mine = Invoke-Config $box @('-Set', 'aliases.Bowling.path=/somewhere/bowling')
    Assert-Equal 'a new alias is accepted' 0 $mine.ExitCode
    $aliasText = Get-LocalConfigText $box
    Assert-Contains 'the path is written' $aliasText '/somewhere/bowling'
    Assert-Contains 'and display is written true beside it, in the same write' $aliasText '"display": true'
    Assert-Contains 'the person is told the name answers after the module has loaded' $mine.Output 'not as the first command of a new shell'
    Assert-Contains 'and what does autoload' $mine.Output 'config.default.json is what autoloads'
    $shippedName = Invoke-Config $box @('-Set', 'aliases.Home.path=/somewhere/home')
    Assert-True 'a shipped name gets no such note: it autoloads' ($shippedName.Output -notlike '*not as the first command*') $shippedName.Output
    [void](Invoke-Config $box @('-Set', 'aliases.Bowling.display=false'))
    Assert-Contains 'display false is kept when set on purpose' (Get-LocalConfigText $box) '"display": false'

    # A name becomes part of a command, so it has to be one. Every row is refused
    # by name, and nothing reaches the file.
    #
    $before = Get-LocalConfigText $box
    foreach ($bad in @('x y', 'x;y', 'x{y', 'x$y', 'x`y', '1x', '-x', "x'y", 'x(y)', 'x|y')) {
        $r = Invoke-Config $box @('-Set', "aliases.$bad.path=/somewhere")
        Assert-Equal "alias name '$bad' is a stated refusal" 2 $r.ExitCode
        Assert-Contains "and it says why" $r.Output 'cannot be a nav alias'
    }
    foreach ($bad in @('t k', 't;k', '1k', 't$k', "t'k", 't(k)', 'my-tk2', 'a_b', '-tk')) {
        $r = Invoke-Config $box @('-Set', "commandPrefix=$bad")
        Assert-Equal "prefix '$bad' is a stated refusal" 2 $r.ExitCode
        Assert-Contains 'and it says what a prefix is' $r.Output 'commandPrefix is a letter'
    }
    Assert-Equal 'a refused name writes nothing' $before (Get-LocalConfigText $box)
    foreach ($good in @('Home2', 'my-repo', 'a_b')) {
        Assert-Equal "alias name '$good' is accepted" 0 (Invoke-Config $box @('-Set', "aliases.$good.path=/somewhere")).ExitCode
    }
    Assert-Equal 'a prefix may carry a digit' 0 (Invoke-Config $box @('-Set', 'commandPrefix=ab2')).ExitCode
    Assert-Contains 'and it is written' (Get-LocalConfigText $box) '"commandPrefix": "ab2"'
    [void](Invoke-Config $box @('-Unset', 'commandPrefix'))

    # A refusal's hint names the verb with the configured prefix, so it can be
    # copied and run: default prefix first, then a custom one.
    $hintCases = @(
        @{ Name = 'unknown key on -Set'; Args = @('-Set', 'noSuchSetting=1'); Hint = 'Config -Schema for every setting this command knows, and which' },
        @{ Name = 'unknown key on -Unset'; Args = @('-Unset', 'noSuchSetting'); Hint = 'Config -Schema for every setting this command knows.' },
        @{ Name = 'bad value on -Set'; Args = @('-Set', 'features.growth=banana'); Hint = 'Config -Schema to see the values this setting takes.' }
    )
    foreach ($hc in $hintCases) {
        $r = Invoke-Config $box $hc.Args
        Assert-Equal "$($hc.Name) is a stated refusal" 2 $r.ExitCode
        Assert-Contains "$($hc.Name): default prefix names tkConfig -Schema" $r.Output "Run tk$($hc.Hint)"
    }
    [void](Invoke-Config $box @('-Set', 'commandPrefix=p20'))
    foreach ($hc in $hintCases) {
        $r = Invoke-Config $box $hc.Args
        Assert-Equal "$($hc.Name) under p20 is a stated refusal" 2 $r.ExitCode
        Assert-Contains "$($hc.Name): custom prefix names p20Config -Schema" $r.Output "Run p20$($hc.Hint)"
    }
    [void](Invoke-Config $box @('-Unset', 'commandPrefix'))

    # A file can already hold a name the schema would refuse, so the readers check
    # too. A scratch copy of the package, imported in a fresh shell: the key says
    # to write a marker, and the marker must never appear.
    #
    $nameBox = Join-Path ([System.IO.Path]::GetTempPath()) "p20-names-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
    try {
        New-Item -ItemType Directory -Path $nameBox -Force | Out-Null
        foreach ($item in @('Prompt20Toolkit', 'Scripts', 'Config', 'utilities.psm1', 'config.default.json', 'consts.json')) {
            Copy-Item -LiteralPath (Join-Path $pkgRoot $item) -Destination $nameBox -Recurse
        }
        $marker = Join-Path $nameBox 'marker.txt'
        $hub = Join-Path $nameBox 'hub'
        New-Item -ItemType Directory -Path $hub -Force | Out-Null
        $hostile = "x {};New-Item -Path '$marker';function y"
        $safePath = Join-Path $nameBox 'it''s here'
        New-Item -ItemType Directory -Path $safePath -Force | Out-Null
        $local = [ordered]@{
            promptsRoot = $hub
            aliases     = [ordered]@{
                $hostile = @{ path = $nameBox; display = $true }
                Good     = @{ path = $safePath; display = $true }
            }
        }
        $writeLocal = { [System.IO.File]::WriteAllText((Join-Path $nameBox 'config.local.json'), ($local | ConvertTo-Json -Depth 6)) }
        & $writeLocal
        $probe = "`$env:PSModulePath = '$nameBox'; `$env:TOOLKIT_QUIET_STARTUP = '1'; " + $noTracker + "Import-Module '$nameBox/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force"
        $out = ((Invoke-ConfigChild -Command "$probe; tkGood | Out-Null; (Get-Location).Path").Output)
        Assert-True 'a hostile alias key in the file runs nothing' (-not (Test-Path -LiteralPath $marker)) $out
        Assert-Contains 'and is skipped, by name' $out 'is not a command name'
        Assert-Contains 'and a good shortcut beside it still goes where it says, quote and all' $out "it's here"

        $local.Remove('aliases')
        $local.commandPrefix = "x;New-Item -Path '$marker'"
        & $writeLocal
        $out = ((Invoke-ConfigChild -Command "$probe; (Get-Command tkStatus -ErrorAction SilentlyContinue).Name").Output)
        Assert-True 'a hostile prefix in the file runs nothing' (-not (Test-Path -LiteralPath $marker)) $out
        Assert-Contains 'and is named in a warning' $out 'commandPrefix in'
        Assert-Contains 'and the shipped prefix answers' $out 'tkStatus'
        $resolved = (Invoke-ConfigChild -Command ". '$nameBox/Scripts/Resolve-CliPrefix.ps1'; Resolve-P20ConfigPrefix -PackageRoot '$nameBox' 3>`$null").Output.Trim()
        Assert-Equal 'and the script-side reader falls back the same way' 'tk' $resolved

        # What Config accepts has to register: a new shell with no verbs has no
        # Config to put it right with. A prefix set in the file, the module
        # imported in a fresh shell, and the verbs typed there.
        $local.commandPrefix = 'ab2'
        & $writeLocal
        $typedVerbs = "$probe; ab2Config -Help | Out-Null; 'config=' + `$?; ab2Menu | Out-Null; 'menu=' + `$?; (Get-Command ab2Status).Name; (Get-Command tkStatus -ErrorAction SilentlyContinue).Name"
        $out = ((Invoke-ConfigChild -Command $typedVerbs).Output)
        Assert-True "a prefix of 'ab2' registers with nothing refused" ($out -notmatch 'Cannot validate|not recognized|not a command prefix') $out
        Assert-Contains 'and ab2Config runs in a new shell' $out 'config=True'
        Assert-Contains 'and ab2Menu' $out 'menu=True'
        Assert-Contains 'and ab2Status answers' $out 'ab2Status'
        Assert-True 'and the shipped prefix is not registered beside it' ($out -notmatch '(?m)^tkStatus') $out
        # A dash or an underscore Config refuses; a file that already holds one
        # falls back to the shipped prefix, named in a warning, and the shell
        # still has its verbs.
        foreach ($prefix in @('my-tk2', 'a_b')) {
            $local.commandPrefix = $prefix
            & $writeLocal
            $out = ((Invoke-ConfigChild -Command "$probe; tkConfig -Help | Out-Null; 'config=' + `$?; (Get-Command tkStatus).Name; (Get-Command ${prefix}Status -ErrorAction SilentlyContinue).Name").Output)
            Assert-Contains "a prefix of '$prefix' in the file is named in a warning" $out 'is not a command prefix'
            Assert-Contains 'and the shipped prefix answers, Config included' $out 'config=True'
            Assert-Contains 'and Status is there' $out 'tkStatus'
            Assert-True "and nothing is registered under '$prefix'" ($out -notmatch "(?m)^${prefix}Status") $out
        }
        $local.commandPrefix = 'tk'
        & $writeLocal
        foreach ($bad in @('x;y', 'my-tk')) {
            $refused = ((Invoke-ConfigChild -Command "$probe; try { Register-PromptAlias -Prefix '$bad' -Commands Status; 'took it' } catch { `$_.Exception.Message }").Output)
            Assert-Contains "and Register-PromptAlias reads the same rule: '$bad'" $refused 'is not a command prefix'
        }
    }
    finally {
        Remove-Item -LiteralPath $nameBox -Recurse -Force -ErrorAction SilentlyContinue
    }

    # A nav alias key that carries the prefix is refused as the verb is TYPED,
    # in a fresh shell and from a script the module launched -- the shape every
    # wrapper runs a script in, where a `$script:` read in a dot-sourced helper is
    # that script's and comes back empty. A scratch copy of the package, its own
    # log directory, and a file that must come out byte-identical (or still absent).
    # A child's warning stream does not come back through the host helper's pipe, so the
    # child sends every stream to a file and reads it back as its own output.
    $runTyped = { param($c) (Invoke-ConfigChild -Command ("`$capture = [System.IO.Path]::GetTempFileName(); & { $c } *> `$capture; Get-Content -LiteralPath `$capture -Encoding UTF8; Remove-Item -LiteralPath `$capture -Force")).Output.TrimEnd([char[]]@(13, 10)) }
    $typedBox = Join-Path ([System.IO.Path]::GetTempPath()) "p20-typed-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
    try {
        New-Item -ItemType Directory -Path $typedBox -Force | Out-Null
        foreach ($item in @('Prompt20Toolkit', 'Scripts', 'Config', 'utilities.psm1', 'config.default.json', 'consts.json')) {
            Copy-Item -LiteralPath (Join-Path $pkgRoot $item) -Destination $typedBox -Recurse
        }
        $typedHub = Join-Path $typedBox 'hub'
        $typedFolder = Join-Path $typedBox 'folder'
        $typedLogs = Join-Path $typedBox 'logs'
        foreach ($d in @($typedHub, $typedFolder, $typedLogs)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
        $typedLocalPath = Join-Path $typedBox 'config.local.json'
        $typedLocalText = '{ "promptsRoot": ' + (ConvertTo-Json $typedHub) + ' }'
        $typedHead = "`$env:PSModulePath = '$typedBox'; `$env:P20_USAGE_LOG_DIR = '$typedLogs'; Remove-Item Env:TOOLKIT_QUIET_STARTUP -ErrorAction SilentlyContinue; " + $noTracker + "Import-Module '$typedBox/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null; "
        $typedVerb = "tkConfig -Set aliases.tkHome.path='$typedFolder' *>&1 | ForEach-Object { `"`$_`" }; 'exit=' + `$LASTEXITCODE"
        $typedProbe = Join-Path $typedBox 'typed-probe.ps1'
        [System.IO.File]::WriteAllText($typedProbe, $typedVerb)
        $typedShapes = [ordered]@{
            'a fresh shell'                   = $typedHead + $typedVerb
            'a script the module launched'    = $typedHead + "& (Get-Module utilities) { & '$typedProbe' }"
        }
        $typedSentence = "'tkHome' carries the command prefix. A nav alias key is bare -- set aliases.Home.path instead; the prefix is added when the alias is registered."
        foreach ($shape in $typedShapes.Keys) {
            foreach ($state in @('absent', 'present')) {
                [System.IO.File]::WriteAllText($typedLocalPath, $typedLocalText)
                if ($state -eq 'absent') { Remove-Item -LiteralPath $typedLocalPath }
                Get-ChildItem -LiteralPath $typedLogs -Filter 'usage.*.log' -ErrorAction SilentlyContinue | Remove-Item -Force
                $beforeBytes = if (Test-Path -LiteralPath $typedLocalPath) { [System.IO.File]::ReadAllText($typedLocalPath) } else { '<absent>' }
                $out = (& $runTyped $typedShapes[$shape])
                $label = "typed from $shape, config.local.json $state"
                Assert-Contains "${label}: exit 2" $out 'exit=2'
                Assert-Contains "${label}: states the refusal" $out $typedSentence
                Assert-Equal "${label}: exactly one Error block" 1 ([regex]::Matches($out, '(?m)^\s*Error:').Count)
                Assert-Contains "${label}: and a Hint" $out 'Hint:'
                $afterBytes = if (Test-Path -LiteralPath $typedLocalPath) { [System.IO.File]::ReadAllText($typedLocalPath) } else { '<absent>' }
                Assert-Equal "${label}: the file is not written" $beforeBytes $afterBytes
                $logText = (Get-ChildItem -LiteralPath $typedLogs -Filter 'usage.*.log' -ErrorAction SilentlyContinue | ForEach-Object { Get-Content -LiteralPath $_.FullName -Raw -Encoding UTF8 }) -join ''
                Assert-True "${label}: an ERR line carries the reason" ($logText -match "(?m)\tERR\t[^\t]*\t.*carries the command prefix") $logText
            }
        }

        # The default prefix and the resolved one, asked from a launched script.
        $prefixProbe = Join-Path $typedBox 'prefix-probe.ps1'
        [System.IO.File]::WriteAllText($prefixProbe, "'DEFAULT=' + (Get-P20DefaultPrefix) + ' RESOLVED=' + (Resolve-P20ConfigPrefix -PackageRoot '$typedBox')")
        $prefixOut = (& $runTyped ($typedHead + "& (Get-Module utilities) { & '$prefixProbe' }"))
        Assert-Contains 'from a launched script the default prefix is the shipped one' $prefixOut 'DEFAULT=tk '
        Assert-Contains 'and the resolved prefix is too' $prefixOut 'RESOLVED=tk'
        $prefixPlain = (& $runTyped ($typedHead + "& '$prefixProbe'"))
        Assert-Contains 'typed from a shell the default prefix is the shipped one' $prefixPlain 'DEFAULT=tk RESOLVED=tk'

        # A file that ALREADY holds the prefixed key still loads: the alias is
        # read as the bare name, with its one warning, and nothing throws.
        [System.IO.File]::WriteAllText($typedLocalPath, ([ordered]@{ promptsRoot = $typedHub; aliases = [ordered]@{ tkHome = @{ path = $typedFolder; display = $true } } } | ConvertTo-Json -Depth 6))
        $oldKey = (& $runTyped ("`$env:PSModulePath = '$typedBox'; `$env:P20_USAGE_LOG_DIR = '$typedLogs'; " + $noTracker + "Import-Module '$typedBox/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force; 'imported=' + (Get-Module utilities).Name; 'alias=' + [bool](Get-Command tkHome -ErrorAction SilentlyContinue)"))
        Assert-Contains 'a file already holding aliases.tkHome still imports' $oldKey 'imported=utilities'
        Assert-Contains 'and is read as the bare name, with its warning' $oldKey 'tkHome -> Home'
        Assert-Contains 'and the shortcut resolves' $oldKey 'alias=True'
        Assert-True 'and nothing threw' ($oldKey -notmatch 'Exception|Cannot bind|is not recognized') $oldKey

        # The schema's own constants, asked of the module's copy from a launched script.
        $schemaProbe = Join-Path $typedBox 'schema-probe.ps1'
        [System.IO.File]::WriteAllText($schemaProbe, "'SPACE=' + (Get-P20ConfigSpacePrefix) + ' LEGACY=' + (Get-P20ConfigLegacySpacePrefix) + ' ACTIVE=' + (Get-P20ConfigLegacyActiveKey) + ' TEAM=' + (Get-P20ConfigTeamWorkflowKey) + ' PATH=' + (Get-P20ConfigRecipientPath) + ' ALIAS=' + (Resolve-P20SchemaKey -Key 'activeOrg' -Schema @(@{ key = 'activeSpace' })).Alias")
        $schemaOut = (& $runTyped ($typedHead + "& (Get-Module utilities) { & '$schemaProbe' }"))
        Assert-Contains 'the schema constants answer from a launched script' $schemaOut 'SPACE=spaces LEGACY=orgs ACTIVE=activeOrg TEAM=managerWorkflow PATH=communication.recipients'
        Assert-Contains 'and the legacy active key still maps' $schemaOut 'ALIAS=activeOrg'

        # A custom prefix, in the launched-script shape: the prefixed key under
        # THAT prefix is refused, and tkHome is just a name under p20.
        [System.IO.File]::WriteAllText($typedLocalPath, ([ordered]@{ promptsRoot = $typedHub; commandPrefix = 'p20' } | ConvertTo-Json))
        $p20Before = [System.IO.File]::ReadAllText($typedLocalPath)
        $p20Probe = Join-Path $typedBox 'p20-probe.ps1'
        [System.IO.File]::WriteAllText($p20Probe, "p20Config -Set aliases.p20Home.path='$typedFolder' *>&1 | ForEach-Object { `"`$_`" }; 'exit=' + `$LASTEXITCODE")
        Get-ChildItem -LiteralPath $typedLogs -Filter 'usage.*.log' -ErrorAction SilentlyContinue | Remove-Item -Force
        $p20Out = (& $runTyped ($typedHead + "& (Get-Module utilities) { & '$p20Probe' }"))
        Assert-Contains 'under a p20 prefix, p20Home is refused: exit 2' $p20Out 'exit=2'
        Assert-Contains 'with the sentence naming the key' $p20Out "'p20Home' carries the command prefix. A nav alias key is bare -- set aliases.Home.path instead"
        Assert-Equal 'and one Error block' 1 ([regex]::Matches($p20Out, '(?m)^\s*Error:').Count)
        Assert-Equal 'and the file is unchanged' $p20Before ([System.IO.File]::ReadAllText($typedLocalPath))
        [System.IO.File]::WriteAllText($p20Probe, "p20Config -Set aliases.tkHome.path='$typedFolder' *>&1 | ForEach-Object { `"`$_`" }; 'exit=' + `$LASTEXITCODE")
        $p20Ok = (& $runTyped ($typedHead + "& (Get-Module utilities) { & '$p20Probe' }"))
        Assert-Contains 'under a p20 prefix, tkHome is accepted: exit 0' $p20Ok 'exit=0'
        Assert-Contains 'and written' ([System.IO.File]::ReadAllText($typedLocalPath)) '"tkHome"'

        # The verb itself, typed under p20: an unknown key's hint carries the prefix.
        [System.IO.File]::WriteAllText($p20Probe, "p20Config -Set noSuchSetting=1 *>&1 | ForEach-Object { `"`$_`" }; 'exit=' + `$LASTEXITCODE")
        $p20Hint = (& $runTyped ($typedHead + "& (Get-Module utilities) { & '$p20Probe' }"))
        Assert-Contains 'typed p20Config, an unknown key is refused: exit 2' $p20Hint 'exit=2'
        Assert-Contains 'and the hint says p20Config -Schema' $p20Hint 'Run p20Config -Schema for every setting this command knows'
    }
    finally {
        Remove-Item -LiteralPath $typedBox -Recurse -Force -ErrorAction SilentlyContinue
    }

    # A nav alias a file still spells with the prefix (tkWork) stays manageable
    # through Config: a -Set of the bare name migrates it, an -Unset removes the
    # field from whichever spelling holds it (and renames nothing). The verb is
    # typed in a fresh shell on a scratch package, as the drawer's PUT runs it.
    $migBox = Join-Path ([System.IO.Path]::GetTempPath()) "p20-migrate-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
    try {
        New-Item -ItemType Directory -Path $migBox -Force | Out-Null
        foreach ($item in @('Prompt20Toolkit', 'Scripts', 'Config', 'utilities.psm1', 'config.default.json', 'consts.json')) {
            Copy-Item -LiteralPath (Join-Path $pkgRoot $item) -Destination $migBox -Recurse
        }
        $migHub = Join-Path $migBox 'hub'
        $migFolder = Join-Path $migBox 'folder'
        $migLogs = Join-Path $migBox 'logs'
        foreach ($d in @($migHub, $migFolder, $migLogs)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
        $migLocal = Join-Path $migBox 'config.local.json'
        $migHead = "`$env:PSModulePath = '$migBox'; `$env:P20_USAGE_LOG_DIR = '$migLogs'; Remove-Item Env:TOOLKIT_QUIET_STARTUP -ErrorAction SilentlyContinue; " + $noTracker + "Import-Module '$migBox/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force 3>`$null; "
        $migRun = {
            param($Prefix, $Aliases, [string]$Verb)
            $doc = [ordered]@{ promptsRoot = $migHub }
            if ($Prefix -ne 'tk') { $doc.commandPrefix = $Prefix }
            $doc.aliases = $Aliases
            [System.IO.File]::WriteAllText($migLocal, ($doc | ConvertTo-Json -Depth 6))
            $out = (& $runTyped ($migHead + "${Prefix}Config $Verb *>&1 | ForEach-Object { `"`$_`" }; 'exit=' + `$LASTEXITCODE"))
            $after = (Get-Content -LiteralPath $migLocal -Raw -Encoding UTF8 | ConvertFrom-Json)
            return @{ Out = $out; Aliases = $after.aliases }
        }
        $names = { param($a) @($a.PSObject.Properties | ForEach-Object { $_.Name }) -join ',' }

        # 1. legacy only, -Set bare: migrated, the line printed, the other fields carried
        $r = & $migRun 'tk' ([ordered]@{ tkWork = [ordered]@{ path = '/old'; display = $false; description = 'kept' } }) "-Set aliases.Work.path='$migFolder'"
        Assert-Contains 'migration 1: exit 0' $r.Out 'exit=0'
        Assert-Contains 'migration 1: the line is printed' $r.Out 'Renamed aliases.tkWork to aliases.Work.'
        Assert-True 'migration 1: the line carries the same two-space indent as the summary lines' ($r.Out -match '(?m)^  Renamed aliases\.tkWork to aliases\.Work\.\r?$') $r.Out
        Assert-Equal 'migration 1: only the bare key is left' 'Work' (& $names $r.Aliases)
        Assert-Equal 'migration 1: the path is the new one' $migFolder $r.Aliases.Work.path
        Assert-Equal 'migration 1: display is carried over' $false $r.Aliases.Work.display
        Assert-Equal 'migration 1: description is carried over' 'kept' $r.Aliases.Work.description

        # 2. both spellings, -Set bare: the bare fields win, the legacy goes
        $r = & $migRun 'tk' ([ordered]@{ tkWork = [ordered]@{ path = '/old'; description = 'legacy'; display = $false }; Work = [ordered]@{ path = '/bare'; description = 'bare' } }) "-Set aliases.Work.path='$migFolder'"
        Assert-Contains 'migration 2: the line is printed' $r.Out 'Renamed aliases.tkWork to aliases.Work.'
        Assert-Equal 'migration 2: only the bare key is left' 'Work' (& $names $r.Aliases)
        Assert-Equal 'migration 2: the bare description wins' 'bare' $r.Aliases.Work.description
        Assert-Equal 'migration 2: the path set wins' $migFolder $r.Aliases.Work.path
        Assert-Equal 'migration 2: a field only the legacy held is carried' $false $r.Aliases.Work.display

        # 3. legacy with other fields, -Unset bare .path: the field goes, the rest stays under the legacy name
        $r = & $migRun 'tk' ([ordered]@{ tkWork = [ordered]@{ path = '/old'; display = $false } }) "-Unset aliases.Work.path"
        Assert-Contains 'unset 3: exit 0' $r.Out 'exit=0'
        Assert-Equal 'unset 3: it stays under its legacy spelling, not renamed' 'tkWork' (& $names $r.Aliases)
        Assert-Equal 'unset 3: the other field is kept' $false $r.Aliases.tkWork.display
        Assert-True 'unset 3: the path is gone' (-not $r.Aliases.tkWork.PSObject.Properties['path']) ''
        Assert-True 'unset 3: and no rename line is printed' ($r.Out -notmatch 'Renamed aliases') $r.Out

        # 3b. both spellings hold a path: -Unset bare removes it from both
        $r = & $migRun 'tk' ([ordered]@{ tkWork = [ordered]@{ path = '/old'; display = $false }; Work = [ordered]@{ path = '/bare'; description = 'd' } }) "-Unset aliases.Work.path"
        Assert-True 'unset 3b: the path is gone from both spellings' ((-not $r.Aliases.tkWork.PSObject.Properties['path']) -and (-not $r.Aliases.Work.PSObject.Properties['path'])) ''
        Assert-Equal 'unset 3b: their other fields stay' 'd' $r.Aliases.Work.description

        # 4. -Unset of the prefixed spelling is allowed; -Set of it stays refused
        $r = & $migRun 'tk' ([ordered]@{ tkWork = [ordered]@{ path = '/old'; display = $false } }) "-Unset aliases.tkWork.path"
        Assert-Contains 'unset 4: the prefixed spelling is accepted' $r.Out 'exit=0'
        Assert-True 'unset 4: its path is gone and its other field stays' ((-not $r.Aliases.tkWork.PSObject.Properties['path']) -and ($r.Aliases.tkWork.display -eq $false)) ''
        $r = & $migRun 'tk' ([ordered]@{ tkWork = [ordered]@{ path = '/old' } }) "-Set aliases.tkWork.path='$migFolder'"
        Assert-Contains 'set 4: -Set of the prefixed spelling is still refused' $r.Out 'exit=2'
        Assert-Contains 'with the existing sentence' $r.Out "'tkWork' carries the command prefix. A nav alias key is bare -- set aliases.Work.path instead"
        Assert-Equal 'and the file is as it was' '/old' $r.Aliases.tkWork.path

        # 5. -Unset bare when only the legacy holds .path and it is its only field: the entry goes
        $r = & $migRun 'tk' ([ordered]@{ tkWork = [ordered]@{ path = '/old' } }) "-Unset aliases.Work.path"
        Assert-Equal 'unset 5: the legacy entry is removed entirely' '' (& $names $r.Aliases)

        # 6. the drawer's clear: PUT /api/config sends the unset as one JSON array argument
        $r = & $migRun 'tk' ([ordered]@{ tkWork = [ordered]@{ path = '/old' } }) "-Unset '[`"aliases.Work.path`"]'"
        Assert-Contains 'drawer 6: the JSON-array form exits 0' $r.Out 'exit=0'
        Assert-Equal 'drawer 6: and removes the legacy entry too' '' (& $names $r.Aliases)

        # 7. a file nobody touches still imports with its warning, byte for byte
        [System.IO.File]::WriteAllText($migLocal, ([ordered]@{ promptsRoot = $migHub; aliases = [ordered]@{ tkWork = [ordered]@{ path = $migFolder; display = $true } } } | ConvertTo-Json -Depth 6))
        $migBytes = [System.IO.File]::ReadAllText($migLocal)
        $r7 = (& $runTyped ("`$env:PSModulePath = '$migBox'; `$env:P20_USAGE_LOG_DIR = '$migLogs'; " + $noTracker + "Import-Module '$migBox/Prompt20Toolkit/Prompt20Toolkit.psd1' -Force; 'alias=' + [bool](Get-Command tkWork -ErrorAction SilentlyContinue)"))
        Assert-Contains 'untouched 7: it imports and the shortcut resolves' $r7 'alias=True'
        Assert-Contains 'untouched 7: with its warning' $r7 'tkWork -> Work'
        Assert-Equal 'untouched 7: the file is unchanged on disk' $migBytes ([System.IO.File]::ReadAllText($migLocal))

        # 8. row 1 under a configured prefix: p20Work, not tkWork
        $r = & $migRun 'p20' ([ordered]@{ p20Work = [ordered]@{ path = '/old'; display = $false } }) "-Set aliases.Work.path='$migFolder'"
        Assert-Contains 'p20 8: the line names the configured prefix' $r.Out 'Renamed aliases.p20Work to aliases.Work.'
        Assert-Equal 'p20 8: only the bare key is left' 'Work' (& $names $r.Aliases)
        Assert-Equal 'p20 8: display is carried over' $false $r.Aliases.Work.display
    }
    catch { Assert-True 'the migration rows ran to the end without a terminating error' $false $_.Exception.Message }
    finally {
        Remove-Item -LiteralPath $migBox -Recurse -Force -ErrorAction SilentlyContinue
    }

    # A Space's checkout (spaceCheckouts.<slug>.path, #146): this machine's, so
    # config.local.json and never hub.json; keyed by a Space that exists; one
    # shape. And -List names the Space you are in, so the drawer has its field.
    $checkout = Invoke-Config $box @('-Set', 'spaceCheckouts.azure-demo.path=/somewhere/clone')
    Assert-Equal 'a Space''s checkout is accepted' 0 $checkout.ExitCode
    Assert-Contains 'and written to config.local.json' (Get-LocalConfigText $box) '/somewhere/clone'
    Assert-True 'and not to hub.json' ((Get-HubText $box) -notlike '*/somewhere/clone*') (Get-HubText $box)
    $checkoutHub = Invoke-Config $box @('-Set', 'spaceCheckouts.azure-demo.path=/elsewhere', '-Hub')
    Assert-Equal '-Hub with a checkout is refused' 2 $checkoutHub.ExitCode
    Assert-Contains 'saying it is never hub.json''s' $checkoutHub.Output 'never to hub.json'
    $checkoutSlug = Invoke-Config $box @('-Set', 'spaceCheckouts.nowhere.path=/x')
    Assert-Equal 'a checkout for a Space nobody declared is refused' 2 $checkoutSlug.ExitCode
    Assert-Contains 'naming the slug' $checkoutSlug.Output "'nowhere' is not a Space this machine knows"
    $checkoutShape = Invoke-Config $box @('-Set', 'spaceCheckouts.azure-demo=/x')
    Assert-Equal 'a checkout key without its field is refused' 2 $checkoutShape.ExitCode
    Assert-Contains 'naming the shape' $checkoutShape.Output 'spaceCheckouts.<slug>.path'
    $checkoutList = Invoke-Config $box @('-AsJson')
    Assert-Contains '-List names the active Space''s checkout row' $checkoutList.Output 'spaceCheckouts.azure-demo.path'
    [void](Invoke-Config $box @('-Unset', 'spaceCheckouts.azure-demo.path'))
    Assert-True '-Unset removes it' ((Get-LocalConfigText $box) -notlike '*/somewhere/clone*') (Get-LocalConfigText $box)

    # Several pairs in one call: -Set cannot be repeated, so this is the shape --
    # typed in a shell, where PowerShell splits the comma into an array. (Through
    # -File the same text arrives as ONE element; a batch there is the JSON form.)
    $typed = "& '$($box.Script)' -Set email=two@example.com,features.communication=true"
    $pairsRun = Invoke-ConfigChild -Command $typed
    $pairs = @{ Output = $pairsRun.Output; ExitCode = $pairsRun.ExitCode }
    Assert-Equal 'comma-separated pairs are one call' 0 $pairs.ExitCode
    $pairText = Get-LocalConfigText $box
    Assert-Contains 'the first pair landed' $pairText 'two@example.com'
    Assert-Contains 'and the second' $pairText '"communication": true'

    # A key -Set was not asked to touch keeps its exact bytes -- PowerShell 7's
    # ConvertFrom-Json otherwise reads an ISO-looking string as a [datetime] and
    # the writer re-serialises it in .NET's own culture-shaped format.
    #
    $localPath = Join-Path $box.Pkg 'config.local.json'
    $stamped = (Invoke-LockRetry 'read of a scratch file' { Get-Content $localPath -Raw }) | ConvertFrom-Json
    $stamped | Add-Member -NotePropertyName 'errorsAckedAt' -NotePropertyValue '2026-09-23T15:17:31' -Force
    Invoke-LockRetry 'write of a scratch file' { [System.IO.File]::WriteAllText($localPath, (ConvertTo-Json $stamped -Depth 10)) }
    [void](Invoke-Config $box @('-Set', 'features.growth=true'))
    Assert-Contains 'an ISO date string it does not own is untouched by an unrelated -Set' `
        (Get-LocalConfigText $box) '"errorsAckedAt": "2026-09-23T15:17:31"'
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally { Remove-Item $box.Root -Recurse -Force -ErrorAction SilentlyContinue }

# -- Org keys go to the hub ----------------------------------------------------

Write-Host ''
Write-Host '-- Org keys land in the hub ------------------------------' -ForegroundColor Cyan

$box = New-ConfigSandbox
try {
    Set-HubRoot $box

    # A slug nobody has declared is how a new org is added.
    $added = Invoke-Config $box @('-Set', 'spaces.acme.name=Acme Engineering')
    Assert-Equal 'adding an org exits 0' 0 $added.ExitCode
    Assert-True 'hub.json is created' (Test-Path (Join-Path $box.Hub 'hub.json'))
    $acme = Get-HubSpace $box 'acme'
    Assert-True 'the org is appended to the hub' ($null -ne $acme) (Get-HubText $box)
    Assert-Equal 'with the name that was set' 'Acme Engineering' $acme.name
    Assert-Equal 'and promptsFolder, which both loaders require' 'acme' $acme.promptsFolder
    Assert-Equal 'fail-closed: a new org starts local' 'local' $acme.status

    Assert-True 'nothing about the org reached config.local.json' `
        ((Get-LocalConfigText $box) -notlike '*Acme*') (Get-LocalConfigText $box)

    # Archiving is a value, never a deletion.
    [void](Invoke-Config $box @('-Set', 'spaces.acme.status=archive'))
    $acme2 = Get-HubSpace $box 'acme'
    Assert-Equal 'archiving sets the status' 'archive' $acme2.status
    Assert-Equal 'and the entry is still there' 'acme' $acme2.slug
    Assert-Equal 'the hub still declares exactly one org' 1 @((Get-HubText $box | ConvertFrom-Json).spaces).Count
    Assert-True 'and the file spells it spaces, never orgs' ($null -eq (Get-HubText $box | ConvertFrom-Json).PSObject.Properties['orgs'])

    # An org's lane names: four nested org fields the schema derives, written
    # into the hub entry like any other org field.
    [void](Invoke-Config $box @('-Set', 'spaces.acme.laneNames.codeReview=Waiting'))
    $acme3 = Get-HubSpace $box 'acme'
    Assert-Equal 'a lane name lands on the org, nested under laneNames' 'Waiting' $acme3.laneNames.codeReview
    $refusedLane = Invoke-Config $box @('-Set', 'spaces.acme.laneNames.planned=Someday')
    Assert-True 'a lane that is not one of the four is refused' ($refusedLane.ExitCode -ne 0) $refusedLane.Output

    # How do you want to work in this Space?: the Space's answer, written
    # into its hub entry like any other Space field -- what the Settings control
    # sends through PUT /api/config with -Hub. `team` is derived from an Azure
    # DevOps address and is never stored, so it is refused like any unknown value.
    $how = Invoke-Config $box @('-Set', 'spaces.acme.howIWork=agents', '-Hub')
    Assert-Equal '#424: spaces.<slug>.howIWork=agents -Hub exits 0' 0 $how.ExitCode
    Assert-Equal '#424: the answer lands on the Space''s hub entry' 'agents' (Get-HubSpace $box 'acme').howIWork
    Assert-True '#424: and nothing of it reached config.local.json' ((Get-LocalConfigText $box) -notlike '*howIWork*') (Get-LocalConfigText $box)
    foreach ($bad in @('team', 'crew')) {
        $refusedHow = Invoke-Config $box @('-Set', "spaces.acme.howIWork=$bad", '-Hub')
        Assert-Equal "#424: howIWork=$bad is a stated refusal (exit 2)" 2 $refusedHow.ExitCode
        Assert-True "#424: ...naming the answers a Space may store" ($refusedHow.Output -match 'alone' -and $refusedHow.Output -match 'agents') $refusedHow.Output
    }
    Assert-Equal '#424: a refusal leaves the answer as it was' 'agents' (Get-HubSpace $box 'acme').howIWork
    [void](Invoke-Config $box @('-Unset', 'spaces.acme.howIWork', '-Hub'))
    Assert-True '#424: -Unset takes the answer off the Space again' (-not (Get-HubSpace $box 'acme').PSObject.Properties['howIWork']) (Get-HubText $box)

    # The suggestion's switch: a Space-scoped feature flag (consts.json
    # features.spaceScoped), written onto the Space's hub entry as a boolean.
    $sugOff = Invoke-Config $box @('-Set', 'spaces.acme.features.suggestions=false', '-Hub')
    Assert-Equal 'spaces.<slug>.features.suggestions=false -Hub exits 0' 0 $sugOff.ExitCode
    $sugSpace = Get-HubSpace $box 'acme'
    Assert-True 'the switch lands on the Space''s features as a boolean false' ($sugSpace.features -and $sugSpace.features.suggestions -is [bool] -and -not $sugSpace.features.suggestions) (Get-HubText $box)
    Assert-True 'and nothing of it reached config.local.json' ((Get-LocalConfigText $box) -notlike '*suggestions*') (Get-LocalConfigText $box)
    [void](Invoke-Config $box @('-Unset', 'spaces.acme.features.suggestions', '-Hub'))

    # The team size: a Space-scoped NUMBER with allowed values (consts.json
    # rituals.teamSizes), written onto the Space's hub entry as an int; a number
    # that is not a size is a stated refusal naming the sizes, and writes nothing.
    $team = Invoke-Config $box @('-Set', 'spaces.acme.features.teamSize=3', '-Hub')
    Assert-Equal 'spaces.<slug>.features.teamSize=3 -Hub exits 0' 0 $team.ExitCode
    $teamSpace = Get-HubSpace $box 'acme'
    Assert-True 'the size lands on the Space''s features as the number 3' ($teamSpace.features -and ($teamSpace.features.teamSize -is [int] -or $teamSpace.features.teamSize -is [long]) -and [int]$teamSpace.features.teamSize -eq 3) (Get-HubText $box)
    Assert-True 'and nothing of it reached config.local.json' ((Get-LocalConfigText $box) -notlike '*teamSize*') (Get-LocalConfigText $box)
    foreach ($bad in @('4', '0', '12', 'nine')) {
        $refusedTeam = Invoke-Config $box @('-Set', "spaces.acme.features.teamSize=$bad", '-Hub')
        Assert-Equal "teamSize=$bad is a stated refusal (exit 2)" 2 $refusedTeam.ExitCode
        Assert-True "...naming the sizes a Space may state" ($refusedTeam.Output -match '3, 6, 9') $refusedTeam.Output
    }
    Assert-Equal 'a refused size leaves the stored one as it was' 3 ([int](Get-HubSpace $box 'acme').features.teamSize)
    # Without -Hub an -Unset removes this machine's patch only: the hub's value
    # stands, and hub.json is not touched. This is why the settings form sends a
    # hub-held unset with -Hub.
    $hubBefore = Get-HubText $box
    $noHub = Invoke-Config $box @('-Unset', 'spaces.acme.features.teamSize')
    Assert-Equal '-Unset of a hub-held size without -Hub exits 0' 0 $noHub.ExitCode
    Assert-Equal '...and leaves hub.json as it was' $hubBefore (Get-HubText $box)
    [void](Invoke-Config $box @('-Unset', 'spaces.acme.features.teamSize', '-Hub'))
    Assert-True '-Unset takes the size off the Space again' (-not ((Get-HubSpace $box 'acme').features -and (Get-HubSpace $box 'acme').features.PSObject.Properties['teamSize'])) (Get-HubText $box)

    # The same two calls for a field the form draws as a text box.
    $hours = Invoke-Config $box @('-Set', 'spaces.acme.features.trainingHoursPerQuarter=8', '-Hub')
    Assert-Equal 'trainingHoursPerQuarter=8 -Hub exits 0' 0 $hours.ExitCode
    $hubBefore = Get-HubText $box
    [void](Invoke-Config $box @('-Unset', 'spaces.acme.features.trainingHoursPerQuarter'))
    Assert-Equal '-Unset of hub-held training hours without -Hub leaves hub.json as it was' $hubBefore (Get-HubText $box)
    [void](Invoke-Config $box @('-Unset', 'spaces.acme.features.trainingHoursPerQuarter', '-Hub'))
    Assert-True '-Unset with -Hub takes the training hours off the Space' (-not ((Get-HubSpace $box 'acme').features -and (Get-HubSpace $box 'acme').features.PSObject.Properties['trainingHoursPerQuarter'])) (Get-HubText $box)

    # The first write of the Azure on-ramp. Setting a field on the
    # SHIPPED org must patch it -- not add an org called "test" (its slug then) with status
    # local, which merged over Example and switched ADO off.
    $onramp = New-ConfigSandbox
    try {
        Set-HubRoot $onramp
        $r = Invoke-Config $onramp @('-Set', 'spaces.azure-demo.org=https://dev.azure.com/SomeOrg')
        Assert-Equal '#6: setting a shipped org''s field exits 0' 0 $r.ExitCode
        Assert-True '#6: ...and does not announce a new local org' ($r.Output -notmatch 'new org') $r.Output
        $patch = Get-HubSpace $onramp 'azure-demo'
        Assert-Equal '#6: the hub entry carries the field that was set' 'https://dev.azure.com/SomeOrg' $patch.org
        Assert-Equal '#6: ...and the promptsFolder both loaders require, the shipped one' 'azure-demo' $patch.promptsFolder
        Assert-True '#6: ...and NO name or status of its own to merge over the shipped ones' `
            (-not $patch.PSObject.Properties['name'] -and -not $patch.PSObject.Properties['status']) (Get-HubText $onramp)
        $listed = Read-ChildJson (Invoke-Config $onramp @('-List', '-AsJson')).Output '-List -AsJson'
        $eff = @{}
        foreach ($row in @($listed.settings)) { $eff[$row.key] = $row.value }
        Assert-Equal '#6: the merged org keeps its shipped name' 'Azure demo' $eff['spaces.azure-demo.name']
        # The Azure demo ships LOCAL with no address, so a cold machine never
        # reads it as unreachable; the patch still says nothing of its own, so the
        # shipped status stands until Connect (an address implies active) says so.
        Assert-Equal '#6: ...and the shipped status, which the patch does not override' 'local' $eff['spaces.azure-demo.status']
        Assert-Equal '#6: ...with the new address' 'https://dev.azure.com/SomeOrg' $eff['spaces.azure-demo.org']
    }
    finally { Remove-Item $onramp.Root -Recurse -Force -ErrorAction SilentlyContinue }

    # A shipped org edited through the hub: appended by slug, not written into
    # the committed file.
    [void](Invoke-Config $box @('-Set', 'spaces.azure-demo.status=active'))
    Assert-Equal 'a second org joins the hub' 2 @((Get-HubText $box | ConvertFrom-Json).spaces).Count
    $shipped = (Invoke-LockRetry 'read of a scratch file' { Get-Content (Join-Path $box.Pkg 'config.default.json') -Raw }) | ConvertFrom-Json
    Assert-Equal 'config.default.json is untouched' 'local' (@($shipped.spaces | Where-Object { $_.slug -eq 'azure-demo' })[0].status)

    # The OLDER spelling is still typed (stage 3): it lands on the same
    # row, the file is written in the new spelling, and the new name is said.
    $aliased = Invoke-Config $box @('-Set', 'orgs.acme.orgType=engagement')
    Assert-Equal 'the old typed spelling still exits 0' 0 $aliased.ExitCode
    Assert-Contains 'and is told the new name once' $aliased.Output 'orgs.acme.orgType is spaces.acme.orgType now'
    Assert-Equal 'and the value landed on the Space' 'engagement' (Get-HubSpace $box 'acme').orgType

    # -Local sends the same edit to this machine's patch instead.
    [void](Invoke-Config $box @('-Set', 'spaces.azure-demo.status=archive', '-Local'))
    $local = Get-LocalConfigText $box | ConvertFrom-Json
    Assert-Equal 'with -Local the override is this machine''s' 'archive' $local.spaces.'azure-demo'.status
    Assert-True 'written as spaces, not orgs' ($null -eq $local.PSObject.Properties['orgs'])
    Assert-Equal 'and the hub keeps what it had' 'active' (Get-HubSpace $box 'azure-demo').status

    # A file that still carries the OLD spelling comes out in the new one after
    # any write, with its values intact -- and the typed key is still the old
    # vocabulary (activeOrg), which is stage 3's to rename.
    $oldSpelling = "{ `"promptsRoot`": `"$($box.Hub -replace '\\', '/')`", `"activeOrg`": `"test`", `"orgs`": { `"test`": { `"status`": `"archive`" } }, `"email`": `"old@example.com`" }"
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path (Join-Path $box.Pkg 'config.local.json') -Value $oldSpelling -Encoding UTF8 }
    [void](Invoke-Config $box @('-Set', 'email=new@example.com'))
    $migrated = Get-LocalConfigText $box | ConvertFrom-Json
    Assert-Equal 'the old activeOrg is now activeSpace' 'test' $migrated.activeSpace
    Assert-True 'and activeOrg is gone' ($null -eq $migrated.PSObject.Properties['activeOrg'])
    Assert-Equal 'the old orgs patch is now spaces' 'archive' $migrated.spaces.test.status
    Assert-True 'and orgs is gone' ($null -eq $migrated.PSObject.Properties['orgs'])
    Assert-Equal 'the value that was set landed' 'new@example.com' $migrated.email
    [void](Invoke-Config $box @('-Set', 'activeOrg=azure-demo'))
    $active = Get-LocalConfigText $box | ConvertFrom-Json
    Assert-Equal '-Set activeOrg=<slug> writes activeSpace' 'azure-demo' $active.activeSpace
    Assert-True 'and never activeOrg' ($null -eq $active.PSObject.Properties['activeOrg'])

    # The Azure demo's OLD slug is accepted, written as the new one, and
    # the new name is said once.
    $oldSlug = Invoke-Config $box @('-Set', 'activeSpace=test')
    Assert-Equal '#116: -Set activeSpace=test exits 0' 0 $oldSlug.ExitCode
    Assert-Equal '#116: ...and writes the new slug' 'azure-demo' (Get-LocalConfigText $box | ConvertFrom-Json).activeSpace
    Assert-Contains '#116: ...and says the new name' $oldSlug.Output "it is 'azure-demo' now"
    $oldField = Invoke-Config $box @('-Set', 'spaces.test.tenant=contoso')
    Assert-Equal '#116: -Set spaces.test.<field> exits 0' 0 $oldField.ExitCode
    Assert-Equal '#116: ...and lands on the azure-demo entry' 'contoso' (Get-HubSpace $box 'azure-demo').tenant
    Assert-True '#116: ...without a test entry beside it' ($null -eq (Get-HubSpace $box 'test')) (Get-HubText $box)

    # A hub written before the rename carries a nameless `test` patch: a write to the
    # new slug goes INTO that entry, so its promptsFolder -- where the cards are
    # -- stands, and no second entry appears.
    $legacy = New-ConfigSandbox
    try {
        Set-HubRoot $legacy
        Invoke-LockRetry 'write of a scratch file' { Set-Content -Path (Join-Path $legacy.Hub 'hub.json') -Value '{ "hub": 1, "spaces": [ { "slug": "test", "promptsFolder": "test", "org": "https://dev.azure.com/SomeOrg" } ] }' -Encoding UTF8 }
        $r = Invoke-Config $legacy @('-Set', 'spaces.azure-demo.status=active')
        Assert-Equal '#116: a write to azure-demo over a legacy test patch exits 0' 0 $r.ExitCode
        $entries = @((Get-HubText $legacy | ConvertFrom-Json).spaces)
        Assert-Equal '#116: ...the hub still has one entry' 1 $entries.Count
        Assert-Equal '#116: ...the legacy one, its promptsFolder intact' 'test' $entries[0].promptsFolder
        Assert-Equal '#116: ...carrying the new status' 'active' $entries[0].status
    }
    finally { Remove-Item $legacy.Root -Recurse -Force -ErrorAction SilentlyContinue }

    # The hub's own declarations need -Hub.
    $refusedHub = Invoke-Config $box @('-Set', 'folders.growth=learning')
    Assert-Equal 'a hub declaration without -Hub is refused' 2 $refusedHub.ExitCode
    Assert-Contains 'and says which switch it wants' $refusedHub.Output '-Hub'
    $withHub = Invoke-Config $box @('-Set', 'folders.growth=learning', '-Hub')
    Assert-Equal 'with -Hub it lands' 0 $withHub.ExitCode
    Assert-Equal 'in hub.json' 'learning' (Get-HubText $box | ConvertFrom-Json).folders.growth

    # A required org field cannot be removed, even with -Hub.
    $required = Invoke-Config $box @('-Unset', 'spaces.acme.promptsFolder', '-Hub')
    Assert-Equal 'unsetting a required org field is refused' 2 $required.ExitCode
    Assert-Contains 'and names the way to retire an org instead' $required.Output 'status=archive'

    # A non-required one may go.
    $optional = Invoke-Config $box @('-Unset', 'spaces.acme.name', '-Hub')
    Assert-Equal 'a non-required hub field unsets' 0 $optional.ExitCode
    Assert-True 'and is gone from the entry' `
        ($null -eq (Get-HubSpace $box 'acme').PSObject.Properties['name'])

    # A WHOLE Space: -Unset spaces.<slug> -Hub un-declares it, and without
    # -Hub this machine's patch for it goes. Neither touches the Space's folder.
    [void](Invoke-Config $box @('-Set', 'spaces.gone.name=Gone'))
    [void](Invoke-Config $box @('-Set', 'spaces.gone.status=archive', '-Local'))
    $goneCards = Join-Path $box.Hub 'gone/current'
    New-Item -ItemType Directory -Path $goneCards -Force | Out-Null
    [System.IO.File]::WriteAllText((Join-Path $goneCards '9-kept.prompt.md'), "# 9`n", (New-Object System.Text.UTF8Encoding($false)))
    $whole = Invoke-Config $box @('-Unset', 'spaces.gone', '-Hub')
    Assert-Equal '#167: -Unset spaces.<slug> -Hub exits 0' 0 $whole.ExitCode
    Assert-True '#167: ...the entry leaves hub.json' ($null -eq (Get-HubSpace $box 'gone')) (Get-HubText $box)
    Assert-True '#167: ...the other Spaces stand' ($null -ne (Get-HubSpace $box 'acme'))
    Assert-True '#167: ...and the folder and its card are not touched' (Test-Path (Join-Path $goneCards '9-kept.prompt.md'))
    Assert-Contains "#167: ...this machine's patch is a separate key" (Get-LocalConfigText $box) '"gone"'
    $patch = Invoke-Config $box @('-Unset', 'spaces.gone')
    Assert-Equal "#167: -Unset spaces.<slug> drops this machine's patch" 0 $patch.ExitCode
    Assert-True '#167: ...from config.local.json' ((Get-LocalConfigText $box) -notmatch '"gone"') (Get-LocalConfigText $box)
    $nobody = Invoke-Config $box @('-Unset', 'spaces.nobody', '-Hub')
    Assert-True '#167: a Space nobody declared is nothing to remove, not an error' ($nobody.ExitCode -eq 0 -and $nobody.Output -match 'nothing to remove') $nobody.Output
    # Out of the Azure demo first -- it is this sandbox's shipped active Space.
    [void](Invoke-Config $box @('-Set', 'activeSpace=acme'))
    $shippedOne = Invoke-Config $box @('-Unset', 'spaces.azure-demo', '-Hub')
    Assert-Equal '#167: a Space config.default.json ships is refused' 2 $shippedOne.ExitCode
    Assert-Contains '#167: ...with one sentence naming the file' $shippedOne.Output 'config.default.json ships'
    $here = Invoke-Config $box @('-Unset', 'spaces.acme', '-Hub')
    Assert-Equal '#167: the Space you are in is refused' 2 $here.ExitCode
    Assert-Contains '#167: ...switch first' $here.Output 'SwitchSpace'
    Assert-True '#167: ...and stays declared' ($null -ne (Get-HubSpace $box 'acme'))
    [void](Invoke-Config $box @('-Unset', 'activeSpace'))
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally { Remove-Item $box.Root -Recurse -Force -ErrorAction SilentlyContinue }

# -- Refusals ------------------------------------------------------------------

Write-Host ''
Write-Host '-- Refusals state the reason and exit 2 ------------------' -ForegroundColor Cyan

$box = New-ConfigSandbox
try {
    $teamKey = Invoke-Config $box @('-Set', 'commands=nope')
    Assert-Equal 'a key that lives only in config.default.json is refused' 2 $teamKey.ExitCode
    Assert-Contains 'and the sentence names that file' $teamKey.Output 'config.default.json, which this command never writes'

    $unknown = Invoke-Config $box @('-Set', 'nonsense=1')
    Assert-Equal 'an unknown key is refused' 2 $unknown.ExitCode
    Assert-Contains 'by name' $unknown.Output "Unknown setting 'nonsense'"

    $badBool = Invoke-Config $box @('-Set', 'features.growth=yes')
    Assert-Equal 'a value outside the type is refused' 2 $badBool.ExitCode
    Assert-Contains 'saying what the type is' $badBool.Output 'true or false'

    $badEnum = Invoke-Config $box @('-Set', 'storeSync=rsync')
    Assert-Equal 'a value outside an enum is refused' 2 $badEnum.ExitCode
    Assert-Contains 'listing the values it takes' $badEnum.Output 'git, none'

    $badOrg = Invoke-Config $box @('-Set', 'activeOrg=nowhere')
    Assert-Equal 'an unknown activeOrg is refused' 2 $badOrg.ExitCode
    Assert-Contains 'naming the value it could not place' $badOrg.Output "'nowhere' is not a Space this machine knows."
    Assert-Contains 'listing the Spaces this machine knows' $badOrg.Output 'Available: azure-demo'
    Assert-Contains 'and how to add one' $badOrg.Output 'Config -Set spaces.<slug>.name=<name>'

    # One row per input the activeSpace check distinguishes. Every value the
    # schema's own list check refused is still refused with exit 2, and every
    # one it accepted is still accepted; only the sentence is the writer's.
    $spBox = New-ConfigSandbox
    Set-HubRoot $spBox
    [void](Invoke-Config $spBox @('-Set', 'spaces.hubonly.name=Hub Only', '-Hub'))
    $spaceRows = @(
        @{ Name = 'a shipped Space'; Value = 'azure-demo'; Ok = $true; Written = 'azure-demo' }
        @{ Name = 'a Space only the hub declares'; Value = 'hubonly'; Ok = $true; Written = 'hubonly' }
        @{ Name = 'a different case of a shipped slug'; Value = 'Azure-Demo'; Ok = $true; Written = 'azure-demo' }
        @{ Name = 'a different case of a hub slug'; Value = 'HubOnly'; Ok = $true; Written = 'hubonly' }
        @{ Name = 'a slug with spaces around it'; Value = ' azure-demo '; Ok = $true; Written = 'azure-demo' }
        @{ Name = 'an unknown slug'; Value = 'nowhere'; Ok = $false; Shown = 'nowhere' }
        @{ Name = 'an empty value'; Value = ''; Ok = $false; Shown = '' }
        @{ Name = 'a value of spaces only'; Value = '   '; Ok = $false; Shown = '' }
        @{ Name = 'a slug with a space inside'; Value = 'azure demo'; Ok = $false; Shown = 'azure demo' }
        @{ Name = 'a value of odd characters'; Value = 'a/b;c$d'; Ok = $false; Shown = 'a/b;c$d' }
    )
    foreach ($row in $spaceRows) {
        [void](Invoke-Config $spBox @('-Set', 'activeSpace=azure-demo'))
        $r = Invoke-Config $spBox @('-Set', "activeSpace=$($row.Value)")
        if ($row.Ok) {
            Assert-Equal "activeSpace, $($row.Name): accepted" 0 $r.ExitCode
            Assert-Equal "activeSpace, $($row.Name): written as the Space spells it" $row.Written (Get-LocalConfigText $spBox | ConvertFrom-Json).activeSpace
        }
        else {
            Assert-Equal "activeSpace, $($row.Name): refused with exit 2" 2 $r.ExitCode
            Assert-Contains "activeSpace, $($row.Name): in the writer's sentence" $r.Output "'$($row.Shown)' is not a Space this machine knows."
            Assert-Contains "activeSpace, $($row.Name): the hint names the Spaces" $r.Output 'Available: azure-demo, hubonly.'
            Assert-Equal "activeSpace, $($row.Name): nothing written" 'azure-demo' (Get-LocalConfigText $spBox | ConvertFrom-Json).activeSpace
        }
    }
    # A machine with no Spaces at all has nothing to check a slug against, so any
    # value is accepted as typed and no hint listing Spaces is printed.
    $noSpBox = New-ConfigSandbox
    $noSpPath = Join-Path $noSpBox.Pkg 'config.default.json'
    $noSpCfg = Invoke-LockRetry 'read of a scratch file' { Get-Content $noSpPath -Raw -Encoding UTF8 | ConvertFrom-Json }
    $noSpCfg.spaces = @()
    $noSpCfg.PSObject.Properties.Remove('activeSpace')
    Invoke-LockRetry 'write of a scratch file' { [System.IO.File]::WriteAllText($noSpPath, ($noSpCfg | ConvertTo-Json -Depth 30)) }
    Set-HubRoot $noSpBox
    $noSpace = Invoke-Config $noSpBox @('-Set', 'activeSpace=nowhere')
    Assert-Equal 'activeSpace, no Spaces declared: any value is accepted' 0 $noSpace.ExitCode
    Assert-Equal 'activeSpace, no Spaces declared: written as typed' 'nowhere' (Get-LocalConfigText $noSpBox | ConvertFrom-Json).activeSpace
    Assert-True 'activeSpace, no Spaces declared: no empty Available list is printed' ($noSpace.Output -notlike '*Available:*') $noSpace.Output
    # The other paths an unknown slug can take are refused the same way, and
    # write nothing -- not even the other pair of a batch.
    [void](Invoke-Config $spBox @('-Set', 'activeSpace=azure-demo'))
    $hubPath = Invoke-Config $spBox @('-Set', 'activeSpace=nowhere', '-Hub')
    Assert-Equal 'activeSpace=nowhere with -Hub: refused with exit 2' 2 $hubPath.ExitCode
    Assert-Equal 'activeSpace=nowhere with -Hub: nothing written' 'azure-demo' (Get-LocalConfigText $spBox | ConvertFrom-Json).activeSpace
    $pairsRun = Invoke-ConfigChild -NonInteractive -Command ("& '" + ($spBox.Script -replace "'", "''") + "' -Set 'email=x@example.com','activeSpace=nowhere'; exit `$LASTEXITCODE")
    $pairs = @{ Output = $pairsRun.Output; ExitCode = $pairsRun.ExitCode }
    Assert-Equal 'a two-pair -Set with an unknown Space: refused with exit 2' 2 $pairs.ExitCode
    Assert-True '...and the email was not written either' ((Get-LocalConfigText $spBox | ConvertFrom-Json).PSObject.Properties['email'] -eq $null) (Get-LocalConfigText $spBox)
    $jsonForm = Invoke-Config $spBox @('-Set', '{"activeSpace":"nowhere"}')
    Assert-Equal 'the JSON-object form with an unknown Space: refused with exit 2' 2 $jsonForm.ExitCode
    Assert-Equal '...and nothing written' 'azure-demo' (Get-LocalConfigText $spBox | ConvertFrom-Json).activeSpace

    # Two Spaces whose slugs differ only in case: a value matching both is
    # ambiguous and refused, as it always was.
    $dupBox = New-ConfigSandbox
    $dupPath = Join-Path $dupBox.Pkg 'config.default.json'
    $dupCfg = Invoke-LockRetry 'read of a scratch file' { Get-Content $dupPath -Raw -Encoding UTF8 | ConvertFrom-Json }
    $dupSecond = ($dupCfg.spaces[0] | ConvertTo-Json -Depth 30 | ConvertFrom-Json)
    $dupSecond.slug = 'Azure-Demo'
    $dupCfg.spaces = @($dupCfg.spaces[0], $dupSecond)
    Invoke-LockRetry 'write of a scratch file' { [System.IO.File]::WriteAllText($dupPath, ($dupCfg | ConvertTo-Json -Depth 30)) }
    Set-HubRoot $dupBox
    $dup = Invoke-Config $dupBox @('-Set', 'activeSpace=AZURE-DEMO')
    Assert-Equal 'activeSpace matching two slugs that differ in case: refused with exit 2' 2 $dup.ExitCode
    Assert-True '...and nothing written' ((Get-LocalConfigText $dupBox) -notlike '*activeSpace*') (Get-LocalConfigText $dupBox)
    $schemaActive = @((Invoke-Config $spBox @('-Schema', '-AsJson')).Output | ConvertFrom-Json | Where-Object { $_.key -eq 'activeSpace' })
    Assert-True 'the schema still lists the Spaces as the values activeSpace takes' ($schemaActive.Count -eq 1 -and (@($schemaActive[0].allowed) -contains 'hubonly') -and (@($schemaActive[0].allowed) -contains 'azure-demo')) ($schemaActive | ConvertTo-Json -Compress)

    $badPair = Invoke-Config $box @('-Set', 'emailyou@example.com')
    Assert-Equal 'something that is not key=value is refused' 2 $badPair.ExitCode
    Assert-Contains 'showing the shape' $badPair.Output 'key=value'

    $noHub = Invoke-Config $box @('-Set', 'spaces.acme.status=archive')
    Assert-Equal 'an org edit with no hub is refused' 2 $noHub.ExitCode
    Assert-Contains 'and says to set promptsRoot first' $noHub.Output 'promptsRoot'

    Assert-True 'no file was written by any refusal' (-not (Test-Path (Join-Path $box.Pkg 'config.local.json')))

    # -Unset is a write too, so the team's file is as out of reach to it as to -Set.
    $defaultPath = Join-Path $box.Pkg 'config.default.json'
    $defaultBefore = Invoke-LockRetry 'read of a scratch file' { [System.IO.File]::ReadAllBytes($defaultPath) -join ',' }
    $unsetTeam = Invoke-Config $box @('-Unset', 'commands')
    Assert-Equal '-Unset of a key that lives only in config.default.json is refused' 2 $unsetTeam.ExitCode
    Assert-Contains '-Unset gives the same sentence as -Set' $unsetTeam.Output 'config.default.json, which this command never writes'
    $unsetShipped = Invoke-Config $box @('-Unset', 'spaces.azure-demo')
    Assert-Equal "-Unset of a shipped Space without -Hub removes only this machine's patch, so there is nothing to remove and it exits 0" 0 $unsetShipped.ExitCode
    Assert-Contains '...and says there was nothing to remove' $unsetShipped.Output 'nothing to remove'
    $unsetShippedHub = Invoke-Config $box @('-Unset', 'spaces.azure-demo', '-Hub')
    Assert-Equal '-Unset of a shipped Space with -Hub and no hub is refused' 2 $unsetShippedHub.ExitCode
    Assert-Contains '...naming promptsRoot' $unsetShippedHub.Output 'promptsRoot'
    $defaultAfter = Invoke-LockRetry 'read of a scratch file' { [System.IO.File]::ReadAllBytes($defaultPath) -join ',' }
    Assert-True 'config.default.json is byte-identical after the -Unset cases' ($defaultBefore -eq $defaultAfter)
    Assert-True '...and no -Unset case created config.local.json or hub.json' ((-not (Test-Path (Join-Path $box.Pkg 'config.local.json'))) -and (-not (Test-Path (Join-Path $box.Hub 'hub.json'))))

    # With a hub declared the shipped Space is refused by the file's name.
    $hubbed = New-ConfigSandbox
    try {
        Set-HubRoot $hubbed
        [void](Invoke-Config $hubbed @('-Set', 'spaces.acme.name=Acme', '-Hub'))
        [void](Invoke-Config $hubbed @('-Set', 'activeSpace=acme'))
        $paths = @((Join-Path $hubbed.Pkg 'config.default.json'), (Join-Path $hubbed.Pkg 'config.local.json'), (Join-Path $hubbed.Hub 'hub.json'))
        $snap = { ($paths | ForEach-Object { Invoke-LockRetry 'read of a scratch file' { [System.IO.File]::ReadAllBytes($_) -join ',' } }) -join '|' }
        $before = & $snap
        $teamHub = Invoke-Config $hubbed @('-Unset', 'commands')
        Assert-Equal '-Unset of a team key with a hub declared is refused' 2 $teamHub.ExitCode
        Assert-Contains '...by the file' $teamHub.Output 'config.default.json, which this command never writes'
        $shipHub = Invoke-Config $hubbed @('-Unset', 'spaces.azure-demo', '-Hub')
        Assert-Equal '-Unset of a shipped Space with -Hub is refused' 2 $shipHub.ExitCode
        Assert-Contains '...by the file' $shipHub.Output 'config.default.json ships'
        $shipLocal = Invoke-Config $hubbed @('-Unset', 'spaces.azure-demo')
        Assert-Equal '-Unset of a shipped Space without -Hub has no patch to remove' 0 $shipLocal.ExitCode
        Assert-True 'default, local and hub files are byte-identical after all three' ($before -eq (& $snap))
    }
    finally { Remove-Item $hubbed.Root -Recurse -Force -ErrorAction SilentlyContinue }

    # A refusal in the middle of a batch changes nothing, which is why every
    # pair is validated before the first write. The batch is the JSON form,
    # because that is the one a browser sends.
    $batch = Invoke-Config $box @('-Set', '{"email":"someone@example.com","features.growth":"maybe"}')
    Assert-Equal 'a batch with one bad pair is refused' 2 $batch.ExitCode
    Assert-True 'and the good pair was not written either' (-not (Test-Path (Join-Path $box.Pkg 'config.local.json')))

    # The no-hub hint names the verb with the configured prefix: default, then p20.
    Assert-Contains 'default prefix: the no-hub hint names tkConfig' $noHub.Output 'Set promptsRoot first: tkConfig -Set promptsRoot=<path to your hub>.'
    [void](Invoke-Config $box @('-Set', 'commandPrefix=p20'))
    $noHub20 = Invoke-Config $box @('-Set', 'spaces.acme.status=archive')
    Assert-Equal 'p20: a hub key with no hub is refused' 2 $noHub20.ExitCode
    Assert-Contains 'p20: the no-hub hint names p20Config' $noHub20.Output 'Set promptsRoot first: p20Config -Set promptsRoot=<path to your hub>.'
    [void](Invoke-Config $box @('-Unset', 'commandPrefix'))
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally { Remove-Item $box.Root -Recurse -Force -ErrorAction SilentlyContinue }

# -- The JSON object form, which is how the agent carries a batch ---------------

Write-Host ''
Write-Host '-- The JSON form the bridge carries ----------------------' -ForegroundColor Cyan

$box = New-ConfigSandbox
try {
    $json = '{"email":"someone@example.com","features.growth":true,"web.corsOrigins":["http://localhost:5174"]}'
    $result = Invoke-Config $box @('-Set', $json)
    Assert-Equal 'a JSON object of pairs is accepted' 0 $result.ExitCode
    $local = Get-LocalConfigText $box | ConvertFrom-Json
    Assert-Equal 'the string value lands' 'someone@example.com' $local.email
    Assert-Equal 'the boolean lands as a boolean' $true $local.features.growth
    Assert-Equal 'the array lands as an array' 'http://localhost:5174' (@($local.web.corsOrigins) -join ',')

    $unsetJson = Invoke-Config $box @('-Unset', '["email"]')
    Assert-Equal 'a JSON array of keys unsets' 0 $unsetJson.ExitCode
    Assert-True 'and the key is gone' ($null -eq (Get-LocalConfigText $box | ConvertFrom-Json).PSObject.Properties['email'])

    $schemaJson = Invoke-Config $box @('-Schema', '-AsJson')
    Assert-Equal '-Schema -AsJson exits 0' 0 $schemaJson.ExitCode
    $rows = $null
    try { $rows = $schemaJson.Output | ConvertFrom-Json } catch { $null = $_ }
    Assert-True '-Schema -AsJson parses' ($null -ne $rows) $schemaJson.Output
    if ($rows) {
        Assert-True 'and every row carries a help line' (@($rows | Where-Object { -not $_.help }).Count -eq 0)
        Assert-True 'and a scope' (@($rows | Where-Object { -not $_.scope }).Count -eq 0)
    }
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally { Remove-Item $box.Root -Recurse -Force -ErrorAction SilentlyContinue }

# -- The orgs a person is offered: isDemoDismissed ------------------------------
# ONE table, two readers: Tests/test_offered_orgs.py runs the agent's copy of the
# rule over the same file.
Write-Host ''
Write-Host '-- Select-P20SwitcherSpaces: a dismissed Example org and a retired Space are not offered --' -ForegroundColor Cyan
. (Join-Path $pkgRoot 'Scripts/Select-OfferedSpaces.ps1')
$offeredTable = (Get-Content (Join-Path $PSScriptRoot 'fixtures/offered-orgs/table.json') -Raw | ConvertFrom-Json).rows
foreach ($row in $offeredTable) {
    $org = [pscustomobject]@{ slug = 'test'; example = [bool]$row.example }
    if ($row.retired) { $org | Add-Member -NotePropertyName status -NotePropertyValue 'archive' }
    $active = 'other'
    if ($row.active) { $active = 'test' }
    $got = Select-P20SwitcherSpaces -Spaces @($org) -ActiveSpace $active -Dismissed ([bool]$row.dismissed)
    Assert-True $row.why ((@($got).Count -eq 1) -eq [bool]$row.offered) "got $(@($got).Count) org(s)"
}
$retiredOrg = [pscustomobject]@{ slug = 'gone'; status = 'archive' }
# Assigned first, as the loop above does: both return `, $list`, so @(<call>) would
# count the empty list itself as one item.
$keptRetired = Select-P20OfferedSpaces -Spaces @($retiredOrg) -ActiveSpace 'other' -Dismissed $false
$droppedRetired = Select-P20SwitcherSpaces -Spaces @($retiredOrg) -ActiveSpace 'other' -Dismissed $false
Assert-True 'the offered list keeps a retired Space; only the switcher drops it' (
    @($keptRetired).Count -eq 1 -and @($droppedRetired).Count -eq 0) "offered $(@($keptRetired).Count), switcher $(@($droppedRetired).Count)"

# -- spaces.<slug>.projects: the field discovery writes (settings by workflow W2) --
Write-Host ''
Write-Host '-- spaces.<slug>.projects: two forms, one field --' -ForegroundColor Cyan
$box = New-ConfigSandbox
try {
    Set-HubRoot $box
    $r = Invoke-Config $box @('-Set', 'spaces.acme.projects=Alpha/alpha-repo; Beta', '-Hub')
    Assert-Equal 'the shorthand form is accepted' 0 $r.ExitCode $r.Output
    $acme = Get-HubSpace $box 'acme'
    Assert-Equal 'two projects landed' 2 @($acme.projects).Count
    Assert-Equal 'a name and its repo' 'alpha-repo' @($acme.projects)[0].repo
    Assert-Equal 'a name without a repo' 'Beta' @($acme.projects)[1].name
    Assert-True 'and no repo where none was given -- said as hasRepo false, which MyWork reads' ($null -eq @($acme.projects)[1].PSObject.Properties['repo'] -and @($acme.projects)[1].hasRepo -eq $false)
    $r2 = Invoke-Config $box @('-Set', 'spaces.acme.projects=[{"name":"Gamma","repo":"g","defaultBranch":"main","hasRepo":true,"colour":"teal"}]', '-Hub')
    Assert-Equal 'the JSON form is accepted' 0 $r2.ExitCode $r2.Output
    Assert-Equal 'and replaces the list' 'Gamma' @((Get-HubSpace $box 'acme').projects)[0].name
    Assert-Equal 'keeping every key the entry carried, known or not' 'teal' @((Get-HubSpace $box 'acme').projects)[0].colour
    $r3 = Invoke-Config $box @('-Set', 'spaces.acme.projects=/nameless', '-Hub')
    Assert-Equal 'a project with no name is refused' 2 $r3.ExitCode $r3.Output
    Assert-Contains 'and the refusal names the shape' $r3.Output 'Name/repo'
    $r4 = Invoke-Config $box @('-Set', 'spaces.acme.projects=', '-Hub')
    Assert-Equal 'an empty value clears the list' 0 $r4.ExitCode $r4.Output
    Assert-Equal 'to nothing' 0 @((Get-HubSpace $box 'acme').projects).Count
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally { Remove-Item $box.Root -Recurse -Force -ErrorAction SilentlyContinue }

# -- A Teams recipient: declared through Config, never by hand ------------------
# Two patterns: managerWorkflow.communication.recipients.<key>.<field> is this
# machine's, and spaces.<slug>.communication.recipients.<key>.<field> is the
# Space's. The rest of managerWorkflow stays the team's -- the trap is that the
# machine pattern row would hide the team's managerWorkflow row.
Write-Host ''
Write-Host '-- A Teams recipient: two patterns, one writer ----------' -ForegroundColor Cyan
$recipientRows = @($schemaRows | Where-Object { $_.key -like 'managerWorkflow.communication.recipients.<key>.*' })
Assert-Equal 'the schema has a machine row per recipient field' 'type,display,webhookEnv' (@($recipientRows | ForEach-Object { ($_.key -split '\.')[-1] }) -join ',')
Assert-True 'and every one is the machine''s' (@($recipientRows | Where-Object { $_.scope -ne 'machine' }).Count -eq 0)
$typeRow = @($recipientRows | Where-Object { $_.key -like '*.type' })[0]
$recipientConsts = (Get-Content (Join-Path $pkgRoot 'consts.json') -Raw | ConvertFrom-Json).communication
Assert-Equal 'a type takes the contract''s words, webhook types then deferred' `
    ((@($recipientConsts.webhookRecipientTypes) + @($recipientConsts.deferredRecipientTypes)) -join ', ') (@($typeRow.allowed) -join ', ')
Assert-Equal 'which are channel, chat and person' 'channel, chat, person' (@($typeRow.allowed) -join ', ')
Assert-True 'managerWorkflow itself is still the team''s row' `
    (@($schemaRows | Where-Object { $_.key -eq 'managerWorkflow' -and $_.scope -eq 'default' }).Count -eq 1)
Assert-True 'and aliases is still not a team row' (@($schemaRows | Where-Object { $_.key -eq 'aliases' }).Count -eq 0)
Assert-True 'the Space''s recipient rows are hub.json''s' `
    (@($schemaRows | Where-Object { $_.key -like 'spaces.<slug>.communication.recipients.<key>.*' -and $_.scope -eq 'org' }).Count -eq 3)
$box = New-ConfigSandbox
try {
    Set-HubRoot $box
    foreach ($pair in @('managerWorkflow.communication.recipients.mom.type=chat',
            'managerWorkflow.communication.recipients.mom.display=Mom',
            'managerWorkflow.communication.recipients.mom.webhookEnv=TEAMS_WEBHOOK_MOM')) {
        $r = Invoke-Config $box @('-Set', $pair)
        Assert-Equal "-Set $($pair.Split('=')[0].Split('.')[-1]) of a recipient exits 0" 0 $r.ExitCode $r.Output
    }
    $local = Get-LocalConfigText $box | ConvertFrom-Json
    $mom = $local.managerWorkflow.communication.recipients.mom
    Assert-Equal 'the type lands in config.local.json' 'chat' $mom.type
    Assert-Equal 'and the display' 'Mom' $mom.display
    Assert-Equal 'and the variable''s NAME' 'TEAMS_WEBHOOK_MOM' $mom.webhookEnv
    Assert-True 'and nothing of it reaches hub.json' ((Get-HubText $box) -notlike '*TEAMS_WEBHOOK_MOM*') (Get-HubText $box)
    Assert-True 'and the shipped recipient is not copied in beside it' ($null -eq $local.managerWorkflow.communication.recipients.PSObject.Properties['manager'])
    $upper = Invoke-Config $box @('-Set', 'managerWorkflow.communication.recipients.mom.type=CHAT')
    Assert-Equal 'a type in other capitals is accepted' 0 $upper.ExitCode $upper.Output
    Assert-Equal 'and written as the contract spells it' 'chat' (Get-LocalConfigText $box | ConvertFrom-Json).managerWorkflow.communication.recipients.mom.type

    $pager = Invoke-Config $box @('-Set', 'managerWorkflow.communication.recipients.mom.type=pager')
    Assert-Equal 'an unknown type is refused' 2 $pager.ExitCode
    Assert-Contains 'naming the allowed values' $pager.Output 'channel, chat, person'
    $url = Invoke-Config $box @('-Set', 'managerWorkflow.communication.recipients.mom.webhookEnv=https://example.invalid/hook')
    Assert-Equal 'a URL where the variable''s name goes is refused' 2 $url.ExitCode
    Assert-True 'and the refusal does not echo the URL' ($url.Output -notlike '*example.invalid*') $url.Output
    Assert-True 'and no file carries it' ((Get-LocalConfigText $box) -notlike '*example.invalid*')
    $plain = Invoke-Config $box @('-Set', 'managerWorkflow.communication.recipients.mom.webhookEnv=MOM_HOOK')
    Assert-Equal 'a variable without the webhook prefix is refused' 2 $plain.ExitCode
    Assert-Contains 'naming the prefix' $plain.Output 'TEAMS_WEBHOOK_<NAME>'
    $field = Invoke-Config $box @('-Set', 'managerWorkflow.communication.recipients.mom.colour=blue')
    Assert-Equal 'a field a recipient does not have is refused' 2 $field.ExitCode
    Assert-Contains 'naming the fields' $field.Output 'type, display, webhookEnv'
    foreach ($bad in @('managerWorkflow.communication.recipients.a.b.type', 'managerWorkflow.communication.recipients.mom', 'managerWorkflow.communication.recipients')) {
        $r = Invoke-Config $box @('-Set', "$bad=x")
        Assert-Equal "'$bad' is refused for its shape" 2 $r.ExitCode
        Assert-Contains 'naming the shape' $r.Output 'recipients.<key>.<field>'
    }
    $digit = Invoke-Config $box @('-Set', 'managerWorkflow.communication.recipients.9x.type=chat')
    Assert-Equal 'a key that starts with a digit is refused' 2 $digit.ExitCode
    Assert-Contains 'saying what a key is' $digit.Output 'cannot be a recipient''s key'

    # The other side of the trap: the rest of managerWorkflow is the team's.
    foreach ($teamKey in @('managerWorkflow.retroChannel', 'managerWorkflow', 'managerWorkflow.communication.other')) {
        $r = Invoke-Config $box @('-Set', "$teamKey=x")
        Assert-Equal "'$teamKey' is refused" 2 $r.ExitCode
        Assert-Contains 'as the team''s, not as unknown' $r.Output 'config.default.json, which this command never writes'
    }

    # The Space's own: hub.json, or -Local for this machine's patch.
    $team = Invoke-Config $box @('-Set', 'spaces.azure-demo.communication.recipients.team.type=channel')
    Assert-Equal 'a Space''s recipient is accepted' 0 $team.ExitCode $team.Output
    $demo = Get-HubSpace $box 'azure-demo'
    Assert-Equal 'and nests under the Space''s entry in hub.json' 'channel' $demo.communication.recipients.team.type
    $teamLocal = Invoke-Config $box @('-Set', 'spaces.azure-demo.communication.recipients.team.display=Team', '-Local')
    Assert-Equal 'with -Local it is accepted' 0 $teamLocal.ExitCode $teamLocal.Output
    Assert-Equal 'and lands in this machine''s patch' 'Team' (Get-LocalConfigText $box | ConvertFrom-Json).spaces.'azure-demo'.communication.recipients.team.display
    $spaceBad = Invoke-Config $box @('-Set', 'spaces.azure-demo.communication.recipients.team.type=pager')
    Assert-Equal 'a Space''s recipient takes the same types' 2 $spaceBad.ExitCode
    Assert-Contains 'and names them' $spaceBad.Output 'channel, chat, person'
    $spaceShape = Invoke-Config $box @('-Set', 'spaces.azure-demo.communication.recipients.team=x')
    Assert-Equal 'a Space''s recipient with no field is refused' 2 $spaceShape.ExitCode
    Assert-Contains 'naming the shape' $spaceShape.Output 'spaces.<slug>.communication.recipients.<key>.<field>'

    # -Unset one field, then the last: the recipient goes with its last field.
    $un = Invoke-Config $box @('-Unset', 'managerWorkflow.communication.recipients.mom.display')
    Assert-Equal '-Unset of one field exits 0' 0 $un.ExitCode $un.Output
    $mom = (Get-LocalConfigText $box | ConvertFrom-Json).managerWorkflow.communication.recipients.mom
    Assert-True 'and takes only that field' ($null -eq $mom.PSObject.Properties['display'] -and $mom.type -eq 'chat') (Get-LocalConfigText $box)
    [void](Invoke-Config $box @('-Unset', 'managerWorkflow.communication.recipients.mom.type'))
    [void](Invoke-Config $box @('-Unset', 'managerWorkflow.communication.recipients.mom.webhookEnv'))
    $recips = (Get-LocalConfigText $box | ConvertFrom-Json).managerWorkflow.communication.recipients
    Assert-True 'the recipient goes with its last field' ($null -eq $recips.PSObject.Properties['mom']) (Get-LocalConfigText $box)
    [void](Invoke-Config $box @('-Unset', 'spaces.azure-demo.communication.recipients.team.type', '-Hub'))
    $demo = Get-HubSpace $box 'azure-demo'
    Assert-True 'and a Space''s, from hub.json' ($null -eq $demo.communication.recipients.PSObject.Properties['team']) (Get-HubText $box)

    $schema = Invoke-Config $box @('-Schema')
    Assert-Contains '-Schema prints the machine pattern' $schema.Output 'managerWorkflow.communication.recipients.<key>.type'
    Assert-Contains 'and the Space''s' $schema.Output 'spaces.<slug>.communication.recipients.<key>.type'
    $list = Invoke-Config $box @('-List', '-AsJson')
    Assert-True '-List (the web''s form) lists no pattern row' ($list.Output -notlike '*<key>*') $list.Output
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally { Remove-Item $box.Root -Recurse -Force -ErrorAction SilentlyContinue }

# SwitchSpace Status offers what the rule says, and the switch is the Config verb's.
$box = New-ConfigSandbox
try {
    $switch = Join-Path $box.Pkg 'Scripts/Switch-Mode.ps1'
    # With no module loaded, SwitchSpace reads the Spaces from the package's own
    # config: give the sandbox's a second org, and make it the active one.
    $defaultPath = Join-Path $box.Pkg 'config.default.json'
    $shipped = (Invoke-LockRetry 'read of a scratch file' { Get-Content $defaultPath -Raw }) | ConvertFrom-Json
    $shipped.spaces = @($shipped.spaces) + @([pscustomobject]@{ slug = 'other'; name = 'Other'; status = 'local'; promptsFolder = 'other' }) +
        @([pscustomobject]@{ slug = 'retired-one'; name = 'Retired One'; status = 'archive'; promptsFolder = 'retired-one' })
    $shipped.activeSpace = 'other'
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path $defaultPath -Value ($shipped | ConvertTo-Json -Depth 20) -Encoding utf8 }
    $before = (Invoke-ConfigChild -File $switch -Arguments 'Status').Output
    Assert-True 'SwitchSpace Status offers the Azure demo until it is dismissed' ($before -match '(?m)^\s+azure-demo\s+Azure demo') $before
    $set = Invoke-Config $box @('-Set', 'isDemoDismissed=true')
    Assert-Equal 'Config -Set isDemoDismissed=true exits 0' 0 $set.ExitCode
    $after = (Invoke-ConfigChild -File $switch -Arguments 'Status').Output
    Assert-True 'and then it is not offered' ($after -notmatch '(?m)^\s+azure-demo\s+Azure demo') $after
    Assert-True 'while the org you are in still is' ($after -match '->\s*other') $after
    Assert-True 'a retired Space is not offered while you are in another' ($after -notmatch 'Retired One' -and $before -notmatch 'Retired One') $after
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally { Remove-Item $box.Root -Recurse -Force -ErrorAction SilentlyContinue }

# web.agentPort is a port: -Set refuses a number outside 1 to 65535, and a file that already holds
# one still loads, with Agent (typed as a verb, in a fresh shell over a scratch package) refusing
# in a sentence that names the key, the value and the range. "Not set" stays its own answer.
$box = New-ConfigSandbox
try {
    foreach ($row in @(@{ V = '0'; Ok = $false }, @{ V = '-1'; Ok = $false }, @{ V = '70000'; Ok = $false }, @{ V = '65536'; Ok = $false },
            @{ V = '1'; Ok = $true }, @{ V = '65535'; Ok = $true })) {
        $res = Invoke-Config $box @('-Set', "web.agentPort=$($row.V)")
        if ($row.Ok) {
            Assert-True "Config -Set web.agentPort=$($row.V): accepted, exit 0, written" ($res.ExitCode -eq 0 -and (Get-LocalConfigText $box) -match ('"agentPort":\s*' + $row.V + '\b')) $res.Output
        }
        else {
            $held = Get-LocalConfigText $box
            Assert-True "Config -Set web.agentPort=$($row.V): one stated refusal naming the range, exit 2, nothing written" (
                $res.ExitCode -eq 2 -and $res.Output.Contains("web.agentPort is a whole number from 1 to 65535 -- got '$($row.V)'.") -and
                (@([regex]::Matches($res.Output, '(?m)^Error: ')).Count -eq 1) -and ((Get-LocalConfigText $box) -eq $held)) $res.Output
        }
    }
}
catch { Assert-True 'the web.agentPort -Set rows ran to the end' $false $_.Exception.Message }
finally { Remove-Item $box.Root -Recurse -Force -ErrorAction SilentlyContinue }

# Help never refuses: the port a help line names is the configured one only when it is a port.
# A value that is not one (0 included) leaves the shipped default's, and nothing throws.
$helpPortDir = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-config-helpport-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $helpPortDir -Force | Out-Null
try {
    [System.IO.File]::WriteAllText((Join-Path $helpPortDir 'config.default.json'), '{ "web": { "agentPort": 4100 } }', (New-Object System.Text.UTF8Encoding($false)))
    $helpScript = Join-Path $pkgRoot 'Scripts/Show-ConfigHelp.ps1'
    foreach ($row in @(@{ J = $null; Want = 4100 }, @{ J = '0'; Want = 4100 }, @{ J = '4222'; Want = 4222 }, @{ J = '65535'; Want = 65535 },
            @{ J = '65536'; Want = 4100 }, @{ J = '-5'; Want = 4100 }, @{ J = '"abc"'; Want = 4100 }, @{ J = '4100.5'; Want = 4100 })) {
        $localPath = Join-Path $helpPortDir 'config.local.json'
        Remove-Item $localPath -ErrorAction SilentlyContinue
        if ($null -ne $row.J) { [System.IO.File]::WriteAllText($localPath, "{ `"web`": { `"agentPort`": $($row.J) } }", (New-Object System.Text.UTF8Encoding($false))) }
        # In this process, in a child scope: the reader is dot-sourced there and calls nothing that refuses.
        $got = $null
        $threw = ''
        try { $got = & { . $helpScript; (Get-P20HelpPorts -RepoRoot $helpPortDir).AgentPort } }
        catch { $threw = $_.Exception.Message }
        Assert-True "help names port $($row.Want) for a configured web.agentPort of '$($row.J)', and never refuses" ($threw -eq '' -and $got -eq $row.Want) "$threw | $got"
    }
}
catch { Assert-True 'the help port rows ran to the end' $false $_.Exception.Message }
finally { Remove-Item $helpPortDir -Recurse -Force -ErrorAction SilentlyContinue }

# The table both halves read: the same rows web/tests/viteconfig.mjs drives through resolveAgentPort,
# here through Get-P20AgentPort over scratch default and local files.
$portTable = (Get-Content -LiteralPath (Join-Path $pkgRoot 'Tests/fixtures/agent-port/table.json') -Raw -Encoding UTF8) | ConvertFrom-Json
$tableDir = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-config-porttable-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $tableDir -Force | Out-Null
try {
    $tableScript = Join-Path $pkgRoot 'Scripts/Get-AgentPort.ps1'
    $noBom = New-Object System.Text.UTF8Encoding($false)
    foreach ($row in @($portTable.rows)) {
        if ($row.PSObject.Properties['decimalPoint'] -and $PSVersionTable.PSVersion.Major -lt 6) {
            Write-Host "  SKIP  port table: $($row.id) -- Windows PowerShell 5.1's JSON reader may keep the decimal point" -ForegroundColor DarkYellow
            continue
        }
        foreach ($pair in @(@{ Key = 'default'; File = 'config.default.json' }, @{ Key = 'local'; File = 'config.local.json' })) {
            $file = Join-Path $tableDir $pair.File
            Remove-Item $file -ErrorAction SilentlyContinue
            if ($row.PSObject.Properties[$pair.Key]) {
                # Windows PowerShell 5.1 writes a $null as nothing at all, which would leave the file unreadable.
                $valueJson = if ($null -eq $row.($pair.Key)) { 'null' } else { ConvertTo-Json -InputObject $row.($pair.Key) -Compress }
                [System.IO.File]::WriteAllText($file, "{ `"web`": { `"agentPort`": $valueJson } }", $noBom)
            }
            elseif ($pair.Key -eq 'default') { [System.IO.File]::WriteAllText($file, '{ }', $noBom) }
        }
        $got = ''
        try { $got = & { . $tableScript; "port=$(Get-P20AgentPort -RepoRoot $tableDir)" } }
        catch {
            if ($_.Exception.Data -and $_.Exception.Data['P20AgentPortRefusal']) { $got = $_.Exception.Message }
            else { $got = 'unset' }
        }
        $want = 'unset'
        if ($row.expect.PSObject.Properties['port']) { $want = "port=$($row.expect.port)" }
        elseif ($row.expect.PSObject.Properties['refused']) { $want = "web.agentPort is $($row.expect.refused), which is not a port." }
        Assert-True "shared port table, $($row.id): $want" ($got -ceq $want) "got '$got'"
        # The non-refusing reader the help and the import use: the launcher's port where it answers one, else the default
        # file's own port when that is one, else 4100 -- from the files, and again from the same two files already parsed.
        $wantRead = 4100
        if ($row.expect.PSObject.Properties['port']) { $wantRead = [int]$row.expect.port }
        elseif ($row.PSObject.Properties['default']) {
            $dn = 0
            if ([int]::TryParse(([string]$row.default).Trim(), [ref]$dn) -and $dn -ge 1 -and $dn -le 65535) { $wantRead = $dn }
        }
        $gotRead = ''
        $gotParsed = ''
        try {
            $gotRead = & { . $tableScript; Read-P20ConfiguredAgentPort -RepoRoot $tableDir }
            $parsedPair = @(foreach ($f in @('config.default.json', 'config.local.json')) {
                    $fp = Join-Path $tableDir $f
                    if (Test-Path -LiteralPath $fp) { ,(Get-Content -LiteralPath $fp -Raw -Encoding UTF8 | ConvertFrom-Json) } else { ,$null }
                })
            $gotParsed = & { . $tableScript; Read-P20ConfiguredAgentPort -RepoRoot $tableDir -Parsed $parsedPair }
        }
        catch { $gotRead = "threw: $($_.Exception.Message)" }
        Assert-True "shared port table, $($row.id): the help and import reader names $wantRead, read or handed parsed" ($gotRead -eq $wantRead -and $gotParsed -eq $wantRead) "got '$gotRead' / '$gotParsed'"
        # The help's state and the launcher's refusal agree: Bad is true exactly when the launcher refuses, and Shown is the value its sentence names.
        $state = & { . $tableScript; Read-P20ConfiguredAgentPortState -RepoRoot $tableDir }
        $refusedWith = $null
        if ($got -like 'web.agentPort is * which is not a port.') { $refusedWith = $got.Substring('web.agentPort is '.Length, $got.Length - 'web.agentPort is '.Length - ', which is not a port.'.Length) }
        Assert-True "shared port table, $($row.id): the help's Bad is true exactly when the launcher refuses, and Shown is the value it names" (
            ([bool]$state.Bad -eq ($null -ne $refusedWith)) -and ($null -eq $refusedWith -or $state.Shown -ceq $refusedWith)) "Bad=$($state.Bad) Shown='$($state.Shown)' launcher said '$got'"
    }
}
catch { Assert-True 'the shared port table rows ran to the end' $false $_.Exception.Message }
finally { Remove-Item $tableDir -Recurse -Force -ErrorAction SilentlyContinue }

$portPkg = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-config-port-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$portHub = Join-Path $portPkg 'hub'
New-Item -ItemType Directory -Path $portPkg, $portHub -Force | Out-Null
try {
    foreach ($file in @('utilities.psm1', 'config.default.json', 'consts.json')) { Invoke-LockRetry "scratch copy of $file" { Copy-Item (Join-Path $pkgRoot $file) $portPkg -Force } }
    Invoke-LockRetry 'scratch copy' { Copy-Item (Join-Path $pkgRoot 'Scripts') $portPkg -Recurse -Force }
    Invoke-LockRetry 'scratch copy' { Copy-Item (Join-Path $pkgRoot 'Config')  $portPkg -Recurse -Force }
    $portDefault = Join-Path $portPkg 'config.default.json'
    $portLocal = Join-Path $portPkg 'config.local.json'
    $portPrefix = ((Invoke-LockRetry 'read of a scratch file' { Get-Content $portDefault -Raw }) | ConvertFrom-Json).commandPrefix
    $portHubPath = $portHub -replace '\\', '/'
    $portTyped = "`$env:PSModulePath = '$($portPkg -replace "'", "''")'; `$env:PROMPTS_ROOT = '$portHubPath'; " +
        "Import-Module '$((Join-Path $portPkg 'utilities.psm1') -replace "'", "''")' -Force -DisableNameChecking 3>`$null 6>`$null; " +
        "'IMPORTED'; ${portPrefix}Agent -Status; 'CODE=' + `$LASTEXITCODE"
    # A value the import cannot cast writes an error to stderr; Continue keeps it as text on Windows PowerShell 5.1,
    # where a redirected stderr line under Stop would throw in this process instead of reaching the assertion.
    foreach ($row in @(@{ J = '-5'; Shown = '-5' }, @{ J = '70000'; Shown = '70000' }, @{ J = '"abc"'; Shown = 'abc' }, @{ J = '4100.5'; Shown = '4100.5' }, @{ J = 'true'; Shown = 'True' })) {
        $v = $row.Shown
        Invoke-LockRetry 'write of a scratch file' { Set-Content -Path $portLocal -Value "{ `"promptsRoot`": `"$portHubPath`", `"quietStart`": true, `"web`": { `"agentPort`": $($row.J) } }" -Encoding UTF8 }
        $out = (Invoke-ConfigChild -Command $portTyped).Output
        Assert-True "a configured web.agentPort of $($row.J) : the module still imports, Agent refuses once with the key, the value and the range, exit 2" (
            $out.Contains('IMPORTED') -and $out.Contains("Error: web.agentPort is $v, which is not a port.") -and
            $out.Contains("Hint:  Set a whole number from 1 to 65535 -- for example ${portPrefix}Config -Set web.agentPort=4100.") -and
            $out -notmatch 'is not set' -and $out.Contains('CODE=2') -and (@([regex]::Matches($out, '(?m)^Error: ')).Count -eq 1)) $out
    }
    # A 0 has always meant unset when READ: the default's value stands, nothing is refused.
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path $portLocal -Value "{ `"promptsRoot`": `"$portHubPath`", `"quietStart`": true, `"web`": { `"agentPort`": 0 } }" -Encoding UTF8 }
    $out = (Invoke-ConfigChild -Command $portTyped).Output
    Assert-True 'a configured web.agentPort of 0 is read as unset: Agent -Status uses the default port and exits 0' (
        $out.Contains('IMPORTED') -and $out -match 'configured port 4100' -and $out.Contains('CODE=0') -and $out -notmatch 'not a port') $out
    # Truly absent: the shipped default has no web.agentPort, and nothing in config.local.json either.
    # Windows PowerShell 5.1 re-wraps a child's error record at the console width, with a '|' gutter, so the
    # sentence is read with its whitespace and gutters folded to single spaces.
    $stripped = (Invoke-LockRetry 'read of a scratch file' { Get-Content $portDefault -Raw }) | ConvertFrom-Json
    $stripped.web.PSObject.Properties.Remove('agentPort')
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path $portDefault -Value ($stripped | ConvertTo-Json -Depth 20) -Encoding utf8 }
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path $portLocal -Value "{ `"promptsRoot`": `"$portHubPath`", `"quietStart`": true }" -Encoding UTF8 }
    $out = (Invoke-ConfigChild -Command $portTyped).Output
    Assert-True 'a web.agentPort that is truly absent is still "not set", not a port refusal' (
        (($out -replace '[\s|]+', ' ') -match 'web\.agentPort is not set in config\.default\.json or config\.local\.json') -and -not $out.Contains('which is not a port')) $out
}
catch { Assert-True 'the Agent configured-port rows ran to the end' $false $_.Exception.Message }
finally { Remove-Item $portPkg -Recurse -Force -ErrorAction SilentlyContinue }

# The port a configured web.agentPort leaves the help, read three ways in a fresh shell over a scratch package: the import
# prints nothing for any value (no error, no warning), and the module's `Agent -Help` and the script's own -Help name the SAME port.
$hpPkg = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-config-helpimport-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$hpHub = Join-Path $hpPkg 'hub'
New-Item -ItemType Directory -Path $hpPkg, $hpHub -Force | Out-Null
try {
    foreach ($file in @('utilities.psm1', 'config.default.json', 'consts.json')) { Invoke-LockRetry "scratch copy of $file" { Copy-Item (Join-Path $pkgRoot $file) $hpPkg -Force } }
    Invoke-LockRetry 'scratch copy' { Copy-Item (Join-Path $pkgRoot 'Scripts') $hpPkg -Recurse -Force }
    Invoke-LockRetry 'scratch copy' { Copy-Item (Join-Path $pkgRoot 'Config')  $hpPkg -Recurse -Force }
    $hpLocal = Join-Path $hpPkg 'config.local.json'
    $hpHubPath = $hpHub -replace '\\', '/'
    $hpPrefix = ((Invoke-LockRetry 'read of a scratch file' { Get-Content (Join-Path $hpPkg 'config.default.json') -Raw -Encoding UTF8 }) | ConvertFrom-Json).commandPrefix
    # The import's own error record is not on Import-Module's streams, so it is read from $Error: every record the import added
    # that names the value or the cast, beside whatever the import wrote to any stream.
    # The help is captured at a wide width: Windows PowerShell 5.1 wraps Out-String at the console width, which cuts a long help line in two.
    $hpCommand = "`$env:PSModulePath = '$($hpPkg -replace "'", "''")'; `$env:PROMPTS_ROOT = '$hpHubPath'; " +
        "`$before = `$Error.Count; " +
        "`$text = (Import-Module '$((Join-Path $hpPkg 'utilities.psm1') -replace "'", "''")' -Force -DisableNameChecking *>&1 | Out-String).Trim(); " +
        "`$added = `$Error.Count - `$before; " +
        "`$errs = (@(`$Error | Select-Object -First `$added) | ForEach-Object { [string]`$_ } | Where-Object { `$_ -match 'Int32|agentPort|convert' }) -join ' | '; " +
        "'IMPORT=[' + `$text + ']'; 'NEWERR=[' + `$errs + ']'; " +
        "function Get-HelpLine(`$text, `$pattern) { (`$text -split '\r?\n' | Where-Object { `$_ -match `$pattern }) -join ' ' }; " +
        "`$am = ${hpPrefix}Agent -Help 6>&1 | Out-String -Width 4096; `$as = & '$((Join-Path $hpPkg 'Scripts/Start-Agent.ps1') -replace "'", "''")' -Help 6>&1 | Out-String -Width 4096; " +
        "`$wm = ${hpPrefix}Web -Help 6>&1 | Out-String -Width 4096; `$ws = & '$((Join-Path $hpPkg 'Scripts/Start-Web.ps1') -replace "'", "''")' -Help 6>&1 | Out-String -Width 4096; " +
        "'MODULE=' + (Get-HelpLine `$am 'Start the agent'); 'SCRIPT=' + (Get-HelpLine `$as 'Start the agent'); " +
        "'MODULEURLS=' + (Get-HelpLine `$am 'health http'); 'SCRIPTURLS=' + (Get-HelpLine `$as 'health http'); " +
        "'WEBMODULE=' + (Get-HelpLine `$wm 'health http'); 'WEBSCRIPT=' + (Get-HelpLine `$ws 'health http')"
    # Bad is what a value that is not a port is shown as, as read (the parsed value's text, the one the launcher's refusal names); a port or no value is Bad = $null.
    $hpRows = @(@{ J = $null; Want = 4100 }, @{ J = '0'; Want = 4100 }, @{ J = '4100'; Want = 4100 }, @{ J = '4222'; Want = 4222 }, @{ J = '"4222"'; Want = 4222 }, @{ J = '65535'; Want = 65535 },
        @{ J = '65536'; Want = 4100; Bad = '65536' }, @{ J = '-5'; Want = 4100; Bad = '-5' }, @{ J = '4100.5'; Want = 4100; Bad = '4100.5' }, @{ J = '4100.7'; Want = 4100; Bad = '4100.7' }, @{ J = 'true'; Want = 4100; Bad = 'True' },
        @{ J = '"abc"'; Want = 4100; Bad = 'abc' }, @{ J = '"{devPort}/{agentPortUrlNote}"'; Want = 4100; Bad = '{devPort}/{agentPortUrlNote}' }, @{ J = '{ "a": 1 }'; Want = 4100; Bad = '@{a=1}' })
    foreach ($row in $hpRows) {
        $body = "{ `"promptsRoot`": `"$hpHubPath`", `"quietStart`": true"
        if ($null -ne $row.J) { $body += ", `"web`": { `"agentPort`": $($row.J) }" }
        Invoke-LockRetry 'write of a scratch file' { [System.IO.File]::WriteAllText($hpLocal, $body + ' }', (New-Object System.Text.UTF8Encoding($false))) }
        $out = (Invoke-ConfigChild -Command $hpCommand).Output
        $shown = if ($null -eq $row.J) { 'unset' } else { $row.J }
        Assert-True "web.agentPort $shown : the import prints nothing" ($out -match '(?m)^IMPORT=\[\]\r?$' -and $out -match '(?m)^NEWERR=\[\]\r?$') $out
        if ($null -eq $row.Bad) {
            $sw = "\($($row.Want) as configured\)"
            Assert-True "web.agentPort $shown : Agent -Help names port $($row.Want)" ($out -match "(?m)^MODULE=.*$sw") $out
            Assert-True "web.agentPort $shown : Start-Agent.ps1 -Help names port $($row.Want), the same as Agent -Help" ($out -match "(?m)^SCRIPT=.*$sw") $out
            foreach ($k in @('MODULEURLS', 'SCRIPTURLS')) { Assert-True "web.agentPort $shown : $k keeps the URLs label and port $($row.Want)" ($out -match "(?m)^$k=\s*URLs:  health http://localhost:$($row.Want)/api/health ") $out }
            foreach ($k in @('WEBMODULE', 'WEBSCRIPT')) { Assert-True "web.agentPort $shown : $k ends at the health URL on port $($row.Want)" ($out -match "(?m)^$k=.* health http://localhost:$($row.Want)/api/health\s*$") $out }
        }
        else {
            $q = [regex]::Escape($row.Bad)
            $want = "Start the agent on web.agentPort -- '$q' is not a port, so ${hpPrefix}Agent will not start until one is set\s*$"
            Assert-True "web.agentPort $shown : Agent -Help says '$($row.Bad)' is not a port" ($out -match "(?m)^MODULE=.*$want") $out
            Assert-True "web.agentPort $shown : Start-Agent.ps1 -Help says the same" ($out -match "(?m)^SCRIPT=.*$want") $out
            foreach ($k in @('MODULEURLS', 'SCRIPTURLS')) { Assert-True "web.agentPort $shown : $k is labelled default port" ($out -match "(?m)^$k=\s*URLs \(default port\):  health http://localhost:4100/api/health ") $out }
            foreach ($k in @('WEBMODULE', 'WEBSCRIPT')) { Assert-True "web.agentPort $shown : $k labels the health URL" ($out -match "(?m)^$k=.* health http://localhost:4100/api/health \(default port; '$q' is not a port\)\s*$") $out }
        }
    }
}
catch { Assert-True 'the import and help port rows ran to the end' $false $_.Exception.Message }
finally { Remove-Item $hpPkg -Recurse -Force -ErrorAction SilentlyContinue }

# SwitchSpace <slug> typed as a verb lands in the file. From 40e3112 (stage 2)
# the switch set the OLD name, activeOrg, and ConvertTo-P20SpaceSpelling let the activeSpace
# the file already had win -- so on every machine whose file said activeSpace the verb printed
# "Switched" and wrote nothing. The one suite that drove Switch-Mode.ps1 ran it with Status and
# never read the file back. This one is a SCRATCH PACKAGE (the switch writes the package's own
# config.local.json, and the Spaces it knows are the loaded module's), imported in a fresh shell
# whose PSModulePath is that package alone, the verb typed, the file read back.
$switchPkg = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-config-switch-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$switchHub = Join-Path $switchPkg 'hub'
New-Item -ItemType Directory -Path $switchPkg, $switchHub -Force | Out-Null
try {
    foreach ($file in @('utilities.psm1', 'config.default.json', 'consts.json')) { Invoke-LockRetry "scratch copy of $file" { Copy-Item (Join-Path $pkgRoot $file) $switchPkg -Force } }
    Invoke-LockRetry 'scratch copy' { Copy-Item (Join-Path $pkgRoot 'Scripts') $switchPkg -Recurse -Force }
    Invoke-LockRetry 'scratch copy' { Copy-Item (Join-Path $pkgRoot 'Config')  $switchPkg -Recurse -Force }
    $defaultPath = Join-Path $switchPkg 'config.default.json'
    $shipped = (Invoke-LockRetry 'read of a scratch file' { Get-Content $defaultPath -Raw }) | ConvertFrom-Json
    $shipped.spaces = @($shipped.spaces) + @([pscustomobject]@{ slug = 'other'; name = 'Other'; status = 'local'; promptsFolder = 'other' }) +
        @([pscustomobject]@{ slug = 'twin-a'; name = 'Twin'; status = 'local'; promptsFolder = 'twin-a' }) +
        @([pscustomobject]@{ slug = 'twin-b'; name = 'Twin'; status = 'local'; promptsFolder = 'twin-b' }) +
        @([pscustomobject]@{ slug = 'named-one'; name = 'Named One'; status = 'local'; promptsFolder = 'named-one' }) +
        @([pscustomobject]@{ slug = 'retired-one'; name = 'Retired One'; status = 'archive'; promptsFolder = 'retired-one' })
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path $defaultPath -Value ($shipped | ConvertTo-Json -Depth 20) -Encoding utf8 }
    $prefix = $shipped.commandPrefix
    $localPath = Join-Path $switchPkg 'config.local.json'
    $hubPath = $switchHub -replace '\\', '/'
    $module = (Join-Path $switchPkg 'utilities.psm1') -replace "'", "''"
    $typed = "`$env:PSModulePath = '$($switchPkg -replace "'", "''")'; `$env:PROMPTS_ROOT = '$hubPath'; " +
        "Import-Module '$module' -Force -DisableNameChecking 3>`$null 6>`$null; ${prefix}SwitchSpace other"

    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path $localPath -Value "{ `"promptsRoot`": `"$hubPath`", `"quietStart`": true, `"activeSpace`": `"test`", `"email`": `"kept@example.com`" }" -Encoding UTF8 }
    $out = (Invoke-ConfigChild -Command $typed).Output
    Assert-True "${prefix}SwitchSpace other, typed, says it switched" ($out -match 'Switched to Other') $out
    $written = (Invoke-LockRetry 'read of a scratch file' { Get-Content $localPath -Raw }) | ConvertFrom-Json
    Assert-Equal 'and the file now says activeSpace: other' 'other' $written.activeSpace
    Assert-True 'with no activeOrg beside it' (-not $written.PSObject.Properties['activeOrg'])
    Assert-Equal 'and the machine keys it carried are kept' 'kept@example.com' $written.email

    # A file still in the old spelling comes out in the new one, saying the new Space.
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path $localPath -Value "{ `"promptsRoot`": `"$hubPath`", `"quietStart`": true, `"activeOrg`": `"test`" }" -Encoding UTF8 }
    $out2 = (Invoke-ConfigChild -Command $typed).Output
    $written2 = (Invoke-LockRetry 'read of a scratch file' { Get-Content $localPath -Raw }) | ConvertFrom-Json
    Assert-Equal 'an activeOrg file is written as activeSpace, with the new Space' 'other' $written2.activeSpace
    Assert-True 'and activeOrg is gone' (-not $written2.PSObject.Properties['activeOrg'])

    # A file holding BOTH spellings -- an old activeOrg left beside a newer activeSpace --
    # goes through ConvertTo-P20SpaceSpelling's merge: it comes out as ONE activeSpace,
    # a string naming the new Space, never an array of the two and never the old key.
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path $localPath -Value "{ `"promptsRoot`": `"$hubPath`", `"quietStart`": true, `"activeOrg`": `"test`", `"activeSpace`": `"twin-a`", `"email`": `"both@example.com`" }" -Encoding UTF8 }
    $outBoth = (Invoke-ConfigChild -Command $typed).Output
    $bothRaw = Invoke-LockRetry 'read of a scratch file' { Get-Content $localPath -Raw -Encoding UTF8 }
    $writtenBoth = $bothRaw | ConvertFrom-Json
    Assert-True 'a file with both activeOrg and activeSpace: SwitchSpace writes one activeSpace string, the new Space' (
        $writtenBoth.activeSpace -is [string] -and $writtenBoth.activeSpace -eq 'other' -and
        ([regex]::Matches($bothRaw, '"activeSpace"').Count -eq 1)) "$outBoth $bothRaw"
    Assert-True 'and no activeOrg is left beside it' (-not $writtenBoth.PSObject.Properties['activeOrg']) $bothRaw
    Assert-Equal 'and the machine keys it carried are kept' 'both@example.com' $writtenBoth.email

    # A name is matched exactly, ignoring case, and only when one Space has it:
    # a wildcard or a shared name never picks a Space for the person.
    $switchTo = { param([string]$What) "`$env:PSModulePath = '$($switchPkg -replace "'", "''")'; `$env:PROMPTS_ROOT = '$hubPath'; " +
        "Import-Module '$module' -Force -DisableNameChecking 3>`$null 6>`$null; ${prefix}SwitchSpace '$What'; 'SWITCH-CODE=' + `$LASTEXITCODE" }
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path $localPath -Value "{ `"promptsRoot`": `"$hubPath`", `"quietStart`": true, `"activeSpace`": `"other`" }" -Encoding UTF8 }
    $held = Invoke-LockRetry 'read of a scratch file' { Get-Content $localPath -Raw }
    $twin = (Invoke-ConfigChild -Command (& $switchTo 'Twin')).Output
    Assert-True 'a name two Spaces share is a stated refusal' ($twin -match 'SWITCH-CODE=2' -and $twin -match "'Twin' is the name of 2 Spaces: twin-a, twin-b") $twin
    Assert-Equal 'and the file is not touched' $held (Invoke-LockRetry 'read of a scratch file' { Get-Content $localPath -Raw })
    $star = (Invoke-ConfigChild -Command (& $switchTo '*')).Output
    Assert-True 'a wildcard matches no Space: Unknown Space, exit 2' ($star -match 'SWITCH-CODE=2' -and $star -match 'Unknown Space: \*') $star
    Assert-Equal 'and the file is not touched either' $held (Invoke-LockRetry 'read of a scratch file' { Get-Content $localPath -Raw })
    $one = (Invoke-ConfigChild -Command (& $switchTo 'NAMED one')).Output
    $written3 = (Invoke-LockRetry 'read of a scratch file' { Get-Content $localPath -Raw }) | ConvertFrom-Json
    Assert-True 'a name only one Space has switches to it, whatever its case' ($one -match 'SWITCH-CODE=0' -and $written3.activeSpace -eq 'named-one') "$one $($written3.activeSpace)"
    Assert-True 'and activeSpace is written as one string, never an array' ($written3.activeSpace -is [string])

    # A retired Space is left off the switcher but is still reachable by slug, and once
    # you are in it the switcher lists it.
    $switchScript = Join-Path $switchPkg 'Scripts/Switch-Mode.ps1'
    $listed = (Invoke-ConfigChild -File $switchScript -Arguments 'Status').Output
    $retiredIn = (Invoke-ConfigChild -Command (& $switchTo 'retired-one')).Output
    $written4 = (Invoke-LockRetry 'read of a scratch file' { Get-Content $localPath -Raw }) | ConvertFrom-Json
    Assert-True 'SwitchSpace <slug> to a retired Space still switches' ($retiredIn -match 'SWITCH-CODE=0' -and $written4.activeSpace -eq 'retired-one') "$retiredIn $($written4.activeSpace)"
    $listedIn = (Invoke-ConfigChild -File $switchScript -Arguments 'Status').Output
    Assert-True 'and the Space list names it only once you are in it' ($listed -notmatch 'retired-one' -and $listedIn -match '->\s*retired-one') "$listed $listedIn"
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally { Remove-Item $switchPkg -Recurse -Force -ErrorAction SilentlyContinue }

# A Space switched from ANOTHER shell reaches an open one. The module read config once at
# import, so `tkEnv`, `tkStatus` and `tkNewPrompt -Title` in a shell opened before a switch kept
# the Space it imported with -- and NewPrompt filed the card into the old Space's folder. The GUI's
# switch is exactly this shape: a child pwsh writes activeSpace, the user's shell is already open.
# One scratch package, one shell that imports, a SECOND shell that writes activeSpace through
# Config -Set (the one writer), and the first shell types the verbs again, in the same process.
$staleCfgPkg = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-config-stale-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$staleCfgHub = Join-Path $staleCfgPkg 'hub'
New-Item -ItemType Directory -Path $staleCfgPkg, $staleCfgHub -Force | Out-Null
try {
    foreach ($file in @('utilities.psm1', 'config.default.json', 'consts.json')) { Invoke-LockRetry "scratch copy of $file" { Copy-Item (Join-Path $pkgRoot $file) $staleCfgPkg -Force } }
    Invoke-LockRetry 'scratch copy' { Copy-Item (Join-Path $pkgRoot 'Scripts') $staleCfgPkg -Recurse -Force }
    Invoke-LockRetry 'scratch copy' { Copy-Item (Join-Path $pkgRoot 'Config')  $staleCfgPkg -Recurse -Force }
    $defaultPath = Join-Path $staleCfgPkg 'config.default.json'
    $shipped = (Invoke-LockRetry 'read of a scratch file' { Get-Content $defaultPath -Raw }) | ConvertFrom-Json
    $shipped.spaces = @($shipped.spaces) + @(
        [pscustomobject]@{ slug = 'alpha'; name = 'Alpha'; status = 'local'; promptsFolder = 'alpha' },
        [pscustomobject]@{ slug = 'beta'; name = 'Beta'; status = 'local'; promptsFolder = 'beta' })
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path $defaultPath -Value ($shipped | ConvertTo-Json -Depth 20) -Encoding utf8 }
    $prefix = $shipped.commandPrefix
    $localPath = Join-Path $staleCfgPkg 'config.local.json'
    $hubPath = $staleCfgHub -replace '\\', '/'
    $pkgQ = $staleCfgPkg -replace "'", "''"
    $module = (Join-Path $staleCfgPkg 'utilities.psm1') -replace "'", "''"
    $alphaFile = "{ `"promptsRoot`": `"$hubPath`", `"quietStart`": true, `"activeSpace`": `"alpha`" }"
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path $localPath -Value $alphaFile -Encoding UTF8 }
    $pre = "`$env:PSModulePath = '$pkgQ'; `$env:PROMPTS_ROOT = '$hubPath'; Remove-Item Env:P20_ACTIVE_SPACE -ErrorAction SilentlyContinue; " + $noTracker +
        "Import-Module '$module' -Force -DisableNameChecking 3>`$null 6>`$null; "
    # The second shell is the verb typed in a child that imports the same package.
    $second = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($pre + "${prefix}Config -Set activeSpace=beta | Out-Null"))
    $typed = $pre +
        "'A1=' + `$global:P20Config.ActiveSpace; ${prefix}NewPrompt -Title 'First card' -Type Task -Id K7M2 | Out-Null; " +
        "& pwsh -NoProfile -EncodedCommand $second; " +
        "'ENV-BEGIN'; ${prefix}Env; 'ENV-END'; " +
        "'A2=' + `$global:P20Config.ActiveSpace; " +
        "${prefix}NewPrompt -Title 'Second card' -Type Task -Id W3X7 | Out-Null; " +
        "'ST-BEGIN'; ${prefix}Status; 'ST-END'; " +
        "'A3=' + `$global:P20Config.ActiveSpace"
    $out = (Invoke-ConfigChild -Command $typed).Output
    Assert-True 'the shell imports with the Space the file names' ($out -match 'A1=alpha') $out
    Assert-True 'a verb typed after another shell switched says the Space changed, once' ([regex]::Matches($out, 'Space changed to beta since this shell loaded \(it was alpha\)').Count -eq 1) $out
    Assert-True 'and the process now acts on beta' ($out -match 'A2=beta' -and $out -match 'A3=beta') $out
    $envBlock = [regex]::Match($out, '(?s)ENV-BEGIN(.*)ENV-END').Groups[1].Value
    Assert-True "${prefix}Env in the same process reports the new Space" ($envBlock -match 'Beta') $envBlock
    Assert-True 'the first card landed in the Space the shell had' (@(Get-ChildItem (Join-Path $staleCfgHub 'alpha') -Recurse -Filter '*K7M2*' -ErrorAction SilentlyContinue).Count -eq 1)
    Assert-True 'the second card landed in the NEW Space, not the old one' (@(Get-ChildItem (Join-Path $staleCfgHub 'beta') -Recurse -Filter '*W3X7*' -ErrorAction SilentlyContinue).Count -eq 1 -and @(Get-ChildItem (Join-Path $staleCfgHub 'alpha') -Recurse -Filter '*W3X7*' -ErrorAction SilentlyContinue).Count -eq 0)
    $stBlock = [regex]::Match($out, '(?s)ST-BEGIN(.*)ST-END').Groups[1].Value
    Assert-True "${prefix}Status lists the new Space's card and not the old one's" ($stBlock -match 'W3X7' -and $stBlock -notmatch 'K7M2') $stBlock

    # P20_ACTIVE_SPACE keeps its precedence: it names the Space for the process, and a file change does not move it.
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path $localPath -Value $alphaFile -Encoding UTF8 }
    $pre2 = $pre.Replace('Remove-Item Env:P20_ACTIVE_SPACE -ErrorAction SilentlyContinue;', "`$env:P20_ACTIVE_SPACE = 'alpha';")
    $second2 = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($pre + "${prefix}Config -Set activeSpace=beta | Out-Null"))
    $typed2 = $pre2 + "'B1=' + `$global:P20Config.ActiveSpace; & pwsh -NoProfile -EncodedCommand $second2; " +
        "${prefix}Status | Out-Null; 'B2=' + `$global:P20Config.ActiveSpace"
    $out2 = (Invoke-ConfigChild -Command $typed2).Output
    Assert-True 'with P20_ACTIVE_SPACE set the override still wins after the file changed' ($out2 -match 'B1=alpha' -and $out2 -match 'B2=alpha') $out2

    # A flag flipped in another shell reaches the open one too: no stale verb list.
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path $localPath -Value $alphaFile -Encoding UTF8 }
    $flagSecond = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($pre + "${prefix}Config -Set features.organize=true | Out-Null"))
    $typed3 = $pre + "'C1=' + [bool](Get-Command ${prefix}NewReminder -ErrorAction SilentlyContinue); " +
        "& pwsh -NoProfile -EncodedCommand $flagSecond; ${prefix}Status | Out-Null; " +
        "'C2=' + [bool](Get-Command ${prefix}NewReminder -ErrorAction SilentlyContinue)"
    $out3 = (Invoke-ConfigChild -Command $typed3).Output
    Assert-True 'a module flag flipped elsewhere is seen by the next verb' ($out3 -match 'C1=False' -and $out3 -match 'C2=True' -and $out3 -match 'Config changed since this shell loaded') $out3
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally { Remove-Item $staleCfgPkg -Recurse -Force -ErrorAction SilentlyContinue }

# An override exported AFTER the import reaches the open shell the same way (card H3QY). A profile
# that loads the toolkit before PROMPTS_ROOT is set, or a walk that points an open shell at a
# scratch hub, left every verb on the import-time hub while Env's "Your hub" row, which reads the
# environment fresh, named the other one -- two hubs in one report, and the card filed into the
# first. The two overrides are part of the stamp the re-import compares, so Env's Hub check and
# its surface row read one re-imported state, and the verb typed next acts on it. One shell: it
# imports against hub-a, exports PROMPTS_ROOT at hub-b, types Env and NewPrompt, then names a
# Space through the environment and types Status and NewPrompt again.
$envOvPkg = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-config-envov-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$envOvHubA = Join-Path $envOvPkg 'hub-a'
$envOvHubB = Join-Path $envOvPkg 'hub-b'
New-Item -ItemType Directory -Path $envOvPkg, $envOvHubA, $envOvHubB -Force | Out-Null
try {
    foreach ($file in @('utilities.psm1', 'config.default.json', 'consts.json')) { Invoke-LockRetry "scratch copy of $file" { Copy-Item (Join-Path $pkgRoot $file) $envOvPkg -Force } }
    Invoke-LockRetry 'scratch copy' { Copy-Item (Join-Path $pkgRoot 'Scripts') $envOvPkg -Recurse -Force }
    Invoke-LockRetry 'scratch copy' { Copy-Item (Join-Path $pkgRoot 'Config')  $envOvPkg -Recurse -Force }
    $defaultPath = Join-Path $envOvPkg 'config.default.json'
    $shipped = (Invoke-LockRetry 'read of a scratch file' { Get-Content $defaultPath -Raw }) | ConvertFrom-Json
    $shipped.spaces = @($shipped.spaces) + @(
        [pscustomobject]@{ slug = 'alpha'; name = 'Alpha'; status = 'local'; promptsFolder = 'alpha' },
        [pscustomobject]@{ slug = 'beta'; name = 'Beta'; status = 'local'; promptsFolder = 'beta' })
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path $defaultPath -Value ($shipped | ConvertTo-Json -Depth 20) -Encoding utf8 }
    $prefix = $shipped.commandPrefix
    $localPath = Join-Path $envOvPkg 'config.local.json'
    $hubAPath = $envOvHubA -replace '\\', '/'
    $pkgQ = $envOvPkg -replace "'", "''"
    $hubBQ = $envOvHubB -replace "'", "''"
    $module = (Join-Path $envOvPkg 'utilities.psm1') -replace "'", "''"
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path $localPath -Value "{ `"promptsRoot`": `"$hubAPath`", `"quietStart`": true, `"activeSpace`": `"alpha`" }" -Encoding UTF8 }
    $typed = "`$env:PSModulePath = '$pkgQ'; Remove-Item Env:PROMPTS_ROOT -ErrorAction SilentlyContinue; Remove-Item Env:P20_ACTIVE_SPACE -ErrorAction SilentlyContinue; " + $noTracker +
        "Import-Module '$module' -Force -DisableNameChecking 3>`$null 6>`$null; " +
        "'H1=' + `$global:P20Config.PromptsRoot; " +
        "`$env:PROMPTS_ROOT = '$hubBQ'; " +
        "'ENV-BEGIN'; ${prefix}Env; 'ENV-END'; " +
        "'H2=' + `$global:P20Config.PromptsRoot; " +
        "${prefix}NewPrompt -Title 'Scratch card' -Type Task -Id K7M2 | Out-Null; " +
        "`$env:P20_ACTIVE_SPACE = 'beta'; ${prefix}Status | Out-Null; " +
        "'A3=' + `$global:P20Config.ActiveSpace; " +
        "${prefix}NewPrompt -Title 'Beta card' -Type Task -Id W3X7 | Out-Null"
    $out = (Invoke-ConfigChild -Command $typed).Output
    Assert-True 'the shell imports with the hub the file names' ($out -match '(?m)^H1=.*hub-a\s*$') $out
    Assert-True 'a verb typed after PROMPTS_ROOT was exported says the hub changed, once' ([regex]::Matches($out, 'Hub changed to .*hub-b since this shell loaded \(it was .*hub-a\)').Count -eq 1) $out
    Assert-True 'and the process now acts on the hub the environment names' ($out -match '(?m)^H2=.*hub-b\s*$') $out
    $envBlock = [regex]::Match($out, '(?s)ENV-BEGIN(.*)ENV-END').Groups[1].Value
    Assert-True "${prefix}Env's Hub check names the hub the environment names" ($envBlock -match '(?m)^\s*\[ok\]\s+Hub\s+.*hub-b\s*$') $envBlock
    Assert-True 'and not the one the shell imported with' ($envBlock -notmatch '(?m)^\s*\[(ok|X|--)\]\s+Hub\s+.*hub-a') $envBlock
    Assert-True "${prefix}Env's Your hub row names the same hub -- one report, one hub" ($envBlock -match '(?m)^\s*Your hub\s+on -- .*hub-b\s*$') $envBlock
    Assert-True 'the card filed after the export landed in the hub the environment names' (@(Get-ChildItem (Join-Path $envOvHubB 'alpha') -Recurse -Filter '*K7M2*' -ErrorAction SilentlyContinue).Count -eq 1 -and @(Get-ChildItem $envOvHubA -Recurse -Filter '*K7M2*' -ErrorAction SilentlyContinue).Count -eq 0)
    Assert-True 'a Space named through the environment after the import is the next verb''s Space' ($out -match 'Space changed to beta since this shell loaded \(it was alpha\)' -and $out -match '(?m)^A3=beta\s*$') $out
    Assert-True 'and the card filed after that landed in it' (@(Get-ChildItem (Join-Path $envOvHubB 'beta') -Recurse -Filter '*W3X7*' -ErrorAction SilentlyContinue).Count -eq 1 -and @(Get-ChildItem (Join-Path $envOvHubB 'alpha') -Recurse -Filter '*W3X7*' -ErrorAction SilentlyContinue).Count -eq 0)
}
catch {
    Assert-True 'the override cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally { Remove-Item $envOvPkg -Recurse -Force -ErrorAction SilentlyContinue }


# A config.local.json that will not parse says so, once. The module's loader always did;
# six other readers (the prefix, the hub root, the agentic extension path, the help ports, the menu
# scores, the recent-errors count) swallowed the same failure, so a typo in a hand-edited file turned
# the machine back into an unconfigured one with no hint why. One helper, Write-P20ConfigParseWarning,
# says it once per process per file; the readers keep their fallback to the shipped defaults.
$badCfgPkg = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-config-malformed-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $badCfgPkg -Force | Out-Null
try {
    foreach ($file in @('utilities.psm1', 'config.default.json', 'consts.json')) { Invoke-LockRetry "scratch copy of $file" { Copy-Item (Join-Path $pkgRoot $file) $badCfgPkg -Force } }
    Invoke-LockRetry 'scratch copy' { Copy-Item (Join-Path $pkgRoot 'Scripts') $badCfgPkg -Recurse -Force }
    Invoke-LockRetry 'scratch copy' { Copy-Item (Join-Path $pkgRoot 'Config')  $badCfgPkg -Recurse -Force }
    $badLocal = Join-Path $badCfgPkg 'config.local.json'
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path $badLocal -Value '{ "commandPrefix": "zz", "quietStart": ' -Encoding UTF8 }
    $badQ = $badCfgPkg -replace "'", "''"
    $shippedPrefix = ((Get-Content (Join-Path $badCfgPkg 'config.default.json') -Raw) | ConvertFrom-Json).commandPrefix

    # Standalone: the scripts dot-sourced with no module, each reader called, one of them twice.
    $standalone = "`$env:PSModulePath = '$badQ'; Remove-Item Env:PROMPTS_ROOT -ErrorAction SilentlyContinue; " +
        ". '$badQ/Scripts/Resolve-CliPrefix.ps1'; . '$badQ/Scripts/Resolve-AgenticPrompt.ps1'; . '$badQ/Scripts/Show-ConfigHelp.ps1'; " +
        "`$seen = @(); " +
        "`$a = Resolve-P20ConfigPrefix -PackageRoot '$badQ' 3>&1; `$b = Resolve-P20ConfigPrefix -PackageRoot '$badQ' 3>&1; " +
        "`$c = Get-P20AgenticExtensionPath -PackageRoot '$badQ' 3>&1; `$d = Get-P20PromptsRoot -PackageRoot '$badQ' 3>&1; " +
        "`$e = Get-P20HelpPorts -RepoRoot '$badQ' 3>&1; " +
        "`$all = @(`$a) + @(`$b) + @(`$c) + @(`$d) + @(`$e); " +
        "`$warns = @(`$all | Where-Object { `$_ -is [System.Management.Automation.WarningRecord] }); " +
        "'WARN-COUNT=' + `$warns.Count; 'WARN-TEXT=' + `$warns[0].Message; " +
        "'PREFIX=' + (@(`$b | Where-Object { `$_ -is [string] }) | Select-Object -Last 1)"
    $outS = (Invoke-ConfigChild -Command $standalone).Output
    Assert-True 'a malformed config.local.json read by five standalone readers warns once, not five times' ($outS -match 'WARN-COUNT=1\b') $outS
    Assert-True 'the warning names the file and carries the parse error' ($outS -match '(?s)WARN-TEXT=Failed to parse config\.local\.json \(.+\)\. Using defaults only') $outS
    Assert-True 'and the prefix reader still falls back to the shipped default' ($outS -match ("PREFIX=" + [regex]::Escape($shippedPrefix) + "\b")) $outS

    # Through the module: the loader warns at import, a verb that reads the file again adds nothing.
    $module = (Join-Path $badCfgPkg 'utilities.psm1') -replace "'", "''"
    $typed = "`$env:PSModulePath = '$badQ'; " + $noTracker + "`$w = Import-Module '$module' -Force -DisableNameChecking 3>&1; " +
        "'IMPORT-WARN=' + @(`$w | Where-Object { `$_ -is [System.Management.Automation.WarningRecord] -and `$_.Message -match 'Failed to parse config.local.json' }).Count; " +
        "`$l = & { ${shippedPrefix}Menu } 3>&1 6>&1; " +
        "'LATER-WARN=' + @(`$l | Where-Object { `$_ -is [System.Management.Automation.WarningRecord] -and `$_.Message -match 'Failed to parse' }).Count"
    $outM = (Invoke-ConfigChild -Command $typed).Output
    Assert-True 'the module warns once at import' ($outM -match 'IMPORT-WARN=1\b') $outM
    Assert-True 'and a later verb that reads the file again says nothing more' ($outM -match 'LATER-WARN=0\b') $outM
}
catch {
    Assert-True 'the malformed-config cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally { Remove-Item $badCfgPkg -Recurse -Force -ErrorAction SilentlyContinue }

# Every reader of config.local.json, not only the first six. The first six it named got one
# warning; the tree has more, and a new one added quietly would swallow the failure again. So a SCAN:
# every ConvertFrom-Json whose operand comes from config.local.json (a string naming it, a variable
# assigned from one, a function parameter the file feeds it to) has to sit in a try whose catch says so
# -- through Write-P20ConfigParseWarning, or as a stated refusal (Write-CliError) the way Config does.
# The scan is an AST walk, so a comment or a string that mentions the file is not a reader.
function Get-ConfigLocalReaderScan {
    param([string]$Root)
    $result = @{ Readers = 0; Gaps = @(); Writers = @() }
    $files = @()
    foreach ($dir in @('Scripts', 'Config', 'Prompt20Toolkit', 'agent/ado')) {
        $d = Join-Path $Root $dir
        if (Test-Path $d) { $files += @(Get-ChildItem -Path $d -Filter '*.ps1' -File) }
    }
    foreach ($top in @('utilities.psm1')) { if (Test-Path (Join-Path $Root $top)) { $files += @(Get-Item (Join-Path $Root $top)) } }
    foreach ($f in $files) {
        if ($f.Name -eq 'Write-ConfigParseWarning.ps1') { continue }
        $text = [System.IO.File]::ReadAllText($f.FullName)
        if ($text -notmatch 'config\.local') { continue }
        $tokens = $null; $perr = $null
        $tree = [System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$perr)
        $scopeOf = { param($n) $f = $n.Parent; while ($f -and $f -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $f = $f.Parent }; if ($f) { return $f.Name } else { return '' } }
        $varsIn = { param($node) @($node.FindAll({ param($n) $n -is [System.Management.Automation.Language.VariableExpressionAst] }, $true) | ForEach-Object { $_.VariablePath.UserPath.ToLowerInvariant() }) }
        # Variables that carry config.local.json's path, to a fixed point.
        $tainted = @{}
        do {
            $before = $tainted.Count
            foreach ($as in @($tree.FindAll({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] }, $true))) {
                $lhs = $as.Left
                if ($lhs -isnot [System.Management.Automation.Language.VariableExpressionAst]) { continue }
                $rhsText = $as.Right.Extent.Text
                # A PATH carries the taint; what was read out of the file does not (a parsed object
                # is not a place to read from), so a read of any kind ends the chain.
                $isRead = @($as.Right.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -match '^(ConvertFrom-Json|Get-Content|Read-|ConvertTo-)' }, $true)).Count -gt 0
                if ($isRead) { continue }
                if ($lhs.VariablePath.UserPath -eq 'null') { continue }
                # The file's name closing a quoted string is a path; a sentence that mentions it is not.
                $hit = ($rhsText -match 'config\.local\.json[''"]')
                $scope = (& $scopeOf $as)
                if (-not $hit) { foreach ($v in (& $varsIn $as.Right)) { if ($tainted.ContainsKey($scope + '|' + $v) -or $tainted.ContainsKey('|' + $v)) { $hit = $true } } }
                if ($hit) { $tainted[$scope + '|' + $lhs.VariablePath.UserPath.ToLowerInvariant()] = $true }
            }
            foreach ($fe in @($tree.FindAll({ param($n) $n -is [System.Management.Automation.Language.ForEachStatementAst] }, $true))) {
                $hit = ($fe.Condition.Extent.Text -match 'config\.local\.json[''"]')
                $scope = (& $scopeOf $fe)
                if (-not $hit) { foreach ($v in (& $varsIn $fe.Condition)) { if ($tainted.ContainsKey($scope + '|' + $v) -or $tainted.ContainsKey('|' + $v)) { $hit = $true } } }
                if ($hit) { $tainted[$scope + '|' + $fe.Variable.VariablePath.UserPath.ToLowerInvariant()] = $true }
            }
        } while ($tainted.Count -ne $before)
        # Taint is per function (a name reused in another function is another variable); script scope is seen by all.
        $isLocalText = {
            param($t, $scope)
            if ($t -match 'config\.local') { return $true }
            foreach ($k in $tainted.Keys) {
                $bar = $k.IndexOf('|')
                if ($bar -ne 0 -and $k.Substring(0, $bar) -ne $scope) { continue }
                if ($t -match ('\$' + [regex]::Escape($k.Substring($bar + 1)) + '\b')) { return $true }
            }
            return $false
        }
        foreach ($cmd in @($tree.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq 'ConvertFrom-Json' }, $true))) {
            # The statement the call belongs to: its pipeline's outermost statement.
            $stmt = $cmd
            while ($stmt.Parent -and -not ($stmt.Parent -is [System.Management.Automation.Language.StatementBlockAst] -or $stmt.Parent -is [System.Management.Automation.Language.NamedBlockAst])) { $stmt = $stmt.Parent }
            $local = (& $isLocalText $stmt.Extent.Text (& $scopeOf $cmd))
            if (-not $local) {
                # A function parameter, fed config.local.json's path by a call elsewhere in the file.
                $fn = $cmd.Parent
                while ($fn -and $fn -isnot [System.Management.Automation.Language.FunctionDefinitionAst]) { $fn = $fn.Parent }
                $params = @()
                if ($fn -and $fn.Parameters) { $params = @($fn.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath.ToLowerInvariant() }) }
                elseif ($fn -and $fn.Body.ParamBlock) { $params = @($fn.Body.ParamBlock.Parameters | ForEach-Object { $_.Name.VariablePath.UserPath.ToLowerInvariant() }) }
                $usesParam = $false
                foreach ($v in (& $varsIn $stmt)) { if ($params -contains $v) { $usesParam = $true } }
                if ($usesParam) {
                    foreach ($call in @($tree.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -eq $fn.Name }, $true))) {
                        if (& $isLocalText $call.Extent.Text (& $scopeOf $call)) { $local = $true }
                    }
                }
            }
            if (-not $local) { continue }
            $result.Readers++
            $ok = $false
            $node = $cmd
            while ($node.Parent) {
                $parent = $node.Parent
                if ($parent -is [System.Management.Automation.Language.TryStatementAst] -and [object]::ReferenceEquals($parent.Body, $node)) {
                    # A CALL in the catch (a mention in a comment or in Get-Command is not one).
                    foreach ($cc in @($parent.CatchClauses)) {
                        $says = @($cc.Body.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -in @('Write-P20ConfigParseWarning', 'Write-CliError') }, $true))
                        if ($says.Count -gt 0) { $ok = $true }
                    }
                }
                $node = $parent
            }
            if (-not $ok) {
                $rel = $f.FullName.Substring($Root.TrimEnd('\', '/').Length).TrimStart('\', '/') -replace '\\', '/'
                $result.Gaps += ($rel + ':' + $cmd.Extent.StartLineNumber)
            }
        }
        # WRITERS. config.local.json has one writer, Config's (Write-ConfigJson in
        # Scripts/Write-ConfigJson.ps1: no BOM, LF, atomic). Anything else that puts bytes
        # into the file -- Set-Content, Add-Content, Out-File, Tee-Object, a [System.IO.File]
        # write, a > redirection -- is a second writer, and is named by file and line.
        $writeNodes = @($tree.FindAll({ param($n)
                    ($n -is [System.Management.Automation.Language.CommandAst] -and $n.GetCommandName() -in @('Set-Content', 'Add-Content', 'Out-File', 'Tee-Object')) -or
                    ($n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] -and $n.Member.Extent.Text -match '^(WriteAllText|WriteAllBytes|WriteAllLines|AppendAllText|AppendAllLines)$') -or
                    ($n -is [System.Management.Automation.Language.FileRedirectionAst])
                }, $true))
        foreach ($w in $writeNodes) {
            # The write's TARGET only -- what it writes is not where it writes: the path argument
            # (-Path / -LiteralPath / -FilePath, else the first positional), the call's first
            # argument, or the redirection's location.
            $target = ''
            if ($w -is [System.Management.Automation.Language.FileRedirectionAst]) { $target = $w.Location.Extent.Text }
            elseif ($w -is [System.Management.Automation.Language.InvokeMemberExpressionAst]) {
                if ($w.Arguments -and $w.Arguments.Count -gt 0) { $target = $w.Arguments[0].Extent.Text }
            }
            else {
                $els = @($w.CommandElements)
                for ($i = 1; $i -lt $els.Count; $i++) {
                    $el = $els[$i]
                    if ($el -is [System.Management.Automation.Language.CommandParameterAst]) {
                        if ($el.ParameterName -match '^(Path|LiteralPath|FilePath|PSPath)$') {
                            if ($el.Argument) { $target = $el.Argument.Extent.Text }
                            elseif ($i + 1 -lt $els.Count) { $target = $els[$i + 1].Extent.Text }
                            break
                        }
                        # A switch or a named value: step over the value it takes.
                        if (-not $el.Argument -and $i + 1 -lt $els.Count -and $els[$i + 1] -isnot [System.Management.Automation.Language.CommandParameterAst] -and $el.ParameterName -notmatch '^(Force|NoNewline|Append|NoClobber|PassThru|WhatIf|Confirm)$') { $i++ }
                        continue
                    }
                    if (-not $target) { $target = $el.Extent.Text; break }
                }
            }
            if (-not $target) { continue }
            if (-not (& $isLocalText $target (& $scopeOf $w))) { continue }
            $rel = $f.FullName.Substring($Root.TrimEnd('\', '/').Length).TrimStart('\', '/') -replace '\\', '/'
            $result.Writers += ($rel + ':' + $w.Extent.StartLineNumber)
        }
    }
    return $result
}

$scan = Get-ConfigLocalReaderScan -Root $pkgRoot
Assert-True ('the tree scan finds the readers of config.local.json (' + $scan.Readers + ')') ($scan.Readers -ge 8) 'the scan went blind: it should see at least the loader, the prefix, hub root, agentic path, help ports, menu scores, recent errors and the agent port'
Assert-True 'every reader of config.local.json says so when the file will not parse' ($scan.Gaps.Count -eq 0) ('no Write-P20ConfigParseWarning (or stated refusal) in the catch at: ' + ($scan.Gaps -join ', '))
Assert-True 'nothing but Config''s writer (Write-ConfigJson) writes config.local.json -- utilities.psm1, Scripts/, Config/' ($scan.Writers.Count -eq 0) ('a second writer of config.local.json at: ' + ($scan.Writers -join ', '))

# The scan is only worth having if it can fail: a scratch tree with one unrouted reader and one routed.
$scanProbe = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-config-scan-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path (Join-Path $scanProbe 'Scripts') -Force | Out-Null
try {
    $probeSrc = @'
$p = Join-Path $root 'config.local.json'
try { $a = Get-Content $p -Raw | ConvertFrom-Json } catch { $a = $null }
try { $b = Get-Content $p -Raw | ConvertFrom-Json } catch { $null = Write-P20ConfigParseWarning -Path $p -Message $_.Exception.Message }
$c = Get-Content (Join-Path $root 'config.default.json') -Raw | ConvertFrom-Json
$a | ConvertTo-Json | Set-Content $p -Encoding UTF8
[System.IO.File]::WriteAllText($p, '{}')
Write-ConfigJson -Path $p -Value $a
$c | ConvertTo-Json | Set-Content (Join-Path $root 'config.default.json')
'@
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path (Join-Path $scanProbe 'Scripts/Probe.ps1') -Value $probeSrc -Encoding ASCII }
    $probeScan = Get-ConfigLocalReaderScan -Root $scanProbe
    Assert-True 'the scan counts both readers of config.local.json in a probe, and not the default file' ($probeScan.Readers -eq 2) ('readers=' + $probeScan.Readers)
    Assert-True 'and names only the one that swallows the failure, with its line' ($probeScan.Gaps.Count -eq 1 -and $probeScan.Gaps[0] -eq 'Scripts/Probe.ps1:2') ($probeScan.Gaps -join ', ')
    Assert-True 'the scan names both second writers of config.local.json by line, not Config''s writer and not the default file' `
        (($probeScan.Writers -join ',') -eq 'Scripts/Probe.ps1:5,Scripts/Probe.ps1:6') ($probeScan.Writers -join ', ')
}
catch { Assert-True 'the scan probe ran to the end without a terminating error' $false $_.Exception.Message }
finally { Remove-Item $scanProbe -Recurse -Force -ErrorAction SilentlyContinue }

# The later readers, run for real against a scratch package. A malformed file: one warning for
# the whole process, a reader that falls back, and the two WRITERS (Menu -Reset, Log -Ack) leave the
# bytes alone and say why. A file that parses but holds a bad date: the warning names the key.
$p405 = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-config-405-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
New-Item -ItemType Directory -Path $p405 -Force | Out-Null
try {
    foreach ($file in @('utilities.psm1', 'config.default.json', 'consts.json')) { Invoke-LockRetry "scratch copy of $file" { Copy-Item (Join-Path $pkgRoot $file) $p405 -Force } }
    Invoke-LockRetry 'scratch copy' { Copy-Item (Join-Path $pkgRoot 'Scripts') $p405 -Recurse -Force }
    Invoke-LockRetry 'scratch copy' { Copy-Item (Join-Path $pkgRoot 'Config')  $p405 -Recurse -Force }
    $p405Local = Join-Path $p405 'config.local.json'
    $p405Q = $p405 -replace "'", "''"
    $p405Prefix = ((Get-Content (Join-Path $p405 'config.default.json') -Raw) | ConvertFrom-Json).commandPrefix
    $p405Logs = Join-Path $p405 'logs'
    New-Item -ItemType Directory -Path $p405Logs -Force | Out-Null
    Invoke-LockRetry 'write of a scratch file' { Set-Content -Path (Join-Path $p405Logs 'usage.scratch.log') -Value ("2026-10-01T10:00:00`tERR`tscratch`tx`tboom") -Encoding UTF8 }
    $p405LogsQ = $p405Logs -replace "'", "''"
    $isWarn = '[System.Management.Automation.WarningRecord]'

    # (a) the standalone readers the scan found: the agent port and the lifecycle read, one process.
    $badBytes = '{ "web": { "agentPort": 9999 }, "x": '
    Invoke-LockRetry 'write of a scratch file' { [System.IO.File]::WriteAllText($p405Local, $badBytes) }
    $cmdA = "`$env:PSModulePath = '$p405Q'; Remove-Item Env:PROMPTS_ROOT -ErrorAction SilentlyContinue; " +
        ". '$p405Q/Scripts/Resolve-HubConfig.ps1'; . '$p405Q/Scripts/Get-AgentPort.ps1'; . '$p405Q/Scripts/Get-SpaceLifecycle.ps1'; " +
        "`$a = Get-P20AgentPort -RepoRoot '$p405Q' 3>&1; `$b = Get-P20AgentPort -RepoRoot '$p405Q' 3>&1; `$c = Get-P20SpaceLifecycleState -PackageRoot '$p405Q' 3>&1; " +
        "`$d = Read-P20LocalConfigJson -Path '$p405Q/config.local.json' 3>&1; " +
        "`$w = @(@(`$a) + @(`$b) + @(`$c) + @(`$d) | Where-Object { `$_ -is $isWarn }); " +
        "'A-WARN-COUNT=' + `$w.Count; 'A-WARN-TEXT=' + `$w[0].Message; 'A-PORT=' + @(`$b | Where-Object { `$_ -is [int] })[0]"
    $outA = (Invoke-ConfigChild -Command $cmdA).Output
    Assert-True 'the agent port, the lifecycle read and the shared reader warn once between them' ($outA -match 'A-WARN-COUNT=1\b') $outA
    Assert-True 'and the warning is the loader''s sentence' ($outA -match '(?s)A-WARN-TEXT=Failed to parse config\.local\.json \(.+\)\. Using defaults only') $outA
    Assert-True 'and the agent port still comes from the shipped file' ($outA -match 'A-PORT=\d+') $outA

    # (b) the writers refuse a file they cannot read, and leave it as it was.
    $cmdB = "`$env:PSModulePath = '$p405Q'; `$env:P20_USAGE_LOG_DIR = '$p405LogsQ'; " + $noTracker + "Import-Module '$p405Q/utilities.psm1' -Force -DisableNameChecking 3>`$null; " +
        "`$r = & { ${p405Prefix}Menu -Reset } 3>&1 6>&1 2>&1 | Out-String; 'RESET-OUT=' + (`$r -replace '\s+', ' '); " +
        "`$l = & { ${p405Prefix}Log -Ack } 3>&1 6>&1 2>&1 | Out-String; 'ACK-OUT=' + (`$l -replace '\s+', ' ')"
    $outB = (Invoke-ConfigChild -Command $cmdB).Output
    Assert-True 'Menu -Reset on a malformed file says it was not reset' ($outB -match 'RESET-OUT=.*will not parse, so the menu scores were not reset') $outB
    Assert-True 'and Log -Ack on a malformed file says it did not acknowledge' ($outB -match 'ACK-OUT=.*will not parse, so the errors were not acknowledged') $outB
    $afterBytes = [System.IO.File]::ReadAllText($p405Local)
    Assert-True 'and neither writer changed a byte of it' ($afterBytes -eq $badBytes) $afterBytes

    # (c) a file that parses, with a bad date: the warning names the key, never "Failed to parse".
    Invoke-LockRetry 'write of a scratch file' { [System.IO.File]::WriteAllText($p405Local, '{ "menuResetTimestamp": "when it feels right", "errorsAckedAt": "nope" }') }
    $cmdC = "`$env:PSModulePath = '$p405Q'; `$env:P20_USAGE_LOG_DIR = '$p405LogsQ'; " + $noTracker + "`$w = Import-Module '$p405Q/utilities.psm1' -Force -DisableNameChecking 3>&1; " +
        "`$l = & { ${p405Prefix}Menu } 3>&1 6>&1; `$l2 = & { ${p405Prefix}Menu } 3>&1 6>&1; " +
        "`$all = @(@(`$w) + @(`$l) + @(`$l2) | Where-Object { `$_ -is $isWarn } | ForEach-Object { `$_.Message }); " +
        "'C-KEY-RESET=' + @(`$all | Where-Object { `$_ -match 'menuResetTimestamp is not a date \(when it feels right\)' }).Count; " +
        "'C-KEY-ACK=' + @(`$all | Where-Object { `$_ -match 'errorsAckedAt is not a date \(nope\)' }).Count; " +
        "'C-FAILED=' + @(`$all | Where-Object { `$_ -match 'Failed to parse' }).Count"
    $outC = (Invoke-ConfigChild -Command $cmdC).Output
    Assert-True 'a bad menuResetTimestamp is named, once, over two menus' ($outC -match 'C-KEY-RESET=1\b') $outC
    Assert-True 'a bad errorsAckedAt is named, once, over two menus' ($outC -match 'C-KEY-ACK=1\b') $outC
    Assert-True 'and a file that parses is never called unparseable' ($outC -match 'C-FAILED=0\b') $outC

    # (d) SwitchSpace is the third writer: with a malformed file it states a refusal (exit 2) and writes nothing.
    Invoke-LockRetry 'write of a scratch file' { [System.IO.File]::WriteAllText($p405Local, $badBytes) }
    $cmdD = "`$env:PSModulePath = '$p405Q'; `$env:P20_USAGE_LOG_DIR = '$p405LogsQ'; " + $noTracker + "Import-Module '$p405Q/utilities.psm1' -Force -DisableNameChecking 3>`$null; " +
        "`$r = & { ${p405Prefix}SwitchSpace azure-demo } 3>&1 6>&1 2>&1 | Out-String; 'SWITCH-CODE=' + `$LASTEXITCODE; 'SWITCH-OUT=' + (`$r -replace '\s+', ' ')"
    $outD = (Invoke-ConfigChild -Command $cmdD).Output
    Assert-True 'SwitchSpace on a malformed file exits 2' ($outD -match 'SWITCH-CODE=2\b') $outD
    Assert-True 'and states why, as an Error' ($outD -match 'SWITCH-OUT=.*Error:.*will not parse, so the Space was not switched') $outD
    Assert-True 'and leaves the file byte for byte as it was' ([System.IO.File]::ReadAllText($p405Local) -eq $badBytes) ([System.IO.File]::ReadAllText($p405Local))

    # (e) The two that write when the file DOES parse -- SwitchSpace and Log -Ack -- write it the way
    # Config does (Write-ConfigJson): no BOM, LF, every other key kept, and a date-looking string kept
    # as the string it was. Run on THIS host, which the suite runs under both: Set-Content -Encoding
    # UTF8 put a BOM on the file under Windows PowerShell 5.1 and not under 7.
    $goodJson = '{ "quietStart": true, "menuResetTimestamp": "2026-10-01T09:00:00" }'
    Invoke-LockRetry 'write of a scratch file' { [System.IO.File]::WriteAllText($p405Local, $goodJson, (New-Object System.Text.UTF8Encoding($true))) }
    $cmdE = "`$env:PSModulePath = '$p405Q' + [System.IO.Path]::PathSeparator + `$env:PSModulePath; `$env:P20_USAGE_LOG_DIR = '$p405LogsQ'; " +
        "Import-Module '$p405Q/utilities.psm1' -Force -DisableNameChecking 3>`$null; " +
        "`$null = & { ${p405Prefix}SwitchSpace azure-demo } *>&1; 'SWITCH-CODE=' + `$LASTEXITCODE"
    $outE = (Invoke-ConfigChild -Command $cmdE).Output.TrimEnd([char[]]@(13, 10))
    $eBytes = [System.IO.File]::ReadAllBytes($p405Local)
    $eText = [System.Text.Encoding]::UTF8.GetString($eBytes)
    Assert-True 'SwitchSpace over a parsing file exits 0' ($outE -match 'SWITCH-CODE=0\b') $outE
    Assert-True 'and writes config.local.json with no BOM on this host' (-not ($eBytes.Length -ge 3 -and $eBytes[0] -eq 0xEF -and $eBytes[1] -eq 0xBB -and $eBytes[2] -eq 0xBF)) (($eBytes | Select-Object -First 3) -join ',')
    Assert-True 'with LF line endings and the two-space indent Config writes' (($eText -notmatch "`r") -and ($eText -match '(?m)^  "activeSpace": "azure-demo"')) $eText
    Assert-True 'keeping the keys it did not change, a date-looking string as itself' (($eText -match '"quietStart": true') -and ($eText -match '"menuResetTimestamp": "2026-10-01T09:00:00"')) $eText

    Invoke-LockRetry 'write of a scratch file' { [System.IO.File]::WriteAllText($p405Local, $goodJson, (New-Object System.Text.UTF8Encoding($true))) }
    $cmdF = "`$env:PSModulePath = '$p405Q' + [System.IO.Path]::PathSeparator + `$env:PSModulePath; `$env:P20_USAGE_LOG_DIR = '$p405LogsQ'; " +
        "Import-Module '$p405Q/utilities.psm1' -Force -DisableNameChecking 3>`$null; " +
        "`$null = & { ${p405Prefix}Log -Ack } *>&1; 'ACK-CODE=' + `$LASTEXITCODE"
    $outF = (Invoke-ConfigChild -Command $cmdF).Output.TrimEnd([char[]]@(13, 10))
    $fBytes = [System.IO.File]::ReadAllBytes($p405Local)
    $fText = [System.Text.Encoding]::UTF8.GetString($fBytes)
    Assert-True 'Log -Ack over a parsing file exits 0' ($outF -match 'ACK-CODE=0\b') $outF
    Assert-True 'and writes config.local.json with no BOM on this host' (-not ($fBytes.Length -ge 3 -and $fBytes[0] -eq 0xEF -and $fBytes[1] -eq 0xBB -and $fBytes[2] -eq 0xBF)) (($fBytes | Select-Object -First 3) -join ',')
    Assert-True 'with LF line endings, and the stamp it writes' (($fText -notmatch "`r") -and ($fText -match '(?m)^  "errorsAckedAt": "\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}"')) $fText
    Assert-True 'keeping the keys it did not change, a date-looking string as itself' (($fText -match '"quietStart": true') -and ($fText -match '"menuResetTimestamp": "2026-10-01T09:00:00"')) $fText

    # (g) A zero-byte (or whitespace-only) config.local.json is an empty object, not a parse failure:
    # Log -Ack and SwitchSpace both write through it instead of dereferencing a null.
    foreach ($emptyCase in @(@{ Name = 'zero-byte'; Text = '' }, @{ Name = 'whitespace-only'; Text = "  `n" })) {
        foreach ($verbCase in @(@{ Verb = 'Log -Ack'; Call = "${p405Prefix}Log -Ack"; Key = 'errorsAckedAt' }, @{ Verb = 'SwitchSpace'; Call = "${p405Prefix}SwitchSpace azure-demo"; Key = 'activeSpace' })) {
            Invoke-LockRetry 'write of a scratch file' { [System.IO.File]::WriteAllText($p405Local, $emptyCase.Text) }
            $cmdG = "`$env:PSModulePath = '$p405Q' + [System.IO.Path]::PathSeparator + `$env:PSModulePath; `$env:P20_USAGE_LOG_DIR = '$p405LogsQ'; " +
                "Import-Module '$p405Q/utilities.psm1' -Force -DisableNameChecking 3>`$null; " +
                "`$null = & { $($verbCase.Call) } *>&1; 'EMPTY-CODE=' + `$LASTEXITCODE"
            $outG = (Invoke-ConfigChild -Command $cmdG).Output.TrimEnd([char[]]@(13, 10))
            $gText = [System.IO.File]::ReadAllText($p405Local)
            Assert-True "$($verbCase.Verb) over a $($emptyCase.Name) config.local.json exits 0" ($outG -match 'EMPTY-CODE=0\b') $outG
            Assert-True "and writes $($verbCase.Key) into it" ($gText -match ('"' + $verbCase.Key + '"')) $gText
        }
    }
}
catch { Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message }
finally { Remove-Item $p405 -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host "-- A write that cannot replace the file leaves it as it was --" -ForegroundColor Cyan
$onWindows = ([System.Environment]::OSVersion.Platform -eq [System.PlatformID]::Win32NT)
$box = New-ConfigSandbox
# A way to make the replacement itself fail while the temp file can still be created: the
# target is made immutable. chflags on macOS and the BSDs; chattr on Linux, root only.
$lockOn = $null
$lockOff = $null
$lockOffCmd = ''
if (-not $onWindows) {
    if (Get-Command chflags -ErrorAction SilentlyContinue) {
        $lockOn = { param($f) & chflags uchg $f }
        $lockOff = { param($f) & chflags nouchg $f }
        $lockOffCmd = 'chflags nouchg'
    }
    elseif ((Get-Command chattr -ErrorAction SilentlyContinue) -and ((& id -u) -eq '0')) {
        $lockOn = { param($f) & chattr +i $f }
        $lockOff = { param($f) & chattr -i $f }
        $lockOffCmd = 'chattr -i'
    }
}
$localFile = $null
$callDir = $null
$hubFile = $null
try {
    $localFile = Join-Path $box.Pkg 'config.local.json'
    $left = { @(Get-ChildItem -LiteralPath $box.Pkg -Filter '*.p20tmp' -Force -ErrorAction SilentlyContinue) }
    $sameBytes = { param($x, $y) [System.Convert]::ToBase64String($x) -eq [System.Convert]::ToBase64String($y) }

    $w1 = Invoke-Config $box @('-Set', 'isDemoDismissed=true')
    $w2 = Invoke-Config $box @('-Set', 'quietStart=true')
    Assert-True 'two writes in a row both land' ($w1.ExitCode -eq 0 -and $w2.ExitCode -eq 0) ($w1.Output + $w2.Output)
    Assert-True 'and leave no temp file beside the target' ((& $left).Count -eq 0) ((& $left).Name -join ', ')

    . (Join-Path $box.Pkg 'Scripts/Write-ConfigJson.ps1')
    $t1 = New-P20ConfigTempPath -Path $localFile
    $t2 = New-P20ConfigTempPath -Path $localFile
    Assert-True 'the temp name is unique per write' ($t1 -ne $t2) "$t1 / $t2"
    Assert-True 'and sits beside the target, so the replacement stays on one volume' ((Split-Path -Parent $t1) -eq (Split-Path -Parent $localFile) -and $t1.EndsWith('.p20tmp')) $t1
    Assert-Equal 'the shared failure sentence, for a file that was there' 'Could not write x.json (why); the file is as it was.' (Get-P20WriteFailureSentence -Path 'x.json' -Reason 'why')
    Assert-Equal 'and for a file that was not' 'Could not write x.json (why); there is still no file.' (Get-P20WriteFailureSentence -Path 'x.json' -Reason 'why' -Existed $false)
    $policy = Get-P20ConfigReplacePolicy
    Assert-True 'the replacement policy is a function: a short, growing list of waits' (@($policy.WaitsMs).Count -ge 3 -and @($policy.WaitsMs)[0] -lt @($policy.WaitsMs)[-1] -and (@($policy.WaitsMs) | Measure-Object -Sum).Sum -lt 2000) (@($policy.WaitsMs) -join ',')

    # A script that dot-sources the writer and a CHILD script that calls it do not share
    # script scope: the writer must not read a script variable of the file that defined it.
    $callDir = Join-Path $box.Root 'callers'
    New-Item -ItemType Directory -Path $callDir -Force | Out-Null
    $childTarget = Join-Path $callDir 'child-target.json'
    [System.IO.File]::WriteAllText($childTarget, '{"v": 0}')
    $childScript = Join-Path $callDir 'child.ps1'
    [System.IO.File]::WriteAllText($childScript, 'param($f) Write-ConfigJson -Path $f -Value ([pscustomobject]@{ v = 2; nested = [pscustomobject]@{ k = 1 } })')
    & $childScript $childTarget
    $childText = [System.IO.File]::ReadAllText($childTarget)
    Assert-True 'a child script that calls the writer a parent dot-sourced writes the file' ($childText -match '"v": 2') $childText
    Assert-True 'in the one format: two-space indent, nested one level further, LF' ($childText -eq ("{`n  `"v`": 2,`n  `"nested`": {`n    `"k`": 1`n  }`n}`n")) $childText
    Assert-True 'and leaves no temp file' (@(Get-ChildItem -LiteralPath $callDir -Filter '*.p20tmp' -Force).Count -eq 0)

    $beforeBytes = [System.IO.File]::ReadAllBytes($localFile)
    if (-not $onWindows -and (Get-Command chmod -ErrorAction SilentlyContinue) -and (& id -u) -ne '0') {
        & chmod '555' $box.Pkg
        try { $refused = Invoke-Config $box @('-Set', 'isDemoDismissed=false') }
        finally { & chmod '755' $box.Pkg }
        $afterBytes = [System.IO.File]::ReadAllBytes($localFile)
        Assert-Equal 'a write the folder will not take exits 2' 2 $refused.ExitCode
        Assert-True 'and states it, and that the file is as it was' ($refused.Output -match 'Could not write .*config\.local\.json .*; the file is as it was\.') $refused.Output
        Assert-True 'the reason is the cause, not the name of the call that failed' ($refused.Output -notmatch 'Exception calling') $refused.Output
        Assert-True 'the target is byte-identical' (& $sameBytes $beforeBytes $afterBytes)
        Assert-True 'and no temp file is left' ((& $left).Count -eq 0) ((& $left).Name -join ', ')
    }
    else { Write-Host '  SKIP  a folder that refuses the temp file -- needs POSIX permissions and a non-root user' -ForegroundColor DarkYellow }

    if ($lockOn) {
        # The temp file is created, then the replacement is refused every time: the retry runs
        # out and the writer states it.
        & $lockOn $localFile
        try {
            $locked = Invoke-Config $box @('-Set', 'isDemoDismissed=false')
            $afterLocked = [System.IO.File]::ReadAllBytes($localFile)
        }
        finally { & $lockOff $localFile }
        Assert-Equal 'a target whose replacement is refused every time: exits 2' 2 $locked.ExitCode
        Assert-True 'with the stated sentence' ($locked.Output -match 'Could not write .*config\.local\.json .*; the file is as it was\.') $locked.Output
        Assert-True 'the target is byte-identical' (& $sameBytes $beforeBytes $afterLocked)
        Assert-True 'and no temp file is left' ((& $left).Count -eq 0) ((& $left).Name -join ', ')

        # A refusal that lifts partway through the retry lands.
        $briefTarget = Join-Path $callDir 'brief-target.json'
        [System.IO.File]::WriteAllText($briefTarget, '{"v": 0}')
        & $lockOn $briefTarget
        $releaser = $null
        $briefText = ''
        $briefMs = 0
        try {
            $releaseScript = Join-Path $callDir 'release.sh'
            [System.IO.File]::WriteAllText($releaseScript, "sleep 0.3`n$lockOffCmd '$briefTarget'`n")
            $releaser = Start-Process -FilePath '/bin/sh' -ArgumentList @($releaseScript) -PassThru
            $clock = [System.Diagnostics.Stopwatch]::StartNew()
            & {
                # Known waits, so the row proves a retry happened: 100 ms, 100, then 400.
                function Get-P20ConfigReplacePolicy { return @{ WaitsMs = @(100, 100, 400) } }
                Write-ConfigJson -Path $briefTarget -Value ([pscustomobject]@{ v = 3 })
            }
            $briefMs = $clock.ElapsedMilliseconds
            $briefText = [System.IO.File]::ReadAllText($briefTarget)
        }
        catch { $briefText = 'THREW: ' + $_.Exception.Message }
        finally {
            if ($releaser) { $null = $releaser.WaitForExit(5000) }
            & $lockOff $briefTarget
        }
        Assert-True 'a refusal that lifts after 300 ms: the writer waits and the write lands' ($briefText -match '"v": 3') $briefText
        Assert-True 'and it took the retries to get there, not the first attempt' ($briefMs -ge 200) "$briefMs ms"
        Assert-True 'and leaves no temp file' (@(Get-ChildItem -LiteralPath $callDir -Filter '*.p20tmp' -Force).Count -eq 0)
    }
    else { Write-Host '  SKIP  a replacement refused while the temp file can be made -- needs chflags (macOS, BSD) or chattr as root' -ForegroundColor DarkYellow }

    # A temp write that fails part way (a full disk) must not put what it wrote in place.
    $partialDir = Join-Path $callDir 'partial'
    New-Item -ItemType Directory -Path $partialDir -Force | Out-Null
    $partialTarget = Join-Path $partialDir 'config.local.json'
    $script:partialSaid = ''
    & {
        function Write-CardText { param($Path, $Content, [switch]$New) [System.IO.File]::WriteAllText($Path, $Content.Substring(0, 5)); throw [System.IO.IOException]::new('No space left on device') }
        try { Write-ConfigJson -Path $partialTarget -Value ([pscustomobject]@{ a = 1; b = 2 }); $script:partialSaid = 'RETURNED OK' }
        catch { $script:partialSaid = $_.Exception.Message }
    }
    Assert-True 'a first write whose temp file is cut short states it and says there is still no file' ($script:partialSaid -match 'No space left on device' -and $script:partialSaid -match 'there is still no file\.$') $script:partialSaid
    Assert-True 'creates no target, whole or in part' (-not (Test-Path -LiteralPath $partialTarget))
    Assert-True 'and leaves no temp file' (@(Get-ChildItem -LiteralPath $partialDir -Force).Count -eq 0)

    # A temp file of the wrong length is never put in place, even when the writer returned.
    $shortTarget = Join-Path $partialDir 'short.json'
    [System.IO.File]::WriteAllText($shortTarget, '{"v": 0}')
    $script:shortSaid = ''
    & {
        function Write-CardText { param($Path, $Content, [switch]$New) [System.IO.File]::WriteAllText($Path, $Content.Substring(0, 5)) }
        try { Write-ConfigJson -Path $shortTarget -Value ([pscustomobject]@{ a = 1; b = 2 }); $script:shortSaid = 'RETURNED OK' }
        catch { $script:shortSaid = $_.Exception.Message }
    }
    Assert-True 'a temp file that returned short is refused, not moved into place' ($script:shortSaid -match 'Could not write ' -and $script:shortSaid -ne 'RETURNED OK') $script:shortSaid
    Assert-Equal 'and the target is as it was' '{"v": 0}' ([System.IO.File]::ReadAllText($shortTarget))
    Assert-True 'with no temp file left' (@(Get-ChildItem -LiteralPath $partialDir -Filter '*.p20tmp' -Force).Count -eq 0)

    # Two files in one call: the second cannot be written, the first already was.
    Set-HubRoot $box
    [void](Invoke-Config $box @('-Set', 'spaces.fx.name=Fixture Space', '-Hub'))
    $hubFile = Join-Path $box.Hub 'hub.json'
    $hubBefore = [System.IO.File]::ReadAllBytes($hubFile)
    $localBefore = [System.IO.File]::ReadAllBytes($localFile)
    $lockHubDir = (-not $lockOn) -and (-not $onWindows) -and (Get-Command chmod -ErrorAction SilentlyContinue) -and ((& id -u) -ne '0')
    if ($lockOn -or $lockHubDir) {
        if ($lockOn) { & $lockOn $hubFile } else { & chmod '555' $box.Hub }
        try { $two = Invoke-Config $box @('-Set', '{"isDemoDismissed": false, "spaces.fx.name": "Changed"}') }
        finally { if ($lockOn) { & $lockOff $hubFile } else { & chmod '755' $box.Hub } }
        Assert-Equal 'a call that changes two files, the second refused: exits 2' 2 $two.ExitCode
        Assert-True 'saying it could not write hub.json, and that config.local.json was already written' ($two.Output -match 'Could not write .*hub\.json .*; the file is as it was\.' -and $two.Output -match 'config\.local\.json was already written\.') $two.Output
        Assert-True 'with the shared hint' ($two.Output -match 'Close the program that has it open, or check that its folder can be written, then run the same command again\.') $two.Output
        Assert-True 'the refused file is byte-identical' (& $sameBytes $hubBefore ([System.IO.File]::ReadAllBytes($hubFile)))
        Assert-True 'and the first one carries the change' (-not (& $sameBytes $localBefore ([System.IO.File]::ReadAllBytes($localFile))))
    }
    else { Write-Host '  SKIP  a two-file Config -Set whose second file is refused -- needs chflags, chattr as root, or POSIX permissions as a non-root user' -ForegroundColor DarkYellow }

    # Log -Ack states its refusal the same way.
    $ackScript = Join-Path $box.Pkg 'Scripts/Get-ToolkitLog.ps1'
    $ackBefore = [System.IO.File]::ReadAllBytes($localFile)
    if ($lockOn -or $lockHubDir) {
        if ($lockOn) { & $lockOn $localFile } else { & chmod '555' $box.Pkg }
        try {
            $ackCmd = "& '" + ($ackScript -replace "'", "''") + "' -Ack; exit `$LASTEXITCODE"
            $ackRun = Invoke-ConfigChild -NonInteractive -Command $ackCmd
            $ackOut = $ackRun.Output
            $ackCode = $ackRun.ExitCode
        }
        finally { if ($lockOn) { & $lockOff $localFile } else { & chmod '755' $box.Pkg } }
        Assert-Equal 'Log -Ack with its file refused: exits 2' 2 $ackCode
        Assert-True 'with the sentence and the hint' ($ackOut -match 'Could not write .*config\.local\.json .*; the file is as it was\.' -and $ackOut -match 'run the same command again\.') $ackOut
        Assert-True 'and the file byte-identical' (& $sameBytes $ackBefore ([System.IO.File]::ReadAllBytes($localFile)))
    }
    else { Write-Host '  SKIP  Log -Ack with its file refused -- needs chflags, chattr as root, or POSIX permissions as a non-root user' -ForegroundColor DarkYellow }

    if ($onWindows) {
        # Held for the whole run: every attempt fails, so the refusal is the one deterministic outcome.
        # The rows above wrote this file again (the hub root), so its bytes are read here, just before the hold.
        $heldBefore = [System.IO.File]::ReadAllBytes($localFile)
        $holder = New-Object System.IO.FileStream($localFile, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
        try { $held = Invoke-Config $box @('-Set', 'isDemoDismissed=false') }
        finally { $holder.Dispose() }
        $afterHeld = [System.IO.File]::ReadAllBytes($localFile)
        Assert-Equal 'a target held open with FileShare.Read for the whole run: exits 2' 2 $held.ExitCode
        Assert-True 'with the stated sentence, the target byte-identical and no temp file left' ($held.Output -match 'the file is as it was\.' -and (& $sameBytes $heldBefore $afterHeld) -and (& $left).Count -eq 0) $held.Output
        $again = Invoke-Config $box @('-Set', 'isDemoDismissed=false')
        Assert-Equal 'once the hold is gone the write lands' 0 $again.ExitCode

        # Held briefly by a second process: the writer waits and the write lands.
        $briefTarget = Join-Path $callDir 'brief-held.json'
        [System.IO.File]::WriteAllText($briefTarget, '{"v": 0}')
        $held1 = Join-Path $callDir 'held.marker'
        $go = Join-Path $callDir 'go.marker'
        $holderScript = Join-Path $callDir 'hold.ps1'
        [System.IO.File]::WriteAllText($holderScript, @'
param($Target, $Held, $Go)
$f = New-Object System.IO.FileStream($Target, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::Read)
[System.IO.File]::WriteAllText($Held, 'held')
$deadline = [DateTime]::UtcNow.AddSeconds(60)
while (-not (Test-Path -LiteralPath $Go) -and [DateTime]::UtcNow -lt $deadline) { Start-Sleep -Milliseconds 10 }
Start-Sleep -Milliseconds 250
$f.Dispose()
'@)
        $hostPath = Get-P20TestHost
        $holderArgs = @('-NoProfile', '-NonInteractive', '-File', ('"' + $holderScript + '"'), ('"' + $briefTarget + '"'), ('"' + $held1 + '"'), ('"' + $go + '"'))
        $holderProc = Start-Process -FilePath $hostPath -ArgumentList $holderArgs -PassThru -WindowStyle Hidden
        $briefText = ''
        $briefMs = 0
        $holderOpened = $false
        try {
            $wait = 0
            while (-not (Test-Path -LiteralPath $held1) -and $wait -lt 200) { Start-Sleep -Milliseconds 50; $wait++ }
            $holderOpened = (Test-Path -LiteralPath $held1)
            if ($holderOpened) {
                [System.IO.File]::WriteAllText($go, 'release')
                $clock = [System.Diagnostics.Stopwatch]::StartNew()
                try { Write-ConfigJson -Path $briefTarget -Value ([pscustomobject]@{ v = 3 }); $briefText = [System.IO.File]::ReadAllText($briefTarget) }
                catch { $briefText = 'THREW: ' + $_.Exception.Message }
                $briefMs = $clock.ElapsedMilliseconds
            }
        }
        finally { if ($holderProc) { $null = $holderProc.WaitForExit(5000) } }
        Assert-True 'the second process had the file open before the write began' $holderOpened
        Assert-True 'and the write took at least 150 ms, so a retry happened' ($briefMs -ge 150) "$briefMs ms"
        Assert-True 'a target held with FileShare.Read for about 250 ms by another process: the writer waits and the write lands' ($briefText -match '"v": 3') $briefText
        Assert-True 'and leaves no temp file' (@(Get-ChildItem -LiteralPath $callDir -Filter '*.p20tmp' -Force).Count -eq 0)
    }
    else { Write-Host '  SKIP  a target held open with FileShare.Read -- a Windows sharing mode; runs on Windows PowerShell 5.1 and 7 there' -ForegroundColor DarkYellow }
}
catch { Assert-True 'the write-failure cases ran to the end without a terminating error' $false $_.Exception.Message }
finally {
    if ($lockOff -and $localFile) { try { & $lockOff $localFile } catch { $null = $_ } }
    if ($lockOff -and $hubFile) { try { & $lockOff $hubFile } catch { $null = $_ } }
    if (-not $onWindows -and (Get-Command chmod -ErrorAction SilentlyContinue)) { & chmod '755' $box.Hub }
    if (-not $onWindows -and (Get-Command chmod -ErrorAction SilentlyContinue)) { & chmod '755' $box.Pkg }
    if ($lockOff -and $callDir) { Get-ChildItem -LiteralPath $callDir -File -ErrorAction SilentlyContinue | ForEach-Object { try { & $lockOff $_.FullName } catch { $null = $_ } } }
    Remove-Item $box.Root -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "-- Every help example of the verb binds --" -ForegroundColor Cyan
# Read and parsed, never run: an example writes config.
$setScript = Join-Path $pkgRoot 'Scripts/Set-ToolkitConfig.ps1'
$known = (Get-Command $setScript).Parameters
$shipped = Get-Content -LiteralPath (Join-Path $pkgRoot 'config.default.json') -Raw -Encoding UTF8 | ConvertFrom-Json
# Read from the comment itself: under #Requires, GetHelpContent does not see the block.
$tokens = $null
$null = [System.Management.Automation.Language.Parser]::ParseFile($setScript, [ref]$tokens, [ref]$null)
$helpText = (@($tokens | Where-Object { $_.Kind -eq 'Comment' -and $_.Text -match '(?m)^\.EXAMPLE' }) | ForEach-Object { $_.Text }) -join "`n"
$exampleLines = @([regex]::Matches($helpText, '(?ms)^\.EXAMPLE[ \t]*\r?\n(.*?)(?=^\.[A-Z]|^#>)') |
        ForEach-Object { $_.Groups[1].Value -split "`r?`n" } | Where-Object { $_.Trim() })
$sources = [ordered]@{
    'config.default.json'   = @($shipped.commands.Config.examples)
    'Set-ToolkitConfig.ps1' = $exampleLines
}
foreach ($source in $sources.Keys) {
    Assert-True "$source has help examples to read" ($sources[$source].Count -gt 0)
    foreach ($example in $sources[$source]) {
        $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($example.Replace('{cliPrefix}', ''), [ref]$null, [ref]$parseErrors)
        $commands = @($ast.FindAll({ $args[0] -is [System.Management.Automation.Language.CommandAst] }, $true))
        $named = @($commands | ForEach-Object { $_.CommandElements } |
                Where-Object { $_ -is [System.Management.Automation.Language.CommandParameterAst] } |
                ForEach-Object { $_.ParameterName })
        $repeated = @($named | Group-Object | Where-Object { $_.Count -gt 1 } | ForEach-Object { $_.Name })
        $unknown = @($named | Where-Object { -not $known.ContainsKey($_) })
        Assert-True "${source}: '$($example.Trim())' binds" ($parseErrors.Count -eq 0 -and $commands.Count -eq 1 -and $repeated.Count -eq 0 -and $unknown.Count -eq 0) "parse errors $($parseErrors.Count), commands $($commands.Count), repeated: $($repeated -join ','), unknown: $($unknown -join ',')"
    }
}

Write-Host "-- No row reached a tracker --" -ForegroundColor Cyan
$reached = @(Get-P20TrackerStubCalls $script:trackerStubs)
Assert-True 'no child of this suite called az or gh past its own stubs' ($reached.Count -eq 0) ($reached -join ' | ')
}
catch { Assert-True 'the suite ran to the end without a terminating error' $false $_.Exception.Message }
finally { Remove-P20TrackerStubs $script:trackerStubs }

# -- Summary -------------------------------------------------------------------

if ($script:SavedPromptsRoot) { $env:PROMPTS_ROOT = $script:SavedPromptsRoot }

Write-Host ''
Write-Host '=======================================================' -ForegroundColor Cyan
$total = $script:passed + $script:failed
Write-Host "  Results: $($script:passed)/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
if ($script:skippedAfterHang -gt 0) {
    Write-Host "  $($script:skippedAfterHang) rows skipped after a child hung; the first hang is the failure to read" -ForegroundColor Red
}
if ($script:skippedAfterCrash -gt 0) {
    Write-Host "  $($script:skippedAfterCrash) rows skipped after a child crashed; rerun the suite alone" -ForegroundColor Red
}
if ($script:errors.Count -gt 0) {
    Write-Host ''
    Write-Host '  Failures:' -ForegroundColor Red
    foreach ($e in $script:errors) { Write-Host $e -ForegroundColor Red }
}
Write-Host '=======================================================' -ForegroundColor Cyan
Write-Host ''

if ($script:failed -gt 0) { exit 1 }
exit 0
