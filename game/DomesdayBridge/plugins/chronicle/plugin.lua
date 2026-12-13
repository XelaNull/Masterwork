-- The end-of-game chronicle: a built-in Domesday plugin (the user, 2026-12-12: "You have been defeated ... I have no
-- idea how I even was defeated", on a summary screen that says "Work in progress! Expect more cool data here in the
-- future.").
--
-- What the game does: when a game ends (defeat or victory) the main screen shows a summary: eight counts (days
-- passed, constructions finished, ...) and then the developer's own "Work in progress!" sentence. The reason line
-- under "You have been defeated." is in the screen but never shown, and its words are not in any text table.
--
-- What this does:
--   1. Keeps a small record of each game while it runs (data\plugin_chronicle.lua, which follows the save): once a
--      game day the families, people, homeless families, approval, unburied dead, households without food and
--      without firewood, and the three heaviest weights on approval; and the turning points other features tell of
--      on the bus (a household going short, a death, an extreme storm, a battle).
--   2. When the game's summary screen is up, puts the story of how the game came to its end where the
--      "Work in progress!" sentence stands: how it ended, the days it turned on, the numbers, and (after a defeat)
--      what would have helped. The reason line under the title is shown with a reason of its own.
--   For a game that was already running before this record began, the story is told from the villagers' journal
--   and the village events' log as far as those go.
--   3. The summary screen has four tabs the developers never built (overview, economy, military, diplomacy: hidden,
--      and the screen only exists when a game ends). Their three subjects are told in the same text, each as a
--      short section that is left out when there is nothing to tell: the purse (Regional Wealth and Treasury at the
--      start, at their most and at the end; days in debt), the battles (how many, how they went by the fallen, the
--      costliest), and the other lords (Influence and King's Favor over the game, and from the letters feature's
--      record the player's good name, oaths of peace, marriage ties and debts). For these the record keeps, beside
--      the samples: once a game day eight numbers of the purse (L.e), and one row per battle (L.b, from the
--      battle.* events on the bus). A record from before these existed tells its story without them.
--
-- How (all of kinds proven on this game build): reads of the player's regions (#workerFamilies, Approval, corpses,
-- summedApprovalFactors, each family's ConsumptionStatus, getNumTotalPopulation, getNumHomelessFamilies,
-- regionalWealth), of the player's pawn (silver, influence, kingsFavour, predictedIncome, predictedRoyalTaxes,
-- numTimesInDebt: plain numbers), of the game's text tables (FindRow) and of DT_Approval; RichTextBlock:SetText on
-- the summary's overviewSummary_txt, TextBlock:SetText and SetVisibility on the main screen's
-- summaryScreen_secondaryTxt. The letters feature's record is only read (Bridge.G.diplomacy.data), never written.
-- NEVER used here: LoadAsset, hooks, the cheat manager, popups. Nothing is written to the game's own data.

Bridge.G.chronicle = Bridge.G.chronicle or {}
local S = Bridge.G.chronicle
S.words = S.words or {}       -- the game's own words, per language
S.paths = S.paths or {}       -- the game's text tables, by name

