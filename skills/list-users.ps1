$ErrorActionPreference = "Stop"
$AppId     = "cli_aa8ec67541f85be9"
$AppSecret = "yay3ChMUy7KCiqjDyEUs8cjXRoZYl1EU"
$BaseUrl   = "https://open.feishu.cn/open-apis"

$body = @{app_id=$AppId; app_secret=$AppSecret} | ConvertTo-Json
$authResp = Invoke-RestMethod -Uri "$BaseUrl/auth/v3/tenant_access_token/internal" -Method Post -Body $body -ContentType "application/json"
$token = $authResp.tenant_access_token
$headers = @{Authorization="Bearer $token"; "Content-Type"="application/json"}

$scopeResp = Invoke-RestMethod -Uri "$BaseUrl/contact/v3/scopes" -Method Get -Headers $headers
$uidList = $scopeResp.data.user_ids

Write-Host "Total users: $($uidList.Count)"
Write-Host ""
foreach ($openId in $uidList) {
    try {
        $userResp = Invoke-RestMethod -Uri "$BaseUrl/contact/v3/users/$openId" -Method Get -Headers $headers
        $u = $userResp.data.user
        Write-Host "  $($u.name) | open_id: $openId | emp_id: $($u.user_id)"
    } catch {
        Write-Host "  ERROR: $openId - $($_.Exception.Message)"
    }
}
