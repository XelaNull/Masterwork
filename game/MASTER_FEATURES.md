# The Domesday mod: master feature catalogue

What the mod adds to Manor Lords **v0.8.117** (Unreal Engine 5.5, UE4SS 4.0). Only features beyond the vanilla game are listed. Written 2026-11-30 and brought up to date 2026-12-01 from the Lua source in `game\DomesdayBridge\Scripts\` (`commands.lua`, `main.lua`, the `mod_*.lua` files named in `modules.txt`), the editor's Mod page (`editor\web\mod.js`, `editor\web\modcatalog.js`), the editor's source (`editor\src\*.cs`) and the tools (`game\tools\`, `editor\with-game\`, `game\installer\install.ps1`). Where `PLAYER_GUIDE.md` and the code disagree, this file follows the code.

Companion documents: `PLAYER_GUIDE.md` (for players), `MASTER_PLAN.md` (status), `BRIDGE_GUIDE.md` (technical).

**How to read it**
- **Settings** are the names the Mod page shows (`modcatalog.js`). A setting in the module's CONFIG that has no catalogue entry appears under "All settings" with its raw name.
- **Status** is one of: *live, confirmed in play*; *live, unconfirmed*; *report only*; *being added*.
- **Fragility** is how likely a game update is to break the feature, and what exactly it relies on. It is rated High, Medium or Low.

Added or changed on 2026-11-30 and 2026-12-01:
1. The letter screen's "Current relations" row; the "A New Message" count; silence has a cost; breaking read from the squad's own fleeing state; the compatibility check (all live).
2. Extreme weather (section 17): live in the code, on at Harsh on a fresh install. No calamity has raged in play yet; nine of its levers passed their test steps on 2026-11-30.
3. The villager's card, the camera follow and the "Stop following" button, and the life journal (section 18). The journal is live. The card, the follow and the button are switched on in the developer's settings and were used in play on 2026-11-30 and 2026-12-01; they are off on a fresh install.
4. Travelling companies (section 19): watching and remembering only. The messages are written but switched off.
5. The Royal Tax message is now also caught when it is the first message of a game run (section 3).
6. Village events after a calamity, and lords' letters after one (sections 13, 14).
7. The editor: its own save decoder, the start-up window and the installer (section 16). The start-up window waits for the installer to be run.

Added or changed on 2026-12-13:
1. A fair fight (section 21): the baron's own army can be priced as the player's, land without a village earns him nothing, his purse can be counted again by that rule, and a company he cannot pay goes home squad by squad again. All four are in force.
2. Eleven new plugins and seven additions to existing ones (section 22): built and tested at the desk, every switch false. None of them does anything in play until its watched test has passed. Sections 14, 15, 17 and 19 each have a "Being added" row that points there.

---

## 1. Core: settings, module loader, records that follow the save

| | |
|---|---|
| **Vanilla** | Nothing a mod sets at runtime is saved by the game, so experience, records and choices would be lost on every load. There is no in-game way to tune a mod. |
| **With the mod** | **Loop.** A Lua core runs in the game: a tick every 250 ms, and the feature modules every 3 s. Each module is loaded from `modules.txt`, can be switched off on its own and is reloaded when its file changes. Errors go to `io\mod_errors.txt`. |
| | **Settings.** These are kept in `data\settings.lua`. A saved value is used only when its type matches the default. Ranges are not checked by the core; each module clamps its own. |
| | **Records that follow the save.** On every save, autosaves included, the core stores a copy of each module's declared record files in `data\saves\<slot>.lua`. On a load it puts the matching copy back. A copy matches when it is for the same map, the day is within 1, and at least 40% of the smaller town's people (`workerFamilyID\|name`) appear in both. Failing that, the core uses: (1) the nearest copy of the same town, which also needs 30 people in common or to be within 30 days; (2) the legacy copy; (3) no records at all, for a new town. A new game's first day uses only its own copy. The records in use before a load are parked first (6 rotating copies). A save made while a load is still being matched is not recorded. A world with no people or calendar is given up on after 5 minutes. Copies of deleted saves are forgotten. |
| | Record files that follow the save: `retinue_ledger`, `workshop_expertise`, `farm_fields`, `animal_handling`, `stewardship`, `quirks`, `training`, `service_record`, `retinue_skills`, `diplomacy`, `events`, `popups`, `villager`, `weather`, `companies` (each `.lua`). These do not follow the save: `diplomacy_lines.lua`, `weather_proven.lua` (which weather levers passed their test: a fact about the game, kept for the whole installation), `weather_runtime.lua` (the item table's own spoilage rates while the weather has them raised) and `editor_starts.lua` (the start-up window's count). |
| | **Stat modifiers.** One shared applier writes a retainer's `att`, `def`, `block`, `charge`, `rangedAtt` and `armorPierce`. It sums every source (experience, quirks, training, skills), caps the total at −50% / +100% per stat, and never stacks: it remembers what it added and re-derives from the game's own value. |
| **Compatibility check** | If a game update removes something a feature relies on (a class, function, widget, field, enum value, table row or list shape), the feature is switched off and the reason is reported on the Mod page ("Game updates") and in `io\compat_log.txt`. Contracts live in `compat.lua`; checked once per game run (and again after a load for anything pending), within 10 ms per pass. A tick that fails 5 times in a row pauses its feature. The game version and Steam build are logged, and a change is noted. All 17 contracts of 2026-11-30 passed on 0.8.117 (build 26185246). There are now 19 (`weather` and `companies` added); `villager` and `editor` have none. |
| **Where you see it** | Mod page, "Records and saves" block: game loaded now, its records, last save recorded, and a table of saves with records. The log is `data\saves\log.txt`. |
| **Settings** | None. |
| **Status** | Live, confirmed in play for save, quit and reload of the same save. Loading an older save has had less testing. |
| **Fragility** | **Medium.** It relies on these: |
| | - the native hook `/Script/ManorLords.PawnCPP:requestSaveFile(SlotName, saveName)` |
| | - the player pawn class `MyPawnCPP_BP3_C`, whose full name must contain `PersistentLevel` |
| | - `GameInstance.savefileToLoad` |
| | - `TemporalComponent.daysTotal`, `day` and `Year` |
| | - `VAMP_DefaultUnit_C` with `workerFamilyID` and `DisplayName` |
| | - `BP_Region_C.retinueSquadID` with `SquadComponent:GetSquad().unitArr` |
| | - the save folder layout (`rtsSettings.sav`, `autosave`, `quicksave`, `saveGame_N`) |
| | Symptom if it breaks: records stop following saves. Every save then shows the same experience, skills and fields, or a loaded game starts with none. "Records and saves" shows no new entries. |

## 2. Keys: a stand-in for ALT

| | |
|---|---|
| **Vanilla** | Removing a road needs ALT. ALT is not on the Controls page and cannot be rebound. |
| **With the mod** | A second key (default **B**) is bound to the game's own `Alt` action and `AltAxis` axis, so holding it is holding ALT everywhere. The binding exists only in the running game and is re-applied on every start and every load. A key the game already binds, a modifier key, or ALT itself is refused, and B is used instead. The mod checks itself: whenever the key is down, the pawn's `alt_pressed_b` must be true. Otherwise it repairs the binding, up to 5 times per run. |
| **Where you see it** | In play. The Mod page's "Keyboard" block shows the key, whether it is bound, and how often it was seen counting as ALT. |
| **Settings** | "A key for ALT" switch; "Key that counts as ALT". In the game's own Settings tab since 2026-12-13: "The key that stands in for ALT", a row of six keys the game has no use for (B, N, J, L, Y, Caps Lock). |
| **Status** | Live, confirmed in play (also after a restart). |
| **Fragility** | **Low.** It relies on: |
| | - `/Script/Engine.Default__InputSettings` (`ActionMappings`, `AxisMappings`, `AddActionMapping`, `AddAxisMapping`, `ForceRebuildKeymaps`; the struct field spelled `scale`) |
| | - the action and axis names `Alt` and `AltAxis` |
| | - `InputMappingManager:InitializePlayerInputOverridesStatic` |
| | - pawn fields `alt_pressed_b` and `roadRemoveMode` |
| | - `Default__KismetInputLibrary` |
| | Symptom: holding B no longer removes roads; the Keyboard block shows "seen held but not counted". |

## 3. Messages and pop-ups

| | |
|---|---|
| **Vanilla** | "Royal Tax increased" is an empty black box that returns every time the tax rises. Other pictureless messages also show a black box. When several "A New Message" scrolls stack in the screen corner, their numbers are drawn on top of each other. |
| **With the mod** | **Royal tax message.** It gets words: "The Crown has reassessed your lands. It now expects N from your treasury…". N is `predictedRoyalTaxes`, read from the first `MyPawnCPP_BP3_C` that has a value; nothing checks that it is the player's own pawn. Without that value the text has no amount. The message is shown at most once in **180** game days per map. In between it is accepted automatically. If the day goes backwards (an older save is loaded), it is shown again. |
| | **Empty pictures.** A message whose type is not a row of `DT_Popups` (that table has `cold` and `hunger`) has its picture collapsed. |
| | **New Message count.** Only one of the corner scrolls shows a number, and that number is the count. The scroll of a village event (or, once they send word, a company message) that no longer waits for an answer is put away. |
| | **The first message of a game run.** The `Construct` hook can attach only once the game has loaded the pop-up class, so the first message of a run used to stay an empty box. Now every module tick (3 s) also sweeps the live `popupMessageWidget_C` widgets (in `/Engine/Transient`, visible, not closing) and handles any it has not handled in the last 20 s, so the first one is caught at worst a few seconds late. The hook and the sweep share one list, so no message is handled twice. |
| **Where you see it** | In play. The Mod page has a "Royal tax message" block; its raw report counts `popupsCaughtBySweep`. |
| **Settings** | "Messages" switch; "Write the message"; "Show it at most once in" (days); "Never show it"; "Remove empty pictures"; "One message scroll, with the count". |
| **Status** | The royal tax message and empty pictures are live, confirmed in play. The New Message count is live; seen working with one scroll waiting, a pile of three or more not yet seen in play. The sweep for the first message is live and not yet seen catching a first message in play. |
| **Fragility** | **Medium.** It relies on: |
| | - the hook `/Game/UI/Elements/popupMessageWidget.popupMessageWidget_C:Construct`, and for the sweep `FindAllOf("popupMessageWidget_C")` with the widgets' outer `/Engine/Transient`, `IsVisible` and `closing` |
| | - widget fields `messageType` (matched by the words "royal" and "tax"), `messageTxt`, `graphic` and `closing` |
| | - the auto-generated accept event `BndEvt__popupMessageWidget_Button_Accept_K2Node_ComponentBoundEvent_0_OnButtonReleasedEvent__DelegateSignature`, which is very likely to be renamed if the widget is edited |
| | - the `DT_Popups` row names |
| | - `predictedRoyalTaxes` |
| | - for the New Message count: `MainUICPP_C.questMsg_Grid`, its `questMessageElaborate_C` children (`numMsgs_txt`, `Quest.Name`, `RenderOpacity`), and hooks on `/Game/UI/Elements/questMessageElaborate.questMessageElaborate_C:Construct` and its auto-generated `BndEvt__scrollButton_K2Node_ComponentBoundEvent_0_OnButtonReleasedEvent__DelegateSignature` |
| | Symptoms: the tax message returns empty, or is never dismissed; if `DT_Popups` is not found, every pop-up loses its picture, including cold and hunger; corner numbers overlap again. |

## 4. Worker experience (workshop expertise)

| | |
|---|---|
| **Vanilla** | A building has one expertise number (0-500, +5 per craft). People have no skill of their own, and there is no item quality. |
| **With the mod** | Every person earns points per trade and keeps them when moving to another workplace of the same trade. Points stop at **500**. The ranks and their effects: |

| Rank | Points | Crafting workshops (Labor Speed pts) | Other workplaces (walk) | Yard produce | Inputs back (per unit made) |
|---|---|---|---|---|---|
| Novice | 0 | 0 | 0 | 0 | 0 |
| Apprentice | 100 | +3 | +3% | +5% | 0.04 |
| Journeyman | 200 | +6 | +6% | +10% | 0.08 |
| Expert | 300 | +10 | +9% | +15% | 0.12 |
| Master | 400 | +14 | +12% | +20% | 0.16 |

**Earning**
- Work time pays 0.37 points × "Pace of learning" per full game day spent on a work task. About 40% of a day is work, so roughly 0.15 a calendar day: about 1.8 years per rank. Storehouse and granary hands measured 0.27 a day, about a year per rank.
- A finished craft pays 0.25 × 1.0, 1.4 (two or more inputs) or 1.6 (arms and armour), capped at 5 points per workplace per scan.
- Anyone living on a yard plot (garden, orchard, animals, hives) earns 0.15 a day without having to work.
- A son or daughter starting a parent's trade begins at 20% of the better parent's points (at most 100). This happens once per trade and is not scaled by the pace.

**Effects**
- **Crafting workshops** (the building's game expertise is above 0, i.e. it has finished at least one craft). Each worker's *own* rank cuts work strokes by pts/(Labor Speed + pts), capped at 15%: a master at 100 does about 12% fewer strokes. The cut stops by itself if the game turns out to read the raised figure. A workshop that has not finished a craft yet gets the walking bonus instead.
- **Other workplaces.** Walking speed is raised by the worker's own rank, only while on a work task.
- **Household workshops.** Inputs are given back at the rates in the table, averaged over the plot's people. Masters add 0.05 extra items per unit made, averaged over all people. Yard produce is averaged over all living family members, children included. Thrift, extra items and yard produce are each capped at 20%, and gifts at 2 per plot per scan.

| | |
|---|---|
| **Where you see it** | - **Building panel**, after the region name: "… \| Journeyman 245/300, 3 people". ", N people" appears only when there is more than one; a master shows "/500". |
| | - **Labor Speed and Efficiency figures** include the bonus. Efficiency covers yard and extra items, not inputs given back. |
| | - **Pop-ups** get "Rank" rows: Crafting Speed or Walking pace; Produce, Extra items, Inputs given back. |
| | - **People tab.** The family line reads "<Rank> <job>". Each name shows time in the trade ("new", "N mo", "N yr M mo"). A summary row shows "<Rank> (avg of N)". |
| | - **Mod page**, "Workers" block. |
| **Settings** | "People earn experience"; "Pace of learning"; "Points for a full day of work"; "Points for a finished craft"; "Goods made from two or more inputs"; "Arms and armour"; "Points a day for yard trades"; "Head start in a parent's trade"; "Largest head start"; "Faster crafting"; "Most work taken off a craft"; "Faster walking at work"; "Limit on faster walking"; "Inputs given back"; "Extra items from masters"; "How many extra items"; "More yard produce"; "Limit on household benefits"; "Show the rank under the building's name"; "Show ranks on the People tab"; "Add the bonus to the game's figures"; "Explain the bonus in the pop-ups". |
| **Status** | Live, confirmed in play: earning, the panel, the People tab and walking speed were checked live. Whether the game itself reads the raised Labor Speed figure is unproven; the module measures it at runtime. |
| **Fragility** | **High for the display, Medium-High for the effects.** |
| | **Hooks:** |
| | - `/Game/ManorLords/UI/Widgets/Widgets_Inventory/Inventory.Inventory_C:InitFromBuilding` and `:UpdateInventory` |
| | - `.../Production/ActiveProductionModifiersTooltip..._C:UpdateProductionModifiers` and `.../ActiveYieldModifiersTooltip..._C:UpdateYieldModifiers` |
| | - `.../W_InventoryTab_People.W_InventoryTab_People_C:RebuildPeopleList` |
| | - `/Game/UI/Inventory/Lists/FamilyEntry.FamilyEntry_C:Update` |
| | - native post-hooks overriding the results of `/Script/ManorLords.SMBuildingMaster:GetTotalProductivityValueInPercents` and `:GetSummedYieldModifierValue` |
| | **Widgets:** |
| | - `YieldModifierEntryWidget_C`, built with `InitEntry(FName "Maintenance", icon, FName "Double", FName "CraftingSpeed", value, true)`, with inner `TextBlock_16` |
| | - `regionName`, `NoModifiersEntry`, `PeopleList_VB`, `PeopleSection_VB`, `JobText`, `EditableName` (in a `HorizontalBox`) and `TaskText` |
| | - icons `/Game/ManorLords/UI/Icons/Flat/{mallet2d,walk,ui_icon_yield,ui_icon_efficiency,cog}` |
| | **Data:** |
| | - `ETaskType` numbers: 25 = crafting, plus the walk list {3,4,5,6,7,10,11,12,18,20,22,23,25,27,28,29,31,33,40,42,46,47,48,56,57,58,60,61,62,63,65,66,67} |
| | - unit fields `Tasks`, `repetitions`, `targetRepetitions` (written), `Speed` (written), `assignedUnitRole` |
| | - `ProductionTrackerComponent.getGoodsProducedOver` |
| | - `ExpertiseComponent:GetExpertise()` |
| | - `addToInventory` |
| | - `DT_Items` fields `Resources` and `craftingOutput`; `buildingStats` `isWork` |
| | - extension type numbers (8 garden, 12 orchard, 14 hives, …) |
| | **Symptoms:** the rank line, pop-up rows or People-tab labels vanish, or figures are not raised. If the task numbers shift, the walking bonus and earning go to the wrong activities, or nobody earns. |

## 5. Farmhouse fields (own fields)

| | |
|---|---|
| **Vanilla** | A farmhouse works every field inside its circular work area. Specific fields cannot be assigned. |
| **With the mod** | **Picking fields.** Place the work area with a radius of **30 m** or less on a field (4 m slack outside its edge counts) and that field joins the farmhouse's own list; doing it again takes it off. The first pick also keeps the fields whose middles were inside the previous area, if that area was limited. Once a farmhouse has own fields, a larger area makes exactly the fields whose middles it holds its list. Removing the last own field brings the old area back. Reset forgets the list. A pick is noticed within one tick (3 s). |
| | **Working them.** The mod keeps the circle on own fields only, with a 2 m margin, staying 2 m clear of other fields' middles. Own fields that cannot share one circle are worked in turn: harvest, then sowing, then plough-or-sow, then ploughing. The turn moves on when nobody has worked the current group for **2** days. |
| | **Safety valve.** If own fields need work and nobody has been on them for **3** days, the circle is widened to the fields' whole outline. After 3 more days the limit is lifted until the work is done. This applies only when the farmhouse is built, not paused and has families. |
| **Where you see it** | - Work-area row, second line: "Own fields: 3 of 9" (the second number is the player's fields in that region). |
| | - People tab row "Own fields": up to 4 fields as "oats 0.6", then "+N more". |
| | - Mod page, "Farmhouse fields" block. |
| **Settings** | "Farmhouse fields" switch; "Pick fields with a small work area"; "Largest area that counts as a pick"; "Slack around a field's edge"; "Show 'Own fields' on the farmhouse"; "Days before moving to the next fields"; "Days before the limit is eased". |
| **Status** | Live. Ploughing and sowing were confirmed in play (39 sightings inside the circle, none outside). Harvest is unconfirmed and assumed to follow the same rule; the safety valve covers it if it does not. |
| **Fragility** | **Medium.** It relies on: |
| | - building fields `workAreaLimited`, `workAreaCenter`, `workAreaRange` and `workAreaRangeSq` (written), and the calls `setWorkArea` and `resetWorkArea` |
| | - `MyRTSMultiEngineCPP_BP_C.fieldArr`, field `FieldPoints`, `GetFieldSizeInMorgen` and `unitCache_farmingTasks` |
| | - the field-activity numbers from `GetCurrentFieldActivityFilteredByCompletion` (1 plough, 2 sow, 3 harvest, 7 plough or sow) and the crop numbers from `getCropType` (1 wheat, 2 flax, 3 barley, 7 rye, 15 oats) |
| | - `buildingStats` with `job` 42 |
| | - the hook `.../W_InventoryTab_WorkArea.W_InventoryTab_WorkArea_C:updateWorkAreaLabel` (widget `WorkAreaText`), the People-tab hook, and the `YieldModifierEntryWidget_C` row |
| | Symptoms: a pick is not recognised; the farmhouse sticks on the wrong fields (the safety valve then lifts the limit); "Own fields" disappears. If the activity numbers shift, rotation and the safety valve misjudge which fields need work. |

## 6. Stewardship: the hunting and fishing reserve

| | |
|---|---|
| **Vanilla** | Every herd and pond has a reserve, the number on the limits tab of a hunting camp or fishing hut: nobody hunts or fishes below it. By default it is 90% of a herd and 70% of a pond, worked out when the game starts. The player can lower it to nothing, and a number made for a herd or pond of another size stays when the size changes. A herd at zero is gone for good. |
| **With the mod** | The mod keeps the game's own reserve sensible (version 3, 2026-12-13). Nobody is paused: hunters and fishers stop at the reserve by themselves, as the game has them do. |
| | - **Floor.** 60% of full for novices down to 50% for masters, in equal steps by rank (60 / 57.5 / 55 / 52.5 / 50%). The least practised staffed workplace of that kind in the region counts. The rank comes from worker experience, or from the building's expertise if that module is off. |
| | - **Least.** Never under 25% of full, nor under **8** animals in a herd. |
| | - **No reserve, or one below the floor:** raised to the floor. |
| | - **A stale reserve** (more than the full herd or pond, or the game's default for a size it no longer has): set to the game's own default for the present size. Lowered at once where it was too high; raised step by step where the stock is depleted. |
| | - **Anything else at or above the floor stands,** whoever set it. |
| | - **Two rows for one herd.** The game keeps the hunting reserve for meat and for pelts; hunters obey the meat row (watched in play). The mod writes the meat row and never lowers the pelts row. |
| | - **Young village, lean times, drought.** A young village on a poor start gets a gentler floor in its first year; the village events' "lean times" lower it for a while; a pond's reserve is left alone during a drought. |
| | At most one write for each region and kind in a game day. No animal or fish is ever added. |
| **Where you see it** | - The workplace's limits tab, as in the vanilla game. |
| | - People tab row "Herd" or "Pond", with the stock and the reserve ("Herd: 11 of 18 animals. Hunting stops at 11 (the game's reserve)"), and what the mod set or would set. This row needs worker experience with its People-tab display on. |
| | - Mod page, "Hunting and fishing" block. |
| **Settings** | "Sustainable hunting and fishing" switch; "Set the game's reserve automatically" (off: the mod only shows what it would set). |
| **Status** | Live, confirmed in play for hunting (2026-12-13: the read, the write, the limits tab, and a herd held at the written number). The fishing rows have been read, not yet watched at a pond. |
| **Fragility** | **Medium.** It relies on: |
| | - the region's `getCraftingConsumptionLimit`, `isCraftingConsumptionLimited`, `setCraftingConsumptionLimit` and `setCraftingConsumptionUnlimited`, with the item numbers 330 (small game), 9 (pelts), 30 (fish), 32 (eel) under the keys 318 (hunting limit) and 319 (fishing limit) |
| | - `getJobType()` (3 hunter, 66 fisher) and `numActiveWorkerFamilies` |
| | - `Resource_Fish_C` fields `amt`, `capacity` and `Region` |
| | - wildlife squads found by scanning `SquadComponent:IsValidSquad`, with `squadType` 5, `originRegion`, `maxSize` and `GetSquadUnitCount` |
| | Symptoms: the reserve is never set; the Herd/Pond row says the game's reserve could not be read. The game-update check switches the feature off when one of these names is gone. |

## 7. Animal handling: ox driving

| | |
|---|---|
| **Vanilla** | Ox ploughing has no driver skill. |
| **With the mod** | A person driving an ox at the plough earns one plough-day per game day seen driving (× "Pace of learning"). A novice's ox balks: in each 3-second tick it stops (`Speed` 0.05) with the level's chance. Experts and masters make the ox walk faster. |

| Level | Plough-days | Time lost to balking | Ox pace |
|---|---|---|---|
| Novice | 0 | 12% | – |
| Apprentice | 75 | 8% | – |
| Journeyman | 190 | 4% | – |
| Expert | 330 | 2% | +2% |
| Master | 500 | 0 | +5% |

| | |
|---|---|
| | Balking is capped at 30% and the faster pace at 15% whatever the settings say. A regular driver measured 76-84 plough-days in one spring; a master takes about 7 years. Hand ploughing (task 46), carting, timber hauling, soldiers and other lords' farms are not touched. |
| **Where you see it** | - People tab, after the time in the trade: "Apprentice ox driver". Nothing is shown before the first plough-day. |
| | - Mod page, "Ox driving" block: drivers, level, plough-days, next level, balks. |
| **Settings** | "Ox driving" switch; "Pace of learning"; balk share for Novice, Apprentice, Journeyman, Expert and Master; "Faster ploughing" for Expert and Master; "Plough-days needed for each level" for Apprentice, Journeyman, Expert and Master. |
| **Status** | Live, confirmed in play (calibrated on a real spring season). |
| **Fragility** | **Medium.** It relies on: |
| | - `ETaskType` 10 (ox ploughing) and the watched tasks {5,6,7,10,40,41,64} |
| | - farmhouse `bType` 69 |
| | - building fields `oxen` and `assignedFamilyIDs` |
| | - region `workerFamilies[].familyMembers` |
| | - unit fields `Tasks[1].targetUnit`, `currentUnitRole`, `assignedUnitRole` and `Speed` (written; the game's plough value is 15.625) |
| | - `TemporalComponent.masterPtr.gameSpeed` |
| | Symptoms: nobody earns plough-days, or, if the task numbers shift, balks and the faster pace land on other work. |

## 8. Retinue experience

| | |
|---|---|
| **Vanilla** | Retainers gain `combatExperience` in battle, but the game neither keeps it across a load nor uses it. |
| **With the mod** | The core keeps a ledger by name and puts the value back whenever the game resets it. Each battle gain is kept at "Experience kept from each battle" (default 100%). The bonus to attack and defence grows linearly from 0 at the starting **5** to **+30%** at **41**. A fallen man's value is removed from the ledger, but only if he was seen dead in that session. The editor can hand over values (`data\retinue_xp.lua`); they are taken once, for the save they name. Village events can grant experience. |
| **Where you see it** | Retinue screen (section 12); Mod page, "Retinue" block. |
| **Settings** | "Experience kept from each battle"; "Bonus at full experience"; "Experience for the full bonus". There is no master switch. |
| **Status** | Live, confirmed in play (keeping and restoring). The bonus's effect in a real battle has not been measured. |
| **Fragility** | **Medium-Low.** It relies on: |
| | - unit fields `combatExperience`, `DisplayName`, `dead`, `assignedUnitRole` / `currentUnitRole` (4 = stood-down retainer) and the six stat fields |
| | - `BP_Region_C.retinueSquadID` with `SquadComponent:GetSquad().unitArr` |
| | Symptoms: experience resets after a load; the Retinue block lists no retainers. |

## 9. Retainer quirks

| | |
|---|---|
| **Vanilla** | Each retainer has one of 53 quirks (`DT_Quirks`), shown as flavour text with no effect. |
| **With the mod** | 30 of the 53 quirks get a small stat change through the shared applier. Examples: berserker +10% attack, −8% defence, −5% block; veteran +5% attack and defence; keen eye +10% ranged, +3% armour piercing; coward −5% attack and charge, +3% defence. Quirk effects are scaled by "Strength of quirk effects" and capped at ±10% per stat per man. The other 23 stay flavour only, and service records may replace those (section 11). If a retainer turns up with an empty quirk list, the quirk remembered for his name is used, but only when that is unambiguous. |
| **Where you see it** | Retinue screen, the "Quirk:" line under "Defeated foes"; Mod page, "Retinue" block. |
| **Settings** | "Retainer quirks" switch; "Strength of quirk effects"; "Largest change to one stat". |
| **Status** | Live, confirmed in play (stats written). The effect in battle has not been measured. |
| **Fragility** | **Low.** It relies on the unit's `quirks` array, the quirk row names (`berserker`, `chivalrious`, `afraid_horses`, …) and `DT_Translation_Quirks` for display. Symptom: a renamed or new quirk simply has no effect. |

## 10. Soldier training

| | |
|---|---|
| **Vanilla** | `meleeTraining` (2) and `archeryTraining` (0) never move and feed nothing observable. The "Archery range" building has no blueprint and is hidden. |
| **With the mod** | Melee training grows to at most **5**: 0.0015 a day stood down (about 0.55 a year), 0.004 a day rallied (about 1.5 a year), and 0.03 per point of battle experience. Archery grows at the same rates to **3**, but only for a man with a ranged attack. At full training the bonus is +10% attack and +10% block (melee) and +10% ranged attack (archery). It is proportional below that and moves in steps of 0.5%. The values are written to the game's own fields, which the game saves. A side file restores them if the game hands a man back at the starting values. |
| **Where you see it** | Retinue screen, the "Training:" line; Mod page, "Retinue" block. |
| **Settings** | "Soldier training" switch; "In 100 days stood down"; "In 100 days rallied"; "For each point of battle experience"; "Highest melee training"; "Highest archery training"; "Attack bonus at the highest melee training"; "Block bonus at the highest melee training"; "Ranged attack bonus at the highest archery training". |
| **Status** | Live, confirmed in play (values grow and are kept). The effect in battle has not been measured. |
| **Fragility** | **Low.** It relies on the unit fields `meleeTraining`, `archeryTraining` (written), `rangedAtt` and `masterPtr:getDaysTotal()`. Risk: if a future version starts using these fields itself, the game's own effect would add to the mod's bonus. |

## 11. Service records

| | |
|---|---|
| **Vanilla** | Retainers have no record of service. Quirks never change. |
| **With the mod** | **The record.** Each retainer has a record: days served (counted from the record's start), battles fought and survived, comrades lost, foes fallen in his battles (only where enemy squads could be read), experience earned, heavy defeats, times broken, and a quirk history. A battle is detected from the squad (`isEngaged`, `engagementPercentage`, kills and deaths, `fightingStance`). It ends after 60 s of quiet, or 180 s without a hard signal. |
| | **Quirk changes.** Service can change a quirk only when it is flavour-only, or was given by service. |
| | - *Veteran:* after 5 battles survived. |
| | - *Scarred:* after a heavy defeat (at least max(2, ⅓ of the men in it) fell), or after breaking in a battle in which a retainer fell. |
| | - *Coward:* on breaking a second time. A coward made by service becomes a veteran after 5 battles without breaking. |
| | - *Chess master:* after 360 days served + 0-90 days (different for each man), with no battle in the last 360 days. |
| | Limits: 3 battles between changes; at most 3 changes per man. It needs the quirks module. |
| | **Breaking.** A man has broken when the game shows his retinue squad fleeing (`Control` = Fleeing) on at least 2 looks, 3 s apart, in one battle; an ordered retreat (`tacticalRetreat`) does not count. Unit `morale` stayed at 1.00 in all 46 recorded battles, so it is no longer used. Each recent battle's readings are kept for checking. |
| **Where you see it** | Retinue screen, two service lines under "Defeated foes"; Mod page, "Retinue" block (Service, Battles, Fallen, Last quirk change). |
| **Settings** | "Service records" switch; "Service can change a quirk"; "Battles survived to become a veteran"; "Quiet days to become a chess master"; "Spread between the men"; "Losses that make a heavy defeat"; "Fewest men fallen in a heavy defeat"; "Men can break"; "How long the squad must flee"; "Times a man must break to be a coward"; "Battles between two quirk changes"; "Most quirk changes for one man". |
| **Status** | Live, confirmed in play for records and battle detection (46 battles recorded). Breaking by fleeing is live and unconfirmed until a real rout. |
| **Fragility** | **Medium.** It relies on: |
| | - squad fields `isEngaged`, `engagementPercentage`, `deathTimes` (its own and the enemy squads') and `unitArr` |
| | - unit fields `fightingStance`, the squad's `Control` and members' `tacticalRetreat`, `dead`, `assignedSquadID` and `quirks` (it writes `quirks[1]`) |
| | - `DT_Quirks` `conflictingQuirks`; the quirk rows `veteran`, `scarred`, `coward` and `chess` |
| | - `MyRTSMultiEngineCPP_BP_C:getGameTimeAdjusted()` |
| | Symptoms: battles are no longer recorded and no quirk is earned; the Battles count stops rising. |

## 12. Retinue skill tree and the retinue screen

| | |
|---|---|
| **Vanilla** | The retinue screen shows "<sum of experience> / 1,000" above four tier rows of padlocked skill buttons, with nothing behind them. "Defeated foes" is not counted per man. |
| **With the mod (skills)** | The retinue's expertise is the live sum of its living retainers' experience. Tiers open at 25 / 60 / 150 / 300, and one skill is chosen per tier. All chosen skills together are capped at ±10% per stat. A tier whose threshold is lost goes dormant and the choice is kept. Choices are stored per map and retinue region. They are locked while the retinue is fighting. No squad ability, morale or stamina is changed. |

| Tier | Opens at | Skills (effect for every retainer) |
|---|---|---|
| I Drill | 25 | Sword drill +2% att; Shield drill +2% def; Even drill +1% att +1% def |
| II Tactics | 60 | Press the attack +3% att −1% def; Hold the line +3% def −1% att; Close order +1% att +1% def +3% block |
| III Arms | 150 | Shock +2% att +4% charge; Guard +2% def +3% block; Armour breakers +1% att +4% armour piercing |
| IV Household | 300 | Lord's champions +3% att; Iron guard +3% def; Old campaigners +1.5% att +1.5% def |

| | |
|---|---|
| **With the mod (screen)** | - **Heading:** the selected man's rank: Recruit (5), Seasoned (14), Hardened (26), Champion (41). Nothing is shown below 5. |
| | - **Bar:** his progress to 41 ("<xp> / 41 experience"). |
| | - **"Defeated foes"** gets "(not counted per man by the game)" and up to 8 lines: expertise and open tiers; chosen skills; his experience and bonus; next rank; 2 service lines; quirk; training; a hint or notice. (The squad-kill line is gone: the game never fills that count.) |
| | - **Tier rows:** chosen slot 100% opacity, choosable slot 60%, locked slot 30%, locked tier numeral dimmed. The fourth slot of each row is hidden. |
| | - **Tooltips** on slots and tier numerals. |
| | - **Choosing:** click a slot, or press **Ctrl+M** (mark the next open tier) and **Ctrl+N** (switch the marked tier's skill; after the last comes none). |
| | Switching the screen display off restores the game's texts. |
| **Where you see it** | The game's retinue screen; Mod page, "Retinue" block (combined experience, skill tiers, skills chosen). |
| **Settings** | "Retinue skill tree" switch; "Largest change to one stat"; "Lock choices during a fight"; "Keyboard shortcuts"; "Letter that marks the next open tier"; "Letter that switches the marked tier's skill" (new letters work from the next game start). |
| | "Retinue screen" switch; "Show the skill tree"; "Click a slot to choose a skill"; "Fill in 'Defeated foes'"; "Show the selected retainer's progress"; "Show his rank in the heading"; "How long an answer stays on screen". The bar and the highest rank follow "Experience for the full bonus" (Retinue experience). |
| **Status** | Live, confirmed in play (screen and choices checked live). |
| **Fragility** | **High for the screen, Low for the skill logic.** |
| | **Screen:** |
| | - hooks on `/Game/UI/Army/retinueEditor.retinueEditor_C` (the path is read at runtime from the live widget): `updateExpertise`, `setSelectedRetainer`, `populateRetainerGrid`, `resetSelectedRetainer`, `TranslateText` and `Open` |
| | - widget names: `txt_expertise`, `txt_foesDefeated`, `TextBlock_596`, `ProgressBar_73`, `selectedRetainer`, `squadID`, `skillTier` / `skillTier_1..3` (each with `TextBlock_495` and `Image_262`), and `retinueSkill` / `retinueSkill_1..15` (each with `Button_0` and `OnClicked`) |
| | - the auto-numbered names (`TextBlock_596`, `ProgressBar_73`, `TextBlock_495`, `Image_262`, `Button_0`) change easily when the blueprint is edited |
| | **Skill logic:** `combatExperience`, `retinueSquadID`, squad `isEngaged`, and UE4SS `RegisterKeyBind` with Ctrl. |
| | Symptoms: the game's "sum / 1,000" and empty padlocked rows come back; clicks do nothing; texts are missing. The skill effects keep working, and Ctrl+M / Ctrl+N then have no screen to act on. |

## 13. Diplomacy: letters and other lords

| | |
|---|---|
| **Vanilla** | AI lords never read the player's letters. The letter screen's "Current relations" row is left collapsed. |
| **With the mod** | **Answers.** Lords read letters and answer after 2-4 game days. They also write first: the first letter 20-79 days after meeting, then about every 150 days (90-210). The answer depends on friendship, character (pride, greed and warmth, from a hash of the name, adjusted by the villain, illegitimate and bandit traits), the history between you, and your good name (0-100, starting at 50, one per map). |
| | **New paragraphs** are rows built in the game's `DT_Para`. There are 14 topics: compliment, insult, apology, ask for news, gift, feast, loan, repay, buy his voice at court, sell your voice, oath of peace, warning, marriage tie, renounce an oath. Each lord also gets "a word for" and "a word against" him. Lords have 15 answers for the matters they open: offers, final offers, terms, requests, oaths, demands and gifts. A plain request for silver (`need_silver`) is haggled over. The game's threat and war paragraphs are left alone, but oaths set and clear the game's own `peace_treaty` tag. |
| | **Key numbers:** |
| | - *Gift:* gain 1-30, halved by each gift within 120 days. |
| | - *Feast:* once per 360 days, at least 20 silver. |
| | - *Loan:* repaid ×1.1 within 365 days; demand on the due day, default 45 days later (−25 friendship, −25 good name). |
| | - *Repaying:* gives the full +10 good name only for 50 silver or more held 60 days or more. |
| | - *Oath of peace:* 365 days; kept, +10 good name and the surety back; renounced, −30 friendship, −20 good name, surety lost. |
| | - *Marriage tie:* a permanent oath, with a dowry of at least 150-350. |
| | - *Voice at court:* sold for at most 0.6× its buying rate, and unused silver is returned. |
| | - *Insult:* −20 with him, and −5 with each lord who likes him (friendship 20 or more). |
| | - *At war:* nothing is sworn, gifts are refused, debt days stop, and lords do not write first. |
| | **Current relations row.** The letter screen shows the friendship number and a word for it. |
| | **Silence has a cost.** A lord's request, offer, gift or demand left unanswered lapses after **45** days, with a friendship loss and a letter saying so. Courtesy letters left unanswered cool the lord, and he stops writing. |
| | **After a calamity** (`Bridge.diplomacyCalamity`, called by the weather, section 17, only for a calamity that cost something). Each acquainted lord reacts once per calamity, within **40** days, as one of his own letters: only with "Lords write first" on, never at war, never a bandit, and only when nothing is open or queued between you. Friendship 30 or more: silver in aid, min(round10(10 + 20 × severity × (1.2 − greed)), 15% of his purse), if at least 10, else sympathy. Friendship 5-29: sympathy; at severity 2 or more, 4 times in 10, he asks to borrow 30 + 30 × severity × (0-1) silver instead (not while he owes you, nor within 120 days of his last request). Friendship −20 or less, or pride 0.6 or more with friendship below 0: he mocks you. |
| **Where you see it** | The game's letter screen. Mod page, "Diplomacy" block: each lord's friendship, character, what is open between you, when an answer is due, your good name, and recent letters. |
| **Settings** | "Diplomacy" switch; "Add the new paragraphs"; "Lords answer letters"; "Lords write first"; "How often a lord writes first"; "Answer old letters too"; "Fastest" and "Slowest" answer; "Friendship a gift or a feast earns"; "Length of an oath of peace"; "Length of a loan"; "Added to a loan when repaid". |
| | "Days to answer a lord" (45); "Show the friendship on the letter screen". Under "All settings" only: `PICK_WRITE`. |
| | "Add the new paragraphs" and "Lords answer letters" are off on a fresh install, and the master switch must also be on. |
| **Status** | Live, confirmed in play: answers, tags and paragraphs were seen on screen. Unconfirmed: survival across quit-to-desktop and reload; the notes under the new paragraphs; whether lords respect an oath of peace. The relations row and silence rules are live and unconfirmed. The letters after a calamity are live and not yet seen in play. |
| **Fragility** | **High.** It relies on: |
| | - `DT_Para` rows copied from templates `peace_silver_offer_refuse`, `peace_offer_fulfill` and `need_silver`; text rows copied from `peace_offer` in `DT_Translation_Diplomacy` and `CDT_CombinedEvents` |
| | - row fields written: `ID`, `Text`, `useOnlyOnce`, `numTextVariations`, the `required*/forbidden*Quest` fields, `forceResponse`, `min/maxRelationship`, `Category`, `cost`, `relations` and `paraPick`, plus list entries changed in place (`requiredTags[1]`, `forbiddenTags[2]`, `addTagsWhenSent[1]`) |
| | - 19 language columns |
| | - the game's tags `acquainted`, `at_war`, `requested_funds` and `peace_treaty`, and its paragraph ids (`need_silver`, `threat_silver`, `welcome*`) |
| | - native calls `changeRelations`, `changeRelationTags`, `changeSilver`, `getRelationsWith`, `sendLetter` and `RTSMultiEngineCPP:getRelationTags` |
| | - pawn fields `InBox`, `traits`, `silver` and `influence` (written) |
| | - for the relations row: `/Game/UI/Diplomacy/letterCreator.letterCreator_C` (`recipientPawn`, `relations_txt` and its parent row, which the game leaves collapsed) and hooks on its `setRecipient` and `updateAvailableParagraphs` |
| | Writing a list field on these rows crashed the game once, so a changed row layout is a crash risk, not just a missing feature. |
| | Symptoms: the new paragraphs are missing or show raw ids such as "dd_insult"; lords stop answering; the relations row stays collapsed. |

## 14. Village events

| | |
|---|---|
| **Vanilla** | The quest director raises only the game's own scripted quests. There are no recurring village choice events. |
| **With the mod** | **The deck.** It has **37** events: 32 ordinary ones (pedlar, brewer, pilgrims, poacher, wolves, rats, fire, fever, hoard, dowry, royal levy, …) and 5 that only follow a calamity. One comes every **25-55** game days, raised through the game's own quest director as an event message with two answers. 6 are seasonal (stag, swarm, windfall, wolves, bumper harvest, May feast); 5 need a retinue or other lords. No event comes below **15** people, counted in the player's most populous region. The same event does not return within **720** days. |
| | **After a calamity** (`Bridge.eventsCalamity`, called by the weather, section 17, only for a calamity that cost something). The next event is brought forward to 3-8 days later, and for **60** days the aftermath events are drawn first, at most 2 per calamity: "Burned out" (after a thunderstorm or drought that burned something), "A petition to the Crown" (severity 2 or more; a gamble), "Without a roof" (after a flood, gale or frost), "Bury the dead" (somebody died; the text names them) and "Salvage" (after a gale or flood). Each may return after 60-180 days instead of 720. |
| | **Weather news** (`Bridge.eventsTell`). The weather's omens, arrivals and tolls are shown as news (one answer, "So be it") on three rows of their own (`dd_ev_wx1`-`3`), in a lane apart from the events: one weather message at a time, an urgent one replaces an unread one at once, any other after 3 days; at most 6 wait. It needs "Add the events to the game" and "Events happen"; otherwise the news is kept and not shown. |
| | **Amounts.** Answers cost or bring silver, regional wealth, goods, influence, the king's favour, every lord's friendship, good name or retinue experience. Silver, wealth and goods are scaled by people/40, clamped to 0.5-4, × "Size of the amounts". |
| | **Gambles.** 5 events are gambles (lost cart, friar, road toll, wolves, fever), and a second message tells the outcome. |
| | **Goods** go into a finished storehouse or granary of the event's region. Granary goods are those with `DT_Items.storageType` 2. With no such building, regional wealth rises by 1 per item. |
| | **Paying.** Only events whose silver and wealth costs can be met are drawn. If the means are gone by the time you answer, nothing happens and a message says so. |
| | **Silence.** An event left unanswered for **30** days has a "silence" outcome, and its text says so in advance. A problem left alone happens (rats eat the stores); an opportunity simply passes. |
| **Being added (2026-12-13, not on yet)** | **The waiting bar.** While a message of the village waits unopened, a small card in the game's claims list at the top right names it, says the days left to answer and shrinks as they run out. It takes no click. At most two bars (one for an event, one for weather news). Setting "Show how long a waiting choice still has" (hidden until proven). The five switches `make`, `hang`, `fill`, `box`, `remove` are false; the service `events.isWaitBar` already answers. See section 22. |
| **Where you see it** | The game's event message. Mod page, "Village events" block: waiting for your answer, next event, the deck, and recent events. |
| **Settings** | "Village events" switch; "Add the events to the game"; "Events happen"; "Shortest wait"; "Longest wait"; "Before the same event returns"; "Smallest settlement"; "Size of the amounts". The two "Add/happen" switches are off on a fresh install. |
| **Status** | Live, confirmed in play (raised and answered daily). Unconfirmed: survival of a waiting event across quit and reload; how the "You have …" line reads on screen. The silence outcome is live and unconfirmed. The aftermath events and the weather news are live and not yet seen in play (no calamity has raged yet). |
| **Fragility** | **High.** It relies on: |
| | - `DT_Quests` rows copied from templates `restoring_the_peace_storyonly` (choice) and `weapons_delivery_complete` (note), and text from `spoils_of_war` in `DT_Translation_Events_Common` and `CDT_CombinedEvents` |
| | - row fields `Name`, `descr`, `hidden`, `choices[1..2]`, `customAcceptTriggers[1]` and `customRefuseTriggers[1]` |
| | - `RTSMultiEngineCPP.questDirector:startQuestFromPreset(tag, pawn, {}, region, true, -1)` |
| | - hooks `/Script/ManorLords.PawnCPP:acceptQuest` and `:refuseQuest`, and `/Game/UI/Elements/MessageFullscreen.MessageFullscreen_C:Construct` (widgets `Button_Accept`, `Button_Decline`, `choiceA`, `choiceB`, `MD_NaviAutoButton_Accept`, `MD_NaviAutoButton_Decline`, `timeLeft_HB`) |
| | - pawn fields `quests`, `proposedQuests`, `influence` and `kingsFavour` (written); region `regionalWealth` (written) and `getNumTotalPopulation` |
| | - `addToInventory` and building types 68/80 (granary) and 72/99 (storehouse) |
| | - item numbers 6, 9, 12, 17, 18, 28, 141, 172, 177, 216, 330 and 335 |
| | Symptoms: no events at all; a refusal is never seen, so the event lapses; goods go missing or the wrong things are given. |

## 15. Reports-only modules

| | |
|---|---|
| **Vanilla** | `buildingStats` hides three rows as work in progress: 102 Firewood Cart, 103 Food Cart and 473 Dyer's Workshop. Policies 4, 7, 8 and 10 carry the designers' "wip" flag. Squad skills 14 (Encamp), 16 (siege ladders) and 19 (Raiding) are never shown. |
| **With the mod** | **Unfinished buildings.** Each of the three is audited every 5 minutes for: blueprint, name and description text, construction cost, job or stall function, production, whether its output is used, and presence in the build menu's list. The tannery (row 28) is the control. A building would be shown only if nothing is missing. In v0.8.117 none passes, so nothing changes. |
| | **Other unfinished systems.** A report covers retainers wearing tier-3 armour (item 293), the WIP and hidden policies, and the hidden squad skills. It writes nothing. |
| **Being added (2026-12-13, not on yet)** | **Gingerbread.** The game's goods table has gingerbread (item 326) with a recipe, and no building bakes it. Once on, the bakery of a burgage plot bakes it beside bread, in every lord's regions alike, with the game's own production limit. The plugin holds no ingredient number: the game's own row decides. The four switches `read`, `bake`, `limit`, `offer` are false. See section 22. |
| **Where you see it** | Mod page, "Unfinished parts of the game" block. |
| **Settings** | "Show a building once it is complete" (Unfinished buildings); "Other unfinished systems" switch. |
| **Status** | Report only. |
| **Fragility** | **Low.** It relies on `buildingStats` (`bWorkInProgress`, `bVisibleInUi`, `BlueprintPath`, …), `W_HUD_BuildingContainer_C.AvailableBuildings`, `/Script/AssetRegistry.Default__AssetRegistryHelpers`, `policyWidget_C` (`policyID`, `wip`) and `W_HUD_ArmySkillButtonV2_C`. A game update that finishes one of the three buildings would make the mod show it automatically, which is intended. A broken report only blanks the block. |

## 16. The editor's Mod page

| | |
|---|---|
| **Vanilla** | None. |
| **With the mod** | A page in the Domesday editor that controls the running mod through three bridge commands: `overview`, `settings_set` and `settings_reset`. |
| | **Connection.** Shows whether the game is found, the mod is installed and the game is running. The rest of the page is hidden until it is. |
| | **Tuning.** One card per module, 18 in all (the retinue is split into six cards; `companies` and `weather` were added on 2026-12-01). `villager`, `editor` and `compat` have no card: their settings are only under "All settings". Each card has a master switch where one exists, curated dials with sub-headings, and a reset arrow beside any changed value. "Reset all" asks for confirmation. "All settings" lists everything by raw name. A change is sent at once (dial clicks are grouped over 600 ms) and kept for next time. |
| | **In the game right now.** 12 blocks: Game updates, Retinue, Workers, Hunting and fishing, Ox driving, Farmhouse fields, Unfinished parts of the game, Diplomacy, Village events, Royal tax message, Keyboard, Records and saves. Each block has its own "Details" raw report. Every other `*_status` report (weather, companies, villager, editor) is shown raw under "Other reports from the mod". It refreshes every 10 s; the refresh can be switched off, and it pauses when the tab is hidden. |
| | Nothing on the page touches the save open in the editor. |
| | **The start-up window.** Once per game run `mod_editor.lua` starts `editor\with-game\editor-launcher.ps1` through `os.execute` (`start "" /min powershell.exe -WindowStyle Hidden …`; cmd.exe may flash). The launcher shows one Windows Forms window (the framework's own assemblies, nothing compiled at run time): the banner and the feature list from `editor\with-game\whats-in.txt`, the editor's address, a countdown bar and three buttons, "Close", "Open editor" and "Don't start the editor". It is TopMost while it counts down. Any key or a click stops the countdown (TopMost then goes off); O opens the editor, Esc skips it; Close or the X closes the window and the editor starts as planned. When the countdown runs out or the window closes, it starts the hidden watcher `editor-with-game.ps1`, which runs `Domesday.exe` hidden and stops it when the game closes (not one the player started, and not while a save has unsaved edits). With "Open editor" it waits up to 30 s for the editor and opens the browser. An editor already answering: the window says so and closes after the countdown. If Windows Forms cannot be loaded, the watcher starts with no window. |
| | **Countdown.** **15, 12, 10, 8**, then **6** seconds for good, one step per game start, counted in the mod's `data\editor_starts.lua` (an update or reinstall does not reset it). `COUNTDOWN_SEC` 1-60 fixes the length; `RESTART_COUNTDOWN` starts again at 15 once each time it is switched on; `SHOW_WINDOW = false` starts the watcher hidden, as before. |
| | **Where the editor is** comes from `editor_location.txt` in the installed mod (`exe =`, `watcher =`, `launcher =`), written by the editor's switch "Start with the game" (until 2026-12-13 by the installer), or from `EDITOR_EXE`. No file: nothing starts, and the mod looks again every 60 s. `editor\Start Save Editor.cmd` starts the editor by hand. |
| | **The installer** (`game\installer\install.ps1`, double-click `Install.cmd`). Finds the game (the running game, Steam, Epic, GOG, or `-GameDir`); when the game has no UE4SS, explains, asks and copies the tested copy that comes in the release folder (`UE4SS\`, UE4SS 4.0.0 build `30afe5ff`), recording what it copied in `ue4ss\domesday-installed-ue4ss.txt`; a UE4SS already there is kept (another build is named). Copies the scripts (by SHA) and `modules.txt`, switches the mod on in `mods.txt`. Since 2026-12-13 it installs the mod only; with the temporary switch `-WithEditor` it still builds `Domesday.exe` from `editor\src\` with the Windows .NET Framework `csc.exe` when there is none (or `-Build`), runs it once with `--port selftest` to check that Windows lets it run, and writes `editor_location.txt`. The player's `data\` is never touched. `-WhatIf`, `-Yes`, `-Uninstall`, `-KeepUE4SS`. The repository carries no UE4SS; `game\installer\make-release.ps1` copies the tested one into the release folder. |
| | **Reading saves.** `editor\src\Kraken.cs` is a managed Kraken decoder written clean-room from the format notes in `research\`; it decodes the three test saves byte for byte as the Oodle DLL does (35-47 ms for 11-28 MB). `Oodle.Init` no longer fails without a DLL. Mode `auto` (default): with an `oo2core_*_win64.dll` (from `lib\` or any Steam library) the DLL reads and writes (Kraken, Normal); without one the built-in decoder reads and `Kraken.CompressStored` writes stored (uncompressed) blocks, byte-identical to Oodle's level None, which the game should read and compress again at its next save. `--decoder managed|dll|nodll` or `DOMESDAY_DECODER` chooses otherwise. `/api/status` reports which (`oodleFrom`). |
| **Where you see it** | Domesday → Mod (`http://localhost:8765`); the start-up window as the game starts. |
| **Settings** | The page itself has only "Refresh every 10 seconds". The start-up window: `editor` group under "All settings": `ENABLED`, `SHOW_WINDOW`, `COUNTDOWN_SEC`, `RESTART_COUNTDOWN`, `OPEN_BROWSER`, `STOP_WITH_GAME`, `EDITOR_EXE`. |
| **Status** | Mod page: live, confirmed in use. Built-in decoder: live in `Domesday.exe` of 2026-12-01, tested on the saved test vectors; a save written without the DLL has not yet been loaded in the game. Start-up window: live in the code and tested outside the game with its `-Test*` switches; it waits for the installer to be run (this machine's installed mod has no `editor_location.txt` yet), so it has not opened with the game. Installer: live in the code; not yet run for this machine's installed mod. |
| **Fragility** | **Low** with respect to game updates. The page depends on the mod's command names and report fields, not on the game; unknown modules and settings still appear, under raw names. The start-up window depends on the game's process name (`ManorLords-Win64-Shipping`), Windows Forms and `os.execute`. The decoder depends on the game still writing Kraken (a found DLL is used first in `auto`). Symptom of a broken mod: "The game could not report on this" or "The mod is not installed". |

## 17. Extreme weather

| | |
|---|---|
| **Vanilla** | All weather is `TemporalComponent`: rain, snow, cloud and wind ease toward targets the game picks, a dry-spell counter (`rainMeter`), a summer drought flag and a temperature curve. The game's own "Weather Events" option (0 none, 1 balanced, 2 difficult) lets rain ruin goods in the open, thunder start fires and drought kill crops; a winter without firewood freezes people. No storms, floods, gales, hail, hard frosts or bad years. |
| **With the mod** | **Levels** (`LEVEL`, default **harsh**; `ENABLED` default on): |

| Level | Calamities a year | Gap (days) | Severities drawn | Caps per calamity: buildings / deaths / fields / store share | Grace | Chain chance | Year of wrath | Weather kills | Houses and stores | Wait for the game's weather | Omen |
|---|---|---|---|---|---|---|---|---|---|---|---|
| Harsh | 1.5 | 90-300 | 1, 1, 1, 2 | 1 / 1 / 1 / 10% | 365 days | 10% | never | no | spared | 12 days | 3 days |
| Brutal | 3.5 | 45-140 | 1, 2, 2, 3 | 2 / 3 / 2 / 20% | 180 days | 30% | 20% of years | yes | may burn or lose roofs | 10 days | 2 days |
| Extreme | 7.0 | 15-75 | 2, 3, 3 | 5 / 8 / 4 / 40% | 30 days | 60% (a chained one may chain once more) | 80% of years | yes | may burn or lose roofs | 8 days | 1 day |

| | |
|---|---|
| | The gap is 365 / (rate × "How often" × the wrath's rate) × 0.5-1.5, clamped to the level's gap ÷ "How often" (0.1-5). Grace counts from game day 0. No new calamity under `MIN_PEOPLE` (**20**). The plan is drawn from a seed kept per map (`D.seed`), and the next calamity is part of the records. At Harsh the deaths cap is moot: the weather itself kills nobody. |
| | **The seven calamities** (months weighted; days by severity 1/2/3; walking pace while it lasts; outdoor work stands down; chains): thunderstorm Apr-Sep (Jun-Aug double), 0.5/1/1.5 days, pace ×1.10, stands down, → flood, hail; hail May-Aug, 0.3/0.5/0.8, ×1.15, stands down, → flood; gale Oct-Mar, 1/1.5/2, ×0.85, stands down, → flood, frost; flood Mar-May and Sep-Nov, 2/3.5/5, ×0.8, stands down, → hail; drought Jun-Aug, 10/16/24, ×0.9, work goes on, → thunder; great frost Dec-Feb, 2/4/6, ×0.7, stands down, → frost, gale; late frost Apr-May, 0.5/1/1.5, pace unchanged, work goes on, no chain. A chained calamity comes 2-8 days after the end, one severity lower (the same at extreme). |
| | **The toll** (planned at the start as steps spread over the calamity, one step a tick; targets chosen when the step comes; `prep` 0-1 from readiness cuts it): thunder 2 × sev strikes (+1 at sev 3 where the weather kills), each with a fire at 25/40/55% × (1 − 0.7 prep) and, where it kills, a death at 12% × sev; hail floor(sev × 0.9 × (1 − 0.6 prep) + rnd) fields of standing crop (growth ≥ 0.3) flattened; gale (sev − 1) + 0-1 scaffoldings demolished with refund, or at brutal and extreme a workplace roof collapsed (empty first; manned only while the deaths cap allows), a falling tree at 15% × sev (sev ≥ 2, where it kills), and windfall firewood 6 × sev × clamp(people / 40, 0.5, 3) into a main-region storehouse; flood spoilage × 1.6/2.2/3.0 (60% of the rise with a granary), grain and flour (items 1, 299, 349, 165, 5) taken at store cap × sev / 3 × (1 − 0.6 prep), (sev − 1) + (extreme: 0-1) lowest fields drowned, a drowning at 15% × sev; drought the game's drought flag held at level 0.4/0.7/1.0 and floor((sev − 1 + rnd) × (1 − 0.7 prep) + 0.5) wildfires; frost one firewood burn per day of ceil(houses × 0.5 × sev × (1 − 0.6 prep)) up to the store cap of the stock at the start, a freezing at 20% × sev, and the game's own cold dead counted (alive at the start, gone at the end); late frost max(1, floor(sev × (1 − 0.6 prep) + rnd)) young fields (growth < 0.5, any growth in a Year Without a Summer). Fields: never more than half the sown ones (two thirds at extreme). |
| | **Readiness** (said in the omen): thunder and drought, the share of flammable buildings within 80 m (`WELL_RANGE` 8000) of a well; frost, firewood per house / 12; flood, 0.6 with a granary; hail, 1 − the share of fields with standing crop. |
| | **Years of wrath** (`YEARS_OF_WRATH`; brutal 20%, extreme 80% of years; the kind steps one to three places along the list each year, so two wrath years running differ): the Great Rains (Apr-Sep; flood ×3, hail ×2, thunder ×1.5, no drought; flood possible Mar-Oct; rate ×1.4; sky rain on 2 of 3 days, spoilage ×1.3 from June), the Year Without a Summer (May-Aug; late frost ×3 into Aug, hail ×2, frost possible Jun-Jul; rate ×1.3; cloud and some snow Jun-Aug), the Long Winter (Jan-Apr; frost ×3 into Apr, gale ×1.5, late frost into June; rate ×1.2; snow Mar-Apr), the Burning Summer (May-Sep; drought ×4 and 1.5 × longer, thunder ×2, no flood, hail ×0.5; rate ×1.3; clear sky Jun-Aug, the game's drought at 0.5 Jul-Aug). A kind the year favours comes one severity harder. Announced once, in its announce months or its own. |
| | **Phases.** Omen (the level's days ahead; with SKY "within N days", else "before long") → waiting → raging → finish. With SKY a calamity begins on its day and holds the sky (`targetRaining`, `targetSnowing`, `snowTarget`, `targetCloudiness`, `windTarget`); without, it waits up to the level's wait for the game's own weather to match, else passes by ("Spared"). At finish: steps not yet done run, everything held is let go, the toll message goes out, the aftermath is called, the next calamity is planned. A plan left far behind (another save) is planned afresh; a raging calamity whose time does not fit the calendar is called off. |
| | **Messages** through `Bridge.eventsTell` (section 14): omen, arrival, toll (burned, fallen, fields, firewood, grain, damp, drought, idle workplaces, windfall, and each death by name and cause: "struck down by lightning in the open", "found frozen on the road", "drowned when the water rose", "killed by a falling tree"; the frost's own dead "did not live to see the thaw"), "Spared", and the year of wrath. Log lines in the game's own log through 15 rows `dd_wxlog_*` copied from `fire_started` in `DT_Translation_LogEntries` and `CDT_AllMenus_Resources_Logs`. |
| | **Aftermath** only when the toll has a death, a building or field lost, goods taken, damp or drought: `Bridge.eventsCalamity` (five aftermath events, section 14) and `Bridge.diplomacyCalamity` (lords' letters, section 13). |
| | **Never touched** (`NEVER`): the manor and its parts, wells (21, 114), the church and shrine (34, 77, 120, 84) and a fixed list of other types; the last storehouse and the last granary; at harsh every house, storehouse and granary. No roof collapses on a house, store, granary or well. Victims are adults of a family with at least two adults, on an outdoor task (drowning also on field work or carrying; freezing also carrying and two other tasks); never retainers or soldiers (roles 4 and 5). Outdoor work: only awake workplaces of 17 outdoor types with workers are paused (`canSleep` first); only the feature's own pauses are woken, one the player wakes is left alone, a missing one is forgotten after 3 looks. Pace is held only for villagers off a work task and not held by ox driving or worker experience; the game's own `Speed` is remembered and put back. |
| | **Levers and their test steps.** Each kind of game call is a lever with its own `USE_*` switch. Proven by other features from the start: PAUSE, PACE, WINDFALL. Every other lever waits for its test step (`weather_step { step = "<ID>", go = true }`, one never-run call right after a save) and is recorded in `data\weather_proven.lua`, game-wide, not per save. A lever whose call throws is set aside until the game restarts. As of `weather_proven.lua` (2026-11-30, map Winding_River): **proven** LOGWORDS, LOG, SPOIL, GAME_SETTING, SKY, DROUGHT, THUNDER, COLLAPSE, DEATH; **not yet** STORES, SHELTER (also off by default), FIRE, DEMOLISH, CROPS. A step whose lever is not proven is skipped and counted (`toll.would`, "waited for tests" in the history). With the current file: a thunderstorm strikes but sets no fire of its own; hail and late frost take no crops; a flood brings damp and may drown, but soaks no grain and drowns no field; a drought holds the game's drought but lights no wildfire; a frost burns no firewood; a gale demolishes no scaffolding but (brutal and extreme) may collapse a roof. A fresh install has none of the nine, so every calamity waits for the game's weather and only pauses, paces, gives windfall wood and tells. |
| | **The game's own setting.** At brutal and extreme `MLGameInstance.gameSetup.currentGameSetup.weatherDamage` is raised to 2 (Difficult) and put back when the level drops (lever GAME_SETTING). |
| | **Put back** when a calamity ends, when the feature or level is switched off, and after a load: pauses, pace, spoilage rates (kept on disk in `weather_runtime.lua` and restored at the next start if the game was closed while raised), the drought flag, the Weather Events setting. A calamity still raging in the loaded records keeps its pauses. |
| **Being added (2026-12-13, not on yet)** | **The mood after a calamity** (`AFTERMATH_MOOD`). After a calamity that killed someone or cost a building, the region where it happened carries a named row in the game's approval list ("After the storm", "After the flood", …): −2, −3 or −4 by severity, for 15, 20 or 25 days. It is asked of the approval rows (section 22) and does nothing until they are proven. |
| | **The shelter report.** When a person held at home during a calamity leaves for other work, the report line now counts it and names the task: "left to other work N time(s), last for task T". Reads only; this line is in force. |
| **Where you see it** | Messages and the sky in play; the game's log. Mod page: the "Weather" card; `weather_status` (level and what it means, the year, the next calamity, the one under way with progress, toll so far and what waited for tests, each lever's state, the next test step, the game's weather now, own pauses, history) under "Other reports from the mod". Developer commands: `weather_step`, `weather_soon`, `weather_calm`, `weather_dry`. |
| **Settings** | "Weather" switch; "How hard the weather is"; "Omens and tolls as messages"; "How often"; "Smallest settlement"; "Grace for a new game"; "Great thunderstorms", "Hail", "Great gales", "Deluge and flood", "Drought and wildfire", "The great frost", "Late frost", "Years of wrath"; "Buildings", "Lives", "Fields", "Share of a store" (−1: the level's); "Outdoor work stops", "Walking pace changes", "Bring the weather", "Lightning", "Fires", "Stores lost", "Damp stores", "The game's drought", "Crops lost", "Scaffolding blown down", "Roofs fall in", "Deaths", "Lines in the game's log", "People run home" (off), "Raise the game's Weather Events", "Windfall wood". |
| **Status** | Live, unconfirmed in play: the module runs and plans (the test game's next calamity is a flood on day 695), but no calamity has raged in play. Nine levers passed their test steps on 2026-11-30; "proven" means the call ran once without error, and two readings were inconclusive (DROUGHT wrote the flag with its own value, false; after COLLAPSE the building object was still there). The aftermath events and letters are unconfirmed. The planning was checked with `weather_dry` in a sandbox. |
| **Fragility** | **Medium-High.** Its messages lean on the village events (section 14, High). It relies on: |
| | - `TemporalComponent` sky fields (read and, with SKY, written), `daysTotal`, `day`, `month`, `Year`, `TemperatureCurve`, `getTotalDaysAndHours`, `spawnThunder`, `isDrought` / `droughtLevel` (written) |
| | - `SMBuildingMaster` `ownerPawn`, `Data.bType`, `Data.constructed`, `sleep` / `setSleep` / `canSleep`, `numActiveWorkerFamilies`, `onFire`, `field_numSown`, `Field_PlantedAvgGrowth`, `Inventory`, `addToInventory`, `StartFire`, `collapseBuilding`, `demolish(refund)`, `eraseCrops(erasePlowing)` |
| | - `buildingStats.flammable`; `DT_Items.spoilageRate` (written); building type numbers (wells 21/114, stores 72/99, granaries 68/80, houses 3/8/60/484, field 5, manor 98) and the outdoor list |
| | - `ETaskType` numbers (the work list, outdoor tasks, 53 Going Home), unit `Speed` (written), `currentUnitRole` / `assignedUnitRole`, `just_die`, `setTask` |
| | - `Region.consumeGood` (6 arguments), `getStockOfGood`; `PawnCPP.addLog` (6 arguments) and the log text tables; `MLGameInstance.gameSetup.currentGameSetup.weatherDamage` |
| | Covered by the `weather` contract (need: reading the weather, pausing, pace, a store's goods; nice: the untested levers). Symptoms: no omens; storms that never break; pauses not lifted (the feature wakes its own after 3 looks or when switched off); spoilage left raised (put back at the next start from `weather_runtime.lua`). |

## 18. The villager's card and the life journal

| | |
|---|---|
| **Vanilla** | The magnifying glass (`cursorMode` 2, Spyglass) shows a villager's name on hover. The camera can follow a unit (`followMode`), ended by moving the camera. There is no card with a person's life, and no record of it. |
| **With the mod** | **The card.** A click with the magnifying glass on a villager (or Ctrl+K on the one under the cursor) opens the game's `BigTooltipGeneric_C` as a card beside them (`HitTestInvisible`: it never takes a click), and with FOLLOW on, `setFollowMode(villager, true)`. Header: the name. Body: family relations (husband/wife of, father/mother of, son/daughter of, with siblings, or "living alone"); a retainer's service-record lines; trade and workplace with the person's own rank ("Journeyman, 245 of 300", from worker experience); the ox-driving line; home and region; "Now:" the task (the game's task label), where, and what is carried; short of food, firewood, clothes (`ConsumptionStatus` ≠ 2), sickness, hurt; "In the village since the <season> of year N" (or "Known since" for people there when the journal began) with storms weathered and winters; while followed, "Today:" the last 4 of up to 12 task changes with the hour; and a quoted line. The text is refreshed each tick; the card and the button are measured and placed again 250 ms after they appear (the game sizes a box only after layout). |
| | **The line it says**, first that applies: grief for someone gone from the household in the last `GRIEF_DAYS` (60); sickness; hurt; homeless (the game's "homeless" voice subtitle if found); short of food; short of firewood in winter or below 5 °C; short of clothes; a thunderstorm; heavy rain, snow (the game's weather subtitles if found); drought; a village event in the last `EVENT_DAYS` (12); a new rank in the last `RANK_DAYS` (45); journeyman or better; leading an ox (the game's "leadOx" subtitle); a line for the task; a line for the season. Written only: VOICE (`pickVoiceResponse`) and SAY (`playFeedbackText`) are off and not yet stepped. |
| | **Following.** While the camera follows the card's villager, a `menuButton_C` (the game's own dialog button) labelled "Stop following <name>" is centred at 80% of the screen height; a left click inside its rectangle (or Ctrl+K) calls `setFollowMode(nil, false)` and closes the card. When the follow ends any other way (the camera is moved, or the villager goes where the camera cannot follow), the card closes. A card not following closes after `CARD_SECONDS` (25), on a left click not on a villager, or when the map view, a cinematic or another UI mode opens. A click on another villager moves card and camera. |
| | **Ctrl+K** (`KEY` "K", a UE4SS key bind registered once per game run; refused if another mod holds it): on a hovered villager, opens the card; with a card open and nobody else hovered, follows; while following (STOP on), stops. |
| | **Click sources.** `CLICK_SOURCE` picks what opens the card on a click: `lmb_key` (a UE4SS key bind on the left mouse button, counted only while the cursor is the magnifying glass), `voice` (a hook on `playVoiceResponse`) or `lmb_hook` (a hook on the pawn's left-mouse input event). The chosen one is registered by the module once per game run. Each was a test step (`villager_step`) before it could be chosen. |
| | **The life journal** (`JOURNAL_ENABLED`, reads only): `FAMILIES_PER_TICK` (3) families per 3-second tick. Per person: the day first seen and how (already there, came with the family, joined the household), the family's work set or lost, a new home or none, short of food/firewood/clothes and back, sickness and its end, someone hurt, a new rank in the trade, gone from the household (and the others told). Per town: thunderstorm, heavy rain (> 0.6), snow (> 0.3), drought, hard frost (< −5 °C), winter came, and the village events' log. `MAX_ENTRIES` 30 per person, `MAX_VILLAGE` 120; written at most every `SAVE_SECONDS` (120). Kept in `data\villager.lua`, per map, and follows the save. |
| **Where you see it** | The card in play. `villager_status` (switches, evidence of hover and clicks, steps run, the card, the journal's size) under "Other reports from the mod". `villager_card` and `villager_journal` are developer commands; there is no page for the journal. |
| **Settings** | No Mod page card: under "All settings", `villager`: `JOURNAL_ENABLED` (on), `KEY_ENABLED` (on), `KEY` ("K"), `CARD_ENABLED`, `FOLLOW_ENABLED`, `STOP_ENABLED`, `VOICE_ENABLED`, `SAY_ENABLED` (all off), `CLICK_SOURCE` ("none"), `CARD_SECONDS` (25), `CARD_PLACE` ("near"), `CARD_ZORDER`, `SAY_SPEED`, `FAMILIES_PER_TICK`, `SAVE_SECONDS`, `MAX_ENTRIES`, `MAX_VILLAGE`, `GRIEF_DAYS`, `EVENT_DAYS`, `RANK_DAYS`. The developer's `data\settings.lua` sets `CARD_ENABLED`, `FOLLOW_ENABLED`, `STOP_ENABLED` on and `CLICK_SOURCE = "lmb_key"`. |
| **Status** | The journal: live. The card, follow, button and Ctrl+K: off on a fresh install; switched on and used in the developer's game on 2026-11-30 and 2026-12-01 (the code notes what was seen: a card filling the screen, text cut off, clicks lost after a restart, each fixed). The bottom-centre game button replaced a first top-of-screen box on 2026-12-01 and its last fixes are not yet confirmed. Voice and the floating line: not stepped. |
| **Fragility** | **High for the card and the button, Low for the journal.** No compat contract: an update that breaks it is not switched off, only caught by the module's own guards. It relies on: |
| | - pawn `MyPawnCPP_BP3_C`: `hoverUnit`, `cursorMode` (2 = Spyglass), `followMode`, `following`, `setFollowMode(actor, playSfx)`, `mapViewMode`, `cinematicMode`, `currentUIMode`; for voice and say `pickVoiceResponse`, `playVoiceResponse`, `lastVoiceResponses`, `playFeedbackText` |
| | - widgets `/Game/UI/Tooltips/BigTooltipGeneric.BigTooltipGeneric_C` (`HeaderTextBlock`, `descr_RichTxt`, rich-text tags `<h>`) and `/Game/UI/Common/menuButton.menuButton_C` (`TextBlock`); `WidgetBlueprintLibrary:Create`; `WidgetLayoutLibrary` viewport size, scale and mouse position; `ProjectWorldLocationToScreen` |
| | - UE4SS `RegisterKeyBind` (Ctrl+K, left mouse button) |
| | - units: `DisplayName`, `assignedUnitRole`, `workerFamilyID`, `Tasks`, `getTaskLabel`, `Inventory`, `Home`, `realPos`, `UniqueID`; families: `familyMembers`, `assignedTo`, `familyHome`, `ConsumptionStatus` (`hunger`, `cold`, `garments`, `footwear`, `sickness`, `injured`); `TemporalComponent` weather fields |
| | - text tables `DT_Translation_BuildingNames`, `_Jobs`, `_Tasks`, `_Items`, the `DT_Voice_Eco_Eng_*` subtitle rows; `buildingStats.job` |
| | Symptoms: clicks open nothing; a card that fills the screen or is cut off; no button; the journal stops growing (`villager_status`). |

## 19. Travelling companies

| | |
|---|---|
| **Vanilla** | `RTSMultiEngineCPP.availableMercs` offers three companies, rolled again on the first of every month; a hired one leaves the offer and becomes squads (`squadType` 2) carrying `companyID` and the hiring lord as `ownerPawn`. Companies remember nothing; nothing happens while they are on offer. |
| **With the mod, now (watching only)** | `ENABLED` on, `BUILD_ROWS` and `RAISE` off: the module reads the offer and `hiredMercs` every other tick (about 6 s) and remembers, per map in `data\companies.lua` (follows the save), for each company: visits (a company new in the offer has "made camp" until the month's end; staying on into the next month counts), times passed over, times hired by you, months paid, fights for you (a fight ends after 3 quiet looks; won if men are left, fewer than half fell and the squad is not fleeing), men lost, kills, how service ended (destroyed, unpaid: gone within 3 days of a month's turn with less silver than the cost, dismissed early: under 25 days, or dismissed), and which other lords hired it. Regard, −50 to 50: goodwill + 8 per hire + 2 per month paid (to 12) + 3 per win − 2 per loss − men lost / 10 (to 15) − 15 per unpaid − 8 per early dismissal − 6 per bar + 2 per welcome + trade / 40 (to 10), halved every 730 days without dealings; in words from "old friends" (30) to "will not deal with you" (below −30). Nothing is shown and nothing in the game is changed: the rebate, a lord's offence and the good-name loss are all held back while `RAISE` is off. |
| **With the mod, once switched on (not on yet)** | `BUILD_ROWS` adds quest rows `dd_co_*` (copies of `restoring_the_peace_storyonly` and `weapons_delivery_complete`, as the village events do); `RAISE` sends messages through the quest director, at least `MIN_GAP_DAYS` (4) apart, settled by silence after `ANSWER_WITHIN_DAYS` (8), none below `MIN_PEOPLE` (10), amounts × people / 40 (0.5-3) × `SCALE`, and not while a village event waits for an answer. Kinds: arrival (`ANNOUNCE` "notable": a first visit, a company with a history, or one not announced for 300 days, at most one a month; "all"; "none"), with "Send for their captain" (welcome, regard +1) or "Keep them out of the village" (bar, regard −3); a warning `WARN_DAYS` (3) before they strike camp; notes when they go, stay on, or leave your service; a welcomed company's quartermaster offers goods every `TRADE_EVERY_DAYS` (8) at 0.85 × market price × (1 − regard / 200), × 1.15 for goods your stores lack, paid in regional wealth (silver when wealth is short); one camp follower from the 3rd day of the camp (barber-surgeon, armourer, scout, cook, chaplain, master-at-arms, fence of stolen goods, as the band has them); one camp event from the 6th day, by chance (brawl, fever, deserters, wedding, theft, dice); a rebate of up to 25% of the first month's hire from a company with regard above 10; −2 friendship from a lord it marched for within the year when you hire it; −2 good name for leaving it unpaid. `BUY_FROM_YOU` (off) waits for the `take_goods` test step. Hiring stays on the game's mercenary screen (`hireMercs` is deliberately not offered). |
| **The offer over the months (2026-12-13)** | No rule of the mod rolls the offer again: the game rolls it itself on the first day of every month and leaves out only the companies somebody has in pay. The records now count, from what the look reads anyway, the turns of the month, whether the offer changed, and when a company that left somebody's pay was seen on offer again. `companies_step { step = "look_offers" }` shows the game's two lists as plain numbers beside those counts (read only). `reroll_once` (the game's own roll, by hand, `go = true`) has not been watched in play: `Pool.PROVEN.REROLL` is false and nothing waits for it. The step `refill` is removed (the game's routine behind it is empty); `mark_log` and `spawn_merchant` are shut; `reroll` is `reroll_once` now. |
| **Where you see it** | Now: `companies_status` (the offer with each company's regard and rebate, the camps, the companies in service, each band's memory, the latest log) under "Other reports from the mod". Mod page: the "Travelling companies" card. Developer commands: `companies_dry`, `companies_step` (native levers never run: `row_cost`, `offer_cost`, `mark_log`, `card_text`, `take_goods`, `add_log`, `spawn_merchant`, `refill`, `reroll`). |
| **Settings** | "Travelling companies" switch; "Add the company messages to the game"; "Companies send word"; "Which arrivals are announced"; "Warning before they leave"; "Their quartermaster sells goods"; "Between two offers of goods"; "Camp followers offer their services"; "Camp life comes to the village"; "Old friends hand back part of the hire"; "They buy your provisions"; "Shortest wait between messages"; "Days to answer"; "Smallest settlement"; "Size of the amounts". |
| **Status** | Watching: live, running in the test game (it has remembered the bands that camped there). Messages: written, checked with `companies_dry` in a sandbox, off by default and never raised in play. |
| **Fragility** | **Medium** while watching; **High** once the messages are on (the village events' row templates and quest director). It relies on: |
| | - `RTSMultiEngineCPP.availableMercs[]` (`Name`, `cost`, `units`, `traits`, `arrivesIn`, `arrivalRegion`), `hiredMercs`, `questDirector`; the `MercenaryCompany` struct; `TemporalComponent.dayOfTheMonth` |
| | - `SquadComponent:GetSquad` with `companyID`, `ownerPawn`, `unitArr`, `isEngaged`, `Control` (3 = Fleeing), `killTimes`; units `assignedSquadID`, `dead` |
| | - for the messages: `DT_Quests` rows `restoring_the_peace_storyonly` and `weapons_delivery_complete`, text `spoils_of_war`, `startQuestFromPreset` (6 arguments), `MessageFullscreen_C`; pawn `silver`, `influence`, `kingsFavour`, `changeSilver`, `changeRelations`; region `regionalWealth`, `getPriceOfGood`, `getStockOfGood` |
| | Covered by the `companies` contract. Symptoms: no bands remembered; hires not noticed (`inService` empty); with messages on, as for village events. |

---

## 20. The end-of-game chronicle

| | |
|---|---|
| **Vanilla** | The summary screen at a game's end (`gameSummarySceren_C` inside `MainUICPP_C`) shows eight counts and the row `summary_work_in_progress` ("Work in progress! Expect more cool data here in the future."). The reason line under "You have been defeated." (`summaryScreen_secondaryTxt`) is in the screen but collapsed, and its words are in no text table. Four tabs (Overview, economy, military, diplomacy) are collapsed too. |
| **With the mod** | **A record while you play.** Once a game day: families, people, homeless families, approval, unburied dead, households without food and without firewood, and the three heaviest weights on approval (the region's `summedApprovalFactors`). Turning points come from the bus: a household going short, a death, an extreme storm, a battle. |
| | **The story at the end.** While the summary screen is up, the "Work in progress!" sentence is replaced by: how it ended, the days it turned on, the numbers, and after a defeat one line on what would have helped. The reason line is shown with a reason ("Your village stands empty." / "Your lands have been taken from you."). The rules it quotes (families leaving per month at an approval level) are read from the game's `DT_Approval`; factor and building names are the game's own, in the player's language. |
| | **Older games.** A game with no record of its own is told from the villagers' journal and the village events' log. |
| **Where you see it** | The game's summary screen at defeat or victory. Commands: `chronicle_status`, `chronicle_story` (the story of the running game as if it ended now). |
| **Settings** | One switch. |
| **Status** | Record and story proven on a running game and on a lost game's kept records (2026-12-12). The write to the real summary screen has not been seen yet: it needs a game to end. |
| **Fragility** | **Low to medium.** Relies on the widget names `overviewSummary_txt`, `summaryScreen_mainTxt`, `summaryScreen_secondaryTxt`, the rows `summary_work_in_progress`, `game_defeat`, `game_victory`, and `BP_Region_C` fields `Approval`, `corpses`, `summedApprovalFactors`, `workerFamilies[].ConsumptionStatus`. If the developers finish the screen, the mod's story is appended under their text; if a name changes, the screen stays as the game made it. |

## 21. Finishing what the game left unfinished (2026-12-12)
| Piece | Plugin | State |
|---|---|---|
| Summary screen: economy, military, diplomacy | `chronicle` 0.2.0 | live; unseen on a real end screen |
| "Spoils of war" event | `events` 2.2.0 | live; raised by `battle.ended`, which has not been seen firing |
| Claim card's King's Favor and coins buttons | `claims` (new) | live; the King's Favor path (the claimant withdraws) run in play on 2026-12-13 by its step: the claim and its card went; the button's own click not yet seen |
| Claim "By the sword": a button on the region view (and `claims_march`) | `claims` 0.2.0 | live since 2026-12-12 20:54; the button is made, attached to `claimOptions_HB` and seen by the user; the click (`layClaim`) untested; texts English only |
| The baron pays his hired companies from coin he earned (the game already makes village lords pay); other lords' armies need food; unpaid companies leave; treasury cap; outnumbered bonus; buy-off button | `fair_fight` 0.4 | live; send-home, clamp and stat write proven, and the baron told by his trait (seen in a loaded save, 2026-12-13); bonus in battle and the button not yet seen; changing the game's own numbers for the baron needs the native helper, which is not built; English only |
| The baron's own army costs what the player would pay for as many squads: 150 silver for the army of five squads and 210 for the one of seven, where the game's list of companies has 90 for both. Setting "The baron's own army: its hire costs what yours would", off by default | `fair_fight` 0.4 | live when switched on; the write on the two rows was watched in play on 2026-12-13 (90 to 150 and 210, read back at once and after 8 s; put back when the plugin stops and written again by itself after a reload). Limits: the game still hires this army without checking his silver; the game charges the row's cost once at the hire and 1 silver a month after that, so the monthly 150 or 210 counts on the mod's books only; it counts for armies hired after it is switched on. Not seen yet: a hire of his charged the new cost |
| A region of the baron's without people earns him nothing on the mod's books. Settings "Silver the baron earns a month for each region with a village" (60) and, new, "Silver the baron earns a month for each region without a village" (0, 0 to 300) | `fair_fight` 0.4 | live; seen in play on 2026-12-13 (a baron with five regions and no village: income 0). A region whose people could not be counted counts as one with a village |
| The baron's purse counted again by today's rule: `fair_fight_step { step = "purse_recount", go = true }`. The mod's records only: what came from income is counted again as if land without a village had never earned; what he spent stays spent, silver the player gave him stays his; never below 0, never a rise. Without `go` it says what it would take back | `fair_fight` 0.4 | live; run in play on 2026-12-13. The treasury cap then brings his silver in the game down to the purse, as it always does |
| A company the baron cannot pay is sent home one squad after another, one squad a look; until the last has gone it holds back. A hired squad of another lord that starves goes home the same way | `fair_fight` 0.4 | live again since 2026-12-13 (`EQUAL.SQUAD_BY_SQUAD = true`); 0.4.0 had switched it off on a reading of the game's code. The way was watched in play on 2026-12-12 (a squad gone within 3 s). Limit, by that reading and not yet seen either way: the company's record may stay in the game's list of hired companies after its squads are gone. The game's own way (the Disband skill on one squad, which ends the whole company and its record) takes over once its step `dismiss_company` has passed (`EQUAL.DISMISS_PROVEN` is false) |
| Approval names, tutorial tick box | `game_texts` 0.3.0 | live |
| What a building's Yield is of ("Yield: None · Cabbages"), the only place a smallholding says what it grows | `game_texts` | live, seen in play 2026-12-13 on a carrot plot, a smallholding, a sawpit and an orchard |
| Job 28 name, starved-animal line, Stone Ovens title | `game_texts` | live (in-place write tested 2026-12-12) |
| "People are leaving" alert | `alerts` (new) | live; the call works, what the player perceives is unconfirmed |
| Households follow their family | `journal` 2.1.0 | live |

## 22. Built on 2026-12-13, switched off until watched in play

Status of everything in this section: **being added**. Each part is written and tested at the desk only. Every kind of game call it makes sits behind a switch in the plugin's `PROVEN` table, and every switch ships false. Until its watched test has passed, a part answers its `_status` and `_step` commands and changes nothing in play; its settings are hidden. The middle column says what the player will see once the part is on, not what happens today.

The eleven new plugins are named in `Scripts\plugins_builtin.txt`, so they load from the next start of the game. The services of `approval_rows`, `house_marks`, `scenes`, `winter_feed` and `festivals` answer from then on (`PLUGINS.md`, section 6). While unproven they write nothing to the game and say so in their answer (`false` and "not proven yet", `nil`, or `shown = false`), and every caller goes on as before.

**New plugins**

| Part | Plugin | Once it is on | Switches (all false), first watched step |
|---|---|---|---|
| Orchard harvests | `orchards` 0.1.0 | One setting: apple, pear and quince trees bear once (the game's own; nothing is touched), twice or three times a year. A second switch makes each harvest a half or a third as large, so the year gives about what it gave. The windows are one object for the whole game, so every lord's trees bear alike. They are in no save and are the game's own again when the game closes or the plugin stops. | `read`, `write`, `yieldRead`, `yieldWrite`. First: `orchards_step { step = "look_windows" }` (reads; a new kind of access). Unknown: whether the game reads the yield when a window opens |
| Rules on the New Game screen | `new_game_rows` 0.1.0 | A short block "Masterwork" at the end of the New Game screen's settings, each row with the game's own arrow selector: how hard the weather is, other lords' armies need food, the baron pays from coin he earned, hidden herds. A choice is written when the game is started, by the same road as the Mods tab. These are the installation's settings, not one save's: the block says so. | `look`, `rows`, `style`, `read`, `flag`, `hook`. Every step is run at the title menu. First: `new_game_rows_step { step = "look" }` |
| Arms of the fallen | `fallen_gear` 0.1.0 | After a fight in which the player holds the field, part of the arms and armour on the enemy's dead (30% of the pieces; body armour half as often) goes into the nearest storehouse with room. The player's own dead are never searched: the game already sends their arms home. It stands back for the village events' "Spoils of war". No message; `fallen_gear.gathered` on the bus. Nothing goes to another lord who holds a field. | `slots`, `give`, `field`. First: `fallen_gear_step { step = "look_bodies" }`, which needs dead soldiers on the map (a new read on a body) |
| Approval rows | `approval_rows` 0.1.0 | A service for the other plugins: a named, timed row in a region's approval list, at most 5 points either way for one row, 10 for all rows of a region, 120 days. The game builds that list anew once a game day, so a row is put back once a day (for up to 3 seconds after the day change the game's own number shows). The number counts for what the player sees and for the arrival of new families; it never makes a family leave. | `number`, `row`, `name`, `hook`, `redraw`. The step `row_once` lengthens a list of the game's from Lua: the riskiest step of the batch |
| Marks on building labels | `house_marks` 0.1.0 | While TAB is held, a building's label carries a word or two under the game's own content: "On fire", "Paused", "Damaged", the workers' rank, and marks other plugins ask for. At most two on a label. The player's buildings only. "No fuel" and "no food" are not built: the game's label shows those already. | `tab`, `hook`, `mark`, `run`, `hp`. Steps in order: `tab`, `hook_once`, `listen`, `look`, `mark_once`, `unmark_once`, `try` |
| Village scenes | `scenes` 0.1.0 | A service: a few adults (6 at most; a vigil 4) come together for 45 to 60 seconds of play: a gathering round a small fire, a feast round a table with bread, or a vigil before the church with the bell rung once. Everybody is handed back and every prop removed when it ends, fails, or the game is saved or loaded. Never soldiers, never anybody carrying goods, never in a storm, a fire or an attack. | `place`, `walk`, `prop`, `fire`, `bell`, `pray`, `anim`, `sweep`. First: `scenes_step { step = "look_world" }`. Riskiest: `fire_once` (a spawned emitter): save first |
| Carrying between regions | `carrying` 0.1.0 | One quiet line on a storehouse's or granary's own panel: send an amount of one good to another of the player's regions, one way. The goods leave at once, are on the road for the distance at 76 m a game day (a day at least), and go into a store with room there; what does not fit waits 5 days at the door and is then carried home. Carriers are reckoned in the plugin's book (20 a family, 3 families a load): nobody walks and no family leaves its work. A region keeps 1 food a head and its army's rations. The game's pack station is a barter of good for good, so this does not repeat it. | `take`, `give`, `room`, `families`, `panel`. First: `carrying_step { step = "look_regions" }`. `look_room` and `look_families` are new calls; `panel_once` is a new place for a widget |
| Supply orders | `contracts` 0.1.0 | About every 45 days a town of another lord (or, on a map without one, a merchant house) orders one to three goods the village made in the last 30 days, for the game's own price plus 15% in regional wealth, within about 30 days of accepting. The order stands on the trading post's panel with Accept and Deliver; at most three stand at a time. An order kept is good for the player's name; one broken costs a tenth of the reward and 2 points of good name. Only the player can take orders: the text says so plainly. No message. | `goods`, `offers`, `deliver`, `panel`. First: `contracts_step { step = "look_goods" }` (asks every finished building for its production). The panel line hangs at the same spot as carrying's: look at both together |
| Refugees | `refugees` 0.1.0 | After a calamity of the weather of severity 2 or 3 (a flood, a frost, a drought, hail or a late frost), a battle with 20 or more fallen, or a region changing its lord, one to three families may ask for shelter, with an even chance, on the village events' own card (no new message). Never in the first year, and at most once in a year and a half. Taken in, they eat from the stores at once and each day, and the region carries the row "Shelter given" (+5) while they wait; the game's own growth brings the households. Turned away: "Turned from the gate" (−2 for 20 days). It makes no `growPopulation` call. Without the approval rows no band comes. | `monthly`, `choice`, `feed`, `road`. First: `refugees_step { step = "look" }`. Asleep until `approval_rows` is proven |
| Winter feed | `winter_feed` 0.1.0 | While a great frost of severity 2 or more rages, and through a Long Winter (January to April), sheep, lambs, cows and calves need twice their animal feed. The number is one object for the whole game, so every lord's animals need the same. The game's own numbers come back when the winter is over. The starvation numbers are never written. | `read`, `write`, `flocks`. First: `winter_feed_step { step = "look_feed" }`. Unknown: on which day of a month the game takes the feed, so a frost of 2 to 6 days may cost nothing |
| Feast days | `festivals` 0.1.0 | Four feast days a year (Candlemas, May Day, Lammas, Martinmas). The reeve asks once before each, on the village events' own card: keep it, keep it poorly, or let it pass. A feast kept takes ale and food from the stores by the number of families, a few villagers gather (through `scenes`), and the region carries a row with the feast's name: +4 for 30 days (Martinmas 45), +2 if kept poorly. A promised feast the stores cannot lay: "No feast was kept", −2 for 15 days. Letting it pass costs nothing. A vigil in hard times has a switch of its own. Without the approval rows there is no feast. | `ask`, `take`, `row`, `scene`, `vigil`. First: `festivals_step { step = "look" }`. Needs `approval_rows` proven first; `scenes` for the gathering |

**Additions inside existing plugins**

| Part | Plugin | Once it is on | Switches (all false), first watched step |
|---|---|---|---|
| The waiting bar | `events` (section 14) | A small card in the claims list at the top right names a village message that waits unopened and shrinks as its days run out. | `make`, `hang`, `fill`, `box`, `remove`. Next: `events_step { step = "bar_once", go = true }` (a new kind of write). The read-only look found the claim card's class in memory with no claim up |
| Wild herds must be found | `herds` | In a new game, a wild herd in the player's land or in unclaimed land has no circle on the ground and no picture on the map until one of the player's people has been near it. A herd a hunting camp could work is always marked; the home region keeps its nearest herd unless "Your home region's herd too" is on. No herd of another lord's is touched. The game does not save the marks, so a loaded game shows every herd until the plugin's next look. | `look`, `hide`, `show`. First: `herds_step { step = "marks" }` (reads; with the paper map closed and again open, to learn which flag the game moves itself) |
| One militia limit for every lord | `fair_fight` (lever 5) | Setting "Militia squads a lord may raise", 3 to 12, the same number for the player and every other lord; 6 is the game's own, and then nothing is read or written. By the reading of the game's program the other lords obey the number; untested in play. | `MIL.PROVEN`: `read`, `player`, `lord`. First: `fair_fight_step { step = "look_limits" }` |
| The mood after a calamity | `weather` (section 17) | A named malus row after a calamity that killed or cost a building: −2, −3 or −4 for 15, 20 or 25 days. | No switch of its own: it asks `approval_rows.ready` and does nothing until that answers true |
| Moments of a tale acted out | `tales` | At a wedding, a harvest supper and the like, the tale asks `scenes.play` for a feast or a gathering. The tale goes on the same whether the scene is played or not. Setting "Act out moments of a tale in the village" (hidden). | `ACT.proven`. Waits for `scenes` |
| Gingerbread at the home bakery | `buildings_wip` (section 15) | The bakery of a burgage plot bakes gingerbread (item 326) beside bread, for every lord alike. | `read`, `bake`, `limit`, `offer`. First: `look_good`. Stop rule: if that look names a perk of the game's for it, the game has its own plan for the good |
| The offer of companies, counted | `companies` (section 19) | Nothing new for the player: a count in the records, and the read-only step `look_offers`. | The count and the look are in force (reads only). `reroll_once` is unwatched (`Pool.PROVEN.REROLL` false); no rule waits for it |

## Most fragile to game updates

Ranked from most to least likely to break when Manor Lords is patched.

| # | Feature (part) | Rating | Why: what it leans on | What a player would see |
|---|---|---|---|---|
| 1 | Everything (UE4SS loader) | High | UE4SS 4.0 finds the engine inside the game's exe; any exe patch can need a new UE4SS build | Nothing of the mod works: no rank lines, B is not ALT, the Mod page says the game is not running (no heartbeat) |
| 2 | Retinue screen display | High | Hooks on `retinueEditor_C` (`updateExpertise` and 5 more); auto-numbered widgets `TextBlock_596`, `ProgressBar_73`, `TextBlock_495`, `Image_262`, `Button_0`, `retinueSkill_1..15`, `skillTier_1..3` | Game's "sum / 1,000" and padlocked empty rows return; no rank, no "Defeated foes" lines; clicks do nothing |
| 3 | Diplomacy paragraphs and answers | High | Copies of `DT_Para` rows `peace_silver_offer_refuse`, `peace_offer_fulfill` and `need_silver`, written field by field (list layout once crashed the game); text template `peace_offer`; game tags `acquainted`, `at_war`, `requested_funds`, `peace_treaty`; `sendLetter`, `changeRelationTags` | New paragraphs missing or showing raw ids ("dd_insult"); lords silent; at worst a crash when rows are built at start-up |
| 4 | Diplomacy relations row | High | Letter-screen widget internals | "Current relations" collapsed again |
| 5 | Village events (and the weather's news, the aftermath events) | High | `DT_Quests` templates `restoring_the_peace_storyonly` and `weapons_delivery_complete`, text `spoils_of_war`; `questDirector:startQuestFromPreset` with 6 arguments; hooks `PawnCPP:acceptQuest` / `refuseQuest`; `MessageFullscreen_C` widget names | No events; or refusals not noticed (events sit until they lapse); effects not applied; the weather comes unannounced |
| 6 | Villager card and "Stop following" button | High | `BigTooltipGeneric_C` (`HeaderTextBlock`, `descr_RichTxt`), `menuButton_C` (`TextBlock`); pawn `hoverUnit`, `cursorMode` 2, `followMode`, `following`, `setFollowMode`; UE4SS key binds on Ctrl+K and the left mouse button. **No compat contract** | Clicks open nothing, or a card fills the screen or is cut off; no button; nothing in "Game updates" says why |
| 7 | Worker experience display | High | 6 hooks on inventory, tooltip and People-tab blueprints; `YieldModifierEntryWidget_C:InitEntry` with 6 arguments; `TextBlock_16`, `EditableName` / `TaskText` layout; post-hooks on `GetTotalProductivityValueInPercents` and `GetSummedYieldModifierValue` | Rank line, pop-up rows and People-tab labels vanish; Labor Speed figure no longer raised |
| 8 | Extreme weather | Medium-High | `TemporalComponent` sky fields and `isDrought` (written); building calls `setSleep`, `StartFire`, `collapseBuilding`, `demolish`, `eraseCrops`; unit `Speed`, `just_die`; `DT_Items.spoilageRate` (written); `buildingStats.flammable`; building-type and `ETaskType` numbers; `weatherDamage`; messages through row 5 | No omens; storms that never break; a lever set aside after a failed call; pauses or spoilage left for a while (put back when the feature stops or at the next start) |
| 9 | Worker experience effects | Medium-High | `ETaskType` numbers (25 and a 33-entry walk list); `targetRepetitions`, `Speed`; `ProductionTrackerComponent`; `ExpertiseComponent` | Nobody earns, or walking bonuses and earning go to the wrong activities; crafts no faster |
| 10 | Royal tax message / New Message count | Medium | Auto-generated `BndEvt__popupMessageWidget_Button_Accept_…` name; `popupMessageWidget_C:Construct` and the sweep over its live widgets; `messageType` wording; `DT_Popups` rows; HUD notification widget | Royal tax box empty and returning every time; all pop-up pictures hidden if `DT_Popups` vanishes; corner numbers overlap again |
| 11 | Travelling companies | Medium (High once messages are on) | `availableMercs[]` fields, `hiredMercs`, the `MercenaryCompany` struct; squads' `companyID`, `ownerPawn`, `unitArr`, `Control`; with messages, everything row 5 needs | No bands remembered, hires not noticed; with messages on, as row 5 |
| 12 | Farmhouse fields | Medium | `workAreaCenter`, `workAreaRange`, `workAreaRangeSq`, `workAreaLimited`, `setWorkArea` / `resetWorkArea`; field-activity numbers 1/2/3/7; crop numbers; `fieldArr`, `FieldPoints`; `WorkAreaText` | Picks ignored; farmhouse limited to the wrong fields until the safety valve lifts it; "Own fields" gone |
| 13 | Ox driving | Medium | `ETaskType` 10; `bType` 69; `building.oxen`, `assignedFamilyIDs`, `Tasks[1].targetUnit`; `Speed` | No plough-days; balks or the faster pace on the wrong work |
| 14 | Service records (incl. breaking) | Medium | Squad `isEngaged`, `engagementPercentage`, `deathTimes`; unit `fightingStance`, squad `Control`, `tacticalRetreat`, enemy `deathTimes`; writes `quirks[1]` | Battles not recorded, quirks never earned; Battles count frozen |
| 15 | Hunting and fishing reserve | Medium | the region's `get` / `is` / `setCraftingConsumptionLimit(ed)`; items 330, 9, 30, 32 under keys 318, 319; `Resource_Fish_C.amt` / `capacity`; wildlife squads `squadType` 5; jobs 3 and 66 | The reserve is never set; Herd/Pond row says the reserve could not be read |
| 16 | Records that follow the save | Medium | `PawnCPP:requestSaveFile`; `MyPawnCPP_BP3_C`; `GameInstance.savefileToLoad`; `TemporalComponent` | Every save shows the same mod records, or a load starts with none; no new lines in `log.txt` |
| 17 | Retinue experience | Medium-Low | `combatExperience`, `retinueSquadID`, `SquadComponent:GetSquad().unitArr`, stat fields `att` / `def` / … | Experience resets after a load; no bonus |
| 18 | Keys (ALT stand-in) | Low | Action `Alt`, axis `AltAxis`; `Default__InputSettings`; `alt_pressed_b`; `InputMappingManager` | B no longer removes roads |
| 19 | Skill tree logic, quirks, training | Low | Native unit fields (`quirks`, `meleeTraining`, `archeryTraining`, `rangedAtt`); quirk row names; UE4SS `RegisterKeyBind` | A renamed quirk has no effect; training stops growing; Ctrl+M/N do nothing |
| 20 | Villager life journal | Low | `workerFamilies[].familyMembers`, `assignedTo`, `familyHome`, `ConsumptionStatus`; `TemporalComponent` weather fields; no compat contract | The journal stops growing; the card's "since" line and grief lines go missing |
| 21 | Reports-only modules | Low | `buildingStats` flags, `W_HUD_BuildingContainer_C`, `policyWidget_C`, `W_HUD_ArmySkillButtonV2_C` | The "Unfinished parts" block blanks; nothing in play changes |
| 22 | Editor: Mod page, start-up window, save decoder | Low | Mod command and report names; the game's process name; Windows Forms; the game still writing Kraken saves | Blocks say the game could not report; no start-up window; a save the editor cannot open |

The compatibility check turns rows 2-21 from "half-working" into "switched off with a reason", except rows 6 and 20 (the villager module), which have no contract; neither have row 1 (UE4SS itself) and row 22 (the editor). Behaviour it cannot see (a value the game quietly resets, a renumbered task that still exists) still needs a player to notice.
