<#
    Feishu Attendance Query
    Usage:
      .\feishu-attendance.ps1 -DateFrom "20260601" -DateTo "20260608"
      .\feishu-attendance.ps1 -DateFrom "20260608"
      .\feishu-attendance.ps1 -DateFrom "20260601" -DateTo "20260608" -Approvals
      .\feishu-attendance.ps1 -DateFrom "20260601" -DateTo "20260608" -Flows
      .\feishu-attendance.ps1 -DateFrom "20260601" -DateTo "20260608" -Stats
      .\feishu-attendance.ps1 -DateFrom "20260601" -DateTo "20260608" -All
#>
param(
    [Parameter(Mandatory=$true)][string]$DateFrom,
    [string]$DateTo,
    [string]$UserIds,
    [switch]$Tasks,
    [switch]$Flows,
    [switch]$Approvals,
    [switch]$All
)

$ErrorActionPreference = "Stop"

$AppId     = "cli_aa8ec67541f85be9"
$AppSecret = "yay3ChMUy7KCiqjDyEUs8cjXRoZYl1EU"
$BaseUrl   = "https://open.feishu.cn/open-apis"

# Get Token
$body = @{app_id=$AppId; app_secret=$AppSecret} | ConvertTo-Json
$authResp = Invoke-RestMethod -Uri "$BaseUrl/auth/v3/tenant_access_token/internal" -Method Post -Body $body -ContentType "application/json"
$token = $authResp.tenant_access_token
$headers = @{Authorization="Bearer $token"; "Content-Type"="application/json"}

if (-not $DateTo) { $DateTo = $DateFrom }
if ($All) { $Tasks = $true; $Flows = $true; $Approvals = $true }
if (-not $Tasks -and -not $Flows -and -not $Approvals) {
    $Tasks = $true; $Approvals = $true
}

# Get user IDs (open_id format from scopes)
$uidList = @()
if ($UserIds) {
    $uidList = $UserIds -split ',' | ForEach-Object { $_.Trim() }
} else {
    $scopeResp = Invoke-RestMethod -Uri "$BaseUrl/contact/v3/scopes" -Method Get -Headers $headers
    $uidList = $scopeResp.data.user_ids
}

# User info lookup: open_id -> name and open_id -> employee_id
$userNames = @{}
$openToEmp = @{}
$empToOpen = @{}

foreach ($openId in $uidList) {
    try {
        $userResp = Invoke-RestMethod -Uri "$BaseUrl/contact/v3/users/$openId" -Method Get -Headers $headers
        $u = $userResp.data.user
        $userNames[$openId] = $u.name
        $empId = $u.user_id
        if ($empId) {
            $openToEmp[$openId] = $empId
            $empToOpen[$empId] = $openId
        }
    } catch {
        if (-not $userNames[$openId]) { $userNames[$openId] = $openId }
    }
}

function Get-UserName($id) {
    if ($userNames[$id]) { return $userNames[$id] }
    $openId = $empToOpen[$id]
    if ($openId -and $userNames[$openId]) { return $userNames[$openId] }
    return $id
}

# ── Approvals ──
if ($Approvals) {
    Write-Host ""
    Write-Host "========== Approvals ($DateFrom - $DateTo) =========="

    $appBody = @{
        user_ids = $uidList
        check_date_from = $DateFrom
        check_date_to = $DateTo
        page_size = 50
    } | ConvertTo-Json -Depth 3

    $appResp = Invoke-RestMethod -Uri "$BaseUrl/attendance/v1/user_approvals/query?employee_type=open_id" -Method Post -Body $appBody -Headers $headers
    if ($appResp.code -eq 0) {
        $items = $appResp.data.approvals
        if ($items.Count -eq 0) {
            Write-Host "  (no records)"
        } else {
            $typeMap = @{leave="leave"; overtime="overtime"; out="out"; trip="trip"}
            foreach ($a in $items) {
                $name = Get-UserName $a.user_id
                $tn = if ($typeMap[$a.approval_type]) { $typeMap[$a.approval_type] } else { $a.approval_type }
                Write-Host "  $name | $tn | $($a.start_time) - $($a.end_time) | $($a.duration) | $($a.approval_status)"
            }
        }
    } else {
        Write-Host "Approval query failed: code=$($appResp.code) msg=$($appResp.msg)"
    }
}

# ── Flows ──
if ($Flows) {
    Write-Host ""
    Write-Host "========== Clock Records ($DateFrom - $DateTo) =========="

    $empIds = @()
    foreach ($openId in $uidList) {
        $eid = $openToEmp[$openId]
        if ($eid) { $empIds += $eid }
    }

    $fromDate = [DateTime]::ParseExact($DateFrom, "yyyyMMdd", $null)
    $toDate = [DateTime]::ParseExact($DateTo, "yyyyMMdd", $null)
    $fromTime = ([DateTimeOffset]$fromDate).ToUnixTimeSeconds()
    $toTime = ([DateTimeOffset]$toDate.AddDays(1).AddSeconds(-1)).ToUnixTimeSeconds()

    $flowBody = @{
        user_ids = $empIds
        check_time_from = [string]$fromTime
        check_time_to = [string]$toTime
        page_size = 100
    } | ConvertTo-Json -Depth 3

    $flowResp = Invoke-RestMethod -Uri "$BaseUrl/attendance/v1/user_flows/query?employee_type=employee_id" -Method Post -Body $flowBody -Headers $headers
    if ($flowResp.code -eq 0) {
        $grouped = $flowResp.data.user_flows | Group-Object user_id
        foreach ($g in $grouped) {
            $name = Get-UserName $g.Name
            Write-Host ""
            Write-Host "[$name]"
            foreach ($f in $g.Group | Sort-Object check_time) {
                $time = [DateTimeOffset]::FromUnixTimeSeconds([long]$f.check_time).LocalDateTime.ToString("yyyy-MM-dd HH:mm:ss")
                $loc = if ($f.location_name) { $f.location_name } else { "unknown" }
                Write-Host "  $time ($loc)"
            }
        }
        if ($grouped.Count -eq 0) {
            Write-Host "  (no records)"
        }
    } else {
        Write-Host "Flow query failed: code=$($flowResp.code) msg=$($flowResp.msg)"
    }
}

