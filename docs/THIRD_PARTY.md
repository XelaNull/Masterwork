# Third-party software

## UE4SS (RE-UE4SS)

- **What it is:** a free, open-source script loader and modding tool for Unreal Engine games. Masterwork (its
  folder in the game is `DomesdayBridge`) is a UE4SS Lua mod and runs inside it.
- **Version:** UE4SS 4.0.0, Git build `30afe5ff`, the build Masterwork was tested with on Manor Lords 0.8.117. The
  release folder's `UE4SS\VERSION.txt` lists every bundled file with its SHA-256.
- **Licence:** MIT, "Copyright (c) 2022 Narknon". The full text is `UE4SS\ue4ss\LICENSE` in the release, and it is
  copied into the game along with UE4SS.
- **Project:** https://github.com/UE4SS-RE/RE-UE4SS
- **What is bundled or downloaded:** `dwmapi.dll` (UE4SS's loader, which Windows loads with the game) and `ue4ss\`:
  `UE4SS.dll`, `UE4SS-settings.ini` as UE4SS ships it, `LICENSE`, and UE4SS's standard mods with their standard
  on/off states in `Mods\mods.txt`. Nothing in it was changed. The one file of the official zip that is not put
  next to the game is `ue4ss\UE4SS_SDK_Backends\UE4SS.json`, a settings file for UE4SS's SDK generator (a tool
  for developers).
- **How it is installed:** `game\installer\install.ps1` puts it next to the game's program only when the game has no UE4SS, and
  only after the player agrees (one yes/no question). Where the copy comes from:
  - the mod's release file (`Masterwork-<version>.zip`) brings one (`UE4SS\`), and the installer uses that;
  - otherwise (a plain download of the repository) the installer downloads the official release,
    `UE4SS_v4.0.0.zip` (8,758,673 bytes), from
    https://github.com/UE4SS-RE/RE-UE4SS/releases/download/v4.0.0/UE4SS_v4.0.0.zip into a new folder under the
    user's temp folder. It checks the file's size and SHA-256
    (`251AD0D1381A241750E036F5918CBF2B5D7EC58EBC608CB2DD09D459D0C81E45`) before it opens it, then the SHA-256 of
    `UE4SS.dll` and `dwmapi.dll`, takes the same files a release folder holds, and removes the temp folder;
  - or the player gives it that zip (`-UE4SSZip`, or the zip lying next to `Install.cmd`); the same checks apply.

  A refused or failed download, or a no, changes nothing in the game. The installer records the files it copied
  in `ue4ss\domesday-installed-ue4ss.txt`, and `uninstall.ps1` (beside it) offers to take exactly those out again. A UE4SS
  the player already had is never replaced, and neither is another program's `dwmapi.dll`. The pinned address,
  size and hashes are at the top of `game\installer\ue4ss-bundle.ps1`.

## Not included

- **Oodle Data** (`oo2core_*_win64.dll`, RAD Game Tools / Epic Games Tools): proprietary, and never shipped, neither
  with Masterwork nor with the save editor. The mod has no use for it. The save editor (a separate download) reads
  saves with its own decoder and does not need it either; if it finds a copy in a game in the player's own Steam
  library, it uses that to write smaller saves.
- **Manor Lords** (Slavic Magic, Hooded Horse): none of the game's files, data, text or pictures are included.
- **.NET Framework 4** (Microsoft): part of Windows. The save editor is built with its C# compiler and uses its
  libraries; the mod does not use it.
