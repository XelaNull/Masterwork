-- Villager card: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_villager.lua; its text is below,
-- unchanged, and the plugin part is at the end).
-- Villager: a card for one villager (who they are, what they do, what they need, a line they "say"), the
-- game's own camera follow, and a life journal the mod keeps for every person in the town.
--
-- What the game has (read in the live game, v0.8.117, 2026-11-30; "header" = seen in the header dump only):
--   * The player's pawn (MyPawnCPP_BP3_C) has hoverUnit (the villager under the cursor), cursorMode
--     (ECursorMode: 0 Default, 1 Attack, 2 Spyglass = the magnifying glass, 3 Grab ...), followMode and
--     following (the camera follow), setFollowMode(actor, playSfx), and a voiced "response" system:
--     PawnCPP:pickVoiceResponse(peasant, rare) and playVoiceResponse(key, voiceID, relatedUnit) (a blueprint
--     event on MyPawnCPP_BP3_C), with lastVoiceResponses (read live: "genericLines", "None"). The lines are in
--     /Game/ManorLords/Audio/Voice/Economy/English/<Liam|Cydney|LiamsFriend>/DT_Voice_Eco_Eng_*: rows leadOx,
--     homeless, weather_sunny/rainy/snowy, constructing, transporting, Season_Spring, genericLines,
--     peddling_*; each row has cues (sounds) and texts (subtitles). Each unit has a voiceID (0, 1, 2 seen).
--   * Clicking a villager calls none of setFollowMode / Deselect / selectHoveredBuilding / setBuildingSelected
--     (the lead's listen-only hooks); whether it plays a voice response is NOT known yet (see the ladder).
--     MADE EXACT 2026-12-13: read this as "NO BLUEPRINT CALL SEEN". A hook hears only calls that come through the
--     scripting layer; a call made inside the game's native code passes it by, so "the hook saw nothing" never
--     proves that the game does not make the call. Here the reading of the game's decompiled program
--     (research\redundancy_audit_2026-12-13\E_screens_messages_people.md section 10 and its second round; untested
--     in play) happens to agree for the follow: the native left-click handler reaches the follow routine only
--     through the castle planner, with the follow off. And it answers the open question: NO native code ties a
--     voice line to a click. The villagers' lines are ambient: an engine timer picks a living villager near where
--     the camera looks, asks pickVoiceResponse for a key and raises playVoiceResponse; the market peddler does so
--     about one time in ten. A hook on playVoiceResponse hears those too, which fits the note of 2026-11-30 that
--     the line "came a moment late and was sometimes another villager's". pickVoiceResponse plays nothing, uses
--     the unit without a test (never call it with nil) and does not use its second argument.
--   * The People tab's portrait button is W_UnitEntry_C:BndEvt__LivestockEntry_PersonButton_..._OnClicked
--     (header); what it calls is not known (the lead's setFollowMode hook will tell when it is clicked: a
--     blueprint's call does come through the scripting layer, so for this one the hook can tell).
--   * setFollowMode(actor, playSfx) by the same reading: the game's own follow, used by the game when livestock is
--     ordered and in the castle planner; IF THE GAME RUNS FASTER THAN 1 IT SETS THE SPEED TO 1; the engine ends the
--     follow by itself when the followed unit is gone or dead; stopping with (nil, false) is always safe.
--   * A tooltip the game lays out with a header and rich text: /Game/UI/Tooltips/BigTooltipGeneric.
--     BigTooltipGeneric_C (HeaderTextBlock, descr_RichTxt; live texts use <h>..</> and <img id="..."/>).
--   * Not readable on a live unit: age (unit.Age is 1 for everybody) and birth day.
--     (The same reading: the game has no ageing of people; no native code touches Age after the unit is made. The
--     day a unit was made is kept in a hidden place of the unit and saved as DaysTotalWhenBorn, for a villager the
--     day the family arrived or the person was added: not reachable from Lua; a read for the framework's native
--     service if it is ever wanted.)
--
-- What this module does now, with nothing proven:
--   * The card shows a person's life journal, which the built-in plugin plugins\journal keeps (it was part of this
--     module until 2026-12-01; PLATFORM.md phase 5): asked through Domesday.ask("journal.person"/"journal.level").
--   * villager_status, villager_card (the card's words for a villager, as text), villager_journal.
--   * Ctrl+K (a keyboard key, the proven kind of key bind): only notes what was under the cursor at the
--     press, so the status can show whether hoverUnit works; it opens or follows nothing until the switches
--     below are on.
-- Everything that would show or move something is a never-run call and sits behind villager_step
-- { step = "..." }, one call per step, logged first. The switches CARD_ENABLED, FOLLOW_ENABLED,
-- VOICE_ENABLED, SAY_ENABLED and CLICK_SOURCE stay off until the lead has run those steps with the player.
--
-- The ladder (after a save; one step per request; watch UE4SS.log, where each step is logged before its call):
--   0. no call: the player hovers a villager (magnifying glass) and presses Ctrl+K; villager_status.evidence
--      .lastKey says whether hoverUnit was set and cursorMode was 2. The player clicks a villager twice:
--      does evidence.lastVoiceResponses change (then the game answers clicks with a voice line)? The player
--      clicks a portrait on a People tab: does the lead's clickDiag hook on setFollowMode record a call?
--   1. card_create, then at once card_add   2. card_header   3. card_body   4. card_place   5. card_hittest
--   6. card_remove                          -> CARD_ENABLED = true (Ctrl+K opens the card)
--   7. follow                               -> FOLLOW_ENABLED = true (Ctrl+K on an open card follows)
--   8. one click source: hook_voice (if 0 showed clicks give voice lines), else hook_lmb { which = 0 } and
--      { which = 1 }, else key_lmb; a click on a villager is then listed in evidence.clicks
--                                           -> CLICK_SOURCE = "voice" / "lmb_hook" / "lmb_key"
--   9. voice -> VOICE_ENABLED   10. say -> SAY_ENABLED

local CONFIG = {
    -- (the life journal is the built-in plugin plugins\journal since 2026-12-01; its settings are its own)
    KEY_ENABLED = true,         -- register Ctrl+<KEY> (a keyboard bind like retinue_skills' Ctrl+M)
    KEY = "K",                   -- Ctrl+K: open the card of the villager under the cursor / follow the one on the card
                                 -- (Ctrl+J is UE4SS's object dumper and Ctrl+H its header dumper: never use those)
    -- the switches; each one only after its steps have been run once with the player (see the ladder below)
    CARD_ENABLED = true,         -- steps card_create, card_add, card_header, card_body, card_place, card_hittest, card_remove
    FOLLOW_ENABLED = true,       -- step follow
    VOICE_ENABLED = false,       -- step voice: the villager answers in the game's own voice when the card opens
    SAY_ENABLED = true,          -- step say: the card's line floats above the villager (the game's feedback text; seen 2026-12-06)
    CLICK_SOURCE = "lmb_key",    -- what opens the card on a click: "none", "voice" (step hook_voice), "lmb_hook"
                                 -- (step hook_lmb), "lmb_key" (step key_lmb). Ctrl+K works without any of them.
    STOP_ENABLED = true,         -- steps banner (shown) and unfollow: while following, the game's own button at the bottom centre;
                                 -- a click on it (or Ctrl+K) stops following. Asked for by the player 2026-11-30.
    CARD_SECONDS = 25,           -- a card closes by itself after this many seconds (not while following its villager)
    CARD_PLACE = "near",         -- "near": beside the villager where it stood when the card opened; "right", "left": at that edge
    CARD_ZORDER = 50,
    SAY_SPEED = 0.035,          -- playback speed: 0.6 ~0.5 s, 0.06 ~1 s, 0.035 longer; 0.02 never shows (the text is removed before it fades in)
    GRIEF_DAYS = 60,             -- a person gone from the household is mourned this many game days
    EVENT_DAYS = 12,             -- a village event is talked about this many game days
    RANK_DAYS = 45,              -- a new rank is talked about this many game days
}
if Bridge.applySettings then Bridge.applySettings("villager", CONFIG) end   -- the player's own values from data/settings.lua

local CARD_CLASS = "/Game/UI/Tooltips/BigTooltipGeneric.BigTooltipGeneric_C"
local PAWN_BP = "/Game/CPP_BP/MyPawnCPP_BP3.MyPawnCPP_BP3_C"
local VOICE_HOOK = PAWN_BP .. ":playVoiceResponse"
local LMB_HOOK = PAWN_BP .. ":InpActEvt_LeftMouseButton_K2Node_InputKeyEvent_"   -- .. 0 or 1 (which is press is not known)
local CURSOR_SPYGLASS = 2
local ROLE_WORD = { [0] = "husband", [1] = "wife", [2] = "son", [3] = "daughter", [4] = "retainer" }
local SEASON = { [0] = "winter", [1] = "spring", [2] = "summer", [3] = "autumn" }

Bridge.G.villager = Bridge.G.villager or {}
local S = Bridge.G.villager          -- plain values only: names, numbers, strings (never a game object)
S.stepLog = S.stepLog or {}
S.proven = S.proven or {}
S.hooks = S.hooks or {}
S.clicks = S.clicks or {}
S.tr = S.tr or {}                    -- table name -> key -> text (or false)
S.tablePath = S.tablePath or {}
S.jobOf = S.jobOf or {}

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function str(v)
    local ok, s = pcall(function() return v:ToString() end)
    return ok and s or nil
end
local function num(v) return tonumber(v) or 0 end
-- Is this object really a building? Asked before reading any building field (Data.bType, artisanJob) of an object
-- the game hands over, such as a task's target: for someone pulling a cart that target may be something else, and
-- a pcall does not catch a crash in native memory (2026-12-01, a click on a cart puller crashed the game).
local function isBuilding(b)
    if not valid(b) then return false end
    local ok, yes = pcall(function()
        local cls = StaticFindObject("/Script/ManorLords.SMBuildingMaster")
        return valid(cls) and b:IsA(cls) == true
    end)
    return ok and yes == true
end
local function log(text) if Bridge.log then Bridge.log("villager: " .. tostring(text)) end end

-- ---------------------------------------------------------------- game tables (paths cached, never objects)
local function tbl(name)
    local p = S.tablePath[name]
    if p then
        local t = StaticFindObject(p)
        if valid(t) then return t end
        S.tablePath[name] = nil
    end
    for _, d in ipairs(FindAllOf("DataTable") or {}) do
        if valid(d) then
            local full = d:GetFullName()
            if full:match("[^.]+$") == name then
                S.tablePath[name] = full:match("^%S+%s+(.+)$")
                return d
            end
        end
    end
    return nil
end
-- the game's own words in the player's language (Domesday.rowText: that language's column, else English); cached per language
-- (named gameWord, not tr: the translation layer's source scan takes the first text of every call of that name for
-- a text of the mod's own to translate, and listed the game's table names as untranslated)
local function gameWord(tableName, key)
    local D = Bridge.Domesday
    local lang = (D and type(D.lang) == "function" and D.lang()) or "en_US"
    local T = S.tr[lang .. "|" .. tableName]
    if not T then T = {}; S.tr[lang .. "|" .. tableName] = T end
    local v = T[key]
    if v == nil then
        v = false
        local t = tbl(tableName)
        if t then
            local ok, s = pcall(function()
                local r = t:FindRow(key)
                if not r then return nil end
                if D and type(D.rowText) == "function" then return D.rowText(r) end
                return r.en_US:ToString()
            end)
            if ok and type(s) == "string" and s ~= "" then v = s end
        end
        T[key] = v
    end
    return v or nil
end
local function buildingName(b)
    if not isBuilding(b) then return nil end
    local bt = num(b.Data.bType)
    return gameWord("DT_Translation_BuildingNames", "buildingID_" .. bt) or ("building " .. bt)
end
local function jobOfType(bt)
    local j = S.jobOf[bt]
    if j == nil then
        j = 0
        local t = tbl("buildingStats")
        if t then pcall(function() local r = t:FindRow(tostring(bt)); if r then j = num(r.job) end end) end
        S.jobOf[bt] = j
    end
    return j
end
-- the trade a family works at: "Farmer" (from the workplace's job, or a plot's artisan job)
local function jobName(work, home)
    if not isBuilding(work) then return nil end
    local job = jobOfType(num(work.Data.bType))
    if job == 0 and valid(home) and work:GetAddress() == home:GetAddress() then
        pcall(function() job = num(work.artisanJob) end)
    end
    if job == 0 then return nil end
    return gameWord("DT_Translation_Jobs", "JobID_" .. job)
end
local function itemName(id) return gameWord("DT_Translation_Items", "ItemId_" .. id) or ("item " .. id) end

-- ---------------------------------------------------------------- the town
local function calendar()
    local tc = FindFirstOf("TemporalComponent")
    if not valid(tc) then return nil end
    local c = { day = num(tc.daysTotal), year = num(tc.Year), season = num(tc.Season), month = num(tc.month),
                raining = num(tc.raining), snowing = num(tc.snowing), storm = tc.enableThunderstorm == true,
                drought = tc.isDrought == true, winter = tc.isWinter == true, temp = nil, hour = nil }
    pcall(function() c.temp = tc.TemperatureCurve:GetFloatValue(tc.day) end)
    pcall(function() local t = tc:getTotalDaysAndHours(); c.hour = (t - math.floor(t)) * 24 end)
    return c
end

-- the player's regions: list of live objects for this call only
local function myRegions()
    local pawn = Bridge.playerPawn and Bridge.playerPawn()
    if not valid(pawn) then return {}, nil end
    local addr = pawn:GetAddress()
    local out = {}
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        if valid(r) then
            local ok, mine = pcall(function() return r.ownerPawn:IsValid() and r.ownerPawn:GetAddress() == addr end)
            if ok and mine and #r.workerFamilies > 0 then out[#out + 1] = r end
        end
    end
    return out, pawn
end
local function regionKey(r) return r:GetFullName():match("[^.:]+$") end

-- where a unit belongs: region, family index (0-based), family struct; nil for someone of no family
local function familyOf(u)
    if not valid(u) then return nil end
    local id = num(u.workerFamilyID)
    local addr = u:GetAddress()
    for _, r in ipairs((myRegions())) do
        local wf = r.workerFamilies
        if id >= 0 and id < #wf then
            local f = wf[id + 1]
            local m = f.familyMembers
            for j = 1, #m do
                if valid(m[j]) and m[j]:GetAddress() == addr then return r, id, f end
            end
        end
    end
    return nil
end

-- a person of the player's town by full name (the only way the module remembers a unit between calls)
local function unitByFullName(full)
    if type(full) ~= "string" then return nil end
    for _, r in ipairs((myRegions())) do
        local wf = r.workerFamilies
        for i = 1, #wf do
            local m = wf[i].familyMembers
            for j = 1, #m do
                local u = m[j]
                if valid(u) and u:GetFullName() == full then return u end
            end
        end
    end
    -- a retainer has no family: look among the retinue
    if Bridge.retinueUnits then
        local ok, list = pcall(Bridge.retinueUnits)
        if ok and type(list) == "table" then
            for _, u in ipairs(list) do if valid(u) and u:GetFullName() == full then return u end end
        end
    end
    return nil
end
local function unitByName(name)
    for _, r in ipairs((myRegions())) do
        local wf = r.workerFamilies
        for i = 1, #wf do
            local m = wf[i].familyMembers
            for j = 1, #m do
                local u = m[j]
                if valid(u) and not u.dead and str(u.DisplayName) == name then return u end
            end
        end
    end
    return nil
end
local function firstVillager()
    for _, r in ipairs((myRegions())) do
        local wf = r.workerFamilies
        for i = 1, #wf do
            local m = wf[i].familyMembers
            for j = 1, #m do if valid(m[j]) and not m[j].dead then return m[j] end end
        end
    end
    return nil
end
-- Is this object really a villager (a unit)? Asked BEFORE any of its fields are read: the object under the cursor
-- can be something else (2026-12-01 the game crashed when the player clicked someone pulling a cart; reading a
-- unit's fields from an object of another class reads the wrong memory). Only the class is looked at here.
local SMUNIT_PATH = "/Script/ManorLords.SMUnit"
local function isUnit(u)
    if not valid(u) then return false end
    local ok, yes = pcall(function()
        local cls = u:GetClass()
        if not valid(cls) then return false end
        if cls:GetFName():ToString() == "VAMP_DefaultUnit_C" then return true end
        local smu = StaticFindObject(SMUNIT_PATH)
        return valid(smu) and u:IsA(smu) == true
    end)
    return ok and yes == true
end
local function isPerson(u)
    if not isUnit(u) then return false end
    local role = num(u.assignedUnitRole)
    return role >= 0 and role <= 4 and not u.dead
end
-- A trace of the last click, written line by line to a small file (closed after every line, so it survives a crash).
local TRACE_FILE = Bridge.data .. "villager_trace.txt"
local function trace(text, fresh)
    if not S.traceOn then return end        -- a crash hunt only: set Bridge.G.villager.traceOn = true from the bridge
    pcall(function()
        local f = io.open(TRACE_FILE, fresh and "w" or "a")
        if f then f:write(os.date("%H:%M:%S "), tostring(text), "\n"); f:close() end
    end)
end

-- ---------------------------------------------------------------- the journal (now a built-in plugin)
-- The life journal moved to the built-in plugin plugins\journal (PLATFORM.md phase 5, 2026-12-01): it keeps
-- data\villager.lua, writes the pages and puts each change on the bus. The card asks it for what it shows.
local EMPTY_LEVEL = { people = {}, fam = {}, village = {}, passes = 0 }
local function journal() local Dm = Bridge.Domesday; return Dm and Dm.has and Dm.has("journal.level") and Dm or nil end
local function level()
    local Dm = journal()
    local L = Dm and Dm.ask("journal.level")
    return type(L) == "table" and L or EMPTY_LEVEL
end
-- the journal page of a live unit, and the level; nil when the person is not in the journal (or it is not running)
local function personOf(u)
    local Dm = journal()
    if not Dm then return nil, EMPTY_LEVEL end
    local p, L = Dm.ask("journal.person", u)
    return p, (type(L) == "table" and L or EMPTY_LEVEL)
end
-- what a family wants now, from its ConsumptionStatus ("2 = fine" is inferred); the card's own reading
local function wants(cs)
    return { food = num(cs.hunger) ~= 2, fuel = num(cs.cold) ~= 2, clothes = num(cs.garments) ~= 2 or num(cs.footwear) ~= 2,
             ill = num(cs.sickness) > 0, hurt = num(cs.injured) > 0 }
end
-- the trade a workplace teaches (mod_workshop_expertise; nil when it is not there)
local function tradeOf(work)
    if not isBuilding(work) or type(Bridge.workplaceRank) ~= "function" then return nil end
    local ok, w = pcall(Bridge.workplaceRank, work)
    return ok and type(w) == "table" and w.trade or nil
end
-- ---------------------------------------------------------------- the card's words
local function hash(s)
    local h = 5381
    for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end
    return h
end
local function pick(list, seed) return list[(hash(seed) % #list) + 1] end
-- the card's own words in the player's language (plugins\villager\lang\<lang>.lua); English with the {names} filled
-- without the layer. Only fixed texts go through it (a text with a name or a number baked in would be listed as
-- one more missing translation each time): names and numbers are given as {placeholders}.
local function T(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "villager"); if ok and type(r) == "string" then return r end end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end
-- A journal line as the card shows it. The journal keeps its lines in English (the editor reads them); the ones
-- with a name in them are taken apart here: { how the stored line looks, the text to translate, what the name is }.
-- (The three lines of an arrival are not here: an arrival is always a page's first line, which the card never shows.)
local JOURNAL_FORMS = {
    { "^The family was set to work: (.+)$", "The family was set to work: {job}", "job" },
    { "^Moved to a new home: (.+)$", "Moved to a new home: {home}", "home" },
    { "^(.+) is gone from the household$", "{name} is gone from the household", "name" },
    { "^(.+) left the household$", "{name} left the household", "name" },
    { "^(.+) died$", "{name} died", "name" },
}
-- ---- words put into a sentence (2026-12-06: the card showed English pieces in every other language)
local function curLang()
    local D = Bridge.Domesday
    return (D and type(D.lang) == "function" and D.lang()) or "en_US"
end
-- A text with its first letter in the other case, for the alphabets the mod's languages write in (Latin with its
-- accents, Cyrillic). A text that opens with anything else (a digit, a tag, Chinese, Japanese, Korean) is unchanged.
local function caseFirst(s, up)
    s = tostring(s or "")
    if s == "" or type(utf8) ~= "table" then return s end
    local ok, cp = pcall(utf8.codepoint, s, 1)
    if not ok or type(cp) ~= "number" then return s end
    local turkish = curLang() == "tr_TR"
    local to = cp
    local function pair(evenIsUpper)
        local isUpper = (cp % 2 == 0) == evenIsUpper
        if up and not isUpper then to = cp - 1 elseif not up and isUpper then to = cp + 1 end
    end
    if up then
        if cp == 0x69 and turkish then to = 0x130
        elseif cp >= 0x61 and cp <= 0x7A then to = cp - 32
        elseif cp == 0x131 then to = 0x49
        elseif cp >= 0xE0 and cp <= 0xFE and cp ~= 0xF7 then to = cp - 32
        elseif cp >= 0x430 and cp <= 0x44F then to = cp - 32
        elseif cp >= 0x450 and cp <= 0x45F then to = cp - 80 end
    else
        if cp == 0x49 and turkish then to = 0x131
        elseif cp >= 0x41 and cp <= 0x5A then to = cp + 32
        elseif cp == 0x130 then to = 0x69
        elseif cp >= 0xC0 and cp <= 0xDE and cp ~= 0xD7 then to = cp + 32
        elseif cp >= 0x410 and cp <= 0x42F then to = cp + 32
        elseif cp >= 0x400 and cp <= 0x40F then to = cp + 80 end
    end
    if to == cp and cp ~= 0x130 and cp ~= 0x131 then
        if (cp >= 0x100 and cp <= 0x137) or (cp >= 0x14A and cp <= 0x177) or (cp >= 0x48A and cp <= 0x4BF) then pair(true)
        elseif (cp >= 0x139 and cp <= 0x148) or (cp >= 0x179 and cp <= 0x17E) then pair(false) end
    end
    if to == cp then return s end
    local okc, first = pcall(utf8.char, to)
    local rest = utf8.offset(s, 2)
    if not okc or not rest then return s end
    return first .. s:sub(rest)
end
-- A word of a dictionary (a rank: "Journeyman") as it stands inside one of the card's sentences: with its capital
-- where it opens the sentence or follows a colon, and in German (a noun keeps its capital); a small letter elsewhere.
local function fitWord(sentence, key, word)
    if curLang() == "de_DE" then return word end
    local text = T(sentence, { [key] = "\1" })
    local at = text:find("\1", 1, true)
    if not at then return word end
    local before = text:sub(1, at - 1):gsub("%s+$", "")
    if before == "" or before:sub(-1) == ":" or before:sub(-3) == "\xEF\xBC\x9A" or before:sub(-1) == ">" then return word end
    return caseFirst(word, false)
end
-- a rank of the workshop expertise mod in the player's language (its own dictionary has the five words)
local RANK_TITLE = { [0] = "Novice", [1] = "Apprentice", [2] = "Journeyman", [3] = "Expert", [4] = "Master" }
local RANK_OF_WORD = { novice = 0, apprentice = 1, journeyman = 2, expert = 3, master = 4 }
local function rankWord(rank)
    local en = RANK_TITLE[math.floor(num(rank))] or RANK_TITLE[0]
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, en, nil, "workshop_expertise"); if ok and type(r) == "string" and r ~= "" then return r end end
    return en
end
-- "Became a journeyman blacksmith": the journal's line of a new rank. English keeps the sentence; every other
-- language gets the rank from the dictionary and the trade in the game's own word, "Neuer Rang: Geselle (Schmied)".
-- rank and job number come with the line since 2026-12-06 (e.k = "rank"); an older line is taken apart.
-- The number of a game's word by its English text ("blacksmith" -> the job id), for journal lines written before
-- the journal kept the number: each table is read once (rows <prefix>0 .. <prefix><last>), names in small letters.
S.byEnglish = S.byEnglish or {}
local function idByEnglish(tableName, prefix, last, word)
    local map = S.byEnglish[tableName]
    if not map then
        local t = tbl(tableName)
        if not t then return nil end
        map = {}
        for i = 0, last do
            pcall(function()
                local r = t:FindRow(prefix .. i)
                if not r then return end
                local en = r.en_US:ToString()
                if type(en) == "string" and en ~= "" and not map[en:lower()] then map[en:lower()] = i end
            end)
        end
        S.byEnglish[tableName] = map
    end
    return map[tostring(word):lower()]
end
local function jobByEnglish(word) return idByEnglish("DT_Translation_Jobs", "JobID_", 60, word) end
local function jobWord(id) return gameWord("DT_Translation_Jobs", "JobID_" .. math.floor(num(id))) end
local function buildingWord(bt) return gameWord("DT_Translation_BuildingNames", "buildingID_" .. math.floor(num(bt))) end
-- The trade or the house a journal line names, in the player's language now. The journal keeps the game's number
-- with the line (e.k = "work": job, bt; e.k = "home": bt; since 2026-12-06); an older line has only the word of
-- the day it was written, which is found again by its English text where it was English.
local function nameNow(e, key, x)
    if type(e) == "table" then
        local w
        if key == "job" and e.k == "work" then
            w = (num(e.job) > 0 and jobWord(e.job)) or (num(e.bt) > 0 and buildingWord(e.bt)) or nil
        elseif key == "home" and e.k == "home" and num(e.bt) > 0 then
            w = buildingWord(e.bt)
        end
        if w then return w end
    end
    if curLang() == "en_US" or (key ~= "job" and key ~= "home") then return x end
    local id = key == "job" and jobByEnglish(x) or nil
    if id then return jobWord(id) or x end
    id = idByEnglish("DT_Translation_BuildingNames", "buildingID_", 200, x)
    if id then return buildingWord(id) or x end
    return x
end
local WIDE_BRACKETS = { zh_CN = true, zh_TW = true, ja_JA = true }
local function rankLine(e)
    local text = tostring(e.t)
    local rank, job = nil, nil
    if e.k == "rank" then
        rank = math.floor(num(e.r))
        if num(e.job) > 0 then job = gameWord("DT_Translation_Jobs", "JobID_" .. math.floor(num(e.job))) end
    else
        -- (the trade was kept as the game's word of that day, in small letters: found again by its English
        -- name where it was English, shown with a capital as it is otherwise)
        local word, tail = text:match("^Became an? (%a+) (.+)$")
        rank = word and RANK_OF_WORD[word]
        if rank and tail ~= "in the trade" then
            local id = jobByEnglish(tail)
            job = id and gameWord("DT_Translation_Jobs", "JobID_" .. id) or caseFirst(tail, true)
        end
    end
    if not rank then return T("Became {what}", { what = text:match("^Became (.+)$") or text }) end
    if curLang() == "en_US" then
        local rn = RANK_TITLE[rank]:lower()
        return T("Became {what}", { what = (rn:match("^[aeiou]") and "an " or "a ") .. rn .. " " .. (job and job:lower() or "in the trade") })
    end
    local inBrackets = ""
    if job then inBrackets = WIDE_BRACKETS[curLang()] and ("\xEF\xBC\x88" .. job .. "\xEF\xBC\x89") or (" (" .. job .. ")") end
    return T("Became {what}", { what = fitWord("Became {what}", "what", rankWord(rank)) .. inBrackets })
end
local function journalWords(text, e)
    text = tostring(text)
    if text:match("^Became ") then return rankLine(type(e) == "table" and e or { t = text }) end
    for _, f in ipairs(JOURNAL_FORMS) do
        local x = text:match(f[1])
        if x then return T(f[2], { [f[3]] = nameNow(e, f[3], x) }) end
    end
    return T(text)
end

-- The game's own subtitles for a voice row (read once per key and kept as text; a table that is not loaded
-- is looked for again only after a minute, because looking up a missing path is slow).
S.voiceTexts = S.voiceTexts or {}
local function voiceSubtitle(key, seed)
    -- the game has these subtitles in English only (its voice tables are DT_Voice_Eco_Eng_*, and no translation
    -- table holds them): in another language the card says the mod's own line, which is translated
    if curLang() ~= "en_US" then return nil end
    local found = S.voiceTexts[key]
    if found == nil or (found.miss and os.time() - found.miss > 60) then
        found = {}
        local any = false
        for _, who in ipairs({ "Liam", "Cydney", "LiamsFriend" }) do
            local t = StaticFindObject("/Game/ManorLords/Audio/Voice/Economy/English/" .. who .. "/DT_Voice_Eco_Eng_" .. who .. ".DT_Voice_Eco_Eng_" .. who)
            if valid(t) then
                any = true
                pcall(function()
                    local r = t:FindRow(key)
                    if not r then return end
                    local arr = r["texts_9_7D4B60864D34769F3C60A59E1A56AE9D"]
                    for i = 1, #arr do local s = arr[i]:ToString(); if s and s ~= "" then found[#found + 1] = s end end
                end)
            end
        end
        if not any then found.miss = os.time() end
        S.voiceTexts[key] = found
    end
    if #found == 0 then return nil end
    return pick(found, seed)
end

local TASK_LINES = {
    [25] = { "Good work takes its time, milord.", "Mind your sleeves near the bench." },
    [4] = { "Heavier every trip, I swear it.", "Where it's needed, that's where it goes." },
    [22] = { "Heavier every trip, I swear it.", "From one store to the next, all day long." },
    [26] = { "Fine wares, fair prices!", "Buy something, milord? No? Ah well." },
    [30] = { "Nothing for my hands just now.", "A moment's rest. It won't last." },
    [19] = { "Nothing for my hands just now.", "Idle hands, milord. Not by my choosing." },
    [53] = { "Home for a bite and a sit.", "Just looking in at home." },
    [13] = { "Supper calls.", "A bowl of pottage, then back to it." },
    [14] = { "My fingers are numb. Home to the fire.", "A moment by the hearth, milord, no more." },
    [10] = { "The field won't wait.", "There's always more field than day." },
    [11] = { "Seed in the ground, God willing.", "Sow thick, my father said, and pray for rain." },
    [12] = { "Another sheaf, another loaf for the winter.", "Reap while the weather holds." },
    [46] = { "The field won't wait.", "There's always more field than day." },
    [3] = { "Another one for the yard.", "The yard never has enough of them." },
    [1] = { "We'll have it standing before the frost.", "Every peg in its place, milord." },
    [29] = { "We'll have it standing before the frost.", "Every peg in its place, milord." },
    [18] = { "Quiet now, you'll scare the game.", "Fresh tracks. Not an hour old." },
    [23] = { "These won't pick themselves.", "A full basket before dusk, with luck." },
    [31] = { "Good herbs here, if you know where to look.", "My mother taught me which ones heal and which ones don't." },
    [27] = { "Dust in my lungs, stone in my hands.", "Hard stone, hard bread." },
    [52] = { "A prayer for the harvest.", "A candle for those we have buried." },
    [41] = { "Come on now, come along." },
}
local SEASON_LINES = {
    [0] = { "Keep the fire fed and pray for spring.", "Cold enough to crack stone.", "The nights are long and the woodpile is short." },
    [1] = { "Spring at last. The ground's soft again.", "Everything's waking up.", "Mud to the ankles, but I'll not complain." },
    [2] = { "Long days. Good for work, hard on the back.", "Warm days, short nights.", "Hay to make while the sun shines, as they say." },
    [3] = { "The days are drawing in.", "Best get the stores full before the snow.", "The geese are flying south. They know something." },
}

-- everything the card shows about a unit, as plain values; nil for something that is not a person
local function cardFacts(u)
    if not isPerson(u) then return nil end
    local c = calendar() or { day = 0, year = 0, season = 2 }
    local F = { name = str(u.DisplayName) or "?", role = num(u.assignedUnitRole), full = u:GetFullName(), voice = num(u.voiceID) }
    F.pronoun = (F.role == 1 or F.role == 3) and "her" or "him"
    local r, id, fam = familyOf(u)
    if r then
        F.region = str(r.regionName)
        local others = {}
        local m = fam.familyMembers
        for j = 1, #m do
            local o = m[j]
            if valid(o) and not o.dead and o:GetAddress() ~= u:GetAddress() then others[#others + 1] = { n = str(o.DisplayName) or "?", r = num(o.assignedUnitRole) } end
        end
        F.family = others
        F.work, F.home = fam.assignedTo, fam.familyHome
        F.wants = wants(fam.ConsumptionStatus)
    end
    trace("card: family read")
    -- (every building handed over by the game is checked to be one before its fields are read: see isBuilding)
    if not isBuilding(F.home) then F.home = nil end
    if not isBuilding(F.work) then F.work = nil end
    if not F.home then local h = u.Home; if isBuilding(h) then F.home = h end end
    F.jobName = jobName(F.work, F.home)
    F.workName = buildingName(F.work)
    F.homeName = buildingName(F.home)
    trace("card: home and work read")
    -- rank in the family's trade
    local trade = tradeOf(F.work)
    if trade and type(Bridge.personRank) == "function" then
        local ok, pr = pcall(Bridge.personRank, u, trade)
        if ok and type(pr) == "table" and pr.known then F.rank = pr end
    end
    trace("card: rank read")
    -- what now
    local tasks = u.Tasks
    F.taskType = #tasks > 0 and num(tasks[1].Type) or -1
    local lab = nil
    pcall(function() lab = u:getTaskLabel():ToString() end)
    F.task = lab and (gameWord("DT_Translation_Tasks", lab) or lab) or nil
    trace("card: task " .. tostring(F.taskType) .. " (" .. tostring(lab) .. ")")
    if F.taskType >= 0 then
        pcall(function() local tb = tasks[1].targetBuilding; if isBuilding(tb) and not (F.home and tb:GetAddress() == F.home:GetAddress()) then F.taskWhere = buildingName(tb) end end)
    end
    trace("card: task target read")
    pcall(function()
        local inv = u.Inventory
        if #inv > 0 and num(inv[1].amt) > 0 then F.carrying = num(inv[1].amt) .. " " .. itemName(num(inv[1].Type)) end
    end)
    trace("card: inventory read")
    -- the journal
    local p, L = personOf(u)
    F.p = p
    if p then
        F.sinceSeason, F.sinceYear = SEASON[num(p.fs)], num(p.fy)      -- (the season's English word, or nil: cardText translates it)
        F.sinceBegan = L and L.began and num(p.first) <= num(L.began)
        local storms, winters = 0, 0
        for _, e in ipairs(L.village) do
            if num(e.d) >= num(p.first) then
                if e.k == "storm" then storms = storms + 1 elseif e.k == "winter" then winters = winters + 1 end
            end
        end
        F.storms, F.winters = storms, winters
        -- mourning: someone of this household who died lately (the journal marks the dead: q.died; one who only
        -- left the household, to marry or to move, is not mourned)
        local prefix = p.rk .. "|" .. p.f .. "|"
        for key, q in pairs(L.people) do
            if type(q) == "table" and q.gone and q.died and key:sub(1, #prefix) == prefix and c.day - num(q.gone) <= CONFIG.GRIEF_DAYS then F.grief = q.n end
        end
        -- the latest village event
        for i = #L.village, 1, -1 do
            local e = L.village[i]
            if e.k == "event" then
                -- (only an event's title is village talk: older journals also kept the events mod's working
                -- notes, "the director would not raise ...", and the hunting party's whole report)
                local t = tostring(e.t)
                local talk = #t <= 90 and not t:match("^[%l%(]") and not t:find(" is home from ", 1, true) and not t:find("could not be", 1, true)
                if talk and c.day - num(e.d) <= CONFIG.EVENT_DAYS then F.event = t end
                break
            end
        end
        if p.rankDay and c.day - num(p.rankDay) <= CONFIG.RANK_DAYS then F.newRank = true end
    end
    F.c = c
    if Bridge.serviceRecordLines and F.role == 4 then
        local ok, lines = pcall(Bridge.serviceRecordLines, u)
        if ok and type(lines) == "table" then F.service = lines end
    end
    trace("card: journal read")
    if Bridge.oxDriverLine then local ok, l = pcall(Bridge.oxDriverLine, u); if ok and type(l) == "string" then F.ox = l end end
    trace("card: facts complete")
    return F
end

-- the one line the villager "says". Two values: the line, and true when it is already in its final words (a line
-- with a name in it, translated here; or the game's own subtitle). Without the second, the line is one of the fixed
-- English lines, which cardText translates (plugins\villager\lang).
local function sayLine(F)
    local c = F.c
    local seed = F.name .. "|" .. num(c.day)
    local w = F.wants or {}
    local sub
    if F.grief then return T(pick({ "I still set a bowl out for {name}.", "It's quiet in the house since {name} went." }, seed), { name = F.grief }), true end
    if w.ill then return pick({ "My head burns. I should be abed, not out here.", "There's sickness in our house, milord." }, seed) end
    if w.hurt then return "Took a bad knock. It'll mend." end
    if not valid(F.home) and F.role <= 3 then
        sub = voiceSubtitle("homeless", seed)
        if sub then return sub, true end
        return "No roof over our heads, milord."
    end
    if w.food then return pick({ "There's been little on the table this week.", "The children ask what's for supper. I've no answer." }, seed) end
    if w.fuel and (c.winter or (c.temp and c.temp < 5)) then return pick({ "The hearth is cold. We need firewood.", "We burn the fence slats now, milord." }, seed) end
    if w.clothes then return pick({ "These rags won't see another winter.", "My shoes are more hole than leather." }, seed) end
    if c.storm then return pick({ "Hear that? The sky's splitting open.", "Pray the lightning finds no roof of ours." }, seed) end
    if c.raining > 0.6 then
        sub = voiceSubtitle("weather_rainy", seed)
        if sub then return sub, true end
        return "Soaked to the bone, and still the work wants doing."
    end
    if c.snowing > 0.3 then
        sub = voiceSubtitle("weather_snowy", seed)
        if sub then return sub, true end
        return "Snow again. Mind the ice on the road."
    end
    if c.drought then return "Not a drop in weeks. The crops are dying on their feet." end
    if F.event then
        -- (the title as it is: lower-casing it broke German nouns and names such as "King's Favor"; a title that
        -- ends in its own full stop, "?" or "!" does not get the sentence's stop as well)
        local ev = tostring(F.event):gsub("%.$", "")
        local said
        if pick({ 1, 2 }, seed) == 1 then said = T("Everyone's still talking about it: {event}.", { event = ev })
        else said = T("You heard? {event}.", { event = ev }) end
        return (said:gsub("([!?])%.$", "%1")), true
    end
    if F.newRank and F.rank then
        return T("They call me {rank} now. Took long enough.", { rank = fitWord("They call me {rank} now. Took long enough.", "rank", rankWord(F.rank.rank)) }), true
    end
    if F.rank and F.rank.rank >= 2 and F.jobName then
        return pick({ "My hands know this work. Ask anyone what it is worth.", "Years at the trade. It shows, doesn't it?" }, seed)
    end
    if F.taskType == 41 then
        sub = voiceSubtitle("leadOx", seed)
        if sub then return sub, true end
        return "Come on now, come along."
    end
    local tl = TASK_LINES[F.taskType]
    if tl then return pick(tl, seed) end
    return pick(SEASON_LINES[c.season] or SEASON_LINES[2], seed)
end

local function relations(F)
    local spouse, kids, parents, sibs = {}, {}, {}, {}
    for _, o in ipairs(F.family or {}) do
        if F.role <= 1 then
            if o.r <= 1 then spouse[#spouse + 1] = o.n else kids[#kids + 1] = o.n end
        else
            if o.r <= 1 then parents[#parents + 1] = o.n else sibs[#sibs + 1] = o.n end
        end
    end
    local parts = {}
    local function join(t)
        if #t <= 1 then return t[1] or "" end
        return T("{list} and {last}", { list = table.concat(t, ", ", 1, #t - 1), last = t[#t] })
    end
    local function add(text) parts[#parts + 1] = text end
    if #spouse > 0 then
        local a = { names = join(spouse) }
        if F.role == 0 then add(T("Husband of <h>{names}</>", a)) else add(T("Wife of <h>{names}</>", a)) end
    end
    if #kids > 0 then
        local a = { names = join(kids) }
        if F.role == 0 then add(T("father of {names}", a)) elseif F.role == 1 then add(T("mother of {names}", a)) else add(T("parent of {names}", a)) end
    end
    if #parents > 0 then
        local a = { names = join(parents) }
        if F.role == 2 then add(T("Son of <h>{names}</>", a)) else add(T("Daughter of <h>{names}</>", a)) end
    end
    if #sibs > 0 then
        local a = { names = join(sibs) }
        if F.role == 3 then add(T("sister of {names}", a)) else add(T("brother of {names}", a)) end
    end
    if #parts == 0 then
        if F.role == 0 then return T("A man living alone") end
        if F.role == 1 then return T("A woman living alone") end
        if F.role == 2 then return T("A young man living alone") end
        if F.role == 3 then return T("A young woman living alone") end
        return nil
    end
    return caseFirst(table.concat(parts, ", "), true)
end

-- the card: header and rich-text body
local function cardText(F)
    local L = {}
    local rel = relations(F)
    if rel then L[#L + 1] = rel end
    local DOT = "  \xC2\xB7  "
    if F.role == 4 then L[#L + 1] = T("A <h>retainer</> of your household") end
    if F.jobName or F.workName then
        local line
        if F.jobName and F.workName then line = T("<h>{job}</> at the {place}", { job = F.jobName, place = F.workName })
        elseif F.jobName then line = "<h>" .. F.jobName .. "</>"
        else line = T("Works at the {place}", { place = F.workName }) end
        if F.rank then
            -- (the two numbers are expertise points: what he or she has, and what the next rank takes)
            line = line .. DOT .. T("{rank}, expertise {n} of {goal}", { rank = fitWord("{rank}, expertise {n} of {goal}", "rank", rankWord(F.rank.rank)), n = num(F.rank.shown), goal = num(F.rank.goal) })
        end
        L[#L + 1] = line
    elseif F.role <= 3 then
        L[#L + 1] = T("No work assigned")
    end
    if F.ox then L[#L + 1] = F.ox end
    if F.homeName then
        if F.region then L[#L + 1] = T("Home: {home}, {region}", { home = F.homeName, region = F.region })
        else L[#L + 1] = T("Home: {home}", { home = F.homeName }) end
    end
    if F.task then
        L[#L + 1] = T("Now: <h>{task}</>", { task = F.task }) .. (F.taskWhere and (" (" .. F.taskWhere .. ")") or "")
            .. (F.carrying and T(", carrying {what}", { what = F.carrying }) or "")
    end
    if F.wants then
        local short = {}
        if F.wants.food then short[#short + 1] = T("food") end
        if F.wants.fuel then short[#short + 1] = T("firewood") end
        if F.wants.clothes then short[#short + 1] = T("clothes") end
        local ill = (F.wants.ill and (DOT .. T("<h>sickness at home</>")) or "") .. (F.wants.hurt and (DOT .. T("<h>hurt</>")) or "")
        if #short == 0 then L[#L + 1] = T("Food, firewood and clothes: enough") .. ill
        else L[#L + 1] = T("Short of <h>{list}</>", { list = table.concat(short, ", ") }) .. ill end
    end
    if F.p then
        local a = { season = F.sinceSeason and T(F.sinceSeason) or "?", year = num(F.sinceYear) }
        local s
        if F.sinceBegan then s = T("Known since the {season} of year {year}", a) else s = T("In the village since the {season} of year {year}", a) end
        if num(F.storms) == 1 then s = s .. DOT .. T("1 storm weathered")
        elseif num(F.storms) > 1 then s = s .. DOT .. T("{n} storms weathered", { n = F.storms }) end
        if num(F.winters) == 1 then s = s .. DOT .. T("1 winter")
        elseif num(F.winters) > 1 then s = s .. DOT .. T("{n} winters", { n = F.winters }) end
        L[#L + 1] = s
        -- the life story: the two latest lines of his or her journal, with how long ago (the first line is the
        -- arrival, which "In the village since" already tells)
        local j = type(F.p.j) == "table" and F.p.j or {}
        if #j > 1 then
            local lately = {}
            for i = math.max(2, #j - 1), #j do
                local e = j[i]
                if type(e) == "table" and e.t then
                    local ago = num(F.c and F.c.day) - num(e.d)
                    local when
                    if ago <= 0 then when = T("today") else when = T("days ago: {n}", { n = ago }) end
                    lately[#lately + 1] = journalWords(e.t, e) .. " (" .. when .. ")"
                end
            end
            if #lately > 0 then L[#L + 1] = T("Lately: {what}", { what = table.concat(lately, "; ") }) end
        end
    end
    for _, sl in ipairs(F.service or {}) do L[#L + 1] = tostring(sl) end
    -- what he or she has been doing while followed
    if S.diary and S.diary.full == F.full and #S.diary.list > 0 then
        local d = {}
        for i = math.max(1, #S.diary.list - 3), #S.diary.list do d[#d + 1] = S.diary.list[i] end
        L[#L + 1] = T("Today: {list}", { list = table.concat(d, ", ") })
    end
    L[#L + 1] = ""
    local say, final = sayLine(F)
    if not final then say = T(say) end
    L[#L + 1] = "<h>\"" .. say .. "\"</>"
    return F.name, table.concat(L, "\n")       -- (the "Ctrl+K: follow" hint is gone: a click follows; the player asked, 2026-12-01)
end

-- ---------------------------------------------------------------- the card widget (each call: one step)
local function lib() return StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary") end
local function findCard()
    if not S.cardName then return nil end
    for _, w in ipairs(FindAllOf("BigTooltipGeneric_C") or {}) do
        if valid(w) and w:GetFullName() == S.cardName then return w end
    end
    return nil
end
-- ---- the "stop following" button: the game's own dialog button (menuButton_C, the Yes/No of its save-rename
-- window), at the bottom centre while following. The player asked for a real button there (2026-12-01): the first
-- version reused the card's tooltip box at the top and looked like a second card.
local BUTTON_CLASS = "/Game/UI/Common/menuButton.menuButton_C"
local function findBanner()
    if not S.bannerName then return nil end
    for _, w in ipairs(FindAllOf("menuButton_C") or {}) do
        if valid(w) and w:GetFullName() == S.bannerName then return w end
    end
    return nil
end
local function bannerShow(name)
    local w = findBanner()
    if not w then
        local cls, l, pc = StaticFindObject(BUTTON_CLASS), lib(), FindFirstOf("PlayerController")
        if not (valid(cls) and valid(l) and valid(pc)) then return false end
        w = l:Create(pc, cls, pc)
        if not valid(w) then return false end
        S.bannerName = w:GetFullName()
        w:AddToViewport(CONFIG.CARD_ZORDER + 1)    -- (a real button: it takes the click, so the click does not also land in the world)
    end
    -- the label is set after the button is on screen (building it fills it from its own text key)
    -- (with the key that also stops the follow, when it is registered: onKey)
    local label
    if S.keyRegistered and CONFIG.STOP_ENABLED then label = T("Stop following {name} ({key})", { name = tostring(name), key = S.keyRegistered })
    else label = T("Stop following {name}", { name = tostring(name) }) end
    pcall(function() w.TextBlock:SetText(FText(label)) end)
    -- pinned to its own size, centred near the bottom of the screen; the rectangle is kept in pixels for the click test
    local wl, pc = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary"), FindFirstOf("PlayerController")
    if not (valid(wl) and valid(pc)) then return true end
    local size, scale = wl:GetViewportSize(pc), num(wl:GetViewportScale(pc))
    if scale <= 0 then scale = 1 end
    local ds = w:GetDesiredSize()
    local sx, sy = num(ds and ds.X), num(ds and ds.Y)
    if sx <= 0 or sy <= 0 then sx, sy = 520, 46 end
    w:SetAnchorsInViewport({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 0, Y = 0 } })
    w:SetDesiredSizeInViewport({ X = sx, Y = sy })
    local px, py = (num(size.X) - sx * scale) / 2, num(size.Y) * 0.80
    w:SetPositionInViewport({ X = px, Y = py }, true)
    S.bannerRect = { x = px, y = py, w = sx * scale, h = sy * scale }
    return true
end
local function bannerHide()
    local w = findBanner()
    if w then pcall(function() w:RemoveFromParent() end) end
    S.bannerName, S.bannerRect = nil, nil
end
-- is the mouse on the banner? (pixels, the same space the banner was placed in)
local function mouseOnBanner()
    local r = S.bannerRect
    if not r then return false end
    local wl, pc = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary"), FindFirstOf("PlayerController")
    if not (valid(wl) and valid(pc)) then return false end
    local ok, m = pcall(function() return wl:GetMousePositionOnViewport(pc) end)
    if not ok or not m then return false end
    local scale = num(wl:GetViewportScale(pc)); if scale <= 0 then scale = 1 end
    local mx, my = num(m.X) * scale, num(m.Y) * scale    -- (the library gives the position without the screen's scaling)
    S.lastMouse = math.floor(mx) .. ", " .. math.floor(my)
    return mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h
end

local function cardPosition(w, u)
    local wl = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
    local pc = FindFirstOf("PlayerController")
    if not (valid(wl) and valid(pc)) then return nil end
    local size = wl:GetViewportSize(pc)
    local scale = num(wl:GetViewportScale(pc))
    if scale <= 0 then scale = 1 end
    local vw, vh = num(size.X), num(size.Y)
    -- (a widget that has not been laid out yet has a desired size of 0 x 0: guess, and place again next tick)
    local ds = valid(w) and w:GetDesiredSize() or nil
    local guessed = not ds or num(ds.X) <= 0 or num(ds.Y) <= 0
    if guessed then ds = { X = 460, Y = 300 } end
    S.placeGuessed = guessed
    local cw, ch = math.max(200, num(ds.X)) * scale, math.max(120, num(ds.Y)) * scale
    local margin = 24 * scale
    local place = S.placeRight and "right" or CONFIG.CARD_PLACE
    if place == "near" and valid(u) then
        local out = {}
        local ok = pcall(function() return pc:ProjectWorldLocationToScreen(u.realPos, out, false) end)
        if ok and out.X then
            local x = num(out.X) + 60 * scale
            if x + cw > vw - margin then x = num(out.X) - 60 * scale - cw end
            local y = num(out.Y) - ch / 2
            x = math.max(margin, math.min(vw - cw - margin, x))
            y = math.max(margin + 80 * scale, math.min(vh - ch - margin - 160 * scale, y))
            return { X = x, Y = y }
        end
        place = "right"
    end
    local y = math.floor(vh * 0.22)
    if place == "left" then return { X = margin, Y = y } end
    return { X = vw - cw - margin, Y = y }
end

local STEP = {}
-- The steps, in the order the lead should run them. Each does exactly one game call that has never been made.
STEP.card_create = function(u)
    local cls, l, pc = StaticFindObject(CARD_CLASS), lib(), FindFirstOf("PlayerController")
    if not (valid(cls) and valid(l) and valid(pc)) then return false, "class, library or controller missing" end
    log("step card_create: WidgetBlueprintLibrary:Create(pc, BigTooltipGeneric_C, pc)")
    local w = l:Create(pc, cls, pc)
    if not valid(w) then return false, "Create gave nothing" end
    S.cardName = w:GetFullName()
    return true, S.cardName .. " (run card_add within a few seconds, before the engine collects it)"
end
STEP.card_add = function(u)
    local w = findCard()
    if not w then return false, "no card: run card_create first" end
    log("step card_add: AddToViewport(" .. CONFIG.CARD_ZORDER .. ")")
    w:AddToViewport(CONFIG.CARD_ZORDER)
    return true, "in viewport: " .. tostring(w:IsInViewport())
end
STEP.card_header = function(u)
    local w = findCard()
    if not w then return false, "no card" end
    local F = cardFacts(u)
    if not F then return false, "no villager to describe" end
    local h = cardText(F)
    log("step card_header: HeaderTextBlock:SetText(\"" .. h .. "\")")
    w.HeaderTextBlock:SetText(FText(h))
    return true, h
end
STEP.card_body = function(u)
    local w = findCard()
    if not w then return false, "no card" end
    local F = cardFacts(u)
    if not F then return false, "no villager to describe" end
    local _, b = cardText(F)
    log("step card_body: descr_RichTxt:SetText(" .. #b .. " characters)")
    w.descr_RichTxt:SetText(FText(b))
    S.cardUnit = F.full
    return true, b
end
STEP.card_place = function(u)
    local w = findCard()
    if not w then return false, "no card" end
    local pos = cardPosition(w, u)
    if not pos then return false, "no viewport" end
    -- A widget added to the screen is stretched over the whole screen unless its anchors are pinned and its size
    -- set (seen 2026-11-30: the first card filled the screen). Pinned to the top left, at its own size.
    local ds = w:GetDesiredSize()
    local sx, sy = num(ds and ds.X), num(ds and ds.Y)
    if sx <= 0 or sy <= 0 then sx, sy = 460, 320 end
    w:SetAnchorsInViewport({ Minimum = { X = 0, Y = 0 }, Maximum = { X = 0, Y = 0 } })
    w:SetDesiredSizeInViewport({ X = sx, Y = sy })
    log("step card_place: SetPositionInViewport(" .. math.floor(pos.X) .. ", " .. math.floor(pos.Y) .. ", true), size " .. math.floor(sx) .. " x " .. math.floor(sy))
    w:SetPositionInViewport({ X = pos.X, Y = pos.Y }, true)
    return true, math.floor(pos.X) .. ", " .. math.floor(pos.Y)
end
STEP.card_hittest = function(u)
    local w = findCard()
    if not w then return false, "no card" end
    log("step card_hittest: SetVisibility(3) (HitTestInvisible: the card never takes a click)")
    w:SetVisibility(3)
    return true, "visibility " .. tostring(w:GetVisibility())
end
STEP.card_remove = function(u)
    local w = findCard()
    if not w then S.cardName = nil; return false, "no card" end
    log("step card_remove: RemoveFromParent()")
    w:RemoveFromParent()
    S.cardName, S.cardUnit = nil, nil
    return true, "removed"
end
STEP.follow = function(u)
    local pawn = Bridge.playerPawn()
    if not (valid(pawn) and isPerson(u)) then return false, "no pawn or no villager" end
    log("step follow: pawn:setFollowMode(" .. tostring(str(u.DisplayName)) .. ", true)")
    pawn:setFollowMode(u, true)
    return true, "followMode " .. tostring(pawn.followMode) .. ", following " .. tostring(isUnit(pawn.following) and str(pawn.following.DisplayName) or "nobody")
end
-- never run before 2026-11-30: the game's follow given nobody (how vanilla ends follow is by moving the camera)
STEP.unfollow = function()
    local pawn = Bridge.playerPawn()
    if not valid(pawn) then return false, "no pawn" end
    log("step unfollow: pawn:setFollowMode(nil, false)")
    pawn:setFollowMode(nil, false)
    local f = pawn.following
    return true, "followMode " .. tostring(pawn.followMode) .. ", following " .. (isUnit(f) and str(f.DisplayName) or "nobody")
end
-- the banner on its own, to look at (made the same way as the card, which is proven)
STEP.banner = function(u)
    local F = u and cardFacts(u) or nil
    local ok = bannerShow(F and F.name or "a villager")
    return ok, ok and ("banner at " .. Bridge.json(S.bannerRect or {})) or "could not make the banner"
end
STEP.banner_hide = function() bannerHide(); return true, "hidden" end
STEP.voice = function(u)
    local pawn = Bridge.playerPawn()
    if not (valid(pawn) and isPerson(u)) then return false, "no pawn or no villager" end
    log("step voice: pawn:pickVoiceResponse(" .. tostring(str(u.DisplayName)) .. ", false)")
    S.ownVoiceAt = os.time()              -- the voice hook must not take our own call for a click
    pawn:pickVoiceResponse(u, false)
    local arr, out = pawn.lastVoiceResponses, {}
    for i = 1, #arr do out[#out + 1] = arr[i]:ToString() end
    return true, "lastVoiceResponses: " .. table.concat(out, ", ")
end
-- pickVoiceResponse only chooses a row (heard nothing, 2026-12-06); this plays one in the villager's own voice
STEP.voice_play = function(u, args)
    local pawn = Bridge.playerPawn()
    if not (valid(pawn) and isPerson(u)) then return false, "no pawn or no villager" end
    local key = type(args) == "table" and type(args.key) == "string" and args.key or nil
    if not key then
        local arr = pawn.lastVoiceResponses
        if #arr > 0 then key = arr[#arr]:ToString() end
    end
    if not key or key == "None" then key = "genericLines" end
    local vid = math.floor(num(u.voiceID))
    log("step voice_play: pawn:playVoiceResponse(" .. key .. ", " .. vid .. ", " .. tostring(str(u.DisplayName)) .. ")")
    S.ownVoiceAt = os.time()
    pawn:playVoiceResponse(FName(key), vid, u)
    return true, key .. " in voice " .. vid
end
STEP.say = function(u)
    local pawn = Bridge.playerPawn()
    local F = cardFacts(u)
    if not (valid(pawn) and F) then return false, "no pawn or no villager" end
    local line, final = sayLine(F)
    if not final then line = T(line) end
    local p = u.realPos
    -- playFeedbackText (FString) ran without error but drew nothing; the BP's playFeedbackTextFunction
    -- (FText, FVector, double) was seen on screen on 2026-12-06
    log("step say: pawn:playFeedbackTextFunction(\"" .. line .. "\", above " .. F.name .. ", " .. CONFIG.SAY_SPEED .. ")")
    pawn:playFeedbackTextFunction(FText(line), { X = p.X, Y = p.Y, Z = p.Z + 220 }, CONFIG.SAY_SPEED)
    return true, line
end

-- what a click (or Ctrl+K) does once the switches are on; runs on the game thread
local function noteClick(source, full, cursor)
    S.clicks[#S.clicks + 1] = { t = os.time(), src = source, unit = full or "none", cursor = cursor }
    while #S.clicks > 8 do table.remove(S.clicks, 1) end
end
-- The game measures a box only after its new text has been laid out, so a box sized at once is too small and its
-- text is cut off (seen 2026-12-01 on both the card and the banner). A quarter of a second later: measure again,
-- and set size and place from the real size.
local function refitSoon(full, right)
    Bridge.after(250, function()                                      -- on the game thread (no timer thread)
        local u = full and unitByFullName(full) or nil
        if u and findCard() then
            S.placeRight = right
            pcall(STEP.card_place, u)
            S.placeRight = nil
        end
        if S.bannerName and S.card then pcall(bannerShow, S.card.name) end
    end)
end
local function cardOpen(u)
    if not CONFIG.CARD_ENABLED then return false, "CARD_ENABLED is off" end
    local F = cardFacts(u)
    if not F then return false, "not a villager" end
    local w = findCard()
    if not w then
        local ok, msg = STEP.card_create(u)
        if not ok then return false, msg end
        STEP.card_add(u)
        STEP.card_hittest(u)
    end
    STEP.card_header(u)
    STEP.card_body(u)
    STEP.card_place(u)
    S.card = { full = F.full, name = F.name, opened = os.time(), lastBody = nil }
    refitSoon(F.full, S.placeRight)
    if CONFIG.VOICE_ENABLED then pcall(STEP.voice, u) end
    if CONFIG.SAY_ENABLED then pcall(STEP.say, u) end
    return true, F.name
end
local function cardClose()
    if findCard() then pcall(STEP.card_remove) end
    bannerHide()
    S.card, S.diary = nil, nil
end
-- stop following (the banner's click, or Ctrl+K while following)
local function stopFollow()
    local ok = pcall(STEP.unfollow)
    cardClose()                 -- the card goes with the follow (the player asked, 2026-12-01); cardClose also takes the button away
    return ok
end
local OX_TASKS_BY_HOVER = { [40] = true, [41] = true }   -- leading an ox (task 41 seen on all 8 drivers 2026-12-01)
local function hovered()
    local pawn = Bridge.playerPawn()
    if not valid(pawn) then return nil, -1 end
    local cursor = num(pawn.cursorMode)
    local hu = pawn.hoverUnit
    local cls = "nothing"
    pcall(function() if valid(hu) then cls = hu:GetClass():GetFName():ToString() end end)
    trace("under the cursor: " .. cls .. ", cursor mode " .. cursor)
    if isPerson(hu) then return hu, cursor end
    -- an ox under the cursor (seen 2026-12-01: a click on an ox driver gave VAMP_Ox_C): the villager leading it,
    -- found as the ox driver standing nearest to that ox (the ox is checked to be a unit before its position is read)
    if cls == "VAMP_Ox_C" and isUnit(hu) then
        local okp, op = pcall(function() local p = hu.realPos; return { X = num(p.X), Y = num(p.Y) } end)
        if okp and op then
            local best, bd = nil, 1500 * 1500
            for _, r in ipairs((myRegions())) do
                local wf = r.workerFamilies
                for i = 1, #wf do
                    local mem = wf[i].familyMembers
                    for j = 1, #mem do
                        local u = mem[j]
                        if isPerson(u) then
                            pcall(function()
                                local t = u.Tasks
                                if #t == 0 or not OX_TASKS_BY_HOVER[math.floor(num(t[1].Type))] then return end
                                local p = u.realPos
                                local d = (num(p.X) - op.X) ^ 2 + (num(p.Y) - op.Y) ^ 2
                                if d < bd then best, bd = u, d end
                            end)
                        end
                    end
                end
            end
            if best then trace("the ox's driver: " .. tostring(str(best.DisplayName))); return best, CURSOR_SPYGLASS end
        end
    end
    return nil, cursor
end
-- Someone leading an ox: the game puts nobody under the cursor for them (seen 2026-12-01: "nothing, cursor mode 0"
-- on a click on an ox driver). So the drivers alone are projected onto the screen and the one nearest the mouse,
-- within a short reach, is taken. Only calls the card already uses (projection, mouse position, family lists).
local OX_TASKS = { [40] = true, [41] = true }
local function oxDriverNearMouse()
    local wl, pc = StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary"), FindFirstOf("PlayerController")
    if not (valid(wl) and valid(pc)) then return nil end
    local ok, m = pcall(function() return wl:GetMousePositionOnViewport(pc) end)
    if not ok or not m then return nil end
    local scale = num(wl:GetViewportScale(pc)); if scale <= 0 then scale = 1 end
    local mx, my = num(m.X) * scale, num(m.Y) * scale
    local reach = 70 * scale
    local best, bd = nil, reach * reach
    for _, r in ipairs((myRegions())) do
        local wf = r.workerFamilies
        for i = 1, #wf do
            local mem = wf[i].familyMembers
            for j = 1, #mem do
                local u = mem[j]
                if isPerson(u) then
                    pcall(function()
                        local t = u.Tasks
                        if #t == 0 or not OX_TASKS[math.floor(num(t[1].Type))] then return end
                        local out = {}
                        pc:ProjectWorldLocationToScreen(u.realPos, out, false)
                        if out.X then
                            local d = (num(out.X) - mx) ^ 2 + (num(out.Y) - my) ^ 2
                            if d < bd then best, bd = u, d end
                        end
                    end)
                end
            end
        end
    end
    return best
end
-- Other features may listen to a left click in the world (2026-12-01: the camp of a travelling company):
--   Bridge.worldClick.<feature> = function() ... return true when the click was its own end
-- A listener runs on the game thread, before this module reads anything, and never for a click on this module's
-- own "stop following" button. It must return at once when its feature is off, and it must check the class of
-- any object before reading its fields (see BRIDGE_GUIDE, crash safety). The first listener that returns true
-- takes the click: the villager card then does nothing with it. Listeners are called in the order of their names.
Bridge.worldClick = Bridge.worldClick or {}
local function worldClickTaken()
    local list = Bridge.worldClick
    if type(list) ~= "table" or next(list) == nil then return false end
    local names = {}
    for n, fn in pairs(list) do if type(fn) == "function" then names[#names + 1] = tostring(n) end end
    table.sort(names)
    for _, n in ipairs(names) do
        local ok, taken = pcall(list[n])
        if not ok then S.lastError = "world click listener " .. n .. ": " .. tostring(taken)
        elseif taken == true then S.clickTakenBy = { t = os.time(), by = n }; return true end
    end
    return false
end
-- a click from one of the click sources (unit: the villager clicked, or nil for "whatever is hovered now")
local function onClick(source, u)
    -- the other features' listeners first (the left-mouse key bind is shared; see worldClickTaken above), unless the
    -- click is on our own "stop following" button
    if source == "lmb_key" and not S.viaCore then              -- (through the core, the others had their turn already)
        local onOwnButton = CONFIG.STOP_ENABLED and CONFIG.CARD_ENABLED and CONFIG.CLICK_SOURCE == source and S.bannerRect and mouseOnBanner()
        if not onOwnButton and worldClickTaken() then return end
    end
    -- a click on the "stop following" banner (checked by the mouse position: the banner itself lets clicks through)
    -- (switched off, or another click source chosen: nothing is read at all. A registered click listener cannot be
    -- taken back, and it used to look under the cursor on every click even with the card off.)
    if CONFIG.CLICK_SOURCE ~= source or not CONFIG.CARD_ENABLED then return end
    if CONFIG.STOP_ENABLED and source == "lmb_key" and S.bannerRect and mouseOnBanner() then stopFollow(); return end
    trace("click from " .. tostring(source), true)
    local cursor
    if not u then u, cursor = hovered() end
    if not u and source == "lmb_key" then
        u = oxDriverNearMouse()
        if u then cursor = CURSOR_SPYGLASS; trace("an ox driver near the mouse") end
    end
    trace(u and ("a villager: " .. tostring(str(u.DisplayName))) or "no villager")
    noteClick(source, valid(u) and u:GetFullName() or nil, cursor)
    if source == "voice" then
        -- our own voice step, or a second line from the same villager: never reopen (that would loop)
        if S.ownVoiceAt and os.time() - S.ownVoiceAt <= 2 then return end
        if u and S.card and S.card.full == u:GetFullName() then return end
    end
    -- A mouse click counts only while the magnifying glass shows (cursor mode 2, Spyglass): the villager is the
    -- one under the cursor at that moment. (The voice line used before came a moment late and was sometimes
    -- another villager's: seen 2026-11-30.)
    if source == "lmb_key" and cursor ~= 2 then u = nil end
    if u then
        if CONFIG.FOLLOW_ENABLED then
            S.placeRight = true                      -- the camera is about to centre on the villager: the card goes to the side
            trace("follow")
            pcall(STEP.follow, u)
        end
        trace("card")
        local ok = cardOpen(u)
        trace("card done: " .. tostring(ok))
        S.placeRight = nil
        if ok and S.card and CONFIG.FOLLOW_ENABLED then S.card.followed = true end
    elseif S.card then
        local pawn = Bridge.playerPawn()
        local following = valid(pawn) and pawn.followMode
        if not following then cardClose() end
    end
end
-- On the platform the core owns the world click (Domesday.onWorldClick): the card's "stop following" button is
-- offered every click first (priority 100), other features next (the companies' camp, 50), the card last (0).
if Bridge.Domesday and Bridge.Domesday.onWorldClick and CONFIG.CLICK_SOURCE == "lmb_key" then
    Bridge.Domesday.onWorldClick("villager.button", function()
        if not (CONFIG.STOP_ENABLED and CONFIG.CARD_ENABLED and S.bannerRect) then return false end
        if Bridge.featureOn and not Bridge.featureOn("villager") then return false end
        if not mouseOnBanner() then return false end
        stopFollow()
        return true
    end, 100)
    Bridge.Domesday.onWorldClick("villager", function()
        if not CONFIG.CARD_ENABLED then return false end
        if Bridge.featureOn and not Bridge.featureOn("villager") then return false end
        S.viaCore = true
        local ok, e = pcall(onClick, "lmb_key", nil)
        S.viaCore = nil
        if not ok then error(e, 0) end
        return true
    end, 0)
end
-- Ctrl+K: open the card of the hovered villager; with a card open on nobody else hovered, follow its villager
local function onKey()
    if CONFIG.STOP_ENABLED then
        local pawn = Bridge.playerPawn()
        if valid(pawn) and pawn.followMode == true then stopFollow(); return end
    end
    local u, cursor = hovered()
    S.lastKey = { t = os.time(), hover = valid(u) and str(u.DisplayName) or "nothing", cursor = cursor }
    if u and (not S.card or S.card.full ~= u:GetFullName()) then
        if CONFIG.CARD_ENABLED then cardOpen(u) end
        return
    end
    if S.card and CONFIG.FOLLOW_ENABLED then
        local cu = unitByFullName(S.card.full)
        if cu then pcall(STEP.follow, cu); S.card.followed = true end
    end
end

-- ---------------------------------------------------------------- hooks and keys (each registered once per game run)
-- Key-bind callbacks run off the game thread. Since 2026-12-01 they only add one to a counter (a number in a table
-- that already has the key: nothing is allocated off the game thread); the game thread picks the press up within a
-- frame (the platform's frame service) and does the work. Before, every left click built a closure on UE4SS's
-- thread for ExecuteInGameThread: Lua on two threads, the suspect of five crashes that day.
Bridge.G.villagerInput = Bridge.G.villagerInput or { clicks = 0, clicksDone = 0, keys = 0, keysDone = 0 }
local INPUT = Bridge.G.villagerInput
local function pumpInput()
    if INPUT.clicks == INPUT.clicksDone and INPUT.keys == INPUT.keysDone then return end
    local clicks, keys = INPUT.clicks ~= INPUT.clicksDone, INPUT.keys ~= INPUT.keysDone
    INPUT.clicksDone, INPUT.keysDone = INPUT.clicks, INPUT.keys
    -- (the core's own click bind carries clicks once it exists: this module's older bind, from before, is ignored)
    if clicks and Bridge.Domesday and Bridge.Domesday.clickBound and Bridge.Domesday.clickBound() then clicks = false end
    if Bridge.featureOn and not Bridge.featureOn("villager") then return end
    local m = Bridge.mods and Bridge.mods.villager
    if not m then return end
    if keys and m.onKey then pcall(m.onKey) end
    if clicks and m.onClick then pcall(m.onClick, "lmb_key", nil) end
end
if Bridge.Domesday and Bridge.Domesday.onFrame then Bridge.Domesday.onFrame("villager.input", pumpInput) end
local function registerKey()
    if S.keyRegistered or not CONFIG.KEY_ENABLED then return end
    local ok, e = pcall(function()
        if type(RegisterKeyBind) ~= "function" or type(Key) ~= "table" or type(ModifierKey) ~= "table" then error("no key support") end
        local k = Key[CONFIG.KEY]
        if k == nil then error("unknown key " .. tostring(CONFIG.KEY)) end
        if type(IsKeyBindRegistered) == "function" and IsKeyBindRegistered(k, { ModifierKey.CONTROL }) then
            error("Ctrl+" .. CONFIG.KEY .. " is already used by another mod (Ctrl+J and Ctrl+H belong to UE4SS)")
        end
        local inp = INPUT
        if Bridge.Domesday and Bridge.Domesday.onFrame then
            RegisterKeyBind(k, { ModifierKey.CONTROL }, function() inp.keys = inp.keys + 1 end)   -- off the game thread: count only
        else
            RegisterKeyBind(k, { ModifierKey.CONTROL }, function()
                ExecuteInGameThread(function()
                    pcall(function()
                        if Bridge.featureOn and not Bridge.featureOn("villager") then return end
                        local m = Bridge.mods and Bridge.mods.villager
                        if m and m.onKey then m.onKey() end
                    end)
                end)
            end)
        end
    end)
    if ok then S.keyRegistered = "Ctrl+" .. CONFIG.KEY else S.keyNote = tostring(e) end
end

STEP.hook_voice = function()
    if S.hooks.voice then return false, "already registered this run" end
    if not valid(StaticFindObject(VOICE_HOOK)) then return false, "function not loaded" end
    log("step hook_voice: RegisterHook(" .. VOICE_HOOK .. ") (listen only)")
    RegisterHook(VOICE_HOOK, function(self, key, voice, unit)
        pcall(function()
            if Bridge.featureOn and not Bridge.featureOn("villager") then return end
            local k = key:get():ToString()
            local u = unit:get()
            local full = valid(u) and u:GetFullName() or nil
            S.voiceSeen = { t = os.time(), key = k, unit = full or "none" }
            if full then
                ExecuteInGameThread(function()
                    pcall(function()
                        local m = Bridge.mods and Bridge.mods.villager
                        if m and m.onClickFull then m.onClickFull("voice", full) end
                    end)
                end)
            end
        end)
    end)
    S.hooks.voice = true
    return true, "registered"
end
STEP.hook_lmb = function(u, args)
    local which = tostring(args and args.which or "0")
    if which ~= "0" and which ~= "1" then return false, "which = 0 or 1" end
    if S.hooks["lmb" .. which] then return false, "already registered this run" end
    local path = LMB_HOOK .. which
    if not valid(StaticFindObject(path)) then return false, "function not loaded" end
    log("step hook_lmb: RegisterHook(" .. path .. ") (listen only)")
    RegisterHook(path, function(self)
        pcall(function()
            if Bridge.featureOn and not Bridge.featureOn("villager") then return end
            S.lmbSeen = { t = os.time(), which = which }
            ExecuteInGameThread(function()
                pcall(function()
                    local m = Bridge.mods and Bridge.mods.villager
                    if m and m.onClick then m.onClick("lmb_hook", nil) end
                end)
            end)
        end)
    end)
    S.hooks["lmb" .. which] = true
    return true, "registered"
end
STEP.key_lmb = function()
    if S.hooks.keyLmb then return false, "already registered this run" end
    if type(RegisterKeyBind) ~= "function" or not (Key and Key.LEFT_MOUSE_BUTTON) then return false, "no key support" end
    log("step key_lmb: RegisterKeyBind(Key.LEFT_MOUSE_BUTTON)")
    local inp = INPUT
    if Bridge.Domesday and Bridge.Domesday.onFrame then
        RegisterKeyBind(Key.LEFT_MOUSE_BUTTON, function() inp.clicks = inp.clicks + 1 end)   -- off the game thread: count only
    else
        RegisterKeyBind(Key.LEFT_MOUSE_BUTTON, function()
            ExecuteInGameThread(function()
                pcall(function()
                    if Bridge.featureOn and not Bridge.featureOn("villager") then return end
                    local m = Bridge.mods and Bridge.mods.villager
                    if m and m.onClick then m.onClick("lmb_key", nil) end
                end)
            end)
        end)
    end
    S.hooks.keyLmb = true
    return true, "registered"
end

-- ---------------------------------------------------------------- tick
local function cardTick(c)
    if not S.card then return end
    local u = unitByFullName(S.card.full)
    local pawn = Bridge.playerPawn()
    if not (u and isPerson(u)) or not valid(pawn) then cardClose(); return end
    local following = pawn.followMode == true and valid(pawn.following) and pawn.following:GetFullName() == S.card.full
    -- the follow ended (the camera was moved, or the villager went where the camera cannot follow): the card goes too
    if S.card.followed and not following then cardClose(); return end
    -- the "stop following" banner while following, gone otherwise
    if CONFIG.STOP_ENABLED and following then
        if not S.bannerName then pcall(bannerShow, S.card.name); refitSoon(nil, true) end
    elseif S.bannerName then bannerHide() end
    if pawn.mapViewMode == true or pawn.cinematicMode == true or num(pawn.currentUIMode) ~= 0 then cardClose(); return end
    if not following and os.time() - num(S.card.opened) > CONFIG.CARD_SECONDS then cardClose(); return end
    -- a running account while followed: each new doing with the hour
    if following then
        S.diary = (S.diary and S.diary.full == S.card.full) and S.diary or { full = S.card.full, list = {} }
        local lab
        pcall(function() lab = u:getTaskLabel():ToString() end)
        local words = lab and (gameWord("DT_Translation_Tasks", lab) or lab) or nil
        if words and words ~= S.diary.last then
            S.diary.last = words
            local h = c and c.hour or 0
            -- (the game's own task words; made small only in English: lower-casing breaks German nouns)
            S.diary.list[#S.diary.list + 1] = string.format("%d:%02d %s", math.floor(h), math.floor((h % 1) * 60), curLang() == "en_US" and words:lower() or words)
            while #S.diary.list > 12 do table.remove(S.diary.list, 1) end
        end
    end
    local F = cardFacts(u)
    if not F then cardClose(); return end
    local h, b = cardText(F)
    if b ~= S.card.lastBody then
        local w = findCard()
        if not w then S.card = nil; return end
        pcall(function() w.HeaderTextBlock:SetText(FText(h)) end)
        pcall(function() w.descr_RichTxt:SetText(FText(b)) end)
        S.card.lastBody = b
    end
    -- placed before the card had been laid out: once more, now that its size is known (not while following:
    -- then the camera keeps the villager in the middle and the card stays where it is)
    if S.placeGuessed and not following then pcall(STEP.card_place, u) end
end

-- The chosen click source is registered by the mod itself once per game run (it used to be registered only by the
-- test step, so after a restart clicks did nothing: seen 2026-12-01). Each source was proven before it could be chosen.
local function registerClickSource()
    local src = CONFIG.CLICK_SOURCE
    -- the platform core has the left-mouse bind (Domesday.onWorldClick): no second one here
    if src == "lmb_key" and Bridge.Domesday and Bridge.Domesday.onWorldClick then return end
    -- another feature listens to world clicks (Bridge.worldClick): the left-mouse key bind (proven, step key_lmb) is
    -- registered for it even when the card itself is off; onClick then only hands the click to the listeners
    if not S.hooks.keyLmb and type(Bridge.worldClick) == "table" and next(Bridge.worldClick) ~= nil then pcall(STEP.key_lmb) end
    if not CONFIG.CARD_ENABLED or src == "none" then return end
    if src == "lmb_key" and not S.hooks.keyLmb then pcall(STEP.key_lmb)
    elseif src == "voice" and not S.hooks.voice then pcall(STEP.hook_voice)
    elseif src == "lmb_hook" and not (S.hooks.lmb0 or S.hooks.lmb1) then pcall(STEP.hook_lmb, nil, { which = "0" }) end
end

local function tick()
    S.ticks = (S.ticks or 0) + 1
    registerKey()
    registerClickSource()
    if not S.card then return end            -- no card open: nothing to refresh (cardTick would return at once)
    local c = calendar()
    if not c then return end
    local ok, e = pcall(cardTick, c)
    if not ok then S.lastError = "card: " .. tostring(e) end
end

-- ---------------------------------------------------------------- records, status, commands
-- (the journal's file, data\villager.lua, is the journal plugin's record now; the card keeps no file of its own)
local function reloadRecords()
    S.diary = nil
end
Bridge.mods.villager = {
    tick = tick, config = CONFIG,
    onKey = function() local ok, e = pcall(onKey); if not ok then S.lastError = "key: " .. tostring(e) end end,
    onClick = function(src, u) local ok, e = pcall(onClick, src, u); if not ok then S.lastError = "click: " .. tostring(e) end end,
    onClickFull = function(src, full)
        local ok, e = pcall(function() local u = unitByFullName(full); onClick(src, u) end)
        if not ok then S.lastError = "click: " .. tostring(e) end
    end,
    records = {
        files = {},
        flush = function() end,
        reload = reloadRecords,
    },
}

-- the villager a command is about: { name = "Simon" }, else the hovered one, else the card's, else the first
local function target(args)
    if type(args) == "table" and type(args.name) == "string" and args.name ~= "" then return unitByName(args.name) end
    -- for checks from the bridge: { retainer = true } the first of the retinue; { nth = 3 } the third family's first living member
    if type(args) == "table" and args.retainer and Bridge.retinueUnits then
        local ok, list = pcall(Bridge.retinueUnits)
        if ok and type(list) == "table" then for _, x in ipairs(list) do if valid(x) then return x end end end
        return nil
    end
    if type(args) == "table" and tonumber(args.nth) then
        local n = 0
        for _, r in ipairs((myRegions())) do
            local wf = r.workerFamilies
            for i = 1, #wf do
                local m = wf[i].familyMembers
                for j = 1, #m do
                    if valid(m[j]) and not m[j].dead then
                        n = n + 1
                        if n == math.floor(tonumber(args.nth)) then return m[j] end
                        break
                    end
                end
            end
        end
        return nil
    end
    local u = hovered()
    if u then return u end
    if S.card then u = unitByFullName(S.card.full); if u then return u end end
    return firstVillager()
end

-- Bridge.commands.villager_step({ step = "card_create" })   (name = "Simon" optional; which = 0/1 for hook_lmb)
Bridge.commands.villager_step = function(args)
    args = type(args) == "table" and args or {}
    local name = tostring(args.step or "")
    local fn = STEP[name]
    if not fn then
        local list = {}
        for k in pairs(STEP) do list[#list + 1] = k end
        table.sort(list)
        return { ok = false, message = "unknown step; steps: " .. table.concat(list, ", ") }
    end
    local u = target(args)
    local ok, res, msg = pcall(fn, u, args)
    local good = ok and res == true
    local entry = { step = name, at = os.date("%H:%M:%S"), ok = good, result = tostring(ok and msg or res) }
    S.stepLog[#S.stepLog + 1] = entry
    while #S.stepLog > 20 do table.remove(S.stepLog, 1) end
    if good then S.proven[name] = os.date("%H:%M:%S") end
    log("step " .. name .. " -> " .. (good and "ok" or "failed") .. ": " .. entry.result)
    return entry
end

-- the card's words for a villager, as text (no widget): { name = "Simon" } or the hovered/first one
Bridge.commands.villager_card = function(args)
    local u = target(args)
    local F = u and cardFacts(u)
    if not F then return { ok = false, message = "no villager" } end
    local h, b = cardText(F)
    return { ok = true, header = h, body = b, plain = (b:gsub("<h>", ""):gsub("</>", "")) }
end

-- the sentences the card builds out of words (ranks, trades), in the language now in use: for checking a language
-- without a villager who has just risen. { job = 12 } a job id of the game for the trade (none: no trade named)
Bridge.commands.villager_wordtest = function(args)
    args = type(args) == "table" and args or {}
    local job = math.floor(num(args.job))
    local out = {}
    for r = 0, 4 do
        out[#out + 1] = T("{rank}, expertise {n} of {goal}", { rank = fitWord("{rank}, expertise {n} of {goal}", "rank", rankWord(r)), n = 40, goal = 100 })
            .. " | " .. T("They call me {rank} now. Took long enough.", { rank = fitWord("They call me {rank} now. Took long enough.", "rank", rankWord(r)) })
            .. " | " .. rankLine({ k = "rank", r = r, job = job, t = "Became" })
    end
    out[#out + 1] = "older lines: " .. rankLine({ t = "Became a journeyman blacksmith" }) .. " | " .. rankLine({ t = "Became an apprentice in the trade" })
    out[#out + 1] = "first letter: " .. caseFirst(T("father of {names}", { names = "Jorg" }), true) .. " | " .. caseFirst(T("sister of {names}", { names = "Alheyt" }), true)
    return { ok = true, lang = curLang(), lines = out }
end

-- one person's journal: { name = "Simon" }
Bridge.commands.villager_journal = function(args)
    local u = target(args)
    if not u then return { ok = false, message = "no villager" } end
    local p, L = personOf(u)
    if not p then return { ok = false, message = "not in the journal yet (the journal looks at every family in turn)" } end
    local lines = {}
    for _, e in ipairs(p.j or {}) do lines[#lines + 1] = "day " .. num(e.d) .. ": " .. tostring(e.t) end
    local town = {}
    for _, e in ipairs(L.village) do if num(e.d) >= num(p.first) then town[#town + 1] = "day " .. num(e.d) .. ": " .. tostring(e.t) end end
    return { ok = true, name = p.n, role = ROLE_WORD[num(p.r)] or "?", firstSeen = num(p.first), entries = lines, townSince = town }
end

Bridge.commands.villager_status = function()
    local pawn = Bridge.playerPawn and Bridge.playerPawn()
    local ev = {}
    if valid(pawn) then
        local hu = pawn.hoverUnit
        ev.cursorMode = num(pawn.cursorMode)
        ev.cursorIsSpyglass = ev.cursorMode == CURSOR_SPYGLASS
        -- (fields of an object are read only once its class shows it is a villager: see isUnit)
        ev.hoverUnit = isUnit(hu) and (str(hu.DisplayName) .. " (role " .. num(hu.assignedUnitRole) .. ")")
            or (valid(hu) and ("not a villager: " .. tostring(pcall(function() return hu:GetClass():GetFName():ToString() end) and hu:GetClass():GetFName():ToString())) or "none")
        ev.followMode = pawn.followMode == true
        local fo = pawn.following
        ev.following = isUnit(fo) and str(fo.DisplayName) or (valid(fo) and fo:GetFullName() or "nobody")
        pcall(function()
            local arr, out = pawn.lastVoiceResponses, {}
            for i = 1, #arr do out[#out + 1] = arr[i]:ToString() end
            ev.lastVoiceResponses = table.concat(out, ", ")
        end)
        ev.uiMode = num(pawn.currentUIMode)
    end
    local cd = Bridge.G.clickDiag
    ev.clickDiagCalls = (type(cd) == "table" and type(cd.calls) == "table") and #cd.calls or "none"
    ev.lastKey = S.lastKey and (os.date("%H:%M:%S", S.lastKey.t) .. " hover=" .. S.lastKey.hover .. " cursor=" .. tostring(S.lastKey.cursor)) or "none"
    ev.voiceSeen = S.voiceSeen and (os.date("%H:%M:%S", S.voiceSeen.t) .. " " .. S.voiceSeen.key .. " " .. S.voiceSeen.unit) or "none"
    ev.lmbSeen = S.lmbSeen and (os.date("%H:%M:%S", S.lmbSeen.t) .. " #" .. S.lmbSeen.which) or "none"
    local clicks = {}
    for _, k in ipairs(S.clicks) do clicks[#clicks + 1] = os.date("%H:%M:%S", k.t) .. " " .. k.src .. " " .. tostring(k.unit):match("[^.]+$") .. " cursor=" .. tostring(k.cursor) end
    ev.clicks = clicks
    local js = journal() and journal().ask("journal.status") or "the journal plugin is not running"
    local steps = {}
    for _, e in ipairs(S.stepLog) do steps[#steps + 1] = e.at .. " " .. e.step .. " " .. (e.ok and "ok" or "FAILED") .. ": " .. e.result:sub(1, 160) end
    local proven = {}
    for k, v in pairs(S.proven) do proven[#proven + 1] = k .. " " .. v end
    table.sort(proven)
    local hooks = {}
    for k in pairs(S.hooks) do hooks[#hooks + 1] = k end
    return {
        feature = "villager",
        switches = { card = CONFIG.CARD_ENABLED, follow = CONFIG.FOLLOW_ENABLED, voice = CONFIG.VOICE_ENABLED, say = CONFIG.SAY_ENABLED,
                     clickSource = CONFIG.CLICK_SOURCE, key = S.keyRegistered or ("not registered: " .. tostring(S.keyNote or "off")) },
        evidence = ev,
        stepsRunThisGame = steps, proven = proven, hooksRegistered = hooks,
        card = S.card and { villager = S.card.name, openSec = os.time() - num(S.card.opened), followed = S.card.followed == true, widget = S.cardName or "none" } or "closed",
        journal = js,                          -- from the journal plugin (plugins\journal)
        lastError = S.lastError,
        ticks = S.ticks or 0,
    }
end

registerKey()

-- ---------------------------------------------------------------- the plugin (PLATFORM.md phase 5)
-- Everything above is the module mod_villager.lua as it was until 2026-12-01, unchanged. This part makes it a built-in
-- plugin: the plugin's timer runs the module's tick (so the plugin card measures it, and the game-update check still
-- gates it), and the module entry Bridge.mods.villager stays under the feature's old name for its records (copied with every
-- save), its settings, the game-update check and the other features that look it up.
local PLUGIN_FEATURE = "villager"
return {
    name = PLUGIN_FEATURE,
    title = "Villager card",
    version = "2.0.0",
    api = "1",
    feature = PLUGIN_FEATURE,
    about = "Click a villager with the magnifying glass (or press Ctrl+K) for a card with their family, work and rank, home, needs and life story; the camera follows them until you stop it.",
    author = "Domesday",

    start = function(api)
        local m = Bridge.mods[PLUGIN_FEATURE]
        if type(m) == "table" and type(m.tick) == "function" and not m.plugin then
            local real = m.tick
            m.tick, m.plugin = function() end, PLUGIN_FEATURE      -- the module loop's tick: nothing (it still runs the game-update check)
            api.every(3, function()
                if Bridge.featureOn and not Bridge.featureOn(PLUGIN_FEATURE) then return end
                real()
            end, "tick")
        end
    end,

    -- switched off or reloaded: what is only in memory is written, and the module entry goes (Bridge.featureOn then says
    -- "off" for it, so the hooks it registered for the game run go quiet)
    stop = function(api)
        local m = Bridge.mods[PLUGIN_FEATURE]
        if type(m) == "table" and m.plugin == PLUGIN_FEATURE then
            if type(m.records) == "table" and type(m.records.flush) == "function" then pcall(m.records.flush) end
            Bridge.mods[PLUGIN_FEATURE] = nil
        end
    end,
}