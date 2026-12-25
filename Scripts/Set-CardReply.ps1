<#
.SYNOPSIS
    Fills a thread's `Reply:` slot in a card. Dot-source it.

.DESCRIPTION
    Not a command. GetPRComments writes one block per comment under
    `### Comment N (Thread T)`, each with an empty `Reply:` slot and a
    `Status:` line. ReplyPR posted to ADO and stopped, so the slot stayed
    empty and the reply lived only in the tracker -- the card stopped being the
    record from the other end.

    GetPRComments also writes an empty `Posted:` line under each `Reply:`. A
    block is UNPOSTED while that line is empty -- its `Reply:` may already hold
    a reply drafted in the file -- and a block with no `Posted:` line (a card
    from before) is unposted only while its `Reply:` is empty.

    Set-P20CardReply fills the FIRST unposted block of the thread (a thread can
    have several comments, one per round, each numbered on the card) -- or, with
    -Comment, exactly the block of that number: the
    `Reply:` slot, the `Posted:` line -- inserted under the slot when an older
    card has none -- and, when asked, the block's `Status:` line. Through
    Write-CardText: the file keeps its line endings, no BOM.
    Get-P20CardReplyState says, before anything is posted, which block that
    would be, what it already holds, or the day an earlier post was recorded.

.NOTES
    PowerShell 5.1 compatible (ASCII dashes only).
#>

. (Join-Path $PSScriptRoot 'Write-CardText.ps1')

. (Join-Path $PSScriptRoot 'Get-Consts.ps1')

function Get-P20CardThreadBlocks {
    <#
        Each block of the thread, as an object over the card's LF-normalised
        lines: its heading index, its end (the next heading or rule), the
        `Reply:` and `Posted:` line indexes (-1 when absent) and their values.
    #>
    param(
        [Parameter(Mandatory = $true)][AllowEmptyString()][AllowEmptyCollection()][System.Collections.Generic.List[string]]$Lines,
        [Parameter(Mandatory = $true)][long]$ThreadId
    )
    $postedToken = [regex]::Escape((Get-P20Consts).tokens.posted)
    $heading = '^###\s+Comment\s+([0-9]+)\s+\(Thread\s+' + [regex]::Escape([string]$ThreadId) + '\)\s*$'
    $found = @()
    for ($i = 0; $i -lt $Lines.Count; $i++) {
        if ($Lines[$i] -notmatch $heading) { continue }
        $number = [int]$Matches[1]
        # The block runs to the next heading or rule.
        $end = $Lines.Count
        for ($j = $i + 1; $j -lt $Lines.Count; $j++) { if ($Lines[$j] -match '^(###\s|---\s*$|## )') { $end = $j; break } }
        $reply = -1
        $posted = -1
        for ($j = $i + 1; $j -lt $end; $j++) {
            if ($reply -lt 0 -and $Lines[$j] -match '^Reply:') { $reply = $j }
            elseif ($posted -lt 0 -and $Lines[$j] -match ('^' + $postedToken)) { $posted = $j }
        }
        $replyText = ''
        $postedText = ''
        if ($reply -ge 0) { $replyText = ($Lines[$reply] -replace '^Reply:', '').Trim() }
        if ($posted -ge 0) { $postedText = ($Lines[$posted] -replace ('^' + $postedToken), '').Trim() }
        $found += [pscustomobject]@{
            Number = $number; Heading = $i; End = $end; Reply = $reply; Posted = $posted
            ReplyText = $replyText; PostedText = $postedText
            # Unposted: a Posted: line decides alone; without one, an empty Reply: slot.
            Open = ($reply -ge 0) -and $(if ($posted -ge 0) { $postedText -eq '' } else { $replyText -eq '' })
        }
        $i = $end - 1
    }
    return $found
}

function Select-P20CardReplyBlock {
    <#
        Which of a thread's unposted blocks a reply belongs to: the one -Comment
        names when it is given (and $null when that one is posted already);
        otherwise the one whose
        drafted Reply: equals the reply (trimmed), else the first with an empty
        Reply: slot, else the first unposted. $null when none is unposted.
    #>
    param(
        [AllowEmptyCollection()][object[]]$Blocks = @(),
        [AllowEmptyString()][string]$Reply = '',
        # A comment number names its block exactly; 0 leaves the choice to the rules below.
        [int]$Comment = 0
    )
    $open = @($Blocks | Where-Object { $_.Open })
    if ($open.Count -eq 0) { return $null }
    if ($Comment -gt 0) {
        $named = @($open | Where-Object { $_.Number -eq $Comment })
        if ($named.Count -gt 0) { return $named[0] }
        return $null
    }
    $oneLine = ($Reply -replace "\r?\n", ' ').Trim()
    if ($oneLine) {
        $same = @($open | Where-Object { $_.ReplyText -ceq $oneLine })
        if ($same.Count -gt 0) { return $same[0] }
    }
    $empty = @($open | Where-Object { $_.ReplyText -eq '' })
    if ($empty.Count -gt 0) { return $empty[0] }
    return $open[0]
}