# ── Tasks (daily attendance results) ──
if ($Tasks) {
    Write-Host ""
    Write-Host "========== Daily Attendance ($DateFrom - $DateTo) =========="

    $empIds = @()
    foreach ($openId in $uidList) {
        $eid = $openToEmp[$openId]
        if ($eid) { $empIds += $eid }
    }

    $tasksBody = @{
        user_ids = $empIds
        check_date_from = $DateFrom
        check_date_to = $DateTo
    } | ConvertTo-Json -Depth 3

    try {
        $tasksResp = Invoke-RestMethod -Uri "$BaseUrl/attendance/v1/user_tasks/query?employee_type=employee_id" -Method Post -Body $tasksBody -Headers $headers
        if ($tasksResp.code -eq 0) {
            $results = $tasksResp.data.user_task_results
            if ($results.Count -eq 0) {
                Write-Host "  (no records)"
            } else {
                foreach ($r in $results) {
                    $name = if ($r.employee_name) { $r.employee_name } else { Get-UserName $r.user_id }
                    $day = $r.day
                    $inLine = ""
                    $outLine = ""
                    if ($r.records -and $r.records.Count -gt 0) {
                        $rec = $r.records[0]
                        $inResult = $rec.check_in_result
                        $outResult = $rec.check_out_result
                        $inSupp = $rec.check_in_result_supplement
                        $outSupp = $rec.check_out_result_supplement

                        # Build IN line
                        if ($inResult -eq "NoNeedCheck") {
                            $reason = if ($inSupp -and $inSupp -ne "None") { $inSupp } else { "NoNeedCheck" }
                            $inLine = "NoNeedCheck($reason)"
                        } elseif ($inResult -eq "Normal") {
                            if ($rec.check_in_record -and $rec.check_in_record.check_time) {
                                $ts = [long]$rec.check_in_record.check_time
                                $t = [DateTimeOffset]::FromUnixTimeSeconds($ts).LocalDateTime.ToString("HH:mm")
                                $inLine = "Normal $t"
                            } else {
                                $inLine = "Normal (NoNeedCheck group)"
                            }
                        } elseif ($inResult -eq "Lack") {
                            $inLine = "Lack"
                        } elseif ($inResult -eq "Late") {
                            if ($rec.check_in_record -and $rec.check_in_record.check_time) {
                                $ts = [long]$rec.check_in_record.check_time
                                $t = [DateTimeOffset]::FromUnixTimeSeconds($ts).LocalDateTime.ToString("HH:mm")
                                $inLine = "Late $t"
                            } else {
                                $inLine = "Late"
                            }
                        } elseif ($inResult -eq "Early") {
                            $inLine = "Early"
                        } else {
                            $inLine = $inResult
                        }

                        # Build OUT line
                        if ($outResult -eq "NoNeedCheck") {
                            $reason = if ($outSupp -and $outSupp -ne "None") { $outSupp } else { "NoNeedCheck" }
                            $outLine = "NoNeedCheck($reason)"
                        } elseif ($outResult -eq "Normal") {
                            if ($rec.check_out_record -and $rec.check_out_record.check_time) {
                                $ts = [long]$rec.check_out_record.check_time
                                $t = [DateTimeOffset]::FromUnixTimeSeconds($ts).LocalDateTime.ToString("HH:mm")
                                $outLine = "Normal $t"
                            } else {
                                $outLine = "Normal"
                            }
                        } elseif ($outResult -eq "Lack") {
                            $outLine = "Lack"
                        } elseif ($outResult -eq "Todo") {
                            if ($rec.check_out_shift_time) {
                                $ts = [long]$rec.check_out_shift_time
                                $t = [DateTimeOffset]::FromUnixTimeSeconds($ts).LocalDateTime.ToString("HH:mm")
                                $outLine = "Todo(scheduled $t)"
                            } else {
                                $outLine = "Todo"
                            }
                        } else {
                            $outLine = $outResult
                        }
                    }
                    Write-Host "  $name | $day | IN: $inLine | OUT: $outLine"
                }
            }
        } else {
            Write-Host "Task query failed: code=$($tasksResp.code) msg=$($tasksResp.msg)"
        }
    } catch {
        Write-Host "Task query error: $($_.Exception.Message.Substring(0, [Math]::Min(200, $_.Exception.Message.Length)))"
    }
}
