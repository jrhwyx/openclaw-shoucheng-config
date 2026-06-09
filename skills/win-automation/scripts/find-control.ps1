<#
.SYNOPSIS
    Find a UI Automation control within a target window by criteria.
.PARAMETER WindowTitle
    Title (partial) of the target window.
.PARAMETER ProcessName
    Process name of the target app.
.PARAMETER ControlType
    Type of control to find: Button, Edit, ComboBox, DataGrid, MenuItem, Tab, List, Tree, Text, etc.
.PARAMETER Name
    Name/AutomationId/ClassName to match. Searches Name first, then AutomationId, then ClassName.
.PARAMETER SearchScope
    Subtree | Children | Descendants (default Descendants)
.PARAMETER FirstOnly
    Return the first match only (default true for single-control mode).
#>

param(
    [string]$WindowTitle,
    [string]$ProcessName,
    [string]$ControlType,
    [string]$Name,
    [string]$SearchScope = "Descendants",
    [switch]$All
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

function Get-ControlTypeId {
    param([string]$TypeName)
    $map = @{
        Button="Button"; Edit="Edit"; ComboBox="ComboBox"; DataGrid="DataGrid";
        MenuItem="MenuItem"; Menu="Menu"; Tab="TabItem"; TabItem="TabItem";
        List="List"; ListItem="ListItem"; Tree="Tree"; TreeItem="TreeItem";
        Text="Text"; Hyperlink="Hyperlink"; CheckBox="CheckBox"; RadioButton="RadioButton";
        Window="Window"; Pane="Pane"; ToolBar="ToolBar"; StatusBar="StatusBar";
        DataItem="DataItem"; Header="Header"; HeaderItem="HeaderItem";
        SplitButton="SplitButton"; ScrollBar="ScrollBar"; Slider="Slider";
        Spinner="Spinner"; ProgressBar="ProgressBar"; Calendar="Calendar";
        Document="Document"; Group="Group"; Thumb="Thumb"; Table="Table";
        Image="Image"; Custom="Custom"; Separator="Separator"; TitleBar="TitleBar";
    }
    $field = $map[$TypeName]
    if (-not $field) { throw "Unknown ControlType: $TypeName. Valid: $($map.Keys -join ', ')" }
    return [System.Windows.Automation.ControlType]::$field
}

$target = Get-TargetWindow
if (-not $target) {
    Write-Error "Window not found (title='$WindowTitle', process='$ProcessName')"
    exit 1
}

$scope = switch ($SearchScope) {
    "Children"    { [System.Windows.Automation.TreeScope]::Children }
    "Subtree"     { [System.Windows.Automation.TreeScope]::Subtree }
    "Descendants" { [System.Windows.Automation.TreeScope]::Descendants }
    default       { [System.Windows.Automation.TreeScope]::Descendants }
}

$conditions = @()
if ($ControlType) {
    $ct = Get-ControlTypeId $ControlType
    $conditions += New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty, $ct)
}

$results = @()
if ($Name) {
    $nameCond = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::NameProperty, $Name)
    $autoCond = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::AutomationIdProperty, $Name)
    $classCond = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::ClassNameProperty, $Name)

    if ($ControlType) {
        $andName = New-Object System.Windows.Automation.AndCondition($conditions[0], $nameCond)
        $results += $target.FindAll($scope, $andName)
        $andAuto = New-Object System.Windows.Automation.AndCondition($conditions[0], $autoCond)
        $results += $target.FindAll($scope, $andAuto)
        $andClass = New-Object System.Windows.Automation.AndCondition($conditions[0], $classCond)
        $results += $target.FindAll($scope, $andClass)
    } else {
        $results += $target.FindAll($scope, $nameCond)
        $results += $target.FindAll($scope, $autoCond)
        $results += $target.FindAll($scope, $classCond)
    }
} elseif ($ControlType) {
    $results += $target.FindAll($scope, $conditions[0])
} else {
    $results += $target.FindAll($scope, [System.Windows.Automation.Condition]::TrueCondition)
}

$found = @()
foreach ($r in $results) {
    if ($r -is [System.Windows.Automation.AutomationElementCollection]) {
        foreach ($item in $r) { $found += $item }
    } else { $found += $r }
}
$found = $found | Sort-Object { $_.Current.Name } -Unique

if ($found.Count -eq 0) {
    Write-Host "No controls found matching criteria."
    exit 0
}

Write-Host "Found $($found.Count) control(s):"
foreach ($ctrl in $found) {
    $bounds = ""
    try { $bounds = "$([math]::Round($ctrl.Current.BoundingRectangle.Width))x$([math]::Round($ctrl.Current.BoundingRectangle.Height))" } catch {}
    Write-Host "  Name='$($ctrl.Current.Name)' Type=$($ctrl.Current.ControlType.ProgrammaticName -replace 'ControlType.','') AutoId='$($ctrl.Current.AutomationId)' Class='$($ctrl.Current.ClassName)' Enabled=$($ctrl.Current.IsEnabled) Bounds=$bounds"
}

if ($found.Count -eq 1) {
    return $found[0]
}
return $found
