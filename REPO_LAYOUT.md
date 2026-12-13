# Putting Domesday in one git repository

Written 2026-11-30 as a plan. Nothing has been moved, `git init` has not been run, and nothing is published.
Updated the same day: the release folder now carries UE4SS, the installer builds the editor, and the game opens a
start-up window.

## The short answer

`<repo>` already is the single folder: the editor's source, its web interface, the mod's
source, the tools, the docs and the installer all live under it. What makes it unfit to publish as it stands is
what else lives there: the built exe, a proprietary DLL, the player's own data and material taken from the game.
`.gitignore` keeps all of that out. No file has to move. Players get a release folder made by `make-release.ps1`
(below), not the repository.

## Layout (as it is now; tracked files only)

```
Domesday/
  README.md                 the editor's own readme (goes into a release as EDITOR.md)
  README_REPO.md            the repository's readme (goes into a release as README.md)
  REPO_LAYOUT.md            this plan
  THIRD_PARTY.md            UE4SS (version, licence, what is bundled), Oodle and the game (not included)
  LICENSE                   (to add: the user's choice of licence, see below)
  .gitignore
  Install.cmd               double-click: runs install.ps1, then waits for a key
  Uninstall.cmd             double-click: runs uninstall.ps1, then waits for a key
  install.ps1               finds the game, puts UE4SS in if missing (asks), installs and switches on the mod,
                            builds the editor and checks Windows lets it run, tells the game where the editor is
  uninstall.ps1             takes the mod out, keeps the player's records; offers to take UE4SS out if the installer put it in
  make-release.ps1          assembles dist\Domesday\ (the player's download) with the tested UE4SS
  build.cmd                 builds Domesday.exe from src\ with the C# compiler that ships with Windows
  Start Domesday.cmd        runs the editor by hand (console window, opens the browser)
  src\*.cs                  the editor: GVAS parser, save model, map tools, local web server
  web\*                     the editor's interface (HTML, CSS, vanilla JS)
  game\DomesdayBridge\Scripts\
      main.lua              loader (stable part), commands.lua (core, reloadable)
      mod_*.lua             one file per feature; modules.txt lists them
      compat.lua            compatibility checks against game updates
  game\tools\
      editor-launcher.ps1   the "Domesday" start-up window (started by mod_editor.lua); starts the watcher
      whats-in.txt          what the start-up window lists (plain text with simple markup; edit freely)
      editor-with-game.ps1  runs the editor hidden while the game runs (started by the launcher)
      game.ps1              developer helper: Invoke-Game / Sync-Bridge / Get-GameAlive (not in a release)
  game\PLAYER_GUIDE.md      what each feature does in play
  game\BRIDGE_GUIDE.md      how to work on the mod (developer notes; not in a release)
  game\MASTER_PLAN.md       state of the project (developer notes; not in a release)
  game\MASTER_FEATURES.md   feature catalogue (developer notes; not in a release)
```

