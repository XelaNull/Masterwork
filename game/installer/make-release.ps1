<#
.SYNOPSIS
    Assembles the self-contained release folder dist\Domesday\: the mod, the editor's source, the installer, the docs
    and the UE4SS build Domesday was tested with. Nothing is uploaded, published or downloaded.

.DESCRIPTION
    From this repository it copies:
        Install.cmd, Uninstall.cmd, install.ps1, uninstall.ps1, build.cmd, "Start Domesday.cmd", run.ps1
        README.md (made from README_REPO.md without its draft note), EDITOR.md (the editor's own README.md),
        THIRD_PARTY.md, game\PLAYER_GUIDE.md
        src\*.cs, web\*, game\DomesdayBridge\Scripts\*.lua and modules.txt (what the installer installs)
        game\tools\editor-with-game.ps1, editor-launcher.ps1, whats-in.txt (with the version filled in)
        No Domesday.exe: a release ships the editor as source and the installer builds it on the player's computer
        (decided 2026-12-01). -IncludeExe adds this folder's exe, for a developer's private testing only.
    From the game's folder it copies UE4SS into UE4SS\: dwmapi.dll and ue4ss\ with UE4SS.dll, UE4SS-settings.ini,
    LICENSE and UE4SS's standard mods, and a mods.txt that lists those mods with the on/off states they have in the
    game. Left out: logs, crash dumps, object and header dumps, caches, and every other mod (DomesdayBridge is
    installed from the scripts; RetinueProbe and the like are personal). It refuses a UE4SS that is not the tested
    build (SHA-256 of UE4SS.dll and dwmapi.dll below) unless -AnyUE4SS.
    Never copied: lib\ (the Oodle runtime, proprietary), data\, backups\, the player's records, the game's own files.
    The previous dist\Domesday is replaced (only a folder this script made: it holds "READ ME FIRST.txt").

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File make-release.ps1
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File make-release.ps1 -Version 1.0
#>
param(
    [string]$Out = "",          # default: <this folder>\dist\Domesday
    [string]$GameDir = "",      # where to take UE4SS from; default: the Manor Lords found through Steam
    [string]$Version = "",      # shown in the start-up window; default: today's date (yyyy.MM.dd)
    [switch]$IncludeExe,        # developer-only: players' releases are built without it
    [switch]$AnyUE4SS
)
$ErrorActionPreference = "Stop"
$Root = $PSScriptRoot
$Utf8 = New-Object System.Text.UTF8Encoding($false)
$Tested = @{ Build = "30afe5ff"; Version = "4.0.0"
    "ue4ss\UE4SS.dll" = "3843D81A8280096B0DE3C750EEBF15507E374C250DC551CBF07E7BE7ACC1E2BA"
    "dwmapi.dll" = "21FAFB3E49958E2B16721D57D5C1AF3EFCAAAE6D91A430BB6124A67E80F5FB42" }
# the mods that come with UE4SS itself (4.0.0 ships the first nine; the last two came with some 3.x builds)
$StandardMods = @("BPML_GenericFunctions", "BPModLoaderMod", "CheatManagerEnablerMod", "ConsoleCommandsMod", "ConsoleEnablerMod",
                  "Keybinds", "LineTraceMod", "SplitScreenMod", "shared", "ActorDumperMod", "jsbLuaProfilerMod")
# UE4SS settings that matter for Manor Lords and this mod, as tested
$Settings = [ordered]@{
    "General.EnableHotReloadSystem"            = @("0", "Ctrl+R would reload every Lua mod at once; the mod reloads its own parts itself")
    "General.bUseUObjectArrayCache"            = @("false", "the shipped choice; the comment in the file says turning it off helps with crashes at start")
    "General.DefaultExecuteInGameThreadMethod" = @("EngineTick", "the mod runs its work on the game thread once per frame")
    "Debug.ConsoleEnabled"                     = @("0", "no extra UE4SS console window beside the game")
    "Debug.GuiConsoleEnabled"                  = @("0", "no UE4SS debug window")
    "Hooks.HookProcessInternal"                = @("1", "RegisterHook on Blueprint functions (pop-ups, retinue screen, letters)")
    "Hooks.HookProcessLocalScriptFunction"     = @("1", "RegisterHook on Blueprint functions")
    "Hooks.HookUObjectProcessEvent"            = @("1", "RegisterHook on native functions (save hook, Labor Speed figure)")
    "Hooks.HookEngineTick"                     = @("1", "ExecuteInGameThread")
    "CrashDump.EnableDumping"                  = @("1", "a small crash dump in ue4ss\ if the game crashes inside UE4SS")
}
function Say([string]$t) { Write-Host $t }
function Fail([string]$t) { Write-Host "STOPPED: $t" -ForegroundColor Yellow; exit 1 }
function Hex([string]$path) { return (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash }

if (-not $Out) { $Out = Join-Path $Root "dist\Domesday" }
$Out = [IO.Path]::GetFullPath($Out)
if (-not $Version) { $Version = Get-Date -Format "yyyy.MM.dd" }

# ---------------------------------------------------------------- the UE4SS to bundle
if (-not $GameDir) {
    foreach ($key in 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'HKCU:\Software\Valve\Steam') {
        try {
            $item = Get-ItemProperty -LiteralPath $key -ErrorAction Stop
            foreach ($steam in @($item.InstallPath, $item.SteamPath) | Where-Object { $_ }) {
                $libs = @($steam)
                $vdf = Join-Path $steam "steamapps\libraryfolders.vdf"
                if (Test-Path -LiteralPath $vdf) { foreach ($m in [regex]::Matches([IO.File]::ReadAllText($vdf), '"path"\s+"([^"]+)"')) { $libs += ($m.Groups[1].Value -replace '\\\\', '\') } }
                foreach ($l in $libs) { $d = Join-Path $l "steamapps\common\Manor Lords"; if (-not $GameDir -and (Test-Path -LiteralPath (Join-Path $d "ManorLords\Binaries\Win64"))) { $GameDir = $d } }
            }
        } catch { }
    }
    if (-not $GameDir) { Fail "Manor Lords was not found through Steam; pass -GameDir." }
}
$Win64 = Join-Path $GameDir "ManorLords\Binaries\Win64"
$U = Join-Path $Win64 "ue4ss"
foreach ($need in @((Join-Path $Win64 "dwmapi.dll"), (Join-Path $U "UE4SS.dll"), (Join-Path $U "UE4SS-settings.ini"), (Join-Path $U "LICENSE"), (Join-Path $U "Mods\mods.txt"))) {
    if (-not (Test-Path -LiteralPath $need)) { Fail "UE4SS is not complete in $Win64 ($need is missing)." }
}
$vi = (Get-Item -LiteralPath (Join-Path $U "UE4SS.dll")).VersionInfo
$build = [string]$vi.ProductVersion
$ver = "{0}.{1}.{2}" -f $vi.ProductMajorPart, $vi.ProductMinorPart, $vi.ProductBuildPart
$hashes = @{ "ue4ss\UE4SS.dll" = (Hex (Join-Path $U "UE4SS.dll")); "dwmapi.dll" = (Hex (Join-Path $Win64 "dwmapi.dll")) }
$isTested = ($hashes["ue4ss\UE4SS.dll"] -eq $Tested["ue4ss\UE4SS.dll"]) -and ($hashes["dwmapi.dll"] -eq $Tested["dwmapi.dll"])
Say "UE4SS source: $Win64"
Say ("              UE4SS {0} (build {1}){2}" -f $ver, $build, $(if ($isTested) { ", the tested build (hashes match)" } else { ", NOT the tested build" }))
if (-not $isTested -and -not $AnyUE4SS) { Fail "this is not the UE4SS build Domesday was tested with ($($Tested.Version), build $($Tested.Build)). Pass -AnyUE4SS to bundle it anyway." }

# the settings that matter
$ini = @{}; $section = ""
foreach ($l in [IO.File]::ReadAllLines((Join-Path $U "UE4SS-settings.ini"))) {
    if ($l -match '^\s*\[(.+)\]\s*$') { $section = $Matches[1]; continue }
    if ($l -match '^\s*([^;=\s][^=]*?)\s*=\s*(.*?)\s*$') { $ini["$section.$($Matches[1])"] = $Matches[2] }
}
$settingsReport = @()
foreach ($k in $Settings.Keys) {
    $want = $Settings[$k][0]; $have = $ini[$k]
    $ok = ($have -eq $want)
    $settingsReport += ("  {0,-42} {1,-11} {2}{3}" -f $k, $have, $Settings[$k][1], $(if ($ok) { "" } else { "   (tested with $want)" }))
    if (-not $ok) { Write-Host "WARNING: UE4SS setting $k is '$have'; Domesday was tested with '$want'." -ForegroundColor Yellow }
}

# ---------------------------------------------------------------- a clean folder
if (Test-Path -LiteralPath $Out) {
    if (-not (Test-Path -LiteralPath (Join-Path $Out "READ ME FIRST.txt")) -and @(Get-ChildItem -LiteralPath $Out -Force).Count -gt 0) {
        Fail "$Out exists and was not made by this script (no `"READ ME FIRST.txt`"); not touching it."
    }
    Remove-Item -LiteralPath $Out -Recurse -Force
}
[void](New-Item -ItemType Directory -Path $Out -Force)
function Put([string]$from, [string]$to) {
    $src = Join-Path $Root $from
    if (-not (Test-Path -LiteralPath $src)) { Fail "$src is missing." }
    $dst = Join-Path $Out $to
    $dir = Split-Path -Parent $dst
    if (-not (Test-Path -LiteralPath $dir)) { [void](New-Item -ItemType Directory -Path $dir -Force) }
    Copy-Item -LiteralPath $src -Destination $dst -Force
}

# ---------------------------------------------------------------- our files
foreach ($f in @("Install.cmd", "Uninstall.cmd", "install.ps1", "uninstall.ps1", "build.cmd", "Start Domesday.cmd", "run.ps1", "THIRD_PARTY.md")) { Put $f $f }
Put "README.md" "EDITOR.md"
$readme = [IO.File]::ReadAllText((Join-Path $Root "README_REPO.md"))
$readme = [regex]::Replace($readme, '(?s)<!-- draft-note -->.*?<!-- /draft-note -->\s*', '')
[IO.File]::WriteAllText((Join-Path $Out "README.md"), $readme, $Utf8)
Put "game\PLAYER_GUIDE.md" "game\PLAYER_GUIDE.md"
foreach ($f in Get-ChildItem -LiteralPath (Join-Path $Root "src") -Filter *.cs -File) { Put "src\$($f.Name)" "src\$($f.Name)" }
foreach ($f in Get-ChildItem -LiteralPath (Join-Path $Root "web") -Recurse -File) { $rel = $f.FullName.Substring($Root.Length + 1); Put $rel $rel }
$scripts = "game\DomesdayBridge\Scripts"
foreach ($f in Get-ChildItem -LiteralPath (Join-Path $Root $scripts) -File | Where-Object { $_.Extension -eq ".lua" -or $_.Name -eq "modules.txt" -or $_.Name -eq "plugins_builtin.txt" }) { Put "$scripts\$($f.Name)" "$scripts\$($f.Name)" }
foreach ($f in @("editor-with-game.ps1", "editor-launcher.ps1")) { Put "game\tools\$f" "game\tools\$f" }
# the plugin kit: the guide, the sample plugins, the template and the (all off) plugins list
Put "game\PLUGINS.md" "game\PLUGINS.md"
$plugins = "game\DomesdayBridge\plugins"
foreach ($f in Get-ChildItem -LiteralPath (Join-Path $Root $plugins) -Recurse -File) { $rel = $f.FullName.Substring($Root.Length + 1); Put $rel $rel }
$whats = [IO.File]::ReadAllText((Join-Path $Root "game\tools\whats-in.txt"), [Text.Encoding]::UTF8).Replace("{version}", "version $Version")
[IO.File]::WriteAllText((Join-Path $Out "game\tools\whats-in.txt"), $whats, $Utf8)
if ($IncludeExe) {
    if (-not (Test-Path -LiteralPath (Join-Path $Root "Domesday.exe"))) { Fail "-IncludeExe: there is no Domesday.exe here (run build.cmd)." }
    Put "Domesday.exe" "Domesday.exe"
    Write-Host "NOTE: -IncludeExe is for a developer's own testing. A release for players is made without it: the installer builds the editor on their computer." -ForegroundColor Yellow
}

# ---------------------------------------------------------------- UE4SS
$B = Join-Path $Out "UE4SS"
[void](New-Item -ItemType Directory -Path (Join-Path $B "ue4ss\Mods") -Force)
Copy-Item -LiteralPath (Join-Path $Win64 "dwmapi.dll") -Destination $B
foreach ($f in @("UE4SS.dll", "UE4SS-settings.ini", "LICENSE")) { Copy-Item -LiteralPath (Join-Path $U $f) -Destination (Join-Path $B "ue4ss") }
$leftOut = @(Get-ChildItem -LiteralPath $U -Force | Where-Object { $_.Name -notin @("UE4SS.dll", "UE4SS-settings.ini", "LICENSE", "Mods") } | ForEach-Object { "ue4ss\" + $_.Name })
$taken = @()
foreach ($d in Get-ChildItem -LiteralPath (Join-Path $U "Mods") -Force) {
    if ($d.PSIsContainer -and $StandardMods -contains $d.Name) {
        Copy-Item -LiteralPath $d.FullName -Destination (Join-Path $B "ue4ss\Mods") -Recurse
        $taken += $d.Name
    } elseif ($d.Name -ne "mods.txt") { $leftOut += "ue4ss\Mods\" + $d.Name }
}
# mods.txt: the standard mods with the states they have in the game; lines for other mods dropped
$dropped = @(); $kept = @()
foreach ($l in [IO.File]::ReadAllLines((Join-Path $U "Mods\mods.txt"))) {
    if ($l -match '^\s*([^;:\s][^:]*?)\s*:\s*(\d+)\s*$') {
        if ($taken -contains $Matches[1]) { $kept += $l } else { $dropped += $l.Trim(); continue }
    } else { $kept += $l }
}
[IO.File]::WriteAllText((Join-Path $B "ue4ss\Mods\mods.txt"), ([string]::Join("`r`n", $kept)), $Utf8)
$manifest = @("UE4SS $ver (build $build): RE-UE4SS, MIT licence (ue4ss\LICENSE). See THIRD_PARTY.md.",
              "Copied by make-release.ps1 on $(Get-Date -Format 'yyyy-MM-dd') from the Manor Lords install where Domesday was tested.",
              "install.ps1 copies everything in this folder except this file next to the game's program (ManorLords\Binaries\Win64).",
              "Left out of the copy: $(if ($leftOut.Count) { $leftOut -join ', ' } else { 'nothing' }).",
              "mods.txt lines left out: $(if ($dropped.Count) { $dropped -join ', ' } else { 'none' }).",
              "", "UE4SS settings that matter for Manor Lords and this mod (UE4SS-settings.ini is otherwise as UE4SS ships it):")
$manifest += $settingsReport
$manifest += @("", "SHA-256:")
foreach ($f in Get-ChildItem -LiteralPath $B -Recurse -File | Sort-Object FullName) { $manifest += ("  {0}  {1}" -f (Hex $f.FullName), $f.FullName.Substring($B.Length + 1)) }
[IO.File]::WriteAllLines((Join-Path $B "VERSION.txt"), $manifest, $Utf8)

# ---------------------------------------------------------------- read me first
$first = @(
    "Domesday $Version for Manor Lords",
    "",
    "1. Keep this folder somewhere of your own, for example Documents\Domesday (not inside the game's folder).",
    "2. Double-click Install.cmd. It finds the game, asks before it puts UE4SS (the mod loader) next to the game,",
    "   installs the mod and gets the editor ready. Nothing to type.",
    "3. Start Manor Lords. A window titled `"Domesday`" shows what the mod adds; the editor then runs in the",
    "   background at http://localhost:8765/ while you play.",
    "",
    "To take it out again: Uninstall.cmd. More in README.md and game\PLAYER_GUIDE.md.",
    "UE4SS is made by its own authors (MIT licence): see THIRD_PARTY.md."
)
[IO.File]::WriteAllLines((Join-Path $Out "READ ME FIRST.txt"), $first, $Utf8)

# ---------------------------------------------------------------- checks
$problems = @()
foreach ($f in Get-ChildItem -LiteralPath $Out -Recurse -File) {
    if ($f.Name -like "oo2core*" -or $f.Extension -in ".sav", ".pak", ".utoc", ".ucas") { $problems += "must not be shipped: $($f.FullName)" }
    if ($f.Extension -in ".lua", ".ps1", ".cmd", ".md", ".txt", ".js", ".html", ".css", ".cs", ".ini") {
        $t = [IO.File]::ReadAllText($f.FullName)
        if ($t -match '(?i)\\Users\\(?!<)[A-Za-z0-9_.-]+\\') { $problems += "personal path in $($f.FullName.Substring($Out.Length + 1))" }
    }
}
foreach ($p in @("lib", "data", "backups")) { if (Test-Path -LiteralPath (Join-Path $Out $p)) { $problems += "$p\ must not be in the release" } }

$all = @(Get-ChildItem -LiteralPath $Out -Recurse -File)
$total = ($all | Measure-Object -Property Length -Sum).Sum
Say ""
Say "Release:      $Out"
Say ("              {0} files, {1:0.0} MB" -f $all.Count, ($total / 1MB))
foreach ($top in Get-ChildItem -LiteralPath $Out) {
    $sz = if ($top.PSIsContainer) { (Get-ChildItem -LiteralPath $top.FullName -Recurse -File | Measure-Object -Property Length -Sum).Sum } else { $top.Length }
    Say ("              {0,-24} {1,9:N0} KB" -f ($top.Name + $(if ($top.PSIsContainer) { "\" } else { "" })), ($sz / 1KB))
}
Say ("UE4SS:        {0} standard mods bundled ({1}); left out: {2}" -f $taken.Count, ($taken -join ", "), $(if ($leftOut.Count) { $leftOut -join ", " } else { "nothing" }))
if ($dropped.Count) { Say "              mods.txt lines dropped: $($dropped -join ', ')" }
if ($problems.Count) { Write-Host "PROBLEMS:" -ForegroundColor Yellow; $problems | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow }; exit 2 }
Say "Checks:       no Oodle runtime, saves, game files or personal paths in the release."
exit 0
