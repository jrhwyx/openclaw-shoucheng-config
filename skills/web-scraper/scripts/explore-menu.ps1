<#
    Fetch SRM menu tree to discover navigation paths.
#>
param(
    [string]$BaseUrl = "http://27.28.240.13:8099/hedekeji",
    [string]$SessionId = "8e2bcedbe17144e79bb435b15d5f8923",
    [string[]]$MenuIds = @("d817854f37f04defa423df3096161524", "172d65e3c1d54d69ae2b512d5f567e73")
)

$cookie = New-Object System.Net.CookieContainer
$cookie.Add((New-Object System.Net.Cookie("JSESSIONID", $SessionId, "/hedekeji", "27.28.240.13")))

foreach ($menuId in $MenuIds) {
    $url = "$BaseUrl/a/sys/menu/tree?parentId=$menuId"
    $req = [System.Net.HttpWebRequest]::Create($url)
    $req.CookieContainer = $cookie
    $req.Timeout = 10000

    try {
        $resp = $req.GetResponse()
        $reader = New-Object System.IO.StreamReader($resp.GetResponseStream())
        $html = $reader.ReadToEnd()
        $reader.Close()

        Write-Host "=== Menu: $menuId ==="
        # Extract links
        $linkMatches = [regex]::Matches($html, 'href\s*=\s*"([^"]+)"[^>]*>([^<]+)<')
        foreach ($m in $linkMatches) {
            $link = $m.Groups[1].Value
            $text = $m.Groups[2].Value.Trim()
            if ($text) { Write-Host "  $text -> $link" }
        }

        # Also extract data-id attributes for deeper menu levels
        $subMenuMatches = [regex]::Matches($html, 'data-id\s*=\s*"([^"]+)"[^>]*>([^<]+)<')
        foreach ($m in $subMenuMatches) {
            $id = $m.Groups[1].Value
            $text = $m.Groups[2].Value.Trim()
            if ($text -and $id) { Write-Host "  [SUB] $text -> data-id=$id" }
        }

        $html | Out-File "$env:TEMP\menu-$menuId.html" -Encoding utf8
    } catch {
        Write-Host "Error for $menuId : $($_.Exception.Message)"
    }
}
