<#
.SYNOPSIS
    Installs Masterwork for Manor Lords: the mod (its folder in the game is DomesdayBridge), and UE4SS (the mod loader
    the mod runs in) when the game has none. The mod only: the save editor is a separate program with its own start
    file. Double-click Install.cmd to run it.

.DESCRIPTION
    Nothing has to be typed. The installer:
      1. finds Manor Lords: the running game, then Steam, Epic and GOG (or -GameDir, if it is somewhere else). When it
         is not found and there is a screen to ask on, a Windows folder window opens and the player picks the game's
         folder. A Game Pass copy (Content\ManorLords\Binaries\WinGDK) is recognised and refused in plain words:
         nothing here has been tried on that layout, so nothing is put into it;
      2. prints one block, "This is what I found": the game's folder and store, UE4SS (in the game or not, which
         build) and the mod (installed or not, which version). Nothing has been changed up to there;
      3. UE4SS: when the game has none, it explains what UE4SS is and where it goes, asks one question, and then
         puts the tested UE4SS next to the game's program. The copy comes from this folder when it brings one
         (UE4SS\, in a release folder). Otherwise the installer downloads the official release from github.com,
         checks its size and SHA-256 before opening it, and prepares it the same way (or it uses a zip you already
         downloaded: -UE4SSZip, or the zip lying next to Install.cmd). When the game already has UE4SS, it is left
         as it is: the same build is simply used, another build is kept and named;
      4. copies the mod's scripts into ue4ss\Mods\DomesdayBridge\Scripts. The player's data\ folder there (records,
         settings, per-save copies) is never touched;
      5. switches the mod on in ue4ss\Mods\mods.txt (above UE4SS's built-in Keybinds entry).
    The plugins folder is copied too. The player's plugins.txt there (which plugins are on) is never overwritten:
    lines for plugins that are new in this version are added to its end, switched off, and nothing else in it changes.
    The native helper's sources (native\, beside Scripts\) are copied too, without a word: the framework's native
    service is off by default. No .dll or .exe is ever copied from there, and nothing is built.
    Which version was put in, and which files went into native\, is written to
    ue4ss\Mods\DomesdayBridge\installed-version.txt (a release folder names its version in version.txt beside this
    file; a copy of the repository has none and is recorded as such).
    The save editor is not this installer's business. It never builds it, and it neither writes nor removes
    ue4ss\Mods\DomesdayBridge\editor_location.txt: that file belongs to the editor's own switch "Start with the
    game". (-WithEditor, a temporary switch for the developer's PC, still runs the old editor section: it builds
    Domesday.exe from the editor's source, checks that Windows lets it run, and writes the location file.)
    Run it again at any time to update. -WhatIf shows every change it would make and changes nothing.
    -Uninstall (uninstall.ps1, Uninstall.cmd) takes the mod out and keeps the player's data\ folder, and their
    plugins.txt when it holds choices of their own (-RemoveRecords takes those out too); it offers to take UE4SS out
    as well, but only when this installer put it there.
    The spare copy: the mod keeps a second copy of the player's settings and records outside the game's folder, in
    %LOCALAPPDATA%\ManorLords\Saved\Domesday (settings.lua, the record files, saves\, plugins.txt, and the mod's
    stamp mirror.lua), because a mod manager can empty the whole ue4ss folder. The mod never makes folders, so this
    installer makes that folder (and README.txt in it). When the mod's folder in the game holds no settings and the
    spare copy has a stamp, the installer brings the copy back: into data\, data\saves\, plugins\plugins.txt and
    plugins\templates.lua, never over a file that is there (a file left as <name>.tmp by a hard stop comes back
    under its plain name; an empty or damaged one does not come back), and it writes the stamp's pairing mark to data\mirror_mark.txt. An uninstall
    keeps the spare copy and says where it is; -RemoveRecords removes it too.
    -CopyLogs (copy-logs.cmd, beside this file) changes nothing in the game: it puts the end of UE4SS's log and the
    mod's own log lines on the clipboard, for a bug report.

.PARAMETER GameDir    The Manor Lords folder (the one holding ManorLords\Binaries\Win64). Only needed when it is not found.
.PARAMETER WithEditor Temporary, for the developer's PC: also build the save editor and write its location file.
.PARAMETER NoEditor   No longer needed (the installer installs the mod only). Accepted so that an old command still runs.
.PARAMETER Build      With -WithEditor: build Domesday.exe from the editor's source even when there is one.
.PARAMETER Yes        Answer yes to every question (unattended). That includes the download of UE4SS. No window is
                      opened to ask for the game's folder: when the game is not found, the installer stops and says so.
.PARAMETER UE4SSZip   The UE4SS release zip, if you downloaded it yourself. It must be the release this installer was
                      tested with (the file and its checks are named at the top of ue4ss-bundle.ps1). Nothing is
                      downloaded then.
.PARAMETER Uninstall  Take the mod out (and UE4SS, if this installer put it there and the answer is yes).
.PARAMETER KeepUE4SS  With -Uninstall: leave UE4SS in the game without asking.
.PARAMETER RemoveRecords With -Uninstall: also remove the player's records and settings (data\) and their plugins.txt.
                      Never implied by -Yes.
.PARAMETER CopyLogs   Put UE4SS's log and the mod's own log lines on the clipboard, for a bug report. Changes nothing
                      in the game.
.PARAMETER LogsOut    With -CopyLogs: write that text to this file and leave the clipboard alone.
.PARAMETER MirrorDir  The folder of the spare copy, for tests and odd set-ups. Default:
                      %LOCALAPPDATA%\ManorLords\Saved\Domesday.
.PARAMETER NoSearch   For tests: do not look for the game (the installer then behaves as on a PC where none is found).

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File game\installer\install.ps1 -WhatIf
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$GameDir = "",
    [switch]$WithEditor,
    [switch]$NoEditor,
    [switch]$Build,
    [switch]$Yes,
    [string]$UE4SSZip = "",
    [switch]$Uninstall,
    [switch]$KeepUE4SS,
    [switch]$RemoveRecords,
    [switch]$CopyLogs,
    [string]$LogsOut = "",
    [switch]$NoSearch,
    [string]$MirrorDir = ""
)
$ErrorActionPreference = "Stop"
$AppId = "1363080"              # Manor Lords on Steam
$ModName = "DomesdayBridge"     # the mod's folder in the game. Not renamed: every installed player's records hang on it
$Product = "Masterwork"         # what the player installs (Domesday is the framework inside it)
$GameExe = "ManorLords-Win64-Shipping.exe"
$GamePassExe = "ManorLords-WinGDK-Shipping.exe"     # the Xbox PC Game Pass copy's program: recognised, not supported
$RecordName = "domesday-installed-ue4ss.txt"
$VersionName = "installed-version.txt"              # in the installed mod's folder: which version this installer put in
$Port = 8765
# $Root is the top folder: the one that holds Install.cmd, the mod's source (game\DomesdayBridge) and, in a release,
# UE4SS\. This file sits two folders below it, in game\installer\ (mod\installer\ once game\ is renamed), with
# uninstall.ps1, ue4ss-bundle.ps1 and copy-logs.cmd beside it.
$Root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$EditorDir = Join-Path $Root "editor"   # only -WithEditor looks there
$Utf8 =New-Object System.Text.UTF8Encoding($false)
$DryRun = [bool]$WhatIfPreference
$script:TempDir = $null         # the folder a downloaded UE4SS is checked and unpacked in; always removed again
$script:noAnswer = $false       # true once a question could not be answered (no keyboard): told apart from a "no"

