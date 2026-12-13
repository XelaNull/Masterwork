<#
.SYNOPSIS
    Installs Domesday for Manor Lords: the DomesdayBridge mod, UE4SS (the mod loader the mod runs in) when the game
    has none, and the Domesday editor, which then starts with the game. Double-click Install.cmd to run it.

.DESCRIPTION
    Nothing has to be typed. The installer:
      1. finds Manor Lords: the running game, then Steam, Epic and GOG (or -GameDir, if it is somewhere else);
      2. UE4SS: when the game has none, it explains what it would put next to the game's program, asks, and then
         copies the tested copy that comes in this folder (UE4SS\). When the game already has UE4SS, it is left as
         it is: the same build is simply used, another build is kept and named;
      3. copies the mod's scripts into ue4ss\Mods\DomesdayBridge\Scripts. The player's data\ folder there (records,
         settings, per-save copies) is never touched;
      4. switches the mod on in ue4ss\Mods\mods.txt (above UE4SS's built-in Keybinds entry);
      5. the editor: builds Domesday.exe from the source in src\ with the C# compiler that comes with Windows when
         there is none yet (or with -Build), checks that Windows lets it run (Smart App Control may not), and writes
         ue4ss\Mods\DomesdayBridge\editor_location.txt so that the game starts it (-NoEditor: no editor).
    Run it again at any time to update. -WhatIf shows every change it would make and changes nothing.
    -Uninstall (uninstall.ps1, Uninstall.cmd) takes the mod out and keeps the player's data\ folder; it offers to take
    UE4SS out too, but only when this installer put it there.

.PARAMETER GameDir    The Manor Lords folder (the one holding ManorLords\Binaries\Win64). Only needed when it is not found.
.PARAMETER NoEditor   Install the mod only; the game will not start the editor.
.PARAMETER Build      Build Domesday.exe from src\ even when there is one.
.PARAMETER Yes        Answer yes to every question (unattended).
.PARAMETER Uninstall  Take the mod out (and UE4SS, if this installer put it there and the answer is yes).
.PARAMETER KeepUE4SS  With -Uninstall: leave UE4SS in the game without asking.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File install.ps1 -WhatIf
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$GameDir = "",
    [switch]$NoEditor,
    [switch]$Build,
    [switch]$Yes,
    [switch]$Uninstall,
    [switch]$KeepUE4SS
)
$ErrorActionPreference = "Stop"
$AppId = "1363080"              # Manor Lords on Steam
$ModName = "DomesdayBridge"
$GameExe = "ManorLords-Win64-Shipping.exe"
$TestedBuild = "30afe5ff"       # the UE4SS build Domesday was tested with (UE4SS 4.0.0)
$RecordName = "domesday-installed-ue4ss.txt"
$Port = 8765
$Root = $PSScriptRoot
$Utf8 = New-Object System.Text.UTF8Encoding($false)
$DryRun = [bool]$WhatIfPreference

function Say([string]$text) { Write-Host $text }
function Dim([string]$text) { Write-Host $text -ForegroundColor DarkGray }
function Good([string]$text) { Write-Host $text -ForegroundColor Green }
function Warn([string]$text) { Write-Host $text -ForegroundColor Yellow }
function Stop-Install([string]$text) { Write-Host ""; Write-Host "STOPPED: $text" -ForegroundColor Yellow; Write-Host "Nothing more was changed."; exit 1 }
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
    try { $answer = Read-Host "$question $hint" } catch { Warn "(No answer can be given here. Run it again with -Yes to agree in advance.)"; return $false }
    if ($answer -eq $null) { return $false }
    $a = $answer.Trim().ToLowerInvariant()
    if ($a -eq "") { return $default }
    return $a.StartsWith("y")
}

Say ""
Say "Domesday for Manor Lords: $(if ($Uninstall) { 'uninstall' } else { 'install' })"
if ($DryRun) { Warn "Dry run (-WhatIf): this shows what would be done and changes nothing." }
Say ""

