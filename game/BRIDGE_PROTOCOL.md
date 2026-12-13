# The bridge's contract: what the save editor and the mod say to each other

Written 2026-12-13 from the code on both sides (step 1 of `game\research\editor_mod_separation_plan_2026-12-13.md`).

There are two programs:

- **the mod** (Masterwork: the Domesday framework and its parts), Lua text that UE4SS runs inside Manor Lords. Its
  folder in the game is `DomesdayBridge`.
- **the save editor** (the Windows program `Domesday.exe` and the pages it serves in the browser).

Neither needs the other. The mod plays the same with no editor on the PC. The editor opens, edits and writes
saves with no mod in the game. Where both are there, they talk through **files in the mod's folder** and nothing
else: the mod opens no socket and calls no program of the editor's except the two start-up scripts of section 8.

This page lists every file, name and number the two share. **If a thing is on this page, changing it on one side
means changing the other side too. If it is not on this page, either side may change it freely.** Whoever adds a
shared thing adds it here in the same change.

Words used below: "the mod's folder" is `<game>\ManorLords\Binaries\Win64\ue4ss\Mods\DomesdayBridge\`. "The
editor's folder" is the folder that holds `Domesday.exe`, `web\` and the editor's own `data\`. Both sides have a
folder called `data\`; they are different folders and this page always says whose.

## 1. Everything at a glance

| What | Where | Written by | Read by | When the other side is absent |
|---|---|---|---|---|
| The mod's folder, by name | `...\ue4ss\Mods\DomesdayBridge\` | the mod's installer | the editor (finds it by this fixed name) | No folder: the editor says "Mod not installed" and edits saves as before |
| Heartbeat | `io\heartbeat.txt` | the mod, every 2 seconds | the editor; `game\tools\game.ps1` | No fresh heartbeat: the editor says "Game not running" and sends nothing. No editor: the file is written all the same |
| Request | `io\inbox.lua` (through `io\inbox_<id>.tmp`) | the editor; `game.ps1` | the mod, four times a second; it deletes the file as it takes it | No mod running: the editor refuses before writing. No editor: no file, nothing to do |
| Answer | `io\out_<id>.txt` | the mod | whoever sent request `<id>`; that side deletes it | An answer nobody collects is deleted after 10 minutes by the next sender |
| The inbox's lock | Windows mutex `DomesdayBridgeInbox` | held by the sender while its request is out | every sender | The mod never touches it |
| Progress of a long job | `io\job_<name>.txt` | the mod | the editor | No file: the editor reports "none" |
| Map survey and photographs | mod's `data\survey\<map>\` | the mod (command `survey`) | the editor copies them into its own `data\maps\<map>\` | No survey: the editor draws the map without roads, rivers and imagery |
| The warehouse | mod's `data\warehouse\index.json`, `days_<T>.ndjson`, `events_<T>.ndjson` | the mod | the editor (Annals page, `/api/v1/warehouse/*`); read only | No files: "No records yet". No editor: the files are written and nobody reads them |
| Records that follow a save | mod's `data\saves\<slot>.lua` | the mod, each time the game saves | the editor (People page); read only | No file: the page shows the save's people without the mod's journal |
| Retinue experience set by hand | mod's `data\retinue_xp.lua` | the editor | the mod; it renames the file once used | No mod folder: the editor keeps the values in its own `data\retinue\<slot>.json` only. No editor: no file |
| Where the editor is | `editor_location.txt` in the mod's folder | the editor (switch "Start with the game"). The mod's installer no longer writes it (only its temporary switch `-WithEditor` does) | the mod's part "Editor at start-up" | No file: the part does nothing and looks again every 60 seconds |
| The start-up watcher's state | `io\editor_watch.txt` | the editor's two start-up scripts | the mod's part "Editor at start-up" | No file: the part takes it that no watcher runs |
| The editor's address | `http://localhost:8765/` | the editor listens | the start-up scripts; the mod only shows the address | Nothing answers: the scripts start the editor, or say it is missing |
| The mod's settings | mod's `data\settings.bankA.lua`, `settings.bankB.lua` | the mod only | the mod only | The editor never opens these files; it changes settings by sending `settings_set` (section 11) |

Everything else in the mod's folder (`Scripts\`, `plugins\`, `mods.txt` beside it, every other file in `io\` and
`data\`) belongs to the mod alone. **The editor does not install, update, switch on or repair the mod.** Since
2026-12-13 it has no install button: the mod is installed by its own `Install.cmd`.

What the editor writes into the mod's folder, in full: `io\inbox.lua` and its `.tmp`; it deletes its own
`io\out_d*.txt`; `data\retinue_xp.lua` (through `retinue_xp.lua.new`); `editor_location.txt`. It creates `io\` or
`data\` there if the mod's folder exists and they are missing. Its start-up scripts write `io\editor_watch.txt`.

## 2. How each side finds the other

**The editor finds the game** (`GameLink.GameDir`), trying in this order and taking the first folder that holds
`ManorLords\Binaries\Win64`:

1. `"gameDir"` in the editor's own `data\settings.json`;
2. `C:\Program Files (x86)\Steam\steamapps\common\Manor Lords`;
3. `steamapps\common\Manor Lords` in every Steam library it can find.

The answer is remembered for 20 seconds. The mod's installer looks harder (a running game, Steam, Epic, GOG); a
player whose game the editor does not find sets `gameDir`.

**The editor's three tests**, shown on its Game link panel:

- UE4SS is there: `ue4ss\UE4SS.dll` exists, or the folder `ue4ss\Mods` exists.
- The mod is installed: `ue4ss\Mods\DomesdayBridge\Scripts\main.lua` exists.
- The game is running with the mod: the heartbeat is less than 10 seconds old (section 3).

**The mod finds its own folder** from the path of `Scripts\main.lua` as UE4SS loaded it; if that fails it falls
back to the usual Steam path. It knows nothing about where the editor is, except through section 8.

## 3. The heartbeat

`io\heartbeat.txt`, written by the mod (`main.lua`, `heartbeat`) every 2 seconds for as long as the game runs,
in the main menu too. It is written to `heartbeat.txt.tmp`, the old file is removed and the new one renamed into
place, so for a moment there is no file. `game.ps1` tries three times before it says no; the editor tries again
only when the file is locked, not when it is missing (section 15).

```
1797189772
version 1
level World /Game/NotStronghold/Maps/NewMapSets/Foothills.Foothills
jobs survey,other
commands 3
```

| Line | Meaning | Who uses it |
|---|---|---|
| 1 | Unix time in whole seconds (the PC's clock) | The editor: alive when younger than 10 s. `game.ps1`: alive when younger than 15 s (three tries) |
| `version <n>` | `Bridge.version`, 1 since the beginning | Nobody reads it yet (section 14) |
| `level <full name>` | The loaded world's full name; `?` when none | The editor takes what follows the last dot as the map's name (`Foothills`); `?` and an empty name count as no map |
| `jobs a,b` | Names of running jobs started with `Bridge.startJob`, comma separated, may be empty | The editor passes the list to its page; nothing depends on it. Jobs started with `Bridge.startTask` (the survey is one) are not listed here |
| any further lines | Whatever `Bridge.statusExtra()` returns; today `commands 3` | Shown under "Technical details" only |

When the game closes, the file stays with its last time. A stale file means "not running".

## 4. Requests and answers

This is how the editor (and `game.ps1`) runs something in the game. The mod's half is `main.lua` (`step`,
`runRequest`); the editor's half is `GameLink.Run`.

**The rules for a sender**

1. Hold the Windows mutex named `DomesdayBridgeInbox` from before the request is written until the answer is
   read or given up. A mutex found abandoned (its holder ended) is yours. The editor waits for it up to 10 seconds
   (less when the request's own time limit is shorter), then says the link is busy and sends nothing. `game.ps1`
   waits up to two minutes.
2. If `io\inbox.lua` exists, an earlier request has not been taken yet: wait for it to go. The editor waits up to
   4 seconds and then gives up without sending.
3. Pick an id of letters, digits, `_` and `-`. The editor's ids start with `d`, `game.ps1`'s with `r`.
4. Write the request to `io\inbox_<id>.tmp`, then rename it to `io\inbox.lua`. Never write `inbox.lua` in place:
   the mod may read half of it. The editor's rename does not overwrite; if a file is there after all, the editor
   drops its own request.
5. Wait for `io\out_<id>.txt`, read it, delete it.
6. If no answer comes in time: when `inbox.lua` is still there and its first line names your id, delete it, so
   that it cannot run later at a moment nobody chose. The editor's time limit is 15 seconds unless the caller
   says otherwise, never under half a second and never over 60.
7. Answers older than 10 minutes that nobody collected may be deleted (the editor deletes only `out_d*.txt`).

**The request file** is Lua text, UTF-8 without a mark at the front. Its first line names the request:

```
--id:d8dc1a2b3c4d5e6_7
return Bridge.json(Bridge.commands["settings_set"]({ ["module"] = "weather", ["key"] = "ENABLED", ["value"] = false }))
```

The mod reads the id with the pattern `--id:` followed by letters, digits, `_` or `-`; a request with no such
line is answered in `out_0.txt`. The rest is run as Lua on the game thread. In it, `P(...)` adds a line of output,
`G` is a table that lasts between requests, and everything the mod defines is in reach. The editor only ever
sends the one line shown above: one command, by name, with one table of arguments. A command's name must be
letters, digits and `_`, not starting with a digit; the editor refuses any other before sending.

**How the editor writes the arguments** (JSON from its page, turned into a Lua value): an object becomes
`{ ["key"] = value, ... }`, a list `{ a, b }`, text a quoted string with every byte outside plain ASCII written as
`\ddd`, a whole number as it is, another number in full precision, true and false as they are, null as `nil`. No
arguments at all is sent as `{}`.

**The answer file**, written by the mod to a `.tmp` and renamed:

```
OK
any lines the request printed with P(...)
=> the returned value, as text
```

- Line 1 is `OK`, or `ERR` when the Lua failed or did not parse.
- After `OK`, the last line that starts with `=> ` begins the result. For a command it is the JSON that
  `Bridge.json` made. There is no `=> ` line when the request returned nothing.
- After `ERR`, the first `=> ` begins the error's text, with a traceback under it.

The editor hands its page `{ ok, output, result }`: `result` is the parsed JSON when it parses, the raw text when
it does not, null when there was none.

**How `Bridge.json` writes values**, which every reader has to allow for:

- A Lua table with items 1..n becomes a JSON list, **and so does an empty table**: an object with nothing in it
  arrives as `[]`. A table that has both list items and named keys is written as the list alone.
- A table with only named keys becomes an object. The order of its keys is not fixed.
- Numbers that are not whole are written with 14 significant digits; not-a-number and infinity become `null`.
- Text is written as its bytes (UTF-8), with `"`, `\` and control characters escaped.

**A command the mod does not have** fails with Lua's own words, "attempt to call a nil value". The editor's Mod
page takes exactly those words to mean "the mod that is running is older than this page". Keep that in mind
before changing how a missing command fails.

**The mod takes one request each quarter second** and re-reads `commands.lua` first if the file has changed, so a
request always meets the newest commands.

**Refusals the editor makes without sending**, in its own words: the mod is not installed; the game is not
running with the mod (no heartbeat); the editor is still waiting for an earlier answer; the link is busy with
another program's request; another request is still waiting for the game to take it.

## 5. The commands the editor sends

| Command | Arguments | Answer | Sent from |
|---|---|---|---|
| `overview` | none | One object: `level`, and one entry per command whose name ends in `_status`, plus `retinue` and `settings_list`, each holding that command's own answer; a command that failed is `{ "error": "..." }` | The Mod page's whole refresh: when the page opens, on "Refresh", and every 10 seconds while the page is on screen and its "Refresh every 10 seconds" box is ticked (`editor\web\mod.js`) |
| `settings_list` | none | `{ modules: [ { module, settings: [ { key, kind, default, value, changed, text } ] } ] }`. `kind` is `number`, `boolean` or `string`; `text` (what the setting means) may be missing | Inside `overview`; and `/api/v1/plugins/settings`, which passes on only the modules named `plugin_<name>` |
| `settings_set` | `{ module, key, value }` or `{ module, key, reset: true }` | `{ ok: true, module, key }` or `{ ok: false, error }` | The Mod page; `/api/v1/plugins/setting` (always with module `plugin_<name>`) |
| `settings_reset` | `{ module }` | `{ ok: true, module }` or `{ ok: false, error }` | The Mod page's "Reset" on a feature |
| `survey` | `{ tiles: 4, px: 2048 }` (the mod also takes `half`, `heightN`, `photos`) | `{ started: true, level, job: "survey" }` at once; the work goes on as a job (sections 6 and 7.1) | Game link panel, "Capture this map" (`editor\web\gamelink.js`) |
| `retinue` | none | `{ level, units: [ { name, xp, dead, bonusPct, att, def, attBonus, defBonus, melee, archery } ] }` | Retinue editor, "Read from the game" (`editor\web\realm.js`); also inside `overview` |
| `plugins_status` | none | `{ folder, list, api, levers, plugins: [ { name, state, error, title, version, about, author, builtin, api, loadedAt, listens, calls, ms, failing, commands, services, levers, log, settings, warnings } ] }` | `/api/v1/plugins`; also inside `overview` |
| `<plugin>_<command>` | whatever that plugin's command takes | the command's own | `/api/v1/plugins/run`, and only when `plugins_status` lists that full name under a plugin's `commands` (the editor looks for it in the answer's text: `"commands":[ ... "<plugin>_<command>" ... ]`) |

**The reports the Mod page draws.** Each is the answer of a command whose name ends in `_status` (or `retinue`),
taken from `overview`. The page reads the fields named here; all other fields are shown raw under "Details", and
a report the page has no block for appears whole under "Other reports from the mod". A report whose shape
surprises the page costs that one block, not the page.

| Block on the page | Report | Fields the page reads |
|---|---|---|
| Plugins | `plugins_status` | `plugins` (each: `name`, `title`, `about` and the rest listed above), `folder`, `api` |
| Game updates | `compat_status` | `modules`, `gameVersion`, `previousVersion`, `versionChangedAt`, `checksOn` |
| Retinue | `retinue` | `units` |
| | `quirks_status` | `retainers`, `table`, `enabled` |
| | `training_status` | `retainers`, `caps`, `enabled` |
| | `service_record_status` | `retainers`, `battlesCounted`, `lastBattle`, `rules`, `fallen`, `lastQuirkChange`, `today`, `enabled` |
| | `retinue_skills_status` | `retinues`, `keys`, `scale`, `thresholds`, `enabled` |
| | `retinue_ui_status` | `ranks` |
| Workers | `workshop_expertise_status` | `peopleByBestRank`, `ranksOfWorkplaces`, `scale`, `householdGifts`, `workplaces`, `craftsShortened`, `craftsSeen`, `peopleLiving`, `familiesLiving`, `staffedWorkplaces` |
| Hunting and fishing | `stewardship_status` | `workplaces`, `enabled`, `enforcing`, `rule`, `pausesMade`, `gameLimits` |
| Ox driving | `animal_handling_status` | `drivers`, `levels`, `totals`, `teamsNow`, `farmhouses`, `events` |
| Farmhouse fields | `farm_fields_status` | `farmhouses`, `fields`, `enabled`, `pickByPlacing`, `placementsTaken`, `circlesWritten`, `safetyValveTrips` |
| Unfinished parts of the game | `buildings_wip_status` | `buildings` |
| | `frontier_status` | `retinue`, `skills`, `note` |
| Diplomacy | `diplomacy_status` | `lords`, `lately`, `lordsAnswer`, `paragraphsAdded`, `enabled`, `courierDays`, `lordsWriteFirst`, `yourGoodName` |
| Village events | `events_status` | `lately`, `waitingForYourAnswer`, `nextInDays`, `settlementTooSmall`, `people`, `eventsHappen`, `eventsInTheDeck`, `eventsAdded`, `enabled`, `daysBetween` |
| Royal tax message | `popups_status` | `showAtMostEveryDays`, `lastRoyalTaxDayOnThisMap`, `royalTaxShownWithMessage`, `royalTaxAcceptedForYou`, `popupsSeenThisRun`, `neverShow`, `lastMessage`, `enabled`, `watching` |
| Keyboard | `keys_status` | `standInForAlt`, `seenHeldAndCountedAsAlt`, `seenHeldWithRoadRemovalOn`, `seenHeldButNotCounted`, `altKeysThePlayerHas`, `repairs`, `boundInGame` |
| Records and saves | `records_status` | `savesWithRecords`, `lastLoad`, `lastSave`, `loadedSave`, `recordsCameFrom`, `state`, `watchingSaves` |

Three more habits of the page that a report's author should know:

- Any field of a report (or of its `panel` object) whose name holds "error" or "problem" and whose value is text
  other than `""` and `"none"` is shown as a warning; so is every such entry of an `errors` object.
- `enabled: false` in a report draws a "Switched off" mark.
- The page reads two settings by name to word its help: `retinue_skills.keyToChoose` and
  `retinue_ui.clickToChoose`.

**The settings catalogue** is the one thing kept twice by hand: `editor\web\modcatalog.js` holds the plain name, the
help, the range and the unit of each setting for 19 features, keyed by the mod's module name and setting key.
Values and defaults always come from the game. A module or key the catalogue does not know is still shown, under
its raw name; a catalogue entry the game does not list is not shown. So renaming a module or a key in the mod
loses its plain wording in the editor until `modcatalog.js` follows, and breaks nothing else.

## 6. Long jobs

Work that takes longer than one request runs in the mod as a job, and says how far it is in
`io\job_<name>.txt` (`Bridge.progress`), written to a `.tmp` and renamed:

```
1795974328
DONE Winding_River: 15 roads, 22 border lines, 1 rivers, 16 photographs
```

Line 1 is the Unix time of this note. The rest is the note: `started` first, then free text, and at the end a
text that begins with `DONE` (finished) or `ERR` (failed, with the reason). The file stays after the job; a new
run overwrites it.

The editor reads it through its own `/api/game/job?name=<name>` (name: letters, digits, `_`, `-`) and reports
`state` as `none` (no file), `running`, `done` or `error`, with the text and its age. The page asks once a second,
ignores a note left by an earlier run (older than the run itself by more than 5 seconds), shows the last line as
progress, and gives up after seven minutes.

The only job the editor starts today is `survey`.

## 7. Files of the mod that the editor reads

### 7.1 The map survey: mod's `data\survey\<map>\`

Written by the mod's command `survey`; `<map>` is the last part of the world's name (`Winding_River`). The
editor's `/api/game/import` (`MapData.Import`) copies from here into its own `data\maps\<map>\`. The editor uses
only letters, digits, `_` and `-` of the map's name to form the folder's name.

| File | What is in it | What the editor does with it |
|---|---|---|
| `survey.json` | `level`; `bounds` (four numbers, centimetres); `capturedAt`; `roads`, `built`, `borders`: lists of `{ w, pts }` where `pts` is a list of `[x, y]` and `w` one width; `rivers`: lists of `{ w, pts }` where `w` is a list of widths, one per point; `height`: `{ n, minX, minY, step, z }` with `z` a list of `n*n` heights, row by row. The editor would also read `lakes` (closed outlines), which the mod does not write yet | Copied whole. `roads` and `built` together are its roads; `rivers` and `lakes` its water; `height` is served to the page as numbers; `borders` and `bounds` are drawn by the page |
| `capture.json` | `{ level, px, tiles: [ { file, minX, minY, maxX, maxY } ], gain, flipX, flipY, swapXY }` | Tells it how to join the photographs; `gain` 1.9 when missing |
| `tile_<row>_<col>.png` | The photographs, named in `capture.json` | Cut into its own tile pyramid (`ortho\`, `ortho.json`) |

Either file alone is enough for an import; with neither the editor says the game has not written a survey yet.

### 7.2 The warehouse: mod's `data\warehouse\`

Written by the mod (`domesday_warehouse.lua`) while the game runs; the editor only reads (`Warehouse.cs`), for
its Annals page and the `/api/v1/warehouse/*` addresses.

| File | Format | What the editor relies on |
|---|---|---|
| `index.json` | One JSON object, rewritten at most once a minute and at every save and load. The mod keeps the same as `index.lua` for itself; **`index.json` exists for the editor**, which has no Lua | `current` (a timeline's id); `timelines`: `{ "<id>": { parent, from, created, why, lastSeq, level } }`; `saves`: `{ "<slot>": { timeline, seq, daysTotal, level, at } }`. The whole object is also handed to the page as it is |
| `days_<id>.ndjson` | One JSON object a line, one line a game day, lines end with a line feed only | `seq`, `day`, `year`, `month`, `dayOfYear`, `people`, `silver`, `influence`, `built`, `sites`; `regions`: list of `{ name, people, wealth, families, firewood }`; `buildings`: `{ "<building type number>": count }`; `weather`: `{ rain, snow, cloud, wind, lyingSnow, drought }` |
| `events_<id>.ndjson` | One JSON object a line: `{ seq, t, day, event, data }` | `seq`; the page shows `event` and `data` |

Rules the reader depends on:

- A timeline's id is `t` and a number (`t31`). The editor refuses any other.
- A timeline's history is its parent's lines up to and including the parent's `seq` = this timeline's `from`,
  then its own lines; the editor walks the chain of parents to the root.
- **The editor finds a line's number with the text `"seq":` followed by digits, and takes the first one in the
  line.** So `seq` must be written exactly so, without a space, and no line may carry another `"seq":` before its
  own (section 15).
- Each line must be one whole JSON object ending in `}`: the editor adds `"timeline":"<id>"` before that last
  brace.
- The mod may be adding to a file while the editor reads it; the editor opens the files shared and skips a line
  that does not start with `{`.

### 7.3 Records that follow a save: mod's `data\saves\<slot>.lua`

Written by the mod each time the game saves (`commands.lua`, "records that follow the save"). The editor reads
one file, the one named after the save's slot, for its People page (`SaveHistory.PeopleJson`).

```
return {
 stamp = { ... daysTotal = 412 ... },
 why = "...",
 known = { "retinue_ledger.lua", "villager.lua", ... },
 files = {
  ["villager.lua"] = "return { levels = { ... } }",
  ["workshop_expertise.lua"] = "return { ... }",
 }
}
```

What the editor uses:

- `stamp.daysTotal`: the game day the copy was made on.
- `files["villager.lua"]`: the text of that record file. In it, `levels[<map>].people` (each person's dated
  lines), `levels[<map>].village` and `levels[<map>].began`.
- `files["workshop_expertise.lua"]`: in it, `[<map>].fam` (what each person has learned in each trade).

**The editor does not run Lua.** It reads these texts with a small reader of its own (`LuaLit.cs`) that knows
only: `return`, tables with `{ }`, `[key] = value`, `name = value`, plain items, `,` or `;` between them, quoted
text with backslash escapes (decimal `\ddd` included), numbers (hexadecimal too), `true`, `false`, `nil`, and
`--` comments. A record file that the editor is to read must stay within that: no function calls, no `..`, no
long `[[ ]]` strings. The other files in `data\saves\` (`index.lua`, `live.lua`, `legacy.lua`, `parked_N.lua`,
`log.txt`) are the mod's own.

The mod turns a slot's name into the file's name by replacing every character other than letters, digits, `_`
and `-` with `_`. The editor looks for `<slot>.lua` with the slot's name as it is. Slots the game makes
(`autosave`, `saveGame_8`) are the same either way.

## 8. The location file, and starting the editor with the game

This is the one place where the mod starts something of the editor's. It is the job of one part of the mod,
"Editor at start-up" (`plugins\editor\plugin.lua`), and of two scripts that belong to the editor.

### 8.1 `editor_location.txt`, in the mod's folder

```
# Written by the Domesday editor (Game link, "Start with the game"): where the editor is. When the game starts,
# the mod's part "Editor at start-up" shows a small window and starts the editor in the background.
# To stop that, switch it off in the editor, or delete this file.
exe = C:\Users\me\Documents\Domesday\editor\Domesday.exe
watcher = C:\Users\me\Documents\Domesday\editor\with-game\editor-with-game.ps1
launcher = C:\Users\me\Documents\Domesday\editor\with-game\editor-launcher.ps1
```

- **Format:** UTF-8 without a mark at the front. One `key = value` a line; spaces around the `=` do not matter;
  keys are read without regard to capitals; a line that starts with `#` is a comment; a line with an empty value
  is ignored. Forward slashes in a path are read as backslashes.
- **`exe`** the editor's program file. **`watcher`** the script that runs the editor while the game runs.
  **`launcher`** the script that shows the start-up window; when the line is missing the mod looks for
  `editor-launcher.ps1` beside the watcher.
- **Who writes it:** the editor, when the player turns on "Start with the game" on its Game link panel
  (`GameLink.SetWithGame`). Turning the switch off deletes the file. The editor looks for the two scripts in its
  own `with-game\` folder first (where they are), then in two older places (`tools\` and `game\tools\` beside the
  program, where they were before the editor had a folder of its own), and takes the start-up window's script from
  the same folder as the watcher. It refuses to write the file when it has no `Domesday.exe`, when the watcher
  script is missing, or when a path holds `%` or `"` (the mod cannot pass those through `cmd.exe`).
  Since step 3 of the separation plan (2026-12-13) the mod's installer neither writes nor deletes this file on an
  install or update. Only its temporary switch `-WithEditor` (for the developer's PC) still writes it, with a
  different comment at the top and the same three keys. The mod's uninstaller removes it with the rest of the mod.
- **Who reads it:** the mod's part "Editor at start-up", once as the mod loads, and again every 60 seconds for as
  long as nothing could be started (no file yet, or no program at `exe`). So a file written while the game runs
  is acted on within a minute. Once a start has been tried, it is not tried again in that run of the game.
  The editor reads it back to show the switch: on when the file names an `exe`; it also says when that `exe` is
  another copy of the editor, or is no longer there.
- **Absent:** the part reports "no editor location" and nothing else happens. The mod has one more way to be told,
  its own setting `EDITOR_EXE` (a full path); when that is set it wins over the file's `exe`, and the scripts are
  looked for in `game\tools\` beside that program. Since 2026-12-13 they are not there any more (they are in the
  editor's `with-game\` folder), so `EDITOR_EXE` alone no longer starts anything: the location file is the way.
  The editor's switch does not know about that setting.
- The part must be on in the game (its line on the Mods page, and its setting `ENABLED`) for the file to have any
  effect.

### 8.2 How the mod starts the scripts

Lua can start a program only through `cmd.exe`, so the part runs one of two command lines with `os.execute`
(`start "" /min powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ...`). These
parameter names are part of the contract:

| Started | When | Parameters the mod passes |
|---|---|---|
| the launcher (`editor-launcher.ps1`) | the setting `SHOW_WINDOW` is on and the launcher's file exists | `-Exe <exe>` `-Watcher <watcher>` `-Status <mod's folder>\io\editor_watch.txt` `-Seconds <n>` and, by the mod's settings, `-OpenBrowser`, `-KeepAfterGame` |
| the watcher (`editor-with-game.ps1`), hidden | otherwise | `-Exe <exe>` `-Status <...>\io\editor_watch.txt` and, by the settings, `-OpenBrowser`, `-KeepAfterGame` |

`-Seconds` is the countdown: 15, 12, 10, 8, then 6 for good, counted per start of the game in the mod's own
`data\editor_starts.lua`, or the fixed number of the setting `COUNTDOWN_SEC`.

What the scripts then do is the editor's own business, but four things in it reach across:

- They take the game to be the process named `ManorLords-Win64-Shipping`.
- They start the editor as `Domesday.exe --no-browser` (no `--no-browser` with `-OpenBrowser`). If Windows will
  not run the exe, they run `run.ps1` from the exe's folder instead.
- The launcher reads `whats-in.txt` beside itself for the list it shows ("what the mod adds"). That text describes
  the mod but travels with the editor's scripts.
- One watcher per port: a Windows mutex named `Local\DomesdayEditorWatcher_<port>`.

### 8.3 `io\editor_watch.txt`

Written by the watcher every few seconds (every ten while it waits on unsaved edits), and once by the launcher
when no watcher is running; written to a `.tmp` and moved into place.

```
1797189772
watching
watcherPid: 1234
port: 8765
exe: C:\...\Domesday.exe
game: ManorLords-Win64-Shipping
editorPid: 5678
note: editor running at http://localhost:8765/
```

Line 1 is the Unix time, line 2 is `watching` or `done`, then `key: value` lines. The mod reads the time, the
state and every `key: value` (it shows `note` and `editorPid` in its report `editor_status`). **A watcher counts
as alive when the state is `watching` and the time is under 30 seconds old**; the mod then does not start a second
one.

## 9. The file the editor writes for the mod: `data\retinue_xp.lua`

The game does not save a retainer's combat experience. The editor keeps the values the player sets in its own
`data\retinue\<slot>.json`, and hands them to the mod as a Lua file in the mod's `data\` folder
(`RetinueXp.WriteLua`), written to `retinue_xp.lua.new` and moved into place:

```
return { slot = "saveGame_8", save = "My town", byName = { ["Fritz"] = 12.5, ["Otto"] = 40 } }
```

- `byName`: retainer's name to experience (0 to 1000, three decimals at most). `slot`: the save slot the values
  were set for. `save`: the save's display name; the mod does not use it.
- The mod reads the file on its retinue pass. It applies the values **once**, and only when the loaded game is
  the save named by `slot` (capitals ignored; an empty `slot` means any save) and the mod has finished matching
  its records to that game. It then renames the file to `retinue_xp.applied.lua`, so the same values are not
  handed out again later over what the retinue has earned since. A file with an empty `byName` is ignored.
- The editor writes the file whenever experience is set, and again when a save is written to a slot (the values
  follow the save to its new slot).
- **Absent:** with no mod folder the editor says the values are kept in the editor only. With no editor the file
  never appears and the mod keeps and applies the experience it recorded itself.

## 10. The port, and the editor's answers that others lean on

The editor listens on `http://localhost:8765/` and `http://127.0.0.1:8765/`, on this computer only; `--port <n>`
changes the number. A request that carries an `Origin` other than those two is refused, so no web page from
elsewhere can drive it.

The number 8765 is written down in these places: the editor (`Server.cs`); its start file; the two start-up
scripts (their `-Port` default); the mod's part "Editor at start-up" (only to show the address in its report);
the mod's installer (in the words it prints). **A helper program for the mod must not take 8765.**

**`GET /api/status`** is what the start-up scripts ask, so its fields are part of the contract:

```
{ "app": "Domesday", "saves": "...", "oodle": true, "oodleFrom": "...", "oodleError": null, "open": true,
  "meta": { "dirty": false, "rev": 3, "undo": 3, "redo": 0, "slot": "saveGame_8", "lastUndo": "...", "lastRedo": null } }
```

- `app` equal to `Domesday` is how the scripts tell the editor from some other program on the port. **If the
  editor is renamed, this word stays, or the two scripts change with it.**
- `open` and `meta.dirty` both true means a save is open with unsaved edits: the watcher then does not stop the
  editor when the game closes; `meta.slot` is named in its note.

**`/api/v1/...`** is the editor's door for other programs and for plugin authors (`game\PLUGINS.md`, "The HTTP
API"). `GET /api/v1` lists the addresses. Those that reach into the game do it with the commands of section 5:
`/api/v1/game` (the editor's three tests and the heartbeat), `/api/v1/plugins` (`plugins_status`),
`/api/v1/plugins/run` (`<plugin>_<command>`), `/api/v1/plugins/settings` (`settings_list`),
`/api/v1/plugins/setting` (`settings_set`). The `/api/v1/warehouse/*` addresses read the files of section 7.2.
With no editor running the mod has no HTTP door at all.

## 11. The settings store and its three doors

The mod's settings (the values a player changed from their defaults) are kept **by the mod alone**, in the mod's
`data\settings.bankA.lua` and `data\settings.bankB.lua` (two alternating whole copies, since 2026-12-13; before
that the single file `data\settings.lua`, still read when no good bank exists). Only the game writes them.

There are three ways in, and all three end in the same command, `settings_set` (or `settings_reset`), run inside
the game:

| Door | Where | How it gets to the command |
|---|---|---|
| 1. The game's own Settings screen, tab Mods | the mod (`domesday_settingsmenu.lua`) | calls `Bridge.commands.settings_set` directly |
| 2. The editor's Mod page | the editor (`editor\web\mod.js`) | sends `settings_set` / `settings_reset` as a request (section 4) |
| 3. The local HTTP address | the editor (`POST /api/v1/plugins/setting`) | sends `settings_set`, for a plugin's settings only |

After a change the mod writes the store and restarts that one feature, so the change holds at once and every door
shows the same value the next time it reads `settings_list`.

- **Without the editor**, door 1 is the only door. Settings the game's tab does not show (free text, and those
  the mod marks as hidden) can then be changed only by hand in the bank files.
- **Without the game running**, doors 2 and 3 refuse: the editor never writes the settings files itself.
- A setting is addressed by the mod's module name and the setting's key (`weather`, `ENABLED`); a plugin's module
  is `plugin_<name>`. `value` must be of the setting's own kind (number, true/false, text); the mod turns the
  text `"true"` and a numeric text into the right kind, and refuses anything else with a sentence in `error`.

## 12. Saves the editor writes, and the mod's records

The mod keeps a copy of its records for each save the **game** writes (section 7.3). A save written by the
**editor** has no such copy. When it is loaded, the mod gives it the nearest copy that belongs to the same town
(same map, enough of the same people), and a town it has never seen starts with no records. Nothing in the editor
has to do anything for this; it is said here so that nobody adds a second mechanism. The one thing the editor
carries across itself is the retinue's experience (section 9).

## 13. The developer's helper, `game\tools\game.ps1`

`Invoke-Game` is a second sender on the same inbox: the same mutex, the same `--id:` line, the same answer file.
It belongs to the mod's side and is listed here because it shares the lock with the editor. Where it differs
from the editor:

- it sends any Lua text, not only one command;
- it waits two minutes for the mutex, and only 2 seconds for a waiting request, **then overwrites it**;
- it deletes every `out_*.txt` older than 10 minutes, not only its own;
- it has two full paths written into it (the mod's source and the mod's folder in the game).

`Get-GameAlive` reads the heartbeat (alive under 15 seconds). `Sync-Bridge` copies the mod's source into the
game; the editor has nothing like it any more.

## 14. Versions, and how to change something here

There is no handshake today. The heartbeat carries `version 1` and `commands 3`; nobody reads either. The editor
answers `app: "Domesday"` and no version. A newer editor with an older mod is noticed only when a command is
missing (section 4).

Until there is one, these rules keep the two sides in step:

1. **Add, do not change.** A new field in a report, a new line in the heartbeat, a new key in a file, a new
   command: the other side ignores what it does not know. Both sides are written that way today.
2. **Do not rename or remove** a file, a command, a key or a field of this page without changing the reader in
   the same piece of work, and this page with it.
3. **A change that cannot be made by adding** raises `Bridge.version` in `main.lua`, and the editor is taught to
   read the heartbeat's `version` line and say plainly which side is the older.
4. **The mod's folder keeps its name**, `DomesdayBridge`, and the mutex keeps its name: every installed player's
   records hang on the first, and every sender on the second.

## 15. Weak spots found while writing this

Not changed here; written down so that they are known.

- **The first `"seq":` in a warehouse line is taken as the line's number** (section 7.2). `Bridge.json` writes an
  object's keys in no fixed order, and an event's `data` can hold anything a feature put on the bus. An event
  whose data has a field called `seq`, written before the line's own, would be given the wrong number by the
  editor and could be cut off at a branch point, or kept past one.
- **An empty object arrives as `[]`** (section 4). The editor's pages allow for it; a new reader must as well.
- **The heartbeat, the answers and the job notes are each missing for an instant while the mod replaces them**
  (it removes the old file, then renames the new one). The editor reads a missing heartbeat as "not running", so
  once in a great while its pill can say so for one look (a few seconds), and a request made in that instant is
  refused with "no heartbeat". Asking again works.
- **`game.ps1` overwrites a waiting request** after 2 seconds; the editor never does. A request of the editor's
  that the game was slow to take can be lost to a developer's call and then times out.
- **The editor looks for a save's records under the slot's name as it is; the mod writes them under a cleaned
  name** (section 7.3). They differ only for a slot name with other characters than letters, digits, `_`, `-`.
- **Paths outside plain ASCII in `editor_location.txt` are not known to work.** The file is UTF-8, and the mod
  opens the paths with Lua's `io.open`, which on Windows does not read UTF-8 names. Not tried.
- **The mod's part "Editor at start-up" still looks for the two scripts in `game\tools\` beside `EDITOR_EXE`**
  (section 8.1), where they no longer are. It is put right when the part becomes the editor's own (step 9 of the
  separation plan). The editor's switch and the location file are not affected.
- **Finding the game is written down on both sides and is not the same** (section 2): the editor knows Steam
  only.
