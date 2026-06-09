<#
.SYNOPSIS
    Take a screenshot of a window or the full screen. Useful for AI visual verification.
.PARAMETER WindowTitle / ProcessName
    Target window. If neither specified, captures full screen.
.PARAMETER OutputFile
    Path to save PNG. Default: %TEMP%\screenshot-<timestamp>.png
#>

param(
    [string]$WindowTitle,
    [string]$ProcessName,
    [string]$OutputFile
)

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type @'
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr hWnd);
[DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);
public struct RECT { public int Left, Top, Right, Bottom; }
'@ -Name "User32" -Namespace "Win32"

if (-not $OutputFile) {
    $ts = Get-Date -Format "yyyyMMdd-HHmmss"
    $OutputFile = "$env:TEMP\screenshot-$ts.png"
}

if ($WindowTitle -or $ProcessName) {
    # Find the window
    $proc = $null
    if ($ProcessName) {
        $proc = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue | Select-Object -First 1
    }
    if (-not $proc -and $WindowTitle) {
        $procs = Get-Process | Where-Object { $_.MainWindowTitle -like "*$WindowTitle*" }
        $proc = $procs | Select-Object -First 1
    }
    if (-not $proc) {
        Write-Error "Window not found"
        exit 1
    }

    $hwnd = $proc.MainWindowHandle
    [Win32.User32]::SetForegroundWindow($hwnd)
    Start-Sleep -Milliseconds 300

    $rect = New-Object Win32.RECT
    [Win32.User32]::GetWindowRect($hwnd, [ref]$rect)
    $x = $rect.Left; $y = $rect.Top; $w = $rect.Right - $rect.Left; $h = $rect.Bottom - $rect.Top

    $bitmap = New-Object System.Drawing.Bitmap($w, $h)
    $g = [System.Drawing.Graphics]::FromImage($bitmap)
    $g.CopyFromScreen($x, $y, 0, 0, (New-Object System.Drawing.Size($w, $h)))
    $g.Dispose()
} else {
    # Full screen
    $bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $bitmap = New-Object System.Drawing.Bitmap($bounds.Width, $bounds.Height)
    $g = [System.Drawing.Graphics]::FromImage($bitmap)
    $g.CopyFromScreen($bounds.X, $bounds.Y, 0, 0, $bounds.Size)
    $g.Dispose()
}

$bitmap.Save($OutputFile, [System.Drawing.Imaging.ImageFormat]::Png)
$bitmap.Dispose()
Write-Host "Screenshot saved: $OutputFile"