function Test-P20CardComment {
    <#
        Whether a card holds `### Comment N (Thread T)` for this pair: 'ok',
        'missing' (no block numbered N) or 'otherThread' (Thread names the
        thread block N belongs to). A card that cannot be read is 'missing'.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][long]$ThreadId,
        [Parameter(Mandatory = $true)][int]$Comment
    )
    $none = [pscustomobject]@{ Result = 'missing'; Thread = ''; HasReply = $false }
    if (-not (Test-Path -LiteralPath $Path)) { return $none }
    $text = [System.IO.File]::ReadAllText($Path) -replace "`r`n", "`n"
    $all = @($text -split "`n")
    for ($i = 0; $i -lt $all.Count; $i++) {
        if ($all[$i] -match '^###\s+Comment\s+([0-9]+)\s+\(Thread\s+([0-9]+)\)\s*$' -and [int]$Matches[1] -eq $Comment) {
            $thread = $Matches[2]
            if ([long]$thread -ne $ThreadId) { return [pscustomobject]@{ Result = 'otherThread'; Thread = $thread; HasReply = $false } }
            $has = $false
            for ($j = $i + 1; $j -lt $all.Count -and $all[$j] -notmatch '^(###\s|---\s*$|## )'; $j++) { if ($all[$j] -match '^Reply:') { $has = $true; break } }
            return [pscustomobject]@{ Result = 'ok'; Thread = [string]$ThreadId; HasReply = $has }
        }
    }
    return $none
}

function Get-P20CardReplyState {
    <#
        What a post to this thread would meet, before anything is sent:
        State 'open' (Reply is the draft the block already holds, '' when none),
        'posted' (PostedDate is what an earlier post recorded) or 'none' (no
        block, or no unposted one, and nothing recorded).
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][long]$ThreadId,
        [int]$Comment = 0
    )
    $none = [pscustomobject]@{ State = 'none'; Reply = ''; PostedDate = '' }
    if (-not (Test-Path -LiteralPath $Path)) { return $none }
    $text = [System.IO.File]::ReadAllText($Path) -replace "`r`n", "`n"
    $lines = [System.Collections.Generic.List[string]]($text -split "`n")
    $blocks = @(Get-P20CardThreadBlocks -Lines $lines -ThreadId $ThreadId)
    if ($Comment -gt 0) { $blocks = @($blocks | Where-Object { $_.Number -eq $Comment }) }
    $open = @($blocks | Where-Object { $_.Open })
    if ($open.Count -gt 0) {
        $drafted = @($open | Where-Object { $_.ReplyText -ne '' })
        $draft = ''
        if ($drafted.Count -gt 0) { $draft = $drafted[0].ReplyText }
        return [pscustomobject]@{ State = 'open'; Reply = $draft; PostedDate = '' }
    }
    $done = @($blocks | Where-Object { $_.Posted -ge 0 -and $_.PostedText -ne '' })
    if ($done.Count -gt 0) { return [pscustomobject]@{ State = 'posted'; Reply = ''; PostedDate = $done[$done.Count - 1].PostedText } }
    return $none
}

function Set-P20CardReply {
    <#
        Returns $true when the card was written, $false when the thread has no
        block or no unposted one (the caller says so; it is not a failure).
        -PostedDate is the day to record, yyyy-MM-dd, as the card's other
        stamps are dated; unset, it is today.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        # A [long]: a GitHub thread id is past the 32-bit range.
        [Parameter(Mandatory = $true)][long]$ThreadId,
        [Parameter(Mandatory = $true)][string]$Reply,
        [string]$Status = '',
        [string]$PostedDate = '',
        [int]$Comment = 0
    )
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    if (-not $PostedDate) { $PostedDate = (Get-Date).ToString('yyyy-MM-dd') }
    $postedToken = (Get-P20Consts).tokens.posted
    $text = [System.IO.File]::ReadAllText($Path) -replace "`r`n", "`n"
    $lines = [System.Collections.Generic.List[string]]($text -split "`n")
    $oneLine = ($Reply -replace "\r?\n", ' ').Trim()
    $block = Select-P20CardReplyBlock -Blocks @(Get-P20CardThreadBlocks -Lines $lines -ThreadId $ThreadId) -Reply $Reply -Comment $Comment
    if (-not $block) { return $false }   # answered already, or no such thread
    if ($Status) {
        for ($j = $block.Heading + 1; $j -lt $block.End; $j++) { if ($lines[$j] -match '^Status:\s') { $lines[$j] = "Status: $Status"; break } }
    }
    $lines[$block.Reply] = "Reply: $oneLine"
    if ($block.Posted -ge 0) { $lines[$block.Posted] = "$postedToken $PostedDate" }
    else { $lines.Insert($block.Reply + 1, "$postedToken $PostedDate") }
    Write-CardText -Path $Path -Content (($lines -join "`n"))
    return $true
}
