# The look of the mod: UI standard

How anything of ours is shown to the player. This is a set of decisions, not a survey. The evidence is in the knowledge store: `knowledge/landscape/ui-catalogue-of-the-downloaded-mods.md` (51 mods and our own, read offline on 13 December 2026). Where a line rests on opinion it says **judgement**. Where it rests on a picture, the file is named. Nothing here was tried in the game as part of writing it; a call marked **untried** must go through the usual step ladder first.

## 0. The rule above all others

**We draw nothing. We fill what the game already draws.**

Every mod in the survey that looks right takes a widget class of the game, creates it, and writes into it (Merchant Guild, Starting Resources, SunCorrection, Mod Configuration Menu, Manor Lords Co-op, Lebkuchen). Every mod that draws boxes and picks colours looks like a tool (RefugeesExpanded, Adaptive Retinue Manager, Mod Menu 160), however careful the layout. Our mod already works the first way. Keep it so.

In order of preference:

1. Write into a text, tooltip or row the game already shows.
2. Add a row, label or button of the **game's own class** to a game panel.
3. Create a whole game widget (its letter, its tooltip card, its scroll, its counter) and fill it.
4. Only if 1 to 3 cannot do it: a panel of engine boxes skinned with the game's textures and fonts by path. This needs the owner's yes each time.

## 1. You want to show X: use this

| You want to show | Surface | Place | How it is built | Why |
|---|---|---|---|---|
| A fact about a building, a person, a squad, a region | A line or row on that thing's own panel; detail in its tooltip | The game's panel for it | Rows by the game's own row maker where one exists (Lebkuchen: `CreateConsumptionWidget`); else a label constructed as the class of a text already in that row; `SetToolTipText` for detail | The player is already looking there |
| A thing the player may do to a building, region or lord | A button on that panel | Beside the game's own buttons (as "By the sword" in `claimOptions_HB`) | `menuButton_C` or the class of a neighbouring button; cost and reason in the tooltip; dimmed, never disabled, when it cannot be used | In-panel controls, no popup |
| A number the player sets | − / + or the game's arrow selector on the panel it belongs to | That panel, or the Settings tab if it is a preference | `W_MenuSpinner_C` (untried outside the menu) or two game buttons round a number | Owner's wish; Starting Resources shows it works |
| A preference or a dial | A row in our "Mods" tab of the game's Settings | Settings, "Mods" | As `domesday_settingsmenu.lua` does now | Paused, mouse only, already built |
| Something rare and global (mod list, templates, a report) | A button in the game's menu column | Title and pause menu | As `domesday_modsmenu.lua` does now | No key, no HUD clutter |
| A choice with real consequences that can wait | The game's message scroll, then the game's letter with two answers | The game's own | A quest row raised through the game (as `plugins/events` does) | The game queues, saves and translates it |
| A choice over several things at once (regions, offers) | One letter with a check-box list | The game's letter | Village Festivals' way (`knowledge/techniques/check-boxes-and-icons-in-a-message.md`), untried by us | One window instead of five |
| The result of something the player just did | Words on the button or panel he just used; else the game's banner | Where he clicked | Set the button's text or a status line; `playEventMessage` with a real title | He is looking there; no new window |
| Why something cannot be done | The tooltip of the dimmed button | On the button | `SetToolTipText` | Merchant Guild and our claims buttons do this |
| News with nothing to decide | A line in the game's log | The game's log | `addLog` | Leaves a record, interrupts nothing |
| A danger the player must not miss | The game's alert (sound and icon), then a log line | The game's alert place | `playAlertFromTag` (as `plugins/alerts`) | Strong, and still not a popup |
| Something running for a while (a feast, a calamity, a visit) | A card with a bar in the claims list, or a line on the HUD strip | The game's claims list | Village Festivals' way (`knowledge/techniques/progress-bar-in-the-claims-list.md`), untried by us | Visible the whole time, no message |
| Who a person is | The game's tooltip card beside the person | Follows the click | `BigTooltipGeneric_C` (as `plugins/villager`) | It is a tooltip; a tooltip card fits |
| A state of many buildings at once | A mark on each building's floating label while TAB is held | The game's labels | FamilyOverlay's way (`knowledge/techniques/widgets-on-building-floaters.md`), untried by us; needs a legend | Nothing on screen until asked |
| That something is there in the world | The thing itself (tents, a cart, a flag), its name on hover | The world | Plain mesh actors, as the company camp | Seen, not read |
| A name on the map | Text lying on the ground | The world | Districts' way (`knowledge/techniques/text-and-lines-on-the-ground-from-lua.md`), untried by us | Only for names |
| A new building, good or unit | The game's card, tooltip and window with our own picture | Build menu, tooltips | SunCorrection's way (`knowledge/techniques/a-new-building-type-from-lua.md`) | Indistinguishable from stock |
| A whole management screen | A game screen class refilled (as Merchant Guild refills the hire screen) | Opened from a button on a panel or the HUD | Needs the owner's yes | Last resort |

