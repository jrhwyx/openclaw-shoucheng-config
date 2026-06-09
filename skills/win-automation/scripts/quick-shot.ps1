<#
    Quick screenshot of a window by process name.
#>
param([string]$ProcessName = "SDERPClient", [string]$OutputFile = "$env:TEMP\window-shot.png")

Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName System.Windows.Forms
Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class W32Shot {
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L,T,R,B; }
}
"@

$proc = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue
if (-not $proc) { Write-Error "Process '$ProcessName' not running"; exit 1 }

$hwnd = $proc.MainWindowHandle
[W32Shot]::ShowWindow($hwnd, 9)
[W32Shot]::SetForegroundWindow($hwnd)
Start-Sleep -Milliseconds 500

$rect = New-Object W32Shot+RECT
[W32Shot]::GetWindowRect($hwnd, [ref]$rect)
$w = $rect.R - $rect.L
$h = $rect.B - $rect.T
if ($w -le 0 -or $h -le 0) { $w = 1280; $h = 800; $rect.L = 0; $rect.T = 0 }

Write-Host "Window pos=($($rect.L),$($rect.T)) size=${w}x$h"

$bmp = New-Object System.Drawing.Bitmap($w, $h)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.CopyFromScreen($rect.L, $rect.T, 0, 0, (New-Object System.Drawing.Size($w, $h)))
$g.Dispose()
$bmp.Save($OutputFile, [System.Drawing.Imaging.ImageFormat]::Png)
$bmp.Dispose()
Write-Host "Saved: $OutputFile"
