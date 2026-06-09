<#
    湖北和德 RPA 工作流：
    1. 从供应商平台提取物料编码、订单数量、要求交期
    2. 打开速达天耀V5.NET
    3. 导航到 业务→销售业务→销售订单
    4. 填入客户、发货时间、货品名称、数量
    5. 打印并保存单据
#>
param(
    [string]$SudaPath = "C:\Program Files (x86)\SuperData\速达天耀V5.NET\SDERPClient.exe",
    [int]$StepDelayMs = 800
)

$ErrorActionPreference = "Stop"
$extractedFile = "$env:TEMP\hede-orders.json"
$wshell = New-Object -ComObject WScript.Shell

Add-Type -AssemblyName System.Windows.Forms
Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class WinOp {
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
}
"@

function Send-Keys([string]$keys, [int]$delayMs = $StepDelayMs) {
    Write-Host "  Keys: $keys"
    [System.Windows.Forms.SendKeys]::SendWait($keys)
    Start-Sleep -Milliseconds $delayMs
}

function Activate-Suda {
    $proc = Get-Process -Name "SDERPClient" -ErrorAction SilentlyContinue
    if ($proc) {
        $h = $proc.MainWindowHandle
        if ([WinOp]::IsIconic($h)) { [WinOp]::ShowWindow($h, 9); Start-Sleep 300 }
        [WinOp]::SetForegroundWindow($h)
        Start-Sleep 500
        Write-Host "速达已激活: $($proc.MainWindowTitle)"
        return $true
    }
    return $false
}

# ====================================================================
# STEP 1: Extract web data
# ====================================================================
Write-Host "========== STEP 1: 提取供应商平台数据 =========="
$extractScript = "C:\Users\33693\.openclaw\skills\web-scraper\scripts\extract-hede-orders.ps1"
if (Test-Path $extractScript) {
    & $extractScript
} else {
    Write-Error "提取脚本不存在: $extractScript"
    exit 1
}

if (-not (Test-Path $extractedFile)) {
    Write-Error "数据文件未生成: $extractedFile"
    exit 1
}
$orderData = Get-Content $extractedFile -Raw -Encoding utf8 | ConvertFrom-Json
Write-Host "已加载 $($orderData.count) 条订单数据"

# ====================================================================
# STEP 2: Launch/Activate 速达
# ====================================================================
Write-Host ""
Write-Host "========== STEP 2: 启动/激活速达 =========="
$alreadyRunning = Activate-Suda
if (-not $alreadyRunning) {
    Write-Host "启动速达..."
    Start-Process -FilePath $SudaPath
    Start-Sleep 25
    Activate-Suda | Out-Null
    Start-Sleep 1
    # Login only for fresh launch
    Write-Host "  发送登录 Alt+A..."
    $wshell.SendKeys("%a")
    Start-Sleep 3
    Write-Host "  再次发送 Alt+A..."
    $wshell.SendKeys("%a")
    Start-Sleep 3
} else {
    Write-Host "速达已在运行，跳过登录"
    Start-Sleep 1
}
Write-Host "等待主界面就绪..."
Start-Sleep 4

# ====================================================================
# STEP 3: Navigate to 业务→销售业务→销售订单
# ====================================================================
Write-Host ""
Write-Host "========== STEP 3: 导航到销售订单 =========="
Write-Host "打开菜单: 业务 → 销售业务 → 销售订单"

# Close any existing sub-windows first (Escape)
Send-Keys "{ESC}" 500
Send-Keys "{ESC}" 500

# Alt+J = 业务 → S = 销售业务 → O = 销售订单
Write-Host "  Alt+J → S → O"
Send-Keys "%j" 800           # Alt+J = 业务
Send-Keys "s" 500            # S = 销售业务
Send-Keys "o" 1500           # O = 销售订单

Write-Host "等待销售订单窗口打开..."
Start-Sleep 4

# ====================================================================
# STEP 4: Fill sales order form
# Tab order per user:
#   1.客户 2.结算方式 3.有效期至 4.发货时间 5.预收金额 6.摘要 7.省略号
#   8.部门 9.业务员 10.项目 11.主界面 12.货品编码 13.货品名称 14.规格
#   15.单位 16.数量 17.发货日期 18.客户货品编码 19.备注
# ====================================================================
Write-Host ""
Write-Host "========== STEP 4: 填写销售订单 =========="

# 4a. 客户 (field 1, already focused)
Write-Host "填写客户: 湖北和德工业科技有限公司"
Send-Keys "湖北和德工业科技有限公司" 500
Send-Keys "{ENTER}" 800

# 4b. Tab through: 结算方式(2), 有效期至(3) → fill 发货时间(4)
Write-Host "填写发货时间: $($orderData.orders[0].poDate)"
Send-Keys "{TAB}" 400  # → 2.结算方式
Send-Keys "{TAB}" 400  # → 3.有效期至
Send-Keys $orderData.orders[0].poDate 500  # 4.发货时间
Send-Keys "{ENTER}" 500

# 4c. Tab through: 预收金额(5), 摘要(6), 省略号(7), 部门(8), 业务员(9), 项目(10), 主界面(11)
Write-Host "跳转到货品编码..."
for ($t = 5; $t -le 11; $t++) {
    Send-Keys "{TAB}" 300  # → 5,6,7,8,9,10,11
}

# 4d. Fill product rows
Write-Host "填写货品信息..."
$rowIndex = 0
foreach ($order in $orderData.orders) {
    Write-Host "  行$($rowIndex+1): 物料=$($order.bomCode) 数量=$($order.poAbNum)"

    if ($rowIndex -gt 0) {
        # Down arrow to add a new row in the grid (returns to 12.货品编码)
        Write-Host "  按↓新增行..."
        Send-Keys "{DOWN}" 600
    }

    # Skip 12.货品编码 → fill 13.货品名称 ← 物料编码
    Send-Keys "{TAB}" 300  # → 12.货品编码 (skip)
    Send-Keys $order.bomCode 500  # 13.货品名称
    Send-Keys "{ENTER}" 400

    # Skip 14.规格, 15.单位 → fill 16.数量 ← 订单数量
    Send-Keys "{TAB}" 300  # → 14.规格
    Send-Keys "{TAB}" 300  # → 15.单位
    Send-Keys ([string]$order.poAbNum) 500  # 16.数量
    Send-Keys "{ENTER}" 400

    # 17.发货日期 ← 要求交期
    Send-Keys "{TAB}" 300
    Send-Keys $order.poDate 500
    Send-Keys "{ENTER}" 400

    # Skip 18.客户货品编码 → stop at 19.备注
    Send-Keys "{TAB}" 300  # → 18.客户货品编码
    Send-Keys "{TAB}" 300  # → 19.备注

    $rowIndex++
}

Write-Host "货品信息填写完成"

# 4e. Print & Save: from 备注, Alt+P → Y → Enter → Enter
Write-Host "确认并打印..."
Send-Keys "%p" 1500   # Alt+P = 打印
Send-Keys "y" 1000    # Y = 保存
Send-Keys "{ENTER}" 1000  # Enter = 确认
Send-Keys "{ENTER}" 1000  # Enter = 确认

Write-Host ""
Write-Host "========== 工作流完成 =========="
Write-Host "请检查速达中销售订单是否已生成并打印成功。"