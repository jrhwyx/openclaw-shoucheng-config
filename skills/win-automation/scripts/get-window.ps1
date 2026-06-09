<#
.SYNOPSIS
    Get/activate a window, bring it to foreground. Returns window info as JSON.
#>

param(
    [string]$WindowTitle,
    [string]$ProcessName,
    [switch]$Activate,
    [switch]$Maximize
)

Add-Type -AssemblyName UIAutomationClient
Add-Type @'
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
[DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hWnd);
'@ -Name "User32" -Namespace "Win32"

$root = [System.Windows.Automation.AutomationElement]::RootElement
$cond = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
    [System.Windows.Automation.ControlType]::Window
)
$windows = $root.FindAll([System.Windows.Automation.TreeScope]::Children, $cond)

$found = @()
foreach ($win in $windows) {
    $name = $win.Current.Name
    if (-not $name) { continue }
    $proc = Get-Process -Id $win.Current.ProcessId -ErrorAction SilentlyContinue
    if (-not $proc) { continue }

    $match = $true
    if ($WindowTitle -and $name -notlike "*$WindowTitle*") { $match = $false }
    if ($ProcessName -and $proc.ProcessName -notlike "*$ProcessName*") { $match = $false }
    if (-not $WindowTitle -and -not $ProcessName) { $match = $true }

    if ($match) {
        $hwnd = $proc.MainWindowHandle
        $found += @{
            Title     = $name
            Process   = $proc.ProcessName
            PID       = $proc.Id
            HWnd      = [int]$hwnd
            IsMinimized = [Win32.User32]::IsIconic($hwnd)
        }
    }
}

if ($found.Count -eq 0) {
    Write-Error "No matching windows found"
    exit 1
}

if ($Activate) {
    $target = $found[0]
    $hwnd = [IntPtr]$target.HWnd
    if ($target.IsMinimized) {
        [Win32.User32]::ShowWindow($hwnd, 9)  # SW_RESTORE
        Start-Sleep -Milliseconds 300
    }
    [Win32.User32]::SetForegroundWindow($hwnd)
    Start-Sleep -Milliseconds 200
    if ($Maximize) {
        [Win32.User32]::ShowWindow($hwnd, 3)  # SW_MAXIMIZE
        Start-Sleep -Milliseconds 200
    }
    Write-Host "Activated: $($target.Title)"
}

$found | ConvertTo-Json -Compress
