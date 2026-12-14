-- Feast days (festivals): a Domesday plugin.
-- WRITTEN AT THE DESK 2026-12-13. NOTHING OF IT HAS RUN IN THE GAME. Every part that reaches the game or another
-- plugin stands behind a switch of PROVEN below, all false as shipped: with them false this plugin does nothing but
-- answer its commands.
--
-- The idea is another mod's (Village Festivals: four yearly festivals and a procession in hard times, decided ten days
-- ahead; knowledge\mods\village-festivals.md). The owner wants the whole idea in this pack, in its own manner. Nothing
-- of that mod's code, days or wording is used.
--
-- WHAT IT IS
--   Four feast days in the year that the lord may keep or let pass. Before each, the reeve asks once, on the village
--   events' own card. A feast that is kept takes ale and food from the village's stores on the day itself, a few
--   villagers come together for a short while, and the village's mood is better for some weeks, as a row with the
--   feast's name in the game's own approval list.
--
-- WHICH DAYS (decided at the desk; the reason)
--   The four old turning days of the farming year, which lie between the solstices and the equinoxes and so about a
--   quarter of a year apart (88, 92, 102 and 83 days). The day is the game's own day of the year
--   (TemporalComponent.day through api.view.calendar: day 60 is the first of March, the first day of spring).
--     Candlemas   day 33  (2 February)    the candles are blessed; bread first      scene: vigil (before the church)
--     May Day     day 121 (1 May)         the May ale; eggs, cheese and milk first  scene: gathering
--     Lammas      day 213 (1 August)      the first loaf of the new corn; bread     scene: feast
--     Martinmas   day 315 (11 November)   the killing time; meat first              scene: feast
--   And, without any asking, a VIGIL in hard times: after a calamity of the weather that cost something, or when a
--   village's approval has stood very low for three days, a little food goes to the poor and the village prays.
--   Once a year a village at most. It has a switch of its own (PROVEN.vigil) because it takes goods unasked.
--
-- WHAT A FEAST TAKES (the rule)
--   By the number of families of the village on the day (Region.workerFamilies), times the setting SIZE:
--     Candlemas, Lammas   1 ale for every 2 families, 1 food for every family
--     May Day             1 ale for every family, 1 food for every 2 families
--     Martinmas           1 ale for every 2 families, 3 food for every 2 families
--     the vigil           no ale, 1 food for every 2 families
--   each rounded up, 1 at least. Ale may be mead or cider where the ale runs short. Food is taken from the feast's
--   own dish first and then from whatever food the stores hold most of. A feast kept POORLY takes half of both
--   (rounded up). Only free goods count (not what the game has reserved), and the goods are counted before anything
--   is taken, because the game's consumeGood takes what there is even when that is too little: a feast is the whole
--   amount or nothing. A village with no ale at all keeps no feast.
--
-- WHAT IT GIVES
--   A row in the region's approval list, through the approval rows' service: +4 with the feast's name for 30 days
--   (Martinmas 45), +2 for a feast kept poorly ("May Day, poorly kept"), +2 for 20 days for a vigil. A lord who
--   PROMISED a feast on the card and whose stores cannot lay even a poor one on the day gets "No feast was kept",
--   -2 for 15 days. Letting a feast pass, by the button, by silence or by the setting, costs nothing at all.
--   Without the approval rows there is no feast: nothing is asked for and nothing is taken, because goods would be
--   paid for nothing. Without the village scenes the feast is kept all the same, only nobody is seen gathering.
--
-- THE CHOICE
--   One card for each feast, through the village events' own road ("events.choice"): it takes a turn of the village
--   events instead of adding a message, so the player gets no more cards than before; at most four a year. The
--   events' turns lie 25 to 55 days apart, so the card is asked for from 66 days before the feast and names the day,
--   not a number of days. Once on the screen it waits 10 days for an answer. A card that has had no turn by the tenth
--   day before the feast is taken back, and the feast passes unasked that year: never a card that could not be given
--   its days, never one after the day. The card has two buttons, the choice three answers:
--     "Keep the feast"      a promise; the goods are taken on the day
--     "Less, or nothing"    turns the page (the next page of the same matter comes without a turn, as the Tales do it):
--         "Keep it poorly"  a promise of half
--         "Let it pass"     nothing happens
--   Left unanswered for its days: the feast passes. A card is not asked for while the stores could not lay even a
--   poor feast (the answer would be forced), nor while the mood could not be given.
--   The setting ANSWER fixes the answer for every feast with NO message at all: "Always keep" (each feast is kept
--   when the stores allow, poorly when they allow only that, and not at all otherwise, with no malus because nothing
--   was promised) or "Never keep".
--
-- ON THE DAY (also one to three days late: the day clock may skip a day, and a calamity puts a feast off)
--   No feast while a calamity of the weather rages or gathers (read from the weather's own record, as the scenes read
--   it): it is put off for up to three days and then lapses without harm. A village under attack keeps none, without
--   harm. Otherwise, for each village of the lord's with enough families: the goods are counted, taken (each take read
--   back), the mood is asked for, and for the largest village that kept it a scene is asked for. A take that came up
--   short after the count makes the feast a poor one if half is covered; otherwise what was taken is put back through
--   the lever store.give. The same when the mood is refused after the goods were taken: the goods go back.
--
-- WHAT THE GAME DOES ALREADY, so that this does not repeat it
--   The game has no feast day: nothing in its header dump is named feast, festival or holiday. What it has are
--   standing needs. A church: the factors missingChurch and churchLevelGood. Ale at the tavern: a need of every family
--   (its ConsumptionStatus.ale), the factors drinking and missingEntertainment, and the amenities of the house levels.
--   Food: hunger, and foodVarietyGood. Those are monthly and standing, and this plugin leaves them alone: a feast is a
--   single day's draw of ale and food on top of them, and a named row for some weeks.
--   This pack's own village events hold story cards about some of the same days (The May feast, The Lammas loaf,
--   Martinmas killing, Candles for Candlemas): one-off cards with silver or influence, drawn by chance. They take no
--   goods by the family, show no scene and give no mood. The service "festivals.calendar" tells which days are kept
--   here and names those cards, should the village events want to leave them out while the feasts run (a change in
--   their file, not made from here).
--
-- EQUAL FOOTING, SAID PLAINLY
--   The other lords' villages cannot be asked and keep no feast: nothing in this pack makes a lord's village decide
--   anything or spend goods on a day. So a feast is a gain only the player can have, and it is kept modest for that
--   reason: four points for a month, four times a year at most, never free, paid in ale and food that the village
--   would otherwise drink and eat.
--
-- Game calls, every one a kind this pack already makes elsewhere (the report of 2026-12-13 names the dump lines):
--   reads   BP_Region_C (ownerPawn, regionName, workerFamilies, Approval, isUnderAttack, getNumTotalPopulation,
--           getStockOfGood), SMBuildingMaster (ownerPawn, Region, Data.bType, Data.constructed), the calendar through
--           api.view.calendar, the weather's own record of a calamity (a Lua table, no game call)
--   writes  region:consumeGood(good, n, store, false, true, false); the lever store.give for goods put back
--   asks    events.choice, scenes.play / scenes.ready / scenes.stop, approval_rows.add / .end / .ready
-- NEVER used here: hooks, key binds, LoadAsset, timers of the loader, widgets, any spawn call, setTask.

-- (2026-12-13 18:34, watched in play: ask_once raised the Lammas card as a message scroll, the waiting bar named it
-- "Lammas, 2 days left to answer", the player answered page 1 with the second button and page 2 with the first, and
-- festivals_status held both answers, state answered. So: ask = true. Nothing else has run.)
local PROVEN = {
    ask = true,      -- a feast's choice asked of the village events and its answer taken (events.choice, the bus event
                     -- events.answered). Steps ask_once, ask_undo.
    take = false,    -- ale and food taken from a region's stores from this plugin (region:consumeGood, proven in play by
                     -- the traders; here in a new place and for several goods in a row). Steps feast_once, feast_undo.
    row = false,     -- the mood asked of the approval rows (approval_rows.add). Step feast_once.
    scene = false,   -- a scene asked of the village scenes (scenes.play). Step feast_once.
    vigil = false,   -- the vigil in hard times comes by itself (the same calls; it takes a little food unasked).
                     -- Step feast_once { feast = "vigil" }.
}

local NAME = "festivals"
local YEAR = 365               -- the game's days in a year
local GRACE = 3                -- a feast is still kept this many days after its day (a skipped day, a storm)
local MAX_VILLAGES = 6         -- the lord's regions looked at, the largest first
local BROKEN, BROKEN_DAYS = 2, 15      -- "No feast was kept": for a feast promised and not laid
local UNSHOWN_MAX = 3          -- a card the game would not show is asked for again this often
local ANSWER_DAYS = 10         -- a feast's card waits this many days for an answer, once it is on the screen
local TEST_DAYS = 3            -- the step ask_once: its card is put away unanswered after this many days
local TINY = { drink = 1, food = 2 }   -- the step feast_once takes this much, whatever the village's size
local LOG_KEEP = 40
local SAME_FEAST = 20          -- a record is this keeping's own when its day lies within so many days of the day reckoned today

