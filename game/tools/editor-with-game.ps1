<#
    editor-with-game.ps1: runs the Domesday editor in the background for as long as the game runs.

    Started (hidden) by the DomesdayBridge mod's "editor" module once per run of the game. It:
      1. does nothing if another copy of this watcher is already looking after the same port;
      2. does nothing if a Domesday editor already answers on the port (one the player started themselves
         is never touched);
      3. otherwise starts Domesday.exe hidden (--no-browser unless -OpenBrowser), and waits for the game;
      4. once the game has been gone for -GraceSec seconds, stops the editor it started (that process only),
         unless -KeepAfterGame is given or the editor holds an open save with unsaved edits, in which case it
         waits until those are written or undone (and goes back to watching if the game is started again).
    It keeps a small status file (-Status) fresh, which the mod reads to see that a watcher is alive.

    Status file:  line 1 = unix time, line 2 = "watching" or "done", then "key: value" lines.
#>
param(
    [Parameter(Mandatory = $true)][string]$Exe,
    [string]$Status = "",
    [int]$Port = 8765,
    [string]$GameProcess = "ManorLords-Win64-Shipping",
    [int]$GraceSec = 10,
    [int]$WaitForGameSec = 120,
    [switch]$OpenBrowser,
    [switch]$KeepAfterGame
)
$ErrorActionPreference = "Stop"
$script:info = [ordered]@{ watcherPid = $PID; port = $Port; exe = $Exe; game = $GameProcess; editorPid = ""; note = "" }

function Write-WatchStatus([string]$state, [string]$note) {
    if ($note) { $script:info.note = $note }
    if (-not $Status) { return }
    try {
        $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        $lines = @("$now", $state)
        foreach ($k in $script:info.Keys) { $lines += ("{0}: {1}" -f $k, $script:info[$k]) }
        $tmp = "$Status.tmp"
        [IO.File]::WriteAllText($tmp, ($lines -join "`n") + "`n", (New-Object System.Text.UTF8Encoding($false)))
        Move-Item -LiteralPath $tmp -Destination $Status -Force
    } catch { }
}

# $null when nothing answers; otherwise the editor's /api/status answer
function Get-EditorStatus {
    try { return Invoke-RestMethod -Uri "http://127.0.0.1:$Port/api/status" -TimeoutSec 3 -ErrorAction Stop } catch { return $null }
}
function Test-Unsaved($st) {
    return ($st -ne $null -and $st.open -eq $true -and $st.meta -ne $null -and $st.meta.dirty -eq $true)
}

# one watcher per port
$mutex = New-Object System.Threading.Mutex($false, "Local\DomesdayEditorWatcher_$Port")
$own = $false
try { $own = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $own = $true }
if (-not $own) { exit 0 }   # the other watcher keeps the status file; this one leaves no trace

try {
    Write-WatchStatus "watching" "starting"
    if (-not (Test-Path -LiteralPath $Exe -PathType Leaf)) { Write-WatchStatus "done" "the editor was not found at $Exe"; exit 2 }

    $st = Get-EditorStatus
    if ($st -ne $null) {
        $who = if ($st.app -eq "Domesday") { "a Domesday editor" } else { "another program" }
        Write-WatchStatus "done" "$who already answers on port $Port; it was not started here and will not be stopped"
        exit 0
    }

    # the game started this watcher, so it should be there; give a slow start a little time
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while (-not (Get-Process -Name $GameProcess -ErrorAction SilentlyContinue)) {
        if ($sw.Elapsed.TotalSeconds -gt $WaitForGameSec) { Write-WatchStatus "done" "the game ($GameProcess) is not running; the editor was not started"; exit 0 }
        Start-Sleep -Seconds 2
    }

    $exeArgs = @()
    if (-not $OpenBrowser) { $exeArgs += "--no-browser" }
    if ($Port -ne 8765) { $exeArgs += @("--port", "$Port") }
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $Exe
    $psi.Arguments = ($exeArgs -join " ")
    $psi.WorkingDirectory = Split-Path -Parent $Exe
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true          # a console program: it gets a console with no window
    $editor = $null
    try { $editor = [System.Diagnostics.Process]::Start($psi); if ($editor.WaitForExit(3000)) { $editor = $null } } catch { $editor = $null }
    if ($editor -eq $null) {
        # Smart App Control may block a freshly built exe: run the same code inside PowerShell (run.ps1) instead
        $runPs = Join-Path (Split-Path -Parent $Exe) "run.ps1"
        if (-not (Test-Path -LiteralPath $runPs)) { Write-WatchStatus "done" "the editor could not start (blocked by Windows?) and run.ps1 is missing"; exit 3 }
        $psi.FileName = "powershell.exe"
        $psi.Arguments = ('-NoProfile -ExecutionPolicy Bypass -File "{0}" {1}' -f $runPs, ($exeArgs -join " "))
        $editor = [System.Diagnostics.Process]::Start($psi)
    }
    $script:info.editorPid = $editor.Id
    Write-WatchStatus "watching" "editor started"

    # wait until it answers (for the status file only; nothing depends on it)
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $ready = $false
    while (-not $editor.HasExited -and $sw.Elapsed.TotalSeconds -lt 30) {
        if (Get-EditorStatus) { $ready = $true; break }
        Start-Sleep -Milliseconds 500
    }
    if ($editor.HasExited) { Write-WatchStatus "done" ("the editor stopped at once (exit code {0}); is port {1} in use?" -f $editor.ExitCode, $Port); exit 3 }
    Write-WatchStatus "watching" ($(if ($ready) { "editor running at http://localhost:$Port/" } else { "editor started but not answering yet" }))

    $goneSince = $null
    while ($true) {
        if ($editor.HasExited) { Write-WatchStatus "done" ("the editor was closed (exit code {0})" -f $editor.ExitCode); break }
        if (Get-Process -Name $GameProcess -ErrorAction SilentlyContinue) {
            if ($goneSince) { $goneSince = $null; Write-WatchStatus "watching" "the game is running again; editor kept" }
            else { Write-WatchStatus "watching" "" }
            Start-Sleep -Seconds 3
            continue
        }
        if (-not $goneSince) { $goneSince = Get-Date }
        if (((Get-Date) - $goneSince).TotalSeconds -lt $GraceSec) { Write-WatchStatus "watching" "the game has closed"; Start-Sleep -Seconds 2; continue }
        if ($KeepAfterGame) { Write-WatchStatus "done" "the game has closed; the editor was left running (KeepAfterGame)"; break }
        $st = Get-EditorStatus
        if (Test-Unsaved $st) {
            Write-WatchStatus "watching" ("the game has closed; waiting because {0} has unsaved edits in the editor" -f $st.meta.slot)
            Start-Sleep -Seconds 10
            continue
        }
        # The server answers one request at a time, so an answer just now means it is not in the middle of
        # writing a save: stop it straight after.
        try { if (-not $editor.HasExited) { $editor.Kill(); [void]$editor.WaitForExit(5000) } } catch { }
        Write-WatchStatus "done" "the game has closed; the editor it started was stopped"
        break
    }
} catch {
    Write-WatchStatus "done" ("watcher failed: " + $_.Exception.Message)
    exit 1
} finally {
    try { $mutex.ReleaseMutex() } catch { }
    $mutex.Dispose()
}
exit 0
