# Whether `StartWork <id> -Launch` has a session to start: `claude` found on the
# PATH as an application (D-AR13). The one rule behind the inventory's StartWork
# launch row (Scripts/Get-OptionalSurfaces.ps1) and the standup's delegate
# suggestion (Scripts/Get-Standup.ps1); the agent's start_work_launch
# (agent/core/config.py) is the same rule, and /env carries it.
#
# PowerShell 5.1 clean: no ternary, no null-coalescing, ASCII hyphens only.

# The lookup is Find-P20NativeTool's (Invoke-TrackerRead.ps1), so a machine with
# no claude does not search every module path to say so. -ApplicationOnly: a
# claude alias or wrapper function in a profile does not hide the binary.
if (-not (Test-Path Function:\Find-P20NativeTool)) {
    . (Join-Path $PSScriptRoot 'Invoke-TrackerRead.ps1')
}

function Test-P20StartWorkLaunch {
    return [bool](Find-P20NativeTool claude -ApplicationOnly)
}