function Say([string]$text) { Write-Host $text }
function Dim([string]$text) { Write-Host $text -ForegroundColor DarkGray }
function Good([string]$text) { Write-Host $text -ForegroundColor Green }
function Warn([string]$text) { Write-Host $text -ForegroundColor Yellow }
function Remove-TempDir {
    if ($script:TempDir -and (Test-Path -LiteralPath $script:TempDir)) { try { Remove-Item -LiteralPath $script:TempDir -Recurse -Force -WhatIf:$false -Confirm:$false } catch { } }
    $script:TempDir = $null
}
function Stop-Install([string]$text) { Remove-TempDir; Write-Host ""; Write-Host "STOPPED: $text" -ForegroundColor Yellow; Write-Host "Nothing more was changed."; exit 1 }
function Get-Sha([string]$path) { $sha = [Security.Cryptography.SHA256]::Create(); try { return [Convert]::ToBase64String($sha.ComputeHash([IO.File]::ReadAllBytes($path))) } finally { $sha.Dispose() } }
function First-Existing([string[]]$paths) { foreach ($p in $paths) { if ($p -and (Test-Path -LiteralPath $p)) { return (Resolve-Path -LiteralPath $p).Path } }; return $null }
function Test-Inside([string]$path, [string]$folder) {
    if (-not $path -or -not $folder) { return $false }
    $a = [IO.Path]::GetFullPath($path).TrimEnd('\') + '\'; $b = [IO.Path]::GetFullPath($folder).TrimEnd('\') + '\'
    return $a.StartsWith($b, [StringComparison]::OrdinalIgnoreCase)
}
# yes or no from the player. -Yes answers yes; a dry run goes on as if yes (nothing is changed anyway).
function Ask([string]$question, [bool]$default) {
    if ($Yes) { Say "$question  yes (-Yes)"; return $true }
    if ($DryRun) { Say "$question  (a real run asks here; this dry run goes on as if the answer were yes)"; return $true }
    $hint = if ($default) { "[Y/n]" } else { "[y/N]" }
    $answer = $null; $read = $true
    try { $answer = Read-Host "$question $hint" } catch { $read = $false }
    # nothing to read an answer from (a run with no keyboard): that is not a "no" the player gave, so say why it stops
    if (-not $read -or $answer -eq $null) { $script:noAnswer = $true; Warn "(No answer can be given here. Run it again with -Yes to agree in advance.)"; return $false }
    $a = $answer.Trim().ToLowerInvariant()
    if ($a -eq "") { return $default }
    return $a.StartsWith("y")
}

Say ""
Say "$Product for Manor Lords: $(if ($Uninstall) { 'uninstall' } elseif ($CopyLogs) { 'copy the logs for a bug report' } else { 'install' })"
if ($DryRun) { Warn "Dry run (-WhatIf): this shows what would be done and changes nothing." }
Say ""

# ---------------------------------------------------------------- the UE4SS Masterwork was tested with
# Which UE4SS release this installer downloads and accepts (address, size, SHA-256) is written in ONE place: the top
# of ue4ss-bundle.ps1, next to this file. make-release.ps1 reads the same file. To move to a newer UE4SS, change it
# there; the steps are written above the values.
$Pinned = Join-Path $PSScriptRoot "ue4ss-bundle.ps1"
if (-not (Test-Path -LiteralPath $Pinned)) {
    Stop-Install "a file of the installer is missing: ue4ss-bundle.ps1 should be next to install.ps1, in $PSScriptRoot. Download $Product again and unpack all of it."
}
. $Pinned
$TestedBuild = $UE4SSPinned.Build       # the UE4SS build Masterwork was tested with
$TestedText = "UE4SS $($UE4SSPinned.Version)"

# ---------------------------------------------------------------- where this folder is
if ($Root -match '\\Temp\d*\\' -and $Root -match '\.zip') {
    Stop-Install "this is running from inside the zip file. Right-click the zip, choose `"Extract All...`", open the folder that comes out, and double-click Install.cmd there."
}
$SaveRoot = Join-Path $env:LOCALAPPDATA "ManorLords"
if (Test-Inside $Root $SaveRoot) {
    Stop-Install "this folder is inside $SaveRoot, which Steam Cloud copies around. Move this folder somewhere else (for example Documents\$Product) and run Install.cmd there."
}
# The spare copy of the player's settings and records (the "mirror"): a folder beside the game's SaveGames folder,
# never inside it. The game side writes into it while the game runs and stamps it (mirror.lua); it never makes the
# folder, so this installer does. The layout is the game side's and is kept to exactly:
#   settings.lua, the record files under their own names (from the mod's data\), saves\*.lua (from data\saves\),
#   plugins.txt and templates.lua (from plugins\), mirror.lua (the stamp, with a line  mark = "<text>"), README.txt.
# The live side of that mark is data\mirror_mark.txt in the mod's folder.
if (-not $MirrorDir -and $env:LOCALAPPDATA) { $MirrorDir = Join-Path $SaveRoot "Saved\Domesday" }
if ($MirrorDir) { $MirrorDir = [IO.Path]::GetFullPath($MirrorDir).TrimEnd('\') }
$MirrorStamp = if ($MirrorDir) { Join-Path $MirrorDir "mirror.lua" } else { "" }
$MirrorReadme = "This folder holds a spare copy of the $Product mod's settings and records for Manor Lords, kept here because mod managers empty the mod loader's folder next to the game.`r`n" +
                "The mod refreshes it while you play, and the mod's Install.cmd brings it back when the settings in the game are gone.`r`n" +
                "Deleting this folder loses only the spare copy.`r`n"
# Which file of the spare copy stands for <name>. The mod writes every file as <name>.tmp first, removes <name>, and
# renames (Bridge.atomicWrite): a hard stop of the PC in between leaves only <name>.tmp, and a hard stop just after a
# write can leave a file empty or full of NUL bytes. So: <name> when it is there, not empty and free of NUL bytes;
# else <name>.tmp under the same test; else nothing ($null). Returns @{ Path; Tmp }.
function Test-SpareFile([string]$path) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $false }
    try { $bytes = [IO.File]::ReadAllBytes($path) } catch { return $false }
    return ($bytes.Length -gt 0 -and [Array]::IndexOf($bytes, [byte]0) -lt 0)
}
function Get-SpareFile([string]$dir, [string]$name) {
    $plain = Join-Path $dir $name
    if (Test-SpareFile $plain) { return @{ Path = $plain; Tmp = $false } }
    if (Test-SpareFile "$plain.tmp") { return @{ Path = "$plain.tmp"; Tmp = $true } }
    return $null
}
# files of the spare copy that are not records: the stamp, the note, the plugins list and the templates (they have
# their own place: plugins\), and anything that is a program (never brought into the game's folder from there)
$MirrorNotRecords = @("mirror.lua", "readme.txt", "plugins.txt", "templates.lua")
$MirrorNeverExt = @(".dll", ".exe", ".cmd", ".bat", ".ps1", ".com", ".scr", ".vbs", ".js", ".lnk")
# The version this folder brings: a release folder names it in version.txt beside this file (make-release.ps1 writes
# it). A copy of the repository has no such file: "" here, and "a development copy" in the words shown.
$ThisVersion = ""
$versionFile = Join-Path $PSScriptRoot "version.txt"
if (Test-Path -LiteralPath $versionFile) { $ThisVersion = ([IO.File]::ReadAllText($versionFile) -split "`r?`n")[0].Trim() }
function Get-VersionText([string]$v) { if ($v) { return "version $v" } else { return "a development copy (no release number)" } }

# ---------------------------------------------------------------- where the game is
function Get-SteamLibraries {
    $seen = @{}; $libs = New-Object System.Collections.Generic.List[string]
    $add = { param([string]$p) if (-not $p) { return }; $p = ($p -replace '/', '\').TrimEnd('\'); if (-not $seen.ContainsKey($p.ToLowerInvariant())) { $seen[$p.ToLowerInvariant()] = $true; $libs.Add($p) } }
    $roots = @()
    foreach ($key in 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'HKLM:\SOFTWARE\Valve\Steam', 'HKCU:\Software\Valve\Steam') {
        try { $item = Get-ItemProperty -LiteralPath $key -ErrorAction Stop; foreach ($n in 'InstallPath', 'SteamPath') { if ($item.$n) { $roots += [string]$item.$n } } } catch { }
    }
    foreach ($r in $roots) {
        & $add $r
        foreach ($vdf in @((Join-Path $r 'steamapps\libraryfolders.vdf'), (Join-Path $r 'config\libraryfolders.vdf'))) {
            if (-not (Test-Path -LiteralPath $vdf)) { continue }
            foreach ($m in [regex]::Matches([IO.File]::ReadAllText($vdf), '"path"\s+"([^"]+)"')) { & $add ($m.Groups[1].Value -replace '\\\\', '\') }
        }
    }
    return $libs
}
function Test-GameDir([string]$dir) { return ($dir -and (Test-Path -LiteralPath (Join-Path $dir "ManorLords\Binaries\Win64\$GameExe"))) }
# A folder the player names or picks may be the game's folder, a folder inside it (Binaries\Win64, say) or the folder
# just above it (steamapps\common). Returns the game's folder itself, or $null when it is none of these.
function Resolve-GameDir([string]$dir) {
    if (-not $dir -or -not (Test-Path -LiteralPath $dir -PathType Container)) { return $null }
    $d = (Resolve-Path -LiteralPath $dir).Path
    if ($d.Length -gt 3) { $d = $d.TrimEnd('\') }
    $up = $d
    for ($i = 0; $i -lt 4 -and $up; $i++) { if (Test-GameDir $up) { return $up }; $up = Split-Path -Parent $up }
    $below = Join-Path $d "Manor Lords"
    if (Test-GameDir $below) { return $below }
    return $null
}
# The Xbox PC Game Pass copy has another layout: everything one level down in Content\, the program in
# Binaries\WinGDK under another name. Nothing here has been tried on it, so it is recognised and refused in plain
# words, never installed into. Returns that copy's folder when $dir is it, or lies inside it; else $null.
function Get-GamePassDir([string]$dir) {
    if (-not $dir -or -not (Test-Path -LiteralPath $dir -PathType Container)) { return $null }
    $up = (Resolve-Path -LiteralPath $dir).Path
    for ($i = 0; $i -lt 6 -and $up; $i++) {
        if (Test-Path -LiteralPath (Join-Path $up "Content\ManorLords\Binaries\WinGDK\$GamePassExe")) { return $up }
        $up = Split-Path -Parent $up
    }
    return $null
}
function Find-GamePass {
    foreach ($p in @(Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($GamePassExe)) -ErrorAction SilentlyContinue)) {
        $path = $null; try { $path = $p.Path } catch { }
        if ($path) { $d = Get-GamePassDir (Split-Path -Parent $path); if ($d) { return $d } }
    }
    foreach ($drive in @([IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq [IO.DriveType]::Fixed })) {
        $d = Get-GamePassDir (Join-Path $drive.Name "XboxGames\Manor Lords"); if ($d) { return $d }
    }
    return $null
}
function Stop-GamePass([string]$dir) {
    Stop-Install ("this is the Xbox PC Game Pass copy of Manor Lords:`n" +
        "    $dir`n" +
        "  $Product does not support the Game Pass copy yet, so nothing was put into it.`n" +
        "  Why: its files are laid out differently (the game's program there is`n" +
        "  Content\ManorLords\Binaries\WinGDK\$GamePassExe), and neither UE4SS nor this mod has`n" +
        "  been tried on it.`n" +
        "  What works today: the Steam copy (tested), and the Epic Games and GOG copies (laid out like Steam's and`n" +
        "  found by this installer; not yet tried by us).")
}
# Which store a game folder came from, when the folder itself shows it; "" when it does not.
function Get-Store([string]$dir) {
    if ($dir -match '\\steamapps\\common\\') { return "Steam" }
    if (Test-Path -LiteralPath (Join-Path $dir ".egstore")) { return "Epic Games" }
    if (@(Get-ChildItem -LiteralPath $dir -Filter "goggame-*.info" -File -ErrorAction SilentlyContinue).Count -gt 0) { return "GOG" }
    return ""
}
# Is there a screen and a keyboard to ask the player on? Not with -Yes (unattended), and not when the input does not
# come from a console (a run started by another program).
function Test-CanAsk {
    if ($Yes) { return $false }
    try { if (-not [Environment]::UserInteractive) { return $false }; if ([Console]::IsInputRedirected) { return $false } } catch { return $false }
    return $true
}
# Where the game usually is, one example per store: shown in the installer's window and in the folder window.
$StoreExamples = @(
    @("Steam", "C:\Program Files (x86)\Steam\steamapps\common\Manor Lords"),
    @("Epic Games", "C:\Program Files\Epic Games\Manor Lords"),
    @("GOG", "C:\Program Files (x86)\GOG Galaxy\Games\Manor Lords"))
# The Windows folder window. Returns the folder the player chose, "" when they pressed Cancel, $null when the window
# could not be shown at all.
function Select-GameFolder {
    try {
        Add-Type -AssemblyName System.Windows.Forms
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.Description = "Choose the folder Manor Lords is installed in. For example:`r`n" + (($StoreExamples | ForEach-Object { "{0}: {1}" -f $_[0], $_[1] }) -join "`r`n")
        $dlg.ShowNewFolderButton = $false
        # it opens where the game most likely is: a Steam library's "common" folder, or a store's usual folder
        $likely = @(@(Get-SteamLibraries | ForEach-Object { Join-Path $_ "steamapps\common" }) + @($StoreExamples | ForEach-Object { Split-Path -Parent $_[1] }))
        $start = First-Existing $likely
        if ($start) { $dlg.SelectedPath = $start }
        # an owner that stays on top, so the folder window does not open behind the installer's own window
        $owner = New-Object System.Windows.Forms.Form
        $owner.TopMost = $true; $owner.ShowInTaskbar = $false
        $answer = $null; $chosen = ""
        try { $answer = $dlg.ShowDialog($owner); $chosen = [string]$dlg.SelectedPath } finally { $owner.Dispose(); $dlg.Dispose() }
        if ($answer -eq [System.Windows.Forms.DialogResult]::OK -and $chosen) { return $chosen }
        return ""
    } catch { return $null }
}
function Find-Game {
    # the running game knows exactly where it is
    foreach ($p in @(Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($GameExe)), "ManorLords" -ErrorAction SilentlyContinue)) {
        $path = $null; try { $path = $p.Path } catch { }
        $dir = if ($path) { Split-Path -Parent $path } else { $null }
        for ($i = 0; $i -lt 4 -and $dir; $i++) { if (Test-GameDir $dir) { return @{ Dir = $dir; From = "the running game" } }; $dir = Split-Path -Parent $dir }
    }
    foreach ($lib in (Get-SteamLibraries)) {
        $names = @()
        $acf = Join-Path $lib "steamapps\appmanifest_$AppId.acf"
        if (Test-Path -LiteralPath $acf) { $m = [regex]::Match([IO.File]::ReadAllText($acf), '"installdir"\s+"([^"]+)"'); if ($m.Success) { $names += $m.Groups[1].Value } }
        $names += "Manor Lords"
        foreach ($n in $names) { $dir = Join-Path $lib "steamapps\common\$n"; if (Test-GameDir $dir) { return @{ Dir = $dir; From = "Steam" } } }
    }
    $epic = Join-Path $env:ProgramData "Epic\EpicGamesLauncher\Data\Manifests"
    if (Test-Path -LiteralPath $epic) {
        foreach ($f in Get-ChildItem -LiteralPath $epic -Filter *.item -ErrorAction SilentlyContinue) {
            try { $j = [IO.File]::ReadAllText($f.FullName) | ConvertFrom-Json; if (Test-GameDir $j.InstallLocation) { return @{ Dir = $j.InstallLocation; From = "Epic Games" } } } catch { }
        }
    }
    foreach ($key in 'HKLM:\SOFTWARE\WOW6432Node\GOG.com\Games', 'HKLM:\SOFTWARE\GOG.com\Games') {
        foreach ($g in @(Get-ChildItem -LiteralPath $key -ErrorAction SilentlyContinue)) {
            try { $item = Get-ItemProperty -LiteralPath $g.PSPath; foreach ($d in @($item.path, $item.PATH)) { if (Test-GameDir $d) { return @{ Dir = $d; From = "GOG" } } } } catch { }
        }
    }
    return $null
}

$CmdName = if ($Uninstall) { "Uninstall.cmd" } elseif ($CopyLogs) { "copy-logs.cmd" } else { "Install.cmd" }
$GameHow = ""       # how the folder was come by, for the block "This is what I found"
$GameStore = ""     # Steam, Epic Games, GOG, or "" when it cannot be told
if ($GameDir) {
    $named = $GameDir
    $GameDir = Resolve-GameDir $named
    if (-not $GameDir) {
        $gamePass = Get-GamePassDir $named
        if ($gamePass) { Stop-GamePass $gamePass }
        Stop-Install "$named does not look like Manor Lords: there is no ManorLords\Binaries\Win64\$GameExe in it."
    }
    $GameHow = "named with -GameDir"
} else {
    $found = if ($NoSearch) { $null } else { Find-Game }
    if ($found) {
        $GameDir = $found.Dir
        $GameHow = "found by itself, through $($found.From)"
        if ($found.From -ne "the running game") { $GameStore = $found.From }
    } else {
        $gamePass = if ($NoSearch) { $null } else { Find-GamePass }
        if ($gamePass) { Stop-GamePass $gamePass }
        if (-not (Test-CanAsk)) {
            # nobody to ask (-Yes, or no console): no window is opened
            Stop-Install ("Manor Lords was not found (looked in Steam, Epic Games and GOG).`n" +
                "  Start Manor Lords, then run $CmdName again while the game is running: it finds the game that way.`n" +
                "  (Or name the game's folder:  $CmdName -GameDir `"C:\...\Manor Lords`")")
        }
        Say "Manor Lords was not found by itself (looked for the running game, then in Steam, Epic Games and GOG)."
        Say "A window opens now. In it, choose the folder Manor Lords is installed in. It usually is one of these:"
        foreach ($e in $StoreExamples) { Say ("    {0,-12} {1}" -f ($e[0] + ":"), $e[1]) }
        Dim "(The Xbox PC Game Pass copy, usually C:\XboxGames\Manor Lords, is not supported yet.)"
        while ($true) {
            $picked = Select-GameFolder
            if ($null -eq $picked) { Stop-Install "the folder window could not be opened on this PC. Name the game's folder instead:  $CmdName -GameDir `"C:\...\Manor Lords`"" }
            if ($picked -eq "") { Stop-Install "no folder was chosen. Run $CmdName again when you know where the game is. (Or start Manor Lords first, and run $CmdName while it is running: it finds the game that way.)" }
            $GameDir = Resolve-GameDir $picked
            if ($GameDir) { break }
            $gamePass = Get-GamePassDir $picked
            if ($gamePass) { Stop-GamePass $gamePass }
            Warn "$picked does not look like Manor Lords: there is no ManorLords\Binaries\Win64\$GameExe in it."
            Say  "The window opens again: choose the game's folder, or press Cancel to stop."
        }
        $GameHow = "the folder you chose"
        Say ""
    }
}
if (-not $GameStore) { $GameStore = Get-Store $GameDir }
$Win64 = Join-Path $GameDir "ManorLords\Binaries\Win64"
if (Test-Inside $Root $GameDir) {
    Stop-Install "this folder is inside the game's folder, which Steam replaces or removes with the game. Move it somewhere else (for example Documents\$Product) and run Install.cmd there."
}
$gameRunning = [bool](Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($GameExe)) -ErrorAction SilentlyContinue)
if ($gameRunning) {
    $running = @(Get-Process -Name ([IO.Path]::GetFileNameWithoutExtension($GameExe)) -ErrorAction SilentlyContinue | ForEach-Object { try { $_.Path } catch { $null } })
    $gameRunning = [bool]($running | Where-Object { $_ -and (Test-Inside $_ $GameDir) })
}

