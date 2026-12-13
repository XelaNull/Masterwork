# Domesday as a platform: the rethink

Written 2026-12-01 as a proposal. Section 4 comes from the survey in `game\research\warehouse_sources.md`.
**Path A chosen** (framework, then migrate). Phase 1 began the same day: see section 8.

## 1. The question

The request: the mod should become a data warehouse for the game. It should make every setting and useful data
point available, for example:

- the names of the people the retinue killed;
- each store's full sales history;
- how far customers walk to reach a store.

It should also become a platform other people can mod the game with. The proposal: build a framework, with the
warehouse at its core, and rebuild our own mod on top of it.

**The short answer is yes.** Do it as a framework with the warehouse as its first service. Move our features onto
it one at a time. Do not rewrite them all at once.

## 2. Why the mod needs this anyway

The mod today is 23 Lua files and about 22,800 lines. Each feature module grew its own copy of the same plumbing:

| Plumbing | How it is done now | The cost |
|---|---|---|
| Reading the game | Each module walks units, families, buildings and regions itself. Some check the class first, some don't. | The 05:45 crash came from one unchecked read. The same walk runs several times a tick. |
| Knowing what happened | Each module diffs its own copy: the villager journal for people, the service record for battles, companies for bands, weather for its tolls. | No module can see another's facts unless a one-off `Bridge.xxx` function is added for it. There are 20+ such functions today: `Bridge.eventsTell`, `Bridge.diplomacyCalamity`, `Bridge.companiesScrollStale`, and others. |
| Clicks and keys | `Bridge.worldClick` is declared in two modules. Each listener has to return early by itself when its feature is off. | Clicks go to the wrong owner. Listeners cannot be unregistered. |
| Records | Each module writes its own `data\*.lua`. The core makes the per-save copies. | No shared history, so no "what happened in this town" across features. |
| Settings | A `CONFIG` table per module. `modcatalog.js` describes them again, by hand. | The Mod page and the code drift apart. |
| Safety | `compat.lua` contracts and the auto-disable after 5 failures. Proven calls are recorded in comments, test commands and `weather_proven.lua`. | Proof is scattered. Another modder could not tell which calls are safe. |

A platform turns this plumbing into one shared layer. The warehouse is the part of that layer that remembers.
Our features are its first customers: the villager journal, the service record and the company memory are each
already a small private warehouse.

## 3. The design in one picture

```
 Third-party plugins            Our features (rebuilt as plugins, one at a time)
 (plugins\<id>\plugin.lua)      weather, letters, events, companies, villager card, retinue ...
          \                              /
           \___ Domesday API v1 (versioned, documented, the only door) ___/
                |            |             |            |            |
             Query        Events       Settings       UI kit      Actions (levers)
                |            |             |            |            |
          ┌─────┴────────────┴─────────────┴────────────┴────────────┴────┐
          │ WAREHOUSE: entity registry · daily snapshots · event log ·    │
          │            timelines that follow the save                     │
          ├───────────────────────────────────────────────────────────────┤
          │ OBSERVERS: budgeted pollers (diff → event) · opt-in hooks     │
          ├───────────────────────────────────────────────────────────────┤
          │ REACH: class-checked getters · typed views · compat contracts │
          │        · the proven-lever registry                            │
          └───────────────────────────────────────────────────────────────┘
                         UE4SS  ·  the running game
 Outside the game: the editor (Domesday.exe) reads the warehouse files and serves
 pages, charts, CSV/JSON export and a read-only local HTTP API (localhost only).
 Its own save decoder can backfill history from older saves.
```

### 3.1 Reach: the only code that touches game objects

- **Typed views.** Every read of a game object goes through a view: `Person`, `Family`, `Building`, `Store`,
  `Region`, `Squad`, `Lord`, `Weather`, `Calendar`. Each view checks the class before it reads a field (the crash
  rule) and returns plain Lua values.
- **No raw objects for plugins.** Plugins never hold a raw UObject. They hold an ID and ask again later, so a
  destroyed object can never be read.
- **A contract per view.** Each view declares the classes, fields and functions it needs, as in `compat.lua`
  today. If a game update removes a field, that view reports "unavailable". Only the features that need it switch
  off, and the editor says why.