# ---------------------------------------------------------------- where this folder is
if ($Root -match '\\Temp\d*\\' -and $Root -match '\.zip') {
    Stop-Install "this is running from inside the zip file. Right-click the zip, choose `"Extract All...`", open the folder that comes out, and double-click Install.cmd there."
}
$SaveRoot = Join-Path $env:LOCALAPPDATA "ManorLords"
if (Test-Inside $Root $SaveRoot) {
    Stop-Install "this folder is inside $SaveRoot, which Steam Cloud copies around. Move the Domesday folder somewhere else (for example Documents\Domesday) and run Install.cmd there."
}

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

if ($GameDir) {
    if (-not (Test-GameDir $GameDir)) { Stop-Install "$GameDir does not look like Manor Lords: there is no ManorLords\Binaries\Win64\$GameExe in it." }
    $GameDir = (Resolve-Path -LiteralPath $GameDir).Path
    Say "Manor Lords:  $GameDir"
} else {
    $found = Find-Game
    if (-not $found) {
        Stop-Install ("Manor Lords was not found (looked in Steam, Epic Games and GOG).`n" +
            "  Start Manor Lords, then run Install.cmd again while the game is running: it finds the game that way.")
    }
    $GameDir = $found.Dir
    Say "Manor Lords:  $GameDir (found through $($found.From))"
}
$Win64 = Join-Path $GameDir "ManorLords\Binaries\Win64"
if (Test-Inside $Root $GameDir) {
    Stop-Install "this Domesday folder is inside the game's folder, which Steam replaces or removes with the game. Move it somewhere else (for example Documents\Domesday) and run Install.cmd there."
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
$Bundle = $null
$BundleDir = Join-Path $Root "UE4SS"
if ((Test-Path -LiteralPath (Join-Path $BundleDir "dwmapi.dll")) -and (Test-Path -LiteralPath (Join-Path $BundleDir "ue4ss\UE4SS.dll"))) {
    $Bundle = Get-UE4SSInfo (Join-Path $BundleDir "ue4ss\UE4SS.dll")
    $Bundle.Dir = $BundleDir
    $Bundle.Files = @(Get-ChildItem -LiteralPath $BundleDir -Recurse -File | Where-Object { $_.Name -ne "VERSION.txt" -or $_.DirectoryName -ne $BundleDir } |
        ForEach-Object { $_.FullName.Substring($BundleDir.Length + 1) })
    $Bundle.Bytes = (Get-ChildItem -LiteralPath $BundleDir -Recurse -File | Measure-Object -Property Length -Sum).Sum
}
$Record = Join-Path $Win64 "ue4ss\$RecordName"
$ue = $null
if (Test-Path -LiteralPath (Join-Path $Win64 "ue4ss\UE4SS.dll")) { $ue = @{ Dll = (Join-Path $Win64 "ue4ss\UE4SS.dll"); Mods = (Join-Path $Win64 "ue4ss\Mods") } }
elseif (Test-Path -LiteralPath (Join-Path $Win64 "UE4SS.dll")) { $ue = @{ Dll = (Join-Path $Win64 "UE4SS.dll"); Mods = (Join-Path $Win64 "Mods") } }
$script:modsTxtSeed = $null
$ue4ssInstalledNow = $false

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
    $lines = @("# Domesday's installer put UE4SS here on $(Get-Date -Format 'yyyy-MM-dd HH:mm') ($($Bundle.Text)).",
               "# Uninstall.cmd offers to take out exactly these files again. Please leave this file where it is.",
               "build=$($Bundle.Build)")
    foreach ($rel in $made) { $lines += "file=$rel|$(Get-Sha (Join-Path $Bundle.Dir $rel))" }
    if ($PSCmdlet.ShouldProcess($Record, "Write the list of UE4SS files this installer put in")) { [IO.File]::WriteAllLines($Record, $lines, $Utf8) }
    if ($DryRun) { Say ("UE4SS:        a real run puts {0} next to the game ({1} files)" -f $Bundle.Text, $made.Count) }
    else { Good ("UE4SS:        {0} put next to the game ({1} files)" -f $Bundle.Text, $made.Count) }
    if ($kept.Count -gt 0) { Dim ("              kept as they were (already there): {0}" -f ($kept -join ", ")) }
}