# ---------------------------------------------------------------- UE4SS
function Get-UE4SSInfo([string]$dll) {
    $vi = (Get-Item -LiteralPath $dll).VersionInfo
    $build = [string]$vi.ProductVersion
    $ver = if ($vi.ProductMajorPart -or $vi.ProductMinorPart) { "{0}.{1}.{2}" -f $vi.ProductMajorPart, $vi.ProductMinorPart, $vi.ProductBuildPart } else { "?" }
    $text = if ($build -and $build -ne $ver) { "UE4SS $ver (build $build)" } else { "UE4SS $ver" }
    return @{ Build = $build; Version = $ver; Text = $text; Sha = (Get-Sha $dll) }
}
# A folder UE4SS is installed from: the release's UE4SS\ folder, or the one made from a downloaded zip. Both are made
# by New-UE4SSBundle (ue4ss-bundle.ps1), so they hold the same files. $null when $dir is not such a folder.
function Get-Bundle([string]$dir) {
    if (-not ((Test-Path -LiteralPath (Join-Path $dir "dwmapi.dll")) -and (Test-Path -LiteralPath (Join-Path $dir "ue4ss\UE4SS.dll")))) { return $null }
    $b = Get-UE4SSInfo (Join-Path $dir "ue4ss\UE4SS.dll")
    $b.Dir = $dir
    $b.Files = @(Get-ChildItem -LiteralPath $dir -Recurse -File | Where-Object { $_.Name -ne "VERSION.txt" -or $_.DirectoryName -ne $dir } |
        ForEach-Object { $_.FullName.Substring($dir.Length + 1) })
    $b.Bytes = (Get-ChildItem -LiteralPath $dir -Recurse -File | Measure-Object -Property Length -Sum).Sum
    return $b
}
$Bundle = Get-Bundle (Join-Path $Root "UE4SS")
$Record = Join-Path $Win64 "ue4ss\$RecordName"
$ue = $null
if (Test-Path -LiteralPath (Join-Path $Win64 "ue4ss\UE4SS.dll")) { $ue = @{ Dll = (Join-Path $Win64 "ue4ss\UE4SS.dll"); Mods = (Join-Path $Win64 "ue4ss\Mods") } }
elseif (Test-Path -LiteralPath (Join-Path $Win64 "UE4SS.dll")) { $ue = @{ Dll = (Join-Path $Win64 "UE4SS.dll"); Mods = (Join-Path $Win64 "Mods") } }
$script:modsTxtSeed = $null
$script:modsTxtMadeNow = $false     # true: this run itself put UE4SS's mods.txt there (Install-UE4SS)
$ue4ssInstalledNow = $false

