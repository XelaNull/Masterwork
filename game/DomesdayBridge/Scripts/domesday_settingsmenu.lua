-- domesday_settingsmenu.lua: a "Mods" tab in the game's own Settings screen, where the player changes the Domesday
-- mods' settings inside the game. Platform part (Scripts\), written 2026-12-05. Loaded by commands.lua
-- (Bridge.loadModules) after the Mods page; its pass runs from its own task at the foot of this file.
--
-- The game's Settings screen (read in the live game, 2026-12-05; research\settings_menu.md has the whole anatomy):
--   * one widget, quickSettings_C (/Game/UI/HUD/quickSettings). One lives in the HUD (MainUICPP_C.quickSettings) and
--     one in every main/Escape menu (mainMenu_widget_C.menu_settingsWrapper_fullscreen.quickSettings).
--   * its tabs are a HorizontalRadioSelect_C (AutoSettings' radio select): q.HorizontalRadioSelect (top) and
--     q.HorizontalRadioSelect_bottom, each with five MLStyledRadioButtonB_smaller_C buttons in .ButtonContainer
--     (Gameplay, Graphics, Audio, Controls, Accessibility). A tab calls q:changeCategory(n).
--   * the pages are five VerticalBoxes in q.scrollbox_main: settings_gameplay, settings_graphics, settings_audio,
--     settings_controls (holds settings_camera), settings_language_accessibility (and SECRET_VB, collapsed).
--   * a row is a HorizontalBox: a localizedTextBox_C label (FontSize 16; slot Auto, padding right 12, centred) and a
--     control (slot Fill, right-aligned): MLDefaultCheckbox_C (on/off), MLDefaultSlider_C (numbers),
--     DefaultRadioSelectSetting_C / ML_DefaultRadioSelectSetting_C (choices; their buttons are MLDefaultRadioButton_C).
--     The radio-select settings are tied to a console variable (CVarName, bAutoApply, bAutoSave), so ours are NOT
--     made from them: a choice here is a row of MLDefaultRadioButton_C buttons we make and answer ourselves.
--
-- What this file does:
--   * the tab: a MLStyledRadioButtonB_smaller_C made by us, added at the end of both tab bars, labelled "Mods".
--   * the page: a VerticalBox of our own in q.scrollbox_main. Our tab hides the five game pages and shows ours; any
--     game tab (or the screen opening again) puts them back as they were and hides ours.
--   * the page lists each mod that has in-game settings (title, what it does, a Show/Hide button). Shown, a mod's
--     settings follow as native rows: label, the setting's meaning under it, and a checkbox, a slider or a row of
--     choice buttons. Several mods can be open at once (opening one no longer closes another: the list jumped).
--     The mods stand in themed groups (Bridge.Plugins.GROUP_LIST), each under a gold heading.
--   * a change is written through Bridge.commands.settings_set, the very command the editor's Mod page sends: it
--     writes data\settings.lua and restarts that feature (Bridge.reloadFeature), so the change takes effect at once
--     and the editor shows the same value. Nothing else is written, no message is shown.
--
-- Rules kept (BRIDGE_GUIDE.md): no LoadAsset ever (every class used here is loaded whenever a Settings screen
-- exists); nothing inside a hook but a table look-up, except putting the game's own pages back on show
-- (SetVisibility on six widgets; see restoreNow); all real work is queued with Bridge.after; classes are checked
-- before fields are read; objects are kept by full name only; returned structs are copied to plain numbers.

local S = Bridge.SettingsMenu or {}
Bridge.SettingsMenu = S
S.mine = S.mine or {}          -- full name of a widget we made -> { kind = "tab"|"expand"|"bool"|"num"|"choice"|"reset", ... }
S.screens = S.screens or {}    -- quickSettings full name -> { page = full, cats = { name -> visibility }, showing = bool }
S.texts = S.texts or {}        -- full name of a text we made -> { s, wrap, colour } (written again after the game's PreConstruct)
S.state = S.state or { made = 0, shown = 0, sets = 0, refused = 0 }
S.open = S.open or {}          -- module -> true: the mods whose settings are open
if S.expanded then S.open[S.expanded] = true; S.expanded = nil end     -- (the one open before this file was reloaded)
S.resetArmed = S.resetArmed    -- { module, at }: "Back to defaults" pressed once; a second press within 5 s resets

local LIB = "/Script/UMG.Default__WidgetBlueprintLibrary"
local QS_CLASS = "/Game/UI/HUD/quickSettings.quickSettings_C"
local TAB_CLASS = "/Game/UI/StyledAutoSettings/MLStyledRadioButtonB_smaller.MLStyledRadioButtonB_smaller_C"
local RADIO_CLASS = "/Game/UI/Common/MLDefaultRadioButton.MLDefaultRadioButton_C"
local CHECK_CLASS = "/Game/UI/Common/MLDefaultCheckbox.MLDefaultCheckbox_C"
local SLIDER_CLASS = "/Game/UI/Common/MLDefaultSlider.MLDefaultSlider_C"
local TEXT_CLASS = "/Game/Translation/localizedTextBox.localizedTextBox_C"
local TAB_PRESS = TAB_CLASS .. ":BndEvt__MLStyledRadioButtonB_smaller_textButton_K2Node_ComponentBoundEvent_3_onReleased__DelegateSignature"
local RADIO_PRESS = RADIO_CLASS .. ":BndEvt__MLDefaultRadioButton_textButton_K2Node_ComponentBoundEvent_1_onReleased__DelegateSignature"
local CHECK_CHANGE = CHECK_CLASS .. ":BndEvt__MLDefaultCheckbox_CheckmarkControl_K2Node_ComponentBoundEvent_0_OnCheckBoxComponentStateChanged__DelegateSignature"
local SLIDER_RELEASE = SLIDER_CLASS .. ":BndEvt__MLDefaultSlider_SliderControl_K2Node_ComponentBoundEvent_1_OnMouseCaptureEndEvent__DelegateSignature"
local TAB_LABEL = "Mods"
local CATS = { "settings_gameplay", "settings_graphics", "settings_audio", "settings_controls", "settings_language_accessibility" }
local BARS = { "HorizontalRadioSelect", "HorizontalRadioSelect_bottom" }
local DIM = { SpecifiedColor = { R = 0.78, G = 0.74, B = 0.66, A = 1.0 }, ColorUseRule = 0 }
local GOLD = { SpecifiedColor = { R = 0.95, G = 0.72, B = 0.28, A = 1.0 }, ColorUseRule = 0 }

-- ---------------------------------------------------------------- the in-game settings (research\settings_menu.md)
-- Labels, ranges and help are the editor's own (editor\web\modcatalog.js), so both say the same. Only what a player would
-- tweak mid-play is here: switches, strengths, how often, how many messages. The rest stays in the editor.
-- A row: { key, label, help, min, max, step, unit, scale } (a number: shown = value x scale), { key, label, help }
-- (on/off), { key, label, help, choices = { { value, label }, ... } }, or { group = "heading" }.
-- help = nil: the setting's meaning from the platform's settings meaning service (the comment in the mod's file).
-- help = false: no meaning under the label (the label IS the mod's own text for the setting, already translated in
-- the mod's language files; T finds it there).
-- A plugin with settings that has no entry here still shows: its rows are made from its own settings (S.autoEntry),
-- and since 2026-12-13 the plugin can say there all a row here says (label, step, unit, scale, choices, group).
local CATALOG = {
  { module = "weather", title = "Weather",
    about = "Harsher weather and the calamities the game lacks, each with an omen, a toll and an aftermath.",
    rows = {
      { key = "ENABLED", label = "Active", help = "Off: every pause, change of pace and spoilage the weather made is put back, and nothing more happens." },
      { key = "LEVEL", label = "How hard the weather is", help = "Harsh: one or two calamities a year, light. Brutal: three or four, severe, and the weather itself can kill. Extreme: something every season. Off: the game's own weather only.",
        choices = { { "off", "Off" }, { "harsh", "Harsh" }, { "brutal", "Brutal" }, { "extreme", "Extreme" } } },
      { key = "TELL", label = "Warnings and damage reports as messages", help = "Shown through the village events, which must be on. Off: the weather still comes, unannounced." },
      { key = "FREQUENCY", label = "How often", help = "Multiplies how often calamities come, within the limits of the level.", unit = "×", min = 0.1, max = 5, step = 0.1 },
      { group = "The calamities" },
      { key = "THUNDERSTORM", label = "Great thunderstorms", help = "Spring and summer. Lightning, fires (most often where the wells cannot reach), and at brutal and above people struck in the open." },
      { key = "HAILSTORM", label = "Hail", help = "Summer. Flattens standing crops; what is harvested in time is safe." },
      { key = "GALE", label = "Great gales", help = "Autumn and winter. Scaffolding and roofs come down; the fallen trees give firewood." },
      { key = "FLOOD", label = "Deluge and flood", help = "Spring and autumn. Days of rain, damp stores, mud in the lanes, the lowest fields drowned." },
      { key = "DROUGHT", label = "Drought and wildfire", help = "Summer. The game's own drought withers crops and shrinks ponds; dry thatch catches fire." },
      { key = "GREAT_FROST", label = "The great frost", help = "Winter. Snow and bitter cold; firewood burns fast, and houses without it freeze." },
      { key = "LATE_FROST", label = "Late frost", help = "Spring. Kills the young shoots in fields sown too early; in a year without a summer, grown crops as well." },
      { key = "YEARS_OF_WRATH", label = "Bad years", help = "A year in which calamities come thicker. Now and then at Brutal, most years at Extreme." },
      { group = "Most one calamity may take (-1: as the level sets it)" },
      { key = "MAX_BUILDINGS", label = "Buildings", help = "Set alight or brought down by the calamity. The level's own: 1, 2, 5. Fire that spreads, or that the game's own lightning starts, is not held to this; it is named in the toll.", min = -1, max = 20, step = 1 },
      { key = "MAX_DEATHS", label = "Lives", help = "The level's own: 1, 3, 8. Those the weather kills and those crushed under a falling roof. The retinue and soldiers are never touched, nor the last adult of a household. The game's own cold in a great frost is not held to this; its dead are named in the toll.", min = -1, max = 30, step = 1 },
      { key = "MAX_FIELDS", label = "Fields", help = "The level's own: 1, 2, 4.", min = -1, max = 20, step = 1 },
      { key = "MAX_STORE_PCT", label = "Share of a store", help = "Firewood burned in the frost, grain soaked in the flood. The level's own: 10%, 20%, 40%.", unit = "%", min = -1, max = 100, step = 1 },
      { group = "What the weather may do (an effect not yet tried on this install does nothing)" },
      { key = "USE_PAUSE", label = "Outdoor work stops", help = "Workplaces in the open are paused while a storm lasts, and woken after." },
      { key = "USE_PACE", label = "Walking pace changes", help = "People hurry through a thunderstorm and trudge through mud and snow." },
      { key = "USE_SHELTER", label = "People run home", help = "People caught out of doors in a storm of severity 2 or more make for home." },
      { key = "USE_SKY", label = "Make the sky match", help = "The sky is made to match the calamity. Off: a calamity waits for the game's own weather to match, and may pass by." },
      { key = "USE_THUNDER", label = "Lightning", help = "The game's own lightning strike." },
      { key = "USE_FIRE", label = "Fires", help = "The game's own fire, fire fighting and spread." },
      { key = "USE_STORES", label = "Stores lost", help = "Firewood burned in the cold, grain soaked in the flood." },
      { key = "USE_SPOIL", label = "Damp stores", help = "Food spoils faster while a deluge lasts." },
      { key = "USE_DROUGHT", label = "Drought withers crops and shrinks ponds", help = "Sets the game's own drought, which withers crops and shrinks ponds itself." },
      { key = "USE_CROPS", label = "Crops lost", help = "A field's standing crop is lost; the ploughing is kept." },
      { key = "USE_DEMOLISH", label = "Scaffolding blown down", help = "Unfinished building work is taken down by the game's own demolish, with the game's own refund." },
      { key = "USE_COLLAPSE", label = "Roofs fall in", help = "Brutal and above. A roof can fall in and crush a worker, but never beyond the limit on lives above; anyone crushed is named in the toll." },
      { key = "USE_DEATH", label = "Deaths", help = "Brutal and above: people struck by lightning, frozen, drowned, or under a falling tree." },
      { key = "USE_LOG", label = "Write calamities and deaths in the game's log", help = "The calamity, and each death with its cause, in the game's own log." },
      { key = "USE_GAME_SETTING", label = "Set the game's own Weather Events to Difficult", help = "At brutal and extreme the game's own Weather Events setting is set to Difficult, and put back after." },
      { key = "USE_WINDFALL", label = "Windfall wood", help = "The trees a gale brings down end up as firewood in the storehouse." },
    } },
  { module = "events", title = "Village events",
    about = "Every month or two something happens in the settlement and asks for your decision.",
    rows = {
      { key = "ENABLED", label = "Active", help = "Off: no event comes up and none is settled." },
      -- (RAISE, the dry run, read like a second "Active" here: it stays in the editor only, 2026-12-06)
      { group = "How often" },
      { key = "DAYS_MIN", label = "Shortest wait between events", help = "Game days between two events, at least.", unit = "days", min = 5, max = 365, step = 5 },
      { key = "DAYS_MAX", label = "Longest wait between events", help = "Set below the shortest, every wait is the shortest.", unit = "days", min = 5, max = 730, step = 5 },
      { key = "ANSWER_WITHIN_DAYS", label = "Days to answer", help = "An event left unanswered this long is settled by silence; each event says in advance what silence will bring.", unit = "days", min = 5, max = 120, step = 5 },
      { group = "How much" },
      { key = "SCALE", label = "Size of the amounts", help = "100% is as designed for a settlement of 40; amounts also grow with the settlement.", unit = "%", scale = 100, min = 10, max = 500, step = 10 },
      { key = "RESCUE_ENABLED", label = "Deadwood: a rescue for a town with no timber", help = "When nothing can ever be built again for want of timber, the event \"Deadwood\" comes to get logs in. Off: no rescue." },
    } },
  { module = "diplomacy", title = "Lords and letters",
    about = "Lords read your letters, answer a few days later, and now and then write first.",
    rows = {
      { key = "ENABLED", label = "Active", help = "Off: no letter is read and none is answered. Silver or influence sent with a letter still waiting for its answer comes back." },
      { key = "SEND", label = "Lords answer letters", help = "Off: letters lie unread, as in the game itself, and nothing changes hands: what a waiting letter carried comes back." },
      { key = "LORDS_WRITE", label = "Lords write first", help = "Good wishes, gifts, requests for a loan, offers of peace, taunts, demands for an apology." },
      { key = "WRITE_EVERY_DAYS", label = "Days between a lord's own letters", help = "About this many game days between a lord's own letters.", unit = "days", min = 30, max = 1000, step = 10 },
      { key = "ANSWER_WITHIN_DAYS", label = "Days to answer a lord", help = "A request, offer, gift or demand left unanswered this long lapses and costs friendship. Good wishes cost a little friendship (2) if no letter of yours comes before his next.", unit = "days", min = 10, max = 365, step = 5 },
      { key = "SHOW_RELATIONS", label = "Show the friendship on the letter screen", help = "Fills the letter screen's \"Current relations\" with the number, a word for it, and a tooltip." },
      { key = "GIFT_STRENGTH", label = "Friendship a gift or a feast earns", help = "100% is as designed. A second gift within four months earns half, a third a quarter.", unit = "%", scale = 100, min = 0, max = 300, step = 10 },
    } },
  { module = "companies", title = "Travelling companies",
    about = "Now and then a mercenary company the game offers camps nearby for a week or so, trades, brings camp followers and remembers how you treated it.",
    rows = {
      { key = "ENABLED", label = "Active", help = "Off: nothing is watched or remembered." },
      { key = "RAISE", label = "Companies send word", help = "Off: the bands are only watched and remembered; nothing is shown and nothing in the game changes." },
      { key = "ANNOUNCE", label = "Which arrivals are announced", help = "Notable: a band's first visit, or one with a history with you, at most one a month. All: every band. None: no arrival messages.",
        choices = { { "notable", "Notable" }, { "all", "All" }, { "none", "None" } } },
      { group = "How often they come" },
      { key = "STAY_DAYS_MIN", label = "Days a band stays (fewest)", help = "A band camped by you stays between the fewest and the most days, then strikes camp. Hiring is not touched: the game's mercenary screen offers its bands, camped by you or not.", unit = "days", min = 3, max = 30, step = 1 },
      { key = "STAY_DAYS_MAX", label = "Days a band stays (most)", unit = "days", min = 3, max = 30, step = 1 },
      { key = "AWAY_DAYS_MIN", label = "Days a band stays away (fewest)", help = "After a visit a band stays away this long before it may camp by you again. With about 3 bands on offer, 7 to 10 days and 45 to 60 away: no camp about 63% of the time, one about 31%, two about 5%.", unit = "days", min = 10, max = 180, step = 5 },
      { key = "AWAY_DAYS_MAX", label = "Days a band stays away (most)", unit = "days", min = 10, max = 180, step = 5 },
      { key = "MAX_CAMPS", label = "Most camps at once", help = "A band that is due while this many are camped waits for room.", min = 0, max = 3, step = 1 },
      { group = "While they are camped" },
      { key = "WARN_DAYS", label = "Warning before they leave", help = "How many days before an announced band strikes camp it says so.", unit = "days", min = 0, max = 10, step = 1 },
      { key = "TRADE", label = "Their quartermaster sells goods" },
      { key = "TRADE_EVERY_DAYS", label = "Days between two offers of goods", unit = "days", min = 3, max = 30, step = 1 },
      { key = "FOLLOWERS", label = "Camp followers offer their services" },
      { key = "CAMP_EVENTS", label = "Camp life comes to the village", help = "Brawls, fever, deserters, weddings, thieves, dice." },
      { key = "REBATE", label = "Old friends hand back part of the hire" },
      { key = "CAMP_VISIBLE", label = "Their camp can be seen near the village", help = "Tents, a fire and a flag at the edge of your village; only scenery. Off: every camp is taken down." },
      { key = "CAMP_CLICK", label = "Click their camp to visit them", help = "A click on the tents opens the camp: buy, take on a camp follower, and where to hire them." },
      { group = "Crooked companies" },
      { key = "CROOKED", label = "Some companies are crooked", help = "Now and then a band offers a bargain too good to be true. It is honoured, but before they leave, goods go missing from your stores. Off: no such bargain, and no theft." },
      { key = "CROOKED_SHARE", label = "How many bands are crooked", help = "Outlaw bands more often, disciplined ones less. Fixed per band in each save.", unit = "%", scale = 100, min = 0, max = 100, step = 5 },
      { key = "CROOKED_THEFT", label = "How much a crooked band steals", help = "Against what its bargain gained you: 150% is half as much again. Never more than a quarter of any one good, nor 15% of your regional wealth.", unit = "%", scale = 100, min = 50, max = 300, step = 10 },
      { group = "Their messages" },
      { key = "MIN_GAP_DAYS", label = "Shortest wait between messages", unit = "days", min = 1, max = 30, step = 1 },
      { key = "ANSWER_WITHIN_DAYS", label = "Days to answer", help = "Left unanswered this long, a message is settled by silence; each says what silence brings.", unit = "days", min = 3, max = 30, step = 1 },
      { key = "SCALE", label = "Size of the amounts", unit = "%", scale = 100, min = 10, max = 500, step = 10 },
    } },
  { module = "popups", title = "Tidier messages",
    about = "Gives the \"Royal Tax increased\" message words, stops it coming back each time, and tidies the message scrolls.",
    rows = {
      { key = "ENABLED", label = "Active", help = "Off: every message is left exactly as the game shows it." },
      { key = "FILL_ROYAL_TAX", label = "Write the royal tax message", help = "Says what the Crown now expects from your treasury." },
      { key = "ROYAL_TAX_MIN_DAYS", label = "Shortest wait between two royal tax messages", help = "In between, the message is accepted for you. 0 shows it every time the tax rises.", unit = "days", min = 0, max = 720, step = 30 },
      { key = "HIDE_ROYAL_TAX", label = "Never show the royal tax message", help = "On: the message is always accepted for you." },
      { key = "HIDE_EMPTY_PICTURE", label = "Remove empty pictures", help = "Takes the black box out of any message that has no picture." },
      { key = "TIDY_MESSAGE_SCROLLS", label = "One message scroll, with the count", help = "On: only the top \"A New Message\" scroll shows, with the number of messages waiting." },
    } },
  { module = "workshop_expertise", title = "Worker experience",
    about = "Workers earn experience in their trade and rise from Novice to Master; higher ranks work better.",
    rows = {
      { key = "ENABLE_WORKED_DAYS", label = "Active", help = "Off: nobody earns anything. What was earned is kept." },
      { key = "XP_RATE", label = "Pace of learning", help = "Multiplies everything anybody earns: 2 doubles the pace, 0.5 halves it.", unit = "×", min = 0, max = 10, step = 0.1 },
      { group = "What a rank gives" },
      { key = "ENABLE_SPEED_BONUS", label = "Faster crafting", help = "Ranked workers in workshops finish a craft with less work." },
      { key = "MAX_STROKE_SHARE", label = "Most work taken off a craft", help = "The limit on faster crafting, whatever the rank.", unit = "%", scale = 100, min = 0, max = 50, step = 1 },
      { key = "ENABLE_WALK_BONUS", label = "Faster walking at work", help = "Ranked workers at workplaces that do not craft walk faster while on the job." },
      { key = "MAX_WALK_BONUS", label = "Limit on faster walking", help = "An apprentice walks 3% faster, a master 12%. A lower limit holds every rank to it.", unit = "%", scale = 100, min = 0, max = 12, step = 1 },
      { key = "ENABLE_THRIFT", label = "Inputs given back", help = "A ranked household workshop now and then gets one unit of an input back after a craft." },
      { key = "ENABLE_EXTRA_OUTPUT", label = "Extra items from masters", help = "A master's household workshop now and then makes one extra item." },
      { key = "EXTRA_OUTPUT_MASTER", label = "How many extra items", help = "Extra finished items for every 100 the household workshop makes, when everyone counted there is a master (those seen at work there lately, else the whole family). One master among four counted gives a quarter of it.", unit = "%", scale = 100, min = 0, max = 20, step = 1 },
      { key = "ENABLE_YARD_BONUS", label = "More yard produce", help = "Ranked gardens, orchards, animal yards and hives give a share more." },
      { key = "MAX_HOUSEHOLD_SHARE", label = "Limit on household benefits", help = "Holds inputs given back, extra items and extra produce to this share.", unit = "%", scale = 100, min = 0, max = 20, step = 1 },
      { group = "On the building panel" },
      { key = "PANEL_ENABLED", label = "Show the rank under the building's name" },
      { key = "ENABLE_PEOPLE_TAB", label = "Show ranks on the People tab", help = "Each person's rank and time in the trade." },
      { key = "ENABLE_FIGURES", label = "Add the bonus to the game's figures", help = "Raises the Labor Speed and Efficiency figures to match. Off: the effects stay but the figures do not show them." },
      { key = "ENABLE_ROWS", label = "Explain the bonus in the pop-ups", help = "Adds a rank row to the Labor Speed and Efficiency pop-ups." },
    } },
  { module = "animal_handling", title = "Ox driving",
    about = "Driving an ox at the plough is a skill: a novice's ox balks now and then; a master's never does.",
    rows = {
      { key = "ENABLED", label = "Active", help = "Off: every ox goes at the game's own pace and nobody learns. What was learned is kept." },
      { key = "XP_RATE", label = "Pace of learning", help = "Plough-days earned for each day spent driving: 2 doubles the pace, 0.5 halves it.", unit = "×", min = 0, max = 10, step = 0.1 },
    } },
  { module = "stewardship", title = "Sustainable hunting and fishing",
    -- (2026-12-13) the wording of version 3: nobody is paused any more; the mod keeps the game's own reserve
    about = "Keeps the game's own hunting and fishing reserve sensible for the size of your town. Nobody is paused: hunters and fishers stop at the reserve, as the game has them do.",
    rows = {
      { key = "ENABLED", label = "Active", help = "Off: nothing is read, shown or set. Reserves already set stay as they are; change them on the workplace's limits tab." },
      { key = "ENFORCE", label = "Set the game's reserve automatically", help = "Off: the mod only shows the reserve it would set and never changes the game's." },
    } },
  { module = "farm_fields", title = "Farmhouse fields",
    about = "Lets a farmhouse work only the fields you pick for it.",
    rows = {
      { key = "ENABLED", label = "Active", help = "Off: every farmhouse gets back the work area you had set yourself, and the mod does nothing else." },
      { key = "PICK_BY_PLACING", label = "Pick fields with a small work area", help = "Off: placing a small work area does nothing special. Lists already made are kept." },
      { key = "SHOW_ON_PANEL", label = "Show \"Own fields\" on the farmhouse" },
      { key = "IDLE_DAYS", label = "Days before moving to the next fields", help = "The farmhouse moves on when nobody has worked the current fields for this long.", unit = "days", min = 1, max = 30, step = 1 },
      { key = "UNWORKED_DAYS", label = "Days before the limit is eased", help = "If own fields need work and nobody has been on them this long, the mod widens the area. 0: never.", unit = "days", min = 0, max = 30, step = 1 },
    } },
  { module = "villager", title = "Villager card",
    about = "Click a villager with the magnifying glass: a card with their name, family, home, work and rank; the camera follows them.",
    rows = {
      { key = "CARD_ENABLED", label = "Active", help = "Off: clicking a villager does what the game does on its own (nothing)." },
      { key = "FOLLOW_ENABLED", label = "The camera follows the villager", help = "Off: the card opens, the camera stays where it is." },
      { key = "STOP_ENABLED", label = "A \"Stop following\" button", help = "While following, a button at the bottom centre of the screen ends it." },
      { key = "CARD_SECONDS", label = "How long the card stays open", help = "When not following. While following, the card stays until the follow ends.", unit = "s", min = 5, max = 120, step = 5 },
    } },
  -- (the journal moved out of the villager card into its own plugin; its switch is plugin_journal.ENABLED. The
  -- editor's catalogue still lists villager.JOURNAL_ENABLED, which the game no longer reports.)
  { module = "plugin_journal", title = "Life journal",
    about = "Keeps a life story for every villager and a chronicle of the village, for the villager card and the editor.",
    rows = {
      { key = "ENABLED", label = "Active", help = "Off: nothing more is written down. What was written is kept." },
    } },
  { module = "retinue", title = "Retinue experience",
    about = "Retainers keep the experience they earn in battle, and it gives them a bonus to attack and defence.",
    rows = {
      { key = "GAIN_SCALE", label = "Experience kept from each battle", help = "100% is the game's own pace, about 3 to 6 a fight.", unit = "%", scale = 100, min = 0, max = 100, step = 5 },
      { key = "MAX_BONUS", label = "Bonus at full experience", help = "Added to a retainer's attack and defence once he is fully experienced.", unit = "%", scale = 100, min = 0, max = 100, step = 5 },
    } },
  { module = "training", title = "Soldier training",
    about = "Retainers' melee and archery training grows with time, drill and fighting, and gives a small bonus in combat.",
    rows = {
      { key = "ENABLED", label = "Active", help = "Off: training stops growing and its bonus is taken away. What was already earned is kept." },
      { key = "MELEE_ATT_MAX", label = "Attack bonus at the highest melee training", unit = "%", scale = 100, min = 0, max = 30, step = 1 },
      { key = "MELEE_BLOCK_MAX", label = "Block bonus at the highest melee training", unit = "%", scale = 100, min = 0, max = 30, step = 1 },
      { key = "ARCHERY_RANGED_MAX", label = "Ranged attack bonus at the highest archery training", unit = "%", scale = 100, min = 0, max = 30, step = 1 },
    } },
  { module = "quirks", title = "Retainer quirks",
    about = "Most of the quirks the game gives retainers now change their combat stats a little.",
    rows = {
      { key = "enabled", label = "Active", help = "Off: every quirk effect is removed within a few seconds." },
      { key = "scale", label = "Strength of quirk effects", help = "100% is as designed. 50% halves every effect and 200% doubles it.", unit = "%", scale = 100, min = 0, max = 300, step = 10 },
      { key = "maxPerStat", label = "Largest change to one stat", help = "Quirks never raise or lower any one stat of a retainer by more than this.", unit = "%", scale = 100, min = 0, max = 50, step = 1 },
    } },
  { module = "service_record", title = "Service records",
    about = "Keeps a record for every retainer and lets long service change his quirk.",
    rows = {
      { key = "enabled", label = "Active", help = "Off: nothing is counted, no quirk changes, and no record is shown on the retinue screen." },
      { key = "earnQuirks", label = "Service can change a quirk", help = "Off: the records are still kept, but nobody's quirk changes." },
      { key = "countRouts", label = "Count it when a man flees", help = "A man has broken when his retinue squad is seen fleeing in a battle. Off: nobody ever breaks." },
    } },
  { module = "retinue_skills", title = "Retinue skill tree",
    about = "As the retinue's experience grows, four tiers open on the retinue screen and you pick one small bonus in each.",
    rows = {
      { key = "enabled", label = "Active", help = "Off: every skill effect is removed. Your choices are kept." },
      { key = "maxPerStat", label = "Largest change to one stat", help = "All the chosen skills together never change one stat by more than this.", unit = "%", scale = 100, min = 0, max = 50, step = 1 },
      { key = "lockWhileEngaged", label = "Lock choices during a fight", help = "On: skills cannot be swapped while the retinue is fighting." },
    } },
  { module = "retinue_ui", title = "Retinue screen",
    about = "Shows ranks, the skill tree, service records, quirks and training on the game's own retinue screen.",
    rows = {
      { key = "enabled", label = "Active", help = "Off: the game's own texts are put back on the retinue screen." },
      { key = "showSkills", label = "Show the skill tree", help = "Fills the four tier rows with the retinue's skills." },
      { key = "clickToChoose", label = "Click a slot to choose a skill", help = "Off: skills can only be chosen with the keyboard shortcuts." },
      { key = "showFoes", label = "Fill in \"Defeated foes\"", help = "The retinue's expertise, the chosen skills and the selected retainer's record under that heading." },
      { key = "replaceBar", label = "Show the selected retainer's progress", help = "Replaces the game's \"sum / 1,000\" bar with his progress to the full bonus." },
      { key = "showHeadingRank", label = "Show his rank in the heading", help = "Recruit, Seasoned, Hardened or Champion." },
      { key = "noticeSeconds", label = "How long an answer stays on screen", unit = "s", min = 2, max = 60, step = 1 },
    } },
  { module = "keys", title = "ALT on another key",
    about = "Gives ALT a second key: hold it wherever the game asks for ALT, for example to remove a road with the road tool.",
    rows = {
      { key = "ENABLED", label = "Active", help = "Off: the extra key is taken away and only ALT itself works." },
      -- (2026-12-13) the key itself, which until now only the editor could set. The six are keys the game has no use
      -- for (asked of the running game, 0.8.117: B I J K L N O Y, Caps Lock and some signs are free; K is left out
      -- because this mod's own Ctrl+K uses it). A key set by hand in data\settings.lua or in the editor still works:
      -- then no button is lit.
      { key = "ALT_KEY", label = "The key that stands in for ALT", help = "Hold this key wherever the game asks for ALT. A key the game already uses for something else is refused, and B is used instead.",
        choices = { { "B", "B" }, { "N", "N" }, { "J", "J" }, { "L", "L" }, { "Y", "Y" }, { "CapsLock", "Caps Lock" } } },
    } },
  -- Round 4 (2026-12-06, research\mods_enabled_audit.md): the mods that had settings but no entry here, so the tab
  -- never listed them. about = nil: the plugin's own "about" (already in its language files) is shown; help = nil:
  -- the setting's own text from the plugin's file, in the plugin's language files. New words: research\i18n\source\new\
  -- settings_round4.txt. (editor.EDITOR_EXE is a text setting: this tab has no text box, so it stays in the editor.)
  { module = "plugin_weather_pace", title = "Weather and pace",
    rows = {
      { key = "ENABLED", label = "Active" },
      { key = "RAIN_PACE", label = "Pace in rain", unit = "×", min = 1, max = 1.33, step = 0.01 },
      { key = "STORM_PACE", label = "Pace in a storm", unit = "×", min = 1, max = 1.33, step = 0.01 },
      { key = "SNOW_PACE", label = "Pace in heavy snow", unit = "×", min = 0.5, max = 1, step = 0.01 },
      { key = "FOG_PACE", label = "Pace in thick fog", unit = "×", min = 0.5, max = 1, step = 0.01 },
      { key = "AT_WORK", label = "People hurry at work too" },
      { key = "LIGHTNING", label = "People near a fire in the rain hurry" },
    } },
  { module = "plugin_forester", title = "Busier foresters",
    rows = {
      { key = "ENABLED", label = "Active" },
      { key = "BOOST", label = "How much faster a planting hole is dug", unit = "×", min = 1, max = 5, step = 0.1 },
      { key = "WATCH", label = "Count the trees planted" },
    } },
  -- breed_release (2026-12-06, helper): the hunting camps' breeding pens. help = nil: the plugin's own setting texts.
  -- New words: research\i18n\source\new\breed_release.txt.
  { module = "plugin_breed_release", title = "Breeding pens",
    rows = {
      { key = "ENABLED", label = "Active" },
      { key = "PRICE", label = "Price of a camp's breeding pens (Regional Wealth, paid once)", min = 0, max = 200, step = 5 },
      { key = "BOOST", label = "How much faster the herds near a camp regrow", unit = "×", min = 1.25, max = 3, step = 0.05 },
      { key = "REACH_M", label = "How far from the camp the hares are released", unit = "m", min = 100, max = 600, step = 25 },
      { key = "UPKEEP", label = "Upkeep of a camp's breeding pens (Regional Wealth a month)", min = 0, max = 20, step = 1 },
    } },
  { module = "plugin_herds", title = "Hidden herds",
    rows = {
      { key = "ENABLED", label = "Active" },
      { key = "HUNT_TRIPS", label = "Hunting trips to a found herd" },
      { key = "WANDER", label = "Herds move between woods" },
      { key = "MAX_HERDS", label = "Hidden herds in a game", min = 0, max = 4, step = 1 },
      { key = "RUMOUR_GAP_DAYS", label = "Wait between two rumours", unit = "days", min = 5, max = 200, step = 5 },
      { key = "HERD_FULL", label = "Hares in a full herd", min = 4, max = 40, step = 1 },
      { key = "YOUNG_DAYS", label = "How long the village counts as young", unit = "days", min = 30, max = 1000, step = 5 },
    } },
  { module = "editor", title = "Editor at start-up",
    rows = {
      { key = "ENABLED", label = "Active", help = "Off: the game no longer starts the Domesday editor; you can still start it yourself." },
      { key = "SHOW_WINDOW", label = "Show the start-up window", help = "Off: the editor starts hidden, with no window and no countdown.", restart = true },
      { key = "COUNTDOWN_SEC", label = "Length of the countdown", help = "0: it shortens with each start of the game (15, 12, 10, 8, then 6 seconds).", unit = "s", min = 0, max = 60, step = 1, restart = true },
      { key = "OPEN_BROWSER", label = "Open the editor in the browser", help = "When the editor starts, its page also opens in your browser.", restart = true },
      { key = "STOP_WITH_GAME", label = "Close the editor with the game", help = "Off: the editor keeps running after the game closes.", restart = true },
    } },
  { module = "frontier", title = "Unfinished systems report",
    rows = {
      { key = "enabled", label = "Active", help = "Off: nothing is reported. Either way it changes nothing in play." },
    } },
  { module = "plugin_popwatch", title = "Population watch",
    rows = {
      { key = "ENABLED", label = "Active", help = "Off: no figures are noted at the turn of the month. The figures already kept stay." },
      { key = "KEEP_MONTHS", label = "Months of figures kept", help = "Older months are dropped.", min = 1, max = 240, step = 1 },
    } },
  { module = "plugin_rainwatch", title = "Rain watch",
    rows = {
      { key = "ENABLED", label = "Active", help = "Off: rainy days are no longer counted. The longest run so far is kept." },
      { key = "RAIN_AT", label = "How hard it must rain to count (0 to 1)", help = "A day counts as rainy when the game's rain strength (0 to 1) is at or above this at the start of the day.", min = 0, max = 1, step = 0.05 },
    } },
  -- game_texts (2026-12-06): it had a setting but no entry.
  -- Three hand-written entries were taken out on 2026-12-13, so that the rows made from the plugins' own settings
  -- are used (S.autoEntry; tools\testkit\tests\settings_own_rows_test.lua holds them as they stood): plugin_traders
  -- and plugin_tales, whose plugins now declare label, help, unit, step, group and order themselves, and buildings_wip,
  -- a settings module that no longer exists (the plugin keeps its switches under plugin_buildings_wip).
  { module = "plugin_game_texts", title = "Missing game texts",
    rows = {
      { key = "ENABLED", label = "Active" },
      -- (2026-12-13) what a building's Yield line is of; the plugin's own explanation stands under the label
      { key = "YIELD_GOODS", label = "Name the goods after Yield" },
    } },
  -- Menu texts (2026-12-13, research\settings_menu_inventory_2026-12-13.md, 6b): the five mods whose rows were made
  -- automatically (S.autoEntry), with each setting's whole explanation as its label. Now a short label here (new words,
  -- in plugins\_platform\lang) and, help = nil, the plugin's own explanation under it. The same settings as before, in
  -- the plugin's own order, with the plugin's own ranges and the step the automatic row had.
  { module = "plugin_fair_fight", title = "A fair fight",
    rows = {
      { key = "OUTNUMBERED", label = "Your men fight harder when outnumbered" },
      { key = "OUTNUMBERED_MAX", label = "Most that being outnumbered adds (percent)", min = 0, max = 100, step = 1 },
      { key = "BUY_OFF", label = "A \"Buy off his hired men\" button on the map" },
      { key = "PRICE_FACTOR", label = "Price of buying a company off (times its monthly hire)", min = 0.25, max = 5, step = 0.05 },
      { key = "INFLUENCE_PER_SILVER", label = "Influence taken instead, for each silver of the price", min = 0, max = 20, step = 1 },
      { key = "BOUGHT_DAYS", label = "Days a bought company holds back", min = 5, max = 120, step = 1 },
      { key = "HOLD_BACK", label = "How much a bought company holds back (percent)", min = 0, max = 90, step = 1 },
      -- (2026-12-13) version 0.4 of the plugin: the coin rules are the baron's alone (a village lord pays as you do),
      -- and five settings for the baron's pay through the native helper. Labels as the plugin's file has them.
      { key = "HONEST_COIN", label = "The baron pays his companies from coin he earned" },
      -- (2026-12-14) 0.6.0: the baron earns what the player earns; these two rows were missing here until 0.7.0.
      { key = "INCOME_AS_YOURS", label = "The baron earns what you earn" },
      { key = "INCOME_FLOOR", label = "The least the baron earns a month (silver)", min = 0, max = 600, step = 10 },
      { key = "INCOME_PER_REGION", label = "Silver the baron earns a month for each region with a village", min = 0, max = 300, step = 1 },
      { key = "INCOME_PER_EMPTY_REGION", label = "Silver the baron earns a month for each region without a village", min = 0, max = 300, step = 1 },
      { key = "PRICE_PER_MAN", label = "A company's hire where the game gives none (silver a man)", min = 0, max = 20, step = 1 },
      { key = "CLAMP_TREASURY", label = "The baron's silver never exceeds what he earned" },
      { key = "BARON_OWN_PRICE", label = "The baron's own army: its hire costs what yours would" },
      { key = "FEED_HIS_ARMY", label = "Other lords' armies need food" },
      { key = "FOOD_PER_EMPTY_REGION", label = "Food a day from a region without a village", min = 0, max = 20, step = 1 },
      { key = "UNPAID_HOLD_BACK", label = "How much a company the baron cannot pay holds back (percent)", min = 0, max = 90, step = 1 },
      { key = "SEND_HOME_UNPAID", label = "A company the baron cannot pay leaves him" },
      -- (2026-12-14) 0.7.0: a battle for a region goes to the side that holds the field.
      { group = "Battles for a region" },
      { key = "FIELD_RULE", label = "A battle for a region goes to the side that holds the field" },
      { key = "FIELD_HOLD_DAYS", label = "Days a side must hold the field alone", min = 1, max = 30, step = 1 },
      { key = "FIELD_GRACE_DAYS", label = "Days the other side has to come", min = 0, max = 60, step = 1 },
      { group = "The baron pays for his army" },
      { key = "BARON_PAYS", label = "The baron pays for his army" },
      { key = "BARON_MONTHLY_PAY", label = "Silver the baron pays a month for each company", unit = "silver", min = 1, max = 255, step = 1 },
      { key = "BARON_STIPEND_LOW", label = "Silver the baron is given a month (lowest AI aggressiveness)", unit = "silver", min = 0, max = 255, step = 1 },
      { key = "BARON_STIPEND_MID", label = "Silver the baron is given a month (middle AI aggressiveness)", unit = "silver", min = 0, max = 255, step = 1 },
      { key = "BARON_STIPEND_HIGH", label = "Silver the baron is given a month (highest AI aggressiveness)", unit = "silver", min = 0, max = 128, step = 1 },
    } },
  { module = "plugin_claims", title = "Claims",
    rows = {
      { key = "WIRE_BUTTONS", label = "The two buttons on a claim card work" },
      { key = "PRICE", label = "Silver to have a lord withdraw his claims", min = 0, max = 1000, step = 1 },
      { key = "PRICE_STEP", label = "Silver more each time you pay the same lord", min = 0, max = 500, step = 1 },
      { key = "MARCH_CLAIM", label = "A \"By the sword\" button on the map" },
      { key = "MARCH_MEN", label = "Men a squad needs to claim by the sword", min = 1, max = 200, step = 1 },
    } },
  { module = "plugin_alerts", title = "Warning when families leave",
    rows = {
      { key = "ENABLED", label = "Active" },
      { key = "WARN_AT_LOW_APPROVAL", label = "Alarm when approval falls under 20%" },
      { key = "ALERT_WHEN_FAMILY_LEAVES", label = "Alarm each time a family leaves" },
    } },
  { module = "plugin_provisions", title = "Provisions",
    rows = {
      { key = "ENABLED", label = "Active" },
      { key = "MEN_PER_FOOD", label = "Men one food feeds for a day", min = 5, max = 100, step = 1 },
      { key = "PACK_DAYS", label = "Days of rations in a squad's pack", min = 0, max = 14, step = 1 },
      { key = "RESUPPLY_AT", label = "Send more when the pack is down to (days)", min = 0, max = 14, step = 1 },
      { key = "RUN_DAYS", label = "Days of rations one supply run brings", min = 1, max = 14, step = 1 },
      { key = "HUNGRY_DAYS", label = "Days without rations before men fight worse", min = 1, max = 30, step = 1 },
      { key = "HUNGRY_MALUS", label = "What hungry men lose (percent)", min = 0, max = 75, step = 1 },
      { key = "STARVE_DAYS", label = "Days without rations before a squad goes home", min = 1, max = 60, step = 1 },
      { key = "STAND_DOWN_WHEN_STARVING", label = "Starving squads go home" },
    } },
  { module = "plugin_windfall", title = "Windfall",
    rows = {
      { key = "ENABLED", label = "Active" },
      { key = "PER_SEVERITY", label = "Firewood for each step of the storm's severity", min = 1, max = 50, step = 1 },
    } },
  -- the platform's own native service (Scripts\domesday_native.lua): one switch, off unless the player turns it on.
  -- It is in no themed group, so it stands last, under no heading. Its present state is the line under its title.
  { module = "native", title = "Native helper",
    about = "For the few things a mod cannot reach otherwise: a small helper program that may change single numbers inside the running game, each checked first and put back afterwards. Off: nothing of the game's program is ever touched.",
    rows = {
      { key = "ENABLED", label = "Native helper", help = "On: mods that ask for it may use the helper. It starts with the game, hidden, and ends with it. Where something does not fit this game version, that part stays off and the mod carries on without it." },
    } },
  -- the platform's own spare copy (Scripts\domesday_mirror.lua): one switch, on unless the player turns it off. In no
  -- themed group either. Its present state is the line under its title.
  { module = "mirror", title = "Spare copy of settings and records",
    about = "Keeps a second copy of the mod's settings, its records and your choice of mods beside the game's saves, in the folder ManorLords\\Saved\\Domesday, where a mod manager does not delete them.",
    rows = {
      { key = "ENABLED", label = "Spare copy", help = "On: copied every few minutes, and after the game saves. Map pictures and the history log are not copied. That folder is not among the game's cloud saves. Deleting it loses only the spare." },
    } },
}
-- in alphabetical order of their titles (the user asked, 2026-12-05)
table.sort(CATALOG, function(a, b) return tostring(a.title):lower() < tostring(b.title):lower() end)
S.CATALOG = CATALOG

-- ---------------------------------------------------------------- languages (domesday_i18n.lua, 2026-12-05)
-- Every text of this file is English and is shown through T in the player's language: this file's own words from
-- plugins\_platform\lang\<lang>.lua; a mod's title, and a setting's meaning taken from the comment in a mod's own
-- file, from that mod's plugins\<name>\lang\<lang>.lua. Without the language layer: English.
local function fillIn(s, a)
    if type(a) ~= "table" then return s end
    return (s:gsub("{([%w_]+)}", function(k) if a[k] == nil then return nil end return tostring(a[k]) end))
end
local function T(s, a, domain)
    if type(s) ~= "string" or s == "" then return s end
    local D = Bridge.Domesday
    if D and D.t then
        local ok, r = pcall(D.t, s, a, domain or "_platform")
        if ok and type(r) == "string" then return r end
    end
    return fillIn(s, a)
end
-- the plugin (its folder, the domain of its language files) a settings module belongs to
local OWN = { retinue = "_platform" }      -- the retinue's settings live in commands.lua
function S.domainOf(module)
    module = tostring(module or "")
    return OWN[module] or (module:gsub("^plugin_", ""))
end
-- a unit after a number or in a label: "days" and "s" (shown as "seconds") have words; "%" and "×" stay as they are
local function unitText(u)
    if u == "days" then return T("days") elseif u == "s" then return T("seconds") end
    return u
end

-- ---------------------------------------------------------------- small helpers
-- (on the desk, tools\testkit, a made-up game object is a Lua table; in the game it is always userdata)
local DESK = Bridge.TESTKIT == true
local function valid(x)
    if x == nil or x == false then return false end
    if type(x) ~= "userdata" and not (DESK and type(x) == "table") then return false end
    local ok, v = pcall(function() return x:IsValid() end)
    return ok and v == true
end
local function cname(x) local ok, n = pcall(function() return x:GetClass():GetFName():ToString() end); return ok and n or "" end
local function note(e) S.state.lastError = tostring(e); if Bridge.log then Bridge.log("settings menu: " .. tostring(e)) end end
local function class(path) local c = StaticFindObject(path); return valid(c) and c or nil end    -- never LoadAsset
local function create(path)
    local l, pc, cls = StaticFindObject(LIB), FindFirstOf("PlayerController"), class(path)
    if not (valid(l) and valid(pc) and cls) then return nil end
    local w = l:Create(pc, cls, pc)
    return valid(w) and w or nil
end
local function construct(umgClass, outer)
    local c = StaticFindObject("/Script/UMG." .. umgClass)
    if not (valid(c) and valid(outer)) then return nil end
    local w = StaticConstructObject(c, outer)
    return valid(w) and w or nil
end
local function screenByName(full)
    for _, q in ipairs(FindAllOf("quickSettings_C") or {}) do
        if valid(q) and q:GetFullName() == full then return q end
    end
    return nil
end
local function on()                      -- the whole tab can be switched off in the editor (module settings_menu)
    local cfg = S.cfg
    return not (cfg and cfg.ENABLED == false)
end
local function later(what, fn)
    S.state.queued = what
    Bridge.after(0, function()
        S.state.queued = nil
        local ok, e = pcall(fn)
        if not ok then note(what .. ": " .. tostring(e)) end
    end)
end
local lastPress = { full = nil, at = -1 }      -- one press is one action, even if a hook was made twice
local function repeated(full)
    local now = os.clock()
    if lastPress.full == full and now - lastPress.at < 0.15 then return true end
    lastPress.full, lastPress.at = full, now
    return false
end

-- numbers: shown = value x scale, snapped to the step; written back as an integer where it is one
local function digitsFor(step)
    if step >= 1 then return 0 elseif step >= 0.1 - 1e-9 then return 1 else return 2 end
end
-- (multiples of the step, as the game's slider rounds them (ForceSliderPrecision); the minimum itself also counts,
-- for a minimum such as -1 "as the level says")
local function snap(shown, e)
    local step = e.step or 1
    local v = math.floor(shown / step + 0.5) * step
    if shown - e.min < step / 2 then v = e.min end
    if v < e.min then v = e.min elseif v > e.max then v = e.max end
    return tonumber(string.format("%.6g", v))
end
local function toRaw(shown, e)
    local raw = tonumber(string.format("%.6g", shown / (e.scale or 1)))
    if raw == math.floor(raw) and math.abs(raw) < 2^53 then raw = math.tointeger(raw) or raw end
    return raw
end
local function fmtValue(v, e)
    if type(v) == "boolean" then return v and T("on") or T("off") end
    -- (e.domain: a row made from a plugin's own settings has its words in that plugin's language files)
    if e and e.choices then for _, c in ipairs(e.choices) do if c[1] == v then return T(c[2], nil, e.domain) end end end
    if type(v) == "number" then
        local shown = v * (e and e.scale or 1)
        local s = string.format("%.6g", shown)
        local u = e and e.unit
        if u == "×" then return "×" .. s end                      -- a multiple reads "×1.2", not "1.2 ×"
        return s .. (u and (u == "%" and "%" or (" " .. unitText(u))) or "")
    end
    return tostring(v)
end
S.test = { snap = snap, toRaw = toRaw, fmtValue = fmtValue }        -- (pure helpers, for a dry check from the bridge)

-- ---------------------------------------------------------------- the values (the same answer the editor reads)
local function current()
    local ok, r = pcall(Bridge.commands.settings_list)
    local by = {}
    if ok and type(r) == "table" then
        for _, m in ipairs(r.modules or {}) do
            local t = {}
            for _, s in ipairs(m.settings or {}) do t[s.key] = s end
            by[m.module] = t
        end
    end
    return by
end
-- the kind a catalogue row asks for must be the kind the game reports (the editor does the same)
local function kindOf(e)
    if e.choices then return "string" end
    if e.min ~= nil then return "number" end
    return "boolean"
end
-- write one setting through the editor's own command (data\settings.lua, then the feature restarts)
-- (a value equal to the default is sent as a reset, so data\settings.lua keeps only real changes)
local function set(module, key, value)
    local s = (current()[module] or {})[key]
    local args = { module = module, key = key, value = value }
    if s and s.default ~= nil and s.default == value then args = { module = module, key = key, reset = true } end
    local ok, r = pcall(Bridge.commands.settings_set, args)
    if ok and type(r) == "table" and r.ok then
        S.state.sets = S.state.sets + 1
        S.state.lastSet = module .. "." .. key .. " = " .. tostring(value)
        return true
    end
    S.state.refused = S.state.refused + 1
    note("set " .. module .. "." .. key .. ": " .. tostring(ok and type(r) == "table" and r.error or r))
    return false
end

-- ---------------------------------------------------------------- texts (the game's localizedTextBox_C for its font)
-- The game's text box translates a key in its PreConstruct, which runs when the box is first drawn, after we set the
-- text: so every text we made is written again a moment later (as the Mods page does with its title).
local function applyText(w)
    local info = S.texts[w:GetFullName()]
    if not info then return end
    local tb = (cname(w) == "localizedTextBox_C") and w.TextBlock_16 or w
    if not valid(tb) then return end
    tb:SetText(FText(info.s))
    if info.wrap then pcall(function() tb:SetAutoWrapText(true) end) end
    if info.colour then pcall(function() tb:SetColorAndOpacity(info.colour) end) end
end
local function makeText(q, s, size, italic, colour, wrap)
    local w = create(TEXT_CLASS)
    if w then
        pcall(function() w.FontSize = size end)
        pcall(function() w.Italic = italic == true end)
    else
        w = construct("TextBlock", q.WidgetTree)            -- (fallback: the engine's plain text, not the game's font)
        if not w then return nil end
    end
    S.texts[w:GetFullName()] = { s = s, wrap = wrap, colour = colour, screen = q:GetFullName() }
    pcall(applyText, w)
    return w
end

-- ---------------------------------------------------------------- the tab
local function ourTabIn(bc)
    for i = 0, bc:GetChildrenCount() - 1 do
        local c = bc:GetChildAt(i)
        if valid(c) then local info = S.mine[c:GetFullName()]; if info and info.kind == "tab" then return c end end
    end
    return nil
end
local function tabText(t)
    pcall(function() t.textButton.ContentText:SetText(FText(T(TAB_LABEL))) end)
end
-- OUR TAB KEPT LIKE THE GAME'S TABS (2026-12-13). Seen on the full Settings screen (docs\images\raw\n05_settings.png):
-- the game's five words stand 41 px apart, "Mods" stood 78 px after "Accessibility", and the place that took the
-- click was where the word would stand at 41: the word was drawn to the right of its own button. In the small panel
-- in the game the tab sat right. What moves the word could NOT be read from disk: the header dump names the tab's
-- parts (MLStyledRadioButtonB_smaller.hpp: a textButton; textButton.hpp: Button, ContentText, two focus spacers and
-- two focus symbols; HorizontalRadioSelect.hpp: the bar's SlotPadding, SizeRule and its OnButtonCreated, which the
-- bar runs on its own tabs and never ran on ours), not how they are laid out. So two things are done, both with
-- calls this file already makes, and what they find is kept for settings_menu_status (tabMatched, tabMatch):
--   1. matchTab: our tab's slot (padding, size, alignments) and the room its text button gives the four focus marks
--      are made those of a game tab of the same bar. The models are the bar's own tabs that are not the chosen one,
--      the last ones first (they stand beside ours); a focus mark is only copied where two models agree, so a tab
--      the mouse rests on is never the model. Done when the tab is made, when its texts are written again, and for
--      three seconds after the tab is made or the screen opens.
--   2. a tab made BEFORE its screen was first opened is made anew at that opening (S.onScreenOpen). The one thing
--      this file did differently in the two places: the panel in the game is collapsed until it is opened, so its
--      tab was made on an open, laid-out screen; the pause menu's screen counts as on show from the moment the menu
--      is built, so its tab was made with Settings still closed.
-- If the word still stands apart after this: settings_menu_look (the foot of this file) reads both kinds of tab.
local TAB_MARKS = { "Focus_SpacingLeft", "Focus_SymbolLeft", "Focus_SymbolRight", "Focus_SpacingRight" }
local function slotNumbers(w)
    local s = w.Slot
    if not valid(s) then return nil end
    local p, z = s.Padding, s.Size
    return { s = s, L = tonumber(p.Left) or 0, T = tonumber(p.Top) or 0, R = tonumber(p.Right) or 0, B = tonumber(p.Bottom) or 0,
        rule = tonumber(z.SizeRule) or 0, value = tonumber(z.Value) or 1,
        h = tonumber(s.HorizontalAlignment) or 0, v = tonumber(s.VerticalAlignment) or 0 }
end
local function matchTab(t, bc)
    local models = {}
    for i = bc:GetChildrenCount() - 1, 0, -1 do
        local c = bc:GetChildAt(i)
        if #models < 2 and valid(c) and not S.mine[c:GetFullName()] and cname(c) == cname(t) and c.Selected ~= true then models[#models + 1] = c end
    end
    local m1, m2 = models[1], models[2]
    if not m1 then return 0 end
    local said = {}
    local a, b = slotNumbers(m1), slotNumbers(t)
    if a and b then
        if a.L ~= b.L or a.T ~= b.T or a.R ~= b.R or a.B ~= b.B then
            b.s:SetPadding({ Left = a.L, Top = a.T, Right = a.R, Bottom = a.B })
            said[#said + 1] = "padding " .. b.L .. "/" .. b.R .. " > " .. a.L .. "/" .. a.R
        end
        if a.rule ~= b.rule or a.value ~= b.value then
            b.s:SetSize({ SizeRule = a.rule, Value = a.value })
            said[#said + 1] = "size " .. b.rule .. " > " .. a.rule
        end
        if a.h ~= b.h then b.s:SetHorizontalAlignment(a.h); said[#said + 1] = "across " .. b.h .. " > " .. a.h end
        if a.v ~= b.v then b.s:SetVerticalAlignment(a.v); said[#said + 1] = "down " .. b.v .. " > " .. a.v end
    end
    local mine, one, two = t.textButton, m1.textButton, m2 and m2.textButton
    if valid(mine) and valid(one) then
        for _, name in ipairs(TAB_MARKS) do
            local w, model, other = mine[name], one[name], valid(two) and two[name] or nil
            if valid(w) and valid(model) then
                local want, have = tonumber(model:GetVisibility()), tonumber(w:GetVisibility())
                local agreed = (not valid(two)) or (valid(other) and tonumber(other:GetVisibility()) == want)
                if want and agreed and have ~= want then
                    w:SetVisibility(want)
                    said[#said + 1] = name .. " " .. tostring(have) .. " > " .. want
                end
            end
        end
    end
    if #said > 0 then
        S.state.tabMatched = (S.state.tabMatched or 0) + #said
        S.state.tabMatch = table.concat(said, ", ")
    end
    return #said
end
S.matchTab = matchTab
-- put our tab at the end of both tab bars of one Settings screen (nothing when it is already there)
function S.ensureTabs(q)
    if not (valid(q) and on()) then return false end
    local made = false
    local rec = S.screens[q:GetFullName()]
    for _, barName in ipairs(BARS) do
        local bar = q[barName]
        local bc = valid(bar) and bar.ButtonContainer
        if valid(bc) and bc:GetChildrenCount() > 0 and not ourTabIn(bc) then
            local proto = bc:GetChildAt(0)
            local t = create(TAB_CLASS)
            if t then
                -- (early: made before this screen was seen to open; such a tab is made anew at the first opening)
                S.mine[t:GetFullName()] = { kind = "tab", screen = q:GetFullName(), early = not (rec and rec.opened) or nil,
                    matchUntil = os.clock() + 3 }
                local s = bc:AddChild(t)
                if valid(s) and valid(proto) then
                    -- the game's own tab slot, copied as plain numbers (read 2026-12-05: padding 0, Auto, left, top)
                    pcall(function()
                        local ps = proto.Slot
                        local p, z = ps.Padding, ps.Size
                        s:SetPadding({ Left = p.Left, Top = p.Top, Right = p.Right, Bottom = p.Bottom })
                        s:SetSize({ SizeRule = tonumber(z.SizeRule) or 0, Value = tonumber(z.Value) or 1 })
                        s:SetHorizontalAlignment(tonumber(ps.HorizontalAlignment) or 0)
                        s:SetVerticalAlignment(tonumber(ps.VerticalAlignment) or 0)
                    end)
                end
                pcall(function() t:SetLabel(FText(T(TAB_LABEL))) end)
                tabText(t)
                pcall(matchTab, t, bc)
                made = true
                S.state.made = S.state.made + 1
            end
        elseif valid(bc) then
            local t = ourTabIn(bc)
            if t then
                tabText(t)
                local info = S.mine[t:GetFullName()]
                if info and os.clock() < (info.matchUntil or 0) then pcall(matchTab, t, bc) end
            end
        end
    end
    if made then
        Bridge.after(50, function() S.retext(q:GetFullName()) end)
        Bridge.after(300, function() S.retext(q:GetFullName()) end)
    end
    return true
end
local function setTabsSelected(q, yes)
    for _, barName in ipairs(BARS) do
        local bar = q[barName]
        local bc = valid(bar) and bar.ButtonContainer
        if valid(bc) then
            for i = 0, bc:GetChildrenCount() - 1 do
                local c = bc:GetChildAt(i)
                if valid(c) then
                    local mine = S.mine[c:GetFullName()]
                    if mine and mine.kind == "tab" then pcall(function() c:SetSelected(yes) end)
                    elseif yes then pcall(function() c:SetSelected(false) end) end      -- the game's tab looks unchosen
                end
            end
        end
    end
end

-- ---------------------------------------------------------------- the page
local function pageOf(q, make)
    local rec = S.screens[q:GetFullName()]
    local sb = q.scrollbox_main
    if not valid(sb) then return nil end
    if rec and rec.page then
        for i = 0, sb:GetChildrenCount() - 1 do
            local c = sb:GetChildAt(i)
            if valid(c) and c:GetFullName() == rec.page then return c end
        end
    end
    if not make then return nil end
    local vb = construct("VerticalBox", q.WidgetTree)
    if not vb then return nil end
    vb:SetVisibility(1)
    local s = sb:AddChild(vb)
    if valid(s) then
        pcall(function()
            local gs = q.settings_gameplay.Slot
            local p = gs.Padding
            s:SetPadding({ Left = p.Left, Top = p.Top, Right = p.Right, Bottom = p.Bottom })
            s:SetHorizontalAlignment(tonumber(gs.HorizontalAlignment) or 0)
        end)
    end
    rec = rec or {}
    rec.page = vb:GetFullName()
    S.screens[q:GetFullName()] = rec
    return vb
end

-- a row: the label (and the setting's meaning under it) on the left, the control on the right, as the game's rows
local function row(q, parent, indent, label, help, size, labelColour)
    local hb = construct("HorizontalBox", q.WidgetTree)
    if not hb then return nil end
    local s = parent:AddChild(hb)
    if valid(s) then pcall(function() s:SetPadding({ Left = indent, Top = 6, Right = 0, Bottom = 6 }); s:SetHorizontalAlignment(0) end) end
    local col = construct("VerticalBox", q.WidgetTree)
    if col then
        local cs = hb:AddChild(col)
        if valid(cs) then pcall(function()
            cs:SetSize({ SizeRule = 1, Value = 1 }); cs:SetVerticalAlignment(2)
            cs:SetPadding({ Left = 0, Top = 0, Right = 12, Bottom = 0 })
        end) end
        local t1 = makeText(q, label, size or 16, false, labelColour, true)
        if t1 then col:AddChild(t1) end
        if help and help ~= "" then
            local t2 = makeText(q, help, 13, true, DIM, true)
            if t2 then local s2 = col:AddChild(t2); if valid(s2) then pcall(function() s2:SetPadding({ Left = 0, Top = 2, Right = 0, Bottom = 0 }) end) end end
        end
    end
    return hb
end
local function control(hb, w)
    local s = hb:AddChild(w)
    if valid(s) then pcall(function()
        s:SetSize({ SizeRule = 0, Value = 1 }); s:SetHorizontalAlignment(3); s:SetVerticalAlignment(2)
    end) end
end
local function radioButton(label, selected)
    local b = create(RADIO_CLASS)
    if not b then return nil end
    pcall(function() b:SetLabel(FText(label)) end)
    pcall(function() b.textButton.ContentText:SetText(FText(label)) end)
    pcall(function() b:SetSelected(selected == true) end)
    return b
end
local function radioText(b, label) pcall(function() b.textButton.ContentText:SetText(FText(label)) end) end

local function helpFor(e, s, module)
    local h = e.help and T(e.help)
    -- (help = false: the label is the mod's own text for the setting already, so it is not said twice)
    if (not h or h == "") and e.help ~= false and s and type(s.text) == "string" then h = T(s.text, nil, S.domainOf(module)) end
    h = h or ""
    -- (a plugin's setting that came with the plugin's present version, `since`: said first)
    if e.since then h = T("New in {version}.", { version = e.since }) .. (h ~= "" and " " or "") .. h end
    if s and s.default ~= nil then
        -- a setting that is no longer at its default says so
        local d = { value = fmtValue(s.default, e) }
        h = h .. (h ~= "" and "  " or "") .. (s.changed and T("Changed. Default: {value}.", d) or T("Default: {value}.", d))
    end
    if e.restart then h = h .. " " .. T("Takes effect from the next start of the game.") end
    return h
end
-- the unit after the label, unless the label already says it ("Days to answer"); never the bare "×"
-- (a row made from a plugin's own settings, e.auto, has its words in that plugin's language files)
local function labelFor(e, module)
    local label = T(e.label, nil, e.auto and S.domainOf(module) or nil)
    local u = e.unit
    if not u or u == "" or u == "×" then return label end
    if u == "days" and e.label:lower():find("day", 1, true) then return label end
    return label .. " (" .. unitText(u) .. ")"
end
-- A plugin with settings that the list above does not name (a new plugin, an added one): an entry made from the
-- plugin's own settings (what domesday_plugins.lua hands to D.settings, P.settingsSchema there), so it shows on the
-- tab without an edit here. On/off, numbers with a range, and a text with choices (a free text has no control
-- here); a setting with hide = true stays in the editor.
-- A plugin that gives a setting no more than type, default, min, max and text gets the row it always had: "Active"
-- first, then by key; the text as the label; the step 1 for whole numbers and 0.05 otherwise. Since 2026-12-13 the
-- plugin may say more of its row, each with the meaning the rows of the list above give it (PLUGINS.md, "Settings"):
--   label    the row's short label; the text then stands under it as the row's help
--   step, unit, scale    as in the list; min and max are the value's own, and are shown x scale; the unit "x" is the
--            list's multiple sign
--   choices  { { value, label }, ... }: a row of buttons
--   group    the gold heading the row stands under: rows with no group first, then each group, in the order of its
--            first row
--   order    the row's place: "Active" (ENABLED with no order of its own), then the rows with an order (lower
--            first), then the rest by key
--   since    while it equals the plugin's present version, the row's help begins "New in <version>."
-- Labels, group headings and choice labels are the plugin's own words: shown through its language files (e.auto,
-- e.domain), as its text always was.
local function shownNumber(v, scale)
    if not scale then return v end
    return tonumber(string.format("%.6g", v * scale))
end
function S.autoEntry(module)
    local schema = Bridge.G.core and Bridge.G.core.schema and Bridge.G.core.schema[module]
    if type(schema) ~= "table" then return nil end
    local domain = S.domainOf(module)
    local version = nil                       -- the plugin's present version (its record in the plugin loader)
    pcall(function() version = Bridge.G.plug.list[domain].def.version end)
    local keys = {}
    for k, s in pairs(schema) do if type(k) == "string" and type(s) == "table" and s.hide ~= true then keys[#keys + 1] = k end end
    local function place(k)
        local o = schema[k].order
        if type(o) == "number" then return 1, o end
        if k == "ENABLED" then return 0, 0 end
        return 2, 0
    end
    table.sort(keys, function(a, b)
        local pa, oa = place(a)
        local pb, ob = place(b)
        if pa ~= pb then return pa < pb end
        if oa ~= ob then return oa < ob end
        return a < b
    end)
    local plain, groups, byGroup = {}, {}, {}
    for _, k in ipairs(keys) do
        local s = schema[k]
        local words = (type(s.text) == "string" and s.text ~= "") and s.text or k
        local label = (type(s.label) == "string" and s.label ~= "") and s.label or nil
        local e = nil
        if type(s.default) == "boolean" then
            if k == "ENABLED" and not label then e = { key = k, label = "Active" }
            else e = { key = k, auto = true } end
        elseif type(s.default) == "number" and type(s.min) == "number" and type(s.max) == "number" and s.max > s.min then
            local scale = (type(s.scale) == "number" and s.scale > 0 and s.scale ~= 1) and s.scale or nil
            local lo, hi, def = shownNumber(s.min, scale), shownNumber(s.max, scale), shownNumber(s.default, scale)
            local step = (type(s.step) == "number" and s.step > 0 and s.step <= hi - lo) and s.step or nil
            if not step then step = (def % 1 == 0 and lo % 1 == 0 and hi % 1 == 0) and 1 or 0.05 end
            -- (a plain "x" stands for the multiple sign, so a plugin's file can stay plain ASCII)
            local unit = (type(s.unit) == "string" and s.unit ~= "") and s.unit or nil
            if unit == "x" then unit = "×" end
            e = { key = k, auto = true, min = lo, max = hi, step = step, scale = scale, unit = unit }
        elseif type(s.default) == "string" and type(s.choices) == "table" then
            local list = {}
            for _, c in ipairs(s.choices) do
                if type(c) == "table" and type(c[1]) == "string" and type(c[2]) == "string" then list[#list + 1] = { c[1], c[2] } end
            end
            if #list > 0 then e = { key = k, auto = true, choices = list } end
        end
        if e then
            if e.auto then
                e.domain = domain
                -- (no label of its own: the text is the label, as before, and is not said twice)
                if label then e.label = label else e.label, e.help = words, false end
            end
            if s.since ~= nil and version ~= nil and tostring(s.since) == tostring(version) then e.since = tostring(s.since) end
            local g = (type(s.group) == "string" and s.group ~= "") and s.group or nil
            if not g then plain[#plain + 1] = e
            else
                if not byGroup[g] then byGroup[g] = {}; groups[#groups + 1] = g end
                byGroup[g][#byGroup[g] + 1] = e
            end
        end
    end
    local rows = plain
    for _, g in ipairs(groups) do
        rows[#rows + 1] = { group = g, domain = domain }
        for _, e in ipairs(byGroup[g]) do rows[#rows + 1] = e end
    end
    if #rows == 0 then return nil end
    return { module = module, title = (module:gsub("^plugin_", "")), rows = rows, auto = true }
end
S.test.labelFor, S.test.helpFor, S.test.kindOf = labelFor, helpFor, kindOf

-- one setting's row
local function settingRow(q, parent, m, e, s)
    if s.kind ~= kindOf(e) then return end              -- gone, or no longer what this list thinks it is
    local hb = row(q, parent, 28, labelFor(e, m.module), helpFor(e, s, m.module))
    if not hb then return end
    if s.kind == "boolean" then
        local cb = create(CHECK_CLASS)
        if not cb then return end
        S.mine[cb:GetFullName()] = { kind = "bool", module = m.module, key = e.key }
        control(hb, cb)
        pcall(function() cb:ExternalSetValue(s.value == true, false) end)
    elseif s.kind == "number" then
        local sl = create(SLIDER_CLASS)
        if not sl then return end
        local shown = snap((tonumber(s.value) or 0) * (e.scale or 1), e)
        -- the game's own slider fields, set before it is first drawn (its PreConstruct reads them):
        -- ForceSliderFractionPrecision is 1/step in every slider of the game (read 2026-12-05)
        pcall(function() sl.ValueMin = e.min end)
        pcall(function() sl.ValueMax = e.max end)
        pcall(function() sl.ValueStepSize = e.step end)
        pcall(function() sl.ValueDefault = shown end)
        pcall(function() sl.ValueAsPercentage = false end)
        pcall(function() sl.ForceSliderPrecision = true end)
        pcall(function() sl.ForceSliderFractionPrecision = 1 / e.step end)
        pcall(function() sl["Minimum Fractional Digits"] = digitsFor(e.step) end)
        S.mine[sl:GetFullName()] = { kind = "num", module = m.module, key = e.key, e = e, shown = shown, seen = shown }
        control(hb, sl)
        pcall(function() local c = sl.SliderControl; c:SetMinValue(e.min); c:SetMaxValue(e.max); c:SetStepSize(e.step) end)
        pcall(function() sl:ExternalSetValue(shown) end)
    elseif s.kind == "string" and e.choices then
        local box = construct("HorizontalBox", q.WidgetTree)
        if not box then return end
        control(hb, box)
        local boxFull = box:GetFullName()
        for _, c in ipairs(e.choices) do
            local label = T(c[2], nil, e.domain)
            local b = radioButton(label, s.value == c[1])
            if b then
                box:AddChild(b)
                S.mine[b:GetFullName()] = { kind = "choice", module = m.module, key = e.key, value = c[1], label = label, box = boxFull }
            end
        end
    end
end

-- The quiet lines of a mod's native parts (domesday_native.lua; design 3.4): one for each of its groups, such as
-- "Roads matter more in snow: not available (the helper is not running)." They stand in the mod's note under its
-- title, in the lettering a switched-off mod's note has. No popup, no letter, no message. The pattern is the
-- platform's (plugins\_platform\lang), the group's name and its "instead" sentence are the plugin's own words.
-- For the native service's own entry: its present state, and after it the one line about sessions that ended while a
-- change was in place (domesday_native.lua, N.sessionLine: information only, the service goes on).
local function nativeLines(plain, module)
    local out = {}
    pcall(function()
        if module == "native" then
            local text, args = Bridge.Native.ownLine()
            if text then out[#out + 1] = T(text, args) end
            local said = Bridge.Native.sessionLine and Bridge.Native.sessionLine()
            if said then out[#out + 1] = T(said) end
            return
        end
        if module == "mirror" then                    -- the spare copy's own state (domesday_mirror.lua, Mi.lines)
            for _, l in ipairs(Bridge.Mirror.lines()) do out[#out + 1] = T(l[1], l[2]) end
            return
        end
        for _, line in ipairs(Bridge.Plugins.nativeText(plain)) do out[#out + 1] = line end
    end)
    return out
end
S.test.nativeLines = nativeLines
-- A mod with native parts and nothing a player can set here (no settings at all, or only hidden ones) had no place on
-- this tab, so its native line showed on the Mods page only. It gets a place too: its title, what it does and its
-- quiet native lines; no Show button, since there are no rows to show (2026-12-13).
-- catalog: Bridge.Plugins.catalog(); have: plain name -> true for the mods the tab lists already. Returns the names.
local function nativeOnlyMods(catalog, have)
    local out = {}
    for _, e in ipairs(type(catalog) == "table" and catalog or {}) do
        if type(e) == "table" and type(e.native) == "table" and #e.native > 0 and not have[e.name] then out[#out + 1] = e.name end
    end
    return out
end
S.test.nativeOnlyMods = nativeOnlyMods

-- ONE BLOCK FOR ONE MOD (2026-12-13). A mod's settings can live under two names: the name its feature always had
-- (Bridge.applySettings("events", CONFIG), the rows written by hand in the list above) and "plugin_<name>", where the
-- plugin loader keeps the settings a plugin declares itself (WAIT_BAR of the village events, the message kinds of
-- Tidier messages). Each name used to get a block of its own, so "Village events" stood on the tab twice, with the
-- same title and description. Now every settings name is traced to its mod, and a mod has one block that holds the
-- rows of all its names; each row still writes to the name it belongs to.
-- the mod a settings name belongs to: "plugin_events" -> "events"; a feature's old name -> the plugin that took the
-- feature over (its def.feature), which is the same name for every built-in mod so far
local function modOf(module)
    module = tostring(module or "")
    local plain = module:gsub("^plugin_", "")
    if plain ~= module then return plain end
    local owner = nil
    pcall(function()
        for name, rec in pairs(Bridge.G.plug.list) do
            if type(rec) == "table" and type(rec.def) == "table" and rec.def.feature == module and (owner == nil or tostring(name) < owner) then owner = tostring(name) end
        end
    end)
    return owner or module
end
-- The rows of one block, in the order they are shown: { e = the row or heading, m = the entry it came from, s = the
-- setting as the game reports it }. The first entry's rows stand as they are. A further entry's rows under no heading
-- go in before the first entry's first heading (so they are not read as part of its last group); its headings and
-- the rows under them follow at the end. An entry the game reports nothing of gives no rows and no headings, and a
-- heading with no row left under it is not shown.
local function mergedRows(parts, by)
    local out, headAt, first = {}, nil, true
    for _, m in ipairs(parts) do
        local vals = by[m.module]
        if vals then
            local grouped = false
            for _, e in ipairs(m.rows or {}) do
                local r = nil
                if e.group then grouped = true; r = { e = e, m = m }
                elseif vals[e.key] then r = { e = e, m = m, s = vals[e.key] } end
                if r then
                    if first then
                        if e.group and not headAt then headAt = #out + 1 end
                        out[#out + 1] = r
                    elseif grouped or not headAt then out[#out + 1] = r
                    else table.insert(out, headAt, r); headAt = headAt + 1 end
                end
            end
            first = false
        end
    end
    for i = #out, 1, -1 do
        if out[i].e.group and (out[i + 1] == nil or out[i + 1].e.group) then table.remove(out, i) end
    end
    return out
end
-- What the page shows, worked out before a widget is made: the blocks in their order, each { module (the name its
-- Show button and open state go by), modules (every settings name in it), plain, title, about, heading (the themed
-- group's gold heading, where one begins), open, gone, nativeOnly, changed (settings not at their defaults, all its
-- names together), changedIn (the names that have some), rows (mergedRows) }.
function S.plan(by)
    by = by or current()
    -- each mod under the title the Mods page shows (the plugin's own, in the player's language)
    local named, abouts, plugOff, cat = {}, {}, {}, {}
    pcall(function()
        cat = Bridge.Plugins.catalog() or {}
        for _, e in ipairs(cat) do
            if e.title then named[e.name] = T(e.title, nil, e.name) end
            -- (the plugin's own about, the one the Mods page shows; a plugin off on the Mods page says so)
            if type(e.about) == "string" and e.about ~= "" then abouts[e.name] = T(e.about, nil, e.name) end
            if e.on == false then plugOff[e.name] = true end
        end
    end)
    -- the themed groups of the Mods page (Bridge.Plugins.groupOf: the heading and its place; none: last, no heading)
    local function groupOf(plain)
        local g, rank = nil, 99
        pcall(function() g, rank = Bridge.Plugins.groupOf(plain) end)
        return g, tonumber(rank) or 99
    end
    local list, listed, have, at = {}, {}, {}, {}
    -- (key: the mod; an entry whose mod is in the list already becomes a further part of that block)
    local function add(m, plain, title, key)
        local it = at[key]
        if it then it.parts[#it.parts + 1] = m; return it end
        local g, rank = groupOf(plain)
        it = { m = m, parts = { m }, title = title, plain = plain, group = g, rank = rank }
        at[key] = it
        list[#list + 1] = it
        return it
    end
    for _, m in ipairs(CATALOG) do
        local plain = tostring(m.module):gsub("^plugin_", "")
        local key = modOf(m.module)
        listed[m.module] = true
        if by[m.module] or plugOff[plain] then have[plain] = true; have[key] = true end      -- (shown below: see "if any or gone")
        add(m, plain, named[m.module] or named[plain] or T(m.title), key)
    end
    -- a plugin's own settings that the list does not name: rows made from them (S.autoEntry), in the block of that
    -- mod if the list has one, else in a block of their own
    local own = {}
    for module in pairs(by) do
        if not listed[module] and tostring(module):find("^plugin_") then own[#own + 1] = module end
    end
    table.sort(own)
    for _, module in ipairs(own) do
        local okm, m = pcall(S.autoEntry, module)
        if okm and m then
            local plain = module:gsub("^plugin_", "")
            have[plain] = true
            add(m, plain, named[plain] or plain, plain)
        end
    end
    -- a mod with native parts that is not in the list so far: its title, its about and its native lines, no rows
    for _, plain in ipairs(nativeOnlyMods(cat, have)) do
        add({ module = "plugin_" .. plain, title = plain, rows = {}, nativeOnly = true }, plain, named[plain] or plain, plain)
    end
    -- by group, and in alphabetical order of the titles within one
    table.sort(list, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        local ta, tb = tostring(a.title):lower(), tostring(b.title):lower()
        if ta ~= tb then return ta < tb end
        return tostring(a.m.module) < tostring(b.m.module)
    end)
    local out, lastGroup = {}, nil
    for _, it in ipairs(list) do
        local m = it.m
        local any, off = false, plugOff[it.plain]
        for _, p in ipairs(it.parts) do
            if by[p.module] then any = true end
            if not off and Bridge.Plugins and Bridge.Plugins.featureOff and Bridge.Plugins.featureOff(p.module) then off = true end
        end
        -- switched off by the player on the Mods page: the title and the note only, whether or not the mod was ever
        -- loaded in this run of the game (a mod that failed keeps its settings: one of them may be why it failed)
        local gone = plugOff[it.plain] == true
        if any or gone or m.nativeOnly then
            local b = { module = m.module, modules = {}, plain = it.plain, title = it.title, gone = gone,
                nativeOnly = (m.nativeOnly and not any) or nil, changed = 0, changedIn = {} }
            if it.group and it.group ~= lastGroup then b.heading = it.group end
            lastGroup = it.group
            b.open = S.open[m.module] == true and not gone
            local about = (off and (T("Switched off on the Mods page.") .. " ") or "") .. (abouts[it.plain] or (m.about and T(m.about)) or "")
            -- how many of the mod's settings are not at their defaults (all of them, also those only the editor shows)
            for _, p in ipairs(it.parts) do
                b.modules[#b.modules + 1] = p.module
                local n = 0
                for _, s in pairs(by[p.module] or {}) do if s.changed then n = n + 1 end end
                if n > 0 then b.changed = b.changed + n; b.changedIn[#b.changedIn + 1] = p.module end
            end
            if b.changed > 0 then about = about .. (about ~= "" and "  " or "") .. T("Changed from the defaults: {n}", { n = b.changed }) .. "." end
            for _, line in ipairs(nativeLines(it.plain, m.module)) do about = about .. (about ~= "" and "  " or "") .. line end
            b.about = about
            b.rows = mergedRows(it.parts, by)
            out[#out + 1] = b
        end
    end
    return out
end
S.test.modOf, S.test.mergedRows = modOf, mergedRows

-- the whole page: a line about it, then each mod (title, what it does, Show/Hide), the open one's settings below it
local function fill(q, page)
    -- forget what the old rows were
    for full, info in pairs(S.mine) do if info.kind ~= "tab" and info.screen == q:GetFullName() then S.mine[full] = nil end end
    for full, info in pairs(S.texts) do if info.screen == q:GetFullName() then S.texts[full] = nil end end
    page:ClearChildren()
    local qfull = q:GetFullName()
    local intro = row(q, page, 0, T("Domesday mods"), T("Changes are saved and take effect at once. To switch a whole mod on or off, use Mods in the game's menu. The Domesday editor shows the same settings, and more of them."), 20)
    local rows = 0
    for _, b in ipairs(S.plan(current())) do
        if b.heading then row(q, page, 0, T(b.heading), nil, 18, GOLD) end
        local hb = row(q, page, 0, b.title, b.about, 18)
        if hb then
            local btn = (not b.gone) and (not b.nativeOnly) and radioButton(b.open and T("Hide") or T("Show"), b.open)
            if btn then
                control(hb, btn)
                S.mine[btn:GetFullName()] = { kind = "expand", module = b.module, screen = qfull }
            end
        end
        if b.open then
            for _, r in ipairs(b.rows) do
                if r.e.group then
                    row(q, page, 28, T(r.e.group, nil, r.e.domain), nil, 16, GOLD)
                else
                    local ok, err = pcall(settingRow, q, page, r.m, r.e, r.s)
                    if not ok then note("row " .. r.m.module .. "." .. tostring(r.e.key) .. ": " .. tostring(err)) else rows = rows + 1 end
                end
            end
            -- back to the defaults: one press arms the button for 5 s, a second press resets (no popup)
            if b.changed > 0 then
                local a = S.resetArmed
                local armed = (a and a.module == b.module and os.clock() - a.at < 5) and true or false
                local label = armed and T("Press again to reset") or T("Back to defaults")
                local hb2 = row(q, page, 28, T("Changed from the defaults: {n}", { n = b.changed }), T("Puts every setting of this mod back, also those only the editor shows."), 16, DIM)
                local b2 = hb2 and radioButton(label, armed)
                if b2 then
                    control(hb2, b2)
                    -- (modules: every settings name of this mod that has a changed setting; each is put back)
                    S.mine[b2:GetFullName()] = { kind = "reset", module = b.module, modules = b.changedIn, label = label, screen = qfull }
                end
            end
        end
    end
    for full, info in pairs(S.mine) do if info.kind ~= "tab" and not info.screen then info.screen = qfull end end
    S.state.rows = rows
    return rows
end

-- write every text we made on this screen's page again (after the game's PreConstruct translated them away)
local PANEL = nil
function S.retext(qfull)
    local q = screenByName(qfull)
    if not q then return end
    local function walk(w, depth)
        if S.texts[w:GetFullName()] then pcall(applyText, w) end
        local info = S.mine[w:GetFullName()]
        if info and (info.kind == "choice" or info.kind == "reset") then radioText(w, info.label)
        elseif info and info.kind == "expand" then radioText(w, S.open[info.module] and T("Hide") or T("Show"))
        elseif info and info.kind == "tab" then tabText(w) end
        if depth < 8 and PANEL and w:IsA(PANEL) then
            for i = 0, w:GetChildrenCount() - 1 do local c = w:GetChildAt(i); if valid(c) then walk(c, depth + 1) end end
        end
    end
    PANEL = StaticFindObject("/Script/UMG.PanelWidget")
    if not valid(PANEL) then PANEL = nil end
    local page = pageOf(q, false)
    if page then walk(page, 0) end
    for _, barName in ipairs(BARS) do
        local bar = q[barName]
        local bc = valid(bar) and bar.ButtonContainer
        local t = valid(bc) and ourTabIn(bc)
        if t then tabText(t); pcall(matchTab, t, bc) end
    end
end

-- show our page in one Settings screen: the game's five pages are hidden (their visibility kept to put back)
function S.show(q)
    if not (valid(q) and on()) then return false end
    S.ensureTabs(q)
    local page = pageOf(q, true)
    if not page then note("the page could not be made"); return false end
    local rec = S.screens[q:GetFullName()]
    if not rec.showing then
        rec.cats = {}
        for _, n in ipairs(CATS) do
            local w = q[n]
            if valid(w) then rec.cats[n] = tonumber(w:GetVisibility()) or 4; w:SetVisibility(1) end
        end
        -- The panel's own frame counter (quickSettings.hpp: fps_scalebox, a ScaleBox, beside refresh_fps() and
        -- prevFPS; by those names the "82 FPS" seen lying over the top edge of the small panel while our tab showed,
        -- 2026-12-13). It is in none of the five pages, or it would have gone with them. Whether the game shows it
        -- for one tab or for all could not be read from disk; on our tab it says nothing, so it is taken off show
        -- with the pages and put back with them (S.restoreNow), as it was.
        rec.fps = nil
        pcall(function()
            local f = q.fps_scalebox
            if valid(f) then rec.fps = tonumber(f:GetVisibility()) or 4; f:SetVisibility(1) end
        end)
    end
    fill(q, page)
    page:SetVisibility(4)
    rec.showing = true
    S.showing = q:GetFullName()
    setTabsSelected(q, true)
    pcall(function() q.scrollbox_main:ScrollToStart() end)
    S.state.shown = S.state.shown + 1
    local full = q:GetFullName()
    Bridge.after(50, function() S.retext(full) end)
    Bridge.after(300, function() S.retext(full) end)
    return true
end

-- Put the game's pages back and hide ours. Cheap on purpose (SetVisibility on at most six widgets, one native call
-- per tab): it runs INSIDE the hooks on the game's tab press and changeCategory, before the game's own handler, so the
-- game finds its pages as it left them. Queued it would run after the game had chosen a page, and undo that.
function S.restoreNow(q)
    if not valid(q) then return end
    local rec = S.screens[q:GetFullName()]
    if not (rec and rec.showing) then return end
    rec.showing = false
    if S.showing == q:GetFullName() then S.showing = nil end
    for _, n in ipairs(CATS) do
        local w = q[n]
        if valid(w) then w:SetVisibility((rec.cats and rec.cats[n]) or 4) end
    end
    local page = pageOf(q, false)
    if page then page:SetVisibility(1) end
    setTabsSelected(q, false)
    -- (last, and by itself: the pages are back whatever becomes of this)
    if rec.fps ~= nil then
        local was = rec.fps
        rec.fps = nil
        pcall(function() local f = q.fps_scalebox; if valid(f) then f:SetVisibility(was) end end)
    end
end

-- ---------------------------------------------------------------- what a press does (queued; the hooks only look up)
local function act(info, w)
    local q = screenByName(info.screen or S.showing or "")
    -- the page's rows made again (a mod opened or closed, a mod's settings put back)
    local function again()
        if q then local page = pageOf(q, false); if page then fill(q, page); local f = q:GetFullName(); Bridge.after(50, function() S.retext(f) end); Bridge.after(300, function() S.retext(f) end) end end
    end
    if info.kind == "tab" then
        if q then S.show(q) end
    elseif info.kind == "expand" then
        -- (several mods may be open: opening one used to close the other, and the list jumped under the mouse)
        S.open[info.module] = (not S.open[info.module]) or nil
        again()
    elseif info.kind == "reset" then
        -- "Back to defaults": the first press arms it for 5 s (the button then reads "Press again to reset"), the
        -- second puts every setting of the mod back through the editor's own command (it restarts that feature)
        local a = S.resetArmed
        if a and a.module == info.module and os.clock() - a.at < 5 then
            S.resetArmed = nil
            -- (a mod whose settings live under two names, "events" and "plugin_events": each name that has a changed
            -- setting is put back)
            local names = (type(info.modules) == "table" and #info.modules > 0) and info.modules or { info.module }
            for _, name in ipairs(names) do
                local ok, r = pcall(Bridge.commands.settings_reset, { module = name })
                if ok and type(r) == "table" and r.ok then
                    S.state.sets = S.state.sets + 1
                    S.state.lastSet = tostring(name) .. " back to its defaults"
                else
                    S.state.refused = S.state.refused + 1
                    note("reset " .. tostring(name) .. ": " .. tostring(ok and type(r) == "table" and r.error or r))
                end
            end
        else
            S.resetArmed = { module = info.module, at = os.clock() }
        end
        again()
    elseif info.kind == "choice" then
        set(info.module, info.key, info.value)
        -- the row's buttons show what is now saved
        local now = current()[info.module]
        local v = now and now[info.key] and now[info.key].value
        for _, b in ipairs(FindAllOf("MLDefaultRadioButton_C") or {}) do
            local bi = valid(b) and S.mine[b:GetFullName()]
            if bi and bi.kind == "choice" and bi.box == info.box then
                pcall(function() b:SetSelected(bi.value == v) end)
                radioText(b, bi.label)
            end
        end
    end
end
function S.onTabPress(b)
    if not valid(b) then return end
    local full = b:GetFullName()
    local info = S.mine[full]
    if info and info.kind == "tab" then
        if repeated(full) then return end
        later("show", function() act(info, b) end)
        return
    end
    -- a game tab while our page shows: the game's pages back first, then the game does its own (see restoreNow)
    if S.showing then
        local q = screenByName(S.showing)
        if q then S.restoreNow(q) else S.showing = nil end
    end
end
function S.onRadioPress(b)
    if not valid(b) then return end
    local full = b:GetFullName()
    local info = S.mine[full]
    if not info or repeated(full) then return end
    later(info.kind, function() act(info, b) end)
end
function S.onCheck(cb, checked)
    if not valid(cb) then return end
    local full = cb:GetFullName()
    local info = S.mine[full]
    if not (info and info.kind == "bool") then return end
    if repeated(full) then return end
    -- The box's own state a moment after the click, never the event's value: in the first (pre) callback that value
    -- is the state BEFORE the click (tried in play 2026-12-05: untick then re-tick saved "off" with the box ticked).
    later("set " .. info.key, function()
        local box = nil
        for _, c in ipairs(FindAllOf("MLDefaultCheckbox_C") or {}) do if valid(c) and c:GetFullName() == full then box = c end end
        if not box then return end
        local okv, v = pcall(function() return box.CheckmarkControl:IsChecked() end)
        if not okv then return end
        set(info.module, info.key, v == true)
        -- a refused value goes back on the box; an accepted one is left as the player clicked it
        local now = current()[info.module]
        local saved = now and now[info.key] and now[info.key].value
        if saved ~= nil and (saved == true) ~= (v == true) then pcall(function() box:ExternalSetValue(saved == true, false) end) end
    end)
end
-- a slider: its value now, snapped, saved if it differs from what was saved
local function commitSlider(sl, info)
    local v = nil
    pcall(function() v = tonumber(sl.SliderControl:GetValue()) end)
    if not v then return end
    local shown = snap(v, info.e)
    if math.abs(shown - info.shown) < 1e-9 then return end
    if set(info.module, info.key, toRaw(shown, info.e)) then info.shown = shown end
    info.seen = shown
    pcall(function() sl:ExternalSetValue(info.shown) end)
end
function S.onSliderRelease(sl)
    if not valid(sl) then return end
    local full = sl:GetFullName()
    local info = S.mine[full]
    if not (info and info.kind == "num") then return end
    later("slide " .. info.key, function()
        for _, x in ipairs(FindAllOf("MLDefaultSlider_C") or {}) do
            if valid(x) and x:GetFullName() == full then commitSlider(x, info) end
        end
    end)
end
-- keys and pads move a slider without a mouse release: a value that has stood still for a second is saved
local function pollSliders()
    if not S.showing then return end
    for _, x in ipairs(FindAllOf("MLDefaultSlider_C") or {}) do
        local info = valid(x) and S.mine[x:GetFullName()]
        if info and info.kind == "num" then
            local v = nil
            pcall(function() v = tonumber(x.SliderControl:GetValue()) end)
            if v then
                local shown = snap(v, info.e)
                if math.abs(shown - (info.seen or shown)) < 1e-9 and math.abs(shown - info.shown) > 1e-9 then commitSlider(x, info)
                else info.seen = shown end
            end
        end
    end
end
function S.onScreenOpen(q)
    if not valid(q) then return end
    local full = q:GetFullName()
    later("open", function()
        local x = screenByName(full)
        if not x then return end
        S.restoreNow(x)
        local rec = S.screens[full] or {}
        S.screens[full] = rec
        local first = not rec.opened
        rec.opened = true
        -- the screen opens for the first time: a tab made before that is made anew, on the open screen (see matchTab)
        for _, barName in ipairs(BARS) do
            local bar = x[barName]
            local bc = valid(bar) and bar.ButtonContainer
            local t = valid(bc) and ourTabIn(bc)
            local info = t and S.mine[t:GetFullName()]
            if info and first and info.early then
                -- (forgotten only once it is out of the bar: a tab that stayed is kept as ours, never doubled)
                local tfull = t:GetFullName()
                info.early = nil
                pcall(function() t:RemoveFromParent() end)
                if ourTabIn(bc) == nil then
                    S.mine[tfull] = nil
                    S.state.remade = (S.state.remade or 0) + 1
                else
                    info.matchUntil = os.clock() + 3
                end
            elseif info then
                info.matchUntil = os.clock() + 3
            end
        end
        S.ensureTabs(x)
    end)
end
function S.onCategory(q)
    if valid(q) then S.restoreNow(q) end
end

-- ---------------------------------------------------------------- hooks (once their classes are loaded; made again
-- when a class is loaded anew, as the Mods page does; the callbacks look S up each time, so a reload of this file
-- needs no second hook)
local function fresh(key, path)
    local c = StaticFindObject(path)
    if not valid(c) then return false end
    local addr = 0
    pcall(function() addr = c:GetAddress() end)
    local was = S.state[key .. "At"]
    if S.state[key] and was and was ~= addr then S.state[key] = false end
    S.state[key .. "At"] = addr
    return not S.state[key]
end
local function reg(key, path, fn)
    local ok, e = pcall(RegisterHook, path, fn)
    S.state[key] = ok
    if not ok then note(key .. ": " .. tostring(e)) end
end
function S.hook()
    -- every class below is loaded with the Settings screen's own; when it is not loaded, nothing else is looked for
    -- (a failed StaticFindObject costs ~20 ms)
    if not valid(StaticFindObject(QS_CLASS)) then return end
    if fresh("qsHooked", QS_CLASS) then
        local ok, e = pcall(function()
            RegisterHook(QS_CLASS .. ":Open", function(ctx)
                local SM = Bridge.SettingsMenu
                if SM and SM.onScreenOpen then pcall(SM.onScreenOpen, ctx:get()) end
            end)
            RegisterHook(QS_CLASS .. ":changeCategory", function(ctx)
                local SM = Bridge.SettingsMenu
                if SM and SM.onCategory then pcall(SM.onCategory, ctx:get()) end
            end)
        end)
        S.state.qsHooked = ok
        if not ok then note("screen hooks: " .. tostring(e)) end
    end
    if fresh("tabHooked", TAB_CLASS) then
        reg("tabHooked", TAB_PRESS, function(ctx)
            local SM = Bridge.SettingsMenu
            if SM and SM.onTabPress then pcall(SM.onTabPress, ctx:get()) end
        end)
    end
    if fresh("radioHooked", RADIO_CLASS) then
        reg("radioHooked", RADIO_PRESS, function(ctx)
            local SM = Bridge.SettingsMenu
            if SM and SM.onRadioPress then pcall(SM.onRadioPress, ctx:get()) end
        end)
    end
    if fresh("checkHooked", CHECK_CLASS) then
        reg("checkHooked", CHECK_CHANGE, function(ctx, checked)
            local SM = Bridge.SettingsMenu
            if SM and SM.onCheck then
                local v = nil
                pcall(function() v = checked:get() end)
                pcall(SM.onCheck, ctx:get(), v)
            end
        end)
    end
    if fresh("sliderHooked", SLIDER_CLASS) then
        reg("sliderHooked", SLIDER_RELEASE, function(ctx)
            local SM = Bridge.SettingsMenu
            if SM and SM.onSliderRelease then pcall(SM.onSliderRelease, ctx:get()) end
        end)
    end
end

-- ---------------------------------------------------------------- the pass (every 3 s, from this file's own task
-- below; nothing else calls it)
function S.tick()
    -- the switch for the whole tab (the editor shows it under "settings_menu")
    local D = Bridge.Domesday
    if D and D.settings then
        local okc, cfg = pcall(D.settings, "settings_menu", { ENABLED = { type = "bool", default = true,   -- (tried in play 2026-12-05: tab, list, checkbox, slider, choice)
            text = "show a Mods tab in the game's Settings screen, to change the mods' settings there" } })
        if okc and type(cfg) == "table" then S.cfg = cfg end
    end
    if not on() then
        -- switched off: our tabs and page go, the game's pages come back
        for _, q in ipairs(FindAllOf("quickSettings_C") or {}) do
            if valid(q) then
                pcall(S.restoreNow, q)
                for _, barName in ipairs(BARS) do
                    local bar = q[barName]
                    local bc = valid(bar) and bar.ButtonContainer
                    local t = valid(bc) and ourTabIn(bc)
                    if t then pcall(function() t:RemoveFromParent() end) end
                end
            end
        end
        return
    end
    local okh, eh = pcall(S.hook)
    if not okh then note("hook: " .. tostring(eh)) end
    -- forget the widgets of Settings screens that are gone (the Escape menu makes a new one each time)
    local live = {}
    for _, q in ipairs(FindAllOf("quickSettings_C") or {}) do if valid(q) then live[q:GetFullName()] = true end end
    for full, info in pairs(S.mine) do if info.screen and not live[info.screen] then S.mine[full] = nil end end
    for full, info in pairs(S.texts) do if info.screen and not live[info.screen] then S.texts[full] = nil end end
    for full in pairs(S.screens) do if not live[full] then S.screens[full] = nil end end
    if S.showing and not live[S.showing] then S.showing = nil end
    -- a Settings screen on show without our tab (a hook missed, the class was reloaded, the tabs were rebuilt)
    for _, q in ipairs(FindAllOf("quickSettings_C") or {}) do
        if valid(q) and not q:GetFullName():find("Default__", 1, true) and q:IsVisible() then
            local ok, e = pcall(S.ensureTabs, q)
            if not ok then note("tabs: " .. tostring(e)) end
        end
    end
end
local tickAt, pollAt, quickAt = 0, 0, 0
if Bridge.startTask then
    Bridge.startTask("settings_menu", function()
        local SM = Bridge.SettingsMenu
        if not SM then return false end
        local now = os.clock()
        -- twice a second: a Settings screen on show gets its tab (in case the Open hook did not run); 2 or 3 objects
        -- (in a pcall: Bridge.runTasks drops for good a task whose step fails once, and this task is the tab's only pass)
        if now - quickAt >= 0.5 and on() and SM.state.qsHooked then
            quickAt = now
            local okq, eq = pcall(function()
                for _, q in ipairs(FindAllOf("quickSettings_C") or {}) do
                    if valid(q) and q:IsVisible() and not q:GetFullName():find("Default__", 1, true) then
                        local ok, e = pcall(SM.ensureTabs, q)
                        if not ok then note("tabs: " .. tostring(e)) end
                    end
                end
            end)
            if not okq then note("look: " .. tostring(eq)) end
        end
        if SM.showing and now - pollAt >= 1.0 then
            pollAt = now
            local ok, e = pcall(pollSliders)
            if not ok then note("poll: " .. tostring(e)) end
        end
        if now - tickAt >= 3.0 and not SM.wired then          -- (SM.wired is set nowhere: this task is the only caller)
            tickAt = now
            local ok, e = pcall(SM.tick)
            if not ok then note("tick: " .. tostring(e)) end
        end
        return false
    end)
end

-- ---------------------------------------------------------------- commands (read-only, for the bridge and the doc)
function Bridge.commands.settings_menu_status()
    local s = {}
    for k, v in pairs(S.state) do s[k] = v end
    s.showing = S.showing
    local open = {}
    for module in pairs(S.open) do open[#open + 1] = module end
    table.sort(open)
    s.expanded = table.concat(open, ", ")
    local n = 0
    for _ in pairs(S.mine) do n = n + 1 end
    s.widgets = n
    return s
end
-- the in-game list against what the game reports: which rows show, and which are missing or of another kind
function Bridge.commands.settings_menu_catalog()
    local by = current()
    local out, shown, missing = {}, 0, {}
    for _, m in ipairs(CATALOG) do
        local vals = by[m.module]
        local keys = {}
        for _, e in ipairs(m.rows) do
            if e.key then
                local s = vals and vals[e.key]
                if s and s.kind == kindOf(e) then shown = shown + 1; keys[#keys + 1] = e.key
                else missing[#missing + 1] = m.module .. "." .. e.key .. (s and (" (is " .. tostring(s.kind) .. ")") or " (not reported)") end
            end
        end
        out[#out + 1] = { module = m.module, title = m.title, present = vals ~= nil, keys = keys }
    end
    return { shown = shown, missing = missing, mods = out }
end
-- settings_menu_look: what the tab bars and the panel of every Settings screen ON SHOW look like to the game, read
-- only, for the two things that could not be settled from disk on 2026-12-13:
--   * the "Mods" word standing apart from its click area on the full Settings screen. Per bar and tab: its words,
--     whether it is ours or the chosen one, its slot (padding L/T/R/B, size rule, alignments), the size it asks for,
--     the visibility of its text button's four focus marks, and the text button's DisableArrows, animates,
--     IsShownActivated and FontSize. A game tab and ours should read alike; what differs is the cause.
--   * the small panel in the game showing our tab in a strip four rows high. main_sb (the SizeBox around the pages)
--     with its height, least and most height and whether each is set; the size main_sb, the scroll box, each of the
--     five pages and our page ask for; the frame counter's visibility and what it hangs in. Run it once on a game
--     tab and once on ours, in the small panel: the numbers that follow the tab are what sizes the strip.
-- Every read is of a widget INSTANCE (fields named in the header dump, GetVisibility, GetParent of a valid widget);
-- no class is walked, nothing is written. args.all = true: also the screens not on show.
-- TWO KINDS OF READ THIS MOD HAS NOT MADE BEFORE are off unless asked for by hand, on a game that may be lost:
--   args.sizes = true       the size each widget asks for (GetDesiredSize, a call that gives back a struct)
--   args.transforms = true  each tab's, text button's and word's render shift (RenderTransform.Translation)
-- Without them the command still gives the slots, the focus marks, the visibilities and main_sb's set heights.
function Bridge.commands.settings_menu_look(args)
    args = args or {}
    local function vis(w)
        if not valid(w) then return nil end
        local ok, v = pcall(function() return tonumber(w:GetVisibility()) end)
        return ok and v or nil
    end
    local function wants(w)
        if args.sizes ~= true or not valid(w) then return nil end
        local x, y = nil, nil
        pcall(function() local d = w:GetDesiredSize(); x, y = tonumber(d.X), tonumber(d.Y) end)
        return x and (math.floor(x + 0.5) .. " x " .. math.floor((y or 0) + 0.5)) or nil
    end
    local function hangsIn(w)
        local n = nil
        pcall(function() local p = w:GetParent(); if valid(p) then n = p:GetFName():ToString() end end)
        return n
    end
    local function num(v) if type(v) == "number" then return math.floor(v * 10 + 0.5) / 10 end return nil end
    local function flag(v) if type(v) == "boolean" then return v end return nil end
    local function shift(w)
        if args.transforms ~= true or not valid(w) then return nil end
        local x, y = nil, nil
        pcall(function() local t = w.RenderTransform.Translation; x, y = tonumber(t.X), tonumber(t.Y) end)
        return x and (num(x) .. ", " .. num(y or 0)) or nil
    end
    local out = { screens = {} }
    for _, q in ipairs(FindAllOf("quickSettings_C") or {}) do
        if valid(q) and not q:GetFullName():find("Default__", 1, true) and (args.all == true or q:IsVisible()) then
            local full = q:GetFullName()
            local rec = S.screens[full]
            local e = { screen = full:match("[^.:]+$"), onShow = q:IsVisible(), mainMenu = flag(q.isMainMenu), category = num(q.CurrentCategory),
                showingOurs = rec and rec.showing == true or false, opened = rec and rec.opened == true or false, bars = {}, pages = {} }
            for _, barName in ipairs(BARS) do
                local bar = q[barName]
                local bc = valid(bar) and bar.ButtonContainer
                if valid(bc) then
                    local b = { bar = barName, vis = vis(bar), hangsIn = hangsIn(bar), tabs = {} }
                    pcall(function() local p = bar.SlotPadding; b.slotPadding = num(p.Left) .. "/" .. num(p.Top) .. "/" .. num(p.Right) .. "/" .. num(p.Bottom) end)
                    pcall(function() b.sizeRule = tonumber(bar.SizeRule.SizeRule) end)
                    for i = 0, bc:GetChildrenCount() - 1 do
                        local c = bc:GetChildAt(i)
                        if valid(c) then
                            local t = { ours = S.mine[c:GetFullName()] ~= nil or nil, chosen = flag(c.Selected), asks = wants(c), shift = shift(c) }
                            pcall(function() local z = slotNumbers(c); t.slot = z.L .. "/" .. z.T .. "/" .. z.R .. "/" .. z.B .. " rule " .. z.rule .. " across " .. z.h .. " down " .. z.v end)
                            local tb = c.textButton
                            if valid(tb) then
                                pcall(function() t.words = tb.ContentText:GetText():ToString() end)
                                t.button, t.word = wants(tb.Button), wants(tb.ContentText)
                                t.buttonShift, t.wordShift = shift(tb), shift(tb.ContentText)
                                local marks = {}
                                for _, name in ipairs(TAB_MARKS) do marks[#marks + 1] = tostring(vis(tb[name])) end
                                t.marks = table.concat(marks, " ")
                                t.arrowsOff, t.animates, t.activated, t.font = flag(tb.DisableArrows), flag(tb.animates), flag(tb.IsShownActivated), num(tb.FontSize)
                            end
                            b.tabs[#b.tabs + 1] = t
                        end
                    end
                    e.bars[#e.bars + 1] = b
                end
            end
            local sb = q.main_sb
            if valid(sb) then
                e.main_sb = { vis = vis(sb), asks = wants(sb), hangsIn = hangsIn(sb),
                    height = num(sb.HeightOverride), heightSet = flag(sb.bOverride_HeightOverride),
                    least = num(sb.MinDesiredHeight), leastSet = flag(sb.bOverride_MinDesiredHeight),
                    most = num(sb.MaxDesiredHeight), mostSet = flag(sb.bOverride_MaxDesiredHeight) }
            end
            e.scroll = wants(q.scrollbox_main)
            for _, n in ipairs(CATS) do e.pages[n] = tostring(vis(q[n])) .. ", " .. tostring(wants(q[n])) end
            local page = nil
            pcall(function() page = pageOf(q, false) end)
            if page then e.ourPage = tostring(vis(page)) .. ", " .. tostring(wants(page)) end
            e.fps = { box = vis(q.fps_scalebox), boxIn = valid(q.fps_scalebox) and hangsIn(q.fps_scalebox) or nil,
                rows = vis(q.FPS_VB), rowsIn = valid(q.FPS_VB) and hangsIn(q.FPS_VB) or nil, hiddenByUs = rec and rec.fps ~= nil or false }
            out.screens[#out.screens + 1] = e
        end
    end
    out.tabMatched, out.tabMatch, out.remade = S.state.tabMatched, S.state.tabMatch, S.state.remade
    return out
end
