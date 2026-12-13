<#
    The UE4SS that Masterwork was tested with: which release it is, how the installer fetches and checks it, and how a
    copy of it is made ready to be put next to the game.

    Dot-sourced by install.ps1 (which downloads the release when the game has no UE4SS and this folder brings none)
    and by make-release.ps1 (which puts a copy into the release folder). Both go through New-UE4SSBundle, so a
    downloaded UE4SS and a bundled one end up as the same files. Dot-sourcing this file only defines the values and
    functions below; it changes nothing and downloads nothing by itself.
#>

# ================================================================ THE PINNED UE4SS RELEASE
# This is the one place that says which UE4SS the installer downloads and accepts.
#
# How to update it, once a newer UE4SS has been tested with the mod in the game:
#   1. Download the new release from https://github.com/UE4SS-RE/RE-UE4SS/releases. Take the plain
#      "UE4SS_vX.Y.Z.zip" (not the zDEV, zCustomGameConfigs or zMapGenBP files).
#   2. Set Version, Page (that release's own page), Zip and Url below. Then, in PowerShell:
#          ZipBytes   (Get-Item <zip>).Length
#          ZipSha256  (Get-FileHash <zip> -Algorithm SHA256).Hash
#   3. Unpack the zip and set, from the unpacked files:
#          Build      (Get-Item ue4ss\UE4SS.dll).VersionInfo.ProductVersion
#          Files      (Get-FileHash ue4ss\UE4SS.dll -Algorithm SHA256).Hash, and the same for dwmapi.dll
#   4. Compare $UE4SSStandardMods with the zip's ue4ss\Mods folder, and $UE4SSSettings with its UE4SS-settings.ini.
#   5. Try it against a test folder first:  install.ps1 -GameDir <test folder> -UE4SSZip <zip> -WhatIf , then without
#      -WhatIf. Then update the version named in docs\THIRD_PARTY.md, docs\REPO_LAYOUT.md and .github\README.md.
$UE4SSPinned = @{
    Version   = "4.0.0"
    Build     = "30afe5ff"                  # ProductVersion of ue4ss\UE4SS.dll
    Page      = "https://github.com/UE4SS-RE/RE-UE4SS/releases/tag/v4.0.0"      # where a player can get the zip by hand
    Url       = "https://github.com/UE4SS-RE/RE-UE4SS/releases/download/v4.0.0/UE4SS_v4.0.0.zip"
    Zip       = "UE4SS_v4.0.0.zip"
    ZipBytes  = 8758673
    ZipSha256 = "251AD0D1381A241750E036F5918CBF2B5D7EC58EBC608CB2DD09D459D0C81E45"
    Files     = @{                          # SHA-256 of the two programs inside the zip
        "ue4ss\UE4SS.dll" = "3843D81A8280096B0DE3C750EEBF15507E374C250DC551CBF07E7BE7ACC1E2BA"
        "dwmapi.dll"      = "21FAFB3E49958E2B16721D57D5C1AF3EFCAAAE6D91A430BB6124A67E80F5FB42"
    }
}
# the mods that come with UE4SS itself (4.0.0 ships the first nine; the last two came with some 3.x builds)
$UE4SSStandardMods = @("BPML_GenericFunctions", "BPModLoaderMod", "CheatManagerEnablerMod", "ConsoleCommandsMod", "ConsoleEnablerMod",
                       "Keybinds", "LineTraceMod", "SplitScreenMod", "shared", "ActorDumperMod", "jsbLuaProfilerMod")
