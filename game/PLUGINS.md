# Writing a plugin for the Domesday mod

A plugin adds something to Manor Lords through the Domesday mod: it listens to what happens in the game,
remembers things, answers questions, and (through a small set of proven "levers") changes the game. It is
one Lua file in a folder of its own. You do not need to know how the mod works inside, and you cannot
break the mod's own features: each plugin runs guarded, and one that keeps failing is set aside on its own.

This guide is everything you need. The two samples beside it are complete, working plugins:
`plugins\popwatch` (only reads) and `plugins\windfall` (writes to the game through a lever).

> Licence: MIT (the `LICENSE` file at the top of the repository). You may build on this, change it and publish
> your own plugins; keep the copyright notice.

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
11. [Native needs](#11-native-needs)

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
    needsCore = "1.0.0",         -- optional: the oldest framework version it runs on (section 10)
    about = "One line on what it does.",   -- shown on the game menu's Mods page: one "..." string (section 8)
    author = "you",

    settings = {                 -- optional: the player changes these on the Mod page, under Tuning,
                                 -- and on the Mods tab of the game's Settings screen (below: Settings)
        ENABLED = { type = "bool",   default = true, text = "what this switch does" },
        AMOUNT  = { type = "number", default = 8, min = 1, max = 50, text = "what this number means" },
        LABEL   = { type = "text",   default = "x",  text = "..." },
    },

    enums = {                    -- optional: the game's numbers your code holds (below: The game's numbers)
        { "EBuildingType", "Sawpit", 18 },
    },

    native = { ... },            -- optional, and rare: what you would like changed inside the game's own
                                 -- program (section 11). Your plugin must work without it.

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
| `api.native.apply(id)` and the rest | the native service (section 11): each returns `ok, what` and never raises |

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
- A spare copy is kept for you. Every few minutes, and after the game saves, the mod copies its settings, the
  record files (your `data\plugin_<name>.lua` among them), the copies kept with the saves, `plugins.txt` and
  the Mods page's templates to `%LOCALAPPDATA%\ManorLords\Saved\Domesday\`, beside the game's saves, because a
  mod manager may delete the whole loader folder with everything in it. Every file there is a plain file under
  its plain name, also where the mod keeps the file in two banks. You do nothing for this, and there is nothing
  to call. The player
  can switch it off ("Spare copy of settings and records" in the game's Settings, on the Mods tab); the
  installer brings the spare back. Only what the mod knows by name is copied: keep your data in `api.store`,
  not in files of your own under `data\`, which nobody would copy.

**What a command or event answer looks like.** A value that is `nil` is left out of the answer, not sent as
`null`: `return { a = 1, b = nil }` arrives as `{ "a": 1 }`. When a command throws an error, its answer is
`{ ok = false, error = "<the message>" }` and the plugin keeps running.

**Settings.** `number` settings may hold fractions (0.3). Changing a setting (on the Mod page, in the game's
Settings screen or through the HTTP API) restarts the plugin with the new value: `stop`, then `start` again.
Read `api.settings.KEY` where you use it rather than copying it into a local in `start`.

**A setting's row in the game.** Every plugin with settings gets a place on the **Mods** tab of the game's own
Settings screen, with no code: an on/off setting is a checkbox, a number with `min` and `max` a slider, a text
with `choices` a row of buttons (a free text has no control there and stays in the editor). With nothing but
`type`, `default`, `min`, `max` and `text`, the row is made for you: `ENABLED` first, as "Active"; the others in
the order of their keys; `text` as the row's label; a step of 1 for whole numbers and 0.05 for the rest.

You can say more of the row in the setting's own entry. Every field is optional, and a plugin that uses none
looks as it always did:

| Field | Means | Example |
|---|---|---|
| `label` | A short name for the row. `text` then stands under it, as the explanation | `label = "Days between two visits"` |
| `step` | The slider's step, in the numbers shown | `step = 5` |
| `unit` | Said after the number: `"days"`, `"s"` (seconds), `"%"`, `"x"` (a multiple: a multiplication sign before the number), or a word of your own (`"m"`) | `unit = "days"` |
| `scale` | The number shown is the value times this. `min`, `max` and `default` stay the value's own; `step` is in the numbers shown | a share kept as 0 to 1: `scale = 100, unit = "%"` |
| `choices` | For a text setting: the values it may take, each with the label on its button | `choices = { { value = "all", label = "All" }, { value = "none", label = "None" } }` |
| `group` | A heading. Rows with the same `group` stand together under it; rows with no group come first | `group = "How often"` |
| `order` | The row's place, lower first. Rows with no `order` follow, by key. `ENABLED` with no `order` stays first | `order = 2` |
| `since` | The version of your plugin the setting came with. While your plugin's `version` is that version, the row's explanation begins "New in 1.2.0." | `since = "1.2.0"` |
| `hide` | `true`: a setting for you, not the player. The editor shows it, the game does not | `hide = true` |

```lua
settings = {
    ENABLED = { type = "bool", default = true, text = "Traders come. Off: none do." },
    EVERY_DAYS = { type = "number", default = 30, min = 10, max = 120, step = 5, unit = "days", order = 1,
        group = "How often", label = "Days between two visits", text = "About this many game days pass between two traders." },
    SHARE = { type = "number", default = 0.25, min = 0.05, max = 1, scale = 100, unit = "%", step = 5, order = 2,
        group = "What he buys", label = "Share of your spare goods he buys", text = "Of each export good, a day." },
    ANNOUNCE = { type = "choice", default = "notable", order = 3, since = "1.2.0",
        label = "Which arrivals are announced", text = "Notable: first visits only.",
        choices = { { value = "notable", label = "Notable" }, { value = "all", label = "All" }, { value = "none", label = "None" } } },
},
```

- A choice is a text setting: `api.settings.ANNOUNCE` is `"notable"`. A choice may also be written
  `{ "notable", "Notable" }`, or as a bare text when value and label are the same.
- Labels, explanations, headings and choice labels are shown in the player's language when your plugin's
  language files (`lang\<language>.lua` in your folder) hold them, exactly as `text` always was. Write them as
  plain `"..."` strings in the entry (`label = "..."`, `group = "..."`), so the translation tools find them.
- A unit is not added to a label that already says it ("Days between two visits" with `unit = "days"`).
- A few of the mod's own plugins have their rows written by hand inside the platform instead
  (`Scripts\domesday_settingsmenu.lua`); for those, that list is used and these fields are not.

**The game's numbers.** The game names many things by number: a building type, a task, a perk effect. These
numbers move between game versions (in one update every perk effect from 38 up moved down by one), and a plugin
that holds an old number then quietly does the wrong thing. So when your code holds such a number, name it:

```lua
enums = {
    { "ETaskType", "PlantTree", 57 },                -- { the enum, the value's name, the number your code holds }
    { "EPerkEffect", "HalfFuelCosts", 23, warn = true },
},
```

- The names are the game's own, as in `CXXHeaderDump\ManorLords_enums.hpp`. An enum that is not Manor Lords' own
  is given by its whole path, for example `"/Script/Engine.ECollisionChannel"`.
- Before your plugin starts, the platform asks the game what each number is called now. If one has another name,
  or none, the plugin is **refused**: nothing of it runs, and the Mods page, the editor's Mod page and
  `io\compat_log.txt` say why, for example *the game changed: ETaskType 57 is now TendToTree (was PlantTree)*.
  Correct the number in your file and the plugin starts again.
- `warn = true` is for a number your plugin only reports with and never acts on: a mismatch is then a line on
  the plugin's card, and the plugin runs.
- Keep each number in one place: a local at the top of your file, used both in the code and in `enums`.
- The desk tool `tools\namecheck\namecheck.js` checks the same list against the header dump without the game
  (section 8).

## 4. Events you can listen to

`api.on(event, fn)`; `fn` gets the event's data table. All times are game days (`daysTotal`).

| Event | Data | When |
|---|---|---|
| `day.begin` | `{ daysTotal, day, month, dayOfMonth, year, season }` | each new game day |
| `month.begin`, `season.begin` | the same | the first day of a month, of a season |
| `day.jump` | `{ from, to }` | the calendar jumped (a save loaded, or a date change) |
| `game.saved` | `{ slot, name, level, daysTotal, people }` | the game wrote a save (`people`: everyone on the map) |
| `game.loaded` | `{ slot, level, daysTotal, how, people }` | a save was loaded |
| `weather.calamity` | `{ kind, sev, title, what, dead, deadNames, burned, lost, day }` | an extreme storm is over and it cost something: a death, a building or field lost, goods taken, damp or drought (the weather feature). It comes at the END, not when the storm begins: see below. `deadNames`: the names as one text, `nil` when nobody died |
| `weather.over` | `{ kind, sev, dead, lost, day }` | an extreme storm is over, whether it cost anything or not; it comes right after `weather.calamity`. `kind`: thunder, hail, gale, flood, drought, frost, late_frost; `sev` 1 to 3 |
| `events.answered` | `{ id, key, choice, day }` | a card you asked for with the service `events.choice` (section 6) was answered or put away. `choice`: `"a"` or `"b"` (the buttons), `"silent"` (left unanswered for its days), `"unshown"` (the game would not show it) |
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
| `scenes.begun` | `{ id, scene, by, people }` | people were found for a scene asked for with `scenes.play` (section 6) and it has begun. `people`: how many were asked to come |
| `scenes.ended` | `{ id, scene, by, why, came }` | that scene is over, however it ended (done, failed, stopped, the game saved or loaded). It always comes, also for a scene that never got its `scenes.begun`. `came`: how many reached the place |
| `festivals.answered` | `{ feast, answer, how, day }` | the player answered a feast day's card, or let it lapse. `feast`: candlemas, may_day, lammas, martinmas; `answer`: `"keep"`, `"poor"`, `"pass"`; `how`: `"card"` or `"silence"` |
| `festivals.kept` | `{ feast, outcome, day, promised }` | a feast day (or `feast = "vigil"`) was held. `outcome`: the best any village managed, `"full"`, `"poor"` or `"none"`; `promised`: the player had promised it on the card |
| `fallen_gear.gathered` | `{ day, battleDay, bodies, gone, found, kept, stored, lost, goods = { { item, n } } }` | a battlefield the player holds was searched: bodies searched, bodies already gone, pieces found on them, pieces fit to use, pieces stored and lost for want of room, and what went into the stores |
| `contracts.offered` | `{ id, from, lord, reward, days }` | a supply order was drawn up. `from`: the town; `lord`: its lord (`nil` for the merchant house); `reward` in regional wealth |
| `contracts.accepted` | `{ id, from, lord, due, reward }` | the player accepted it; `due`: the game day it must be delivered by |
| `contracts.delivered` | `{ id, from, lord, reward, how }` | it was delivered and paid. `how`: `"hand"` (the button or the command) or `"deadline"` (by itself on the last day) |
| `contracts.broken` | `{ id, from, lord, forfeit }` | its day passed undelivered; `forfeit`: regional wealth taken |

The events of `scenes`, `festivals`, `fallen_gear` and `contracts` are in the code since 2026-12-13, and none
has been sent in play yet: each of those plugins is switched off until its watched tests have passed.

**The weather says nothing when a calamity begins.** `weather.calamity` and `weather.over` are both sent from
the weather's aftermath, when the calamity is finished: first `weather.calamity` (only if it cost something),
then `weather.over` (always). Nothing is sent when a calamity is announced or starts to rage, and a year of
wrath (a Long Winter and the like) sends nothing at all. A plugin that must act WHILE a storm rages cannot
learn it from the bus. Until the weather sends an event at the start, read the weather's own record of the
calamity under way, as `scenes`, `winter_feed` and `festivals` do, and treat `weather.over` as "it is over now".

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
| `store.give` | `{ item, amount }` (amount 1 to 500); optional `region`, `store` | puts goods into your storehouse | `{ item, amount, where }` |
| `building.sleep` | `{ type, pause }` | pauses (or with `pause = false` wakes) every workplace of that building number that may pause | `{ type, pause, buildings }` |

`store.give` without the optional arguments uses the first finished storehouse of yours, in whichever region
that is. Two optional arguments say where instead:

- `region`: the goods go to a store in that region and nowhere else. Give the region itself (a building's
  `Region`, for example) or its key: its full name, or that name without its first word.
- `store`: `"storehouse"` (the default) or `"granary"`. Food belongs in a granary.

```lua
local ok, what = api.pull("store.give", { item = 330, amount = 2, region = camp.Region, store = "granary" })
```

With either of them the answer also carries `store` and `region`. When you have no finished store of that kind
in that region the lever answers `false` and says so; it never puts the goods somewhere else.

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
| `companies.goodwill` | `company, delta [, why]` | adds to what a travelling company thinks of the player; see below |
| `events.choice` | one table; see below | shows a choice of yours on the village events' own card |
| `events.isWaitBar` | `path`: a widget's full name, a text | `true` when that claim card is one of the village events' waiting bars and not a claim; see below |
| `approval_rows.add`, `.change`, `.end`, `.list`, `.ready`, `.key` | see below | a named, timed row in a region's approval list |
| `house_marks.mark`, `.unmark`, `.marks` | one table; see below | a word or two of yours on a building's TAB label |
| `scenes.play`, `.ready`, `.stop` | see below | a few villagers act out a gathering, a feast or a vigil |
| `winter_feed.warning`, `.line` | see below | one sentence about the feed in a hard winter, or `nil` |
| `festivals.calendar` | nothing | the feast days the feasts plugin keeps; see below |
| `expertise.workplaceRank`, `.personRank`, `.familyRank` | game objects | ranks in a trade (for the mod's own features) |
| `quirks.info`, `serviceRecord.lines`, `stewardship.line`, `oxDriving.line` | game objects | lines for the villager card (the mod's own features) |

Name your own services `<plugin>.<what>`.

The services from `events.isWaitBar` down to `festivals.calendar` were added on 2026-12-13. They answer as
written below, but nothing behind them has been watched in play yet: until a plugin's own tests have passed it
writes nothing to the game, and its answer says so (`false` and a reason, `nil`, or `shown = false`). Ask with
`api.has(name)` first, and go on as you did before when the answer is no.

**`companies.goodwill(company, delta [, why])`** (the travelling companies, `plugins\companies`).
`company` is the band's name as its offer carries it (`"crazy_goose"`); `delta` is whole points, up or down;
`why` is a few words for the record. It answers `true` and `{ company, goodwill, change, asked, regard }`, or
`false` and why (the companies are switched off, no settlement of yours, no company of that name). It never
raises an error.

- Bounded: the service never moves the number past -50 or 50, and `change` is what it really moved.
- Records only. The number is kept with the companies' records, which follow the save. No message is shown and
  nothing in the game is written.

```lua
local ok, r = api.ask("companies.goodwill", "crazy_goose", 3, "you paid their wounded")
if ok then api.log("they think " .. r.regard .. " of you now") end
```

**`events.choice(request)`** (the village events, `plugins\events`). Your choice is shown on the same card as a
village event. It takes a turn of the village events instead of adding a message, so the player gets no more
cards than before.

```lua
local ok, state = api.ask("events.choice", {
    id = "myplugin",              -- who asks: one card at a time for each id
    key = "harvest-1",            -- your own name for this card; it comes back with the answer
    title = "A late harvest", text = "The reeve asks what to do with the last field.",
    a = "Bring it in", b = "Leave it",   -- the two buttons. No b: a card of news with one button
    days = 10,                    -- put away unanswered after this many game days (optional)
    follows = false,              -- true only for the next page of a matter the player has just answered
})
```

- It answers `true, "queued"` when taken, and `false, why` when not (village events are off or not ready,
  `"one at a time"`, no title or text). Asking again with the same `id` and `key` changes nothing and tells
  how it stands: `true, "queued"` or `true, "shown"`.
- `{ id = ..., key = ..., cancel = true }` takes the card back.
- A card waits for the village events' next turn. In a settlement too small for village events (fewer than 15
  people, unless the player changed that) there are no turns, so it keeps waiting. A card with `follows = true`
  comes as soon as nothing else
  waits for an answer.
- Nothing is applied for you. The answer comes on the bus, a few seconds after the click:
  `api.on("events.answered", function(d) if d.id == "myplugin" then ... end end)`, with `d.choice` as in section 4.

**`events.isWaitBar(path)`** (the village events, `plugins\events`). The waiting bar is a card of the game's
own claim card class, hung into the main screen's `claimsAndChallenges_VB`. A plugin that reads the game's claim
cards asks this with a card's full name to learn whether it is such a bar and not a claim. It answers `true` or
`false`, and `false` for anything that is not a text. It reads the events' own notes only: no game call.

**`approval_rows.add(request)`** and its five companions (`plugins\approval_rows`). A row is a small bonus or
malus on a region's approval, with a name, for a number of days. It stands in the game's own approval list.

```lua
local ok, row = api.ask("approval_rows.add", {
    owner = "myplugin",           -- who asks: letters, digits and _ only
    region = region,              -- the region itself, or its key (what approval_rows.key answers)
    amount = -3,                  -- whole points, not 0; more than 5 either way is cut to 5
    name = "After the storm",     -- in English, at most 60 letters, no | < > or line break
    days = 20,                    -- 1 or more; more than 120 is cut to 120
    domain = "myplugin",          -- whose language files translate the name (optional: the owner's)
})
```

- `add` answers `true` and the row: `{ id, owner, region, name, amount, from, to, type, ended, inList, applied }`.
  `from` and `to` are game days, `inList` says whether the entry stands in the game's list today, and `applied`
  is what all rows of that region together moved the number by. It answers `false, why` when not: not proven
  yet, switched off, no game running, no such region, a bad owner, name, amount or days, or 8 rows already in
  that region.
- One row for each `owner`, region and `name`. Asking again for a row that still stands changes it: `amount`
  and `days` may then be left out and stay as they were; `days` given counts from today.
- `approval_rows.change(request)` is the same table and only changes a row that stands: otherwise
  `false, "no such row"`.
- `approval_rows.end({ owner = ..., region = ..., name = ... })` ends rows now: with `owner` alone every row
  of that owner, with `region` and / or `name` only those. It answers `true` and how many ended. Ending is never
  refused for want of proof.
- `approval_rows.list(owner)` answers a list of rows as above (every owner's without an argument), ended ones
  with `ended` set. `approval_rows.ready()` answers `true` only when the service may write now.
  `approval_rows.key(region)` answers the key of a region object (the last part of its full name), or `nil`.
- Bounded: a row is at most 5 either way, all rows of one region together at most 10, and the number is never
  carried across 20 in either direction, nor below 0 or above 100.
- The game builds its list anew once a game day; the row is put back within 3 seconds. The number counts for
  what the player sees and for the arrival of new families. It never makes a family leave.

**`house_marks.mark(request)`**, **`house_marks.unmark(request)`**, **`house_marks.marks()`**
(`plugins\house_marks`). "Building B carries the mark M until day D", shown on the label the game draws over a
building while the player holds TAB.

```lua
local ok, m = api.ask("house_marks.mark", {
    plugin = "myplugin",          -- who asks
    building = b,                 -- the building, its bus id ("18@12,-34"), "12,-34" or { x = 12, y = -34 } (metres)
    mark = "Storm damage",        -- a word or two, already in the player's language; cut after 24 letters
    untilDay = api.view.calendar().daysTotal + 10,   -- the last game day it shows; never more than 60 days ahead
    key = "storm",                -- your own name for it (optional: the text). The same key again replaces it
    priority = 5,                 -- 0 to 9, the higher is shown first (optional: 5)
})
```

- `mark` answers `true` and `{ plugin, place, mark, untilDay, key, shown }`, or `false, why` (no plugin name, no
  text, `untilDay` missing or past, not a building, 4 marks on that building already, 300 kept in all). It never
  raises an error. `shown` says whether anything is drawn today: the record is kept either way.
- `unmark({ plugin = ..., building = ..., key = ... })` takes marks of that plugin away; `building` and `key`
  may be left out. It answers `true` and how many went.
- `marks()` answers the list: `{ plugin, place, mark, untilDay, key, priority }` for each.
- A mark is kept in memory by the building's place. It stays through an upgrade and goes when the building
  goes, when its day has passed, and after a load or a date change: say it again then.

**`scenes.play(request)`**, **`scenes.ready(scene)`**, **`scenes.stop(why)`** (`plugins\scenes`).

```lua
local ok, info = api.ask("scenes.play", {
    scene = "feast",              -- "gathering", "feast" or "vigil"
    region = nil,                 -- one of the player's regions by its path or full name; nil: the most populous
    by = "myplugin",              -- who asks; it comes back in the events
    why = "the harvest supper",   -- a few words for the log (optional)
})
```

- `play` answers `true` and `{ id, scene, state = "begun" }`, or `false, why`: no such scene, the scenes are
  switched off, not proven in play yet, a scene is being played (one at a time), too few people live there,
  a scene was played too few days ago, or "not now" with the reason (a fire, a calamity, an attack, a storm,
  the game running too fast). It never raises an error.
- Only the asking is done in the call. The place and the people are looked for in the next few seconds, and how
  it went comes on the bus: `scenes.begun` when people were found, `scenes.ended` always (section 4). Match on
  `by` and `id`.
- `scenes.ready(scene)` answers `true`, or `false, why`, without starting anything. `scenes.stop(why)` ends the
  scene under way, whoever asked for it: `true` when one was ended, `false` when none ran.
- Nothing of yours may wait for a scene: it can be refused or cut short at any time, and a save ends it.

**`winter_feed.warning(kind, sev)`**, **`winter_feed.line(regionPath)`** (`plugins\winter_feed`). Texts only;
neither touches the game.

- `warning` answers one sentence for an omen, in the player's language, when that calamity will raise the
  animals' feed: `kind` `"frost"` with `sev` 2 or 3, or `kind` `"long_winter"`. Otherwise `nil`, and always
  `nil` while the plugin is unproven, switched off or set aside.
- `line` answers one quiet line for a building's panel while the feed is raised, else `nil`. `regionPath` is
  the full path of the building's region, a text: the line then carries that region's own numbers, and a
  region without sheep or cattle gets `nil`. Without it, the plain sentence.

**`festivals.calendar()`** (`plugins\festivals`). It answers
`{ running, feasts = { { id, dayOfYear, month, dayOfMonth } }, eventsCards = { ... } }`. `running` is `true`
only while the feasts are proven, switched on and not set to "Never keep". `feasts` are the four days
(candlemas 33, may_day 121, lammas 213, martinmas 315, by the game's day of the year). `eventsCards` names the
village events' own story cards about those days (`candlemas`, `may_feast`, `first_loaf`, `martinmas`), for
a plugin that wants to leave them out while the feasts run. Reads only.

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
- **After a game update**, before starting the game with your plugin: let UE4SS write a new header dump of the
  updated game, then run `node tools\namecheck\namecheck.js` in the repository. Without the game, it compares
  the game names in every plugin and in the platform with that dump: the numbers you declared in `enums`
  (section 3), a number with its enum's name in the comment beside it (`local TASK_PLANT = 57   -- ETaskType::PlantTree`),
  the class paths you wrote out (`"/Script/ManorLords.SMUnit"`), the functions you hook by path, and the class
  names you give to `FindAllOf` and `FindFirstOf`. It lists the names that are gone and the numbers that now
  mean something else, and says what it could not judge. It does not see the fields your code reads
  (`unit.combatExperience`), data tables, or names your code puts together while the game runs: for those, the
  refusal at start (section 3) and a look in the game remain. `node tools\namecheck\selftest.js` tests the tool
  itself on a made-up dump.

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

Calls are added within 1.x, so a plugin that uses a newer call does not run on every 1.x. Say from which
version of the framework on it works:

```lua
needsCore = "1.2.0",
```

A player whose framework is older than that gets your plugin refused when it starts. Nothing of it runs,
and its line on the game menu's Mods page names both numbers:

```
needs Domesday 1.2.0 or newer; this is 1.0.0
```

- The number is compared with the framework's own version, the one your plugin reads as `api.coreVersion`,
  part by part: `"1.10.0"` is newer than `"1.9.3"`. A part left out counts as 0, so `"1.2"` is `"1.2.0"`.
- Leave the field out and nothing is checked, as before.
- A value that is not a version (`"soon"`, the number `1.2` without quotes) cannot be compared. Your plugin
  runs, and its card on the Mod page says that the field was not checked.
- Set it to the version in which the newest call you use was added, not to the version you happen to have.

## 11. Native needs

A few things the game does are out of Lua's reach: a number that is stored inside the game's own program
code, for example. The mod has a **native service** for those. It is switched **off** unless the player
turns on "Native helper" in the game's Settings, on the Mods tab. It works only on the exact game build your
data was made for, and only while a small helper program is running. So:

> **The rule.** Your plugin must do its job without the native service. A native part is an extra. Ask for
> it, and when the answer is no, carry on with what you can do in Lua. A native part that is not available
> never switches your plugin off, and the player is told in one quiet line in Settings, nothing more.

You never write native code and you never ship a program. You state, as data, what you need; the service
checks it, writes it, logs it, and puts it back when your plugin stops.

### Declaring a need

In `plugin.lua`, keyed by Steam's build number (the mod's log names it when the game starts):

```lua
native = {
    ["26185246"] = {
        program = { stamp = 0x6836C1BA, image = 0x9DFD000, size = 161622016 },
        routines = {
            path_request = { at = 0x4DBC910, bytes = 32, fnv = "630ad00e15e43676" },
        },
        patches = {
            { id = "offroad_ordinary", about = "ordinary errands weigh off-road ground 20 times, not 10",
              at = 0x4DBD4AB, expect = "20", write = "A0",
              window = { before = 24, after = 24, fnv = "8024a1eabf6066b6" },
              inside = "path_request", class = "one-byte", undo = "restore" },
        },
        groups = {
            roads_in_snow = { "offroad_ordinary",
                title = "Roads matter more in snow", instead = "The mod uses its own slower pace instead." },
        },
    },
},
```

Or keep the table in a file of its own beside `plugin.lua` that returns it, and write `native = "native.lua"`.
A complete example is the mod's `native\data\offroad_26185246.lua`.

| Part | What it says |
|---|---|
| `program` | which program this data is for: the time stamp and image size in its header, and its size on disk. Another program: every id answers `off: game version` |
| `routines` | a routine by name: where it starts (`at`, counted from the program's start), how many of its first bytes are checked (1 to 64), and their hash |
| `patches` | one place each: `at`; `expect`, the bytes that must be there now; `write`, the bytes to put there (hex, the same length, 1 to 8 bytes); `window`, a hash of the bytes just before and after; `inside`, the routine it sits in; `class`; and `undo = "restore"` |
| `class` | `"one-byte"`: exactly one byte changes; either helper can do it. `"word"`: 2 to 8 bytes inside one aligned 8-byte cell; only the helper that runs inside the game can, so beside the game it answers `off: cannot do that from outside` |
| `groups` | patches that belong together: checked together, applied together or not at all. `title` is what the player reads in Settings, `instead` one sentence on what your plugin does without it |
| `calls` | a game routine to call: `{ id, at, bytes, fnv, shape = "p,i->p", thread = "game" }`. Only the helper inside the game can; there is none yet, so today every call answers `off: no helper` or `off: cannot do that from outside` |
| `others` | optional, in a patch: `others = { ["24"] = "Another Mod" }` names the bytes another mod is known to put at the same place, so the answer can be `off: used by another mod` |

A hash is the 64-bit FNV-1a of the bytes, written as 16 hex digits. A routine's hash covers its first
`bytes` bytes. A window's hash covers the `before` bytes before the place and then the `after` bytes after
it, the place's own bytes left out. Hashes, offsets and single byte values are all that belongs in your
data: no copies of the game's code.

If anything in a build's block is wrong (a missing hash, a patch with no undo, `write` longer than
`expect`), that whole block is refused and its ids answer `off: not declared`. Your plugin still starts;
what was wrong is on its card and in `plugins_status`.

### Asking

```lua
start = function(api)
    api.every(10, function()
        local lying = (api.view.weather() or {}).snowLevel or 0
        if lying > 0.3 then
            local ok, why = api.native.apply("roads_in_snow")     -- a group, or one patch
            if not ok then slowWalkersInLua() end                  -- your plugin's own way
        else
            api.native.undo("roads_in_snow")
        end
    end)
end
```

| Call | What it does |
|---|---|
| `api.native.status()` | `{ available, why, helper, build, can, declared, inside, outside }`: is the service usable now, which helper answers (`"inside"`, `"outside"` or none), and why the better one is not in use |
| `api.native.ready(id)` | `true`, or `false, why`: would `apply` or `call` go through now? Reads only |
| `api.native.apply(id)` | apply a patch or a whole group. `true` when it is applied (also when it already was), else `false, why`, and then nothing was changed |
| `api.native.undo(id)` | take your use away; the place goes back to its old bytes when no other plugin uses it |
| `api.native.call(id, ...)` | call a declared routine: `true, result` or `false, why` |
| `api.native.set(id, where, value)` | a declared field of a game record. Declared and checked today, not built: `false, "off: not built yet"` |

None of them ever raises an error into your plugin. Call them from your handlers and timers (the game's own
thread), never from a hook of your own. You do not have to call `undo` when your plugin stops: the service
does it for you, after your `stop`.

### The reasons

Every `false` comes with one of these, word for word:

| Reason | Meaning | What to do |
|---|---|---|
| `off: switched off` | the player has "Native helper" off (the default), or the kill switch file is there | use your Lua way |
| `off: game version` | the game is not a build you declared, or the program is not the one your data describes | use your Lua way; add a block for the new build when you have its data |
| `off: no helper` | no helper program is answering | use your Lua way; ask again later |
| `off: helper refused by Windows` | Windows did not let the helper load or open the game on this PC | use your Lua way |
| `off: site changed` | the bytes at or around a place are not what you declared | use your Lua way; your data needs checking |
| `off: used by another mod` | the place holds another mod's known bytes (`others`) | use your Lua way |
| `off: already used by <plugin>` | another plugin of this mod has the same place with other bytes | use your Lua way |
| `off: cannot do that from outside` | it needs the helper that runs inside the game | use your Lua way |
| `busy: saving` | the game is saving | ask again in a few seconds |
| `off: stopped after a fault` | something went wrong; everything was put back and the service stays off until the game is started again | use your Lua way |
| `off: not declared` | the id is not in your `native` table, or its block was refused | fix the declaration |
| `off: not on the game thread` | you called from the wrong place | call from a handler or a timer |
| `off: bad arguments` | a call's or a field's values do not fit what you declared | fix the call |
| `off: not built yet` | the part of the service you asked for does not exist yet | use your Lua way |

### What the service does for you

- It checks the game build, the program in memory, the start of every routine and every place of a group
  before the first write. One thing off, and nothing of the group is written.
- It writes a line to `io\native_log.txt` **before** every write or call.
- It counts users. Two plugins that want the same bytes at the same place share it, and it goes back when
  the last one lets go. A plugin that wants other bytes there is refused.
- It puts everything back when your plugin stops, when the player switches the helper off, when the file
  `io\native_off.txt` appears (the kill switch: create it and everything is undone and refused), and after
  any fault.
- Nothing is ever written to the game's files. Every change is in memory and is gone when the game closes.

### What the player sees

One line for each of your groups, under your mod's name on the Mods tab of the game's Settings, in the same
quiet lettering as the rest:

- `Roads matter more in snow: on.`
- `Roads matter more in snow: not available on this game version (build 27000000). The mod uses its own slower pace instead.`
- `Roads matter more in snow: not available (the helper is not running). The mod uses its own slower pace instead.`

The same lines stand after your mod's description on the game menu's Mods page. A mod that has native
parts and no settings of its own still gets its name and these lines on the Mods tab of Settings.

No popup, no letter, no message. The same lines are in `plugins_status`, `native_status` and
`io\compat_log.txt`.

### The session mark

The service notes in `io\native_session.txt` when a change is in place (`armed`), and when everything has
been put back (`clean`). A game that is closed while a change is in place leaves the mark `armed`, and the
next start counts it. That is information only: an ordinary quit with a change on leaves the same mark as a
crash, because nothing runs when the game closes. So the service does **not** hold itself off for it. It
writes the count to `io\native_log.txt`, and from two such sessions in a row it shows one quiet line under
"Native helper" on the Mods tab of Settings:

```
The last two sessions ended while a change was in place. If the game crashed, switch the native helper off.
```

The count starts again when everything was put back within a session, after a session in which nothing was
changed, and when the player switches the helper off. `native_status` gives the count
(`sessionsEndedWithAChangeInARow`) and the line (`sessionNote`). A fault is another matter and is as strict
as ever: after a fault the service stays off until the game is started again.
