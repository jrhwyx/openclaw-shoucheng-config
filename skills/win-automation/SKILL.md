---
name: win-automation
description: Control Windows desktop applications via UI Automation. Launch apps, find windows/controls, set text, click buttons, select items, read content, send keystrokes, take screenshots. Use for RPA tasks: filling forms, navigating menus, operating ERP/CRM software, printing documents, automating repetitive desktop workflows.
---

# Windows Desktop Automation

Control Windows applications via .NET UI Automation (UIA) and Win32 API. Use PowerShell scripts to automate any desktop application.

## Workflow

1. **Inspect** the target app's UI structure first:
   ```powershell
   .\scripts\inspect-window.ps1 -WindowTitle "速达" -MaxDepth 6 -OutputFile "ui-tree.json"
   ```
   This reveals control Names, AutomationIds, ClassNames, and ControlTypes. Use these values in subsequent commands.

2. **Launch** the app:
   ```powershell
   .\scripts\launch-app.ps1 -Path "C:\Program Files\SDTianYao\sd.exe" -WindowTitle "速达" -TimeoutSec 30
   ```

3. **Activate** a window:
   ```powershell
   .\scripts\get-window.ps1 -WindowTitle "速达" -Activate -Maximize
   ```

4. **Navigate menus**: Use Alt+key combinations via send-keys, or find MenuItem controls:
   ```powershell
   .\scripts\send-keys.ps1 -Keys "%x%o"  # Alt+X, then Alt+O (adjust to actual menu keys)
   ```

5. **Fill inputs**: Find the Edit control and set text:
   ```powershell
   .\scripts\set-text.ps1 -WindowTitle "速达" -ControlName "TextBox1" -Text "湖北和德工业科技有限公司"
   ```

6. **Select from dropdowns**:
   ```powershell
   .\scripts\select-item.ps1 -WindowTitle "速达" -ControlName "cmbCustomer" -ItemText "湖北和德"
   ```

7. **Click buttons**:
   ```powershell
   .\scripts\click-control.ps1 -WindowTitle "速达" -ControlName "打印" -ControlType Button
   ```

8. **Send keystrokes** for keyboard shortcuts:
   ```powershell
   .\scripts\send-keys.ps1 -Keys "^p"    # Ctrl+P for print
   .\scripts\send-keys.ps1 -Keys "{TAB}" -Count 3  # Navigate 3 fields
   .\scripts\send-keys.ps1 -Keys "%f"    # Alt+F to open File menu
   ```

9. **Read values** for verification:
   ```powershell
   .\scripts\read-text.ps1 -WindowTitle "速达" -ControlName "txtTotal"
   ```

10. **Screenshot** for visual confirmation:
    ```powershell
    .\scripts\screenshot.ps1 -WindowTitle "速达" -OutputFile "verify.png"
    ```

## Common patterns

### Grid/DataGridView editing
For ERP grid controls (DatagridView, DataGrid, etc.):
1. Find the grid: `.\scripts\find-control.ps1 -WindowTitle "速达" -ControlType DataGrid`
2. Click the first editable cell or use `send-keys.ps1` to navigate
3. Type values row by row, using `{TAB}` to move between cells and `{DOWN}` for next row

### Handling non-standard controls
When UIA cannot identify a control (Custom/Image type):
- Use `inspect-window.ps1` to find the control's coordinates (BoundingRect)
- Use `click-control.ps1` with explicit `-X -Y` coordinates
- Fall back to `send-keys.ps1` for keyboard-based navigation

### Print & Save workflow
1. Click the Print button or send Ctrl+P
2. In the print dialog, find and click "确定" or "打印"
3. For "save on print": check checkboxes or select options in the print dialog
4. Use `screenshot.ps1` to verify success

## Script reference

| Script | Purpose |
|--------|---------|
| `inspect-window.ps1` | Dump UI tree as JSON — always run first |
| `launch-app.ps1` | Start app, wait for window ready |
| `get-window.ps1` | Find/activate/maximize window |
| `find-control.ps1` | Locate controls by name/type |
| `set-text.ps1` | Set text into Edit/TextBox |
| `click-control.ps1` | Click Button/MenuItem/Tab/etc. |
| `select-item.ps1` | Select item from Combo/List |
| `read-text.ps1` | Read control text for verification |
| `send-keys.ps1` | Send keystrokes/accelerators |
| `screenshot.ps1` | Capture window for AI verification |

## Tips

- **Always inspect first**: Run `inspect-window.ps1` on any new app before automating it.
- **Use `-ControlName`**: Match by the control's Name, AutomationId, or ClassName from the inspect output.
- **Wait between steps**: Complex ERP apps need time to respond. Use `Start-Sleep -Milliseconds 500` between actions.
- **Tab order**: When direct control access fails, use `send-keys.ps1 -Keys "{TAB}"` to navigate sequentially.
- **Chinese app names**: Pass Chinese window titles in quotes: `-WindowTitle "速达天耀"`
