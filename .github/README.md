# Masterwork

A large mod for **Manor Lords** (Windows, Steam) that sets out to finish what early access left open: other lords who
play by the player's rules, armies that have to be paid and fed, village events, letters between lords, weather that
matters, working retinue skills, and repairs to things the game leaves broken.

In a medieval guild a journeyman became a master by handing in one finished piece that proved the craft: the
masterwork. That is the aim here.

**Status: work in progress.** There is no release yet. Features are added and tested one at a time in a live game;
some are switched on, some only watch and reckon until they are proven. Nothing here changes the game's own files.

## Two parts, two names

| | What it is | Where |
|---|---|---|
| **Domesday** | The framework. A UE4SS Lua mod (`DomesdayBridge`) that gives features a plugin api (ticks, game events, per-save records, settings, commands, translations in 18 languages), plus a save and scenario editor that runs in the browser. | `game/DomesdayBridge/Scripts`, `src`, `web` |
| **Masterwork** | The collection. Every feature is one plugin built on Domesday. | `game/DomesdayBridge/plugins` |

They live in one repository while the plugin api is still changing week by week.

## What the collection covers

- **War on equal footing:** other lords earn coin only from what they hold, pay hired companies at the player's
  price and lose the ones they cannot pay (`fair_fight`); the player's army eats rations and goes hungry without them
  (`provisions`, still watch-only); a third way to claim a region, by the sword (`claims`); mercenary companies with
  a life of their own (`companies`).
- **The retinue:** experience, skills, training and service records (`retinue_skills`, `retinue_ui`, `training`,
  `service_record`).
- **Village life:** choice events and tales (`events`, `tales`), a chronicle and journal of the settlement
  (`chronicle`, `journal`), villagers with quirks (`quirks`, `villager`), stewardship and windfalls.
- **Land and beasts:** farmhouse fields, foresters, herds that wander and grow, animal handling, breeding.
- **Weather:** storms and their pace (`weather`, `weather_pace`, `rainwatch`).
- **Lords and trade:** letters and deals with other lords (`diplomacy`), travelling traders (`traders`).
- **Repairs and comfort:** fixes to the game's own texts (`game_texts`), fewer piled-up messages (`popups`,
  `alerts`), a stand-in for the ALT key (`keys`), game speed that stays where it was set (`keep_speed`).

What each one does in play: [`game/PLAYER_GUIDE.md`](../game/PLAYER_GUIDE.md). The full catalogue with the state of
every feature: [`game/MASTER_FEATURES.md`](../game/MASTER_FEATURES.md).

## For people who want to read or build on it

- [`README_REPO.md`](../README_REPO.md): requirements, installing, the start-up window (draft).
- [`game/PLUGINS.md`](../game/PLUGINS.md): the plugin api.
- [`game/BRIDGE_GUIDE.md`](../game/BRIDGE_GUIDE.md): how to work on the mod, and the rules that keep the game from
  crashing.
- [`PLATFORM.md`](../PLATFORM.md): the framework's plan. [`REPO_LAYOUT.md`](../REPO_LAYOUT.md): what is in the
  repository and what is kept out, and why.
- [`THIRD_PARTY.md`](../THIRD_PARTY.md): UE4SS, which the mod runs in.

## What is not in this repository

- No game files, saves, map pictures or dumps of the game's data.
- No UE4SS binaries and no Oodle library.
- No built program: the editor is built on your own computer from `src` with the C# compiler that ships with Windows.

## Licence

MIT: see [`LICENSE`](../LICENSE). It covers this project's own code and texts. UE4SS has its own MIT licence (see
`THIRD_PARTY.md`); nothing of the game is included.

Manor Lords belongs to Slavic Magic and Hooded Horse. This project is not affiliated with them.
