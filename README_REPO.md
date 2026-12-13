# Domesday for Manor Lords

<!-- draft-note -->
> Draft readme for the repository: replace README.md with this when the repository is published (make-release.ps1
> already uses it as the release's README.md and leaves this note out). Sections marked TODO need the user's
> decision or a screenshot.
<!-- /draft-note -->

Two things in one folder:

- **The DomesdayBridge mod**: features that run inside Manor Lords through UE4SS: worker experience, retinue
  skills and service records, letters from other lords, village events, farmhouse fields, a stand-in key for ALT,
  and fixes to things the game leaves broken (the empty Royal Tax message, piled-up message counts, the empty
  "Current relations" row). It changes none of the game's files. See `game/PLAYER_GUIDE.md`.
- **The Domesday editor**: a save and scenario editor that runs in your browser at http://localhost:8765/:
  open a save, survey the map and the soil, move or add resources, change the date, and write it back as a new
  slot. It also shows and changes the mod's settings while the game runs. See `EDITOR.md`.

With the mod installed, a "Domesday" window greets you as the game starts, and the editor runs in the background
until the game closes.

TODO: one screenshot of the start-up window, one of the editor's map and one of a feature in game.

## Requirements

- Manor Lords on Windows 10 or 11 (tested with v0.8.117 on Steam; Epic and GOG copies are found too, untested).
- Nothing else to install. The release folder brings **UE4SS** (the free, open-source mod loader the mod runs in;
  version 4.0.0, build 30afe5ff, MIT licence, see `THIRD_PARTY.md`). The installer puts it next to the game only
  if the game has none, and asks first. A UE4SS you already have is kept.
- The editor is built on your computer by the installer, with the C# compiler that comes with Windows.
- Nothing else: the editor opens saves with its own built-in decoder (no Oodle library needed). Saves it writes
  are larger until the game next saves that slot, when the game compresses them again.

## Install

1. Unpack the release folder somewhere of your own, for example `Documents\Domesday`. Not inside the game's
   folder, and not inside `%LOCALAPPDATA%\ManorLords` (Steam Cloud copies that folder around).
2. Double-click `Install.cmd`. It finds the game (the running game, Steam, Epic or GOG), explains what it would put
   next to the game and asks before it puts UE4SS in, copies the mod into `ue4ss\Mods\DomesdayBridge`, switches it
   on in `ue4ss\Mods\mods.txt`, builds the editor, checks that Windows lets it run, and tells the game where it is.
   Nothing to type. To see what it would do first: `Install.cmd -WhatIf`.
3. Start Manor Lords.

To update: replace the folder's files with the new version and run `Install.cmd` again. Your records and settings
in the mod's `data\` folder are never touched.

To remove: double-click `Uninstall.cmd`. It takes the mod out of `mods.txt` and removes its scripts; your records
stay in `ue4ss\Mods\DomesdayBridge\data` until you delete that folder. If the installer put UE4SS in, it asks
whether to take UE4SS out too (and says which other mods would stop working).

Options (after `Install.cmd`): `-WhatIf` (show, change nothing), `-Yes` (agree to every question), `-Build` (build
the editor again), `-NoEditor` (mod only), `-GameDir "<folder>"` (only if the game is not found).

From a clone of the repository: the repository has no UE4SS copy. Make a release folder with `make-release.ps1`
(it copies the tested UE4SS from your own game), or install UE4SS yourself, then run `Install.cmd`.

## The start-up window

As the game starts, the mod opens a window titled "Domesday": a title screen with the editor's address and what
the mod adds (the list is `game\tools\whats-in.txt`; edit it freely). It stays on top of the game while it counts
down; when the countdown runs out it closes, the editor starts in the background, and the game has the keyboard
back.

| | |
|---|---|
| Any key, or a click on the window | stop the countdown; the window stays open to be read |
| O, or the "Open editor" button | open the editor in your browser now |
| Esc, or "Don't start the editor" | do not start the editor this time |
| "Close" (or the window's X) | close the window; the editor starts as planned |

It is an ordinary Windows window drawn by PowerShell with the Windows Forms library that is part of Windows;
nothing is compiled when it runs.

The countdown is long at first and shortens each time the game starts, so there is time to read it all:
15, 12, 10, 8 seconds, then 6 for good. The count is kept in the mod's `data\editor_starts.lua`; an update
or reinstall does not reset it.

If an editor is already running, the window says so and closes after the countdown. A command window may flash
for a moment before it: the game can only start a program through `cmd.exe`.

Behind the window: `game\tools\editor-launcher.ps1` (the window) starts `game\tools\editor-with-game.ps1` (hidden),
which starts `Domesday.exe --no-browser` with no window, waits for the game to close, and then stops the editor it
started. It leaves alone an editor you started yourself, and it keeps the editor running while a save has unsaved
edits in it.

Settings (on the editor's Mod page, or in `ue4ss\Mods\DomesdayBridge\data\settings.lua` under `editor`):

| Setting | Default | |
|---|---|---|
| `ENABLED` | true | false: the game does not start the editor |
| `SHOW_WINDOW` | true | false: no start-up window; the editor starts hidden |
| `COUNTDOWN_SEC` | 0 | 0: the countdown shortens with each start; 1 to 60: always this many seconds |
| `RESTART_COUNTDOWN` | false | true: the next start counts down from 15 again (once each time it is switched on) |
| `OPEN_BROWSER` | false | true: the editor opens its page in your browser when it starts |
| `STOP_WITH_GAME` | true | false: the editor keeps running after the game closes |
| `EDITOR_EXE` | "" | the editor's exe, if not where the installer found it |

You can always start the editor by hand with `Start Domesday.cmd`.

## Smart App Control

Windows' Smart App Control stops programs it does not know yet, and Domesday.exe is unsigned. So the release
carries no ready-made `Domesday.exe`: the editor comes as source code, and the installer builds `Domesday.exe` on
your own computer (a program built there carries no "downloaded from the internet" mark), then checks that Windows
lets it run. If Windows blocks it, the installer says so plainly: the
mod still works in the game without the editor, and running `Install.cmd` again later may succeed: Smart App
Control judges each new file afresh, and on the developer's computer it let a rebuilt copy through after blocking
one. Domesday never asks you to switch Smart App Control off.


## Safety

- The editor writes a save to a new slot unless you tick "overwrite", and backs up a slot before overwriting it.
  Every write is read back and compared before it is kept.
- The editor listens on this computer only and refuses requests from other web pages.
- The mod changes no game files and writes only inside its own folder.
- The installer changes nothing in the game's folder but the mod's own folder, `mods.txt`, and (when you agree)
  UE4SS's files; `-WhatIf` shows every change first.
- Keep your own copy of saves you care about. The editor's known limits are listed in `EDITOR.md`.

## For developers

- `game/BRIDGE_GUIDE.md`: how the mod is put together and how to run Lua in the live game.
- `REPO_LAYOUT.md`: what is in the repository, what is kept out and why, and how a release is made.
- Editor: `src/*.cs` (C# 5, built by `build.cmd` or the installer), `web/` (vanilla JS, no build step).
- `make-release.ps1` assembles `dist\Domesday\` (gitignored) with the tested UE4SS copied from your game. Releases
  ship the editor as source; `-IncludeExe` (adds your own built exe) is for developers' private testing only.

## Licence

TODO: the user's choice (MIT suggested). UE4SS is MIT licensed by its authors; the release folder carries a copy
with its licence (`THIRD_PARTY.md`), the repository does not. The Oodle runtime is not included and must not be.
Manor Lords and its content belong to its owners; this repository contains none of the game's files, text or
pictures.
