<#
.SYNOPSIS
    Click a button or invoke a control found by criteria.
.PARAMETER ControlType
    Button (default), MenuItem, TabItem, Hyperlink, ListItem, TreeItem, etc.
.PARAMETER ControlName
    Name, AutomationId, or ClassName to match.
.PARAMETER X / Y
    Coordinates relative to parent window (for non-standard controls).
#>

param(
    [string]$WindowTitle,
    [string]$ProcessName,
    [Parameter(Mandatory=$true)] [string]$ControlName,
    [string]$ControlType = "Button",
    [int]$X = -1,
    [int]$Y = -1
)

Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes
Add-Type -AssemblyName System.Windows.Forms

function Get-TargetWindow {
    $root = [System.Windows.Automation.AutomationElement]::RootElement
    $cond = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
        [System.Windows.Automation.ControlType]::Window
    )
    $windows = $root.FindAll([System.Windows.Automation.TreeScope]::Children, $cond)
    foreach ($win in $windows) {
        $match = $true
        if ($WindowTitle -and $win.Current.Name -notlike "*$WindowTitle*") { $match = $false }
        if ($ProcessName) {
            $proc = Get-Process -Id $win.Current.ProcessId -ErrorAction SilentlyContinue
            if (-not $proc -or $proc.ProcessName -notlike "*$ProcessName*") { $match = $false }
        }
        if ($match) { return $win }
    }
    return $null
}

$target = Get-TargetWindow
if (-not $target) {
    Write-Error "Window not found"
    exit 1
}

# Find control by Name / AutomationId / ClassName
$all = $target.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
$found = $null
foreach ($ctrl in $all) {
    if (($ctrl.Current.Name -eq $ControlName -or $ctrl.Current.AutomationId -eq $ControlName -or $ctrl.Current.ClassName -eq $ControlName) -and $ctrl.Current.IsEnabled) {
        if (-not $ControlType -or $ctrl.Current.ControlType.ProgrammaticName -like "*$ControlType*") {
            $found = $ctrl
            break
        }
    }
}

if (-not $found) {
    # Broader: substring match on Name
    foreach ($ctrl in $all) {
        if ($ctrl.Current.Name -like "*$ControlName*" -and $ctrl.Current.IsEnabled) {
            $found = $ctrl
            break
        }
    }
}

if (-not $found) {
    Write-Error "Control '$ControlName' not found"
    exit 1
}

Write-Host "Clicking: Name='$($found.Current.Name)' Type=$($found.Current.ControlType.ProgrammaticName)"

# Try InvokePattern first
$invokePattern = $null
try { $invokePattern = $found.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern) } catch {}
if ($invokePattern) {
    $invokePattern.Invoke()
    Write-Host "Clicked via InvokePattern"
    exit 0
}

# Try TogglePattern
$togglePattern = $null
try { $togglePattern = $found.GetCurrentPattern([System.Windows.Automation.TogglePattern]::Pattern) } catch {}
if ($togglePattern) {
    $togglePattern.Toggle()
    Write-Host "Clicked via TogglePattern"
    exit 0
}

# Try SelectionItemPattern
$selPattern = $null
try { $selPattern = $found.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern) } catch {}
if ($selPattern) {
    $selPattern.Select()
    Write-Host "Clicked via SelectionItemPattern"
    exit 0
}

# Fallback: click at control center via mouse event
$found.SetFocus()
Start-Sleep -Milliseconds 50

$rect = $found.Current.BoundingRectangle
if ($X -lt 0) { $X = [int]($rect.Left + $rect.Width / 2) }
if ($Y -lt 0) { $Y = [int]($rect.Top + $rect.Height / 2) }

[System.Windows.Forms.Cursor]::Position = New-Object System.Drawing.Point($X, $Y)
Start-Sleep -Milliseconds 50

$sig = @'
[DllImport("user32.dll")] public static extern void mouse_event(uint dwFlags, uint dx, uint dy, uint dwData, int dwExtraInfo);
'@
Add-Type -MemberDefinition $sig -Name "MouseOps" -Namespace "Win32"
[Win32.MouseOps]::mouse_event(0x0002, 0, 0, 0, 0)  # LEFTDOWN
Start-Sleep -Milliseconds 30
[Win32.MouseOps]::mouse_event(0x0004, 0, 0, 0, 0)  # LEFTUP
Write-Host "Clicked via mouse at ($X, $Y)"
