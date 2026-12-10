#
# The one way a script gets an Azure DevOps token, builds its headers and
# explains a 401 or 403. NOT a runnable verb: DOT-SOURCED, by every script that
# calls the Azure DevOps REST API, and by a test, the way Invoke-TrackerRead.ps1 is.
#
#     . (Join-Path $PSScriptRoot 'Get-AdoToken.ps1')
#     $tokenRead = Get-P20AdoToken -Tenant $global:P20Config.Tenant
#     if (-not $tokenRead.Ok) {
#         Write-CliError -Message $tokenRead.Message -Hint $tokenRead.Hint
#         exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
#     }
#     $headers = Get-P20AdoHeaders -Token $tokenRead.Token -OrgUrl $cfg.Org
#
# Every Azure DevOps REST call goes through Invoke-P20AdoRest, below, so a sign-in
# the service refuses is stated as a refusal and never parsed as an empty answer.
#
#     $threads = Invoke-P20AdoRest -Uri $u -Headers $headers -Method Get -What "the threads of PR #$id"
#
# The failure contract, one for every caller: az exiting non-zero, OR az printing
# no token (nothing, or only blank lines and WARNING: lines), is a failure. The
# token is read from az's stdout alone, through Invoke-P20TrackerRead, so an
# "ERROR: ..." on stderr can never be taken for a token, and Windows PowerShell
# 5.1 with $ErrorActionPreference = 'Stop' cannot throw on az's stderr before the
# exit code is read. The helper does not refuse for the caller: it returns the
# sentence and the hint, and the caller states them and exits 2, so the exit
# stays visible in the script that owns the verb.
#
# PowerShell 5.1 clean; reads no module state ($global:P20Config, the exported
# config, names the Space in a hint when it is there).
#
. (Join-Path $PSScriptRoot 'Invoke-TrackerRead.ps1')
. (Join-Path $PSScriptRoot 'Initialize-CliFallbacks.ps1')
if (-not (Test-Path Function:\Get-P20Consts)) { . (Join-Path $PSScriptRoot 'Get-Consts.ps1') }
. (Join-Path $PSScriptRoot 'Resolve-Tracker.ps1')
. (Join-Path $PSScriptRoot 'ConvertTo-Utf8Body.ps1')

# Returns @{ Ok; Token; Said; Message; Hint }. Token is the trimmed bearer token,
# or $null when Ok is $false. Said is what az printed (stdout and stderr, joined),
# for a caller that words its own refusal. Message and Hint are the standard
# refusal for a caller that does not.
function Get-P20AdoToken {
    [CmdletBinding()]
    param([string]$Tenant)
    $azArgs = @('account', 'get-access-token')
    if (-not [string]::IsNullOrWhiteSpace($Tenant)) { $azArgs += @('--tenant', $Tenant) }
    # The resource is Azure DevOps' own id: the audience of the token.
    $azArgs += @('--resource', '499b84ac-1321-427f-aa17-267ca6975798', '--query', 'accessToken', '-o', 'tsv')
    $read = Invoke-P20TrackerRead 'az' $azArgs
    $token = @($read.Out | Where-Object { -not [string]::IsNullOrWhiteSpace($_) -and $_ -notmatch '^WARNING:' }) | Select-Object -Last 1
    $said = (@($read.Lines) -join ' ').Trim()
    $ok = ($read.Code -eq 0 -and -not [string]::IsNullOrWhiteSpace($token))
    $message = 'Failed to get ADO access token.'
    $hint = "Run 'az login' first."
    if ($said) { $hint = "$hint az said: $said" }
    # The directory refused the account (AADSTS50020: not in the tenant the
    # Space pins): name the code and the next steps, as a REST refusal does.
    $code = $null
    if (-not $ok) { $code = Get-P20AdoRefusalCode -Text $said }
    if ($code) {
        $message = "Failed to get ADO access token: the sign-in was refused ($code)."
        $hint = "$(Get-P20AdoRefusalHint) az said: $said"
    }
    $value = $null
    if ($ok) { $value = ([string]$token).Trim() }
    return [PSCustomObject]@{
        Ok      = $ok
        Token   = $value
        Said    = $said
        Code    = $code
        Message = $message
        Hint    = $hint
    }
}

