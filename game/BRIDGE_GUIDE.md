# Working on the Manor Lords mod through DomesdayBridge

Manor Lords (v0.8.117, Unreal Engine 5.5) is running on this PC with UE4SS 4.0 and our Lua mod "DomesdayBridge".
The mod lets you run Lua inside the live game and holds the gameplay features we add.
The game's pak files are encrypted and we do not touch them; everything is done at runtime in Lua.

## Running Lua in the game

```powershell
. "$env:USERPROFILE\Domesday\game\tools\game.ps1"
Get-GameAlive                      # True when the game is up
Invoke-Game 'P("hello") return 1+1'  # P(...) prints lines; the return value comes back after "=> "
```

Output: first line `OK` or `ERR`, then printed lines, then `=> result`. Calls are serialised; keep each one short
(under a second of work) and keep printed output small (a few KB). `G` is a table that persists between calls.
Use single-quoted PowerShell here-strings (`@' ... '@`) for multi-line Lua.

## Reference material (read only what you need; these files are large)

- `C:\Program Files (x86)\Steam\steamapps\common\Manor Lords\ManorLords\Binaries\Win64\ue4ss\CXXHeaderDump\ManorLords.hpp`
  (all native classes/structs with properties and function names; function signatures show `void` for every return type, which is wrong: call them and look)
- other `*.hpp` files in that folder are blueprint classes (widgets such as `retinueEditor.hpp`, `squadStats.hpp`, `buildingCardWidget.hpp`, `policyWidget.hpp`)
- `...\ue4ss\UE4SS_ObjectDump.txt` (50 MB: every object; grep it, never read it whole)
- `<repo>\game\DomesdayBridge\Scripts\commands.lua` (our existing code: retinue experience, survey, module loader)
- UE4SS Lua API docs: https://docs.ue4ss.com/dev/lua-api.html

## Lua facts that cost us time (trust these)

- `FindAllOf("ClassName")` returns a table of objects or nil; includes derived classes. `FindFirstOf`, `StaticFindObject("/Script/...")`.
- Read/write properties directly: `u.combatExperience = 7`. FName/FString/FText: `x:ToString()`. Set text on a widget: `w:SetText(FText("..."))`.
- Enums come back as numbers (compare with `tonumber(x)`). Accessing a property that does not exist returns an invalid "TrivialObject", not nil and not an error: check with a known-good object before trusting a name.
- TArray on an object: `#arr`, `arr[i]` (1-based), `arr:ForEach(function(i, elem) local v = elem:get() end)`.
  Structs returned BY VALUE from functions become Lua tables whose array elements are `RemoteUnrealParam`: use `arr[i]:get()`.
- Data tables: `for _, t in ipairs(FindAllOf("DataTable")) do if t:GetFullName():match("[^.]+$") == "DT_Items" then t:ForEachRow(function(rowName, row) ... end) end end`. Rows are live: writing `row.field = v` changes game data until restart. Tables seen: buildingStats (FStat), DT_Items (FItem), DT_UnitTemplates, DT_Units, DT_Quirks, DT_PolicyTypes, DT_RegionDevelopmentTech, techList, DT_Upgrades, DT_MercenaryCompanies, DT_Translation_*.
- Hook a blueprint function: `RegisterHook("/Game/UI/Army/retinueEditor.retinueEditor_C:updateExpertise", function(self) local w = self:get() end)`. The class must be loaded.
- UE4SS functions CANNOT be called inside a Lua coroutine. For long work use `Bridge.startTask(name, stepFn)` (stepFn runs every 100 ms on the game thread; return true when finished).
- Out-parameters are passed as empty tables: `local hit = {}; KSL:LineTraceSingle(..., hit, ...)`.
- Retainers: do NOT identify by unit template or role. Use the retinue squad: for each `BP_Region_C` r with `r.retinueSquadID.Value > 0`: `FindFirstOf("SquadComponent"):GetSquad({ Value = id }).unitArr[i]:get()`.
- Unit actors are `VAMP_DefaultUnit_C` (class ASMUnit). Buildings: `SMBuildingMaster` (the building) and `SMBuilding` (parts). Regions: `BP_Region_C` (ARegion). The game "engine" object: `MyRTSMultiEngineCPP_BP_C` (ARTSMultiEngineCPP).
- Nothing we set at runtime is saved by the game. Anything that must survive a load has to be recorded by the mod in a file under `Bridge.data` and re-applied (see the retinue ledger in commands.lua for the pattern: record, restore after a reset, never stack a bonus twice).

