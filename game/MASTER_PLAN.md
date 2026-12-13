# The Domesday mod: where it stands

Rewritten 2026-11-30 after the end-to-end polish pass; brought up to date 2026-12-01 (weather, villager card, travelling companies, the first-message sweep, the editor's own save decoder, start-up window and installer). Everything is done at runtime by the DomesdayBridge Lua mod (UE4SS); no game file is changed. For what each feature does in play, see `PLAYER_GUIDE.md`. For how to work on the mod safely, see `BRIDGE_GUIDE.md`.

## Principles

1. **Finish what the game hints at.** Use the game's own fields, screens and data wherever they exist.
2. **Modest and capped.** No effect larger than about +30%, most around 5-10%.
3. **Never stack, always restore.** Every effect is re-derived from the game's own numbers; anything the game forgets on load is recorded by the mod and put back.
4. **One module per feature**, switchable, each with a status command, so a broken one can be turned off alone.
5. **Hidden beats hollow.** A building or button that can be used but does nothing stays hidden.
6. **Never crash the player's game.** One never-run kind of write per test, announced in the log first, and only after the player has saved and agreed (see the crash rules in `BRIDGE_GUIDE.md`).

## What is built

| Area | Module | State |
|---|---|---|
| Core | `main.lua`, `commands.lua` | Tick loop, remote Lua, settings, module loader, retinue experience ledger, shared stat modifiers, records that follow the save |
| Keys | `mod_keys` | B stands in for ALT; confirmed by the player, also after a restart |
| Messages | `mod_popups` | Royal tax message given words and rationed; one "A New Message" scroll with the count; since 2026-12-01 a sweep every tick also catches the first message of a game run |
| Workers | `mod_workshop_expertise` | Five ranks per trade, panel and People-tab display; live |
| Villagers | `mod_villager` | A card for a villager (magnifying glass click or Ctrl+K), the game's camera follow, a "Stop following <name>" game button at the bottom centre; a life journal for every person. Journal live; card, follow and button off on a fresh install (on in the developer's settings), no Mod page card, no compat contract |
| Land | `mod_farm_fields`, `mod_stewardship`, `mod_animal_handling` | Own fields per farmhouse, resting herds and ponds, ox-driving skill; live |
| Weather | `mod_weather` | Off / Harsh / Brutal / Extreme; seven calamities, years of wrath, omens, tolls naming the dead, aftermath events and lords' letters. On at Harsh by default. Every lever has passed its own single test step (`weather_step`, 2026-11-30 and 2026-12-01, `data\weather_proven.lua`); SHELTER is switched off. In play only one calamity has raged: a Harsh severity-1 deluge, days 692-697 of the Foothills game (spoilage and work paused). Brutal, Extreme, severity 2-3, a toll that burns, demolishes or kills, a chained calamity, a year of wrath and the aftermath events and letters have never run end to end. **Storm trial 2026-12-01 (Extreme, Foothills):** a severity-3 thunderstorm (7 strikes, the sheep farm burned, Katherina killed) chained into hail; hail run six times while its look was rebuilt: the sky's present state written, not only its targets (SKY_NOW), the day darkened through the sun's `globalExposure` (DARK), a faint fog (GLOOM), gusting wind, people out of doors sent home (SHELTER, on by default from severity 2), young crops shredded by great hail, and the mod's own hailstones (`weather_hail.lua`: physics stones with CCD, a runtime no-bounce material, terminal speed, wind drift; plus the game's snow emitter run 8x fast for the falling mass; the ground whitened and melted after). A severity-3 deluge chained from the hail ran to its end on day 1073 (the lowest wheat field lost, 12 grain and flour spoiled, the stores damp, people sent home). The hail's instanced lying layer crashed the game twice in storms (12:00, 12:09) and is off; the core's check budget starved seven features after a restart (fixed, with a watchdog). Then a severity-3 great frost (54 firewood, Angnes frozen) and, on the safe setup with the task loop quiet, a severity-3 great gale (roofs of the goods stall and tavern down, 32 windfall firewood, no crash). The gale looks only "moderately windy": the foliage sways by `BuildingsMPC.windLevel`, which the game rewrites every frame from a wind capped at 1.0 (`research\storm_levers.md`). The real gale followed: the trees' `windLevel` written every frame from the camera pawn's tick (lean ~1.5, gusts, faster sway), approved in play, scaled into every storm (`REAL_GALE`). A severity-3 drought forced into January kept the game's winter snow falling; fixed (a drought holds no snow; `weather_soon` keeps a kind to its months unless `anySeason`); it burned two houses. **All seven kinds have now run in play.** An aftermath village event ("After the storm", day 1083) was seen and answered. No lord has written after a calamity: by design only a friend (5+) or an enemy (-20 or less) writes, and both neighbours stand at 0 |
| Retinue | `mod_quirks`, `mod_training`, `mod_service_record`, `mod_retinue_skills`, `mod_retinue_ui` | Quirk effects, training, service records, four-tier skill tree on the game's own screen; live |
| Lords | `mod_diplomacy` | Lords answer letters and write first; 14 topics, 15 answers, good name, loans, oaths, kin; letters after a calamity; live |
| Events | `mod_events` | 32 village events with two answers each, plus 5 that follow a calamity, raised through the game's own quest director; also the weather's news lane; live |
| Companies | `mod_companies` | The month's mercenary offer watched and remembered per company (visits, hires, pay, fights, losses, other lords): regard. Messages, trade, camp followers and camp life are written but off (`BUILD_ROWS`, `RAISE`), never raised in play |
| Reports | `mod_buildings_wip`, `mod_frontier` | Unfinished buildings, armour, policies, hidden skills. `mod_frontier` only reports. `mod_buildings_wip` would also show a hidden building in the build menu once nothing is missing from it; in 0.8.117 none qualifies, so that path is dormant |
| Editor | `editor\web\mod.js`, `editor\web\modcatalog.js` | The Mod page: a card per feature (18; none yet for `villager`, `editor`, `compat`), live reports (weather, companies and villager only under "Other reports from the mod") |
| Editor start | `mod_editor`, `editor\with-game\editor-launcher.ps1`, `whats-in.txt`, `editor-with-game.ps1` | Once per game run a Windows Forms start-up window: what the mod adds, a countdown of 15, 12, 10, 8, then 6 s; Close / Open editor / Don't start the editor; then the hidden watcher runs the editor until the game closes. Waits for `editor_location.txt` (since 2026-12-13 written by the editor's switch "Start with the game", not by the installer) |
| Installer | `game\installer\install.ps1`, `Install.cmd`, `game\installer\make-release.ps1` | Finds the game, puts in the bundled tested UE4SS 4.0.0 (`30afe5ff`) if missing, installs and switches on the mod. Since 2026-12-13 the mod only; with the temporary switch `-WithEditor` it still builds `Domesday.exe` on the player's PC with Windows' own `csc.exe`, checks Windows lets it run, writes `editor_location.txt` |
| Save codec | `editor\src\Kraken.cs`, `editor\src\Oodle.cs` | A clean-room managed Kraken decoder: saves open with no Oodle DLL. With a DLL found it is still used; without, saves are written as stored (uncompressed) Kraken blocks for the game to recompress |

