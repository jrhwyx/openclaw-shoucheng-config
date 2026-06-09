<#
.SYNOPSIS
    Read text content from a control. Useful for verifying values after input.
#>

param(
    [string]$WindowTitle,
    [string]$ProcessName,
    [Parameter(Mandatory=$true)] [string]$ControlName,
    [string]$ControlType = ""
)

Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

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

$all = $target.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
$found = $null
foreach ($ctrl in $all) {
    if ($ctrl.Current.Name -eq $ControlName -or $ctrl.Current.AutomationId -eq $ControlName) {
        if (-not $ControlType -or $ctrl.Current.ControlType.ProgrammaticName -like "*$ControlType*") {
            $found = $ctrl
            break
        }
    }
}

if (-not $found) {
    Write-Error "Control '$ControlName' not found"
    exit 1
}

# Try ValuePattern
$vp = $null
try { $vp = $found.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern) } catch {}
if ($vp) {
    Write-Host $vp.Current.Value
    exit 0
}

# Try TextPattern
$tp = $null
try { $tp = $found.GetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern) } catch {}
if ($tp) {
    Write-Host $tp.DocumentRange.GetText(-1)
    exit 0
}

# Fallback: Name property
Write-Host $found.Current.Name
