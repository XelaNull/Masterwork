# Domesday: code attribution

> **Note, 2026-12-13: the paths below are as read on 2026-11-30.** This audit was left as it was written, and
> the files it names have moved since. Where it says `src\`, `web\`, `build.cmd`, `run.ps1`, `README.md` or
> `Start Domesday.cmd`, look in `editor\` (the start file is now `editor\Start Save Editor.cmd`). Where it says
> `game\tools\editor-launcher.ps1`, `editor-with-game.ps1` or `whats-in.txt`, look in `editor\with-game\`. Where it
> says `install.ps1`, `uninstall.ps1` or `make-release.ps1` at the top, look in `game\installer\`. This file,
> `PLATFORM.md`, `REPO_LAYOUT.md` and `THIRD_PARTY.md` are in `docs\`; `README_REPO.md` is retired (its content is
> in `docs\REPO_LAYOUT.md`). Line numbers have drifted as well. The layout of today is in `docs\REPO_LAYOUT.md`.

Written 2026-11-30 by a read-only audit. Every source file was read in full by one of twelve readers. Each reader had whole files and reported exact line ranges. No project file other than this one was changed, and nothing was run in the game.

**What it covers:**
- the DomesdayBridge Lua mod: `main.lua`, `commands.lua`, `compat.lua`, the 16 `mod_*.lua` modules and `modules.txt` (19 modules since 2026-12-01: see the update note below);
- the tools: `game\tools\*`, `install.ps1`, `uninstall.ps1`, the `.cmd` files and `.gitignore`;
- the editor: `src\*.cs` and `web\*`.

`data\`, `backups\`, `lib\` and the built exe are not source and are not covered.

**The code wins.** `MASTER_FEATURES.md`, `PLAYER_GUIDE.md`, `MASTER_PLAN.md` and `BRIDGE_GUIDE.md` were used as guides only. Where they disagree with the code, section 3.3 says so.

**Line numbers** are as read on 2026-11-30, evening. Files marked **IN FLIGHT** were being edited by other helpers during the audit, so their numbers will drift (see section 5).

**Update of 2026-12-01** (docs pass, read-only on the code): register entries F-21 to F-26, I-25 and the changed B-01, I-10, I-16, I-17 and I-21; new maps for `mod_weather.lua`, `mod_villager.lua`, `mod_companies.lua` (group A13) and `src\Kraken.cs` (group A9); `mod_popups.lua`, `mod_editor.lua`, `game\tools\editor-launcher.ps1`, `whats-in.txt` and `src\Oodle.cs` mapped again. Those line numbers are as read on 2026-12-01, morning. Section 5 lists what is still to re-check.

**Contents**
1. Feature and fix register
2. File-by-file map
3. Unattributed code: 3.1 the biggest items, 3.2 bugs noticed in passing, 3.3 stale documents, 3.4 the full per-file lists
4. Player-facing list for the start-up window
5. In flight: re-check later
6. Summary

---

## 1. Feature and fix register

Status words:
- *live*: in the code and running;
- *live, unconfirmed*: in the code but not yet seen working in play;
- *report only*: reads the game and changes nothing;
- *being built*: no working code yet, or not wired up;
- *dev only*: used by developers, not by players.

### 1.1 F-01..F-26: features of the mod, in the game

| ID | Feature | Main code | Status |
|---|---|---|---|
| F-01 | Worker experience: earning. Points per person per trade; five ranks of 100; pace of learning; points for finished crafts; yard plots pay everyone living on them; a child gets a head start in a parent's trade | `mod_workshop_expertise.lua` | live, confirmed in play |
| F-02 | Worker experience: effects. Crafts take fewer strokes (up to 15%); faster walking at other workplaces (up to 12%); household workshops get inputs back; masters make extra items; up to 20% more yard produce | `mod_workshop_expertise.lua` | live. Whether the game itself reads the raised Labor Speed figure is still being measured. |
| F-03 | Worker experience: display. Rank line on the building panel; Labor Speed and Efficiency figures raised; "Rank" rows in the pop-ups; on the People tab, the rank word, time in the trade and a summary row | `mod_workshop_expertise.lua`, also `web\mod.js` (Workers block) | live, confirmed in play |
| F-04 | Farmhouse own fields. Pick fields with a small work area; the work area is kept on own fields; rotation between groups; safety valve | `mod_farm_fields.lua` | live. Ploughing and sowing confirmed; harvest unconfirmed. |
| F-05 | Farmhouse own fields: display. "Own fields: 3 of 9" and the People-tab "Own fields" row | `mod_farm_fields.lua` | live |
| F-06 | Hunting and fishing rest. A camp or hut pauses at a floor set by rank and resumes after recovery; a hard minimum; a Herd/Pond row on the People tab | `mod_stewardship.lua`, with rank and the row from `mod_workshop_expertise.lua` | live, confirmed in play |
| F-07 | Ox driving skill. Plough-days; a novice's ox balks; experts' and masters' oxen walk faster; "Apprentice ox driver" on the People tab | `mod_animal_handling.lua`, with the row from `mod_workshop_expertise.lua` | live, confirmed in play |
| F-08 | Retinue experience kept and used. A ledger by name; restored when the game resets it; attack and defence bonus; fallen men removed; the editor's hand-over; `Bridge.retinueGrant` | `commands.lua` | live, confirmed in play. The effect in battle has not been measured. |
| F-09 | Retainer quirk effects: 30 of the 53 quirks change stats, capped at ±10% | `mod_quirks.lua` | live |
| F-10 | Soldier training: `meleeTraining` and `archeryTraining` grow and give a bonus; a side file restores them | `mod_training.lua` | live |
| F-11 | Service records. Each man's record; battle detection; foes fallen in his battles; quirk changes by service; breaking read from the squad's fleeing state; namesakes kept apart | `mod_service_record.lua` | live. Breaking is unconfirmed (no real rout seen). |
| F-12 | Retinue skill tree. Four tiers; one choice per tier, kept per map and region; effects through the shared applier; locked during a fight; Ctrl+M and Ctrl+N | `mod_retinue_skills.lua` | live, confirmed in play |
| F-13 | Retinue screen rewrite. Heading rank, bar, "Defeated foes" lines, slot opacity, tooltips, click to choose; the game's texts restored when switched off | `mod_retinue_ui.lua` | live, confirmed in play |
| F-14 | Diplomacy: lords read and answer letters and write first. Each lord has a character; the player has a good name; the history between you counts | `mod_diplomacy.lua` | live, confirmed in play. Off on a fresh install. |
| F-15 | Diplomacy: new paragraphs and answers. 14 topics and 15 answers; haggling; gifts, feasts, loans, voice at court, oaths, marriage tie; surety; rules at war | `mod_diplomacy.lua` | live. The notes under the paragraphs are unconfirmed. |
| F-16 | Diplomacy: silence has a cost. Lapses after 45 days, and unanswered courtesies cool a lord | `mod_diplomacy.lua` | live, unconfirmed |
| F-17 | Village events. A deck of 32 raised through the game's quest director; two answers each; amounts scaled to the settlement; gambles; goods; can-pay checks | `mod_events.lua` | live. Off on a fresh install. |
| F-18 | Village events: an event left 30 days is settled by silence; unopened news is put away after 15 days | `mod_events.lua`; the scroll is hidden by `mod_popups.lua` | live, unconfirmed |
| F-19 | Unfinished buildings report: Firewood Cart, Food Cart, Dyer's Workshop. The path that would unhide one stays dormant. | `mod_buildings_wip.lua` | report only |
| F-20 | Other unfinished systems report: tier-3 armour, WIP and hidden policies, hidden squad skills | `mod_frontier.lua` | report only |
| F-21 | Extreme weather. Off / Harsh / Brutal / Extreme (1.5, 3.5, 7 calamities a year; caps 1/2/5 buildings, 1/3/8 deaths, 1/2/4 fields, 10/20/40% of a store; grace 365/180/30 days); seven calamities (thunderstorm, hail, gale, flood, drought and wildfire, great frost, late frost); years of wrath (Great Rains, Year Without a Summer, Long Winter, Burning Summer); omens, arrivals and tolls naming the dead through the events' news lane; game log lines; outdoor work paused, walking pace held, spoilage, sky and drought held and put back; the game's Weather Events raised at brutal and extreme. Each never-run lever waits for its test step (`weather_step`, recorded in `data\weather_proven.lua`) | `mod_weather.lua` (in `modules.txt`; compat contract `weather`; Mod page card `weather`) | live, unconfirmed: no calamity has raged in play. Proven 2026-11-30: LOGWORDS, LOG, SPOIL, GAME_SETTING, SKY, DROUGHT, THUNDER, COLLAPSE, DEATH (plus PAUSE, PACE, WINDFALL from the start); not yet: STORES, SHELTER, FIRE, DEMOLISH, CROPS |
| F-22 | Weather aftermath: five village events only a calamity brings (Burned out, A petition to the Crown, Without a roof, Bury the dead, Salvage), at most two per calamity within 60 days; each lord's letter once within 40 days (aid, sympathy, a request to borrow, mockery) | `mod_events.lua` (`Bridge.eventsCalamity`, the `wx_*` deck entries, `Bridge.eventsTell` and the weather lane); `mod_diplomacy.lua` (`Bridge.diplomacyCalamity`, the calamity branch of the lords' own letters, `w_condole`/`w_gloat` lines); called from `mod_weather.lua` `aftermath` | live, unconfirmed |
| F-23 | Villager card: magnifying-glass click (or Ctrl+K) opens a card (family, trade and rank, home, task, wants, time in the village, "Today:" while followed, a spoken line); the game's camera follow; a "Stop following <name>" game button (`menuButton_C`) at the bottom centre; the card closes when the follow ends | `mod_villager.lua` | live, off on a fresh install (`CARD_ENABLED`, `FOLLOW_ENABLED`, `STOP_ENABLED` false, `CLICK_SOURCE` "none"); on in the developer's `settings.lua` and used in play. Voice and floating line: not stepped. No catalogue card, no compat contract |
| F-24 | Villager life journal: per person and per town, from the game's families, the weather and the village events' log | `mod_villager.lua` (records `villager.lua`) | live (reads only) |
| F-25 | Travelling companies: watching and memory. The month's mercenary offer as bands camped until the month turns; per company visits, hires, months paid, fights, losses, how service ended, other lords; regard −50..50 | `mod_companies.lua` (records `companies.lua`; compat contract `companies`; Mod page card `companies`) | live, watch-only (`BUILD_ROWS`, `RAISE` false) |
| F-26 | Travelling companies: messages (arrival, warning, departure, service ended), trade, camp followers, camp life, rebate, lords' offence, good-name loss | `mod_companies.lua` | being built: written and run in the `companies_dry` sandbox, off by default, never raised in play; `take_goods` and the other native levers untested (`companies_step`) |

### 1.2 B-01..B-12: fixes to the game's own gaps and bugs

| ID | The game's gap or bug | Fixed by | Status |
|---|---|---|---|
| B-01 | "Royal Tax increased" is an empty black box that returns every time the tax rises | `mod_popups.lua`: gives it words and the amount, shows it at most once in 180 days, accepts it for you in between; since 2026-12-01 `sweepPopups` (every tick) also handles a pop-up the `Construct` hook missed, so the first message of a game run is caught | live, confirmed in play. The sweep is live and not yet seen catching a first message. |
| B-02 | Other messages with no picture show a black box | `mod_popups.lua`: collapses the picture when the type is not a `DT_Popups` row | live, confirmed in play |
| B-03 | "A New Message" scrolls stack in the corner with their numbers drawn over each other | `mod_popups.lua` `tidyScrolls`: one scroll carries the count. A scroll whose event was settled by silence is removed, using `Bridge.eventScrollStale` from `mod_events.lua`. | live. A pile of 3 or more has not been seen in play. |
| B-04 | The letter screen's "Current relations" row is left empty or collapsed | `mod_diplomacy.lua` 1306-1397: friendship, a word for it, and a tooltip | live, unconfirmed |
| B-05 | Road removal needs ALT, which cannot be rebound | `mod_keys.lua`: a second key (B by default) is bound to the game's own `Alt`/`AltAxis` and repairs itself | live, confirmed in play |
| B-06 | AI lords never read the player's letters | F-14 and F-15 | live |
| B-07 | Retinue experience is neither kept across a load nor used | F-08 | live |
| B-08 | The retinue screen's skill tree is hollow: "sum / 1,000" and padlocked buttons with nothing behind them | F-12 and F-13 | live |
| B-09 | Quirks are flavour text only | F-09 | live |
| B-10 | `meleeTraining` and `archeryTraining` never move | F-10 | live |
| B-11 | Kills and "Defeated foes" are not counted per man | F-11 counts foes fallen in his battles; F-13 says so on screen. The game's `killTimes` is always empty, so the squad-kill line was dropped. | live (partly: per battle, not per man) |
| B-12 | Hunting and fishing work a herd or pond to exhaustion, and a herd at zero is gone for good | F-06 | live |

### 1.3 I-01..I-25: infrastructure

| ID | Piece | Main code | Status |
|---|---|---|---|
| I-01 | Bridge loop and request channel: heartbeat; `io\inbox.lua` answered in `out_<id>.txt`; periodic call; hot reload of `commands.lua`; log and file helpers | `main.lua`; `commands.lua` `Bridge.json`, `statusExtra` | live |
| I-02 | Module loader: `modules.txt`; reload on file change; tick every 3 s; `io\mod_errors.txt`; `Bridge.startTask` | `commands.lua` | live |
| I-03 | Settings: `data\settings.lua`; CONFIG defaults with a type check; `settings_list`, `settings_set`, `settings_reset` | `commands.lua`; `Bridge.applySettings` in every module | live |
| I-04 | Records that follow the save: save hook, stamp, match on load, parked copies, legacy copy, index, `log.txt`; each module's `records = {files, flush, reload}` | `commands.lua`; the `records` blocks of 12 modules | live, confirmed for save, quit and reload |
| I-05 | Shared stat applier `Bridge.setStatMod`: caps each stat, never stacks | `commands.lua`; used by quirks, retinue_skills, training and the core ledger | live |
| I-06 | Shared game helpers: `retinueUnits`, `playerPawn`, `levelName`, `world`, `json`, `featureOn`, `xpBonus` | `commands.lua` (and many copies in modules: see 3.1) | live |
| I-07 | Compatibility checks against game updates: a contract per feature; a feature is switched off with a reason; a module is paused after 5 tick errors; `compat_status`, `compat_resume`, `compat_recheck`; game version kept in `data\game_version.lua`. **This is the only "update check" in the project.** Nothing checks for a newer version of the mod itself. | `compat.lua`; `commands.lua` 1267-1477 and `periodicBody`; `web\mod.js` "Game updates" | live |
| I-08 | Status reporting: `overview` gathers every `*_status`, `retinue` and `settings_list`; each module has its own `*_status` | `commands.lua`; every module | live |
| I-09 | The editor starts hidden with the game and stops with it, unless there are unsaved edits | `mod_editor.lua`, `game\tools\editor-with-game.ps1`, `editor_location.txt` written by `install.ps1` | live |
| I-10 | Installer: finds the game (running game, Steam, Epic, GOG); when the game has no UE4SS, explains, asks and copies the tested UE4SS 4.0.0 (`30afe5ff`) bundled in the release folder, recording it in `ue4ss\domesday-installed-ue4ss.txt`; copies the scripts and `modules.txt`; switches the mod on; builds `Domesday.exe` from `src\` with Windows' `csc.exe` and checks it runs (`--port selftest`); writes `editor_location.txt` with `exe`, `watcher` and `launcher`; `-WhatIf`, `-Yes`, `-Build`, `-NoEditor`, `-Uninstall`, `-KeepUE4SS` | `install.ps1`, `Install.cmd` | live (rewritten on 2026-11-30/12-01: 585 lines, not re-mapped, see section 5) |
| I-11 | Uninstaller (keeps the player's records) | `uninstall.ps1` | live |
| I-12 | Builds `Domesday.exe` with the C# compiler that ships with Windows | `build.cmd` | live |
| I-13 | Manual editor launcher: builds if needed, opens the browser | `Start Domesday.cmd` | live |
| I-14 | Repository hygiene | `.gitignore` | live |
| I-15 | Worker-experience ledger migrations: family points divided among members, worked days filled in, the `before_rescale` backup, building seeds handed over, the famLost set-aside | `mod_workshop_expertise.lua` | live, but spent: the current data needs none of it |
| I-16 | Start-up window: a Windows Forms title screen as the game starts (banner and list from `whats-in.txt`, the editor's address, a countdown of 15, 12, 10, 8, then 6 s counted in `data\editor_starts.lua`; Close / Open editor (O) / Don't start the editor (Esc); any key or click stops the countdown), then the watcher (I-09) | `game\tools\editor-launcher.ps1`, `game\tools\whats-in.txt`; started by `mod_editor.lua` `launch` (`SHOW_WINDOW`, `COUNTDOWN_SEC`, `RESTART_COUNTDOWN`) | live in the code, tested outside the game with `-Test*`; waits for the installer (no `editor_location.txt` in this machine's installed mod yet) |
| I-17 | Release packaging: `make-release.ps1` assembles `dist\Domesday\` with the tested UE4SS copied from the game, the editor as source, `{version}` filled into `whats-in.txt` | `make-release.ps1` (216 lines; exists since 2026-11-30, not mapped); `install.ps1` also looks in `mod\` / `tools\` | live (not mapped) |
| I-20 | Editor HTTP server: static files, API routing, JSON writer | `src\Program.cs`, `Server.cs`, `Json.cs` | live |
| I-21 | Save codec: Oodle (de)compression and GVAS read/write. Since 2026-12-01 `Oodle.Init` succeeds without a DLL: mode `auto` reads with the DLL when found, else with I-25; writes with the DLL when found, else stored blocks; `--decoder` / `DOMESDAY_DECODER` | `src\Oodle.cs`, `Gvas.cs` | live |
| I-22 | Edit session and transactions: open, Begin/Commit/Abort, dirty state | `src\Session.cs` and the other `partial class Session` files | live |
| I-23 | Editor UI framework: page rail, toasts, modal, tooltips, menus, keyboard | `web\core.js`, `ui.js`, `icons.js`, `app.js`, `index.html`, `style.css` | live |
| I-24 | Editor-to-game link: finds the game, installs the bridge, runs a bridge command, follows jobs; the link pill | `src\GameLink.cs`, `web\gamelink.js` | live. Its installer is weaker than `install.ps1`, and it skips `modules.txt` (see 3.2). |
| I-25 | Managed Kraken decoder: reads any Kraken stream (clean room, from `research\kraken_format_spec.md` and `research\kraken_vectors`; bounds-checked, bad input throws `InvalidDataException`); `CompressStored` writes stored 256 KiB blocks byte-identical to Oodle's level None. Decodes the three test saves byte for byte as the DLL does, 35-47 ms for 11-28 MB | `src\Kraken.cs`, used by `src\Oodle.cs` | live in `Domesday.exe` of 2026-12-01. A stored-block save has not yet been loaded by the game |

### 1.4 F-50..F-71: features of the editor

| ID | Feature | Main code | Status |
|---|---|---|---|
| F-50 | Save library: list saves with pictures, filter, open, reveal the folder | `Foundry.cs` (`Library`), `views.js`, `Server.cs` | live |
| F-51 | Save to game: a checked write to a new slot, or an overwrite with a backup; a thumbnail from the map; date options | `Foundry.cs` `Export`, `dialogs.js`, `atlas-render.js` | live |
| F-52 | Undo, redo and a change journal kept beside each save | `Session.cs`, `core.js`, `dialogs.js` | live |
| F-53 | Ledger: browse the raw data tree, search, edit values, list operations, field guide | `Session.cs`, `views.js`, `core.js`; `/api/schema` | live |
| F-54 | Atlas map view: pan and zoom, bases, layers, status bar, ruler, inspector | `atlas*.js` | live |
| F-55 | Resource nodes: move, swap, crown, stock, copy, delete, add (copied from another save if needed), resize a pond | `World.cs`, `atlas-input.js`, `atlas-inspector.js` | live |
| F-56 | Buildings: move, delete, goods inside | `World.cs`, `atlas-*` | live |
| F-57 | Regions: strengths, rename, approval and wealth values | `World.cs`, `realm.js`, `atlas-inspector.js` | live |
| F-58 | Calendar: set day, month and year, with optional elapsed-days shift | `World.cs` `SetDate`, `views.js` Rules page | live |
| F-59 | Soil: brush, make a region fertile or poor, sharper contrast, seeded soil roll with preview. Painting also overwrites the limits grid, which the UI never shows. | `Soil.cs`, `atlas-input.js`, `soilroll.js` | live |
| F-60 | Foundry: a new charter from a template; re-roll resource sites; compose the home region | `Foundry.cs`, `Server.cs` `/api/foundry`, `/api/compose` | live |
| F-61 | Army: bandit camps, squads (move, delete, resize), loose herds, unit edits (name, training) | `Army.cs`, `realm.js`, `atlas-*` | live |
| F-62 | Retinue experience set in the editor, handed to the game through `data\retinue_xp.lua` | `Army.cs` `SetRetinueXp`, `realm.js`, `commands.lua` | live |
| F-63 | Map data from the game: the `survey` command photographs the map and records roads, rivers, borders and heights; import; tiles | `commands.lua` `survey`, `MapData.cs`, `mapdata.js`, `gamelink.js` | live |
| F-64 | Map notes and names: hand-traced roads, a screenshot underlay lined up on two landmarks, "Names for numbers" (`data\labels.json`) | `notes.js`, `dialogs.js`, `atlas-*`, `/api/mapnotes`, `/api/underlay`, `/api/labels` | live |
| F-65 | Placement check: live warnings for water, road and slope. The save self-check exists but nothing calls it. | `World.cs`/`Foundry.cs`, `mapdata.js`, `atlas-inspector.js` | live (self-check: dead) |
| F-66 | Realm and Survey pages: regions, lords (name, treasury, influence, King's favour), mercenaries, relations; the best field per crop | `realm.js`, `views.js`, `World.cs` | live |
| F-67 | Command palette (Ctrl K) | `dialogs.js` `palette`, `app.js` keydown | live |
| F-68 | Mod page: connection; tuning cards from the catalogue; "In the game right now" blocks; Records and saves; Game updates | `web\mod.js`, `web\modcatalog.js` | live |
| F-69 | Field check: drag a rectangle on the Atlas to get the average and worst fertility per crop and sowing advice | `atlas-inspector.js`, `atlas-input.js`, `atlas-render.js` | live |
| F-70 | Chronicle page: each lord's quests, offered quests, letters and claims | `views.js` | live |
| F-71 | Rules page: weather and timers, rules in force, difficulty presets, tutorials still to show | `views.js` | live |

### 1.5 D-01..D-08: developer and test tools

| ID | Tool | Where | Status |
|---|---|---|---|
| D-01 | `Invoke-Game`, `Sync-Bridge`, `Get-GameAlive` | `game\tools\game.ps1` | dev only |
| D-02 | Free-form Lua requests through the inbox (`P`, `G`) | `main.lua` `runRequest` | dev only (the channel itself is I-01) |
| D-03 | Module self-tests, dry runs and forcing commands with no caller in the UI | `animal_handling_debug`/`_selftest`, `service_record_selftest`/`_rehearsal`/`_revert`, `events_soon`/`_dry`, `diplomacy_dry`, `farm_fields_set`, `retinue_skills_choose`, `retinue_ui_refresh`, `workshop_tick_cost`, `workshop_own_strokes`, `editor_start`, `compat_resume`/`_recheck`, `status`; the `Bridge.sb` test path | dev only |
| D-04 | Leftover probes and diagnostics inside modules (listed one by one in 3.4) | various | dev only |
| D-05 | Service-record battle readings log: cohesion, morale, wavering and retreat ticks kept per battle to check the fleeing rule | `mod_service_record.lua` | dev only (shown raw under "Details") |
| D-06 | Editor command line: `Domesday.exe roundtrip` and `Domesday.exe schema` (which produced `data\schema_main.txt`) | `Program.cs` 28-72, `Schema.cs` | dev only |
| D-07 | Start-up window test switches `-TestKeys`, `-TestNoBrowser`, `-TestScreen`, `-TestHidden` | `editor-launcher.ps1` | dev only |
| D-08 | Test steps and dry runs of the new modules: `weather_step`, `weather_soon`, `weather_calm`, `weather_dry`; `villager_step`, `villager_card`, `villager_journal`; `companies_step`, `companies_dry`; `editor_countdown_reset` | `mod_weather.lua`, `mod_villager.lua`, `mod_companies.lua`, `mod_editor.lua` | dev only |

---

## 2. File-by-file map

Every row covers a contiguous line range, and the rows of a file cover all its lines. Groups follow the readers' split:
- A1: core
- A2-A7: mod modules and tools
- A8-A9: C# editor
- A10-A12: web UI
- A13: the modules added on 2026-11-30/12-01 (weather, villager, companies), mapped 2026-12-01

**IN FLIGHT** marks a file that was being edited during the audit.

### Map A1: bridge core (main.lua, commands.lua, compat.lua, modules.txt)

#### `game\DomesdayBridge\Scripts\main.lua`
193 lines as read. The stable bridge loop: heartbeat, inbox requests, coroutine jobs, periodic call, commands.lua hot reload.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-13 | header comment | I-01 | STALE: says it "advances long jobs (map survey, image capture)"; the survey now runs as a step task in commands.lua (Bridge.startTask), not as a main.lua job |
| 14-15 | `FALLBACK_DIR` | I-01 | default Steam install path when the script path cannot be read |
| 16-40 | `readFile`, `writeFile`, `atomicWrite` | I-01 | exported as Bridge.readFile/writeFile/atomicWrite; used by core and 13 modules |
| 41-51 | `findDir`, `DIR` | I-01 | |
| 52-67 | `Bridge` table | I-01, D-02 | fields: version (I-01, heartbeat + `status`), dir/io/data (I-01), G (shared state + D-02 inbox scratch), jobs/jobState (vestigial, see 88-116), commands (I-01), periodic (placeholder, set by commands.lua), readFile/writeFile/atomicWrite (I-01), startedAt (**unused anywhere**) |
| 68-71 | `Bridge.log` | I-01 | |
| 72-87 | `Bridge.loadCommands` | I-01 | hot reload of commands.lua when its text changes |
| 88-92 | `Bridge.startJob` | I-01 | **dead: never called anywhere** (coroutine jobs replaced by Bridge.startTask because UE4SS calls fail inside coroutines) |
| 93-98 | `Bridge.progress` | I-01, F-63 | writes io/job_<name>.txt; used by survey + task runner; read by GameLink.cs /api/game/job |
| 99-117 | `stepJobs` | I-01 | walks Bridge.jobs, which is always empty (nothing calls startJob) - vestigial |
| 118-142 | `runRequest` | I-01, D-02 | inbox.lua -> out_<id>.txt; P() and G environment for free-form Lua probes; GameLink.cs wraps every command as `return Bridge.json(Bridge.commands[cmd](args))` |
| 143-156 | `heartbeat` | I-01, I-24 | io/heartbeat.txt: time, version, level, jobs (always empty: lists Bridge.jobs, not Bridge.tasks), statusExtra |
| 157-161 | `INBOX`, tick state, first `loadCommands(true)` | I-01 | |
| 162-192 | `LoopAsync(250)` main loop | I-01, I-02 | inbox every 250 ms, heartbeat every 8 ticks (2 s), periodic every 12 ticks (3 s), busy guard 30 s |
| 193 | load log line | I-01 | |

#### `game\DomesdayBridge\Scripts\commands.lua`
1508 lines as read. The core: shared helpers, settings, overview/status, survey, step-task runner, retinue experience ledger, shared stat applier, module loader, records that follow the save, compatibility gate, periodic dispatch.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-4 | header, `UEHelpers` require | I-01 | |
| 5-11 | `valid` (local) | I-06 | not exported; copied in 11 modules + compat.lua |
| 12-15 | `Bridge.world` | I-06 | used only by levelName and survey (no module uses it) |
| 16-22 | `Bridge.str` | - | **dead: never called anywhere** |
| 23-27 | `Bridge.levelName` | I-06 | used by core + animal_handling, diplomacy, events, farm_fields, popups, retinue_skills, service_record, stewardship, training, workshop_expertise |
| 28-46 | `Bridge.playerPawn` | I-06 | used by animal_handling, diplomacy, farm_fields, stewardship, workshop_expertise. Not used by events/diplomacy own finders/popups (own lookups) |
| 47-76 | `esc`, `Bridge.json` | I-01, I-06 | every bridge command answer goes through it (GameLink.cs:140); survey files. No module calls it (mod_quirks:94 only mentions it, wrongly) |
| 77-80 | `Bridge.statusExtra` | I-01 | "commands 3" into heartbeat; shown raw under the link dialog's Technical details |
| 81-108 | settings: `SETTINGS_FILE`, `G.defaults`, `simpleValue`, `readSettings`, `Bridge.applySettings` | I-03 | every module calls applySettings (16 of 16 + core "retinue" + "compat") |
| 109-125 | command `settings_list` | I-03, I-08 | reached via `overview` (mod.js) |
| 126-147 | command `settings_set` | I-03, F-68 | called by mod.js:141 |
| 148-157 | command `settings_reset` | I-03, F-68 | called by mod.js:156 |
| 158-162 | `Bridge.reloadFeature` | I-03 | "retinue" reloads commands.lua; others clear modText -> loadModules. For "compat" it clears a modText entry that never existed (harmless; compat settings are re-read every pass anyway) |
| 163-179 | `Bridge.writeSettings` | I-03 | |
| 180-193 | command `overview` | I-08, F-68 | runs every `*_status`, `retinue`, `settings_list`; called by mod.js:121 |
| 194-200 | command `status` | D-02 | **no caller** in web/src/tools/docs; `overview`'s `_status$` does not match it |
| 201-256 | survey helpers `round`, `splinePoints`, `surveyRoads`, `surveyRivers` | F-63 | |
| 257-294 | step-task runner: `Bridge.tasks`, `Bridge.startTask`, guarded `LoopAsync(100)` | I-02 | used by survey and mod_retinue_ui (767-769, sets Bridge.tasks.retinue_ui directly) |
| 295-393 | command `survey` | F-63 | called by gamelink.js:90 with {tiles=4, px=2048}; args half/heightN/photos never sent by the editor (dev-only knobs). Phases setup/tiles/vectors/heights/write; writes data/survey/<level>/survey.json + capture.json + tile PNGs |
| 394-399 | retinue experience header comment | F-08, B-07 | |
| 400-413 | `BASE_XP`, `FULL_XP`, `MAX_BONUS`, `GAIN_SCALE` + settings "retinue" | F-08, I-03 | keys: FULL_XP (F-08, catalog), MAX_BONUS (F-08, catalog), GAIN_SCALE (F-08, catalog); all read, clamped. mod_retinue_ui CONFIG.fullXp duplicates FULL_XP by hand |
| 414-415 | `LEDGER` | F-08 | data/retinue_ledger.lua (also SB_CORE_FILES) |
| 416-457 | `retinueUnits` / `Bridge.retinueUnits` | I-06, F-08 | per-pass cache Bridge.G.retinueCache; used by events, frontier, quirks, retinue_skills, service_record, training |
| 458-463 | `Bridge.xpBonus` | F-08 | used by mod_retinue_ui (192-193) |
| 464-493 | `loadLedger` | F-08, I-04 | 474-486: one-time rescale of ledgers written before `gainScaled`; with GAIN_SCALE 1.0 it changes nothing but writes retinue_ledger.before_rescale.lua (legacy migration) |
| 494-506 | `saveLedger` | F-08 | |
| 507-532 | shared stat modifiers: `STAT_FIELDS`, `G.statMods`, `Bridge.setStatMod`, `Bridge.statModTotal` | I-05 | setStatMod used by quirks, retinue_skills, training (+ core "experience"); statModTotal core-only |
| 533-548 | `applyBonus` | I-05, F-08 | the single applier; registers the "experience" source then writes all sources |
| 549-560 | `Bridge.retinueGrant` | F-08, F-17 | used by mod_events (668-670) |
| 561-608 | `Bridge.retinueTick` part 1: setup, rescale flag, grant, editor override (data/retinue_xp.lua, slot-matched, moved to .applied) | F-08, F-62 | |
| 609-638 | `retinueTick` part 2: scan units, drop a fallen man's value | F-08 | |
| 639-674 | `retinueTick` part 3: restore after reset, gain scale, start at 5, grant, apply bonus, save, forget absent units | F-08, B-07, I-05 | |
| 675-688 | command `retinue` | F-08, I-08 | via overview (mod.js Retinue block) and realm.js:106 "Read from the game" |
| 689-720 | module loader: `Bridge.mods`, `G.modText`, `modError`, `Bridge.loadModules` | I-02 | io/mod_errors.txt. Never unloads a module removed from modules.txt |
| 721-748 | records header comment + `SB_*` constants, `SB` state | I-04 | |
| 749-807 | `sbValid`, `sbLog`, `sbFileCount`, `sbSer`, `sbLoad`, `sbId`, `sbFiles` | I-04 | sbSer is a local Lua serializer; 7 modules carry their own `ser` copies |
| 808-836 | `sbStamp` | I-04 | |
| 837-855 | `sbFit`, `sbIndex`, `sbWriteIndex` | I-04 | |
| 856-875 | `sbSaveFolder`, `sbFileSize`, `sbWriteLive` | I-04 | |
| 876-911 | `sbWriteSnapshot`, `sbFlush`, `sbReload`, `sbSameAsLive` | I-04 | sbReload also clears the core ledger cache (F-08) |
| 912-930 | `sbApply` | I-04 | |
| 931-965 | `sbMakeLegacy` | I-04 | one-time legacy copy for saves made before records followed the save |
| 966-979 | `sbWorldKey` | I-04 | duplicates the first branch of Bridge.playerPawn (without the controller fallback) |
| 980-1014 | `sbSave`, `Bridge.sbOnSave` | I-04 | Bridge.sbOnSave also used by dev tests (BRIDGE_GUIDE:112) |
| 1015-1149 | `SB_HOW`, `sbResolve` | I-04 | exact / nearest / kept / empty / legacy / adopted |
| 1150-1233 | `sbTick` | I-04 | registers the requestSaveFile hook once; makes data/saves via os.execute mkdir once; waits for people + calendar; 5-minute give-up |
| 1234-1261 | command `records_status` | I-04, I-08 | via overview (mod.js "Records and saves") |
| 1262-1266 | `Bridge.sb` | D-02 | console test handles; referenced only in BRIDGE_GUIDE:112 |
| 1267-1283 | compat header comment, `CP`, constants | I-07 | |
| 1284-1289 | `compatLog` | I-07 | io/compat_log.txt |
| 1290-1307 | `compatLib` | I-07 | loads compat.lua on change |
| 1308-1314 | `compatSettings` | I-07, I-03 | keys: CHECKS_ON (I-07), FORCE_ON_<feature> per non-reportOnly contract (I-07). No modcatalog card: shown as the auto "Compat" card under raw names |
| 1315-1343 | `compatVersion` | I-07 | data/game_version.lua |
| 1344-1348 | `compatReason` | I-07 | |
| 1349-1390 | `compatGate` | I-07 | paused/resume, due check within 10 ms budget, log changes |
| 1391-1399 | `compatTickFailed` | I-07 | pause after 5 errors |
| 1400-1410 | `compatContext` | I-07 | reads settings.lua via applySettings every 3 s pass |
| 1411-1418 | `Bridge.featureOn` | I-07 | used by diplomacy, events, farm_fields, popups, retinue_ui, workshop_expertise hooks |
| 1419-1463 | command `compat_status` | I-07, I-08 | via overview (mod.js "Game updates") |
| 1464-1471 | command `compat_resume` | I-07 | docs only (BRIDGE_GUIDE:119); no Mod page button |
| 1472-1477 | command `compat_recheck` | I-07 | docs only (BRIDGE_GUIDE:119); no Mod page button |
| 1478-1486 | `Bridge.periodic` | I-02, I-06 | fills/clears the per-pass retinue cache |
| 1487-1507 | `Bridge.periodicBody` | I-02, I-04, I-07, F-08 | loadModules -> sbTick (blocks while matching) -> compat gate -> retinueTick -> module ticks -> report-only contracts |
| 1508 | `Bridge.loadModules()` | I-02 | first load when commands.lua is run |

#### `game\DomesdayBridge\Scripts\compat.lua`
694 lines as read. Feature contracts and a read-only checker against game updates. **IN FLIGHT, re-check later.**

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-26 | header comment (contract format) | I-07 | |
| 27-28 | `M` | I-07 | `M.version` is never read |
| 29-36 | path constants `ML`, `DATA`, `TR`, `INV`, `UNIT`... | I-07 | |
| 37-38 | `LANGS` | I-07, F-14, F-17 | used by diplomacy + events contracts |
| 39-49 | `WORK_TASKS`, `FAMILY_ROLES` | I-07, F-01, F-02 | mirror of workshop_expertise numbers |
| 50-52 | `M.contracts = {}` | I-07 | |
| 53-69 | contract `retinue` | I-07, F-08, I-05, B-07 | core (no module file) |
| 70-83 | contract `records` (reportOnly) | I-07, I-04 | core (no module file) |
| 84-125 | contract `workshop_expertise` | I-07, F-01, F-02, F-03 | |
| 126-148 | contract `quirks` | I-07, F-09 | |
| 149-162 | contract `training` | I-07, F-10 | |
| 163-184 | contract `retinue_ui` | I-07, F-13 | |
| 185-207 | contract `buildings_wip` | I-07, F-19 | |
| 208-224 | contract `frontier` | I-07, F-20 | comment says "report only ... out of date" but no `reportOnly = true`: shows "switched off" + creates FORCE_ON_frontier, while its tick is empty |
| 225-245 | contract `stewardship` | I-07, F-06, B-12 | |
| 246-260 | contract `service_record` | I-07, F-11 | |
| 261-273 | contract `retinue_skills` | I-07, F-12 | |
| 274-298 | contract `animal_handling` | I-07, F-07 | |
| 299-315 | contract `popups` | I-07, B-01, B-02 | lacks questMessageElaborate_C (the B-03 scroll hooks) |
| 316-345 | contract `farm_fields` | I-07, F-04, F-05 | |
| 346-376 | contract `keys` | I-07, B-05 | custom check for the "Alt" action |
| 377-407 | contract `diplomacy` | I-07, F-14, F-15, F-16 | lacks letterCreator_C (the B-04 relations row hooks) |
| 408-445 | contract `events` | I-07, F-17, F-18 | |
| 446-460 | `valid`, `find`, `short`, `pkgOf` | I-07 | `valid` copies commands.lua's |
| 461-476 | `packageExists` | I-07 | asset registry: pending vs gone |
| 477-493 | `propsOf` | I-07 | |
| 494-512 | `hasPath` | I-07 | |
| 513-525 | `paramsOf`, `sortedKeys` | I-07 | |
| 526-647 | `checkSection` | I-07 | classes, structs, enums, tables, custom |
| 648-666 | `M.newPass`, `M.check` | I-07 | |
| 667-693 | `M.gameVersion` | I-07 | project version, Steam buildid, exe size |
| 694 | `return M` | I-07 | |

Contract coverage vs modules.txt: every module has a contract except `editor` (I-09; reads files only, acceptable). Extra contracts `retinue` and `records` are the core's own (legit). No contract names a missing module. Not yet covered: `weather` (F-21, being built, not in modules.txt).

#### `game\DomesdayBridge\Scripts\modules.txt`
16 lines as read. The list of modules the loader runs.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1 | workshop_expertise | I-02, F-01, F-02, F-03 | |
| 2 | quirks | I-02, F-09 | |
| 3 | training | I-02, F-10 | |
| 4 | retinue_ui | I-02, F-13 | |
| 5 | buildings_wip | I-02, F-19 | |
| 6 | frontier | I-02, F-20 | |
| 7 | stewardship | I-02, F-06 | |
| 8 | service_record | I-02, F-11 | |
| 9 | retinue_skills | I-02, F-12 | |
| 10 | animal_handling | I-02, F-07 | |
| 11 | popups | I-02, B-01, B-02, B-03 | |
| 12 | farm_fields | I-02, F-04, F-05 | |
| 13 | keys | I-02, B-05 | |
| 14 | diplomacy | I-02, F-14, F-15, F-16, B-04 | |
| 15 | events | I-02, F-17, F-18 | |
| 16 | editor | I-02, I-09 | |

All 16 files exist. mod_weather.lua (F-21) is not listed and does not exist yet.


### Map, group A2

#### `game\DomesdayBridge\Scripts\mod_workshop_expertise.lua`
2900 lines as read (the prompt said ~2780; the file has 2900, last written 2026-11-30 20:17). Worker experience per person per trade: earning, effects, building-panel / pop-up / People-tab display; also draws the People-tab rows of stewardship (Herd/Pond, F-06) and ox driving (F-07). It does NOT draw farm_fields' "Own fields" row (F-05): mod_farm_fields.lua adds that row itself, with its own mark "DomesdayFarmFields" (mod_farm_fields.lua:985, 1102). This file's "DomesdayRank" mark (2009) keeps the two apart.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-42 | header comment | F-01, F-02, F-03 | Lines 7-9: the "void" malt house. The live data file's `void` table is empty, and `voidGame` is never called (see 2579-2588). Lines 29-30: notes on the old family scale (I-15). |
| 43-54 | `CONFIG` switches | F-01, F-02, F-03 | ENABLE_ITEM_VALUES (F-01, set to false; read at 980; dormant; **no catalog entry**), ENABLE_SPEED_BONUS (F-02, catalog), ENABLE_WALK_BONUS (F-02, catalog), ENABLE_WORKED_DAYS (F-01, catalog), ENABLE_PEOPLE_TAB (F-03, catalog), ENABLE_FIGURES (F-03, catalog), ENABLE_ROWS (F-03, catalog) |
| 55-60 | `CONFIG` item-row values | F-01 (dormant) | EXPERTISE_MULTI_INPUT, EXPERTISE_ARMS, EXPERTISE_ITEM_MAX: read only by desiredItemValue, which only runs when ENABLE_ITEM_VALUES is true, so the values have no effect now. **No catalog entry.** ARMS_ITEMS (F-01: the arms craft factor). It is a table, so applySettings skips it and the player cannot change it. |
| 61-94 | `CONFIG` earning scale | F-01, I-15 | XP_RATE (catalog), POINTS_PER_WORKING_DAY (catalog), POINTS_PER_YARD_DAY (catalog), MAX_ACCRUAL_DAYS (**no catalog**), LOOK_EVERY_TICKS (performance, **no catalog**), POINTS_PER_WORKED_DAY (I-15 migration only, read at 566, **no catalog**), POINTS_PER_CRAFT (catalog), CRAFT_FACTOR_PLAIN (**no catalog**), CRAFT_FACTOR_MULTI_INPUT (catalog), CRAFT_FACTOR_ARMS (catalog), MAX_CRAFT_CREDIT (**no catalog**), OLD_SCALE_DIVISOR (I-15, **no catalog**) |
| 95-104 | `CONFIG` people and memory | F-01, F-02, F-03, I-15 | RECENT_WORK_DAYS (F-02/F-03, **no catalog**), HEAD_START_SHARE (catalog), HEAD_START_MAX (catalog), FORGET_PERSON_REAL_DAYS (**no catalog**), POINTS_PER_DAY (I-15 migration only, read at 566, **no catalog**), MAX_DAYS_PER_STEP (only feeds a plot's "years in business" on the status page, **no catalog**), FORGET_FAMILY_DAYS (**no catalog**) |
| 105-122 | `CONFIG` ranks and strokes/walk | F-01, F-02, D-03 | RANK_SIZE, EXPERTISE_CAP (**no catalog**), LABOR_POINTS_BY_RANK (table, cannot be set), MAX_STROKE_SHARE (catalog), MIN_STROKES (**no catalog**), CALIBRATION_CRAFTS (measurement, 0, **no catalog**), DOUBLE_COUNT_RATIO (measurement and safety stop, **no catalog**), WALK_BY_RANK (table, cannot be set), MAX_WALK_BONUS (catalog) |
| 123-136 | `CONFIG` household trades | F-02 | ENABLE_THRIFT, ENABLE_EXTRA_OUTPUT, ENABLE_YARD_BONUS (catalog), THRIFT_BY_RANK / YARD_BY_RANK (tables, cannot be set), EXTRA_OUTPUT_MASTER (catalog), MAX_HOUSEHOLD_SHARE (catalog), MAX_GIFTS_PER_SCAN (**no catalog**), MAX_PRODUCE_GAP_DAYS (**no catalog**). The comment at 134-136 is out of date: it says the 18 days between looks exceed the limit, but the limit is now 45. |
| 137-147 | `CONFIG` scheduling and panel | F-01, F-03, I-04 | SCAN_EVERY_TICKS, SCAN_BUDGET_MS, ITEM_RECHECK_TICKS, FORGET_AFTER_TICKS, SAVE_EVERY_SECONDS (all **no catalog**), PANEL_ENABLED (catalog), PANEL_MAX_CHARS (**no catalog**). Code reads every CONFIG key at least once. |
| 148 | `Bridge.applySettings` | I-03 | |
| 149-158 | TASK_CRAFTING, WALK_TASKS, RANK_NAMES, RANK_TITLES | F-01, F-02, F-03 | WALK_TASKS also decides what counts as "at work" for earning |
| 159-169 | `timeWords` | F-03 | time in the trade, People tab |
| 170 | FILE | F-01, I-04 | |
| 171-207 | state `S` (Bridge.G) | F-01, F-02, F-03 | Lines 177, 178, 181, 187, 192 and 196 only set fields of older versions to nil (leftover clean-up). |
| 208-210 | armsSet | F-01 | |
| 211-217 | `valid` | I-06 | copy of commands.lua:6 and of the same helper in about 10 other modules |
| 218-243 | rankOf, laborFor, walkFor, shareFrom, pct | F-01, F-02, F-03 | |
| 244-277 | `ser` (serialiser that yields in a coroutine) | I-04 | Same job as ser in animal_handling, farm_fields, stewardship and service_record; this one can yield partway through. |
| 278-289 | `readTable` | I-04 | |
| 290-312 | data layout comment, `levelNow` (cached map name) | F-01, I-06 | the comment still lists `points` and `famLost`, which nothing writes any more |
| 313-338 | `levelData` | F-01, I-04, D-03 | creates `points` and `famLost` (legacy) and `own` (the measurement) |
| 339-373 | FILE_HEAD, `flush` (whole write or write in pieces) | I-04 | `S.flushPiecesLast` is written and never read |
| 374-392 | `workName` (buildingStats isWork rows) | F-01 | |
| 393-403 | EXT_NAMES, `plotTrade` | F-01, F-02 | household trades |
| 404-424 | regionKey, famRec | F-01 | |
| 425-469 | people-ledger comment, personPts, personAdd (with head start) | F-01 | |
| 470-475 | personAtLeast | I-15 | only caller: the seed hand-over at 1362 |
| 476-537 | censusFamily: follow a rename or move, keys, forget people who are gone | F-01 | |
| 538-574 | censusFamily: one-time migrations (pm: family points to members ÷30; dm: days worked backfilled) | I-15 | runs once per family; every family in the live data has already run it |
| 575-646 | sharedNames, sameFamily, matchFamilies | F-01 | |
| 647-704 | resolveRegion: read families, roles, homes; match | F-01 | |
| 705-749 | resolveRegion: famLost set-aside and restore | I-15 (dead) | Its own comment (705-709) says nothing is set aside any more. The live data has `famLost = {}`. Effectively dead code. |
| 750-771 | resolveRegion: census of each family's people | F-01 | |
| 772-799 | `peopleOf` | F-02, F-03 | |
| 800-814 | `familiesOf` | F-01 | |
| 815-883 | `workplaceInfo` | F-02, F-03 | the lever (strokes, walk or yard) and the averages |
| 884-897 | `noteFigure` | F-03 | |
| 898-914 | `Bridge.workplaceRank` | F-06, F-03 | called by mod_stewardship.lua:354-361 |
| 915-930 | `Bridge.personRank` | D-04 | **never called anywhere** |
| 931-957 | `Bridge.familyRank` | D-04 | **never called anywhere** |
| 958-993 | desiredItemValue, applyItemValues | F-01 (dormant) | With ENABLE_ITEM_VALUES false this only writes the original values back. It runs every 100 ticks. |
| 994-1006 | pathOf, find | I-06 | copies of the same helpers in animal_handling, farm_fields and stewardship |
| 1007-1027 | `rosterHash` | F-01 | a reassignment brings the next look forward |
| 1028-1033 | comment on leftovers that were removed | F-01 | |
| 1034-1069 | household comment, `inputsOf` (item inputs and output amounts) | F-01, F-02 | |
| 1070-1107 | readProduced, newProduce | F-01, F-02 | production log |
| 1108-1142 | `householdProduce` | F-02 | inputs given back, extra item, yard produce |
| 1143-1150 | `craftFactor` | F-01 | |
| 1151-1189 | `creditCrafts` | F-01, I-08 | The `today` parameter is never used. S.acct feeds the pace shown on the status page. |
| 1190-1209 | scanBegin: start, main-menu reset | F-01 | |
| 1210-1220 | scanBegin: before_rescale backup, `_meta.rescale` | I-15 | |
| 1221-1276 | scanBegin: pawn, calendar, census of the player's regions, scanAcc | F-01 | |
| 1277-1333 | scanSlice: list buildings, budget, workplaceInfo | F-01, F-02, F-03 | |
| 1334-1348 | scanSlice: plot record (trade change) | F-02 | |
| 1349-1367 | scanSlice: building-seed hand-over | I-15 | The live data has no seed with `done = false`. New seeds are always created done. |
| 1368-1389 | scanSlice: crafts credited, household produce | F-01, F-02 | |
| 1390-1435 | scanSlice: figures, family titles, craft and work lists | F-02, F-03 | |
| 1436-1452 | scanSlice: `places` for the status command | I-08 | |
| 1453-1505 | `scanFinish` | F-01, F-03 | Line 1475 still walks D.points, which nothing writes (legacy). |
| 1506-1521 | `baseFigure` | F-03, F-02 | |
| 1522-1529 | `figuresLive` | F-03, D-02 | `S.figureOff` can only be set by a free-form Lua request |
| 1530-1543 | `onFigure` | F-03 | |
| 1544-1594 | recordOwn, ownComparison (does the game read the raised Labor Speed?) | D-03, F-02 | a measurement and a safety stop for the stroke cut, see unattr |
| 1595-1661 | `shortenCrafts` | F-02, F-01 | also records who starts a craft (credit) |
| 1662-1703 | `applyWalk` | F-02 | |
| 1704-1711 | `account` | I-08 | pace accounting for the status page |
| 1712-1769 | `personTick` | F-01, F-02, F-03 | earning, days in the trade, walking pace |
| 1770-1794 | `yardDay` | F-01 | |
| 1795-1799 | `familyTick` | F-01 | |
| 1800-1852 | `peoplePass` | F-01, F-02 | |
| 1853-1906 | tick: item rows, look slices, crafts | F-01, F-02 | |
| 1907-1911 | tick: ownComparison every 40 ticks | D-03, F-02 | |
| 1912-1939 | tick: roster check, calendar and engine clock | F-01 | |
| 1940-1980 | tick: day length, load detection, people pass, yards | F-01, F-02 | `S.dayLenTicks` is written and never read |
| 1981-1994 | tick: forget unit memory, flush | F-02, I-04 | |
| 1995-2038 | panel comment, class paths, PANEL_HOOKS, PS | F-03, F-06, F-07 | The `trk:*` hooks (2019-2021) only clear text written by an older version. |
| 2039-2054 | `rankLine` | F-03 | |
| 2055-2071 | `setLine` | F-03 | |
| 2072-2083 | `applyInventory` | F-03 | |
| 2084-2090 | `applyTracker` | D-04 | only removes what an older version wrote |
| 2091-2111 | `rowsFor` | F-03 | |
| 2112-2147 | innerText, isEntry, rowText, sameRows | F-03, F-06 | |
| 2148-2177 | `makeRow` | F-03, F-06 | |
| 2178-2217 | People-tab comment, RANK_WORD, `hotFamilyRow` | F-03 | also strips the PANEL_MARK text an older version wrote |
| 2218-2262 | isClass, `setTimeLabel` | F-03, F-07 | |
| 2263-2274 | `summaryRow` | F-03 | |
| 2275-2288 | LABEL_SEP, `stewardRow` | F-06, F-07 | LABEL_SEP is for the ox phrase |
| 2289-2378 | `syncPeopleTab` | F-03, F-06, F-07, D-03 | 2330-2339 ox phrase (F-07), 2351 ox drop when too wide, 2357 `S.testRows` (test-only), 2359-2361 stewardship row (F-06). PS.tabRoom, PS.tabWidestRow and PS.lastSteward are written and never read. |
| 2379-2399 | widgetsOf, syncPeopleTabs | F-03, I-06 | widgetsOf is a copy of the one at mod_farm_fields.lua:1129 |
| 2400-2459 | `syncTip` | F-03, D-03 | 2405-2412 clear text from an older version; 2417 `S.testRows` (test-only) |
| 2460-2471 | `syncTips` | F-03 | |
| 2472-2497 | `applyPanels` | F-03 | |
| 2498-2509 | `onPanelHook` | F-03 | |
| 2510-2569 | `registerPanelHooks` | F-03, I-07 | Bridge.featureOn switch |
| 2570-2578 | `panelTick` | F-03 | |
| 2579-2588 | `voidGame` | D-04 | only exported, never called by any command or file |
| 2589-2607 | records comment, `recordsFlush` | I-04 | |
| 2608-2633 | `recordsReload` | I-04 | |
| 2634-2660 | `Bridge.mods.workshop_expertise.tick` wrapper | I-02, F-01, D-03 | 2652-2658 `S.prof` profiler, read only by workshop_tick_cost. S.worstTickAt is never read. |
| 2661-2667 | exports | I-02, D-02 | applyPanels, onPanelHook and onFigure are used by the hooks. `hot` is used. The rest (workplaceInfo, voidGame, rankLine, rowsFor, matchFamilies, baseFigure, syncTip, makeRow, rowText, syncPeopleTab, summaryRow, censusFamily, personAdd, peopleOf, timeWords, setTimeLabel, peoplePass, rosterHash, stewardRow, config) are reached only by free-form probes (the comment at 2667 says so). |
| 2668-2670 | `records` declaration | I-04 | |
| 2671-2685 | `workshop_panel_status` | I-08 | Collected by overview (it matches `_status$`). It is also nested in workshop_expertise_status.panel, so the same data appears twice. |
| 2686-2699 | `workshop_tick_cost` | D-03 | **no caller** (no web, cs, ps1 or doc) |
| 2700-2719 | `workshop_own_strokes` | D-03, F-02 | **no caller**; MASTER_FEATURES.md:118 says "the module measures it at runtime" |
| 2720-2760 | `workshop_families_status` | I-08, F-01 | Collected by overview. mod.js shows it only as raw "Details" under Workers (owns /^workshop_/). `familiesGoneKept` is always 0. |
| 2761-2900 | `workshop_expertise_status` | I-08, F-01, F-02, F-03 | mod.js `workersBody` (main report of the Workers block); 2859-2865 rescale block (I-15) |


### Map A3

#### `game\DomesdayBridge\Scripts\mod_diplomacy.lua`
1703 lines as read. Diplomacy: lords read and answer the player's letters, write first, a good name, new letter paragraphs built into DT_Para and the translation tables, silence lapses, and the letter screen's "Current relations" row. **IN FLIGHT, re-check later.**

Split used below: **F-14** = answering / writing-first engine, lord character, good name, history, tick mail loop; **F-15** = paragraph and row building (TOPICS, REPLIES, DESCR, VOICE, DT_Para rows, translation words) and the per-topic answer rules; **F-16** = silence lapses and unanswered courtesies; **B-04** = relations-row hooks and tooltip; **B-06** = the game gap that F-14/F-15 close; **I-08** = status command; **D-03** = dry run.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-26 | header comment | F-14, F-15, B-06 | what the game has, what this adds, how rows are built (never grow a list) |
| 27-44 | `CONFIG` | F-14, F-15, F-16, B-04 | keys: ENABLED (F-14, master; read 1393), BUILD_ROWS (F-15; 1413), SEND (F-14; 1423), LORDS_WRITE (F-14; 1237), **PICK_WRITE (F-15; read 508; NO modcatalog.js entry, "All settings" only)**, COURIER_DAYS_MIN/MAX (F-14; 792, 1454), PACT_DAYS (F-15; 727, 861, 1086), LOAN_DAYS (F-15; 996), LOAN_INTEREST (F-15; 847, 996), WRITE_EVERY_DAYS (F-14; 1241), ANSWER_OLD_LETTERS (F-14; 1439), GIFT_STRENGTH (F-15; 964, 980), ANSWER_WITHIN_DAYS (F-16; 792, 1220, 1545), SHOW_RELATIONS (B-04; 1330, 1374). Every key is read; all but PICK_WRITE have a modcatalog entry |
| 45 | `Bridge.applySettings` | I-03 | |
| 46-49 | `FILE`, `S` state | I-04, F-14 | records file diplomacy.lua |
| 50-55 | template row names `T_PLAIN`, `T_AUTO`, `T_ASK`, `PENDING_TAG` | F-15 | T_PLAIN only used when PICK_WRITE=false |
| 56-79 | `TOPICS` (14 player paragraphs, gates) | F-15 | |
| 80-97 | `REPLIES` (15 player answers) | F-15 | |
| 98-129 | `DESCR` (notes under pickable paragraphs) | F-15 | |
| 130-140 | `VOICE` closing lines `m_*` | F-15 | open the player's answers |
| 141-234 | `VOICE` answer lines (greetings, compliment/insult/apology, gifts, oath, silver, news, feast, loans, warning, kin, renounce, ill/well) | F-14, F-15 | words rows (F-15) used by the answering engine (F-14). Former game-copied line "Thank you for your hearty welcome." has been reworded (line 142); no 5-word overlap with any of the 51 game lines in data\diplo_text.json |
| 235-251 | `VOICE` lord-writes-first lines (season, taunt, demand, offer_oath, ask_*, gift_thanked) | F-14 | |
| 252-260 | `VOICE` silence lines (`silence_noted`, `lapse_*`) and close | F-16 | |
| 261 | `rowName` | F-15 | |
| 262-270 | load-time row-name clash check | F-15, I-08 | result shown as rowError in diplomacy_status |
| 271-283 | small helpers `valid`, `clamp`, `round10`, `hash`, `unit`, `note`, `keyOf` | I-06, F-14 | local copies (valid/note also in other modules); `note` sets S.lastNote, never read |
| 284-289 | `today` | I-06 | |
| 290-299 | `tableNamed`, `paraTable` | F-15 | tableNamed copied in mod_events.lua:331 |
| 300-312 | `pawns` | F-14 | player pawn + AI lords |
| 313-332 | `ser` | I-04 | serializer copy (also in mod_events.lua:190 and others) |
| 333-339 | rows signature (`S.rowsSig`, "rules 4") | F-15 | forces a row rebuild when the lists change |
| 340-347 | `loadTable` | I-04 | |
| 348-359 | `data`, `save` | I-04, F-14 | |
| 360-381 | `levelData`, `lordState`, `event` | F-14 | per-map lord memory and history (last 40 events); `st.seen` never pruned |
| 382-383 | `nameOf` | F-14 | good name 0-100 |
| 384-406 | `LINES_FILE` catalogue: `catalogue`, `saveCatalogue` | F-15 | data\diplomacy_lines.lua: generated lines with amounts and the lords met; deliberately not a record; still read and written (390-405, 443, 539, 586, 1403-1409) |
| 407-438 | `LANGS`, `WORDS_TEMPLATE`, `wordsTables`, `setWords`, `illWords`, `wellWords` | F-15 | words into DT_Translation_Diplomacy and CDT_CombinedEvents |
| 439-467 | `ensureWords` | F-15 | |
| 468-475 | `setEntry` | F-15 | change a list entry in place |
| 476-493 | `plain`, `addRow` | F-15 | |
| 494-514 | `gateTopic`, `buildTopic` | F-15 | |
| 515-519 | `lordTopics` | F-15 | repeats the text of illWords/wellWords (437-438) |
| 520-528 | `openTag`, `replyTopic` | F-15, F-14 | answers gated by dd_open_* tags |
| 529-533 | `buildLine` | F-15 | lord's lines from T_AUTO |
| 534-583 | `ensureRows` | F-15 | 544-548 and 571-575 repair rows "from an earlier copy of this file" (only reachable after a hot reload in one game run, since the table starts fresh every run) |
| 584-597 | `genLine` | F-15 | sentence with an amount or lord -> dd_g_N row, kept in diplomacy_lines.lua |
| 598-605 | `lordName`, `traitsOf` | F-14 | |
| 606-618 | `temper`, `temperWords` | F-14 | lord character pride/greed/warmth |
| 619-638 | `friendOf`, `tagsOf` | F-14, B-04 | also used by the relations row |
| 639-659 | `mailFromMe` | F-14, B-06 | reads the lord's InBox |
| 660-669 | `parts`, `amountIn` | F-14, F-15 | "need_silver+50" parsing |
| 670-711 | `addFriend`, `names`, `changeTags`, `silverOf`, `giveSilver`, `influenceOf`, `giveInfluence`, `reserveCap`, `purse`, `payPlayer`, `payLord` | F-14, F-15 | acting in the game; lord's hidden reserve |
| 712-725 | `goodName`, `ripple` | F-14 | `c.rippled` counted, never read |
| 726-743 | `sealPact`, `pactOn`, `voicePrice`, `pactScore` | F-15 | |
| 744-770 | `OPEN_TAGS`, `syncTags` | F-15, F-16 | keeps paragraph-gating tags in step with records |
| 771-776 | `pick` | F-15 | wording chosen per letter |
| 777-794 | `answer` header and setup | F-14, F-16 | 792: an open matter past ANSWER_WITHIN_DAYS+COURIER_DAYS_MAX is dropped silently (F-16) |
| 795-874 | `answer`: replies to matters the lord opened (offer, final, terms, ask, oath, demand, gift) | F-15 | |
| 875-904 | `answer`: insult, apology, compliment | F-15 | |
| 905-923 | `answer`: news | F-15 | |
| 924-953 | `answer`: speaking ill/well of another lord | F-15 | |
| 954-1054 | `answer`: gift, feast, loan, repay, backing, sell voice | F-15 | |
| 1055-1079 | `answer`: the game's `need_silver`, haggling | F-15, B-06 | |
| 1080-1129 | `answer`: pact (surety), warn, kin, renounce | F-15 | |
| 1130-1142 | `answer`: the game's greetings (welcome*, Hildebolt replies) | F-14, B-06 | game row IDs verified in data\paragraphs.json |
| 1143-1150 | `answer` end: pending tag, syncTags | F-14, F-15 | |
| 1151-1162 | `affairsOf` setup | F-14 | |
| 1163-1188 | oath void in war / run out (surety back, good name +10) | F-15 | |
| 1189-1216 | player's debt reminders/demand/default; lord repays the player | F-15 | |
| 1217-1234 | open matter lapses: friendship cost + lapse letter | F-16 | |
| 1235-1242 | lords write first: gate, schedule | F-14 | |
| 1243-1253 | unanswered courtesies: count, cool, stop writing after two | F-16 | |
| 1254-1290 | the lord's own letter: demand, taunt, oath offer, gift, ask for loan, good wishes | F-14 | |
| 1291-1299 | silence note prepended / history event | F-16 | |
| 1300-1305 | `affairs` | F-14 | |
| 1306-1316 | relations row comment, `LETTER_UI`, `relationWord` | B-04 | |
| 1317-1328 | `openText` | B-04, I-08 | also used by diplomacy_status |
| 1329-1368 | `dressLetterScreen` | B-04 | number + word, un-collapse row, tooltip; `S.relationsShown` never read |
| 1369-1372 | `sweepLetterScreens`, `Bridge.diplomacyLetterScreen` | B-04 | global so a registered hook calls the reloaded function |
| 1373-1389 | `hookLetterScreen` | B-04, I-07 | hooks setRecipient/updateAvailableParagraphs; checks Bridge.featureOn |
| 1390-1397 | `tick` start: ENABLED, hook, sweep | B-04, F-14 | |
| 1398-1410 | `tick`: lords met -> catalogue | F-15 | |
| 1411-1418 | `tick`: ensureRows trigger (BUILD_ROWS) | F-15 | |
| 1419-1423 | `tick`: day/level, SEND gate | F-14 | |
| 1424-1460 | `tick`: notice new mail, take silver/influence sent, schedule answer | F-14, B-06 | `q.sent` never read |
| 1461-1478 | `tick`: due/daily, `context`, `send` | F-14 | |
| 1479-1497 | `tick`: answers due (refund on failure) | F-14 | |
| 1498-1513 | `tick`: daily affairs | F-14, F-16 | |
| 1514-1517 | `tick` end: save | F-14, I-04 | |
| 1518-1567 | `diplomacy_status` | I-08, F-14, F-16 | called by web\mod.js:699 (main) and commands.lua overview (`_status$`); rowError, answerError, relationsOnLetterScreen, lettersNoticed/Sent, unansweredLapseDays not shown by mod.js |
| 1568-1575 | `Bridge.diplomacyGoodName` | F-14 | called by mod_events.lua:664-665 (F-17) |
| 1576-1693 | `diplomacy_dry` | D-03 | stand-in lords; referenced in BRIDGE_GUIDE.md:143 only |
| 1694-1703 | `Bridge.mods.diplomacy` (tick, records files/flush/reload) | I-02, I-04 | |


### Map A4: service records, quirks, training

#### `game\DomesdayBridge\Scripts\mod_service_record.lua`
1519 lines as read. Per-retainer service record (battles, foes fallen, comrades lost, battle xp), quirks earned by service (veteran / scarred / coward / chess), breaking from the squad's fleeing state, namesake/rename handling, rollback on an earlier load, player revert; stand-in tests.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-46 | header comment | F-11, B-11, F-09 | Accurate: breaking = FSquad.Control == Fleeing (3) on routTicks ticks; morale and cohesion explicitly NOT used. Lists the 4 commands. |
| 47-75 | `CONFIG` | F-11 | keys (all read by code): enabled (F-11, catalog master), earnQuirks (F-11, catalog), rosterEveryTicks (F-11, read in tick, NO catalog), battleQuietSeconds (F-11, NO catalog), softOnlyMaxSeconds (F-11, NO catalog), minFightTicks (F-11, NO catalog), maxXpStep (F-11, NO catalog), missingScans (F-11, NO catalog), heavyShare (catalog), heavyMinDead (catalog), countRouts (catalog), routTicks (catalog), veteranBattles (catalog), cowardRouts (catalog), garrisonDays (catalog), garrisonSpread (catalog), minBattlesBetweenChanges (catalog), maxChangesPerRetainer (catalog), keepSignals (D-05, NO catalog), keepBattles (F-11, NO catalog), maxRecords (F-11, NO catalog), maxLineChars (F-11/F-13, NO catalog) |
| 76 | `Bridge.applySettings` | I-03 | |
| 77-84 | `EARNED` (which earned quirk may replace which) | F-11 | |
| 85-88 | `FLEEING`, `FILE`, `BACKUP` | F-11, I-04 | BACKUP = data/service_record_before_rollback.lua: written by rollback, never read, not in records.files |
| 89-93 | module state `S` | I-01, F-11 | |
| 94-99 | `round` | F-11 | |
| 100-106 | `deepcopy` | D-03 | used only by selftest and rehearsal |
| 107-139 | `ser` (Lua serializer) | I-04 | copy of the same helper in 5+ other modules (mod_animal_handling, mod_farm_fields, mod_stewardship, mod_workshop_expertise; simpler ones in diplomacy/events) |
| 140-149 | `plural`, `dayText`, `cut` | F-11, F-13 | display text helpers |
| 150-169 | `totals` | F-11, B-11 | sums battles + folded base; foes only where read (foesKnown) |
| 170-178 | `survivedSince` | F-11 | |
| 179-180 | `lastChange` | F-11 | |
| 181-189 | `replaceable` | F-11, F-09 | only flavour-only (from Bridge.quirkInfo) or an earlier service-given quirk |
| 190-214 | `decide` setup + `try` (conflict rules from DT_Quirks) | F-11 | |
| 215-241 | `decide`: after a battle (coward on Nth break, scarred on break or heavy defeat, veteran / coward redemption) | F-11 | quirk changes by service |
| 242-261 | `decide`: daily (chess after a quiet garrison year, per-man spread) | F-11 | |
| 262-280 | `nextStep` (what he can still earn) | F-11, F-13 | |
| 281-287 | `QUIRK_WORDS`, `quirkWord` | F-11, F-13 | |
| 288-340 | `lines` (up to 5 display lines) | F-11, F-13 | used by retinue screen (mod_retinue_ui) and status |
| 341-347 | bookkeeping comment, `stampOf` | F-11 | |
| 348-355 | `newRecord` | F-11 | |
| 356-362 | `markFallen` | F-11 | |
| 363-404 | `rollback` (earlier save loaded: take back later entries) | F-11, I-04 | fallback when records do not follow the save; writes BACKUP |
| 405-419 | `fold` (old battles into totals) | F-11 | `b.kills = nil` strips a legacy field |
| 420-431 | `prune` (maxRecords) | F-11 | |
| 432-449 | `tryEarn` (apply decided quirk via env.setQuirk) | F-11 | |
| 450-456 | `step`: setup, rollback trigger | F-11, I-04 | |
| 457-550 | `step`: who is who (key, name, namesakes by quirk+xp, strictFit for away/fallen, rename, the dead, presumed-fallen back) | F-11 | namesake handling |
| 551-608 | `step`: engagements per retinue squad (battle detection: hard = fighting/foe deaths/own deaths, soft = engaged flag/pct/fleeing), foes counted from enemy deathTimes growth | F-11, B-11 | battle detection + foes fallen |
| 609-619 | `step`: fleeing ticks per man (ordered retreat excluded) | F-11 | breaking detection: uses sq.control == FLEEING |
| 620-628 | `step`: waverTicks, min cohesion / cohesionFactor / squad morale / unit morale | D-05 | readings kept only for checking; no rule uses them |
| 629-643 | `step`: battle experience per man | F-11 | |
| 644-656 | `step`: the absent ("away") | F-11 | |
| 657-712 | `step`: engagement closes: discard flicker, call the roll, presumed fallen, heavy defeat, battle entries (broke = fled >= routTicks), tryEarn | F-11 | |
| 713-722 | `step`: `D.signals` battle readings (kept keepSignals) | D-05 | saved into data/service_record.lua; shown only in Mod page raw "Details" dump |
| 723-731 | `step`: `M.lastBattle`, close | F-11, I-08 | lastBattle shown on Mod page "Battles" fact |
| 732-742 | `step`: daily long-service check, prune | F-11 | |
| 743-770 | `quirkTable` (DT_Quirks names + conflictingQuirks) | F-11 | |
| 771-798 | `realEnv` (quirkInfo bridge, known, conflicts, setQuirk = the one game write, backup) | F-11, F-09 | |
| 799-807 | `readQuirks` | F-11 | |
| 808-854 | `observe`: clock, calendar, unit reader `add` | F-11 | reads u.morale (D-05 only) |
| 855-872 | `observe`: squad control (F-11), owner, wavering, cohesion, avgStats.morale, potentialFactors cohesion | F-11, D-05 | only `control` and `owner` feed rules; the rest are diagnostic |
| 873-896 | `observe`: enemy squad ids, members, full roster via Bridge.retinueUnits, retinue squad set | F-11, I-06 | |
| 897-923 | `observe`: foes = enemy squads' deathTimes counts (friendly squads excluded); inRetinue | F-11, B-11 | |
| 924-944 | `loadFile` | F-11, I-04 | |
| 945-957 | `dataset` (per map) | F-11 | |
| 958-963 | `memory` | F-11 | |
| 964-970 | `saveFile` | F-11, I-04 | |
| 971-976 | `levelName` (pcall wrapper of Bridge.levelName) | I-06 | |
| 977-1013 | `tick` (roster every N ticks, step, rescan quirks, save) | F-11, I-02 | sets S.lastFull (never read) |
| 1014-1028 | `flushRecords` | I-04 | |
| 1029-1039 | `reloadRecords` | I-04 | |
| 1040-1042 | `Bridge.mods.service_record` registration (tick, config, records) | I-02, I-04 | |
| 1043-1050 | `current` | F-11 | |
| 1051-1064 | `recordForUnit` | F-11 | |
| 1065-1078 | `Bridge.serviceRecordLines` | F-11, F-13 | called by mod_retinue_ui.lua:263 |
| 1079-1095 | `summary` | F-11, I-08 | |
| 1096-1109 | `Bridge.serviceRecordFor` | F-11 | UNUSED: no caller anywhere (only header comment) |
| 1110-1124 | `Bridge.serviceRecordEarned` | F-11, F-09 | called by mod_quirks.lua:214 ("earned" on Mod page) |
| 1125-1166 | `service_record_status` (rules, clock, battles, rollbacks, last change, write problem, rename) | I-08, F-11 | read by web\mod.js:353 and the overview |
| 1167-1177 | status: per-squad readings + `recentBattleSignals` | D-05 | only in the raw "Details" dump |
| 1178-1194 | status: retainers (summary + lines), fallen, away | I-08, F-11 | |
| 1195-1227 | `service_record_revert` (player puts the first quirk back, locks him) | F-11 | NO caller: not in web, src, tools or PLAYER_GUIDE; only MASTER_FEATURES mentions "a player's revert"; reachable only via a raw inbox request |
| 1228-1250 | `testEnv` | D-03 | |
| 1251-1463 | `service_record_selftest` (sandbox, invented men/battles) | D-03 | no caller anywhere; uses player's CONFIG (only garrisonSpread forced 0), so non-default settings fail checks; sets S.selftest (never read) |
| 1464-1519 | `service_record_rehearsal` (real retainers, invented battles on a copy) | D-03 | no caller anywhere; dataset() may create an empty per-map entry in the real in-memory file table |

#### `game\DomesdayBridge\Scripts\mod_quirks.lua`
322 lines as read. Gives 30 of the game's 53 retainer quirks a small capped stat effect through the shared applier; remembers name -> quirk for an empty quirk list; quirkInfo for the service record.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-11 | header comment | F-09, B-09 | |
| 12-18 | `CONFIG` | F-09 | keys (all read): enabled (F-09, catalog master), scale (F-09, catalog), maxPerStat (F-09, catalog), scanEveryTicks (F-09, read in tick, NO catalog; 0 would divide by zero), useLedgerFallback (F-09, read in scan, NO catalog) |
| 19 | `Bridge.applySettings` | I-03 | |
| 20-77 | `EFFECTS` (53 quirks, 30 with mods) | F-09, B-09 | |
| 78-81 | `STATS`, `STAT_LABEL`, `FILE` | F-09 | |
| 82-86 | module state `S` | F-09 | |
| 87-92 | `clamp` (maxPerStat) | F-09 | |
| 93-100 | `pctOf` | I-08 | for status/Mod page |
| 101-111 | `effectText` | F-09, I-08 | |
| 112-127 | `modsFor` (sum, scale, cap) | F-09 | |
| 128-138 | `unitQuirks` | F-09 | same job as mod_service_record `readQuirks` (different iteration) |
| 139-154 | `loadLedger` | F-09, I-04 | |
| 155-167 | `ledgerText` | F-09, I-04 | |
| 168-185 | `scan`: read retinue, drop dead men's effect | F-09 | |
| 186-208 | `scan`: remembered-quirk fallback when the list is empty | F-09 | ledger keeps a dead man's name forever (dead skipped before byName) |
| 209-221 | `scan`: apply via Bridge.setStatMod, "earned" text from service record | F-09, I-05, F-11 | |
| 222-229 | `scan`: write data/quirks.lua when changed | F-09, I-04 | |
| 230-241 | `Bridge.mods.quirks` registration + tick | I-02, F-09 | |
| 242-244 | `rescan` | F-09, F-11 | called by mod_service_record.lua:1005, 1225 |
| 245-261 | `records` (files, no-op flush, reload) | I-04 | |
| 262-281 | `gameTexts` (DT_Translation_Quirks) | F-09, F-13 | |
| 282-298 | `Bridge.quirkInfo` | F-09, F-11 | caller (service_record) only reads `.flavourOnly` |
| 299-322 | `quirks_status` | I-08, F-09 | read by web\mod.js:353 and mod_retinue_ui.lua:289 |

#### `game\DomesdayBridge\Scripts\mod_training.lua`
363 lines as read. Makes meleeTraining / archeryTraining grow with days (faster rallied) and battle xp, writes them to the game's fields, gives a capped bonus, restores from a side file if the game resets them.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-15 | header comment | F-10, B-10 | |
| 16-33 | `CONFIG` | F-10 | keys (all read): ENABLED (catalog master), MELEE_BASE (NO catalog; a game constant), MELEE_CAP (catalog), ARCHERY_BASE (NO catalog; game constant), ARCHERY_CAP (catalog), PER_DAY_IDLE (catalog), PER_DAY_RALLIED (catalog), PER_XP (catalog), MAX_XP_STEP (NO catalog), MAX_DAYS_STEP (NO catalog), MELEE_ATT_MAX (catalog), MELEE_BLOCK_MAX (catalog), ARCHERY_RANGED_MAX (catalog), BONUS_STEP (NO catalog), EVERY_TICKS (NO catalog; 0 would divide by zero), SAVE_EVERY_SEC (NO catalog) |
| 34 | `Bridge.applySettings` | I-03 | |
| 35-44 | `NAME`, `FILE`, `EPS`, state `S` | F-10 | |
| 45-46 | `clamp` | F-10 | |
| 47-75 | `loadLedger` (side file) | F-10, I-04 | |
| 76-91 | `saveLedger` | F-10, I-04 | |
| 92-105 | `gameDay` (masterPtr:getDaysTotal) | F-10, I-06 | |
| 106-128 | `ralliedSet` | F-10 | near-copy of the squad walk in commands.lua `retinueUnits` (418-442) |
| 129-146 | `bonusFor` (share of cap, half-percent steps) | F-10, I-05 | |
| 147-175 | `step`: units, calendar, world change, ledger usable | F-10 | sets S.lastCount (never read) |
| 176-197 | `step`: collect living, drop the dead (and their ledger name) | F-10 | |
| 198-224 | `step`: renamed man keeps training, old name leaves file | F-10 | |
| 225-278 | `step`: restore from file, keep/adopt, growth (days, rallied, xp; archery only with ranged weapon), clamp, write fields, Bridge.setStatMod | F-10, B-10, I-05 | clamp also LOWERS values above a (lowered) cap and raises any below base |
| 279-290 | `step`: forget gone units, keep absent names, save side file | F-10, I-04 | |
| 291-312 | `Bridge.mods.training` registration + tick (switch-off clears bonus) | I-02, F-10 | |
| 313-336 | `records` (flush, reload) | I-04 | |
| 337-363 | `training_status` | I-08, F-10 | read by web\mod.js:353 and mod_retinue_ui.lua:289 |


### Map A5: retinue screen, retinue skill tree, ox driving

#### `game\DomesdayBridge\Scripts\mod_retinue_ui.lua`
891 lines as read. Rewrites the game's retinue screen (retinueEditor_C): rank heading, per-man bar, "Defeated foes" lines, skill-tree rows and slots, tooltips, click-to-choose, restores the game's texts when off.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-23 | header comment | F-13, F-12, B-08, B-11 | accurate, apart from the "squad kills" note being gone (see 295-297) |
| 24-54 | `CONFIG` | F-13, F-12 | keys (all read by code): enabled (F-13, cat.), baseXp (F-13, not in catalog; copy of commands.lua BASE_XP), fullXp (F-13, cat.; copy of the "retinue" FULL_XP setting, must be kept equal by hand), ranks (F-13; a table, so NOT a setting: applySettings skips tables; Champion xp=41 hard-coded), dimOpacity (F-13, not cat.), showHeadingRank (cat.), replaceBar (cat.), showFoes (cat.), maxFoesLines (not cat.), maxLineChars (not cat.), maxServiceLines (not cat.), tierTooltips (not cat.), skillTooltips (not cat.), showSkills (F-12, cat.), clickToChoose (F-12, cat.), slotChosenOpacity / slotOpenOpacity / slotLockedOpacity (F-12, not cat.), hideUnusedSlots (not cat.), noticeSeconds (F-12, cat.), openGraceSeconds (F-12, not cat.), otherModulesSeconds (not cat.), applyInHook (not cat.) |
| 55 | `Bridge.applySettings("retinue_ui", CONFIG)` | I-03 | |
| 56-64 | state table `S` | F-13 | line 64 nils `S.widget, S.squadComp` "earlier versions kept these": leftover clean-up |
| 65-71 | constants TIER_FIELDS, SLOTS_PER_TIER, CLICK_FN, VIS_SHOWN/HIDDEN; `slotField` | F-13, F-12 | |
| 72-77 | `valid` | I-06 | duplicate of commands.lua:6 local `valid` (copied in ~13 modules) |
| 78-84 | `forgetScreen` | F-13 | new screen object: forget written texts |
| 85-118 | `addressOf`, `findWidget` | F-13 | finds the live /Engine/Transient instance, keeps only path+address |
| 119-124 | `getText` | F-13 | |
| 125-145 | `FOES_MARK`, `gameText` | F-13, B-11 | strips our own additions after a Lua reset; also strips old ": Veteran" (earlier rank name). Comment 126-127 belongs to setManaged (misplaced) |
| 146-165 | `setManaged`, `restoreManaged` | F-13 | write/restore one text block |
| 166-189 | `addWrapped`, `fmt`, `whole`, `thousands` | F-13 | |
| 190-203 | `bonusPct`, `rankOf` | F-13, F-08 | uses Bridge.xpBonus (commands.lua:458) |
| 204-222 | `entryFor` | F-13 | match a status-list entry by unit key, else unique name |
| 223-257 | `otherLine` (dynamic `Bridge.commands[command]`) | F-13, F-09, F-10 | called only from otherLines(289) with "quirks_status" (mod_quirks.lua:300) and "training_status" (mod_training.lua:339). Tries list keys retainers/units/soldiers/list and fields effect/summary/line/text/status: only `retainers` and `effect` exist in those commands (others are speculative fallbacks) |
| 258-271 | `serviceLines` | F-13, F-11 | Bridge.serviceRecordLines (mod_service_record.lua:1067) |
| 272-294 | `unitKey`, `otherLines` | F-13, F-09, F-10, F-11 | cache per unit key, re-read every otherModulesSeconds |
| 295-297 | comment: squad kill count no longer shown | B-11 | MASTER_FEATURES §12 still lists "squad kills" |
| 298-308 | `setTip`, `gameUpdateExpertise` | F-13 | |
| 309-331 | `skillsModule`, `squadIdOf`, `skillsView` | F-12, F-13 | reads Bridge.mods.retinue_skills.view |
| 332-342 | `hasBinding` | F-12 | parameter `w` unused |
| 343-374 | `bindClicks`, `unbindClicks` | F-12 | bind slot Button_0.OnClicked to the screen's updateExpertise |
| 375-378 | `note` | F-12 | the answer line under Defeated foes |
| 379-410 | `detectClick` | F-12 | slot under the mouse when updateExpertise fires -> retinue_skills.chooseSlot |
| 411-484 | `showTree` | F-12, F-13, B-08 | tier opacity + tooltips, slot mode/opacity/visibility/tooltips |
| 485-499 | `resetSlots` | F-13 | put slots back as the game draws them |
| 500-546 | `treeLines` | F-12, F-13 | retinue expertise / tiers / chosen skills / hint / Ctrl marker line |
| 547-567 | `restore` | F-13 | switched off: game texts back |
| 568-604 | `apply` (setup, tier base opacity, skill tree) | F-13, F-12, B-08 | |
| 605-646 | `apply` (heading rank, bar text and fill) | F-13, F-08, B-08 | |
| 647-674 | `apply` (Defeated foes lines) | F-13, B-11, F-09, F-10, F-11 | |
| 675-703 | `apply` (rows as experience ranks when skill module absent) | F-13, F-08 | fallback |
| 704-715 | `apply` (one-time tooltips) | F-13 | |
| 716-731 | `apply` (S.shown for status) | I-08 | |
| 732-764 | `step` | F-13, F-12 | ~10/s task: click detection, retinue_skills.takeKeys (Ctrl+M/N), notice expiry |
| 765-777 | `ensureTask` | F-13, I-01 | sets Bridge.tasks.retinue_ui directly |
| 778-815 | `requestApply` | F-13, F-12 | called from the hooks; dropKeys on Open. Comment 793-795 stale ("kept by retainer NAME": now kept by unit key) |
| 816-845 | `HOOKS`, `registerHooks` | F-13, I-07 | RegisterHook on 6 class functions; Bridge.featureOn gate |
| 846-861 | `tick` | F-13, I-02 | S.classPath (828) written, never read |
| 862-863 | `Bridge.mods["retinue_ui"]` | I-02 | fields `apply` and `config` read by nobody |
| 864-869 | `retinue_ui_refresh` command | D-03 | "used for testing"; no caller in web, src, tools or docs |
| 870-891 | `retinue_ui_status` command | I-08, F-68 | via overview -> web\mod.js:353 Retinue block |

#### `game\DomesdayBridge\Scripts\mod_retinue_skills.lua`
487 lines as read. The retinue skill tree: pool = sum of retinue experience, four tiers, one skill per tier, effects via Bridge.setStatMod, Ctrl+M / Ctrl+N keys, choices in data/retinue_skills.lua.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-25 | header comment | F-12, B-08 | names retinue_skills_choose as the no-screen fallback |
| 26-59 | `CONFIG` | F-12 | keys (all read): enabled (cat.), scale (display only: view/status; not cat.), maxPerStat (cat.), lockWhileEngaged (cat.), keyToChoose (cat.), keyNextTier (cat.), keyNextSkill (cat.), surveyEveryTicks (not cat.), markerSeconds (not cat.), tiers (a table: NOT a setting, applySettings skips tables) |
| 60 | `Bridge.applySettings` | I-03 | |
| 61-65 | SOURCE, FILE, STATS, LABEL | F-12, I-05, I-04 | |
| 66-73 | state `S` | F-12 | |
| 74-79 | `valid` | I-06 | duplicate helper |
| 80-127 | `loadChoices`, `saveChoices` | F-12, I-04 | data/retinue_skills.lua, key = level|region |
| 128-149 | `skillIndex`, `pctText`, `effectText` | F-12 | |
| 150-166 | `totalMods` | F-12 | capped at maxPerStat |
| 167-227 | `survey` | F-12, I-05, I-06 | regions' retinueSquadID, squad engaged/rallied, pool; dead / unplaced men lose the effect |
| 228-265 | `tick` | F-12, I-05 | setStatMod per retainer; marker forget; stale key presses dropped |
| 266-282 | `keyFor`, `keyHint` | F-12 | |
| 283-314 | `view` | F-12, F-13 | plain table for the screen |
| 315-348 | `chooseSlot` | F-12 | lock while engaged; writes file at once |
| 349-398 | `takeKeys`, `dropKeys` | F-12 | Ctrl+M/N handling, called by mod_retinue_ui step/requestApply |
| 399-421 | `registerKey` + registration | F-12 | the ONLY RegisterKeyBind in the project; not duplicated in mod_keys.lua (that one remaps B to the game's Alt action via AddActionMapping, B-05) |
| 422-436 | `reloadRecords` | I-04 | |
| 437-444 | `Bridge.mods["retinue_skills"]` with records | I-02, I-04 | `config` field read by nobody |
| 445-455 | `retinue_skills_choose` command | F-12 / D-03 | no caller in web, src, tools or docs (only this file's comments) |
| 456-487 | `retinue_skills_status` command | I-08, F-68 | via overview -> web\mod.js:353 Retinue block |

#### `game\DomesdayBridge\Scripts\mod_animal_handling.lua`
943 lines as read. Ox driving skill: plough-days per driver, five levels, balking ox for novices, faster ox for experts/masters, ledger data/animal_handling.lua.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-45 | header comment | F-07 | findings from the live game + what the module does |
| 46-75 | `CONFIG` | F-07 | keys (all read): ENABLED (master, cat.), XP_RATE (cat.), DAYS_APPRENTICE/JOURNEYMAN/EXPERT/MASTER (cat.), BALK_NOVICE/APPRENTICE/JOURNEYMAN/EXPERT/MASTER (cat.), BOON_EXPERT/MASTER (cat.), FORGET_REAL_DAYS (census:659; NOT in catalog) |
| 76 | `Bridge.applySettings` | I-03 | |
| 77-93 | limits and clockwork constants | F-07, I-04 | MAX_BALK, MAX_BOON, BALK_SPEED, task ids, LEDGER path |
| 94-107 | state `S` | F-07, D-04 | S.patterns, S.snaps, S.track, S.move, S.writes, S.restores feed only animal_handling_debug |
| 108-132 | `valid`, `pathOf`, `find`, `clamp` | I-06 | duplicated helpers (also in farm_fields, stewardship, workshop_expertise ...) |
| 133-168 | `LEVELS`, `levelOf`, `balkShare`, `boonOf`, `gives` | F-07 | levels built from settings, clamped |
| 169-221 | `sane`, `ownSpeed`, `setPace`, `release`, `restoreAll` | F-07 | hold / give back unit.Speed |
| 222-256 | `ser` | I-04 | Lua serialiser, copy of the one in farm_fields/stewardship/service_record/workshop_expertise |
| 257-307 | `tidy`, `readLedger`, `writeLedger`, `ledger` | F-07, I-04 | unreadable file kept aside |
| 308-330 | `mapData`, `save`, `personKey` | F-07, I-04 | `S.saveFailed` (326) written, never read |
| 331-387 | `regionKey`, `scan` | F-07, I-06 | player's farmhouses/regions, TemporalComponent, engine speed |
| 388-399 | `taskOf` | F-07 | |
| 400-404 | `note` (pattern counter) | D-04 | feeds animal_handling_debug only |
| 405-443 | `lookFarm` (oxen, family members) | F-07 | |
| 444-462 | `lookFarm` (patterns "in words") | D-04 | probe: "how we learn the game's routine" |
| 463-486 | `lookFarm` (team pairing) | F-07 | S.idleOxPloughs is functional |
| 487-492 | `addEvent` | F-07 | level-up events (shown in status) |
| 493-575 | `handleTeam` (record, plough-day, level, balk/boon, counters) | F-07 | |
| 576-587 | `handleTeam` (distance per go/balk tick) | D-04 | "the proof that a balk stops it": debug only |
| 588-605 | `handleTeam` (snapshots: realSpeed, repetitions, targetBuilding fields) | D-04 | debug only, reads extra game fields every team tick |
| 606-664 | `census` | F-07, I-04 | renames/moves keep the record; forget after FORGET_REAL_DAYS |
| 665-754 | `tick` | F-07, I-02, I-08 | pause detection, day length, release unheld units; tick timing stats for status |
| 755-779 | `flushRecords`, `reloadRecords` | I-04 | |
| 780-784 | `Bridge.mods["animal_handling"]` with records | I-02, I-04 | |
| 785-810 | `Bridge.oxDriverLine` | F-07 | People tab line, called from mod_workshop_expertise.lua:2333 |
| 811-853 | `animal_handling_status` command | I-08, F-07, F-68 | via overview -> web\mod.js:696 "Ox driving" block |
| 854-866 | `animal_handling_debug` command | D-03, D-04 | no caller (overview takes only *_status); not in docs |
| 867-870 | `Bridge.commands.animal_handling_try = nil` | D-03 | clean-up of a removed test command in a running game |
| 871-943 | `animal_handling_selftest` command | D-03 | stand-in units + scratch ledger file; no caller, not in docs |


### Map A6: farm fields, stewardship, frontier, buildings_wip

#### `game\DomesdayBridge\Scripts\mod_farm_fields.lua`
1398 lines as read (line 1398 blank). Farmhouse own fields: keeps each farmhouse's one work-area circle on the fields the player picked, plus the panel display.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-50 | header comment | F-04, F-05 | what the game has (checked live), how a pick works. Lines 19-30 are calibration evidence ("seen 39 times on fields inside its circle"), also quoted in MASTER_FEATURES.md:153 |
| 51-63 | `CONFIG` | F-04, F-05 | all keys read. ENABLED (F-04, catalog master), PICK_BY_PLACING (F-04, catalog), SHOW_ON_PANEL (F-05, catalog), MARGIN_M (F-04, not in catalog), GUARD_M (F-04, not in catalog), PICK_SLACK_M (F-04, catalog), POINT_MAX_M (F-04, catalog), IDLE_DAYS (F-04, catalog), UNWORKED_DAYS (F-04, catalog), SCAN_EVERY_TICKS (F-04, not in catalog), FORGET_AFTER_SCANS (F-04, not in catalog) |
| 64 | `Bridge.applySettings("farm_fields", CONFIG)` | I-03 | |
| 65-73 | constants JOB_FARMER, FILE, CROPS, NEEDS, URGENCY, FIELD_TASKS, STALE_SECONDS | F-04, F-05, I-08 | NEEDS used only by the status command. **FIELD_TASKS (72) is never read** |
| 74-95 | state table `S` (Bridge.G.farm_fields) | F-04, F-05, I-08 | counters moves/picks/writes/rowsAdded/calls for status. **S.fieldByPath (86) is built but never read** |
| 96-165 | side file: `ser`, `loadData`, `levelData`, `save`, `flush` | F-04, I-04 | data/farm_fields.lua per map. `ser` is a copy of the one in 5 other modules |
| 166-224 | lookups: `valid`, `pathOf`, `find`, `round`, `cropName`, `describe`, `listWords`, `farmTypes` | F-04, F-05 | valid/pathOf/find copied in several modules |
| 225-308 | geometry: `insidePoly`, `edgeDistance`, `fieldAt`, `smallestCircle` | F-04 | |
| 309-348 | work area: `readArea`, `copyArea`, `sameCircle`, `sameArea`, `writeArea`, `areaWords` | F-04 | writeArea puts back the player's exact area |
| 349-366 | `infoOf`, `readNeed`, `inList` | F-04 | |
| 367-531 | `scan` | F-04 | finds the player's farmhouses and fields; 459-531 reconciles records (redrawn field, vanished field/farmhouse, stale records) |
| 532-536 | `urgency` (+ rule comment) | F-04 | harvest > sow > plough-or-sow > plough |
| 537-663 | `planFor` | F-04 | circle placement, rotation between groups (IDLE_DAYS). Write-only fields: turn.passed (573), plan.nearestOther (658), plan.tight (657) |
| 664-740 | `manage` | F-04 | keeps circle on own fields; safety valve stage 1 widen / stage 2 lift (UNWORKED_DAYS) |
| 741-776 | `audit` | F-04, I-08 | live evidence counter: farmhouse people/oxen seen on fields inside vs outside the circle; shown on the Mod page (mod.js:621,631) |
| 777-798 | `placement` | F-04 | classifies a player placement: point / area / off |
| 799-832 | `placedOnOwn` | F-04 | add/remove a field, or area replaces the list |
| 833-955 | `checkFarmBody` | F-04 | 843-852 switched off: give back player's area; 863-892 farmhouse with own fields (reset button forgets the list); 894-914 empty record clean-up; 915-952 first pick starts a list |
| 956-969 | `checkFarm` | F-04 | re-entry guard, records S.seen |
| 970-990 | panel comment, TAB_DIR/AREA_TAB/PEOPLE_TAB/ENTRY_CLASS/ROW_ICON/ROW_MARK/LINE_MARK, `HOOKS` | F-05 | |
| 991-1031 | `recOf`, `fieldWords`, `areaLine`, `peopleRow` | F-05 | "Own fields: 3 of 9"; People tab row text |
| 1032-1052 | `syncAreaTab` | F-05 | second line on the work-area row. **Parameter `fromGame` unused** |
| 1053-1098 | `isEntry`, `innerText`, `rowWords`, `makeRow` | F-05 | builds a YieldModifierEntryWidget row |
| 1099-1126 | `syncPeopleTab` | F-05 | |
| 1127-1150 | `widgetsOf`, `syncPanels` | F-05 | per-tick redraw of open panels |
| 1151-1156 | `onPanelHook` | F-05 | |
| 1157-1185 | `registerHooks` | F-05, I-07 | hooks updateWorkAreaLabel / RebuildPeopleList once per run; checks Bridge.featureOn |
| 1186-1210 | `run` | F-04, F-05 | scan, day, checkFarm per farmhouse, audit, panels, flush |
| 1211-1220 | `tick` | I-02, F-04 | timing for status |
| 1221-1223 | `S.reloaded = true` | I-02 | rescan after hot reload |
| 1224-1231 | `fieldOut` | I-08 | |
| 1232-1295 | `Bridge.commands.farm_fields_status` | I-08, F-68 | used by mod.js:697 fieldsBody. `takenAtOnceFromThePanel = S.instant` (1288): S.instant is never set (always 0) |
| 1296-1359 | `Bridge.commands.farm_fields_set` | D-03 | set/clear a farmhouse's own fields by command. No caller in web, src, tools or docs |
| 1360-1371 | `flushRecords` (+ comment) | I-04 | |
| 1372-1388 | `reloadRecords` | I-04 | |
| 1389-1396 | `Bridge.mods["farm_fields"]` | I-02, I-04, F-05, D-03 | tick, onPanelHook (used by hooks), records; planFor/smallestCircle/insidePoly/fieldAt/scan/placement/makeRow/rowWords/peopleRow/areaLine/config exposed for dry tests only (no caller) |
| 1397-1398 | `pcall(registerHooks)` | F-05 | |

#### `game\DomesdayBridge\Scripts\mod_stewardship.lua`
675 lines as read (line 675 blank). Hunting camps and fishing huts rest when the herd or pond runs low.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-39 | header comment | F-06, B-12 | calibration notes (pond refill 134->187, limits tried and put back). Lines 20-23 stale: seniority is now counted by workshop_expertise (see 350-352) |
| 40-61 | `CONFIG` | F-06 | all keys read. ENABLED (catalog master), ENFORCE, FLOOR_SHARE_NOVICE, FLOOR_SHARE_MASTER, HARD_MIN_SHARE, HARD_MIN_ANIMALS, RESUME_BAND_SHARE, RESUME_BAND_MIN (all in catalog); RECOVERY_CATCH_SHARE, RANK_SIZE, SENIORITY_DAYS_PER_RANK (fallback path only), SCAN_EVERY_TICKS, SQUAD_ID_SCAN, SAVE_EVERY_SECONDS, GROWTH_LOG (not in catalog) |
| 62 | `Bridge.applySettings("stewardship", CONFIG)` | I-03 | |
| 63-72 | constants JOB_HUNTER/JOB_FISHER, SQUAD_WILDLIFE, RANK_NAMES, FILE, FORGET_AFTER_LOOKS/TICKS | F-06 | RANK_NAMES used only by status |
| 73-79 | state table `S` | F-06 | |
| 80-143 | side file: `ser`, `loadData`, `levelData`, `save`, `flush` | F-06, I-04 | data/stewardship.lua per map: paused, floor, override, worked, growth. `ser` duplicated |
| 144-191 | lookups: `valid`, `pathOf`, `find`, `live`, `attach`, `detach`, `ceil`, `rankFrom` | F-06 | duplicated helpers |
| 192-301 | `scan` | F-06 | camps/huts, fish clumps by region, wildlife squads by origin region; 274-300 forget records of demolished workplaces |
| 302-329 | `measure` | F-06 | stock/full; reads babyTime per tick for status only |
| 330-336 | `wake` | F-06 | |
| 337-475 | `evaluate` | F-06, B-12, F-01 | 349-378 rank: shared Bridge.workplaceRank (workshop_expertise, F-01) else own day count (dormant fallback, D.worked); 380-389 regrowth log (shown on Mod page as last regrowth); 391-475 floor/hard minimum/ratchet/override/pause rule |
| 476-519 | `run` | F-06 | switched off: wake own pauses; day delta |
| 520-530 | `tick` | I-02, F-06 | |
| 531-534 | reload markers and legacy clean-up | I-02 | 533-534 drop objects kept by "older versions of this file" (leftover migration) |
| 535-581 | `whole`, `composeLine` | F-06 | Herd/Pond line text |
| 582-598 | `Bridge.stewardshipLine` | F-06 | consumed by mod_workshop_expertise.lua:2281 (People tab row) |
| 599-626 | `flushRecords`, `reloadRecords` | I-04 | |
| 627-632 | `Bridge.mods["stewardship"]` | I-02, I-04, D-03 | evaluate/live/composeLine/config exposed for dry tests only |
| 633-675 | `Bridge.commands.stewardship_status` | I-08, F-68 | used by mod.js:695 stewardBody |

#### `game\DomesdayBridge\Scripts\mod_frontier.lua`
145 lines as read (line 145 blank). Report only on the game's other half-built systems; no writes to any game object, no data file.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-9 | header comment | F-20 | |
| 10-20 | `CONFIG` | F-20 | enabled (F-20, catalog master), cacheSeconds (F-20, not in catalog), tier3ArmourItem (F-20, not in catalog), **tier3HelmetItem (unread)**, hiddenSkills (table, read by skillReport; not a setting). 17-19 comment on removed settings |
| 21 | `Bridge.applySettings("frontier", CONFIG)` | I-03 | |
| 22-40 | `ints`, `valid` | F-20 | |
| 41-66 | `retinueReport` | F-20 | retainers and count in armour 293; retinue squads |
| 67-105 | `policyReport` | F-20 | available/signed policies; policy widgets wip/shown. Not displayed by mod.js (raw Details only) |
| 106-123 | `skillReport` | F-20 | hidden skills list + visible skill buttons |
| 124-141 | cache + `Bridge.commands.frontier_status` | F-20, I-08 | read by mod.js:501 unfinishedBody |
| 142-145 | `Bridge.mods["frontier"]` (no-op tick) | I-02 | |

#### `game\DomesdayBridge\Scripts\mod_buildings_wip.lua`
272 lines as read (line 272 blank). Audits the three hidden WIP buildings; unhides one only if the audit finds nothing missing.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-12 | header comment | F-19 | |
| 13-23 | `CONFIG` | F-19 | SHOW_IF_COMPLETE (catalog), FORCE_SHOW (table: not a setting, empty, only by editing source), AUDIT_EVERY_TICKS (not in catalog), CONTROL_ROW (not in catalog). All read |
| 24 | `Bridge.applySettings("buildings_wip", CONFIG)` | I-03 | |
| 25-31 | `CANDIDATES` | F-19 | rows 102, 103, 473 with shipped flags |
| 32-38 | `LEFT_ALONE` | F-19 | static text, only echoed by status |
| 39-43 | state table `S` | F-19 | |
| 44-98 | lookups: `valid`, `tbl`, `row`, `text`, `goodsList`, `itemName` | F-19 | |
| 99-146 | `usedGoods`, `blueprintExists`, `inMenuList` | F-19 | |
| 147-203 | `auditRow`, `audit` | F-19 | 166-170: a row without job/workers always gets a "missing" entry, so both carts can never pass |
| 204-235 | `forced`, `wantShown`, `apply` | F-19 | the write path (bWorkInProgress / bVisibleInUi); runs only if FORCE_SHOW non-empty or SHOW_IF_COMPLETE + control ok + audit empty. Not reached in v0.8.117 |
| 236-249 | `tick`, `S.forceAudit`, `Bridge.mods["buildings_wip"]` | I-02, F-19 | registration has no `config` (unlike the others) |
| 250-272 | `Bridge.commands.buildings_wip_status` | F-19, I-08 | mod.js:698 unfinishedBody main command |


### Map A7: village events, popups, keys, editor-with-game, install/launch tools

As read 2026-11-30 ~20:45: `mod_weather.lua` and `make-release.ps1` did not exist yet. Both exist now (2026-12-01): `mod_weather.lua` is mapped in group A13, and `modules.txt` (19 lines) lists `villager`, `weather` and `companies`; `make-release.ps1` is not mapped (section 5).
Found in passing and added (it is a `game\tools\*.ps1`): `game\tools\editor-launcher.ps1` and its data file `game\tools\whats-in.txt`. These two, `mod_popups.lua` and `mod_editor.lua` were mapped again on 2026-12-01.

#### `game\DomesdayBridge\Scripts\mod_events.lua`
935 lines as read. Village events: a 32-event deck raised through the game's quest director, answers applied, silence settles. **IN FLIGHT, re-check later.**

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-17 | header comment | F-17 | |
| 18-29 | `CONFIG` | F-17, F-18 | keys: ENABLED (F-17), BUILD_ROWS (F-17), RAISE (F-17), DAYS_MIN (F-17), DAYS_MAX (F-17), REPEAT_AFTER_DAYS (F-17), MIN_PEOPLE (F-17), SCALE (F-17), ANSWER_WITHIN_DAYS (F-18). All read by code, all in modcatalog.js. Defaults BUILD_ROWS=false, RAISE=false: the feature is off out of the box (this player's data/settings.lua turns both on) |
| 30 | `NOTE_DAYS` | F-18 | constant (15), not a setting |
| 31 | `Bridge.applySettings` | I-03 | |
| 32-36 | FILE, `S` state, rowsVersion reset | F-17, I-04 | |
| 37-47 | T_CHOICE, T_NOTE, ROW_FORMAT, NOTE, DONE, WORDS_TEMPLATE, LANGS | F-17 | template rows and names |
| 48-56 | ITEM, FOOD, GRANARIES, STOREHOUSES | F-17 | goods into storehouse/granary |
| 57-176 | `DECK` (32 events) | F-17, F-18 | `silent` fields are F-18; `needs` lords/retinue; months |
| 177-188 | valid, clamp, hash, unit, note, tagOf | F-17 | clamp/hash are copies of mod_diplomacy.lua:278/280; `note` writes S.lastNote (never read) |
| 189-207 | `ser` | I-04 | copy of mod_diplomacy.lua:315 / commands.lua sbSer |
| 208-239 | data, save, levelData, logEvent | F-17, I-04 | data\events.lua per map |
| 240-262 | r5, render | F-17 | amounts scaled by people |
| 263-286 | signed, summary, labelOf | F-17 | answer labels with amounts |
| 287-304 | holdings | F-17 | "You have N SILVER ..." line (can-pay display) |
| 305-318 | silenceOf | F-18 | |
| 319-327 | prepare | F-17, F-18 | line 324 adds the "Left unanswered for N days" text |
| 328 | `deckEvent` | none | DEAD: never called |
| 329-347 | tableNamed, wordsTables | F-17 | tableNamed copies mod_diplomacy.lua:290 |
| 348-382 | setEntry, setWords, writeWords, eventWords, noteWords | F-17 | setEntry copies mod_diplomacy.lua:471 |
| 383-430 | ensureRows | F-17 | adds DT_Quests rows and text rows |
| 431-476 | world, lordsOf, silverOf, wealthOf | F-17 | own player-pawn lookup (near-duplicate of Bridge.playerPawn) |
| 477-511 | inGranary, storeFor | F-17 | finished store in the event's own region |
| 512-526 | questState | F-17 | |
| 527-552 | Bridge.eventAnswered, registerHooks (acceptQuest/refuseQuest) | F-17 | S.heard counter never read; S.hookError never reported; hooks do not ask featureOn (harmless: they only record) |
| 553-590 | MSG, dress, Bridge.eventMessageBuilt, sweepMessages, hookMessage, Bridge.eventSweep | F-17, I-07 | clears the "New Objectives" tooltip and timer on our messages; S.dressed never read; S.msgHookError never reported |
| 591-600 | Bridge.eventScrollStale | B-03, F-18 | called by mod_popups.lua:217 |
| 601-620 | retire | F-17, F-18 | spent name dd_ev_done |
| 621-680 | apply, affordable | F-17 | uses Bridge.diplomacyGoodName (F-14) and Bridge.retinueGrant (F-08) |
| 681-705 | fits, choose, nextDay | F-17 | |
| 706-723 | director, raise | F-17 | startQuestFromPreset |
| 724-748 | `tick`: gate, build rows, restore pending words after a load | F-17 | runs every second dispatch (about 6 s) |
| 749-781 | `tick`: pending not shown (2 days) / silence settles (ANSWER_WITHIN_DAYS, NOTE_DAYS) | F-18 | |
| 782-810 | `tick`: answered: apply, gamble, can-no-longer-pay | F-17 | |
| 811-818 | `tick`: raise an outcome note | F-17 | |
| 819-841 | `tick`: choose and raise the next event | F-17 | |
| 842-843 | `tick`: save | F-17, I-04 | |
| 844-866 | `events_status` | I-08, F-17, F-18 | shown by mod.js:700 |
| 867-878 | `events_soon` | D-03 | no caller in web, src, tools or docs |
| 879-923 | `events_dry` | D-03 | no caller in web, src, tools or docs |
| 924-926 | comment + `Bridge.commands.events_step = nil` | D-03 | clears an old test command left in a running game |
| 927-935 | `Bridge.mods.events` (tick, records) | I-02, I-04 | |

#### `game\DomesdayBridge\Scripts\mod_popups.lua`
336 lines as read on 2026-12-01 (was 308). Royal tax popup, pictureless popups, the first-message sweep, "A New Message" scrolls.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-16 | header comment | B-01, B-02, B-03 | now mentions the scrolls and company messages |
| 18-25 | `CONFIG` | B-01, B-02, B-03 | keys: ENABLED, FILL_ROYAL_TAX, ROYAL_TAX_MIN_DAYS, HIDE_ROYAL_TAX, HIDE_EMPTY_PICTURE, TIDY_MESSAGE_SCROLLS. All read, all in modcatalog.js |
| 26 | `Bridge.applySettings` | I-03 | |
| 28-36 | WIDGET, ACCEPT, FILE, `S` state | B-01, B-02, I-04 | |
| 38-43 | valid, isRoyalTax | B-01 | `valid` falls back to a local copy when `Bridge.valid` is missing |
| 45-64 | lastDays, saveDays | B-01, I-04 | data\popups.lua: last royal-tax day per map |
| 66-71 | today | B-01 | |
| 73-84 | pictureRows | B-02 | rows of DT_Popups |
| 86-97 | taxMessage | B-01 | amount from `predictedRoyalTaxes` of `Bridge.playerPawn(true)` (the map's own pawn) |
| 99-111 | findPopup | B-01, B-02 | |
| 113-128 | dress | B-02, B-01 | collapse graphic; write the tax text |
| 130-135 | accept | B-01 | auto-accept between shows |
| 137-176 | onPopup | B-01, B-02 | `S.handled` (full name -> time) shared with the sweep: handled once per 20 s, pruned after 120 s |
| 178-192 | registerHook | B-01, B-02, I-07 | featureOn check |
| 194-199 | onPopupGuarded | B-01, B-02, I-08 | lastError for status |
| 200-217 | comment, `sweepPopups` | B-01, B-02 | every tick: any visible, not-closing `popupMessageWidget_C` in `/Engine/Transient` not yet handled goes through onPopup (the first message of a run, before the hook could attach); counts `S.swept` |
| 219-228 | scroll comment, SCROLL, SCROLL_CLICK | B-03 | |
| 229-273 | tidyScrolls | B-03, F-18, F-26 | top scroll carries the count; stale scrolls collapsed via `Bridge.eventScrollStale` and `Bridge.companiesScrollStale`, only while ENABLED |
| 274 | Bridge.popupsTidyScrolls | B-03 | |
| 275-293 | hookScrolls | B-03, I-07 | |
| 295-300 | tick | B-01, B-02, B-03 | registerHook, sweepPopups, hookScrolls, tidyScrolls |
| 302-319 | `popups_status` | I-08 | shown by mod.js "Royal tax message"; adds `popupsCaughtBySweep` |
| 321-327 | reloadRecords | I-04 | |
| 329-335 | `Bridge.mods.popups` | I-02, I-04 | |
| 336 | first registerHook | B-01 | |

#### `game\DomesdayBridge\Scripts\mod_keys.lua`
256 lines as read. A second key bound to the game's Alt action and AltAxis.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-11 | header comment | B-05 | |
| 12-16 | `CONFIG` | B-05 | keys: ENABLED (B-05), ALT_KEY (B-05). Both read, both in modcatalog.js |
| 17 | `Bridge.applySettings` | I-03 | |
| 18-28 | DEFAULT_KEY, ACTION, AXIS, SETTINGS, KEYLIB, MAX_REPAIRS, FULL_CHECK_EVERY, `S` | B-05 | |
| 29-34 | valid | B-05 | |
| 35-52 | DIGITS, ALIASES, clean | B-05 | typed key -> engine key name |
| 53-55 | fkey, same | B-05 | |
| 56-78 | usedBy | B-05 | |
| 79-96 | unusable | B-05 | refuses keys the game uses |
| 97-116 | decide | B-05 | falls back to B |
| 117-147 | ensure | B-05 | |
| 148-152 | remove | B-05 | |
| 153-163 | rebuild | B-05 | |
| 164-224 | tick | B-05 | bind, hand over to a new controller, proof and repair |
| 225-254 | `keys_status` | I-08 | shown by mod.js:702 |
| 255-256 | `Bridge.mods.keys` | I-02 | no compat.lua contract for keys |

#### `game\DomesdayBridge\Scripts\mod_editor.lua`
233 lines as read on 2026-12-01 (was 149). Opens the start-up window (or the hidden watcher) once per game run.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-28 | header comment | I-09, I-16 | countdown 15, 12, 10, 8, then 6; editor_location.txt with exe / watcher / launcher |
| 30-38 | `CONFIG` | I-09, I-16 | keys: ENABLED, SHOW_WINDOW, COUNTDOWN_SEC, RESTART_COUNTDOWN, OPEN_BROWSER, STOP_WITH_GAME, EDITOR_EXE. All read; NONE has a modcatalog.js entry (only "All settings") |
| 39 | `Bridge.applySettings` | I-03 | |
| 41-50 | LOCATION_FILE, STATUS_FILE, STARTS_FILE, STEPS {15, 12, 10, 8, 6}, FRESH_SEC, RETRY_SEC, URL, `S` | I-09, I-16 | |
| 52-62 | trim, winPath, exists, passable, dirOf | I-09 | |
| 64-84 | readLocation | I-09, I-16 | editor_location.txt or EDITOR_EXE; the launcher is looked for beside the watcher when the file has no launcher line |
| 86-102 | watcherState, watcherAlive | I-09 | reads io\editor_watch.txt |
| 104-142 | readStarts, writeStarts, secondsFor, takeCountdown | I-16 | data\editor_starts.lua (`starts`, `restartDone`) |
| 144-179 | launch | I-09, I-16 | with SHOW_WINDOW and a launcher: `start "" /min powershell -WindowStyle Hidden -File editor-launcher.ps1 -Exe -Watcher -Status -Seconds`; else the watcher hidden; `S.startedAt` written, never read |
| 181-191 | maybeLaunch, tick | I-09 | retries every 60 s until a start was attempted; `S.ticks` written, never read |
| 193-211 | `editor_status` | I-08, I-09, I-16 | no block in mod.js: shown under "Other reports from the mod" |
| 212-218 | `editor_start` | I-09, D-03 | console only |
| 219-225 | `editor_countdown_reset` | I-16, D-08 | console only |
| 227 | `Bridge.mods.editor` | I-02 | |
| 229-233 | first-load launch | I-09 | once per run (`S.loadTried`) |

#### `game\tools\editor-with-game.ps1`
128 lines as read. Hidden watcher: starts Domesday.exe, stops it when the game closes. **IN FLIGHT, re-check later.**

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-15 | comment help | I-09 | |
| 16-25 | param | I-09 | GraceSec, WaitForGameSec never passed by any caller (defaults only) |
| 26-27 | setup, $script:info | I-09 | |
| 28-40 | Write-WatchStatus | I-09 | |
| 41-48 | Get-EditorStatus, Test-Unsaved | I-09 | |
| 49-54 | one watcher per port (mutex) | I-09 | |
| 55-65 | exe check, editor already answering | I-09 | |
| 66-72 | wait for the game | I-09 | |
| 73-95 | start the editor hidden, wait for it | I-09 | |
| 96-120 | watch loop; stop on game exit unless unsaved / KeepAfterGame | I-09 | |
| 121-128 | catch, finally, exit | I-09 | |

#### `game\tools\editor-launcher.ps1`
441 lines as read on 2026-12-01 (was 395, a console window then). The start-up window, now a Windows Forms window, that then starts the watcher. Started by `mod_editor.lua` `launch`.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-30 | comment help | I-16, D-07 | keys and buttons; the `-Test*` switches |
| 31-45 | param | I-16, D-07 | `-Seconds` (default 2, clamped 1-120; mod_editor passes 15..6); TestKeys, TestNoBrowser, TestScreen, TestHidden are D-07 |
| 46-53 | setup | I-16 | watcher and whats-in.txt default to beside the script |
| 55-77 | Read-Info (whats-in.txt) | I-16 | `{version}` -> "dev build" |
| 78-130 | Get-EditorStatus, Test-PortTaken, Test-WatcherAlive, Write-LauncherStatus, Start-Watcher, Open-Editor; mode start / running / busy / missing | I-16, I-09 | Open-Editor has a D-07 branch |
| 131-214 | Windows Forms loaded (`Add-Type`), palette, text measuring, the list laid out in columns | I-16 | no window if Windows Forms cannot be loaded |
| 215-237 | New-Button; "Close", "Open editor", "Don't start the editor" | I-16 | buttons hand the keyboard back to the window |
| 238-253 | Get-CountText | I-16 | "running": "The editor is already running. Closing in N s" |
| 254-326 | the form's Paint: banner, address, list, countdown bar | I-16 | |
| 327-355 | Save-Shot, Stop-Countdown (TopMost off), Close-Window, Invoke-Key (O, Escape, any other key stops) | I-16, D-07 | Save-Shot only for -TestScreen |
| 356-363 | key, mouse, button, closing and shown handlers | I-16 | Close or the X: the editor starts as planned |
| 365-372 | test keys | D-07 | |
| 373-394 | timer: test keys, countdown, timeout | I-16, D-07 | |
| 396-414 | show the window (or, for -TestHidden, never show it); no Windows Forms: act as if the countdown ran out | I-16, D-07 | |
| 416-436 | then: start the watcher; with "open", wait up to 30 s and open the browser; "skip" writes a status line | I-16, I-09 | |
| 437-441 | -TestScreen report, exit | D-07 | |

#### `game\tools\whats-in.txt`
89 lines as read on 2026-12-01 (was 82). Data for editor-launcher.ps1's feature list.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-14 | format comment | I-16, I-17 | line 6: make-release.ps1 fills `{version}` |
| 16-23 | @banner, @tagline, @version | I-16 | "made for Manor Lords 0.8.117" is fixed text, not a check |
| 25-55 | groups: settlement and workers, land, retinue, letters and lords, village events | F-01..F-17 (display only) | "Off at first" true for diplomacy/events defaults |
| 57-66 | Fixes to the game itself | B-01..B-11 | |
| 68-71 | Messages | B-01, B-03, F-18 | |
| 73-77 | Weather | F-21 | no longer a "?" placeholder |
| 79-82 | Villagers and travellers | F-23, F-25 | line 80 ("Magnifying glass on a villager: a card, follow") is off on a fresh install (F-23); line 82 says companies are watch-only |
| 84-89 | The editor and your records | F-50..F-68, I-04 | |

#### `game\tools\game.ps1`
45 lines as read. Developer helpers to run Lua in the game and copy the scripts.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-3 | header comment | D-01 | |
| 4-5 | $BridgeSrc, $BridgeDir | D-01 | hard-coded paths (REPO_LAYOUT.md:85 flags this) |
| 6-36 | Invoke-Game | D-01, D-02 | mutex "DomesdayBridgeInbox" is not used by GameLink.cs |
| 37 | Sync-Bridge | D-01 | copies all of Scripts\* (install.ps1 copies only .lua + modules.txt) |
| 38-45 | Get-GameAlive | D-01 | |

#### `install.ps1`
232 lines as read. Installer/updater for the mod; also -Uninstall. **IN FLIGHT, re-check later.**

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-21 | comment help | I-10, I-11, I-09 | |
| 22-27 | param (GameDir, NoEditor, Uninstall) | I-10, I-09, I-11 | |
| 28-38 | constants, Say, Stop-Install, Get-Sha, First-Existing | I-10 | |
| 39-83 | Get-SteamLibraries, Find-Game | I-10 | |
| 84-91 | game folder check | I-10 | |
| 92-111 | UE4SS check (never downloads), paths, game running | I-10 | |
| 112-131 | Read-ModsTxt, Write-ModsTxt, Find-ModLine | I-10, I-11 | keeps mods.txt.before-domesday |
| 132-152 | uninstall branch | I-11 | keeps data\ |
| 153-183 | copy scripts (.lua + modules.txt) by SHA | I-10, I-17 | line 155 looks in mod\DomesdayBridge\Scripts first: a layout that does not exist yet |
| 184-204 | switch on in mods.txt | I-10 | |
| 205-226 | editor_location.txt (or -NoEditor) | I-09 | line 214 looks in tools\ first (I-17); writes exe + watcher only, not the launcher |
| 227-232 | closing messages | I-10 | |

#### `uninstall.ps1`
10 lines as read. Calls install.ps1 -Uninstall.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-6 | comment help | I-11 | |
| 7-10 | CmdletBinding, param, call, exit | I-11 | |

#### `Install.cmd`
5 lines as read. Double-click wrapper for install.ps1.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-5 | whole file | I-10 | |

#### `build.cmd`
8 lines as read (last line blank). Builds Domesday.exe with the Windows csc.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-8 | whole file | I-12 | |

#### `Start Domesday.cmd`
8 lines as read. Manual editor launcher.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-2 | echo off, comment | I-13 | |
| 3-5 | build if missing | I-13, I-12 | |
| 6-7 | already running: open browser | I-13 | uses curl.exe |
| 8 | start Domesday.exe | I-13 | |

#### `.gitignore`
47 lines as read. Repository hygiene.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-4 | built program (*.exe, *.pdb, *.dll) | I-14 | |
| 5-8 | lib/ (Oodle) | I-14 | |
| 9-15 | data/, backups/ | I-14 | |
| 16-26 | game files, saves, dumps | I-14 | |
| 27-35 | installed mod runtime folders, editor_location.txt, editor_watch.txt, mods.txt.before-domesday | I-14 | |
| 36-47 | logs, temp, local tooling | I-14 | |

#### `game\DomesdayBridge\Scripts\modules.txt` (checked only)
16 lines. No `weather` entry. (Owned by another group; listed here for the F-21 check.)


### Map A8: editor session, army, foundry, world, soil (src\*.cs)

All five files are `partial class Session` pieces (Foundry.cs also holds `SlotInfo` and the static `Library`).
Domesday.exe (11/29 09:58) is newer than all five files (Session 11/28 16:35, Army 11/29 09:55, Foundry 11/29 09:51, World 11/29 09:46, Soil 11/28 16:19), so this code should already be in the exe.

#### `src\Session.cs`
400 lines as read. The open save: undo journal and transactions, undoable mutation primitives, and the generic tree API (browse / set / array ops / search).

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-8 | header comment, usings, namespace | I-22 | |
| 9 | `class Txn` | I-22, F-52 | one undo entry: Desc, Kind, When, Undo/Redo lists |
| 10-14 | `class Target` | F-53 | result of a path lookup (list / prop / index / part) |
| 15-20 | `partial class Session` open; fields Dir, Slot, SourceSlot, Doc, Descr, Dirty, Rev, Done, Undone, cur, CI | I-22, F-52 | |
| 21-23 | journal comment, `Begin` | I-22 | called by Server.Txn and /api/foundry |
| 24-27 | `CleanAt`, `Unwritten`, `Mark`, `MarkClean` | I-22, F-51 | dirty state; MarkClean called by Export |
| 28-29 | `Commit`, `Abort` | I-22 | |
| 30 | `Describe(string)` | none | **DEAD**: never called (the `Describe` in Schema.cs is an unrelated static class) |
| 31 | `Rec` | I-22, F-52 | records undo/redo pair; throws outside a transaction |
| 32-33 | `UndoOne`, `RedoOne` | F-52 | /api/undo, /api/redo |
| 34-36 | comment, `SetVal` | I-22 | |
| 37-44 | `SetBytes` | I-22 | undoable byte-range write |
| 45 | `SetVec` | I-22 | used by Army/World for region positions |
| 46 | `ShiftVec` | none | **DEAD**: never called (World.cs has its own private `Shift`) |
| 47-53 | `ShiftVecArray` | I-22, F-55, F-56, F-61 | used by ShiftBuilding / ShiftUnit |
| 54-57 | `ListInsert`, `ListRemove`, `ListSet`, `SetP` | I-22 | undoable list/prop edits used everywhere |
| 58-65 | comment, `FindSeg` | F-53 | `name~k` segments for repeated names |
| 66-87 | `Resolve` | F-53 | path -> Target |
| 88-96 | `Current` | F-53 | |
| 97-103 | `CurrentType` | none | **DEAD**: never called |
| 104-122 | comment, `EditorType` | F-53 | value kind for the tree editor |
| 123-134 | `WriteScalar` | F-53 | |
| 135-148 | `WriteRaw` | F-53, F-54 | also used by WorldJson for meta.savedOn |
| 149-164 | `RawElem` | F-53 | |
| 165-180 | `ToBytes` | F-53 | |
| 181 | `JArr` | F-53 | |
| 182-194 | `StructBytes` | F-53 | |
| 195-214 | `ConvertScalar` | F-53 | |
| 215-242 | comment, `SetPath` | F-53 | /api/set |
| 243-284 | comment, `ArrayOp` | F-53 | /api/array (dup/remove/up/down/add) |
| 285-290 | `DefaultSize` | F-53 | |
| 291-304 | comment, `LabelKeys`, `Label` | F-53 | tree row labels |
| 305-312 | `Kind`, `CountOf` | F-53 | |
| 313-321 | `PropItem` | F-53 | |
| 322-326 | `PropList` | F-53 | |
| 327-333 | `InnerItem` | F-53 | map entry key/value rows |
| 334-363 | `TreeJson` | F-53 | /api/tree |
| 364-371 | comment, `SearchJson` | F-53, F-67 | /api/search (dialogs.js, views.js) |
| 372-392 | `SearchList` | F-53, F-67 | |
| 393-398 | `JournalJson` | F-52 | /api/journal (dialogs.js) |
| 399-400 | closing braces | I-22 | |

#### `src\Army.cs`
384 lines as read. Squads, bandit camps, single units and the retinue, pond resizing, adding nodes (copying from other saves when needed), placement checks.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-9 | header comment, usings, namespace, class open | F-61 | |
| 10 | `NodeTypes` | F-55 | allowed kinds for AddNode |
| 11-15 | comment, `Squad`, `SquadType`, `SquadLabel` | F-61 | SquadLabel used by Server op descriptions |
| 16-24 | comment, `SquadCamp` | F-61, F-54 | also feeds WorldJson squads[].camp; picks any building within ~5 m (see unattr) |
| 25-27 | `UnitInSquad`, `SquadUnits`, `NodeOfSquad` | F-61 | |
| 28-36 | `NextSquadId` | F-61, F-55 | scans squads, units, nodes, regions' retinueSquadID |
| 37 | `BanditLord` | F-61 | |
| 38-52 | comment, `Put`, `PutBool`, `ClearArr` | F-61, F-55 | direct edits on not-yet-inserted clones |
| 53-57 | `RelinkUnit` | F-61, F-55 | |
| 58-74 | comment, `DonorTest`, `FindDonor` | F-55, F-61 | opens other saves of the same version (same map first) to copy from |
| 75-83 | comments, `PlaceProblem` | F-65, F-55, F-61 | water / road clearance test |
| 84-103 | comment, `PlaceFix` | F-65, F-55, F-61 | nudges a spot to dry ground clear of roads |
| 104-118 | `PlaceCheckJson` | F-65, F-63 | /api/placecheck (mapdata.js) |
| 119-131 | comment, `MoveSquad` | F-61 | op moveSquad; a herd moves with its node |
| 132-143 | `DeleteSquad` | F-61 | op deleteSquad |
| 144-156 | `SetSquadSize` | F-61 | op setSquadSize; clones/removes units |
| 157-170 | `BanditDonor` | F-61 | |
| 171-202 | `AddBandits` | F-61 | op addBandits (atlas.js) |
| 203-222 | comment, `PlaceLinked` | F-55 | near-duplicate of World.MoveNodeLinked |
| 223-236 | `NodeDonor` | F-55 | |
| 237-238 | `NeedsPieces`, `NodeComplete` | F-55 | |
| 239-255 | `ImportNode` | F-55 | node + pond + herd copied from another save |
| 256-283 | `AddNode` | F-55 | op addNode (atlas.js); eel snaps to surveyed river (F-63) |
| 284-291 | comment, `ScaleVecArray` | F-55 | |
| 292-313 | `ResizePond` | F-55 | op resizePond |
| 314-316 | comment, `SetFloat` | F-61 | |
| 317-330 | `SetUnit` | F-61 | op setUnit (realm.js): name, meleeTraining, archeryTraining (values F-10 reads in game) |
| 331-343 | comment, `Retinues` | F-61, F-62 | |
| 344 | `RetinueXpNow` | F-62 | |
| 345-363 | `RetinueJson` | F-61, F-62, F-66 | world.retinue for realm.js; field `age` always null and unread; `squadId` unread |
| 364-382 | comment, `SetRetinueXp` | F-62 | op setRetinueXp -> RetinueXp.Save (data\retinue_xp.lua, taken by F-08); not journaled by design; `all` branch (368-372) has no caller |
| 383-384 | closing braces | F-61 | |

#### `src\Foundry.cs`
321 lines as read. Save library and per-map site atlas (`Library`), the compose solver, resource re-roll, export pipeline and self-check.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-9 | header comment, usings, namespace | F-50, F-60 | |
| 10-14 | `class SlotInfo` | F-50, F-60 | `SiteTypes` filled but never read |
| 15-20 | `static class Library` open; Dir, cache, CI | F-50 | |
| 21-34 | `Scan` | F-50, F-60 | deep scan feeds sites/roads atlas |
| 35-44 | `ReadDescr` | F-50 | |
| 45-57 | `ReadDeep` | F-60, F-54, F-65 | node sites + road points walked by units; inlines EnumShort |
| 58 | `NextFreeSlot` | F-51, F-60 | library nextSlot (dialogs.js) and new charter slot |
| 59-65 | `SitesFor` | F-60 | per-map resource-site atlas |
| 66-72 | `RoadsFor` | F-54, F-65, F-60 | world.learnedRoads layer, placement clearance |
| 73-74 | `AppDir`, `NotesPath` | F-64 | data\maps\<level>.json (map notes, underlay) |
| 75-86 | `Marks` | F-64, F-65, F-60 | roads drawn by the user in map notes |
| 87-98 | comment, `RoadDistance` | F-65, F-60 | |
| 99-105 | `LibraryJson` | F-50 | /api/library |
| 106-120 | `MapsJson` | F-60 | /api/maps (Foundry page templates) |
| 121-124 | close Library; `partial class Session` open | I-22 | |
| 125-128 | `Open` | I-22, F-50 | /api/open, /api/foundry, FindDonor |
| 129-130 | `PlaceOrder` | F-60 | |
| 131-227 | comment, `Compose` | F-60 | /api/compose and /api/foundry: 133-141 options, 143-161 bring/clone/take nodes, 163-181 candidate sites (soil, roads, water), 183-226 placement, crowns, strengths, report |
| 228-262 | comment, `Reshuffle` | F-60 | op reshuffle and /api/foundry; re-roll sites, optional crowns |
| 263-299 | comment, `Export` (checks, descr, backup) | F-51 | /api/export; two round-trip self-checks; backup of overwritten slot; NOT atomic writes (line 293) |
| 300-305 | `Export`: change log | F-52 | data\journals\<stamp>_<slot>.md |
| 306-307 | `Export`: retinue experience carried to the new slot | F-62 | RetinueXp.CopySlot |
| 308-310 | `Export`: rebind slot, MarkClean, JSON | F-51, I-22 | |
| 311 | `Same` | F-51, F-65 | |
| 312-319 | comment, `SelfCheckJson` | F-65 | /api/selfcheck: **no caller in web\*.js, not in docs** |
| 320-321 | closing braces | I-22 | |

#### `src\World.cs`
364 lines as read. Semantic layer over the document (regions, lords, nodes, buildings, squads, units), the world JSON, and node / building / region / calendar edits.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-9 | header comment, usings, namespace, class open | I-22 | |
| 10-17 | `Empty`, `Items`, `Regions`/`Lords`/`Buildings`/`Units`/`Nodes`/`Squads` | I-22 | shared accessors |
| 18-29 | `V`, `S`, `I`, `F`, `Bo`, `Sub`, `SubArr`, `Names`, `EnumShort`, `Dist`, `Sane` | I-22 | shared readers, also used by Library and Server |
| 30-31 | `Invalidate` | I-22, F-54 | drops the terrain cache after every change |
| 32-39 | comment, `RegionAt` | I-22, F-54, F-57 | |
| 40-45 | comment, `NodeRegion` | F-55, F-54 | |
| 46-53 | `PlayerLord`, `LordOfRegion`, `HomeRegion` | F-54, F-60, F-66 | |
| 54-62 | `Camp` | F-60, F-54 | |
| 63 | `SquadIndexById` | F-55, F-61 | |
| 64-70 | `PondBuildingFor` | F-55 | fish/eel node -> pond building (bType 39) |
| 71-81 | comment, `WorldJson` open + meta | F-54, F-52, F-58 | /api/world; meta.hasDaysTotal and meta.daysTotal unread by web |
| 82-92 | `WorldJson`: regions | F-54, F-57, F-66 | `lv` unread by web |
| 93-104 | `WorldJson`: lords | F-66, F-54 | `portrait` unread by web |
| 105-119 | `WorldJson`: nodes | F-54, F-55 | |
| 120-130 | `WorldJson`: buildings (inv, poly) | F-54, F-56 | |
| 131-138 | `WorldJson`: squads | F-54, F-61 | |
| 139-148 | `WorldJson`: units columns, roles | F-54 | |
| 149-166 | `WorldJson`: water veins, roads, fallen trees | F-54 | |
| 167-169 | `WorldJson`: learnedRoads, retinue | F-54, F-61, F-62 | |
| 170-173 | `WorldJson`: mercs, relations, end | F-66 | realm.js |
| 174-178 | comment, `Node`, `Shift`, `ShiftT` | F-55, F-56, F-61 | |
| 179-186 | `ShiftBuilding` | F-56, F-55, F-61 | buildings, ponds, bandit camps |
| 187-199 | `ShiftUnit` | F-61, F-55 | |
| 200-204 | `ShiftSquad` | F-61, F-55 | |
| 205-224 | `MoveNodeLinked` | F-55 | node + pond + herd |
| 225-231 | `MoveNode` | F-55, F-60 | op moveNode; Compose/Reshuffle |
| 232-238 | comment, `SyncStrength` | F-55, F-57, F-60 | region strength tag follows crowned nodes |
| 239-242 | `SwapNodes` | F-55 | op swapNodes |
| 243 | `StrengthTag` | F-55, F-57 | |
| 244-252 | `SetRegionTag` | F-57, F-59, F-55 | |
| 253-257 | `SetRegionTags` | F-57 | op regionTags |
| 258-262 | `RenameRegion` | F-57 | op renameRegion (also renames productionLogs) |
| 263-278 | `SetNodeRich` | F-55, F-60 | op setRich (crown) |
| 279-286 | `SetHerd` | F-55 | duplicates SetSquadSize cloning |
| 287-293 | `JitterUnit` | F-55, F-61 | |
| 294-302 | `RemoveUnit` | F-61, F-55 | fixes targetUnitIndex / HoundOwnerIndex |
| 303-312 | `SetNodeAmount` | F-55 | op setAmount |
| 313-331 | `CloneNode` | F-55, F-60 | op cloneNode; Compose "clone"; own squad-ID and relink code (see unattr) |
| 332-338 | `DeleteNode` | F-55, F-61 | op deleteNode; DeleteSquad of a herd |
| 339-343 | comment, `Building`, `MoveBuilding`, `DeleteBuilding` | F-56 | ops moveBuilding / deleteBuilding |
| 344-351 | `IntProp`, `SetGood` | F-56 | op setGood |
| 352-362 | comments, `SetDate` | F-58 | op setDate; "calendar" or "elapsed" mode |
| 363-364 | closing braces | I-22 | |

#### `src\Soil.cs`
194 lines as read. Fertility grid, soil operations and analysis, approximate terrain model from saved positions, soil cost for Compose.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-10 | header comment, usings, namespace, class open | F-59 | |
| 11-17 | `GN`, `Cell`, `Half`, `Grid`, `Limits`, `Col`, `WX`, `SS`, `Cl` | F-59, F-54 | Grid served by /api/grid to the atlas soil layer; `Limits` used only by PaintRect (the /api/grid?which=limits read has no web caller) |
| 18-29 | comment, `SetRect` | F-59, I-22 | undoable rectangle write |
| 30-35 | `PaintRect` | F-59 | /api/paint (atlas-input.js paint, soilroll.js soil roll); limits always written too (UI never sends limits=0) |
| 36-45 | comment, `RegionWeight` | F-59 | |
| 46-51 | `LineF` | F-59 | keeps road/stream lines in the grid |
| 52 | `Centers` | F-59 | |
| 53 | `RegionIsRich` | F-59, F-60 | |
| 54-106 | comment, `SoilOp` | F-59, F-60 | op soil (rich/poor/amplify from atlas-inspector.js); /api/foundry soil step; modes scale/blob/level have no web caller (see unattr) |
| 107-134 | comment, `AnalysisJson` | F-66, F-59 | /api/analysis (views.js soil table, best patch) |
| 135-142 | comment, `TN`, `TCell`, `TerrainModel`, `terrain`, `TIx`, `AddSample`, `AddSamples` | F-54 | |
| 143-170 | `Terrain` | F-54 | approximate heights from saved positions |
| 171-177 | `EstZ` | F-54, F-65, F-55, F-61 | slope fallback in PlaceCheckJson; z for imported nodes/camps |
| 178 | `TerrainDelta` | F-55, F-56, F-61 | z shift when moving things |
| 179 | `TerrainBytes` | F-54 | /api/terrain (core.js) |
| 180-192 | comment, `SoilCost` | F-60 | Compose site cost |
| 193-194 | closing braces | F-59 | |


### Map A9: editor core C# (Program, Server, Json, Gvas, Oodle, Kraken, Schema, MapData, GameLink)

#### `src\Program.cs`
74 lines as read. Entry point of Domesday.exe: no arguments starts the editor server; `roundtrip` and `schema` are command-line developer tools.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-8 | header comment, usings, namespace | I-20 | |
| 9-12 | `Program` class, `AppDir` | I-20 | AppDir is read by Server.Run and the CLI tools |
| 13-26 | `Main` | I-20, D-06 | line 16 assigns AppDir and line 17 overwrites it at once: **line 16 is dead**. Line 18 steps up one folder when web\index.html is not next to the exe (running from a bin folder). Dispatches `roundtrip` / `schema` (D-06) else `Server.Run` |
| 28-49 | `RoundTrip` | D-06, I-21 | `Domesday.exe roundtrip <file.sav>...`: parse + serialize, byte compare, timings. Referenced only in README.md:45 |
| 51-62 | `CountOpaque` | D-06 | helper of RoundTrip only |
| 64-72 | `SchemaCmd` | D-06, F-53 | `Domesday.exe schema <out.txt> <saves...>`: writes the property survey; its output data\schema_main.txt is what /api/schema serves as the Field guide. Referenced only in README.md:46 |
| 73-74 | closing braces | I-20 | |

#### `src\Server.cs`
219 lines as read. Loopback HTTP server: static files from web\ and every /api/* route, single-threaded request loop.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-9 | header comment, usings, namespace | I-20 | |
| 10-15 | `Server` class: `S` (open session), `AppDir`, `CI`, `Mime` table | I-20, I-22 | |
| 17-36 | `Run` | I-20, I-21, I-24, F-50, F-62, F-63 | args `--port`, `--saves`, `--no-browser` (no-browser used by game\tools\editor-with-game.ps1:75, port by :76; --saves docs only README.md:11). Sets Library/GameLink/RetinueXp/MapData AppDir, Oodle.Init, binds localhost + 127.0.0.1, opens the browser, loop maps UserError->400, other->500. Requests are handled one at a time (see unattr: a long /api/game/run blocks every other request) |
| 38-62 | helpers `Q`, `Enc`, `Send`, `Json`, `SendCached`, `ParseNum`, `LevelArg`, `NeedPost`, `Body`, `JsonBody`, `Need`, `Meta`, `Ok` | I-20, I-22, F-52, F-63 | SendCached only for /api/maptile (F-63); LevelArg for map-data routes (F-63); NeedPost for game routes (I-24); Meta = dirty/rev/undo/redo counts (F-52) |
| 64-70 | `Txn` (Begin/Commit/Abort around an edit) | I-22, F-52 | |
| 72-77 | `Handle` head: static vs API, Origin check | I-20 | foreign Origin -> 403 |
| 78-79 | `switch (path)` | I-20 | |
| 80 | `/api/status` | I-20 | core.js:98; also Start Domesday.cmd:7 (I-13), editor-launcher.ps1:159, editor-with-game.ps1:44 (I-09) |
| 81 | `/api/library` | F-50 | views.js:15, dialogs.js:58 |
| 82 | `/api/maps` | F-60 | views.js:86 (Foundry page) |
| 83 | `/api/thumb` | F-50 | views.js:35. The `coat` query (serves `<slot>_coat_0.png`) is **never sent by any caller** |
| 84 | `/api/open` | F-50, I-22 | core.js:131 |
| 85 | `/api/close` | F-50 | **no caller anywhere** (web, ps1, cmd, lua) |
| 86 | `/api/world` | F-54, I-22 | core.js:100 |
| 87 | `/api/analysis` | F-66 | views.js:203 |
| 88 | `/api/grid` | F-59 | core.js:102. `which=limits` (serves the limits grid) is **never requested**: the UI never shows the limits grid |
| 89 | `/api/terrain` | F-54 | core.js:106 |
| 90 | `/api/tree` | F-53 | core.js:237, 284 |
| 91 | `/api/search` | F-53, F-67 | views.js:249 (Raw data), dialogs.js:142 (Ctrl K palette) |
| 92 | `/api/journal` | F-52 | dialogs.js:58 |
| 93 | `/api/schema` | F-53 | views.js:259 Field guide; serves data\schema_main.txt (made by D-06 `schema`) |
| 94-99 | `/api/labels` GET/POST | F-64 | core.js:140, 145. NB: these are names for goods / building types / crops ("Names for numbers"), not map place labels |
| 100-105 | `/api/mapnotes` GET/POST | F-64 | core.js:119, 128 (traced roads, underlay alignment) |
| 106-112 | `/api/underlay` GET/POST (empty body deletes) | F-64 | core.js:125, atlas-input.js:390, 398 |
| 113 | `/api/undo` | F-52 | core.js:94 |
| 114 | `/api/redo` | F-52 | core.js:95 |
| 115 | `/api/set` | F-53 | core.js:92 |
| 116 | `/api/array` | F-53 | core.js:93 |
| 117-121 | `/api/paint` | F-59 | atlas-input.js:357 (soil brush), soilroll.js:163 (soil roll). The `limits=0` switch is never sent (limits always follow) |
| 122 | `/api/op` -> `Op` | I-20 | core.js:91, realm.js:79-80 |
| 123 | `/api/compose` | F-60 | dialogs.js:12 |
| 124-144 | `/api/foundry` | F-60, F-59 | views.js:135. Opens template, next free slot, optional re-roll, soil (rich/amplify), compose; marks unwritten/dirty |
| 145-150 | `/api/export` | F-51 | dialogs.js:73 (slot, name, overwrite, touchDate, png poster) |
| 151 | `/api/reveal` | F-50 | views.js:13 |
| 152 | `/api/selfcheck` | F-65 | **no caller anywhere** (Session.SelfCheckJson, Foundry.cs:313-319, is reached only by this route) |
| 153 | `/api/placecheck` | F-65 | mapdata.js:186 |
| 154 | comment | F-63 | |
| 155 | `/api/mapdata` | F-63 | mapdata.js:6, 15; views.js:101 (Foundry map info) |
| 156 | `/api/mapheight` | F-63 | mapdata.js:24 |
| 157 | `/api/maptile` | F-63 | mapdata.js:133 |
| 158 | comment | I-24 | |
| 159 | `/api/game/status` | I-24 | gamelink.js:5, 29 (link pill poll) |
| 160 | `/api/game/install` (POST) | I-24, I-10 | gamelink.js:77 "Install the mod / Reinstall". Duplicates install.ps1, see GameLink.Install |
| 161 | `/api/game/run` (POST) | I-24, F-63, F-68, F-62 | gamelink.js:90 (survey), mod.js:78 (Mod page commands), realm.js:106 |
| 162 | `/api/game/job` | I-24, F-63 | gamelink.js:105 (capture progress) |
| 163-168 | `/api/game/import` (POST) | F-63 | gamelink.js:118, only after a capture; level = arg, else live game level, else open save's level |
| 169-171 | end of switch, unknown endpoint 404 | I-20 | core.js D.friendly turns this into "program older than page" |
| 173-176 | `Op` head | I-20 | |
| 178 | op `moveNode` | F-55 | atlas-input.js:177 |
| 179 | op `swapNodes` | F-55 | atlas-input.js:109 |
| 180 | op `setRich` | F-55 | atlas-input.js:259, atlas-inspector.js:114 |
| 181 | op `setAmount` | F-55 | atlas-input.js:262, atlas-inspector.js:110 |
| 182 | op `cloneNode` | F-55 | atlas-input.js:197 |
| 183 | op `deleteNode` | F-55 | atlas-input.js:301 |
| 184 | op `moveBuilding` | F-56 | atlas-input.js:178 |
| 185 | op `deleteBuilding` | F-56 | atlas-input.js:308 |
| 186 | op `setGood` | F-56 | atlas-inspector.js:200, 204 |
| 187 | op `regionTags` | F-57 | atlas-inspector.js:141, notes.js:29 |
| 188 | op `renameRegion` | F-57 | atlas-input.js:281, atlas-inspector.js:146, realm.js:13 |
| 189 | op `setDate` | F-58 | views.js:173 |
| 190 | op `soil` | F-59 | atlas-input.js:122-123, 312-323 |
| 191 | op `reshuffle` | F-60 | atlas-inspector.js:87, dialogs.js:21-27, 111 |
| 192-197 | op `addNode` (kind/nodeType/resource aliases) | F-55 | atlas.js:343 |
| 198 | op `addBandits` | F-61 | atlas.js:343 |
| 199 | op `moveSquad` | F-61 | atlas-input.js:179 |
| 200 | op `deleteSquad` | F-61 | atlas-input.js:305, realm.js:44 |
| 201 | op `setSquadSize` | F-61 | atlas-input.js:269, atlas-inspector.js:219, realm.js:39 |
| 202 | op `resizePond` | F-55 | atlas-input.js:180, 297, atlas-inspector.js:123 |
| 203 | op `setUnit` | F-61 | realm.js:79, 88-90 |
| 204 | op `setRetinueXp` (no undo entry) | F-62 | realm.js:80, 91 |
| 205-207 | end of switch, unknown operation error | I-20 | |
| 208 | `NodeName` (undo descriptions) | F-55, F-52 | |
| 209 | `ParseInt` | I-20 | |
| 210 | `Safe` (slot name validation) | I-20 | path-safety for slot names |
| 212-217 | `Static` (web\ files, path containment, MIME) | I-20 | |
| 218-219 | closing braces | I-20 | |

#### `src\Json.cs`
67 lines as read. Tiny JSON writer and request-body accessor.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-8 | header comment, usings, namespace | I-20 | |
| 9-49 | `JW` JSON writer (Obj/Arr/Key/Val/Num/Null/Raw/P/PN/Esc) | I-20 | Esc escapes U+E000 (the GVAS wide-string marker) as , so it reaches the browser inside strings |
| 51-64 | `Req` (Has/Str/Num/Int/Bool/Obj/Sub/Arr/D2) | I-20 | Sub used once (Server.cs:139); D2 used widely in Session.cs |
| 66 | `UserError` | I-20 | -> HTTP 400 |
| 67 | closing brace | I-20 | |

#### `src\Gvas.cs`
312 lines as read. Lossless GVAS (UE 5.4+ tagged property) reader/writer; unknown values kept as opaque bytes.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-9 | header comment, usings, namespace | I-21 | |
| 10-37 | `Reader` (I32..F64, Bytes, FStr) | I-21 | FStr tags pure-ASCII UTF-16 strings with U+E000 so they re-encode identically |
| 39-62 | `Writer` (I32..F64, PatchI32, FStr) | I-21 | |
| 64-81 | `TypeName` (Read/Write/Clone/Short/StructName) | I-21, F-53 | Short = human type for tree and schema |
| 83-88 | value classes `RawStruct`, `Opaque`, `RawArray`, `StructArray`, `StringArray`, `MapVal` | I-21 | |
| 90-94 | `Prop` | I-21 | getter `T` (line 93) is **never used** |
| 96-100 | `Document` | I-21 | `EngineBranch` is set (116) but **never read**; ClassName/Trailer read only by RoundTrip (D-06) |
| 102-108 | `Gvas` class, `Latin1`, `NativeSize`, `PrimSize` | I-21 | |
| 110-132 | `Parse`, `LooksLikeName` | I-21 | header kept verbatim; extra-byte heuristic before first property |
| 134-137 | `Serialize` | I-21 | |
| 139-159 | `ReadProps` | I-21 | any value that fails to parse falls back to Opaque |
| 161-184 | `ReadValue` | I-21 | |
| 186-200 | `ReadArray` | I-21 | |
| 202-218 | `ReadInner` (map/set keys and values) | I-21 | |
| 219-235 | `WriteInner` | I-21 | |
| 236-242 | `ReadMap` | I-21 | |
| 244-258 | `WriteProps` | I-21 | |
| 260-285 | `WriteValue` | I-21 | |
| 287-303 | `CloneProps`, `CloneProp`, `CloneValue` | I-21, F-55, F-56, F-61, I-22 | deep copy for node/building/army copies (Army.cs, World.cs) and Session.cs:281 |
| 305-310 | helpers `Find`, `Val`, `Vec`, `SetVec`, `Clean` | I-21 | used across Session/World/Army/Foundry/Schema |
| 311-312 | closing braces | I-21 | |

#### `src\Oodle.cs`
171 lines as read on 2026-12-01 (was 133). Kraken (de)compression: the oo2core DLL when found, else the built-in decoder (`Kraken.cs`); Steam library discovery; save-slot reading.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-9 | header comment, usings | I-21, I-25 | |
| 10-20 | namespace, `Oodle` class: LoadLibrary/GetProcAddress, delegates, `LoadedFrom`, `Error` | I-21 | |
| 21-28 | `Mode` ("auto", "managed", "dll", "nodll"), `HasDll`, `ManagedRead` | I-21, I-25 | |
| 30-39 | `ReadMode` | I-21, I-25 | `--decoder <mode>` or `DOMESDAY_DECODER` |
| 41-54 | `Init` | I-21, I-25 | succeeds without a DLL unless mode "dll"; `LoadedFrom` then names the built-in decoder |
| 56-92 | `FindDll` | I-21 | lib\oo2core_*_win64.dll, else scans Steam libraries (depth 5) and copies the first DLL found into lib\ |
| 94-100 | `SafeFind` | I-21 | |
| 102-118 | `SteamLibraries` | I-21, I-24 | also used by GameLink.GameDir |
| 120-127 | `Decompress` | I-21, I-25 | `Kraken.Decompress` when `ManagedRead` |
| 128-135 | `Compress` (Kraken, Normal) | I-21, I-25, F-51 | `Kraken.CompressStored` without a DLL or in "nodll"; used by export |
| 138-143 | `SaveSlot` | I-21, I-22 | used by Session.Open and export |
| 145-169 | `SaveIO`: `IsGvas`, `ReadRaw`, `Load` | I-21, I-22 | ReadRaw also used by D-06 CLI |
| 170-171 | closing braces | I-21 | |

#### `src\Kraken.cs`
707 lines as read on 2026-12-01 (new). A managed Kraken decoder and stored-block writer, written clean-room from `research\kraken_format_spec.md` and the vectors in `research\kraken_vectors` (decisions in `research\kraken_decoder_notes.md`).

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-6 | header comment | I-25 | |
| 7-23 | usings, namespace, `Kraken` class, `BlockLen`, `ChunkLen`, `MaxDepth`, feature counters, `Bad` | I-25, D-06 | `StatNames`/`Stats` are diagnostics for the test program; nothing in the editor reads them |
| 25-55 | public API: `Decompress(input, rawLength)`, `CompressStored(raw)` | I-25, I-21 | runtime errors mapped to `InvalidDataException`; stored blocks `CC 06` / `4C 06` |
| 57-121 | bit readers `MBits`, `LBits`; `BE24`, `LE16`, `LE24`, `ZZ`, `BitLen`, `Rev11` | I-25 | |
| 123-169 | the decoder `Dec`: fields, `Run` (block and chunk headers, stored, memset) | I-25 | |
| 170-235 | `Quantum` | I-25 | |
| 236-253 | `Array` (entropy array dispatch) | I-25 | |
| 254-314 | `Huff`, `Streams3` (3- and 6-stream Huffman) | I-25 | |
| 315-425 | code-length tables: `SparseTable`, `GammaTable`, `GammaRun`, `RiceTable`, `TruncBin`, `RangeSymbols`, `BuildLut` | I-25 | the gamma path has no test sample (notes, item 14) |
| 426-512 | `Tans` | I-25 | |
| 513-549 | `Rle` | I-25 | |
| 550-620 | `Recursive`, `Multi` | I-25 | |
| 621-705 | `Lz` (raw and delta literals, near/far and scaled offsets) | I-25 | |
| 706-707 | closing braces | I-25 | |

#### `src\Schema.cs`
107 lines as read. Property survey over parsed saves; only used by the `Domesday.exe schema` command line (D-06), whose output feeds the Field guide (F-53).

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-8 | header comment, usings, namespace | D-06 | |
| 9-16 | `SchemaEntry` | D-06 | |
| 18-33 | `Schema`: Map, Ordered, `E`, `Num`, `Sample`, `Len`, `Add` | D-06 | |
| 35-63 | `Walk` | D-06 | |
| 65-84 | `Report` (text format served by /api/schema) | D-06, F-53 | |
| 87-106 | `Describe.Raw` (struct value to text) | D-06 | called only from Schema.Walk (line 44) |
| 107 | closing brace | D-06 | |

#### `src\MapData.cs`
316 lines as read. Map data surveyed by the game bridge: roads, rivers, lakes, heights; geometry queries; import and ortho tile pyramid.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-13 | header comment, usings, namespace | F-63 | |
| 14-20 | `SurveyLine` | F-63 | |
| 22-28 | `Survey` | F-63 | field `Level` is written (line 50) but **never read** |
| 30-40 | `MapData` class: AppDir, cache, TilePx, `SafeLevel`, `Dir`, `Js`, `D`, `A` | F-63 | |
| 42-51 | `Get` (cached by file time) | F-63, F-65, F-60, F-55, F-61 | callers: Army.cs:87, 106, 260; Foundry.cs:136, 232 |
| 53-69 | `Lines` | F-63 | |
| 71-88 | `Parse` | F-63 | "built" lines merged into Roads |
| 89-99 | `StripHeights` | F-63 | heights served separately as binary |
| 101-106 | `MapDataJson` | F-63 | /api/mapdata |
| 107 | `HeightBytes` | F-63 | /api/mapheight |
| 108 | `TilePath` | F-63 | /api/maptile |
| 110-122 | geometry `SegDist`, `Far`, `Inside` | F-63 | |
| 123-133 | `RiverBankDist` | F-65, F-60 | via InWater/WaterDist |
| 134-146 | `NearestRiver` | F-55 | Army.cs:265, eel nodes snap into the river |
| 147-152 | `InWater` | F-65, F-55, F-60, F-61 | Army.cs:80, 107; Foundry.cs:176, 240, 250 |
| 153-163 | `WaterDist` | F-65 | Army.cs:107 |
| 164-174 | `RoadDist` | F-65, F-55, F-60, F-61 | Army.cs:81, 108; Foundry.cs:178, 240 |
| 175-181 | `Height` | F-65 | Army.cs:115 |
| 182-188 | `Slope` | F-65 | Army.cs:109 |
| 190-191 | `SrcTile` | F-63 | |
| 193-208 | `Import` | F-63 | reads ue4ss\Mods\DomesdayBridge\data\survey\<level>\survey.json + capture.json (written by commands.lua:304-384), copies survey, builds ortho. Reached from the UI only via GameLink.capture -> importLevel (gamelink.js:94, 118) |
| 210-235 | `LoadCanonical` (gain LUT, transpose/flip) | F-63 | |
| 236-242 | `Quality`, `SaveJpeg` | F-63 | |
| 244-314 | `BuildOrtho` (finest level from captures, coarser levels by 2x2 merge, swap ortho_new -> ortho, write ortho.json) | F-63 | |
| 315-316 | closing braces | F-63 | |

#### `src\GameLink.cs`
220 lines as read. Editor <-> game link (find game, install bridge, run a bridge command, poll jobs) and the per-save retinue experience store.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-11 | header comment, usings, namespace | I-24 | |
| 12-21 | `GameLink` class: AppDir, cache fields, `UnixNow`, `Js` | I-24 | |
| 23-38 | `GameDir` | I-24 | data\settings.json "gameDir" (file does not exist now; documented in README_REPO.md:22), default Steam path, Steam libraries; cached 20 s |
| 39-41 | `Ue4ssDir`, `ModsDir`, `BridgeDir` | I-24 | only the Win64\ue4ss layout (install.ps1 also accepts the older Win64\Mods layout) |
| 43-55 | `ReadShared` | I-24 | |
| 57-71 | `Beat`, `ReadBeat`, `LiveLevel` | I-24, F-63 | parses io\heartbeat.txt (main.lua:153-154); LiveLevel used by /api/game/import |
| 73-81 | `StatusJson` | I-24 | found, dir, ue4ss, modInstalled, alive, ageSec, level, jobs, raw |
| 83-104 | `Install` | I-24, I-10 | copies `game\DomesdayBridge\Scripts\*.lua` into ue4ss\Mods\DomesdayBridge\Scripts, makes Scripts/io/data, sets `DomesdayBridge : 1` in mods.txt above "; Built-in keybinds". **Does not copy modules.txt** (bug, see unattr). Partial duplicate of install.ps1 |
| 106-129 | `LuaString`, `LuaLiteral` | I-24, F-62 | JSON value -> Lua literal |
| 131-154 | `Run` | I-24 | writes io\inbox.lua `return Bridge.json(Bridge.commands[cmd](args))`, waits for io\out_<id>.txt, splits output/result. Only named Bridge.commands, never free Lua |
| 156-166 | `Job` | I-24, F-63 | reads io\job_<name>.txt (main.lua:96) |
| 167 | end of GameLink | I-24 | |
| 169-173 | `RetinueXp` header, `FileFor` | F-62 | data\retinue\<slot>.json |
| 175-186 | `RetinueXp.Load` | F-62 | Army.cs:344, Foundry.cs:307 |
| 188-195 | `RetinueXp.Save` | F-62 | Army.cs:380 (setRetinueXp op) |
| 196-208 | `WriteLua` -> ue4ss\Mods\DomesdayBridge\data\retinue_xp.lua | F-62, F-08 | taken by F-08 in the game |
| 209-218 | `CopySlot` (experience follows Save-to-game into a new slot) | F-62, F-51 | Foundry.cs:307 |
| 219-220 | closing braces | I-24 | |


### Map A10: the editor's Mod page and game link (web\mod.js, web\modcatalog.js, web\gamelink.js)

#### `web\mod.js`
786 lines as read (line 786 is the empty line after the last statement). The editor's Mod page: connection state, Tuning cards built from modcatalog.js plus raw "All settings", the "In the game right now" blocks, Records and saves, Game updates. **IN FLIGHT, re-check later.**

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-7 | header comment | F-68, I-08 | names the three commands the page uses: overview, settings_set, settings_reset |
| 8 | `const ModPage = (() => {` | F-68 | module closure |
| 9-14 | constants `REFRESH_MS`, `SEND_DELAY_MS`, `FIRST_WORKPLACES`, `RANKS`, `OLD_MOD` | F-68 | RANKS used by workersBody (F-01) and stewardBody (F-06); OLD_MOD = text when a command is missing in an old mod |
| 15-31 | state `S` | F-68 | `S.auto` persisted in `store` key `mod.auto` |
| 32-49 | small helpers `isObj`, `obj`, `list`, `num`, `cap`, `sentence`, `count`, `clock`, `pretty`, `plain`, `tidy`, `decimalsOf`, `withUnit` | F-68 | `plain` rewrites the mod's developer wording ("module", "stewardship", "the ledger", "->") for players |
| 50-55 | `alive`, `onScreen`, `featureOf`, `setting` | F-68, I-24 | `setting(module,key)` reads a value from the last settings_list (used by retinue/diplomacy/events blocks) |
| 56-65 | `disclosure()` | F-68 | remembers open/closed `<details>` across redraws, lazy fill |
| 66-85 | request queue `ask`, `pump`, `run`, `refusal` | F-68, I-24 | one request at a time via `/api/game/run`; a change jumps the queue; `missing` = "attempt to call a nil value" (command absent in an older mod) |
| 86-115 | `failedPart`, `readModules`, `take` | F-68, I-03, I-08 | splits the overview answer into reports and settings_list; does not replace settings while a change is in flight |
| 116-127 | `refresh` | F-68, I-08 | the page's only read: command `overview` (15 s timeout); keeps old data on failure |
| 128-135 | `schedule`, `tick`, `refreshNow` | F-68 | 10 s auto refresh while on screen, not in a modal, not hidden |
| 136-171 | `change`, `resetAll`, `settle`, `markBusy` | F-68, I-03 | commands `settings_set` (value or reset:true) and `settings_reset`; toasts; optimistic value until re-read |
| 172-206 | `onOff`, `dial`, `resetButton` | F-68, I-03 | dial keeps decimals exact, debounces clicks 600 ms; `data-fk` keeps focus across redraws |
| 207-237 | `settingRow`, `rawRow` | F-68, I-03 | curated row (catalogue label, help, scale/unit) and raw-name row for settings without a catalogue entry |
| 238-271 | `featureCard` | F-68, I-03 | master switch in the heading; catalogue entries skipped when the game no longer reports them or their kind differs; the rest under "All settings (n, by their raw names)"; "Reset all" |
| 272-297 | `typingInTuning`, `drawTuningIfDue`, `drawTuning` | F-68 | known features in catalogue order, then unknown modules (e.g. compat, editor) as plain cards; two balanced columns |
| 298-348 | shared live pieces: `data`, `titleOf`, `cell`, `offChip`, `byName`, `gap`, `troubles`, `dumps`, `block` | F-68, I-08 | `troubles` lifts any `*error*`/`*problem*` field (also in `d.panel`, `d.errors`) into a warning; `dumps` = raw JSON under "Details" |
| 349-415 | `retinueBody` | F-08, F-09, F-10, F-11, F-12, F-13 (B-07, B-08, B-09, B-10, B-11) | main report `retinue` (F-08); joins `quirks_status` (F-09), `training_status` (F-10), `service_record_status` (F-11), `retinue_skills_status` (F-12, tiers, chosen skills, Ctrl keys), `retinue_ui_status` (F-13 ranks); reads settings retinue_skills.keyToChoose and retinue_ui.clickToChoose |
| 416-449 | `workersBody` | F-01, F-02, F-03 | `workshop_expertise_status`: people by best rank, workplace table (first 12, "Show all"), pace measured, household gifts, crafts shortened |
| 450-478 | `stewardBody` | F-06, B-12 | `stewardship_status`: stock bar, state chip (Resting/Paused by you/Working/Idle), floor, hard minimum, resume level, "Advice only" chip when ENFORCE off |
| 479-498 | `oxBody` | F-07 | `animal_handling_status`: drivers, levels, plough-days, balks, recent events |
| 499-515 | `unfinishedBody` | F-19, F-20 | `buildings_wip_status` table plus facts from `frontier_status` (tier-3 armour, hidden squad skills, note) |
| 516-530 | `keysBody` | B-05 | `keys_status`: stand-in key, seen counts, repairs |
| 531-553 | `recordsBody` | I-04 | `records_status`: loaded save, where its records came from (incl. parked copies), last save recorded, saves table |
| 554-590 | `diplomacyBody` | F-14, F-15, F-16, B-06 | `diplomacy_status`: lords table (friendship, character, debts, oaths, kin, mood, answer due), good name, lately; warns when BUILD_ROWS / SEND (shipped off) block answers. B-04 (letter-screen relations) is not shown here |
| 591-609 | `eventsBody` | F-17, F-18 | `events_status`: waiting event, next in days, settlement too small (reads setting events.MIN_PEOPLE), lately; warns when BUILD_ROWS / RAISE (shipped off) |
| 610-647 | `fieldsBody` | F-04, F-05 | `farm_fields_status`: farmhouse table (own fields, work area, safety stage "Limit eased", sightings), counts, how-to text |
| 648-666 | `popupsBody` | B-01 | `popups_status`: royal tax last shown / shown / accepted, messages seen, the words. B-02 (empty pictures) and B-03 (message scrolls: `messageScrolls` field exists in the report) are not shown, only in "Details" |
| 667-688 | `compatBody` | I-07 | `compat_status`: game version and update, modules switched off / paused / forced on / out of date, extras ("warnings"); tells the player FORCE_ON_ settings live on the raw "Compat" card |
| 689-704 | `BLOCKS` table | F-68, I-08 | 12 blocks: Game updates (I-07), Retinue (F-08..F-13), Workers (F-01..F-03; owns workshop_panel_status, workshop_families_status too), Hunting and fishing (F-06), Ox driving (F-07), Farmhouse fields (F-04/F-05), Unfinished parts (F-19/F-20), Diplomacy (F-14..F-16), Village events (F-17/F-18), Royal tax message (B-01), Keyboard (B-05), Records and saves (I-04). No block for editor_status (I-09) or weather (F-21): they fall to "Other reports from the mod" |
| 705-729 | `drawStamp`, `drawLive` | F-68 | freshness line; redraw only if HTML changed; keeps `<pre>` scroll |
| 730-759 | `drawConnection`, `onLink` | F-68, I-24 | found / installed / running facts, "Game link…" button; reset on link change |
| 760-779 | `mount` | F-68, I-23 | page, jump buttons (anchors `tuning`, `in` from UI.section), Connection / Tuning / In the game right now sections, auto-refresh checkbox |
| 780-782 | `return { mount, onLink, state: S }` and close | F-68 | `state: S` is exported but `ModPage.state` is referenced nowhere (debug handle) |
| 783-786 | `Views.mod` registration, `D.on('gamelink', ...)` | F-68, I-23 | |

#### `web\modcatalog.js`
256 lines as read (257 is the empty last line). Plain-language names, help texts and ranges for each feature's settings; the Mod page draws one Tuning card per entry. **IN FLIGHT, re-check later.**

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-18 | header comment (entry format, scale, say, text, group) | F-68, I-03 | |
| 19 | `const MOD_CATALOG = [` | F-68 | |
| 20-50 | `workshop_expertise` "Worker experience" | F-01, F-02, F-03 | keys: ENABLE_WORKED_DAYS, XP_RATE, POINTS_PER_WORKING_DAY, POINTS_PER_CRAFT, CRAFT_FACTOR_MULTI_INPUT, CRAFT_FACTOR_ARMS, POINTS_PER_YARD_DAY, HEAD_START_SHARE, HEAD_START_MAX (F-01); ENABLE_SPEED_BONUS, MAX_STROKE_SHARE, ENABLE_WALK_BONUS, MAX_WALK_BONUS, ENABLE_THRIFT, ENABLE_EXTRA_OUTPUT, EXTRA_OUTPUT_MASTER, ENABLE_YARD_BONUS, MAX_HOUSEHOLD_SHARE (F-02); PANEL_ENABLED, ENABLE_PEOPLE_TAB, ENABLE_FIGURES, ENABLE_ROWS (F-03). No master switch. All exist and are read |
| 51-72 | `animal_handling` "Ox driving" | F-07 | master ENABLED; XP_RATE, BALK_NOVICE..BALK_MASTER, BOON_EXPERT, BOON_MASTER, DAYS_APPRENTICE..DAYS_MASTER. Help's 30% / 15% limits match MAX_BALK / MAX_BOON (mod_animal_handling.lua:79-80). All read |
| 73-88 | `stewardship` "Sustainable hunting and fishing" | F-06 | master ENABLED; ENFORCE, FLOOR_SHARE_NOVICE, FLOOR_SHARE_MASTER, HARD_MIN_SHARE, HARD_MIN_ANIMALS, RESUME_BAND_SHARE, RESUME_BAND_MIN. All read |
| 89-97 | `retinue` "Retinue experience" | F-08 | GAIN_SCALE, MAX_BONUS, FULL_XP (settings declared in commands.lua:408, clamped 410-412). All read. FULL_XP must be kept equal to retinue_ui.fullXp by hand |
| 98-114 | `training` "Soldier training" | F-10 | master ENABLED; PER_DAY_IDLE, PER_DAY_RALLIED (scale 100: "in 100 days"), PER_XP, MELEE_CAP, ARCHERY_CAP, MELEE_ATT_MAX, MELEE_BLOCK_MAX, ARCHERY_RANGED_MAX. All read |
| 115-123 | `quirks` "Retainer quirks" | F-09 | master enabled; scale, maxPerStat. All read |
| 124-143 | `service_record` "Service records" | F-11 | master enabled; earnQuirks, veteranBattles, garrisonDays, garrisonSpread, heavyShare, heavyMinDead, countRouts, routTicks, cowardRouts, minBattlesBetweenChanges, maxChangesPerRetainer. All read (as `C.` / `cfg.` in the module) |
| 144-156 | `retinue_skills` "Retinue skill tree" | F-12 | master enabled; maxPerStat, lockWhileEngaged, keyToChoose, keyNextTier, keyNextSkill (keys read only at load, mod_retinue_skills.lua:418-420, as the help says). All read |
| 157-170 | `retinue_ui` "Retinue screen" | F-13 (B-08, B-11) | master enabled; showSkills, clickToChoose, showFoes, replaceBar, showHeadingRank, fullXp, noticeSeconds. All read |
| 171-177 | `buildings_wip` "Unfinished buildings" | F-19 | SHOW_IF_COMPLETE (read mod_buildings_wip.lua:214) |
| 178-183 | `frontier` "Other unfinished systems" | F-20 | master enabled; no settings listed |
| 184-205 | `diplomacy` "Diplomacy" | F-14, F-15, F-16, B-04, B-06 | master ENABLED; BUILD_ROWS, SEND, LORDS_WRITE, WRITE_EVERY_DAYS, ANSWER_OLD_LETTERS (F-14); ANSWER_WITHIN_DAYS (F-16); SHOW_RELATIONS (B-04); COURIER_DAYS_MIN/MAX (F-14); GIFT_STRENGTH, PACT_DAYS, LOAN_DAYS, LOAN_INTEREST (F-15). All read |
| 206-222 | `events` "Village events" | F-17, F-18 | master ENABLED; BUILD_ROWS, RAISE, DAYS_MIN, DAYS_MAX, REPEAT_AFTER_DAYS, MIN_PEOPLE, SCALE (F-17); ANSWER_WITHIN_DAYS (F-18). All read |
| 223-230 | `keys` "A key for ALT" | B-05 | master ENABLED; ALT_KEY (text). Fallback to B matches mod_keys.lua:109-111 |
| 231-243 | `farm_fields` "Farmhouse fields" | F-04, F-05 | master ENABLED; PICK_BY_PLACING, POINT_MAX_M, PICK_SLACK_M, IDLE_DAYS, UNWORKED_DAYS (F-04); SHOW_ON_PANEL (F-05). All read |
| 244-255 | `popups` "Messages" | B-01, B-02, B-03 | master ENABLED; FILL_ROYAL_TAX, ROYAL_TAX_MIN_DAYS, HIDE_ROYAL_TAX (B-01); HIDE_EMPTY_PICTURE (B-02); TIDY_MESSAGE_SCROLLS (B-03). All read |
| 256 | `];` | F-68 | |

#### `web\gamelink.js`
122 lines as read (123 is the empty last line). The game-link pill in the top bar and its dialog: find the game, install the bridge, map capture through the bridge's `survey` command.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-3 | header comment | I-24, F-63 | |
| 4-7 | `const GameLink = {` state `st`, `supported`, `timer`, `busy`, `panel` | I-24 | |
| 8-18 | `label()` | I-24 | five states: unsupported, checking, not found, not installed, not running, connected |
| 19-25 | `renderPill()` | I-24, I-23 | `#btnLink` in the top bar |
| 26-39 | `poll()` | I-24, F-63 | GET `/api/game/status`; 404 = older program; emits `gamelink` (Mod page listens); reloads MapData when a newer program appears; 4 s / 7 s / 30 s cadence |
| 40-45 | `open()` | I-24 | dialog |
| 46-60 | `fill()` status rows | I-24 | Manor Lords dir, UE4SS, mod installed (Install / Reinstall button), running game |
| 61-70 | `fill()` "Map capture" section | F-63 | warns when the game's map differs from the open save's |
| 71-72 | `fill()` "Technical details" (heartbeat `raw`) and end | I-24 | |
| 73 | `ago(sec)` | I-24 | also used by mod.js:750 |
| 74-80 | `install(btn)` | I-24 | POST `/api/game/install` (GameLink.Install copies the bridge) |
| 81-99 | `capture(btn, box)` | F-63 | POST `/api/game/run` cmd `survey` {tiles:4, px:2048} (commands.lua:296 exists, accepts these args) |
| 100-114 | `follow(job, ...)` | F-63, I-24 | polls `/api/game/job?name=`; `anyAge` parameter is never passed by any caller (always undefined) |
| 115-121 | `importLevel(level, say)` | F-63, F-54 | POST `/api/game/import`, reloads MapData, switches Atlas base to imagery |
| 122 | `};` | I-24 | |

#### Cross-check: bridge commands the page and the link call

| Caller | Command | Exists in Lua |
|---|---|---|
| mod.js:121 | `overview` | yes, commands.lua:181 (collects every `*_status`, `retinue`, `settings_list`) |
| mod.js:141 | `settings_set` | yes, commands.lua:127 |
| mod.js:156 | `settings_reset` | yes, commands.lua:149 |
| gamelink.js:90 | `survey` | yes, commands.lua:296 |
| mod.js reports read from overview | `settings_list`, `retinue`, `compat_status`, `records_status`, `quirks_status`, `training_status`, `service_record_status`, `retinue_skills_status`, `retinue_ui_status`, `workshop_expertise_status`, `stewardship_status`, `animal_handling_status`, `farm_fields_status`, `buildings_wip_status`, `frontier_status`, `diplomacy_status`, `events_status`, `popups_status`, `keys_status` | all exist (commands.lua:109/676/1420/1234; each mod_*.lua) |
| overview also returns (no block of its own) | `editor_status` (mod_editor.lua:122) -> "Other reports from the mod"; `workshop_panel_status`, `workshop_families_status` -> Workers "Details" | |

No command the page or the link expects is missing from the Lua. Report field names read by each block were spot-checked against the Lua (`field =` present in the module): none missing.

#### Settings without a catalog entry

These CONFIG keys are reported by `settings_list` (only number / true-false / text values; table values such as ARMS_ITEMS, WALK_BY_RANK, THRIFT_BY_RANK, YARD_BY_RANK, LABOR_POINTS_BY_RANK, FORCE_SHOW, hiddenSkills, tiers, ranks are never reported) and show on the Mod page only under "All settings" by raw name.

| Module (file:line of CONFIG) | Keys without a catalogue entry | Notes |
|---|---|---|
| workshop_expertise (mod_workshop_expertise.lua:44-147) | ENABLE_ITEM_VALUES, EXPERTISE_MULTI_INPUT, EXPERTISE_ARMS, EXPERTISE_ITEM_MAX, MAX_ACCRUAL_DAYS, LOOK_EVERY_TICKS, POINTS_PER_WORKED_DAY, CRAFT_FACTOR_PLAIN, MAX_CRAFT_CREDIT, OLD_SCALE_DIVISOR, RECENT_WORK_DAYS, FORGET_PERSON_REAL_DAYS, POINTS_PER_DAY, MAX_DAYS_PER_STEP, FORGET_FAMILY_DAYS, RANK_SIZE, EXPERTISE_CAP, MIN_STROKES, CALIBRATION_CRAFTS, DOUBLE_COUNT_RATIO, MAX_GIFTS_PER_SCAN, MAX_PRODUCE_GAP_DAYS, SCAN_EVERY_TICKS, SCAN_BUDGET_MS, ITEM_RECHECK_TICKS, FORGET_AFTER_TICKS, SAVE_EVERY_SECONDS, PANEL_MAX_CHARS (28) | OLD_SCALE_DIVISOR, POINTS_PER_DAY, POINTS_PER_WORKED_DAY are one-time migration constants; ENABLE_ITEM_VALUES (and the EXPERTISE_* item values it governs) is a retired, switched-off mechanism |
| animal_handling (mod_animal_handling.lua:48-75) | FORGET_REAL_DAYS | |
| stewardship (mod_stewardship.lua:40-61) | RECOVERY_CATCH_SHARE, RANK_SIZE, SENIORITY_DAYS_PER_RANK, SCAN_EVERY_TICKS, SQUAD_ID_SCAN, SAVE_EVERY_SECONDS, GROWTH_LOG | |
| retinue (commands.lua:408) | none | |
| training (mod_training.lua:16-33) | MELEE_BASE, ARCHERY_BASE, MAX_XP_STEP, MAX_DAYS_STEP, BONUS_STEP, EVERY_TICKS, SAVE_EVERY_SEC | |
| quirks (mod_quirks.lua:12-18) | scanEveryTicks, useLedgerFallback | |
| service_record (mod_service_record.lua:48-75) | rosterEveryTicks, battleQuietSeconds, softOnlyMaxSeconds, minFightTicks, maxXpStep, missingScans, keepSignals, keepBattles, maxRecords, maxLineChars | |
| retinue_skills (mod_retinue_skills.lua:27-59) | scale, surveyEveryTicks, markerSeconds | `scale` (1000) is display-only |
| retinue_ui (mod_retinue_ui.lua:24-54) | baseXp, dimOpacity, maxFoesLines, maxLineChars, maxServiceLines, tierTooltips, skillTooltips, slotChosenOpacity, slotOpenOpacity, slotLockedOpacity, hideUnusedSlots, openGraceSeconds, otherModulesSeconds, applyInHook | baseXp duplicates commands.lua BASE_XP |
| buildings_wip (mod_buildings_wip.lua:13-23) | AUDIT_EVERY_TICKS, CONTROL_ROW | |
| frontier (mod_frontier.lua:10-20) | cacheSeconds, tier3ArmourItem, tier3HelmetItem | tier3HelmetItem is read by no code |
| diplomacy (mod_diplomacy.lua:28-44) | PICK_WRITE | |
| events (mod_events.lua:19-29) | none | NOTE_DAYS (line 30) is a local outside CONFIG, so not a setting |
| keys (mod_keys.lua:13-16) | none | |
| farm_fields (mod_farm_fields.lua:51-63) | MARGIN_M, GUARD_M, SCAN_EVERY_TICKS, FORGET_AFTER_SCANS | |
| popups (mod_popups.lua:14-21) | none | |
| editor (mod_editor.lua:18-23), whole module has no catalogue feature | ENABLED, OPEN_BROWSER, STOP_WITH_GAME, EDITOR_EXE | drawn as an "Editor" card with "A feature this page does not know yet" (I-09) |
| compat (commands.lua:1308-1314), whole module has no catalogue feature | CHECKS_ON, FORCE_ON_<contract> for every contract that is not reportOnly | drawn as a "Compat" card with raw names (I-07); compatBody's help text points the player there |


### Attribution map, group A11 (Atlas web UI, map data, soil re-roll)

Note on IDs: "F-64 Map labels" is read here as the user's own names for numbers (D.labels: building types, goods, crop layers,
the "Names for numbers" / rosetta dialog), and "map notes" as D.mapNotes (traced roads + picture underlay). F-69 is new (Field check).

#### `web\atlas.js`
352 lines as read. Atlas part 1: shared constants, Atlas state and prefs, coordinates, view, mounting the map chrome (tool bar, zoom bar, layers popover, legend, status bar, hints), add menu.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-2 | header comment | F-54 | names the four atlas files |
| 3 | `HALF, GN, CELL` | F-54, F-59 | map half-size (cm), fertility grid size 1024, cell 250 cm; globals used by all atlas files and soilroll.js |
| 4-17 | `RES`, `RES_ORDER` | F-54, F-55 | nine node kinds: label, colour, icon; RES_ORDER also used by dialogs.js |
| 18 | `BANDIT` | F-61 | bandit-camp marker style; used in render, input, inspector, dialogs, notes, realm |
| 19 | `CROP_COL` | F-59 | crop layer colours |
| 20-26 | `resLabel`, `nodeName`, `resBadge` | F-54, F-55, F-61 | global helpers, also used by views.js, realm.js, dialogs.js |
| 27-35 | `Atlas` state: view, tool, sel, hover, drag, field, measure, placing, swapFrom, mouse, warn, `brush`, `bands`, offscreen canvases, lineMask, mounted | F-54; brush/bands F-59; field F-69; measure F-54; placing/swapFrom F-55; warn F-65 | brush keys mode/radius/strength/hard/ch/level/protect all read in brushPanel/dab |
| 36-40 | `LAYERS` (layer menu groups) | F-54, F-63, F-64, F-57 | |
| 41 | `layers` defaults + store | F-54 | keys: hill (F-54/F-63), water (F-63), veins, trees (F-54), nodes (F-55), kids (F-55; only drawn when nodes is also on), buildings (F-56), units (F-54), bandits (F-61), mapRoads (F-63), roads (F-54), known (F-64), borders, tint, labels (F-57), names (F-54), gridl (F-54), underlay (F-64). All read in render. |
| 42 | `prefs` defaults + store | F-54, F-59, F-63 | keys: base (F-54/F-63), soilOn, soilOpacity, soilMode, crop (F-59), brightness, contrast (F-63), inspOpen (F-54). All read. |
| 43 | `savePrefs` | F-54 | also called by gamelink.js |
| 44-67 | coordinates: `sx sy wx wy`, `cellAt`, `soilAt`, `regionAt`, `zAt`, `campDist`, `base`, `soilVisible` | F-54; soilAt F-59; zAt F-63; base F-63 | regionAt fallback duplicates the nearest-centre loop in atlas-render.js:98 and soilroll.js:43-54 |
| 68-107 | view: `fit`, `focus`, `centre`, `zoomAt`, `zoomBy`, `goHome`, `select`, `posOf` | F-54 | select rebuilds region tint (F-57) |
| 108-118 | `TOOLS` | F-54, F-55, F-59, F-69, F-64 | select, hand, add, brush, field, measure, road; keys handled in app.js:87 |
| 119-150 | `mount` | F-54 | builds canvas, tool/zoom bars, inspector toggle, legend, scale, hint, tip, status |
| 151-161 | `resize`, `inspOpen`, `showInspector` | F-54 | |
| 162-174 | `setTool` | F-54 | opens brush/road panel |
| 175-179 | `setCursor` | F-54 | |
| 180-187 | `cancelModes` | F-54, F-55, F-65 | |
| 188-200 | `hint` | F-54, F-55, F-64 | includes underlay line-up instructions |
| 201-214 | data hooks `onWorld`, `onGrid`, `onTerrain`, `onMapData` | F-54, F-59, F-63 | |
| 215-248 | `toggleLayers` (popover) | F-54, F-63, F-59, F-64 | base map imagery/terrain/soil, brightness/contrast, soil overlay, layer checks; link to GameLink capture (F-63) |
| 249-268 | `soilSelect` | F-59 | soil colour modes |
| 269-273 | `showSoil` | F-59 | used by brushPanel, soilroll.js, views.js |
| 274-284 | `legend` | F-59 | |
| 285-297 | `buildStatus` | F-54 | |
| 298-310 | `status` | F-54, F-59, F-63 | cursor position, region, soil, height (real or "est."), distance to camp |
| 311-319 | `showWarn` | F-65 | placement warnings in the status bar |
| 320-330 | `addItems` | F-55, F-61 | rows for the add menus |
| 331-333 | `addMenu` | F-55, F-61 | |
| 334-339 | `startPlacing` | F-55, F-61 | also called by dialogs.js, realm.js |
| 340-348 | `addAt` | F-55, F-61 | ops addNode / addBandits (Server.cs:192/198) |
| 349-350 | end of `Atlas` | F-54 | |
| 351-352 | `D.on(...)` hooks | F-54, F-59, F-63, F-64 | world, grid, terrain, notes, mapdata, tile |

#### `web\atlas-render.js`
568 lines as read. Atlas part 2: rasters built from the save, frame scheduling, the map frame, markers/labels, tool overlays, save thumbnail.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-2 | header, IIFE start | F-54 | |
| 3-8 | `TAU`, `FONT`, `COL` | F-54 | |
| 9-17 | `lut` (colour ramp builder) | F-54, F-59 | |
| 18-26 | `polyPath`, `roundRect` | F-54 | |
| 27-29 | `Object.assign(Atlas, { COL,` | F-54 | `Atlas.COL` export is never read outside the closure (unused) |
| 30-36 | `buildLuts` | F-54, F-59 | heat ramp (soil), land ramp (plain base), composite gamma |
| 37-51 | `colorRect` | F-59 | soil picture modes composite/best/rating/rich/overall/crop; also called by dab |
| 52-56 | `buildSoil` | F-59 | |
| 57-63 | `buildPlain` | F-54 | drawn terrain base when no imagery |
| 64-72 | `buildLineMask` | F-59 | brush "keep roads and streams"; same algorithm as soilroll.js:33-42 on a different input |
| 73-90 | `buildHill` | F-54, F-63 | hill shading from captured heights or the save-based estimate |
| 91 | `mapBox` | F-63, F-54 | ortho bounds or full square |
| 92-156 | `buildRegions` | F-54, F-57, F-63 | region raster (flood from captured borders, else nearest centre), Voronoi outline fallback |
| 157-171 | `buildTint` | F-57 | holder colour wash, selected region highlighted |
| 172-179 | `draw` | F-54 | rAF + timeout scheduler |
| 180-186 | `renderNow` | F-54 | |
| 187-193 | `updateScale` | F-54 | scale bar, px/m in status |
| 194-218 | `render`: setup + base map | F-54, F-63, F-59, F-64, F-57 | imagery tiles, soil base/overlay, hill, picture underlay, region tint |
| 219-240 | `render`: water, grid, veins, fallen trees | F-63, F-54 | |
| 241-269 | `render`: roads | F-63, F-54, F-64 | map roads (survey), roads you built (save), traced roads (mapNotes) + survey built roads + learnedRoads points |
| 270-283 | `render`: borders, clip end, map frame | F-54, F-63 | |
| 284-306 | `render`: buildings | F-56 | footprints or dots; pond buildings drawn with their node |
| 307-324 | `render`: node pieces (kids), units | F-55, F-54 | kids needs layers.nodes too |
| 325-343 | `render`: region names | F-57 | label dodges markers; stores labelPos for picking |
| 344-352 | `render`: ponds | F-55 | |
| 353-363 | `render`: bandit camps and loose herds | F-61 | |
| 364-369 | `render`: resource markers | F-55 | |
| 370-376 | `render`: camp marker, overlays call | F-54 | |
| 377-386 | `layerAlpha` | F-54 | |
| 387-412 | `drawTiles` | F-63 | imagery tile pyramid, ancestor stand-ins, brightness/contrast |
| 413-441 | `badge` | F-54, F-55, F-61 | |
| 442-452 | `label`, `tag` | F-54 | |
| 453-475 | `regionLabelSize`, `drawRegionLabel` | F-57 | name, holder, strength badges |
| 476-487 | `drawOverlays`: setup, line to camp | F-54 | |
| 488-494 | overlays: pond resize handle | F-55 | |
| 495-524 | overlays: dragging node/squad/building, pond resize | F-55, F-61, F-56, F-65 | warning tag beside the ghost |
| 525-531 | overlays: placing ghost | F-55, F-61, F-65 | |
| 532-533 | overlays: road pen, underlay alignment points | F-64 | |
| 534-538 | overlays: field rectangle | F-69 | |
| 539-545 | overlays: measure | F-54 | |
| 546-552 | overlays: brush circle | F-59 | |
| 553-566 | `poster` | F-51 | 1024x256 save thumbnail; called by dialogs.js:73 export |
| 567-568 | end of Object.assign / IIFE | F-54 | |

#### `web\atlas-input.js`
420 lines as read. Atlas part 3: mouse, picking, tooltips, context menus, drag commits, soil brush, traced roads and picture underlay.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-2 | header, `Object.assign(Atlas, {` | F-54 | |
| 3-16 | `bindInput` | F-54 | wheel, mouse, context menu, dblclick zoom, mouseleave |
| 17-20 | `pos` | F-54 | |
| 21-39 | `pondHandle` | F-55 | pond centre/mean radius (computed again at 293-295 and atlas-inspector.js:119-121) |
| 40-47 | `inPoly` | F-54 | duplicates MapData.inPolygon (mapdata.js:101) on a flat array |
| 48-53 | `squadShown` | F-61 | |
| 54-78 | `pick` | F-54, F-55, F-56, F-57, F-61 | |
| 79-88 | `describe` | F-54 | hover tooltip text |
| 89-91 | `startPan` | F-54 | |
| 92-131 | `down` | F-54, F-55, F-56, F-61, F-59, F-69, F-64 | starts drag/pond resize/swap (op swapNodes), brush (blocked while a soil roll preview is open), field, measure, pen, align |
| 132-165 | `move` | F-54, F-55, F-61, F-65, F-69 | drag, live Place.check warnings, hover |
| 166-185 | `up` | F-55, F-56, F-61, F-64, F-59, F-69 | ops moveNode/moveBuilding/moveSquad/resizePond; saves traced road; ends brush stroke |
| 186-190 | `revealSelection` | F-54 | |
| 191-199 | `commitPlacing` | F-55, F-61 | op cloneNode or addAt; Shift keeps placing |
| 200-204 | `tooltip`, `moveTip` | F-54 | |
| 205-222 | `contextMenu` | F-54 | |
| 223-227 | `copyCoords` | F-54 | |
| 228-247 | `groundMenu` | F-55, F-61, F-65, F-54 | add here, measure from here, centre, copy |
| 248-289 | `objectMenu` | F-55, F-61, F-56, F-57, F-60, F-53 | focus, duplicate, rich (setRich), swap, pond size, herd size (setAmount), fighters (setSquadSize), rename (renameRegion), open in Ledger (F-53), compose home region (F-60), delete |
| 290-291 | `startClone`, `startSwap` | F-55 | |
| 292-298 | `askPondSize` | F-55 | resizePond |
| 299-310 | `deleteSelection` | F-55, F-61, F-56 | deleteNode (no confirm), deleteSquad/deleteBuilding (confirm); also bound to Del in app.js |
| 311-326 | `brushPanel` | F-59 | |
| 327-351 | `dab` | F-59 | paints D.grid in place; smooth mode reads outside the grid at rows 1 / GN-2 (see unattr) |
| 352-359 | `endStroke` | F-59 | POST /api/paint (Server.cs:117), one undo step |
| 360-372 | `roadDist` | F-65, F-64 | distance to traced roads and learnedRoads; only caller is Place.local (mapdata.js:173) |
| 373-395 | `roadPanel` | F-64 | traced-roads undo/clear; underlay load/line up/remove (POST /api/underlay empty body), opacity |
| 396-409 | `loadUnderlay` | F-64 | POST /api/underlay (Server.cs:106) |
| 410-419 | `finishAlign` | F-64 | two-landmark similarity transform |
| 420 | end of Object.assign | F-54 | |

#### `web\atlas-inspector.js`
275 lines as read. Atlas part 4: the details panel beside the map.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-2 | header, `Object.assign(Atlas, {` | F-54 | |
| 3-16 | `inspect` | F-54 | dispatch by selection kind |
| 17-29 | `panelHead`, `sec`, `iconBadge`, `soilRow` | F-54, F-59 | |
| 30-33 | `nodeRow` | F-55 | |
| 34-38 | `placeNotes` | F-65 | |
| 39-59 | `audit` | F-65 | nodes in water / near roads; also called by dialogs.js:15 (export) and views.js:140. `tracedDist` duplicates Atlas.roadDist's segment loop |
| 60-97 | `inspectHome` | F-54, F-65, F-63, F-60, F-59, F-64, F-61, F-62, F-66 | summary, placement warnings or "capture the map" link, nearby resources, Shape this save (compose / reshuffle F-60, Re-roll soil F-59, Names for numbers F-64), tips. Retinue link -> Views.retinueDialog (F-61/F-62), bandit count -> realm page (F-66) |
| 98-136 | `inspectNode` | F-55, F-65, F-59 | stock (setAmount), rich (setRich + syncTag), pond radius (resizePond), actions |
| 137-182 | `inspectRegion` | F-57, F-59, F-61, F-62 | name, approval/public order/wealth/dev points via D.set (/api/set), retinue roster, strengths (regionTags), soil ops rich/poor/amplify (op soil, Soil.cs), Re-roll, resources and bandit camps here |
| 183-211 | `inspectBuilding` | F-56, F-64, F-62 | type name label (D.labels), goods (setGood), delete |
| 212-231 | `inspectSquad` | F-61, F-65 | size stepper (setSquadSize) |
| 232-250 | `inspectCamp` | F-54, F-60, F-62 | |
| 251-274 | `inspectField` | F-69 | average/worst fertility per crop + sowing advice |
| 275 | end of Object.assign | F-54 | |

#### `web\mapdata.js`
195 lines as read. Map data captured from the game (imagery tiles, survey lines, heights) and placement checks.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-3 | header comment | F-63 | |
| 4-8 | `MapData` state | F-63 | `supported` only read inside load (line 12); `rev` is written (31) and never read |
| 9-32 | `load` | F-63 | GET /api/mapdata, /api/mapheight (Server.cs:155-156); emits 'mapdata'; called from core.js:111, gamelink.js |
| 33-50 | `lines` | F-63 | normalises survey polylines |
| 51-69 | `buckets` | F-63 | Path2D by width |
| 70-82 | `build` | F-63 | roads/built/rivers/borders/lakes paths |
| 83 | `has` | F-63 | |
| 84-100 | `nearest` | F-65 | |
| 101-108 | `inPolygon` | F-65 | duplicates Atlas.inPoly |
| 109-116 | `probe` | F-65 | water / river / road distance; used by audit and Place.local |
| 117-125 | `heightAt` | F-63 | |
| 126-130 | `slopeAt` | F-65 | steep-ground warning |
| 131-133 | `tileUrl` | F-63 | GET /api/maptile (Server.cs:157) |
| 134-147 | `tile` | F-63 | `rec.failed` set (140), never read |
| 148-152 | `prune`, end of MapData | F-63 | tile cache cap |
| 153-158 | `Place` header, state, `clearance` | F-65 | clearances match Army.cs:268 |
| 159-168 | `judge` | F-65 | flags "in water" for every kind, Fish/Eel included (audit exempts them) |
| 169-177 | `local` | F-65 | |
| 178-192 | `check` | F-65 | GET /api/placecheck (Server.cs:153), debounced |
| 193-195 | `cancel`, `summary`, end | F-65 | |

#### `web\soilroll.js`
213 lines as read. Soil re-roll: generate a new fertility layout in the browser, preview it on the map, write it with Keep.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-8 | header comment | F-59 | |
| 9-10 | `SoilRoll` state | F-59 | |
| 11-30 | `open` | F-59 | from inspector (map/home/region scope), views.js palette |
| 31-42 | `prepLines` | F-59 | line mask from (crop - rich lift) sum; parallel to Atlas.buildLineMask |
| 43-54 | `prepRegions` | F-59 | nearest-centre regions (not the border-flooded Atlas.regionMap) |
| 55 | `scopeRegion` | F-59 | |
| 56-58 | `rng` | F-59 | mulberry32-style PRNG |
| 59-79 | `noise` | F-59 | value noise, 3 octaves |
| 80-93 | `blur` | F-59 | box blur for soft region edges |
| 94-102 | `weights` | F-59 | |
| 103-118 | `remap` | F-59 | histogram match to the original per-crop distribution, richness gain |
| 119-130 | `generate` | F-59 | crop variety mixing |
| 131-140 | `campStats` | F-59 | within 400 m of camp |
| 141-153 | `roll` | F-59 | `this.ms` written (149), never read |
| 154-167 | `commit` | F-59 | POST /api/paint (Server.cs:117), one undo step |
| 168-172 | `close` | F-59 | |
| 173-202 | `draw` (panel) | F-59 | |
| 203-207 | `D.on('grid'/'world')` | F-59 | drop the preview when soil or save changes |
| 208-213 | Esc keydown handler | F-59 | comment says "not while typing"; code does not check that |


### Map A12: editor web shell (core, ui, views, dialogs, realm, notes, icons, app, index.html, style.css)

All paths relative to <repo>. None of these files is in flight. All `/api/*` calls made from these files exist in src\Server.cs (status, world, grid, terrain, mapnotes, underlay, open, labels GET/POST, op, set, array, undo, redo, tree, search, schema, library, thumb, reveal, maps, mapdata, foundry, analysis, compose, journal, export, game/run). Every `/api/op` type used here (setDate, renameRegion, setSquadSize, deleteSquad, setUnit, setRetinueXp, reshuffle) has a case in Server.cs Op(). The bridge command `retinue` used by realm.js exists (commands.lua:676).

#### `web\core.js`
295 lines as read. Shared state, DOM helpers, API client, toasts, dialogs, calendar helpers, label/notes loading and the property-tree component.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1 | header comment | I-23 | accurate |
| 2-6 | `D` state object | I-23 | world/status (I-22), grid (F-59), terrain (F-54), analysis (F-66), labels (F-64), listeners, view |
| 7-35 | DOM helpers `h`, `$`, `put`, `fmt`, `m`, `dist`, `pct`, `clamp`, `store` | I-23 | all used across web\*.js; `store` only by atlas.js and mod.js |
| 36-39 | `D.on` / `D.emit` event bus | I-23 | events: world, grid, terrain, notes, gamelink, mapdata, tile |
| 40-51 | `D.toast` | I-23 | max 4, auto-hide |
| 52-68 | `D.api` get/text/bin/post | I-20, I-23 | `raw` post used by /api/paint (F-59) |
| 69-76 | `D.friendly` | I-23 | turns "unknown operation/endpoint" into "program older than page" |
| 77-95 | `D.run`, `D.op`, `D.set`, `D.arr`, `D.undo`, `D.redo` | I-23, I-22, F-53, F-52 | `D.run` options `noRefresh` and `refreshOnError` are never passed by any caller |
| 96-113 | `D.refresh` | I-23, I-22, F-54, F-59, F-64, F-63 | reloads status/world, grid, terrain; loads map notes; starts `MapData.load` |
| 114-128 | `D.mapNotes`, `D.loadNotes`, `D.saveNotes` | F-64 | per-map roads and underlay picture |
| 129-137 | `D.openSlot` | F-50, F-54 | opens save then jumps to Atlas |
| 138-145 | `D.loadLabels`, `D.saveLabels` | F-64 | /api/labels |
| 146-151 | name helpers | F-64, I-23 | `D.goodName` (146) is never called (dead); buildingName/cropName F-64; regionName/lordName/levelName I-23 |
| 152-194 | `D.modal`, `D.closeModal`, `D.modalOpen`, `D.dialog`, `D.ask`, `D.prompt` | I-23 | |
| 195-204 | calendar helpers `dayToDate`, `dateToDay`, `season`, `dateText` | F-58, I-23 | dateText also used by header chip and Foundry/Atlas |
| 205-211 | `D.tree` setup | F-53 | used by Ledger (F-53), Rules (F-71), Chronicle (F-70); option `onChange` never passed by any caller |
| 212-232 | `D.tree` `editor` (typed value inputs) | F-53 | bool/int/float/str/enum/datetime/vectors/colour |
| 233-291 | `D.tree` `load` (rows, dup/remove/add array ops, copy path, "Show more" paging) | F-53 | /api/tree, /api/array |
| 292-295 | `D.tree` return, `root.reload` | F-53 | `root.reload` (293) is never called |

#### `web\ui.js`
201 lines as read. UI kit: tooltips, context menus, popovers, small controls, page/section/table/kv builders.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-4 | header, `UI` object, IIFE start | I-23 | |
| 5-11 | `layer`, `place`, `fitInside` | I-23 | |
| 12-40 | tooltips (data-tip / data-key / data-tip-side) | I-23 | export `UI.hideTip` (40) never used outside ui.js |
| 41-113 | context menu `buildMenu`, `UI.menu`, `UI.closeMenu`, closers | I-23 | used by Atlas right-click (F-54/F-55/F-56); `UI.menuOpen` (48) never called; comment 43 omits `alt.label` which the code supports |
| 114-146 | popover `UI.popover`, `UI.closePopover`, closers | I-23 | used by Atlas layers (F-54); `UI.popoverOpen` (123) never called; `el.reposition` (138) never called |
| 147-149 | `UI.escape` | I-23 | Esc closes menu then popover |
| 150-165 | `UI.stepper` | I-23 | atlas-inspector, mod.js, realm.js |
| 166-178 | `UI.segmented`, `UI.check` | I-23 | |
| 179-182 | `UI.btn` | none | never called anywhere (dead) |
| 183-188 | `UI.iconBtn`, `UI.empty`, `UI.spinner`, `UI.note` | I-23 | |
| 189-200 | `UI.page`, `UI.section`, `UI.table`, `UI.kv` | I-23 | section sets data-anchor used by `Views.scrollTo` |
| 201 | IIFE close | I-23 | |

#### `web\views.js`
269 lines as read. Pages: Library, Foundry, Rules & Calendar, Chronicle, Survey, Ledger.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-3 | header, `RES_TYPES` | I-23, F-60 | `RES_TYPES` is the same 9 types as `RES_ORDER` in atlas.js, different order (duplicate list) |
| 4-8 | `Views`, `ledgerPath`, `scrollTo`, `showOnMap` | I-23, F-54 | |
| 9-52 | `library` | F-50 | /api/library, /api/thumb, /api/reveal; filter; Oodle missing note; unsaved-changes guard |
| 53-82 | `composeForm` | F-60, F-63 | shared by Foundry and Compose dialog; help text changes if the map was surveyed |
| 83-156 | `foundry` | F-60, F-63, F-65 | map cards, template table, re-roll/compose/soil options, /api/foundry; /api/mapdata note (F-63); post-forge `Atlas.audit()` warning toast (F-65) |
| 157-175 | `rules`: Calendar section | F-58 | setDate op (calendar/elapsed modes); file "saved on" timestamp via D.set('date') |
| 176-182 | `rules`: Weather and timers, Rules in force, Difficulty presets, Tutorials | F-71 | friendly D.tree views filtered by name |
| 183-195 | `chronicle` | F-70 | per lord: quests, offered quests, InBox/outbox/issuedQuests/claims trees |
| 196-234 | `survey` | F-66 | /api/analysis; farmland table, best field cards with "Show" jumping to Atlas field tool (F-59); `richTags` duplicates realm.js:15 |
| 235-268 | `openLedger`, `ledger` | F-53 | search (/api/search), crumbs, tree, field guide (/api/schema) and NOTES table |
| 269 | close | I-23 | |

#### `web\dialogs.js`
158 lines as read. Dialogs: compose, re-roll, names for numbers, save to game, command palette.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-2 | header, `Object.assign(Views` | I-23 | |
| 3-20 | `composeDialog` | F-60, F-65 | /api/compose; placement-audit toast duplicated from views.js:140-141 |
| 21-29 | `reshuffleDialog` | F-60 | reshuffle op |
| 30-52 | `rosetta` (Names for numbers) | F-64 | crop layers, goods, buildings; saves via D.saveLabels |
| 53-95 | `exportDialog` | F-51, F-52 | /api/library + /api/journal; new slot or overwrite (backup); picture via Atlas.poster; timestamp; journal list (F-52) |
| 96-157 | `palette` | F-67 | pages, actions, map tools, add resources, regions, nodes, bandit camps; live value search via /api/search (F-53) |
| 158 | close | I-23 | |

#### `web\realm.js`
122 lines as read. Realm page and the retinue roster editor.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-2 | header, `Object.assign` | I-23 | |
| 3-10 | `realm`: setup, `num`, `jump`, jump toolbar | F-66 | |
| 11-20 | Regions table | F-57, F-66 | renameRegion op; Approval/publicOrder/regionalWealth via D.set; strength tags (dup of views.js:210) |
| 21-33 | Lords cards | F-66 | rename lord, treasury, influence, King's favour via D.set; link to Ledger |
| 34-47 | Bandit camps table | F-61 | setSquadSize, deleteSquad, add on map |
| 48-50 | Retinue section | F-61, F-62 | |
| 51-60 | Mercenary companies, Relations | F-66, F-53 | merc cost / arrival via D.set; relations read-only with Ledger link |
| 61-103 | `retinueEditor` | F-61, F-62, I-24 | name/melee/archery via setUnit (F-61); experience via setRetinueXp -> data\retinue_xp.lua (F-62, taken by F-08); "In the game now" column (I-24); Set-all row |
| 104-113 | `readLiveRetinue` | I-24, F-62 | /api/game/run cmd `retinue` (commands.lua:676) |
| 114-119 | `retinueDialog` | F-61, F-62 | used by palette and atlas-inspector |
| 120 | close | I-23 | |
| 121-122 | `world` / `gamelink` listeners refresh an open retinue dialog | F-61, F-62 | |

#### `web\notes.js`
64 lines as read. Field notes (friendly names and meanings), default labels, month table.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1 | header | F-53 | |
| 2-58 | `window.NOTES` | F-53, F-70, F-71 | friendly names in D.tree, Ledger "What is understood" table, atlas tooltips |
| 59-63 | `window.DEFAULT_LABELS` | F-64 | crops, goods, buildings |
| 64 | `window.MONTHS` | F-58 | also read by modcatalog.js |

#### `web\icons.js`
141 lines as read. Hand-drawn SVG icon set for the page and the map canvas.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-3 | header | I-23 | |
| 4-10 | `Icons` IIFE, `C` circle / `R` rect helpers | I-23 | |
| 11-20 | `P` navigation icons | I-23 | rail and palette |
| 21-27 | top bar icons (undo, redo, search, save, plug) | I-23, F-52, F-67, F-51, I-24 | |
| 28-40 | map tool icons | F-54, F-59, F-64 | |
| 41-72 | action icons | I-23 | unused: `chevronLeft` (50), `arrowRight` (51), `more` (60), `clock` (69), `menu` (71), `play` (72) |
| 73-84 | things on the map | F-54, F-61 | unused: `drop` (83), `tree` (84) |
| 85-96 | resource icons | F-54, F-55 | |
| 97-112 | `NS`, `WEIGHT`, `pathCache`, `el` | I-23 | inline SVG |
| 113-123 | `path`, `draw` | F-54 | canvas drawing (atlas-render.js) |
| 124-135 | `sprites`, `sprite` | none | never called (dead) |
| 136-138 | return `{ P, el, path, draw, sprite, names }` | I-23 | `Icons.P`, `Icons.sprite`, `Icons.names` never used outside |
| 139-141 | `icon` shorthand | I-23 | |

#### `web\app.js`
109 lines as read. Shell: navigation rail, top bar, keyboard shortcuts, start-up.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-15 | header, `RAIL` | I-23, F-68 | the Mod entry is F-68 |
| 16-33 | `D.go` | I-23, F-54 | mounts Atlas lazily; keeps scroll and focused field on redraw |
| 34-45 | `drawRail` | I-23 | |
| 46-58 | `drawHeader` | I-23, F-52, F-58, F-51 | save name, map, date chip (to Rules), unsaved chip, undo/redo tooltips |
| 59 | `world` listener | I-23, F-66 | redraws Realm and Survey after every world change |
| 60-70 | top bar wiring | F-52, F-67, F-51, I-24 | |
| 71-96 | keydown | F-67, F-52, I-23, F-54, F-59, F-64, F-55 | Ctrl K palette, Esc, Ctrl Z/Y, Atlas keys V/H/A/B/F/M/R, C home, 0 fit, +/-, L layers, I inspector, Delete |
| 97-98 | keyup (space pan), beforeunload guard | F-54, F-51 | |
| 99-109 | start-up IIFE | I-23, F-64, I-24 | loads labels, refresh, first page, GameLink.poll |

#### `web\index.html`
46 lines as read. Page skeleton and script order.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-9 | head | I-23 | |
| 10-22 | top bar | I-23, F-52, F-67, I-24, F-51 | brand, doc, undo/redo, search box, link pill, Save to game |
| 23-27 | rail, main, toasts, modal, floating layer | I-23 | |
| 28-44 | script tags | I-23 | order notes -> icons -> core -> ui -> mapdata -> atlas* -> views -> realm -> dialogs -> soilroll -> gamelink -> modcatalog -> mod -> app |
| 45-46 | close | I-23 | |

#### `web\style.css`
328 lines as read. Design system and component styles. Every class/id selector was checked against string literals in web\*.js and index.html: none is unused.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-16 | header comment, `:root` tokens | I-23 | |
| 17-30 | base / reset, scrollbars | I-23 | |
| 31-48 | buttons, kbd | I-23 | |
| 49-74 | form controls, `.stepper`, `.seg`, `.sliders` | I-23, F-59 | `.sliders` used by atlas tool panels and soil roll |
| 75-102 | small pieces (row, stack, chip, swatch, badge, tags, note, empty, spinner, bar, kv) | I-23 | `.badge` used for map/resource badges (F-54) |
| 103-116 | top bar, search box, link pill | I-23, F-67, I-24 | |
| 117-125 | rail | I-23 | |
| 126-141 | pages, sections, toolbar, cards | I-23 | |
| 142-144 | save cards, thumbnail | F-50 | |
| 145-147 | Foundry map cards, mini map | F-60 | |
| 148 | `.title-input` (lord names) | F-66 | |
| 149-155 | tables (`.tbl`, `.setall`) | I-23, F-61 | |
| 156-161 | Foundry steps, compose form | F-60 | |
| 162 | `.two-col` | F-64 | Names for numbers |
| 163-165 | lists, `.warn-ic` | I-23, F-65 | warn-ic for placement warnings |
| 166 | retinue group/table | F-61, F-62 | |
| 167-170 | crumbs, search hits, field guide `pre.schema` | F-53 | |
| 171 | `.journal` | F-51, F-52 | |
| 172-183 | property tree | F-53 | |
| 184-204 | Atlas layout, floats, tool bar, tool options, legend, ramp, scale, hint, map tip | F-54, F-59, F-64 | |
| 205-215 | inspector, crops, goods stock, tips | F-54, F-56, F-59 | |
| 216-221 | status bar, `.st-warn` | F-54, F-65 | |
| 222-243 | floating layer: tooltip, menu, popover, layers popover | I-23, F-54 | |
| 244-249 | toasts | I-23 | |
| 250-258 | dialogs | I-23 | |
| 259-266 | command palette | F-67 | |
| 267-273 | game link dialog | I-24 | |
| 274-303 | Mod page | F-68 | own `@media (max-width:640px)` at 303 duplicates the one at 320 |
| 304-324 | narrower windows (media queries) | I-23, F-54 | |
| 325-328 | Re-roll soil panel | F-59 | |


---

### Map A13: weather, villager, companies (mapped 2026-12-01)

#### `game\DomesdayBridge\Scripts\mod_weather.lua`
1927 lines as read on 2026-12-01. Extreme weather: levels, calamities, years of wrath, tolls, levers and their test steps.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-31 | header comment | F-21, F-22 | |
| 33-52 | `CONFIG` | F-21 | keys: ENABLED, LEVEL ("harsh"), TELL, FREQUENCY, MIN_PEOPLE (20), GRACE_DAYS, MAX_BUILDINGS, MAX_DEATHS, MAX_FIELDS, MAX_STORE_PCT, the seven calamity switches, YEARS_OF_WRATH, USE_* for each lever (USE_SHELTER false). All in modcatalog.js |
| 53 | `Bridge.applySettings` | I-03 | |
| 55-69 | FILE, PROVEN_FILE, RUNTIME_FILE, LANGS, `S` state | F-21, I-04 | `weather_proven.lua` and `weather_runtime.lua` are not records |
| 71-105 | the game's numbers: wells, stores, granaries, houses, `NEVER`, `OUTDOOR`, `NAMES`, `CROPS`, task sets, grain items, sky fields, table paths | F-21 | |
| 107-119 | `LEVELS` (harsh, brutal, extreme) | F-21 | |
| 121-162 | helpers: valid, pathOf, find, num, clamp, set, hash (FNV-1a + mix), rnd, cap1, listWords, note, ser (`Bridge.ser`), loadLua | F-21 | |
| 164-186 | calendar: monthOf, clockAt, within | F-21 | |
| 188-243 | `KIND_ORDER`, `KINDS` (months, days, pace, standDown, chain, omen/arrive/passBy text, hold, match) | F-21 | |
| 245-278 | `WRATH_ORDER`, `WRATHS` | F-21 | |
| 280-306 | `LEVERS`, `LEVER_ORDER`, `ACT_LEVER`, `ACT_WORDS` | F-21 | |
| 308-334 | loadProven, saveProven, proven, switchedOn, can, pull | F-21 | a lever whose call throws is set aside for the session |
| 336-362 | data, save, levelData, remember | F-21, I-04 | data\weather.lua per map; history of 40 |
| 364-378 | levelKey, graceOf, capsOf, kindOn | F-21 | |
| 380-461 | planning: wrathOfYear, weightsAt, pickKind, sevFor, durationOf, gapFor, planNext, chainAfter | F-21 | plain Lua, shared with `weather_dry` |
| 463-525 | tollPlan, planWords | F-21 | |
| 527-585 | reading the game: temperatureOf, skyOf, world, stockOf, flammable, nameOf, fieldName, keyOf | F-21 | own player-region scan (uses `Bridge.playerPawn`) |
| 587-633 | survey, shielded | F-21 | |
| 635-666 | villagers, personName | F-21 | never roles 4/5 |
| 668-705 | readiness | F-21 | the omen's advice and `prep` |
| 707-765 | tell (`Bridge.eventsTell`), `LOG_WORDS`, ensureLogWords, logLine | F-21, F-22 | log rows copied from `fire_started` |
| 767-824 | walking pace: ownSpeed, setPace, releasePace, releaseAllPace, heldElsewhere, pace | F-21 | leaves ox drivers and ranked workers on the job to their own features |
| 826-868 | spoilage: writeRuntime, raiseSpoil, restoreSpoil | F-21 | |
| 870-895 | holdSky, holdDrought, releaseDrought | F-21 | |
| 897-926 | holderOf, take (`consumeGood`) | F-21 | |
| 928-963 | standDown, wakeOwn | F-21 | stewardship's rule for the player's own pauses |
| 965-1002 | copyTask, homeTasks, shelter | F-21 | lever SHELTER, off by default, untested |
| 1004-1068 | pickFire, pickField, pickSite, pickRoof, pickVictim | F-21 | |
| 1070-1149 | newToll, doStep | F-21 | an unproven lever's step is counted in `toll.would` |
| 1151-1193 | `CAUSE`, grouped, tollText | F-21 | names the dead |
| 1195-1360 | newCalamity, omen, begin, letGo, aftermath, scheduleAfter, finish, callOff, rage, step | F-21, F-22 | aftermath calls `Bridge.eventsCalamity` and `Bridge.diplomacyCalamity` |
| 1362-1418 | yearOf, ambient, gameSetting | F-21 | |
| 1420-1452 | watches (sky, thunder, fire, shelter test steps) | F-21, D-08 | |
| 1454-1517 | quietAll, run, tick | F-21, I-02 | puts back what is held after a load or when switched off |
| 1519-1704 | `STEPS`, stepOf, nextStep, `RUN.*` (one never-run call each) | F-21, D-08 | |
| 1706-1738 | `weather_step` | D-08 | writes data\weather_proven.lua |
| 1740-1760 | `weather_soon` | D-08 | |
| 1762-1773 | `weather_calm` | D-08 | |
| 1775-1851 | leverList, `weather_status` | I-08, F-21 | no block in mod.js: shown under "Other reports from the mod" |
| 1853-1908 | `weather_dry` | D-08 | |
| 1910-1919 | flushRecords, reloadRecords | I-04 | |
| 1921-1927 | `Bridge.mods.weather` (tick, planning functions, records) | I-02, I-04 | |

#### `game\DomesdayBridge\Scripts\mod_villager.lua`
1371 lines as read on 2026-12-01. The villager's card, the camera follow and its "Stop following" button, the life journal.

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-45 | header comment, the ladder of steps | F-23, F-24, D-08 | line 59's comment still says the stop box is "at the top centre" (the code puts a game button at the bottom centre) |
| 47-72 | `CONFIG` | F-23, F-24 | keys: JOURNAL_ENABLED, KEY_ENABLED, KEY, CARD_ENABLED, FOLLOW_ENABLED, VOICE_ENABLED, SAY_ENABLED, CLICK_SOURCE, STOP_ENABLED, CARD_SECONDS, CARD_PLACE, CARD_ZORDER, SAY_SPEED, FAMILIES_PER_TICK, SAVE_SECONDS, MAX_ENTRIES, MAX_VILLAGE, GRIEF_DAYS, EVENT_DAYS, RANK_DAYS. NONE has a modcatalog.js entry |
| 73 | `Bridge.applySettings` | I-03 | |
| 75-100 | class paths, DATA_FILE, role and season words, `S`, valid, str, num, log | F-23, F-24 | |
| 102-161 | game tables: tbl, tr, buildingName, jobOfType, jobName, itemName | F-23, F-24 | |
| 163-258 | the town: calendar, myRegions, regionKey, familyOf, unitByFullName, unitByName, firstVillager, isPerson | F-23, F-24 | |
| 260-331 | journal records: ser (own indented writer), data, level, save, addEntry, addVillage | F-24, I-04 | data\villager.lua; a file that cannot be read is kept as villager.bad.lua |
| 333-364 | townTick (weather, winter, the events' log) | F-24 | |
| 366-388 | csKey, csParse, wants, locKey, tradeOf | F-24, F-23 | uses `Bridge.workplaceRank` |
| 390-487 | censusFamily | F-24 | uses `Bridge.personRank` |
| 489-534 | journalTick, personOf | F-24 | |
| 536-597 | hash, pick, voiceSubtitle, `TASK_LINES`, `SEASON_LINES` | F-23 | |
| 599-675 | cardFacts | F-23 | `Bridge.serviceRecordLines`, `Bridge.oxDriverLine` when present |
| 677-702 | sayLine | F-23 | |
| 704-722 | relations | F-23 | |
| 724-770 | cardText | F-23 | |
| 772-836 | lib, findCard; the stop button: `BUTTON_CLASS` (`menuButton_C`), findBanner, bannerShow (bottom centre, 80% height), bannerHide, mouseOnBanner | F-23 | |
| 838-870 | cardPosition | F-23 | |
| 872-984 | `STEP.card_create`, `card_add`, `card_header`, `card_body`, `card_place`, `card_hittest`, `card_remove`, `follow`, `unfollow`, `banner`, `banner_hide`, `voice`, `say` | F-23, D-08 | the card's own calls, also used by cardOpen |
| 986-1039 | noteClick, refitSoon, cardOpen, cardClose, stopFollow | F-23 | |
| 1040-1093 | hovered, onClick, onKey | F-23 | a click counts only with `cursorMode` 2 |
| 1095-1117 | registerKey (Ctrl+KEY) | F-23 | |
| 1119-1180 | `STEP.hook_voice`, `hook_lmb`, `key_lmb` | F-23, D-08 | the click sources |
| 1182-1246 | cardTick, registerClickSource, tick | F-23, F-24, I-02 | |
| 1248-1266 | reloadRecords, `Bridge.mods.villager` | I-02, I-04 | |
| 1268-1297 | target, `villager_step` | D-08 | |
| 1299-1306 | `villager_card` | D-08 | |
| 1308-1319 | `villager_journal` | D-08 | the only reader of a whole journal |
| 1321-1369 | `villager_status` | I-08 | no block in mod.js: shown under "Other reports from the mod" |
| 1370-1371 | registerKey at load | F-23 | |

#### `game\DomesdayBridge\Scripts\mod_companies.lua`
1668 lines as read on 2026-12-01. Travelling companies: watching and memory (on), messages (off).

| Lines | Function / block | IDs | Notes |
|---|---|---|---|
| 1-35 | header comment | F-25, F-26 | lists seven camp followers; the modcatalog.js card's "about" names six (no fence) |
| 37-55 | `CONFIG`, NOTE_DAYS, `Bridge.applySettings` | F-25, F-26, I-03 | keys: ENABLED, BUILD_ROWS (false), RAISE (false), ANNOUNCE, WARN_DAYS, TRADE, TRADE_EVERY_DAYS, BUY_FROM_YOU (false), FOLLOWERS, CAMP_EVENTS, REBATE, MIN_GAP_DAYS, ANSWER_WITHIN_DAYS, MIN_PEOPLE, SCALE. All in modcatalog.js |
| 57-71 | FILE, `S`, row prefix and templates, LANGS, MONTH_LEN | F-26, I-04 | |
| 73-99 | `ITEM`, `FOOD`, store types, `UNIT_WORDS` | F-26 | |
| 100-122 | `BANDS`, `GENERIC` | F-25, F-26 | |
| 124-143 | `FOLLOWERS` | F-26 | |
| 144-171 | `CAMP` | F-26 | |
| 172-234 | helpers; data, save, levelData, logLine, addNote | F-25, I-04 | addNote does nothing while RAISE is off |
| 235-284 | history, regardOf, regardWords, priceFactor, rebateShare, historyLine | F-25 | |
| 285-392 | tableNamed, questTable, wordsTables, setEntry, setWords, writeWords, msgWords, ensureRows | F-26 | copies of mod_events.lua's row building |
| 393-600 | world, daysToMonthEnd, silverOf, wealthOf, regionName, hasRetinue, gameWords, bandTitle, readOffer, readHired, scanCompanySquads, squadState, scoutReport, lordsOf, lordNamed | F-25, F-26 | |
| 601-677 | itemName, inGranary, storeFor, marketOf, sellLot, buyLot | F-26 | |
| 678-810 | render, summary, labelOf, affordable, holdings, apply | F-26 | |
| 811-956 | finish, unitsWords, offerLine, prepArrive, prepLeave, prepTrade, prepFollower, prepCamp | F-26 | |
| 957-1061 | questState, retire, `Bridge.companiesAnswered`, registerHooks, dress, `Bridge.companiesMessageBuilt`, sweepMessages, hookMessage, `Bridge.companiesScrollStale`, director, raise, eventsBusy | F-26, B-03 | `companiesScrollStale` is read by mod_popups.lua |
| 1062-1309 | hiredByName, queueHas, enqueue, notable, observe | F-25, F-26 | observe is the watch-only core; every game change in it is behind `CONFIG.RAISE` |
| 1310-1424 | `ORDER`, prepare, prepareOne, settle, messages | F-26 | |
| 1425-1455 | tick | F-25, F-26, I-02 | every other module tick |
| 1456-1497 | `companies_status` | I-08, F-25 | no block in mod.js: shown under "Other reports from the mod" |
| 1498-1542 | `companies_dry` | D-08 | |
| 1543-1659 | `STEPS`, `companies_step` (row_cost, offer_cost, mark_log, card_text, take_goods, add_log, spawn_merchant, refill, reroll) | D-08 | `hireMercs` deliberately not offered |
| 1661-1668 | `Bridge.mods.companies` (tick, records) | I-02, I-04 | |

## 3. Unattributed code

Nearly all code attributes cleanly. What is left falls into the groups below. Every item was checked with a search across:
- `Scripts\*.lua`, `web\*.js`, `src\*.cs`, `game\tools`, the `.ps1`/`.cmd` files;
- the docs, when deciding whether a command is "called by nobody".

### 3.0 Clean-up of the mod and its web UI, 2026-12-01 (what was done, what was kept)

Scope: the Lua mod (not `main.lua`, not `mod_editor.lua`), `web\*.js` and the docs. Not touched: `src\*.cs` (items 3.1 #10, #11, the C# write-only fields and the editor bugs in 3.2), `game\tools\` (#1), the installers. The line numbers in 3.1 to 3.4 below are as the audit read them; the files have moved since.

| 3.1 # | State | What was done, or why it was kept |
|---|---|---|
| 1 | not in scope | start-up window (tools; another helper) |
| 2 | **done (valid, ser, pawn)**; rest kept | `commands.lua` exports `Bridge.valid` and `Bridge.ser(v, numFmt)`; every module and `compat.lua` keep a one-line `local valid = Bridge.valid or function(o) ... end`. `Bridge.ser` writes byte for byte what the old copies wrote (checked on six sample values against the copies cut from the old files): diplomacy, events, companies, weather (`"%.10g"`) and the core's `sbSer` now use it, looked up at call time. **Kept:** the indented writers of animal_handling, farm_fields, service_record, stewardship, villager and workshop_expertise (each rounds numbers its own way, service_record writes number keys as text keys, workshop's yields): merging them would change what their files read back. `Bridge.playerPawn(mapOnly)`: `true` gives only the map's `MyPawnCPP_BP3_C` (no controller fallback); diplomacy `pawns()`, events `world()` and the popups tax read use it (AI lords are `PawnCPP_AI`, checked live). `pathOf`/`find`/`clamp`/`tableNamed`/`hash`/`setEntry` copies, `ralliedSet`, `sbWorldKey` and the redundant `PlayerController` fallbacks: kept (not asked for). |
| 3 | not done | catalogue cards for `editor`/`compat` (web catalogue work, not asked) |
| 4 | **done** | workshop `POINTS_PER_WORKED_DAY`, `OLD_SCALE_DIVISOR`, `POINTS_PER_DAY` are file constants now (the one-time migration still reads them); `ENABLE_ITEM_VALUES`, `EXPERTISE_MULTI_INPUT`, `EXPERTISE_ARMS`, `EXPERTISE_ITEM_MAX`, `ITEM_RECHECK_TICKS` removed with `applyItemValues` (no settings file sets them; the item rows are live memory only); frontier `tier3HelmetItem` removed, and item 294 from its contract. The table keys (`ARMS_ITEMS`, `*_BY_RANK`, `FORCE_SHOW`) stay in CONFIG. |
| 5 | **done** | `Bridge.XP = { base, full }` from `commands.lua`; retinue_ui reads it each time (bar, "bonus stops at", first and last rank); its `baseXp`, `fullXp` and the `ranks` table left CONFIG (`RANKS` local); the `fullXp` catalogue entry is gone and the FULL_XP help text says the screen follows it. |
| 6 | **done** | dry-runs, self-tests and forcing commands listed in `BRIDGE_GUIDE.md`, "Developer commands"; `status` removed (no caller in web, src, tools, docs); `service_record_revert` stays a developer command, its "player's revert" claim left MASTER_FEATURES §11. |
| 7 | **done** | `animal_handling_try = nil` and `events_step = nil` removed. |
| 8 | **done**; D-05 kept | animal_handling: the pattern counts, the distance tracking and the team snapshots, `S.patterns/snaps/track/move/writes/restores`, `S.noDriver` and `animal_handling_debug` removed; its counters `saves`, `moves`, `forgotten` moved into `animal_handling_status`. stewardship `babyTime` (and `herdBreedingTimer`) removed, with its compat `nice` entry. The service-record battle readings (D-05) stay until a real rout is checked. |
| 9 | **done**, except as noted | removed: `Bridge.str`, `voidGame` (+ export), `Bridge.serviceRecordFor`, `deckEvent`, farm_fields `FIELD_TASKS`, stewardship's own seniority count (`SENIORITY_DAYS_PER_RANK`, the `D.worked` counting; without workshop_expertise it now uses the game's own number), `UI.btn`, `Icons.sprite`, icons `chevronLeft`, `arrowRight`, `more`, `clock`, `menu`, `play`, `tree`, `D.goodName`. **Kept:** `Bridge.personRank`, `Bridge.workplaceRank` (used by mod_villager), `Bridge.familyRank` (not on the list; sibling of personRank), icon `drop` (the weather card uses it now), `main.lua` `startJob`/`stepJobs`/`Bridge.startedAt` (main.lua not edited), **famLost** (the data says otherwise: `saves\legacy.lua` and `saves\saveGame_5.lua` hold two set-aside families each, set aside 2026-11-29, still inside the 60-day limit, so loading save 5 can still give them back; the code drops them by itself after 60 days; data-layout comment corrected). |
| 10, 11 | not in scope | C# |
| 12 | **done**, two kept | removed: workshop `applyTracker` and the three `trk:*` hooks (+ the tracker entry in compat; a hook an older copy registered in the running game is ignored by `onPanelHook`), the "No modifiers"/title-text clean-up in `syncTip`, the `PANEL_MARK` strip in `hotFamilyRow`, the `S.x = nil` older-version lines, `applyItemValues`; stewardship `S.sc/S.tc`/`wp.region` lines; retinue_ui `S.widget/S.squadComp` and the ": Veteran" strip; diplomacy's `numTextVariations` repair; service_record rollback backup (`BACKUP`, `env.backup`; the core's `data\saves\` copies hold the same records). `commands.lua` ledger rescale: the backup is written only when GAIN_SCALE is below 1 (at 1.0 the rescale changes nothing); the rescale itself and the `gainScaled` flag stay. **Kept:** diplomacy's topic-row update (`topic()`, the audit's 544-548): a settings change reloads the module in the same game run, so rows made by the previous load are still there and must be brought up to date. |
| 13 | **done** (Lua, JS) | removed: `S.lastNote` (diplomacy, events, companies, weather), `S.rowsAdded/wordsAdded/relationsShown`, `c.rippled`, `q.sent`, events `S.heard/S.dressed`, companies `S.heard`, popups `S.lastKind`, training `S.lastCount`, service_record `S.lastFull`, `c.n`, `S.selftest`, retinue_ui `S.classPath`, farm_fields `S.fieldByPath`, `S.instant` (+ `takenAtOnceFromThePanel`), `turn.passed`, `plan.tight`, `plan.nearestOther`, workshop `S.flushPiecesLast/flushPieces`, `S.beginMs`, `S.dayLenTicks/dayStartTick`, `S.worstTickAt`, `PS.labelsMade/tabRoom/tabWidestRow/lastSteward`, `MapData.rev`, `rec.failed`, soilroll `this.ms`, `Atlas.COL`. Reported now: events `hookError`, `messageHookError`; animal_handling `lastLedgerWriteFailed` (was `S.saveFailed`); diplomacy `rowError`/`answerError` were already in its status. **Kept:** the `config = CONFIG` exports (every module has one, for console checks); mod_editor `S.startedAt/S.ticks` (mod_editor not edited); the C# JSON fields. |

3.2, done in Lua: `st.seen` is pruned (past the newest 200 per lord, a letter the game no longer holds in his inbox is forgotten; nothing on a pass that read no mail; tested on stand-ins); lowering MELEE_CAP/ARCHERY_CAP stops growth only (stand-in test: 4.5 stays 4.5 under a cap of 3, the old code cut it to 3); a dead man's quirk entry leaves `data\quirks.lua` (stand-in test: the old code gave a dead veteran's quirk to a new namesake, the new does not); the frontier contract has `reportOnly = true`. Already fixed before this pass: popups' lapsed scrolls are gated on ENABLED; the quirks and training divide-by-zero. Not done: `PICK_WRITE` rebuild, B-03/B-04 contracts, module unloading, the C# and editor items.

3.3, done: MASTER_PLAN :40 (breaking), :44 (two editor fixes still to do and not written; the unsaved-edits guard is in `views.js`), :26 (buildings_wip's dormant path); BRIDGE_GUIDE :62; REPO_LAYOUT "hearty welcome"; MASTER_FEATURES (revert claim, `killTimes`, `SHOW_RELATIONS`/`ANSWER_WITHIN_DAYS`, helmet 294, editor start, `babyTime`, the worker hooks); comments in `mod_quirks.lua` (Bridge.json), `mod_retinue_ui.lua` (setManaged, unit key), `mod_workshop_expertise.lua` (header 7-9, MAX_PRODUCE_GAP_DAYS, data layout), `mod_stewardship.lua` header, `mod_popups.lua` header (B-03), `mapdata.js:7`, `soilroll.js` Esc comment (the comment now says Esc also works while typing; no focus check added). Not done: the `main.lua` header (main.lua not edited). Already correct before this pass: MASTER_FEATURES §11 breaking text and its setting names.

Checks run: all 20 edited Lua files compile in the game (`loadfile`, read-only); `diplomacy_dry`, `events_dry`, `weather_dry`, `companies_dry`, `service_record_selftest` (37 of 37) and `animal_handling_selftest` were run in a sandbox (stand-in Bridge, every engine call stubbed, files in memory) for the old and the new file: identical output. Every edited module's status command ran in the same sandbox. The edited JS files parse in the browser, and the editor page loads with no console error. Nothing was synced into the game.

### 3.1 The biggest items

| # | Where | What | Recommendation |
|---|---|---|---|
| 1 | `game\tools\editor-launcher.ps1` 1-395, `whats-in.txt` (I-16) | The whole start-up window, which nothing starts: `mod_editor.lua:99-102` starts `editor-with-game.ps1` directly, and `install.ps1` writes only `exe=`/`watcher=`. Its header says `mod_editor.lua` starts it, which is not true yet. | wire up (in flight) |
| 2 | Shared helpers copied into modules | `valid()` in 12 modules + `compat.lua`; a serializer `ser()` in 7 modules (the core's `sbSer` is local); `pathOf`, `find`, `clamp`, `widgetsOf`, `tableNamed`, `hash`, `setEntry` (events copies diplomacy). Own player-pawn finders: `mod_diplomacy.lua:301`, `mod_events.lua:433-459`, `mod_popups.lua:88`. `mod_training.lua:106-128` `ralliedSet` repeats `Bridge.retinueUnits`. | merge into `commands.lua` (export `valid`, `ser`) |
| 3 | About 80 CONFIG keys with no catalogue entry | They show only under "All settings". Whole modules without a card: `editor` (I-09) and `compat` (I-07). Full list: map A10, "Settings without a catalog entry". | Most are tuning internals: fine. Give `editor` and `compat` a card. Drop the next row's keys from the settings. |
| 4 | Retired or spent settings still offered to the player | `mod_workshop_expertise.lua:84,94,102` (`POINTS_PER_WORKED_DAY`, `OLD_SCALE_DIVISOR`, `POINTS_PER_DAY`: migration only); `:48,57-59` (`ENABLE_ITEM_VALUES` off, with three `EXPERTISE_*` keys that do nothing while it is off); `mod_frontier.lua:14` `tier3HelmetItem` (never read, yet shown as a dial). Table keys that `applySettings` skips and so cannot be tuned: `ranks`/`tiers` (retinue_ui), `ARMS_ITEMS` and four `*_BY_RANK` (workshop), `FORCE_SHOW` (buildings_wip). | Remove from CONFIG, or move to local constants. |
| 5 | Duplicated setting | `mod_retinue_ui.lua:26-33` `baseXp`/`fullXp` and the Champion rank at 41 copy the core's `BASE_XP`/`FULL_XP` (`commands.lua:400-408`). The catalogue asks the player to keep them equal by hand; if they differ, the bar and the "+X%" disagree. | merge: retinue_ui reads the core's values |
| 6 | Commands with no caller (D-03) | `service_record_selftest` (1228-1463), `_rehearsal` (1464-1519), `_revert` (1195-1227: a player feature in MASTER_FEATURES that no player can reach); `animal_handling_debug` (854-866), `_selftest` (871-943); `events_soon`, `events_dry`; `diplomacy_dry` (docs only); `farm_fields_set` (1296-1359); `retinue_skills_choose`, `retinue_ui_refresh`; `workshop_tick_cost`, `workshop_own_strokes`; `editor_start`; `compat_resume`/`_recheck` (docs only); `status` (`commands.lua:195-199`, skipped by `overview`). | Keep as dev tools, and say so in BRIDGE_GUIDE. Wire `service_record_revert` to a Mod page button, or drop it from MASTER_FEATURES. Remove `status`. |
| 7 | Stubs that delete old test commands | `animal_handling_try = nil` (`mod_animal_handling.lua:870`); `events_step = nil` (`mod_events.lua:924-926`) | remove after the next game restart |
| 8 | Probes left running in play (D-04) | `mod_animal_handling.lua` 400-404, 444-462, 576-605 (pattern counts, distances, snapshots on every busy tick; only `_debug` reads them); `mod_stewardship.lua:315` `babyTime`; the D-05 battle readings in `mod_service_record.lua` 620-628, 713-722, 855-872, 1167-1177 (saved every battle; nothing shows them except the raw Details) | Remove the animal-handling probes. Keep D-05 until the first real rout is checked, then remove it. |
| 9 | Dead functions | `main.lua:88-117` `startJob`/`stepJobs`, with the heartbeat "jobs" line always empty; `commands.lua:16-22` `Bridge.str`; `Bridge.startedAt`; `mod_workshop_expertise.lua:915-957` `Bridge.personRank`/`familyRank`, 2579-2588 `voidGame`, 705-749 famLost; `mod_service_record.lua:1096-1109` `Bridge.serviceRecordFor`; `mod_events.lua:328` `deckEvent`; `mod_farm_fields.lua:72` `FIELD_TASKS`; `mod_stewardship.lua:362-378` (its own seniority count, never reached); `Session.cs:30,46,97-103` `Describe`, `ShiftVec`, `CurrentType`; `ui.js:179-182` `UI.btn`; `icons.js:124-135` `Icons.sprite`, plus 8 unused icons; `core.js:146` `D.goodName` | remove |
| 10 | Dead editor routes and switches | `/api/close` (`Server.cs:85`); `/api/selfcheck` + `Foundry.cs:312-319` `SelfCheckJson`; `/api/thumb?coat`; `/api/grid?which=limits`; `/api/paint limits=0`; `Soil.cs` `SoilOp` modes `scale`, `blob`, `level`; `Army.cs:368-372` the `all` branch of `SetRetinueXp` | Remove, or wire self-check to a button. |
| 11 | A second, weaker installer | `GameLink.cs:83-104` `Install`: copies only `*.lua` (**not `modules.txt`**); no `editor_location.txt`; no mods.txt backup | merge with `install.ps1` (run it), or at least copy `modules.txt` |
| 12 | Clean-up for old versions | `mod_workshop_expertise.lua` `applyTracker` and three `trk:*` hooks (2019-2021, 2084-2090), 2405-2412, 2211-2212 (clear text an older version wrote); `applyItemValues` 958-993 (writes the originals back every 100 ticks); `mod_stewardship.lua:533-534`; `mod_retinue_ui.lua:64, 141-142`; `mod_diplomacy.lua:544-548, 571-575` (repair of earlier rows, reachable only after a hot reload); `commands.lua:474-486` (ledger rescale at GAIN_SCALE 1.0: only writes a backup); `mod_service_record.lua:88` (rollback backup written, never read) | remove |
| 13 | Values written and never read | many small ones (`S.lastNote`, `S.heard`, `S.dressed`, `S.lastKind`, `S.startedAt`, `S.ticks`, `S.saveFailed`, `S.instant` (always 0 in farm_fields status), `MapData.rev`, `this.ms`, `Atlas.COL`, the JSON fields `age`/`squadId`/`portrait`/`lv`, `SlotInfo.SiteTypes`, ...) | Remove, or report the error ones: `S.saveFailed`, `S.hookError`, `rowError`/`answerError` in diplomacy. |

### 3.2 Bugs and risks noticed in passing (as reported; 3.0 says which were fixed on 2026-12-01)

**Mod and installers**
- **The editor's "Install the mod" leaves the mod with no features.** It does not copy `modules.txt` (`GameLink.cs:89`), and `commands.lua` loads features only from that file. A fresh install loads no feature modules; a reinstall keeps a stale list, so new modules never load.
- **Requests from `game.ps1` can be lost.** `game.ps1` guards `io\inbox.lua` with the mutex `DomesdayBridgeInbox`. `GameLink.cs:137-142` ignores it and deletes a waiting `inbox.lua` after 4 s, so an `Invoke-Game` request can vanish while the Mod page polls.
- **The editor server handles one request at a time.** `GameLink.Run` can wait up to 180 s, and every other request blocks meanwhile.
- **A switched-off pop-up fix still acts.** With popups ENABLED=false, lapsed event scrolls are still hidden (`mod_popups.lua:209-226`), against the catalogue's promise to leave messages untouched.
- **Three fixes would fail quietly after a game update.** The compat contracts do not cover the B-03 scroll hooks (`questMessageElaborate_C`) or the B-04 letter screen (`letterCreator_C`), so an update breaks them silently instead of switching them off. The `frontier` contract also lacks `reportOnly = true`.
- **Removed modules keep running.** `Bridge.loadModules` never unloads: a module taken out of `modules.txt` keeps ticking until the game restarts.

**Settings that misbehave when changed**
- **`PICK_WRITE=false`** (diplomacy) makes `ensureRows` re-add four rows on every pass. Also, `st.seen` is never pruned, so `data\diplomacy.lua` grows with every letter.
- **Lowering MELEE_CAP or ARCHERY_CAP** permanently cuts training already earned in the game's own fields.
- **`scanEveryTicks`=0 (quirks) or `EVERY_TICKS`=0 (training)** divide by zero on every tick. Neither key is in the catalogue.

**Retinue records**
- **A dead man's quirk can pass to a namesake.** His name is never dropped from `data\quirks.lua`, so a later recruit with that name and an empty quirk list can inherit his quirk.
- **The tax message may read the wrong pawn.** `playerPawn` and `mod_popups.lua:88` pick a `MyPawnCPP_BP3_C`. If AI lords share that class, the wrong pawn's tax could be shown. Not verified.

**Editor**
- **Copying a node** (`World.cs:319-327`) can reuse a squad ID held elsewhere, copies dead animals, and leaves indexes pointing at the original herd.
- **`SquadCamp`** (`Army.cs:18-24`) treats any building within about 5 m as a squad's camp, so deleting the squad could delete that building.
- **Export renames too early.** It writes the new name and date into the document before the round-trip check (`Foundry.cs:273-274`).
- **The soil brush "Blend"** reads outside the grid on the top and bottom rows (`atlas-input.js:345`).
- **Fish and eel nodes "in water"** are flagged by the live warning but not by the panel's list.
- **Esc during a soil preview** also clears the map selection.

### 3.3 Documents that disagree with the code (as reported; corrected on 2026-12-01 except the main.lua header, see 3.0)

- `MASTER_FEATURES.md`:
  - §11 says breaking is read from morale and lists a setting "Morale at which a man breaks". The code reads the squad's fleeing state, and that setting does not exist.
  - §11 and §12 still name "squad kills" / `killTimes`, which the code dropped.
  - :330 says `SHOW_RELATIONS` and `ANSWER_WITHIN_DAYS` have no catalogue entry; both now have one.
  - :374 claims helmet 294, which the frontier code never reads.
  - :390 says nothing starts the editor with the game; I-09 does.
  - :262 says a revert always counts as a change; it counts only when the quirk differed.
- `MASTER_PLAN.md`:
  - :40 still says "nobody breaks, morale 1.00".
  - :44 says three editor fixes wait on a rebuild. None is in the source: there are no atomic save writes (`Foundry.cs:293`) and no lock around game calls; the unsaved-edits guard is in `views.js`. The exe is newer than the C# source.
  - :26 calls `buildings_wip` report-only; it has a dormant write path.
- `REPO_LAYOUT.md:81-83` is stale: the reworded game line ("hearty welcome") is gone from `mod_diplomacy.lua`.
- `BRIDGE_GUIDE.md:62` says the gain scale cuts experience; it ships at 1.0.
- Stale comments in the code:
  - the `main.lua` header (the survey is no longer a main.lua job);
  - `mod_quirks.lua:94` (`Bridge.json` precision);
  - `mod_retinue_ui.lua:126-127` and 793-795;
  - `mod_workshop_expertise.lua:7-9`, 133-136, 290-301;
  - `mod_stewardship.lua:20-23`;
  - `mod_popups.lua:1-12` (does not mention B-03);
  - `mapdata.js:7`;
  - `soilroll.js:208`.

**Found on 2026-12-01** (docs pass; `PLAYER_GUIDE.md`, `MASTER_FEATURES.md` and `MASTER_PLAN.md` corrected, the others not edited):
- `README_REPO.md:74-75` and `REPO_LAYOUT.md:201`: the countdown is "15, 12, 10, 8, 6, 4, 3, then 2"; `mod_editor.lua:44` has `{ 15, 12, 10, 8, 6 }` (6 for good, at the player's request).
- `README_REPO.md:31-32` and `REPO_LAYOUT.md:183-185`: the editor needs an Oodle runtime to open saves; since `Kraken.cs` it does not (`Oodle.Init` succeeds without one).
- `README_REPO.md:86`: the start-up window's settings are "on the editor's Mod page"; the `editor` module has no catalogue card, so they appear only under "All settings".
- `game\tools\whats-in.txt:80` lists the villager card and follow as part of the mod; `mod_villager.lua` ships with `CARD_ENABLED`, `FOLLOW_ENABLED`, `STOP_ENABLED` false and `CLICK_SOURCE` "none" (only the developer's `settings.lua` turns them on).
- `mod_villager.lua:59` (comment): the stop box is "at the top centre"; `bannerShow` (792-818) puts the game's `menuButton_C` at the bottom centre.
- `web\modcatalog.js` companies card: six camp followers; `mod_companies.lua` `FOLLOWERS` has seven (a fence of stolen goods too).
- The old `PLAYER_GUIDE.md` §9 sent the player to a "Compat" card on the Mod page; there is none (the FORCE_ON_ keys are under "All settings").
- `src\Oodle.cs`: in the default mode a found DLL still reads and writes saves; the built-in decoder reads only when no DLL is found (or with `--decoder managed|nodll`).

### 3.4 Full lists, file by file

Each reader's complete list, with file:line, the reason and a recommendation.

#### Unattributed / questionable items, group A1

| File:lines | What | Why it serves no feature | Recommendation |
|---|---|---|---|
| main.lua:88-92 | `Bridge.startJob` | Never called anywhere (Scripts, web, src, tools). Coroutine jobs were replaced by `Bridge.startTask`, because UE4SS calls fail inside coroutines | remove |
| main.lua:58-59, 99-117, 151-152 | `Bridge.jobs` / `Bridge.jobState` / `stepJobs` / the heartbeat "jobs" line | Always empty, since nothing calls startJob. GameLink.cs:67/79 parses "jobs" into the status JSON, but gamelink.js never reads `s.jobs`. Running tasks (survey, retinue_ui) are in `Bridge.tasks` and never show up | remove, or make the heartbeat list `Bridge.tasks` |
| main.lua:65 | `Bridge.startedAt` | Never read (mod_editor has its own `S.startedAt`) | remove |
| main.lua:1-12 | header comment | Says main.lua "advances long jobs (map survey, image capture)". The survey now runs as a step task in commands.lua | fix doc |
| commands.lua:16-21 | `Bridge.str` | Never called anywhere | remove |
| commands.lua:195-199 | command `status` | No caller in web\*.js, src\*.cs, game\tools or the docs. `overview` matches `_status$`, so it skips this one | remove, or keep as a dev tool (D-02) |
| commands.lua:296-302 | survey args `half`, `heightN`, `photos` | The editor sends only `tiles` and `px` (gamelink.js:90) | keep as dev tool |
| commands.lua:474-486, 566-568, 650-651 | ledger rescale migration (`gainScaled`, `ledgerRescaled`, retinue_ledger.before_rescale.lua) | One-time move of old ledgers onto a slower gain scale. GAIN_SCALE now ships at 1.0, so it only writes a backup and changes nothing. Saves in data/saves made after the migration already carry `gainScaled` | keep until no unflagged ledger can come back (legacy.lua / parked copies), then remove |
| commands.lua:1262-1265 | `Bridge.sb` (stamp, fit, files, load, index, snapshot, apply, sameAsLive, resolve, flush, reload, dir, touch) | Console test handles. Only mentioned in BRIDGE_GUIDE.md:112. `touch`, `resolve`, `stamp` and `fit` are referenced nowhere | keep as dev tool (D-02) |
| commands.lua:1464-1477 | commands `compat_resume`, `compat_recheck` | Docs only (BRIDGE_GUIDE.md:119). The Mod page has no button, so a paused feature can only be resumed by a file change, a new load or a hand-written inbox request | wire up (a Resume button in mod.js compatBody) or keep as dev tool |
| commands.lua:1308-1314 | settings `compat.CHECKS_ON`, `compat.FORCE_ON_<feature>` | No web\modcatalog.js entry. They show only as the auto "Compat" card under raw names (mod.js:283). PLAYER_GUIDE.md:212 and mod.js:683 describe exactly that | add a catalog card, or keep as it is |
| commands.lua:969-978 | `sbWorldKey` | Copies the first branch of `Bridge.playerPawn` (lines 31-36) | merge (e.g. `Bridge.playerPawn(true)` with no controller fallback) |
| commands.lua:5-10 vs modules | `valid()` duplicated | A local copy in animal_handling:110, buildings_wip:48, diplomacy:273, events:179, farm_fields:168, frontier:36, keys:30, popups:34, retinue_skills:75, retinue_ui:73, stewardship:146, workshop_expertise:213 and compat.lua:447. The core's is local, not exported | merge (export `Bridge.valid`) |
| commands.lua:757-779 vs modules | Lua serializer duplicated | `ser()` in animal_handling:228, diplomacy:315, events:190, farm_fields:98, service_record:109, stewardship:82, workshop_expertise:250 copies the core's local `sbSer` | merge (export `Bridge.ser`) |
| commands.lua:31-45 vs modules | Own player-pawn finders | mod_diplomacy:301 `pawns()` and mod_events:435 (PawnCPP, isAI ~= true, PersistentLevel). mod_popups:88 (all MyPawnCPP_BP3_C with no PersistentLevel filter, takes the last one with tax > 0) | merge onto `Bridge.playerPawn`. diplomacy still needs its lords list |
| modules (animal_handling:347-352, farm_fields:373-374, stewardship:201-202, workshop_expertise:1222-1223, 1290-1291) | Redundant `FindFirstOf("PlayerController")` before calling `Bridge.playerPawn` | `Bridge.playerPawn` already falls back to the controller's pawn and always exists now, so the extra lookup and fallback never matter | remove the fallback |
| commands.lua:418-456 vs mod_training:108-128 | `ralliedSet()` walks region -> retinue squad -> unitArr | Same walk as `retinueUnits` part 1, done again each tick | merge (expose the rallied subset from the core's cached scan) |
| commands.lua:401 vs mod_retinue_ui:27 | `CONFIG.fullXp` copies the core's `FULL_XP` | Must be kept equal by hand (modcatalog.js:167 help text says so) | wire up: retinue_ui reads the core value (e.g. expose `Bridge.retinueFullXp`) |
| compat.lua:27 | `M.version = 1` | Never read | remove or use |
| compat.lua:208-223 | `frontier` contract | Comment says "report only ... a failure just says its report is out of date". It has no `reportOnly = true`, so it shows "switched off" and adds a FORCE_ON_frontier setting, yet its tick is empty (mod_frontier:144), so switching it off changes nothing | fix: add `reportOnly = true` |
| compat.lua:299-314, 377-406 | Contract gaps | No contract checks popups' `questMessageElaborate_C` hooks (B-03, mod_popups:202) or diplomacy's `letterCreator_C` (B-04, mod_diplomacy:1312). `editor` has no contract (fine: it only reads files) | wire up (add them under `nice`) |
| mod_quirks.lua:94 | comment "Bridge.json prints fractions with one decimal" | Bridge.json prints `%.14g` (commands.lua:61) | fix doc |
| BRIDGE_GUIDE.md:62 | "cut down by the gain scale" | GAIN_SCALE ships at 1.0 (commands.lua:406), so nothing is cut | fix doc |


#### Unattributed items, group A2 (mod_workshop_expertise.lua, 2900 lines)

Checked with Grep across game\DomesdayBridge\Scripts\*.lua, web\*.js, src\*.cs, game\tools\*.ps1, *.ps1, *.cmd and game\*.md. The copy under data\polish_backup_2026-11-30 was left out.

| File:lines | What | Why it serves no feature | Recommendation |
|---|---|---|---|
| mod_workshop_expertise.lua:915-930 | `Bridge.personRank(unit, trade)` | Nothing calls it: no module, no web or C# code. | remove (or wire up if a later module needs a person's rank) |
| mod_workshop_expertise.lua:931-957 | `Bridge.familyRank(familyId, trade, region)` | Nothing calls it. | remove |
| mod_workshop_expertise.lua:2579-2588 (+ D.void, 847, 912; header 7-9) | `voidGame` and the "void" list | No command or file calls it; it is only exported (2662). The live data has `void = {}`. The void flag only zeroes `gameExpertise` in workplaceRank. | keep as a dev tool, or add a command for it; fix the header (the malt house is not on the list in the current data) |
| mod_workshop_expertise.lua:2686-2699 | command `workshop_tick_cost`, plus the profiler at 2652-2658 (`S.prof`) | No caller: not in web\mod.js, not picked up by overview (no `_status` suffix), no docs, no ps1. | keep as a dev tool (D-03); list it in BRIDGE_GUIDE, or drop the profiler |
| mod_workshop_expertise.lua:2700-2719, 1544-1594, 1907-1911; CONFIG CALIBRATION_CRAFTS / DOUBLE_COUNT_RATIO; data `own` | command `workshop_own_strokes` and the "does the game read the raised Labor Speed" measurement | The command has no caller. The measurement still has a job: it sets S.gameReadsFigure, which stops the stroke cut (1632). It is not proven yet. The live data has `own.off` with 14 crafts at one workplace-item and `own.on = {}`, so it has never compared anything. It needs 2 workplace-items with 3 or more crafts on each side, which only comes once workers rank up (about 1.8 game years). | Keep while it is unproven. A planned live test (a ranked crafter, compare stroke counts) would settle it; then remove recordOwn, ownComparison, D.own and the command. Mention the command in BRIDGE_GUIDE. |
| mod_workshop_expertise.lua:705-749 | famLost set-aside and restore in resolveRegion | Its own comment says nothing is set aside any more: records are added only when rec.t is not empty, and every family's rec.t was emptied by the migration. Live data has `famLost = {}`. `workshop_families_status.familiesGoneKept` is always 0. | remove (with D.famLost at 330 and 2756) |
| mod_workshop_expertise.lua:538-573, 1210-1220, 1349-1367, 470-475; CONFIG OLD_SCALE_DIVISOR, POINTS_PER_DAY, POINTS_PER_WORKED_DAY; status 2859-2865 | one-time migrations (I-15): family points to members ÷30, days-worked backfill, before_rescale backup, building-seed hand-over | Each runs once per family or seed. In the live data no seed has done=false, and every family has gone through pm/dm (`_meta.rescale` is present). Only a very old data file would still need them. | Keep for a release or two for old ledgers, then remove. The three CONFIG keys have no effect on a current ledger. |
| mod_workshop_expertise.lua:330, 1475; data `points`, `imported` | D.points (and the data key `imported = true`) | Nothing writes D.points (live data `points = {}`). scanFinish still walks it to forget demolished buildings. `imported` is left over from the stewardship import that was removed (comment 1029-1032). | remove |
| mod_workshop_expertise.lua:958-993, 55-60; CONFIG ENABLE_ITEM_VALUES, EXPERTISE_MULTI_INPUT, EXPERTISE_ARMS, EXPERTISE_ITEM_MAX | raising ExpertiseOnCraft on item rows | Switched off by design (48). The three EXPERTISE_* keys are read only when it is on. applyItemValues still runs every 100 ticks to write back the original values. | remove, or keep as a dormant switch. If kept, run the restore only once per load instead of every 100 ticks. |
| mod_workshop_expertise.lua:2084-2090, 2019-2021 (trk:* hooks), 2405-2412, 2211-2212, 177-178/181/187/192/196 | clean-up of text and state left by older versions (yield-row text, "Rank (" in "No modifiers", PANEL_MARK after the job, old S fields) | This only matters for a game still running with an older version's text on screen. Three hooks are registered just to call applyTracker. | Remove after one release. That drops three hooks (trk:SetCurrentBuilding, UpdateLaborTimeValue, SetYieldModifierText), fewer touch points for compat. |
| mod_workshop_expertise.lua:2357, 2417 | `S.testRows` test override for pop-up and People-tab rows | Test-only. It can only be set by a free-form Lua request (D-02). | keep as dev tool (D-03) |
| mod_workshop_expertise.lua:1524-1526 | `S.figureOff` hand switch | Only set through a free-form request. | keep as dev tool, or turn into a setting (ENABLE_FIGURES already covers it) |
| mod_workshop_expertise.lua:2661-2667 | about 19 exported functions "for measuring and testing" | Reached only by free-form probes (D-02). | keep as dev tool |
| mod_workshop_expertise.lua:364, 1883, 1951, 2651, 2254, 2348, 2361 | write-only fields: S.flushPiecesLast, S.beginMs, S.dayLenTicks (+ S.dayStartTick), S.worstTickAt, PS.labelsMade, PS.tabRoom, PS.tabWidestRow, PS.lastSteward | Written and never read by any command | remove, or add them to workshop_panel_status / workshop_tick_cost |
| mod_workshop_expertise.lua:2671-2685, 2897 | `workshop_panel_status` shown twice | overview collects every `_status` command, so the Mod page receives it on its own and again inside workshop_expertise_status.panel. | merge: drop the nested copy (2897) or rename the command so overview skips it |
| mod_workshop_expertise.lua:2720-2760 | `workshop_families_status` | Collected by overview, but mod.js only shows its raw JSON under the Workers "Details". No block is built from it. | keep (I-08) or wire into workersBody |
| mod_workshop_expertise.lua:1155 | `creditCrafts(info, fresh, today)`: `today` unused | dead parameter | remove the parameter |
| mod_workshop_expertise.lua:211-217, 244-277, 994-1006, 2379-2389 | copies of valid, ser, pathOf, find and widgetsOf | The same helpers exist in commands.lua:6, mod_animal_handling, mod_farm_fields and mod_stewardship. This file's ser is the only one that yields. | merge into shared Bridge helpers (I-06), low priority |
| mod_workshop_expertise.lua:133-136 | comment on MAX_PRODUCE_GAP_DAYS | Out of date: it says the 18 days between looks exceed the limit, but the limit is now 45 (it was written when the value was 10). | fix comment |
| mod_workshop_expertise.lua:290-301 | data-layout comment | Still describes `famLost` and `points` as live parts of the ledger | fix comment |
| CONFIG keys with no modcatalog.js entry (they show only under "All settings") | ENABLE_ITEM_VALUES, EXPERTISE_MULTI_INPUT, EXPERTISE_ARMS, EXPERTISE_ITEM_MAX, MAX_ACCRUAL_DAYS, LOOK_EVERY_TICKS, POINTS_PER_WORKED_DAY, CRAFT_FACTOR_PLAIN, MAX_CRAFT_CREDIT, OLD_SCALE_DIVISOR, RECENT_WORK_DAYS, FORGET_PERSON_REAL_DAYS, POINTS_PER_DAY, MAX_DAYS_PER_STEP, FORGET_FAMILY_DAYS, RANK_SIZE, EXPERTISE_CAP, MIN_STROKES, CALIBRATION_CRAFTS, DOUBLE_COUNT_RATIO, MAX_GIFTS_PER_SCAN, MAX_PRODUCE_GAP_DAYS, SCAN_EVERY_TICKS, SCAN_BUDGET_MS, ITEM_RECHECK_TICKS, FORGET_AFTER_TICKS, SAVE_EVERY_SECONDS, PANEL_MAX_CHARS (28 keys). Not settable at all, because they are tables that applySettings skips (commands.lua:89,101): ARMS_ITEMS, LABOR_POINTS_BY_RANK, WALK_BY_RANK, THRIFT_BY_RANK, YARD_BY_RANK. | These are internal tuning, migration or measurement constants exposed as raw settings. A player who changes OLD_SCALE_DIVISOR, POINTS_PER_DAY or POINTS_PER_WORKED_DAY changes nothing on a current ledger, and changing RANK_SIZE or EXPERTISE_CAP breaks the 5 x 100 rank model. | Make the migration, measurement and scheduling keys plain locals, not CONFIG. Optionally add catalog entries for MAX_ACCRUAL_DAYS, CRAFT_FACTOR_PLAIN, RECENT_WORK_DAYS and MIN_STROKES. |


#### Unattributed A3 (mod_diplomacy.lua, 1703 lines, IN FLIGHT)

| File:lines | What | Why it serves no feature | Recommendation |
|---|---|---|---|
| mod_diplomacy.lua:33 (read 508) | `PICK_WRITE` setting | Read by code, but no entry in web\modcatalog.js (shows only under "All settings"). Set to false, compliment/insult/news/warn are built from T_PLAIN, which has no tag lists; on every later ensureRows pass (`topic()`, 546-548) reading `forbiddenTags[1]` fails, so the row is rebuilt with AddRow on an existing name and counted as "added" each time | Remove the setting (always true), or add a modcatalog entry and fix the rebuild |
| mod_diplomacy.lua:282 | `S.lastNote` set by `note()` | Never read (status does not report it) | Remove, or report in diplomacy_status |
| mod_diplomacy.lua:579-580 | `S.rowsAdded`, `S.wordsAdded` | Accumulated, never read | Remove, or report in diplomacy_status |
| mod_diplomacy.lua:1367 | `S.relationsShown` | Counted, never read | Remove, or report |
| mod_diplomacy.lua:722 | `c.rippled` | Counted, never read | Remove |
| mod_diplomacy.lua:1441 | `q.sent` (field `sent = m.day`) | Stored into the queue and the records file, never read | Remove |
| mod_diplomacy.lua:517-518 vs 437-438 | `lordTopics` repeats the exact sentences of `illWords` / `wellWords` | Duplicated text; a reword in one place leaves the row Text and the shown words out of step | Merge: call illWords(lord)/wellWords(lord) |
| mod_diplomacy.lua:544-548, 571-575 | Repair of rows "made by an earlier copy of this file" | DT_Para starts fresh every game run (comment 534-535), so such rows exist only after a hot reload within one run: a developer path | Keep as dev aid (comment it so) or remove |
| mod_diplomacy.lua:273-277, 290-298, 315-332, 340-347, 282 | `valid`, `tableNamed`, `ser`, `loadTable`, `note` | Copies of helpers also in mod_events.lua (179, 331, 190, 187) and other modules; commands.lua has no shared version | Merge into a shared helper (low priority) |
| mod_diplomacy.lua:1585-1693 | `diplomacy_dry` command | No caller in web\*.js, src\*.cs, game\tools; referenced in game\BRIDGE_GUIDE.md:143 only | Keep as dev tool (D-03) |
| mod_diplomacy.lua:1522-1525 | status fields `feature`, `rowError`, `answerError`, `relationsOnLetterScreen`, `unansweredLapseDays`, `lettersNoticed`, `lettersSent`, per-lord `silver`/`influence` | Not shown by web\mod.js diplomacyBody (555-590); a row-building or answer error is invisible to the player | Wire up rowError/answerError as a chip on the Mod page; keep the rest as diagnostics |
| mod_diplomacy.lua:371, 1433 | `st.seen` (letter GUID -> day) | Grows forever in data\diplomacy.lua; only membership is used | Fix: prune entries older than ~60 days |
| REPO_LAYOUT.md:81-83 | Says a reply line begins with game text "Thank you for your hearty welcome." | Stale: line 142 now reads "Your greeting does you credit..."; no verbatim game text found (5-word overlap check against all 51 rows of data\diplo_text.json). The old line survives only in data\polish_backup_2026-11-30\Scripts\mod_diplomacy.lua:142 (data/ is git-ignored) | Fix doc |
| game\MASTER_FEATURES.md:330 | Says SHOW_RELATIONS and ANSWER_WITHIN_DAYS are "All settings" only | Stale: both now have modcatalog.js entries (194-195); only PICK_WRITE lacks one | Fix doc |


#### Unattributed / questionable items, group A4

| File:lines | What | Why it serves no feature | Recommendation |
|---|---|---|---|
| mod_service_record.lua:1096-1109 | `Bridge.serviceRecordFor(unit)` | No caller in any Lua module, web\*.js or src\*.cs (grep: only the header comment at line 45). Status uses `summary()` directly. | remove (or wire up if the retinue UI wants numbers) |
| mod_service_record.lua:1195-1227 | `service_record_revert` command | No caller: not in web\*.js, src\*.cs, game\tools, commands.lua overview (overview lists only *_status), not in PLAYER_GUIDE. Only MASTER_FEATURES.md:262 mentions "a player's revert". The retinue screen line "'x' was put back by you" (line 306) can only appear after a raw inbox request. | wire up (Mod page button per retainer) or fix doc / keep as dev tool |
| mod_service_record.lua:1228-1463 | `testEnv` + `service_record_selftest` | Test-only; called by nothing (no web, src, tools, docs). Uses the player's CONFIG (only garrisonSpread forced), so non-default settings (e.g. veteranBattles, cowardRouts, minBattlesBetweenChanges) make checks fail. Sets `S.selftest`, never read. | keep as dev tool (D-03); copy default CONFIG for the test; drop S.selftest |
| mod_service_record.lua:1464-1519 | `service_record_rehearsal` | Dev/test-only; called by nothing anywhere. `dataset(F, level)` can add an empty map entry to the real in-memory file table (saved at next write). | keep as dev tool (D-03) |
| mod_service_record.lua:100-106 | `deepcopy` | Used only by selftest and rehearsal | keep with the dev tools |
| mod_service_record.lua:620-628, 713-722, 855-872 (except control/owner), 1167-1177; CONFIG.keepSignals (71) | Battle readings kept "for checking the rules": waverTicks, orderedTicks, minCohesion, minCohesionFactor, minSquadMorale, minUnitMorale (and per-unit `u.morale` read at 837), `D.signals`, status `squads[]` / `recentBattleSignals` | No rule uses them (breaking uses only `control == FLEEING`). Saved into data/service_record.lua and shown ONLY in the Mod page raw "Details" JSON dump (web\mod.js `dumps`, line 330); nothing renders them. PLAYER_GUIDE:118 promises "the Mod page keeps each recent battle's readings". | keep as dev diagnostic (D-05) until breaking is confirmed in a real rout, then remove the morale/cohesion reads |
| mod_service_record.lua:88, 366, 794-797 | `BACKUP` file data/service_record_before_rollback.lua | Written on every rollback, never read, not reported, not in `records.files` (does not follow the save), not shown anywhere | keep as safety net but report its existence in status, or remove |
| mod_service_record.lua:1012 | `S.lastFull = os.time()` | Assigned, never read (status reports lastFullMs only) | remove |
| mod_service_record.lua:441 | `c.n = entry.n` on quirk changes | Stored in the data file, never read | remove or use in display |
| mod_service_record.lua:107-139 | `ser` Lua serializer | Copy of the same helper in mod_animal_handling.lua:228, mod_farm_fields.lua:98, mod_stewardship.lua:82, mod_workshop_expertise.lua:250 (simpler ones in mod_diplomacy.lua:315, mod_events.lua:190); no shared one in commands.lua | merge into a shared Bridge helper (I-06) |
| mod_service_record.lua:971-976 | local `levelName()` | pcall wrapper of Bridge.levelName; similar wrappers in other modules | merge (minor) |
| mod_service_record.lua CONFIG 52-58, 71-74 | rosterEveryTicks, battleQuietSeconds, softOnlyMaxSeconds, minFightTicks, maxXpStep, missingScans, keepSignals, keepBattles, maxRecords, maxLineChars | All read by code; no entry in web\modcatalog.js (show only under "All settings") | fine as internals; keepSignals goes with D-05 |
| mod_quirks.lua CONFIG 16-17 | scanEveryTicks, useLedgerFallback | Read by code; no catalog entry. scanEveryTicks = 0 would raise a modulo-by-zero error each tick (line 236) | fine as internals; guard against 0 |
| mod_quirks.lua:186-193 | name -> quirk ledger | A dead man is skipped before the ledger step, so his name's entry is never dropped; a later namesake with an empty quirk list could inherit it (only if lists ever come back empty) | fix (drop dead names, as mod_training does) |
| mod_quirks.lua:282-298 | `Bridge.quirkInfo` fields effect / description / gameText | Its only caller (mod_service_record) reads only `flavourOnly` | keep (cheap), or trim |
| mod_training.lua:151 | `S.lastCount = #units` | Assigned, never read (status uses #list) | remove |
| mod_training.lua:106-128 | `ralliedSet` | Near-copy of the squad walk in commands.lua `retinueUnits` (418-442); mod_service_record.observe and mod_retinue_skills walk the same squads | merge (Bridge.ralliedUnits helper) |
| mod_training.lua CONFIG 18, 20, 25-26, 30-32 | MELEE_BASE, ARCHERY_BASE, MAX_XP_STEP, MAX_DAYS_STEP, BONUS_STEP, EVERY_TICKS, SAVE_EVERY_SEC | Read by code; no catalog entry. EVERY_TICKS = 0 -> modulo by zero (line 296) | fine as internals; guard 0 |
| game\MASTER_FEATURES.md:256, 414 | "squad kills" / `killTimes` | Stale: the code no longer reads killTimes (comment lines 152-154); it counts foes from enemy squads' deathTimes | fix doc |
| game\MASTER_FEATURES.md:265 | setting "Morale at which a man breaks" | Stale: no such setting; the real ones are "Men can break", "How long the squad must flee" | fix doc |
| game\MASTER_FEATURES.md:262 | "a player's revert counts as a change and locks him" | Revert only adds a change entry if the quirk actually differed (lines 1215-1222); it always locks. Also no player-facing way to revert. | fix doc |
| game\MASTER_PLAN.md:40 | "Nobody breaks ... morale reads 1.00" | Stale: breaking now uses the squad's fleeing state | fix doc |


#### Unattributed / leftover items, group A5

| File:lines | What | Why it serves no feature | Recommendation |
|---|---|---|---|
| mod_animal_handling.lua:854-866 | `animal_handling_debug` command | Only reader of the probes below. Not called by web\*.js, src\*.cs, game\tools or docs; the overview (commands.lua:184) collects only `*_status`, so the Mod page never sees it | keep as dev tool (D-03), or remove together with the probes |
| mod_animal_handling.lua:400-404, 444-462 | `note()` pattern counter and the "what was seen, in words" loop | Feeds S.patterns, read only by animal_handling_debug. Research probe ("how we learn the game's routine"), runs on every busy tick | remove (D-04) or put behind a debug flag |
| mod_animal_handling.lua:576-587 | per-tick distance tracking (S.track, S.move) | "The proof that a balk stops it": read only by animal_handling_debug; reads `realPos` every team tick | remove (D-04) or debug flag |
| mod_animal_handling.lua:588-605 | team snapshots (S.snaps): realSpeed, repetitions, targetRepetitions, field_numUnplowed, field_ploughingPerc, gap | Read only by animal_handling_debug; reads extra game fields every tick; an error here sets S.teamError (noise in status) | remove (D-04) |
| mod_animal_handling.lua:94-107 (S.patterns, S.snaps, S.track, S.move, S.writes, S.restores), 196, 210 | debug counters | only animal_handling_debug reads them | remove with the probes |
| mod_animal_handling.lua:871-943 | `animal_handling_selftest` command | Test on stand-ins and a scratch ledger; no caller, not in docs | keep as dev tool (D-03) |
| mod_animal_handling.lua:867-870 | `Bridge.commands.animal_handling_try = nil` | Clears a removed test command left registered in a running game; pointless after one restart (old version in data\polish_backup_2026-11-30) | remove later |
| mod_animal_handling.lua:326 | `S.saveFailed` | Written, never read: a failed ledger write is not reported by animal_handling_status | wire up (report in status) |
| mod_animal_handling.lua:66-75 | CONFIG `FORGET_REAL_DAYS` | Read (659) but has no entry in web\modcatalog.js (shows only under "All settings") | add catalog entry or leave as advanced |
| mod_retinue_ui.lua:864-869 | `retinue_ui_refresh` command | "used for testing"; no caller in web, src, tools, docs | keep as dev tool (D-03) or remove |
| mod_retinue_skills.lua:445-455 | `retinue_skills_choose` command | Fallback for choosing without the screen; no caller in web, src, tools or docs (only the file's own comments) | keep as dev tool, or wire into the Mod page / mention in BRIDGE_GUIDE |
| mod_retinue_ui.lua:863 | `Bridge.mods.retinue_ui.apply`, `.config` | Exported fields nobody reads (grep: no `.config` or `.apply` use anywhere) | remove the two fields |
| mod_retinue_skills.lua:438 | `Bridge.mods.retinue_skills.config` | Exported field nobody reads | remove |
| mod_retinue_ui.lua:828 | `S.classPath` | Written, never read (not even in retinue_ui_status) | remove or show in status |
| mod_retinue_ui.lua:64 | `S.widget, S.squadComp = nil, nil` | Clean-up of state from earlier versions | remove later |
| mod_retinue_ui.lua:141-142 | strip ": Veteran" from the heading | Undoes the third rank's earlier name; only matters for a screen drawn by an old version in the same run | remove later |
| mod_retinue_ui.lua:230, 235 | otherLine tries list keys `units`/`soldiers`/`list` and fields `summary`/`line`/`text`/`status` | quirks_status and training_status return only `retainers` with `effect` (or numbers); those branches never match | trim (simplify) |
| mod_retinue_ui.lua:334 | `hasBinding(d, w)` parameter `w` | unused | drop the parameter |
| mod_retinue_ui.lua:793-795 | comment "kept by retainer NAME for a few seconds" | Stale: lines are kept by unit key (281-294) | fix comment |
| mod_retinue_ui.lua:126-127 | comment describing setManaged | Sits above FOES_MARK/gameText instead of setManaged (147) | move comment |
| mod_retinue_ui.lua:26-27, 28-33 | CONFIG `baseXp`, `fullXp`, `ranks[4].xp = 41` | Copies of commands.lua BASE_XP / FULL_XP; FULL_XP is a player setting ("retinue"), so changing it leaves the bar, the "bonus stops at" line and the Champion rank at 41 unless fullXp is changed by hand too (catalog help asks the player to) | wire up: read FULL_XP/BASE_XP from commands.lua (export them) |
| mod_retinue_ui.lua:24-54 | 14 CONFIG keys with no catalog entry: baseXp, dimOpacity, maxFoesLines, maxLineChars, maxServiceLines, tierTooltips, skillTooltips, slotChosenOpacity, slotOpenOpacity, slotLockedOpacity, hideUnusedSlots, openGraceSeconds, otherModulesSeconds, applyInHook | All read by code; show only under "All settings" | leave as advanced, or catalog the few a player would want (tooltips) |
| mod_retinue_skills.lua:26-59 | 3 CONFIG keys with no catalog entry: scale (display only), surveyEveryTicks, markerSeconds | Read by code; "All settings" only | leave as advanced |
| mod_retinue_ui.lua:28 / mod_retinue_skills.lua:37 | `ranks`, `tiers` in CONFIG | Tables: Bridge.applySettings skips non-simple values, so these are not settings despite sitting in CONFIG | fine; note in docs that they cannot be tuned |
| mod_retinue_ui.lua:72-77, mod_retinue_skills.lua:74-79, mod_animal_handling.lua:110-132, 228-256 | `valid`, `pathOf`, `find`, `clamp`, `ser` | Copies of commands.lua:6 local `valid` and of the `ser` in farm_fields/stewardship/service_record/workshop_expertise; no shared Bridge.valid / Bridge.ser exists | merge into shared helpers (I-06), optional |
| game\MASTER_FEATURES.md §12 (line 292) | "squad kills" listed as a Defeated foes line | Code removed it (mod_retinue_ui.lua:295-297: killTimes always empty) | fix doc |


#### Unattributed / questionable code, group A6

| File:lines | What | Why it serves no feature | Recommendation |
|---|---|---|---|
| mod_farm_fields.lua:72 | `local FIELD_TASKS = {...}` | Never read anywhere (grep: one hit, its definition) | remove |
| mod_farm_fields.lua:86, 377, 383, 467-469, 1385 | `S.fieldByPath` | Built on every scan and reset, never read | remove |
| mod_farm_fields.lua:1288 | `takenAtOnceFromThePanel = S.instant or 0` in status | `S.instant` is never set, so it is always 0. Leftover from when placements were taken in the panel hook (now done on the tick, see 1038-1039) | remove |
| mod_farm_fields.lua:1033 | `syncAreaTab(tab, fromGame)` | `fromGame` is never used; callers pass true (1155) / false (1144) | remove parameter |
| mod_farm_fields.lua:573, 657-658 | `turn.passed`, `plan.tight`, `plan.nearestOther` | Written, never read (not even by status) | remove, or show in status |
| mod_farm_fields.lua:1296-1359 | command `farm_fields_set` | No caller: not in web\*.js, src\*.cs, game\tools, any doc, or the commands.lua overview | keep as dev tool (D-03), or remove |
| mod_farm_fields.lua:1390-1394 | `Bridge.mods.farm_fields` exports planFor, smallestCircle, insidePoly, fieldAt, scan, placement, makeRow, rowWords, peopleRow, areaLine, config | Comment says "for dry tests"; no caller anywhere. Only onPanelHook, tick, records are used | keep as dev tool, or trim to used fields |
| mod_farm_fields.lua:19-30 | header calibration log ("seen 39 times on fields inside its circle") | Frozen measurement from calibration, repeated in MASTER_FEATURES.md:153. The live `audit` counter (746-776) still runs and is shown on the Mod page, so the evidence keeps coming in | keep (it is the reason for the rule); the number could move to the docs only |
| mod_farm_fields.lua:51-63 | CONFIG MARGIN_M, GUARD_M, SCAN_EVERY_TICKS, FORGET_AFTER_SCANS | Read by code, but no entry in web\modcatalog.js (only under "All settings") | fine as internal tuning; leave out of catalog |
| mod_farm_fields.lua:98-122, 168-186; mod_stewardship.lua:82-104, 146-164 | `ser`, `valid`, `pathOf`, `find` | Copies of the same helpers in animal_handling, service_record, workshop_expertise, events, diplomacy, compat, commands.lua | merge into a shared helper (I-06), low priority |
| mod_stewardship.lua:20-23 | header: "this module also counts the game days a workplace has actually been worked" | Stale: the rank now comes from workshop_expertise (Bridge.workplaceRank), as 350-352 say | fix comment |
| mod_stewardship.lua:362-378, CONFIG SENIORITY_DAYS_PER_RANK, D.worked | own seniority count, fallback when workshop_expertise is missing | workshop_expertise is line 1 of modules.txt, so the fallback never runs in practice; status still reports `daysWorkedOldCount` from old data | keep as fallback or remove with the D.worked record |
| mod_stewardship.lua:533-534 | `S.sc, S.tc = nil`; `wp.region = nil` | Migration for "older versions of this file"; nothing sets these any more | remove |
| mod_stewardship.lua:315, 321, 645 | herd `babyTime` read on every tick | Only reported as `herdBreedingTimer` in the status JSON; mod.js does not show it; costs an extra GetSquad per herd per tick | keep as diagnostic (D-04) or remove |
| mod_stewardship.lua:380-389 | regrowth log (growth, GROWTH_LOG) | Started as calibration (header 5-8: refill timing unknown). Still shown on the Mod page ("last regrowth seen on day N") | keep |
| mod_stewardship.lua:629-630 | exports evaluate, live, composeLine, config | "for dry tests"; no caller | keep as dev tool |
| mod_stewardship.lua:40-61 | CONFIG RECOVERY_CATCH_SHARE, RANK_SIZE, SENIORITY_DAYS_PER_RANK, SCAN_EVERY_TICKS, SQUAD_ID_SCAN, SAVE_EVERY_SECONDS, GROWTH_LOG | Read by code, no catalog entry | fine as internal tuning |
| mod_frontier.lua:14 | CONFIG `tier3HelmetItem = 294` | Never read. compat.lua:220 still checks EItemType 294 for it, and MASTER_FEATURES.md:374 says the report covers "helmet 294" | remove key + compat entry + fix doc, or wire up a helmet count |
| mod_frontier.lua:11-13 | CONFIG cacheSeconds, tier3ArmourItem | Read, no catalog entry (catalog `settings: []`) | fine |
| mod_frontier.lua:67-105 | `policyReport` | Computed but mod.js unfinishedBody shows nothing of it (only the raw Details view) | wire up a line on the Mod page, or drop |
| mod_buildings_wip.lua:18, 206-209 | CONFIG `FORCE_SHOW` | A table: Bridge.applySettings only takes number/boolean/string, and Bridge.mods.buildings_wip exposes no config, so it can only be set by editing the source. Comment says it may show nothing | remove, or keep as dev-only switch |
| mod_buildings_wip.lua:20, 22 | CONFIG AUDIT_EVERY_TICKS, CONTROL_ROW | Read, no catalog entry | fine |
| mod_buildings_wip.lua:217-235 | `apply` (unhide path) | Can write, but the carts can never pass (166-170 always adds a "missing" line for a workerless row) and the Dyer fails in v0.8.117. MASTER_PLAN.md:26 calls the module "Report only" | keep (would act after a game update); fix doc wording |
| mod_buildings_wip.lua:32-38 | `LEFT_ALONE` | Static explanatory text, only echoed by status; mod.js does not show it | keep or drop |


#### Unattributed / loose ends, group A7

| File:lines | What | Why it serves no feature | Recommendation |
|---|---|---|---|
| game\DomesdayBridge\Scripts\mod_events.lua:328 | `deckEvent(id)` | Never called (Grep: only its definition) | remove |
| mod_events.lua:187 | `note()` stores `S.lastNote` | S.lastNote is never read (the Bridge.log line is used) | remove the field, or show it in events_status |
| mod_events.lua:533, 562 | counters `S.heard`, `S.dressed` | Written, never read | show in events_status, or remove |
| mod_events.lua:536-551, 573-588 | `S.hookError`, `S.msgHookError` | Used only as gates; events_status does not report them (mod_popups does report its own) | wire up (add to events_status) |
| mod_events.lua:867-878 | command `events_soon` | No caller in web\*.js, src\*.cs, game\tools, docs | keep as dev tool (D-03) |
| mod_events.lua:879-923 | command `events_dry` | No caller in web\*.js, src\*.cs, game\tools, docs | keep as dev tool (D-03) |
| mod_events.lua:924-926 | `Bridge.commands.events_step = nil` | Only removes a test command left in an already running game; nothing after a restart | remove once no running game has the old command |
| mod_events.lua:184-185, 190-207, 331-339, 349-353 | clamp, hash, ser, tableNamed, setEntry | Copies of mod_diplomacy.lua:278, 280, 315, 290, 471 (ser also copies commands.lua sbSer) | merge into shared helpers (I-06) |
| mod_events.lua:433-459 | `world()` finds the player's pawn itself | Near-duplicate of Bridge.playerPawn (commands.lua:31), by another lookup (PawnCPP non-AI vs MyPawnCPP_BP3_C) | merge (use Bridge.playerPawn) |
| mod_popups.lua:141 | `S.lastKind` | Written, never read | remove or report |
| mod_popups.lua:1-12 | header comment | Describes only the royal tax and pictures; the scroll tidy (B-03) is not mentioned | fix doc (comment) |
| mod_popups.lua:209-226 | lapsed event scrolls collapsed | Runs even with popups ENABLED=false, against the catalog's "Off: every message is left exactly as the game shows it" | fix (gate on ENABLED) or fix doc |
| mod_editor.lua:17-23 | CONFIG ENABLED, OPEN_BROWSER, STOP_WITH_GAME, EDITOR_EXE | No entry in web\modcatalog.js: shown only under "All settings" | wire up (catalog entry) |
| mod_editor.lua:103, 118 | `S.startedAt`, `S.ticks` | Written, never read | remove |
| mod_editor.lua:134-141 | command `editor_start` | No caller in web, src, tools or docs (console only) | keep as dev tool, or document |
| mod_editor.lua:121-133 | `editor_status` | mod.js has no block for it: lands in "Other reports from the mod" as a raw dump | wire up (a small block) or accept |
| game\tools\editor-launcher.ps1:1-395 | whole start-up window | Not started by anything: mod_editor.lua:99-102 starts editor-with-game.ps1 directly; install.ps1 writes only exe/watcher; Grep "launcher" finds only the file itself and whats-in.txt. Its header claims mod_editor.lua starts it | wire up (in flight) |
| editor-launcher.ps1:303 | `elseif (...) { }` | Empty branch; also tests $script:lastDrawn just after setting it | remove |
| editor-launcher.ps1:16-19, 30-32, 195, 200-212, 318-338 | -TestKeys, -TestNoBrowser, -TestScreen, Save-Screen | Test-only paths | keep as dev tool (D-07) |
| game\tools\whats-in.txt:6 | "make-release.ps1 fills in {version}" | make-release.ps1 does not exist; the version always reads "dev build" | fix doc or build make-release (I-17) |
| install.ps1:155, 214 | looks in mod\DomesdayBridge\Scripts and tools\ first | Neither folder exists; a layout only proposed in REPO_LAYOUT.md:42-52 | keep (forward-compatible, I-17) |
| game\tools\editor-with-game.ps1:21-22 | params GraceSec, WaitForGameSec | No caller passes them | keep (harmless defaults) |
| game\tools\game.ps1:4-5 | hard-coded %USERPROFILE%\Domesday and Steam path | Works only on this machine (REPO_LAYOUT.md:85 says so) | keep as dev tool; parameterise before publishing |
| game\tools\game.ps1:8 | mutex "DomesdayBridgeInbox" | src\GameLink.cs:137-142 does not take it and deletes a waiting inbox.lua after 4 s, so an Invoke-Game request can be dropped while the Mod page polls | fix (GameLink waits/honours the mutex) |
| game\MASTER_FEATURES.md:390 | "Editor starts hidden with the game (being added) ... Nothing starts the editor with the game" | Stale: mod_editor.lua + editor-with-game.ps1 do it today | fix doc |
| mod_events.lua, mod_popups.lua, mod_keys.lua, mod_editor.lua, all .ps1/.cmd | "update check" | There is none: no check for a newer mod or game version in these files (no network use except localhost:8765). Only internal state versions (mod_keys.lua:28 S.version, mod_events.lua:36 rowsVersion / :43 ROW_FORMAT) and fixed text "made for Manor Lords 0.8.117" (whats-in.txt:23). Game-update checking is I-07 in compat.lua (not in this group) | none (report only) |


#### Unattributed / questionable items, group A8 (Session.cs, Army.cs, Foundry.cs, World.cs, Soil.cs)

Checked with Grep across src\*.cs, web\*.js, *.ps1, game\tools\*.ps1, game\**\*.lua and the docs.

| File:lines | What | Why it serves no feature | Recommendation |
|---|---|---|---|
| src\Session.cs:30 | `Describe(string d)`: renames the open transaction | Never called. The only other `Describe` in src is the unrelated static class in Schema.cs:87 | remove |
| src\Session.cs:46 | `ShiftVec(object, dx, dy, dz)` | Never called; World.cs:177 has its own private `Shift` that does the same with `Sane()` checks | remove |
| src\Session.cs:97-103 | `CurrentType(Target)` | Never called | remove |
| src\Foundry.cs:13, :51 | `SlotInfo.SiteTypes`: kind of each site, filled in ReadDeep | Never read: SitesFor/MapsJson/Compose/Reshuffle use only positions | remove, or use it (e.g. prefer sites the game used for the same kind) |
| src\Foundry.cs:312-319 (+ Server.cs:152 `/api/selfcheck`) | `SelfCheckJson`: dry-run of Export's round-trip check | No caller in web\*.js, no mention in any doc or script. Export runs the same check itself | keep as dev tool (new D-ID or D-03-like), or wire up to the Save dialog |
| src\Army.cs:368-372 | `SetRetinueXp` `all` branch: one value for every retainer | realm.js only ever sends `values` (realm.js:80, :91) | remove, or wire up ("set all") |
| src\Army.cs:356 | retinue unit `age` written as always-null | Never filled, never read by web | remove |
| src\Army.cs:352; src\World.cs:78, :89, :99 | JSON fields `squadId` (retinue), `meta.hasDaysTotal`, `meta.daysTotal`, region `lv`, lord `portrait` | No web\*.js reader (grep for `.squadId`, `hasDaysTotal`, `.daysTotal`, `.lv`, `.portrait`: none) | remove or show them (low value either way) |
| src\Soil.cs:54-106 (modes `scale`, `blob`, `level`; keys m0/m1/m2, mask, peak, gamma) | Three of the six soil modes and their parameters | The UI sends only `rich`, `poor`, `amplify` (atlas-inspector.js:170-172; /api/foundry uses rich/amplify). No other caller anywhere | remove, or wire up as soil tools |
| src\Soil.cs:13 (+ Server.cs:88 `which=limits`) | Reading the fertility-limits grid over /api/grid?which=limits | No web caller asks for the limits grid; `Limits` is otherwise only written by PaintRect. Also /api/paint `limits=0` is never sent, so the limits are always overwritten with the painted values | keep the property (PaintRect needs it); drop the read branch or show the limits layer |
| src\World.cs:313-331 vs src\Army.cs:28-36, :53-57, :239-255 | `CloneNode` has its own squad-ID and unit-relink code | Duplicates `NextSquadId`/`RelinkUnit`/`ImportNode` and is weaker: new ID ignores nodes' squadID and regions' retinueSquadID; copies dead herd animals; leaves HoundOwnerIndex / Task.targetUnitIndex pointing at the original herd; does not clear killTimes/deathTimes/engagedSquads | merge onto NextSquadId + RelinkUnit (fix) |
| src\World.cs:279-286 vs src\Army.cs:144-156 | `SetHerd` vs `SetSquadSize` unit cloning | Same clone-and-jitter loop; SetHerd does not reset HoundOwnerIndex / Task.targetUnitIndex on the clones, SetSquadSize does | merge |
| src\Army.cs:205-222 vs src\World.cs:205-224 | `PlaceLinked` vs `MoveNodeLinked` | Near copies; PlaceLinked always rewrites regionPos and sets the region centre's z on originRegionLocation / migratedToPos, MoveNodeLinked only on region change and keeps the old z | merge (one helper with an "always relink" flag) |
| src\Foundry.cs:51; Server.cs:208 | inline `"::"` stripping | Copies `Session.EnumShort` (World.cs:27, private) | make EnumShort internal and reuse |
| src\Foundry.cs:60-72 | `SitesFor` / `RoadsFor` | Same dedupe loop twice (300 vs 600 cm cells) | merge (minor) |
| src\Foundry.cs:293 | `File.WriteAllBytes(mainPath…); File.WriteAllBytes(descrPath…)` | MASTER_PLAN:44 says "atomic save writes" wait on a rebuild of Domesday.exe, but the source has no atomic write at all (no temp+move/Replace anywhere in src except GameLink's inbox). The exe (11/29 09:58) is newer than Foundry.cs (09:51) | fix doc (it is not waiting on a rebuild, it is not written) or implement |
| src\Army.cs:18-24 | `SquadCamp`: non-camp buildings get only +400 against a 900 threshold | Any building within ~5 m of a squad's campLocation counts as its camp, so DeleteSquad (Army.cs:138) could delete and MoveSquad (:130) could move an unrelated building | fix (require bType 100, or a tighter threshold) |
| src\Foundry.cs:273-274 | Export sets saveName/date in the document before the self-checks | If a check fails, the open document keeps the new name/date outside the journal | minor; move after checks |


#### Unattributed / dead / questionable items: group A9

| File:lines | What | Why it serves no feature | Recommendation |
|---|---|---|---|
| src\GameLink.cs:89 | `Install` copies only `*.lua`, not `Scripts\modules.txt` | Not dead, a **bug**: commands.lua:706 loads feature modules only from Scripts/modules.txt. A fresh install from the editor's "Install the mod" button gives a bridge with no feature modules at all. A Reinstall leaves an old modules.txt, so modules added since (e.g. weather) never load. install.ps1:165 copies modules.txt | fix (copy modules.txt), or better merge: have the button run install.ps1 |
| src\GameLink.cs:83-104 | `Install` duplicates install.ps1 (I-10) with less: no older Win64\Mods UE4SS layout, no "Keybinds :" fallback anchor, no mods.txt backup, no editor_location.txt (I-09), no main.lua check, no source in mod\ | Second, weaker installer that can disagree with the real one | merge (call install.ps1) or reduce to "run Install.cmd" guidance |
| src\Server.cs:85 | `/api/close` route | No caller in web\*.js, *.ps1, *.cmd, *.lua | remove, or wire up a "Close save" action |
| src\Server.cs:152 + src\Foundry.cs:313-319 | `/api/selfcheck` route and `Session.SelfCheckJson` | No caller anywhere; export runs its own check (Foundry.cs:277-280). Register F-65 says "Self-check": only the placement check is reachable | remove, or wire up in the UI (F-65) |
| src\Server.cs:83 | `/api/thumb` `coat` query (serves `<slot>_coat_0.png`) | No caller sends `coat` (only views.js:35 without it) | remove branch, or use it in the library cards |
| src\Server.cs:88 | `/api/grid?which=limits` | No caller requests the limits grid (core.js:102 fetches only the soil grid); the limits grid is edited in step with paint but never displayed | keep if a limits view is planned, else remove the branch; fix register F-59 wording |
| src\Server.cs:120 | `/api/paint` `limits=0` switch | Never sent; limits always follow the paint | keep (harmless) or remove the switch |
| src\Program.cs:16 | `AppDir = ...GetDirectoryName(GetDirectoryName(...+"\\"))` | Overwritten on line 17 before any read | remove |
| src\Gvas.cs:93 | `Prop.T` getter | No use anywhere in src\ | remove |
| src\Gvas.cs:99, 116 | `Document.EngineBranch` | Parsed and stored, never read | keep (cheap, informative) or remove |
| src\MapData.cs:24, 50 | `Survey.Level` | Written, never read | remove |
| src\Program.cs:28-72, src\Schema.cs:1-107 | `roundtrip` and `schema` command-line tools | No feature in the game or editor UI; developer tools (README.md:45-46 only). `schema` produced data\schema_main.txt, the F-53 Field guide; data\schema_misc.txt is served by nothing (REPO_LAYOUT.md only) | keep as dev tool (D-06) |
| src\Server.cs:28-34 + src\GameLink.cs:136-144 | Single-threaded request loop + `Run` waits up to `timeoutMs` (max 180 s) | Not dead: while a game command waits, every other editor request (link pill poll, map tiles) blocks | fix (handle requests on worker threads, or cap the wait) |
| src\GameLink.cs:139-142 | `Run` deletes a still-pending inbox.lua after 4 s and writes its own | A request from game.ps1 (D-01) or another tab can be lost silently | fix (queue or fail with "busy") |
| src\GameLink.cs:145 | `Run` timeout leaves out_<id>.txt for the game to write later, never removed | io\ folder collects orphan out files | fix (sweep old out_d*.txt) |
| src\MapData.cs:193 / Server.cs:163-168 | Survey import reachable only right after a capture (gamelink.js:94, 118) | If the import step fails after a long capture, there is no way to import what the game already wrote without capturing again | wire up an "Import last capture" action (optional) |


#### Unattributed A10 (web\mod.js, web\modcatalog.js, web\gamelink.js)

Catalogue cross-check result, method: every `{ key }` in modcatalog.js (16 features, 124 keys incl. master switches) was looked up in the named module's CONFIG (retinue: commands.lua:408), then every CONFIG key was searched as a word outside its CONFIG block in its own file (scratch script a10_keys.ps1) and the low-count reads were read by eye.
- (a) Dead catalogue entries (key not in the module's CONFIG): **none**.
- (b) Catalogue entries whose key exists but is read only by the CONFIG declaration (or only echoed in a status report): **none**. Every catalogue key has at least one read that changes behaviour or display (e.g. diplomacy.ANSWER_OLD_LETTERS mod_diplomacy.lua:1439, retinue_skills.keyNextTier/keyNextSkill :419-420 at load, popups.FILL_ROYAL_TAX mod_popups.lua:118, stewardship.RESUME_BAND_MIN mod_stewardship.lua:407).
- Commands the page / link call that the Lua lacks: **none** (overview, settings_set, settings_reset, survey and all 19 reports exist).

| File:lines | What | Why it serves no feature | Recommendation |
|---|---|---|---|
| game\DomesdayBridge\Scripts\mod_frontier.lua:14 | CONFIG `tier3HelmetItem = 294` | No code reads it (0 reads outside CONFIG); it still appears on the Mod page under "Other unfinished systems" > All settings as a raw dial that does nothing | remove (or wire up: count tier-3 helmets beside tier-3 armour at mod_frontier.lua:48) |
| game\DomesdayBridge\Scripts\mod_retinue_ui.lua:26-27 vs commands.lua:400-401, 408 | `retinue_ui.baseXp` / `retinue_ui.fullXp` duplicate `BASE_XP` / `FULL_XP` (the latter is setting `retinue.FULL_XP`) | Two settings that must be kept equal by hand; the catalogue says so in both help texts (modcatalog.js:95, :167). Changing one without the other makes the retinue screen's bar and ranks disagree with the bonus actually applied | merge: retinue_ui should read the live value from the retinue code (e.g. expose FULL_XP/BASE_XP on Bridge) and drop its own two keys; then delete the `fullXp` catalogue entry |
| game\DomesdayBridge\Scripts\mod_workshop_expertise.lua:84, 94, 102 | `POINTS_PER_WORKED_DAY`, `OLD_SCALE_DIVISOR`, `POINTS_PER_DAY` exposed as settings | One-time migration constants for points earned under the old scale; offered to the player as raw dials under Worker experience > All settings, where changing them can only do harm on the next migration | keep the code, move these three out of CONFIG into file locals so `settings_list` stops reporting them |
| game\DomesdayBridge\Scripts\mod_workshop_expertise.lua:48, 57-59 | `ENABLE_ITEM_VALUES` (false) and `EXPERTISE_MULTI_INPUT`, `EXPERTISE_ARMS`, `EXPERTISE_ITEM_MAX` exposed as settings | The comment at :45-47 says this mechanism is retired ("Off since experience became ours"); still offered as four raw dials on the Mod page | keep as dev switch but move out of CONFIG, or remove with the code it guards (:962-980) (owner of mod_workshop_expertise to confirm) |
| web\mod.js:781 | `return { mount, onLink, state: S }` | `ModPage.state` is referenced nowhere in web\*.js; only useful from the browser console | keep as dev tool (say so in a comment) or remove |
| web\gamelink.js:101, 107 | `follow(job, t0, say, anyAge)` parameter `anyAge` | The only caller (gamelink.js:93) never passes it, so the `anyAge ||` branch is dead | remove the parameter |
| web\mod.js:648-666 (popupsBody) and :701 | "Royal tax message" block | Shows only B-01. `popups_status` also reports B-03 (`messageScrolls`, mod_popups.lua:287) and the B-02 picture fix, but neither is drawn; they are reachable only in "Details" raw JSON | wire up: one fact line for message scrolls and empty pictures; rename the block "Messages" to match the catalogue card |
| web\mod.js:689-704 (BLOCKS) | no block for `editor_status` (I-09) | The overview returns `editor_status`, but no block owns it, so it appears only as raw JSON under "Other reports from the mod" | wire up a small block, or leave as dev-only and say so |
| web\modcatalog.js (whole) | no entries for modules `editor` (mod_editor.lua:18-23) and `compat` (commands.lua:1308-1314) | Their settings (ENABLED, OPEN_BROWSER, STOP_WITH_GAME, EDITOR_EXE; CHECKS_ON, FORCE_ON_<name>) show as cards titled "Editor" / "Compat" labelled "A feature this page does not know yet" | wire up: add catalogue entries (compatBody's help at mod.js:683 already sends the player to the raw "Compat" card) |


#### Unattributed / questionable code, group A11

Every function in the six files has at least one caller (checked by grep over web\*.js). Every /api call they make exists in src\Server.cs
(/api/paint 117, /api/underlay 106, /api/mapdata 155, /api/mapheight 156, /api/maptile 157, /api/placecheck 153, /api/op 122 with all 18 op types
at 178-202, /api/set 115 via D.set). Nothing is commented out. What remains is write-only state, duplicated helpers, a stale comment and small bugs.

| File:lines | What | Why it serves no feature | Recommendation |
|---|---|---|---|
| web\mapdata.js:7, 31 | `MapData.rev` ("bumped whenever the data changes, so renderers can rebuild caches") | Written only; no file reads it. Renderers rebuild on the 'mapdata' event instead. Comment is stale. | remove (or fix the comment) |
| web\soilroll.js:149 | `this.ms` (roll time in ms) | Written only; never shown or read. Timing leftover. | remove |
| web\atlas-render.js:29 | `COL` exported on `Atlas` | `Atlas.COL` is read nowhere (the closure uses its local `COL`). | remove the export |
| web\mapdata.js:140 | `rec.failed = true` on tile error | Never read; drawTiles only checks `rec.ok`. | remove, or use it to skip/retry failed tiles |
| web\mapdata.js:6 | `supported` comment "false = the running program has no /api/mapdata" | Only read inside `load` (line 12) to skip a repeat request; nothing else uses the false state. | keep; trim the comment |
| web\soilroll.js:208 vs 209-213 | Comment "not while typing in one of its fields" | The handler does not check focus, so Esc in the seed box cancels the preview. Stale comment or missing check. | fix (add the typing check) or fix comment |
| web\atlas-input.js:28-30, 293-295; web\atlas-inspector.js:119-121 | Pond centre + mean radius computed three times | Same loop copied. | merge (one `pondGeom(n)` helper) |
| web\atlas-input.js:363-372 and web\atlas-inspector.js:43-50 | Distance to traced roads: `Atlas.roadDist` and `audit`'s `tracedDist` | Same segment-distance loop twice (roadDist also counts learnedRoads; audit subtracts 200 cm). Results differ between live warnings and the panel's placement list. | merge |
| web\atlas-input.js:40-47 and web\mapdata.js:101-108 | Point-in-polygon `Atlas.inPoly` and `MapData.inPolygon` | Same algorithm, two input shapes. | merge |
| web\atlas.js:52-53, web\atlas-render.js:98, web\soilroll.js:43-54 | Nearest-region-centre search three times | Copies. Also: soil re-roll's region scope uses nearest centre while the map tint/regionAt uses the captured borders, so a region roll can spill past the region outline shown on the map. | merge (use Atlas.regionMap when real) |
| web\atlas-render.js:65-72 and web\soilroll.js:33-42 | Two "thin dark line" masks (brush keeps roads; roll keeps roads) | Same 3x3-step-4 max test on different inputs (channel 2 only vs sum of crops minus rich lift), so the brush and the roll protect different cells. | merge or document |
| web\atlas-input.js:345 (dab, smooth mode) | Blend reads `src[i ± GN*8]` while y starts at 1 and ends at GN-2 | Out-of-range reads give NaN, stored as 0: blending at the top/bottom map edge rows sets fertility there to 0. Bug (edge only). | fix (clamp ya/yb to 2..GN-3 for smooth) |
| web\mapdata.js:164 (Place.judge) | "in water" is a "bad" warning for every kind | Fish and Eel nodes dragged into water are flagged bad, while `audit` (atlas-inspector.js:55) exempts Fish/Eel. Inconsistent. | fix (exempt Fish/Eel like audit) |
| web\soilroll.js:209-213 + web\app.js:75-80 | Esc handled twice | Esc cancels the soil preview (soilroll.js) and then app.js also clears the map selection. Minor UX bug. | fix (stopPropagation or check SoilRoll.el in app.js) |
| web\atlas.js:41 + atlas-render.js:309 | Layer "Rocks, bushes and fishing spots" (kids) draws only when "Resources" is also on | Not stated in the layer menu. | keep; mention in the label or drop the dependency |
| web\atlas-inspector.js:170 | "Make fertile" button | Server (Soil.cs:103-104) also adds/removes the region's strength_Fertility tag; the button's help does not say so. | fix doc (help text) |


#### Unattributed items, group A12 (editor web shell)

Verified with case-sensitive searches across web\*.js and index.html (these are browser globals; nothing in src\*.cs, *.lua or *.ps1 can call them).

| File:lines | What | Why it serves no feature | Recommendation |
|---|---|---|---|
| web\core.js:146 | `D.goodName` | Never called. atlas-inspector.js:199/205 reads `D.labels.goods` directly and repeats the `'Good #' + t` fallback | remove, or use it in atlas-inspector |
| web\ui.js:179-182 | `UI.btn` | Never called anywhere | remove |
| web\ui.js:40, 48, 123 | exports `UI.hideTip`, `UI.menuOpen`, `UI.popoverOpen` | Never used outside ui.js (the inner `hideTip` is used) | remove the exports |
| web\ui.js:138 | `el.reposition` on popovers | Never called | remove |
| web\core.js:293 | `root.reload` on property trees | Never called | remove |
| web\core.js:79-90 | `D.run` options `noRefresh`, `refreshOnError` | No caller passes them | keep (cheap) or remove |
| web\core.js:207, 213 | `D.tree` option `onChange` | No caller passes it | keep or remove |
| web\icons.js:124-135 | `Icons.sprite` and its `sprites` cache | Never called (atlas-render.js uses only `Icons.path` / `Icons.draw`) | remove |
| web\icons.js:137 | exported `P` and `names()` | Never used outside icons.js | remove from the return object |
| web\icons.js:50, 51, 60, 69, 71, 72, 83, 84 | icons `chevronLeft`, `arrowRight`, `more`, `clock`, `menu`, `play`, `drop`, `tree` | No `icon()`, `Icons.draw`, RES table, modcatalog/mod.js icon field or menu item names them | remove (or keep as a spare set) |
| web\views.js:3 | `RES_TYPES` | Same 9 resource types as `RES_ORDER` in atlas.js:17, in another order | merge (derive from RES_ORDER) |
| web\views.js:210 and web\realm.js:15 | strength-tag chips (`strength_*` -> gold tag) | Same code written twice | merge into one helper |
| web\views.js:140-141 and web\dialogs.js:15-16 | placement-audit warning toast after forge / compose | Same code written twice | merge into one helper |
| web\ui.js:43 | context-menu item comment | Lists `alt: { icon, tip, onClick }` but code also reads `alt.label` (line 85) | fix comment |
| web\style.css:303 and 320 | two `@media (max-width:640px)` blocks | Duplicate breakpoints in two places | merge |
| src\Server.cs:152 (seen from web) | `/api/selfcheck` | No web\*.js file (or any other file) calls it, so the "Self-check" half of F-65 is not reachable from the UI | wire up or remove; fix docs/register |
| src\Server.cs:85 (seen from web) | `/api/close` | No caller anywhere | remove or wire up |

No unused CSS selectors were found: all ~270 class/id selectors in style.css appear in string literals in web\*.js or index.html. No commented-out code in these files.


---

## 4. Player-facing list for the start-up window

These lines are written for `game\tools\whats-in.txt` (keep a line under about 46 characters). Each one is checked against the code, and each is marked as one of:
- **live**: in the code and on;
- **live, off at first**: in the code, but a fresh install has it switched off;
- **being built**: no working code yet.

**The settlement and its workers**
- Every worker earns skill in their own trade: **live**
- Five ranks, Novice to Master, kept per person: **live**
- Faster crafting: up to +14 Labor Speed: **live**
- Faster walking at work: up to 12%: **live**
- Gardens, orchards, hives: up to 20% more: **live**
- Ranks shown on panels, People tab, pop-ups: **live**

**The land**
- Farmhouses work only the fields you pick: **live**
- Ox drivers learn; a beginner's ox balks: **live**
- Hunting and fishing rest so stocks recover: **live**

**The retinue**
- Battle experience kept: up to +30% att/def: **live**
- Melee and archery training grow with service: **live**
- 30 of the 53 quirks now change a stat: **live**
- Service records: battles, losses, new quirks: **live**
- A skill tree: four tiers, twelve skills: **live**

**Letters and lords**
- Lords read your letters, answer, write first: **live, off at first**
- Gifts, feasts, loans, oaths, marriage ties: **live, off at first**
- Haggle over silver; your good name counts: **live, off at first**
- Silence has a cost: requests lapse: **live, off at first**

**Village events**
- About thirty events, fitted to the season: **live, off at first**
- Two answers each, every cost shown up front: **live, off at first**
- Left unanswered 30 days, silence decides: **live, off at first**

**Fixes to the game itself**
- Royal Tax message: words, not a black box: **live**
- ...at most once in 180 days, else accepted: **live**
- "A New Message" numbers no longer pile up: **live**
- Pictureless messages lose their black box: **live**
- Letter screen's "Current relations" filled in: **live, off at first** (it is part of diplomacy)
- Road removal (ALT) on a key you choose: B: **live**
- Lords who never read letters now do: **live, off at first**
- Retinue experience is kept, and it counts: **live**
- Retinue screen: real skills, not padlocks: **live**
- Quirks and training finally do something: **live**

**Weather** (updated 2026-12-01)
- Four strengths: Off, Harsh, Brutal, Extreme: **live** (on at Harsh; omens and tolls need the village events, off at first)
- Thunderstorms with lightning fires, hail, gales: **live**, but the mod's own fires and lost crops wait for their test steps (F-21)
- Floods, drought and wildfire: **live**; soaked grain, drowned fields and wildfires wait for their test steps
- Great frosts, late frosts, years of wrath: **live**; burned firewood and frozen shoots wait for their test steps

**Villagers and travellers** (added 2026-12-01)
- Magnifying glass on a villager: a card, follow: **live, off at first** (no Mod page card; `CARD_ENABLED` and the others under "All settings")
- Travelling companies that remember you: **live** (watching only)
- (companies can be watched; dealings come later): true: the messages are off (F-26)

**The editor and your records**
- Your saves in the browser: map, soil, date: **live**
- Move or add resources, write a new slot: **live**
- Mod page: switch features, tune the dials: **live**
- Live view of what each feature is doing: **live**
- Records follow each save, autosaves too: **live**
- The editor opens with the game, hidden: **live**
- After a game update, broken parts switch off: **live**
- This start-up window: **live** once the installer has been run (started by `mod_editor.lua` since 2026-12-01)

### Checked against the current `whats-in.txt`

Every line there is true to the code, with three notes:
- Lords and events are "off at first", which the file already says.
- "Letter screen's 'Current relations' filled in" also needs the diplomacy switches on.
- The file has no line for the safety switch-off after game updates (I-07) or for the editor starting with the game (I-09); both could be added.

---

## 5. In flight: re-check later

Refreshed 2026-12-01, morning. "Mapped" is the length the map above was made from; "now" is the length on 2026-12-01. Where they differ, the map's line numbers have drifted and the rows should be checked again.

**Mapped again or new on 2026-12-01** (maps current):

| File | Lines now | Note |
|---|---|---|
| `game\DomesdayBridge\Scripts\mod_weather.lua` | 1927 | new (F-21, F-22); in `modules.txt`; compat contract `weather`; Mod page card, no block (shown under "Other reports") |
| `game\DomesdayBridge\Scripts\mod_villager.lua` | 1371 | new (F-23, F-24); in `modules.txt`; no compat contract, no catalogue card, no block |
| `game\DomesdayBridge\Scripts\mod_companies.lua` | 1668 | new (F-25, F-26); in `modules.txt`; compat contract `companies`; Mod page card, no block |
| `game\DomesdayBridge\Scripts\mod_popups.lua` | 336 | was 308: the first-message sweep (B-01) |
| `game\DomesdayBridge\Scripts\mod_editor.lua` | 233 | was 149: starts the start-up window (I-16) |
| `game\tools\editor-launcher.ps1` | 441 | was 395: rewritten as a Windows Forms window |
| `game\tools\whats-in.txt` | 89 | was 82: Weather and "Villagers and travellers" groups |
| `src\Oodle.cs` | 171 | was 133: decoder modes, no DLL needed |
| `src\Kraken.cs` | 707 | new (I-25) |

**Still to re-check** (maps as read on 2026-11-30):

| File | Mapped | Now | Note |
|---|---|---|---|
| `game\DomesdayBridge\Scripts\mod_events.lua` | 935 | 1040 | the five aftermath events (`wx_*`), `Bridge.eventsTell`, `Bridge.eventsCalamity`, the weather lane (F-22) |
| `game\DomesdayBridge\Scripts\mod_diplomacy.lua` | 1703 | 1761 | `Bridge.diplomacyCalamity` and the calamity letters (F-22) |
| `game\DomesdayBridge\Scripts\compat.lua` | 694 | 807 | contracts `weather` and `companies` added (19 in all) |
| `game\DomesdayBridge\Scripts\commands.lua` | 1508 | 1500 | `Bridge.valid`, `Bridge.ser`, `Bridge.playerPawn(mapOnly)`; `status` removed (3.0) |
| `game\DomesdayBridge\Scripts\modules.txt` | 16 | 19 | `villager`, `weather`, `companies` added |
| `web\modcatalog.js` | 256 | 323 | cards `companies`, `weather` |
| `web\mod.js` | 786 | 794 | no blocks for the new modules |
| `install.ps1` | 232 | 585 | bundled UE4SS, editor build, `launcher` line (I-10) |
| `make-release.ps1` | - | 216 | new, not mapped (I-17) |
| `game\tools\editor-with-game.ps1` | 128 | 128 | same length; contents not re-checked |
| the other modules edited in the 2026-12-01 clean-up (3.0) | various | various | `mod_workshop_expertise.lua`, `mod_service_record.lua`, `mod_stewardship.lua`, `mod_animal_handling.lua`, `mod_farm_fields.lua`, `mod_retinue_ui.lua` and others: rows removed in the clean-up |

---

## 6. Summary

**Files mapped: 66** (62 on 2026-11-30, plus `mod_weather.lua`, `mod_villager.lua`, `mod_companies.lua` and `src\Kraken.cs` on 2026-12-01). Every line of each is attributed, as read. The rows marked "-", "dead" or "unused" are the unattributed ones, collected in section 3 (as of 2026-11-30; the new maps note theirs in the rows). Not mapped: `make-release.ps1`, `Uninstall.cmd`.
- Lua: 23 (`main.lua`, `commands.lua`, `compat.lua`, 19 modules, `modules.txt`)
- Tools: 10 (`game.ps1`, `editor-with-game.ps1`, `editor-launcher.ps1`, `whats-in.txt`, `install.ps1`, `uninstall.ps1`, `Install.cmd`, `build.cmd`, `Start Domesday.cmd`, `.gitignore`)
- C#: 14
- Web: 19

**About 24,700 lines in all on 2026-11-30** (Lua about 15,700, C# about 3,100, web about 4,900, tools about 960). The 2026-12-01 additions bring about 5,700 more: `mod_weather.lua` 1927, `mod_villager.lua` 1371, `mod_companies.lua` 1668, `src\Kraken.cs` 707.

**Register** (2026-12-01):

| Category | Count | Live | Live, unconfirmed / report only | Being built |
|---|---|---|---|---|
| F: mod features (F-01..F-26) | 26 | 19 (F-23 off at first; F-25 watch-only) | 4 unconfirmed (F-16, F-18, F-21, F-22), 2 report only (F-19, F-20) | 1 (F-26 company messages: written, off) |
| B: fixes to the game (B-01..B-12) | 12 | 11 | 1 unconfirmed (B-04) | 0 |
| I: infrastructure (I-01..I-17, I-20..I-25) | 23 | 23 (I-15 spent; I-16 waits for the installer) | - | 0 |
| F: editor features (F-50..F-71) | 22 | 22 (F-65's self-check is dead) | - | 0 |
| D: developer tools (D-01..D-08) | 8 | 8 (dev only) | - | - |

**Unattributed:** about 230 entries across the twelve lists in 3.4. They come down to the 13 groups in 3.1. Most are small: values written and never read, duplicated helpers, dev commands.
