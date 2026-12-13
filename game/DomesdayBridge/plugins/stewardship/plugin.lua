-- Hunting and fishing: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_stewardship.lua; its text is below,
-- unchanged, and the plugin part is at the end).
-- Stewardship: hunters and fishers may not destroy what they live off.
--
-- What the game does (checked in the live game, v0.8.117, unless marked "inferred"):
--   * Fish: a pond is a set of fish clumps (Resource_Fish_C, .amt / .capacity) belonging to a region.
--     The player's rich pond is 15 clumps of 26 = 390. Fishers take about 1.5 fish a day (two families).
--     The stock refilled on 1 May (seen once: 134 -> 187, i.e. +53 at 34% full) but not on 1 July, so it
--     is not monthly; probably spring only (clumps are bSeasonal and the save has grownThisYear; inferred).
--     Every refill this module sees is logged per workplace and shown by the status command.
--   * Game: a herd is a squad of type Wildlife (units VAMP_Hare_C); .maxSize is the full herd (16 normal,
--     about 26 rich), .originRegion its home, .babyTime its breeding timer. A herd that reaches zero is
--     removed by the game for good (the player's experience; not re-tested).
--   * Limits: the save has a per-building huntingLimit (20 everywhere), but on the live building it is
--     not a reflected property and no function reads or writes it, so Lua can neither see nor change it.
--     Items 318 hunting_limit / 319 fishing_limit exist, but setting them as a regional production limit,
--     as a building target stock, or limiting good 30 (fish) did not stop the fishers (each tried once,
--     about three game days, then put back). There is no fishing limit we can reach.
--   * The one lever that works and is the game's own: pausing the workplace (building:setSleep(true)).
--     The families leave, the stock stops falling at once, and setSleep(false) brings two families back
--     immediately (tested on the fisherman's hut; the assigned-family count is kept while asleep).
--   * Experience: every building has the game's expertise 0-500 (five ranks of 100). The hunting camp
--     had 105; the fisherman's hut had 0 despite long use (inferred: fishing never counts as a craft).
--     So the rank used here is the people's own, from the workshop_expertise module (Bridge.workplaceRank,
--     which counts the time actually worked); only without that module is the game's number used. It never
--     writes the game's expertise.
--
-- The rule:
--   floor      = share of the full herd / pond that must stay. Novices keep 60%, masters 50% (the level
--                that regrows fastest if growth is logistic; inferred, not measured), in equal steps.
--   hard min   = 25% of full, and never fewer than 8 animals in a herd. Enforced even if the player
--                un-pauses the workplace by hand.
--   At or below the floor the workplace is paused; it is woken once the stock is back to floor + band.
--   A stock that is already below its floor when first seen is not shut down for months: the enforced
--   floor starts just under the current stock and only ever ratchets up (peak minus a small catch) until
--   it reaches the proper floor.
--   Never fights the player: a workplace the player paused is left alone; one the player wakes while it
--   is still under the floor stays awake until the stock has recovered (only the hard minimum overrides
--   that); the module only ever adds a pause, so it cannot make hunting looser than the player's limit.
--   Which workplaces were paused by this module is kept in data/stewardship.lua, because the game saves
--   the paused state and we must be able to tell our pause from the player's after a load.

local CONFIG = {
    ENABLED = true,               -- false: wake everything this module paused and do nothing else
    ENFORCE = true,               -- false: advisory only; work everything out for the status command but never pause

    FLOOR_SHARE_NOVICE = 0.60,    -- share of the full herd/pond a rank-0 workplace must leave
    FLOOR_SHARE_MASTER = 0.50,    -- the same for a rank-4 workplace (ranks in between are equal steps)
    HARD_MIN_SHARE = 0.25,        -- never let a herd/pond fall below this share of full, whatever the player does
    HARD_MIN_ANIMALS = 8,         -- and never below this many animals in a wild herd (not used for fish)

    RESUME_BAND_SHARE = 0.05,     -- wake a paused workplace when the stock is this share of full above the floor
    RESUME_BAND_MIN = 2,          -- ...but at least this many animals/fish above it (stops pause/wake flapping)
    RECOVERY_CATCH_SHARE = 0.08,  -- while a depleted stock recovers, the floor follows this far below its peak

    RANK_SIZE = 100,              -- game expertise points per rank (matches the game's ArtisanBrackets)

    SCAN_EVERY_TICKS = 20,        -- look for workplaces, ponds and herds every this many ticks (a tick is 3 s). A scan costs
                                  -- about 10 ms, so once a minute; anything that goes missing forces a scan on the next tick anyway
    SQUAD_ID_SCAN = 1000,         -- squad ids examined when looking for herds (highest id seen so far: 342)
    SAVE_EVERY_SECONDS = 60,      -- write slow-changing data (the regrowth log) at most this often
    GROWTH_LOG = 8,               -- regrowth events remembered per workplace
    LEAN_ALLOWED = true,          -- lean times: the village events' "Lean times" choice may lower the floor for a while when the village is short of food (false: it is refused)
    YOUNG_EASING = true,          -- first-year easing: while the village is young the floor is gentler by itself, the more so the poorer its home region is in game and fish
    YOUNG_FLOOR_SHARE = 0.40,     -- a young village's floor on the poorest start (a rich start keeps the usual floor; in between, in proportion to the start richness)
    YOUNG_PEOPLE = 60,            -- a village of fewer people than this counts as young (the companies' EARLY_PEOPLE)
    YOUNG_DAYS = 365,             -- and only within this many game days of the game's start
    RICH_HARES_FULL = 32,         -- start richness: this many hares (the home region's herds when full, together) count as a rich hunt
    RICH_FISH_FULL = 400,         -- start richness: this many fish (the home region's ponds when full, together) count as a rich catch
    RICH_HERD_WEIGHT = 0.55,      -- the herds' share of the start richness score; the ponds have the rest (the soil is not read: no cheap live read)
    RICHNESS_EVERY_DAYS = 10,     -- the home region's herds and ponds are counted again after this many game days
}
if Bridge.applySettings then Bridge.applySettings("stewardship", CONFIG) end   -- the player's own values from data/settings.lua

local JOB_HUNTER, JOB_FISHER = 3, 66       -- buildingStats.job (EUnitRole): row 14 "Hunting camp", row 59 "Fisherman's Hut"
local SQUAD_WILDLIFE = 5                   -- ESquadType::Wildlife
-- (the same five words the workshop_expertise and animal_handling modules use for ranks 0 to 4)
local RANK_NAMES = { [0] = "novice", [1] = "apprentice", [2] = "journeyman", [3] = "expert", [4] = "master" }
local FILE = Bridge.data .. "stewardship.lua"
-- A workplace's records are dropped only when it was missing from this many looks at the town in a row AND
-- for this many ticks (2 minutes): one look that comes up short must not cost a record (see scan).
local FORGET_AFTER_LOOKS = 3
local FORGET_AFTER_TICKS = 40

Bridge.G.stewardship = Bridge.G.stewardship or {}
local S = Bridge.G.stewardship
S.tickNo = S.tickNo or 0
S.workplaces = S.workplaces or {}
S.maxSquadId = S.maxSquadId or 0
S.missing = S.missing or {}        -- workplace key -> { since = tick first missed, looks = looks in a row without it }

-- ---------------------------------------------------------------- side file
local function ser(v, ind)
    local t = type(v)
    if t == "number" then
        -- (a number that is not one, or too large for %d, must never spoil the file: it would not load again)
        if v ~= v or v == math.huge or v == -math.huge then return "0" end
        if v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%d", v) end
        return string.format("%.4f", v)
    elseif t == "boolean" then return tostring(v)
    elseif t == "string" then return string.format("%q", v)
    elseif t == "table" then
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        local parts = {}
        for _, k in ipairs(keys) do
            local ks = type(k) == "number" and ("[" .. k .. "]") or string.format("[%q]", tostring(k))
            parts[#parts + 1] = ind .. "  " .. ks .. " = " .. ser(v[k], ind .. "  ") .. ","
        end
        if #parts == 0 then return "{}" end
        return "{\n" .. table.concat(parts, "\n") .. "\n" .. ind .. "}"
    end
    return "nil"
end

local function loadData()
    if S.data then return S.data end
    local data = {}
    local text = Bridge.readFile(FILE)
    if text then
        local chunk = load(text, "=stewardship", "t", {})
        if chunk then
            local ok, t = pcall(chunk)
            if ok and type(t) == "table" then data = t end
        end
    end
    S.data = data
    return data
end

-- Per-map record: paused (ours), floor (ratchet), override (player woke it), growth (log). (A file of an older
-- version also holds worked: days counted here before workshop_expertise kept them; nothing reads it now.)
-- (The map's name costs a search through every object each time it is asked for, 0.2 ms: it is asked for
-- once per scan and remembered in S.levelName.)
local function levelData()
    local data = loadData()
    local level = S.levelName or tostring(Bridge.levelName() or "?")
    local D = data[level]
    if type(D) ~= "table" then D = {}; data[level] = D end
    for _, k in ipairs({ "paused", "floor", "override", "growth" }) do
        if type(D[k]) ~= "table" then D[k] = {} end
    end
    return D
end

local function save(now)
    if now then S.dirtyNow = true else S.dirty = true end
end

local function flush()
    if not (S.dirtyNow or (S.dirty and os.time() - (S.lastSave or 0) >= CONFIG.SAVE_EVERY_SECONDS)) then return end
    Bridge.atomicWrite(FILE, "-- stewardship: per map, which workplaces this module paused and what it has learned\nreturn " .. ser(S.data or {}, "") .. "\n")
    S.dirty, S.dirtyNow, S.lastSave = false, false, os.time()
end

-- ---------------------------------------------------------------- lookups
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end

-- Crash safety: no game object is kept between ticks. A scan remembers each object's path (a string);
-- every tick looks the objects up again by path, uses them, and lets go of them before it returns.
local function pathOf(o)
    local ok, p = pcall(function() return o:GetFullName():match("^%S+%s+(.+)$") end)
    return ok and p or nil
end

local function find(path)
    if type(path) ~= "string" then return nil end
    local ok, o = pcall(StaticFindObject, path)
    if ok and valid(o) then return o end
    return nil
end

local live = {}                    -- this tick's SquadComponent (sc) and TemporalComponent (tc); emptied when the tick ends

local function attach(wp)
    local whole = true
    wp.b = find(wp.path)
    wp.clumps = {}
    for _, p in ipairs(wp.clumpPaths or {}) do
        local f = find(p)
        if f then wp.clumps[#wp.clumps + 1] = f else whole = false end
    end
    if not wp.b then whole = false end
    if not whole then S.rescan = true end      -- something is gone: do nothing with this workplace until the next scan
    return whole
end

local function detach(wp)
    wp.b, wp.clumps = nil, nil
end

local function ceil(v) return math.floor(v + 0.9999) end

local function rankFrom(points, size)
    local r = math.floor((tonumber(points) or 0) / size)
    if r < 0 then r = 0 elseif r > 4 then r = 4 end
    return r
end

local function scan()
    S.lastScan = S.tickNo
    S.rescan = false
    local found = {}
    local buildings = FindAllOf("SMBuildingMaster")
    if not buildings or #buildings == 0 then S.world = false; S.levelName = nil; S.workplaces = found; return end
    S.world = true
    S.levelName = tostring(Bridge.levelName() or "?")
    local pc = FindFirstOf("PlayerController")
    local pawn = Bridge.playerPawn and Bridge.playerPawn() or (valid(pc) and pc.Pawn or nil)   -- (not the controller's: that is a villager in walk-about mode)
    if not valid(pawn) then S.workplaces = found; return end
    local sc, tc = FindFirstOf("SquadComponent"), FindFirstOf("TemporalComponent")
    S.scPath = valid(sc) and pathOf(sc) or nil
    S.tcPath = valid(tc) and pathOf(tc) or nil

    local anyCamp, anyHut = false, false
    local regions = {}             -- workplace index -> its region object; used inside this scan only
    for _, b in ipairs(buildings) do
        pcall(function()
            if not b:IsValid() or b.ownerPawn ~= pawn then return end
            local job = tonumber(b:getJobType())
            if job ~= JOB_HUNTER and job ~= JOB_FISHER then return end
            local path = pathOf(b)
            if not path then return end
            local loc = b:K2_GetActorLocation()
            local kind = job == JOB_HUNTER and "hunting camp" or "fishing hut"
            local region = b.Region
            local hasRegion = valid(region)
            local wp = {
                path = path, kind = kind, hunter = job == JOB_HUNTER,
                key = (job == JOB_HUNTER and "camp" or "hut") .. "@" .. math.floor(loc.X / 100 + 0.5) .. "," .. math.floor(loc.Y / 100 + 0.5),
                regionName = hasRegion and region.regionName:ToString() or "?",
                clumpPaths = {}, herds = {},
            }
            found[#found + 1] = wp
            if hasRegion then regions[#found] = region end
            if wp.hunter then anyCamp = true else anyHut = true end
        end)
    end

    if anyHut then
        for _, f in ipairs(FindAllOf("Resource_Fish_C") or {}) do
            pcall(function()
                if not f:IsValid() then return end
                local home = f.Region
                for i, wp in ipairs(found) do
                    if not wp.hunter and home == regions[i] then wp.clumpPaths[#wp.clumpPaths + 1] = pathOf(f) end
                end
            end)
        end
    end

    if anyCamp and valid(sc) then
        local top = math.max(CONFIG.SQUAD_ID_SCAN, S.maxSquadId + 500)
        for id = 1, top do
            local h = { Value = id }
            if sc:IsValidSquad(h) then
                if id > S.maxSquadId then S.maxSquadId = id end
                pcall(function()
                    local s = sc:GetSquad(h)
                    if tonumber(s.squadType) ~= SQUAD_WILDLIFE then return end
                    local home = s.originRegion
                    for i, wp in ipairs(found) do
                        if wp.hunter and home == regions[i] then
                            wp.herds[#wp.herds + 1] = { id = id, max = tonumber(s.maxSize) or 0 }
                        end
                    end
                end)
            end
        end
    end

    -- keep what we knew about each workplace between scans (last stock seen, for the regrowth log)
    local old = {}
    for _, wp in ipairs(S.workplaces or {}) do old[wp.key] = wp end
    for _, wp in ipairs(found) do
        local o = old[wp.key]
        if o then wp.lastStock = o.lastStock end
    end
    S.workplaces = found

    -- forget records of workplaces that no longer exist (demolished). Not at the first look that misses one:
    -- a look can come up short (a town half loaded or being left, one building that could not be read), and a
    -- record dropped by mistake cannot be had back. Without D.paused a workplace this module put to sleep
    -- would pass for one the player paused, and sleep for good. So only after FORGET_AFTER_LOOKS looks in a
    -- row without it, the first of them FORGET_AFTER_TICKS ago or longer.
    local D = levelData()
    local alive = {}
    for _, wp in ipairs(found) do alive[wp.key] = true end
    local names = { "paused", "floor", "override", "growth" }
    local was = (S.missingLevel == S.levelName and type(S.missing) == "table") and S.missing or {}
    local missing = {}
    for _, name in ipairs(names) do
        for key in pairs(D[name]) do
            if not alive[key] and not missing[key] then
                local m = type(was[key]) == "table" and was[key] or nil
                missing[key] = { since = m and tonumber(m.since) or S.tickNo, looks = (m and tonumber(m.looks) or 0) + 1 }
            end
        end
    end
    S.missing, S.missingLevel = missing, S.levelName
    for key, m in pairs(missing) do
        if m.looks >= FORGET_AFTER_LOOKS and S.tickNo - m.since >= FORGET_AFTER_TICKS then
            for _, name in ipairs(names) do
                if D[name][key] ~= nil then D[name][key] = nil; save(false) end
            end
        end
    end
end

-- Stock now and when full. For a camp with several herds, the herd nearest to empty counts.
local function measure(wp)
    if wp.hunter then
        local sc = live.sc
        if #wp.herds > 0 and not valid(sc) then error("the game's squad list could not be reached", 0) end
        local bestN, bestMax
        for _, h in ipairs(wp.herds) do
            local handle = { Value = h.id }
            if sc:IsValidSquad(handle) then
                local n = tonumber(sc:GetSquadUnitCount(handle)) or 0
                if h.max > 0 and (not bestN or n / h.max < bestN / bestMax) then bestN, bestMax = n, h.max end
            else
                S.rescan = true
            end
        end
        return bestN or 0, bestMax or 0
    end
    local amt, cap = 0, 0
    for _, f in ipairs(wp.clumps or {}) do
        if valid(f) then amt = amt + f.amt; cap = cap + f.capacity else S.rescan = true end
    end
    return amt, cap
end

local function wake(wp, D, why)
    if wp.b.sleep == true then wp.b:setSleep(false) end
    D.paused[wp.key] = nil
    wp.asleep = false
    wp.lastAction = "woken: " .. why
    save(true)
end

-- ---------------------------------------------------------------- lean times (added 2026-12-05)
-- The village events' "Lean times" choice (research\hunger_quests.md): while the village is short of food the player
-- may let the hunters (and fishers) take the stock lower for a while. D.lean = { pct, hardMin (animals, or nil for the
-- usual HARD_MIN_ANIMALS), untilDay (game day, daysTotal), since, by, why, warned = { [key] = day }, notes = { text } }.
-- It is part of this module's records (data\stewardship.lua), so it follows the save. The usual rule comes back on
-- untilDay, or earlier when whoever set it calls it off (the events plugin does once food is no longer short).
-- Nothing new is done to the game: a lower floor only changes when the proven pause/wake (setSleep) happens.
local function activeLean(D)
    local L = D and D.lean
    if type(L) ~= "table" or not CONFIG.LEAN_ALLOWED or not tonumber(L.pct) then return nil end
    return L
end
-- share, hard minimum and target floor for a workplace of this rank and full stock, with lean times (or nil) and the
-- first-year easing's share (or nil; it never touches the hard minimum). The 4th value: whether the easing really
-- lowered the target (the panel says "a gentler floor" only then; audit ST14, 2026-12-06)
local function rule(rank, max, hunter, lean, young)
    local rankShare = CONFIG.FLOOR_SHARE_NOVICE - (CONFIG.FLOOR_SHARE_NOVICE - CONFIG.FLOOR_SHARE_MASTER) * (rank or 0) / 4
    local share = rankShare
    if tonumber(young) and young < share then share = young end
    local hardShare, hardAnimals = CONFIG.HARD_MIN_SHARE, CONFIG.HARD_MIN_ANIMALS
    local leanShare = nil
    if lean then
        local p = math.max(0.05, math.min(0.95, (tonumber(lean.pct) or 100) / 100))
        leanShare = p
        if p < share then share = p end
        if p < hardShare then hardShare = p end
        local hm = tonumber(lean.hardMin)
        if hm and hm < hardAnimals then hardAnimals = math.max(1, math.floor(hm)) end
    end
    local hard = ceil(hardShare * max)
    if hunter and hard < hardAnimals then hard = hardAnimals end
    if hard >= max then hard = math.max(0, max - 1) end      -- always below a full stock, or a small herd would be rested for ever
    local target = math.max(ceil(share * max), hard)
    local without = rankShare
    if leanShare and leanShare < without then without = leanShare end
    local eased = target < math.max(ceil(without * max), hard)
    return share, hard, target, eased
end
local function leanWords(L)
    if type(L) ~= "table" then return nil end
    return string.format("floor %s%% of full%s, from day %s to day %s (set by %s%s)", tostring(L.pct),
        tonumber(L.hardMin) and (", herds never below " .. L.hardMin .. " animals") or "", tostring(L.since or "?"), tostring(L.untilDay or "?"),
        tostring(L.by or "?"), (L.why and L.why ~= "") and (": " .. L.why) or "")
end

-- ---------------------------------------------------------------- start richness and the first-year easing (2026-12-05)
-- Fair maps (the user): food help scales with how poor the start is. The home region (the player's most populous) is
-- read for its non-seasonal food: its wild herds (squads of type Wildlife whose originRegion it is: how many, and their
-- maxSize together) and its fish ponds (Resource_Fish_C clumps of that region: capacity together). The same reads this
-- module makes for its own camps and huts. The soil is NOT read: no cheap live read was found (the region's
-- hasWeakFertility() answered true for all 7 regions of the test map, 2026-12-05, so it tells nothing).
--   score = RICH_HERD_WEIGHT * min(1, hares / RICH_HARES_FULL) + (1 - RICH_HERD_WEIGHT) * min(1, fish / RICH_FISH_FULL)
--   poor below 0.34, fair below 0.67, rich from 0.67.
-- Kept in D.richness (follows the save), read again every RICHNESS_EVERY_DAYS game days. The events' hunting party asks
-- for it (stewardship.richness). Reads only.
local function richnessScore(hares, fish)
    local h = math.min(1, (tonumber(hares) or 0) / math.max(1, tonumber(CONFIG.RICH_HARES_FULL) or 32))
    local f = math.min(1, (tonumber(fish) or 0) / math.max(1, tonumber(CONFIG.RICH_FISH_FULL) or 400))
    local wH = math.max(0, math.min(1, tonumber(CONFIG.RICH_HERD_WEIGHT) or 0.55))
    local s = wH * h + (1 - wH) * f
    return s, (s < 0.34 and "poor" or (s < 0.67 and "fair" or "rich"))
end
-- the village's people (every scan), and the home region's herds and ponds (when due). In scan(), which has the pawn and
-- the squad list; every object is used within this call only.
local function readHome(pawn, sc)
    local home, hn, total = nil, -1, 0
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        pcall(function()
            if not r:IsValid() or r.ownerPawn ~= pawn then return end
            local n = tonumber(r:getNumTotalPopulation()) or 0
            total = total + n
            if n > hn then home, hn = r, n end
        end)
    end
    S.people = total
    if not home then return end
    local D = levelData()
    local R = D.richness
    local day = S.daysTotal
    if type(R) == "table" and tonumber(R.day) and day and math.abs(day - R.day) < (tonumber(CONFIG.RICHNESS_EVERY_DAYS) or 10) then return end
    local herds, hares, haresNow = 0, 0, 0
    if valid(sc) then
        local top = math.max(CONFIG.SQUAD_ID_SCAN, S.maxSquadId + 500)
        for id = 1, top do
            local h = { Value = id }
            if sc:IsValidSquad(h) then
                pcall(function()
                    local s = sc:GetSquad(h)
                    if tonumber(s.squadType) ~= SQUAD_WILDLIFE or s.originRegion ~= home then return end
                    herds = herds + 1
                    hares = hares + (tonumber(s.maxSize) or 0)
                    haresNow = haresNow + (tonumber(sc:GetSquadUnitCount(h)) or 0)
                end)
            end
        end
    end
    local clumps, fish, fishNow = 0, 0, 0
    for _, f in ipairs(FindAllOf("Resource_Fish_C") or {}) do
        pcall(function()
            if not f:IsValid() or f.Region ~= home then return end
            clumps = clumps + 1
            fish = fish + (tonumber(f.capacity) or 0)
            fishNow = fishNow + (tonumber(f.amt) or 0)
        end)
    end
    local score, level = richnessScore(hares, fish)
    local name = "?"
    pcall(function() name = home.regionName:ToString() end)
    D.richness = { day = day or 0, region = name, herds = herds, hares = math.floor(hares), haresNow = math.floor(haresNow), clumps = clumps,
        fish = math.floor(fish), fishNow = math.floor(fishNow), score = math.floor(score * 100 + 0.5) / 100, level = level, soil = "not read" }
    save(false)
end
-- the first-year easing's floor share now, or nil and why not (from the last scan's people and day)
local function youngEasing(D)
    if not CONFIG.YOUNG_EASING then return nil, "switched off (YOUNG_EASING)" end
    local day, people = S.daysTotal, S.people
    if not day or not people then return nil, "not read yet" end
    if day >= (tonumber(CONFIG.YOUNG_DAYS) or 365) then return nil, "past the first year (day " .. day .. ")" end
    if people >= (tonumber(CONFIG.YOUNG_PEOPLE) or 60) then return nil, "the village has " .. people .. " people (young below " .. tostring(CONFIG.YOUNG_PEOPLE) .. ")" end
    local R = type(D) == "table" and D.richness or nil
    local score = type(R) == "table" and tonumber(R.score) or 0.5          -- not read yet: as a fair start
    score = math.max(0, math.min(1, score))
    local young = tonumber(CONFIG.YOUNG_FLOOR_SHARE) or 0.4
    local share = young + (CONFIG.FLOOR_SHARE_NOVICE - young) * score
    if share >= CONFIG.FLOOR_SHARE_NOVICE - 0.005 then return nil, "a rich start (richness " .. score .. "): the usual floor" end
    return share, string.format("floor %.0f%% instead of %.0f%%: a young village (%d people, day %d) on a %s start (richness %.2f)",
        share * 100, CONFIG.FLOOR_SHARE_NOVICE * 100, people, day, type(R) == "table" and tostring(R.level) or "not yet read", score)
end

-- ---------------------------------------------------------------- the rule
local function evaluate(wp, D)
    local b, key = wp.b, wp.key
    if not b:IsValid() then S.rescan = true; return end
    local stock, max = measure(wp)
    local asleep = b.sleep == true
    local workers = tonumber(b.numActiveWorkerFamilies) or 0
    local built = b.Data.constructed == true
    local ours = D.paused[key] == true
    wp.stock, wp.max, wp.asleep, wp.workers = stock, max, asleep, workers

    -- experience: the one shared number from the workshop_expertise module (Bridge.workplaceRank), which keeps
    -- the time worked for every workplace; only if that module is missing, the game's own expertise number
    local shared
    if type(Bridge.workplaceRank) == "function" then
        local ok, r = pcall(Bridge.workplaceRank, b)
        if ok and type(r) == "table" and type(r.rank) == "number" then shared = r end
    end
    if shared then
        wp.expertise, wp.gameRank = tonumber(shared.gameExpertise) or 0, rankFrom(shared.gameExpertise, CONFIG.RANK_SIZE)
        wp.seniorRank, wp.rank = rankFrom(shared.workedPoints, CONFIG.RANK_SIZE), shared.rank
        wp.rankSource, wp.workedPoints = "shared: " .. tostring(shared.source), tonumber(shared.workedPoints) or 0
    else
        local expertise = 0
        pcall(function()
            local ec = b.ExpertiseComponent
            if not valid(ec) then return end
            local v = ec:GetExpertise()
            if type(v) == "number" then expertise = v end
        end)
        local gameRank = rankFrom(expertise, CONFIG.RANK_SIZE)
        wp.expertise, wp.gameRank, wp.seniorRank, wp.rank = expertise, gameRank, 0, gameRank
        wp.rankSource, wp.workedPoints = "the game's own number (workshop_expertise module missing)", nil
    end
    local rank = wp.rank

    -- regrowth log (what the stock gains on its own)
    if wp.lastStock and stock > wp.lastStock and max > 0 then
        local log = D.growth[key]
        if type(log) ~= "table" then log = {}; D.growth[key] = log end
        log[#log + 1] = { day = S.absDay or 0, from = wp.lastStock, to = stock }
        while #log > CONFIG.GROWTH_LOG do table.remove(log, 1) end
        save(false)
    end
    wp.lastStock = stock

    if max <= 0 then
        wp.target, wp.hard, wp.floor, wp.resumeAt, wp.resumeShown = nil, nil, nil, nil, nil
        wp.state = wp.hunter and "no wild herd lives in this region: nothing to protect" or "no fish pond in this region: nothing to protect"
        -- one look that finds no herd or pond is not proof (right after a load they may not be there yet):
        -- a workplace this module put to rest is only woken when a second look agrees
        wp.emptyLooks = (wp.emptyLooks or 0) + 1
        if ours and wp.emptyLooks >= 2 then wake(wp, D, "nothing left to protect") end
        return
    end
    wp.emptyLooks = 0

    local lean = activeLean(D)                               -- lean times: a lower floor (and hard minimum) for a while
    wp.lean = lean ~= nil
    -- the first-year easing (youngEasing, set by run each tick): flagged only when it really lowered the floor
    local share, hard, target, eased = rule(rank, max, wp.hunter, lean, S.youngShare)
    wp.young = S.youngShare ~= nil and eased == true
    local band = math.max(CONFIG.RESUME_BAND_MIN, ceil(CONFIG.RESUME_BAND_SHARE * max))
    local catch = math.max(1, math.floor(CONFIG.RECOVERY_CATCH_SHARE * max + 0.5))

    -- enforced floor: the target, or for a stock found depleted a ratchet that follows its recovery upward
    local floor = math.max(tonumber(D.floor[key]) or hard, stock - catch, hard)
    if floor > target then floor = target end
    if D.floor[key] ~= floor then D.floor[key] = floor; save(false) end
    local resumeAt = math.min(floor + band, max)
    wp.target, wp.hard, wp.floor, wp.resumeAt, wp.share = target, hard, floor, resumeAt, share
    -- What the panel names as the end of a rest (audit ST5, 2026-12-06). While the floor is still below the target and
    -- one catch is smaller than the band, the floor climbs with every animal regrown, so resumeAt climbs with the stock
    -- and the rest really ends only at the target plus the band. That is the figure shown; the rule itself is unchanged.
    wp.resumeShown = resumeAt
    if floor < target and catch < band then wp.resumeShown = math.min(target + band, max) end

    if ours and not asleep then
        -- the player woke it (or an older save was loaded): their call, until the stock has recovered
        D.paused[key] = nil
        ours = false
        if stock <= floor then D.override[key] = true end
        save(true)
    end
    if D.override[key] and stock >= resumeAt then D.override[key] = nil; save(true) end
    local override = D.override[key] == true
    wp.override, wp.ours = override, ours

    if asleep and not ours then
        wp.state = "paused by the player: left alone"
        return
    end
    if ours then
        if workers <= 0 then
            wake(wp, D, "no families assigned any more"); wp.ours = false
            wp.state = "no workers assigned"
        elseif not CONFIG.ENFORCE then
            wake(wp, D, "enforcement switched off"); wp.ours = false
            wp.state = "advisory only"
        elseif stock >= resumeAt and stock > hard then
            wake(wp, D, "stock back to " .. stock .. " (needed " .. resumeAt .. ")"); wp.ours = false
            wp.state = "working: stock has recovered"
        else
            wp.state = "paused by stewardship until the stock is back to " .. wp.resumeShown
        end
        return
    end
    if not built then wp.state = "not built yet"; return end
    if workers <= 0 then wp.state = "no workers assigned: nothing to do"; return end

    local reason
    if stock <= hard then reason = "hard minimum " .. hard .. " reached"
    elseif stock <= floor and not override then reason = "sustainable floor " .. floor .. " reached"
    end
    -- lean times: a stock that falls to the hard minimum anyway is told once (in the status), per workplace per lean
    if lean and stock <= hard then
        lean.warned = type(lean.warned) == "table" and lean.warned or {}
        if not lean.warned[key] then
            lean.warned[key] = S.daysTotal or 0
            lean.notes = type(lean.notes) == "table" and lean.notes or {}
            local text = "day " .. tostring(S.daysTotal or "?") .. ": the " .. (wp.hunter and "herd" or "pond") .. " of the " .. wp.kind .. " in " ..
                tostring(wp.regionName) .. " fell to the hard minimum during lean times (" .. stock .. " of " .. max .. ")"
            lean.notes[#lean.notes + 1] = text
            Bridge.log("stewardship: " .. text)
            save(true)
        end
    end
    if not reason then
        if override and stock <= floor then
            wp.state = "below the floor, but the player woke it: only the hard minimum " .. hard .. " applies until the stock is back to " .. resumeAt
        elseif floor < target then
            wp.state = "working: stock is recovering, floor follows it up (now " .. floor .. ", aim " .. target .. ")"
        else
            wp.state = "working: " .. (stock - floor) .. " above the floor"
        end
        return
    end
    if not CONFIG.ENFORCE then
        wp.state = "advisory only: would pause (" .. reason .. ")"
        return
    end
    b:setSleep(true)
    D.paused[key] = true
    wp.ours = true
    wp.lastAction = "paused: " .. reason
    wp.state = "paused by stewardship (" .. reason .. ") until the stock is back to " .. wp.resumeShown
    S.pauses = (S.pauses or 0) + 1
    save(true)
end

local function run()
    local scanned = false
    if S.rescan or not S.lastScan or S.tickNo - S.lastScan >= CONFIG.SCAN_EVERY_TICKS or S.loadedText ~= true then
        S.loadedText = true
        scan()
        scanned = true
    end
    -- with each look at the town: the village's people, and (when due) the home region's herds and ponds (start
    -- richness). Even with no camp or hut of the player's, since the village events ask for it.
    if scanned and S.world then
        local okh, eh = pcall(function()
            local tc = find(S.tcPath)
            if tc then S.daysTotal = tonumber(tc.daysTotal) end
            local pawn = Bridge.playerPawn and Bridge.playerPawn()
            if valid(pawn) then readHome(pawn, find(S.scPath)) end
        end)
        S.homeError = (not okh) and tostring(eh) or nil
    end
    if not S.world or #S.workplaces == 0 then flush(); return end
    local D = levelData()

    if not CONFIG.ENABLED then
        for _, wp in ipairs(S.workplaces) do
            pcall(function()
                if D.paused[wp.key] and attach(wp) then wake(wp, D, "module switched off") end
                if not D.paused[wp.key] then wp.state, wp.ours = "module switched off", false end
            end)
            detach(wp)
        end
        if next(D.override) ~= nil then D.override = {}; save(true) end
        flush()
        return
    end

    live.sc, live.tc = find(S.scPath), find(S.tcPath)

    -- the game day (for the regrowth log)
    pcall(function()
        local tc = live.tc
        if not tc then S.rescan = true; return end
        S.absDay, S.absLevel = tc.Year * 365 + tc.day, S.levelName or Bridge.levelName()
        S.daysTotal = tonumber(tc.daysTotal)
    end)

    -- the first-year easing for this tick (a young village on a poor start: a gentler floor by itself)
    S.youngShare, S.youngWhy = youngEasing(D)

    -- lean times end on their day: the usual rule is back from this tick on
    if type(D.lean) == "table" and S.daysTotal and S.daysTotal >= (tonumber(D.lean.untilDay) or 0) then
        D.lean.ended = "day " .. S.daysTotal .. ": its time was up"
        D.leanLast = D.lean
        D.lean = nil
        Bridge.log("stewardship: lean times are over; the usual floor is back")
        save(true)
    end

    for _, wp in ipairs(S.workplaces) do
        if attach(wp) then
            local ok, err = pcall(evaluate, wp, D)
            if not ok then wp.state = "nothing done: " .. tostring(err); S.rescan = true end
        end
        detach(wp)
    end
    flush()
end

local function tick()
    S.tickNo = S.tickNo + 1
    local t0 = os.clock()
    local ok, err = pcall(run)
    -- let go of every game object, whatever happened above
    live.sc, live.tc = nil, nil
    for _, wp in ipairs(S.workplaces or {}) do detach(wp) end
    S.tickMs = (os.clock() - t0) * 1000
    if not ok then error(err, 0) end
end

S.loadedText = false               -- the file was (re)read: scan again on the next tick
-- ---------------------------------------------------------------- what the player is told
-- One short line, in plain words, about a hunting camp or a fishing hut: what the stock is and what this
-- module is doing about it. Worked out from what the last tick left behind (plain values, no game object).
-- "Resting" is this module's pause, "Paused by you" the player's (the Domesday editor uses the same two words).
local function whole(v) return math.floor((tonumber(v) or 0) + 0.5) end   -- a head count is shown without decimals

-- the player's language (the Domesday i18n layer, domain "stewardship"); English with the {names} filled without it
local function T(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "stewardship"); if ok and type(r) == "string" then return r end end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end
local function composeLine(wp)
    local stock, max = tonumber(wp.stock), tonumber(wp.max)
    if not stock or not max then return nil end                    -- not looked at yet
    local hunter = wp.hunter == true
    local label = hunter and T("Herd") or T("Pond")
    local stockText, advice
    if max <= 0 then
        stockText = hunter and T("no wild herd in this region") or T("no fish pond in this region")
        advice = T("Nothing here to protect")
    else
        stockText = hunter and T("{n} of {max} animals", { n = whole(stock), max = whole(max) }) or T("{n} of {max} fish", { n = whole(stock), max = whole(max) })
        local floor, resumeAt, target = tonumber(wp.floor) or 0, tonumber(wp.resumeAt) or 0, tonumber(wp.target) or 0
        local hard = tonumber(wp.hard) or 0
        local a = { floor = whole(floor), resume = whole(resumeAt), hard = whole(hard), target = whole(target) }
        if wp.asleep and wp.ours then
            -- this module's pause: say why. At the hard minimum a pause the player lifts is put back at the
            -- next look, which would be a riddle without a word about it. The figure is where the rest really
            -- ends (wp.resumeShown: the climbing floor of a depleted stock is counted in; see evaluate)
            a.resume = whole(tonumber(wp.resumeShown) or resumeAt)
            if stock <= hard then
                advice = T("Resting: cannot be woken at {hard} or below (resumes at {resume})", a)
            else
                advice = hunter and T("Resting so the herd can recover (resumes at {resume})", a) or T("Resting so the pond can recover (resumes at {resume})", a)
            end
        elseif wp.asleep then
            advice = T("Paused by you")
        elseif (tonumber(wp.workers) or 0) <= 0 then
            advice = T("Nobody is assigned here")
        elseif wp.override and stock <= floor then
            -- the player's own decision, said as such
            advice = hunter and T("You woke this camp: no recovery while hunted this low (rest it until {resume})", a)
                or T("You woke this hut: no recovery while fished this low (rest it until {resume})", a)
        elseif not CONFIG.ENFORCE then
            if stock <= floor then advice = T("Overused: rest it until {resume} to recover (advice only)", a)
            else advice = hunter and T("Hunting should pause at {floor} (advice only)", a) or T("Fishing should pause at {floor} (advice only)", a) end
        elseif floor < target then
            advice = hunter and T("Recovering: hunting pauses at {floor} for now, and at {target} once the herd has recovered", a)
                or T("Recovering: fishing pauses at {floor} for now, and at {target} once the pond has recovered", a)
        else
            advice = hunter and T("Hunting pauses at {floor}", a) or T("Fishing pauses at {floor}", a)
        end
        if wp.lean then advice = advice .. T(" (lean times: the limit is lower for now)")
        elseif wp.young then advice = advice .. T(" (a young village: the limit is gentler this first year)") end
        -- the breed_release plugin's word for this camp (" (hares bred and released here)"), already in the player's
        -- language; nil when that plugin is not running here (2026-12-06)
        if hunter then
            local okn, extra = pcall(function()
                local Dm = Bridge.Domesday
                return (Dm and Dm.ask) and Dm.ask("breed_release.note", wp.path) or nil
            end)
            if okn and type(extra) == "string" and extra ~= "" then advice = advice .. extra end
        end
        -- the herds plugin's word for the village's rumoured or found hidden herd (". Rumour: hares in ..."), already in
        -- the player's language; nil when there is none or that plugin is not running (2026-12-06)
        if hunter then
            local okh, rum = pcall(function()
                local Dm = Bridge.Domesday
                return (Dm and Dm.ask) and Dm.ask("herds.note", wp.path) or nil
            end)
            if okh and type(rum) == "string" and rum ~= "" then advice = advice .. rum end
        end
    end
    return T("{label}: {stock}. {advice}", { label = label, stock = stockText, advice = advice }), { label = label, stock = stockText, advice = advice }
end

-- For the building's panel (the workshop_expertise module shows it on the People tab, under its summary).
-- Returns nil for anything that is not a hunting camp or fishing hut this module looks after; else the whole
-- line, and its parts { label = "Pond", stock = "105 of 390 fish", advice = "..." }. No effect on the game.
function Bridge.stewardshipLine(building)
    local ok, text, parts = pcall(function()
        if not CONFIG.ENABLED or not valid(building) then return nil end
        local path = pathOf(building)
        if not path then return nil end
        for _, wp in ipairs(S.workplaces or {}) do
            if wp.path == path then return composeLine(wp) end
        end
        return nil
    end)
    if ok then return text, parts end
    return nil
end

-- ---------------------------------------------------------------- the core's copy of the records per save
-- The core keeps a copy of data/stewardship.lua with every save the game writes and puts the right one back
-- when a save is loaded. For that it calls the two functions below (see records in Bridge.mods).

-- The game is writing a save: put the records on disk now if anything changed since the last write (the
-- ordinary flush may wait a minute for the slow-changing parts). Plain Lua, nothing is asked of the game,
-- and it never throws.
local function flushRecords()
    pcall(function()
        if S.dirty or S.dirtyNow then S.dirtyNow = true; flush() end
    end)
end

-- The record file was just replaced (or taken away) because a save was loaded: forget what was read from it
-- and what was remembered about the world before (the workplaces with the stock last seen, which the
-- regrowth log compares with, and the day last seen). Nothing is
-- written, neither on disk nor on a workplace. The next tick looks at the town afresh and reads the file
-- again, as after a start; which pauses are this module's own is known from that file alone (D.paused).
local function reloadRecords()
    S.data = nil
    S.dirty, S.dirtyNow = false, false                             -- nothing of the old records may be written
    S.workplaces = {}
    S.missing, S.missingLevel = {}, nil                            -- who was missed before says nothing about these records
    S.world, S.levelName, S.scPath, S.tcPath = false, nil, nil, nil
    S.absDay, S.absLevel = nil, nil
    S.daysTotal, S.people, S.youngShare, S.youngWhy = nil, nil, nil, nil    -- read again by the next scan (the easing waits for it)
    S.rescan = true
end

-- evaluate and live are exposed for dry tests with stand-in objects (set wp.b, wp.clumps and live.sc yourself)
Bridge.mods["stewardship"] = {
    tick = tick, evaluate = evaluate, live = live, config = CONFIG, composeLine = composeLine,
    records = { files = { "stewardship.lua" }, flush = flushRecords, reload = reloadRecords },
}

function Bridge.commands.stewardship_status()
    local out = {}
    local D = S.world and levelData() or { paused = {}, growth = {}, override = {} }
    for _, wp in ipairs(S.workplaces or {}) do
        local growth = {}
        for _, g in ipairs(D.growth[wp.key] or {}) do growth[#growth + 1] = "day " .. g.day .. ": " .. g.from .. " -> " .. g.to end
        out[#out + 1] = {
            workplace = wp.kind, region = wp.regionName, id = wp.key,
            stockNow = wp.stock or 0, stockFull = wp.max or 0,
            stockPct = (wp.max or 0) > 0 and math.floor(100 * wp.stock / wp.max + 0.5) or 0,
            herdsInRegion = wp.hunter and #wp.herds or nil,
            enforcedFloor = wp.floor, properFloor = wp.target, hardMinimum = wp.hard, resumesAt = wp.resumeAt,
            floorSharePct = wp.share and math.floor(wp.share * 100 + 0.5) or nil,
            state = wp.state or "not looked at yet",
            lastAction = wp.lastAction,
            pausedByStewardship = wp.ours == true,
            pausedNow = wp.asleep == true,
            playerOverride = wp.override == true,
            workerFamilies = wp.workers or 0,
            experience = {
                rank = wp.rank or 0, rankName = RANK_NAMES[wp.rank or 0],
                gameExpertise = wp.expertise or 0, gameRank = wp.gameRank or 0,
                seniorityRank = wp.seniorRank or 0,
                workedPoints = wp.workedPoints, rankSource = wp.rankSource or "not looked at yet",
            },
            regrowthSeen = growth,
        }
    end
    return {
        enabled = CONFIG.ENABLED, enforcing = CONFIG.ENABLED and CONFIG.ENFORCE,
        worldLoaded = S.world and true or false,
        ticks = S.tickNo, lastTickMs = S.tickMs or 0, pausesMade = S.pauses or 0,
        lever = "pausing the workplace (the game's own pause); no fish or animals are ever added",
        gameLimits = "the game's own hunting limit cannot be read or changed from here and it has no fishing limit; this module only adds pauses, so it is never looser than the game's limit",
        rule = string.format("floor %.0f%% of full for novices to %.0f%% for masters; hard minimum %.0f%% and %.0f animals; wake at floor + %.0f%%",
            CONFIG.FLOOR_SHARE_NOVICE * 100, CONFIG.FLOOR_SHARE_MASTER * 100, CONFIG.HARD_MIN_SHARE * 100,
            CONFIG.HARD_MIN_ANIMALS, CONFIG.RESUME_BAND_SHARE * 100),
        youngEasing = S.youngShare and ("on: " .. tostring(S.youngWhy)) or ("off: " .. tostring(S.youngWhy or "not looked yet")),
        startRichness = (S.world and type(D.richness) == "table") and string.format("%s (score %.2f) in %s on day %s: %d herds of %d hares when full (%d now), %d fish clumps of %d fish when full (%d now); soil not read",
            tostring(D.richness.level), tonumber(D.richness.score) or 0, tostring(D.richness.region), tostring(D.richness.day), D.richness.herds or 0, D.richness.hares or 0,
            D.richness.haresNow or 0, D.richness.clumps or 0, D.richness.fish or 0, D.richness.fishNow or 0) or "not read yet",
        homeError = S.homeError,
        leanTimes = (S.world and leanWords(activeLean(D))) or "not in force",
        leanTimesLast = (S.world and type(D.leanLast) == "table") and (leanWords(D.leanLast) .. "; " .. tostring(D.leanLast.ended or "")) or nil,
        leanWarnings = (S.world and type(D.lean) == "table" and type(D.lean.notes) == "table") and D.lean.notes
            or ((S.world and type(D.leanLast) == "table" and type(D.leanLast.notes) == "table") and D.leanLast.notes or nil),
        workplaces = out,
    }
end

-- ---------------------------------------------------------------- lean times: the services (asked by the village events)
-- stewardship.leanFloor { pct = 25, hardMin = 4, untilDay = <daysTotal>, by = "events", why = "..." }: lower the floor
-- until that day; the rule runs at once, so a camp or hut this module rests whose stock is above the new floor wakes
-- now (setSleep(false), the proven lever). { off = true, why = "..." }: the usual rule back now.
-- Returns { ok, woke, wokeList, stillResting, untilDay } or { ok = false, error }. Plain values only.
local function leanFloor(args)
    args = type(args) == "table" and args or {}
    if not CONFIG.ENABLED then return { ok = false, error = "stewardship is switched off" } end
    if not CONFIG.LEAN_ALLOWED then return { ok = false, error = "lean times are not allowed (the stewardship setting LEAN_ALLOWED)" } end
    if not S.world then return { ok = false, error = "no town looked at yet (try again in a few seconds)" } end
    local D = levelData()
    local day = S.daysTotal
    if args.off then
        if type(D.lean) ~= "table" then return { ok = true, did = "no lean times were in force" } end
        D.lean.ended = "day " .. tostring(day or "?") .. ": " .. tostring(args.why or "called off")
        D.leanLast, D.lean = D.lean, nil
        save(true)
        local okt, errt = pcall(tick)
        return { ok = true, did = "the usual floor is back", error = (not okt) and tostring(errt) or nil }
    end
    local pct = tonumber(args.pct)
    if not pct or pct < 5 or pct > 95 then return { ok = false, error = "pct must be 5 to 95" } end
    local untilDay = tonumber(args.untilDay)
    if not day then return { ok = false, error = "the game day is not known yet (try again in a few seconds)" } end
    if not untilDay or untilDay <= day then return { ok = false, error = "untilDay must be a later game day (today is " .. day .. ")" } end
    D.lean = { pct = math.floor(pct + 0.5), hardMin = tonumber(args.hardMin) and math.max(1, math.floor(tonumber(args.hardMin))) or nil,
        untilDay = math.floor(untilDay), since = day, by = tostring(args.by or "?"), why = tostring(args.why or ""), warned = {}, notes = {} }
    save(true)
    Bridge.log("stewardship: lean times: " .. leanWords(D.lean))
    local before = {}
    for _, wp in ipairs(S.workplaces or {}) do if wp.ours and wp.asleep then before[wp.key] = wp end end
    local okt, errt = pcall(tick)                         -- the rule at once (wakes with setSleep(false), as always)
    local woke, still = {}, {}
    for _, wp in ipairs(S.workplaces or {}) do
        if before[wp.key] then
            local what = wp.kind .. " in " .. tostring(wp.regionName) .. " (" .. whole(wp.stock) .. " of " .. whole(wp.max) .. ")"
            if wp.asleep then still[#still + 1] = what .. ": " .. tostring(wp.state) else woke[#woke + 1] = what end
        end
    end
    return { ok = true, woke = #woke, wokeList = woke, stillResting = still, untilDay = D.lean.untilDay, error = (not okt) and tostring(errt) or nil }
end
-- stewardship.leanState: { active, pct, hardMin, untilDay, since, by, warnings, last } (reads only)
local function leanState()
    if not S.world then return { active = false, known = false } end
    local D = levelData()
    local L = activeLean(D)
    local out = { active = L ~= nil, known = true, today = S.daysTotal, last = type(D.leanLast) == "table" and (leanWords(D.leanLast) .. "; " .. tostring(D.leanLast.ended or "")) or nil }
    if L then
        out.pct, out.hardMin, out.untilDay, out.since, out.by = L.pct, L.hardMin, L.untilDay, L.since, L.by
        out.warnings = type(L.notes) == "table" and #L.notes or 0
    end
    return out
end
-- stewardship.rested { pct, hardMin }: the camps and huts this module rests now, as plain values from the last tick; with
-- pct, also what lean times at that percent would do (wouldWake). Reads only.
local function rested(args)
    args = type(args) == "table" and args or {}
    local out = {}
    local pct = tonumber(args.pct)
    for _, wp in ipairs(S.workplaces or {}) do
        local max, stock = tonumber(wp.max) or 0, tonumber(wp.stock) or 0
        if wp.ours and wp.asleep and max > 0 then
            local e = { kind = wp.kind, hunter = wp.hunter == true, region = tostring(wp.regionName), key = wp.key, stock = whole(stock), max = whole(max),
                floor = wp.floor, resumeAt = wp.resumeAt, hard = wp.hard, pctNow = math.floor(100 * stock / max + 0.5) }
            if pct then
                local _, hard, target = rule(wp.rank or 0, max, wp.hunter, { pct = pct, hardMin = args.hardMin }, S.youngShare)
                local band = math.max(CONFIG.RESUME_BAND_MIN, ceil(CONFIG.RESUME_BAND_SHARE * max))
                e.leanFloor, e.leanHard = target, hard
                e.wouldWake = stock >= math.min(target + band, max) and stock > hard
            end
            out[#out + 1] = e
        end
    end
    return out
end

-- on the platform: this feature's answers as named services (the old Bridge.* names route through the core)
if Bridge.Domesday and Bridge.Domesday.provide then
    Bridge.Domesday.provide("stewardship.line", "stewardship", Bridge.stewardshipLine, "stewardshipLine")
end

-- ---------------------------------------------------------------- the plugin (PLATFORM.md phase 5)
-- Everything above is the module mod_stewardship.lua as it was until 2026-12-01, unchanged. This part makes it a built-in
-- plugin: the plugin's timer runs the module's tick (so the plugin card measures it, and the game-update check still
-- gates it), and the module entry Bridge.mods.stewardship stays under the feature's old name for its records (copied with every
-- save), its settings, the game-update check and the other features that look it up.
local PLUGIN_FEATURE = "stewardship"
return {
    name = PLUGIN_FEATURE,
    title = "Sustainable hunting and fishing",
    version = "2.1.0",
    api = "1",
    feature = PLUGIN_FEATURE,
    about = "Hunting camps and fishing huts pause by themselves when the herd or pond runs low and go back to work once it recovers, so you never wipe out your game or fish.",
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
        -- lean times (the village events' "Lean times" choice asks these; research\hunger_quests.md)
        api.provide("stewardship.leanFloor", leanFloor)
        api.provide("stewardship.leanState", leanState)
        api.provide("stewardship.rested", rested)
        -- start richness (the home region's herds and ponds; research\hunger_quests.md "Fair maps") and the easing now
        api.provide("stewardship.richness", function()
            local D = S.world and levelData() or nil
            local R = D and type(D.richness) == "table" and D.richness or nil
            local out = { known = R ~= nil, people = S.people, young = S.youngShare ~= nil, youngFloorPct = S.youngShare and math.floor(S.youngShare * 100 + 0.5) or nil,
                youngWhy = S.youngWhy }
            if R then for k, v in pairs(R) do out[k] = v end end
            return out
        end)
        api.command("lean", function(args) return leanState(args) end)
    end,

    -- switched off or reloaded: what is only in memory is written, and the module entry goes (Bridge.featureOn then says
    -- "off" for it, so the hooks it registered for the game run go quiet)
    stop = function(api)
        local m = Bridge.mods[PLUGIN_FEATURE]
        -- switched off for good on the Mods page (the loader marks that in Bridge.G.plug.off before it calls stop; not
        -- so on a reload): the camps and huts this mod paused are woken, by the file's own ENABLED = false path (run)
        local P = Bridge.G and Bridge.G.plug
        if type(m) == "table" and m.plugin == PLUGIN_FEATURE and type(P) == "table" and type(P.off) == "table" and P.off[PLUGIN_FEATURE]
            and (not Bridge.featureOn or Bridge.featureOn(PLUGIN_FEATURE)) then
            local was = CONFIG.ENABLED
            CONFIG.ENABLED = false
            pcall(tick)
            CONFIG.ENABLED = was
        end
        if type(m) == "table" and m.plugin == PLUGIN_FEATURE then
            if type(m.records) == "table" and type(m.records.flush) == "function" then pcall(m.records.flush) end
            Bridge.mods[PLUGIN_FEATURE] = nil
        end
    end,
}