## How features are packaged

**Since 2026-12-01 (`docs\PLATFORM.md` phase 5) every feature is a built-in plugin:** `<repo>\game\DomesdayBridge\plugins\<name>\plugin.lua`, listed in `Scripts\plugins_builtin.txt` (load order). Each file is the old module's text, unchanged, with a short plugin part at the end that runs the module's tick from the plugin's timer and keeps `Bridge.mods.<name>` (records, settings, the game-update check) under the feature's name. A new feature is best written as a plugin from the start (game\PLUGINS.md). `Sync-Bridge` copies the plugins folder too; a changed plugin.lua reloads by itself. `Scripts\modules.txt` is empty but still read, so the module way below still works:

Each feature is one file `<repo>\game\DomesdayBridge\Scripts\mod_<name>.lua` plus its name on a line in `Scripts\modules.txt`.
A module sets `Bridge.mods["<name>"] = { tick = function() ... end }` (tick runs every 3 seconds on the game thread, wrapped in pcall) and may define `Bridge.commands.<name>_status = function() return {...} end` for inspection.
Modules are re-read automatically when the file changes: edit the file in the Domesday folder, run `Sync-Bridge`, wait about 4 seconds. Errors go to `<game Mods>\DomesdayBridge\io\mod_errors.txt`.
A module must be idempotent (it is re-run on every reload), cheap per tick (well under 5 ms; cache object lookups, do not call FindAllOf on large classes every tick unless needed), and must keep its own data in its own file `Bridge.data .. "<name>.lua"` written with `Bridge.atomicWrite` and read with `Bridge.readFile` + `load`.

## Rules

- The player is in a live game. Do not kill, restart or pause the game, do not load or write saves, do not move the camera or change game speed.
- Investigation must be read-only unless a small, reversible experiment is the only way to learn something; then change ONE object, record the old value, and put it back in the same call or the next one.
- Only edit your own module file (and add your line to modules.txt). Never edit main.lua, commands.lua, another module, anything under `<repo>\editor\src` or `editor\web`, or any file in the game's install except through Sync-Bridge.
- Do not download anything. Do not touch the pak files or try to obtain their key.
- Say plainly what you verified by running it and what is only inferred from names.

## Shared helpers in commands.lua