## 2. House style

### 2.1 Colours

The game's exact colours are **not known as numbers**. They live in the game's palette object and in 27 named text styles (`knowledge/techniques/the-games-own-text-styles-and-palette.md`); no mod reads them, and each mod's "parchment" and "gold" is its own guess (ten different sets are listed in the catalogue, section 16). So:

1. **Never type a colour when a sample exists.** A label added to a game row takes the font and colour of a text already in that row (Starting Resources copies a neighbour row and types no colour at all).
2. **Good, bad, selected, disabled are states and styles, not tints.** Use the game's style classes (`TextStyle_..._Positive`, `_Negative`, `RegionStatNumbers_Bad`) and text states (Default, Hovered, Pressed, Selected, Disabled) once they are tried. Until then: full opacity and the row's own colour.
3. **Opacity is not a colour.** Never draw text under 0.6 opacity on parchment; never use opacity to mean "secondary" for text.
4. **Where a colour must be typed today**, use only these, which are already in our two menu pages, and replace them when the palette has been read:

| Use | Linear value | Where it comes from |
|---|---|---|
| Heading, chosen item | (0.95, 0.72, 0.28) | `domesday_settingsmenu.lua` 61, `domesday_modsmenu.lua` 247. MCM uses (1, 0.65, 0.18), which in its screenshot `media/settings-controls.png` cannot be told from the game's own tab gold |
| Secondary text on a dark page | (0.78, 0.74, 0.66) | `domesday_settingsmenu.lua` 60 |
| Hint under a row | (0.53, 0.53, 0.53) | MCM `Scripts/view.lua` 205 to 213, seen in the same screenshot |
| Thin rule between sections | (0.60, 0.53, 0.41) at 0.40, 1 px | MCM `view.lua` 288 to 304 |
| Dark band behind small light HUD text | sRGB 16,14,10 at 0.64, with a soft edge | SunCorrection `sun_correction_compass_view.lua` 14, 91 |