$zipName = $UE4SSPinned.Zip
$zipMB = "{0:0.0} MB" -f ($UE4SSPinned.ZipBytes / 1MB)
# Every ending without UE4SS (a no, no internet, a failed download, a wrong file) names the way to do it by hand.
function Stop-NoUE4SS([string]$why) {
    Stop-Install ($why + "`n" +
        "  Nothing in the game was changed. You can also fetch UE4SS yourself:`n" +
        "    1. Open this page in your browser: $($UE4SSPinned.Page)`n" +
        "    2. Under `"Assets`", click $zipName to download it. Do not unpack it.`n" +
        "    3. Move that file into this folder, next to Install.cmd:`n" +
        "           $Root`n" +
        "    4. Double-click Install.cmd again. It finds the file and uses it.`n" +
        "  (If the file is somewhere else, name it:  Install.cmd -UE4SSZip `"C:\...\$zipName`")")
}
function Get-ZipProblem($z) {
    if ($z.Problem -eq "size") { return ("It is {0:N0} bytes; the official $zipName is {1:N0} bytes." -f $z.Bytes, $UE4SSPinned.ZipBytes) }
    return "It has the right size, but its contents are not the official file's (the SHA-256 check failed)."
}
function Install-UE4SS {
    $made = New-Object System.Collections.Generic.List[string]
    $kept = New-Object System.Collections.Generic.List[string]
    $dirs = @{}
    foreach ($rel in $Bundle.Files) {
        $src = Join-Path $Bundle.Dir $rel
        $dst = Join-Path $Win64 $rel
        if (Test-Path -LiteralPath $dst) {
            if ((Get-Sha $dst) -ne (Get-Sha $src)) { $kept.Add($rel) }
            continue
        }
        $dir = Split-Path -Parent $dst
        if (-not $dirs.ContainsKey($dir) -and -not (Test-Path -LiteralPath $dir)) { if ($PSCmdlet.ShouldProcess($dir, "Create folder")) { [void](New-Item -ItemType Directory -Path $dir -Force) } }
        $dirs[$dir] = $true
        if ($PSCmdlet.ShouldProcess($dst, "Copy UE4SS file")) { Copy-Item -LiteralPath $src -Destination $dst }
        $made.Add($rel)
    }
    # a mods.txt this run has just put there is UE4SS's own, as it ships: no copy of it "as it was" is kept later
    $script:modsTxtMadeNow = ($made -contains "ue4ss\Mods\mods.txt")
    # (Remove-UE4SS reads the date after the words "installer put UE4SS here on": keep them when rewording this line)
    $lines = @("# $Product's installer put UE4SS here on $(Get-Date -Format 'yyyy-MM-dd HH:mm') ($($Bundle.Text)).",
               "# Uninstall.cmd offers to take out exactly these files again. Please leave this file where it is.",
               "build=$($Bundle.Build)")
    foreach ($rel in $made) { $lines += "file=$rel|$(Get-Sha (Join-Path $Bundle.Dir $rel))" }
    if ($PSCmdlet.ShouldProcess($Record, "Write the list of UE4SS files this installer put in")) { [IO.File]::WriteAllLines($Record, $lines, $Utf8) }
    if ($DryRun) { Say ("UE4SS:        a real run puts {0} next to the game ({1} files)" -f $Bundle.Text, $made.Count) }
    else { Good ("UE4SS:        {0} put next to the game ({1} files)" -f $Bundle.Text, $made.Count) }
    if ($kept.Count -gt 0) { Dim ("              kept as they were (already there): {0}" -f ($kept -join ", ")) }
}

# ---------------------------------------------------------------- this is what I found
# One block before anything is changed or asked: the game, UE4SS, the mod. Each line starts with a mark:
# [ok] there and as expected, [--] not there, [!!] there, but worth a look. Nothing above this line has written
# anything, and nothing in this block does.
$Mods = if ($ue) { $ue.Mods } else { Join-Path $Win64 "ue4ss\Mods" }
$Dst = Join-Path $Mods $ModName
$ModsTxt = Join-Path $Mods "mods.txt"
$VersionFile = Join-Path $Dst $VersionName
$have = if ($ue) { Get-UE4SSInfo $ue.Dll } else { $null }
$sameAsTested = [bool]($have -and (($have.Build -eq $TestedBuild) -or ($Bundle -and $have.Sha -eq $Bundle.Sha)))
$modThere = Test-Path -LiteralPath (Join-Path $Dst "Scripts\main.lua")
# the installed mod's version: the installer's own record; without one (an install from before versions were
# recorded), the framework's number as the installed script states it
$InstalledVersion = $null
if (Test-Path -LiteralPath $VersionFile) {
    foreach ($l in [IO.File]::ReadAllLines($VersionFile)) { if ($l -match '^\s*version\s*=\s*(.*?)\s*$') { $InstalledVersion = $Matches[1]; break } }
    if ($InstalledVersion -eq "dev") { $InstalledVersion = "" }     # a copy of the repository: no release number
}
$installedText = ""
if ($modThere) {
    if ($null -ne $InstalledVersion) { $installedText = Get-VersionText $InstalledVersion }
    else {
        $installedText = "its version was not recorded (it was put in before the installer kept that record)"
        $core = Join-Path $Dst "Scripts\domesday_core.lua"
        if (Test-Path -LiteralPath $core) { $m = [regex]::Match([IO.File]::ReadAllText($core), '(?m)^\s*local\s+VERSION\s*=\s*"([^"]+)"'); if ($m.Success) { $installedText += "; its framework says $($m.Groups[1].Value)" } }
    }
}
$modState = "not listed"     # the mod's line in mods.txt: "on", "off" or "not listed"
if (Test-Path -LiteralPath $ModsTxt) {
    foreach ($l in [IO.File]::ReadAllLines($ModsTxt)) { if ($l -match "^\s*$ModName\s*:\s*(\d+)") { $modState = if ($Matches[1] -eq "1") { "on" } else { "off" }; break } }
}
function Found([string]$mark, [string]$what, [string]$text) {
    $colour = if ($mark -eq "[ok]") { "Green" } elseif ($mark -eq "[!!]") { "Yellow" } else { "Gray" }
    Write-Host ("  {0} " -f $mark) -ForegroundColor $colour -NoNewline
    Write-Host ("{0,-13}{1}" -f ($what + ":"), $text)
}
function FoundMore([string]$text) { Dim ((" " * 20) + $text) }
Say "This is what I found:"
Found "[ok]" "Game" $GameDir
FoundMore ("{0} ({1})" -f $(if ($GameStore) { "the $GameStore copy" } else { "which store it came from could not be told" }), $GameHow)
if ($gameRunning) { FoundMore "it is running now" }
if ($ue) {
    if ($sameAsTested) { Found "[ok]" "UE4SS" "in the game: $($have.Text), the build $Product was tested with. Left as it is." }
    else {
        $tested = if ($Bundle) { $Bundle.Text } else { "$TestedText (build $TestedBuild)" }
        Found "[!!]" "UE4SS" "in the game: $($have.Text). $Product was tested with $tested."
        FoundMore "Your copy is kept as it is. If a feature misbehaves, this difference is the first thing to check."
    }
    $proxy = @('dwmapi.dll', 'xinput1_3.dll', 'dxgi.dll', 'd3d11.dll', 'version.dll') | Where-Object { Test-Path -LiteralPath (Join-Path $Win64 $_) }
    if (-not $proxy) { Warn ((" " * 20) + "WARNING: UE4SS's loader (dwmapi.dll) is not next to the game; UE4SS will not start with the game.") }
} elseif ($Uninstall -or $CopyLogs) {
    Found "[--]" "UE4SS" "not in the game."
} else {
    Found "[--]" "UE4SS" "not in the game yet. It is the mod loader the mod runs in; the installer asks before it puts it in."
}
if ($modThere) {
    $brings = if ($Uninstall -or $CopyLogs) { "" } else { " This folder brings $(Get-VersionText $ThisVersion)." }
    if ($modState -eq "on") { Found "[ok]" $Product "installed: $installedText.$brings" }
    else {
        Found "[!!]" $Product "installed: $installedText.$brings"
        FoundMore $(if ($modState -eq "off") { "It is switched off in UE4SS's mods.txt." } else { "UE4SS's mods.txt does not list it, so it is not loaded." })
    }
} elseif ($Uninstall -or $CopyLogs) {
    Found "[--]" $Product "not installed in this game."
} else {
    Found "[--]" $Product "not installed yet. This folder brings $(Get-VersionText $ThisVersion)."
}
# The spare copy: named only when it holds a stamp (mirror.lua). It is brought back when the mod's folder in the game
# holds no settings in any form: data\settings.lua, or its two banks (settings.bankA.lua, settings.bankB.lua), which
# is where the mod has kept them since 2026-12-13.
$liveData = Join-Path $Dst "data"
$liveSettings = @("settings.lua", "settings.bankA.lua", "settings.bankB.lua" | Where-Object { Test-Path -LiteralPath (Join-Path $liveData $_) })
# (the stamp is mirror.lua, or mirror.lua.tmp when a hard stop left only that: Get-SpareFile)
$stampFile = if ($MirrorDir -and (Test-Path -LiteralPath $MirrorDir -PathType Container)) { Get-SpareFile $MirrorDir "mirror.lua" } else { $null }
$mirrorThere = [bool]$stampFile
$mirrorDate = if ($mirrorThere) { (Get-Item -LiteralPath $stampFile.Path).LastWriteTime.ToString("yyyy-MM-dd HH:mm") } else { "" }
$bringBack = $mirrorThere -and $liveSettings.Count -eq 0 -and -not $Uninstall -and -not $CopyLogs
if ($mirrorThere) {
    Found "[ok]" "Spare copy" "A spare copy of your settings and records from $mirrorDate is kept:"
    FoundMore $MirrorDir
    if ($bringBack) { FoundMore "The mod's folder in the game holds no settings, so the installer brings them back from it." }
    elseif (-not $Uninstall -and -not $CopyLogs) { FoundMore "The mod's folder in the game has its settings, so nothing is brought back." }
}
Say ""

# ---------------------------------------------------------------- copy the logs (-CopyLogs, copy-logs.cmd)
# For a bug report: the start and the end of UE4SS's log, the mod's own lines in it, and the mod's own small log
# files, as one text on the clipboard (or in the file named with -LogsOut). Reads only; changes nothing in the game.
if ($CopyLogs) {
    if (-not $ue) { Stop-Install "UE4SS is not in this game, so there is no log to copy." }
    # the game may be running and writing: read without locking the file
    function Read-Lines([string]$path) {
        $fs = New-Object IO.FileStream($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, ([IO.FileShare]::ReadWrite -bor [IO.FileShare]::Delete))
        try { $sr = New-Object IO.StreamReader($fs, [Text.Encoding]::UTF8); return @($sr.ReadToEnd() -split "`r?`n") } finally { $fs.Dispose() }
    }
    function Last-Lines($lines, [int]$n) { if ($lines.Count -le $n) { return @($lines) }; return @($lines[($lines.Count - $n)..($lines.Count - 1)]) }
    $ueDir = Split-Path -Parent $ue.Dll
    $text = New-Object System.Collections.Generic.List[string]
    $said = New-Object System.Collections.Generic.List[string]
    $text.Add("$Product bug report: logs copied by copy-logs.cmd on $(Get-Date -Format 'yyyy-MM-dd HH:mm')")
    $text.Add("${Product}: $(if ($modThere) { "installed: $installedText; mods.txt: $modState" } else { 'not installed in this game' })")
    $text.Add("UE4SS: $($have.Text)$(if ($sameAsTested) { ' (the tested build)' } else { ' (NOT the tested build)' })")
    $text.Add("Game: $(if ($GameStore) { "the $GameStore copy" } else { 'store not known' }), $GameDir$(if ($gameRunning) { ' (running)' } else { '' })")
    $text.Add("Windows: $([Environment]::OSVersion.Version)")
    $log = Join-Path $ueDir "UE4SS.log"
    if (Test-Path -LiteralPath $log) {
        $all = @(Read-Lines $log)
        $mine = @($all | Where-Object { $_ -match [regex]::Escape("[$ModName]") })
        $text.Add(""); $text.Add("===== UE4SS.log: its first 12 lines (of $($all.Count)) =====")
        foreach ($l in ($all | Select-Object -First 12)) { $text.Add($l) }
        $text.Add(""); $text.Add("===== UE4SS.log: the mod's own lines, the last 150 (of $($mine.Count)) =====")
        foreach ($l in (Last-Lines $mine 150)) { $text.Add($l) }
        $text.Add(""); $text.Add("===== UE4SS.log: its last 150 lines =====")
        foreach ($l in (Last-Lines $all 150)) { $text.Add($l) }
        $said.Add("UE4SS.log ($($all.Count) lines; $($mine.Count) of them the mod's own)")
    } else { $text.Add(""); $text.Add("===== UE4SS.log: not there (the game has not been started with UE4SS yet) ====="); $said.Add("UE4SS.log: not there yet") }
    foreach ($f in @(@("mod_errors.txt", 80), @("compat_log.txt", 40), @("native_log.txt", 40))) {
        $p = Join-Path (Join-Path $Dst "io") $f[0]
        if (Test-Path -LiteralPath $p) {
            $all = @(Read-Lines $p | Where-Object { $_ -ne "" })
            $text.Add(""); $text.Add("===== the mod's $($f[0]): its last $($f[1]) lines (of $($all.Count)) =====")
            foreach ($l in (Last-Lines $all $f[1])) { $text.Add($l) }
            $said.Add("$($f[0]) ($($all.Count) lines)")
        } else { $text.Add(""); $text.Add("===== the mod's $($f[0]): not there (nothing was written to it) =====") }
    }
    # the player's Windows name stays out of a text that goes on a public page
    $report = [string]::Join("`r`n", $text.ToArray())
    if ($env:USERPROFILE) { $report = $report.Replace($env:USERPROFILE, "%USERPROFILE%") }
    if ($env:USERNAME -and $env:USERNAME.Length -ge 3) { $report = [regex]::Replace($report, '(?i)(\\Users\\)' + [regex]::Escape($env:USERNAME) + '(?=\\|$)', '$1<you>') }
    # short enough for one bug report (GitHub takes 65,536 characters): when it is longer, the oldest lines go
    $limit = 60000
    if ($report.Length -gt $limit) { $report = $report.Substring(0, 400) + "`r`n[... shortened to fit a bug report ...]`r`n" + $report.Substring($report.Length - ($limit - 460)) }
    Say "Copied:       $($said -join ', ')"
    if ($LogsOut) {
        if ($PSCmdlet.ShouldProcess($LogsOut, "Write the log text ($($report.Length) characters)")) { [IO.File]::WriteAllText($LogsOut, $report, $Utf8) }
        if (-not $DryRun) { Good "Written to $LogsOut ($($report.Length) characters). The clipboard was left alone." }
    } else {
        if ($PSCmdlet.ShouldProcess("the clipboard", "Put the log text there ($($report.Length) characters)")) { Set-Clipboard -Value $report }
        if (-not $DryRun) {
            Good "The logs are on the clipboard ($($report.Length) characters)."
            Say  "Paste them into your bug report with Ctrl+V. Nothing in the game was changed."
        }
    }
    if ($DryRun) { Warn "That was a dry run (-WhatIf): nothing was copied." }
    exit 0
}

if ($Uninstall) {
    # nothing to decide here; see the uninstall section
} elseif ($ue) {
    # (what is there was said in the block above; it is left as it is)
    if (-not (Test-Path -LiteralPath $ue.Mods)) { if ($PSCmdlet.ShouldProcess($ue.Mods, "Create UE4SS's Mods folder")) { [void](New-Item -ItemType Directory -Path $ue.Mods) } }
    if ($UE4SSZip) { Dim "              (-UE4SSZip was not needed: the game has UE4SS already, and it is never replaced.)" }
} else {
    # Where UE4SS comes from: a zip the player names (-UE4SSZip), the copy this folder brings (UE4SS\, a release
    # folder), the release zip lying next to Install.cmd, or a download of that zip from github.com.
    $zipPath = $null; $zipFoundHere = $false
    if ($UE4SSZip) {
        if (-not (Test-Path -LiteralPath $UE4SSZip -PathType Leaf)) { Stop-NoUE4SS "the file named with -UE4SSZip is not there: $UE4SSZip" }
        $zipPath = (Resolve-Path -LiteralPath $UE4SSZip).Path
    } elseif (-not $Bundle -and (Test-Path -LiteralPath (Join-Path $Root $zipName) -PathType Leaf)) { $zipPath = Join-Path $Root $zipName; $zipFoundHere = $true }
    $from = if ($zipPath) { "zip" } elseif ($Bundle) { "folder" } else { "download" }
    if ($from -ne "folder") { $Bundle = $null }     # made further down, from the zip

    # Another program's dwmapi.dll is never replaced. Checked before anything is asked or downloaded.
    $proxyPath = Join-Path $Win64 "dwmapi.dll"
    $loaderHex = if ($Bundle) { Get-UE4SSHex (Join-Path $Bundle.Dir "dwmapi.dll") } else { $UE4SSPinned.Files["dwmapi.dll"] }
    if ((Test-Path -LiteralPath $proxyPath) -and (Get-UE4SSHex $proxyPath) -ne $loaderHex) {
        Stop-Install ("there is already a dwmapi.dll next to the game, and it is not the one UE4SS brings:`n" +
            "    $proxyPath`n" +
            "  It belongs to another program or mod, and this installer does not replace other programs' files.`n" +
            "  If it is left over from a UE4SS you removed, delete it yourself and run Install.cmd again.")
    }
    # A zip the player brought is checked before anything is asked. It is not opened unless it is the official file.
    if ($from -eq "zip") {
        $z = Test-UE4SSZip $zipPath
        if (-not $z.Ok) { Stop-NoUE4SS ("this file is not the UE4SS release $Product was tested with:`n    $zipPath`n  " + (Get-ZipProblem $z) + " It was not opened." +
            $(if ($zipFoundHere) { "`n  If you delete that file, Install.cmd offers to download the right one itself." } else { "" })) }
    }

    # Three lines for someone who has never used a mod loader, then one question.
    Say  "UE4SS:        it has to be put in first: the mod cannot run without it."
    Say  "              What it is:    a free, open-source mod loader. The mod runs inside it."
    if ($from -eq "download") {
        Say "              The download:  $zipName ($zipMB) from github.com, the UE4SS project's official release."
        $question = "Download UE4SS and put it next to the game now?"
    } elseif ($from -eq "zip") {
        Say "              The file:      $zipPath"
        Dim "                             (checked: it is the UE4SS project's official release, $TestedText)"
        $question = "Put UE4SS next to the game now?"
    } else {
        Say "              The copy:      comes with this folder. It is $($Bundle.Text), the one $Product was tested with."
        $question = "Put UE4SS next to the game now?"
    }
    Say  "              Where it goes: next to the game's program (the folder below). No file of the game is changed."
    Say  "                  $Win64"
    Dim  "              (Two things go there: dwmapi.dll, which starts UE4SS with the game, and a folder named ue4ss."
    Dim  "              Uninstall.cmd takes them out again. UE4SS has its own authors and licence: see docs\THIRD_PARTY.md.)"
    if ($gameRunning) { Say "              The game is running: UE4SS starts with the game, so restart it afterwards." }
    if (-not (Ask "              $question" $true)) {
        if ($from -eq "folder") { Stop-Install "UE4SS was not put in, so the mod cannot run yet. Run Install.cmd again whenever you like." }
        Stop-NoUE4SS "$(if ($script:noAnswer) { 'no answer was given' } else { 'the answer was no' }), so UE4SS was not $(if ($from -eq 'download') { 'downloaded' } else { 'put in' }) and the mod cannot run yet. Run Install.cmd again whenever you like."
    }

    if ($from -eq "folder") {
        Install-UE4SS
        $script:modsTxtSeed = Join-Path $Bundle.Dir "ue4ss\Mods\mods.txt"
    } elseif ($DryRun) {
        if ($from -eq "download") { [void]$PSCmdlet.ShouldProcess($UE4SSPinned.Url, "Download $zipName ($zipMB) to a temporary folder and check it (size, SHA-256)") }
        [void]$PSCmdlet.ShouldProcess($Win64, "Unpack $zipName and put $TestedText there (dwmapi.dll and the folder ue4ss), and write the list of those files")
        if ($from -eq "download") {
            Say "UE4SS:        a real run downloads $zipName from github.com, checks it and puts $TestedText next to the game."
            Say "              This dry run downloaded nothing."
        } else { Say "UE4SS:        a real run unpacks $zipName and puts $TestedText next to the game." }
    } else {
        # The zip is downloaded (or the player's own is taken), checked, unpacked and made into the same folder a
        # release brings, all in a new folder under the user's temp folder; from there the usual path installs it.
        $script:TempDir = Join-Path ([IO.Path]::GetTempPath()) ("Domesday-UE4SS-" + [Guid]::NewGuid().ToString("N"))
        try {
            [void](New-Item -ItemType Directory -Path $script:TempDir)
            if ($from -eq "download") {
                Say "UE4SS:        downloading $zipName ($zipMB) from github.com. This can take a minute ..."
                $zipPath = Join-Path $script:TempDir $zipName
                $got = Save-UE4SSZip $zipPath
                if (-not $got.Ok) {
                    if ($got.Problem -eq "offline") { Stop-NoUE4SS ("github.com could not be reached, so UE4SS was not downloaded. Is this computer connected to the internet?`n  (Windows said: $($got.Detail))") }
                    Stop-NoUE4SS "the download of UE4SS did not work: $($got.Detail)"
                }
                $z = Test-UE4SSZip $zipPath
                if (-not $z.Ok) { Stop-NoUE4SS ("the downloaded file is not the official UE4SS release. " + (Get-ZipProblem $z) + " It was thrown away without being opened.") }
                Say "              downloaded and checked: it is the official file."
            }
            $unpacked = Join-Path $script:TempDir "unpacked"
            $problem = Expand-UE4SSZip $zipPath $unpacked
            if ($problem) { Stop-NoUE4SS "$zipName could not be unpacked: $problem" }
            $notPinned = @(Get-UE4SSNotPinned $unpacked)
            if ($notPinned.Count -gt 0) { Stop-NoUE4SS "what came out of $zipName is not the UE4SS $Product was tested with (not as expected: $($notPinned -join ', '))." }
            $made = $null
            try { $made = New-UE4SSBundle $unpacked (Join-Path $script:TempDir "UE4SS") "Made by install.ps1 on $(Get-Date -Format 'yyyy-MM-dd') from the official release file $zipName ($($UE4SSPinned.Url))." }
            catch { Stop-NoUE4SS "$zipName could not be made ready: $($_.Exception.Message)" }
            foreach ($w in $made.SettingsDiffer) { Warn "WARNING: $w" }
            $Bundle = Get-Bundle (Join-Path $script:TempDir "UE4SS")
            Install-UE4SS
        } finally { Remove-TempDir }
    }
    $ue4ssInstalledNow = $true
    $ue = @{ Dll = (Join-Path $Win64 "ue4ss\UE4SS.dll"); Mods = (Join-Path $Win64 "ue4ss\Mods") }
}

if (-not $ue) {
    if ($Uninstall) {
        Say "UE4SS is not in the game, so neither is the mod."
    }
}
$Mods = if ($ue) { $ue.Mods } else { Join-Path $Win64 "ue4ss\Mods" }
$Dst = Join-Path $Mods $ModName
$ModsTxt = Join-Path $Mods "mods.txt"
$LocationFile = Join-Path $Dst "editor_location.txt"

