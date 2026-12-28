# Fatal Fists - automatic update for Windows
#
# What it does: checks GitHub every 5 seconds. When the game file changes,
# it saves the new file into your FatalFists folder. Script Sync in Roblox
# Studio sees the new file and updates Studio.
#
# How to use: double-click Start-FatalFistsSync.bat and keep the window open.
#
# Your synced folder must be: Documents\FatalFists
# If it is somewhere else, change $SyncFolder on the next line.

# Use TLS 1.2 so older Windows PowerShell versions can reach GitHub.
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$SyncFolder = Join-Path $env:USERPROFILE "Documents\FatalFists"

$Owner = "YoloBotRobo"
$Repo = "fatal-fists-roblox"
$Branch = "main"
$RepoPath = "StarterPlayerScripts/FatalFists.client.luau"

$TargetFolder = Join-Path $SyncFolder "StarterPlayerScripts"
$Target = Join-Path $TargetFolder "FatalFists.client.luau"
$ApiUrl = "https://api.github.com/repos/$Owner/$Repo/contents/$RepoPath" + "?ref=" + $Branch

New-Item -ItemType Directory -Force -Path $TargetFolder | Out-Null

Write-Host "Fatal Fists - auto update"
Write-Host "Your folder : $SyncFolder"
Write-Host "GitHub file : $ApiUrl"
Write-Host "Keep this window open. Press Ctrl+C to stop."
Write-Host ""

$etag = $null
$utf8 = New-Object System.Text.UTF8Encoding($false)

while ($true) {
    try {
        $headers = @{ "User-Agent" = "FatalFistsSync" }
        if ($etag) { $headers["If-None-Match"] = $etag }
        $resp = Invoke-WebRequest -UseBasicParsing -Uri $ApiUrl -Headers $headers -TimeoutSec 20
        $etag = $resp.Headers["ETag"]
        $json = $resp.Content | ConvertFrom-Json
        $b64 = $json.content -replace "\s", ""
        $text = [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($b64))
        $current = ""
        if (Test-Path $Target) { $current = [System.IO.File]::ReadAllText($Target) }
        if ($current -ne $text) {
            [System.IO.File]::WriteAllText($Target, $text, $utf8)
            $kb = [math]::Round($text.Length / 1024, 1)
            Write-Host ((Get-Date -Format "HH:mm:ss") + "  Updated FatalFists.client.luau (" + $kb + " KB)")
        }
    }
    catch {
        $resp = $_.Exception.Response
        $code = 0
        if ($resp) { $code = [int]$resp.StatusCode }
        if ($code -eq 304) {
            # Nothing changed since the last check.
        }
        elseif ($code -eq 403) {
            Write-Host ((Get-Date -Format "HH:mm:ss") + "  GitHub limit reached. Waiting 60 seconds.")
            Start-Sleep -Seconds 60
        }
        else {
            Write-Host ((Get-Date -Format "HH:mm:ss") + "  Cannot reach GitHub. Will try again in 5 seconds.")
        }
    }
    Start-Sleep -Seconds 5
}
