<#
.SYNOPSIS
    Makes the two release files from one run and one version number. Nothing is uploaded, published or downloaded.
        Masterwork-<version>.zip               the mod, with the UE4SS build it was tested with. No editor.
        Masterwork-Save-Editor-<version>.zip   the save editor, as source. Small.
    Each zip holds one folder of the same name, and that folder is left beside the zip (dist\ by default), so what
    went into a zip can be looked at and tried without unpacking it.

.DESCRIPTION
    THE MOD: Masterwork-<version>\ is laid out as the repository is, so the same Install.cmd works in both:
        Install.cmd, Uninstall.cmd, LICENSE, "READ ME FIRST.txt" (the three steps, written here)
        docs\THIRD_PARTY.md (the third-party notice: UE4SS)
        game\installer\install.ps1, uninstall.ps1, ue4ss-bundle.ps1, copy-logs.cmd (this script's neighbours), and
        version.txt (written here: the version the installer names and records)
        game\DomesdayBridge\Scripts\*.lua, modules.txt and plugins_builtin.txt, game\DomesdayBridge\plugins\ and
        game\DomesdayBridge\native\ (what the installer installs). native\ is the native helper as SOURCE: this
        script stops when a .dll or .exe lies under it, because a built helper is never shipped (each PC builds
        its own)
        game\PLAYER_GUIDE.md, game\PLUGINS.md
        UE4SS\: dwmapi.dll and ue4ss\ with UE4SS.dll, UE4SS-settings.ini, LICENSE and UE4SS's standard mods, and a
        mods.txt that lists those mods with the on/off states they have in the game it is copied from. Left out:
        logs, crash dumps, object and header dumps, caches, and every other mod (DomesdayBridge is installed from
        the scripts; RetinueProbe and the like are personal). A UE4SS that is not the tested build (SHA-256 of
        UE4SS.dll and dwmapi.dll, pinned in ue4ss-bundle.ps1) is refused unless -AnyUE4SS.
        The pinned UE4SS and the code that makes the UE4SS\ folder are in ue4ss-bundle.ps1, which install.ps1 uses
        too (for a UE4SS it downloads), so a bundled UE4SS and a downloaded one end up as the same files.
        Not in it: anything of the editor (no editor\ folder, no .js, .html or .css, no .cs outside native\), and no
        program file but UE4SS's own two (no .exe anywhere, no .dll outside UE4SS\).
    THE SAVE EDITOR: Masterwork-Save-Editor-<version>\ holds the contents of editor\, so its start file is at the top:
        "Start Save Editor.cmd", build.cmd, run.ps1, README.md (the editor's own readme), LICENSE,
        "READ ME FIRST.txt" (the two steps and the notes on Oodle and .NET, written here)
        src\*.cs, web\*
        with-game\editor-with-game.ps1, editor-launcher.ps1, whats-in.txt (with the version filled in)
        No Domesday.exe: a release ships the editor as source, and "Start Save Editor.cmd" builds it on the player's
        computer (decided 2026-12-01). -IncludeExe adds editor\Domesday.exe, for a developer's private testing only.
    Never copied into either: editor\lib\ (the Oodle runtime, proprietary), editor\data\, editor\backups\, the
    player's records, the game's own files.
    A release folder of the same version is replaced (only a folder this script made: it holds "READ ME FIRST.txt"),
    and so are the two zips of that version. Nothing else in the output folder is touched.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File game\installer\make-release.ps1
.EXAMPLE
    powershell -ExecutionPolicy Bypass -File game\installer\make-release.ps1 -Version 1.0
#>
param(
    [string]$Out = "",          # the folder the two release folders and their zips are made in; default: <the top folder>\dist
    [string]$GameDir = "",      # where to take UE4SS from; default: the Manor Lords found through Steam
    [string]$Version = "",      # one number for both files; default: today's date (yyyy.MM.dd)
    [switch]$IncludeExe,        # developer-only: players' releases are built without it
    [switch]$AnyUE4SS
)
$ErrorActionPreference = "Stop"
# $Root is the repository's top folder (the one with Install.cmd); this file sits two folders below, in game\installer\
$Root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$InstallerRel = $PSScriptRoot.Substring($Root.Length + 1)      # game\installer
$Utf8 = New-Object System.Text.UTF8Encoding($false)
# the pinned UE4SS ($UE4SSPinned), its standard mods and settings, and New-UE4SSBundle: shared with install.ps1
. (Join-Path $PSScriptRoot "ue4ss-bundle.ps1")
function Say([string]$t) { Write-Host $t }
function Fail([string]$t) { Write-Host "STOPPED: $t" -ForegroundColor Yellow; exit 1 }

if (-not $Out) { $Out = Join-Path $Root "dist" }
$Out = [IO.Path]::GetFullPath($Out)
if (-not $Version) { $Version = Get-Date -Format "yyyy.MM.dd" }
if ($Version -notmatch '^[0-9A-Za-z][0-9A-Za-z._-]*$') { Fail "the version `"$Version`" cannot be part of a file name: use letters, digits, dots, dashes and underscores." }
$ModRelease = "Masterwork-$Version"                    # the folder's and the zip's name
$EditorRelease = "Masterwork-Save-Editor-$Version"
$ModOut = Join-Path $Out $ModRelease
$EditorOut = Join-Path $Out $EditorRelease
$FirstName = "READ ME FIRST.txt"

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
foreach ($need in (Get-UE4SSMissing $Win64)) { Fail "UE4SS is not complete in $Win64 ($need is missing)." }
$vi = (Get-Item -LiteralPath (Join-Path $U "UE4SS.dll")).VersionInfo
$build = [string]$vi.ProductVersion
$ver = "{0}.{1}.{2}" -f $vi.ProductMajorPart, $vi.ProductMinorPart, $vi.ProductBuildPart
$isTested = (@(Get-UE4SSNotPinned $Win64).Count -eq 0)
Say "Version:      $Version"
Say "UE4SS source: $Win64"
Say ("              UE4SS {0} (build {1}){2}" -f $ver, $build, $(if ($isTested) { ", the tested build (hashes match)" } else { ", NOT the tested build" }))
if (-not $isTested -and -not $AnyUE4SS) { Fail "this is not the UE4SS build Masterwork was tested with ($($UE4SSPinned.Version), build $($UE4SSPinned.Build)). Pass -AnyUE4SS to bundle it anyway." }

# ---------------------------------------------------------------- no built helper in the source
# The native helper goes into the mod's release as SOURCE. A built helper (.dll, .exe) must never be shipped: it is
# built on the player's own PC, because Windows judges every new program file afresh. One lying in the source stops
# the release here, before any folder is made.
$native = "game\DomesdayBridge\native"
if (Test-Path -LiteralPath (Join-Path $Root $native)) {
    $built = @(Get-ChildItem -LiteralPath (Join-Path $Root $native) -Recurse -File -Force | Where-Object { $_.Extension -in ".dll", ".exe" })
    if ($built.Count -gt 0) {
        Fail ("a built program lies in the native helper's source, and a built helper must never be shipped:`n" + (($built | ForEach-Object { "    " + $_.FullName }) -join "`n") +
              "`n  Move it out of $native (it is built on each player's own PC), then run this again. No release was made.")
    }
}

# ---------------------------------------------------------------- two clean folders
if (-not (Test-Path -LiteralPath $Out)) { [void](New-Item -ItemType Directory -Path $Out -Force) }
foreach ($dir in @($ModOut, $EditorOut)) {
    if (Test-Path -LiteralPath $dir) {
        if (-not (Test-Path -LiteralPath (Join-Path $dir $FirstName)) -and @(Get-ChildItem -LiteralPath $dir -Force).Count -gt 0) {
            Fail "$dir exists and was not made by this script (no `"$FirstName`"); not touching it."
        }
        Remove-Item -LiteralPath $dir -Recurse -Force
    }
    [void](New-Item -ItemType Directory -Path $dir -Force)
    # the mark that this script made the folder, from the first moment: a run that stops half-way leaves a folder
    # the next run may replace. The real text is written further down.
    [IO.File]::WriteAllText((Join-Path $dir $FirstName), "This folder is being made by make-release.ps1 and is not complete.`r`n", $Utf8)
}
# copies <the top folder>\$from to $to inside the release folder $dir
function Put([string]$dir, [string]$from, [string]$to) {
    $src = Join-Path $Root $from
    if (-not (Test-Path -LiteralPath $src)) { Fail "$src is missing." }
    $dst = Join-Path $dir $to
    $parent = Split-Path -Parent $dst
    if (-not (Test-Path -LiteralPath $parent)) { [void](New-Item -ItemType Directory -Path $parent -Force) }
    Copy-Item -LiteralPath $src -Destination $dst -Force
}

# ---------------------------------------------------------------- the mod's files
# Everything keeps the place it has in the repository, so Install.cmd finds game\installer\install.ps1 here too.
foreach ($f in @("Install.cmd", "Uninstall.cmd", "LICENSE", "docs\THIRD_PARTY.md", "game\PLAYER_GUIDE.md", "game\PLUGINS.md")) { Put $ModOut $f $f }
foreach ($f in @("install.ps1", "uninstall.ps1", "ue4ss-bundle.ps1", "copy-logs.cmd")) { Put $ModOut "$InstallerRel\$f" "$InstallerRel\$f" }
# the version the installer names in "This is what I found" and records in the installed mod's folder
[IO.File]::WriteAllText((Join-Path $ModOut "$InstallerRel\version.txt"), "$Version`r`n", $Utf8)
$scripts = "game\DomesdayBridge\Scripts"
foreach ($f in Get-ChildItem -LiteralPath (Join-Path $Root $scripts) -File | Where-Object { $_.Extension -eq ".lua" -or $_.Name -eq "modules.txt" -or $_.Name -eq "plugins_builtin.txt" }) { Put $ModOut "$scripts\$($f.Name)" "$scripts\$($f.Name)" }
# the plugins: the mod's features, the sample plugins, the template and the (all off) plugins list
$plugins = "game\DomesdayBridge\plugins"
foreach ($f in Get-ChildItem -LiteralPath (Join-Path $Root $plugins) -Recurse -File) { $rel = $f.FullName.Substring($Root.Length + 1); Put $ModOut $rel $rel }
# the native helper, as source
# (checked above, before any folder was made: no .dll or .exe lies under it)
if (Test-Path -LiteralPath (Join-Path $Root $native)) {
    foreach ($f in Get-ChildItem -LiteralPath (Join-Path $Root $native) -Recurse -File) { $rel = $f.FullName.Substring($Root.Length + 1); Put $ModOut $rel $rel }
}

# ---------------------------------------------------------------- UE4SS (the mod's release only)
# (the same code makes install.ps1's copy of a UE4SS it downloaded: ue4ss-bundle.ps1)
$B = Join-Path $ModOut "UE4SS"
$made = New-UE4SSBundle $Win64 $B "Copied by make-release.ps1 on $(Get-Date -Format 'yyyy-MM-dd') from the Manor Lords install where Masterwork was tested."
foreach ($w in $made.SettingsDiffer) { Write-Host "WARNING: $w" -ForegroundColor Yellow }
$taken = $made.Taken; $leftOut = $made.LeftOut; $dropped = $made.Dropped

# ---------------------------------------------------------------- the mod's "read me first"
$first = @(
    "Masterwork $Version for Manor Lords",
    "",
    "Three steps. Nothing to type.",
    "",
    "1. Keep this folder somewhere of your own, for example Documents\Masterwork (not inside the game's folder).",
    "   You are done when: you see Install.cmd in it.",
    "2. Double-click Install.cmd. It finds your game, says what it found, and asks before it puts UE4SS (the free",
    "   mod loader the mod runs in; a copy is in this folder) next to the game: press Enter for yes.",
    "   You are done when: the window says `"Masterwork is installed.`"",
    "3. Start Manor Lords.",
    "   You are done when: the game's menu has a new Mods button. Every part is on already; that page switches each",
    "   one off or on, and Settings, tab Mods, tunes them.",
    "",
    "To update: get the new Masterwork and double-click its Install.cmd. Your records and settings are kept.",
    "To remove: double-click Uninstall.cmd. Your records are kept.",
    "If something goes wrong: double-click copy-logs.cmd in game\installer. It puts the logs on the clipboard, ready",
    "to paste into a bug report.",
    "",
    "Keep in mind: a mod manager that reinstalls UE4SS, or starts the game `"without mods`", deletes the whole ue4ss",
    "folder next to the game, and this mod with it. Your settings and records are not lost: while you play, the mod",
    "keeps a spare copy of them outside the game (in %LOCALAPPDATA%\ManorLords\Saved\Domesday). After such a wipe,",
    "double-click Install.cmd again: it puts the mod back and brings them back from there.",
    "",
    "The Xbox PC Game Pass copy of the game is not supported yet: the installer says so and changes nothing.",
    "What each part does in play: game\PLAYER_GUIDE.md. The save editor is a separate download; the mod does not need it.",
    "Licence: LICENSE (MIT). UE4SS is made by its own authors (MIT licence): see docs\THIRD_PARTY.md."
)
[IO.File]::WriteAllLines((Join-Path $ModOut $FirstName), $first, $Utf8)

# ---------------------------------------------------------------- the save editor's files
# The contents of editor\ go to the top of the editor's folder, so "Start Save Editor.cmd" is the first thing seen.
# Its own readme keeps its name: README.md.
foreach ($f in @("build.cmd", "Start Save Editor.cmd", "run.ps1", "README.md")) { Put $EditorOut "editor\$f" $f }
Put $EditorOut "LICENSE" "LICENSE"
foreach ($f in Get-ChildItem -LiteralPath (Join-Path $Root "editor\src") -Filter *.cs -File) { Put $EditorOut "editor\src\$($f.Name)" "src\$($f.Name)" }
$web = Join-Path $Root "editor\web"
foreach ($f in Get-ChildItem -LiteralPath $web -Recurse -File) { Put $EditorOut ("editor\web\" + $f.FullName.Substring($web.Length + 1)) ("web\" + $f.FullName.Substring($web.Length + 1)) }
foreach ($f in @("editor-with-game.ps1", "editor-launcher.ps1")) { Put $EditorOut "editor\with-game\$f" "with-game\$f" }
$whats = [IO.File]::ReadAllText((Join-Path $Root "editor\with-game\whats-in.txt"), [Text.Encoding]::UTF8).Replace("{version}", "version $Version")
[IO.File]::WriteAllText((Join-Path $EditorOut "with-game\whats-in.txt"), $whats, $Utf8)
if ($IncludeExe) {
    if (-not (Test-Path -LiteralPath (Join-Path $Root "editor\Domesday.exe"))) { Fail "-IncludeExe: there is no editor\Domesday.exe here (run editor\build.cmd)." }
    Put $EditorOut "editor\Domesday.exe" "Domesday.exe"
    Write-Host "NOTE: -IncludeExe is for a developer's own testing. A release for players is made without it: the editor is built on their computer." -ForegroundColor Yellow
}
$firstEditor = @(
    "Masterwork Save Editor $Version for Manor Lords",
    "",
    "A program of its own that opens your saves in the browser. It does not need the Masterwork mod, and the mod",
    "does not need it.",
    "",
    "1. Keep this folder somewhere of your own, for example Documents\Masterwork Save Editor: the editor runs from it.",
    "   You are done when: you see `"Start Save Editor.cmd`" in it.",
    "2. Double-click `"Start Save Editor.cmd`". The first time, it builds the program on your PC with the C# compiler",
    "   that is part of Windows; that takes a few seconds.",
    "   You are done when: your browser opens a page that lists your saves (http://localhost:8765/).",
    "",
    "More in README.md.",
    "",
    "Licence: LICENSE (MIT).",
    "Not included, and not needed: Oodle (the compression library the game's saves use; proprietary). The editor",
    "reads saves with its own decoder. If it finds an Oodle library in a game in your own Steam library it uses",
    "that to write smaller saves; without one, the saves it writes are larger until the game next saves the slot.",
    "The .NET Framework 4 (Microsoft) is part of Windows: the editor is built with its C# compiler and uses its",
    "libraries. Nothing of Manor Lords is included."
)
[IO.File]::WriteAllLines((Join-Path $EditorOut $FirstName), $firstEditor, $Utf8)

# ---------------------------------------------------------------- checks
$problems = @()
function Rel([string]$dir, $f) { return (Split-Path -Leaf $dir) + "\" + $f.FullName.Substring($dir.Length + 1) }
foreach ($dir in @($ModOut, $EditorOut)) {
    foreach ($f in Get-ChildItem -LiteralPath $dir -Recurse -File) {
        if ($f.Name -like "oo2core*" -or $f.Extension -in ".sav", ".pak", ".utoc", ".ucas") { $problems += "must not be shipped: $(Rel $dir $f)" }
        if ($f.Extension -in ".lua", ".ps1", ".cmd", ".md", ".txt", ".js", ".html", ".css", ".cs", ".ini") {
            $t = [IO.File]::ReadAllText($f.FullName)
            if ($t -match '(?i)\\Users\\(?!<)[A-Za-z0-9_.-]+\\') { $problems += "personal path in $(Rel $dir $f)" }
            if ($t.IndexOf([char]0) -ge 0) { $problems += "NUL bytes in $(Rel $dir $f) (a file cut short by a crash?)" }
        }
    }
    foreach ($p in @("lib", "data", "backups", "editor\lib", "editor\data", "editor\backups")) { if (Test-Path -LiteralPath (Join-Path $dir $p)) { $problems += "$(Split-Path -Leaf $dir)\$p\ must not be in the release" } }
}
# the mod's release: complete by itself, and nothing of the editor in it
foreach ($need in @("Install.cmd", "Uninstall.cmd", "LICENSE", $FirstName, "docs\THIRD_PARTY.md", "$InstallerRel\install.ps1", "$InstallerRel\uninstall.ps1",
                    "$InstallerRel\ue4ss-bundle.ps1", "$InstallerRel\copy-logs.cmd", "$InstallerRel\version.txt", "$scripts\main.lua", "$scripts\plugins_builtin.txt",
                    "$plugins\plugins.txt", "UE4SS\dwmapi.dll", "UE4SS\ue4ss\UE4SS.dll", "UE4SS\ue4ss\LICENSE", "UE4SS\VERSION.txt")) {
    if (-not (Test-Path -LiteralPath (Join-Path $ModOut $need))) { $problems += "$ModRelease lacks $need" }
}
foreach ($p in @("editor", "src", "web", "with-game")) { if (Test-Path -LiteralPath (Join-Path $ModOut $p)) { $problems += "$ModRelease\$p\ is the editor's and must not be in the mod's release" } }
$nativeOut = (Join-Path $ModOut $native) + "\"
$ue4ssOut = (Join-Path $ModOut "UE4SS") + "\"
foreach ($f in Get-ChildItem -LiteralPath $ModOut -Recurse -File) {
    if ($f.Extension -in ".js", ".html", ".css" -or ($f.Extension -eq ".cs" -and -not $f.FullName.StartsWith($nativeOut))) { $problems += "the editor's kind of file in the mod's release: $(Rel $ModOut $f)" }
    if ($f.Extension -eq ".exe" -or ($f.Extension -eq ".dll" -and -not $f.FullName.StartsWith($ue4ssOut))) { $problems += "a program file that must not be shipped: $(Rel $ModOut $f)" }
}
# the editor's release: its start file, source and pages, and nothing of the mod or of UE4SS in it
foreach ($need in @("Start Save Editor.cmd", "build.cmd", "run.ps1", "README.md", "LICENSE", $FirstName, "src\Program.cs", "web\index.html",
                    "with-game\editor-launcher.ps1", "with-game\editor-with-game.ps1", "with-game\whats-in.txt")) {
    if (-not (Test-Path -LiteralPath (Join-Path $EditorOut $need))) { $problems += "$EditorRelease lacks $need" }
}
foreach ($p in @("UE4SS", "game", "docs", "Install.cmd", "Uninstall.cmd")) { if (Test-Path -LiteralPath (Join-Path $EditorOut $p)) { $problems += "$EditorRelease\$p is the mod's and must not be in the editor's release" } }
foreach ($f in Get-ChildItem -LiteralPath $EditorOut -Recurse -File | Where-Object { $_.Extension -in ".dll", ".lua" -or ($_.Extension -eq ".exe" -and -not $IncludeExe) }) { $problems += "must not be in the editor's release: $(Rel $EditorOut $f)" }
if ((Get-ChildItem -LiteralPath $EditorOut -Recurse -File | Where-Object { $_.Extension -eq ".exe" }) -and -not $IncludeExe) { $problems += "$EditorRelease holds a program file; a release ships the editor as source" }

# ---------------------------------------------------------------- the two zips
# One folder inside each zip, named as the zip is. Written entry by entry with "/" in the names, so that every
# unpacker reads the folders the same way. Nothing is uploaded: the zips lie beside their folders.
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem
function New-ReleaseZip([string]$dir) {
    $zip = "$dir.zip"
    if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
    $base = Split-Path -Parent $dir
    $files = @(Get-ChildItem -LiteralPath $dir -Recurse -File -Force | Sort-Object FullName)
    $stream = [IO.File]::Open($zip, [IO.FileMode]::CreateNew)
    try {
        $archive = New-Object IO.Compression.ZipArchive($stream, [IO.Compression.ZipArchiveMode]::Create)
        try {
            foreach ($f in $files) {
                $name = $f.FullName.Substring($base.Length + 1).Replace('\', '/')
                [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($archive, $f.FullName, $name, [IO.Compression.CompressionLevel]::Optimal)
            }
        } finally { $archive.Dispose() }
    } finally { $stream.Dispose() }
    # read it back: every file is in it, under the one folder
    $read = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        $names = @($read.Entries | ForEach-Object { $_.FullName })
        $prefix = (Split-Path -Leaf $dir) + "/"
        if ($names.Count -ne $files.Count) { $script:problems += "$(Split-Path -Leaf $zip) holds $($names.Count) files; its folder holds $($files.Count)" }
        if (@($names | Where-Object { -not $_.StartsWith($prefix) }).Count -gt 0) { $script:problems += "$(Split-Path -Leaf $zip): not everything is inside the folder $prefix" }
    } finally { $read.Dispose() }
    return $zip
}
# (New-ReleaseZip adds to $problems, which is this script's own variable, when a zip does not read back right)
$zips = @{}
if ($problems.Count -eq 0) { foreach ($dir in @($ModOut, $EditorOut)) { $zips[$dir] = New-ReleaseZip $dir } }
# a zip is only left lying there when everything is right
if ($problems.Count -gt 0) { foreach ($z in @($zips.Values)) { if (Test-Path -LiteralPath $z) { Remove-Item -LiteralPath $z -Force } }; $zips = @{} }

# ---------------------------------------------------------------- what was made
foreach ($dir in @($ModOut, $EditorOut)) {
    $all = @(Get-ChildItem -LiteralPath $dir -Recurse -File)
    $total = ($all | Measure-Object -Property Length -Sum).Sum
    Say ""
    Say ("{0,-14}{1}" -f $(if ($dir -eq $ModOut) { "The mod:" } else { "The editor:" }), $dir)
    Say ("              {0} files, {1:0.00} MB" -f $all.Count, ($total / 1MB))
    foreach ($top in Get-ChildItem -LiteralPath $dir) {
        $sz = if ($top.PSIsContainer) { (Get-ChildItem -LiteralPath $top.FullName -Recurse -File | Measure-Object -Property Length -Sum).Sum } else { $top.Length }
        Say ("              {0,-24} {1,9:N0} KB" -f ($top.Name + $(if ($top.PSIsContainer) { "\" } else { "" })), ($sz / 1KB))
    }
    if ($zips.ContainsKey($dir)) { Say ("              zip: {0} ({1:0.00} MB)" -f $zips[$dir], ((Get-Item -LiteralPath $zips[$dir]).Length / 1MB)) }
}
Say ""
Say ("UE4SS:        {0} standard mods bundled ({1}); left out: {2}" -f $taken.Count, ($taken -join ", "), $(if ($leftOut.Count) { $leftOut -join ", " } else { "nothing" }))
if ($dropped.Count) { Say "              mods.txt lines dropped: $($dropped -join ', ')" }
if ($problems.Count) { Write-Host "PROBLEMS (so no zip was left):" -ForegroundColor Yellow; $problems | ForEach-Object { Write-Host "  $_" -ForegroundColor Yellow }; exit 2 }
Say "Checks:       no Oodle runtime, saves, game files, personal paths or NUL bytes in either release; the mod's holds"
Say "              nothing of the editor and no built helper, the editor's nothing of the mod; each zip holds every file"
Say "              of its folder."
Say "Nothing was uploaded or published."
exit 0
