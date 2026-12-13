<#
    editor-launcher.ps1: the "Domesday" window that opens as Manor Lords starts.

    Started by the DomesdayBridge mod's editor module (mod_editor.lua) once per run of the game, as a hidden
    PowerShell that shows one Windows Forms window (the framework's own signed System.Windows.Forms and
    System.Drawing; nothing is compiled at run time, so Smart App Control has nothing new to judge). The window is a
    title screen: what Domesday is, the editor's address, and what the mod adds (read from whats-in.txt beside this
    script, so the list can change without touching code), with a countdown and three buttons.

        Countdown runs out      the window closes and the editor starts in the background
        Any key, or a click     stops the countdown; the window stays open to be read
        O                       open the editor in the browser now (it is started first if need be)
        Esc                     do not start the editor this time
        Close (or the X)        close the window; the editor starts as planned
        Open editor             as O
        Don't start the editor  as Esc

    The window stays on top while it counts down, so it is seen over the game, and gives the game its place back
    when it closes. The editor itself is run by the hidden watcher, editor-with-game.ps1, which this starts. If an
    editor already answers on the port, the window says so and closes after the countdown (O still opens it).

    The -Test* parameters are for trying it outside the game:
        -TestKeys "0.5=Space,1=Shot,2=Btn:Close"   key presses (any key name, O, Esc), "Click" (a click on the
                                                    window), "Btn:Close|Btn:Open|Btn:Skip" (a button), "Shot" (a
                                                    picture of the window), at those seconds
        -TestScreen <file.png>   the picture (taken at "Shot", or when the window closes) plus <file.png>.txt
                                 with what happened
        -TestNoBrowser           name the page instead of opening the browser
        -TestHidden              never show the window (it is still drawn for the picture)
#>
param(
    [Parameter(Mandatory = $true)][string]$Exe,
    [string]$Watcher = "",
    [string]$Status = "",
    [int]$Port = 8765,
    [string]$GameProcess = "ManorLords-Win64-Shipping",
    [int]$Seconds = 2,
    [string]$Info = "",
    [switch]$OpenBrowser,
    [switch]$KeepAfterGame,
    [string]$TestKeys = "",
    [switch]$TestNoBrowser,
    [string]$TestScreen = "",
    [switch]$TestHidden
)
$ErrorActionPreference = "Stop"
if (-not $Watcher) { $Watcher = Join-Path $PSScriptRoot "editor-with-game.ps1" }
if (-not $Info) { $Info = Join-Path $PSScriptRoot "whats-in.txt" }
$Url = "http://localhost:$Port/"
$Seconds = [Math]::Max(1, [Math]::Min(120, $Seconds))
$script:outcome = ""
$script:log = @()
$script:clock = [Diagnostics.Stopwatch]::StartNew()

# ---------------------------------------------------------------- the list (whats-in.txt)
function Read-Info {
    $o = @{ Banner = @(); Tagline = "the Manor Lords mod companion"; Version = ""; Groups = @() }
    if (Test-Path -LiteralPath $Info) {
        $cur = $null
        foreach ($line in [IO.File]::ReadAllLines($Info, [Text.Encoding]::UTF8)) {
            if ($line.Trim() -eq "" -or $line.TrimStart().StartsWith("#")) { continue }
            if ($line.StartsWith("@banner ")) { $o.Banner += $line.Substring(8).TrimEnd(); continue }
            if ($line -match '^@tagline\s+(.*)$') { $o.Tagline = $Matches[1].Trim(); continue }
            if ($line -match '^@version\s+(.*)$') { $o.Version = $Matches[1].Trim(); continue }
            if ($line -match '^==\s*([^|]+?)\s*(\|\s*(\w+)\s*)?$') {
                $cur = @{ Title = $Matches[1]; Colour = $Matches[3]; Items = New-Object System.Collections.ArrayList }
                $o.Groups += $cur
                continue
            }
            if ($cur -and $line -match '^\s*([-+?])\s+(.*)$') { [void]$cur.Items.Add(@{ Kind = $Matches[1]; Text = $Matches[2].Trim() }) }
        }
    }
    if ($o.Banner.Count -eq 0) { $o.Banner = @("D  O  M  E  S  D  A  Y") }
    $o.Version = $o.Version.Replace("{version}", "dev build")
    return $o
}