# ---------------------------------------------------------------- mods.txt
function Read-ModsTxt {
    $text = ""
    if (Test-Path -LiteralPath $ModsTxt) { $text = [IO.File]::ReadAllText($ModsTxt) }
    elseif ($script:modsTxtSeed -and (Test-Path -LiteralPath $script:modsTxtSeed)) { $text = [IO.File]::ReadAllText($script:modsTxtSeed) }   # dry run: as it would be
    $nl = if ($text -match "`r`n" -or $text -eq "") { "`r`n" } else { "`n" }
    $lines = New-Object System.Collections.Generic.List[string]
    if ($text -ne "") { foreach ($l in ($text -split "`r?`n")) { $lines.Add($l) } }
    return @{ Text = $text; Nl = $nl; Lines = $lines }
}
function Write-ModsTxt($mt, [string]$why) {
    $new = [string]::Join($mt.Nl, $mt.Lines.ToArray())
    if ($new -eq $mt.Text) { return }
    # mods.txt as the player had it is kept once, before an install changes it. Not when this run has just put UE4SS
    # in (that mods.txt is UE4SS's own file, minutes old, and nobody's to want back), and not by an uninstall (a copy
    # made then would hold this mod's line, and be named "before" it).
    $backup = "$ModsTxt.before-domesday"
    if ((Test-Path -LiteralPath $ModsTxt) -and -not (Test-Path -LiteralPath $backup) -and -not $script:modsTxtMadeNow -and -not $Uninstall) {
        if ($PSCmdlet.ShouldProcess($backup, "Keep a copy of mods.txt as it was")) { Copy-Item -LiteralPath $ModsTxt -Destination $backup }
    }
    if ($PSCmdlet.ShouldProcess($ModsTxt, $why)) { [IO.File]::WriteAllText($ModsTxt, $new, $Utf8) }
    Say "mods.txt:     $why"
}
function Find-ModLine($lines) { for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match "^\s*$ModName\s*:") { return $i } }; return -1 }

# ---------------------------------------------------------------- uninstall
function Remove-UE4SS {
    $files = @(); $built = ""; $when = ""
    foreach ($l in [IO.File]::ReadAllLines($Record)) {
        if ($l -match '^file=([^|]+)\|') { $files += $Matches[1] }
        elseif ($l -match '^build=(.*)$') { $built = $Matches[1] }
        elseif ($l -match 'installer put UE4SS here on (\S+ \S+)') { $when = $Matches[1] }
    }
    $mine = @{}; foreach ($f in $files) { $mine[$f.ToLowerInvariant()] = $true }
    $u = Join-Path $Win64 "ue4ss"
    # mods that are not UE4SS's standard ones (those came with it) and not this one
    $others = @(foreach ($o in (Get-ChildItem -LiteralPath (Join-Path $u "Mods") -Directory -ErrorAction SilentlyContinue)) {
        if ($o.Name -eq $ModName) { continue }
        $prefix = ("ue4ss\Mods\" + $o.Name + "\").ToLowerInvariant()
        $ours = $false; foreach ($k in $mine.Keys) { if ($k.StartsWith($prefix)) { $ours = $true; break } }
        if (-not $ours) { $o.Name }
    })
    Say ""
    Say ("UE4SS:        $Product's installer put UE4SS (the mod loader) next to the game{0}." -f $(if ($when) { " on $when" } else { "" }))
    if ($others.Count -gt 0) { Warn ("              Other mods use it: {0}. They stop working without it." -f ($others -join ", ")) }
    if ($KeepUE4SS) { Say "              Kept (-KeepUE4SS)."; return }
    if ($gameRunning) { Warn "              The game is running, so UE4SS cannot be taken out now. Close the game and run Uninstall.cmd again."; return }
    if (-not (Ask "              Take UE4SS out too?" ($others.Count -eq 0))) { Say "              Kept. Run Uninstall.cmd again later to take it out."; return }
    $removed = 0
    $extra = @("ue4ss\Mods\mods.txt.before-domesday", "ue4ss\UE4SS.log")
    foreach ($d in @(Get-ChildItem -LiteralPath $u -Filter "*.dmp" -File -ErrorAction SilentlyContinue)) { $extra += "ue4ss\" + $d.Name }   # crash dumps UE4SS wrote
    foreach ($rel in ($files + $extra)) {
        $p = Join-Path $Win64 $rel
        if (Test-Path -LiteralPath $p) { if ($PSCmdlet.ShouldProcess($p, "Remove")) { Remove-Item -LiteralPath $p -Force }; $removed++ }
    }
    if (-not $DryRun) {
        # empty folders left behind, deepest first; anything still holding a file stays
        foreach ($d in @(Get-ChildItem -LiteralPath $u -Directory -Recurse -ErrorAction SilentlyContinue | Sort-Object { $_.FullName.Length } -Descending)) {
            if (-not (Get-ChildItem -LiteralPath $d.FullName -Force -ErrorAction SilentlyContinue)) { Remove-Item -LiteralPath $d.FullName -Force }
        }
        if (Test-Path -LiteralPath $Record) { Remove-Item -LiteralPath $Record -Force }
        if ((Test-Path -LiteralPath $u) -and -not (Get-ChildItem -LiteralPath $u -Force)) { Remove-Item -LiteralPath $u -Force }
    } else { [void]$PSCmdlet.ShouldProcess($Record, "Remove the list, then the folders left empty") }
    if ($DryRun) { Say ("UE4SS:        a real run takes it out ({0} files)." -f $removed); return }
    Good ("UE4SS:        taken out ({0} files)." -f $removed)
    if (Test-Path -LiteralPath $u) {
        $left = @(Get-ChildItem -LiteralPath $u -Recurse -File -Force -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName.Substring($Win64.Length + 1) })
        if ($left.Count -gt 0 -and -not $DryRun) {
            Say "              Left in place (not put there by $Product's installer, or your own records):"
            $left | Select-Object -First 12 | ForEach-Object { Dim "                $_" }
            if ($left.Count -gt 12) { Dim ("                ... and {0} more" -f ($left.Count - 12)) }
        }
    }
}

if ($Uninstall) {
    if ($ue -or (Test-Path -LiteralPath $Dst)) {
        $mt = Read-ModsTxt
        $at = Find-ModLine $mt.Lines
        if ($at -ge 0) { $mt.Lines.RemoveAt($at); Write-ModsTxt $mt "take $ModName out" } else { Say "mods.txt:     $ModName is not listed" }
        foreach ($p in @((Join-Path $Dst "Scripts"), (Join-Path $Dst "io"), $LocationFile, $VersionFile)) {
            if (Test-Path -LiteralPath $p) {
                if ($PSCmdlet.ShouldProcess($p, "Remove")) { Remove-Item -LiteralPath $p -Recurse -Force; Say "removed:      $p" }
            }
        }
        # The plugins this installer brought (the mod's own features, the samples, the template: the folders in this
        # folder's plugins\) go too. A plugin folder of the player's own stays, and plugins.txt and templates.lua with
        # it. plugins.txt is the PLAYER'S file once it differs from the one this installer made: it holds which parts
        # they switched on and off, and the game's Mods page writes it. Then it stays, and the words say so; a new
        # install uses it again. Only a plugins.txt that is still exactly the installer's own goes with the folder.
        # -RemoveRecords takes the player's plugins.txt and their data\ folder out as well. -Yes never implies it.
        # $did: what is said in front of each line, so that a dry run does not say "removed" of something still there.
        $did = if ($DryRun) { "would remove: " } else { "removed:      " }
        $shipped = First-Existing @((Join-Path $Root "mod\$ModName\plugins"), (Join-Path $Root "game\$ModName\plugins"))
        $pd = Join-Path $Dst "plugins"
        $pluginsGoes = $false
        if ($shipped -and (Test-Path -LiteralPath $pd)) {
            $n = 0; $brought = @{}
            foreach ($d in Get-ChildItem -LiteralPath $shipped -Directory) {
                $brought[$d.Name.ToLowerInvariant()] = $true
                $p = Join-Path $pd $d.Name
                if (Test-Path -LiteralPath $p) { if ($PSCmdlet.ShouldProcess($p, "Remove")) { Remove-Item -LiteralPath $p -Recurse -Force }; $n++ }
            }
            if ($n -gt 0) { Say "$did$n plugin folders this installer brought (the mod's features and the samples)" }
            # what is in plugins\ besides those folders and plugins.txt (counted this way so a dry run sees the same)
            $own = @(Get-ChildItem -LiteralPath $pd -Force | Where-Object { $_.Name -ne "plugins.txt" -and -not ($_.PSIsContainer -and $brought.ContainsKey($_.Name.ToLowerInvariant())) })
            $listPath = Join-Path $pd "plugins.txt"
            $shippedList = Join-Path $shipped "plugins.txt"
            $listTheirs = (Test-Path -LiteralPath $listPath) -and (-not (Test-Path -LiteralPath $shippedList) -or (Get-Sha $listPath) -ne (Get-Sha $shippedList))
            if ($own.Count -eq 0 -and (-not $listTheirs -or $RemoveRecords)) {
                $pluginsGoes = $true
                $why = if ($listTheirs) { "only plugins.txt was left in it, and -RemoveRecords was given" } else { "only plugins.txt was left in it, just as the installer made it" }
                if ($PSCmdlet.ShouldProcess($pd, "Remove ($why)")) { Remove-Item -LiteralPath $pd -Recurse -Force }
                Say "$did$pd ($why)"
            } elseif ($listTheirs -and $RemoveRecords) {
                if ($PSCmdlet.ShouldProcess($listPath, "Remove (-RemoveRecords)")) { Remove-Item -LiteralPath $listPath -Force }
                Say "$did$listPath (-RemoveRecords)"
            } elseif ($listTheirs) {
                Say "kept:         $listPath"
                Say "              (your own choice of which parts are on and off. A new install uses it again.)"
            }
        }
        # The native helper's folder goes with the mod: the sources this installer put there, and a helper a build on
        # this PC left in native\inside\. File by file, so that one file the game holds open does not keep the rest.
        $nativeDir = Join-Path $Dst "native"
        $nativeLeft = @()
        if (Test-Path -LiteralPath $nativeDir) {
            if ($PSCmdlet.ShouldProcess($nativeDir, "Remove (the native helper's files; a helper built on this PC too)")) {
                foreach ($f in @(Get-ChildItem -LiteralPath $nativeDir -Recurse -File -Force)) { try { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop } catch { $nativeLeft += $f.FullName } }
                foreach ($d in @(Get-ChildItem -LiteralPath $nativeDir -Recurse -Directory -Force | Sort-Object { $_.FullName.Length } -Descending)) {
                    if (-not (Get-ChildItem -LiteralPath $d.FullName -Force)) { Remove-Item -LiteralPath $d.FullName -Force }
                }
                if (-not (Get-ChildItem -LiteralPath $nativeDir -Force)) { Remove-Item -LiteralPath $nativeDir -Force }
                if ($nativeLeft.Count -eq 0) { Say "removed:      $nativeDir" }
                else {
                    Warn "NOT removed:  $($nativeLeft -join ', ')"
                    Warn "              Windows would not let it go: a program holds it open, most likely the game."
                    Warn "              Close Manor Lords and run Uninstall.cmd again. Everything else was taken out."
                }
            }
        }
        $recordsGone = $false
        $dataDir = Join-Path $Dst "data"
        if ($RemoveRecords -and (Test-Path -LiteralPath $dataDir)) {
            $nRecords = @(Get-ChildItem -LiteralPath $dataDir -Recurse -File -Force -ErrorAction SilentlyContinue).Count
            if ($PSCmdlet.ShouldProcess($dataDir, "Remove your records and settings (-RemoveRecords; $nRecords files)")) { Remove-Item -LiteralPath $dataDir -Recurse -Force }
            Say "$did$dataDir (your records and settings, $nRecords files: -RemoveRecords)"
            $recordsGone = $true
        }
        if (Test-Path -LiteralPath $Dst) {
            # What stays is what holds a file of the player's: the records and settings in data\, plugins of their own,
            # anything else they put there. A folder with no file in it (a new install's data\warehouse) is no record:
            # when nothing but such folders is left, the mod's folder goes, and the words say so.
            $gone = @("scripts", "io", "native", "editor_location.txt", $VersionName); if ($pluginsGoes) { $gone += "plugins" }; if ($recordsGone) { $gone += "data" }
            $yours = @(Get-ChildItem -LiteralPath $Dst -Force | Where-Object { $gone -notcontains $_.Name.ToLowerInvariant() } | Where-Object {
                -not $_.PSIsContainer -or $_.Name -eq "plugins" -or @(Get-ChildItem -LiteralPath $_.FullName -Recurse -File -Force -ErrorAction SilentlyContinue | Select-Object -First 1).Count -gt 0 })
            if ($yours.Count -gt 0) {
                Say "kept:         $Dst"
                Say "              (your records and settings: $((($yours | ForEach-Object { $_.Name }) -join ', '))). Delete that folder yourself if you no longer want them."
                if (-not $RemoveRecords) { Dim "              (Uninstall.cmd -RemoveRecords takes your records, settings and plugins.txt out as well.)" }
            } elseif ($nativeLeft.Count -gt 0) {
                Say "kept:         $Dst (only because of the file above; it held no records or settings of yours)"
            } else {
                if ($PSCmdlet.ShouldProcess($Dst, "Remove the mod's folder (no file of yours is in it)")) { Remove-Item -LiteralPath $Dst -Force -Recurse }
                Say "$did$Dst (it held no records or settings of yours)"
            }
        }
    }
    # The spare copy outside the game's folder: kept, and the words say where. -RemoveRecords (the same agreement
    # that covers data\) removes it, and only a folder that is the spare copy by its own files (the stamp, or the
    # note this installer wrote). A folder with nothing in it but that note and an empty saves\ is no record: it goes.
    if ($MirrorDir -and (Test-Path -LiteralPath $MirrorDir -PathType Container)) {
        $did = if ($DryRun) { "would remove: " } else { "removed:      " }
        $noteFile = Join-Path $MirrorDir "README.txt"
        $noteOurs = (Test-Path -LiteralPath $noteFile -PathType Leaf) -and ([IO.File]::ReadAllText($noteFile) -match "spare copy of the $Product mod's settings and records")
        $isMirror = ((Test-Path -LiteralPath $MirrorStamp -PathType Leaf) -or $noteOurs) -and -not (Test-Inside $GameDir $MirrorDir) -and -not (Test-Inside $Root $MirrorDir)
        $held = @(Get-ChildItem -LiteralPath $MirrorDir -Recurse -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.FullName -ne $noteFile })
        if (-not $isMirror) {
            if ($RemoveRecords) { Say "kept:         $MirrorDir (it does not look like the spare copy this installer makes, so it was left alone)" }
        } elseif ($RemoveRecords -or $held.Count -eq 0) {
            $why = if ($held.Count -eq 0) { "the folder for the spare copy of your settings and records; nothing was in it" } else { "the spare copy of your settings and records, $($held.Count) files: -RemoveRecords" }
            if ($PSCmdlet.ShouldProcess($MirrorDir, "Remove ($why)")) { Remove-Item -LiteralPath $MirrorDir -Recurse -Force }
            Say "$did$MirrorDir ($why)"
        } else {
            Say "Your settings and records are also kept at $MirrorDir; delete that folder to remove them for good."
            if (-not (Test-Path -LiteralPath $Dst)) { Dim "              (Uninstall.cmd -RemoveRecords removes it.)" }
        }
    }
    if (Test-Path -LiteralPath $Record) { Remove-UE4SS }
    elseif ($ue) { Say "UE4SS:        kept (it was in the game before $Product's installer ran)." }
    Say ""
    if ($DryRun) { Warn "That was a dry run (-WhatIf): nothing was changed." }
    else {
        if ($gameRunning) { Say "The game is running: the mod stays loaded until the game is closed." }
        Good "Done. The folder this was run from ($Root) is yours to keep or delete."
    }
    exit 0
}

