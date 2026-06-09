<#
.SYNOPSIS
    Launch a desktop application and wait for its main window to be ready.
.PARAMETER Path
    Full path to the executable.
.PARAMETER Arguments
    Optional command-line arguments.
.PARAMETER WindowTitle
    Wait until a window with this title appears (partial match).
.PARAMETER TimeoutSec
    Max seconds to wait for the window (default 30).
#>

param(
    [Parameter(Mandatory=$true)] [string]$Path,
    [string]$Arguments,
    [string]$WindowTitle,
    [int]$TimeoutSec = 30
)

Add-Type -AssemblyName UIAutomationClient

if (-not (Test-Path $Path)) {
    # Try finding by name in common locations
    $found = Get-Command $Path -ErrorAction SilentlyContinue
    if ($found) { $Path = $found.Source }
    else {
        Write-Error "Executable not found: $Path"
        exit 1
    }
}

Write-Host "Launching: $Path $Arguments"
$proc = if ($Arguments) {
    Start-Process -FilePath $Path -ArgumentList $Arguments -PassThru
} else {
    Start-Process -FilePath $Path -PassThru
}
Write-Host "Started PID: $($proc.Id)"

if (-not $WindowTitle) {
    Write-Host "No WindowTitle specified, returning after 3s for app init..."
    Start-Sleep 3
    return @{ ProcessId = $proc.Id; ProcessName = $proc.ProcessName }
}

Write-Host "Waiting for window: $WindowTitle"
$deadline = (Get-Date).AddSeconds($TimeoutSec)
while ((Get-Date) -lt $deadline) {
    $root = [System.Windows.Automation.AutomationElement]::RootElement
    $cond = New-Object System.Windows.Automation.PropertyCondition(
        [System.Windows.Automation.AutomationElement]::ControlTypeProperty,
        [System.Windows.Automation.ControlType]::Window
    )
    $windows = $root.FindAll([System.Windows.Automation.TreeScope]::Children, $cond)
    foreach ($win in $windows) {
        if ($win.Current.Name -like "*$WindowTitle*" -and $win.Current.ProcessId -eq $proc.Id) {
            Write-Host "Window found: $($win.Current.Name)"
            return @{ ProcessId = $proc.Id; ProcessName = $proc.ProcessName; WindowTitle = $win.Current.Name }
        }
    }
    Start-Sleep -Milliseconds 500
}

Write-Error "Timeout: window '$WindowTitle' not found within ${TimeoutSec}s"
exit 1
