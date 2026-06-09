<#
.SYNOPSIS
    Inspect a window's UI Automation tree to discover control IDs and properties.
    Critical for understanding the target app's structure before automating it.
.PARAMETER WindowTitle
    Title (or partial title) of the target window.
.PARAMETER ProcessName
    Process name to search for (e.g. "SDTianYao").
.PARAMETER MaxDepth
    Max depth to recurse into the automation tree (default 8).
.PARAMETER OutputFile
    If provided, writes JSON result to this file.
#>

param(
    [string]$WindowTitle,
    [string]$ProcessName,
    [int]$MaxDepth = 8,
    [string]$OutputFile
)

Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

function Get-AutomationTree {
    param($Element, $Depth = 0)
    if ($Depth -gt $MaxDepth -or $null -eq $Element) { return $null }

    $cache = [System.Windows.Automation.CacheRequest]::new()
    $cache.Add([System.Windows.Automation.AutomationElement]::NameProperty)
    $cache.Add([System.Windows.Automation.AutomationElement]::ControlTypeProperty)
    $cache.Add([System.Windows.Automation.AutomationElement]::AutomationIdProperty)
    $cache.Add([System.Windows.Automation.AutomationElement]::ClassNameProperty)
    $cache.Add([System.Windows.Automation.AutomationElement]::IsEnabledProperty)
    $cache.Add([System.Windows.Automation.AutomationElement]::BoundingRectangleProperty)

    $result = @{
        Name          = $Element.Current.Name
        ControlType   = $Element.Current.ControlType.ProgrammaticName -replace 'ControlType\.', ''
        AutomationId  = $Element.Current.AutomationId
        ClassName     = $Element.Current.ClassName
        IsEnabled     = $Element.Current.IsEnabled
        BoundingRect  = "$($Element.Current.BoundingRectangle.Left),$($Element.Current.BoundingRectangle.Top) ${Width}x$Height"
    }
    if (-not [string]::IsNullOrEmpty($Element.Current.BoundingRectangle.ToString())) {
        $result.BoundingRect = "$([math]::Round($Element.Current.BoundingRectangle.Left)) $([math]::Round($Element.Current.BoundingRectangle.Top)) $([math]::Round($Element.Current.BoundingRectangle.Width))x$([math]::Round($Element.Current.BoundingRectangle.Height))"
    }

    $children = @()
    $walker = [System.Windows.Automation.TreeWalker]::ControlViewWalker
    $child = $walker.GetFirstChild($Element)
    while ($null -ne $child) {
        $subtree = Get-AutomationTree $child ($Depth + 1)
        if ($null -ne $subtree) {
            $children += $subtree
        }
        $child = $walker.GetNextSibling($child)
    }
    if ($children.Count -gt 0) {
        $result.Children = $children
    }
    return $result
}

function Find-Window {
    $root = [System.Windows.Automation.AutomationElement]::RootElement
    $cond = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
        [System.Windows.Automation.ControlType]::Window
    )
    $windows = $root.FindAll([System.Windows.Automation.TreeScope]::Children, $cond)

    foreach ($win in $windows) {
        $name = $win.Current.Name
        $procId = $win.Current.ProcessId
        $proc = Get-Process -Id $procId -ErrorAction SilentlyContinue

        $match = $true
        if ($WindowTitle -and $name -notlike "*$WindowTitle*") { $match = $false }
        if ($ProcessName -and $proc.ProcessName -notlike "*$ProcessName*") { $match = $false }
        if (-not $WindowTitle -and -not $ProcessName) { $match = $true }

        if ($match -and $proc) {
            return @{ Element = $win; Process = $proc; Title = $name }
        }
    }
    return $null
}

$found = Find-Window
if (-not $found) {
    $search = if ($WindowTitle) { "title '$WindowTitle'" } else { "process '$ProcessName'" }
    Write-Error "No window found matching $search"
    exit 1
}

Write-Host "=== Window Found ==="
Write-Host "Title: $($found.Title)"
Write-Host "Process: $($found.Process.ProcessName) (PID: $($found.Process.Id))"
Write-Host "MainWindowHandle: $($found.Process.MainWindowHandle)"
Write-Host ""

Write-Host "=== UI Automation Tree ==="
$tree = Get-AutomationTree $found.Element
$json = $tree | ConvertTo-Json -Depth $MaxDepth

if ($OutputFile) {
    $json | Out-File -FilePath $OutputFile -Encoding utf8
    Write-Host "Full tree written to $OutputFile"
} else {
    Write-Host $json
}
