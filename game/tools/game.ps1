# Dot-source this file, then:  Invoke-Game 'P("hi") return 1+1'
# Runs Lua inside the running Manor Lords through the DomesdayBridge mod. Calls are serialised with a mutex,
# so several workers can use it at once. Sync-Bridge copies the Lua sources into the game's Mods folder.
$script:BridgeSrc = "$env:USERPROFILE\Domesday\game\DomesdayBridge"
$script:BridgeDir = "C:\Program Files (x86)\Steam\steamapps\common\Manor Lords\ManorLords\Binaries\Win64\ue4ss\Mods\DomesdayBridge"
function Invoke-Game {
    param([string]$Code, [int]$TimeoutSec = 25, [int]$MaxChars = 6000)
    $mx = New-Object System.Threading.Mutex($false, "DomesdayBridgeInbox")
    $own = $false
    try { $own = $mx.WaitOne(120000) } catch [System.Threading.AbandonedMutexException] { $own = $true }
    if (-not $own) { $mx.Dispose(); return "BUSY: another request has held the bridge for two minutes; nothing was sent" }
    try {
        $id = "r" + [Guid]::NewGuid().ToString("N").Substring(0, 10)
        $io = Join-Path $script:BridgeDir "io"
        $tmp = Join-Path $io "inbox_$id.tmp"; $inbox = Join-Path $io "inbox.lua"; $out = Join-Path $io "out_$id.txt"
        # answers nobody collected (their request timed out before the game got to it) are cleared away
        Get-ChildItem $io -Filter "out_*.txt" -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddMinutes(-10) } | Remove-Item -Force -ErrorAction SilentlyContinue
        # a request that still waits to be picked up (the editor's Mod page sends one every few seconds) goes first
        $waited = 0; while ((Test-Path $inbox) -and $waited -lt 40) { Start-Sleep -Milliseconds 50; $waited++ }
        [IO.File]::WriteAllText($tmp, "--id:$id`n$Code", (New-Object System.Text.UTF8Encoding($false)))
        Move-Item $tmp $inbox -Force
        $sw = [Diagnostics.Stopwatch]::StartNew()
        while (-not (Test-Path $out)) {
            if ($sw.Elapsed.TotalSeconds -gt $TimeoutSec) {
                # take the request back if the game never picked it up, so it cannot run later at a moment nobody chose
                try { if ((Test-Path $inbox) -and ((Get-Content $inbox -TotalCount 1 -ErrorAction Stop) -eq "--id:$id")) { Remove-Item $inbox -Force -ErrorAction Stop } } catch { }
                return "TIMEOUT after $TimeoutSec s (game not running, loading, or the Lua never returned)"
            }
            Start-Sleep -Milliseconds 150
        }
        Start-Sleep -Milliseconds 60
        $t = [IO.File]::ReadAllText($out); Remove-Item $out -Force
        if ($t.Length -gt $MaxChars) { $t = $t.Substring(0, $MaxChars) + "`n...[truncated, $($t.Length) chars]" }
        return $t
    } finally { $mx.ReleaseMutex(); $mx.Dispose() }
}
function Sync-Bridge {
    Copy-Item "$script:BridgeSrc\Scripts\*" (Join-Path $script:BridgeDir "Scripts") -Force
    # the sample plugins and the template; plugins.txt (which plugins are on) is the player's, so it is only seeded
    $pd = Join-Path $script:BridgeDir "plugins"
    foreach ($d in Get-ChildItem "$script:BridgeSrc\plugins" -Directory -ErrorAction SilentlyContinue) {
        New-Item -ItemType Directory -Force (Join-Path $pd $d.Name) | Out-Null
        Copy-Item "$($d.FullName)\*" (Join-Path $pd $d.Name) -Recurse -Force
    }
    if ((Test-Path "$script:BridgeSrc\plugins\plugins.txt") -and -not (Test-Path (Join-Path $pd "plugins.txt"))) { Copy-Item "$script:BridgeSrc\plugins\plugins.txt" $pd }
}
function Get-GameAlive {
    $h = Join-Path $script:BridgeDir "io\heartbeat.txt"
    # the game replaces the file every two seconds, so one read can fall into the gap: try again before saying no
    for ($try = 0; $try -lt 3; $try++) {
        try { return ([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - [int64](Get-Content $h -TotalCount 1 -ErrorAction Stop)) -lt 15 } catch { Start-Sleep -Milliseconds 100 }
    }
    return $false
}
