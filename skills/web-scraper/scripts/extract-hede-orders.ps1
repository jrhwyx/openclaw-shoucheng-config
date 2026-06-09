<#
    Extract purchase order data from 湖北和德 SRM platform for RPA workflow.
    Output: JSON with bomCode, poAbNum, poDate for each order line.
#>
param(
    [string]$Username = "D0113",
    [string]$Password = "HBSCgykj999",
    [string]$BaseUrl = "http://27.28.240.13:8099/hedekeji",
    [string]$OutputFile = "$env:TEMP\hede-orders.json"
)

$ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/130.0.0.0'
$session = New-Object Microsoft.PowerShell.Commands.WebRequestSession

# === Login ===
Write-Host "[1/3] Logging in..."
try {
    $loginResp = Invoke-WebRequest -Uri "$BaseUrl/a/login" -Method POST `
        -Body "username=$Username&password=$Password&userType=1" `
        -WebSession $session -Headers @{'User-Agent'=$ua} `
        -TimeoutSec 60 -UseBasicParsing -MaximumRedirection 3
} catch {
    Write-Error "Login failed: $($_.Exception.Message)"
    exit 1
}

Write-Host "  Logged in, content length: $($loginResp.Content.Length)"

# Verify login success (login page is ~8KB, main page is ~29KB)
if ($loginResp.Content.Length -lt 10000) {
    Write-Error "Login failed - still on login page (check credentials)"
    exit 1
}

# === Fetch order data ===
Write-Host "[2/3] Fetching order data..."
try {
    $dataResp = Invoke-WebRequest -Uri "$BaseUrl/a/order/purchaseOrder/splitListData" `
        -WebSession $session -TimeoutSec 15 -UseBasicParsing
} catch {
    Write-Error "Data fetch failed: $($_.Exception.Message)"
    exit 1
}

$data = $dataResp.Content | ConvertFrom-Json
Write-Host "  Found $($data.count) order lines"

# === Extract key fields ===
Write-Host "[3/3] Extracting delivery data..."
$orders = @()
foreach ($item in $data.list) {
    $orders += @{
        bomCode       = $item.bomCode
        bomDesc       = $item.bomDesc
        poAbNum       = $item.poAbNum
        poDate        = $item.poDate
        poCode        = $item.poCode
        specification = if ($item.specification) { $item.specification } else { '' }
        unit          = if ($item.meunitDesc) { $item.meunitDesc } else { '' }
    }
}

$result = @{
    extractedAt = (Get-Date -Format 'yyyy-MM-ddTHH:mm:sszzz')
    count       = $orders.Count
    orders      = $orders
}

$result | ConvertTo-Json -Depth 3 | Out-File $OutputFile -Encoding utf8
Write-Host "  Output: $OutputFile"
foreach ($o in $orders) {
    Write-Host "  $($o.bomCode) | qty=$($o.poAbNum) | date=$($o.poDate) | $($o.specification)"
}
Write-Host "Done."

