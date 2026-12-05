<#
.SYNOPSIS
    MyWork and MyPRs on Azure DevOps -- a failed az read is said as one, never
    read as an empty list -- typed as the verbs in a fresh shell.
.DESCRIPTION
    The shared table Tests/fixtures/ado-read/table.json, which
    Tests/test_ado_read.py drives the agent's /work-items and /prs over too.
    Each row is typed as the verb in a fresh child shell that imports this
    package alone, with the tier forced to 1 and `az` stubbed as a function
    that answers as the row says (or, for `az not installed`, with no `az` on
    the PATH at all), so no tracker is ever asked.

    Holds, per row: an answer with nothing in it (`[]`) is `No assigned work
    items found.` and `No active PRs found.`; a read that did not happen -- exit
    0 with no output, output that is not JSON, a non-zero exit with stderr, no
    az -- is MyWork's `Azure DevOps did not answer the work item query` warning
    (what az said in it, where it said anything) and MyPRs' named project plus
    its stated refusal (exit 2), and never the empty sentence. The timeout row
    is the agent's alone, and the row says why: the CLI's read has no clock.
#>
$ErrorActionPreference = 'Stop'
$pkgRoot = Split-Path $PSScriptRoot -Parent
$script:passed = 0
$script:failed = 0

function Assert-True($label, $cond, $detail = '') {
    if ($cond) { $script:passed++; Write-Host "  PASS  $label" -ForegroundColor Green }
    else { $script:failed++; Write-Host "  FAIL  $label$(if ($detail) { " -- $($detail.ToString().Trim())" })" -ForegroundColor Red }
}

# Children start in the host this suite runs in (Tests/Get-TestHost.ps1).
. (Join-Path $PSScriptRoot 'Get-TestHost.ps1')
. (Join-Path (Join-Path $pkgRoot 'Scripts') 'Resolve-CliPrefix.ps1')
$prefix = Resolve-P20ConfigPrefix -PackageRoot $pkgRoot
$consts = [System.IO.File]::ReadAllText((Join-Path $pkgRoot 'consts.json')) | ConvertFrom-Json
$table = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot 'fixtures/ado-read/table.json')) | ConvertFrom-Json
$org = 'https://dev.azure.com/YOUR-ADO-ORG'

