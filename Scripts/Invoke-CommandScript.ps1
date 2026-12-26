#
# The refusal contract's guard -- AGENTS.md, "The refusal contract".
#
# NOT a runnable verb: this file is DOT-SOURCED, by utilities.psm1 at import and
# by the suites that exercise a module wrapper in a bare pwsh. Same reasoning as
# Scripts/Resolve-HubConfig.ps1: there must be exactly one implementation of
# "what does a non-zero exit mean", and every caller has to be able to reach it.
#
# It depends on two things the module defines and the suites stub: Write-CliError
# and Write-ToolkitLog.
#
# PowerShell 5.1 clean: no ternary, no null-coalescing, ASCII hyphens only.
#

# The one exit code that means "I have already said why". A script that has
# written its own Write-CliError block exits with this; anything else non-zero
# is a failure that said nothing.
#
# A function, not a variable: the guard and Write-WrapperRefusal run from a
# script the module launched as often as from a prompt, and there a $script:
# name binds to that script's scope and reads $null (AGENTS.md, "Traps worth
# knowing"). A literal inside a function reads the same in every call shape.
function Get-P20StatedRefusalExitCode { 2 }

# What a non-interactive caller is handed for a STATED refusal: the sentence,
# raised as an error record whose id (consts.json bridge.refusalErrorId) says
# "this was a refusal, not a failure". agent/ado/bridge.ps1 reads the id and exits
# with the refusal's own code, so the agent can answer a caller's mistake with a
# 400 and a bug with a 500. A string thrown instead carries no id, and reads as a
# failure -- which is what a throw that is not a refusal is.
function New-P20RefusalRecord {
    param([Parameter(Mandatory)][string]$Sentence)
    if (-not (Test-Path Function:\Get-P20Consts)) { . (Join-Path $PSScriptRoot 'Get-Consts.ps1') }
    $id = [string](Get-P20Consts).bridge.refusalErrorId
    $exception = New-Object System.InvalidOperationException($Sentence)
    return (New-Object System.Management.Automation.ErrorRecord($exception, $id, [System.Management.Automation.ErrorCategory]::InvalidOperation, $null))
}

# -- One guard for every wrapper -----------------------------------------------
# Runs a command's script and reads the exit code it left behind:
#
#   0   success -- one CMD line, nothing printed.
#   2   a stated refusal -- the script has already printed its own Error/Hint
#       block, so NOTHING is printed here. The reason is logged (not "exit code
#       2"), and $LASTEXITCODE is left at 2 so a caller that checks it sees the
#       failure the user was just told about.
#   n   a failure that said nothing -- the generic block, with the hint that
#       points at the log.
#
# Only an `exit` with a non-zero code is a verdict. A script that ran a native
# command, tolerated its failure and simply ended leaves that command's code in
# $LASTEXITCODE while $? stays true; the guard reads $? first, treats that as
# success, resets the code and logs a WARN line naming the script and the code.
# A script that runs another script (or dot-sources one that ran `exit`) and means
# that child's code must end with `exit $LASTEXITCODE` or check it: the outer
# script finished cleanly, so `$?` is true and the code reads as a leftover.
#
# A non-interactive caller cannot read $LASTEXITCODE across a process boundary:
# agent/ado/bridge.ps1 exits on whether the FUNCTION threw, deliberately, so a
# verb that catches its own failure and returns cleanly reports `success` to the
# web UI. For one of those -- TOOLKIT_QUIET_STARTUP, which the agent sets -- the
# stated refusal is re-raised AFTER the guard, unreported, as an error record
# carrying the refusal id, so the bridge exits with the refusal code and the stated
# sentence on stderr, and the browser is told `error` (a failure is a plain throw).
# It is never re-raised in a terminal: there the exit code is readable and a
# raw error record is exactly what this contract exists to remove.
function Invoke-ToolkitScript {
    param(
        [Parameter(Mandatory)][string]$Path,
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Prefix,
        [System.Collections.IDictionary]$Parameters,
        [object[]]$Arguments,
        [string]$Detail = 'ok',
        [switch]$NoSuccessLog
    )
    # A config written since this shell loaded is re-read first. Absent in a bare shell that only dot-sourced this guard.
    if (Get-Command Update-P20StaleConfig -ErrorAction SilentlyContinue) { Update-P20StaleConfig }
    if ($null -eq $Parameters) { $Parameters = @{} }
    if ($null -eq $Arguments) { $Arguments = @() }

    $refusal = ''
    $code = 0
    try {
        # The guard below must read this script's outcome, not a stale one.
        $global:LASTEXITCODE = 0
        $global:P20StatedError = $null

        & $Path @Parameters @Arguments
        # Read at once: nothing may sit between the call and this line.
        $ranClean = $?

        $code = $LASTEXITCODE
        if ($ranClean -and $code) {
            # The script ended without an `exit`, so what it left in $LASTEXITCODE is the
            # last native command it ran and tolerated, not its own verdict: only an `exit`
            # with a non-zero code makes $? false. The run succeeded.
            Write-ToolkitLog -Type WARN -Source $Name -Detail "$([System.IO.Path]::GetFileName($Path)) ended with a leftover exit code $code from a native command; treated as success."
            $code = 0
            $global:LASTEXITCODE = 0
        }
        if ($code -eq (Get-P20StatedRefusalExitCode)) {
            $refusal = [string]$global:P20StatedError
            if (-not $refusal) { $refusal = "$Name refused the request." }
            Write-ToolkitLog -Type ERR -Source $Name -Detail $refusal
        }
        elseif ($code) {
            throw "exit code $code"
        }
        elseif (-not $NoSuccessLog) {
            Write-ToolkitLog -Type CMD -Source $Name -Detail $Detail
        }
    }
    catch {
        $failure = $_.Exception.Message
        Write-ToolkitLog -Type ERR -Source $Name -Detail $failure
        Write-CliError -Message $failure -Hint "Run '$($Prefix)Log -Errors' for details, or '$Name -Help' for usage."
        # A failure is never exit 0. A silent non-zero exit keeps its own code; a
        # script that THREW (a terminating error under ErrorActionPreference Stop)
        # left no code at all -- the reset above made it 0 -- so NewSpace printed
        # "Error: An object at the specified path ... does not exist." and reported
        # success. The guard has just stated it, so it is exit 2, and a
        # non-interactive caller is told the same way a stated refusal tells it.
        if ($code) { $global:LASTEXITCODE = $code }
        else { $global:LASTEXITCODE = (Get-P20StatedRefusalExitCode) }
        # A throw that said nothing of its own is a failure: no refusal id.
        if ($env:TOOLKIT_QUIET_STARTUP) { throw $failure }
        return
    }

    if ($refusal) {
        $global:LASTEXITCODE = (Get-P20StatedRefusalExitCode)
        if ($env:TOOLKIT_QUIET_STARTUP) { throw (New-P20RefusalRecord -Sentence $refusal) }
    }
}