# UE4SS settings that matter for Manor Lords and this mod, as tested. They are the values UE4SS ships with; nothing
# here changes UE4SS-settings.ini, a difference is only reported.
$UE4SSSettings = [ordered]@{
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

# ================================================================ checks
# SHA-256 of a file as upper-case hex, as Get-FileHash prints it. (Not Get-FileHash itself: under -WhatIf it returns
# nothing, and install.ps1 -WhatIf must still be able to check a file.)
function Get-UE4SSHex([string]$path) {
    $sha = [Security.Cryptography.SHA256]::Create(); $in = [IO.File]::OpenRead($path)
    try { return ([BitConverter]::ToString($sha.ComputeHash($in)) -replace '-', '') } finally { $in.Dispose(); $sha.Dispose() }
}

# What a UE4SS folder must hold. $dir is shaped like the game's Binaries\Win64, and like the release zip: dwmapi.dll
# and ue4ss\ in it. Returns the paths that are missing (none: it is complete).
function Get-UE4SSMissing([string]$dir) {
    $u = Join-Path $dir "ue4ss"
    return @(@((Join-Path $dir "dwmapi.dll"), (Join-Path $u "UE4SS.dll"), (Join-Path $u "UE4SS-settings.ini"), (Join-Path $u "LICENSE"), (Join-Path $u "Mods\mods.txt")) |
        Where-Object { -not (Test-Path -LiteralPath $_) })
}
# Which of the two pinned programs in $dir are not the tested ones (none: this is the tested UE4SS).
function Get-UE4SSNotPinned([string]$dir) {
    return @($UE4SSPinned.Files.Keys | Sort-Object | Where-Object { $p = Join-Path $dir $_; -not (Test-Path -LiteralPath $p) -or (Get-UE4SSHex $p) -ne $UE4SSPinned.Files[$_] })
}
# Is this file the pinned release zip? Size first, then SHA-256; the zip is not opened. Problem: "" (it is), "size" or "hash".
function Test-UE4SSZip([string]$zip) {
    $bytes = (Get-Item -LiteralPath $zip).Length
    if ($bytes -ne $UE4SSPinned.ZipBytes) { return @{ Ok = $false; Problem = "size"; Bytes = $bytes; Sha256 = "" } }
    $sha = Get-UE4SSHex $zip
    if ($sha -ne $UE4SSPinned.ZipSha256) { return @{ Ok = $false; Problem = "hash"; Bytes = $bytes; Sha256 = $sha } }
    return @{ Ok = $true; Problem = ""; Bytes = $bytes; Sha256 = $sha }
}

# ================================================================ download
# Downloads the pinned release zip to $to with what Windows PowerShell 5.1 brings (TLS 1.2 asked for explicitly:
# 5.1 does not always offer it by itself, and github.com takes nothing older). The file is NOT checked here: call
# Test-UE4SSZip on it before it is opened. Never throws. Problem: "" (downloaded), "offline" (github.com was not
# reached) or "failed" (reached, but no file came); Detail says more.
function Save-UE4SSZip([string]$to, [string]$url = $UE4SSPinned.Url) {
    $r = @{ Ok = $false; Problem = "failed"; Detail = "" }
    $oldProgress = $ProgressPreference
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $ProgressPreference = "SilentlyContinue"     # 5.1's progress bar slows a download down many times over
        Invoke-WebRequest -Uri $url -OutFile $to -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop
        if (Test-Path -LiteralPath $to) { $r.Ok = $true; $r.Problem = "" } else { $r.Detail = "no file arrived" }
    } catch {
        $e = $_.Exception
        while ($e.InnerException -and -not ($e -is [Net.WebException])) { $e = $e.InnerException }
        $r.Detail = $e.Message
        if ($e -is [Net.WebException]) {
            $offline = @([Net.WebExceptionStatus]::NameResolutionFailure, [Net.WebExceptionStatus]::ProxyNameResolutionFailure,
                         [Net.WebExceptionStatus]::ConnectFailure, [Net.WebExceptionStatus]::Timeout)
            if ($offline -contains $e.Status) { $r.Problem = "offline" }
            elseif ($e.Response -is [Net.HttpWebResponse]) { $r.Detail = "the server answered {0} ({1})" -f [int]$e.Response.StatusCode, $e.Response.StatusDescription }
        }
        if (Test-Path -LiteralPath $to) { try { Remove-Item -LiteralPath $to -Force -WhatIf:$false -Confirm:$false } catch { } }
    } finally { $ProgressPreference = $oldProgress }
    return $r
}
# Unpacks a zip (one that Test-UE4SSZip accepted) into $to, a folder that does not exist yet. Never throws; "" or why not.
function Expand-UE4SSZip([string]$zip, [string]$to) {
    try {
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [IO.Compression.ZipFile]::ExtractToDirectory($zip, $to)
        return ""
    } catch { $e = $_.Exception; while ($e.InnerException) { $e = $e.InnerException }; return $e.Message }
}