- `Bridge.retinueUnits()` returns the player's retainers (rallied or stood down). Use it; do not write your own finder.
- `Bridge.setStatMod(unit, "<module>", { att = 0.05, def = -0.03 })` registers percentage changes to att, def, block, charge, rangedAtt, armorPierce for a retainer; one shared applier adds all sources without stacking. NEVER write those stats on a retainer directly. `Bridge.setStatMod(unit, "<module>", nil)` removes your source.
- `Bridge.commands.retinue()` lists retainers with experience and current bonus; the experience ledger is `Bridge.G.ledger` (name -> list of values). Experience itself belongs to the core code: read `u.combatExperience`, do not write it (a value written onto a soldier is taken for experience earned in battle and recorded as such; the gain scale, 1.0 as shipped, would cut it if lowered). To give experience, use `Bridge.retinueGrant`.
- `Bridge.XP = { base = 5, full = <setting FULL_XP> }`: the starting experience and the experience at which the bonus is full. Read it when you need it (the core file is re-run when the retinue settings change); the retinue screen does.
- `Bridge.retinueGrant(amount)` gives every living retainer that much experience in full at the core's next look (used by village events); it returns how many men get it.
- `Bridge.playerPawn()` is the player's own pawn, the owner of regions and buildings. Use it; do NOT use `PlayerController.Pawn`, which is a villager while the player walks about in visit mode (four modules lost the settlement that way). `Bridge.playerPawn(true)`: only the pawn in the map (`MyPawnCPP_BP3_C` in `PersistentLevel`), never the controller's pawn; nil in the main menu. The other lords are `PawnCPP_AI`, a different class.
- `Bridge.valid(o)`: true only for a game object that is still there (nil, an empty object and a destroyed one are all false). A module keeps one line, `local valid = Bridge.valid or function(o) ... end`, so it still works if it is loaded before the core.
- `Bridge.ser(v, numFmt)`: a value (text, numbers, true/false, tables of those) as one line of Lua source: a table's list part, then its text keys in order; fractions as `numFmt` (default `"%.14g"`). The record files of diplomacy, events, companies, weather and the core's `data\saves\` files are written with it. Look it up when you write (`local function ser(v) return Bridge.ser(v) end`), not when the file loads. The modules with indented record files (animal handling, farm fields, service record, stewardship, villager, workshop expertise) keep their own writer: each rounds numbers its own way, which is part of what reads back.
- `Bridge.json(value)` encodes a Lua value as JSON; `Bridge.levelName()` gives the map name.
- `data\retinue_xp.lua` is the editor's handoff of experience values (`{ slot, save, byName }`). The core takes it only once the save named in `slot` is the loaded one, then moves it to `retinue_xp.applied.lua`.

## Developer commands

These commands are developer tools: no button on the Mod page calls them, and `overview` does not collect them (it takes only `*_status`, `retinue` and `settings_list`). Run them with `Invoke-Game 'return Bridge.json(Bridge.commands.<name>({ ... }))'`.

- **Dry runs and self-tests (touch nothing in the game; run them after changing a module's rules):**
  `diplomacy_dry` (answering rules with stand-in lords), `events_dry` (the deck for a town of a given size, and a trial run of some years), `weather_dry` (some years of weather at a level), `companies_dry` (every message for each band; it reads prices from the item table), `service_record_selftest` (the service-record rules on stand-ins; uses the player's own settings, so a changed setting can fail a check), `animal_handling_selftest` (balk pace on a stand-in unit and the ledger on a scratch file).
- **Rehearsals, measurements and read-only reports:** `service_record_rehearsal`, `workshop_tick_cost` (where the workshop module's tick time goes), `workshop_own_strokes` (does the game read the raised Labor Speed figure), `villager_card` and `villager_journal` (one villager's card text and journal).
- **Forcing and nudging (they change the game or the mod's records: only with the player's OK):** `events_soon` (bring the next event forward), `weather_soon`, `weather_calm`, `weather_step`, `companies_step`, `villager_step`, `farm_fields_set`, `retinue_skills_choose`, `retinue_ui_refresh`, `service_record_revert` (put a retainer's quirk back and lock it; no player-facing button), `editor_start`, `editor_countdown_reset`.
- **Game-update checks:** `compat_resume { module = "..." }`, `compat_recheck`.
- **Records:** the `Bridge.sb` handles (see "Records follow the save" below).


## Crash safety (the game crashed once from Lua touching a dead object)

- Never keep a game object (unit, building, widget) in a Lua variable between ticks or calls: look it up again each time, and check `obj:IsValid()` before every use.
- **Check the class before reading fields of an object the game hands you** (a task's target building, `pawn.hoverUnit`, `pawn.following`, a family's home or workplace, a hook argument). `IsValid` is not enough, and `pcall` does not catch a crash in native memory: reading a building's fields from an object that is not a building crashes the game. This happened on 2026-12-01 (a click on a villager pulling a cart). Use `obj:IsA(StaticFindObject("/Script/ManorLords.SMBuildingMaster"))` / `.../SMUnit` first (see `isBuilding` and `isUnit` in mod_villager.lua).
- A key or click listener (`RegisterKeyBind`, `RegisterHook`) cannot be taken back during a game run. Its callback must return before reading anything when its feature is switched off.
- Do not start your own `LoopAsync` or timers; use the module tick or `Bridge.startTask`.
- Wrap hook bodies in pcall and do as little as possible inside them.
- Keys for remembered state are strings (names, `GetFullName()`), never objects.


## Lessons added later (read these too)

- Three game crashes so far, all from live probing: a query that called `GetClass()`/`GetOuter()` on an empty object, and a `Bridge.startTask` loop that scanned every building's `unitCache_craftingTasks` ten times a second for minutes. Keep probes single-shot, keep regular work on the 3-second module tick, and never scan large object sets faster than that.
- **Crash on 2026-12-12 19:32 (a probe of a widget CLASS).** One call did two things never done before: `prop:GetPropertyClass()` on a function's parameters (then `GetFullName()` on what came back), and a walk of the design-time `WidgetTree.RootWidget` of a widget class reached from a function's return type, reading `.Visibility`, `.Text`, `.ToolTipText`. Access violation inside UE4SS. Both are banned. For a class's members, buttons and functions read the header dump on disk instead (`ue4ss\CXXHeaderDump\<Widget>.hpp`, `ManorLords.hpp`, `ManorLords_enums.hpp`): it needs no contact with the game, and a button with no `BndEvt__...` function there has no click handler. Also: `FindAllOf("WidgetBlueprintGeneratedClass")` returns nil.
- NEVER call anything on the cheat manager (`MLCheatManager`, e.g. `AddExpertiseToSelection`): one test with it permanently spoiled a building's value in the player's save.
- Movement: writing `unit.Speed` holds and changes how fast a unit walks (verified: x1.5 moved a worker 195 -> 293 units/s; `speedFactor` does nothing). The game resets `Speed` now and then, so a module that changes it must remember the game's own value per unit (by a string key), re-apply on its tick, never multiply a value it wrote itself, and put the game's value back when the reason ends.
- A unit's current work is `unit.Tasks` (array; `tasks[1].Type` is an ETaskType number, 25 = crafting, `tasks[1].resourceType` the item); `unit.repetitions` / `unit.targetRepetitions` count work strokes. `unit.workerFamilyID` is the family; the save also keeps `DaysTotalWhenBorn` and `CustomName` per unit, which together with the family id identify a person across a save and load. `unit.UniqueID` only lasts for the session.
- Buildings: `SMBuildingMaster`; `b.Data.bType` is the building type, `b.numActiveWorkerFamilies`, `b.unitCache_craftingTasks`; rows of the `buildingStats` data table describe each type (`isWork`, `job`, names).
- Hooks: `RegisterHook(path, fn)` on a blueprint function runs after it; on a `/Script/` native function `RegisterHook(path, preFn, postFn)` and the post callback's return value overrides the result. Register once per game run (guard with a flag in `Bridge.G`, because the module file is re-run on every reload) and dispatch through `Bridge.mods.<name>` so reloaded code is used. Wrap hook bodies in pcall.
- The calendar: `FindFirstOf("TemporalComponent")` has `day`, `daysTotal`, `month`, `Year`, `Season`.
- The player wants SLOW progression: skills should take game years to master, with fractional gains stored in full and shown as whole numbers.
- Goods: the game's item table is `DT_Items` (row name = the item number as text; `storageType` 0 = storehouse, 2 = granary; `tradeable`, `Value`), and names are in `DT_Translation_Items` under `ItemId_<n>`. Check a number there before handing an item out: 147 "meat" and 8 are leftovers the game no longer uses (meat is now 330 Small Game, 332 Mutton, 334 Pork, 335 Beef). A building has `Region` and `Data.constructed`.

- **Struct field names are spelled as the game's name table has them.** `FInputAxisKeyMapping`'s field is `scale`, not `Scale`. Reading `m.Scale` works either way, but a Lua table passed as a struct is matched by exact spelling, so `{ Scale = 1.0 }` arrives as 0. List a struct's fields with `StaticFindObject("/Script/Engine.<Struct>"):ForEachProperty` before passing a table, or give both spellings.
- **Key bindings are live objects.** `/Script/Engine.Default__InputSettings` holds the game's action and axis mappings and can add or remove one (`AddActionMapping`, `AddAxisMapping`, then `ForceRebuildKeymaps`, then the game's own `InputMappingManager:InitializePlayerInputOverridesStatic(pc)` so the player's rebinds survive). `mod_keys.lua` uses this to give ALT a second key.
- **Testing a key without the player.** `PostMessage(hwnd, WM_KEYDOWN / WM_KEYUP, vk, lparam)` to the game's window from PowerShell reaches the game even when it is not in front; read `pc:IsInputKeyDown({ KeyName = FName("B") })` and the pawn's state while it is held, and always send the key-up in a `finally`. Do not press keys the game binds to actions (a test press of R opened the road tool).

## Records follow the save (core, commands.lua, "records that follow the save")

The mod's record files under `data\` used to be the same whichever save was loaded. Now the core stores a copy of all of them each time the game writes a save, and puts the matching copy back when a save is loaded.

- **How it knows.** A save: hook on `/Script/ManorLords.PawnCPP:requestSaveFile(SlotName, saveName)` (every save goes through it, the 10-minute autosave included). A load: the player's pawn (`FindFirstOf("MyPawnCPP_BP3_C")`) is a new object; the slot is `GameInstance.savefileToLoad`.
- **Where.** `data\saves\<slot>.lua` (one file per save: a stamp plus the text of every record file), `parked_1..6.lua` (what was in use before a load replaced it), `legacy.lua` (everything as it was on the day this began, used for the saves that already existed then, recognised by slot name and file size), `live.lua` (stamp of the records in use), `index.lua`, `log.txt` (one line per save and load: read this first when records look wrong).
- **The stamp.** Map, `TemporalComponent.daysTotal`, and the town's people as `workerFamilyID|DisplayName` (the unit's `UniqueID` is not kept by the game across a load). A copy is used for its slot when the map is the same, the day is within 1, and at least 40% of the smaller town's people are in both. Otherwise: the nearest copy of the same town, else the legacy copy, else no records at all (a new town).
- **Rules added by the polish pass.** (1) A new game (no save name, day 0 or 1) starts with no records, and on a game's first day only the save's own copy counts: every new game on a map begins with the same settlers, so an older town's copy would pass for it. (2) "Nearest" also needs 30 people in common, or a copy from within 30 days of the loaded day. (3) A save written while a loaded game is still being matched is not recorded (`lastSave.ok = false` with the reason). (4) A world with no people or no calendar is given up on after five minutes: the records in use stay, and `loadProblem` says so.
- **A module that keeps records must declare them**, or they are neither stored nor restored:

  ```lua
  Bridge.mods.<name> = { tick = tick,
      records = {
          files = { "<name>.lua" },      -- inside Bridge.data; not backups, not settings
          flush = function() ... end,    -- write what is only in memory, now; plain Lua, never throws, no game calls (runs inside the save hook)
          reload = function() ... end,   -- the files were just replaced or deleted: forget what was read from them and every baseline derived from them; never write the old state back; keep hook and key-bind flags
      } }
  ```
- **No module ticks between a load and the restore** (`sbTick` returns false until the loaded game's people have arrived and the records are in place). Hooks can still fire in that window and must cope with empty caches.
- **Testing without a real load:** `Bridge.sbOnSave("domesday_test", "x")` stores a copy; `Bridge.sb.apply(Bridge.sb.load(Bridge.sb.dir .. "domesday_test.lua"), true)` puts it back and reloads every module. Remove the test copy afterwards. `records_status` reports the last save and load.

## Game updates: contracts (Scripts/compat.lua)

Each feature has a contract in `compat.lua`: the classes, fields, functions (with parameter names where order matters), data tables and rows (with list lengths), and enum numbers it relies on. `need` items switch the feature off when gone; `nice` items are only warnings. The core checks each contract once per game run (reads only: StaticFindObject, ForEachProperty, FindRow, enum names, the asset registry), and again after a load for parts that were not loaded yet. A screen (`/Game/..._C`) or table the game has not loaded yet is "pending", never "missing", unless its package is gone from disk.

- **A switched-off feature is not ticked.** Its records still follow the save. The reason is shown by `compat_status`, on the Mod page ("Game updates"), and in `io/compat_log.txt`. The player can force it on with the setting `compat.FORCE_ON_<feature>`, and `compat.CHECKS_ON = false` turns the checks off.
- **A feature whose tick throws 5 times in a row is paused.** It resumes when its file changes, when another game is loaded, or on `compat_resume { module = "..." }`. `compat_recheck` checks again at the next pass.
- **Hooks keep firing after a switch-off.** In a hook body, start with `if not Bridge.featureOn("<name>") then return end`.
- **When you add a dependency, add it to your contract.** Use exact spelling, and put the numbers your code assumes under `enums` (for example `ETaskType 25 = Crafting`); that is how a renumbered enum gets caught. Test a contract read-only: `local C = loadfile(".../compat.lua")(); return C.check(C.contracts.<name>)`. Every contract must pass on the current game.
- **The game version** (project version, Steam build id, program size) is kept in `data/game_version.lua`. A change is logged.

## Since 2026-12-01 evening: all the mod's Lua runs on the game thread (main.lua version 2)

A fifth crash (14:06, during ordinary play) followed UE4SS logging `[Lua::Registry::get_function_ref] Ref was not
function`: a hooked Lua function's reference had turned into something else. That is Lua's own bookkeeping
corrupted, the mark of one Lua state used by two threads at once. The mod did exactly that: UE4SS timers
(`LoopAsync` in main.lua every 250 ms, the task loop every 100 ms, `ExecuteWithDelay`) and key binds ran Lua on
their own threads (reading files, building closures for `ExecuteInGameThread`) while hooks ran Lua on the game
thread every frame. The more game-thread Lua (per-frame hooks), the more collisions.

How it works now:
- **The driver.** main.lua hooks the camera pawn's `ReceiveTick` (every frame, game thread) and from it runs the
  loop body every 0.25 s (inbox, jobs, `Bridge.periodic`, heartbeat), `Bridge.runTasks()` every 0.1 s, and the
  platform core's frame service every frame. The `LoopAsync` timer is a fallback for the main menu only; while the
  frame drives, it reads one number and returns.
- **No timer-thread Lua in features.** `Bridge.startTask` tasks run from the driver; `Bridge.after(ms, fn)` replaces
  `ExecuteWithDelay` (a game-thread queue); key binds only count presses (`inp.clicks = inp.clicks + 1`), picked up on
  the game thread within a frame.
- **Rules:** never call `LoopAsync`, `ExecuteWithDelay` or build closures in a key-bind callback; per-frame work goes
  through `Domesday.onFrame`; delayed work through `Bridge.after`.

## The platform core (Scripts/domesday_core.lua, docs/PLATFORM.md)

A feature talks to others only through the core (global `Domesday`, also `Bridge.Domesday`):
- **Something happened** → `Domesday.emit("weather.calamity", info)`; listeners `Domesday.on(event, owner, fn)`.
- **A question for another feature** → `Domesday.ask("expertise.personRank", unit, trade)`; the answering feature
  `Domesday.provide(name, owner, fn, legacyBridgeName)` at the end of its file. Old `Bridge.xxx` names are routed.
- **Every frame** → `Domesday.onFrame(owner, fn(dt))` (return at once when idle); **every N s** →
  `Domesday.every(owner, name, seconds, fn)`; **game days** → `day.begin`, `month.begin`, `season.begin`, `day.jump`.
- **A world click** → `Domesday.onWorldClick(owner, fn, priority)`; return true to take it.
- **Hover** → `Domesday.onHover(owner, fn, priority, lost)`; return true while the mouse rests on yours; `lost` hides it.
- **Settings' meaning** → the comment beside each key in your CONFIG table is what the editor shows; write it for
  the player. `Domesday.settings(owner, schema)` overrides it with your own words.
- **Status:** `platform_status` lists all of it with calls, time and failures.

## Four crashes on 2026-12-01 and the task loop (the suspect)

11:20, 12:00, 12:09 and 12:29: each an `EXCEPTION_ACCESS_VIOLATION` inside UE4SS (the 11:20 and 12:29 stacks match
frame for frame: `+c81b.., +c82537, +c72889, +2db0f4 ...`, ending in a read through a null or freed pointer). The one
thing all four had in common: the mod's task loop (`Bridge.startTask`, `taskLoopV2` in commands.lua) busy many
times a second, with tasks started and stopped again and again: the hail's pour and fast snow, the baking, and at
12:29 nothing but the new weather smoothing. That loop is a UE4SS `LoopAsync` timer: its callback runs Lua on a
timer thread beside the game thread's Lua, reads `Bridge.tasks` and `Bridge.G` there, and hands the work over with
`ExecuteInGameThread`. Two threads in one Lua state is the suspected cause (memory corruption shows up as garbage
reads, such as an object where a number should be, and crashes inside UE4SS).

Rules until it is proven otherwise:
- **No high-rate work on the task loop.** Weather smoothing (`SMOOTH_TASK`) and the hailstones (`HAILSTONES`) are
  off by default; the weather's own 3-second tick takes small, capped steps instead.
- **Work every frame belongs on the game thread**, for example a hook on a blueprint's `ReceiveTick` (the sun's
  `DirectionalLightActor_C:ReceiveTick` ticks every frame), early-returning when the feature is off. Untested:
  first on a throwaway save.
- The old, light uses of the task loop (a single long job now and then) ran for days without trouble.

## Features that silently stop ticking (2026-12-01 12:04) and the watchdog

After a game restart, weather and six other features (villager, workshop_expertise, buildings_wip, retinue_skills,
animal_handling, retinue_ui) never ticked: their compatibility check waited for "a pass with time left", and the
check budget (10 ms) was counted from the start of the pass, so the ticks of the features earlier in the list
(~22 ms) used it up every time. Fixed in `commands.lua`: the budget counts only checking time; a feature that has
waited 20 s (`STARVE_S`) is checked out of turn; and **the watchdog** names any feature that should tick and has not
for 30 s (`STALL_S`) once in the compat log (`WATCHDOG: ...`) and in `compat_status().stalled`, with the reason.

## Crash on 2026-12-01 12:00: a returned struct kept and passed on

The game crashed (`EXCEPTION_ACCESS_VIOLATION reading 0xffffffffffffffff` inside UE4SS) about 40% into a hailstorm of
`weather_hail.lua`. A moment before, a plain status read returned a UObject where a float should have been: memory
was already corrupt. New in that version: each settled stone's `K2_GetComponentToWorld()` result (an FTransform) was
kept as returned and passed to `InstancedStaticMeshComponent:AddInstance` afterwards, by the thousand.

Rule from it (suspected cause, not proven):
- **Copy a struct a function returns into a plain Lua table at once** (numbers only), and pass the copy on. Never
  keep or forward the returned struct itself: it may be a view into a call buffer the engine reuses.

**Again at 12:09:21** with that fix in: the next storm crashed the game right after making its first bucket of the
lying layer (log: `AddComponentByClass(InstancedStaticMeshComponent)` for both meshes, `SetMobility`, `SetStaticMesh`,
`SetCollisionEnabled(0)`, `SetCastShadow(false)`, `SetMaterial`; nothing after). Each of these calls had passed its
own test step minutes earlier, run from a command; in the storm they ran from the task loop, alongside the pour, the
fast snow emitter, the darkness and the gusts. The instanced-mesh path is now the prime suspect; it is switched off
(not in `Hail.BASE`).
- **A call that passed its test alone is not proven inside a heavy run.** Prove a new feature in a real run on a
  throwaway save before it is on by default.

## Crash on 2026-12-01 11:20: copies of a particle emitter

The game crashed about 25 seconds into the hailstones' "more" step (`weather_hail.lua`): `EXCEPTION_ACCESS_VIOLATION`,
with the whole call stack inside UE4SS while Lua ran. The crash report is in
`%LOCALAPPDATA%\ManorLords\Saved\Crashes\UECC-Windows-BC1BE21F...`. The step had made three copies of the game's snow
emitter with `GameplayStatics:SpawnEmitterAttached(..., bAutoDestroy = true, ...)` and kept them by path string,
while 300 physics stones a second poured. The same pour without the copies had run 75 seconds cleanly minutes
before.

Rules from it:
- **A component spawned with bAutoDestroy can vanish at any moment.** Never keep it by path and read it later;
  spawn without auto-destroy and remove it yourself.
- **A heavy test plus a new kind of call in the same run hides the cause.** Test a new call alone, with nothing
  else running.

## Crash on 2026-12-01 09:47: reading the player's log

A probe that was meant to be read-only crashed the player's game: heap corruption in ntdll (0xc0000374,
Windows Application log event 1000), with no Lua error first. The probe read `pawn.log`, the player's log:
- each entry's FName `Tag`;
- each entry's FString fields `LogText` and `fullDescr`;
- a few number fields, and `Bridge.valid(e.Actor)`;
- `#pawn.dismissedEntries`.

