#
# Which port the agent is on -- ONE resolver, dot-sourced by both launchers.
#
#     . (Join-Path $PSScriptRoot 'Get-AgentPort.ps1')
#     $port = Get-P20AgentPort -RepoRoot $repoRoot
#     Set-Item -Path "env:$(Get-P20AgentPortEnvName)" -Value $port
#
# The port is DATA: web.agentPort in config.default.json, patched by
# config.local.json, last read wins (Start-Agent.ps1 owns the -Port override for
# a single run). Start-Agent.ps1 used to resolve it alone, and the two
# proxies that point at the agent -- Vite's dev proxy and nginx's -- carried 4100
# in source, so `tkAgent -Port <n>` produced a web UI that could not reach its
# agent.
#
# Now Start-Web.ps1 asks this for the port and exports it under the name the
# contract file gives it (consts.json, env.agentPort): web/vite.config.ts reads
# that variable for the dev proxy, and docker-compose.yml passes it into the
# nginx image, whose entrypoint substitutes it into the template. Neither proxy
# can read config; both can read an environment variable, and this is the one
# place that decides its name and its value.
#
# Not a runnable verb. PowerShell 5.1 floor.
#

if (-not (Get-Command Get-P20Consts -ErrorAction SilentlyContinue)) {
    . (Join-Path $PSScriptRoot 'Get-Consts.ps1')
}

function Test-P20PortNumber {
    # A TCP port a listener can take: a whole number from 1 to 65535. The one
    # range, read by Config -Set (Get-ConfigSchema.ps1) and by Get-P20AgentPort.
    param($Value)
    return ($Value -is [int] -and $Value -ge 1 -and $Value -le 65535)
}

function Write-P20AgentPortRefusal {
    # Prints the stated refusal for a port the configuration holds that is not
    # one, and answers $true. Any other error (including "not set") answers
    # $false and prints nothing, so the caller's own path is unchanged.
    param([Parameter(Mandatory = $true)]$ErrorRecord, [string]$Prefix = 'tk')
    $ex = $ErrorRecord.Exception
    if (-not ($ex -and $ex.Data -and $ex.Data['P20AgentPortRefusal'])) { return $false }
    Write-CliError -Message $ex.Message `
        -Hint "Set a whole number from 1 to 65535 -- for example ${Prefix}Config -Set web.agentPort=4100."
    return $true
}

function Read-P20ConfiguredAgentPort {
    # The port a NON-refusing reader names -- help lines, the module's own help, the
    # import: web.agentPort from config.default.json, then config.local.json, where
    # a value that is not a port (0 included) leaves the earlier file's, or 4100.
    # Never throws and never prints for a bad value; the launchers refuse it.
    param([Parameter(Mandatory = $true)][string]$RepoRoot)
    $agentPort = 4100
    foreach ($name in @('config.default.json', 'config.local.json')) {
        $path = Join-Path $RepoRoot $name
        if (-not (Test-Path -LiteralPath $path)) { continue }
        try {
            $cfg = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($cfg.web -and $cfg.web.PSObject.Properties['agentPort']) {
                $n = 0
                if ([int]::TryParse(([string]$cfg.web.agentPort).Trim(), [ref]$n) -and (Test-P20PortNumber $n)) { $agentPort = $n }
            }
        }
        catch {
            if ($name -eq 'config.local.json') {
                if (-not (Test-Path Function:\Write-P20ConfigParseWarning)) { . (Join-Path $PSScriptRoot 'Write-ConfigParseWarning.ps1') }
                $null = Write-P20ConfigParseWarning -Path $path -Message $_.Exception.Message
            }
        }
    }
    return $agentPort
}

function Get-P20AgentPort {
    [CmdletBinding()]
    param(
        # The package root: where config.default.json and config.local.json are.
        [string]$RepoRoot = (Split-Path $PSScriptRoot -Parent)
    )
    $resolved = 0
    $seen = $false
    foreach ($name in @('config.default.json', 'config.local.json')) {
        $path = Join-Path $RepoRoot $name
        if (-not (Test-Path -LiteralPath $path)) { continue }
        try {
            $cfg = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json
            $raw = $null
            if ($cfg.web -and $cfg.web.PSObject.Properties['agentPort']) { $raw = $cfg.web.agentPort }
            # A value that is there is read as it is, however wrong: -5 or "abc" is
            # SET, and refused as a port below rather than misread as absent.
            # A 0 has always meant unset here (the default's value stands), so reading it
            # keeps doing that; Config -Set refuses to write one.
            if ($null -ne $raw -and [string]$raw -ne '') {
                $n = 0
                if (-not [int]::TryParse(([string]$raw).Trim(), [ref]$n)) { $seen = $true; $resolved = [int]::MinValue; $shown = [string]$raw }
                elseif ($n -ne 0) { $seen = $true; $resolved = $n; $shown = [string]$raw }
            }
        }
        catch {
            if ($name -eq 'config.local.json') {
                if (-not (Get-Command Write-P20ConfigParseWarning -ErrorAction SilentlyContinue)) { . (Join-Path $PSScriptRoot 'Write-ConfigParseWarning.ps1') }
                $null = Write-P20ConfigParseWarning -Path $path -Message $_.Exception.Message
            }
            else { Write-Warning "Could not read $name for web.agentPort -- ignoring it" }
        }
    }
    if ($seen -and -not (Test-P20PortNumber $resolved)) {
        # A configuration that already holds such a value still loads; it is
        # the launchers that refuse, naming the key, what they read and the range.
        $ex = New-Object System.Exception "web.agentPort is $shown, which is not a port."
        $ex.Data['P20AgentPortRefusal'] = $true
        throw $ex
    }
    if ($resolved -le 0) {
        # No number typed here as a fallback: the shipped default is
        # config.default.json's, and a package without that file has no agent.
        throw "web.agentPort is not set in config.default.json or config.local.json under $RepoRoot."
    }
    return $resolved
}

function Get-P20AgentPortEnvName {
    # The variable's NAME comes from the contract file, because two halves that
    # cannot read config have to agree on it to the character.
    return [string](Get-P20Consts).env.agentPort
}
