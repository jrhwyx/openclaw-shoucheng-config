<#
.SYNOPSIS
    Select an item from a ComboBox, ListBox, or DataGrid row.
.PARAMETER ControlName
    Name/AutomationId of the combo/list control.
.PARAMETER ItemText
    Text of the item to select (substring match, case-insensitive).
.PARAMETER ExpandFirst
    Expand the combo before selecting (default true).
#>

param(
    [string]$WindowTitle,
    [string]$ProcessName,
    [Parameter(Mandatory=$true)] [string]$ControlName,
    [Parameter(Mandatory=$true)] [string]$ItemText,
    [switch]$ExpandFirst = $true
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
if (-not $target) { Write-Error "Window not found"; exit 1 }

# Find the combo/list control
$all = $target.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
$found = $null
foreach ($ctrl in $all) {
    if (($ctrl.Current.Name -eq $ControlName -or $ctrl.Current.AutomationId -eq $ControlName) -and $ctrl.Current.IsEnabled) {
        $found = $ctrl
        break
    }
}

if (-not $found) {
    Write-Error "Control '$ControlName' not found"
    exit 1
}

Write-Host "Selecting '$ItemText' in '$($found.Current.Name)' (Type=$($found.Current.ControlType.ProgrammaticName))"

# Expand the combo first if it supports ExpandCollapsePattern
if ($ExpandFirst) {
    $ecPattern = $null
    try { $ecPattern = $found.GetCurrentPattern([System.Windows.Automation.ExpandCollapsePattern]::Pattern) } catch {}
    if ($ecPattern) {
        try { $ecPattern.Expand() } catch {}
        Start-Sleep -Milliseconds 300
    }
}

# Try ValuePattern for editable combos
$valuePattern = $null
try { $valuePattern = $found.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern) } catch {}
if ($valuePattern) {
    $found.SetFocus()
    Start-Sleep -Milliseconds 100
    try { $valuePattern.SetValue($ItemText) } catch {
        # Some combos don't allow SetValue, use SendKeys
        [System.Windows.Forms.SendKeys]::SendWait($ItemText)
    }
    Start-Sleep -Milliseconds 200
    [System.Windows.Forms.SendKeys]::SendWait("{ENTER}")
    Write-Host "Selected via ValuePattern/SetValue"
    exit 0
}

# Find and select the item in the list
$items = $found.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
$item = $null
foreach ($i in $items) {
    if ($i.Current.Name -like "*$ItemText*" -and $i.Current.IsEnabled) {
        $item = $i
        break
    }
}

if ($item) {
    $selPattern = $null
    try { $selPattern = $item.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern) } catch {}
    if ($selPattern) {
        $selPattern.Select()
        Write-Host "Selected via SelectionItemPattern"
        exit 0
    }
    # Fallback: click the item
    $item.SetFocus()
    Start-Sleep -Milliseconds 50
    $invokePattern = $null
    try { $invokePattern = $item.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern) } catch {}
    if ($invokePattern) { $invokePattern.Invoke() }
    Write-Host "Selected via click"
    exit 0
}

# Last resort: focus + type
$found.SetFocus()
Start-Sleep -Milliseconds 100
[System.Windows.Forms.SendKeys]::SendWait($ItemText)
Start-Sleep -Milliseconds 200
Write-Host "Typed item text as fallback"
