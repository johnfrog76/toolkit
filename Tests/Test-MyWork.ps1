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
    0 with no output, output that is not JSON, JSON that is not a list, a
    non-zero exit with stderr, no az -- is MyWork's `Azure DevOps did not answer the work item query` warning
    (what az said in it, where it said anything), exit 0 whatever az exited
    with, and MyPRs' named project plus
    its stated refusal (exit 2), and never the empty sentence. A list with a
    row that has no id lists the rest and leaves a WARN line in the log for
    the one it skipped. No row ends in a PowerShell exception. The timeout row
    is the agent's alone, and the row says why: the CLI's read has no clock.

    And MyWork on a GitHub Space, with gh exiting non-zero or missing from the
    PATH, is its `GitHub did not answer` warning and exit 0, the same rule.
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

function Invoke-Verb([string]$Verb, $row, [string]$Stub = '', [string]$Setup = '') {
    if (-not $Stub) { $Stub = Get-AzStub $row }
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
$Setup
$Stub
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
    foreach ($must in @('exit 0 with []', 'exit 0 with no output', 'exit 0 with a JSON object', 'a list whose rows lack an id', 'a non-zero exit with stderr', 'a timeout', 'az not installed')) {
        Assert-True "the shared table holds '$must'" ($cases -contains $must) ($cases -join ' | ')
    }

    foreach ($row in $table.rows) {
        if ($row.PSObject.Properties['cli'] -and $row.cli) {
            Assert-True "'$($row.case)' is the agent's alone, and the row says why" ($row.read -eq 'failed' -and $row.cli -match 'no clock') $row.cli
            continue
        }

        Get-ChildItem -LiteralPath $logDir -Filter 'usage.*.log' -ErrorAction SilentlyContinue | Remove-Item -Force
        $work = Invoke-Verb 'MyWork' $row
        $prs = Invoke-Verb 'MyPRs' $row
        Assert-True "MyWork, $($row.case): no PowerShell exception" ($work.Out -notmatch '(?i)exception|cannot be null') $work.Out
        Assert-True "MyPRs, $($row.case): no PowerShell exception" ($prs.Out -notmatch '(?i)exception|cannot be null') $prs.Out
        if ($row.read -eq 'rows') {
            $logText = (Get-ChildItem -LiteralPath $logDir -Filter 'usage.*.log' -ErrorAction SilentlyContinue |
                ForEach-Object { [System.IO.File]::ReadAllText($_.FullName) }) -join "`n"
            Assert-True "MyWork, $($row.case): the row with an id is listed, the one without is not, exit 0" `
                ($work.Out -match 'My Assigned Work Items' -and $work.Out -match 'Has an id' -and $work.Out -notmatch 'Has no id' -and $work.Out -notmatch 'did not answer' -and $work.Code -eq 0) "exit $($work.Code)`n$($work.Out)"
            Assert-True "MyPRs, $($row.case): the row with an id is listed, the one without is not, exit 0" `
                ($prs.Out -match 'My Active Pull Requests' -and $prs.Out -match 'Has an id' -and $prs.Out -notmatch 'Has no id' -and $prs.Out -notmatch 'did not answer' -and $prs.Code -eq 0) "exit $($prs.Code)`n$($prs.Out)"
            Assert-True "MyWork, $($row.case): the skipped row has a WARN line in the log" `
                ($logText -match "(?m)\tWARN\t[^\t]*\t${prefix}MyWork\t.*no id") $logText
            Assert-True "MyPRs, $($row.case): the skipped row has a WARN line in the log" `
                ($logText -match "(?m)\tWARN\t[^\t]*\t${prefix}MyPRs\t.*no pullRequestId") $logText
            continue
        }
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
        # A failed read is reported, not refused: whatever az exited with, the
        # verb ends at 0, so a caller reading the code sees what it said.
        Assert-True "MyWork, $($row.case): reported, not refused, so exit 0" ($work.Code -eq 0) "exit $($work.Code)`n$($work.Out)"
        if ($row.stderr) {
            Assert-True "MyWork, $($row.case): what az said is in the line" ($work.Out -match 'TF400813') $work.Out
        }
        if ($row.stdout -and $row.stdout.Trim().StartsWith('{')) {
            # JSON that is not a list has no line worth quoting: said as no output is.
            Assert-True "MyWork, $($row.case): no brace of az's answer in the line, said as no output is" `
                ($work.Out -match "work item query in $([regex]::Escape($org))\. ${prefix}Env shows the tier" -and $work.Out -notmatch "did not answer[^\n]*\{") $work.Out
        }
        elseif ($row.stdout) {
            Assert-True "MyWork, $($row.case): az's own line is kept in the terminal" ($work.Out -match [regex]::Escape($row.stdout)) $work.Out
        }
        if ($row.raises -eq 'missing') {
            Assert-True "MyWork, $($row.case): the line says az is not there" ($work.Out -match 'az is not installed, or not on the PATH') $work.Out
        }

        Assert-True "MyPRs, $($row.case): the project is named as not answering, never 'No active PRs'" `
            ($prs.Out -match "did not answer in $([regex]::Escape($org))" -and $prs.Out -notmatch 'No active PRs found') $prs.Out
        Assert-True "MyPRs, $($row.case): every project failed, so a stated refusal, exit 2" `
            ($prs.Out -match 'Error: No configured project answered' -and $prs.Code -eq 2) "exit $($prs.Code)`n$($prs.Out)"
    }

    # -- MyPRs, one read failing beside another ------------------------------
    # The agent's rule: a failure with no rows is a failed read; rows beside a
    # failure still print, under the project's warning line. The stub answers
    # by project and by role: a project named Two answers nothing at exit 0,
    # and so does the reviewer query when the row says so.
    $prRow = '[{"pullRequestId":7,"title":"Fix the thing","sourceRefName":"refs/heads/fix","targetRefName":"refs/heads/main","creationDate":"2026-09-22T00:00:00Z"}]'
    $twoProjects = "`$global:P20Config.Projects = @([pscustomobject]@{ name = 'One'; repo = 'R1' }, [pscustomobject]@{ name = 'Two'; repo = 'R2' })"
    $oneProject = "`$global:P20Config.Projects = @([pscustomobject]@{ name = 'One'; repo = 'R1' })"
    $mixed = @(
        @{ Case = 'the creator query answers [] and the reviewer query fails'; Setup = $oneProject
           Stub = "function global:az { `$a = `$args -join ' '; `$global:LASTEXITCODE = 0; if (`$a -match '--reviewer') { return }; '[]' }"
           Refuses = $true; Named = @('One'); Rows = $false; Sentence = 'No configured project answered' }
        @{ Case = 'project One answers [] and Two fails'; Setup = $twoProjects
           Stub = "function global:az { `$a = `$args -join ' '; `$global:LASTEXITCODE = 0; if (`$a -match '--project Two') { return }; '[]' }"
           Refuses = $true; Named = @('Two'); Rows = $false; Sentence = 'Not every configured project answered' }
        @{ Case = 'project One answers rows and Two fails'; Setup = $twoProjects
           Stub = "function global:az { `$a = `$args -join ' '; `$global:LASTEXITCODE = 0; if (`$a -match '--project Two') { return }; if (`$a -match '--creator') { '$prRow' } else { '[]' } }"
           Refuses = $false; Named = @('Two'); Rows = $true; Sentence = '' }
    )
    foreach ($m in $mixed) {
        $r = Invoke-Verb 'MyPRs' $null $m.Stub $m.Setup
        foreach ($name in $m.Named) {
            $lines = @([regex]::Matches($r.Out, "Project '$name' \(repo '[^']+'\) did not answer"))
            Assert-True "MyPRs, $($m.Case): '$name' is named as not answering, once" ($lines.Count -eq 1) $r.Out
        }
        foreach ($name in @('One', 'Two') | Where-Object { $m.Named -notcontains $_ }) {
            Assert-True "MyPRs, $($m.Case): '$name' answered, so it is not named" ($r.Out -notmatch "Project '$name' ") $r.Out
        }
        Assert-True "MyPRs, $($m.Case): never 'No active PRs found.'" ($r.Out -notmatch 'No active PRs found') $r.Out
        if ($m.Refuses) {
            Assert-True "MyPRs, $($m.Case): a stated refusal, exit 2" `
                ($r.Out -match "Error: $($m.Sentence)" -and $r.Code -eq 2 -and @([regex]::Matches($r.Out, '(?m)^Error: ')).Count -eq 1) "exit $($r.Code)`n$($r.Out)"
            Assert-True "MyPRs, $($m.Case): the project is listed once in the refusal" `
                (@([regex]::Matches($r.Out, "\($([regex]::Escape(($m.Named -join ', ')))\)")).Count -eq 1) $r.Out
        }
        else {
            Assert-True "MyPRs, $($m.Case): the rows print beside the warning, exit 0" `
                ($r.Out -match 'My Active Pull Requests' -and $r.Out -match 'Fix the thing' -and $r.Out -notmatch '(?m)^Error:' -and $r.Code -eq 0) "exit $($r.Code)`n$($r.Out)"
        }
    }

    # -- MyWork on a GitHub Space: a failed gh read is reported, exit 0 -------
    # The same rule as the Azure DevOps rows above: the warning, then 0 whatever
    # gh exited with, so a caller reading the code sees what the verb said.
    $ghSpace = "`$global:P20Config.Org = 'https://github.com/acme/widgets'"
    $ghRows = @(
        @{ Case = 'gh exits non-zero'
           Stub = "function global:gh { Write-Error 'HTTP 401: Bad credentials'; `$global:LASTEXITCODE = 1 }" }
        @{ Case = 'gh not installed'
           Stub = "`$env:PATH = '$($noTools -replace "'", "''")'" }
    )
    foreach ($g in $ghRows) {
        $r = Invoke-Verb 'MyWork' $null $g.Stub $ghSpace
        Assert-True "MyWork on GitHub, $($g.Case): the 'did not answer' warning, never 'no assigned issues'" `
            ($r.Out -match 'GitHub did not answer for acme' -and $r.Out -match "${prefix}Env shows the tier" -and $r.Out -notmatch 'No assigned issues found') $r.Out
        Assert-True "MyWork on GitHub, $($g.Case): a warning, with no Error block on top" ($r.Out -notmatch '(?m)^Error:') $r.Out
        Assert-True "MyWork on GitHub, $($g.Case): reported, not refused, so exit 0" ($r.Code -eq 0) "exit $($r.Code)`n$($r.Out)"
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