# Whether an address may be sent an Azure DevOps token: the Space's own address
# (spaces[].org), which the tracker rule reads as Azure DevOps, over https, with a
# host and no user name in it. On any other scheme the token would cross the
# network readable, so it is never put in a header for one. The host is not
# listed: Azure DevOps Server answers on a company's own name, and the tracker
# rule already sends github.com elsewhere.
function Test-P20AdoTokenUrl {
    param([AllowEmptyString()][AllowNull()][string]$Url)
    if ((Resolve-P20Tracker -OrgUrl $Url) -ne 'ado') { return $false }
    $uri = $null
    if (-not [Uri]::TryCreate("$Url".Trim(), [UriKind]::Absolute, [ref]$uri)) { return $false }
    return ($uri.Scheme -eq 'https' -and -not [string]::IsNullOrEmpty($uri.Host) -and -not $uri.UserInfo)
}

# The REST headers for a token, for the one address it goes to. -ContentType is
# application/json unless the call is a work item PATCH, which takes
# application/json-patch+json; either way it names charset=utf-8, because the body
# goes as UTF-8 bytes (ConvertTo-P20Utf8Body). Every Azure DevOps request a script
# makes takes its headers here, so the address rule above has no second copy to
# miss: an address outside it throws, and nothing is sent. The refusal names the
# address without any user name or password written into it.
function Get-P20AdoHeaders {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Token,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$OrgUrl,
        [string]$ContentType = 'application/json'
    )
    if (-not (Test-P20AdoTokenUrl $OrgUrl)) {
        $shown = "$OrgUrl" -replace '^([A-Za-z][A-Za-z0-9+.-]*://)[^/@?#]*@', '$1'
        if ((Resolve-P20Tracker -OrgUrl $OrgUrl) -ne 'ado') {
            throw "The Space's address ('$shown') is not an Azure DevOps organisation, so your Azure DevOps token is not sent to it."
        }
        throw "The Space's Azure DevOps address ('$shown') is not an https address, so your token is not sent to it. Set the Space's org to its https:// address."
    }
    # X-TFS-FedAuthRedirect: Suppress asks Azure DevOps to answer a refused sign-in
    # with a 401 and its own words, rather than a redirect to its sign-in page.
    return @{ Authorization = "Bearer $Token"; 'Content-Type' = "$ContentType; charset=utf-8"; 'X-TFS-FedAuthRedirect' = 'Suppress' }
}

# The HTTP status of a failed Invoke-RestMethod, as a number. Windows PowerShell
# 5.1 hands back an HttpStatusCode enum off a WebResponse, pwsh 7 one off an
# HttpResponseMessage; [int] reads both. 0 when there is no response.
function Get-P20AdoHttpStatus {
    param($ErrorRecord)
    try {
        $resp = $ErrorRecord.Exception.Response
        if ($resp -and $null -ne $resp.StatusCode) { return [int]$resp.StatusCode }
    } catch { $null = $_ }
    return 0
}

# Surfaces the actionable advice when Azure DevOps rejects the token: 401 (expired
# or not signed in) and 403 (most often an identity the org has never seen -- the
# az account has not signed in to the org in a browser, so it has no user record
# there yet). Returns $true when it handled a 401 or 403, so a caller can skip its
# generic message; $false for any other status, having printed nothing.
function Show-P20AdoForbiddenHint {
    param($ErrorRecord, [string]$Org)
    $f = Get-P20AdoForbiddenFacts $ErrorRecord -Org $Org
    if (-not $f) { return $false }
    Write-Host "  $($f.Cause)" -ForegroundColor Yellow
    Write-Host "  Fix: run $($f.Fix)" -ForegroundColor Yellow
    Write-Host "    $($f.Org)" -ForegroundColor Yellow
    Write-Host "  $($f.Alternative)" -ForegroundColor Yellow
    return $true
}