# ---------------------------------------------------------------- the editor's state
function Get-EditorStatus {
    try { return Invoke-RestMethod -Uri "http://127.0.0.1:$Port/api/status" -TimeoutSec 2 -ErrorAction Stop } catch { return $null }
}
# Something listens on the port? A listening port accepts within milliseconds, while Windows takes a second or
# two to give up on a closed one, so this waits 300 ms at most.
function Test-PortTaken {
    $c = New-Object System.Net.Sockets.TcpClient
    try { $t = $c.ConnectAsync("127.0.0.1", $Port); return ($t.Wait(300) -and $c.Connected) } catch { return $false } finally { $c.Close() }
}
function Test-WatcherAlive {
    $m = $null
    try { $alive = [System.Threading.Mutex]::TryOpenExisting("Local\DomesdayEditorWatcher_$Port", [ref]$m) } catch { $alive = $false }
    if ($m) { $m.Dispose() }
    return $alive
}
# the mod reads this file (io\editor_watch.txt); a watcher, when there is one, owns it
function Write-LauncherStatus([string]$note) {
    if (-not $Status -or (Test-WatcherAlive)) { return }
    try {
        $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
        $lines = @("$now", "done", "launcherPid: $PID", "port: $Port", "exe: $Exe", "game: $GameProcess", "editorPid: ", "note: $note")
        $tmp = "$Status.tmp"
        [IO.File]::WriteAllText($tmp, ($lines -join "`n") + "`n", (New-Object System.Text.UTF8Encoding($false)))
        Move-Item -LiteralPath $tmp -Destination $Status -Force
    } catch { }
}
function Start-Watcher {
    $ps = Join-Path $PSHOME "powershell.exe"
    $a = '-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File "{0}" -Exe "{1}" -Port {2} -GameProcess "{3}"' -f $Watcher, $Exe, $Port, $GameProcess
    if ($Status) { $a += ' -Status "{0}"' -f $Status }
    if ($OpenBrowser) { $a += " -OpenBrowser" }
    if ($KeepAfterGame) { $a += " -KeepAfterGame" }
    $psi = New-Object System.Diagnostics.ProcessStartInfo($ps, $a)
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true          # a console of its own with no window: nothing flashes
    $psi.WorkingDirectory = Split-Path -Parent $Watcher
    return [System.Diagnostics.Process]::Start($psi)
}
function Open-Editor {
    if ($TestNoBrowser) { $script:outcome += " [would open $Url]"; return }
    try { Start-Process $Url } catch { }
}

$editorFound = Test-Path -LiteralPath $Exe -PathType Leaf
$watcherFound = Test-Path -LiteralPath $Watcher -PathType Leaf
$mode = "start"
if (Test-PortTaken) {
    $st = Get-EditorStatus
    $mode = if ($st -ne $null -and $st.app -eq "Domesday") { "running" } else { "busy" }
} elseif (-not $editorFound -or -not $watcherFound) { $mode = "missing" }
$screen = Read-Info

# ---------------------------------------------------------------- the window
$script:action = $null
$script:counting = $true
$script:shot = $false
$haveUi = $true
try { Add-Type -AssemblyName System.Windows.Forms; Add-Type -AssemblyName System.Drawing } catch { $haveUi = $false }