if ($Uninstall) {
    # nothing to decide here; see the uninstall section
} elseif ($ue) {
    $have = Get-UE4SSInfo $ue.Dll
    $sameAsTested = ($have.Build -eq $TestedBuild) -or ($Bundle -and $have.Sha -eq $Bundle.Sha)
    if ($sameAsTested) { Say "UE4SS:        already in the game: $($have.Text), the build Domesday was tested with. Left as it is." }
    else {
        $tested = if ($Bundle) { $Bundle.Text } else { "UE4SS 4.0.0 (build $TestedBuild)" }
        Warn "UE4SS:        already in the game: $($have.Text). Domesday was tested with $tested."
        Say  "              Your copy is kept as it is. If a feature misbehaves, this difference is the first thing to check."
    }
    $proxy = @('dwmapi.dll', 'xinput1_3.dll', 'dxgi.dll', 'd3d11.dll', 'version.dll') | Where-Object { Test-Path -LiteralPath (Join-Path $Win64 $_) }
    if (-not $proxy) { Warn "WARNING: UE4SS's loader (dwmapi.dll) is not next to the game; UE4SS will not start with the game." }
    if (-not (Test-Path -LiteralPath $ue.Mods)) { if ($PSCmdlet.ShouldProcess($ue.Mods, "Create UE4SS's Mods folder")) { [void](New-Item -ItemType Directory -Path $ue.Mods) } }
} else {
    $proxyPath = Join-Path $Win64 "dwmapi.dll"
    if (-not $Bundle) {
        Stop-Install ("UE4SS is not in the game, and this folder has no copy of it.`n" +
            "  The mod runs inside UE4SS, a free, open-source mod loader. The Domesday release folder brings a tested copy`n" +
            "  (in its UE4SS folder): run Install.cmd from the release folder. Or get UE4SS from its official page,`n" +
            "  https://github.com/UE4SS-RE/RE-UE4SS/releases, unpack it into $Win64 and run this again.")
    }
    if ((Test-Path -LiteralPath $proxyPath) -and (Get-Sha $proxyPath) -ne (Get-Sha (Join-Path $Bundle.Dir "dwmapi.dll"))) {
        Stop-Install ("there is already a dwmapi.dll next to the game that is not UE4SS's loader from this folder:`n" +
            "    $proxyPath`n" +
            "  It belongs to another program or mod, and this installer does not replace other programs' files.`n" +
            "  If it is left over from a UE4SS you removed, delete it yourself and run Install.cmd again.")
    }
    Say  "UE4SS:        not in the game yet."
    Say  "              The mod runs inside UE4SS, a free, open-source mod loader for Unreal Engine games (MIT licence,"
    Say  "              see THIRD_PARTY.md). This folder brings the copy Domesday was tested with: $($Bundle.Text)."
    Say  "              It puts two things next to the game's program, in"
    Say  "                  $Win64"
    Say  "                - dwmapi.dll   UE4SS's loader: Windows loads it with the game, and it starts UE4SS"
    Say ("                - ue4ss\       UE4SS itself, its settings and its standard mods ({0} files, {1:0.0} MB)" -f ($Bundle.Files.Count - 1), ($Bundle.Bytes / 1MB))
    Say  "              No file of the game is changed or replaced. Uninstall.cmd takes them out again."
    if ($gameRunning) { Say "              The game is running: UE4SS starts with the game, so restart it afterwards." }
    if (-not (Ask "              Put UE4SS in now?" $true)) { Stop-Install "UE4SS was not put in, so the mod cannot run. Run Install.cmd again whenever you like." }
    Install-UE4SS
    $ue4ssInstalledNow = $true
    $ue = @{ Dll = (Join-Path $Win64 "ue4ss\UE4SS.dll"); Mods = (Join-Path $Win64 "ue4ss\Mods") }
    $script:modsTxtSeed = Join-Path $Bundle.Dir "ue4ss\Mods\mods.txt"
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
    $backup = "$ModsTxt.before-domesday"
    if ((Test-Path -LiteralPath $ModsTxt) -and -not (Test-Path -LiteralPath $backup)) {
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
    Say ("UE4SS:        Domesday's installer put UE4SS (the mod loader) next to the game{0}." -f $(if ($when) { " on $when" } else { "" }))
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
            Say "              Left in place (not put there by Domesday's installer, or your own records):"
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
        foreach ($p in @((Join-Path $Dst "Scripts"), (Join-Path $Dst "io"), $LocationFile)) {
            if (Test-Path -LiteralPath $p) {
                if ($PSCmdlet.ShouldProcess($p, "Remove")) { Remove-Item -LiteralPath $p -Recurse -Force; Say "removed:      $p" }
            }
        }
        # the plugins this installer brought (the mod's own features, the samples, the template: the folders in this
        # folder's plugins\) go too; plugins.txt and any plugin of the player's own are kept
        $shipped = First-Existing @((Join-Path $Root "mod\$ModName\plugins"), (Join-Path $Root "game\$ModName\plugins"))
        $pd = Join-Path $Dst "plugins"
        if ($shipped -and (Test-Path -LiteralPath $pd)) {
            $n = 0
            foreach ($d in Get-ChildItem -LiteralPath $shipped -Directory) {
                $p = Join-Path $pd $d.Name
                if (Test-Path -LiteralPath $p) { if ($PSCmdlet.ShouldProcess($p, "Remove")) { Remove-Item -LiteralPath $p -Recurse -Force }; $n++ }
            }
            if ($n -gt 0) { Say "removed:      $n plugin folders this installer brought (the mod's features and the samples)" }
            if (-not (Get-ChildItem -LiteralPath $pd -Force | Where-Object { $_.Name -ne "plugins.txt" })) {
                if ($PSCmdlet.ShouldProcess($pd, "Remove (only plugins.txt was left)")) { Remove-Item -LiteralPath $pd -Recurse -Force }
            }
        }
        if (Test-Path -LiteralPath $Dst) {
            $left = @(Get-ChildItem -LiteralPath $Dst -Force | Where-Object { $_.Name -ne "Scripts" -and $_.Name -ne "io" -and $_.Name -ne "editor_location.txt" })
            if ($left.Count -gt 0) {
                Say "kept:         $Dst"
                Say "              (your records and settings: $((($left | ForEach-Object { $_.Name }) -join ', '))). Delete that folder yourself if you no longer want them."
            } elseif ($PSCmdlet.ShouldProcess($Dst, "Remove the empty mod folder")) { Remove-Item -LiteralPath $Dst -Force -Recurse }
        }
    }
    if (Test-Path -LiteralPath $Record) { Remove-UE4SS }
    elseif ($ue) { Say "UE4SS:        kept (it was in the game before Domesday's installer ran)." }
    Say ""
    if ($DryRun) { Warn "That was a dry run (-WhatIf): nothing was changed." }
    else {
        if ($gameRunning) { Say "The game is running: the mod stays loaded until the game is closed." }
        Good "Done. Domesday's editor folder ($Root) is yours to keep or delete."
    }
    exit 0
}