Ignored, but present on a working machine: `Domesday.exe`, `Domesday_prev.exe`, `lib\`, `data\`, `backups\`,
`dist\`.

### Moves worth considering later (not done, and why each waits)

| Move | Breaks without a rebuild or an edit |
|---|---|
| `game\DomesdayBridge` -> `mod\DomesdayBridge` | the editor's own "install bridge" button (`GameLink.Install` looks in `game\DomesdayBridge\Scripts`), `game.ps1` (`$BridgeSrc`), `make-release.ps1`, the docs. `install.ps1` already looks in both places. |
| `game\tools` -> `tools` | `game.ps1` users' dot-source path, `make-release.ps1`, `editor_location.txt` of an existing install (re-run the installer), `mod_editor.lua` only when `EDITOR_EXE` is set (it looks for `game\tools\` beside the exe). `install.ps1` already looks in both places. |
| `game\*.md` -> `docs\` | links between the docs, `make-release.ps1` (PLAYER_GUIDE.md). |
| `src\`, `web\` under `editor\` | `Program.cs` looks for `web\` beside the exe or one folder up: needs the exe to move too, or a rebuild. Not worth it. |

Recommendation: publish with the layout as it is; if a move is wanted, do the docs first, then `mod\` and
`tools\` together with one rebuild of the exe that also updates `GameLink.Install`.

## What .gitignore keeps out, and why

| Path | What it is | Why it stays out |
|---|---|---|
| `Domesday.exe`, `Domesday_prev.exe` | built program | build output; the installer builds it on the player's computer |
| `dist\` | release folder made by `make-release.ps1` | build output; holds a copy of UE4SS (and, with the developer-only `-IncludeExe`, the exe) |
| `lib\oo2core_9_win64.dll` | Oodle Data runtime (RAD Game Tools, now Epic Games Tools); the file carries no version or copyright fields | proprietary; licensed to game developers to ship inside their games. Not ours to redistribute. The editor already finds and copies one from the player's own Steam library on first run (`Oodle.Init`). `make-release.ps1` refuses to finish if one is in the release. |
| `data\paragraphs.json`, `data\diplo_text.json` | the game's letter data table and its text in every language, taken from the running game | the game's own content (Slavic Magic / Hooded Horse). Must never be committed. |
| `data\maps\<map>\survey.json`, `data\maps\<map>\ortho\` | map survey and map photographs captured from the game | the game's content |
| `data\schema_main.txt`, `schema_misc.txt` | property survey of the player's own saves | contains the player's save and region names; regenerate from clean saves if a field guide is wanted in the repo |
| `data\journals\`, `data\labels.json`, `data\maps\*.json`, `data\retinue\` | the player's change logs, names, notes | personal |
| `data\mod_records_backup_*`, `data\polish_backup_*`, `data\fight_log_*` | backups of the player's mod records, old script copies, logs | personal / duplicates |
| `backups\` | copies of save slots the editor overwrote | the player's saves |
| `*.sav`, `*.pak`, UE4SS dumps (`UE4SS_ObjectDump.txt`, `CXXHeaderDump\`) | saves and game-derived dumps | the game's content; the dumps live in the game folder and are referred to by the docs, never copied in |
| `DomesdayBridge\data\`, `io\`, `saves\`, `survey\`, `editor_location.txt` | the installed mod's runtime state | per player |

## Licences

| Component | Licence | In the repo? | In a release? |
|---|---|---|---|
| Our code (src, web, Lua, scripts, docs) | **open decision**: MIT is the usual choice for game mods and matches UE4SS | yes, with a LICENSE file | yes |
| UE4SS (RE-UE4SS) 4.0.0, build `30afe5ff` | MIT, "Copyright (c) 2022 Narknon" | no (`*.dll` is ignored; the repo stays free of binaries) | yes: `UE4SS\` with its LICENSE, named in THIRD_PARTY.md. MIT allows redistribution with the licence text. |
| Oodle `oo2core_9_win64.dll` | proprietary | no, never | no, never |
| .NET Framework (`System.Web.Extensions` etc.) | part of Windows | referenced, not copied | no |
| Manor Lords data, text, pictures | the game's owners | no, never | no, never |

Content checks before publishing:

- `game\DomesdayBridge\Scripts\mod_diplomacy.lua`: done. The reply line that began with a game line has been
  reworded ("Your greeting does you credit..."); a five-word overlap check against all 51 rows of
  `diplo_text.json` finds no game text in the sources.
- `game\BRIDGE_GUIDE.md` names `personal` paths: replace with paths relative to the repo. (It is not
  in a release; `make-release.ps1` checks that no file it ships holds a personal path.)
- `game\tools\game.ps1` hard-codes the Steam default game path and `%USERPROFILE%\Domesday`: make it read
  `editor_location.txt`'s neighbour or take a parameter (developer tool; not in a release).
- `game\DomesdayBridge\Scripts\main.lua` keeps the Steam default path as a fallback only (it finds its own
  folder first); fine.
- Check the game's EULA / the publisher's modding terms before publishing; neither the repo nor a release ships
  game files.

## Making a release

`powershell -ExecutionPolicy Bypass -File make-release.ps1` (options: `-IncludeExe`, `-Version`, `-GameDir`,
`-Out`, `-AnyUE4SS`) replaces `dist\Domesday\` with:

```
dist\Domesday\
  READ ME FIRST.txt         three steps: keep the folder, double-click Install.cmd, start the game
  README.md                 from README_REPO.md, without its draft note
  EDITOR.md                 the editor's own README.md
  THIRD_PARTY.md
  Install.cmd, Uninstall.cmd, install.ps1, uninstall.ps1, build.cmd, Start Domesday.cmd
  src\*.cs, web\*           the editor's source and interface (the installer builds Domesday.exe here)
  game\DomesdayBridge\Scripts\*.lua, modules.txt
  game\tools\editor-launcher.ps1, editor-with-game.ps1, whats-in.txt ({version} filled in)
  game\PLAYER_GUIDE.md
  UE4SS\dwmapi.dll          UE4SS's loader (Windows loads it with the game)
  UE4SS\ue4ss\              UE4SS.dll, UE4SS-settings.ini, LICENSE, Mods\ (UE4SS's nine standard mods), mods.txt
  UE4SS\VERSION.txt         version, what was left out, the settings that matter, SHA-256 of every file
  (no Domesday.exe: the player's PC builds it; -IncludeExe adds one, for a developer's private testing only)
```

Decided 2026-12-01: releases ship the editor as source and the installer builds `Domesday.exe` on the player's
computer. `-IncludeExe` stays as a developer-only option; a release meant for players is made without it.
Sizes: 86 files, 21.7 MB on 2026-11-30; see the latest `make-release.ps1` output. UE4SS is 20.1 MB of it.

The UE4SS copy is taken from the game where Domesday was tested. `make-release.ps1` refuses any other build (it
pins the SHA-256 of `UE4SS.dll` and `dwmapi.dll`) unless `-AnyUE4SS`. It leaves out logs, crash dumps, object and
header dumps (`CXXHeaderDump\`, `UE4SS_SDK_Backends\`, `UE4SS_ObjectDump.txt`), `mods.txt.bak`, and every mod that is
not one of UE4SS's standard ones (`DomesdayBridge` is installed from the scripts; `RetinueProbe` is personal);
`mods.txt` keeps the standard mods' on/off states and drops the other lines. It also checks that the release holds
no Oodle runtime, saves, game files or personal paths.

UE4SS settings that matter here (kept as UE4SS ships them; `make-release.ps1` warns if one differs):

| Setting | Value | Why it matters |
|---|---|---|
| `General.EnableHotReloadSystem` | 0 | Ctrl+R would reload every Lua mod at once; the mod reloads its own parts itself |
| `General.bUseUObjectArrayCache` | false | the shipped choice; the file's comment says it helps against crashes at start |
| `General.DefaultExecuteInGameThreadMethod` | EngineTick | the mod's work runs on the game thread once per frame |
| `Debug.ConsoleEnabled`, `GuiConsoleEnabled` | 0 | no extra UE4SS windows beside the game |
| `Hooks.HookProcessInternal`, `HookProcessLocalScriptFunction`, `HookUObjectProcessEvent` | 1 | `RegisterHook` on Blueprint and native functions (pop-ups, retinue screen, letters, save hook, Labor Speed) |
| `Hooks.HookEngineTick` | 1 | `ExecuteInGameThread` |
| `CrashDump.EnableDumping` | 1 | a small dump in `ue4ss\` if the game crashes inside UE4SS |

## How the installer treats UE4SS

- Missing: it explains in plain words what it puts next to the game's program (`dwmapi.dll`, the `ue4ss\`
  folder), asks (`-Yes` agrees in advance), copies the bundle file by file without replacing anything already
  there, and records what it copied in `ue4ss\domesday-installed-ue4ss.txt`. A `dwmapi.dll` that is not the
  bundled one stops it: it never replaces another program's file.
- Present, same build (`30afe5ff`, or the bundled file's hash): left as it is.
- Present, another build: kept, and named beside the tested one.
- Uninstall: offers to take UE4SS out only when that record is there; default yes unless other mods use UE4SS;
  never while the game runs; removes exactly the recorded files plus `UE4SS.log`, crash dumps and its own
  `mods.txt` backup, then empty folders. The player's records (`DomesdayBridge\data`) and other mods stay.

## Building without the exe

`install.ps1` (and `build.cmd`) need only `csc.exe` from the .NET Framework 4.x, which every Windows 10/11 has at
`%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe` (C# 5 language level; no Visual Studio, no .NET SDK,
nothing to download). It references `System.dll`, `System.Core.dll`, `System.Drawing.dll` and
`System.Web.Extensions.dll` from the same Framework.

The installer builds when there is no `Domesday.exe`, with `-Build`, when the existing one is blocked, or (after
asking) when the existing one carries the "downloaded" mark and Smart App Control is on. It builds to
`Domesday.new.exe`, runs it once with `--port selftest` (the exe stops at once on the bad port number, before it
opens any port or file), and only then moves it into place (the old one becomes `Domesday_prev.exe`). If Windows
refuses to start it, the installer says so in plain words, names the Code Integrity event, keeps the old exe, and
lists what the player can do: try again later, play without the editor, or (their own choice) Smart App Control's
setting. It never stops a running editor to replace it.

Smart App Control (on, enforcing, on this PC) blocked the first scratch build made by the installer
("An Application Control policy has blocked this file", Code Integrity 3077/3033 and Smart App Control 3118) and
allowed the next one. A locally built exe carries no Mark of the Web; whether that changes Smart App Control's
verdict is not known. A signed build would avoid the question (a certificate costs money). For now the decision is
the local build (above).

Second note: the editor no longer needs an Oodle runtime. It reads saves with its own clean-room Kraken decoder
(`src\Kraken.cs`, written from `research\kraken_format_spec.md` without seeing any other decoder) and, with no
Oodle library present, writes saves as stored (uncompressed) Kraken blocks, which the game loads and recompresses
on its next save. If an `oo2core_*_win64.dll` happens to be found, it is used to write compressed saves.

## The editor and the mod as one install

- `install.ps1` writes `editor_location.txt` into the installed mod with the absolute paths of `Domesday.exe`,
  `editor-with-game.ps1` and `editor-launcher.ps1` in the Domesday folder, so nothing is tied to one user's paths.
- When the game starts, `mod_editor.lua` runs, once per run of the game,
  `start "" /min powershell.exe -WindowStyle Hidden -File editor-launcher.ps1 ...` through `os.execute` (cmd.exe,
  and PowerShell's own console, may flash for a moment). The launcher shows one Windows Forms window (loaded with
  `Add-Type -AssemblyName System.Windows.Forms`: the framework's signed assembly; nothing is compiled), drawn in
  dark colours with the banner and the list from `whats-in.txt`, a countdown bar and three buttons: Close (the
  editor starts as planned), Open editor, Don't start the editor. It is TopMost while it counts down. Any key or a
  click on the window stops the countdown and the window stays to be read (TopMost then goes off); O opens the
  editor, Esc skips it. The buttons hand the keyboard back to the window at once, so Space or Enter never presses
  one. When the countdown runs out or the window is closed it starts `editor-with-game.ps1` with no window at all.
  If Windows Forms cannot be loaded, it starts the watcher without a window.
- The countdown is 15, 12, 10, 8, then 6 seconds, one step per game start, counted in the mod's
  `data\editor_starts.lua` (not touched by the installer). Settings `COUNTDOWN_SEC` (fix the length) and
  `RESTART_COUNTDOWN` (start again from 15), `SHOW_WINDOW = false` (old hidden start, no window).
- Could the exe live inside the mod folder? It could (`Program.cs` serves `web\` from beside the exe), but only in
  a subfolder such as `DomesdayBridge\editor\`, never beside the mod's own `data\` (the editor keeps its own
  `data\` and `backups\` beside the exe and they would mix). Not recommended: the game's folder is removed by
  Steam with the game (and with it the editor's backups of the player's saves), and every update would have to
  copy an exe, which is the step Smart App Control may refuse. Keeping the editor in its own folder (the release
  folder or the repo clone) and pointing the mod at it is simpler.