if ($haveUi) {
    $Palette = @{ Yellow = "#F2C94C"; DarkYellow = "#C9A227"; Green = "#6FCF97"; DarkGreen = "#3E9B6A"; Cyan = "#56CCF2"; DarkCyan = "#2D9CDB"
                  Magenta = "#D98EE8"; DarkMagenta = "#A05EB5"; Red = "#EB5757"; DarkRed = "#A33A2F"; Blue = "#7B9CFF"; DarkBlue = "#3F5BC4"
                  White = "#F2F2F2"; Gray = "#C4C4C4"; DarkGray = "#7C8088"; Black = "#000000" }
    function Get-Colour([string]$name, [string]$fallback = "Gray") {
        foreach ($k in $Palette.Keys) { if ($k -eq $name) { return [Drawing.ColorTranslator]::FromHtml($Palette[$k]) } }
        return [Drawing.ColorTranslator]::FromHtml($Palette[$fallback])
    }
    $Back = [Drawing.ColorTranslator]::FromHtml("#15171C"); $Rule = [Drawing.ColorTranslator]::FromHtml("#2C3038")
    $Shadow = [string]::Concat([char]0x2550, [char]0x2551, [char]0x2554, [char]0x2557, [char]0x255A, [char]0x255D)
    $TR = [System.Windows.Forms.TextRenderer]
    $OneLine = [System.Windows.Forms.TextFormatFlags]"NoPrefix, NoPadding, SingleLine"
    $Wrap = [System.Windows.Forms.TextFormatFlags]"NoPrefix, NoPadding, WordBreak"
    $fBanner = New-Object Drawing.Font("Consolas", 11)
    $fTag = New-Object Drawing.Font("Segoe UI", 12)
    $fText = New-Object Drawing.Font("Segoe UI", 10)
    $fHead = New-Object Drawing.Font("Segoe UI", 10, [Drawing.FontStyle]::Bold)
    $fItem = New-Object Drawing.Font("Segoe UI", 9.75)
    $fCount = New-Object Drawing.Font("Segoe UI", 13, [Drawing.FontStyle]::Bold)
    $fHint = New-Object Drawing.Font("Segoe UI", 9.5)
    function Get-TextWidth([string]$t, $font) { return $TR::MeasureText($t, $font, (New-Object Drawing.Size(0, 0)), $OneLine).Width }
    function Get-TextHeight([string]$t, $font, [int]$w) { return $TR::MeasureText($t, $font, (New-Object Drawing.Size($w, 0)), $Wrap).Height }

    # ---- layout: everything is placed once here and drawn by the Paint handler
    $M = 28                                                             # margin
    $cw = (Get-TextWidth ([string][char]0x2588 * 60) $fBanner) / 60.0  # Consolas cell width
    $bRow = $fBanner.Height - 2
    $bw = 0; foreach ($b in $screen.Banner) { $bw = [Math]::Max($bw, $b.Length) }
    function Get-Blocks([int]$colW) {
        $blocks = @()
        foreach ($g in $screen.Groups) {
            $items = @(); $h = $fHead.Height + 4
            foreach ($it in $g.Items) {
                $t = $it.Text; if ($it.Kind -eq "?") { $t += "  (coming)" }
                $ih = Get-TextHeight $t $fItem ($colW - 18)
                $items += @{ Text = $t; Kind = $it.Kind; H = $ih }; $h += $ih + 3
            }
            $blocks += , @{ Title = $g.Title.ToUpperInvariant(); Colour = (Get-Colour $g.Colour "Yellow"); Items = $items; H = $h }
        }
        return , $blocks
    }
    function Split-Blocks($blocks, [int]$columns) {
        $n = $blocks.Count; $gap = 14
        $span = { param($i, $j) $h = 0; for ($k = $i; $k -lt $j; $k++) { $h += $blocks[$k].H }; if ($j -gt $i) { $h += ($j - $i - 1) * $gap }; $h }
        $cuts = @(0, $n); $best = & $span 0 $n
        if ($columns -eq 2) { for ($a = 1; $a -lt $n; $a++) { $h = [Math]::Max((& $span 0 $a), (& $span $a $n)); if ($h -lt $best) { $best = $h; $cuts = @(0, $a, $n) } } }
        elseif ($columns -eq 3) { for ($a = 1; $a -lt $n - 1; $a++) { for ($b = $a + 1; $b -lt $n; $b++) {
            $h = [Math]::Max([Math]::Max((& $span 0 $a), (& $span $a $b)), (& $span $b $n)); if ($h -lt $best) { $best = $h; $cuts = @(0, $a, $b, $n) } } } }
        return @{ Cuts = $cuts; H = $best; Gap = $gap }
    }
    $area = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    $headH = 18 + $screen.Banner.Count * $bRow + 14 + $fTag.Height + 8 + $fText.Height + 18
    $footH = 18 + $fCount.Height + 6 + 10 + 10 + $fHint.Height + 18 + 34 + 20
    $colW = 390; $columns = 2
    $blocks = Get-Blocks $colW; $split = Split-Blocks $blocks $columns
    if (($headH + $split.H + $footH + 40) -gt $area.Height -and ($M * 2 + 3 * $colW + 2 * 34) -le $area.Width) { $columns = 3; $split = Split-Blocks $blocks $columns }
    $W = [int][Math]::Max($M * 2 + $columns * $colW + ($columns - 1) * 34, $M * 2 + $bw * $cw)
    $listTop = $headH; $countTop = $listTop + $split.H + 18
    $H = [int]($countTop + $footH - 18)

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "Domesday"
    $form.ClientSize = New-Object Drawing.Size($W, $H)
    $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedSingle
    $form.MaximizeBox = $false; $form.MinimizeBox = $true
    $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $form.BackColor = $Back
    $form.TopMost = $true
    $form.KeyPreview = $true
    $form.ShowInTaskbar = $true
    $bf = [Reflection.BindingFlags]"NonPublic, Instance"
    [System.Windows.Forms.Control].GetProperty("DoubleBuffered", $bf).SetValue($form, $true, $null)
    $setStyle = [System.Windows.Forms.Control].GetMethod("SetStyle", $bf)
    try { $form.Icon = [Drawing.Icon]::ExtractAssociatedIcon((Join-Path $PSHOME "powershell.exe")) } catch { }

    # ---- buttons: ordinary clickable buttons that hand the keyboard straight back to the window, so Space or
    #      Enter can never press one by accident (every key goes to the window's own handler)
    function New-Button([string]$text, [string]$hex, [int]$width) {
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $text; $b.Width = $width; $b.Height = 34
        $b.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $b.FlatAppearance.BorderColor = [Drawing.ColorTranslator]::FromHtml("#4A505C")
        $b.BackColor = [Drawing.ColorTranslator]::FromHtml($hex); $b.ForeColor = [Drawing.Color]::White
        $b.Font = $fText; $b.TabStop = $false; $b.Cursor = [System.Windows.Forms.Cursors]::Hand
        $b.Add_GotFocus({ try { $form.ActiveControl = $null } catch { } })
        $b.Add_PreviewKeyDown({ param($s, $e) $e.IsInputKey = $true })
        $b.Add_KeyDown({ param($s, $e) try { $e.SuppressKeyPress = $true; $e.Handled = $true } catch { } })
        return $b
    }
    $btnClose = New-Button "Close" "#2F6F4F" 120
    $btnOpen = New-Button "Open editor" "#2A3F66" 140
    $btnSkip = New-Button "Don't start the editor" "#4A2E2E" 200
    $buttons = @($btnClose)
    if ($mode -eq "start" -or $mode -eq "running") { $buttons = @($btnOpen) + $buttons }
    if ($mode -eq "start") { $buttons = @($btnSkip) + $buttons }
    $x = $W - $M
    for ($i = $buttons.Count - 1; $i -ge 0; $i--) { $x -= $buttons[$i].Width; $buttons[$i].Location = New-Object Drawing.Point($x, ($H - 34 - 20)); $form.Controls.Add($buttons[$i]); $x -= 10 }
    $countRect = New-Object Drawing.Rectangle(0, $countTop, $W, ($H - 34 - 24 - $countTop))

    # ---- what the countdown area says
    function Get-CountText {
        $left = [Math]::Max(0, $Seconds - $script:run.Elapsed.TotalSeconds)
        $n = [int][Math]::Ceiling($left)
        if ($script:counting) {
            switch ($mode) {
                "start"   { $big = "Starting the editor in $n s"; $hint = "Press any key or click to stop the countdown and read.    O: open the editor now    Esc: don't start it this time" }
                "running" { $big = "The editor is already running. Closing in $n s"; $hint = "Press any key or click to keep this window open.    O: open the editor" }
                default   { $big = "Closing in $n s"; $hint = "Press any key or click to keep this window open." }
            }
        } else {
            if ($mode -eq "start") { $big = "Countdown stopped. Take your time."; $hint = "The editor starts when you close this window.    O: open the editor now    Esc: don't start it this time" }
            else { $big = "Countdown stopped."; $hint = "Close this window when you are done." }
        }
        return @{ Big = $big; Hint = $hint; Left = $left }
    }

    $form.Add_Paint({
        param($s, $e)
        try {
            $g = $e.Graphics
            # banner: blocks in gold, the shadow lines in dark red
            $bx = [int](($W - $bw * $cw) / 2); $y = 18
            for ($r = 0; $r -lt $screen.Banner.Count; $r++) {
                $row = $screen.Banner[$r]; $fg = if ($r -lt 3) { Get-Colour "Yellow" } else { Get-Colour "DarkYellow" }; $sh = Get-Colour "DarkRed"
                $start = 0
                while ($start -lt $row.Length) {
                    $isSh = $Shadow.IndexOf($row[$start]) -ge 0; $end = $start
                    while ($end -lt $row.Length -and (($Shadow.IndexOf($row[$end]) -ge 0) -eq $isSh)) { $end++ }
                    $run = $row.Substring($start, $end - $start)
                    if ($run.Trim()) { $TR::DrawText($g, $run, $fBanner, (New-Object Drawing.Point([int]($bx + $start * $cw), $y)), $(if ($isSh) { $sh } else { $fg }), $OneLine) }
                    $start = $end
                }
                $y += $bRow
            }
            $y += 14
            # tagline and version
            $p1 = "Domesday, "; $p2 = $screen.Tagline; $p3 = if ($screen.Version) { "     " + $screen.Version } else { "" }
            $tw = (Get-TextWidth $p1 $fTag) + (Get-TextWidth $p2 $fTag) + (Get-TextWidth $p3 $fText)
            $x = [int](($W - $tw) / 2)
            $TR::DrawText($g, $p1, $fTag, (New-Object Drawing.Point($x, $y)), (Get-Colour "White"), $OneLine); $x += Get-TextWidth $p1 $fTag
            $TR::DrawText($g, $p2, $fTag, (New-Object Drawing.Point($x, $y)), (Get-Colour "Cyan"), $OneLine); $x += Get-TextWidth $p2 $fTag
            $TR::DrawText($g, $p3, $fText, (New-Object Drawing.Point($x, ($y + 3))), (Get-Colour "DarkGray"), $OneLine)
            $y += $fTag.Height + 8
            # the editor's address
            switch ($mode) {
                "start"   { $a1 = "The editor is starting at"; $a1c = Get-Colour "Gray" }
                "running" { $a1 = "The editor is already running at"; $a1c = Get-Colour "Gray" }
                "busy"    { $a1 = "Another program uses port $Port, so the editor cannot start at"; $a1c = Get-Colour "Red" }
                default   { $a1 = "The editor was not found (see its Game link panel). Its address would be"; $a1c = Get-Colour "Red" }
            }
            $uw = (Get-TextWidth $Url $fText) + 14; $aw = (Get-TextWidth $a1 $fText) + 10 + $uw
            $x = [int](($W - $aw) / 2)
            $TR::DrawText($g, $a1, $fText, (New-Object Drawing.Point($x, $y)), $a1c, $OneLine); $x += (Get-TextWidth $a1 $fText) + 10
            $ub = New-Object Drawing.SolidBrush([Drawing.ColorTranslator]::FromHtml("#1F5D3B")); $g.FillRectangle($ub, $x, ($y - 2), $uw, ($fText.Height + 4)); $ub.Dispose()
            $TR::DrawText($g, $Url, $fText, (New-Object Drawing.Point(($x + 7), $y)), (Get-Colour "White"), $OneLine)
            $pen = New-Object Drawing.Pen($Rule); $g.DrawLine($pen, $M, ($listTop - 10), ($W - $M), ($listTop - 10))
            # the list
            for ($c = 0; $c -lt $split.Cuts.Count - 1; $c++) {
                $x = $M + $c * ($colW + 34); $y = $listTop
                for ($k = $split.Cuts[$c]; $k -lt $split.Cuts[$c + 1]; $k++) {
                    $bl = $blocks[$k]
                    $sq = New-Object Drawing.SolidBrush($bl.Colour); $g.FillRectangle($sq, $x, ($y + 5), 9, 9); $sq.Dispose()
                    $TR::DrawText($g, $bl.Title, $fHead, (New-Object Drawing.Point(($x + 16), $y)), $bl.Colour, $OneLine)
                    $y += $fHead.Height + 4
                    foreach ($it in $bl.Items) {
                        $mark = [string][char]0x2022; $fg = Get-Colour "Gray"; $mc = $bl.Colour
                        if ($it.Kind -eq "+") { $mark = "+"; $fg = Get-Colour "White" }
                        if ($it.Kind -eq "?") { $mark = [string][char]0x00B7; $fg = Get-Colour "DarkGray"; $mc = $fg }
                        $TR::DrawText($g, $mark, $fItem, (New-Object Drawing.Point(($x + 4), $y)), $mc, $OneLine)
                        $TR::DrawText($g, $it.Text, $fItem, (New-Object Drawing.Rectangle(($x + 18), $y, ($colW - 18), $it.H)), $fg, $Wrap)
                        $y += $it.H + 3
                    }
                    $y += $split.Gap
                }
            }
            $g.DrawLine($pen, $M, ($countTop - 8), ($W - $M), ($countTop - 8)); $pen.Dispose()
            # the countdown
            $ct = Get-CountText
            $y = $countTop + 6
            $TR::DrawText($g, $ct.Big, $fCount, (New-Object Drawing.Point($M, $y)), $(if ($script:counting) { Get-Colour "Yellow" } else { Get-Colour "Cyan" }), $OneLine)
            $y += $fCount.Height + 6
            $barW = $W - 2 * $M
            $bg = New-Object Drawing.SolidBrush([Drawing.ColorTranslator]::FromHtml("#2A2D34")); $g.FillRectangle($bg, $M, $y, $barW, 8); $bg.Dispose()
            if ($script:counting) { $fb = New-Object Drawing.SolidBrush((Get-Colour "Yellow")); $g.FillRectangle($fb, $M, $y, [int]($barW * $ct.Left / $Seconds), 8); $fb.Dispose() }
            $y += 18
            $TR::DrawText($g, $ct.Hint, $fHint, (New-Object Drawing.Point($M, $y)), (Get-Colour "Gray"), $OneLine)
        } catch { $script:log += "paint: " + $_.Exception.Message }
    })

    function Save-Shot {
        if (-not $TestScreen -or $script:shot) { return }
        $script:shot = $true
        try {
            $bmp = New-Object Drawing.Bitmap($form.Width, $form.Height)
            $form.DrawToBitmap($bmp, (New-Object Drawing.Rectangle(0, 0, $form.Width, $form.Height)))
            $bmp.Save($TestScreen, [Drawing.Imaging.ImageFormat]::Png); $bmp.Dispose()
        } catch { $script:log += "shot: " + $_.Exception.Message }
    }
    function Stop-Countdown {
        if (-not $script:counting) { return }
        $script:counting = $false; $script:run.Stop()
        $form.TopMost = $false                    # it no longer needs to sit over the game
        $form.Invalidate($countRect)
    }
    function Close-Window([string]$why) {
        if (-not $script:action) { $script:action = $why }
        Save-Shot
        if ($TestHidden) { $script:ctx.ExitThread() } else { $form.Close() }
    }
    function Invoke-Key([string]$key) {
        $script:log += ("{0}@{1:0.0}" -f $key, $script:clock.Elapsed.TotalSeconds)
        switch -regex ($key) {
            '^(ShiftKey|ControlKey|Menu|LShiftKey|RShiftKey|LControlKey|RControlKey|LMenu|RMenu|LWin|RWin)$' { return }
            '^O$' { if ($mode -eq "start" -or $mode -eq "running") { Close-Window "open" }; return }
            '^Escape$' { Close-Window "skip"; return }
            default { Stop-Countdown }
        }
    }
    $form.Add_PreviewKeyDown({ param($s, $e) $e.IsInputKey = $true })      # arrows and Tab too
    $form.Add_KeyDown({ param($s, $e) try { $e.SuppressKeyPress = $true; Invoke-Key $e.KeyCode.ToString() } catch { $script:log += "key: " + $_.Exception.Message } })
    $form.Add_MouseDown({ try { Stop-Countdown } catch { } })
    $btnClose.Add_Click({ Close-Window "close" })
    $btnOpen.Add_Click({ Close-Window "open" })
    $btnSkip.Add_Click({ Close-Window "skip" })
    $form.Add_FormClosing({ if (-not $script:action) { $script:action = "close" }; Save-Shot })
    $form.Add_Shown({ try { $form.WindowState = [System.Windows.Forms.FormWindowState]::Normal; $form.Activate(); $form.ActiveControl = $null } catch { } })

    # test keys: "0.5=Space,1=Shot,2=Btn:Close"
    $script:queue = New-Object System.Collections.ArrayList
    foreach ($k in ($TestKeys -split ',')) {
        if ($k -match '^\s*([\d.]+)\s*=\s*([\w:]+)\s*$') {
            $name = switch ($Matches[2].ToLowerInvariant()) { "space" { "Space" } "esc" { "Escape" } "enter" { "Return" } default { $Matches[2] } }
            [void]$script:queue.Add(@{ At = [double]$Matches[1]; Key = $name })
        }
    }
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = 100
    $timer.Add_Tick({
        try {
            while ($script:queue.Count -gt 0 -and $script:queue[0].At -le $script:clock.Elapsed.TotalSeconds) {
                $k = $script:queue[0].Key; $script:queue.RemoveAt(0)
                switch -regex ($k) {
                    '^Shot$' { $script:shot = $false; Save-Shot }
                    '^Click$' { $script:log += ("Click@{0:0.0}" -f $script:clock.Elapsed.TotalSeconds); Stop-Countdown }
                    '^Btn:Close$' { $script:log += "Btn:Close"; Close-Window "close" }       # what the buttons' Click handlers do
                    '^Btn:Open$' { $script:log += "Btn:Open"; Close-Window "open" }
                    '^Btn:Skip$' { $script:log += "Btn:Skip"; Close-Window "skip" }
                    default { Invoke-Key $k }
                }
            }
            if (-not $script:stateNoted -and $script:clock.Elapsed.TotalSeconds -ge 0.5) { $script:stateNoted = $true; $script:log += ("window:{0},visible:{1},topmost:{2},focused:{3}" -f $form.WindowState, $form.Visible, $form.TopMost, $form.ContainsFocus) }
            if ($script:action) { return }
            if ($TestHidden -and $script:clock.Elapsed.TotalSeconds -gt 60) { Close-Window "test-limit"; return }
            if ($script:counting -and $script:run.Elapsed.TotalSeconds -ge $Seconds) { Close-Window "timeout"; return }
            if ($script:counting) { $form.Invalidate($countRect) }
        } catch { $script:log += "tick: " + $_.Exception.Message }
    })

    $script:shownAfter = $script:clock.Elapsed.TotalSeconds
    $script:clock.Restart()                 # -TestKeys times count from here
    $script:run = [Diagnostics.Stopwatch]::StartNew()
    $timer.Start()
    if ($TestHidden) {
        [void]$form.Handle                  # created but never shown
        $script:ctx = New-Object System.Windows.Forms.ApplicationContext
        [System.Windows.Forms.Application]::Run($script:ctx)
    } else {
        [System.Windows.Forms.Application]::EnableVisualStyles()
        [void]$form.ShowDialog()
    }
    $timer.Stop()
    $form.Dispose()
} else {
    $script:action = "timeout"              # no window could be shown: do what the countdown would have done
    $script:shownAfter = 0
    $script:log += "Windows Forms could not be loaded"
}