A minute earlier, a probe of `engine.SessionAchievementData` and the last entries of `engine.tradeLog` had returned
normally; heap damage can show up late, so that probe is not fully cleared. About five minutes of play were lost,
back to the autosave.

Rules from it:
- **Never read an FString field of a struct inside a list (TArray of structs) in the live game.** The likely
  cause is UE4SS freeing a string copied out of such an entry. Reading the list's length is fine; reading an
  entry's numbers has not been cleared either.
- **Treat the player's log (`pawn.log`, `getLog()`, `dismissedEntries`) as unsafe to read.** The weather's LOG
  step no longer reads the newest entry back; the player checks the line on screen. Writing with `addLog` is
  proven and stays.
- **Anything the save also holds is taken from the save, outside the game, never live.** The editor parses every
  save without risk, and the save hook already notices each one. This covers stock and production history,
  trade sales, birth days, squads' death lists, approval and tax. See `research\warehouse_sources.md`.
- "Read-only" does not mean safe. A read of a kind never done before is a never-run step: ask first, right after
  a save.

## Crash on 2026-11-30: writing lists on a data-table row

A probe crashed the player's game (access violation at 0x70 inside UE4SS, no Lua error first). It did several untested writes in one request on a row made with `AddRow`: assigning a Lua table to a list field (`row.addTagsWhenSent = { FName("x") }`, `row.requiredTags = { "acquainted" }`, `row.paraRequirements = { 3 }`), writing one past the end of an empty list (`row.prevLetterMustContain[1] = ...`), and `row.descr = FText(...)`. Which one faulted is not known, because the answer file is only written when a request returns.