# ---------------------------------------------------------------- the mod's files
$ScriptsSrc = First-Existing @((Join-Path $Root "mod\$ModName\Scripts"), (Join-Path $Root "game\$ModName\Scripts"))
if (-not $ScriptsSrc) { Stop-Install "the mod's scripts were not found in this folder (they should be in $Root\game\$ModName\Scripts). Download $Product again and unpack all of it." }
if (-not (Test-Path -LiteralPath (Join-Path $ScriptsSrc "main.lua"))) { Stop-Install "$ScriptsSrc has no main.lua." }
Dim "Mod source:   $ScriptsSrc"

# (data\warehouse: the platform's warehouse; made here so the game never has to run mkdir, which flashes a window)
foreach ($d in @($Dst, (Join-Path $Dst "Scripts"), (Join-Path $Dst "io"), (Join-Path $Dst "data"), (Join-Path $Dst "data\warehouse"))) {
    if (-not (Test-Path -LiteralPath $d)) { if ($PSCmdlet.ShouldProcess($d, "Create folder")) { [void](New-Item -ItemType Directory -Path $d -Force) } }
}
$counts = @{ new = 0; updated = 0; same = 0 }
# the module list as it was before this install: a module of the player's own stays listed (see below)
$oldModulesTxt = Join-Path (Join-Path $Dst "Scripts") "modules.txt"
$oldModules = if (Test-Path -LiteralPath $oldModulesTxt) { @(Get-Content -LiteralPath $oldModulesTxt | ForEach-Object { $_.Trim() } | Where-Object { $_ -match '^\w+$' }) } else { @() }
$srcNames = @{}
foreach ($f in Get-ChildItem -LiteralPath $ScriptsSrc -File | Where-Object { $_.Extension -eq ".lua" -or $_.Name -eq "modules.txt" -or $_.Name -eq "plugins_builtin.txt" }) {
    $srcNames[$f.Name.ToLowerInvariant()] = $true
    $target = Join-Path (Join-Path $Dst "Scripts") $f.Name
    $kind = "new"
    if (Test-Path -LiteralPath $target) {
        if ((Get-Sha $target) -eq (Get-Sha $f.FullName)) { $counts.same++; continue }
        $kind = "updated"
    }
    if ($PSCmdlet.ShouldProcess($target, "Copy ($kind) from $($f.FullName)")) { Copy-Item -LiteralPath $f.FullName -Destination $target -Force }
    $counts[$kind]++
}
Say ("Mod scripts:  {0} new, {1} updated, {2} unchanged" -f $counts.new, $counts.updated, $counts.same)
$installedScripts = Join-Path $Dst "Scripts"
# Since version 2 every feature is a built-in plugin (plugins\<name>, listed in Scripts\plugins_builtin.txt). An older
# install left its feature modules in Scripts: those exact files (mod_<name>.lua of a feature that is a built-in plugin
# now, and the two files two of them loaded) are taken out, since the plugin replaces them. Nothing else is removed.
$builtinList = Join-Path $ScriptsSrc "plugins_builtin.txt"
if ((Test-Path -LiteralPath $installedScripts) -and (Test-Path -LiteralPath $builtinList)) {
    $superseded = @("company_camp.lua", "weather_hail.lua")
    foreach ($n in (Get-Content -LiteralPath $builtinList | Where-Object { $_ -match '^\s*[\w]+\s*$' })) { $superseded += "mod_$($n.Trim()).lua" }
    $gone = @()
    foreach ($f in $superseded) {
        $p = Join-Path $installedScripts $f
        if ((Test-Path -LiteralPath $p) -and -not $srcNames.ContainsKey($f.ToLowerInvariant())) {
            if ($PSCmdlet.ShouldProcess($p, "Remove the old module $f (that feature is a built-in plugin now)")) { Remove-Item -LiteralPath $p -Force }
            $gone += $f
        }
    }
    if ($gone.Count -gt 0) { Dim "              older modules taken out (now built-in plugins): $($gone -join ', ')" }
}
# modules.txt came over from this version (no modules of its own any more); a module the player added and that is
# still there (Scripts\mod_<name>.lua) is listed again, so it keeps loading
$keepModules = @($oldModules | Where-Object { Test-Path -LiteralPath (Join-Path $installedScripts "mod_$_.lua") })
if ($keepModules.Count -gt 0) {
    $newList = @(Get-Content -LiteralPath (Join-Path $ScriptsSrc "modules.txt") -ErrorAction SilentlyContinue | Where-Object { $_.Trim() })
    $merged = @($newList + ($keepModules | Where-Object { $newList -notcontains $_ }))
    if ($PSCmdlet.ShouldProcess($oldModulesTxt, "Keep your own modules listed: $($keepModules -join ', ')")) {
        [IO.File]::WriteAllText($oldModulesTxt, ($merged -join "`r`n") + "`r`n", (New-Object Text.UTF8Encoding $false))
    }
    Dim "              your own modules kept in modules.txt: $($keepModules -join ', ')"
}
if (Test-Path -LiteralPath $installedScripts) {
    $extra = @(Get-ChildItem -LiteralPath $installedScripts -File | Where-Object { -not $srcNames.ContainsKey($_.Name.ToLowerInvariant()) } | ForEach-Object { $_.Name })
    if ($extra.Count -gt 0) { Dim "              left in place (not part of this version): $($extra -join ', ')" }
}
# ---- bring the spare copy back (decided above: the spare copy has a stamp, the mod's folder here has no settings)
# settings.lua and the record files go into data\, saves\* into data\saves\, plugins.txt to plugins\plugins.txt (it
# comes back here, before the plugins step below, so that this version's new lines are then added to it as to any
# plugins.txt of the player's). A file that is there is never written over; neither is one whose two banks
# (name.bankA.ext, name.bankB.ext) are there. Last, the stamp's pairing mark is written to data\mirror_mark.txt: read
# from mirror.lua as text (the file is never run), and only when something came back and no mark is there.
# templates.lua (the Mods page's own templates) goes to plugins\templates.lua under the same rules.
# A file of the spare copy that is empty or holds a NUL byte is never brought back; where <name> is missing or such,
# and <name>.tmp is whole, the .tmp is brought back under the plain name (Get-SpareFile), and the words say so.
$pluginsBack = $false
if ($bringBack) {
    # what to bring back: (the spare copy's folder, the file's name, where it goes, the name as it is shown)
    $pairs = @()
    foreach ($place in @(@($MirrorDir, $liveData, ""), @((Join-Path $MirrorDir "saves"), (Join-Path $liveData "saves"), "saves\"))) {
        if (-not (Test-Path -LiteralPath $place[0] -PathType Container)) { continue }
        # the names in that folder; "<name>.tmp" stands for <name> (see Get-SpareFile)
        $names = @{}
        foreach ($f in @(Get-ChildItem -LiteralPath $place[0] -File -Force)) {
            $isTmp = $f.Name.ToLowerInvariant().EndsWith(".tmp")
            $n = if ($isTmp) { $f.Name.Substring(0, $f.Name.Length - 4) } else { $f.Name }
            if (-not $n) { continue }
            if (-not $isTmp -or -not $names.ContainsKey($n.ToLowerInvariant())) { $names[$n.ToLowerInvariant()] = $n }
        }
        foreach ($key in @($names.Keys | Sort-Object)) {
            if ($key.EndsWith(".tmp") -or $MirrorNeverExt -contains [IO.Path]::GetExtension($key)) { continue }
            if (-not $place[2] -and $MirrorNotRecords -contains $key) { continue }
            $pairs += , @($place[0], $names[$key], (Join-Path $place[1] $names[$key]), ($place[2] + $names[$key]))
        }
    }
    # the two files of the Mods page: the player's choice of parts, and their own templates
    foreach ($n in @("plugins.txt", "templates.lua")) {
        if ((Test-Path -LiteralPath (Join-Path $MirrorDir $n) -PathType Leaf) -or (Test-Path -LiteralPath (Join-Path $MirrorDir "$n.tmp") -PathType Leaf)) { $pairs += , @($MirrorDir, $n, (Join-Path (Join-Path $Dst "plugins") $n), $n) }
    }
    $back = New-Object System.Collections.Generic.List[string]
    $notBack = New-Object System.Collections.Generic.List[string]
    $damaged = New-Object System.Collections.Generic.List[string]
    foreach ($pair in $pairs) {
        $to = $pair[2]; $name = $pair[3]
        $ext = [IO.Path]::GetExtension($to); $stem = $to.Substring(0, $to.Length - $ext.Length)
        if ((Test-Path -LiteralPath $to) -or (Test-Path -LiteralPath ($stem + ".bankA" + $ext)) -or (Test-Path -LiteralPath ($stem + ".bankB" + $ext))) { continue }    # never over a live file
        $src = Get-SpareFile $pair[0] $pair[1]
        if (-not $src) { $damaged.Add($name); continue }                    # empty, or NUL bytes in it: not brought back
        $shown = if ($src.Tmp) { "$name (from $($pair[1]).tmp)" } else { $name }
        if ($PSCmdlet.ShouldProcess($to, "Bring back from the spare copy ($($src.Path))")) {
            try {
                $parent = Split-Path -Parent $to
                if (-not (Test-Path -LiteralPath $parent)) { [void](New-Item -ItemType Directory -Path $parent -Force) }
                Copy-Item -LiteralPath $src.Path -Destination $to -ErrorAction Stop
                $back.Add($shown)
                if ($name -eq "plugins.txt") { $pluginsBack = $true }
            } catch { $notBack.Add($name) }
        } else { $back.Add($shown); if ($name -eq "plugins.txt") { $pluginsBack = $true } }       # a dry run: what a real run brings back
    }
    $markNote = ""
    if ($back.Count -gt 0 -and $notBack.Count -eq 0) {
        $markFile = Join-Path $liveData "mirror_mark.txt"
        # The mod writes the stamp one value a line, the mark with Lua's %q:   mark = "<letters and digits>",
        # and it accepts letters and digits only (readStamp and readLiveMark in domesday_mirror.lua). The live file
        # is written the way the mod writes it: the mark and a line end.
        $m = [regex]::Match([IO.File]::ReadAllText($stampFile.Path), '(?<![A-Za-z0-9_])mark[^\S\r\n]*=[^\S\r\n]*"([A-Za-z0-9]+)"')
        if ($m.Success -and $m.Groups[1].Value -and -not (Test-Path -LiteralPath $markFile)) {
            if ($PSCmdlet.ShouldProcess($markFile, "Write the spare copy's pairing mark")) {
                try { [IO.File]::WriteAllText($markFile, $m.Groups[1].Value + "`n", $Utf8); $markNote = "; the pairing mark is written" } catch { $markNote = "; the pairing mark could NOT be written" }
            } else { $markNote = "; the pairing mark" }
        } elseif (-not $m.Success -or -not $m.Groups[1].Value) { $markNote = "; the stamp holds no pairing mark, so none was written" }
    }
    if ($DryRun) {
        if ($back.Count -gt 0) { Say "Spare copy:   a real run brings back your settings and records from the spare copy of $mirrorDate ($($back.Count) files$markNote):" ; Dim "              $($back -join ', ')" }
    } elseif ($notBack.Count -gt 0) {
        Warn "Spare copy:   only a part of your settings and records came back from the spare copy of $mirrorDate."
        Warn "              Came back:         $(if ($back.Count -gt 0) { $back -join ', ' } else { 'nothing' })"
        Warn "              Did NOT come back: $($notBack -join ', ')"
        Warn "              The spare copy itself is untouched. Copy those files by hand from"
        Warn "                  $MirrorDir"
        Warn "              to  $liveData   (plugins.txt and templates.lua belong in $(Join-Path $Dst 'plugins'))"
    } elseif ($back.Count -gt 0) {
        Good "Brought back your settings and records from the spare copy of $mirrorDate."
        Dim  "              ($($back.Count) files: $($back -join ', ')$markNote)"
    }
    if ($damaged.Count -gt 0) {
        Warn "$(if ($back.Count -eq 0 -and $notBack.Count -eq 0) { 'Spare copy:   ' } else { '              ' })Not brought back, because the spare copy's own file is empty or damaged: $($damaged -join ', ')"
    }
}
# the plugins folder (PLUGINS.md): the mod's own features (built-in plugins), the plugins that start switched off (the
# samples and the unfinished parts), the platform's own folder and the template are copied; plugin folders of the
# player's own are not touched.
# plugins.txt there is the PLAYER'S file: which plugins are on is their choice, and the game's Mods page writes it. It
# is made once (everything in it off) and never overwritten. An update only ADDS to it: a line "# name" of this
# version's plugins.txt whose name the player's file does not hold in any form ("name" on, "-name" off, "# name"
# listed and off) is put at its end, so a plugin that is new in this version shows on the Mods page, switched off.
# Not one byte of what is already in the file changes.
# The name on a line of plugins.txt, read the way the mod reads it (lineName in domesday_plugins.lua); $null: none.
function Get-PluginLine([string]$line) {
    if ($line -match '^\s*([A-Za-z0-9_]+)\s*$') { return @{ Name = $Matches[1]; Form = "on" } }
    if ($line -match '^\s*-\s*([A-Za-z0-9_]+)\s*$') { return @{ Name = $Matches[1]; Form = "minus" } }
    if ($line -match '^\s*#\s*([A-Za-z0-9_]+)\s*$') { return @{ Name = $Matches[1]; Form = "listed" } }
    return $null
}
$PluginsSrc = Join-Path (Split-Path -Parent $ScriptsSrc) "plugins"
if (Test-Path -LiteralPath $PluginsSrc) {
    $pd = Join-Path $Dst "plugins"
    $builtin = @{}
    if (Test-Path -LiteralPath $builtinList) { foreach ($n in (Get-Content -LiteralPath $builtinList)) { if ($n.Trim()) { $builtin[$n.Trim()] = $true } } }
    # the plugins this version's plugins.txt lists (each one switched off): the samples and the unfinished parts
    $listSrc = Join-Path $PluginsSrc "plugins.txt"
    $ourLines = New-Object System.Collections.Generic.List[string]      # "# name" lines, in the file's order
    $listed = @{}
    if (Test-Path -LiteralPath $listSrc) {
        foreach ($l in ([IO.File]::ReadAllText($listSrc) -split "`r?`n")) {
            $pl = Get-PluginLine $l
            if (-not $pl) { continue }
            if (-not $listed.ContainsKey($pl.Name)) { $listed[$pl.Name] = $true; if ($pl.Form -eq "listed") { $ourLines.Add("# " + $pl.Name) } }
        }
    }
    # counted: the real plugins only, by the two lists (not _platform and _template, which are copied but are not plugins)
    $nb, $ns = 0, 0
    foreach ($d in Get-ChildItem -LiteralPath $PluginsSrc -Directory) {
        $to = Join-Path $pd $d.Name
        $what = if ($builtin.ContainsKey($d.Name)) { "Copy the feature $($d.Name) (a built-in plugin)" } elseif ($listed.ContainsKey($d.Name)) { "Copy the plugin $($d.Name) (it starts switched off)" } else { "Copy the folder $($d.Name)" }
        if ($PSCmdlet.ShouldProcess($to, $what)) {
            [void](New-Item -ItemType Directory -Path $to -Force)
            Copy-Item -Path (Join-Path $d.FullName "*") -Destination $to -Recurse -Force
        }
        if ($builtin.ContainsKey($d.Name)) { $nb++ } elseif ($listed.ContainsKey($d.Name)) { $ns++ }
    }
    $list = Join-Path $pd "plugins.txt"
    $listNote = "your plugins.txt is kept"
    if (Test-Path -LiteralPath $list) {
        $bytes = [IO.File]::ReadAllBytes($list)
        $theirs = $Utf8.GetString($bytes)
        $have = @{}
        foreach ($l in ($theirs -split "`r?`n")) { $pl = Get-PluginLine $l; if ($pl) { $have[$pl.Name] = $true } }
        $add = @($ourLines | Where-Object { -not $have.ContainsKey($_.Substring(2)) })
        if ($add.Count -gt 0) {
            $nl = if ($theirs -match "`r`n") { "`r`n" } else { "`n" }
            $tail = $(if ($bytes.Length -gt 0 -and $bytes[$bytes.Length - 1] -ne 10) { $nl } else { "" }) + ($add -join $nl) + $nl
            $names = ($add | ForEach-Object { $_.Substring(2) }) -join ", "
            if ($PSCmdlet.ShouldProcess($list, "Add to the end of your plugins list, switched off: $names")) {
                [IO.File]::WriteAllBytes($list, [byte[]]($bytes + $Utf8.GetBytes($tail)))
            }
            $listNote = "your plugins.txt is kept; new in this version and $(if ($DryRun) { 'a real run adds them' } else { 'added' }) to its end, switched off: $names"
        }
    } elseif (Test-Path -LiteralPath $listSrc) {
        if ($PSCmdlet.ShouldProcess($list, "Make the plugins list (everything in it switched off)")) { Copy-Item -LiteralPath $listSrc -Destination $list }
        $listNote = if ($DryRun) { "a real run makes plugins.txt, the list of which of them are on" } else { "plugins.txt made: the list of which of them are on" }
    }
    if ($pluginsBack) { $listNote = if ($DryRun) { "a real run brings your plugins.txt back from the spare copy and adds this version's new lines to its end" } else { $listNote -replace '^your plugins\.txt is kept', 'your plugins.txt came back from the spare copy' } }
    Say ("Plugins:      {0} features, and {1} more that start switched off, in {2}" -f $nb, $ns, $pd)
    Dim  "              ($listNote)"
}
# The native helper's sources (native\, beside Scripts\ and plugins\): the framework's native service looks for them
# in the installed mod's folder. A QUIET copy: the service is off by default, so nothing is said about it (a dry run
# still lists the files, as it lists every change). Files are copied when new or changed. A file this installer put
# there earlier and that this version no longer has is removed: which files are "ours" is read from the installer's
# own record (the lines "native=" in installed-version.txt), so nothing else in that folder is ever removed.
# A .dll or .exe is never copied from there and never removed here: a helper is built on the player's own PC, and
# nothing is built by this installer.
$NativeSrc = Join-Path (Split-Path -Parent $ScriptsSrc) "native"
$nativeDst = Join-Path $Dst "native"
$nativeNow = @()
if (Test-Path -LiteralPath $NativeSrc) {
    foreach ($f in Get-ChildItem -LiteralPath $NativeSrc -Recurse -File | Where-Object { $_.Extension -notin ".dll", ".exe" } | Sort-Object FullName) {
        $rel = $f.FullName.Substring($NativeSrc.Length + 1)
        $nativeNow += $rel
        $target = Join-Path $nativeDst $rel
        if ((Test-Path -LiteralPath $target) -and (Get-Sha $target) -eq (Get-Sha $f.FullName)) { continue }
        if ($PSCmdlet.ShouldProcess($target, "Copy from $($f.FullName)")) {
            $parent = Split-Path -Parent $target
            if (-not (Test-Path -LiteralPath $parent)) { [void](New-Item -ItemType Directory -Path $parent -Force) }
            Copy-Item -LiteralPath $f.FullName -Destination $target -Force
        }
    }
}
$nativeBefore = @()
if (Test-Path -LiteralPath $VersionFile) { $nativeBefore = @([IO.File]::ReadAllLines($VersionFile) | ForEach-Object { if ($_ -match '^native=(.+)$') { $Matches[1] } }) }
foreach ($rel in $nativeBefore) {
    if ($nativeNow -contains $rel -or $rel -match '\.\.' -or $rel -match '\.(dll|exe)$') { continue }
    $old = Join-Path $nativeDst $rel
    if (Test-Path -LiteralPath $old -PathType Leaf) {
        if ($PSCmdlet.ShouldProcess($old, "Remove (this version no longer has it)")) {
            Remove-Item -LiteralPath $old -Force
            # and the folders that left empty, up to native\ itself
            $dir = Split-Path -Parent $old
            while ($dir.Length -ge $nativeDst.Length -and (Test-Path -LiteralPath $dir) -and -not (Get-ChildItem -LiteralPath $dir -Force)) { Remove-Item -LiteralPath $dir -Force; $dir = Split-Path -Parent $dir }
        }
    }
}
# The installer's record in the mod's folder: which version this is, for the next run's "This is what I found", and
# which files it put into native\. Written only when it says something new.
$versionText = "# Written by $Product's installer: the version it put into this folder (`"dev`": a copy of the repository), and`r`n# the files it put into native\. Uninstall.cmd removes this file.`r`nversion=$(if ($ThisVersion) { $ThisVersion } else { 'dev' })`r`n" + (($nativeNow | ForEach-Object { "native=$_`r`n" }) -join "")
if (-not (Test-Path -LiteralPath $VersionFile) -or [IO.File]::ReadAllText($VersionFile) -ne $versionText) {
    if ($PSCmdlet.ShouldProcess($VersionFile, "Write which version was installed ($(Get-VersionText $ThisVersion))")) { [IO.File]::WriteAllText($VersionFile, $versionText, $Utf8) }
}
$data = Join-Path $Dst "data"
if (Test-Path -LiteralPath $data) {
    $nData = @(Get-ChildItem -LiteralPath $data -Recurse -File -ErrorAction SilentlyContinue).Count
    if ($bringBack -and -not $DryRun -and $back.Count -gt 0) { Dim ("Your data:    {0} ({1} files, those brought back among them; nothing that was there was touched)" -f $data, $nData) }
    else { Dim ("Your data:    {0} (not touched; {1} files)" -f $data, $nData) }
}
# The spare copy's folder: made here, with saves\ in it and a note, because the game side never makes folders (without
# them it keeps no spare copy). One line, and only when the folder is new. Trouble here never stops the install.
if ($MirrorDir) {
    try {
        $mirrorNew = -not (Test-Path -LiteralPath $MirrorDir)
        foreach ($d in @($MirrorDir, (Join-Path $MirrorDir "saves"))) {
            if (-not (Test-Path -LiteralPath $d)) { if ($PSCmdlet.ShouldProcess($d, "Create folder (the spare copy of your settings and records)")) { [void](New-Item -ItemType Directory -Path $d -Force -ErrorAction Stop) } }
        }
        $note = Join-Path $MirrorDir "README.txt"
        if (-not (Test-Path -LiteralPath $note) -or [IO.File]::ReadAllText($note) -ne $MirrorReadme) {
            if ($PSCmdlet.ShouldProcess($note, "Write the note that says what this folder is")) { [IO.File]::WriteAllText($note, $MirrorReadme, $Utf8) }
        }
        if ($mirrorNew) { Dim "Spare copy:   $MirrorDir ($(if ($DryRun) { 'a real run makes it' } else { 'made' }): the mod keeps a second copy of your settings and records there)" }
    } catch { Warn "Spare copy:   the folder $MirrorDir could not be made ($($_.Exception.Message)). The mod works without it, but keeps no spare copy." }
}

# ---------------------------------------------------------------- switch it on
$mt = Read-ModsTxt
$at = Find-ModLine $mt.Lines
$switchedOnNow = $false
if ($at -ge 0) {
    if ($mt.Lines[$at] -match ":\s*1\s*$") { Say "mods.txt:     $ModName is already on" }
    else { $mt.Lines[$at] = "$ModName : 1"; Write-ModsTxt $mt "switch $ModName on (it was off)"; $switchedOnNow = $true }
} else {
    $before = -1
    for ($i = 0; $i -lt $mt.Lines.Count; $i++) { if ($mt.Lines[$i].TrimStart().StartsWith("; Built-in keybinds")) { $before = $i; break } }
    if ($before -lt 0) { for ($i = 0; $i -lt $mt.Lines.Count; $i++) { if ($mt.Lines[$i] -match "^\s*Keybinds\s*:") { $before = $i; break } } }
    if ($before -lt 0) {
        while ($mt.Lines.Count -gt 0 -and $mt.Lines[$mt.Lines.Count - 1].Trim() -eq "") { $mt.Lines.RemoveAt($mt.Lines.Count - 1) }
        $mt.Lines.Add("$ModName : 1"); $mt.Lines.Add("")
    } else {
        $ins = $before
        while ($ins -gt 0 -and $mt.Lines[$ins - 1].Trim() -eq "") { $ins-- }
        $mt.Lines.Insert($ins, "$ModName : 1")
    }
    Write-ModsTxt $mt "add `"$ModName : 1`" (the mod is switched on)"
    $switchedOnNow = $true
}

# ---------------------------------------------------------------- the editor
# This installer installs the MOD. The save editor is a program of its own, with its own start file, and it is the
# editor's switch "Start with the game" that writes or removes editor_location.txt in the mod's folder: without
# -WithEditor nothing below runs, that file is neither written nor removed, and nothing here can stop an install.
# -WithEditor is temporary, for the developer's PC. The functions that build a program and check that Windows lets it
# run stay in this file on purpose: the mod's native helper will be built with them.
function Get-SmartAppControl {
    try { $v = (Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' -ErrorAction Stop).VerifiedAndReputablePolicyState } catch { return "unknown" }
    switch ([int]$v) { 0 { return "off" } 1 { return "on" } 2 { return "evaluation" } default { return "unknown" } }
}
function Test-Downloaded([string]$path) { return [bool](Get-Item -LiteralPath $path -Stream Zone.Identifier -ErrorAction SilentlyContinue) }
# runs a program and waits; never throws. Started = $false when Windows refused to start it.
function Invoke-Program([string]$file, [string]$arguments, [int]$timeoutSec) {
    $r = @{ Started = $false; Code = -1; Out = ""; Err = ""; Error = ""; ErrorCode = 0; TimedOut = $false }
    $psi = New-Object System.Diagnostics.ProcessStartInfo($file, $arguments)
    $psi.UseShellExecute = $false; $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true; $psi.RedirectStandardError = $true
    $psi.WorkingDirectory = Split-Path -Parent $file
    try { $p = [System.Diagnostics.Process]::Start($psi) }
    catch {
        $e = $_.Exception; while ($e.InnerException -and -not ($e -is [System.ComponentModel.Win32Exception])) { $e = $e.InnerException }
        $r.Error = $e.Message; if ($e -is [System.ComponentModel.Win32Exception]) { $r.ErrorCode = $e.NativeErrorCode }
        return $r
    }
    $r.Started = $true
    $o = $p.StandardOutput.ReadToEndAsync(); $er = $p.StandardError.ReadToEndAsync()
    if (-not $p.WaitForExit($timeoutSec * 1000)) { $r.TimedOut = $true; try { $p.Kill() } catch { } ; [void]$p.WaitForExit(5000) }
    $r.Code = $p.ExitCode; $r.Out = $o.Result; $r.Err = $er.Result
    return $r
}
# Does Windows let this Domesday.exe run? "--port selftest" makes it stop at once with an error (no port is opened,
# nothing is written), which shows that it started.
function Test-EditorRuns([string]$path) {
    $r = Invoke-Program $path "--port selftest" 30
    if (-not $r.Started) { return @{ Runs = $false; Why = $r.Error; Code = $r.ErrorCode } }
    if (($r.Err + $r.Out) -match "FATAL|FormatException") { return @{ Runs = $true } }
    return @{ Runs = $false; Why = ("it was started but stopped at once (exit code 0x{0:X8})" -f $r.Code); Code = $r.Code }
}
function Show-Blocked($test, [string]$path) {
    $sac = Get-SmartAppControl
    Warn "Editor:       Windows did not let Domesday.exe run: $($test.Why)"
    # Windows writes its log entry a moment after the refusal
    for ($try = 0; $try -lt 4; $try++) {
        try {
            $ev = @(Get-WinEvent -FilterHashtable @{ LogName = 'Microsoft-Windows-CodeIntegrity/Operational'; StartTime = (Get-Date).AddMinutes(-3) } -MaxEvents 50 -ErrorAction Stop |
                Where-Object { ($_.Id -eq 3077 -or $_.Id -eq 3033) -and $_.Message -like "*Domesday*" })
            if ($ev.Count -gt 0) { Dim ("              Windows logged it as Code Integrity event {0} (Event Viewer: Applications and Services Logs >" -f $ev[0].Id); Dim "              Microsoft > Windows > CodeIntegrity > Operational)."; break }
        } catch { break }
        Start-Sleep -Milliseconds 700
    }
    if ($sac -eq "on" -or $sac -eq "evaluation") {
        Say "              This is Smart App Control: it stops programs it does not know yet, and a Domesday.exe built"
        Say "              on this computer is new to it."
    }
    Say "              The mod is installed and works in the game without the editor. What you can do:"
    Say "                - Run Install.cmd again later. Smart App Control decides each new file afresh, and it has let"
    Say "                  a rebuilt Domesday.exe through on another try."
    Say "                - Play without the editor. The start-up window then says the editor was not found."
    if ($sac -eq "on" -or $sac -eq "evaluation") {
        Say "                - Smart App Control's own setting is in Windows Security > App & browser control. Domesday does"
        Say "                  not ask you to change it (once off, Windows may not let you switch it back on without a reset)."
    }
}
function Build-Editor([string]$why) {
    Say "Editor:       $(if ($DryRun) { 'a real run builds' } else { 'building' }) Domesday.exe from the source in editor\src\ ($why)..."
    $csc = First-Existing @((Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\csc.exe"), (Join-Path $env:WINDIR "Microsoft.NET\Framework\v4.0.30319\csc.exe"))
    if (-not $csc) { Warn "              The C# compiler that comes with Windows (.NET Framework 4) was not found, so the editor cannot be built here."; return $false }
    $src = Join-Path $EditorDir "src"
    if (-not (Test-Path -LiteralPath (Join-Path $src "Program.cs"))) { Warn "              The editor's source (editor\src\*.cs) is not in this folder."; return $false }
    $mine = @(Get-Process -Name "Domesday" -ErrorAction SilentlyContinue | Where-Object { try { $_.Path -eq $Exe } catch { $false } })
    if ($mine.Count -gt 0) {
        Warn "              The editor is running from this folder right now, so its program cannot be replaced. The installer"
        Warn "              does not stop it: close it (or close the game, which stops it), then run Install.cmd again."
        return $false
    }
    if (-not $PSCmdlet.ShouldProcess($Exe, "Build with $csc from $src\*.cs, then check that Windows lets it run")) { return $true }
    $tmp = Join-Path $EditorDir "Domesday.new.exe"
    if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force }
    $cscArgs = '/nologo /optimize+ /platform:x64 /codepage:65001 /target:exe "/out:{0}" /r:System.dll /r:System.Core.dll /r:System.Drawing.dll /r:System.Web.Extensions.dll "{1}"' -f $tmp, (Join-Path $src "*.cs")
    $c = Invoke-Program $csc $cscArgs 300
    if (-not $c.Started -or $c.Code -ne 0 -or -not (Test-Path -LiteralPath $tmp)) {
        Warn "              The build failed$(if (-not $c.Started) { ': ' + $c.Error } else { ' (compiler exit code ' + $c.Code + ')' })."
        foreach ($l in @(($c.Out + "`n" + $c.Err) -split "`r?`n" | Where-Object { $_.Trim() } | Select-Object -First 12)) { Dim "                $l" }
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force }
        return $false
    }
    $test = Test-EditorRuns $tmp
    if (-not $test.Runs) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue; Show-Blocked $test $Exe; return $false }
    if (Test-Path -LiteralPath $Exe) { Move-Item -LiteralPath $Exe -Destination (Join-Path $EditorDir "Domesday_prev.exe") -Force }
    Move-Item -LiteralPath $tmp -Destination $Exe
    Good ("Editor:       Domesday.exe built ({0} KB), and Windows lets it run." -f [int]((Get-Item -LiteralPath $Exe).Length / 1KB))
    return $true
}

$editorReady = $false
$editorAsked = [bool]$WithEditor
$Exe = Join-Path $EditorDir "Domesday.exe"
$Watcher = $null; $Launcher = $null
if ($editorAsked) {
    # the two scripts the game runs live in the editor's own folder, editor\with-game\ (the same place the editor's
    # switch "Start with the game" takes them from)
    $Watcher = First-Existing @((Join-Path $EditorDir "with-game\editor-with-game.ps1"))
    $Launcher = First-Existing @((Join-Path $EditorDir "with-game\editor-launcher.ps1"))
    if (-not $Watcher) {
        Warn "Editor:       -WithEditor: editor\with-game\editor-with-game.ps1 is not in this folder, so the editor part was left out."
        Say  "              The mod is installed all the same."
        $editorAsked = $false
    }
}
if ($editorAsked) {
    if ("$Exe$Watcher$Launcher" -match '[%"]') { Warn "WARNING: the Domesday folder's path holds % or `", which cannot be passed through cmd.exe; the game will not be able to start the editor. Move the Domesday folder." }

    $why = $null
    if ($Build) { $why = "a fresh build was asked for (-Build)" }
    elseif (-not (Test-Path -LiteralPath $Exe)) {
        Say "Editor:       Domesday comes as source code: the editor program is built here, on your computer, with the"
        Say "              C# compiler that is part of Windows (so it does not carry Windows' `"downloaded`" mark)."
        $why = "this takes a few seconds"
    }
    elseif (Test-Downloaded $Exe) {
        $sac = Get-SmartAppControl
        Say "Editor:       this Domesday.exe came from the internet (Windows marks downloaded files)."
        if ($sac -eq "on" -or $sac -eq "evaluation") {
            Say "              Smart App Control is on, and it is warier of downloaded programs. A copy built here from the"
            Say "              included source does the same and is more likely to be allowed."
            if (Ask "              Build a fresh copy here?" $true) { $why = "instead of the downloaded one" }
        }
    }
    if ($why) { $editorReady = Build-Editor $why }
    elseif ($DryRun) { Say "Editor:       $Exe (a real run checks here that Windows lets it run)"; $editorReady = $true }
    else {
        $test = Test-EditorRuns $Exe
        if ($test.Runs) { Say "Editor:       $Exe (Windows lets it run)"; $editorReady = $true }
        else {
            Show-Blocked $test $Exe
            if ((Test-Path -LiteralPath (Join-Path $EditorDir "src\Program.cs")) -and (Ask "              Try building a fresh copy here from the source?" $true)) {
                $editorReady = Build-Editor "the one here was blocked"
            }
        }
    }

    $content = "# Written by install.ps1: where the Domesday editor is. When the game starts, the mod shows the Domesday window`r`n" +
               "# and starts the editor in the background. Delete this file, or switch the mod's editor feature off, to stop that.`r`n" +
               "exe = $Exe`r`nwatcher = $Watcher`r`n" + $(if ($Launcher) { "launcher = $Launcher`r`n" } else { "" })
    $old = if (Test-Path -LiteralPath $LocationFile) { [IO.File]::ReadAllText($LocationFile) } else { $null }
    if ($old -ne $content) {
        if ($PSCmdlet.ShouldProcess($LocationFile, "Write the editor's location ($Exe)")) { [IO.File]::WriteAllText($LocationFile, $content, $Utf8) }
        Say "Editor:       the game will start it from this folder (location written)"
    } else { Dim "Editor:       the game starts it from this folder (location unchanged)" }
} elseif ($NoEditor) { Dim "(-NoEditor is no longer needed: this installer installs the mod only.)" }

# ---------------------------------------------------------------- what now
Say ""
if ($DryRun) { Warn "That was a dry run (-WhatIf): nothing was changed."; exit 0 }
Good "$Product is installed."
Say ""
if ($editorAsked) {
    Say "About the editor: as the game starts, a window titled `"Domesday`" shows what the mod adds and counts down."
    Say "  Press any key (or click it) to stop the countdown and read; its Close button then closes it. O opens the"
    Say "  editor, Esc skips the editor this time. The editor then runs in the background while you play. Open it in"
    Say "  your browser at any time:"
    Good "      http://localhost:$Port/"
    Say "  Its Mod page switches the features on and off. Letters and village events start switched off."
    if (-not $editorReady) { Warn "  (The editor is not ready yet: see above. The mod works in the game without it.)" }
    Say "  Keep this folder where it is: the editor runs from here ($EditorDir)."
} else {
    Say "The mod's features are on in the game. Its Mods page, on the game's main menu, switches each one off or on."
}
Say "To take it all out again: double-click Uninstall.cmd."
# one warning: a mod manager can delete the folder the mod, its settings and its records are in. They survive in
# the spare copy, and this installer brings them back.
Warn "Keep in mind: a mod manager that reinstalls UE4SS, or starts the game `"without mods`", deletes the whole ue4ss folder,"
if ($MirrorDir -and (Test-Path -LiteralPath $MirrorDir)) {
    Warn "and this mod with it. Your settings and records are not lost: while you play, the mod keeps a spare copy of them in"
    Warn "    $MirrorDir"
    Warn "After such a wipe, double-click Install.cmd again: it puts the mod back and brings them back from there."
} else {
    Warn "and with it this mod's settings and records. Before you use one, copy this folder somewhere safe:"
    Warn "    $(Join-Path $Dst 'data')"
}
Say ""
# the last lines: what the player does now
Good "What to do next:"
if ($gameRunning -and ($ue4ssInstalledNow -or $switchedOnNow)) {
    Warn "  1. Manor Lords is running. Close it and start it again, so that UE4SS and the mod load."
    Say  "  2. Look at the game's main menu. A new button named Mods is there: the mod is running."
} elseif ($gameRunning) {
    Say "  Nothing. Manor Lords is running, and the updated scripts load by themselves within seconds."
    Say "  (A few changes need the game to be closed and started again.)"
} else {
    Say "  1. Start Manor Lords, the way you always do."
    Say "  2. Look at the game's main menu. A new button named Mods is there: the mod is running."
}
Say "  If something goes wrong: double-click copy-logs.cmd in $PSScriptRoot"
Say "  It puts UE4SS's log and the mod's own log lines on the clipboard, ready to paste into a bug report."
exit 0
