<#
.SYNOPSIS
    Extract data from HTML using CSS selector-like patterns or regex.
.PARAMETER Html
    HTML content string or file path (if -FromFile).
.PARAMETER Pattern
    Regex pattern with named groups. Use (?<name>pattern) to name extracted fields.
    Groups are extracted from each match.
.PARAMETER Selector
    Simple CSS selector-like extraction: "tag.class" or "tag#id" or "[attr=value]".
    Returns inner text of matching elements.
.PARAMETER Attribute
    When using Selector, extract this attribute instead of inner text.
.PARAMETER FromFile
    Treat Html parameter as a file path.
#>

param(
    [Parameter(Mandatory=$true)] [string]$Html,
    [string]$Pattern,
    [string]$Selector,
    [string]$Attribute,
    [switch]$FromFile
)

if ($FromFile) {
    if (-not (Test-Path $Html)) { Write-Error "File not found: $Html"; exit 1 }
    $Html = Get-Content $Html -Raw -Encoding utf8
}

$results = @()

if ($Pattern) {
    $matches = [regex]::Matches($Html, $Pattern, [System.Text.RegularExpressions.RegexOptions]::Singleline)
    foreach ($m in $matches) {
        $obj = @{}
        foreach ($name in $m.Groups.Keys) {
            if ($name -ne "0") {
                $obj[$name] = $m.Groups[$name].Value.Trim()
            }
        }
        if ($obj.Count -gt 0) { $results += $obj }
    }
}

if ($Selector) {
    # Parse simple selectors: tag#id, tag.class, [attr=value]
    $tagPattern = ""
    $attrFilter = ""

    if ($Selector -match '^(\w+)#(.+)$') {
        $tagPattern = $matches[1]
        $attrFilter = "id\s*=\s*['`"]" + [regex]::Escape($matches[2]) + "['`"]"
    } elseif ($Selector -match '^(\w+)\.(.+)$') {
        $tagPattern = $matches[1]
        $attrFilter = "class\s*=\s*['`"][^'`"]*" + [regex]::Escape($matches[2]) + "[^'`"]*['`"]"
    } elseif ($Selector -match '^\[(\w+)=(.+)\]$') {
        $tagPattern = "\w+"
        $attrFilter = "$($matches[1])\s*=\s*['`"]" + [regex]::Escape($matches[2]) + "['`"]"
    } else {
        $tagPattern = $Selector
    }

    $elementPattern = "<$tagPattern[^>]*" + $(if ($attrFilter) { $attrFilter } else { "" }) + "[^>]*>(.*?)</$tagPattern>"
    $elMatches = [regex]::Matches($Html, $elementPattern, [System.Text.RegularExpressions.RegexOptions]::Singleline -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)

    foreach ($em in $elMatches) {
        if ($Attribute) {
            if ($em.Value -match "$Attribute\s*=\s*['`"]([^'`"]*)['`"]") {
                $results += @{ value = $matches[1] }
            }
        } else {
            $text = $em.Groups[1].Value -replace '<[^>]+>', ''
            $text = $text -replace '&nbsp;', ' ' -replace '\s+', ' '
            if ($text.Trim()) {
                $results += @{ text = $text.Trim() }
            }
        }
    }
}

if ($results.Count -eq 0) {
    Write-Host "[]"
} else {
    $results | ConvertTo-Json -Compress
}