# ---------------------------------------------------------------- the mod's files
$ScriptsSrc = First-Existing @((Join-Path $Root "mod\$ModName\Scripts"), (Join-Path $Root "game\$ModName\Scripts"))
if (-not $ScriptsSrc) { Stop-Install "the mod's scripts were not found next to this installer (game\$ModName\Scripts)." }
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
# the plugins folder (PLUGINS.md): the mod's own features (built-in plugins), the samples and the template are copied;
# plugins.txt, the player's list of which other plugins run, is made once (samples off) and never overwritten; plugin
# folders of the player's own are not touched
$PluginsSrc = Join-Path (Split-Path -Parent $ScriptsSrc) "plugins"
if (Test-Path -LiteralPath $PluginsSrc) {
    $pd = Join-Path $Dst "plugins"
    $builtin = @{}
    if (Test-Path -LiteralPath $builtinList) { foreach ($n in (Get-Content -LiteralPath $builtinList)) { if ($n.Trim()) { $builtin[$n.Trim()] = $true } } }
    $nb, $ns = 0, 0
    foreach ($d in Get-ChildItem -LiteralPath $PluginsSrc -Directory) {
        $to = Join-Path $pd $d.Name
        $what = if ($builtin.ContainsKey($d.Name)) { "Copy the feature $($d.Name) (a built-in plugin)" } else { "Copy the sample plugin $($d.Name)" }
        if ($PSCmdlet.ShouldProcess($to, $what)) {
            [void](New-Item -ItemType Directory -Path $to -Force)
            Copy-Item -Path (Join-Path $d.FullName "*") -Destination $to -Recurse -Force
        }
        if ($builtin.ContainsKey($d.Name)) { $nb++ } else { $ns++ }
    }
    $list = Join-Path $pd "plugins.txt"
    if (-not (Test-Path -LiteralPath $list) -and (Test-Path -LiteralPath (Join-Path $PluginsSrc "plugins.txt"))) {
        if ($PSCmdlet.ShouldProcess($list, "Make the plugins list (samples off)")) { Copy-Item -LiteralPath (Join-Path $PluginsSrc "plugins.txt") -Destination $list }
    }
    Say ("Plugins:      {0} features and {1} samples in {2} (your plugins.txt is kept)" -f $nb, $ns, $pd)
}
$data = Join-Path $Dst "data"
if (Test-Path -LiteralPath $data) { Dim ("Your data:    {0} (not touched; {1} files)" -f $data, @(Get-ChildItem -LiteralPath $data -Recurse -File -ErrorAction SilentlyContinue).Count) }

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
    Say "Editor:       $(if ($DryRun) { 'a real run builds' } else { 'building' }) Domesday.exe from the source in src\ ($why)..."
    $csc = First-Existing @((Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\csc.exe"), (Join-Path $env:WINDIR "Microsoft.NET\Framework\v4.0.30319\csc.exe"))
    if (-not $csc) { Warn "              The C# compiler that comes with Windows (.NET Framework 4) was not found, so the editor cannot be built here."; return $false }
    $src = Join-Path $Root "src"
    if (-not (Test-Path -LiteralPath (Join-Path $src "Program.cs"))) { Warn "              The editor's source (src\*.cs) is not in this folder."; return $false }
    $mine = @(Get-Process -Name "Domesday" -ErrorAction SilentlyContinue | Where-Object { try { $_.Path -eq $Exe } catch { $false } })
    if ($mine.Count -gt 0) {
        Warn "              The editor is running from this folder right now, so its program cannot be replaced. The installer"
        Warn "              does not stop it: close it (or close the game, which stops it), then run Install.cmd again."
        return $false
    }
    if (-not $PSCmdlet.ShouldProcess($Exe, "Build with $csc from $src\*.cs, then check that Windows lets it run")) { return $true }
    $tmp = Join-Path $Root "Domesday.new.exe"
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
    if (Test-Path -LiteralPath $Exe) { Move-Item -LiteralPath $Exe -Destination (Join-Path $Root "Domesday_prev.exe") -Force }
    Move-Item -LiteralPath $tmp -Destination $Exe
    Good ("Editor:       Domesday.exe built ({0} KB), and Windows lets it run." -f [int]((Get-Item -LiteralPath $Exe).Length / 1KB))
    return $true
}

$editorReady = $false
if ($NoEditor) {
    if (Test-Path -LiteralPath $LocationFile) {
        if ($PSCmdlet.ShouldProcess($LocationFile, "Remove (the game will not start the editor)")) { Remove-Item -LiteralPath $LocationFile -Force }
    }
    Say "Editor:       not started by the game (-NoEditor)"
} else {
    $Exe = Join-Path $Root "Domesday.exe"
    $Watcher = First-Existing @((Join-Path $Root "tools\editor-with-game.ps1"), (Join-Path $Root "game\tools\editor-with-game.ps1"))
    $Launcher = First-Existing @((Join-Path $Root "tools\editor-launcher.ps1"), (Join-Path $Root "game\tools\editor-launcher.ps1"))
    if (-not $Watcher) { Stop-Install "game\tools\editor-with-game.ps1 is missing next to this installer." }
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
            if ((Test-Path -LiteralPath (Join-Path $Root "src\Program.cs")) -and (Ask "              Try building a fresh copy here from the source?" $true)) {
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
}

# ---------------------------------------------------------------- what now
Say ""
if ($DryRun) { Warn "That was a dry run (-WhatIf): nothing was changed."; exit 0 }
Good "Domesday is installed."
Say ""
if ($gameRunning -and ($ue4ssInstalledNow -or $switchedOnNow)) {
    Warn "Manor Lords is running: close it and start it again, so that UE4SS and the mod load."
} elseif ($gameRunning) {
    Say "Manor Lords is running: the updated scripts load by themselves within seconds (a few changes need a restart)."
} else {
    Say "Next: start Manor Lords as usual."
}
if (-not $NoEditor) {
    Say "  As the game starts, a window titled `"Domesday`" shows what the mod adds and counts down. Press any key"
    Say "  (or click it) to stop the countdown and read; its Close button then closes it. O opens the editor, Esc"
    Say "  skips the editor this time. The editor then runs in the background while you play. Open it in your"
    Say "  browser at any time:"
    Good "      http://localhost:$Port/"
    Say "  Its Mod page switches the features on and off. Letters and village events start switched off."
    if (-not $editorReady) { Warn "  (The editor is not ready yet: see above. The mod works in the game without it.)" }
    Say "  Keep this folder where it is: the editor runs from here ($Root)."
} else {
    Say "  The mod's features are on in the game. The editor was left out (-NoEditor)."
}
Say "  To take it all out again: Uninstall.cmd."
exit 0
