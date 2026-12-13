<#
    Takes Masterwork (the mod; its folder in the game is DomesdayBridge) out of Manor Lords: its line in mods.txt, its
    Scripts, io and native folders (a native helper built on this PC included), the plugin folders the installer
    brought, the version record and the editor location file.
    The player's records and settings (data\), a plugins.txt that holds their own choices of which parts are on, and
    any plugin of their own are kept, and the script says where; a mod folder with no file of the player's in it is
    removed. The spare copy of the settings and records outside the game (%LOCALAPPDATA%\ManorLords\Saved\Domesday,
    or -MirrorDir) is kept too, and the script says where. -RemoveRecords takes the records, the settings, plugins.txt
    and that spare copy out as well (-Yes never implies it).
    If Masterwork's installer put UE4SS into the game, it offers to take UE4SS out too (-KeepUE4SS: never; -Yes: yes).
    Double-click Uninstall.cmd to run it. -WhatIf shows what would happen and changes nothing. -GameDir as for install.ps1.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param([string]$GameDir = "", [switch]$Yes, [switch]$KeepUE4SS, [switch]$RemoveRecords, [switch]$NoSearch, [string]$MirrorDir = "")
& (Join-Path $PSScriptRoot "install.ps1") -Uninstall @PSBoundParameters
exit $LASTEXITCODE