# ---------------------------------------------------------------- and then
$action = $script:action
$script:outcome = $action
try {
    switch ($mode) {
        "start" {
            if ($action -eq "skip") { Write-LauncherStatus "not started this time (chosen in the start-up window)"; break }
            $w = Start-Watcher
            $script:outcome += " watcher $($w.Id)"
            if ($action -ne "open") { break }
            $sw = [Diagnostics.Stopwatch]::StartNew(); $up = $false
            while ($sw.Elapsed.TotalSeconds -lt 30) { if (Get-EditorStatus) { $up = $true; break }; Start-Sleep -Milliseconds 400 }
            if ($up) { Open-Editor } else { $script:outcome += " [no answer in 30 s]" }
        }
        "running" { if ($action -eq "open") { Open-Editor } }
        default { Write-LauncherStatus $(if ($mode -eq "busy") { "port $Port is used by another program; the editor was not started" } else { "the editor or its watcher was not found ($Exe)" }) }
    }
} catch {
    $script:outcome += " [failed: $($_.Exception.Message)]"
    Write-LauncherStatus ("the start-up window could not start the editor: " + $_.Exception.Message)
}
if ($TestScreen) {
    $txt = "outcome: {0}; mode {1}; window shown after {2:0.00} s; open for {3:0.0} s; events: {4}" -f $script:outcome, $mode, $script:shownAfter, $script:clock.Elapsed.TotalSeconds, ($script:log -join " ")
    try { [IO.File]::WriteAllText("$TestScreen.txt", $txt) } catch { }
}
exit 0
