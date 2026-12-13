-- Missing game texts: a built-in Domesday plugin (the user, 2026-12-06: "worker_injured didnt translate").
--
-- What the game does: when a worker is hurt at work (the maintenance system's "Chance of Injury"), the game writes a
-- line to its own log with the text key "worker_injured" and the description key "worker_injured_descr" (tag
-- "Injury"). The game ships no words for those two keys in any of its tables, in any language, so the log shows the
-- bare key. None of the Domesday mods write that line; it is the game's own.
-- (Confirmed 2026-12-13 by a reading of the game's decompiled program, untested in play: one routine of the
-- maintenance code rolls against a death chance: under it the worker dies (tag "death"), else he is hurt (tag
-- "injury", the same name to the game as "Injury"); both lines go to the main player only. The words are table
-- data: the program holds none.)
-- The same holds for more of the game's texts (the audit of 2026-12-12): rows that are not there at all (the approval
-- factors "starvation", "freezing", "missingMarketLeather"), rows that are there but empty (the job of building 40,
-- the description of the log line for a starved animal, a few perk effects) or that read "Todo", and two screens
-- that show a placeholder of the game's old translation script ("[USING_OLD_TRANSLATION_SCRIPT] CORE").
--
-- What this does: gives the game the words.
--   1. Rows. For every key in a set below that a text table of the game does not have, a row is added (a copy of a
--      finished sibling row of that table, its texts then set in all 19 languages from this plugin's language
--      files). A row the game has but left empty or as "Todo" gets its words the same way. A key the game itself has
--      words for (now, or after a patch of the game) is never touched. Log lines already on screen with a bare key
--      get their words too.
--   2. Screens. The tick box of a full-screen message ("Skip all future Tutorials", the game's own row) and, behind a
--      setting that is off, the three tabs of the castle planner: a text block is rewritten only while it still shows
--      the placeholder.
--
--   3. What a building's Yield is of (the user, 2026-12-13: "I converted one of my farm burgage plots to smallholding
--      but now I cant see what crop it is farming"; "add it to the area where it says Yield: None"; "make sure it
--      shows like that everywhere there is a General Yield shown.. which is many buildings not just this one").
--      A home plot with a vegetable garden or an orchard shows its crop on the extension button at the top of its
--      panel. On a smallholding (the burgage upgrade of that name) the game's panel leaves that button out: its row
--      is there and empty, and the panel's own redraw (updateExtensionSlots, tried in play) leaves it empty. And on
--      every building the panel's line "Yield: Modest" does not say of what.
--      So, while a building panel is open, the goods stand after the game's yield word on the panel's productivity
--      part (ProductivityTrackerWidget_C: the row holding "Yield", ":" and YieldResult2), as a text block of our own
--      at the end of that row: "Yield: None  .  Carrots" (with a middle dot). The goods are the game's own list for
--      that line (the part's CurrentlyRelevantProducedGoodsMap: item number -> amount; read in play: a carrot plot
--      {337 = 0}, a plot with hens {7 = 5}), named with the game's own words (DT_Translation_Items, row
--      "ItemId_<number>", the villager plugin's proven read). Where that list is empty and the building grows a crop,
--      the crop's name (this plugin's own word). Setting YIELD_GOODS, on.
--      SEEN IN PLAY 2026-12-13 (by hand, the owner's game): writing after the game's own word does not hold (the
--      game rewrote YieldResult2 within ten seconds); a TextBlock of our own, made with StaticConstructObject, given
--      YieldResult2's font and colour and added to the row, stood untouched for the 20 seconds it was watched. The
--      panel's part is used again for the next building, so the text is rewritten for it, and collapsed where there
--      is nothing to name.
--      Reads: the tracker's CurrentBuilding and its getCropType() (a number), the map (ForEach, numbers copied out),
--      the word table's row. Writes: SetText, SetFont, SetColorAndOpacity, SetVisibility on OUR text block; AddChild
--      on the game's row.
--
-- How (the weather mod's proven way, plugins\weather\plugin.lua ensureLogWords): DataTable:ForEachRow, AddRow,
-- FindRow and a row's language fields; RichTextBlock:SetText on the game's LogEntry_C widgets; TextBlock:GetText and
-- SetText on the two screens (FindFirstOf of the screen's class first: nothing else is done while it is not there).
-- NEVER used here: LoadAsset, hooks, the cheat manager.
--
-- More gaps: add the key and its English words to its set (a new table: a new set, with a finished row of that table
-- as its template), the English to research\i18n\source\new\game_texts.txt, and translate (research\i18n). The rows
-- live in the game's memory until the game is closed.

Bridge.G.game_texts = Bridge.G.game_texts or {}
local S = Bridge.G.game_texts
S.mine = S.mine or {}        -- [table path | key] = true: a row this plugin added or gave its words in this run of the game
S.stats = S.stats or { added = 0, set = 0, shown = 0, runs = 0 }
S.stats.tickBox = S.stats.tickBox or 0
S.stats.tabs = S.stats.tabs or 0
S.stats.crops = S.stats.crops or 0

local API = nil
local DOMAIN = "game_texts"
local LANGS = { "en_US", "zh_CN", "zh_TW", "ja_JA", "ko_KR", "de_DE", "es_ES", "fr_FR", "pt_BR", "pl_PL", "ru_RU", "it_IT", "tr_TR", "cs_CZ", "hu_HU", "uk_UA", "da_DK", "nl_NL", "sv_SE" }
local DIR = "/Game/Translation/HoodedHorse/"
local function own(name) return DIR .. name .. "." .. name end
local function combined(name) return DIR .. "CombinedDataTables/" .. name .. "." .. name end
local NAMES = combined("CDT_AllMenus_Resources_Logs")
local TABLES = { own("DT_Translation_LogEntries"), NAMES }
-- The game's six combined tables. Which of them repeats the rows of which text table is not known for the sets added
-- on 2026-12-12, so each of those sets names all six: a table is only written to when it holds the set's sibling row.
local COMBINED = { NAMES, combined("CDT_MainUI_and_MainMenu"), combined("CDT_HoverTooltip"), combined("CDT_UpgradeTooltip"),
    combined("CDT_FeedbackText"), combined("CDT_CombinedEvents") }
local function withCombined(path) local t = { path }; for _, c in ipairs(COMBINED) do t[#t + 1] = c end return t end
local TEMPLATE = "fire_started"
local LOG_WIDGET = "LogEntry_C"

-- Per cent figures the game keeps outside its text tables (its settings objects). A description that needs one is
-- written only once its figure stands here; until then its row is left as the game has it. Where each is read:
--   /Script/ManorLords.Default__YieldModifierSettings, YieldModifierValues (a map EYieldModifier -> fraction; x 100):
--     20 Perk_TanneryEfficiencyBuff, 21 Perk_WeaveryEfficiencyBuff, 25 Perk_BakeryStoneOvens
--     (24 Perk_ButchersGantry is the check: the game's text says +20%)
--   /Script/ManorLords.Default__PerkSettings, PerkEffectBonuses (a map EPerkEffect -> number):
--     110 ReducedClothingConsumption_LeatherAndLoom (71 ReducedClothingConsumption is the check: the text says -50%)
-- None has been read yet (2026-12-12): take the "--" off a line when its figure is known, as a plain number of per
-- cent (0.2 in the game's map is 20 here).
local NUMBERS = {
    -- TanneryEfficiencyBuff = <per cent>,
    -- WeaveryEfficiencyBuff = <per cent>,
    -- BakeryStoneOvens = <per cent>,
    -- ReducedClothingConsumption_LeatherAndLoom = <per cent>,
}

-- A gap: the game's key = the English words (worded like the game's own "A worker has been crushed in a collapsing
-- building!"). Or a table:
--   { text = English with {placeholders}, fill = { placeholder = a row of the game's own (NAMES table), read in each
--     language } }: the game's own name stands in the line, in the game's own words;
--   { text = English with {n}, num = a name in NUMBERS }: left alone until that figure is known;
--   { same = another row of the same table }: that row's words, in each language.
-- (the game shows most log lines without their "_descr" row, which it does not have either: only worker_injured's is
-- given here, harmless; the others are left out.)
local GAPS = {
    worker_injured = "A worker has been injured!",
    worker_injured_descr = "A worker was hurt at work. Missing maintenance makes injuries more likely.",
    -- the game adds the building itself: "... (Quarry)"
    worker_death_due_to_bad_maintenance = "A worker has died due to missing maintenance!",
    -- the game has this row, empty; its title row animal_death_hunger reads "Animal starved to death."
    animal_death_hunger_descr = { text = "An animal on a Pasture starved to death. Pasture animals need Animal Feed." },
}
-- a settlement reached level N (the region's settlementLevel; the game's names: settlementLv_1 "Small Village" ...)
-- CORRECTED 2026-12-13 (read from the game's decompiled program, research\redundancy_audit_2026-12-13\
-- E_screens_messages_people.md section 5; untested in play): the game writes a LOG LINE with this key only when a
-- region that is NOT the main player's changes level (it goes to the player's log, placed at that region). The
-- player's own new level is no log line: it is the game's banner, which has its words. So this line always tells
-- of ANOTHER LORD's settlement, and until this day its words ("New settlement level: {name}") read like the
-- player's own news. The English was changed; the 18 other language files still carry the old English as their
-- key, so those languages show the new English line until it is translated (research\i18n).
for n = 1, 6 do
    GAPS["settlement_level_changed_" .. n] = { text = "Another lord's settlement has grown: {name}", fill = { name = "settlementLv_" .. n } }
end
-- Approval factors (EApprovalFactorType) the game has no row for. Its own rows are short noun phrases: "Hunger",
-- "Cold", "Not enough Fuel at the Marketplace". The enum calls the firewood factor missingMarketFirewood while the
-- game's row is named missingMarketFuel: a row under the enum's name gets that row's words.
local APPROVAL = {
    ["EApprovalFactorType::starvation"] = { text = "Starvation" },
    ["EApprovalFactorType::freezing"] = { text = "Freezing" },
    ["EApprovalFactorType::missingMarketLeather"] = { text = "Not enough Leather at the Marketplace" },
    ["EApprovalFactorType::missingMarketFirewood"] = { same = "EApprovalFactorType::missingMarketFuel" },
}
-- Job 28 has a row with no name. Only building 40 has that job: the archery range, which the game keeps hidden.
local JOBS = {
    JobID_28 = { text = "Archery Range Worker" },
}
-- Perk effects left empty or as "Todo". The three upgrades are yield modifiers of their workplace (EYieldModifier
-- Perk_TanneryEfficiencyBuff, Perk_WeaveryEfficiencyBuff, Perk_BakeryStoneOvens), worded like the game's finished
-- ones ("Upgrade: Butcher's Gantry (Butcher)" / "Upgrade Effect: Efficiency +20%."). NOT given: FieldFertilityClamp
-- and IncreasedCropExportValue (title and description empty): the data does not say what they do or how much.
local function efficiency(num) return { text = "Upgrade Effect: <img id=\"efficiency\"/><h>Efficiency</> +{n}%.", num = num } end
local PERKS = {
    BakeryStoneOvens = { text = "Upgrade: Stone Ovens (Bakery)" },
    BakeryStoneOvens_desc = efficiency("BakeryStoneOvens"),
    TanneryEfficiencyBuff_desc = efficiency("TanneryEfficiencyBuff"),
    WeaveryEfficiencyBuff_desc = efficiency("WeaveryEfficiencyBuff"),
    -- like the game's "Consumption of all <h>Garments</>: -50%" (ReducedClothingConsumption_desc)
    ReducedClothingConsumption_LeatherAndLoom_desc = { text = "Consumption of <h>Garments</>: -{n}%", num = "ReducedClothingConsumption_LeatherAndLoom" },
}
-- The sets: the gaps of one text table, a finished row of that table (a new row is a copy of it, and only a table
-- that holds it is written to), and the tables the game may read those words from.
local SETS = {
    { name = "log", template = TEMPLATE, tables = TABLES, gaps = GAPS },
    { name = "approval", template = "EApprovalFactorType::hunger", tables = withCombined(own("DT_Translation_Approval")), gaps = APPROVAL },
    { name = "jobs", template = "JobID_29", tables = withCombined(own("DT_Translation_Jobs")), gaps = JOBS },
    { name = "perks", template = "HalfFuelCosts_desc", tables = withCombined(own("DT_Translation_PerkEffects")), gaps = PERKS },
}
local ALL_TABLES = {}
do
    local seen = {}
    for _, st in ipairs(SETS) do
        st.at = {}
        for _, path in ipairs(st.tables) do
            st.at[path] = true
            if not seen[path] then seen[path] = true; ALL_TABLES[#ALL_TABLES + 1] = path end
        end
    end
end

-- The two screens with a placeholder of the game's old translation script standing as text.
local PLACEHOLDER = "[USING_OLD_TRANSLATION_SCRIPT]"
local CARD = "MessageFullscreen_C"                  -- the full-screen message card: made when a message comes up
local SKIP_TABLE, SKIP_ROW = own("DT_Translation_Tutorials"), "skip_future_tutorials"
local TAB_BUTTON = "MLDefaultRadioButton_LeftAligned_C"      -- the castle planner's three tab buttons
local TABS = { ["CORE"] = { text = "Core" }, ["FORTIFICATIONS"] = { text = "Fortifications" }, ["ADD-ONS"] = { text = "Add-ons" } }

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function setting(k, d) local v = API and API.settings and API.settings[k]; if v == nil then return d end return v end
local function find(path) local ok, o = pcall(StaticFindObject, path); if ok and valid(o) then return o end return nil end
local function words(lang, text)
    local D = Bridge.Domesday
    if lang ~= "en_US" and D and type(D.tl) == "function" then
        local ok, s = pcall(D.tl, lang, text, nil, DOMAIN)
        if ok and type(s) == "string" and s ~= "" then return s end
    end
    return text
end
-- a row the game has but never finished: empty, or the developers' "Todo". Its language fields are set in place (the
-- same write as on a row this plugin added; first done on a row of the game's own on 2026-12-12). false here: only
-- rows the game does not have at all are given (the approval factors), the unfinished ones are left as they are.
local FILL_GAME_ROWS = false   -- OFF AGAIN 2026-12-12 20:10: it worked at 19:58:03, the whole computer bugchecked ~20 s later (cause unknown; see NEXT_SESSION.md)
local function unfinished(en)
    if not FILL_GAME_ROWS then return false end
    local s = (tostring(en or ""):match("^%s*(.-)%s*$") or ""):lower()
    return s == "" or s == "todo"
end

-- one gap's words in one language; nil when a name or a figure of the game's that it needs is not known
-- (tt: the table being written to, for a gap that takes another row's words)
local function compose(lang, gap, tt)
    if type(gap) == "string" then return words(lang, gap) end
    if gap.same then
        local s
        if tt then pcall(function() s = tt:FindRow(gap.same)[lang]:ToString() end) end
        if type(s) ~= "string" or s == "" then return nil end
        return s
    end
    local s = words(lang, gap.text)
    if gap.num then
        local n = NUMBERS[gap.num]
        if type(n) ~= "number" then return nil end
        s = s:gsub("{n}", function() return ("%g"):format(n) end)
    end
    local names = gap.fill and find(NAMES) or nil
    for ph, rowName in pairs(gap.fill or {}) do
        local name
        if names then pcall(function() name = names:FindRow(rowName)[lang]:ToString() end) end
        if type(name) ~= "string" or name == "" then return nil end
        s = s:gsub("{" .. ph .. "}", function() return name end)
    end
    return s
end
local function playerLang()
    local D = Bridge.Domesday
    if D and type(D.lang) == "function" then
        local ok, l = pcall(D.lang)
        if ok and type(l) == "string" and l ~= "" then return l end
    end
    return "en_US"
end
local function tableId(tt)
    local ok, a = pcall(function() return tt:GetAddress() end)
    return ok and tostring(a) or "?"
end
-- the game's text tables that are there now, as one line (it changes when the game makes a table afresh)
local function tablesNow()
    local ids = {}
    for _, path in ipairs(ALL_TABLES) do local tt = find(path); if tt then ids[#ids + 1] = tableId(tt) end end
    return table.concat(ids, ","), #ids
end

-- one key of a set in one table: the row (added when the table has none) and its words in every language
local function giveWords(tt, path, st, key, gap, have, templateEn, c)
    local id = path .. "|" .. key
    local text = compose("en_US", gap, tt)
    if not text then return end        -- a name or a figure of the game's is missing: this key is left as the game has it
    if not have[key] then
        tt:AddRow(key, tt:FindRow(st.template))
        S.mine[id] = true; c.added = c.added + 1
    end
    local row = tt:FindRow(key)
    if not row then return end
    local en = row.en_US:ToString()
    -- ours: added in this run, or still the copied row's words, or already our English, or a row the game left unfinished
    if S.mine[id] or en == templateEn or en == text or unfinished(en) then
        S.mine[id] = true
        if en ~= text or row.de_DE:ToString() ~= (compose("de_DE", gap, tt) or text) then
            for _, lang in ipairs(LANGS) do row[lang] = compose(lang, gap, tt) or text end
            c.given = c.given + 1
        end
    else
        c.games = c.games + 1          -- the game has its own words for this key: left alone
    end
end

-- the rows, in every table the game reads those words from. Returns how many times a table was served for a set,
-- the rows given their words, and the last key that failed (nil when none did).
local function ensure()
    local served, problem = 0, nil
    local c = { added = 0, given = 0, games = 0 }
    for _, path in ipairs(ALL_TABLES) do
        local tt = find(path)
        if tt then
            -- the sets this table holds (it has their sibling row), and their keys
            local sets, want = {}, {}
            for _, st in ipairs(SETS) do
                if st.at[path] and tt:FindRow(st.template) then
                    sets[#sets + 1] = st
                    for key in pairs(st.gaps) do want[key] = true end
                end
            end
            if #sets > 0 then
                local have = {}
                tt:ForEachRow(function(name) local k = tostring(name); if want[k] then have[k] = true end end)
                for _, st in ipairs(sets) do
                    served = served + 1
                    local templateEn = tt:FindRow(st.template).en_US:ToString()
                    for key, gap in pairs(st.gaps) do
                        local ok, err = pcall(giveWords, tt, path, st, key, gap, have, templateEn, c)
                        if not ok then problem = st.name .. " " .. key .. ": " .. tostring(err) end
                    end
                end
            end
        end
    end
    S.stats.added = S.stats.added + c.added
    S.stats.set = S.stats.set + c.given
    S.stats.runs = S.stats.runs + 1
    S.gameHas = c.games
    return served, c.given, problem
end

-- log lines already on screen that still show a bare key: their words, in the player's language
local function showNow()
    local n = 0
    local ok, list = pcall(FindAllOf, LOG_WIDGET)
    if not ok or type(list) ~= "table" then return 0 end
    local lang = playerLang()
    for _, w in ipairs(list) do
        if valid(w) then
            pcall(function()
                local rich = w.log_rich_text
                if not valid(rich) then return end
                -- "key" or "key (Quarry)": the game's own addition after the key is kept
                local key, rest = rich:GetText():ToString():match("^(%S+)(.*)$")
                local gap = key and GAPS[key]
                if gap then
                    local text = compose(lang, gap) or compose("en_US", gap)
                    if text then rich:SetText(FText(text .. rest)); n = n + 1 end
                end
            end)
        end
    end
    S.stats.shown = S.stats.shown + n
    return n
end

-- ---------------------------------------------------------------- the two screens
-- the game's own words for one of its rows, in the player's language (English where that column is empty)
local function gameWords(path, key)
    local tt = find(path)
    if not tt then return nil end
    local lang, s = playerLang(), nil
    pcall(function()
        local row = tt:FindRow(key)
        if not row then return end
        s = row[lang]:ToString()
        if type(s) ~= "string" or s == "" then s = row.en_US:ToString() end
    end)
    if type(s) == "string" and s ~= "" then return s end
    return nil
end
-- what stands after the placeholder in a text block ("CORE"); nil when the block shows proper words
local function leftover(block)
    if not valid(block) then return nil end
    local s = block:GetText():ToString()
    if type(s) ~= "string" or s:sub(1, #PLACEHOLDER) ~= PLACEHOLDER then return nil end
    return s:sub(#PLACEHOLDER + 1):match("^%s*(.-)%s*$") or ""
end
-- Every widget of a class whose text block still shows the placeholder gets the words wordsFor(what stands after
-- the placeholder) gives (nil: left as it is). look = true: nothing is written. Nothing but one FindFirstOf while no
-- widget of the class is there. Returns the blocks rewritten, the widgets seen, and what stood after the placeholder.
local function mend(class, field, wordsFor, look)
    local written, widgets, seen = 0, 0, {}
    if not valid(FindFirstOf(class)) then return written, widgets, seen end
    local list = FindAllOf(class)
    if type(list) ~= "table" then return written, widgets, seen end
    for _, w in ipairs(list) do
        if valid(w) then
            widgets = widgets + 1
            pcall(function()
                local block = w[field]
                local key = leftover(block)
                if not key then return end
                seen[#seen + 1] = key
                if look then return end
                local text = wordsFor(key)
                if type(text) == "string" and text ~= "" then block:SetText(FText(text)); written = written + 1 end
            end)
        end
    end
    return written, widgets, seen
end
-- the tick box of the full-screen message card: the game's own row "Skip all future Tutorials"
local function cardPass(look)
    local n, widgets, seen = mend(CARD, "skip_tutorials_txt", function() return gameWords(SKIP_TABLE, SKIP_ROW) end, look)
    if n > 0 then S.stats.tickBox = S.stats.tickBox + n; S.screenLast = os.date("%H:%M:%S") .. " the tick box of a message card" end
    return n, widgets, seen
end
-- the castle planner's three tab buttons
local function tabsPass(look)
    local lang = playerLang()
    local n, widgets, seen = mend(TAB_BUTTON, "TextBlock_0", function(key)
        local tab = TABS[key:upper()]
        return tab and words(lang, tab.text) or nil
    end, look)
    if n > 0 then S.stats.tabs = S.stats.tabs + n; S.screenLast = os.date("%H:%M:%S") .. " " .. tostring(n) .. " tab(s) of the castle planner" end
    return n, widgets, seen
end
-- ---------------------------------------------------------------- 3. what a Yield is of (see the head of this file)
local CROP = {
    TRACKER = "ProductivityTrackerWidget_C",
    ITEMS = "/Game/Translation/HoodedHorse/DT_Translation_Items.DT_Translation_Items",   -- the game's words for goods
    SEP = "  \194\183  ",                                 -- two spaces, a middle dot, two spaces: after the game's yield word
    MOST = 3,                                            -- goods named at most; more: the first of them and "..."
    -- item numbers that are no goods: the game's pretend items for a house's need of a church (SEEN IN PLAY
    -- 2026-12-13: a plain house listed 340 and read "Yield: None . Church Access (Wood or Better)") and its two
    -- "limit" items (EItemType, checked by the platform as warnings: enums below)
    NOT = { [318] = true, [319] = true, [340] = true, [341] = true, [342] = true, [343] = true },
    SHOWN = 4, COLLAPSED = 1,                            -- ESlateVisibility: SelfHitTestInvisible, Collapsed
    -- ECropType -> this plugin's English word, used only where the game's list of goods is empty (the numbers are
    -- checked by the platform as warnings: enums below)
    NAMES = { [4] = "Brushwood", [5] = "Vegetables", [8] = "Herbs", [9] = "Apples", [10] = "Carrots", [11] = "Cabbages",
        [12] = "Beetroots", [13] = "Pears", [14] = "Quinces" },
}
S.goodNames = S.goodNames or {}      -- language | item number -> the game's word (false: it has none)
-- the game's word for a good in the player's language (nil: none)
function CROP.good(lang, id)
    local key = lang .. "|" .. id
    local v = S.goodNames[key]
    if v == nil then
        v = gameWords(CROP.ITEMS, "ItemId_" .. id) or false
        if find(CROP.ITEMS) then S.goodNames[key] = v end       -- (not remembered while the table is not there yet)
    end
    return v or nil
end
-- what the yield line of this productivity part is of, as words in the player's language (nil: nothing to name)
function CROP.of(w, lang)
    local ids = {}
    pcall(function()
        w.CurrentlyRelevantProducedGoodsMap:ForEach(function(k)
            local id = tonumber(k:get())
            if id and #ids < 12 and not CROP.NOT[math.floor(id)] then ids[#ids + 1] = math.floor(id) end
        end)
    end)
    table.sort(ids)
    local names = {}
    for _, id in ipairs(ids) do
        local n = CROP.good(lang, id)
        if n then names[#names + 1] = n end
    end
    if #names > CROP.MOST then names = { names[1], names[2], names[3], "..." } end
    if #names > 0 then return table.concat(names, ", ") end
    -- no goods listed: a building that grows a crop still says which
    local b = w.CurrentBuilding
    if not valid(b) then return nil end
    local crop = nil
    pcall(function() crop = CROP.NAMES[tonumber(b:getCropType()) or 0] end)
    return crop and words(lang, crop) or nil
end
-- our text block in the tracker's yield row: the one plain TextBlock there (the game's own are MLTextBlock)
function CROP.ours(row)
    for k = 0, (tonumber(row:GetChildrenCount()) or 0) - 1 do
        local c = row:GetChildAt(k)
        if valid(c) and c:GetFullName():match("^(%S+)") == "TextBlock" then return c end
    end
    return nil
end
-- Every open productivity part: what its yield is of, after the game's yield word; nothing where there is nothing to name.
-- look = true: nothing is written or made. Nothing but one FindFirstOf while no such part exists. Returns the texts
-- set or made, the open parts seen, and the words that stand (or would stand) there.
local function cropPass(look)
    local written, widgets, seen = 0, 0, {}
    if not valid(FindFirstOf(CROP.TRACKER)) then return written, widgets, seen end
    local list = FindAllOf(CROP.TRACKER)
    if type(list) ~= "table" then return written, widgets, seen end
    local lang = nil
    for _, w in ipairs(list) do
        if valid(w) then
            local ok, err = pcall(function()
                if w:IsVisible() ~= true then return end
                widgets = widgets + 1
                local src = w.YieldResult2
                if not valid(src) then return end
                local over = src:GetParent()             -- the overlay around the yield word
                if not valid(over) then return end
                local row = over:GetParent()             -- the row: "Yield", ":", the word
                if not valid(row) then return end
                lang = lang or playerLang()
                local name = CROP.of(w, lang)
                local mine = CROP.ours(row)
                if not name then                         -- nothing to name here: our text, if there, says nothing
                    if mine and not look and mine:GetVisibility() ~= CROP.COLLAPSED then mine:SetVisibility(CROP.COLLAPSED); written = written + 1 end
                    return
                end
                local want = CROP.SEP .. name
                seen[#seen + 1] = want
                if look then return end
                if not mine then
                    local cls = StaticFindObject("/Script/UMG.TextBlock")
                    if not valid(cls) then return end
                    mine = StaticConstructObject(cls, w)
                    if not valid(mine) then return end
                    pcall(function() mine:SetFont(src.Font) end)
                    pcall(function() mine:SetColorAndOpacity(src.ColorAndOpacity) end)
                    mine:SetText(FText(want))
                    local slot = row:AddChild(mine)
                    if valid(slot) then pcall(function() slot:SetVerticalAlignment(2) end) end
                    written = written + 1
                    S.stats.crops = S.stats.crops + 1
                    S.screenLast = os.date("%H:%M:%S") .. " what a Yield line is of"
                    return
                end
                if mine:GetText():ToString() ~= want then mine:SetText(FText(want)); written = written + 1 end
                if mine:GetVisibility() ~= CROP.SHOWN then mine:SetVisibility(CROP.SHOWN); written = written + 1 end
            end)
            if not ok then S.cropError = tostring(err) end
        end
    end
    return written, widgets, seen
end
-- switched off or stopped: our texts on open panels say nothing (they go with their panel)
local function cropHide()
    local list = valid(FindFirstOf(CROP.TRACKER)) and FindAllOf(CROP.TRACKER) or nil
    if type(list) ~= "table" then return end
    for _, w in ipairs(list) do
        pcall(function()
            if not valid(w) then return end
            local mine = CROP.ours(w.YieldResult2:GetParent():GetParent())
            if mine and mine:GetVisibility() ~= CROP.COLLAPSED then mine:SetVisibility(CROP.COLLAPSED) end
        end)
    end
end
-- every few seconds: one FindFirstOf while no message card is up (and one more with the castle tabs switched on, and
-- one for the productivity part of a building panel)
local function screensTick()
    if setting("ENABLED", true) == false then return end
    local ok, err = pcall(function()
        if setting("TUTORIAL_TICK_BOX", true) ~= false then cardPass(false) end
        if setting("CASTLE_TABS", false) == true then tabsPass(false) end
        if setting("YIELD_GOODS", true) ~= false then cropPass(false)
        elseif S.cropWasOn ~= false then cropHide() end
        S.cropWasOn = setting("YIELD_GOODS", true) ~= false
    end)
    if ok then S.screenError = nil else S.screenError = tostring(err) end
end

-- every few seconds: cheap unless the game's tables are new (a first load, or the game made them afresh)
local function rowsTick()
    if setting("ENABLED", true) == false then return end
    local key, n = tablesNow()
    if n == 0 then return end
    if S.doneFor == key then
        -- the rows stand; a log made before they did may still show the key (looked at a few times, then left)
        if (S.looks or 0) > 0 then S.looks = S.looks - 1; showNow() end
        return
    end
    local ok, served, changed, problem = pcall(ensure)
    if not ok then
        S.error = tostring(served)
        S.fails = (S.fails or 0) + 1
        if S.fails >= 5 then S.doneFor = key end      -- five failures in a row: left until the tables are new or the plugin restarts
        return
    end
    S.error, S.fails = problem, 0
    if (served or 0) > 0 then
        S.doneFor = key
        S.looks = 3
        S.last = os.date("%H:%M:%S") .. " tables served " .. tostring(served) .. ", rows given their words " .. tostring(changed)
        showNow()
    end
end
local function tick()
    local ok, err = pcall(rowsTick)
    if not ok then S.error = tostring(err) end
end

-- args: { set = "log" | "approval" | "jobs" | "perks" } for one set only (all of them when left out)
local function cmdStatus(args)
    local only = type(args) == "table" and args.set or nil
    local rows, waiting = {}, {}
    for _, st in ipairs(SETS) do
        if not only or only == st.name then
            for key, gap in pairs(st.gaps) do
                if type(gap) == "table" and gap.num and type(NUMBERS[gap.num]) ~= "number" then waiting[#waiting + 1] = key end
            end
            for i, path in ipairs(st.tables) do
                local tt = find(path)
                local short = path:match("([^%.]+)$") or path
                local r = { set = st.name, table = short, found = tt ~= nil, holdsTheSet = false, keys = {} }
                if tt then
                    pcall(function()
                        if not tt:FindRow(st.template) then return end
                        r.holdsTheSet = true
                        local have = {}
                        tt:ForEachRow(function(name) local k = tostring(name); if st.gaps[k] then have[k] = true end end)
                        for key in pairs(st.gaps) do
                            local e = { key = key, row = have[key] == true, ours = S.mine[path .. "|" .. key] == true }
                            if have[key] then pcall(function() local row = tt:FindRow(key); e.en_US = row.en_US:ToString(); e.de_DE = row.de_DE:ToString() end) end
                            r.keys[#r.keys + 1] = e
                        end
                        table.sort(r.keys, function(a, b) return a.key < b.key end)
                    end)
                end
                -- a set's own table is always listed; a combined table only when it holds the set's rows
                if i == 1 or r.holdsTheSet then rows[#rows + 1] = r end
            end
        end
    end
    table.sort(waiting)
    return { ok = true, enabled = setting("ENABLED", true) ~= false, tables = rows, gameHasItsOwn = S.gameHas or 0,
        waitingForAFigure = waiting, last = S.last or "nothing yet", error = S.error or "none",
        screens = { tickBox = setting("TUTORIAL_TICK_BOX", true) ~= false, castleTabs = setting("CASTLE_TABS", false) == true,
            yieldGoods = setting("YIELD_GOODS", true) ~= false, cropError = S.cropError or "none",
            last = S.screenLast or "nothing yet", error = S.screenError or "none" },
        stats = S.stats }
end

-- The screens' pass, now. args: { look = true } writes nothing and only tells what the text blocks show;
-- { tabs = true } also does the castle planner's tabs while their setting is off (the test step for them).
local function cmdScreens(args)
    local a = type(args) == "table" and args or {}
    local look = a.look == true
    local function run(pass)
        local ok, written, widgets, seen = pcall(pass, look)
        if not ok then return { error = tostring(written) } end
        return { widgets = widgets, written = written, placeholders = table.concat(seen, " | ") }
    end
    local out = { ok = true, look = look, tickBox = run(cardPass) }
    if a.tabs == true or setting("CASTLE_TABS", false) == true then out.castleTabs = run(tabsPass) end
    if setting("YIELD_GOODS", true) ~= false then out.yieldGoods = run(cropPass) end
    return out
end

return {
    name = "game_texts",
    title = "Missing game texts",
    version = "0.4.0",
    api = "1",
    about = "Supplies words where the game shows a bare code name or nothing: log lines, names and descriptions, and what a building's Yield is of.",
    author = "Domesday",

    settings = {
        ENABLED = { type = "bool", default = true, text = "Supply the missing words. Off takes effect the next time the game starts." },
        TUTORIAL_TICK_BOX = { type = "bool", default = true, text = "Put the game's own words on the tick box of a tutorial message, where the game shows a code name." },
        CASTLE_TABS = { type = "bool", default = false, text = "Name the three tabs of the castle planner, where the game shows code names." },
        YIELD_GOODS = { type = "bool", default = true, since = "0.4.0", text = "After Yield on a building's panel, name what it yields. On a smallholding this is the only place that says what it grows." },
    },

    -- the game's own numbers this file holds (the platform checks them before the plugin starts)
    enums = { { "ECropType", "Brushwood", 4, warn = true },
        { "ECropType", "Vegetables", 5, warn = true }, { "ECropType", "Herbs", 8, warn = true },
        { "ECropType", "Apples", 9, warn = true }, { "ECropType", "Carrots", 10, warn = true },
        { "ECropType", "Cabbages", 11, warn = true }, { "ECropType", "Beetroots", 12, warn = true },
        { "ECropType", "Pears", 13, warn = true }, { "ECropType", "Quinces", 14, warn = true },
        { "EItemType", "hunting_limit", 318, warn = true }, { "EItemType", "fishing_limit", 319, warn = true },
        { "EItemType", "VirtualRequirementItem_Faith_Lv1", 340, warn = true }, { "EItemType", "VirtualRequirementItem_Faith_Lv2", 341, warn = true },
        { "EItemType", "VirtualRequirementItem_Faith_Lv3", 342, warn = true }, { "EItemType", "VirtualRequirementItem_Faith_Lv4", 343, warn = true } },

    start = function(api)
        API = api
        S.doneFor, S.looks, S.fails = nil, nil, nil
        api.every(5, tick, "tick")
        api.every(3, screensTick, "screens")
        api.command("status", cmdStatus)
        api.command("show", function() return { ok = true, lines = showNow() } end)
        api.command("screens", cmdScreens)
    end,

    stop = function(api) pcall(cropHide) end,

    reloaded = function(api) S.doneFor = nil end,
}
