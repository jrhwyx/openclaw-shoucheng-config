<#
.SYNOPSIS
    Extract table data from HTML content. Outputs JSON array of row objects.
.PARAMETER Html
    HTML content string, or path to HTML file (if -FromFile).
.PARAMETER FromFile
    Treat Html parameter as a file path.
.PARAMETER TableIndex
    0-based index of the table to extract (default 0 = first table).
.PARAMETER TableId
    Extract table with this id attribute (overrides TableIndex).
.PARAMETER HasHeader
    Use first row as column headers (default true).
.PARAMETER Columns
    Comma-separated column names to extract (e.g. "物料编码,订单数量,要求交期").
    If omitted, extracts all columns.
.PARAMETER MinRows
    Skip tables with fewer than this many rows (default 1).
#>

param(
    [Parameter(Mandatory=$true)] [string]$Html,
    [switch]$FromFile,
    [int]$TableIndex = 0,
    [string]$TableId,
    [switch]$HasHeader = $true,
    [string]$Columns,
    [int]$MinRows = 1
)

if ($FromFile) {
    if (-not (Test-Path $Html)) {
        Write-Error "File not found: $Html"
        exit 1
    }
    $Html = Get-Content $Html -Raw -Encoding utf8
}

# Parse tables using regex (no external HTML parser dependency)
$tablePattern = '<table[^>]*>(.*?)</table>'
$tables = [regex]::Matches($Html, $tablePattern, [System.Text.RegularExpressions.RegexOptions]::Singleline -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)

if ($tables.Count -eq 0) {
    Write-Error "No tables found in HTML"
    exit 1
}

# Select target table
$targetHtml = $null
if ($TableId) {
    foreach ($t in $tables) {
        if ($t.Value -match "id\s*=\s*['`"]" + [regex]::Escape($TableId)) {
            $targetHtml = $t.Groups[1].Value
            break
        }
    }
    if (-not $targetHtml) {
        Write-Error "Table with id='$TableId' not found"
        exit 1
    }
} else {
    if ($TableIndex -ge $tables.Count) {
        Write-Error "Table index $TableIndex out of range (found $($tables.Count) tables)"
        exit 1
    }
    $targetHtml = $tables[$TableIndex].Groups[1].Value
}

# Parse rows
$rowPattern = '<tr[^>]*>(.*?)</tr>'
$rows = [regex]::Matches($targetHtml, $rowPattern, [System.Text.RegularExpressions.RegexOptions]::Singleline -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)

if ($rows.Count -lt $MinRows) {
    Write-Host "[]"  # empty result
    exit 0
}

# Extract cell text
function Get-CellText($cellHtml) {
    $text = $cellHtml -replace '<[^>]+>', ''  # strip tags
    $text = $text -replace '&nbsp;', ' '
    $text = $text -replace '&amp;', '&'
    $text = $text -replace '&lt;', '<'
    $text = $text -replace '&gt;', '>'
    $text = $text -replace '&quot;', '"'
    $text = $text -replace '\s+', ' '
    return $text.Trim()
}

$cellPattern = '<t[hd][^>]*>(.*?)</t[hd]>'
$allRows = @()
$startRow = if ($HasHeader) { 1 } else { 0 }

# Parse header
$headers = $null
if ($HasHeader -and $rows.Count -gt 0) {
    $headerRow = $rows[0].Groups[1].Value
    $headerCells = [regex]::Matches($headerRow, $cellPattern, [System.Text.RegularExpressions.RegexOptions]::Singleline -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    $headers = @()
    foreach ($cell in $headerCells) {
        $headers += (Get-CellText $cell.Groups[1].Value)
    }
}

# Parse data rows
for ($i = $startRow; $i -lt $rows.Count; $i++) {
    $rowHtml = $rows[$i].Groups[1].Value
    $cells = [regex]::Matches($rowHtml, $cellPattern, [System.Text.RegularExpressions.RegexOptions]::Singleline -bor [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
    $rowData = @{}
    for ($j = 0; $j -lt $cells.Count; $j++) {
        $value = Get-CellText $cells[$j].Groups[1].Value
        if (-not $value) { continue }

        if ($headers -and $j -lt $headers.Count) {
            $colName = $headers[$j]
            $rowData[$colName] = $value
        } else {
            $rowData["col$j"] = $value
        }
    }
    if ($rowData.Count -gt 0) {
        $allRows += $rowData
    }
}

# Filter columns if specified
if ($Columns) {
    $colList = $Columns -split ',' | ForEach-Object { $_.Trim() }
    $filtered = @()
    foreach ($row in $allRows) {
        $fr = @{}
        foreach ($col in $colList) {
            if ($row.ContainsKey($col)) {
                $fr[$col] = $row[$col]
            } else {
                # Try partial match
                $match = $row.Keys | Where-Object { $_ -like "*$col*" } | Select-Object -First 1
                if ($match) { $fr[$col] = $row[$match] }
            }
        }
        if ($fr.Count -gt 0) { $filtered += $fr }
    }
    $allRows = $filtered
}

$allRows | ConvertTo-Json -Compress
