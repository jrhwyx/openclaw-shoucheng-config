---
name: web-scraper
description: Extract structured data from web pages. Fetch pages with session/cookie persistence, extract tables and elements via regex/CSS selectors, output JSON. Use for: scraping order data, delivery details, product listings, or any web-sourced data needed for RPA workflows.
---

# Web Scraper

Extract data from web pages using PowerShell. Handles session persistence, table extraction, and element parsing.

## Workflow

1. **Login** (if needed): Make a POST request with credentials, save the session:
   ```powershell
   .\scripts\fetch-page.ps1 -Url "https://supplier.example.com/login" `
     -Method POST -Body "username=xxx&password=xxx" `
     -SessionFile "session.json"
   ```

2. **Fetch** the target page using the saved session:
   ```powershell
   .\scripts\fetch-page.ps1 -Url "https://supplier.example.com/delivery/create" `
     -SessionFile "session.json" -OutputFile "page.html"
   ```

3. **Extract** structured data:
   ```powershell
   # Extract table as JSON (with headers from first row)
   .\scripts\extract-table.ps1 -FromFile -Html "page.html" -TableIndex 0

   # Extract specific columns
   .\scripts\extract-table.ps1 -FromFile -Html "page.html" `
     -Columns "物料编码,订单数量,要求交期"

   # Extract elements by regex pattern
   .\scripts\extract-elements.ps1 -FromFile -Html "page.html" `
     -Pattern '(?<code>物料编码[^<]+).*?(?<qty>数量[^<]+)'
   ```

## Script reference

| Script | Purpose |
|--------|---------|
| `fetch-page.ps1` | HTTP GET/POST with cookie session persistence |
| `extract-table.ps1` | Parse HTML tables to JSON array |
| `extract-elements.ps1` | Extract by regex or simple CSS selector |

## Tips

- Use `-SessionFile` to maintain login state across multiple requests.
- Set `-Headers '{"X-Requested-With":"XMLHttpRequest"}'` for AJAX APIs that return JSON directly.
- For JavaScript-rendered pages: use OpenClaw's built-in `browser` tool (browser-automation skill) to navigate, then extract from the rendered DOM.
- The regex engine uses .NET syntax. Named groups `(?<name>...)` become JSON keys.
- When the table structure is unclear, first fetch without extraction to inspect the HTML.