Rules from it:
- **Never assign a Lua table to a list (TArray) field, and never write past the end of a list.** To give a new row a list, copy a template row whose list already has the right number of entries and change the entries in place with `list:ForEach(function(i, e) e:set(FName("x")) end)`.
- **One untested kind of write per request**, so a crash names its cause. Print before the risky line with `Bridge.log(...)` (it goes to UE4SS.log at once), not only with `P(...)`.
- **A write that has never been done before is a crash risk for the player's session.** Do it right after a save, say so first, and prefer a save the player does not mind losing.
- What is known safe on a `DT_Para` row: `AddRow(name, FindRow(other))`, `RemoveRow`, setting Name, Str, Int and Bool fields, reading list lengths and entries.

## Data-table rows: what is proven safe (tested one step at a time, 2026-11-30)

On `/Game/NotStronghold/Data/DT_Para.DT_Para`, each of these ran alone in the live game without a fault:
- `dt:AddRow(name, dt:FindRow(template))` makes an independent copy (changing the copy leaves the template as it was), `dt:RemoveRow(name)`.
- Setting Name, Str, Int, Bool fields, and an enum field with a number (`row.paraPick = 0`).
- Changing a list entry that already exists: `row.someList:ForEach(function(i, e) if i == 1 then e:set(FName("x")) end end)`.
- Game calls: `pawn:changeSilver(n)`, `me:changeRelations(lord, 1.0)`, `me:changeRelationTags(lord, { FName }, { FName })` (Lua tables are fine as list ARGUMENTS of a function), `lord:sendLetter(other, { FName("row") })`.
Still never do: assign a Lua table to a list field, write past the end of a list, set an FText field.

`mod_diplomacy.lua` builds all its rows this way from four template rows; see its header. New rows exist only in memory: the module adds them again at every start and for every newly loaded game, as soon as the table exists. Its command `diplomacy_dry` runs the answering rules with stand-in lords and touches nothing in the game: use it to test rule changes.