- **The lever registry.** Every write the mod can make is a named lever, for example:
  - `building.fire`, `building.demolish`;
  - `store.take`, `store.give`;
  - `unit.walkTo`, `unit.die`;
  - `sky.hold`, `log.add`, `letter.paragraph`, `merchant.spawn`, `actor.spawnMesh`.

  Each lever carries its proof: proven on build N, untested, or blocked (with the reason). An untested lever
  refuses to run unless the player has started its test step. The rule we keep by hand today ("one never-run kind
  of write per test, after a save") becomes code that also protects other modders.

### 3.2 Observers: turning the game into events

- **Pollers.** A poller reads one slice of the game per tick under a time budget (for example 5 ms in total), in
  turn, as the journal already does with three families per tick. It compares the slice with the warehouse's
  last copy and emits events. Examples: `person.born`, `person.died` (cause if the game gives one),
  `person.moved`, `person.job_changed`, `building.finished`, `building.lost`, `store.stock_changed`,
  `region.approval_changed`, `squad.formed`.
- **Hooks.** A hook is a `RegisterHook` on a native or Blueprint function, used only where polling cannot see the
  fact: who struck whom, a single sale, a task begun.
  - Each hook is opt-in.
  - Each is measured: calls per minute and time spent, shown on the editor's status page.
  - Each turns itself off over a set budget.
  - A hot function (one called hundreds of times a second) is hooked only after its test step.
- **Feature events.** Our features publish their own events on the same bus:
  - `weather.calamity`, `weather.toll`;
  - `letter.sent`, `letter.answered`;
  - `event.raised`, `event.answered`;
  - `company.arrived`, `company.hired`;
  - `retinue.battle`.

  The one-off `Bridge.xxx` cross-calls disappear: diplomacy listens for `weather.calamity` instead of weather
  calling `Bridge.diplomacyCalamity`.

### 3.3 The warehouse

- **Entity registry.** Each entity gets a stable ID that survives a save and load. The game's own object
  addresses change on load, so IDs are made from what does not change:

  | Entity | ID made from |
  |---|---|
  | Person | family number + first name + the day first seen |
  | Building | type + rounded position |
  | Store | its building's ID |
  | Squad | its owner and its slot |
  | Lord | the game's lord index |
  | Band | the company row |

  The villager journal already matches people this way, and the records-follow-save code already matches whole
  towns.
- **Two kinds of fact.**
  - *Snapshots*: the state of the town once per game day, spread over the day. Population, families, homes, jobs,
    region stocks and prices, treasury, approval, buildings and their workers, squads, weather. These make the
    charts.
  - *Events*: an append-only log of what happened, with the game day and a sequence number. These make the
    histories ("the full sales history of the smithy", "everyone the retinue killed, by name").
- **Timelines that follow the save.** A save and a load must not mix two futures.
  - Every event belongs to a timeline. A save writes a marker: "save X = timeline T, event N".
  - Loading save X continues timeline T from N. If T already has events after N, a branch is opened. Nothing is
    copied and nothing is deleted: the abandoned future stays readable ("what happened before you reloaded").
  - This is the records-follow-save idea, done once for everyone.
- **Storage.**
  - Plain files under the mod's `data\warehouse\` folder. Never in `SaveGames`, which syncs to Steam Cloud.
  - Events go into NDJSON files, one per timeline per game year, appended. Snapshots go into one JSON file per
    game day per timeline, compacted to monthly files later.
  - No database engine is needed inside the game. The editor builds indexes when it reads the files.
  - Rough size: a town of 300 people with full detail makes perhaps 20,000 events a game year (sales are most of
    them), about 2 MB. A "summary" detail level keeps daily totals per store and good instead of each sale.
- **Backfill from saves.** The editor already decodes saves with its own Kraken decoder. A save is a full state,
  so every older save of a town can give a snapshot for its day. That provides history from before the
  warehouse existed, though without the events.

### 3.4 The API that plugins and our features use

```lua
local D = Domesday.require("1.0")             -- refuses to load against an incompatible API

D.plugin {
  id = "grain_watch", version = "0.1.0", author = "...",
  needs = { views = { "Region", "Store" }, levers = {} },   -- read-only plugin
  settings = {
    WARN_DAYS = { type = "int", default = 20, min = 5, max = 60, text = "Warn when grain lasts fewer days than" },
  },
}

D.on("day.begin", function(day)
  for _, r in ipairs(D.query.regions{ owner = "player" }) do
    if r.foodDays < D.setting("WARN_DAYS") then D.ui.news("Grain is short in " .. r.name, r.foodDays .. " days left") end
  end
end)

D.on("person.died", function(e)               -- e = { id, name, family, day, cause, killer = { id, name, squad } or nil }
  if e.killer and e.killer.retinue then D.store.append("retinue_kills", e) end
end)

local sales = D.query.events{ kind = "sale", store = someStoreId, from = 100, to = 200 }
```

- **Isolation.**
  - Each plugin runs in its own environment, with its own data folder, settings and failure count.
  - A plugin that fails 5 times is switched off and named on the Mod page.
  - `pcall` cannot catch a native crash. That is why plugins get views and levers, not raw objects. A plugin can
    still reach UE4SS directly, but then it is marked "unprotected".
- **Settings drive the editor.** The setting schema (type, range, text, default) feeds the Mod page directly,
  so `modcatalog.js` no longer has to be written by hand.
- **The UI kit.** It wraps what is proven:
  - the card;
  - the game's button;
  - the news lane (village-event messages);
  - letter paragraphs;
  - world click and hover. One listener for the whole platform, dispatched to whichever plugin claims the
    clicked thing.
- **Versioning.**
  - The API follows semantic versioning; a minor version only adds things.
  - Game updates are absorbed below the API by views and contracts, so a plugin keeps working or is told
    plainly why it cannot.

### 3.5 Outside the game: the editor as the warehouse's window

- **Pages.**
  - Town ledger: charts over time.
  - People register: every person, their life, how they died.
  - Building ledger: workers, output, sales.
  - Retinue roll: battles and kills by name.
  - Store pages: sales and customers' walks.
  - Timelines: which save branched where.
- **Export.** CSV and JSON for any query, for spreadsheets and for people who don't write Lua.
- **A read-only local HTTP API.** For example `GET /api/v1/events?kind=sale&store=…` or
  `GET /api/v1/snapshots?from=…`. It listens on localhost only, like the editor today.
- **Writes.** Writes into the game still go only through the game inbox, and only to levers.

## 4. What the game can give

The detail is in `game\research\warehouse_sources.md` (survey of 2026-12-01). It changes the design in three ways.

**1. The save is the main source, not the live game.** Every save (the 10-minute autosave too) holds:
- each region's produced, consumed and end-of-day stock of every good, one entry a day for 365 days;
- each building's production per item per day, and its time split into labour, transport, waiting, extensions and
  militia;
- the trading post's full sale history (good, amount, silver, day, trader, from and to);
- every person's birth day and up to 791 path points per person;
- squads' death lists, the game setup, approval factors, tax rates, letters, expertise and maintenance.

The editor parses saves outside the game with no crash risk, and the core's save hook already notices each save.
So the warehouse's history layer is built mostly by the editor from saves. The live mod adds only what a save
cannot hold: events between saves, and the mod's own features.

**2. Live reading is riskier than it looked.** The survey's own probe crashed the game by reading text fields
inside the player's log (see the crash of 2026-12-01 in `game\BRIDGE_GUIDE.md`). The reach layer's first rule:
anything the save holds is read from the save.

**3. Some of the requested data does not exist in this game version.**

| Example | What the game has | What the warehouse can do |
|---|---|---|
| Names of people killed by the retinue | No kill record: squads' kill lists and kill counts stay empty | Victims by name: poll engaged squads for units that turn dead (about 2 ms a tick, only in fights). The killer can only be inferred as the victim's nearest enemy. An exact killer needs a hook on the combat hit that has never been seen to fire (one test step; 15 to 40 calls a second in a large battle). |
| Full sales history per store | The market is virtual in 0.8: a stall supplies the houses in its range and nobody pays. Only the trading post keeps real sales (in the save). | Per stall: goods handed out, from its stock changes (a proven read). Trading post: its full sale history from the save. |
| Customers' walking distance | Nobody walks to the market (none of 401 people was on the market task) | The distance from each house to the stall that supplies it, plus the stall keeper's restocking trips, measured from positions over time |

Impossible in this game version: births and marriages (families arrive; there are none), a live person's age
(the live value reads 1 for everyone; the save has it), live path shapes, money paid at stalls, the game's own log
messages after the fact, and per-plant data live.

## 5. How to get there without breaking a working mod

Strangler pattern: the new core grows beside the old modules. Each feature moves over only when its replacement
has been seen working in play. Every phase ends with the game played, not only loaded.

| Phase | What is built | Done when |
|---|---|---|
| 0. Decide | This document. Licence (needed before anyone else can build on it: MIT suggested, as UE4SS). API name and plugin folder. | You choose the path (section 7). |
| 1. Core | Reach views over the reads already proven, the event bus, the scheduler (tick budget; day, month and season callbacks; aware of pauses), the settings schema, one click and hover dispatcher, and the lever registry filled from what is proven today (`weather_proven.lua`, the company steps, the villager calls). Old modules keep working; the one-off `Bridge.xxx` calls are moved onto the bus one by one. | Every module's status command reads as before. One play session with no new errors. |
| 2. Warehouse v1 | Entity registry, daily snapshots, event log from pollers only (births, deaths, moves, jobs, buildings, stocks, prices, approval, treasury, weather), plus our features' own events. Timelines that follow the save. Editor pages: town ledger, people register, building ledger, CSV export. | A month of play gives charts; a save, quit and load continues the right timeline; a reload branches it. |
| 3. SDK | Plugin loader, the API reference, a plugin template, two sample plugins (a read-only one and one with a lever), the local HTTP API, per-plugin status on the Mod page. | Someone who has never seen our code can write a working plugin from the docs alone. |
| 4. Hooks | Kills by name, sales, shopping walks: each one a test step with your OK after a save, measured in a real battle and on a busy market day. | Each has its numbers recorded (calls a minute, ms a minute) and a budget. |
| 5. Our features as plugins | Move them in order of how much they gain: villager journal (becomes the people register), service record (kills, battles), company memory (registry), weather and events (bus), letters, then the rest. | Each moved feature passes its own play check; the old module is deleted. |

Phases 1 and 2 bring the most value: the warehouse exists and our own mod is safer. Phase 3 is what turns it
into a platform for others. Phases 4 and 5 can run in any order once 3 stands.

### Phase 3 status (2026-12-01, late)

Built and tested in the developer's running game:
- `Scripts\domesday_plugins.lua`: the loader. A plugin is `plugins\<name>\plugin.lua` returning
  `{ name, title, version, api, about, settings, start(api), stop(api), reloaded(api) }`, run when its name is a line
  of `plugins\plugins.txt`. Each runs in its own globals table; its handlers, timers, commands and services carry
  the owner `plugin:<name>` and are removed when it stops; it reloads when its file or a setting changes. A failing
  `start` leaves it "failed" with the error and nothing registered (tested with a broken plugin); a failing handler
  is set aside by the core's guard. Its data file `data\plugin_<name>.lua` follows the save (records system).
- The plugin `api`: log, on/emit, onDay/onMonth/onSeason, every, provide/ask/has, view.calendar/weather/population/
  buildings, command (`<plugin>_<name>`), pull, store.get/save, settings (shown and changed on the Mod page).
- Levers with their own implementation for plugins: `store.give` (addToInventory into a finished storehouse) and
  `building.sleep` (setSleep with canSleep), both through `Domesday.pull` so they are counted.
- Samples: `popwatch` (reads only; month.begin, store, a service, two commands; its first real month was recorded
  on its own) and `windfall` (after thunder, hail or a gale, firewood into the storehouse via `store.give`; its test
  command put 8 firewood in: 779 to 787). `_template` to copy.
- The editor: a Plugins block on the Mod page (state, listeners with calls and ms, commands, answers, writes, log),
  plugin settings under Tuning with the plugin's own title; the public local HTTP API `/api/v1` (index, game,
  plugins, plugins/run (POST, plugin commands only, checked against plugins_status each time), warehouse,
  saves, history, people, buildings). Refusals tested: a non-plugin command, a GET to run, a foreign Origin.