local ALE = 28                 -- EItemType::Ale
local MEAD = 325               -- EItemType::mead
local CIDER = 327              -- EItemType::cider
local BT_STOREHOUSE_1 = 72     -- EBuildingType::Storehouse_Lv1
local BT_STOREHOUSE_2 = 99     -- EBuildingType::Storehouse_Lv2
local BT_GRANARY_1 = 80        -- EBuildingType::Granary_Lv1
local BT_GRANARY_2 = 68        -- EBuildingType::Granary_Lv2
-- the game's numbers this file holds (checked before the plugin starts: a number that moved would take the wrong good)
local ENUMS = {
    { "EItemType", "Ale", 28 }, { "EItemType", "mead", 325 }, { "EItemType", "cider", 327 },
    { "EItemType", "WheatBread", 172 }, { "EItemType", "RyeBread", 170 }, { "EItemType", "Eggs", 220 }, { "EItemType", "Cheese", 348 },
    { "EItemType", "Milk", 221 }, { "EItemType", "Beef", 335 }, { "EItemType", "Pork", 334 }, { "EItemType", "Mutton", 332 },
    { "EItemType", "sausage", 320 }, { "EItemType", "Chevon", 333 }, { "EItemType", "ChickenMeat", 336 }, { "EItemType", "Venison", 331 },
    { "EItemType", "SmallGame", 330 }, { "EItemType", "Berries", 171 }, { "EItemType", "mushrooms", 279 }, { "EItemType", "fish", 30 },
    { "EItemType", "Eel", 32 }, { "EItemType", "smokedfish", 323 }, { "EItemType", "Carrots", 337 }, { "EItemType", "Cabbages", 338 },
    { "EItemType", "Beetroots", 339 }, { "EItemType", "Pears", 45 }, { "EItemType", "Quinces", 46 }, { "EItemType", "apples", 296 },
    { "EItemType", "Honey", 141 }, { "EItemType", "zweiback", 324 }, { "EItemType", "lebkuchen", 326 },
    { "EBuildingType", "Storehouse_Lv1", 72 }, { "EBuildingType", "Storehouse_Lv2", 99 },
    { "EBuildingType", "Granary_Lv1", 80 }, { "EBuildingType", "Granary_Lv2", 68 },
}
local STOREHOUSES = { [BT_STOREHOUSE_1] = true, [BT_STOREHOUSE_2] = true }
local GRANARIES = { [BT_GRANARY_1] = true, [BT_GRANARY_2] = true }
local DRINK = { ALE, MEAD, CIDER }                              -- in this order
local BREAD = { 172, 170 }
local DAIRY = { 220, 348, 221 }
local MEAT = { 335, 334, 332, 320, 333, 336, 331, 330 }
-- everything people eat (the village events' and the companies' list)
local FOOD = { 170, 172, 171, 279, 330, 331, 220, 221, 30, 32, 323, 320, 332, 333, 334, 335, 336, 337, 338, 339, 45, 46, 296, 141, 348, 324, 326 }
-- plain English names for the steps' answers and the log (never shown to the player)
local GOODS = { [28] = "Ale", [325] = "Mead", [327] = "Cider", [172] = "Wheat bread", [170] = "Rye bread", [220] = "Eggs", [348] = "Cheese",
    [221] = "Milk", [335] = "Beef", [334] = "Pork", [332] = "Mutton", [320] = "Sausage", [333] = "Goat meat", [336] = "Chicken", [331] = "Venison",
    [330] = "Small game", [171] = "Berries", [279] = "Mushrooms", [30] = "Fish", [32] = "Eel", [323] = "Smoked fish", [337] = "Carrots",
    [338] = "Cabbages", [339] = "Beetroots", [45] = "Pears", [46] = "Quinces", [296] = "Apples", [141] = "Honey", [324] = "Zwieback", [326] = "Gingerbread" }

-- the feasts: day = the game's day of the year; drink and food = for every family; good = the points of the mood
local FEASTS = {
    { id = "candlemas", day = 33, scene = "vigil", drink = 0.5, food = 1, dish = BREAD, good = 4, days = 30 },
    { id = "may_day", day = 121, scene = "gathering", drink = 1, food = 0.5, dish = DAIRY, good = 4, days = 30 },
    { id = "lammas", day = 213, scene = "feast", drink = 0.5, food = 1, dish = BREAD, good = 4, days = 30 },
    { id = "martinmas", day = 315, scene = "feast", drink = 0.5, food = 1.5, dish = MEAT, good = 4, days = 45 },
}
local VIGIL = { id = "vigil", scene = "vigil", drink = 0, food = 0.5, dish = BREAD, good = 2, days = 20, only = "full",
    EVERY = 365,       -- a village keeps one vigil in this many days at most
    AFTER = 5,         -- within this many days after a calamity
    LOW = 30, LOW_DAYS = 3,    -- or when approval has stood at or below LOW for this many days in a row
    CLEAR = 7 }        -- never within this many days before a feast day
local ROW_BROKEN = "No feast was kept"
local ROW_TEST = "A feast day (test)"

Bridge.G.festivals = Bridge.G.festivals or {}
local S = Bridge.G.festivals   -- this game run: plain values only, never a game object
local API = nil
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end

-- ---------------------------------------------------------------- small helpers
local function n0(v) return tonumber(v) or 0 end
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function classOf(path) local ok, c = pcall(StaticFindObject, path); if ok and valid(c) then return c end return nil end
local function isA(o, cls) if not (cls and valid(o)) then return false end local ok, v = pcall(function() return o:IsA(cls) end); return ok and v == true end
-- a text in the player's language (plugins\festivals\lang\<lang>.lua when there is one); English with the {names}
-- filled without the language layer
local function tr(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, NAME); if ok and type(r) == "string" then return r end end
    if type(s) ~= "string" then return s end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end
local function say(text) if API then API.log(text) else Bridge.log(NAME .. ": " .. tostring(text)) end end
local function fail(what, e) S.lastError = tostring(what) .. ": " .. tostring(e); S.lastErrorAt = os.time() end
local function has(service) return API ~= nil and API.has ~= nil and API.has(service) == true end
local function cfg() return (API and API.settings) or {} end
-- the three parts without which no feast is asked for or kept by itself
local function ready() return PROVEN.ask == true and PROVEN.take == true and PROVEN.row == true end
local function size() return clamp(n0(cfg().SIZE == nil and 1 or cfg().SIZE), 0.25, 3) end
local function minFamilies() return math.max(1, math.floor(n0(cfg().MIN_FAMILIES == nil and 5 or cfg().MIN_FAMILIES))) end
local function ahead() return math.floor(clamp(n0(cfg().ASK_AHEAD_DAYS == nil and 66 or cfg().ASK_AHEAD_DAYS), ANSWER_DAYS + 1, 75)) end
local function goodName(id) return GOODS[tonumber(id) or -1] or ("good " .. tostring(id)) end
-- "month.day" of a day of the year, by the ordinary calendar (for the look: to be compared with the game's own date)
local function monthDay(doy)
    local len = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 }
    local d = math.floor(n0(doy))
    for m = 1, 12 do
        if d <= len[m] then return m, d end
        d = d - len[m]
    end
    return 12, 31
end

-- ---------------------------------------------------------------- the words (each a plain text through tr)
-- row, rowPoor: the names in the approval list. They are given to the approval rows in English; that service puts
-- them into the player's language from this plugin's own language files.
local WORDS = {}
function WORDS.candlemas()
    return { name = tr("Candlemas"), dish = tr("bread"), row = "Candlemas", rowPoor = "Candlemas, poorly kept",
        text = tr("Candlemas falls on the second day of February. The candles for the year are blessed, and winter is said to be half spent. The village would keep the day with a table in the hall, if the lord gives leave and the stores give the rest.") }
end
function WORDS.may_day()
    return { name = tr("May Day"), dish = tr("eggs and cheese"), row = "May Day", rowPoor = "May Day, poorly kept",
        text = tr("The first day of May is near. The young folk want leave to bring in the may and dance where the grass is driest. The old folk want the ale that goes with it.") }
end
function WORDS.lammas()
    return { name = tr("Lammas"), dish = tr("bread"), row = "Lammas", rowPoor = "Lammas, poorly kept",
        text = tr("Lammas, the loaf-mass, falls on the first day of August. The first bread of the new corn is blessed and broken. The reeve asks whether the lord's stores will stand the rest of the table.") }
end
function WORDS.martinmas()
    return { name = tr("Martinmas"), dish = tr("meat"), row = "Martinmas", rowPoor = "Martinmas, poorly kept",
        text = tr("Martinmas falls on the eleventh day of November. It is the killing time, and for once there is more fresh meat than salt to keep it. The village asks whether there will be a feast as well as a killing.") }
end
function WORDS.vigil()
    return { name = tr("A vigil"), dish = tr("bread"), row = "A vigil was kept", rowPoor = "A vigil was kept" }
end

