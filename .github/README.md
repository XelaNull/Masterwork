# Masterwork

**Manor Lords, finished.** A large mod that fills in what early access left open: people who get better at their
trade, a retinue worth keeping alive, lords who answer their letters and fight by your rules, village events, weather
that can ruin a harvest, and dozens of repairs to things the game leaves half done.

![The retinue screen with the mod's skill tree, a retainer's rank, experience and service record](../docs/images/retinue-screen.jpg)

*The game's own retinue screen, with what the mod adds: a rank and experience bar, a four-tier skill tree, and each
retainer's record (days served, battles survived, comrades lost, and what his quirk does).*

In a medieval guild a journeyman became a master by handing in one finished piece that proved the craft: the
masterwork. That is the aim here.

> **Status: work in progress, no release yet.** Features are built and tested one at a time in a live game. Some are
> switched on, some only watch and reckon until they are proven. Nothing here changes the game's own files, and the
> mod's records travel with each save.

## What you get

Everything shows up inside the game's own screens: no extra windows, no pop-up cards unless you ask for them.

### People who learn their trade

<img src="../docs/images/farmhouse-panel.jpg" alt="A farmhouse panel whose title line reads Novice 14 of 100" width="415" align="right">

Every villager earns experience in the trade they work at and rises through five ranks, from Novice to Master. The
skill belongs to the person: it moves with them, and a child who takes up a parent's trade starts with a share of it.

- A building's title line shows its crew's rank and progress ("Novice 14 of 100").
- The People tab shows each worker's rank and what the next rank brings.
- Ox driving is its own skill: a practised driver ploughs faster.
- Farmhouses can be told to work only the fields you pick.
- Hunting camps and fishing huts rest when the herd or pond runs low, and go back to work when it has recovered.

<br clear="right">

### A retinue worth keeping alive

The game gives retainers experience in battle, then neither saves it nor uses it. The mod does both.

- Experience becomes a bonus in the fight, and a rank: Recruit, Seasoned, Hardened, Champion.
- A skill tree of four tiers opens as the retinue's shared expertise grows. One skill a tier, your choice.
- Training grows while the retinue is stood down, faster while rallied.
- Thirty of the game's 53 quirks now do something. A berserker hits harder and guards worse.
- Every retainer has a service record, and long service can change the man.

### Lords who play by your rules

- **They answer.** In the game the other lords never read their letters. Here they reply within days, by their
  character and by what has passed between you. The letter screen gains new paragraphs: gifts, feasts, loans, oaths of peace,
  apologies. Its empty "Current relations" line shows where you stand.
- **They pay.** Other lords earn coin only from what they hold, pay hired companies at your price, and lose the ones
  they cannot pay.
- **They eat.** Armies need rations: one food for every twenty men, every day. Squads that go without grow weak, then
  go home. The same numbers bind both sides.
- **A third way to claim a region:** by the sword.

### A village with a life of its own

- **Events** every month or two: a pedlar at the gate, pilgrims, a poacher, wolves, a pot of old coin. Each is a
  choice with a cost, shown as one of the game's own event messages.
- **A chronicle and a life journal** that write down what happened to the settlement and to each person in it.
- **A villager's card:** pick the magnifying glass, click a person, and follow them through their day.
- **A rescue** for the town that lost its last logging camp and cannot afford another.

### Weather that matters

Seven calamities, each in its season, each with a warning a day or more ahead that says what to prepare:

| | |
|---|---|
| **A great thunderstorm** | Lightning that can set a building on fire |
| **Hail** | Flattens standing crops; a harvest already in is safe |
| **A great gale** | Blows down the scaffolding of unfinished buildings |
| **The deluge** | Mud in the lanes, soaked grain, food that spoils |
| **Drought and wildfire** | Withered crops, shrinking ponds, dry thatch |
| **The great frost** | Firewood burns fast |
| **A late frost** | Kills young shoots on fields sown early |

On the harder settings a whole year can turn against you. Losses are capped, and you choose the level.

### Repairs and comfort

- Fixes to texts and screens the game left unfinished.
- Fewer piled-up messages.
- Game speed that stays where you set it.
- A stand-in for the ALT key, for keyboards without one.
- Texts in 18 languages.

What each feature does in play, with every setting: [`game/PLAYER_GUIDE.md`](../game/PLAYER_GUIDE.md). The state of
every feature, proven or not: [`game/MASTER_FEATURES.md`](../game/MASTER_FEATURES.md).

## What you need

- Manor Lords on Windows (Steam), version 0.8.117.
- [UE4SS](https://github.com/UE4SS-RE/RE-UE4SS) 4.0.0, the script loader the mod runs in.

Installing is described in [`README_REPO.md`](../README_REPO.md) (draft). There is no packaged download yet.

## How it is built

| | What it is | Where |
|---|---|---|
| **Domesday** | The framework. A UE4SS Lua mod (`DomesdayBridge`) that gives every feature the same plugin api: timers on the game thread, game events, records kept per save, settings, commands, translations. Plus a save and scenario editor that runs in the browser. | `game/DomesdayBridge/Scripts`, `src`, `web` |
| **Masterwork** | The collection: 37 plugins, one feature each, built on Domesday. | `game/DomesdayBridge/plugins` |

A plugin is one Lua file that returns a table: its name, its settings, and a `start(api)` function. A changed plugin is
reloaded in the running game within half a minute.

- [`game/PLUGINS.md`](../game/PLUGINS.md): the plugin api, with a sample plugin.
- [`game/BRIDGE_GUIDE.md`](../game/BRIDGE_GUIDE.md): how to work on the mod, and the rules that keep the game from
  crashing.
- [`PLATFORM.md`](../PLATFORM.md): the framework's plan. [`REPO_LAYOUT.md`](../REPO_LAYOUT.md): what is in the
  repository and what is kept out, and why.
- [`THIRD_PARTY.md`](../THIRD_PARTY.md): UE4SS.

## What is not in this repository

- No game files, saves, map data or dumps of the game's data. The pictures on this page are screenshots of the mod
  running in the game.
- No UE4SS binaries and no Oodle library.
- No built program: the editor is built on your own computer from `src` with the C# compiler that ships with Windows.

## Licence

MIT: see [`LICENSE`](../LICENSE). It covers this project's own code and texts. UE4SS has its own MIT licence (see
`THIRD_PARTY.md`); nothing of the game is included.

Manor Lords belongs to Slavic Magic and Hooded Horse. This project is not affiliated with them.