# ================================================================ the bundle
# Makes the folder install.ps1 installs UE4SS from: $To\dwmapi.dll, $To\ue4ss\ and $To\VERSION.txt.
#   $From    where UE4SS is now: a folder shaped like the game's Binaries\Win64 (the game itself, or the unpacked zip)
#   $To      the bundle folder to make (new or empty)
#   $Origin  one line for VERSION.txt saying where the copy came from
# Taken: dwmapi.dll, ue4ss\UE4SS.dll, UE4SS-settings.ini (unchanged), LICENSE, and UE4SS's standard mods. Left out:
# everything else in ue4ss\ (logs, crash dumps, object and header dumps, UE4SS_SDK_Backends) and every other mod.
# Mods\mods.txt lists the standard mods with the on/off states they have in $From; lines for other mods are dropped.
# Returns what it did; throws if $From is not a complete UE4SS.
function New-UE4SSBundle([string]$From, [string]$To, [string]$Origin) {
    $utf8 = New-Object System.Text.UTF8Encoding($false)
    $To = [IO.Path]::GetFullPath($To).TrimEnd('\')
    $u = Join-Path $From "ue4ss"
    $missing = @(Get-UE4SSMissing $From)
    if ($missing.Count -gt 0) { throw "UE4SS is not complete in $From ($($missing[0]) is missing)." }
    $vi = (Get-Item -LiteralPath (Join-Path $u "UE4SS.dll")).VersionInfo
    $build = [string]$vi.ProductVersion
    $ver = "{0}.{1}.{2}" -f $vi.ProductMajorPart, $vi.ProductMinorPart, $vi.ProductBuildPart

    # the settings that matter: read and reported, never changed
    $ini = @{}; $section = ""
    foreach ($l in [IO.File]::ReadAllLines((Join-Path $u "UE4SS-settings.ini"))) {
        if ($l -match '^\s*\[(.+)\]\s*$') { $section = $Matches[1]; continue }
        if ($l -match '^\s*([^;=\s][^=]*?)\s*=\s*(.*?)\s*$') { $ini["$section.$($Matches[1])"] = $Matches[2] }
    }
    $settingsReport = @(); $settingsDiffer = @()
    foreach ($k in $UE4SSSettings.Keys) {
        $want = $UE4SSSettings[$k][0]; $have = $ini[$k]
        $ok = ($have -eq $want)
        $settingsReport += ("  {0,-42} {1,-11} {2}{3}" -f $k, $have, $UE4SSSettings[$k][1], $(if ($ok) { "" } else { "   (tested with $want)" }))
        if (-not $ok) { $settingsDiffer += "UE4SS setting $k is '$have'; Masterwork was tested with '$want'." }
    }

    [void](New-Item -ItemType Directory -Path (Join-Path $To "ue4ss\Mods") -Force)
    Copy-Item -LiteralPath (Join-Path $From "dwmapi.dll") -Destination $To
    foreach ($f in @("UE4SS.dll", "UE4SS-settings.ini", "LICENSE")) { Copy-Item -LiteralPath (Join-Path $u $f) -Destination (Join-Path $To "ue4ss") }
    $leftOut = @(Get-ChildItem -LiteralPath $u -Force | Where-Object { $_.Name -notin @("UE4SS.dll", "UE4SS-settings.ini", "LICENSE", "Mods") } | ForEach-Object { "ue4ss\" + $_.Name })
    $taken = @()
    foreach ($d in Get-ChildItem -LiteralPath (Join-Path $u "Mods") -Force) {
        if ($d.PSIsContainer -and $UE4SSStandardMods -contains $d.Name) {
            Copy-Item -LiteralPath $d.FullName -Destination (Join-Path $To "ue4ss\Mods") -Recurse
            $taken += $d.Name
        } elseif ($d.Name -ne "mods.txt") { $leftOut += "ue4ss\Mods\" + $d.Name }
    }
    # mods.txt: the standard mods with the states they have in $From; lines for other mods dropped
    $dropped = @(); $kept = @()
    foreach ($l in [IO.File]::ReadAllLines((Join-Path $u "Mods\mods.txt"))) {
        if ($l -match '^\s*([^;:\s][^:]*?)\s*:\s*(\d+)\s*$') {
            if ($taken -contains $Matches[1]) { $kept += $l } else { $dropped += $l.Trim(); continue }
        } else { $kept += $l }
    }
    [IO.File]::WriteAllText((Join-Path $To "ue4ss\Mods\mods.txt"), ([string]::Join("`r`n", $kept)), $utf8)

    $manifest = @("UE4SS $ver (build $build): RE-UE4SS, MIT licence (ue4ss\LICENSE). See docs\THIRD_PARTY.md.",
                  $Origin,
                  "install.ps1 copies everything in this folder except this file next to the game's program (ManorLords\Binaries\Win64).",
                  "Left out of the copy: $(if ($leftOut.Count) { $leftOut -join ', ' } else { 'nothing' }).",
                  "mods.txt lines left out: $(if ($dropped.Count) { $dropped -join ', ' } else { 'none' }).",
                  "", "UE4SS settings that matter for Manor Lords and this mod (UE4SS-settings.ini is otherwise as UE4SS ships it):")
    $manifest += $settingsReport
    $manifest += @("", "SHA-256:")
    foreach ($f in Get-ChildItem -LiteralPath $To -Recurse -File | Sort-Object FullName) { $manifest += ("  {0}  {1}" -f (Get-UE4SSHex $f.FullName), $f.FullName.Substring($To.Length + 1)) }
    [IO.File]::WriteAllLines((Join-Path $To "VERSION.txt"), $manifest, $utf8)

    return @{ Version = $ver; Build = $build; Taken = $taken; LeftOut = $leftOut; Dropped = $dropped; SettingsDiffer = $settingsDiffer }
}
