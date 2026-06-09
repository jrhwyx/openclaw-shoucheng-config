<#
.SYNOPSIS
    Fetch a web page and return its HTML content. Supports session/cookie persistence.
.PARAMETER Url
    Target URL.
.PARAMETER SessionFile
    Path to a session file for cookie persistence across requests. If it exists, cookies are loaded.
    If it doesn't exist, cookies from this response will be saved.
.PARAMETER Method
    GET (default) or POST.
.PARAMETER Body
    POST body (for login forms, etc.).
.PARAMETER Headers
    Additional HTTP headers as JSON string, e.g. '{"X-Requested-With":"XMLHttpRequest"}'.
.PARAMETER OutputFile
    Save HTML to file instead of stdout.
.PARAMETER TimeoutSec
    Request timeout (default 30).
#>

param(
    [Parameter(Mandatory=$true)] [string]$Url,
    [string]$SessionFile,
    [string]$Method = "GET",
    [string]$Body,
    [string]$Headers,
    [string]$OutputFile,
    [int]$TimeoutSec = 30
)

# Build session
$session = New-Object Microsoft.PowerShell.Commands.WebRequestSession

if ($SessionFile -and (Test-Path $SessionFile)) {
    try {
        $loaded = Get-Content $SessionFile -Raw -Encoding utf8 | ConvertFrom-Json
        if ($loaded.Cookies) {
            foreach ($c in $loaded.Cookies) {
                $cookie = New-Object System.Net.Cookie($c.Name, $c.Value, $c.Path, $c.Domain)
                $session.Cookies.Add($cookie)
            }
        }
        if ($loaded.Headers) {
            foreach ($h in $loaded.Headers.PSObject.Properties) {
                $session.Headers[$h.Name] = $h.Value
            }
        }
        Write-Host "Loaded session: $($loaded.Cookies.Count) cookies"
    } catch {
        Write-Host "Warning: Could not load session file, starting fresh"
    }
}

# Build headers
$headersHash = @{}
if ($Headers) {
    try {
        $headersObj = $Headers | ConvertFrom-Json
        foreach ($prop in $headersObj.PSObject.Properties) {
            $headersHash[$prop.Name] = $prop.Value
        }
    } catch {
        Write-Host "Warning: Could not parse headers JSON"
    }
}
if (-not $headersHash.ContainsKey("User-Agent")) {
    $headersHash["User-Agent"] = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0.0.0 Safari/537.36"
}

$params = @{
    Uri             = $Url
    Method          = $Method
    WebSession      = $session
    Headers         = $headersHash
    TimeoutSec      = $TimeoutSec
    UseBasicParsing = $true
}

if ($Body -and $Method -eq "POST") {
    $params.Body = $Body
    if (-not $headersHash.ContainsKey("Content-Type")) {
        $params.ContentType = "application/x-www-form-urlencoded"
    }
}

try {
    $response = Invoke-WebRequest @params
} catch {
    Write-Error "Request failed: $_"
    if ($_.Exception.Response) {
        $stream = $_.Exception.Response.GetResponseStream()
        $reader = New-Object System.IO.StreamReader($stream)
        Write-Host $reader.ReadToEnd()
    }
    exit 1
}

# Save session cookies for reuse
if ($SessionFile) {
    $cookies = @()
    foreach ($c in $session.Cookies.GetCookies($Url)) {
        $cookies += @{ Name = $c.Name; Value = $c.Value; Domain = $c.Domain; Path = $c.Path }
    }
    $sessionData = @{ Cookies = $cookies; Headers = $headersHash } | ConvertTo-Json -Compress
    $sessionData | Out-File -FilePath $SessionFile -Encoding utf8
}

$html = $response.Content
if ($OutputFile) {
    $html | Out-File -FilePath $OutputFile -Encoding utf8
    Write-Host "Saved to $OutputFile ($($html.Length) bytes)"
} else {
    Write-Host $html
}