# The same advice as its parts, or $null for any status but a 401 or 403: the
# cause, the fix (after its verb: Show-P20AdoForbiddenHint says "Fix: run", a
# hint says "Run"), the org's address and the alternative.
function Get-P20AdoForbiddenFacts {
    param($ErrorRecord, [string]$Org)
    $status = Get-P20AdoHttpStatus $ErrorRecord
    if ($status -ne 401 -and $status -ne 403) { return $null }
    return [pscustomobject]@{
        Cause       = "Access denied (HTTP $status) by Azure DevOps -- the az sign-in may have expired, or your identity is not provisioned in this org yet."
        Fix         = "'az login'. If that is not enough, open the org in a browser and sign in once, then retry:"
        Org         = "$Org"
        Alternative = "Or run: az devops login --organization $Org"
    }
}

# The advice as a refusal: the cause, for the -Message's second line, and the
# next step, for the -Hint. Write-CliError indents each line after the first
# under its label; the org's address keeps its two extra spaces, as
# Show-P20AdoForbiddenHint prints it.
function Get-P20AdoForbiddenRefusal {
    param($ErrorRecord, [string]$Org)
    $f = Get-P20AdoForbiddenFacts $ErrorRecord -Org $Org
    if (-not $f) { return $null }
    return [pscustomobject]@{
        Cause = $f.Cause
        Hint  = ("Run $($f.Fix)", "  $($f.Org)", $f.Alternative) -join "`n"
    }
}

# -- The sign-in refusal ---------------------------------------------------------
# A refused identity must read as a refusal that says why, never as an empty
# answer ("0 threads") or a bare "unreachable". The rule, one for every Azure
# DevOps read and write a script makes, and for Env's tracker row:
#
#   a 401                                    refused
#   a redirect (3xx), the sign-in page       refused
#   a 2xx whose body is HTML (a 203 or a     refused -- a JSON API never answers
#     followed redirect: the sign-in page)     in HTML
#   TF400813 or AADSTS<digits> in an error   refused, and the code is quoted
#     body, or in a body that is not JSON
#   anything else (a 200 with JSON, zero     not this rule's: returned, or
#     results included; a 403, a 404; a        rethrown to the caller as it was
#     network failure with no response)
#
# Windows PowerShell 5.1 and pwsh 7 surface a failed call differently: 5.1 throws
# a WebException whose .Response is an HttpWebResponse (the body in
# ErrorDetails.Message, else the response stream); 7 throws an
# HttpResponseException whose .Response is an HttpResponseMessage (the body in
# ErrorDetails.Message, else .Content). Get-P20AdoErrorFacts reads both shapes by
# what they carry, not by type. Both follow a redirect by default, so the sign-in
# page arrives as a 2xx HTML string; the header Get-P20AdoHeaders sends asks the
# service for a 401 instead, and either way reads as a refusal.

# The rule's words come from consts.json's signIn block, which the agent's tier
# probe reads too (agent/core/ado_refusal.py), so the terminal and the web UI tell
# a refusal apart by one rule and say it in one sentence.

# Where a person reads about signing in with a personal Microsoft account.
function Get-P20AdoSignInDoc {
    return [string](Get-P20Consts).signIn.refusalDoc
}