- `game\PLUGINS.md`: the guide and reference (first plugin, the file, the api, events with their data, levers,
  services, rules, how to see it work, the HTTP API, versions). `game\installer\install.ps1` installs the samples and makes
  plugins.txt once (all off); `game\installer\make-release.ps1` ships the guide and the plugins folder.

The closing test, done 2026-12-01: a fresh agent given only PLUGINS.md, the plugins folder and the HTTP API (no
source, no other docs) wrote `rainwatch` (rainy days in a row, longest run kept in its store, an event on a new
record, a status command, a fractional setting) and got it running on the first try, checked over the HTTP API
across game days. It listed 13 places where it guessed or learned from the samples; all were fixed in the guide:
how `api.store` behaves, how the calendar events come (one look every ~3 s, a skipped day at top speed, `day.jump`
over 2 days, nothing on start), what the weather values mean, that `command` in /plugins/run is the short name,
that nil fields are left out of answers, how a failing command answers, that number settings take fractions and a
change restarts the plugin, the `result.plugins` shape, finding one's own events. It also needed to read and change
settings over HTTP: added as `GET /api/v1/plugins/settings` and `POST /api/v1/plugins/setting` (plugins' settings
only), tested. `rainwatch` is left running in the developer's game as a third example (not in the source tree).

