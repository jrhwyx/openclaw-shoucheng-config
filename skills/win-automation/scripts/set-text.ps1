<#
.SYNOPSIS
    Set text into an Edit/TextBox control found by criteria.
.PARAMETER WindowTitle / ProcessName
    Target window.
.PARAMETER ControlName
    Name, AutomationId, or ClassName of the target Edit control.
.PARAMETER Text
    Text to set.
.PARAMETER ClearFirst
    Clear existing text before setting (default true).
.PARAMETER Append
    Append instead of replace.
#>

param(
    [string]$WindowTitle,
    [string]$ProcessName,
    [Parameter(Mandatory=$true)] [string]$ControlName,
    [Parameter(Mandatory=$true)] [string]$Text,
    [switch]$ClearFirst = $true,
    [switch]$Append
)

Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

# dot-source find-control logic inline for portability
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

# Search for the Edit control by Name, AutomationId, or ClassName
$editCond = New-Object System.Windows.Automation.PropertyCondition(
    [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
    [System.Windows.Automation.ControlType]::Edit
)

$found = $null
$edits = $target.FindAll([System.Windows.Automation.TreeScope]::Descendants, $editCond)
foreach ($e in $edits) {
    if ($e.Current.Name -eq $ControlName -or $e.Current.AutomationId -eq $ControlName -or $e.Current.ClassName -eq $ControlName) {
        $found = $e
        break
    }
}

# Broader search in case it's not an Edit type
if (-not $found) {
    $edits = $target.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
    foreach ($e in $edits) {
        if ($e.Current.Name -eq $ControlName -or $e.Current.AutomationId -eq $ControlName) {
            if ($e.Current.IsEnabled) {
                $found = $e
                break
            }
        }
    }
}

if (-not $found) {
    Write-Error "Edit control '$ControlName' not found in target window"
    exit 1
}

# Try ValuePattern first (TextBox, RichEdit)
$valuePattern = $null
try { $valuePattern = $found.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern) } catch {}

if ($valuePattern) {
    if ($Append) {
        $current = $valuePattern.Current.Value
        $valuePattern.SetValue($current + $Text)
    } elseif ($ClearFirst) {
        $valuePattern.SetValue($Text)
    } else {
        $valuePattern.SetValue($Text)
    }
    Write-Host "Text set via ValuePattern: '$Text'"
} else {
    # Fallback: try TextPattern or just focus + SendKeys
    $found.SetFocus()
    Start-Sleep -Milliseconds 100
    if ($ClearFirst) {
        [System.Windows.Forms.SendKeys]::SendWait("^a")
        Start-Sleep -Milliseconds 50
    }
    [System.Windows.Forms.SendKeys]::SendWait($Text -replace '[+^%~(){}]', '{$0}')
    Write-Host "Text set via SendKeys fallback: '$Text'"
}
