# Third-party software

## UE4SS (RE-UE4SS)

- **What it is:** a free, open-source script loader and modding tool for Unreal Engine games. The DomesdayBridge
  mod is a UE4SS Lua mod and runs inside it.
- **Version in the release:** UE4SS 4.0.0, Git build `30afe5ff`, the build Domesday was tested with on Manor Lords
  0.8.117. The release folder's `UE4SS\VERSION.txt` lists every bundled file with its SHA-256.
- **Licence:** MIT, "Copyright (c) 2022 Narknon". The full text is `UE4SS\ue4ss\LICENSE` in the release, and it is
  copied into the game along with UE4SS.
- **Project:** https://github.com/UE4SS-RE/RE-UE4SS
- **What is bundled:** `dwmapi.dll` (UE4SS's loader, which Windows loads with the game) and `ue4ss\`: `UE4SS.dll`,
  `UE4SS-settings.ini` as UE4SS ships it, `LICENSE`, and UE4SS's standard mods with their standard on/off states in
  `Mods\mods.txt`. Nothing in it was changed.
- **How it is installed:** `install.ps1` copies it next to the game's program only when the game has no UE4SS, and
  only after the player agrees. It records the files it copied in `ue4ss\domesday-installed-ue4ss.txt`, and
  `uninstall.ps1` offers to take exactly those out again. A UE4SS the player already had is never replaced.

## Not included

- **Oodle Data** (`oo2core_*_win64.dll`, RAD Game Tools / Epic Games Tools): proprietary. The editor needs it to
  read saves and finds a copy in a game in the player's own Steam library. It is never shipped with Domesday.
- **Manor Lords** (Slavic Magic, Hooded Horse): none of the game's files, data, text or pictures are included.
- **.NET Framework 4** (Microsoft): part of Windows. The editor is built with its C# compiler and uses its libraries.