local API = nil
local DOMAIN = "chronicle"
local CFG = {
    MAX_SAMPLES = 720,        -- daily samples kept (the older half is thinned to every second day)
    MAX_MARKS = 400,          -- turning points kept
    MAX_BATTLES = 200,        -- battles kept (the purse's daily rows are kept and thinned like the samples)
    WINDOW_DAYS = 150,        -- a defeat's story is told from this many days before the end
    MAX_LINES = 14,           -- lines of "How it came to this"
    MONTH = 30,               -- days between two figures of a "month by month" line
    MAX_MONTHS = 12,
    WRAP = 60, WRAP_WIDE = 30 -- line lengths when the screen does not wrap by itself
}
local APPROVAL_TABLE = "/Game/ManorLords/Database/Approval/DT_Approval.DT_Approval"
local FACTOR_ENUM = "/Script/ManorLords.EApprovalFactorType"
local TEXT_DIR = "/Game/Translation/HoodedHorse/"
local MENUS, APPROVAL_TEXTS, BUILDING_NAMES = "DT_Translation_Menus", "DT_Translation_Approval", "DT_Translation_BuildingNames"
local MAINUI = "DT_Translation_MainUI"
local WIDE = { zh_CN = true, zh_TW = true, ja_JA = true, ko_KR = true }
-- a sample: { day, families, people, homeless families, approval, unburied, hungry households, cold households,
--             then up to three pairs: approval factor type, its effect }
local I_DAY, I_FAM, I_PEOPLE, I_HOMELESS, I_APPROVAL, I_CORPSES, I_HUNGRY, I_COLD, I_FACTORS = 1, 2, 3, 4, 5, 6, 7, 8, 9
-- a row of the purse (L.e, a series of its own beside the samples: the samples' layout is in players' records and
-- stays as it is): { day, Regional Wealth of all the player's regions together, Treasury, Influence, King's Favor,
--                    the income the game foresees, the royal tax it foresees, the game's count of times in debt }
local E_DAY, E_WEALTH, E_SILVER, E_INFLUENCE, E_FAVOUR, E_INCOME, E_TAX, E_DEBTS = 1, 2, 3, 4, 5, 6, 7, 8

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function num(v) return tonumber(v) or 0 end
local function int(v) return math.floor(num(v) + 0.5) end
local function setting(k, d) local v = API and API.settings and API.settings[k]; if v == nil then return d end return v end
local function lang()
    local D = Bridge.Domesday
    if D and type(D.lang) == "function" then local ok, l = pcall(D.lang); if ok and type(l) == "string" and l ~= "" then return l end end
    return "en_US"
end
local function T(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, DOMAIN); if ok and type(r) == "string" then return r end end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end
local function plain(s) return (tostring(s or ""):gsub("<[^>]*>", "")) end          -- no rich-text tags from outside
-- Words another feature keeps in English in its record (the village events' log: an event's title, the answer
-- picked), in the player's language from that feature's own language file. An answer with a number in it ("Send 5
-- hunters") is looked up by its pattern ("Send {n} hunters"). Unchanged when that file has no such words.
-- (named otherWords, not tr or T: the translation layer's source scan must not take these for texts of this mod)
local function otherWords(domain, text)
    local D = Bridge.Domesday
    local l = lang()
    if l == "en_US" or not (D and type(D.tl) == "function") or type(text) ~= "string" or text == "" then return text end
    local ok, s = pcall(D.tl, l, text, nil, domain)
    if ok and type(s) == "string" and s ~= "" and s ~= text then return s end
    local n = text:match("%d+")
    if n then
        local pattern = text:gsub("%d+", "{n}", 1)
        local ok2, s2 = pcall(D.tl, l, pattern, { n = n }, domain)
        if ok2 and type(s2) == "string" and s2 ~= "" and s2 ~= text and not s2:find("{n}", 1, true) and s2 ~= pattern then return s2 end
    end
    return text
end

-- ---------------------------------------------------------------- the game's own words
local function gameTable(name)
    if S.paths[name] == false then return nil end
    local p = S.paths[name] or (TEXT_DIR .. name .. "." .. name)
    local ok, o = pcall(StaticFindObject, p)
    if ok and valid(o) then S.paths[name] = p; return o end
    S.paths[name] = false
    local okl, list = pcall(FindAllOf, "DataTable")
    if okl and type(list) == "table" then
        for _, d in ipairs(list) do
            if valid(d) then
                local full = d:GetFullName()
                if full:match("[^.]+$") == name then S.paths[name] = full:match("^%S+%s+(.+)$"); return d end
            end
        end
    end
    return nil
end
-- (named gameText, not tr or T: the translation layer's source scan reads the first text of those calls as a text of
-- the mod's own to translate)
local function gameText(tableName, key, inLang)
    local l = inLang or lang()
    local ck = l .. "|" .. tableName .. "|" .. key
    local v = S.words[ck]
    if v == nil then
        v = false
        local t = gameTable(tableName)
        if t then
            pcall(function()
                local row = t:FindRow(key)
                if not row then return end
                local s = row[l]:ToString()
                if type(s) ~= "string" or s == "" then s = row.en_US:ToString() end
                if type(s) == "string" and s ~= "" then v = s end
            end)
        end
        S.words[ck] = v
    end
    return v or nil
end
-- one of the game's own words ("Treasury", "King's Favor") without rich-text tags; nil when the game has none
local function gameWord(tableName, key)
    local s = gameText(tableName, key)
    if not s then return nil end
    s = plain(s):gsub("^%s+", ""):gsub("%s+$", "")
    return s ~= "" and s or nil
end
-- a building's name as the game writes it, without a "(Level 1)" at its end
local function buildingName(id)
    local s = gameText(BUILDING_NAMES, "buildingID_" .. id)
    if not s then return nil end
    s = s:gsub("%s*%([^%)]*%)%s*$", "")
    s = s:gsub("%s*（.-）%s*$", "")
    return s
end

-- the game's approval factors: number -> name (the list as dumped 2026-12-12; read afresh from the game when it can be)
local FACTORS = { [0] = "hunger", "starvation", "cold", "freezing", "death", "homelessness", "missingMarketFood", "missingMarketFirewood",
    "missingMarketCloth", "missingMarketLeather", "noWaterAccess", "missingChurch", "foodVarietyGood", "churchLevelGood", "clothSuppliesGood",
    "lowApproval", "drinking", "unemployment", "patrols", "administration", "no_administration", "hardship", "missingEntertainment", "unburied",
    "taxation", "NewFortune_BurgagePlotLv1Buff", "FromTheAshes_ApprovalBuff", "FromTheAshes_ApprovalAndInfluenceOnDeath", "ApprovalOfTradeRoutes",
    "ApprovalFromMilitiaEquipment", "MissingMarketCommodities", "MissingAmenities", "SatisfiedMarketCommodities", "SatisfiedAmenities" }
-- factors the game has no words of their own for: the words of their milder twin
local FACTOR_WORDS = { starvation = "hunger", freezing = "cold", missingMarketFirewood = "missingMarketFuel", missingMarketLeather = "missingMarketCloth" }
-- what kind of trouble a factor is (for the last line's advice)
local FACTOR_KIND = { hunger = "food", starvation = "food", missingMarketFood = "food", cold = "fuel", freezing = "fuel", missingMarketFirewood = "fuel",
    homelessness = "roof", death = "dead", unburied = "dead", taxation = "tax", hardship = "tax" }
local function factorId(t)
    if not S.factors then
        local names = {}
        pcall(function()
            local e = StaticFindObject(FACTOR_ENUM)
            if not valid(e) then return end
            e:ForEachName(function(name, value) names[int(value)] = (name:ToString():gsub("^.*::", "")) end)
        end)
        S.factors = next(names) ~= nil and names or FACTORS
    end
    return S.factors[t] or FACTORS[t]
end
local function factorName(t)
    local id = factorId(t)
    if not id or id == "MAX" then return nil end
    return gameText(APPROVAL_TEXTS, "EApprovalFactorType::" .. (FACTOR_WORDS[id] or id))
end

-- the game's approval levels: { name, upTo, families (a month: under 0 they leave) }, lowest first
local function approvalLevels()
    if S.levels then return S.levels end
    local rows = {}
    pcall(function()
        local d = StaticFindObject(APPROVAL_TABLE)
        if not valid(d) then return end
        d:ForEachRow(function(name, row)
            local r = { name = tostring(name), upTo = int(row.HigherApprovalRate), families = 0 }
            for i = 1, #row.Effects do
                local e = row.Effects[i]
                if e.RowName:ToString() == "approvalEffect_Families" then r.families = num(e.Value) end
            end
            rows[#rows + 1] = r
        end)
    end)
    if #rows < 3 then
        -- as the game had them on 2026-12-12
        return { { name = "Reviled", upTo = 4, families = -3 }, { name = "Despised", upTo = 19, families = -1 }, { name = "Disliked", upTo = 44, families = 0 },
                 { name = "Respected", upTo = 54, families = 0 }, { name = "Liked", upTo = 79, families = 1 }, { name = "Admired", upTo = 94, families = 2 },
                 { name = "Revered", upTo = 100, families = 3 } }
    end
    table.sort(rows, function(a, b) return a.upTo < b.upTo end)
    S.levels = rows
    return rows
end
-- how many families leave a month at this approval (0: none)
local function leaving(approval)
    for _, r in ipairs(approvalLevels()) do
        if approval <= r.upTo then return r.families < 0 and int(-r.families) or 0 end
    end
    return 0
end
-- the approval marks a falling village passes, highest first: { below = %, leave = families a month, or grow = false }
local function thresholds()
    local out, rows = {}, approvalLevels()
    for i, r in ipairs(rows) do
        if r.families > 0 and (i == 1 or rows[i - 1].families <= 0) then out[#out + 1] = { below = (i > 1 and rows[i - 1].upTo or -1) + 1, leave = 0 } end
        if r.families < 0 then out[#out + 1] = { below = r.upTo + 1, leave = int(-r.families) } end
    end
    table.sort(out, function(a, b) return a.below > b.below end)
    return out
end

-- ---------------------------------------------------------------- the town now
local function myRegions()
    local pawn = Bridge.playerPawn and Bridge.playerPawn()
    if not valid(pawn) then return {} end
    local addr, out = pawn:GetAddress(), {}
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        if valid(r) then
            local ok, mine = pcall(function() return r.ownerPawn:IsValid() and r.ownerPawn:GetAddress() == addr end)
            if ok and mine then out[#out + 1] = r end
        end
    end
    return out
end
-- plain numbers of the player's regions; approval and its factors are those of the region with the most families
local function readLive()
    local v = { regions = 0, families = 0, people = 0, homeless = 0, corpses = 0, hungry = 0, cold = 0, wealth = 0, approval = nil, factors = {} }
    local main, mainFam = nil, -1
    for _, r in ipairs(myRegions()) do
        v.regions = v.regions + 1
        local nf = 0
        pcall(function() nf = #r.workerFamilies end)
        v.families = v.families + nf
        pcall(function() v.wealth = v.wealth + int(r.regionalWealth) end)
        pcall(function() v.people = v.people + int(r:getNumTotalPopulation()) end)
        pcall(function() v.homeless = v.homeless + int(r:getNumHomelessFamilies()) end)
        pcall(function() v.corpses = v.corpses + #r.corpses end)
        pcall(function()
            local wf = r.workerFamilies
            for i = 1, nf do
                local cs = wf[i].ConsumptionStatus
                if num(cs.hunger) ~= 2 then v.hungry = v.hungry + 1 end
                if num(cs.cold) ~= 2 then v.cold = v.cold + 1 end
            end
        end)
        if nf > mainFam then main, mainFam = r, nf end
    end
    if main then
        pcall(function() v.approval = int(main.Approval) end)
        pcall(function()
            local arr = main.summedApprovalFactors
            for i = 1, math.min(#arr, 60) do
                local e = arr[i]
                v.factors[#v.factors + 1] = { t = int(e.Type), e = num(e.effectByPopulation), past = e.past == true, d = int(e.day) }
            end
        end)
    end
    return v
end
-- the player's purse and standing as plain numbers: Regional Wealth (of all the player's regions together, as
-- readLive counted it), Treasury, Influence, King's Favor, and what the game itself foresees and counts (its
-- income, the royal tax, the times in debt). nil without the player's own pawn in the map (the menu, a loading
-- screen). Only the pawn in the map is read (class MyPawnCPP_BP3_C), never the controller's, which is a villager
-- while the player walks about.
local function readPurse(wealth)
    local pawn = Bridge.playerPawn and Bridge.playerPawn(true)
    if not valid(pawn) then return nil end
    local v = { wealth = int(wealth), silver = 0, influence = 0, favour = 0, income = 0, tax = 0, debts = 0 }
    pcall(function() v.silver = int(pawn.silver) end)
    pcall(function() v.influence = int(pawn.influence) end)
    pcall(function() v.favour = int(pawn.kingsFavour) end)
    pcall(function() v.income = int(pawn.predictedIncome) end)
    pcall(function() v.tax = int(pawn.predictedRoyalTaxes) end)
    pcall(function() v.debts = int(pawn.numTimesInDebt) end)
    return v
end

-- ---------------------------------------------------------------- the record (per map, in the plugin's store)
local function data()
    local d = API.store.get()
    d.v = d.v or 1
    if type(d.levels) ~= "table" then d.levels = {} end
    return d
end
local function levelData(name)
    local d = data()
    local L = d.levels[name]
    if type(L) ~= "table" then L = {}; d.levels[name] = L end
    if type(L.s) ~= "table" then L.s = {} end
    if type(L.m) ~= "table" then L.m = {} end
    return L
end
local function thin(s)
    if #s <= CFG.MAX_SAMPLES then return end
    local keep, half = {}, math.floor(#s / 2)
    for i = 1, #s do if i > half or i % 2 == 1 then keep[#keep + 1] = s[i] end end
    for i = #s, 1, -1 do s[i] = nil end
    for i, v in ipairs(keep) do s[i] = v end
end
local function sample(L, day, cal)
    local v = readLive()
    if v.regions == 0 then return false end
    local s, m = L.s, L.m
    while #s > 0 and num(s[#s][I_DAY]) >= day do s[#s] = nil end        -- the same day again, or the calendar went back
    while #m > 0 and num(m[#m].d) > day do m[#m] = nil end
    local row = { day, v.families, v.people, v.homeless, v.approval or -1, v.corpses, v.hungry, v.cold }
    local neg = {}
    for _, f in ipairs(v.factors) do if not f.past and f.e <= -1 then neg[#neg + 1] = f end end
    table.sort(neg, function(a, b) return a.e < b.e end)
    for i = 1, math.min(3, #neg) do row[#row + 1] = neg[i].t; row[#row + 1] = int(neg[i].e) end
    s[#s + 1] = row
    if L.began == nil or num(L.began) > day then
        L.began = day
        L.born = (day <= 2 and cal and cal.season ~= nil) and { d = day, season = int(cal.season) } or nil
    end
    if type(L.peak) == "table" and num(L.peak[2]) > day then L.peak = nil end
    if L.peak == nil then
        local best = nil
        for _, r in ipairs(s) do if not best or num(r[I_PEOPLE]) > best[1] then best = { num(r[I_PEOPLE]), num(r[I_DAY]) } end end
        L.peak = best
    elseif v.people > num(L.peak[1]) then
        L.peak = { v.people, day }
    end
    thin(s)
    -- the purse's row of the day, in a series of its own (thinned and capped like the samples); when the calendar
    -- went back, the battles of the days after this one go like the samples and the turning points
    local e = L.e
    if type(e) ~= "table" then e = {}; L.e = e end
    while #e > 0 and (type(e[#e]) ~= "table" or num(e[#e][E_DAY]) >= day) do e[#e] = nil end
    local okp, p = pcall(readPurse, v.wealth)
    if okp and type(p) == "table" then
        e[#e + 1] = { day, p.wealth, p.silver, p.influence, p.favour, p.income, p.tax, p.debts }
        thin(e)
    end
    local b = L.b
    if type(b) == "table" then
        while #b > 0 and (type(b[#b]) ~= "table" or num(b[#b].d) > day) do b[#b] = nil end
    end
    return true
end
-- a turning point told on the bus. Without a name, the same kind on the same day is counted, not listed again.
local function mark(kind, name, more)
    if not S.level or not S.day then return end
    local L = levelData(S.level)
    local m, day = L.m, S.day
    if not name and not more then
        for i = #m, math.max(1, #m - 8), -1 do
            local e = m[i]
            if e.d == day and e.k == kind then e.n = (e.n or 1) + 1; S.dirty = true; return end
        end
    end
    local e = { d = day, k = kind }
    if name then e.name = tostring(name) end
    if type(more) == "table" then for k, x in pairs(more) do e[k] = x end end
    m[#m + 1] = e
    while #m > CFG.MAX_MARKS do table.remove(m, 1) end
    S.dirty = true
end
-- The battles of this game, one row each (L.b): { d = the day it began, mine = the player's fallen, enemy = the
-- enemy's, and while it is being fought open = true, at = the day it was last heard of }. Kept from the bus:
-- "battle.begun" opens a row, each "battle.death" and "battle.losses" counts into it, "battle.ended" closes it with
-- the watch's own figures. So a battle the game ends in is in the record too. (A battle lasts several game days.)
-- L.bFrom is the day this list began: battles before it are told from the turning points.
local STALE_DAYS = 5          -- an open row not heard of for longer is a battle whose end was missed
local function battle(what, e)
    if type(e) ~= "table" or not S.level then return end
    local L = levelData(S.level)
    local day = int(tonumber(e.day) or tonumber(e.began) or S.day or 0)
    if type(L.b) ~= "table" then L.b = {}; L.bFrom = day end
    local b = L.b
    local row = b[#b]
    if not (type(row) == "table" and row.open) then row = nil end
    if row and what ~= "death" and what ~= "losses" then
        -- a battle beginning, or one ending that began, long after the open row was last heard of: that row's battle
        -- is over, as it stands
        local began = what == "ended" and int(tonumber(e.began) or day) or day
        if began - num(row.at or row.d) > STALE_DAYS then row.open, row.at = nil, nil; row = nil end
    end
    if what == "begun" then
        -- (begun again with a row still open: the same battle, after a save written in the middle of it was loaded)
        if row then row.at = day
        else b[#b + 1] = { d = day, mine = 0, enemy = 0, open = true, at = day } end
    elseif what == "death" or what == "losses" then
        if not row then row = { d = day, mine = 0, enemy = 0, open = true }; b[#b + 1] = row end
        local n = what == "death" and 1 or math.max(0, int(e.count))
        if e.side == "mine" then row.mine = num(row.mine) + n elseif e.side == "enemy" then row.enemy = num(row.enemy) + n end
        row.at = day
    elseif what == "ended" then
        if not row then row = { d = int(tonumber(e.began) or day), mine = 0, enemy = 0 }; b[#b + 1] = row end
        row.mine, row.enemy = math.max(num(row.mine), int(e.mine)), math.max(num(row.enemy), int(e.enemy))
        row.open, row.at = nil, nil
    else
        return
    end
    while #b > CFG.MAX_BATTLES do table.remove(b, 1) end
    S.dirty = true
end
local WANTS = { ["Went short of food"] = "food", ["Went short of firewood"] = "fuel", ["Went short of clothes or shoes"] = "clothes",
    ["Sickness in the household"] = "ill", ["Lost the roof over their heads"] = "roof" }

-- ---------------------------------------------------------------- the story
-- the journal's lines (the villager feature's record) as turning points: what households went short of, who died,
-- and the days on which people left. (The journal knows families by their place in the game's list, which moves up
-- when a family leaves, so who left on a day is not told here, only that people did.)
local function journalPoints(J, fromDay, toDay, weatherTo)
    local out, seen, leftDays = {}, {}, {}
    if type(J) ~= "table" then return out end
    for _, p in pairs(type(J.people) == "table" and J.people or {}) do
        if type(p) == "table" then
            local fam = tostring(p.rk) .. "|" .. tostring(p.f)
            for _, e in ipairs(type(p.j) == "table" and p.j or {}) do
                local k, d = WANTS[e.t], num(e.d)
                if k and d >= fromDay and d <= toDay and not seen[fam .. d .. k] then
                    seen[fam .. d .. k] = true
                    out[#out + 1] = { d = d, k = k }
                end
            end
            local g = tonumber(p.gone)
            if g and g > num(p.first) and g >= fromDay and g <= toDay then
                if p.died then
                    if not seen["died" .. g .. tostring(p.n)] then seen["died" .. g .. tostring(p.n)] = true; out[#out + 1] = { d = g, k = "died", name = tostring(p.n or "?") } end
                else
                    leftDays[g] = true
                end
            end
        end
    end
    for d in pairs(leftDays) do out[#out + 1] = { d = d, k = "left" } end
    for _, v in ipairs(type(J.village) == "table" and J.village or {}) do
        local d = num(v.d)
        if d >= fromDay and d <= weatherTo and (v.k == "frost" or v.k == "winter" or v.k == "drought") then out[#out + 1] = { d = d, k = v.k } end
    end
    return out
end

-- a line too long for a screen that does not wrap by itself, in lines of at most `limit` letters
local function wrapLine(s, limit, wide)
    local len = (type(utf8) == "table" and utf8.len(s)) or #s
    if len <= limit then return s end
    local out, line, n = {}, {}, 0
    if wide and type(utf8) == "table" then
        for _, c in utf8.codes(s) do
            line[#line + 1] = utf8.char(c); n = n + 1
            if n >= limit then out[#out + 1] = table.concat(line); line, n = {}, 0 end
        end
        if #line > 0 then out[#out + 1] = table.concat(line) end
        return table.concat(out, "\n")
    end
    for word in s:gmatch("%S+") do
        local wl = (type(utf8) == "table" and utf8.len(word)) or #word
        if n > 0 and n + 1 + wl > limit then out[#out + 1] = table.concat(line, " "); line, n = {}, 0 end
        line[#line + 1] = word
        n = n + (n > 0 and 1 or 0) + wl
    end
    if #line > 0 then out[#out + 1] = table.concat(line, " ") end
    return table.concat(out, "\n")
end

-- one figure of the purse over the game, in one line: where it began, its most, and its end. name: the game's own
-- word for it; rows: { day, value } in the order of the days. nil when it was nothing all along.
local function course(name, rows)
    if not name or #rows == 0 then return nil end
    local first, last, most, flat = rows[1], rows[#rows], rows[1], true
    for _, r in ipairs(rows) do
        if r[2] > most[2] then most = r end
        if r[2] ~= first[2] then flat = false end
    end
    if flat then
        if last[2] == 0 then return nil end
        return T("{name}: {n} at the end.", { name = name, n = last[2] })
    end
    if most[2] == first[2] or most[2] == last[2] then
        return T("{name}: {first} on day {from}, {last} at the end.", { name = name, first = first[2], from = first[1], last = last[2] })
    end
    return T("{name}: {first} on day {from}, {most} at the most (day {day}), {last} at the end.",
        { name = name, first = first[2], from = first[1], most = most[2], day = most[1], last = last[2] })
end

-- src: { outcome = "defeat"|"victory"|nil, endDay, L = this record's map data or nil, J = the journal's map data or
--        nil, events = the village events' log or nil, live = readLive() or nil, wrap = true when the screen does not,
--        purse = readPurse() or nil (the purse at the end), D = the letters feature's map data or nil }
-- returns the reason line (or nil) and the text
local function story(src)
    local outcome, endDay = src.outcome, int(src.endDay)
    local L = type(src.L) == "table" and src.L or { s = {}, m = {} }
    local samples = type(L.s) == "table" and L.s or {}
    local live = src.live
    local last = samples[#samples]
    local defeat = outcome == "defeat"
    local began = tonumber(L.began)
    local from = defeat and math.max(0, endDay - CFG.WINDOW_DAYS) or 0
    -- the samples the story is told from
    local win = {}
    for _, r in ipairs(samples) do if num(r[I_DAY]) >= from and num(r[I_DAY]) <= endDay then win[#win + 1] = r end end

    local people = live and live.people or (last and num(last[I_PEOPLE])) or nil
    local families = live and live.families or (last and num(last[I_FAM])) or nil
    local regions = live and live.regions or nil
    local empty = defeat and ((people ~= nil and people <= 0) or (families ~= nil and families <= 0)) and (regions == nil or regions > 0)
    local landless = defeat and regions == 0

    -- ---- how it ended
    local reason, ended = nil, {}
    local approval = live and live.approval or (last and num(last[I_APPROVAL]) >= 0 and num(last[I_APPROVAL])) or nil
    local weights = {}                                   -- { t = factor, e = effect }, heaviest first
    if live and type(live.factors) == "table" then
        for pass = 1, 2 do
            if #weights == 0 then
                for _, f in ipairs(live.factors) do
                    if ((pass == 1 and not f.past) or (pass == 2 and f.past)) and num(f.e) <= -1 then weights[#weights + 1] = { t = f.t, e = num(f.e) } end
                end
            end
        end
    end
    if #weights == 0 then
        -- the last day somebody still lived there
        for i = #win, 1, -1 do
            local r = win[i]
            if r[I_FACTORS] then
                for k = I_FACTORS, #r, 2 do weights[#weights + 1] = { t = num(r[k]), e = num(r[k + 1]) } end
                break
            end
        end
    end
    table.sort(weights, function(a, b) return a.e < b.e end)
    if empty then
        reason = T("Your village stands empty.")
        local goneDay = nil
        for i = #win, 1, -1 do
            if num(win[i][I_FAM]) > 0 then goneDay = win[i + 1] and num(win[i + 1][I_DAY]) or nil; break end
        end
        if goneDay then ended[#ended + 1] = T("On day {day} the last household was gone and the village stood empty. A lord with no people is no lord.", { day = goneDay })
        else ended[#ended + 1] = T("By day {day} the village stood empty. A lord with no people is no lord.", { day = endDay }) end
    elseif landless then
        reason = T("Your lands have been taken from you.")
        ended[#ended + 1] = T("By day {day} no region was yours any more. A lord with no land is no lord.", { day = endDay })
    end
    if defeat and approval ~= nil then
        local k = leaving(approval)
        if k > 0 then ended[#ended + 1] = T("Approval stood at {n}%. At that level families leave: {k} a month.", { n = approval, k = k })
        else ended[#ended + 1] = T("Approval stood at {n}% at the end.", { n = approval }) end
    end
    if defeat and #weights > 0 then
        local parts, seen = {}, {}
        for _, w in ipairs(weights) do
            local name = factorName(w.t)
            if name and not seen[name] and #parts < 4 then seen[name] = true; parts[#parts + 1] = plain(name) .. " " .. int(w.e) end
        end
        if #parts > 0 then ended[#ended + 1] = T("What weighed on your people at the end: {list}.", { list = table.concat(parts, ", ") }) end
    end

    -- ---- the days it turned on
    local items = {}
    local function add(d, pri, text) items[#items + 1] = { d = num(d), pri = pri, text = text, i = #items } end
    -- turning points: this record's own, and before it began the journal's
    local points = {}
    for _, e in ipairs(type(L.m) == "table" and L.m or {}) do if num(e.d) >= from and num(e.d) <= endDay then points[#points + 1] = e end end
    -- (the journal's frost, winter and drought lines are taken for all of it: this record keeps none of its own)
    local journalTo = began and (began - 1) or endDay
    for _, e in ipairs(journalPoints(src.J, from, journalTo, endDay)) do points[#points + 1] = e end
    table.sort(points, function(a, b) return num(a.d) < num(b.d) end)
    local first, diedOn = {}, {}
    for _, e in ipairs(points) do
        local k, d = e.k, num(e.d)
        if (k == "food" or k == "fuel" or k == "clothes" or k == "ill" or k == "roof") and not first[k] then
            first[k] = d
            if k == "food" then add(d, 1, T("Day {day}: the first household went short of food.", { day = d }))
            elseif k == "fuel" then add(d, 1, T("Day {day}: the first household went short of firewood.", { day = d }))
            elseif k == "clothes" then add(d, 3, T("Day {day}: the first household went short of clothes.", { day = d }))
            elseif k == "ill" then add(d, 2, T("Day {day}: sickness came to the village.", { day = d }))
            else add(d, 1, T("Day {day}: the first family lost the roof over its head.", { day = d })) end
        elseif k == "died" then
            diedOn[d] = diedOn[d] or {}
            diedOn[d][#diedOn[d] + 1] = plain(e.name or "?")
        elseif k == "left" then
            add(d, 1, T("Day {day}: people left the village.", { day = d }))
        elseif k == "storm" then
            add(d, 2, T("Day {day}: {what}.", { day = d, what = (plain(e.name or "?"):gsub("[%.!]+$", "")) }))
        elseif k == "battle" then
            add(d, 2, T("Day {day}: a battle. Your fallen: {mine}. The enemy's: {enemy}.", { day = d, mine = int(e.mine), enemy = int(e.enemy) }))
        elseif k == "frost" then add(d, 3, T("Day {day}: a hard frost.", { day = d }))
        elseif k == "winter" then add(d, 3, T("Day {day}: winter came.", { day = d }))
        elseif k == "drought" then add(d, 3, T("Day {day}: drought set in.", { day = d })) end
    end
    for d, names in pairs(diedOn) do
        if #names <= 2 then for _, n in ipairs(names) do add(d, 2, T("Day {day}: {name} died.", { day = d, name = n })) end
        else add(d, 2, T("Day {day}: {n} villagers died.", { day = d, n = #names })) end
    end
    if type(L.born) == "table" and num(L.born.season) == 0 and num(L.born.d) >= from then
        add(num(L.born.d), 2, T("Day {day}: the settlers arrived in the dead of winter.", { day = num(L.born.d) }))
    end
    -- from the samples: families leaving, and approval passing the game's own marks on its last way down
    for i = 2, #win do
        local was, now = num(win[i - 1][I_FAM]), num(win[i][I_FAM])
        if now < was then
            local d = num(win[i][I_DAY])
            if was - now == 1 then add(d, 1, T("Day {day}: a family left. {left} remained.", { day = d, left = now }))
            else add(d, 1, T("Day {day}: {n} families left. {left} remained.", { day = d, n = was - now, left = now })) end
        end
    end
    if defeat and #win >= 2 then
        local crossed = {}
        for _, th in ipairs(thresholds()) do
            local at = nil
            for i = #win, 1, -1 do
                local a = num(win[i][I_APPROVAL])
                if a >= 0 and a < th.below then at = i else break end
            end
            if at and at > 1 then crossed[num(win[at][I_DAY])] = th end            -- (a lower mark on the same day wins)
        end
        for d, th in pairs(crossed) do
            if th.leave > 0 then add(d, 1, T("Day {day}: approval fell below {n}%. At that level families leave: {k} a month.", { day = d, n = th.below, k = th.leave }))
            else add(d, 2, T("Day {day}: approval fell below {n}%. New families stopped coming.", { day = d, n = th.below })) end
        end
    end
    -- the village events answered (the events feature's log), the latest three
    local answered = {}
    for _, e in ipairs(type(src.events) == "table" and src.events or {}) do
        if type(e) == "table" and type(e.text) == "string" and num(e.day) >= from and num(e.day) <= endDay then
            local title, choice = e.text:match('^(.-): you chose "(.-)"')
            if not title then title, choice = e.text:match('^(.-): you chose "(.*)$') end
            if title and title ~= "" then
                choice = plain(choice):gsub("%s*%(.*$", ""):gsub("%s+$", "")
                local said = otherWords("events", choice)
                if said == choice and lang() ~= "en_US" then
                    -- the answer's words cannot be had in the player's language: the event alone
                    answered[#answered + 1] = { d = num(e.day), text = T("Day {day}: {what}.", { day = num(e.day), what = (plain(otherWords("events", title)):gsub("[%.!]+$", "")) }) }
                else
                    answered[#answered + 1] = { d = num(e.day), text = T("Day {day}: {title}. You chose: {choice}.",
                        { day = num(e.day), title = plain(otherWords("events", title)), choice = plain(said) }) }
                end
            else
                title = e.text:match("^(.-): no answer was given")
                if title and title ~= "" then
                    answered[#answered + 1] = { d = num(e.day), text = T("Day {day}: {title}. No answer was given.", { day = num(e.day), title = plain(otherWords("events", title)) }) }
                end
            end
        end
    end
    for i = math.max(1, #answered - 2), #answered do add(answered[i].d, 4, answered[i].text) end
    -- the least telling lines go first when there are too many
    for pri = 4, 2, -1 do
        local i = 1
        while #items > CFG.MAX_LINES and i <= #items do
            if items[i].pri == pri then table.remove(items, i) else i = i + 1 end
        end
    end
    table.sort(items, function(a, b) if a.d ~= b.d then return a.d < b.d end return a.i < b.i end)
    while #items > CFG.MAX_LINES do table.remove(items, 1) end
    if empty then
        -- the end itself, unless the samples already told of the last family leaving
        local told = false
        for i = 2, #win do if num(win[i][I_FAM]) == 0 and num(win[i - 1][I_FAM]) > 0 then told = true end end
        if not told then items[#items + 1] = { d = endDay, text = T("Day {day}: the last people were gone.", { day = endDay }) } end
    end

    -- ---- the numbers
    local numbers = {}
    if type(L.peak) == "table" and num(L.peak[1]) > 0 and #samples >= 2 then
        numbers[#numbers + 1] = T("Most people at once: {n}, on day {day}.", { n = int(L.peak[1]), day = int(L.peak[2]) })
    end
    if #samples >= 2 and num(samples[#samples][I_DAY]) - num(samples[1][I_DAY]) >= CFG.MONTH then
        local fams, apps, at, i = {}, {}, num(samples[1][I_DAY]), 1
        while at <= endDay do
            while samples[i + 1] and num(samples[i + 1][I_DAY]) <= at do i = i + 1 end
            fams[#fams + 1] = tostring(int(samples[i][I_FAM]))
            apps[#apps + 1] = num(samples[i][I_APPROVAL]) >= 0 and (int(samples[i][I_APPROVAL]) .. "%") or "-"
            at = at + CFG.MONTH
        end
        if num(last[I_DAY]) > at - CFG.MONTH then
            fams[#fams + 1] = tostring(int(last[I_FAM]))
            apps[#apps + 1] = num(last[I_APPROVAL]) >= 0 and (int(last[I_APPROVAL]) .. "%") or "-"
        end
        local function tail(t)
            local out = {}
            for k = math.max(1, #t - CFG.MAX_MONTHS + 1), #t do out[#out + 1] = t[k] end
            return (#t > CFG.MAX_MONTHS and "... " or "") .. table.concat(out, " > ")
        end
        numbers[#numbers + 1] = T("Families, month by month: {list}", { list = tail(fams) })
        numbers[#numbers + 1] = T("Approval, month by month: {list}", { list = tail(apps) })
    end
    local function worst(idx)
        local best = nil
        for _, r in ipairs(win) do if num(r[idx]) > 0 and (not best or num(r[idx]) > num(best[idx])) then best = r end end
        return best
    end
    local w = worst(I_COLD)
    if w then numbers[#numbers + 1] = T("At the worst, on day {day}, {n} of {m} households were without firewood.", { day = int(w[I_DAY]), n = int(w[I_COLD]), m = int(w[I_FAM]) }) end
    w = worst(I_HUNGRY)
    if w then numbers[#numbers + 1] = T("At the worst, on day {day}, {n} of {m} households were without food.", { day = int(w[I_DAY]), n = int(w[I_HUNGRY]), m = int(w[I_FAM]) }) end
    w = worst(I_HOMELESS)
    if w then numbers[#numbers + 1] = T("Most families homeless at once: {n}, on day {day}.", { n = int(w[I_HOMELESS]), day = int(w[I_DAY]) }) end
    w = worst(I_CORPSES)
    if w then numbers[#numbers + 1] = T("Most dead lying unburied at once: {n}, on day {day}.", { n = int(w[I_CORPSES]), day = int(w[I_DAY]) }) end

    -- ---- the purse, the battles and the other lords, over the whole game: at most four lines each, and a subject
    -- with nothing to tell is left out (a record from before these were kept has none of them)
    local function tell(lines, line) if line and #lines < 4 then lines[#lines + 1] = line end end
    -- the purse's rows up to the end; the last of them is what the game says now, when it can be asked
    local purse = {}
    for _, r in ipairs(type(L.e) == "table" and L.e or {}) do
        if type(r) == "table" and num(r[E_DAY]) <= endDay then purse[#purse + 1] = r end
    end
    if type(src.purse) == "table" then
        local p = src.purse
        while #purse > 0 and num(purse[#purse][E_DAY]) >= endDay do purse[#purse] = nil end
        purse[#purse + 1] = { endDay, tonumber(p.wealth), tonumber(p.silver), tonumber(p.influence), tonumber(p.favour), tonumber(p.income), tonumber(p.tax), tonumber(p.debts) }
    end
    local function column(idx)
        local out = {}
        for _, r in ipairs(purse) do if tonumber(r[idx]) then out[#out + 1] = { int(r[E_DAY]), int(r[idx]) } end end
        return out
    end
    -- economy: Regional Wealth and Treasury over the game, the days in debt, and the royal tax when it could not be paid
    local economy = {}
    local silver = column(E_SILVER)
    tell(economy, course(gameWord(MAINUI, "regional_wealth") or T("Regional Wealth"), column(E_WEALTH)))
    tell(economy, course(gameWord(MAINUI, "treasury") or T("Treasury"), silver))
    local debtDays, debtFirst = 0, nil
    for i, r in ipairs(silver) do
        if r[2] < 0 then
            -- (a row stands for the days up to the next one: the older rows are thinned to every second day)
            debtDays = debtDays + (silver[i + 1] and math.max(1, silver[i + 1][1] - r[1]) or 1)
            debtFirst = debtFirst or r[1]
        end
    end
    if debtDays > 0 then tell(economy, T("Days in debt: {n} (the first: day {day}).", { n = debtDays, day = debtFirst })) end
    local atEnd = purse[#purse]
    local tax = atEnd and int(atEnd[E_TAX]) or 0
    if tax > 0 and (debtDays > 0 or int(atEnd[E_SILVER]) < tax) then
        tell(economy, T("{name}: {n} at the end.", { name = gameWord(MAINUI, "royal_tax") or T("Annual Royal Tax"), n = tax }))
    end
    -- military: the battles of this record's own list, and before that list began those among the turning points
    local military, battles = {}, {}
    local own = type(L.b) == "table"
    local ownFrom = own and (tonumber(L.bFrom) or 0) or nil
    for _, e in ipairs(type(L.m) == "table" and L.m or {}) do
        if type(e) == "table" and e.k == "battle" and num(e.d) <= endDay and (not ownFrom or num(e.d) < ownFrom) then
            battles[#battles + 1] = { d = num(e.d), mine = num(e.mine), enemy = num(e.enemy) }
        end
    end
    for _, b in ipairs(own and L.b or {}) do
        if type(b) == "table" and num(b.d) <= endDay then battles[#battles + 1] = b end
    end
    if #battles > 0 then
        local mine, enemy, won, lost, costliest = 0, 0, 0, 0, nil
        for _, b in ipairs(battles) do
            local m, e = int(b.mine), int(b.enemy)
            mine, enemy = mine + m, enemy + e
            if e > m then won = won + 1 elseif m > e then lost = lost + 1 end
            if not costliest or m > int(costliest.mine) then costliest = b end
        end
        tell(military, T("Battles fought: {n}. Your fallen: {mine}. The enemy's: {enemy}.", { n = #battles, mine = mine, enemy = enemy }))
        if #battles >= 2 then
            -- (the bus does not say who won a battle: what is told is who lost more men in it)
            tell(military, T("The enemy lost more men in {won} of them, you in {lost}.", { won = won, lost = lost }))
            if int(costliest.mine) > 0 then
                tell(military, T("The costliest: day {day}. Your fallen: {mine}. The enemy's: {enemy}.",
                    { day = int(costliest.d), mine = int(costliest.mine), enemy = int(costliest.enemy) }))
            end
        end
        local lastOne = battles[#battles]
        if lastOne.open and endDay - num(lastOne.at or lastOne.d) <= STALE_DAYS then tell(military, T("The last battle was still being fought at the end.")) end
    end
    -- diplomacy: Influence and King's Favor over the game, and what the letters feature's record says of the lords
    local diplomacy = {}
    tell(diplomacy, course(gameWord(MAINUI, "influence") or T("Influence"), column(E_INFLUENCE)))
    tell(diplomacy, course(gameWord(MAINUI, "kings_favour") or T("King's Favor"), column(E_FAVOUR)))
    if type(src.D) == "table" then
        local honour = tonumber(src.D.honour)                -- 0 to 100, 50 to begin with (not there: never changed)
        if honour and int(honour) ~= 50 then tell(diplomacy, T("Your good name among the lords: {n} of 100.", { n = int(honour) })) end
        local lords = {}
        for name, st in pairs(type(src.D.lords) == "table" and src.D.lords or {}) do
            if type(st) == "table" then lords[#lords + 1] = { name = plain(name), st = st } end
        end
        table.sort(lords, function(a, b) return a.name < b.name end)
        local breakers, kin, sworn, owed = {}, {}, {}, 0
        for _, lo in ipairs(lords) do
            local st = lo.st
            if tonumber(st.oathbreaker) and tonumber(st.oathbreaker) <= endDay then breakers[#breakers + 1] = lo.name end
            if st.kin then kin[#kin + 1] = lo.name
            elseif tonumber(st.pactUntil) and tonumber(st.pactUntil) > endDay then sworn[#sworn + 1] = lo.name end
            if type(st.loan) == "table" then owed = owed + math.max(0, int(st.loan.owed)) end
        end
        if #breakers > 0 then tell(diplomacy, T("Called you oathbreaker: {list}.", { list = table.concat(breakers, ", ") })) end
        if #kin > 0 then tell(diplomacy, T("Joined to your house by marriage: {list}.", { list = table.concat(kin, ", ") })) end
        if #sworn > 0 then tell(diplomacy, T("Bound to you by an oath of peace at the end: {list}.", { list = table.concat(sworn, ", ") })) end
        if owed > 0 then tell(diplomacy, T("Silver you still owed other lords at the end: {n}.", { n = owed })) end
    end

    -- ---- what would have helped (a defeat only): by the heaviest weight, else by the first trouble
    local advice = nil
    if defeat and not landless then
        local kind = nil
        for _, wt in ipairs(weights) do kind = kind or FACTOR_KIND[factorId(wt.t) or ""] end
        if not kind then
            local earliest = nil
            for _, k in ipairs({ "fuel", "food", "roof" }) do if first[k] and (not earliest or first[k] < earliest) then earliest, kind = first[k], k end end
        end
        local function names(...)
            local out = {}
            for _, id in ipairs({ ... }) do local n = buildingName(id); if n then out[#out + 1] = plain(n) end end
            return #out > 0 and table.concat(out, ", ") or nil
        end
        if kind == "fuel" then
            local b = names(89)
            advice = b and T("Cold hearths did the most harm. A village needs a family cutting firewood before the first frost ({building}).", { building = b })
                or T("Cold hearths did the most harm. A village needs a family cutting firewood before the first frost.")
        elseif kind == "food" then
            local b = names(36, 14)
            advice = b and T("Empty tables did the most harm. A village needs families gathering and hunting from its first week ({buildings}).", { buildings = b })
                or T("Empty tables did the most harm. A village needs families gathering and hunting from its first week.")
        elseif kind == "roof" then
            local b = names(3)
            advice = b and T("Families without a roof did the most harm. Houses come before everything else ({building}).", { building = b })
                or T("Families without a roof did the most harm. Houses come before everything else.")
        elseif kind == "dead" then
            local b = names(34, 113)
            advice = b and T("The dead did the most harm: the living lose heart when they cannot bury them ({buildings}).", { buildings = b })
                or T("The dead did the most harm: the living lose heart when they cannot bury them.")
        elseif kind == "tax" then
            advice = T("Your own taxes and policies did the most harm. They can be eased the day approval begins to fall.")
        end
    end

    -- ---- put together
    local limit = WIDE[lang()] and CFG.WRAP_WIDE or CFG.WRAP
    local function fit(s) if src.wrap then return wrapLine(s, limit, WIDE[lang()] and not lang():match("^ko")) end return s end
    local out = {}
    local function section(title, lines, joined)
        if #lines == 0 then return end
        if #out > 0 then out[#out + 1] = "" end
        out[#out + 1] = "<h>" .. title .. "</>"
        if joined then out[#out + 1] = fit(table.concat(lines, " ")) else for _, l in ipairs(lines) do out[#out + 1] = fit(l) end end
    end
    section(T("How it ended"), ended, true)
    local itemLines = {}
    for _, it in ipairs(items) do itemLines[#itemLines + 1] = it.text end
    section(defeat and T("How it came to this") or T("The road here"), itemLines)
    section(T("In numbers"), numbers)
    -- (headed with the game's own words: the rows wiki_economy, wiki_military and label_diplomacy of its menu texts)
    section(gameWord(MENUS, "wiki_economy") or T("Economy"), economy)
    section(gameWord(MENUS, "wiki_military") or T("Military"), military)
    section(gameWord(MENUS, "label_diplomacy") or T("Diplomacy"), diplomacy)
    if advice then
        if #out > 0 then out[#out + 1] = "" end
        out[#out + 1] = fit(advice)
    end
    return reason, table.concat(out, "\n"), { ended = #ended, days = #items, numbers = #numbers, advice = advice ~= nil, samples = #samples, window = #win,
        economy = #economy, military = #military, diplomacy = #diplomacy, purse = #purse, battles = #battles }
end

-- ---------------------------------------------------------------- the game's summary screen
local function outcomeNow(mainText)
    local victory, defeat = gameText(MENUS, "game_victory"), gameText(MENUS, "game_defeat")
    if mainText and victory and mainText == victory then return "victory" end
    if mainText and defeat and mainText == defeat then return "defeat" end
    local st = nil
    pcall(function() local gi = FindFirstOf("MLGameInstance"); if valid(gi) then st = int(gi.currentGameVictoryStatus) end end)
    if st == 1 then return "defeat" end                  -- (seen 2026-12-12 on a defeat: 1; in a running game 0)
    return nil
end
local function eventsLog(level)
    local lg = nil
    pcall(function()
        local E = Bridge.G.events and Bridge.G.events.data and Bridge.G.events.data.levels
        local lv = E and E[level]
        if lv and type(lv.log) == "table" then lg = lv.log end
    end)
    return lg
end
-- what the letters feature remembers of this map (its own record, only read here): { honour = the player's good
-- name, lords = { [name] = { pactUntil, kin, loan = { owed }, oathbreaker ... } } }; nil when it keeps none
local function lordsRecord(level)
    local rec = nil
    pcall(function()
        local D = Bridge.G.diplomacy and Bridge.G.diplomacy.data and Bridge.G.diplomacy.data.levels
        local lv = D and D[level]
        if type(lv) == "table" then rec = lv end
    end)
    return rec
end
local function screen()
    local g = FindFirstOf("gameSummarySceren_C")
    if not valid(g) then S.screen = nil; return end
    local rich = g.overviewSummary_txt
    if not valid(rich) then return end
    local now = rich:GetText():ToString()
    local l = lang()
    local sc = S.screen
    if sc and sc.lang == l and (now == sc.text or now == sc.got) then return end      -- ours stands
    if sc and (sc.writes or 0) >= 20 then return end                                  -- (never a tug of war with the game)
    local base
    if sc and (now == sc.text or now == sc.got) then
        base = sc.base                                   -- ours, and the player changed the language
    else
        -- the game's own lines, without its "Work in progress!" sentence
        base = now
        for _, wl in ipairs({ l, "en_US" }) do
            local wip = gameText(MENUS, "summary_work_in_progress", wl)
            local at = wip and now:find(wip, 1, true)
            if at then base = now:sub(1, at - 1) .. now:sub(at + #wip); break end
        end
        base = base:gsub("%s+$", "")
    end
    local main, mainText = nil, nil
    pcall(function()
        main = FindFirstOf("MainUICPP_C")
        if valid(main) then mainText = main.summaryScreen_mainTxt:GetText():ToString() end
    end)
    local cal = API.view.calendar()
    local level = S.level or (Bridge.levelName and Bridge.levelName()) or "?"
    local auto = false
    pcall(function() auto = rich.AutoWrapText == true end)
    local J = nil
    pcall(function() J = API.ask("journal.level") end)
    local live = readLive()
    local purse = nil
    pcall(function() purse = readPurse(live.wealth) end)
    local ok, reason, body, facts = pcall(story, { outcome = outcomeNow(mainText), endDay = cal and cal.daysTotal or S.day or 0, L = levelData(level), J = J,
        events = eventsLog(level), live = live, wrap = not auto, purse = purse, D = lordsRecord(level) })
    if not ok then S.error = "story: " .. tostring(reason); return end
    S.error = nil
    if type(body) ~= "string" or body == "" then S.screen = { base = base, text = now, got = now, lang = l, writes = (sc and sc.writes or 0) + 1, empty = true }; return end
    local text = base .. "\n\n" .. body
    rich:SetText(FText(text))
    local got = text
    pcall(function() got = rich:GetText():ToString() end)
    S.screen = { base = base, text = text, got = got, lang = l, writes = (sc and sc.writes or 0) + 1, at = os.date("%H:%M:%S"), facts = facts, reason = reason, wrapped = not auto }
    if reason and valid(main) then
        pcall(function()
            local sec = main.summaryScreen_secondaryTxt
            if not valid(sec) then return end
            sec:SetText(FText(reason))
            if sec:GetVisibility() == 1 then sec:SetVisibility(4) end        -- collapsed by the game: shown
        end)
    end
    API.log("the summary screen has its story (" .. tostring(facts and facts.days or 0) .. " days told)")
end

-- every few seconds: the day's sample when the day is new, and the summary screen when it is up
local function tick()
    if setting("ENABLED", true) == false then return end
    local cal = API.view.calendar()
    if cal then
        local day = int(cal.daysTotal)
        if S.day ~= day or not S.level then
            local name = Bridge.levelName and Bridge.levelName() or nil
            if name and name ~= "" then
                S.level = name
                local L = levelData(name)
                local last = L.s[#L.s]
                local done = last ~= nil and num(last[I_DAY]) == day
                if not done then
                    local ok, r = pcall(sample, L, day, cal)
                    if not ok then S.error = "sample: " .. tostring(r) elseif r then done = true; S.dirty = true end
                end
                if done then S.day = day end
            end
        end
    end
    local ok, err = pcall(screen)
    if not ok then S.error = "screen: " .. tostring(err) end
    if S.dirty and (not S.savedAt or os.time() - S.savedAt > 60) then API.store.save(); S.dirty, S.savedAt = false, os.time() end
end

-- ---------------------------------------------------------------- commands
local function cmdStatus()
    local level = S.level or "?"
    local L = S.level and levelData(S.level) or { s = {}, m = {} }
    local last = L.s[#L.s]
    local e, b = type(L.e) == "table" and L.e or {}, type(L.b) == "table" and L.b or {}
    local lastE, lastB = e[#e], b[#b]
    -- the game's own words the three new sections are told with (a missing one: the mod's own word stands in)
    local words = {}
    for _, w in ipairs({ { MAINUI, "regional_wealth" }, { MAINUI, "treasury" }, { MAINUI, "royal_tax" }, { MAINUI, "influence" }, { MAINUI, "kings_favour" },
        { MENUS, "wiki_economy" }, { MENUS, "wiki_military" }, { MENUS, "label_diplomacy" } }) do
        words[#words + 1] = gameWord(w[1], w[2]) or (w[2] .. " MISSING")
    end
    return { ok = true, enabled = setting("ENABLED", true) ~= false, level = level, day = S.day or "not yet", samples = #L.s, points = #L.m, began = L.began or "not yet",
        peak = L.peak and (tostring(L.peak[1]) .. " people on day " .. tostring(L.peak[2])) or "none",
        lastSample = last and table.concat(last, ",") or "none", screen = S.screen and ("written " .. tostring(S.screen.at or "-") .. ", " .. tostring(S.screen.writes) .. " time(s)") or "not up",
        -- lastPurse: day, Regional Wealth, Treasury, Influence, King's Favor, income foreseen, royal tax foreseen, times in debt
        purse = #e, lastPurse = type(lastE) == "table" and table.concat(lastE, ",") or "none",
        battles = #b, lastBattle = type(lastB) == "table" and ("day " .. tostring(lastB.d) .. ": yours " .. tostring(lastB.mine) .. ", the enemy's " .. tostring(lastB.enemy) .. (lastB.open and " (being fought)" or "")) or "none",
        lords = lordsRecord(level) and "the letters feature has a record of this map" or "no record of the letters feature",
        gameWords = table.concat(words, ", "),
        error = S.error or "none" }
end
-- the story as the summary screen would tell it. No arguments: of the running game, as if it ended now
-- ({ defeat = true } for a defeat's wording). { parked = N } tells it from the records of data\saves\parked_N.lua, or
-- { file = full path } from a kept copy of such a file; { approval, factors = { { t, e } }, people, families } stand
-- in for what the regions would say. For the economy, military and diplomacy sections, with or without a file:
-- { e = { { day, regional wealth, treasury, influence, king's favor, income, royal tax, times in debt }, ... } } stands
-- in for the record's rows of the purse, { b = { { d = day, mine = n, enemy = n }, ... } } for its battles,
-- { purse = { wealth, silver, influence, favour, tax } } for the purse at the end, and
-- { lords = { honour = n, lords = { Name = { pactUntil = day, kin = day, oathbreaker = day, loan = { owed = n } } } } }
-- for the letters feature's record.
local function cmdStory(args)
    local src = { outcome = args.defeat and "defeat" or (args.victory and "victory" or nil), wrap = args.wrap == true }
    local path = args.file or (args.parked and (Bridge.data .. "saves\\parked_" .. math.floor(num(args.parked)) .. ".lua")) or nil
    if path then
        local text = Bridge.readFile(path)
        if not text then return { ok = false, error = "no file " .. tostring(path) } end
        local chunk = load(text, "=records", "t", {})
        local okc, rec = pcall(chunk)
        if not okc or type(rec) ~= "table" or type(rec.files) ~= "table" then return { ok = false, error = "not a records file" } end
        local function part(file)
            local t = rec.files[file]
            if type(t) ~= "string" then return nil end
            local c = load(t, "=" .. file, "t", {})
            local okp, v = pcall(c)
            return okp and type(v) == "table" and v or nil
        end
        local level = (type(rec.stamp) == "table" and rec.stamp.level) or S.level or "?"
        src.endDay = args.day or (type(rec.stamp) == "table" and rec.stamp.daysTotal) or 0
        local own, vj, ev, dp = part("plugin_chronicle.lua"), part("villager.lua"), part("events.lua"), part("diplomacy.lua")
        src.L = own and own.levels and own.levels[level] or nil
        src.J = vj and vj.levels and vj.levels[level] or nil
        src.events = ev and ev.levels and ev.levels[level] and ev.levels[level].log or nil
        src.D = dp and type(dp.levels) == "table" and dp.levels[level] or nil
        -- a parked copy is taken a moment after the next game began: that game's first lines are left out
        if src.J and type(src.J.village) == "table" then
            local keep, lastDay = {}, -1
            for _, v in ipairs(src.J.village) do
                if num(v.d) < lastDay then break end
                lastDay = num(v.d); keep[#keep + 1] = v
            end
            src.J = { people = src.J.people, village = keep }
        end
        if args.approval or args.people or args.families or args.factors then
            src.live = { regions = 1, people = num(args.people), families = num(args.families), approval = args.approval and int(args.approval) or nil, factors = {} }
            for _, f in ipairs(type(args.factors) == "table" and args.factors or {}) do src.live.factors[#src.live.factors + 1] = { t = int(f.t), e = num(f.e), past = f.past == true } end
        end
    else
        local level = S.level or (Bridge.levelName and Bridge.levelName()) or "?"
        local cal = API.view.calendar()
        src.endDay = cal and cal.daysTotal or 0
        src.L = levelData(level)
        pcall(function() src.J = API.ask("journal.level") end)
        src.events = eventsLog(level)
        src.live = readLive()
        pcall(function() src.purse = readPurse(src.live.wealth) end)
        src.D = lordsRecord(level)
    end
    -- stand-ins for the three later sections (to try them on a record that has none of their rows yet); the record
    -- itself is not touched
    if type(args.e) == "table" or type(args.b) == "table" then
        local copy = {}
        for k, v in pairs(type(src.L) == "table" and src.L or {}) do copy[k] = v end
        if type(args.e) == "table" then copy.e = args.e end
        if type(args.b) == "table" then copy.b, copy.bFrom = args.b, 0 end
        src.L = copy
    end
    if type(args.purse) == "table" then src.purse = args.purse end
    if type(args.lords) == "table" then src.D = args.lords end
    local ok, reason, body, facts = pcall(story, src)
    if not ok then return { ok = false, error = tostring(reason) } end
    return { ok = true, reason = reason or "none", text = body, facts = facts }
end

return {
    name = "chronicle",
    title = "End-of-game chronicle",
    version = "0.2.0",
    api = "1",
    about = "Finishes the game's summary screen: when a game ends, it tells how the village came to that end where the game says \"Work in progress\".",
    author = "Domesday",

    settings = {
        ENABLED = { type = "bool", default = true, text = "Keep the village's record and tell its story on the summary screen when a game ends." },
    },

    start = function(api)
        API = api
        S.day, S.level, S.screen = nil, nil, nil
        api.on("family.wants", function(e) local k = e and WANTS[e.text]; if k then mark(k) end end)
        api.on("family.home", function(e) local k = e and WANTS[e.text]; if k then mark(k) end end)
        api.on("person.died", function(e) mark("died", e and e.name or "?") end)
        api.on("weather.calamity", function(e) if type(e) == "table" then mark("storm", e.title or e.kind or "?", { sev = tonumber(e.sev) }) end end)
        -- (one handler per event: the battle's end is both a turning point and the close of its row in the battle list)
        api.on("battle.begun", function(e) battle("begun", e) end)
        api.on("battle.death", function(e) battle("death", e) end)
        api.on("battle.losses", function(e) battle("losses", e) end)
        api.on("battle.ended", function(e)
            if type(e) ~= "table" then return end
            mark("battle", nil, { mine = int(e.mine), enemy = int(e.enemy) })
            battle("ended", e)
        end)
        api.every(3, tick, "tick")
        api.command("status", cmdStatus)
        api.command("story", cmdStory)
    end,

    stop = function(api) end,

    -- a save was loaded: the store holds that save's record now
    reloaded = function(api) S.day, S.level, S.screen, S.dirty = nil, nil, nil, false end,
}