$root = Join-Path ([System.IO.Path]::GetTempPath()) ("p20-mywork-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$hubDir = Join-Path $root 'hub'
$logDir = Join-Path $root 'log'
$noTools = Join-Path $root 'no-tools'
$utf8 = New-Object System.Text.UTF8Encoding($false)

# One row's az, as a function the child defines before typing the verb. An
# answer's stderr is an error record, the way a native stderr line reaches
# Invoke-P20TrackerRead; its code is left in LASTEXITCODE, as a program's is.
function Get-AzStub($row) {
    if ($row.raises -eq 'missing') {
        # No function and nothing on the PATH: Find-P20NativeTool finds no az.
        return "`$env:PATH = '$($noTools -replace "'", "''")'"
    }
    $lines = @('function global:az {')
    if ($row.stderr) { $lines += "    Write-Error '$($row.stderr -replace "'", "''")'" }
    if ($row.stdout) { $lines += "    '$($row.stdout -replace "'", "''")'" }
    $lines += "    `$global:LASTEXITCODE = $([int]$row.exit)"
    $lines += '}'
    return ($lines -join "`n")
}

function Invoke-Verb([string]$Verb, $row) {
    $pkgQ = $pkgRoot -replace "'", "''"
    $body = @"
`$env:PSModulePath = '$pkgQ'
`$env:PROMPTS_ROOT = '$($hubDir -replace "'", "''")'
`$env:$($consts.env.activeSpace) = 'azure-demo'
`$env:P20_USAGE_LOG_DIR = '$($logDir -replace "'", "''")'
Import-Module '$pkgQ/utilities.psm1' -DisableNameChecking -Force *> `$null
`$global:P20Env = @{ Tier = 1; OrgStatus = 'active'; ActiveSpace = 'azure-demo'; GitInstalled = `$true; RepoFound = `$true; AzCliInstalled = `$true; AzAuthenticated = `$true; AdoReachable = `$true }
`$global:P20Config.Org = '$org'
`$global:P20Config.Email = 'someone@example.com'
$(Get-AzStub $row)
$prefix$Verb
"EXIT=`$LASTEXITCODE"
exit `$LASTEXITCODE
"@
    $runner = Join-Path $root ("run-" + [guid]::NewGuid().ToString('N').Substring(0, 8) + ".ps1")
    [System.IO.File]::WriteAllText($runner, $body, $utf8)
    $out = (Invoke-P20TestHost -File $runner -NonInteractive | ForEach-Object { "$_" }) -join "`n"
    return [pscustomobject]@{ Out = $out; Code = $LASTEXITCODE }
}

Write-Host ""
Write-Host "  MyWork and MyPRs: a failed az read is said, never read as empty" -ForegroundColor Cyan
Write-Host ""

try {
    New-Item -ItemType Directory -Path $hubDir, $logDir, $noTools -Force | Out-Null

    $cases = @($table.rows | ForEach-Object { $_.case })
    foreach ($must in @('exit 0 with []', 'exit 0 with no output', 'a non-zero exit with stderr', 'a timeout', 'az not installed')) {
        Assert-True "the shared table holds '$must'" ($cases -contains $must) ($cases -join ' | ')
    }

    foreach ($row in $table.rows) {
        if ($row.PSObject.Properties['cli'] -and $row.cli) {
            Assert-True "'$($row.case)' is the agent's alone, and the row says why" ($row.read -eq 'failed' -and $row.cli -match 'no clock') $row.cli
            continue
        }

        $work = Invoke-Verb 'MyWork' $row
        $prs = Invoke-Verb 'MyPRs' $row
        if ($row.read -eq 'empty') {
            Assert-True "MyWork, $($row.case): no assigned work items, said plainly" `
                ($work.Out -match 'No assigned work items found\.' -and $work.Out -notmatch 'did not answer' -and $work.Code -eq 0) $work.Out
            Assert-True "MyPRs, $($row.case): no active PRs, exit 0" `
                ($prs.Out -match 'No active PRs found\.' -and $prs.Out -notmatch 'did not answer' -and $prs.Code -eq 0) $prs.Out
            continue
        }

        $line = "Azure DevOps did not answer the work item query in $([regex]::Escape($org))"
        Assert-True "MyWork, $($row.case): the 'did not answer' line, never 'no work items'" `
            ($work.Out -match $line -and $work.Out -match "${prefix}Env shows the tier" -and $work.Out -notmatch 'No assigned work items found') $work.Out
        Assert-True "MyWork, $($row.case): a warning, with no Error block on top" ($work.Out -notmatch '(?m)^Error:') $work.Out
        if ($row.stderr) {
            Assert-True "MyWork, $($row.case): what az said is in the line" ($work.Out -match 'TF400813') $work.Out
        }
        if ($row.raises -eq 'missing') {
            Assert-True "MyWork, $($row.case): the line says az is not there" ($work.Out -match 'az is not installed, or not on the PATH') $work.Out
        }

        Assert-True "MyPRs, $($row.case): the project is named as not answering, never 'No active PRs'" `
            ($prs.Out -match "did not answer in $([regex]::Escape($org))" -and $prs.Out -notmatch 'No active PRs found') $prs.Out
        Assert-True "MyPRs, $($row.case): every project failed, so a stated refusal, exit 2" `
            ($prs.Out -match 'Error: No configured project answered' -and $prs.Code -eq 2) "exit $($prs.Code)`n$($prs.Out)"
    }
}
catch {
    Assert-True 'the cases ran to the end without a terminating error' $false $_.Exception.Message
}
finally {
    if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue }
}

$total = $script:passed + $script:failed
Write-Host ""
Write-Host "  Results: $script:passed/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
Write-Host ""
if ($script:failed -gt 0) { exit 1 }
exit 0