Phase 3 is done, but for the licence (deferred by the user).

### Phase 4 status (2026-12-01, late)

`Scripts\domesday_watch.lua` (loaded after the warehouse; each watcher on the core's 3-second pass, so measured):
- **Shopping walks: there are none.** A day-long census of the player's people's current task (286 looks, game day
  1371) found nobody going to the market (task 15): no task 0 36%, in garrison 34%, praying 11%, following 6%,
  picking up goods 4%, selling at a stall 3.5%. `watch_census` runs another. The walk that exists is the distance
  from a home to its stall: the market watcher measures it once a game day (21 families, 77 m on average to the
  food stall, 143 m at most).
- **Sales per stall: there are none to catch.** A stall's `Inventory` and its `distributedGoods` (first read
  2026-12-01, safe) both sit at a fixed 10 of each good it offers; the houses hold next to nothing; so in 0.8 the
  market is bookkeeping: goods go from the region's stores straight into use. The real figure is the region's daily
  "used", already in every save and on the Annals page. The 3-second stall watch was dropped (it caught nothing);
  `market.day` says what each stall offers and the households' distance.
- **Kills by name: built, waiting for a battle.** Idle, it checks the player's squads (`PlayerSquadUIOrder`, first
  read 2026-12-01: plain numbers, safe; one squad, the retinue, 213) for `isEngaged`: 0.1 ms a pass (budget 0.3)
  after keeping the squad component instead of finding it each pass (that lookup was 0.2 ms). In a fight it reads
  the units of the engaged squads and of the enemy squads they fight (`targetSquad`, `engagedSquads`, `unitArr`):
  a man turning `dead` is `battle.death` by name and side; deaths in a squad's `deathTimes` with no name caught are
  `battle.losses`; `battle.begun`, `battle.ended`. Budget in a fight: 6 ms a pass. Untested: no fight since it was
  built. The killer guess (`ClosestEnemyUnit`) and the combat hooks are not in it (new reads / registrations).
