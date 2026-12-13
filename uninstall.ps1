<#
    Takes the DomesdayBridge mod out of Manor Lords: its line in mods.txt, its Scripts and io folders and the editor
    location file. The player's data\ folder (records, settings, per-save copies) is kept; the script says where.
    If Domesday's installer put UE4SS into the game, it offers to take UE4SS out too (-KeepUE4SS: never; -Yes: yes).
    Double-click Uninstall.cmd to run it. -WhatIf shows what would happen and changes nothing. -GameDir as for install.ps1.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param([string]$GameDir = "", [switch]$Yes, [switch]$KeepUE4SS)
& (Join-Path $PSScriptRoot "install.ps1") -Uninstall @PSBoundParameters
exit $LASTEXITCODE
