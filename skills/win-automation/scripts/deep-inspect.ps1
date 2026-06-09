<#
    Deep inspection for Delphi/VCL and non-standard Windows apps.
    Uses Win32 child window enumeration + UIA RawView walker.
    Works around the limitation that ControlViewWalker skips VCL controls.
#>
param(
    [string]$ProcessName = "SDERPClient",
    [string]$OutputFile = "$env:TEMP\deep-inspect.txt"
)

Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

# C# helper - must be C# 5.0 compatible for PowerShell 5.1
$csharp = @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
using System.Windows.Automation;

public static class DeepInspector {
    [DllImport("user32.dll")]
    static extern bool EnumWindows(IntPtr enumFunc, IntPtr lParam);
    [DllImport("user32.dll")]
    static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint processId);
    [DllImport("user32.dll")]
    static extern int GetWindowText(IntPtr hWnd, StringBuilder text, int maxLen);
    [DllImport("user32.dll")]
    static extern int GetClassName(IntPtr hWnd, StringBuilder className, int maxLen);
    [DllImport("user32.dll")]
    static extern bool IsWindowVisible(IntPtr hWnd);

    delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

    public static List<string> Inspect(int processId) {
        var lines = new List<string>();
        uint target = (uint)processId;

        // Collect visible windows for this process
        var windows = new List<IntPtr>();
        EnumWindows(delegate(IntPtr hWnd, IntPtr lParam) {
            uint pid = 0;
            GetWindowThreadProcessId(hWnd, out pid);
            if (pid == target && IsWindowVisible(hWnd)) {
                windows.Add(hWnd);
            }
            return true;
        }, IntPtr.Zero);

        lines.Add("Found " + windows.Count + " visible windows");

        foreach (var hwnd in windows) {
            var sbTitle = new StringBuilder(256);
            var sbClass = new StringBuilder(256);
            GetWindowText(hwnd, sbTitle, 256);
            GetClassName(hwnd, sbClass, 256);
            lines.Add("");
            lines.Add("=== Window HWND=" + hwnd.ToInt32() + " Class='" + sbClass + "' Title='" + sbTitle + "' ===");

            try {
                var el = AutomationElement.FromHandle(hwnd);
                WalkRaw(el, lines, 0, 80);
            } catch (Exception ex) {
                lines.Add("  Error creating AutomationElement: " + ex.Message);
            }

            // Also enumerate Win32 child windows
            lines.Add("  --- Win32 children ---");
            EnumChildWindows(hwnd, delegate(IntPtr childHwnd, IntPtr lParam2) {
                var cTitle = new StringBuilder(256);
                var cClass = new StringBuilder(256);
                GetWindowText(childHwnd, cTitle, 256);
                GetClassName(childHwnd, cClass, 256);
                if (cTitle.Length > 0 || cClass.Length > 0) {
                    lines.Add("    Child HWND=" + childHwnd.ToInt32() + " Class='" + cClass + "' Title='" + cTitle + "'");
                }
                return true;
            }, IntPtr.Zero);
        }
        return lines;
    }

    [DllImport("user32.dll")]
    static extern bool EnumChildWindows(IntPtr hWndParent, EnumWindowsProc enumFunc, IntPtr lParam);

    static void WalkRaw(AutomationElement el, List<string> lines, int depth, int maxNodes) {
        if (depth > 4) return;
        var walker = TreeWalker.RawViewWalker;
        var child = walker.GetFirstChild(el);
        int count = 0;
        while (child != null && count < maxNodes) {
            try {
                string name = child.Current.Name ?? "";
                string type = child.Current.ControlType.ProgrammaticName;
                if (type.StartsWith("ControlType.")) type = type.Substring(12);
                string cls = child.Current.ClassName ?? "";
                string autoId = child.Current.AutomationId ?? "";
                bool enabled = child.Current.IsEnabled;
                string indent = new string(' ', 2 + depth * 2);
                lines.Add(indent + "'" + name + "' type=" + type + " cls=" + cls + " autoId=" + autoId + " enabled=" + enabled);
                WalkRaw(child, lines, depth + 1, maxNodes);
            } catch { }
            child = walker.GetNextSibling(child);
            count++;
        }
    }
}
'@

Add-Type -TypeDefinition $csharp -ReferencedAssemblies @("System.Collections", "UIAutomationClient", "UIAutomationTypes")

$proc = Get-Process -Name $ProcessName -ErrorAction SilentlyContinue
if (-not $proc) {
    "ERROR: Process '$ProcessName' not running" | Out-File $OutputFile -Encoding utf8
    Write-Host "ERROR: Process not running"
    exit 1
}

Write-Host "Inspecting $($proc.ProcessName) PID=$($proc.Id) Title=$($proc.MainWindowTitle)"
$lines = [DeepInspector]::Inspect($proc.Id)
$lines | Out-File $OutputFile -Encoding utf8
Write-Host "Output written to $OutputFile"