- Budgets and costs: `watch_status`.
- **The death hook does not fire.** `RegisterHook("/Script/ManorLords.SMUnit:deathAnimationEnded", pre, post)`
  registered fine (a counting-only body) but counted 0: no deaths for 6 minutes (28 squads, 342 recorded deaths
  unchanged), then one wild hare killed with the proven `just_die`: dead, its death animation finished, 0 calls.
  The game calls it from C++, where hooks do not see it. So a death is known only by watching (`dead` flipping, a
  squad's `deathTimes` growing), as the battle watcher does. Of the other hooks, `CombatHit` (the exact killer) needs
  a battle to test, one hook per game run; `ClosestEnemyUnit` (a killer guess) needs a battle too.

### Phase 5 status (2026-12-01, late)

The first feature moved: the **life journal** is the built-in plugin `plugins\journal` (v2.0.0).
- The loader gained built-in plugins (`Scripts\plugins_builtin.txt`: they run unless plugins.txt has `-<name>`;
  shipped by game\installer\install.ps1 and game\installer\make-release.ps1) and, for them only, `storeFile`: the journal keeps
  `data\villager.lua`, so every save's copy of the mod's records still fits. It runs under the villager feature's
  game-update check (`Bridge.featureOn("villager")`), as before. Its settings (ENABLED, FAMILIES_PER_TICK,
  SAVE_SECONDS, MAX_ENTRIES, MAX_VILLAGE) are its own now; a player's old values under "villager" are not carried.
- It answers `journal.person` (a live unit's page and the level), `journal.level` and `journal.status`, and has the
  command `journal_status`. `mod_villager.lua` keeps the card, the follow camera, keys and clicks, and asks the
  plugin; its journal code (about 290 lines) is deleted, and it lists no record file of its own.
- Play check, in the developer's running game: the old module flushed, then the switch; the plugin read the same
  journal (72 people before, 73 after with a newcomer seen at once; 22 families, 82 town lines, 1,777 passes, begun
  day 421); `villager_card` and `villager_journal` for Simon read through it (his 30 lines; "known since the winter of
  year 3, 5 storms weathered, 2 winters"); over the next game days passes went on (1,782), its events reached the
  warehouse (a rank, two work changes), about 2.3 ms a 3-second pass, no failures; `villager.lua` is still among the
  19 record files copied with each save. Not yet seen: a save and load with the plugin (the next autosave will be).

The second: the **service record** is the built-in plugin `plugins\service_record` (v2.0.0), and
`mod_service_record.lua` is deleted (source and game; out of modules.txt).
- Moved whole: the module's text is the plugin's, unchanged but for its registrations, now in `start()`. Its own
  careful file handling stays (it never writes over a file it cannot read). `def.feature = "service_record"` keeps the
  feature's name for what players and other code rely on: a stand-in module entry `Bridge.mods.service_record` (no-op
  tick) keeps its records (service_record.lua copied with every save), the game-update check (compat.lua's contract)
  and CONFIG; its settings stay under "service_record" (the player's values carry), a change restarts the plugin
  (`Bridge.reloadFeature` asks the loader), and their meanings are read from the plugin's file (core `settingText`).
  Its services answer under the old names too (`api.provide(name, fn, legacy)`, built-ins only), so the retinue
  screen, quirks and the villager card call `Bridge.serviceRecordLines/Earned` as before. Same command names.
- The loader also no longer writes over a plugin data file it cannot read (found while moving this one).
- Play check in the running game: flushed, switched; 10 records before and after; Peter's five retinue-screen lines
  identical; `service_record_selftest` 37 of 37 through the plugin; its timer ticking (idle, 2 ms; no battle); the file
  still among the save copies; the game-update check on; a setting change (veteranBattles 5 to 7 and back) restarted
  it with the new value; no stalled features.

The third: the **travelling companies** are the built-in plugin `plugins\companies` (v2.0.0) with the visible camp
as `plugins\companies\camp.lua`; `mod_companies.lua` and `company_camp.lua` are deleted (source and game; out of
modules.txt). Moved whole like the service record (`feature = "companies"`, stand-in entry `Bridge.mods.companies`
with the records, CONFIG and `onWorldClick`; the old `Bridge.companiesScrollStale` name still answers; command names
unchanged). Its `stop()` strikes the camp, closes its cards, empties the three globals the once-per-run hooks call
(acceptQuest, refuseQuest, the message box), and leaves its world click and hover answering "not mine".
Play check: flushed, switched; 9 bands, 7 in service, 1 queued, 15 recent lines, the welcomed camp (the Wayward
Sons, 12 pieces standing 150 m from the village's middle) all the same after; no errors; the hover handler asked
168 times without a failure; no stalled features. Not yet clicked since the move (the click handler is the same code).

The fourth and fifth: **weather** (`plugins\weather`, with the hailstones as `hail.lua`) and **village events**
(`plugins\events`), both v2.0.0; `mod_weather.lua`, `weather_hail.lua` and `mod_events.lua` are deleted (source and
game; out of modules.txt). Moved whole as before (`feature`, stand-in entries carrying the records, CONFIG and, for
weather, the storm tables; every command name kept, including events' `rescue_step`; the old `Bridge.eventsTell`,
`Bridge.eventScrollStale` names and the shared `walk` helper still answer). Weather's `stop()` removes its per-frame
work but keeps a storm in progress (in its records), since a changed setting restarts the plugin; events' `stop()`
empties the globals its once-per-run hooks call and drops its storm listener.
Play check, live at the "extreme" weather level: flushed, switched; the planned great gale (severity 3), the event
waiting for an answer, 37 events in the deck all carried over; then the weather plugin raised the gale (wind 1.0;
the per-frame gale 935 frames, 0 failures, about 0.05 ms a frame), the events plugin heard it pass ("the great gale on
day 1430", news "After the gale"), and the weather planned the chained deluge. All five built-ins running, no stalled
features.

The sixth: the **letters** are `plugins\diplomacy` (v2.0.0); `mod_diplomacy.lua` is deleted (source and game; out of
modules.txt). Moved whole as before; `lords.goodName` answers under the old `Bridge.diplomacyGoodName` (companies and
events call it); `Bridge.diplomacyCalamity` and the storm listener stay (weather calls the first directly); `stop()`
empties the letter screen's hook global and the calamity global. Play check: flushed, switched; status identical
(3 lords, 12 recent lines, good name 51, lords answer and write first, relations on the letter screen); the service
answered by `plugin:diplomacy`; the storm listener in place; the game-update check on; nothing stalled.

**Save and load, tested with all six moved (2026-12-01, 21:17-21:19).** The player saved to "PluginTest"
(saveGame_8, game day 1443); the mod's copy held all six files (and the rest), matching the running game (weather and
letters identical, the others seconds ahead). The game ran on to day 1444 and the save was loaded: the records system
matched it exactly (100% of people), parked the running records (parked_1) and put the copy back. Just before the load
the journal, service record and companies had moved on from the copy; after it the journal and companies were
identical to the copy and the service record stood at the copy's clock (57,936 game seconds, then 4.5 s of play).
Weather, events and letters had not changed in that day, so they could show no difference; they reload the same way
as the service record and companies (the stand-in entry's records.reload). All six running after the load.

The plan's named order is done (journal, service record, companies, weather and events, letters).

**The rest, all 14 at once (2026-12-01, late):** workshop_expertise, quirks, training, retinue_ui, buildings_wip,
frontier, stewardship, retinue_skills, animal_handling, popups, farm_fields, keys, editor and villager (the card) are
built-in plugins, by one generic wrapper: the module's text unchanged, then a plugin part whose `start()` takes the
module entry's tick into the plugin's timer (gated by `Bridge.featureOn`) and leaves a no-op tick in its place, and
whose `stop()` flushes its records and removes the entry. Their `mod_*.lua` files are deleted; `modules.txt` is empty
(still read, for anyone who adds a module); `Scripts\` holds only the platform (main, commands, compat, core,
warehouse, watch, plugins). For this the loader gained:
- a fixed load order: built-ins first, in `plugins_builtin.txt`'s order (the modules' old order, then the six moved
  earlier), then plugins.txt's (it had loaded in no set order);
- `Bridge.featureOn(feature)` is false for a built-in plugin switched off (`-name` in plugins.txt) or failed, so the
  hooks a feature registered for the game run go quiet too; a plugin counts as on while it is "starting".
Play check: every feature's records flushed, then the switch; the editor's overview (31 status reports) answered with
none failing, before and after; Simon's card; all 20 built-ins running; each one's timer doing its work (20 to 660
calls in the first minute) with no failing handler; the ten cross-feature services answering; the keys feature bound
(B for ALT); nothing stalled.
Seen for the first time now that each feature is measured on its own: **popups cost about 20 ms per 3-second
pass** (steady, 10 passes 203 ms), many times any other feature; it did the same as a module. Cause: the game keeps
every finished message scroll in the main screen's questMsg_Grid (81 there, 79 already put away by the mod:
finished village events `dd_ev_done` and company messages `dd_co_done`), and the scroll tidying asked the events and
companies about each one every pass, each answer looking up the map's name (`Bridge.levelName()`, 0.2 ms). Fixed: a
scroll already collapsed is skipped before any question (it needs nothing either way). Now 2.1 ms a pass over a
minute of play (20 passes), the 2 waiting scrolls still counted and shown on top.

Phase 5 is done: every feature of the mod is a plugin.

## 6. Risks and what holds them

| Risk | What holds it |
|---|---|
| Polling slows the game | One shared poller under a time budget instead of many; measured per slice on the status page; a slice that runs over budget is slowed down |
| A hot hook in a big battle | Opt-in, measured, auto-off over budget, tested in a real battle before it is on by default |
| Storage grows without end | Summary detail level by default for sales; monthly compaction; per-timeline size on the status page; old branches can be pruned from the editor |
| A load is matched to the wrong timeline | The records-follow-save matching already handles this (people in common, day distance); a doubtful match opens a new timeline instead of guessing |
| A third-party plugin crashes the game | Views and levers instead of raw objects; untested levers refuse; unprotected plugins are marked so; a crash dump names the last plugin that ran (a breadcrumb file written before each plugin call) |
| The API has to change | Semantic versioning; old versions kept as thin adapters for a while |
| The game changes in an update | Contracts per view switch off only what is affected; the editor's status page names the field |
| UE4SS changes | Everything goes through the reach layer, so a UE4SS change touches one place |
| Publishing | Licence first; the repo plan in `REPO_LAYOUT.md` already keeps game content and personal data out |

## 7. The choice

| Path | What it means | For | Against |
|---|---|---|---|
| **A. Framework, then migrate (recommended)** | Phases 1 to 5 as above | Every new feature and every outside modder builds on the same safe base; our features get safer as they move; the warehouse sees everything | The first visible data arrives after phase 2, not straight away |
| B. Warehouse module now, platform later | A `mod_warehouse.lua` beside the others, reading the game itself | Charts sooner | A 24th copy of the plumbing; the later platform has to absorb it as well |
| C. Rewrite everything on a new core at once | Stop features, rebuild all | Clean | Months without a working mod; the crash lessons learnt in play have to be relearnt |

## 8. What the storm trial of 2026-12-01 taught the core (phase 1 builds on it)

- **Three clocks, and only three.** The core offers exactly these places for work to run, all on the game thread:
  1. *the tick*: the core's 3-second pass (`Bridge.periodic`), for polling and anything slow;
  2. *game days*: `day.begin`, `month.begin`, `season.begin` events, emitted by the core from the calendar;
  3. *the frame*: every rendered frame, from a hook on the camera pawn's `ReceiveTick` (measured: the only
     blueprint tick that runs every frame, ~88 a second, and always after the game's own per-frame writes).
  The task loop (`Bridge.startTask`, a UE4SS `LoopAsync` timer running Lua beside the game thread) is the suspect of
  four crashes when used heavily. It stays for occasional long jobs only; nothing on the platform uses it for
  per-second work.
- **Copy, check, look up again.** A struct a call returns is copied to plain numbers at once; an object's class is
  checked before a field is read; objects the mod makes are kept by path and looked up afresh.
- **A watchdog in the core.** Every feature's last tick is recorded; one that should tick and has not for 30 s is
  named (`compat_status().stalled`). The same goes for the frame service and the bus.
- **Tested alone, then in a real run.** A call that passes its test step alone is not proven inside a heavy run.
- **The player's attention is scarce.** The platform adds no messages of its own; quiet channels first (the log,
  cards, the editor).

### Phase 1 status (2026-12-01 evening)

Built and running in the developer's game:
- `Scripts/domesday_core.lua` (API 1.0.0, global `Domesday`): the bus, `every`, calendar events (`day.begin` seen),
  the frame service, the lever registry (28 proven, 3 marked unproven because they crashed), views (calendar,
  weather, population), a settings schema, `platform_status`.
- `main.lua` version 2: every bit of the mod's Lua on the game thread, driven by the camera pawn's `ReceiveTick`;
  timers only as a menu fallback; `Bridge.after` and counted key presses (BRIDGE_GUIDE.md).
- Moved onto the core: the weather's real gale (frame service), the calamity link (`weather.calamity` on the bus,
  heard by events and diplomacy), the villager card's key and click input (frame service).

- The world click (`Domesday.onWorldClick(owner, fn, priority)`): one counted left-mouse bind in the core, offered
  on the game thread highest priority first until claimed: the card's "stop following" button (100), the
  companies' camp (50), the villager card (0). Tested in play: card and button work (19 presses: 3 button,
  15 card, 1 camp).

- Services (`Domesday.provide(name, owner, fn, legacy)`, `Domesday.ask(name, ...)`, `share`/`get` for a helper
  table): the 14 questions features asked each other through one-off `Bridge.xxx` functions are named services
  now (expertise ranks, service-record lines, quirk info, ox-driving and stewardship lines, the lords' good name,
  the news lane, stale scrolls, the core's retinue helpers; the events' walk helper is shared). The old names are
  routed stand-ins, so no caller had to change; every call is measured and a failing answer is set aside.
- The gale's frame cost: 0.65 ms → 0.08 ms a frame (the world lookup each frame was most of it).

- Hover (`Domesday.onHover(owner, fn, priority, lost)`): asked ~7 times a second from the frame service; the first
  listener to say "mine" owns it, one that loses it is told. The companies' camp card moved onto it (from once
  every 3 s), with a still-mouse shortcut (a look costs ~1 ms when a camp is up).
- Settings with their meaning: `settings_list` now carries `text` for every setting, 313 of 313, read by the core
  from the features' own files (the comment beside a setting, a heading above a run of them, a schema declared with
  `Domesday.settings`, or the core's own words for its switches). The editor's Mod page shows it under "All
  settings" instead of the raw name alone.

Phase 1 is built. What closes it: an ordinary play session with no new errors and no crash.
**Closed (2026-12-01, late):** one game run from 18:02 to past 21:25 (the warehouse, the plugin kit, the watchers and
every feature's move onto plugins all happened in it, with a great gale and a save and load) left no new line in the
mod's error file (its only entry is from 11:43, before the run), nothing in UE4SS.log but start-up notes and one
watchdog note 17 s after start while the game loaded, and no crash dump (the last is 14:06, before main.lua v2).

Installer, uninstaller and release, checked against the plugin layout (2026-12-01, late), in a throwaway copy of a
game folder (UE4SS's two files and an empty game exe; the real game untouched; -WhatIf against the real game first):
- game\installer\install.ps1 installs Scripts (the platform), the 20 features and 3 samples as plugin folders, makes plugins.txt
  once, switches the mod on, and makes the data folders. As an upgrade over an older install it now takes out the old
  modules that are built-in plugins now (mod_<feature>.lua, company_camp.lua, weather_hail.lua) and keeps a module of
  the player's own listed in modules.txt (before, modules.txt was simply replaced, unlisting it).
- the uninstaller now also removes the plugin folders the installer brought, keeping plugins.txt and any plugin of the
  player's own (and the data folder, as before).
- game\installer\make-release.ps1 builds a release with the platform, the plugins and PLUGINS.md; its privacy check caught a personal
  path in two developer notes of the camp file (carried over in the move), now relative; it passes clean.
Still never done: the installer on a player's own computer with a fresh game.

### Phase 2 status (2026-12-01 evening)

The live half is running (`Scripts/domesday_warehouse.lua`, loaded after the core):
- Every bus event (except `day.begin`) appended to `data\warehouse\events_<T>.ndjson`; one snapshot a game day
  (people, families, wealth and firewood per region, silver, influence, buildings by kind, sites, weather; ~1-2 ms)
  to `days_<T>.ndjson`. Each event and each day takes the next number on its timeline.
- The records system announces `game.saved` and `game.loaded` on the bus. Timelines follow the save, tested in
  play: save at t1#11, two days played (t1#12, #13), the save loaded → t2 opened as a branch of t1 at 11.
  (A first test found days were not counted as steps, so a reload continued the timeline; fixed.)
- `warehouse_status`, `warehouse_tail`; the service `warehouse.timeline`.
- Events from the pollers (2026-12-01, tested in play):
  - the villager journal (`mod_villager.lua`) emits one bus event per change, not one per family member:
    `person.arrived` {village, fam, name, role, how}, `person.died` (the member is still listed but `dead`),
    `person.left` (gone from the list alive or unseen), `person.rank` {name, rank, trade}, `family.work`
    {from, to (building types), text}, `family.home`, `family.wants` {text}. No arrivals are emitted for the people
    already there when the chronicle begins.
  - the warehouse's daily look at the player's buildings keeps each one's id (type@x,y in metres, from
    `K2_GetActorLocation`, a read the expertise module already uses) and compares with the day before in the same
    run and timeline: `building.begun`, `building.finished`, `building.upgraded` {from} (same place, new type),
    `building.gone`, `building.abandoned` (a site removed unfinished); at most 60 a day. Proven with a planted
    change (one upgrade, one gone), the two test lines then removed from the log. Snapshot cost 3-4 ms.
  - The Annals page words them and filters the list by kind (people, families, buildings, weather, saves).

The editor's first half is built and checked in the browser against the live files:
- `editor\src\Warehouse.cs` reads `index.json` and stitches a timeline (its parent's records up to the branch point,
  then its own). Endpoints `/api/warehouse/timelines`, `/days?timeline=`, `/events?timeline=`, `/days.csv?timeline=`
  (every recorded day, abandoned ones included, one column per building number).
- `editor\web\annals.js`, the **Annals** page (on the rail under Mod): small multiples of the town (people, families,
  silver, influence, regional wealth, firewood, buildings finished, sites) and the weather, one hover shared by
  every chart; the buildings by kind, first day against latest; the events, newest first (month/season turns
  hidden by default); the timeline tree (click one to read it); every day as a table; a CSV button.
  The charts show the days as kept: a reload that rewinds the calendar drops the abandoned days and leaves a
  dashed mark.
- The day snapshot's 70 people are the player's own (65 family members + 5 retainers, checked against the
  save); `game.saved`'s 206 counts every person on the map, AI lords' villagers included.

The backfill from saves is built (the Annals page's "From a save" tab; `editor\src\SaveHistory.cs`, `/api/history/saves`,
`/api/history?slot=`). It parses a private copy of the save's bytes (shared read, one retry if caught mid-write),
never the editor's open session; about 1 s and 400 KB for a year-5 autosave, cached until the file changes.
- Each region's 365 daily entries (end-of-day stock, made, used), chartable per region or "yours" together.
  A log's date is game day `Year*365 + day + k`, where `k = daysTotal - (Year*365 + day)` from the save's root.
- The trade log (`tradeLog`) covers the WHOLE MAP: every lord's trading post. Its region numbers are the save's
  region order (savedRegions index; 255 = abroad), so a trade is the player's when it leaves or reaches one of
  the player's regions. (Corrected 2026-12-01: an earlier reading assumed the numbers were in another order and
  counted the AI lord's 241 sales, 4,291 silver from Schwarzholz's charcoal, fish, planks and firewood, as the
  player's; the player's own trades were 3 oxen bought for 60 silver.) The page shows the player's trade and the
  other lords' separately.
- Each workplace's output by item and day (`productionLogMap`). A region's log "made" is exactly the sum of its
  workplaces' logs (Mistlitz planks 805 = its sawpit's 805). An earlier mismatch (1,550 against 755) was ours:
  the page took buildings "in your region" by the nearest region centre (`Session.RegionAt`), which put the AI
  lord's Schwarzholz workshops in Mistlitz. Filter buildings by `ownerPawnID`, never by the nearest centre.
- The arrival day of each of the player's living people (`DaysTotalWhenBorn`; no births in the game).
- `editor\web\gamenames.js`: every goods and building number named, generated from the UE4SS header dump
  (`CXXHeaderDump\ManorLords_enums.hpp`, EItemType 213 and EBuildingType 101 names). A label marked "(?)" yields
  to it. The editor's guess that building 30 is a camp disagrees: the enum calls 30 "HitchingPost".

Histories are joined across saves (`/api/history?slot=&join=1`, on by default on the page). Saves carry no game
id, so two saves are of one game when they agree wherever they overlap: every whole region-day both hold has the
same end-of-day stock in every region, and the older save's trades are the newer one's, in order (aligned on the
first trade either still holds). A candidate is tested against each save already in the chain; a disagreement
settles it, and it is listed with the reason. Where saves overlap the newer one wins; a save's own save day (cut
short) is used only when no other save has it. Trades older than the target's first come from older saves.
Workshops' output and arrivals stay the target save's own (building numbers differ between saves).
Proven on the test game: Autosave (game days 869-1233), Spare_Slot (484-848) and BadStart (57-421) joined into
1,093 days from 28 January year 2, linked by their trades (their day windows do not overlap); the charts show the
two gaps no save covers and a dashed line where the source changes.

The people register is built (Annals, "People" tab; `/api/people?slot=`; `editor\src\LuaLit.cs` reads the mod's Lua data
files as literals, no code run). It joins, by family number and name:
- from the save: each of the player's people (husband, wife, son, daughter, retainer, soldier): name, role, family
  (`workerFamilyID`), the day they came, hp, hungry, cold, quirks, melee training; each family's home and
  workplaces from the player's buildings' `occupantFamilyIDs` and `assignedFamilyIDs`;
- from the mod's records of that save (`data\saves\<slot>.lua`, its copy of each data file as text): the life
  journal (`villager.lua`, levels[map].people "village|family|name", last 30 lines each; the village chronicle) and
  each person's trades (`workshop_expertise.lua`, [map].fam[village][family].p[name]: points `t` (rank = points /
  100, novice to master), days worked `dy`).
People in the journal but not in the save are listed as "no longer in the village" with their last journal line;
the game does not say whether they died, left or married out. Tested on the autosave: 71 people, 22 families,
5 retainers; 70 in the journal; 4 gone ("Gone from the household").
`editor\web\gamenames.js` now also names EJobType (trades) and EUnitRole.

The building ledger is built (Annals, "Buildings" tab; `/api/buildings?slot=`): each of the player's buildings from
the save, sorted as workplaces, homes, stores and stalls, others. Per building: kind and extension, the day it was
finished (`DayConstructionFinished`), its families (assigned, or occupants for a home) named after their heads,
output by good over 30 and 365 days and since its log began, a weekly output chart, its stock (`Inventory`), the
game's time split (`ProductionTrackerTimeEntries`: labour, transport, waiting, extensions, militia; shares of
time and tasks done), state (being built, paused, upgrading, on fire), priority, upgrades, crop, health and the
game's expertise figure. The trading post also shows its trade by good (sold and bought, silver each way).
Tested on the autosave: 45 buildings (10 workplaces, 14 homes, 6 stores and stalls, 15 others).

Phase 2's editor half is complete: the warehouse reader, history from saves (joined across saves of one game),
the people register and the building ledger. Open: the watcher's fallback to editor\run.ps1 in a real game
start.

Region lookup fixed everywhere (2026-12-01). `Session.RegionAt` no longer takes the nearest region centre: it
labels a 256 x 256 grid (10 m cells) by the nearest point whose region the save records: the centres, every
resource piece (`regionPos`), and every villager's `homePos` with their `migratedToPos` (both exactly a region
centre). The world JSON sends those points (`regionPoints`), and the Atlas builds its region raster, tint, outlines
(traced from the raster) and hover from them when no borders were captured; captured borders still win. On the
Foothills autosave: the AI lord's 86 buildings now read Schwarzholz (were Mistlitz), the player's 45 Mistlitz,
and all 33 resource sites agree with their recorded region. `NodeRegion` matches `regionPos` to a centre directly.
