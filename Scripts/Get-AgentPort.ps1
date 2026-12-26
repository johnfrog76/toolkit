#
# Which port the agent is on -- ONE rule, dot-sourced by both launchers, the
# script-rendered help (Show-ConfigHelp.ps1) and the module at import.
#
#     . (Join-Path $PSScriptRoot 'Get-AgentPort.ps1')
#     $port = Get-P20AgentPort -RepoRoot $repoRoot
#     Set-Item -Path "env:$(Get-P20AgentPortEnvName)" -Value $port
#
# ConvertTo-P20AgentPortValue reads one value (unset, port or bad). Get-P20AgentPort
# is the launchers' reader and refuses a bad one; Read-P20ConfiguredAgentPort is the
# help's and the import's, and never refuses -- both call the one value rule.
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
    # range, read by Config -Set (Get-ConfigSchema.ps1) and, through
    # ConvertTo-P20AgentPortValue, by Get-P20AgentPort and Read-P20ConfiguredAgentPort.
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

function ConvertTo-P20AgentPortValue {
    # The ONE reading of a web.agentPort value found in a file, whatever its JSON
    # type. Answers @{ Kind = 'unset' | 'port' | 'bad'; Port; Shown }.
    # Absent, null, empty and 0 (read as unset since before the range existed;
    # Config -Set refuses to write one) are 'unset'; a whole number from 1 to 65535,
    # as a number or as text, is 'port'; anything else is 'bad', with the text a
    # refusal names in Shown.
    param($Raw)
    if ($null -eq $Raw -or [string]$Raw -eq '') { return @{ Kind = 'unset'; Port = 0; Shown = '' } }
    $n = 0
    if (-not [int]::TryParse(([string]$Raw).Trim(), [ref]$n)) { return @{ Kind = 'bad'; Port = 0; Shown = [string]$Raw } }
    if ($n -eq 0) { return @{ Kind = 'unset'; Port = 0; Shown = '' } }
    if (-not (Test-P20PortNumber $n)) { return @{ Kind = 'bad'; Port = 0; Shown = [string]$Raw } }
    return @{ Kind = 'port'; Port = $n; Shown = [string]$Raw }
}

function Read-P20ConfiguredAgentPortState {
    # What a NON-refusing reader knows about web.agentPort -- the module's own help, the
    # script-rendered help and the import: @{ Port; Bad; Shown }. Port is the one the files
    # name (config.default.json, then config.local.json), where a value that is not a port
    # (0 included) leaves the earlier file's, or 4100. Bad is $true when the LAST value set
    # is not a port -- the one the launchers refuse -- and Shown is that value as read -- the parsed value's text, the one the launcher's refusal names.
    # Never throws and never prints for a bad value.
    # -Parsed takes the two files already parsed, default first (a $null entry is a file
    # that is not there), so the import does not read them twice.
    param([Parameter(Mandatory = $true)][string]$RepoRoot, [object[]]$Parsed)
    $agentPort = 4100
    $bad = $false
    $shown = ''
    $names = @('config.default.json', 'config.local.json')
    for ($i = 0; $i -lt 2; $i++) {
        $name = $names[$i]
        $cfg = $null
        if ($PSBoundParameters.ContainsKey('Parsed')) { $cfg = $Parsed[$i] }
        else {
            $path = Join-Path $RepoRoot $name
            if (-not (Test-Path -LiteralPath $path)) { continue }
            try { $cfg = Get-Content -LiteralPath $path -Raw -Encoding UTF8 | ConvertFrom-Json }
            catch {
                if ($name -eq 'config.local.json') {
                    if (-not (Test-Path Function:\Write-P20ConfigParseWarning)) { . (Join-Path $PSScriptRoot 'Write-ConfigParseWarning.ps1') }
                    $null = Write-P20ConfigParseWarning -Path $path -Message $_.Exception.Message
                }
                continue
            }
        }
        if ($cfg -and $cfg.web -and $cfg.web.PSObject.Properties['agentPort']) {
            $v = ConvertTo-P20AgentPortValue $cfg.web.agentPort
            if ($v.Kind -eq 'port') { $agentPort = $v.Port; $bad = $false; $shown = '' }
            elseif ($v.Kind -eq 'bad') { $bad = $true; $shown = $v.Shown }
        }
    }
    return @{ Port = $agentPort; Bad = $bad; Shown = $shown }
}

function Read-P20ConfiguredAgentPort {
    # Just the port of Read-P20ConfiguredAgentPortState, for a caller that only needs a number.
    param([Parameter(Mandatory = $true)][string]$RepoRoot, [object[]]$Parsed)
    if ($PSBoundParameters.ContainsKey('Parsed')) { return (Read-P20ConfiguredAgentPortState -RepoRoot $RepoRoot -Parsed $Parsed).Port }
    return (Read-P20ConfiguredAgentPortState -RepoRoot $RepoRoot).Port
}

function Get-P20AgentPortHelpWords {
    # The words a help entry's port tokens expand to, from the one state both renderers read:
    #   {agentPortStatus}   the (none) switch's tail   {agentPortUrls}  the Agent URLs label
    #   {agentPortUrlNote}  what follows a URL on the agent's port
    # A port, or no value, keeps the wording a help line always had; a value that is not a
    # port says so instead of calling the default configured.
    param([Parameter(Mandatory = $true)]$State, [string]$Prefix = 'tk')
    if ($State.Bad) {
        return @{
            Status  = "-- '$($State.Shown)' is not a port, so ${Prefix}Agent will not start until one is set"
            Urls    = 'URLs (default port):'
            UrlNote = " (default port; '$($State.Shown)' is not a port)"
        }
    }
    return @{ Status = "($($State.Port) as configured)"; Urls = 'URLs:'; UrlNote = '' }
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
            $v = ConvertTo-P20AgentPortValue $raw
            if ($v.Kind -eq 'bad') { $seen = $true; $resolved = [int]::MinValue; $shown = $v.Shown }
            elseif ($v.Kind -eq 'port') { $seen = $true; $resolved = $v.Port; $shown = $v.Shown }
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