# The refusal code a body or a message carries: TF400813 (the identity is not
# authorised in the organization) or AADSTS<digits> (the directory refused the
# account), else $null.
function Get-P20AdoRefusalCode {
    param([AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return $null }
    $m = [regex]::Match($Text, [string](Get-P20Consts).signIn.refusalCodeRegex)
    if ($m.Success) { return $m.Groups[1].Value }
    return $null
}

# What a tracker CLI's words say about a refused sign-in, for a probe that reads
# az's output rather than a response (Env's tracker row): the code when one is
# quoted, else 'HTTP 401' when the words say 401 AS A STATUS (never any 401 in
# prose), else 'the sign-in page' when the words are that page, else $null.
function Get-P20AdoProbeRefusal {
    param([AllowNull()][AllowEmptyString()][string]$Text)
    $code = Get-P20AdoRefusalCode -Text $Text
    if ($code) { return $code }
    if ([string]::IsNullOrEmpty($Text)) { return $null }
    $signIn = (Get-P20Consts).signIn
    if ($Text -cmatch [string]$signIn.refusalStatusRegex) { return [string]$signIn.refusalStatusLabel }
    if (Test-P20AdoSignInPage -Text $Text) { return [string]$signIn.refusalPageLabel }
    return $null
}

# Whether text is Azure DevOps' sign-in page: signIn.refusalPageRegex, applied
# ignoring case. The one rule for the page -- the probe's reading of az's words
# above and the REST path's reading of a body (Test-P20AdoHtmlBody) both ask it.
function Test-P20AdoSignInPage {
    param([AllowNull()][AllowEmptyString()][string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return $false }
    return [regex]::IsMatch($Text, [string](Get-P20Consts).signIn.refusalPageRegex, [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
}

# The probe's verdict from what az answered: 'reachable' (exit 0 with a project
# name -- never scanned, so a project named after a code is still an answer),
# 'refused' with its Code, or 'unreachable'. -Out is az's stdout lines, -Lines
# every line it printed (Invoke-P20TrackerRead's Out and Lines).
function Get-P20AdoProbeVerdict {
    param([int]$ExitCode, [AllowNull()][AllowEmptyCollection()][string[]]$Out, [AllowNull()][AllowEmptyCollection()][string[]]$Lines)
    if ($ExitCode -eq 0 -and [bool]((@($Out) -join '').Trim())) {
        return [PSCustomObject]@{ Read = 'reachable'; Code = $null }
    }
    $code = Get-P20AdoProbeRefusal -Text ((@($Lines) -join ' '))
    if ($code) { return [PSCustomObject]@{ Read = 'refused'; Code = $code } }
    return [PSCustomObject]@{ Read = 'unreachable'; Code = $null }
}

# A verb's FAILED az read (MyWork, MyPRs, EditItem, Land, NewPrompt <id>), read
# by the probe's rule above -- Get-P20AdoProbeRefusal, not a second copy. When
# what az printed quotes a refused sign-in, the refusal is returned as a REST
# call states one: Code, Message ("Azure DevOps refused the sign-in (<code>) for
# <What>. az said: ...") and Hint (Get-P20AdoRefusalHint, the same next step),
# for the caller to Write-CliError and exit 2. Anything else is $null, and the
# caller says its failure as it did before. Only a failed read is asked: an
# answer is never scanned, as the probe never scans one. -Lines is every line az
# printed (Invoke-P20TrackerRead's Lines); WARNING: lines and the sign-in page
# are read, never quoted.
function Get-P20AzReadRefusal {
    param(
        [AllowNull()][AllowEmptyCollection()][string[]]$Lines,
        [Parameter(Mandatory = $true)][string]$What,
        [string]$Org
    )
    $all = @(@($Lines) | Where-Object { -not [string]::IsNullOrWhiteSpace("$_") })
    $label = Get-P20AdoProbeRefusal -Text ($all -join ' ')
    if (-not $label) { return $null }
    $message = "Azure DevOps refused the sign-in ($label) for $What."
    # The sign-in page is a page of HTML, not words worth quoting.
    $said = ((@($all | Where-Object { "$_" -notmatch '^WARNING:' -and -not (Test-P20AdoSignInPage -Text "$_") }) -join ' ') -replace '\s+', ' ').Trim()
    if ($said.Length -gt 240) { $said = $said.Substring(0, 240) + '...' }
    if ($said) { $message = "$message az said: $said" }
    return [PSCustomObject]@{
        Code    = $label
        Message = $message
        Hint    = (Get-P20AdoRefusalHint -Org $Org)
    }
}

# The tracker row's sentence for a verdict: connected (<org>), the refusal with
# its code and the next step, or unreachable (<org>). -Slug names the Space in the
# next step; the active Space when it is not given.
function Format-P20AdoProbeDetail {
    param([string]$OrgUrl, $Verdict, [string]$Slug)
    $name = ([string]$OrgUrl).TrimEnd('/').Split('/')[-1]
    $signIn = (Get-P20Consts).signIn
    if ($Verdict.Read -eq 'reachable') { return ([string]$signIn.connectedDetail).Replace('{org}', $name) }
    if ($Verdict.Read -eq 'refused') {
        return ([string]$signIn.refusalDetail).Replace('{org}', $name).Replace('{code}', [string]$Verdict.Code).Replace('{nextStep}', (Get-P20AdoRefusalNextStep -Slug $Slug))
    }
    return ([string]$signIn.unreachableDetail).Replace('{org}', $name)
}

# The Tier line: 'Working from your cards (Tier 2) -- <why>', for any reason. The
# agent's /env tierLabel says a refused sign-in in the same words (consts.json signIn).
function Format-P20TierTwoLabel {
    param([string]$Why)
    return ([string](Get-P20Consts).signIn.tierTwoLabel).Replace('{why}', $Why)
}

# Why the tier dropped when Azure DevOps refused the sign-in. -Slug names the Space,
# quoted; with none it is 'the active Space'. -Code is the refusal's label.
function Format-P20AdoRefusedTierWhy {
    param([string]$Slug, [string]$Code)
    $space = if ($Slug) { "'$Slug'" } else { 'the active Space' }
    return ([string](Get-P20Consts).signIn.refusalTierWhy).Replace('{space}', $space).Replace('{code}', $Code)
}

# The next step, in one sentence each, for a hint.
function Get-P20AdoRefusalHint {
    param([string]$Org)
    $slug = '<slug>'
    if ($global:P20Config -and $global:P20Config.ActiveSpace) { $slug = [string]$global:P20Config.ActiveSpace }
    if (-not $Org -and $global:P20Config -and $global:P20Config.Org) { $Org = [string]$global:P20Config.Org }
    $orgArg = '<org>'
    if ($Org) { $orgArg = $Org }
    $azCommand = 'az login'
    try { $azCommand = [string](Get-P20Consts).signIn.azCommand } catch { $null = $_ }
    return "Sign in again with '$azCommand'. If the Space names a tenant, check spaces.$slug.tenant (AADSTS50020 means the account is not in that directory). A personal Microsoft account in a directory-backed organization needs a personal access token: run 'az devops login --organization $orgArg'. See $(Get-P20AdoSignInDoc)."
}

# The same next step, short enough for a report row. -Slug names the Space; the
# active one when it is not given.
function Get-P20AdoRefusalNextStep {
    param([string]$Slug)
    if (-not $Slug) {
        $Slug = '<slug>'
        if ($global:P20Config -and $global:P20Config.ActiveSpace) { $Slug = [string]$global:P20Config.ActiveSpace }
    }
    return ([string](Get-P20Consts).signIn.refusalNextStep).Replace('{azCommand}', [string](Get-P20Consts).signIn.azCommand).Replace('{slug}', $Slug).Replace('{doc}', (Get-P20AdoSignInDoc))
}

# Whether a body is the sign-in page rather than an API's answer: a string,
# read by the probe's own rule (Test-P20AdoSignInPage). A parsed answer is not.
function Test-P20AdoHtmlBody {
    param($Body)
    if ($Body -isnot [string]) { return $false }
    return (Test-P20AdoSignInPage -Text $Body)
}

# The status and the body of a failed Invoke-RestMethod, from either host's
# shape. Status 0 means there was no response at all (a network failure).
function Get-P20AdoErrorFacts {
    param($ErrorRecord)
    $status = Get-P20AdoHttpStatus $ErrorRecord
    $body = ''
    try {
        if ($ErrorRecord.ErrorDetails -and $ErrorRecord.ErrorDetails.Message) { $body = [string]$ErrorRecord.ErrorDetails.Message }
    } catch { $null = $_ }
    if (-not $body) {
        try {
            $resp = $ErrorRecord.Exception.Response
            if ($resp) {
                if ($resp.PSObject.Methods['GetResponseStream']) {
                    # 5.1: an HttpWebResponse.
                    $stream = $resp.GetResponseStream()
                    if ($stream) {
                        if ($stream.CanSeek) { $stream.Position = 0 }
                        $reader = New-Object System.IO.StreamReader($stream)
                        $body = $reader.ReadToEnd()
                    }
                }
                elseif ($resp.Content -and $resp.Content.PSObject.Methods['ReadAsStringAsync']) {
                    # 7: an HttpResponseMessage.
                    $body = [string]$resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
                }
            }
        } catch { $null = $_ }
    }
    $message = ''
    try { $message = [string]$ErrorRecord.Exception.Message } catch { $null = $_ }
    return [PSCustomObject]@{ Status = $status; Body = $body; Message = $message }
}

# The rule itself. -Status is the HTTP status (0 when unknown or none; a result
# Invoke-RestMethod returned is a 2xx, passed as 200); -Body is what came back.
# Returns $null when this is not a sign-in refusal, else
# @{ Code; Status; Said; Message; Hint } -- Message and Hint for Write-CliError.
function Get-P20AdoRefusal {
    param(
        [int]$Status = 0,
        $Body,
        [string]$What = 'the request',
        [string]$Org
    )
    $text = ''
    if ($Body -is [string]) { $text = $Body }
    $html = Test-P20AdoHtmlBody $Body
    $code = $null
    # A JSON answer that succeeded is never scanned: a thread may quote a code.
    $scan = ($Status -lt 200 -or $Status -ge 300 -or ($Body -is [string] -and -not ($text -match '^\s*[\{\[]')))
    if ($scan) { $code = Get-P20AdoRefusalCode -Text $text }
    $refused = $false
    $label = $null
    if ($Status -eq 401) { $refused = $true; $label = 'HTTP 401' }
    elseif ($Status -ge 300 -and $Status -lt 400) { $refused = $true; $label = "HTTP $Status, the sign-in page" }
    elseif ($html -and ($Status -eq 0 -or ($Status -ge 200 -and $Status -lt 300))) {
        $refused = $true
        $label = 'the sign-in page'
        if ($Status -ne 0 -and $Status -ne 200) { $label = "HTTP $Status, the sign-in page" }
    }
    if ($code) { $refused = $true; $label = $code }
    if (-not $refused) { return $null }
    # The service's own words, when it said any (not a page of HTML).
    $said = ''
    if ($text -and -not $html) {
        $said = $text
        try {
            $j = $text | ConvertFrom-Json -ErrorAction Stop
            if ($j.message) { $said = [string]$j.message }
            elseif ($j.error -is [string]) { $said = [string]$j.error }
        } catch { $null = $_ }
        $said = ($said -replace '\s+', ' ').Trim()
        if ($said.Length -gt 240) { $said = $said.Substring(0, 240) + '...' }
    }
    $message = "Azure DevOps refused the sign-in ($label) for $What."
    if ($said) { $message = "$message It said: $said" }
    return [PSCustomObject]@{
        Code    = $label
        Status  = $Status
        Said    = $said
        Message = $message
        Hint    = (Get-P20AdoRefusalHint -Org $Org)
    }
}

# The one way a script calls the Azure DevOps REST API. It is Invoke-RestMethod
# with the sign-in rule above applied to what comes back: a refusal is stated
# (Write-CliError) and the script exits 2 (AGENTS.md, "The refusal contract");
# anything else is returned, or rethrown as the same error record, so a caller's
# own 404 or 403 handling reads it as before. -NoExit is for a call made after
# the verb has already changed something it must still record (NewPR's steps
# after the pull request exists): the refusal is thrown, its sentence the
# message, for the caller's own catch to report and carry on.
function Invoke-P20AdoRest {
    param(
        [Parameter(Mandatory = $true)][string]$Uri,
        [Parameter(Mandatory = $true)][hashtable]$Headers,
        [string]$Method = 'Get',
        $Body,
        [string]$What = 'the request',
        [string]$Org,
        [switch]$NoExit
    )
    $call = @{ Uri = $Uri; Headers = $Headers; Method = $Method }
    if ($null -ne $Body) { $call.Body = $Body }
    $refusal = $null
    $result = $null
    try {
        $result = Invoke-RestMethod @call
    }
    catch {
        $err = $_
        $facts = Get-P20AdoErrorFacts $err
        # The body is what the service said; the exception's own message is the
        # host's wording of the status, and is not quoted.
        if ($facts.Status -ne 0) { $refusal = Get-P20AdoRefusal -Status $facts.Status -Body $facts.Body -What $What -Org $Org }
        if (-not $refusal) { throw $err }
    }
    if (-not $refusal -and $result -is [string]) {
        $refusal = Get-P20AdoRefusal -Status 200 -Body $result -What $What -Org $Org
    }
    if ($refusal -and $NoExit) { throw "$($refusal.Message) $($refusal.Hint)" }
    if ($refusal) {
        Write-CliError -Message $refusal.Message -Hint $refusal.Hint
        exit 2  # stated refusal -- see AGENTS.md, "The refusal contract"
    }
    return $result
}
