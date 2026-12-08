#
# The two helpers every script calls -- Get-CliPrefix and Write-CliError --
# for a script run STANDALONE. NOT a runnable verb: DOT-SOURCED, at the top of
# a script, the way Write-CardText.ps1 and Invoke-TrackerRead.ps1 are:
#
#     . (Join-Path $PSScriptRoot 'Initialize-CliFallbacks.ps1')
#
# Both normally come from the module (utilities.psm1). A script is also run
# directly -- by a test, by a user running the .ps1, by anything that wants
# -Help without importing first -- so a missing helper must not be fatal. Each
# fallback is guarded, so the module's own definition wins whenever it is
# loaded, and dot-sourcing this file then defines nothing.
#
# Write-CliError is the module's shape exactly: the Error: line, the Hint: line,
# and $global:P20StatedError, which is the stated reason a caller reads after
# the refusal (AGENTS.md, "The refusal contract"). This file is the ONE copy:
# a script that carried its own drifted, and a refusal from it lost its reason.
# Tests/Test-Portability.ps1 refuses an inline copy anywhere else in Scripts/.
#
# Dot-source it at the script's top level, before the first call -- some
# scripts refuse from their own parameter checks. PowerShell 5.1 clean; reads
# no module state.

if (-not (Test-Path Function:\Get-CliPrefix)) {
    function Get-CliPrefix {
        if ($global:P20Config -and $global:P20Config.CommandPrefix) { return $global:P20Config.CommandPrefix }
        return ''
    }
}

if (-not (Test-Path Function:\Write-CliError)) {
    function Write-CliError {
        param(
            [Parameter(Mandatory)][string]$Message,
            [string]$Hint
        )
        # A message may run to several lines, as a hint may: the first is the
        # sentence -- the stated reason the log and a caller read -- and each further
        # line, the cause, is indented under it.
        $messageLines = $Message -split "\r?\n"
        $global:P20StatedError = $messageLines[0]
        Write-Host "Error: $($messageLines[0])" -ForegroundColor Red
        foreach ($more in @($messageLines | Select-Object -Skip 1)) {
            Write-Host "       $more" -ForegroundColor Red
        }
        if ($Hint) {
            # The hint takes the same rule: the first line follows the label, each
            # further one is indented under it, so the block reads as one hint.
            $hintLines = $Hint -split "\r?\n"
            Write-Host "Hint:  $($hintLines[0])" -ForegroundColor Yellow
            foreach ($more in @($hintLines | Select-Object -Skip 1)) {
                Write-Host "       $more" -ForegroundColor Yellow
            }
        }
    }
}