## The polish pass of 2026-11-30

Seven independent reviews (editor, core, land, workshops, retinue, letters and events, Mod page and guide), then fixes. The ones that changed behaviour:

- **Letters.** The answers to a matter a lord opens were never offered on the letter screen; they are now gated by relation tags (`dd_open_*`), checked live. A surety comes back when the oath has run. Buying and selling a voice at court can no longer make silver. War: nothing sworn, debts not counted. A failed answer returns what was sent with the letter.
- **Events.** Goods used two leftover item numbers (147 Meat, 8 Woolen Clothes) and put granary goods into storehouses; items are now checked against the game's item table. Goods go to a finished store of the event's own region. An answer that can no longer be paid for does nothing and says so. Retinue experience goes through the core's ledger.
- **Records.** A save made while a load is still being matched is refused. On a game's first day only the save's own copy counts. "Nearest copy" needs 30 people in common or a copy from within a month. The editor's experience values are taken only by the save they were written for, once.
- **Shared.** `Bridge.playerPawn()` replaces the controller's pawn in four modules (they lost the settlement while the player walked about as a villager). Crafts were not counted at top game speed. Chess masters no longer all appear on one day.

## Known gaps

- **Breaking not yet seen in a real rout.** Morale read 1.00 in every recorded battle, so breaking now reads the squad's own fleeing state (the game's `Control` = Fleeing). It has not been checked in a real rout yet; until it has, the service record keeps its battle readings (D-05).
- **Namesakes.** The retinue ledger and some screen lines go by first name; two men of one name can be mixed up after a load.
- **Two regions.** The People-tab rank word is keyed by family number alone.
- **First message of a session.** Fixed in the code on 2026-12-01 (a sweep each tick); not yet seen catching one in play.
- **Weather proven lever by lever, not as a whole.** Each lever worked once on its own test step; no severe calamity has used them together (several fires, deaths and collapses in one storm, under the caps), and the Extreme level has never been played. SHELTER is switched off. Two of the first nine "proven" readings were inconclusive (DROUGHT wrote the flag with its own value; after COLLAPSE the building object was still there). `weather_proven.lua` is per installation, so a fresh install starts with only PAUSE, PACE and WINDFALL: every calamity then waits for the game's own weather and does little.
- **Weather needs the village events.** Omens and tolls are shown only through the village events' news lane, and a fresh install has "Add the events to the game" and "Events happen" off, while the weather itself is on at Harsh: on a fresh install the weather comes unannounced.
- **Villager module.** No Mod page card (its switches are raw names under "All settings"), no block in "In the game right now", no compat contract. Voice and the floating line (`VOICE_ENABLED`, `SAY_ENABLED`) are not stepped. The journal has no page.
- **Companies.** Watch-only. The messages, the follower and camp events, the trade and the rebate have only been run in the `companies_dry` sandbox; `take_goods` and the other native levers are untested.
- **Mod page blocks.** Weather, companies, villager and the start-up window report only raw, under "Other reports from the mod".
- **Saves written without the Oodle DLL** are stored blocks; the game has not yet been seen loading one and saving it again.
- **Editor server.** Done and built in (2026-12-01): atomic save writes (temp file in the same folder, then swapped in; rolled back on failure), a lock and a 60 s cap around game calls (game calls run off the main thread, so the page stays responsive), the inbox mutex shared with `game.ps1` (no request is deleted any more), the "Install the mod" button runs `game\installer\install.ps1` (so `modules.txt` and `editor_location.txt` come along), a server-side guard against losing unsaved edits (409 unless the page sends `discard`), and UTF-8 query strings. Still open: export writes the new name into the open save before its self-check.

