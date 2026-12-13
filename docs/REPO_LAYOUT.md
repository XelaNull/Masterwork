# What is in the repository, what is kept out, and how a release is made

Written 2026-11-30 as a plan ("Putting Domesday in one git repository"), before anything was published.
Updated 2026-12-13, when the save editor was separated from the mod (one repository, two products): the editor is in
`editor\`, the installer's scripts are in `game\installer\`, this file and three other documents moved from the top
folder into `docs\`, and `README_REPO.md`, the draft readme, was retired. What was still true in that draft is
kept at the end of this file. The plan behind the separation, with what is still to do, is
`game\research\editor_mod_separation_plan_2026-12-13.md` (on the working PC; not in the repository).

## The short answer

One repository holds two products. **Masterwork** is the mod: the Domesday framework and the parts built on it,
installed by `Install.cmd`. **The save editor** is a Windows program of its own in `editor\`. Neither needs the
other. What must never be published also lives in the working folder: the built exe, a proprietary DLL, the
player's own data and material taken from the game. `.gitignore` keeps all of that out. Players get one of two
release files made by `game\installer\make-release.ps1` (below), or a copy of the repository.

## Layout (as it is now; tracked files only)

The top folder has eight entries, so that GitHub shows the front page after a short list.

```
Masterwork/                 (the repository; the working folder on the developer's PC is still called Domesday)
  .github\README.md         the front page GitHub shows: the mod, and one section on the save editor
  .gitignore
  LICENSE                   MIT, for this project's own code and texts
  Install.cmd               double-click: runs game\installer\install.ps1, then waits for a key
  Uninstall.cmd             double-click: runs game\installer\uninstall.ps1, then waits for a key
  docs\
      images\               the front page's pictures
      THIRD_PARTY.md        UE4SS (version, licence, what is bundled or downloaded); what is not included
      PLATFORM.md           the framework's plan
      REPO_LAYOUT.md        this file
      CODE_ATTRIBUTION.md   an audit of 2026-11-30: which code does what (its paths are as read on that day)
  game\                     PRODUCT 1: Masterwork, the mod (to be renamed mod\ as the last step of the separation)
      installer\
          install.ps1       finds the game (or asks for its folder), says what it found, puts UE4SS in if missing
                            (asks; downloads the official release when this folder brings no copy), installs and
                            switches on the mod. The mod only: it builds the editor and tells the game where the
                            editor is only with the temporary switch -WithEditor
          uninstall.ps1     takes the mod out, keeps the player's records and their plugins.txt; offers to take
                            UE4SS out if the installer put it in
          copy-logs.cmd     double-click: puts UE4SS's log and the mod's own log lines on the clipboard, for a bug
                            report (it runs install.ps1 -CopyLogs)
          make-release.ps1  makes the two release folders and their zips (below) with the tested UE4SS
          ue4ss-bundle.ps1  the pinned UE4SS release (address, size, SHA-256) and the code install.ps1 and
                            make-release.ps1 share: download, checks, and making the UE4SS copy ready
      DomesdayBridge\Scripts\   Domesday, the framework
          main.lua              loader (stable part), commands.lua (core, reloadable)
          domesday_*.lua        the platform: core, plugin loader, warehouse, the two menu pages, the native service
          compat.lua            compatibility checks against game updates
          plugins_builtin.txt   the parts that are on from the start, in load order
      DomesdayBridge\plugins\   Masterwork, the parts: one folder per plugin (plugin.lua, lang\), and plugins.txt
      DomesdayBridge\native\    the optional native helper, as source (never a built .dll or .exe)
      tools\game.ps1        developer helper: Invoke-Game / Sync-Bridge / Get-GameAlive (not in a release)
      PLAYER_GUIDE.md       what each feature does in play
      PLUGINS.md            the plugin api, for people who write their own part
      BRIDGE_GUIDE.md       how to work on the mod (developer notes; not in a release)
      MASTER_PLAN.md        state of the project (developer notes; not in a release)
      MASTER_FEATURES.md    feature catalogue (developer notes; not in a release)
  editor\                   PRODUCT 2: the save editor
      README.md             the editor's own readme (README.md in the editor's release too)
      build.cmd             builds Domesday.exe from editor\src\ with the C# compiler that ships with Windows
      Start Save Editor.cmd runs the editor by hand (console window, opens the browser)
      run.ps1               the same program compiled in memory, for when Windows blocks a new exe
      src\*.cs              the editor: GVAS parser, save model, map tools, local web server
      web\*                 the editor's interface (HTML, CSS, vanilla JS)
      with-game\
          editor-launcher.ps1   the "Domesday" start-up window (started by the mod's part "Editor at start-up"); starts the watcher
          whats-in.txt          what the start-up window lists (plain text with simple markup; edit freely)
          editor-with-game.ps1  runs the editor hidden while the game runs (started by the launcher)
```

Ignored, but present on a working machine: `editor\Domesday.exe`, `editor\Domesday_prev.exe`, `editor\lib\`,
`editor\data\`, `editor\backups\`, `dist\`, `library\`, `research\` and `game\research\`. Present too, not ignored
and not committed yet: `tools\` and `knowledge\` (where they would go is in the separation plan).

### Moves worth considering later (not done, and why each waits)

(2026-12-13: these have since been done another way. The editor is in `editor\` with its start-up scripts in
`editor\with-game\`, the installer's scripts are in `game\installer\`, and the repository's own documents are in
`docs\`; the guides stay in `game\`, and `game\` becomes `mod\` as the last step. The table below is kept as
it was written, with the paths of that day.)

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
| `editor\Domesday.exe`, `editor\Domesday_prev.exe` | built program | build output; `editor\Start Save Editor.cmd` builds it on the player's computer |
| `dist\` | the two release folders and their zips, made by `game\installer\make-release.ps1` | build output; the mod's holds a copy of UE4SS (and the editor's, with the developer-only `-IncludeExe`, the exe) |
| `editor\lib\oo2core_9_win64.dll` | Oodle Data runtime (RAD Game Tools, now Epic Games Tools); the file carries no version or copyright fields | proprietary; licensed to game developers to ship inside their games. Not ours to redistribute. The editor already finds and copies one from the player's own Steam library on first run (`Oodle.Init`). `game\installer\make-release.ps1` refuses to finish if one is in the release. |
| `editor\data\paragraphs.json`, `editor\data\diplo_text.json` | the game's letter data table and its text in every language, taken from the running game | the game's own content (Slavic Magic / Hooded Horse). Must never be committed. |
| `editor\data\maps\<map>\survey.json`, `editor\data\maps\<map>\ortho\` | map survey and map photographs captured from the game | the game's content |
| `editor\data\schema_main.txt`, `schema_misc.txt` | property survey of the player's own saves | contains the player's save and region names; regenerate from clean saves if a field guide is wanted in the repo |
| `editor\data\journals\`, `editor\data\labels.json`, `editor\data\maps\*.json`, `editor\data\retinue\` | the player's change logs, names, notes | personal |
| `editor\data\mod_records_backup_*`, `editor\data\polish_backup_*`, `editor\data\fight_log_*` | backups of the player's mod records, old script copies, logs | personal / duplicates |
| `editor\backups\` | copies of save slots the editor overwrote | the player's saves |
| `*.sav`, `*.pak`, UE4SS dumps (`UE4SS_ObjectDump.txt`, `CXXHeaderDump\`) | saves and game-derived dumps | the game's content; the dumps live in the game folder and are referred to by the docs, never copied in |
| `DomesdayBridge\data\`, `io\`, `saves\`, `survey\`, `editor_location.txt` | the installed mod's runtime state | per player |

## Licences

| Component | Licence | In the repo? | In a release? |
|---|---|---|---|
| Our code (src, web, Lua, scripts, docs) | MIT (`LICENSE`), the usual choice for game mods and the one UE4SS has | yes, with the `LICENSE` file | yes, `LICENSE` in both release files |
| UE4SS (RE-UE4SS) 4.0.0, build `30afe5ff` | MIT, "Copyright (c) 2022 Narknon" | no (`*.dll` is ignored; the repo stays free of binaries) | yes, in the mod's release file only: `UE4SS\` with its LICENSE, named in `docs\THIRD_PARTY.md`. MIT allows redistribution with the licence text. |
| Oodle `oo2core_9_win64.dll` | proprietary | no, never | no, never |
| .NET Framework (`System.Web.Extensions` etc.) | part of Windows | referenced, not copied | no |
| Manor Lords data, text, pictures | the game's owners | no, never | no, never |

Content checks before publishing:

- `game\DomesdayBridge\Scripts\mod_diplomacy.lua`: done. The reply line that began with a game line has been
  reworded ("Your greeting does you credit..."); a five-word overlap check against all 51 rows of
  `diplo_text.json` finds no game text in the sources.
- `game\BRIDGE_GUIDE.md` names `personal` paths: replace with paths relative to the repo. (It is not
  in a release; `game\installer\make-release.ps1` checks that no file it ships holds a personal path.)
- `game\tools\game.ps1` hard-codes the Steam default game path and `%USERPROFILE%\Domesday`: make it read
  `editor_location.txt`'s neighbour or take a parameter (developer tool; not in a release).
- `game\DomesdayBridge\Scripts\main.lua` keeps the Steam default path as a fallback only (it finds its own
  folder first); fine.
- Check the game's EULA / the publisher's modding terms before publishing; neither the repo nor a release ships
  game files.

## Making a release

`powershell -ExecutionPolicy Bypass -File game\installer\make-release.ps1` (options: `-Version`, `-GameDir`,
`-Out`, `-AnyUE4SS`, `-IncludeExe`) makes TWO release files from one run and one version number, so a pair always
matches. Nothing is uploaded or published. Each zip holds one folder of its own name, and that folder is left
beside it. The default output folder is `dist\`; the default version is today's date (`yyyy.MM.dd`).

```
dist\Masterwork-<version>.zip                 the mod, with UE4SS inside. Laid out as the repository is, so the
dist\Masterwork-<version>\                    same Install.cmd works in both. Nothing of the editor is in it.
  READ ME FIRST.txt         three steps, each with what you see when it is done; update, remove, the warning
  LICENSE                   MIT
  Install.cmd, Uninstall.cmd
  docs\THIRD_PARTY.md       the third-party notice: UE4SS
  game\installer\install.ps1, uninstall.ps1, ue4ss-bundle.ps1, copy-logs.cmd
  game\installer\version.txt     the version, written by make-release.ps1 (the installer names and records it)
  game\DomesdayBridge\Scripts\*.lua, modules.txt, plugins_builtin.txt
  game\DomesdayBridge\plugins\
  game\DomesdayBridge\native\    the native helper as source; a .dll or .exe under it stops the release
  game\PLAYER_GUIDE.md, game\PLUGINS.md
  UE4SS\dwmapi.dll          UE4SS's loader (Windows loads it with the game)
  UE4SS\ue4ss\              UE4SS.dll, UE4SS-settings.ini, LICENSE, Mods\ (UE4SS's nine standard mods), mods.txt
  UE4SS\VERSION.txt         version, what was left out, the settings that matter, SHA-256 of every file

dist\Masterwork-Save-Editor-<version>.zip     the save editor, as source. The contents of editor\, so its start
dist\Masterwork-Save-Editor-<version>\        file is the first thing seen. Nothing of the mod or of UE4SS is in it.
  READ ME FIRST.txt         two steps; the notes on Oodle and .NET
  README.md                 the editor's own readme (editor\README.md)
  LICENSE                   MIT
  Start Save Editor.cmd, build.cmd, run.ps1
  src\*.cs, web\*           the editor's source and interface (Start Save Editor.cmd builds Domesday.exe here)
  with-game\editor-launcher.ps1, editor-with-game.ps1, whats-in.txt ({version} filled in)
  (no Domesday.exe: the player's PC builds it; -IncludeExe adds one, for a developer's private testing only)
```

A release folder of the same version is replaced, but only one this script made (it holds `READ ME FIRST.txt`);
the two zips of that version are replaced too. Nothing else in the output folder is touched: the older
`dist\Domesday\` of 2026-12-01, which held both halves and no plugins, is no longer made and can be deleted by hand.

Decided 2026-12-01: releases ship the editor as source and `Domesday.exe` is built on the player's computer (since
2026-12-13 by `editor\Start Save Editor.cmd`, no longer by the installer). `-IncludeExe` stays as a developer-only option; a release meant for players is made without it.
Sizes on 2026-12-13: the mod 769 files, 31.7 MB unpacked (UE4SS is 20.1 MB of it), 12.4 MB as a zip; the editor
47 files, 0.85 MB unpacked, 0.27 MB as a zip. See the latest `game\installer\make-release.ps1` output.

Before a zip is written the script checks both folders: no Oodle runtime, saves or game files; no personal path and
no NUL byte in any text file; the mod's folder complete and free of the editor's kinds of file and of any program
file but UE4SS's own two; the editor's folder complete and free of the mod, of UE4SS and of any program file. Each
zip is then read back: every file of its folder is in it, under the one folder. A problem leaves no zip.

The UE4SS copy is taken from the game where Masterwork was tested. `game\installer\make-release.ps1` refuses any other build (the
SHA-256 of `UE4SS.dll` and `dwmapi.dll` are pinned in `game\installer\ue4ss-bundle.ps1`) unless `-AnyUE4SS`. The same file
pins the official release zip that `game\installer\install.ps1` downloads when a folder brings no UE4SS copy, and holds the code
both scripts use to make the copy, so a downloaded UE4SS and a bundled one are the same files. It leaves out logs, crash dumps, object and
header dumps (`CXXHeaderDump\`, `UE4SS_SDK_Backends\`, `UE4SS_ObjectDump.txt`), `mods.txt.bak`, and every mod that is
not one of UE4SS's standard ones (`DomesdayBridge` is installed from the scripts; `RetinueProbe` is personal);
`mods.txt` keeps the standard mods' on/off states and drops the other lines.

UE4SS settings that matter here (kept as UE4SS ships them; `game\installer\make-release.ps1` warns if one differs):

| Setting | Value | Why it matters |
|---|---|---|
| `General.EnableHotReloadSystem` | 0 | Ctrl+R would reload every Lua mod at once; the mod reloads its own parts itself |
| `General.bUseUObjectArrayCache` | false | the shipped choice; the file's comment says it helps against crashes at start |
| `General.DefaultExecuteInGameThreadMethod` | EngineTick | the mod's work runs on the game thread once per frame |
| `Debug.ConsoleEnabled`, `GuiConsoleEnabled` | 0 | no extra UE4SS windows beside the game |
| `Hooks.HookProcessInternal`, `HookProcessLocalScriptFunction`, `HookUObjectProcessEvent` | 1 | `RegisterHook` on Blueprint and native functions (pop-ups, retinue screen, letters, save hook, Labor Speed) |
| `Hooks.HookEngineTick` | 1 | `ExecuteInGameThread` |
| `CrashDump.EnableDumping` | 1 | a small dump in `ue4ss\` if the game crashes inside UE4SS |

## What the installer does, in order

`Install.cmd` starts `game\installer\install.ps1`. Nothing is changed before step 3.

1. **It finds the game**: the running game, then Steam, Epic Games and GOG. When it is not found and there is a
   screen to ask on, a Windows folder window opens, with one example path per store in the installer's window and
   in the folder window. With `-Yes`, or when it was started by another program, no window opens: it stops and
   says how to name the folder. A folder inside the game's folder, or the one just above it, is understood too.
   The Xbox PC Game Pass copy (`Content\ManorLords\Binaries\WinGDK\ManorLords-WinGDK-Shipping.exe`) is recognised
   and refused in plain words: nothing has been tried on that layout, so nothing is put into it.
2. **It says what it found**, in one block: the game's folder and store, UE4SS (in the game or not, which build),
   the mod (installed or not, which version, switched on or off). Each line has a mark: `[ok]`, `[--]` (not
   there), `[!!]` (there, but worth a look).
3. **It asks its one question** (only when the game has no UE4SS), then works: UE4SS, the mod's scripts, the
   plugins, the native helper's sources (without a word: that service is off by default; no `.dll` or `.exe` is
   ever copied, and nothing is built), the mod's line in `mods.txt`.
4. **It ends with** "Masterwork is installed.", one warning about mod managers, and "What to do next".

**The spare copy.** A mod manager that reinstalls UE4SS, or starts the game "without mods", empties the whole
`ue4ss` folder, and the mod's settings and records are in it. So the mod keeps a second copy of them outside the
game's folder, in `%LOCALAPPDATA%\ManorLords\Saved\Domesday\` (beside the game's `SaveGames`, never inside it):
`settings.lua`, the record files under their own names (from the mod's `data\`), `saves\*.lua` (from
`data\saves\`), `plugins.txt` (from `plugins\plugins.txt`), `mirror.lua` (the mod's stamp, with a line
`mark = "<text>"`, the pairing mark) and `README.txt`. The live side of the mark is `data\mirror_mark.txt` in the
mod's folder. The game side writes the copy; the installer's part is this:

- It makes the folder, `saves\` in it and `README.txt` (the game side never makes folders, so without an install
  there is no spare copy). One line in its output, and only when the folder is new.
- It brings the copy back when the spare copy has a stamp (`mirror.lua`) and the mod's folder in the game holds no
  settings: no `data\settings.lua` and neither of its banks `settings.bankA.lua` / `settings.bankB.lua` (where
  the mod has kept its settings since 2026-12-13). The block "This is what I found" says so first. Then
  `settings.lua` and the record files go into `data\`, `saves\*` into `data\saves\`, `plugins.txt` to
  `plugins\plugins.txt` (this version's new lines are then added to it as usual), and the mark, read from
  `mirror.lua` as text, is written to `data\mirror_mark.txt` (the mark and a line end, as the mod writes it; letters
  and digits only, as the mod accepts). `templates.lua` (the Mods page's own templates) goes to
  `plugins\templates.lua`. The mod writes each file as `<name>.tmp` first and renames, so a hard stop can leave
  only the `.tmp`: where `<name>` is missing (or empty, or holds NUL bytes) and `<name>.tmp` is whole, the
  `.tmp` comes back under the plain name, `mirror.lua.tmp` as the stamp included, and the outcome line says so;
  a file that is empty or damaged in both forms is not brought back and is named. A file that is there,
  or whose two banks are there, is never written over. Program files in that folder (`.dll`, `.exe`, `.cmd` and
  the like) are never brought into the game's folder. One outcome line; when a copy fails half-way, it says which
  files came back and which did not, and the mark is not written.
- `Uninstall.cmd` keeps the spare copy and says where it is. `-RemoveRecords` removes it with `data\`. A folder
  that holds nothing but the note goes with a plain uninstall.
- `-MirrorDir "<folder>"` names another folder (tests, odd set-ups).

What it writes into the mod's folder besides the mod: `installed-version.txt`, its own record of the version it
put in and of the files it put into `native\`. The next run reads it for step 2, and removes a file of
`native\` that the new version no longer has. `Uninstall.cmd` removes it.

The player's `plugins\plugins.txt` (which parts are on) is never overwritten by an update, and an uninstall keeps
it whenever it differs from the one the installer made. `data\` is never touched. Only
`Uninstall.cmd -RemoveRecords` takes both out, and `-Yes` never implies that switch.

`game\installer\copy-logs.cmd` (it runs `install.ps1 -CopyLogs`) changes nothing in the game. It puts on the
clipboard: the first 12 and the last 150 lines of `UE4SS.log`, the mod's own lines in that log (the last 150),
and the ends of the mod's `io\mod_errors.txt`, `compat_log.txt` and `native_log.txt`, with the Windows user name
taken out and the whole kept under 60,000 characters so that it fits one bug report.

Options (after `Install.cmd`): `-WhatIf` (show, change nothing, download nothing), `-Yes` (agree to every
question), `-GameDir "<folder>"` (only if the game is not found), `-UE4SSZip "<file>"` (the UE4SS release zip, if
you downloaded it yourself; nothing is downloaded then). After `Uninstall.cmd`: `-WhatIf`, `-Yes`, `-GameDir`,
`-KeepUE4SS`, `-RemoveRecords`, `-MirrorDir`. After `copy-logs.cmd`: `-WhatIf`, `-GameDir`, `-LogsOut "<file>"` (a file
instead of the clipboard). `-NoSearch` is for tests: the installer then behaves as on a PC where no game is found.

**`enabled.txt` is not shipped** (looked into on 2026-12-13). UE4SS starts every mod folder that holds a file
`enabled.txt`, whatever `mods.txt` says (UE4SS's changelog, 2022-11-03; its guide calls the method "not
recommended because it does not allow load ordering and bypasses mods.txt"). With that file in our folder, a
player who sets `DomesdayBridge : 0` in `mods.txt` would still get the mod, and the mod would start after the
listed ones in no defined order instead of above `Keybinds`, where the installer puts its line. What it would
buy: the mod keeps loading when another mod's packaged `mods.txt`, or a mod manager, replaces the list.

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

`editor\build.cmd` (and `game\installer\install.ps1 -WithEditor`) need only `csc.exe` from the .NET Framework 4.x, which every Windows 10/11 has at
`%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe` (C# 5 language level; no Visual Studio, no .NET SDK,
nothing to download). It references `System.dll`, `System.Core.dll`, `System.Drawing.dll` and
`System.Web.Extensions.dll` from the same Framework.

Since 2026-12-13 the installer installs the mod only, and what follows happens only with its temporary switch
`-WithEditor`. The installer builds when there is no `Domesday.exe`, with `-Build`, when the existing one is blocked, or (after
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
(`editor\src\Kraken.cs`, written from `research\kraken_format_spec.md` without seeing any other decoder) and, with no
Oodle library present, writes saves as stored (uncompressed) Kraken blocks, which the game loads and recompresses
on its next save. If an `oo2core_*_win64.dll` happens to be found, it is used to write compressed saves.

## The editor and the mod as one install

- The editor's switch "Start with the game" (and `game\installer\install.ps1 -WithEditor`) writes
  `editor_location.txt` into the installed mod with the absolute paths of `editor\Domesday.exe` and, in
  `editor\with-game\`, `editor-with-game.ps1` and `editor-launcher.ps1`, so nothing is tied to one user's paths.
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

## Kept from the retired README_REPO.md

`README_REPO.md` was a draft readme for the two halves as one product. It was retired on 2026-12-13: the front
page (`.github\README.md`) is the mod's readme, `editor\README.md` is the editor's, and a release file carries
`READ ME FIRST.txt`. What it said that is still true and is said nowhere else is kept here. The parts about the
editor belong in `editor\README.md` and move there when the guides are next gone through.

### What the two need

- Manor Lords on Windows 10 or 11 (tested with v0.8.117 on Steam; Epic and GOG copies are found too, untested).
- The mod: nothing else to install yourself. It runs in UE4SS (version 4.0.0, build 30afe5ff, MIT licence, see
  `docs\THIRD_PARTY.md`), which the installer puts in after one question. A UE4SS you already have is kept.
- The editor is built on your computer the first time you start it (`editor\Start Save Editor.cmd`), with the C#
  compiler that comes with Windows. It opens saves with its own built-in decoder (no Oodle library needed). Saves
  it writes are larger until the game next saves that slot, when the game compresses them again.

### Where to keep the folder, and what an install changes

- Keep the folder somewhere of your own, for example `Documents\Masterwork`. Not inside the game's folder (Steam
  replaces or removes it with the game), and not inside `%LOCALAPPDATA%\ManorLords` (Steam Cloud copies that
  folder around). The installer stops with a plain sentence in both cases.
- An install copies the mod into `ue4ss\Mods\DomesdayBridge` and switches it on in `ue4ss\Mods\mods.txt`.
- To update: replace the folder's files with the new version and run `Install.cmd` again. Your records and
  settings in the mod's `data\` folder are never touched.
- To remove: `Uninstall.cmd` takes the mod out of `mods.txt` and removes its scripts; your records stay in
  `ue4ss\Mods\DomesdayBridge\data` until you delete that folder. If the installer put UE4SS in, it asks whether
  to take UE4SS out too (and says which other mods would stop working).
- A download or clone of the repository has no UE4SS copy, so there the installer offers the download. The mod's
  release file brings its own copy (taken from the game where the mod was tested), and there nothing is downloaded.
  The download itself, its checks, and how to fetch the file by hand are in `docs\THIRD_PARTY.md` and on the front
  page.

### The editor's start-up window

With the mod installed and the editor's switch "Start with the game" on (its Game link panel), the mod opens a
window titled "Domesday" as the game starts: a title screen with the editor's address and what the mod adds (the
list is `editor\with-game\whats-in.txt`; edit it freely). It stays on top of the game while it counts down; when
the countdown runs out it closes, the editor starts in the background and runs until the game closes, and the game
has the keyboard back.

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

Behind the window: `editor\with-game\editor-launcher.ps1` (the window) starts
`editor\with-game\editor-with-game.ps1` (hidden),
which starts `Domesday.exe --no-browser` with no window, waits for the game to close, and then stops the editor it
started. It leaves alone an editor you started yourself, and it keeps the editor running while a save has unsaved
edits in it.

Settings of the mod's part "Editor at start-up" (`editor`). The draft said they are "on the editor's Mod page, or
in `ue4ss\Mods\DomesdayBridge\data\settings.lua` under `editor`"; since 2026-12-13 the game's own Settings screen,
tab Mods, shows the part's settings as well, and the store on disk is `data\settings.bankA.lua` and
`settings.bankB.lua`, which are not files to edit by hand.

| Setting | Default | |
|---|---|---|
| `ENABLED` | true | false: the game does not start the editor |
| `SHOW_WINDOW` | true | false: no start-up window; the editor starts hidden |
| `COUNTDOWN_SEC` | 0 | 0: the countdown shortens with each start; 1 to 60: always this many seconds |
| `RESTART_COUNTDOWN` | false | true: the next start counts down from 15 again (once each time it is switched on) |
| `OPEN_BROWSER` | false | true: the editor opens its page in your browser when it starts |
| `STOP_WITH_GAME` | true | false: the editor keeps running after the game closes |
| `EDITOR_EXE` | "" | the editor's exe, if not where `editor_location.txt` says |

You can always start the editor by hand with `editor\Start Save Editor.cmd`.

Still wanted for the editor's readme (the draft's TODO): one screenshot of the start-up window and one of the
editor's map.

### Smart App Control

Windows' Smart App Control stops programs it does not know yet, and Domesday.exe is unsigned. So the release
carries no ready-made `Domesday.exe`: the editor comes as source code, and `editor\Start Save Editor.cmd` builds
`Domesday.exe` on your own computer (a program built there carries no "downloaded from the internet" mark). If
Windows blocks it, the same file runs the same code inside PowerShell instead (`editor\run.ps1`; no new program file
is made). The mod works in the game without the editor. Smart App Control judges each new file afresh, and on the
developer's computer it let a rebuilt copy through after blocking one. Nothing here ever asks you to switch Smart
App Control off.

### Safety

- The editor writes a save to a new slot unless you tick "overwrite", and backs up a slot before overwriting it.
  Every write is read back and compared before it is kept.
- The editor listens on this computer only and refuses requests from other web pages.
- The mod changes no game files and writes only inside its own folder.
- The installer changes nothing in the game's folder but the mod's own folder, `mods.txt`, and (when you agree)
  UE4SS's files; `-WhatIf` shows every change first and downloads nothing.
- The installer downloads one file only, and only after you agree: the official UE4SS release. It accepts that file
  only when its size and SHA-256 are the ones written at the top of `game\installer\ue4ss-bundle.ps1`.
- Keep your own copy of saves you care about. The editor's known limits are listed in `editor\README.md`.

### For developers

- `game\BRIDGE_GUIDE.md`: how the mod is put together and how to run Lua in the live game.
- Editor: `editor\src\*.cs` (C# 5, built by `editor\build.cmd`), `editor\web\` (vanilla JS, no build step).
- `game\installer\ue4ss-bundle.ps1`: which UE4SS release the installer downloads and accepts (address, size,
  SHA-256), and the code `install.ps1` and `make-release.ps1` beside it share to make a UE4SS copy ready. The
  steps for moving to a newer UE4SS are written at its top.

### Licence

MIT, see `LICENSE`. UE4SS is MIT licensed by its authors; the mod's release file carries a copy with its licence
(`docs\THIRD_PARTY.md`), the repository does not. The Oodle runtime is not included and must not be.
Manor Lords and its content belong to its owners; this repository contains none of the game's files, text or
pictures.