# A refusal the WRAPPER itself states, before any script runs -- same contract,
# same two consequences: one block, and a caller that can see it failed.
function Write-WrapperRefusal {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Message,
        [string]$Hint
    )
    # Write-CliError prints every line and states the first as the reason; the log
    # and a non-interactive caller get that one, with the guard's own fallback.
    Write-CliError -Message $Message -Hint $Hint
    $sentence = [string]$global:P20StatedError
    if (-not $sentence) { $sentence = "$Name refused the request." }
    Write-ToolkitLog -Type ERR -Source $Name -Detail $sentence
    $global:LASTEXITCODE = (Get-P20StatedRefusalExitCode)
    if ($env:TOOLKIT_QUIET_STARTUP) { throw (New-P20RefusalRecord -Sentence $sentence) }
}

# -- A number a person types ----------------------------------------------------
# A wrapper's numeric parameter is declared [string]: a typed [int] or [long] that
# is handed 'abc' fails at parameter binding, which a function cannot catch, so the
# shell gets one raw "Cannot process argument transformation" line, nothing is
# logged and $LASTEXITCODE stays 0. The wrapper declares the string, and this
# checks it as its first statement, so the refusal is the contract's: one block,
# logged, exit 2, re-raised for a non-interactive caller.
#
# It converts with PowerShell's own conversion (-as), the one binding used, so a
# value that bound before still binds: ' 5 ', '0x10', '+5' and '3.5' (which rounds)
# all convert exactly as they did. The converted number is written back into the
# hashtable the wrapper forwards, so the script receives the typed value it always did.
# Nothing here refuses a bound the script does not already refuse: the bound in
# the table only words the hint, and the script's own refusal stays its own. The one
# row with Min and Max (a port) is refused here too, in the sentence its script states.
#
# Returns $true when every number converted (or none was given), $false after it
# has stated a refusal. The table is inside the function: a global function in the
# module cannot read a $script: name from a module-launched script (AGENTS.md).
#
#   $inv = Resolve-InvokedCommand $MyInvocation.InvocationName 'CloseItem'
#   if (-not (Resolve-P20NumberArguments $PSBoundParameters 'CloseItem' $inv.Name)) { return }
#
# -Name is the prefixed name the wrapper already resolved, so the log and a
# non-interactive caller read the verb as every other wrapper refusal names it.
function Resolve-P20NumberArguments {
    param(
        [Parameter(Mandatory)][System.Collections.IDictionary]$Bound,
        [Parameter(Mandatory)][string]$Verb,
        [string]$Name
    )
    $item = 'an item number'
    $pr = 'a pull request number'
    $table = @{
        'CloseItem'     = @(
            @{ Param = 'Id'; Label = '<Id>'; Positional = $true; Type = [long]; Noun = $item; Bound = ''; Example = '12345' })
        'EditItem'      = @(
            @{ Param = 'Id'; Label = '<id>'; Positional = $true; Type = [long]; Noun = $item; Bound = ' of 1 or more'; Example = '67' })
        'AddPRReview'   = @(
            @{ Param = 'PullRequestId'; Label = '<PrId>'; Positional = $true; Type = [int]; Noun = $pr; Bound = ''; Example = '34' })
        'GetPRComments' = @(
            @{ Param = 'PullRequestId'; Label = '<PrId>'; Positional = $true; Type = [int]; Noun = $pr; Bound = ''; Example = '6789' })
        'ReplyPR'       = @(
            @{ Param = 'PullRequestId'; Label = '<PrId>'; Positional = $true; Type = [int]; Noun = $pr; Bound = ''; Example = '6789' },
            @{ Param = 'ThreadId'; Label = '<ThreadId>'; Positional = $true; Type = [long]; Noun = 'a thread id'; Bound = ''; Example = '12' },
            @{ Param = 'Comment'; Label = '-Comment'; Positional = $false; Type = [int]; Noun = 'a comment number'; Bound = ' of 1 or more'; Example = '2' })
        'LogPeerReview' = @(
            @{ Param = 'PullRequestId'; Label = '<PullRequestId>'; Positional = $true; Type = [int]; Noun = $pr; Bound = ''; Example = '6789' })
        'Land'          = @(
            @{ Param = 'Pr'; Label = '-Pr'; Positional = $false; Type = [int]; Noun = $pr; Bound = ''; Example = '123' })
        'Log'           = @(
            @{ Param = 'Days'; Label = '-Days'; Positional = $false; Type = [int]; Noun = 'a number of days'; Bound = ''; Example = '7' },
            @{ Param = 'Count'; Label = '-Count'; Positional = $false; Type = [int]; Noun = 'a number of lines'; Bound = ''; Example = '20' })
        'Agent'         = @(
            @{ Param = 'Port'; Label = '-Port'; Positional = $false; Type = [int]; Noun = 'a port'; Bound = ''; Example = '4100'; Min = 1; Max = 65535 })
        'NewItem'       = @(
            @{ Param = 'Parent'; Label = '-Parent'; Positional = $false; Type = [long]; Noun = $item; Bound = ''; Example = '123' },
            @{ Param = 'Priority'; Label = '-Priority'; Positional = $false; Type = [int]; Noun = 'a priority'; Bound = ''; Example = '2' },
            @{ Param = 'Points'; Label = '-Points'; Positional = $false; Type = [int]; Noun = 'a number of points'; Bound = ' of 0 or more'; Example = '3' })
    }
    $name = if ($Name) { $Name } else { $Verb }
    foreach ($row in @($table[$Verb])) {
        if (@($Bound.Keys) -notcontains $row.Param) { continue }
        $given = [string]$Bound[$row.Param]
        # A ranged row (a port) read an empty or blank string as "not given", which the script
        # answers with the configured value. Dropping the key forwards exactly that.
        if ($row.ContainsKey('Max') -and [string]::IsNullOrWhiteSpace($given)) {
            $Bound.Remove($row.Param)
            continue
        }
        $number = $given -as $row.Type
        if ($null -eq $number) {
            $example = if ($row.Positional) { $row.Example } else { "$($row.Label) $($row.Example)" }
            Write-WrapperRefusal -Name $name -Message "'$given' is not $($row.Noun)." `
                -Hint "$($row.Label) takes a whole number$($row.Bound) -- for example $example."
            return $false
        }
        # A row that carries Min and Max is refused outside them, before the script runs; the
        # sentence is the same one the script states when it is run directly.
        if ($row.ContainsKey('Max') -and ($number -lt $row.Min -or $number -gt $row.Max)) {
            Write-WrapperRefusal -Name $name -Message "'$given' is not $($row.Noun)." `
                -Hint "$($row.Label) takes a whole number from $($row.Min) to $($row.Max) -- for example $($row.Label) $($row.Example)."
            return $false
        }
        $Bound[$row.Param] = $number
    }
    return $true
}
