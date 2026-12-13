# Writing a plugin for the Domesday mod

A plugin adds something to Manor Lords through the Domesday mod: it listens to what happens in the game,
remembers things, answers questions, and (through a small set of proven "levers") changes the game. It is
one Lua file in a folder of its own. You do not need to know how the mod works inside, and you cannot
break the mod's own features: each plugin runs guarded, and one that keeps failing is set aside on its own.

This guide is everything you need. The two samples beside it are complete, working plugins:
`plugins\popwatch` (only reads) and `plugins\windfall` (writes to the game through a lever).

> Licence: not chosen yet. Until it is, write plugins for your own use; nothing here is published for
> others to build on.

## Contents

1. [Your first plugin in five minutes](#1-your-first-plugin-in-five-minutes)
2. [The plugin file](#2-the-plugin-file)
3. [The `api`](#3-the-api)
4. [Events you can listen to](#4-events-you-can-listen-to)
5. [Levers: changing the game](#5-levers-changing-the-game)
6. [Services other features answer](#6-services-other-features-answer)
7. [Rules](#7-rules)
8. [Seeing your plugin work](#8-seeing-your-plugin-work)
9. [The HTTP API](#9-the-http-api)
10. [Versions](#10-versions)

## 1. Your first plugin in five minutes

The mod lives in the game's folder, at
`...\Manor Lords\ManorLords\Binaries\Win64\ue4ss\Mods\DomesdayBridge\`. In it:

```
DomesdayBridge\
  plugins\
    plugins.txt          which plugins run: one folder name a line; a line starting with # is off
    templates.lua        the player's mod templates (written by the game menu's Mods page)
    _template\plugin.lua a starting point
    popwatch\plugin.lua  sample: reads only
    windfall\plugin.lua  sample: a write through a lever
  data\                  where plugins keep their data (data\plugin_<name>.lua)
```

Every feature of the mod is itself a **built-in** plugin, in the same `plugins` folder (the life journal
`plugins\journal`, the weather `plugins\weather`, the villager card `plugins\villager`, and so on: twenty of them,
listed in `Scripts\plugins_builtin.txt`). They run without a line in `plugins.txt`; a line `-journal` there switches
one off, everywhere (its hooks included). They are also the fullest examples of what a plugin can do. A few things are for
built-in plugins only: keeping a feature's old data file name (`storeFile`), its old module name for settings and
the game-update check (`feature`), and answering under an old `Bridge.<name>` (`api.provide(name, fn, legacy)`).

1. Copy the `_template` folder and rename the copy, for example `hello`. A name is letters, digits and `_`.
2. In `hello\plugin.lua`, set `name = "hello"`.
3. Add a line `hello` to `plugins\plugins.txt`.
4. With the game running and a save loaded, wait a few seconds. The mod looks at its files every few
   seconds, so your plugin starts by itself, and restarts whenever you save `plugin.lua`.
5. Open the Domesday editor's **Mod** page: under **Plugins**, `hello` says *Running*, or *Failed* with the
   line that went wrong. The template's command answers through the HTTP API (section 9):
   `hello_hello`.

## 2. The plugin file

`plugin.lua` returns one table:

```lua
return {
    name = "hello",              -- required: the same as the folder's name
    title = "Hello",             -- shown on the Mod page
    version = "1.0.0",
    api = "1",                   -- the Domesday API major version you wrote it for (section 10)
    about = "One line on what it does.",   -- shown on the game menu's Mods page: one "..." string (section 8)
    author = "you",

    settings = {                 -- optional: the player changes these on the Mod page, under Tuning
        ENABLED = { type = "bool",   default = true, text = "what this switch does" },
        AMOUNT  = { type = "number", default = 8, min = 1, max = 50, text = "what this number means" },
        LABEL   = { type = "text",   default = "x",  text = "..." },
    },

    start = function(api) ... end,     -- required: register what the plugin does
    stop = function(api) ... end,      -- optional: called when it is switched off or reloaded
    reloaded = function(api) ... end,  -- optional: a save was loaded and api.store holds that save's data now
}
```

`start` runs once each time the plugin starts. Do your work in the handlers you register there, not in
`start` itself. When the plugin is switched off or reloaded, everything it registered (handlers, timers,
commands, answers) is removed for it.

## 3. The `api`

Every function a plugin uses comes from the `api` passed to `start`.

| Call | What it does |
|---|---|
| `api.name` | the plugin's name |
| `api.coreVersion` | the Domesday API version running, for example `"1.0.0"` |
| `api.settings.KEY` | a setting's value now (the player's, or your default) |
| `api.log(text)` | a line in the mod's log and on your plugin's card on the Mod page (the last 20 kept) |
| `api.on(event, fn(data, event))` | call `fn` whenever `event` happens (section 4). One handler per event per plugin: registering again replaces it |
| `api.emit(event, data)` | tell everyone something happened. `data` is a table of plain values. Name your events `<plugin>.<what>` |
| `api.onDay(fn(cal))`, `api.onMonth(fn(cal))`, `api.onSeason(fn(cal))` | at the start of each game day, month or season |
| `api.every(seconds, fn, key)` | every `seconds` of real time (3 at least). Give `key` when you have more than one timer |
| `api.provide(name, fn)` | answer a question others may ask with `Domesday.ask(name, ...)` (section 6) |
| `api.ask(name, ...)` | ask a question another feature or plugin answers; `nil` when nobody answers |
| `api.has(name)` | is anybody answering `name`? |
| `api.view.calendar()` | `{ daysTotal, day, month, dayOfMonth, year, season }`; `nil` in the menu |
| `api.view.weather()` | the weather now (below) |
| `api.view.population()` | `{ total, regions = { { name, people } } }`: the player's people |
| `api.view.buildings(types)` | the player's buildings: `{ { type, built } }`; `types` optional, for example `{ [18] = true }` |
| `api.command(name, fn(args))` | a command named `<plugin>_<name>` that the HTTP API (and the mod's bridge) can call; `fn` returns a table of plain values |
| `api.pull(lever, args)` | change the game through a proven lever (section 5): returns `ok, what` |
| `api.store.get()` | your plugin's data: a table, kept in `data\plugin_<name>.lua` |
| `api.store.save()` | write it now (it is also written when the game saves) |

**The weather** (`api.view.weather()`), as the game holds it; each is a strength from 0 to 1 that rises and
falls gradually, not an on/off switch:

| Field | Means | Roughly, as seen in play |
|---|---|---|
| `raining` | how hard it rains | a shower about 0.2 to 0.4; steady rain 0.5 to 0.7; a storm 0.8 to 1 |
| `snowing` | how hard it snows | the same scale |
| `cloudiness` | cloud cover | 0.25 fair, 1 overcast |
| `wind` | wind strength | the game keeps it at 1 at most |
| `snowLevel` | snow lying on the ground | 0 none, 1 everywhere |
| `fog` | haze | faint at any value |
| `drought`, `droughtLevel` | the game's drought flag, and how far it has gone | true/false; 0 to 1 |
| `targets` | `{ raining, snowing, cloudiness, wind }`: where the weather is heading; the present values move toward these | |

**Days and dates.** `daysTotal` counts game days since the game began; `day` is the day of the year
(1 to 365), `month` 1 to 12, `dayOfMonth` 1 to 31, `year` from 1, `season` 0 winter, 1 spring, 2 summer,
3 autumn.

**Your data: `api.store`.**
- `get()` returns a table. The first time ever it is empty (`{}`); after that it holds what you saved.
- You change that table in place and call `save()` when you want it on disk (cheap; once a day is fine).
- `get()` returns the same table every time, until a save is loaded: then the mod swaps in that save's copy
  of your file and the next `get()` returns a new table read from it (and your `reloaded(api)` is called).
- So always reach your data through `get()` when a handler runs, never through a table you kept from
  `start`. A small helper does it:

  ```lua
  local function data()
      local d = api.store.get()
      d.count = d.count or 0          -- fill in what a fresh table lacks
      return d
  end
  ```
- Your data follows the save: the mod keeps a copy of `data\plugin_<name>.lua` with every save and puts it
  back when that save is loaded, so loading an older save brings your data back as it was then.
- Keep it to plain values: numbers, text, true/false and tables of them.

**What a command or event answer looks like.** A value that is `nil` is left out of the answer, not sent as
`null`: `return { a = 1, b = nil }` arrives as `{ "a": 1 }`. When a command throws an error, its answer is
`{ ok = false, error = "<the message>" }` and the plugin keeps running.

**Settings.** `number` settings may hold fractions (0.3). Changing a setting (on the Mod page or through the
HTTP API) restarts the plugin with the new value: `stop`, then `start` again. Read `api.settings.KEY` where
you use it rather than copying it into a local in `start`.

## 4. Events you can listen to

`api.on(event, fn)`; `fn` gets the event's data table. All times are game days (`daysTotal`).

| Event | Data | When |
|---|---|---|
| `day.begin` | `{ daysTotal, day, month, dayOfMonth, year, season }` | each new game day |
| `month.begin`, `season.begin` | the same | the first day of a month, of a season |
| `day.jump` | `{ from, to }` | the calendar jumped (a save loaded, or a date change) |
| `game.saved` | `{ slot, name, level, daysTotal, people }` | the game wrote a save (`people`: everyone on the map) |
| `game.loaded` | `{ slot, level, daysTotal, how, people }` | a save was loaded |
| `weather.calamity` | `{ kind, sev, title, what, dead, burned, lost, day }` | an extreme storm hit (the weather feature) |
| `weather.over` | `{ kind, sev, dead, lost, day }` | it passed. `kind`: thunder, hail, gale, flood, drought, frost, late_frost; `sev` 1 to 3 |
| `person.arrived` | `{ fam, name, role, how, village }` | someone joined a household (`role`: 0 husband, 1 wife, 2 son, 3 daughter, 4 retainer) |
| `person.died` | `{ fam, name, role, first, village }` | a household member died |
| `person.left` | the same | a member left the household alive (moved, married out: the game does not say) |
| `person.rank` | `{ fam, name, rank, trade, village }` | someone reached a new rank in their trade |
| `family.work` | `{ fam, from, to, text, people }` | a family's workplace changed (`from`/`to`: building numbers, 0 none) |
| `family.home` | `{ fam, text, people }` | a family moved or lost its home |
| `family.wants` | `{ fam, text, people }` | short of food, firewood, clothes; sickness came or passed |
| `building.begun` | `{ type, x, y, id }` | a new building site of yours (`x`, `y` in metres; `id` = `type@x,y`) |
| `building.finished` | the same | one of your buildings was finished |
| `building.upgraded` | the same, and `from` | the same place now holds another type (a plot to level 2 ...) |
| `building.gone`, `building.abandoned` | the same | a building of yours is gone; a site removed unfinished |
| `battle.begun` | `{ day, squads }` | one of your squads is engaged in a fight |
| `battle.death` | `{ name, side, squad, day }` | a man fell: `side` is `"mine"` or `"enemy"` |
| `battle.losses` | `{ side, squad, count, day }` | men fell whose names were not caught (taken off the field between looks) |
| `battle.ended` | `{ began, day, seconds, mine, enemy, named, unnamed }` | 20 s with no squad of yours engaged |
| `market.day` | `{ day, stalls = { { id, type, offers } }, reach = { ["food stall"] = { families, averageM, farthestM } } }` | once a game day: what your stalls offer, and how far households live from them |
| `census.day` | `{ day, samples, tasks = { { task, name, samples, share } }, market }` | after a census (the `watch_census` command): what your people did for one game day |
| `popwatch.month` | `{ people, change, year, month }` | the popwatch sample (when it runs) |
| `windfall.gathered` | `{ amount, severity }` | the windfall sample (when it runs) |

**How the calendar events come.** The mod looks at the game's day count about every 3 seconds of real time.
- `day.begin` comes once each time the count has moved on by 1 or 2 days. At the game's fastest speed two
  days can pass between looks, and then one of them gets no `day.begin` of its own: when you count days in
  a row, compare `daysTotal` with the last one you saw rather than counting events.
- A move of more than 2 days (a save loaded, or the date changed in the editor) gives `day.jump` instead,
  and no `day.begin`. A load of a save 1 or 2 days older gives a `day.begin` for that earlier day.
- None of them comes when your plugin starts, or in the menu. `cal` in a calendar event is never `nil`;
  `api.view.calendar()` is `nil` in the menu and on loading screens.
- `month.begin` and `season.begin` come right after the `day.begin` of the day the month or season turned.

The daily events (people, families, buildings) arrive once a game day, a few seconds of real time apart.
Building numbers and goods numbers are the game's own; the editor's Annals pages name them, and the
game's list is in `CXXHeaderDump\ManorLords_enums.hpp` (`EBuildingType`, `EItemType`) when UE4SS has
dumped it.

## 5. Levers: changing the game

A plugin changes the game only through `api.pull(lever, args)`. Each lever does one kind of write that is
proven on this game build, the proven way. It returns `true, what` when it worked, `false, why` when not.

| Lever | Args | Does | Returns |
|---|---|---|---|
| `store.give` | `{ item, amount }` (amount 1 to 500) | puts goods into your storehouse | `{ item, amount, where }` |
| `building.sleep` | `{ type, pause }` | pauses (or with `pause = false` wakes) every workplace of that building number that may pause | `{ type, pause, buildings }` |

Common goods numbers: 216 firewood, 16 timber, 17 planks, 15 stone, 171 berries, 279 mushrooms, 30 fish.
Common buildings: 4 logging camp, 18 sawpit, 36 forager, 14 hunting camp, 89 woodcutter's lodge,
72 and 99 storehouses.

More levers are added as they are proven. The mod's full record of what is proven, and what crashed the
game, is the `platform_status` command's lever list.

## 6. Services other features answer

`api.ask(name, ...)` asks; `api.provide(name, fn)` answers. Names in use today:

| Service | Ask with | Answers |
|---|---|---|
| `warehouse.timeline` | nothing | `{ current, seq, timeline }`: the warehouse's timeline now |
| `popwatch.months` | nothing | the popwatch sample's monthly figures (when it runs) |
| `expertise.workplaceRank`, `.personRank`, `.familyRank` | game objects | ranks in a trade (for the mod's own features) |
| `quirks.info`, `serviceRecord.lines`, `stewardship.line`, `oxDriving.line` | game objects | lines for the villager card (the mod's own features) |

Name your own services `<plugin>.<what>`.

## 7. Rules

- **Everything runs on the game thread**, called by the mod's clocks. Do not use UE4SS timers or
  threads (`LoopAsync`, `ExecuteWithDelay`, key binds): they run Lua beside the game and have crashed it.
- **Keep handlers short.** A day handler that takes more than a few milliseconds makes the game stutter.
  The Mod page shows how long yours take.
- **A handler that fails 5 times in a row is set aside** until the plugin restarts. Its error is on the
  Mod page. A `start` that fails leaves the plugin *Failed* with nothing of it running.
- **Plain values only** in events, data and command answers: numbers, text, true/false, tables of them.
- **Do not reach into the game yourself** (`FindAllOf`, game objects) unless you know the crash rules in
  the mod's `BRIDGE_GUIDE.md`. Reading some fields crashes the game outright. The `api.view` reads and
  the levers are the safe ones.
- **No popups.** Players already get many messages; say things on the Mod page (`api.log`) or as events.

## 8. Seeing your plugin work

- The game's own menu (the title screen, or Escape in a game) has a **Mods** button above Main Menu. It opens the
  Mods page, laid out like Load Game: one line for every plugin `plugins.txt` names, and every built-in feature,
  with its `title`, `about`, `version`, `author` and whether it is on. A click anywhere on a line switches that
  plugin on or off at once; the page writes `plugins.txt` for you (an added plugin it switches off keeps a line
  `# <name>`, so it stays on the page). A plugin that is not named in `plugins.txt` at all is not shown.
  The top of the page saves **templates**: a name and which mods are on, kept in `plugins\templates.lua`; Load puts
  every mod back as it was saved (a mod installed since is left as it is), Delete asks first.
  Write `about` as one double-quoted string on one line, without double quotes inside: the page reads it from a
  switched-off plugin's file without running it. One or two sentences for a player, about what the plugin does
  in the game.
- The editor's **Mod** page, **Plugins**: state, error, what it listens to and how long that takes, its
  commands, the writes it made, and its last log lines. Its settings are under **Tuning**.
- The editor's **Annals** page, **Recorded live**: every event on the bus is kept by the mod's warehouse,
  yours included, and listed under Events.
- The mod's log, `...\ue4ss\UE4SS.log`: lines starting `[DomesdayBridge] plugins:`.
- Your commands, through the HTTP API (next section).

## 9. The HTTP API

While the Domesday editor runs, it answers on `http://localhost:8765/api/v1` (this computer only; pages from
other websites are refused). `GET /api/v1` lists every address. The ones you will use most:

| Method | Address | What |
|---|---|---|
| GET | `/api/v1/plugins` | every plugin's state, as on the Mod page: the list is `result.plugins` |
| POST | `/api/v1/plugins/run` | body `{ "plugin": "popwatch", "command": "report", "args": {} }`: run a running plugin's command. `command` is the short name you gave `api.command` (`report`, not `popwatch_report`). Only plugin commands can be run this way |
| GET | `/api/v1/plugins/settings?plugin=popwatch` | a plugin's settings: key, value, default, what it means |
| POST | `/api/v1/plugins/setting` | body `{ "plugin": "rainwatch", "key": "RAIN_AT", "value": 0.5 }`, or `"reset": true` for the default. The plugin restarts with it |
| GET | `/api/v1/warehouse/events?timeline=` | every event the mod recorded (the current timeline if left out) |
| GET | `/api/v1/warehouse/days?timeline=` | one snapshot of the town a game day |
| GET | `/api/v1/history?slot=autosave&join=1` | the year of history a save keeps, joined with older saves of the game |
| GET | `/api/v1/people?slot=`, `/api/v1/buildings?slot=` | a save's people and buildings |

From PowerShell:

```powershell
Invoke-RestMethod http://localhost:8765/api/v1/plugins/run -Method Post -ContentType application/json -Body '{"plugin":"popwatch","command":"report"}'
```

An answer from the game comes as `{ ok, output, result }`; `result` is what your command returned (or the
plugin list, the settings change ...). `ok` false means the game could not be asked at all; a command that
failed answers `ok` true with `result = { ok = false, error }`.

To find your own events in the warehouse, filter the events by name, for example in PowerShell:

```powershell
(Invoke-RestMethod http://localhost:8765/api/v1/warehouse/events).rows | Where-Object event -eq 'rainwatch.record'
```

## 10. Versions

`api = "1"` in your plugin means the Domesday API 1.x. Within 1.x, calls are only ever added, never
changed or removed. A plugin written for another major version is refused with a plain reason on the
Mod page, rather than run against an API it was not written for.
