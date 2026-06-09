<#
.SYNOPSIS
    Send keystrokes to the foreground window. Use for keyboard shortcuts,
    menu navigation (Alt+keys), and as fallback for complex controls.
.PARAMETER Keys
    Keystrokes using SendKeys format: "abc", "{TAB}", "{ENTER}", "%f" (Alt+F), "^s" (Ctrl+S), "{F5}", etc.
.PARAMETER Count
    Repeat N times.
.PARAMETER DelayMs
    Delay between repeated keystrokes in ms.
#>

param(
    [Parameter(Mandatory=$true)] [string]$Keys,
    [int]$Count = 1,
    [int]$DelayMs = 100
)

Add-Type -AssemblyName System.Windows.Forms

for ($i = 0; $i -lt $Count; $i++) {
    [System.Windows.Forms.SendKeys]::SendWait($Keys)
    if ($Count -gt 1 -and $i -lt $Count - 1) {
        Start-Sleep -Milliseconds $DelayMs
    }
}
Write-Host "Sent: '$Keys' x$Count"