5. No pure red, no pure green (FamilyOverlay's dots are the loudest thing in the survey and fail for red-green colour blindness). No colour value above 1.0 (it glows on HDR).
6. A colour written as sRGB must be converted to linear before it is set, or it comes out pale (Districts' note; the Ledger and Regional Transfer convert with the true curve).

### 2.2 Fonts and sizes

Use the font of the widget you are in. Where a font must be named, these are the game's own, by path, found with `StaticFindObject` and never loaded:

| Use | Font | Seen in |
|---|---|---|
| Body | `/Game/UWG/fonts/CombinedFont_SemiBold` | Steward's Ledger, MLE Console |
| Headings | `/Game/UWG/fonts/CombinedFont_Mikadan` | MLE Console |
| Letter titles | `/Game/UWG/fonts/CombinedFont_Letter` | Regional Transfer |
| Columns of figures | `/Game/UWG/fonts/SairaCondensed-Bold_Font` | Steward's Ledger |
| Text in the world | `/Game/NotStronghold/Fonts/Goudy_Mediaeval_DemiBold_Font` | Districts |

Never the engine's default font (Adaptive Retinue Manager and RefugeesExpanded use it; it is what makes them look like tools).

| Text | Size | From |
|---|---|---|
| A settings row's label | 16 | the game's own Settings rows (`domesday_settingsmenu.lua` 13) |
| The line of meaning under a row | 13 (0.84 of the label, never under 12) | ours 694; MCM `view.lua` 205 |
| Any text in a panel the player must read | never under 12 | **judgement**; the Ledger's 9 to 11 is too small |
| One to three letters on the HUD | 10, with a black shadow at 0.65 | SunCorrection |
| Text in a game row, letter, card or tooltip | whatever that widget has; do not set it | |
| Letters on the ground | 480 cm for an area, 360 cm along a road | Districts ("280 small and faint") |

Sentence case everywhere. No capitals for emphasis, no letter spacing (quiet lettering).

### 2.3 Spacing and sizes

| Thing | Value | From |
|---|---|---|
| Settings row padding | top 6, bottom 6; 12 between label and control | ours 683 to 689; the game's own row has 12 |
| Meaning under a label | 2 above it | ours 695 |
| A label added beside a game text | 6 to the left of it, centred on the line | `workshop_expertise/plugin.lua` 2280 |
| Check box to its text | 12; row 5 above and below | Village Festivals `main.lua` 894, 905 |
| Card to the first button under it, button to button | 6 | `companies/camp.lua` 802 |
| A floating card's width before it has measured itself | 460 | `companies/camp.lua` 799 |
| The game's letter text box | 584 wide; a list inside may widen it to 784 | Village Festivals `main.lua` 942 |
| A row on the New Game screen | 36 high, header 40, icon 32 by 28, caption 0.48 / control 0.52 | Starting Resources |
| A HUD strip | 35 high, 3 above its game sibling, as wide as it | SunCorrection |
| Screen margin for anything floating | 24, and never in the top 8 % or bottom 15 % | `companies/camp.lua`; `traders/post.lua` 29 |
| A side panel, if ever | at most 30 % of the width, anchors in per cent | Regional Transfer |

**Every added label has a width limit** and is cut with an ellipsis when it does not fit; the full text goes into the tooltip. Reserve the width of the widest value for a number that changes, so the row does not jitter (MCM `view.lua` 268). Sizes are in per cent of the window or come from the game's own layout; a fixed pixel size is allowed only inside a game canvas that the game scales.

### 2.4 Borders and frames

We draw none. A row needs no frame. If a panel of our own is ever approved: the game's `frame_window_paper_04`, the inventory window's frame and header materials (MLE Console lists them by path), a 1 px rule between sections. A soft-edged band behind small light text, never a hard rectangle (SunCorrection: "looked like bands").

### 2.5 Icons

- The game's own, by name: flat icons in `/Game/ManorLords/UI/Icons/Flat/`, inline in rich text as `<img id="..."/>` (`Approval`, `Families`, `treasury`, `church`, `Warn`, `ItemId_n`).
- An amount is an icon and a number, not a word in capitals: `<img id="treasury"/> 25`, not "25 SILVER".
- A new good or building gets one icon at the game's icon path (Lebkuchen), in the game's style.
- No emoji, no bullet characters as marks (FamilyOverlay's "●" does not match the label's lettering).
- A coloured mark always has a legend or a tooltip.

### 2.6 Pictures

- A letter with a choice has one painting. It is what makes Village Festivals and Shelter Seekers look finished (`Images/ostern_voll.jpg`, `Artworks/winter_hearth.jpg`).
- Style: muted, painted, like the game's event art; for cards and tooltips the manuscript-miniature style (SunCorrection `Assets/sundial_card.png` cannot be told from a stock card). **Judgement:** a glossy, saturated picture makes the whole window foreign (RefugeesExpanded `assets/refugees_banner.png`).
- No lettering, signature or mark anywhere in the picture (Shelter Seekers' has captions in the corners).
- Proportions: build card 1:2 (512 by 1024); building description about 2.8:1; army portrait 484 by 772; letter painting about 16:9 at 1408 by 768.
- Weight: under 500 KB each, **judgement** (Shelter Seekers ships 48 MB for 17).
- One picture per kind of event, not per event.

### 2.7 Game widget or our own

| Need | Game class |
|---|---|
| A letter with answers | `MessageFullscreen_C` through a quest row |
| "A message waits" | the game's scroll (`questMessageElaborate_C`) |
| A card of text beside something | `BigTooltipGeneric_C` |
| A button on a panel or under a card | `menuButton_C` |
| A button in the menu column | the class of the Quit button |
| A settings row | `localizedTextBox_C` + `MLDefaultCheckbox_C` / `MLDefaultSlider_C` / `MLDefaultRadioButton_C` |
| A tab in Settings | `MLStyledRadioButtonB_smaller_C` |
| Arrows round a value | `W_MenuSpinner_C` (untried by us) |
| A section header on a menu page | `W_Menu_HeaderBar_C` (untried by us) |
| A running thing with a bar | `currentClaimingWidget_C` (untried by us) |
| A counter on the HUD | `W_HUD_MercenaryCompanyV2_C` (untried by us) |
| A short notice | `playEventMessage`; the ribbon of `genericAchievement_EventMessage_C` (untried by us) |
| A tooltip on an answer | `ChoiceTooltip_C` (untried by us) |

Build our own only when no row of this table fits, and then by section 0, point 4.

## 3. Wording

1. Plain words a villager's steward would use. No mod name, no file name, no key name, no field name in anything the player reads. (Worst case in the survey: a banner titled "UnifiedLoot" reading "Hotkey worked: units=%d dead=%d ...".)
2. **Title**: 2 to 6 words, sentence case ("A pedlar at the gate").
3. **Letter body**: two short paragraphs, 45 to 60 words in all: what happened, then who asks what. No numbers and no game terms in the story (Shelter Seekers).
4. **What it costs or gives**: one line after the story, icon and number. The consequence of each answer goes in that answer's tooltip, one sentence.
5. **Answers and buttons**: verb first, 1 to 3 words ("Offer shelter", "Turn them away", "Buy his tools"). Never "OK", "Yes", "No", "Understood" when a verb says more.
6. **A button that cannot be used says why on itself or in its tooltip** ("One contract at a time"). A refusal is what is missing, then what to do: "Not enough influence. 12 more needed."
7. **A status says what happens next**: "The squad will take spears at the next rally."
8. **Say what is not done** when the player might assume it: "Goods are not reserved."
9. **Empty states are written out**: "No company is camped here."
10. **Settings**: the unit in the group heading ("Crops, yield per 100 plants"), the row is one noun ("Wheat"), the meaning in one sentence under it, the default shown ("Default: 12").
11. **Numbers**: whole numbers; "+3" and "−3" with the sign; "3 of 9"; "3 days", "1 day"; "12%" as the player's language writes it; thousands the game's way; a dash when unknown. The time left as "about 3 days left", "almost over".
12. No exclamation marks, no "..", no capitals for a whole word.
13. Every text goes through the plugin's language file. A text with a tag (`<h>`, `<img .../>`) is checked in every language: a broken tag shows as raw text (the Unofficial Patch exists mostly to repair such tags in the game's own texts).
14. A line that replaces a game line is no wider than the original (Co-op: a longer text on the "Game Paused" line was cut off).

## 4. Behaviour

**Opening and closing**
- Everything can be reached and closed with the mouse alone.
- A key is a second way, never the only way. Keys are Ctrl+letter or a plain letter, set in the Settings tab. No F-key, no ALT, no Insert.
- A thing opens where the player clicked and closes on a click elsewhere, on Escape, and when the map, a menu or a cinematic opens.
- Rare things live in the menu column or the Settings tab, not on the HUD.

**Interruptions**
- The mod never opens a window by itself. A choice is announced by the game's scroll and opens when the player clicks it.
- **One budget for all plugins** (**judgement**, to be tuned with the owner): at most one of our letters waiting at a time; at least 10 game days between two of our letters, whichever plugin sends them; at most 4 in a game year at default settings. What does not fit waits or becomes a log line.
- A letter is only for a choice. News is a log line. A danger is the game's alert plus a log line. The answer to a click is written where the click was.
- Banners: one at a time, at least 2.5 s apart, dropped if older than 30 s, a newer state replaces a waiting older one (Co-op's queue).
- Nothing on the day a game is loaded or begun.
- The same thing is never said twice: one notice per spell, re-armed only when the state has clearly ended (as the "People are leaving" alert does).

**Pause, load, repeats**
- We do not pause the game. Where a game window pauses, it is the game that pauses; if we ever must, by game speed, never by the engine's pause, and the old speed is put back.
- A window that was open is gone after a load and is not replayed. A notice that was due is not replayed after a load.
- Widgets are kept by name, never as objects; after a load they are found again.
- Opening twice shows one. Clicking twice does one thing.

**Asking "are you sure"**
- The button rewords itself ("Click again to send them away") for 5 to 6 s; a second click no sooner than 0.7 s later does it. No dialog.
- A separate confirm window only for something costly that cannot be undone.

**What must never be covered**
- The top bar, the bottom bar (the top 8 % and bottom 15 % of the screen), the date and speed controls, the game's own message scroll, the selected building's panel, the minimap.
- Nothing of ours sits over the middle of the screen unless the player opened it.
- A HUD piece of ours is the sibling of a game widget and copies its visibility, opacity and transform, so it hides and fades with the game's HUD.
- Anything that only shows takes no clicks (visibility 3 or 4).

## 5. Verdicts

| Style | Verdict | Best example | Worst example |
|---|---|---|---|
| Text, row or button of the game's class on a game panel | **Use, first choice** | Starting Resources `Scripts/resource_setup_view.lua` 62 to 196; Lebkuchen `Scripts/main.lua` 162 to 185 | Our People tab label, `workshop_expertise/plugin.lua` 2254 to 2292 (unbounded, pale) |
| Tooltip on a game widget | **Use, always** | Merchant Guild ("Goods are not reserved; exports and consumption continue.") | FamilyOverlay: coloured dots with no tooltip and no legend |
| Rewording a line the game shows | **Use** | Co-op's pause line, `coop_ui.lua` 651 to 683 | SpendInfluenceMod: a button that costs something new and does not say so |
| Tab in the game's Settings | **Use** for every preference | MCM `Scripts/view.lua` (picture `media/settings-controls.png`) | psiae's SAVE / RESET pages |
| Button and sub-menu in the menu column | **Use** for rare, global things | Co-op `coop_ui.lua` 185 to 245 | Mod Menu 160: INSERT key and an overlay |
| The game's letter with two answers, raised as a quest | **Use only when** there is a real choice | Village Festivals `Scripts/main.lua` 981 to 1072 (painting, check-box list); Shelter Seekers `Scripts/stories.lua` (wording) | A letter with one "Understood" button; our weather's arrival and toll letters |
| The game's scroll announcing a waiting letter | **Use** with every letter | Shelter Seekers `Scripts/notifications.lua` 86 to 232 | Any window that opens by itself (RefugeesExpanded) |
| The game's banner | **Use only when** answering the player's own action, or for a state that passes | Co-op's queue `coop_ui.lua` 44 to 67; Adaptive Retinue `scripts/main.lua` 29 to 36 | Battlefield Loot `UnifiedLoot/Scripts/main.lua` 1075 to 1169 |
| Ribbon notice | **Use only when** saying why something was refused | Shelter Seekers `notifications.lua` 30 to 85 | |
| Line in the game's log | **Use** for all news | Return of the Deer Herds `DeerHunting/Scripts/main.lua` 44; our weather | Text only in UE4SS.log (ManorBuildFreedom, MLTweaks) |
| The game's alert | **Use only when** the game could be lost by not looking | Our `plugins/alerts/plugin.lua` | |
| Card or line in the claims list | **Use only when** something runs for days | Village Festivals `Scripts/festbar.lua` | |
| HUD strip beside a game widget | **Use only when** it is useful every minute | SunCorrection `Scripts/sun_correction_compass_view.lua` | A hard dark rectangle (its own version 0.3.0) |
| HUD button | **Use only when** a screen is opened several times an hour | Merchant Guild's coin in `mainTabButton_C` | The Ledger's caption with a key name in it ("LEDGER · Y1 Mar · F3") |
| The game's tooltip card floating beside a thing | **Use only when** it is information about that thing, without a menu of buttons | Our villager card, `plugins/villager/plugin.lua` | Our camp and trader cards with four buttons, `companies/camp.lua` 789 to 877 |
| Marks on building labels while TAB is held | **Use only when** with a legend and soft colours | FamilyOverlay (the idea) | FamilyOverlay (pure red and green, no legend) |
| Text and lines on the ground | **Use only when** naming places | Districts (sizes, font, dashes) | Names typed in the console |
| A game screen class refilled as a board | **Use only when** the owner asks for a management screen | Merchant Guild (`mercenaryScreen_C`) | |
| Side panel beside the running game | **Use only when** it is a reference the player reads while playing; dark, at most 30 % wide, text 12 or more | Steward's Ledger `Scripts/native_ui.lua` | ModMenu's default navy theme with web-blue buttons, `shared/ModMenu/ModMenu.lua` 916 to 1000 |
| Full-screen window of engine boxes | **Never** without the game's skin and a mouse door | MLE Console's skin, `Scripts/console_panel_skin.lua` | Adaptive Retinue Manager (engine font, Ctrl+F10 only) |
| Popup drawn by hand | **Never** | | RefugeesExpanded `Scripts/main.lua` 1477 to 1649 |
| A menu dialog class used in play | **Never** | | Village Festivals' fallback, `main.lua` 1084 to 1223 |
| Overlay outside the game's widgets | **Never** | | Mod Menu 160 (Dear ImGui) |
| Confirm by rewording the button | **Use** | Co-op `coop_ui.lua` 254 to 316 | A key pressed twice with nothing shown (Districts) |
| Confirm card | **Use only when** costly and final | Regional Transfer ("Delete route?" / "Delete") | |
| A file the player edits | **Never** for anything changed more than once | | A hotkey only in a JSON file (Steward's Ledger) |
| The console | **Never** for players | | Districts' names; all console mods |

## 6. Do not

From what the authors say went wrong, in their own comments and changelogs:

1. Do not use a menu's dialog class in play: the background did not fit after three tries (Village Festivals).
2. Do not trust the pause flag at high speed, and do not use the engine's pause: the game ran on behind the window (Village Festivals); the speed display does not know (RefugeesExpanded).
3. Do not leave a closed window alive: it flashed up again later. Collapse, zero opacity, remove (Village Festivals).
4. Do not put a hard dark rectangle behind HUD text: it "looked like bands" (SunCorrection).
5. Do not let a label translate twice: a selector lower-cased and re-translated the text until its "localized" flag was switched off (Starting Resources; MCM does the same).
6. Do not write a longer text into a game line than it held: it is cut off (Co-op).
7. Do not put a new button next to a dangerous game button without a guard: one click ended a session for three players (Co-op).
8. Do not keep a widget across a load: it was read after the engine freed it (Co-op). Do not trust an address alone to know your own button (Co-op).
9. Do not open the pause menu from Lua: it crashed (Co-op).
10. Do not ship developer popups, test labels or diagnostic keys switched on (RefugeesExpanded had to remove them).
11. Do not draw outside the game's widget system: it needs its own HDR correction, font scale and input capture, and still "looks washed out" (Mod Menu 160).
12. Do not set sRGB numbers as they are: the colours come out pale (Districts).
13. Do not rebuild a panel under a click that is still held, and do not poll for clicks slower than a click lasts (ModMenu).
14. Do not make the only door a key (Adaptive Retinue Manager, Districts, Battlefield Loot).
15. Do not answer only in UE4SS.log: the player sees a key that does nothing (ManorBuildFreedom, MLTweaks).
16. Do not pass a whole style structure or call the setter for focus and wrap on a constructed widget: both stopped a mod at start (MLE Console; `knowledge/techniques/lua-built-panel-rules-from-mle-console.md`).

## 7. Before it ships

- [ ] It is on the game's own panel, or the reason it is not is written down.
- [ ] Every widget is a game class; no colour is typed that a sample could give.
- [ ] No text under size 12 in a panel; no text under 0.6 opacity; no whole word in capitals; no exclamation mark.
- [ ] Every added label has a width limit and a tooltip with the full text.
- [ ] Checked on a farmhouse, a burgage plot with a workshop, a storehouse and an empty building; with the longest name and the longest translation; at 1280 by 720 and at 1920 by 1080.
- [ ] Reached and closed with the mouse alone. Any key is Ctrl+letter or a plain letter and is listed in the guide.
- [ ] It opens nothing by itself. A letter has a real choice; everything else is a log line, an alert or words on the panel.
- [ ] It counts against the shared message budget.
- [ ] Each answer's consequence is in its tooltip; amounts are icon and number.
- [ ] Nothing covers the top bar, the bottom bar, the scroll, the selected panel.
- [ ] After a load: nothing is replayed, nothing is doubled, the widgets are found again.
- [ ] Switched off, it puts back every game text and every game widget it touched.
- [ ] Every text is in the language file; every tag closes in every language.
- [ ] The screen's texts and hidden widgets were looked at in the game, not only the code.

## 8. Changes to our own mod, most valuable first

1. **The People tab** (`plugins/workshop_expertise/plugin.lua`, `setTimeLabel` 2254 to 2292 and `syncPeopleTab` 2346 to 2447; the building panel's People tab, worst on a farmhouse). The label beside a name is unbounded and at 60 % opacity; on a farmhouse the ox phrase is added and the width guard is switched off on purpose (2388, 2406). Change: beside the name only the rank word ("Journeyman"), at full opacity in the row's own text style, inside a box with a width limit and an ellipsis; the time in the trade and the ox-driving level go into the row's tooltip; ox drivers get one summary row at the foot ("Ox drivers: 1 apprentice, 1 novice"); the farmhouse exception at 2388 and 2406 is removed. At most three of our rows at the foot of any People tab.
2. **One message budget** (`plugins/events/plugin.lua` `Bridge.eventsTell` 2328 to 2341 and the `news.tell` service at 4553; `plugins/companies/plugin.lua` 54 to 80 and 2227; `plugins/traders/plugin.lua` 1771; `plugins/tales/plugin.lua` 408; `plugins/diplomacy/plugin.lua` 41). Make `news.tell` the only way any plugin raises a letter, with the budget of section 4 in one place and one pair of settings ("Shortest wait between two messages", "Most messages a year").
3. **Weather sends one letter, not three** (`plugins/weather/plugin.lua` 853 to 909; the game's message window). The warning stays a letter only when the player can still do something; the arrival becomes the game's alert and a log line; the toll becomes a log line and a line in the end-of-game story. The running calamity shows as a card in the claims list (untried).
4. **The company camp and the trader stop being popup cards** (`plugins/companies/camp.lua` 789 to 877; `plugins/traders/post.lua` 343 to 418). The hover name stays. Trade, camp followers and "send them away" move to buttons on the game's own screens: the company's card on the hire screen, the trading post's panel. The quartermaster's offer every 8 days is not sent; it waits at the camp.
5. **Event texts** (`plugins/events/plugin.lua` 886 to 892, 979, and `dress` at 1291 to 1296; the game's letter). Amounts as icon and number instead of "<h>25 SILVER</>"; instead of clearing the answers' tooltips, write each answer's consequence into them.
6. **Paintings for the letters** (new files; `plugins/events`). Eight to ten pictures, one per kind of event, by the rules of 2.6, set on the letter's picture as Village Festivals does (untried by us).
7. **The Settings tab's rows** (`Scripts/domesday_settingsmenu.lua`, `row` 679 to 699 and the slider at 785). Show "Default: n" in the meaning line, the number beside the slider in a box of reserved width, and a "Reset" word per row that is dimmed at the default. Give the villager's card its own group there, so that no setting a player needs exists only under an internal name in the outside editor (`PLAYER_GUIDE.md`, "A villager's card", Settings).
8. **States instead of opacity** (`plugins/retinue_ui/plugin.lua` `dimOpacity` 0.35 at line 28 and 455 to 613; `plugins/claims/plugin.lua` 564, 788; `plugins/fair_fight/plugin.lua` 2377, 2587; `plugins/breed_release/plugin.lua` 815). First try `SetTextState` and the game's style classes on one label in the live game; if they hold, use them for locked, chosen and bad. Buttons that must keep their tooltip stay dimmed, but never under 0.5.
9. **Read the game's palette once** (a read-only step in the live game; no file of ours changes until it is done). Names and values of `PaletteColors`, `PaletteFonts`, `PaletteFontSizes`, and the paths of the `TextStyle_*` classes. Then replace the table in 2.1 and the sizes in 2.2 with the game's own.
10. **A legend wherever a mark or a shade carries meaning** (the retinue screen's bright, half and faint slots: `plugins/retinue_ui/plugin.lua` 520): one line under the tiers, "bright: chosen; half: can be chosen; faint: locked".
11. **The outside editor's Mod page** shows reports "as the mod writes them" and settings by internal names (`PLAYER_GUIDE.md` section 10). Give each a label and a sentence. Last, because it is outside the game.
