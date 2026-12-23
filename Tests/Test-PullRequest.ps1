<#
.SYNOPSIS
    Regression tests for New-PullRequest.ps1's Described Changes parser.
.DESCRIPTION
    Get-DescribedChanges reads the "## Described Changes" section out of a prompt
    file. Its output goes to TWO places other people read -- the pull request
    description and the ADO work item comment -- so a defect here is invisible
    locally and visible to everyone else.

    It had one. The parser kept only lines beginning with "-", so a bullet that
    soft-wrapped in the editor lost everything after its first line. On card 113
    that shipped "...asserting all eleven buttons" with "end disabled." dropped:
    a sentence that stops mid-clause, in the PR and on the card, with nothing
    failing anywhere. Found by reading the posted comment, not by any test.

    This suite extracts the function from the script's source text and evaluates
    it against synthetic sections, so it exercises the real parser without auth,
    network or git.

    Run:  pwsh -File Tests/Test-PullRequest.ps1
    Or:   tkTestToolkit -PullRequest
#>
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingInvokeExpression', '', Justification = 'Loads a function, or a block, out of the script under test by its source text, so it can be called alone.')]
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pkgRoot   = Split-Path $scriptDir -Parent

$targetScript = Join-Path $pkgRoot 'Scripts/New-PullRequest.ps1'
if (-not (Test-Path $targetScript)) {
    Write-Error "New-PullRequest.ps1 not found at $targetScript"
    return
}

$sourceText = Get-Content -Path $targetScript -Raw
$funcMatch  = [regex]::Match($sourceText, '(?s)function Get-DescribedChanges \{.*?\n\}')
if (-not $funcMatch.Success) {
    Write-Error "Could not find function Get-DescribedChanges in $targetScript"
    return
}
Invoke-Expression $funcMatch.Value

$linkMatch = [regex]::Match($sourceText, '(?s)function Get-AdoLinkProject \{.*?\n\}')
if ($linkMatch.Success) { Invoke-Expression $linkMatch.Value }

if (-not (Get-Command Get-DescribedChanges -ErrorAction SilentlyContinue)) {
    Write-Error "Get-DescribedChanges did not load correctly"
    return
}

$script:passed = 0
$script:failed = 0
$script:errors = @()

function Assert-True {
    param([string]$TestName, [bool]$Condition, [string]$Detail = '')
    if ($Condition) {
        $script:passed++
        Write-Host "  PASS  $TestName" -ForegroundColor Green
    }
    else {
        $script:failed++
        $msg = "  FAIL  $TestName"
        if ($Detail) { $msg += " -- $Detail" }
        $script:errors += $msg
        Write-Host $msg -ForegroundColor Red
    }
}

Write-Host ""
Write-Host "===================================================" -ForegroundColor Cyan
Write-Host "  Described Changes Parser Tests" -ForegroundColor Cyan
Write-Host "===================================================" -ForegroundColor Cyan
Write-Host ""

# -- The card 113 case: a bullet that wraps ----------------------------------

$wrapped = @'
## Described Changes
<!-- Up to 5 high-level bullets summarizing the PR. -->

- Pass `gameOver` into `ButtonList` so it knows when no further rolls are permitted.
- Add a regression test playing nine open frames plus an open 10th, asserting all eleven buttons
  end disabled.

## Diagnosis
This paragraph belongs to the next section and must not appear.
'@

$got = Get-DescribedChanges $wrapped
$lines = @($got -split "`n")

Assert-True "a wrapped bullet stays one bullet" ($lines.Count -eq 2) `
    "got $($lines.Count) lines"
Assert-True "the wrapped tail is kept, not dropped" ($got -match 'eleven buttons end disabled\.') `
    'the continuation line was discarded -- this is the card 113 truncation'
Assert-True "the next section is not swallowed" (-not ($got -match 'must not appear')) `
    'the parser ran past the ## boundary'
Assert-True "every line is still a bullet" (@($lines | Where-Object { $_ -notmatch '^- ' }).Count -eq 0) `
    'a continuation line leaked through as its own line'

# -- A lead-in paragraph before the bullets is not carried -------------------

$leadIn = @'
## Described Changes
This sentence introduces the list and is not a bullet.

- First real bullet.

## Next
'@

$got2 = Get-DescribedChanges $leadIn
Assert-True "a lead-in paragraph is not carried" (-not ($got2 -match 'introduces the list')) `
    'text before the first bullet was folded into it'
Assert-True "the bullet after a lead-in survives" ($got2 -match 'First real bullet\.')

# -- Heading suffix ----------------------------------------------------------

$suffix = @'
## Described Changes (as built)
- Only bullet.

## Next
'@
Assert-True "a heading suffix still matches" ((Get-DescribedChanges $suffix) -match 'Only bullet\.')

# -- Nothing to return -------------------------------------------------------

Assert-True "no section returns null" ($null -eq (Get-DescribedChanges "## Summary`nno such section"))
Assert-True "a section with no bullets returns null" `
    ($null -eq (Get-DescribedChanges "## Described Changes`njust prose, no bullets`n`n## Next"))

# -- Single-line bullets are untouched ---------------------------------------