-- ---------------------------------------------------------------- records (api.store: they follow the save)
-- d.levels[<map>] = L = {
--   feasts = { [id] = rec },    rec = one feast of one year:
--       on (the day it falls on, in the game's count of all days), year, asked (day the card was first asked for), shown (day it was seen on the screen), page (2: the second page),
--       card = { key, page, days, state, req } while a card is out, half = { drink, food } and village (what the card said),
--       late (it had no turn in time), note (why nothing was asked for),
--       answer = "keep" | "poor" | "pass", how = "card" | "silence" | "setting", answered (day), unshown, serial,
--       putOff, done, outcome = "full" | "poor" | "none" | "passed" | "lapsed", why, heldOn,
--       villages = { [key] = { name, grade, took = { [good] = n }, row, why } }, scene
--   vigil = { calamity = { day, kind, sev }, per = { [key] = { low, last } } },
--   log = { { day, text } }, testCard, testFeast (what the steps left standing) }
local function levelRec(level, peek)
    local d = API.store.get()
    local levels = type(d.levels) == "table" and d.levels or nil
    local L = levels and levels[level] or nil
    if type(L) ~= "table" then
        L = {}
        if not peek then
            d.levels = levels or {}
            d.levels[level] = L
        end
    end
    if type(L.feasts) ~= "table" then L.feasts = {} end
    if type(L.log) ~= "table" then L.log = {} end
    return L
end
local function save() if API then pcall(API.store.save) end end
local function note(L, day, text)
    L.log[#L.log + 1] = { day = day, text = text }
    while #L.log > LOG_KEEP do table.remove(L.log, 1) end
    say("day " .. tostring(day) .. ": " .. text)
end
local function levelName()
    local level = "Unknown"
    pcall(function() level = Bridge.levelName() or level end)
    return level
end

-- ---------------------------------------------------------------- the world (reads this pack already makes)
-- The player, the calendar and the player's villages, the largest first: { r (the region: for this call only), full,
-- path, key (as the approval rows keep it), name, people, families, approval, attacked }.
local function world()
    if not API then return nil, "the plugin is not running" end
    local cal = API.view.calendar()
    if type(cal) ~= "table" then return nil, "no game is running" end
    local me = Bridge.playerPawn and Bridge.playerPawn(true) or nil
    if not valid(me) then return nil, "no game is running (no player)" end
    local meName = me:GetFullName()
    local REGION = classOf("/Script/ManorLords.Region")
    local list = {}
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        pcall(function()
            if not isA(r, REGION) then return end
            local own = r.ownerPawn
            if not (valid(own) and own:GetFullName() == meName) then return end
            local full = r:GetFullName()
            local v = { r = r, full = full, path = full:match("^%S+%s+(.+)$"), key = full:match("[^.:%s]+$") }
            if not (v.path and v.key) then return end
            v.people = math.floor(n0(r:getNumTotalPopulation()))
            v.families = #r.workerFamilies
            v.attacked = r.isUnderAttack == true
            v.approval = math.floor(n0(r.Approval))
            v.name = v.key
            pcall(function() local s = r.regionName:ToString(); if type(s) == "string" and s ~= "" then v.name = s end end)
            list[#list + 1] = v
        end)
    end
    if #list == 0 then return nil, "you hold no region" end
    table.sort(list, function(a, b) if a.people ~= b.people then return a.people > b.people end return a.key < b.key end)
    while #list > MAX_VILLAGES do table.remove(list) end
    return { meName = meName, villages = list, main = list[1], day = math.floor(n0(cal.daysTotal)), doy = math.floor(n0(cal.day)),
        year = math.floor(n0(cal.year)), month = math.floor(n0(cal.month)), dayOfMonth = math.floor(n0(cal.dayOfMonth)), level = levelName() }
end
-- the villages that keep feasts: those with enough families
local function feasting(w)
    local out, least = {}, minFamilies()
    for _, v in ipairs(w.villages) do if v.families >= least then out[#out + 1] = v end end
    return out
end
local function stockOf(v, id, free)
    local ok, n = pcall(function() return tonumber(v.r:getStockOfGood(id, free == true, false)) end)
    return (ok and n and n > 0) and math.floor(n) or 0
end
-- the finished granary and storehouse of each village: one look at every building, made once for a day's work
local function storesOf(w)
    if w.stores then return w.stores end
    local out, byFull = {}, {}
    for _, v in ipairs(w.villages) do out[v.key] = {}; byFull[v.full] = v.key end
    local BM = classOf("/Script/ManorLords.SMBuildingMaster")
    for _, b in ipairs(BM and FindAllOf("SMBuildingMaster") or {}) do
        pcall(function()
            if not isA(b, BM) then return end
            local bt = math.floor(n0(b.Data.bType))
            local slot = (GRANARIES[bt] and "granary") or (STOREHOUSES[bt] and "storehouse") or nil
            if not slot then return end
            local own = b.ownerPawn
            if not (valid(own) and own:GetFullName() == w.meName) then return end
            if b.Data.constructed ~= true then return end
            local reg = b.Region
            if not valid(reg) then return end
            local key = byFull[reg:GetFullName()]
            if key and not out[key][slot] then out[key][slot] = b end
        end)
    end
    w.stores = out
    return out
end
-- the store a feast's goods are taken at: the granary, and a storehouse where there is none (the provisions' rule)
local function storeOf(w, v)
    local s = storesOf(w)[v.key] or {}
    if s.granary then return s.granary, "granary" end
    if s.storehouse then return s.storehouse, "storehouse" end
    return nil, nil
end
-- a calamity of the weather that rages or gathers now: its kind, or nil (the weather's own record: a Lua table)
local function calamity()
    local G = Bridge.G.weather
    if type(G) ~= "table" then return nil end
    local phase, kind = nil, nil
    pcall(function() local c = G.data.levels[Bridge.levelName()].cal; phase, kind = c.phase, c.kind end)
    if phase == "raging" or phase == "waiting" then return tostring(kind or "a calamity") end
    return nil
end

-- ---------------------------------------------------------------- the rule (plain values in, plain values out)
local F = {}
-- what a feast takes for so many families: { drink, food }; half: the feast kept poorly
function F.need(f, families, scale, half)
    local function amount(per)
        if n0(per) <= 0 then return 0 end
        local n = math.max(1, math.ceil(families * per * scale - 1e-6))
        if half then n = math.ceil(n / 2) end
        return n
    end
    return { drink = amount(f.drink), food = amount(f.food) }
end
-- what the stores hold for a feast, by kind (the free stock): the drinks in their order; the food with the feast's
-- own dish first, then the rest, the most plentiful first
function F.larder(v, f)
    local L = { drink = {}, food = {}, drinkTotal = 0, foodTotal = 0 }
    for _, id in ipairs(DRINK) do
        local n = stockOf(v, id, true)
        if n > 0 then L.drink[#L.drink + 1] = { item = id, n = n }; L.drinkTotal = L.drinkTotal + n end
    end
    local seen, rest = {}, {}
    for _, id in ipairs(f.dish or {}) do
        seen[id] = true
        local n = stockOf(v, id, true)
        if n > 0 then L.food[#L.food + 1] = { item = id, n = n, dish = true }; L.foodTotal = L.foodTotal + n end
    end
    for _, id in ipairs(FOOD) do
        if not seen[id] then
            seen[id] = true
            local n = stockOf(v, id, true)
            if n > 0 then rest[#rest + 1] = { item = id, n = n }; L.foodTotal = L.foodTotal + n end
        end
    end
    table.sort(rest, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.item < b.item end)
    for _, k in ipairs(rest) do L.food[#L.food + 1] = k end
    return L
end
-- the lots that make up an amount from kinds in their order: { { item, n } }, or nil when they do not hold it
function F.lots(kinds, need)
    local left, lots = need, {}
    for _, k in ipairs(kinds) do
        if left <= 0 then break end
        local n = math.min(left, k.n)
        if n > 0 then lots[#lots + 1] = { item = k.item, n = n }; left = left - n end
    end
    if left > 0 then return nil end
    return lots
end
-- What a village could lay now. most: "full" (a poor feast where the stores hold only that) or "poor"; a feast with
-- only = "full" has no poor kind. need: fixed amounts in place of the rule (the step feast_once).
-- Returns { level = "full" | "poor" | "none", need, drink = lots, food = lots, larder }.
function F.plan(v, f, scale, most, need)
    local L = F.larder(v, f)
    local levels = (need and { "full" }) or (most == "poor" and { "poor" }) or (f.only == "full" and { "full" }) or { "full", "poor" }
    for _, level in ipairs(levels) do
        local n = need or F.need(f, v.families, scale, level == "poor")
        local d, e = {}, {}
        if n.drink > 0 then d = F.lots(L.drink, n.drink) end          -- (nil: the stores do not hold it)
        if n.food > 0 then e = F.lots(L.food, n.food) end
        if d and e then return { level = level, need = n, drink = d, food = e, larder = L } end
    end
    return { level = "none", need = need or F.need(f, v.families, scale, most == "poor"), larder = L }
end
if Bridge.TESTKIT then S.kit = { PROVEN = PROVEN, F = F, FEASTS = FEASTS, VIGIL = VIGIL, WORDS = WORDS, monthDay = monthDay } end   -- (the desk tests; never in the game)

-- ---------------------------------------------------------------- the goods (each write read back)
local M = {}
M.MISS_LINES = 20
function M.missed(text)
    S.misses = (S.misses or 0) + 1
    S.lastMiss = text
    if S.misses <= M.MISS_LINES then Bridge.log(NAME .. ": a write did not take: " .. tostring(text) .. (S.misses == M.MISS_LINES and " (no more such lines in this game run)" or "")) end
end
-- Goods out of the stores: region:consumeGood(good, n, store, false, true, false), the traders' proven shape (the
-- store first, then the region's other buildings; reserved goods are left). The stock is read before and after: what
-- is returned is what really left, never more than asked.
function M.take(v, item, n, store, what)
    n = math.floor(n0(n))
    if n < 1 then return 0 end
    local before = stockOf(v, item, false)
    Bridge.log(NAME .. ": region:consumeGood(" .. item .. ", " .. n .. ") in " .. tostring(v.name) .. " for " .. tostring(what) .. " (in store " .. before .. ")")
    local okc, e = pcall(function() v.r:consumeGood(item, n, store, false, true, false) end)
    local after = stockOf(v, item, false)
    local taken = math.floor(clamp(before - after, 0, n))
    if taken < n then M.missed("consumeGood(" .. item .. ", " .. n .. "): the stock went from " .. before .. " to " .. after .. (okc and "" or (" (" .. tostring(e) .. ")"))) end
    S.takes = (S.takes or 0) + 1
    return taken, before, after
end
-- the lots of a plan taken, the drink first. Returns { took = { ["good"] = n }, drink, food, whole, store, lots }, or
-- nil and why when the village has no store to take them at.
function M.lay(w, v, plan, what)
    local store, kind = storeOf(w, v)
    if not store then return nil, "no finished granary or storehouse" end
    local got = { took = {}, drink = 0, food = 0, whole = true, store = kind, lots = {} }
    for _, part in ipairs({ "drink", "food" }) do
        for _, lot in ipairs(plan[part] or {}) do
            local taken, before, after = M.take(v, lot.item, lot.n, store, what)
            if taken > 0 then
                local k = tostring(lot.item)
                got.took[k] = (got.took[k] or 0) + taken
                got[part] = got[part] + taken
            end
            if taken < lot.n then got.whole = false end
            got.lots[#got.lots + 1] = { good = lot.item, name = goodName(lot.item), asked = lot.n, taken = taken, inStoreBefore = before, inStoreAfter = after }
        end
    end
    return got
end
-- Goods put back: the lever store.give (the framework's proven write, addToInventory on a finished store of that
-- region and nowhere else), 500 at a time, the stock read before and after. village = { path, name, r } (r may be
-- missing: then nothing is read back). Returns what went back { ["good"] = n } and what did not.
function M.giveBack(village, took, kind, what)
    local back, lost = {}, {}
    for id, amount in pairs(took or {}) do
        local item, left, went = tonumber(id), math.floor(n0(amount)), 0
        local before = village.r and stockOf(village, item, false) or nil
        while left > 0 do
            local n = math.min(left, 500)
            Bridge.log(NAME .. ": the lever store.give: " .. n .. " of good " .. tostring(item) .. " back to the " .. tostring(kind or "granary") .. " of " .. tostring(village.name) .. " (" .. tostring(what) .. ")")
            local okp, ok, why = pcall(API.pull, "store.give", { item = item, amount = n, region = village.path, store = kind or "granary" })
            if not (okp and ok == true) then
                M.missed("store.give " .. n .. " of good " .. tostring(item) .. ": " .. tostring((okp and why) or ok))
                break
            end
            went, left = went + n, left - n
        end
        if before then
            local after = stockOf(village, item, false)
            if went > 0 and after - before ~= went then M.missed("store.give " .. went .. " of good " .. tostring(item) .. ": the stock went from " .. before .. " to " .. after) end
        end
        if went > 0 then back[tostring(id)] = went end
        if left > 0 then lost[tostring(id)] = left end
    end
    return back, lost
end
function M.words(took)
    local bits = {}
    for id, n in pairs(took or {}) do bits[#bits + 1] = n .. " " .. goodName(id) end
    table.sort(bits)
    return #bits > 0 and table.concat(bits, ", ") or "nothing"
end

-- ---------------------------------------------------------------- the mood and the scene (other plugins' services)
local R = {}
-- may the mood be given now: true, or false and why
function R.ready()
    if not has("approval_rows.add") then return false, "the approval rows are not running" end
    local ok, yes = pcall(API.ask, "approval_rows.ready")
    if ok and yes == true then return true end
    return false, "the approval rows are not proven in play yet, or are switched off"
end
-- row = { name, amount, days }. Returns true and the service's answer, or false and why.
function R.add(key, row)
    local ok, yes, info = pcall(API.ask, "approval_rows.add", { owner = NAME, region = key, amount = row.amount, name = row.name, days = row.days })
    if not ok then return false, tostring(yes) end
    if yes ~= true then return false, tostring(info or yes or "no answer") end
    return true, info
end
function R.finish(key, name)
    if not has("approval_rows.end") then return false, "the approval rows are not running" end
    local ok, yes, n = pcall(API.ask, "approval_rows.end", { owner = NAME, region = key, name = name })
    if not ok then return false, tostring(yes) end
    return yes == true, n
end
local SC = {}
function SC.ready(scene)
    if not has("scenes.play") then return false, "the village scenes are not running" end
    local ok, yes, why = pcall(API.ask, "scenes.ready", scene)
    if ok and yes == true then return true end
    return false, tostring((ok and why) or yes or "no answer")
end
-- Returns true and the scene's number, or false and why. Never raises.
function SC.play(path, scene, why)
    local ok, yes, info = pcall(API.ask, "scenes.play", { scene = scene, region = path, by = NAME, why = why })
    if not ok then return false, tostring(yes) end
    if yes ~= true then return false, tostring(info or yes or "no answer") end
    local id = type(info) == "table" and info.id or nil
    S.scene = { id = id, scene = scene, why = why, state = "asked" }
    return true, id
end

-- ---------------------------------------------------------------- a feast day in one village, and in all of them
-- o = { most = "full" | "poor", promised, scale }. Returns the village's outcome as plain values.
function F.holdIn(w, v, f, o)
    local words = WORDS[f.id]()
    local out = { name = v.name, families = v.families, grade = "none" }
    if v.attacked then out.why = "the village is under attack"; out.excused = true; return out end
    local plan = F.plan(v, f, o.scale, o.most)
    out.need = plan.need
    local store = nil
    if plan.level == "none" then
        out.why = "the stores do not hold it"
    else
        local got, why = M.lay(w, v, plan, f.id)
        if not got then
            out.why = why
        else
            out.took, store = got.took, got.store
            if got.whole then
                out.grade = plan.level
            else
                -- a take came up short after the count: a poor feast if half is covered, else nothing, and the goods go back
                local half = F.need(f, v.families, o.scale, true)
                out.why = "the stores gave less than was counted"
                if f.only ~= "full" and got.drink >= half.drink and got.food >= half.food then out.grade = "poor" end
            end
        end
    end
    local row = nil
    if out.grade == "full" then row = { name = words.row, amount = f.good, days = f.days }
    elseif out.grade == "poor" then row = { name = words.rowPoor, amount = math.ceil(f.good / 2), days = f.days }
    elseif o.promised then row = { name = ROW_BROKEN, amount = -BROKEN, days = BROKEN_DAYS } end
    if row then
        local ok, info = R.add(v.key, row)
        if ok then
            out.row = (row.amount > 0 and "+" or "") .. row.amount .. " " .. row.name .. " for " .. row.days .. " days"
        else
            out.rowRefused = tostring(info)
            if out.grade ~= "none" then
                -- goods must not be paid for nothing: the feast is off, and what was taken goes back
                out.grade, out.excused = "none", true
                out.why = "the mood could not be given (" .. tostring(info) .. ")"
            end
        end
    end
    if out.grade == "none" and out.took and next(out.took) ~= nil then
        local back, lost = M.giveBack(v, out.took, store, f.id .. ": no feast after all")
        out.putBack = back
        if next(lost) ~= nil then out.lost = lost end
        out.took = nil
    end
    return out
end
-- the day's line for the log
function F.line(f, out)
    local s = tostring(out.name) .. ": "
    if out.grade == "full" then s = s .. "kept"
    elseif out.grade == "poor" then s = s .. "kept poorly"
    else s = s .. "not kept" end
    if out.took then s = s .. " (" .. M.words(out.took) .. " taken)" end
    if out.why then s = s .. " (" .. out.why .. ")" end
    if out.putBack then s = s .. "; put back: " .. M.words(out.putBack) end
    if out.lost then s = s .. "; NOT put back: " .. M.words(out.lost) end
    if out.row then s = s .. "; " .. out.row end
    if out.rowRefused then s = s .. "; the mood was refused: " .. out.rowRefused end
    return s
end
-- Every village keeps the day from its own stores; a scene is asked for in the largest village that kept it.
-- rec: the record written to (a feast's, or a vigil's). villages: those that keep it. Returns the best grade.
function F.hold(w, L, f, rec, o, villages)
    local rank = { none = 0, poor = 1, full = 2 }
    local best, where = "none", nil
    rec.villages = {}
    for _, v in ipairs(villages) do
        local ok, out = pcall(F.holdIn, w, v, f, o)
        if not ok then
            fail("the feast in " .. tostring(v.name), out)
            out = { name = v.name, families = v.families, grade = "none", why = "it failed: " .. tostring(out) }
        end
        rec.villages[v.key] = out
        if rank[out.grade] > rank[best] then best = out.grade end
        if out.grade ~= "none" and not where then where = v end
        note(L, w.day, tostring(f.id) .. ": " .. F.line(f, out))
    end
    if where and PROVEN.scene == true and cfg().SCENES ~= false then
        local okR, whyR = SC.ready(f.scene)
        if okR then
            local ok, info = SC.play(where.path, f.scene, f.id)
            rec.scene = ok and ("asked for in " .. tostring(where.name)) or ("refused: " .. tostring(info))
        else
            rec.scene = "none: " .. tostring(whyR)
        end
    end
    rec.done, rec.outcome, rec.heldOn = true, best, w.day
    if API.emit then pcall(API.emit, "festivals.kept", { feast = f.id, outcome = best, day = w.day, promised = o.promised == true }) end
    return best
end
function F.close(w, L, f, rec, outcome, why)
    rec.done, rec.outcome, rec.why, rec.heldOn = true, outcome, why, w.day
    note(L, w.day, tostring(f.id) .. ": " .. outcome .. " (" .. tostring(why) .. ")")
end

-- ---------------------------------------------------------------- the choice (the village events' own card)
-- THE CONTRACT with the events plugin (PLUGINS.md, section 6; the Tales are the other user):
--   ok, state = ask("events.choice", { id, key, title, text, a, b, days, follows })   true, "queued" | "shown"; false, why
--   { id, key, cancel = true } takes it back. The answer comes on the bus, from the events' own tick:
--   "events.answered" { id, key, choice = "a" | "b" | "silent" | "unshown", day }
local C = {}
function C.cancel(key)
    if key and has("events.choice") then pcall(API.ask, "events.choice", { id = NAME, key = key, cancel = true }) end
end
function C.takeBack(rec)
    if rec.card then C.cancel(rec.card.key); rec.card = nil; S.dirty = true end
end
-- the village the card speaks of: the largest that keeps feasts and could lay at least a poor one today
function C.village(w, f)
    for _, v in ipairs(feasting(w)) do
        local plan = F.plan(v, f, size(), "full")
        if plan.level ~= "none" then return v, plan end
    end
    return nil
end
-- may the card be asked for: true and the village, or false and why
function C.may(w, f, rec)
    if not has("events.choice") then return false, "the village events do not answer (events.choice)" end
    local okR, whyR = R.ready()
    if not okR then return false, "the mood could not be given: " .. tostring(whyR) end
    if n0(rec.unshown) >= UNSHOWN_MAX then return false, "the game would not show the card " .. UNSHOWN_MAX .. " times" end
    local v, plan = C.village(w, f)
    if not v then return false, "no village of yours could lay even a poor feast today" end
    return true, v, plan
end
function C.key(f, rec, page)
    rec.serial = math.floor(n0(rec.serial)) + 1
    return table.concat({ f.id, rec.on or 0, page, rec.serial }, "|")
end
-- the first page: keep it, or turn to the second
function C.page1(w, f, v, plan, key, days, follows)
    local words = WORDS[f.id]()
    local full, half = F.need(f, v.families, size(), false), F.need(f, v.families, size(), true)
    local parts = { words.text }
    parts[#parts + 1] = tr("A feast takes {drink} ale and {food} food from the stores of {village} on the day, {dish} first. The village is the gladder for it for {days} days. Kept poorly, it takes half and does half the good.",
        { drink = full.drink, food = full.food, village = v.name, dish = words.dish, days = f.days })
    parts[#parts + 1] = plan.level == "full" and tr("Today the stores would stand a full feast.") or tr("Today the stores would stand only a poor feast.")
    if #feasting(w) > 1 then parts[#parts + 1] = tr("Your other villages keep the day too, each from its own stores.") end
    parts[#parts + 1] = tr("A feast promised and not laid is held against the lord. Left unanswered for {n} days: the day passes without a feast, and nobody is the worse.", { n = days })
    return { id = NAME, key = key, title = words.name, text = table.concat(parts, "{br}{br}"), a = tr("Keep the feast"), b = tr("Less, or nothing"),
        days = days, follows = follows == true }, half
end
-- the second page: poorly, or not at all. It follows the player's own click, so it comes without a turn.
function C.page2(f, key, days, half, village)
    local words = WORDS[f.id]()
    local text = tr("A poor feast takes {drink} ale and {food} food from the stores of {village} and does half the good. Or the day may pass like any other: nobody is the worse for that.",
        { drink = half.drink, food = half.food, village = village })
    return { id = NAME, key = key, title = words.name, text = text, a = tr("Keep it poorly"), b = tr("Let it pass"), days = days, follows = true }
end
function C.ask(req)
    local ok, yes, state = pcall(API.ask, "events.choice", req)
    if not ok then return false, tostring(yes) end
    if yes ~= true then return false, tostring(state or yes or "no answer") end
    return true, tostring(state or "queued")
end
-- Each day before the feast. A card that is out is asked for again with the same key: that changes nothing at the
-- village events and tells how it stands ("queued": it waits for its turn; "shown": it is on the screen), and it puts
-- the card back should their record have lost it. No card yet: it is asked for, once the day is near enough and
-- while there are days enough left to answer it.
function C.keep(w, L, f, rec, left)
    local c = rec.card
    if c then
        local ok, state = C.ask(c.req)
        if not ok then
            rec.card, rec.note, S.dirty = nil, "the card was not taken: " .. tostring(state), true
            return
        end
        if c.state ~= state then c.state = state; S.dirty = true end
        if state == "shown" then
            if not rec.shown then rec.shown = w.day; S.dirty = true end
        elseif c.page ~= 2 and left <= ANSWER_DAYS then
            -- it has had no turn, and the days are too few now: taken back, and not asked for again this year
            C.cancel(c.key)
            rec.card, rec.late, S.dirty = nil, true, true
            note(L, w.day, tostring(f.id) .. ": the village events had no turn for the reeve's question in time: the feast passes unasked")
        end
        return
    end
    local second = rec.page == 2 and type(rec.half) == "table"
    if rec.late or (not second and left <= ANSWER_DAYS) then return end
    local can, v, plan = C.may(w, f, rec)
    if not can then
        if rec.note ~= tostring(v) then rec.note = tostring(v); S.dirty = true end
        return
    end
    local req, half = nil, nil
    if second then
        req = C.page2(f, C.key(f, rec, 2), clamp(left - 1, 1, ANSWER_DAYS), rec.half, rec.village or v.name)
    else
        req, half = C.page1(w, f, v, plan, C.key(f, rec, 1), ANSWER_DAYS, false)
        rec.half, rec.village, rec.page = half, v.name, nil
    end
    local ok, state = C.ask(req)
    S.dirty = true
    if not ok then rec.note = "the card was not taken: " .. tostring(state); return end
    rec.card = { key = req.key, page = second and 2 or 1, days = req.days, state = state, req = req }
    rec.note = nil
    if not rec.asked then
        rec.asked = w.day
        note(L, w.day, tostring(f.id) .. ": the reeve's question was put to the village events (" .. left .. " days before the day)")
    end
end
-- what became of a feast's card. Told by the village events on the bus.
function C.answered(L, f, rec, e)
    local c = rec.card
    rec.card = nil
    S.dirty = true
    local day = math.floor(n0(e.day))
    local which = tostring(e.choice)
    local function settle(answer, how)
        rec.answer, rec.how, rec.answered, rec.page = answer, how, day, nil
        note(L, day, tostring(f.id) .. ": " .. ((answer == "keep" and "the lord promised the feast") or (answer == "poor" and "the lord promised a poor feast")
            or (how == "silence" and "no answer was given: the day will pass") or "the lord lets the day pass"))
        if API.emit then pcall(API.emit, "festivals.answered", { feast = f.id, answer = answer, how = how, day = day }) end
    end
    if which == "a" then
        settle(c.page == 2 and "poor" or "keep", "card")
    elseif which == "b" then
        if c.page == 2 then
            settle("pass", "card")
        else
            -- the second page, at once: it follows the player's own click
            rec.page = 2
            local cal = API.view.calendar()
            local left = type(cal) == "table" and ((f.day - math.floor(n0(cal.day))) % YEAR) or 2
            local req = C.page2(f, C.key(f, rec, 2), clamp(left - 1, 1, ANSWER_DAYS), type(rec.half) == "table" and rec.half or { drink = 0, food = 0 }, rec.village or "")
            local ok, state = C.ask(req)
            if ok then rec.card = { key = req.key, page = 2, days = req.days, state = state, req = req }
            else rec.note = "the second page was not taken: " .. tostring(state) end      -- (asked again by the next day's work)
        end
    elseif which == "silent" then
        settle("pass", "silence")
    else
        rec.unshown = math.floor(n0(rec.unshown)) + 1                     -- the game would not show it: asked again by the next day's work
        note(L, day, tostring(f.id) .. ": the card could not be shown (" .. rec.unshown .. " of " .. UNSHOWN_MAX .. ")")
    end
end

-- ---------------------------------------------------------------- the year
-- One feast looked at on one day: in the days before it the choice, on its day (and up to GRACE days after) the feast.
function F.turn(w, L, f)
    local past, left = (w.doy - f.day) % YEAR, (f.day - w.doy) % YEAR
    local onDay = past <= GRACE
    if not onDay and left > ahead() then return end
    -- which keeping of the feast this is: told by the day it falls on in the game's count of all days (never by the
    -- number of the year: where the game turns its year is not this file's to know)
    local on = onDay and (w.day - past) or (w.day + left)
    local rec = L.feasts[f.id]
    if type(rec) ~= "table" or math.abs(n0(rec.on) - on) > SAME_FEAST then
        rec = { on = on, year = w.year }
        L.feasts[f.id] = rec
        S.dirty = true
    elseif rec.on ~= on then
        rec.on = on
        S.dirty = true
    end
    if rec.done then return end
    local mode = tostring(cfg().ANSWER or "ask")
    if not onDay then
        -- the days before: an answer once given stands; a fixed answer needs no card
        if rec.answer then return end
        if mode ~= "ask" then C.takeBack(rec); return end
        C.keep(w, L, f, rec, left)
        return
    end
    -- the day has come
    C.takeBack(rec)
    S.dirty = true
    local answer, promised = rec.answer, rec.how == "card" and (rec.answer == "keep" or rec.answer == "poor")
    if not answer then
        if mode == "keep" then
            answer, rec.how = "keep", "setting"
        else
            F.close(w, L, f, rec, "passed", (mode == "never" and "feasts are never kept, by the setting") or (rec.late and "the village events had no turn for the question")
                or (rec.asked and "no answer was given") or ("it was not asked for" .. (rec.note and (": " .. rec.note) or "")))
            return
        end
    end
    if answer == "pass" then
        F.close(w, L, f, rec, "passed", rec.how == "silence" and "no answer was given" or "the lord let it pass")
        return
    end
    local storm = calamity()
    if storm then
        if past < GRACE then rec.putOff = math.floor(n0(rec.putOff)) + 1; rec.note = "put off: the weather (" .. storm .. ")"; return end
        F.close(w, L, f, rec, "lapsed", "the weather kept the village indoors (" .. storm .. "): nothing was taken")
        return
    end
    local okR, whyR = R.ready()
    if not okR then
        if past < GRACE then rec.note = "waits: " .. tostring(whyR); return end
        F.close(w, L, f, rec, "lapsed", "the mood could not be given (" .. tostring(whyR) .. "): nothing was taken")
        return
    end
    local villages = feasting(w)
    if #villages == 0 then F.close(w, L, f, rec, "lapsed", "no village of yours has " .. minFamilies() .. " families"); return end
    rec.note = nil
    F.hold(w, L, f, rec, { most = answer == "poor" and "poor" or "full", promised = promised, scale = size() }, villages)
end

-- ---------------------------------------------------------------- the vigil in hard times
local V = {}
function V.on() return ready() and PROVEN.vigil == true and cfg().VIGILS ~= false end
-- a feast day is near: no vigil then
function V.nearFeast(w)
    for _, f in ipairs(FEASTS) do
        local past, left = (w.doy - f.day) % YEAR, (f.day - w.doy) % YEAR
        if left <= VIGIL.CLEAR or past <= GRACE then return true end
    end
    return false
end
function V.turn(w, L)
    L.vigil = type(L.vigil) == "table" and L.vigil or {}
    local rec = L.vigil
    rec.per = type(rec.per) == "table" and rec.per or {}
    local cal = type(rec.calamity) == "table" and rec.calamity or nil
    if cal and (w.day < n0(cal.day) or w.day - n0(cal.day) > VIGIL.AFTER) then rec.calamity, cal = nil, nil; S.dirty = true end
    local hard = {}
    for _, v in ipairs(feasting(w)) do
        local p = rec.per[v.key]
        if type(p) ~= "table" then p = {}; rec.per[v.key] = p end
        local low = v.approval <= VIGIL.LOW and (math.floor(n0(p.low)) + 1) or 0
        if low ~= n0(p.low) then p.low = low; S.dirty = true end
        local rested = not p.last or w.day < n0(p.last) or w.day - n0(p.last) >= VIGIL.EVERY
        if rested and not v.attacked and (cal or low >= VIGIL.LOW_DAYS) then hard[#hard + 1] = v end
    end
    if #hard == 0 or V.nearFeast(w) or calamity() or not R.ready() then return end
    -- only where the alms are in the stores: no vigil is kept empty-handed, and none is half kept
    local keep = {}
    for _, v in ipairs(hard) do
        if F.plan(v, VIGIL, size(), "full").level == "full" then keep[#keep + 1] = v end
    end
    if #keep == 0 then return end
    local held = { year = w.year, why = cal and ("after " .. tostring(cal.kind)) or "approval is very low" }
    F.hold(w, L, VIGIL, held, { most = "full", promised = false, scale = size() }, keep)
    for _, v in ipairs(keep) do
        local out = held.villages[v.key]
        if out and out.grade ~= "none" then rec.per[v.key].last = w.day end
    end
    rec.last = held
    S.dirty = true
end

-- ---------------------------------------------------------------- the day's work
-- is anything due today, by the calendar alone (no game object is touched on a day when nothing is)
local function due(cal)
    if V.on() then return true end
    local doy = math.floor(n0(cal.day))
    for _, f in ipairs(FEASTS) do
        if (doy - f.day) % YEAR <= GRACE or (f.day - doy) % YEAR <= ahead() then return true end
    end
    return false
end
-- switched off: a card that is out is taken back (once); what was promised lapses without harm
local function standDown()
    local d = API.store.get()
    if type(d.levels) ~= "table" then return end
    local L = d.levels[levelName()]
    if type(L) ~= "table" or type(L.feasts) ~= "table" then return end
    local any = false
    for _, rec in pairs(L.feasts) do
        if type(rec) == "table" and rec.card then C.cancel(rec.card.key); rec.card = nil; any = true end
    end
    if any then save() end
end
local function daily(cal)
    if not ready() then return end                                 -- nothing runs by itself until it was watched in play
    if cfg().ENABLED == false then standDown(); return end
    if type(cal) ~= "table" or not due(cal) then return end
    local w, why = world()
    if not w then S.note = why; return end
    local L = levelRec(w.level)
    S.dirty = false
    for _, f in ipairs(FEASTS) do
        local ok, e = pcall(F.turn, w, L, f)
        if not ok then fail("the day's work for " .. f.id, e); S.dirty = true end
    end
    if V.on() then
        local ok, e = pcall(V.turn, w, L)
        if not ok then fail("the vigil", e); S.dirty = true end
    end
    if S.dirty then save() end
    S.dirty = false
end
-- One piece of work at a time: an answer that arrives while a day's work or a command is under way waits its turn.
local function handleAnswer(e)
    local d = API.store.get()
    local L = type(d.levels) == "table" and d.levels[levelName()] or nil
    if type(L) ~= "table" then return end
    local t = L.testCard
    if type(t) == "table" and t.key == e.key then
        -- the card of the step ask_once: its answer is only written down. "Less, or nothing" turns its page too.
        t.answers = type(t.answers) == "table" and t.answers or {}
        t.answers[#t.answers + 1] = "page " .. tostring(t.page) .. ": " .. tostring(e.choice)
        t.state = "answered"
        if e.choice == "b" and t.page == 1 and type(t.half) == "table" then
            local f = nil
            for _, x in ipairs(FEASTS) do if x.id == t.feast then f = x end end
            if f then
                t.serial = math.floor(n0(t.serial)) + 1
                local req = C.page2(f, "test|" .. f.id .. "|2|" .. t.serial, TEST_DAYS, t.half, t.village or "")
                local ok, state = C.ask(req)
                if ok then t.key, t.page, t.state = req.key, 2, state end
            end
        end
        save()
        return
    end
    if not ready() or cfg().ENABLED == false then return end
    for _, f in ipairs(FEASTS) do
        local rec = type(L.feasts) == "table" and L.feasts[f.id] or nil
        if type(rec) == "table" and rec.card and rec.card.key == e.key and not rec.done then
            if type(L.log) ~= "table" then L.log = {} end
            S.dirty = false
            C.answered(L, f, rec, e)
            save()
        end
    end
end
local function work(fn, ...)
    S.busy = true
    local r = table.pack(pcall(fn, ...))
    S.busy = false
    local n = 0
    while S.inbox and #S.inbox > 0 and n < 4 do
        n = n + 1
        local e = table.remove(S.inbox, 1)
        S.busy = true
        local ok, err = pcall(handleAnswer, e)
        S.busy = false
        if not ok then fail("an answer", err) end
    end
    if not r[1] then error(r[2], 0) end
    return table.unpack(r, 2, r.n)
end
local function onAnswered(e)
    if type(e) ~= "table" or e.id ~= NAME then return end
    if S.busy then S.inbox = S.inbox or {}; S.inbox[#S.inbox + 1] = e; return end
    work(handleAnswer, e)
end
-- a calamity of the weather is over: remembered when it cost something, for the vigil (records only)
local function onWeatherOver(e)
    if not V.on() or cfg().ENABLED == false or type(e) ~= "table" then return end
    if not (n0(e.dead) > 0 or n0(e.lost) > 0 or n0(e.sev) >= 2) then return end
    local L = levelRec(levelName())
    L.vigil = type(L.vigil) == "table" and L.vigil or {}
    L.vigil.calamity = { day = math.floor(n0(e.day)), kind = tostring(e.kind or "a calamity"), sev = math.floor(n0(e.sev)) }
    save()
end
-- how a scene of ours went (the village scenes tell it on the bus): for the status only
local function onScene(e, event)
    if type(e) ~= "table" or e.by ~= NAME or type(S.scene) ~= "table" then return end
    if S.scene.id ~= nil and e.id ~= S.scene.id then return end
    if event == "scenes.begun" then S.scene.state, S.scene.people = "begun", e.people
    else S.scene.state, S.scene.ended, S.scene.came = "ended", tostring(e.why), e.came end
end

-- ---------------------------------------------------------------- the steps for the watched tests
-- One new kind of thing a step. Without go = true a writing step touches nothing and says what it would do; it puts
-- one line in the log before its call and gives back plain numbers and texts of what it did and saw. Nothing is armed.
local STEPS = {
    { "look", "READS ONLY. The calendar as the game tells it; every feast with its day, the days until it and what the records hold; the next feast; and for each village of yours: families, the store the goods would leave, what the stores hold of ale and food (the free stock), what the next feast would take whole and poorly, and what could be laid today. Also whether the village events, the approval rows and the village scenes answer. { feast = \"lammas\" } looks at that feast instead of the next." },
    { "ask_once", "A MESSAGE SCROLL ON THE PLAYER'S SCREEN. Asks the village events for ONE feast's card ({ feast = \"may_day\" }, or the next feast): { go = true }. As a test it does not wait for the village events' turn (follows = true), so it is one scroll MORE than play would show; in play a feast's card takes a turn. The answer is only written down (festivals_status: testCard); \"Less, or nothing\" brings the second page. Nothing is promised and nothing is taken. Proves: ask." },
    { "ask_undo", "Takes the test card back through the village events' own cancel and forgets it: { go = true }." },
    { "feast_once", "WRITES. ONE feast day now in your largest village with a tiny amount (1 ale, 2 food; the vigil: 2 food): { feast = \"lammas\", go = true }. Three parts, each reported by itself with what was answered: take (region:consumeGood for each lot, read back), scene (scenes.play), row (approval_rows.add: +1 named \"A feast day (test)\" for 2 days). { only = \"take\" } (or \"scene\", \"row\") runs one part alone. What was taken is listed, so that it can be given back. Proves: take, row, scene." },
    { "feast_undo", "Puts back what feast_once took (the lever store.give, read back), ends the test row and stops the test's scene if it still plays: { go = true }." },
}
local ST = {}
function ST.feastOf(w, args)
    local id = args.feast
    if id == "vigil" then return VIGIL end
    if id ~= nil then
        for _, f in ipairs(FEASTS) do if f.id == id then return f end end
        return nil, "no feast named " .. tostring(id) .. " (candlemas, may_day, lammas, martinmas, vigil)"
    end
    local best, least = nil, nil
    for _, f in ipairs(FEASTS) do
        local left = (f.day - w.doy) % YEAR
        if not least or left < least then best, least = f, left end
    end
    return best
end
function ST.kinds(list)
    local out = {}
    for _, k in ipairs(list) do out[#out + 1] = k.n .. " " .. goodName(k.item) .. " (" .. k.item .. ")" end
    return out
end
function ST.lotsWords(plan)
    local bits = {}
    for _, part in ipairs({ "drink", "food" }) do
        for _, lot in ipairs(plan[part] or {}) do bits[#bits + 1] = lot.n .. " " .. goodName(lot.item) .. " (" .. lot.item .. ")" end
    end
    return #bits > 0 and table.concat(bits, ", ") or "nothing"
end
function ST.recWords(rec)
    if type(rec) ~= "table" then return "nothing yet" end
    local bits = { rec.on and ("falls on day " .. tostring(rec.on)) or ("year " .. tostring(rec.year)) }
    if rec.asked then bits[#bits + 1] = "asked on day " .. rec.asked end
    if rec.card then bits[#bits + 1] = "the card (page " .. tostring(rec.card.page) .. ") is " .. tostring(rec.card.state) .. ", " .. tostring(rec.card.days) .. " days to answer" end
    if rec.shown then bits[#bits + 1] = "on the screen since day " .. rec.shown end
    if rec.answer then bits[#bits + 1] = "answer: " .. rec.answer .. " (" .. tostring(rec.how) .. (rec.answered and (", day " .. rec.answered) or "") .. ")" end
    if rec.putOff then bits[#bits + 1] = "put off " .. rec.putOff .. " time(s)" end
    if rec.done then bits[#bits + 1] = "on day " .. tostring(rec.heldOn) .. ": " .. tostring(rec.outcome) .. (rec.why and (" (" .. rec.why .. ")") or "") end
    if rec.scene then bits[#bits + 1] = "scene: " .. rec.scene end
    if rec.note then bits[#bits + 1] = rec.note end
    return table.concat(bits, "; ")
end
function ST.calendar(w)
    local out = { daysTotal = w.day, dayOfYear = w.doy, month = w.month, dayOfMonth = w.dayOfMonth, year = w.year }
    local m, d = monthDay(w.doy)
    out.byTheOrdinaryCalendar = "month " .. m .. ", day " .. d
    out.agrees = (m == w.month and d == w.dayOfMonth)
    return out
end
function ST.services(scene)
    local okR, whyR = R.ready()
    local okS, whyS = SC.ready(scene)
    return { villageEvents = has("events.choice") and "events.choice answers" or "events.choice does not answer: no card can be asked for",
        approvalRows = okR and "ready" or tostring(whyR), villageScenes = okS and ("ready for " .. tostring(scene)) or tostring(whyS) }
end
function ST.look(w, args)
    local f, why = ST.feastOf(w, args)
    if not f then return { ok = false, error = why } end
    local L = levelRec(w.level, true)
    local feasts = {}
    for _, x in ipairs(FEASTS) do
        local m, d = monthDay(x.day)
        feasts[#feasts + 1] = { feast = x.id, dayOfYear = x.day, month = m, dayOfMonth = d, inDays = (x.day - w.doy) % YEAR, scene = x.scene,
            takesForEveryFamily = x.drink .. " ale, " .. x.food .. " food", gives = "+" .. x.good .. " for " .. x.days .. " days", record = ST.recWords(L.feasts[x.id]) }
    end
    local villages = {}
    for _, v in ipairs(w.villages) do
        local _, kind = storeOf(w, v)
        local plan = F.plan(v, f, size(), "full")
        local full, half = F.need(f, v.families, size(), false), F.need(f, v.families, size(), true)
        villages[#villages + 1] = { village = v.name, key = v.key, families = v.families, people = v.people, approval = v.approval, underAttack = v.attacked,
            keepsFeasts = v.families >= minFamilies(), store = kind or "none: nothing could be taken",
            ale = ST.kinds(plan.larder.drink), food = ST.kinds(plan.larder.food), aleInAll = plan.larder.drinkTotal, foodInAll = plan.larder.foodTotal,
            wouldTake = full.drink .. " ale, " .. full.food .. " food", poorly = half.drink .. " ale, " .. half.food .. " food",
            couldLayToday = plan.level, lots = plan.level ~= "none" and ST.lotsWords(plan) or nil }
    end
    return { ok = true, step = "look", calendar = ST.calendar(w), lookedAt = f.id, feasts = feasts, villages = villages, services = ST.services(f.scene),
        calamityNow = calamity() or "none", answerSetting = tostring(cfg().ANSWER), sizeSetting = size(),
        note = "reads only: nothing was written, not even a record. calendar.agrees = false would mean the game's months are not the ordinary ones: tell the desk" }
end
function ST.ask_once(w, args)
    local f, why = ST.feastOf(w, args)
    if not f then return { ok = false, error = why } end
    if f == VIGIL then return { ok = false, error = "the vigil is never asked for: it has no card" } end
    if not has("events.choice") then return { ok = false, error = "the village events do not answer (events.choice): no card can be asked for" } end
    local L = levelRec(w.level, true)
    if type(L.testCard) == "table" then return { ok = false, error = "a test card is still out (" .. tostring(L.testCard.key) .. "): ask_undo first" } end
    for _, rec in pairs(L.feasts) do
        if type(rec) == "table" and rec.card then return { ok = false, error = "a feast's own card is out already: the village events take one card of ours at a time" } end
    end
    local v = w.main
    local plan = F.plan(v, f, size(), "full")
    S.testSerial = (S.testSerial or 0) + 1
    local req, half = C.page1(w, f, v, plan, "test|" .. f.id .. "|1|" .. os.time() .. "|" .. S.testSerial, TEST_DAYS, true)
    if args.go ~= true then
        return { ok = true, would = "ask the village events for ONE card. THIS IS A MESSAGE SCROLL on the player's screen, and as a test it does not wait for a turn of the village events. Its answer is only written down",
            title = req.title, text = req.text, first = req.a, second = req.b, note = "add go = true to do it" }
    end
    Bridge.log(NAME .. " step ask_once: asking events.choice for the card of " .. f.id .. " (a message scroll; follows = true)")
    local ok, state = C.ask(req)
    if ok then
        L = levelRec(w.level)
        L.testCard = { key = req.key, feast = f.id, page = 1, state = state, asked = w.day, half = half, village = v.name }
        save()
    end
    return { ok = ok, step = "ask_once", answer = state, key = req.key, title = req.title, text = req.text, first = req.a, second = req.b,
        note = ok and "A MESSAGE SCROLL comes within a few seconds, once no other message of the village events waits. Answer it, then read festivals_status (testCard). ask_undo takes it back"
            or "the village events did not take it: nothing was shown" }
end
function ST.ask_undo(w, args)
    local L = levelRec(w.level, true)
    local t = L.testCard
    if type(t) ~= "table" then return { ok = true, note = "no test card is out" } end
    if args.go ~= true then return { ok = true, would = "take the test card back (events.choice with cancel = true) and forget it", card = t.key, note = "add go = true to do it" } end
    Bridge.log(NAME .. " step ask_undo: events.choice cancel for " .. tostring(t.key))
    C.cancel(t.key)
    L.testCard = nil
    save()
    return { ok = true, step = "ask_undo", tookBack = t.key, answers = t.answers }
end
function ST.feast_once(w, args)
    local f, why = ST.feastOf(w, args)
    if not f then return { ok = false, error = why } end
    local only = args.only
    if only ~= nil and only ~= "take" and only ~= "scene" and only ~= "row" then return { ok = false, error = "only: \"take\", \"scene\" or \"row\"" } end
    local L = levelRec(w.level, true)
    if type(L.testFeast) == "table" then return { ok = false, error = "a feast test still stands (taken: " .. M.words(L.testFeast.took) .. "): feast_undo first" } end
    local v = w.main
    local need = { drink = f.drink > 0 and TINY.drink or 0, food = TINY.food }
    local plan = F.plan(v, f, 1, "full", need)
    local _, kind = storeOf(w, v)
    local doTake, doScene, doRow = only == nil or only == "take", only == nil or only == "scene", only == nil or only == "row"
    if args.go ~= true then
        local bits = {}
        if doTake then bits[#bits + 1] = (plan.level == "none" or not kind) and ("take: NOTHING, " .. (kind and "the stores do not hold 1 ale and 2 food" or "no finished granary or storehouse"))
            or ("take: region:consumeGood for " .. ST.lotsWords(plan) .. " at the " .. kind .. " of " .. v.name .. ", each read back") end
        if doScene then bits[#bits + 1] = "scene: ask scenes.play for \"" .. f.scene .. "\" in " .. v.name end
        if doRow then bits[#bits + 1] = "row: ask approval_rows.add for +1 named \"" .. ROW_TEST .. "\" for 2 days on " .. v.name end
        return { ok = true, would = table.concat(bits, "; "), services = ST.services(f.scene), note = "add go = true to do it; feast_undo puts everything back" }
    end
    local out = { ok = true, step = "feast_once", feast = f.id, village = v.name }
    local kept = { village = v.name, path = v.path, key = v.key, took = {}, day = w.day }
    if doTake then
        if plan.level == "none" then
            out.take = { done = false, why = "the stores do not hold " .. need.drink .. " ale and " .. need.food .. " food (free stock: " .. plan.larder.drinkTotal .. " ale, " .. plan.larder.foodTotal .. " food)" }
        else
            Bridge.log(NAME .. " step feast_once: taking " .. ST.lotsWords(plan) .. " in " .. tostring(v.name))
            local got, whyNot = M.lay(w, v, plan, "the step feast_once")
            if not got then
                out.take = { done = false, why = whyNot }
            else
                kept.took, kept.store = got.took, got.store
                out.take = { done = true, asExpected = got.whole, from = got.store, lots = got.lots, taken = M.words(got.took) }
            end
        end
    end
    if doScene then
        local okR, whyR = SC.ready(f.scene)
        Bridge.log(NAME .. " step feast_once: asking scenes.play for " .. f.scene .. " in " .. tostring(v.name))
        local ok, info = SC.play(v.path, f.scene, f.id .. " (test)")
        if ok then kept.scene = info or true end
        out.scene = { asked = f.scene, serviceSaidReady = okR, readyAnswer = okR and "ready" or tostring(whyR), played = ok, answer = ok and ("begun, scene " .. tostring(info)) or tostring(info) }
    end
    if doRow then
        local okR, whyR = R.ready()
        Bridge.log(NAME .. " step feast_once: asking approval_rows.add for +1 \"" .. ROW_TEST .. "\" for 2 days on " .. tostring(v.key))
        local ok, info = R.add(v.key, { name = ROW_TEST, amount = 1, days = 2 })
        if ok then kept.row = ROW_TEST end
        out.row = { asked = "+1 \"" .. ROW_TEST .. "\" for 2 days", serviceSaidReady = okR, readyAnswer = okR and "ready" or tostring(whyR), added = ok,
            answer = ok and (type(info) == "table" and ("taken: " .. tostring(info.amount) .. " until day " .. tostring(info.to) .. ", the number moved by " .. tostring(info.applied)) or "taken") or tostring(info) }
    end
    if next(kept.took) ~= nil or kept.row or kept.scene then
        L = levelRec(w.level)
        L.testFeast = kept
        save()
    end
    local back = {}
    for id, n in pairs(kept.took) do back[#back + 1] = n .. " " .. goodName(id) .. " (good " .. id .. ")" end
    table.sort(back)
    out.giveBack = #back > 0 and (table.concat(back, ", ") .. " left the " .. tostring(kept.store) .. " of " .. v.name .. ". feast_undo puts it back; by hand: the lever store.give with item, amount, region and store")
        or "nothing was taken"
    return out
end
function ST.feast_undo(w, args)
    local L = levelRec(w.level, true)
    local t = L.testFeast
    if type(t) ~= "table" then return { ok = true, note = "no feast test stands" } end
    local sceneOn = t.scene and type(S.scene) == "table" and S.scene.state ~= "ended"
    if args.go ~= true then
        return { ok = true, would = "put back " .. M.words(t.took) .. " (the lever store.give, read back)" .. (t.row and "; end the row \"" .. t.row .. "\"" or "")
            .. (sceneOn and "; stop the test's scene" or ""), note = "add go = true to do it" }
    end
    local out = { ok = true, step = "feast_undo" }
    local village = { path = t.path, name = t.village }
    for _, v in ipairs(w.villages) do if v.key == t.key then village.r = v.r end end
    if type(t.took) == "table" and next(t.took) ~= nil then
        local back, lost = M.giveBack(village, t.took, t.store, "the step feast_undo")
        out.putBack = M.words(back)
        if next(lost) ~= nil then out.notPutBack = M.words(lost); out.ok = false end
        t.took = lost
    end
    if t.row then
        Bridge.log(NAME .. " step feast_undo: asking approval_rows.end for \"" .. tostring(t.row) .. "\"")
        local ok, n = R.finish(t.key, t.row)
        out.row = ok and (tostring(n) .. " row(s) ended: the number is taken back at once, the entry leaves the list at the next day change") or ("not ended: " .. tostring(n))
        if ok then t.row = nil end
    end
    if sceneOn and has("scenes.stop") then
        Bridge.log(NAME .. " step feast_undo: asking scenes.stop")
        pcall(API.ask, "scenes.stop", "the feast test is undone")
        out.scene = "asked to stop"
    end
    t.scene = nil
    if next(t.took or {}) == nil and not t.row then L.testFeast = nil end
    save()
    return out
end
local function cmdStep(args)
    args = type(args) == "table" and args or {}
    local step = args.step
    if step == nil or step == "list" then
        local list = {}
        for i, s in ipairs(STEPS) do list[#list + 1] = i .. ". " .. s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, order = "look, ask_once, (answer the scroll,) ask_undo, feast_once, feast_undo",
            proven = { ask = PROVEN.ask, take = PROVEN.take, row = PROVEN.row, scene = PROVEN.scene, vigil = PROVEN.vigil },
            note = "festivals_step { step = \"look\" }; one step a request; a writing step wants go = true" }
    end
    local fn = ST[tostring(step)]
    local known = false
    for _, s in ipairs(STEPS) do if s[1] == step then known = true end end
    if not (known and fn) then return { ok = false, error = "no step named " .. tostring(step) } end
    local w, why = world()
    if not w then return { ok = false, error = why } end
    local ok, r = pcall(fn, w, args)
    if ok then return r end
    fail("step " .. tostring(step), r)
    return { ok = false, error = tostring(r) }
end

-- ---------------------------------------------------------------- the status
local function cmdStatus()
    local out = { ok = true, plugin = NAME, ready = ready(),
        proven = { ask = PROVEN.ask, take = PROVEN.take, row = PROVEN.row, scene = PROVEN.scene, vigil = PROVEN.vigil },
        settings = { enabled = cfg().ENABLED ~= false, answer = tostring(cfg().ANSWER), size = size(), scenes = cfg().SCENES ~= false, vigils = cfg().VIGILS ~= false,
            askAheadDays = ahead(), minFamilies = minFamilies() },
        lastError = S.lastError or "none", lastMiss = S.lastMiss, writesThatDidNotTake = S.misses or 0, goodsTakes = S.takes or 0, lastScene = S.scene }
    local notProven = {}
    for _, k in ipairs({ "ask", "take", "row", "scene", "vigil" }) do if PROVEN[k] ~= true then notProven[#notProven + 1] = k end end
    if not ready() then
        out.wouldDo = "nothing by itself: not watched in play yet (" .. table.concat(notProven, ", ") .. "). The steps of festivals_step run by hand"
    elseif cfg().ENABLED == false then
        out.wouldDo = "nothing: switched off"
    else
        local mode = tostring(cfg().ANSWER)
        out.wouldDo = ((mode == "keep" and "keep every feast when the stores allow, with no message") or (mode == "never" and "keep no feast and ask for none")
            or ("ask once before each feast, on the village events' card, from " .. ahead() .. " days ahead")) .. "; on the day take the ale and food, ask for the mood"
            .. (PROVEN.scene == true and cfg().SCENES ~= false and " and for a scene" or "") .. (V.on() and "; a vigil in hard times" or "")
    end
    out.services = ST.services("feast")
    local cal = API.view.calendar()
    if type(cal) ~= "table" then out.game = "no game is running"; return out end
    local doy = math.floor(n0(cal.day))
    out.today = { daysTotal = cal.daysTotal, dayOfYear = doy, year = cal.year }
    local L = levelRec(levelName(), true)
    out.feasts = {}
    local nextOne, least = nil, nil
    for _, f in ipairs(FEASTS) do
        local left = (f.day - doy) % YEAR
        out.feasts[#out.feasts + 1] = { feast = f.id, dayOfYear = f.day, inDays = left, record = ST.recWords(L.feasts[f.id]) }
        if not least or left < least then nextOne, least = f.id, left end
    end
    out.next = nextOne and (nextOne .. " in " .. least .. " days") or nil
    if type(L.vigil) == "table" then
        out.vigil = { calamityRemembered = L.vigil.calamity, last = type(L.vigil.last) == "table" and ST.recWords(L.vigil.last) or nil }
    end
    out.calamityNow = calamity() or "none"
    out.testCard, out.testFeast = L.testCard, L.testFeast
    out.log = {}
    for i = math.max(1, #L.log - 11), #L.log do out.log[#out.log + 1] = "day " .. tostring(L.log[i].day) .. ": " .. tostring(L.log[i].text) end
    return out
end

-- ---------------------------------------------------------------- the plugin
return {
    name = NAME,
    title = "Feast days",
    version = "0.1.0",
    api = "1",
    about = "Not in play yet: four feast days in the year that you may keep or let pass. A feast takes ale and food from the stores and lifts the village's mood for some weeks.",
    author = "Domesday",

    enums = ENUMS,

    -- Every row stays out of the game (hide) until the part it rules is proven in play: a switch that does nothing is
    -- not shown to the player. The editor shows them all.
    settings = {
        ENABLED = { type = "bool", default = true, hide = not ready(), text = "The village keeps its feast days. Off: none is asked for and none is kept." },
        ANSWER = { type = "choice", default = "ask", order = 1, hide = not ready(), label = "Feast days",
            text = "Ask me: the reeve asks once before each feast, on a village event's card. Always keep: every feast is kept when the stores allow, with no message. Never keep: none is kept and none is asked for.",
            choices = { { value = "ask", label = "Ask me" }, { value = "keep", label = "Always keep" }, { value = "never", label = "Never keep" } } },
        SIZE = { type = "number", default = 1, min = 0.5, max = 2, step = 0.25, unit = "x", order = 2, hide = not ready(), label = "How much a feast takes",
            text = "Multiplies the ale and food a feast takes from the stores. The good it does stays the same." },
        SCENES = { type = "bool", default = true, order = 3, hide = not (ready() and PROVEN.scene == true), label = "Villagers gather on a feast day",
            text = "On the day a few villagers come together for a short while. Off: the feast is kept in the stores and in the mood only." },
        VIGILS = { type = "bool", default = true, order = 4, hide = not (ready() and PROVEN.vigil == true), label = "A vigil in hard times",
            text = "After a calamity, or when approval is very low, the village keeps a day of prayer: a little food goes to the poor and the mood lifts a little for some weeks. Once a year at most, with no message." },
        ASK_AHEAD_DAYS = { type = "number", default = 66, min = 11, max = 75, hide = true,
            text = "A feast's card is asked of the village events from this many days before the day (their turns lie 25 to 55 days apart, and the card waits 10 days for an answer)" },
        MIN_FAMILIES = { type = "number", default = 5, min = 1, max = 50, hide = true, text = "A village with fewer families than this keeps no feast" },
    },

    start = function(api)
        API = api
        S.on = true
        S.busy, S.inbox, S.misses, S.lastMiss = false, nil, nil, nil
        api.onDay(function(cal) local ok, e = pcall(work, daily, cal); if not ok then fail("the day", e) end end)
        -- the village events tell what became of a card (their own tick, on the game thread; never from a hook)
        api.on("events.answered", function(e) local ok, err = pcall(onAnswered, e); if not ok then fail("an answer", err) end end)
        api.on("weather.over", function(e) local ok, err = pcall(onWeatherOver, e); if not ok then fail("weather.over", err) end end)
        api.on("scenes.begun", function(e, event) pcall(onScene, e, event or "scenes.begun") end)
        api.on("scenes.ended", function(e, event) pcall(onScene, e, event or "scenes.ended") end)
        -- for the village events, should they want to leave their own cards about these days out: the days kept here,
        -- and the names of those cards in their deck (read in their file on 2026-12-13; reads only, nothing is asked)
        api.provide("festivals.calendar", function()
            local out = { running = ready() and api.settings.ENABLED ~= false and api.settings.ANSWER ~= "never", feasts = {},
                eventsCards = { "candlemas", "may_feast", "first_loaf", "martinmas" } }
            for _, f in ipairs(FEASTS) do
                local m, d = monthDay(f.day)
                out.feasts[#out.feasts + 1] = { id = f.id, dayOfYear = f.day, month = m, dayOfMonth = d }
            end
            return out
        end)
        api.command("status", cmdStatus)
        api.command("step", function(args) return work(cmdStep, args) end)
        if ready() and api.settings.ENABLED == false then pcall(standDown) end
    end,

    -- a save was loaded and api.store holds its data now: a promise made in that save stands, a card asked for there is
    -- asked for again by the next day's work (the same key changes nothing at the village events)
    reloaded = function(api)
        API = api
        S.busy, S.inbox, S.scene, S.dirty = false, nil, nil, false
    end,

    -- Stopped (switched off on the Mods page, or about to start again after a changed setting or file): nobody listens
    -- for an answer from now on. Unless the plugin runs again a few seconds later, a card that is out is taken back
    -- through the village events' cancel; it is asked for again when the feasts run again. Goods are never held and
    -- nothing is owed: every feast is settled on its day. Rows already given stay for their days (they were paid for).
    stop = function(api)
        S.on = false
        local keys = {}
        pcall(function()
            local d = api.store.get()
            local L = type(d.levels) == "table" and d.levels[levelName()] or nil
            if type(L) ~= "table" then return end
            for _, rec in pairs(type(L.feasts) == "table" and L.feasts or {}) do
                if type(rec) == "table" and rec.card then keys[#keys + 1] = rec.card.key end
            end
            if type(L.testCard) == "table" then keys[#keys + 1] = L.testCard.key end
        end)
        if API == api then API = nil end
        if #keys == 0 then return end
        local function back()
            if S.on then return end                                -- (it was only a restart: the card stays where it is)
            local D = Bridge.Domesday
            if not (D and D.has and D.ask and D.has("events.choice")) then return end
            for _, key in ipairs(keys) do pcall(D.ask, "events.choice", { id = NAME, key = key, cancel = true }) end
        end
        if Bridge.after then Bridge.after(5000, back) else back() end
    end,
}
