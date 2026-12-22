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

    And a refused sign-in, named by every verb that reads Azure DevOps through
    az -- MyWork, MyPRs, EditItem (its read and its edit), Land and NewPrompt
    <id>. The rule is the probe's, Env's tracker row's, over its own table
    Tests/fixtures/ado-refusal/table.json: Get-P20AzReadRefusal names the code
    the probe names for every failed-read row and none for the rest. Each verb
    is then typed with az answering a TF400813, an AADSTS50020, a network
    failure and words that merely contain 401: a refusal is one Error naming
    the code and the read, az's words, the REST commands' next step and the
    guide, exit 2; a failure that quotes no refusal reads as it did.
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
            Assert-True "'$($row.case)' is the agent's alone, and the row says why" ($row.read -eq 'failed' -and $row.cli -match 'no (clock|shell)') $row.cli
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
            Assert-True "MyWork, $($row.case): what az said is in the line" ($work.Out -match [regex]::Escape($row.stderr)) $work.Out
            Assert-True "MyWork, $($row.case): no refusal is named where az quoted none" ($work.Out -notmatch 'refused the sign-in') $work.Out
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

    # -- A refused sign-in, named by every verb that reads through az -------
    # The rule is the probe's (Get-P20AdoProbeRefusal, which Env's tracker row
    # reads by), over the probe's own table: Get-P20AzReadRefusal is how a
    # verb's FAILED read asks it, so every failed-read row must name the code
    # the probe names, and no other row may name one.
    Write-Host ""
    Write-Host "  A refused sign-in, named by every az read" -ForegroundColor Cyan
    . (Join-Path $pkgRoot 'Scripts/Get-AdoToken.ps1')
    $refusalTable = [System.IO.File]::ReadAllText((Join-Path $PSScriptRoot 'fixtures/ado-refusal/table.json')) | ConvertFrom-Json
    $ruleRan = 0
    foreach ($row in @($refusalTable.rows)) {
        if ($row.PSObject.Properties['cli'] -and $row.cli) { Write-Host "  SKIP  the rule, $($row.case): $($row.cli)" -ForegroundColor DarkGray; continue }
        # An answer is never scanned: a verb asks only after a read failed.
        if ([int]$row.exit -eq 0 -and ([string]$row.stdout).Trim()) { continue }
        $ruleRan++
        $lines = @(@(([string]$row.stdout) -split "`r?`n") + @(([string]$row.stderr) -split "`r?`n") | Where-Object { $_ -ne '' })
        $got = Get-P20AzReadRefusal -Lines $lines -What 'the read' -Org ([string]$refusalTable.org)
        $want = if ($null -eq $row.code) { '' } else { [string]$row.code }
        Assert-True "the rule, $($row.case): $(if ($want) { "refused ($want)" } else { 'no refusal' })" ("$(if ($got) { $got.Code })" -ceq $want) "got [$(if ($got) { $got.Code })]"
        if ($got) {
            Assert-True "the rule, $($row.case): the sentence names the code and the read" ($got.Message.StartsWith("Azure DevOps refused the sign-in ($want) for the read.", [System.StringComparison]::Ordinal)) $got.Message
            Assert-True "the rule, $($row.case): the hint is the REST commands' next step" ($got.Hint -ceq (Get-P20AdoRefusalHint -Org ([string]$refusalTable.org))) $got.Hint
            Assert-True "the rule, $($row.case): a page of HTML is never quoted" ($got.Message -notmatch '<') $got.Message
            if (([string]$row.stderr).Trim()) {
                Assert-True "the rule, $($row.case): what az said is quoted" ($got.Message -match "az said: $([regex]::Escape(([string]$row.stderr).Trim()))$") $got.Message
            }
            else {
                Assert-True "the rule, $($row.case): with nothing but the page, nothing is quoted" ($got.Message -notmatch 'az said') $got.Message
            }
        }
    }
    Assert-True 'the rule ran over every failed-read row of the probe''s table' ($ruleRan -ge 15) "ran $ruleRan"
    Assert-True 'the rule names nothing for no lines at all' ($null -eq (Get-P20AzReadRefusal -Lines @() -What 'x'))
    Assert-True 'a WARNING line is read but never quoted' ((Get-P20AzReadRefusal -Lines @('WARNING: a notice', 'ERROR: TF400813: no.') -What 'x').Message -cmatch 'az said: ERROR: TF400813: no\.$')

    # Each verb typed in a fresh shell, az answering one row of the probe's
    # table and nothing else (bar `account show`, which says who is signed in).
    $cardDir = Join-Path $hubDir 'azure-demo/current'
    New-Item -ItemType Directory -Path $cardDir -Force | Out-Null
    $prUrl = "$org/YourProject/_git/your-repo/pullrequest/7"
    [System.IO.File]::WriteAllText((Join-Path $cardDir 'Task42-a-thing.prompt.md'), "# Task 42: A thing`n`n## Git`n`n### Commits`n`nPR URL: $prUrl`n`n---`n`n**Created:** 2026-10-01`n", $utf8)
    $verbs = @(
        @{ Verb = 'MyWork';                Read = 'the work item query in';  Was = 'Azure DevOps did not answer the work item query'; WasExit = 0; Tail = '' }
        @{ Verb = 'MyPRs';                 Read = 'the pull requests of project ''YourProject'' in'; Was = 'Error: No configured project answered'; WasExit = 2; Tail = '' }
        @{ Verb = 'EditItem 42 -AddTag x'; Read = 'work item 42.';             Was = 'Error: Could not fetch work item 42\.';  WasExit = 2; Tail = 'Work item 42 was not changed.' }
        @{ Verb = 'EditItem 42 -Title x';  Read = 'the edit of work item 42.'; Was = 'Error: Failed to edit work item 42\.'; WasExit = 2; Tail = 'Work item 42 was not changed.' }
        @{ Verb = 'Land 42';               Read = 'pull request #7.';          Was = 'Error: Could not read pull request #7 from Azure DevOps'; WasExit = 2; Tail = 'Nothing was written.' }
        @{ Verb = 'NewPrompt 43';          Read = 'work item 43.';             Was = 'Error: Could not fetch work item 43\.'; WasExit = 2; Tail = 'No card was written.' }
    )
    $byCase = @{}
    foreach ($row in @($refusalTable.rows)) { $byCase[[string]$row.case] = $row }
    $typedRows = @('TF400813: the identity is not authorised', 'AADSTS50020: the account is not in the tenant', 'a network failure', 'words that merely contain 401')
    foreach ($case in $typedRows) {
        Assert-True "the probe's table holds '$case'" ($byCase.ContainsKey($case))
        $row = $byCase[$case]
        $said = ([string]$row.stderr) -replace "'", "''"
        $stub = "function global:az { if (`$args[0] -eq 'account') { `$global:LASTEXITCODE = 0; return '{`"user`":{`"name`":`"someone@example.com`"}}' }; Write-Error '$said'; `$global:LASTEXITCODE = $([int]$row.exit) }"
        foreach ($v in $verbs) {
            $r = Invoke-Verb $v.Verb $null $stub
            $label = "$($v.Verb), $case"
            Assert-True "${label}: no PowerShell exception" ($r.Out -notmatch '(?i)exception|cannot be null') $r.Out
            if ($row.read -eq 'refused') {
                $sentence = "Error: Azure DevOps refused the sign-in ($($row.code)) for $($v.Read)"
                Assert-True "${label}: the refusal is stated with its code and the read" ($r.Out.Contains($sentence)) $r.Out
                Assert-True "${label}: az's own words are quoted after it" ($r.Out -match "refused the sign-in[^\n]*az said: $([regex]::Escape([string]$row.stderr))") $r.Out
                if ($v.Tail) { Assert-True "${label}: and says nothing changed" ($r.Out -match "az said: [^\n]*$([regex]::Escape($v.Tail))") $r.Out }
                Assert-True "${label}: the hint is the next step, the Space and the guide" ($r.Out -match "(?m)^Hint:\s+Sign in again with 'az login" -and $r.Out -match 'spaces\.azure-demo\.tenant' -and $r.Out.Contains([string]$consts.signIn.refusalDoc)) $r.Out
                Assert-True "${label}: said once, exit 2" (@([regex]::Matches($r.Out, '(?m)^Error: ')).Count -eq 1 -and $r.Out -notmatch 'exit code 2' -and $r.Code -eq 2) "exit $($r.Code)`n$($r.Out)"
                Assert-True "${label}: never the old failure sentence" ($r.Out -notmatch $v.Was) $r.Out
            }
            else {
                Assert-True "${label}: no refusal is named where az quoted none" ($r.Out -notmatch 'refused the sign-in') $r.Out
                Assert-True "${label}: reads as it did, exit $($v.WasExit)" ($r.Out -match $v.Was -and $r.Code -eq $v.WasExit) "exit $($r.Code)`n$($r.Out)"
            }
        }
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