$plain = @'
## Described Changes
- One.
- Two.
- Three.

## Next
'@
Assert-True "single-line bullets are unchanged" (@((Get-DescribedChanges $plain) -split "`n").Count -eq 3)

Write-Host ""

# -- A sign-in refusal never gets the proxy hint ---------------------------------
# After the pull request exists, a refusal on a later step is a warning, and its
# sentence says "refused the sign-in". The stale-proxy hint matches the word
# "refused" (a refused connection), so each condition that prints it must leave a
# sign-in refusal out, or the warning points at the wrong fix.

Write-Host "  The proxy hint and a sign-in refusal" -ForegroundColor Magenta
$prSource = [System.IO.File]::ReadAllText($targetScript)
$hintConditions = @([regex]::Matches($prSource, "(?m)^.*'refused\|8888\|proxy'.*$") | ForEach-Object { $_.Value.Trim() })
Assert-True "the proxy hint is still decided in the script" ($hintConditions.Count -ge 1) "found none"
Assert-True "every proxy-hint condition leaves a sign-in refusal out" `
    (@($hintConditions | Where-Object { $_ -notmatch "-notmatch 'refused the sign-in'" }).Count -eq 0) ($hintConditions -join "`n")
$probe = 'Azure DevOps refused the sign-in (HTTP 401) for the work item''s state.'
Assert-True "the rule: a sign-in refusal's sentence does not take the proxy hint" `
    (-not ($probe -notmatch 'refused the sign-in' -and $probe -match 'refused|8888|proxy')) $probe
Assert-True "the rule: a refused connection still does" `
    ('No connection could be made because the target machine actively refused it 127.0.0.1:8888' -notmatch 'refused the sign-in' -and 'No connection could be made because the target machine actively refused it 127.0.0.1:8888' -match 'refused|8888|proxy')
Write-Host ""

# -- The project a card's ADO Link names ---------------------------------------
# One table, asserted here and by the web's Project filter, so the two cannot
# read the same link two ways.

Write-Host "  The project an ADO Link names" -ForegroundColor Magenta
$linkTable = (Get-Content -LiteralPath (Join-Path $scriptDir 'fixtures/ado-link/table.json') -Raw -Encoding UTF8 | ConvertFrom-Json).rows
$haveLinkReader = [bool](Get-Command Get-AdoLinkProject -ErrorAction SilentlyContinue)
Assert-True "the script reads an ADO Link through Get-AdoLinkProject" $haveLinkReader 'the function is not in the script'
Assert-True "the verb reads the link line through it, not through a dev.azure.com-only pattern" `
    ($sourceText -match 'Get-AdoLinkProject' -and $sourceText -notmatch "Pattern 'ADO Link\.\*dev") 'the old pattern is still in use'
Assert-True "the project is read from the ADO Link footer line, anchored at its label" `
    ($sourceText -match [regex]::Escape("'(?im)^[ \t]*\*{0,2}ADO Link\b[^\r\n]*'")) 'the footer read is not anchored'
Assert-True "ADO Link, _workitems in another case (the CLI has always read it so)" `
    ($haveLinkReader -and (Get-AdoLinkProject -Line '**ADO Link:** https://dev.azure.com/acme/AppX/_WorkItems/edit/2') -eq 'AppX')
Assert-True "ADO Link, dev.azure.com naming only the organisation gives no project (the web's filter reads the org; the CLI falls back to the remote, as it always has)" `
    ($haveLinkReader -and $null -eq (Get-AdoLinkProject -Line '**ADO Link:** https://dev.azure.com/acme/_workitems/edit/2'))
Assert-True "ADO Link, a visualstudio.com host's first segment is the project" `
    ($haveLinkReader -and (Get-AdoLinkProject -Line '**ADO Link:** https://acme.visualstudio.com/AppX/_workitems/edit/2') -eq 'AppX')
Assert-True "ADO Link, the link in a markdown link, after other text" `
    ($haveLinkReader -and (Get-AdoLinkProject -Line 'ADO Link (see https://wiki.example.com/x): [#2](https://dev.azure.com/acme/AppX/_workitems/edit/2)') -eq 'AppX')
foreach ($row in $linkTable) {
    $got = if ($haveLinkReader) { Get-AdoLinkProject -Line "**ADO Link:** $($row.url)" } else { 'n/a' }
    Assert-True "ADO Link, $($row.why)" ($got -eq $row.project) "expected '$($row.project)', got '$got' for $($row.url)"
}
Write-Host ""

# -- Summary -----------------------------------------------------------------

Write-Host "=======================================================" -ForegroundColor Cyan
$total = $script:passed + $script:failed
Write-Host "  Results: $($script:passed)/$total passed" -ForegroundColor $(if ($script:failed -eq 0) { 'Green' } else { 'Red' })
if ($script:errors.Count -gt 0) {
    Write-Host ""
    Write-Host "  Failures:" -ForegroundColor Red
    foreach ($e in $script:errors) { Write-Host $e -ForegroundColor Red }
}
Write-Host "=======================================================" -ForegroundColor Cyan
Write-Host ""

if ($script:failed -gt 0) { exit 1 }
exit 0