## What only play can confirm

1. Save, quit to desktop, start, load, with letters and events in the save: do the paragraphs and a waiting event survive?
2. The notes under the new letter paragraphs, and how the "You have ..." line of an event reads on screen.
3. Whether lords themselves respect an oath of peace.
4. Harvest under own fields; a real battle for the retinue numbers.
5. A real calamity from omen to aftermath: the omen, arrival and toll messages on screen, the sky held, outdoor work paused and woken, the pace put back, a death named in the toll and the log, the aftermath events, the lords' letters, and the next calamity planned. A year of wrath announced. The game's Weather Events raised at brutal and put back.
6. The weather's remaining test steps (FIRE, CROPS, DEMOLISH on a throwaway save; STORES, SHELTER after a save), and what the game itself does with a drought the mod sets.
7. The villager card after the 2026-12-01 changes: the bottom-centre "Stop following" button's look and click, the card's size after the re-fit, the card closing when the camera is moved.
8. The Royal Tax message caught by the sweep when it is the first message of a game run.
9. The start-up window opening with the game once the installer has been run, the countdown steps (15, 12, 10, 8, 6), and the editor stopping with the game.
10. A save written by the editor without the Oodle DLL (stored blocks) loaded by the game and saved again.
11. Travelling companies with "Companies send word" on: an arrival, a trade, a camp follower, a warning, a departure.

## Ideas not started

Militia experience; approval as a stake in village events; royal requests from the Crown; the policies locked in early access; alliances and vassalage; hidden squad orders.

## Out of scope

- Anything needing new art, models or animation.
- Anything inside compiled game code that Lua cannot reach.
- Changes to the encrypted game files.
