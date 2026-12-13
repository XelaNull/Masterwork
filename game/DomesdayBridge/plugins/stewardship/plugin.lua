-- Hunting and fishing: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_stewardship.lua).
-- Stewardship: hunters and fishers may not destroy what they live off.
--
-- RESHAPED 2026-12-13 (approved by the owner). The plugin no longer pauses anybody. It works through the game's own
-- reserve number. The file as it was is kept in research\audit\stewardship_reshape_before_2026-12-13\.
--
-- Why. A reading of the game's code and of the owner's own saves (research\redundancy_audit_2026-12-13\
-- B_herds_woods_fields.md, section 1 and all of "Second round"; knowledge\game\hunting-and-fishing-reserve-limits.md,
-- inside-setsleep.md, fish-regrow-each-spring-month.md) found that this plugin's premise, "the game keeps no usable
-- reserve, so workplaces must be shut", was wrong:
--   * The game keeps a working reserve per region: region:getCraftingConsumptionLimit(330, 318) for small game (by
--     default floor(0.9 x the herd's maxSize)), a twin entry (9, 318) for pelts that no worker reads (it is there for
--     the panel's second row), and (30, 319) for fish or (32, 319) for eel (by default floor(0.7 x the pond's
--     capacity)). A hunter takes an animal only from a herd with MORE heads than the number; a fisher goes to a pond
--     only while its stock is above it. The owner's saves show the fishers stopping at exactly the number, three saves
--     running.
--   * region:setCraftingConsumptionLimit(product, key, n) stores any number with no range check and sets nothing else
--     off. No entry (the tick box unticked: region:setCraftingConsumptionUnlimited(product, key) removes the entry) or
--     a number of zero means no reserve at all: the last animal and the last fish may be taken.
--   * The number is ONE per region and product, for all herds of the region together. It is written once, when the
--     region is settled, and never refreshed. So it goes stale when a herd or pond changes size afterwards: our own
--     save editor did that to the owner's pond (reserve 105, which is floor(0.7 x 150), against a capacity of 390, for
--     which the game's own number would be 273), and two perks do it inside the game (effect 73 enlarges herds, effect
--     105 enlarges ponds).
--   * A drought cuts a fish pond (not eel) to about a fifth of its capacity whatever the reserve says. Fish regrow by
--     40% of what is left on 1 March, 1 April and 1 May. Berries and mushrooms refill every tenth day whatever was
--     left, so they need no floor (this plugin never had one for them, and has none).
--   * building:setSleep(true), this plugin's old lever, is a lay-off, not a rest: every assigned family is unassigned
--     and the workplace's oxen are let go.
--
-- What was DROPPED on 2026-12-13, and why:
--   * setSleep as a lever, in both directions. This file holds no call of it any more. Why: it lays families off and
--     frees oxen, and the game's own reserve stops the hunters and fishers without touching anybody.
--   * The hard minimum that put a workplace back to rest after the player had woken it, the record of "the player
--     woke it" (override), and the resume band (floor + 5%). Why: they only steered the pause. The same two numbers
--     (25% of full, 8 animals) live on as the LEAST number the floor rule gives; they override nothing by themselves.
--   * Waking on switch-off. There is nothing of this plugin's to wake any more.
--   A workplace that the old version put to rest and that is still asleep in a save is NOT woken by this version (no
--   setSleep call at all): its panel line says so, and the player resumes it with the game's own pause button.
--   No berry or mushroom gatherer was ever paused by this plugin; none is now.
--
-- What was KEPT: the floor rule (below), lean times, the first-year easing, the climbing floor of a depleted stock,
-- the start richness, the regrowth log, the words on the workplace's People tab, the status.
--
-- What is NEW:
--   * The floor rule's result is ONE number per region and kind (the highest floor among the region's herds; one
--     number for its pond; one for its eel water), and it is applied by writing the game's own entries: (330, 318)
--     with its twin (9, 318), and (30, 319) or (32, 319). ONLY where the game's number is missing, unticked or below
--     this plugin's floor. A stricter number set by the player always stands. Never above the full herd or pond,
--     never below 1, never on a region that is not the player's, at most once per region and kind per game day, in
--     the plugin's own pass (a timer), never in a hook.
--   * Stale reserves are noticed, shown and mended by the same write: no entry at all; a number above the full size
--     (then nothing can be hunted); a number that is the game's default for a size the herd or pond no longer has
--     (a size this plugin saw earlier; or, for a pond, a whole number of fish per clump, which is how the owner's 105
--     against 390 is told: 15 clumps of 10; that hint alone counts only for a number under the floor). A mended
--     reserve aims at the game's own default for the present size (273 for the owner's pond). A number that is too
--     high is lowered to it at once; one that is too low is raised to it at once where the stock is well, and step by
--     step with the climbing floor where it is depleted, so that a mend does not leave a workplace idle for a year.
--     A number this plugin mended once and that the player put back is the player's own, and stands.
--   * A drought is never read as over-fishing: while the calendar's drought flag is up nothing is written or flagged
--     for a fish pond.
--
-- NOT PROVEN YET, so it does not act by itself (two constants below, set by us only after a watched live test):
--   READ_PROVEN = false   reading the game's number (getCraftingConsumptionLimit, isCraftingConsumptionLimited) has
--                         never run in play. Until true the plugin shows its own floor and the note "the game's own
--                         reserve has not been read yet". The manual step  stewardship_step { step = "game_limits",
--                         go = true }  proves it.
--   WRITE_PROVEN = false  the write is a new kind of call for this mod. Until true the plugin only reads and shows
--                         what it WOULD write. The manual steps  stewardship_step { step = "write_once", region = <n>,
--                         kind = "game"|"fish", value = <n>, go = true }  and  { step = "write_undo", go = true }
--                         prove it (at the end of this file).
--
-- What the game does (checked in the live game, v0.8.117, unless marked "by the code reading"):
--   * Fish: a pond is a set of fish clumps (Resource_Fish_C, .amt / .capacity) belonging to a region. The owner's rich
--     pond is 15 clumps of 26 = 390. Eel waters are Resource_Eel_C (class name from the object listing; the same three
--     fields; counted since 2026-12-13, not yet seen live). All fish clumps of a region count as one pond here: two
--     ponds in one region cannot be told apart by the reads this plugin makes.
--   * Game: a herd is a squad of type Wildlife (units VAMP_Hare_C); .maxSize is the full herd (16 to 18 normal, about
--     26 rich), .originRegion its home, .babyTime its breeding timer. A herd that reaches zero is removed by the game
--     for good (the player's experience; not re-tested). By the code reading a herd needs two animals to breed.
--   * What was tried live earlier wrote to other places and did nothing, as the code reading explains: 318 / 319 as a
--     regional PRODUCTION limit, as a building's target stock, and a limit on good 30. The save's per-building
--     huntingLimit (20 everywhere) is a leftover that nothing reads.
--   * Experience: every building has the game's expertise 0-500 (five ranks of 100). The rank used here is the
--     people's own, from the workshop_expertise module (Bridge.workplaceRank); only without that module is the game's
--     number used. It never writes the game's expertise.
--
-- The rule:
--   floor      = share of the full herd / pond that must stay. Novices keep 60%, masters 50%, in equal steps (the rank
--                of the least practised staffed workplace of that kind in the region counts). The two shares are this
--                plugin's own choice, not an optimum; the game's own defaults (90% and 70%) are stricter, so in a game
--                where the reserves are at their defaults this plugin writes nothing.
--   least      = the floor is never under 25% of full, nor under 8 animals in a herd (lean times may lower both).
--   young      = first-year easing: a young village on a poor start gets a gentler floor by itself.
--   lean       = lean times (the village events' choice): a lower floor for a while. Since this plugin only ever
--                raises the game's number, lean times lower what it would write, not a number already standing.
--   climbing   = a stock already below its floor when first seen gets a floor just under its present size, which only
--                ever climbs (peak minus a small catch) until it reaches the proper floor.
--   One number per region and kind: the highest floor among the region's herds (it protects them all, and stops the
--   hunting of a small herd beside a large one early).
--   Never fights the player upward: a number of the player's at or above the floor stands, whatever it is.

local READ_PROVEN = true          -- PROVEN IN PLAY 2026-12-13: game_limits read 10 for small game in Mistlitz (6 calls, 0 failed);
                                  -- after write_once the read gave 11 and the player saw 11 on the hunting camp's limit tab
local WRITE_PROVEN = true         -- PROVEN IN PLAY 2026-12-13 (needs READ_PROVEN as well): write_once 10 -> 11 was read back
                                  -- and seen on the limit tab. A hunter obeys the MEAT row (330): at 10 the herd was hunted
                                  -- down to 10 again and again while pelts (9) stood at 16; at 11 it held at 11 for six game
                                  -- days. NOT YET RUN IN PLAY: the fish and eel rows (no pond in that game)

local CONFIG = {
    ENABLED = true,               -- false: nothing is read, shown or set. Reserves already set stay as they are (change them on the workplace's limits tab)
    ENFORCE = true,               -- false: advice only; everything is worked out and shown, but the game's reserve is never changed

    FLOOR_SHARE_NOVICE = 0.60,    -- share of the full herd/pond that novices must leave: the reserve this mod wants at least
    FLOOR_SHARE_MASTER = 0.50,    -- the same for masters (ranks in between are equal steps)
    HARD_MIN_SHARE = 0.25,        -- the mod's reserve is never under this share of full, also in lean times and in the first year
    HARD_MIN_ANIMALS = 8,         -- and never under this many animals in a wild herd (not used for fish)

    RECOVERY_CATCH_SHARE = 0.08,  -- while a depleted stock recovers, the reserve follows this far below its peak

    RANK_SIZE = 100,              -- game expertise points per rank (matches the game's ArtisanBrackets)

    SCAN_EVERY_TICKS = 20,        -- look for workplaces, ponds and herds every this many ticks (a tick is 3 s). A scan costs
                                  -- about 10 ms, so once a minute; anything that goes missing forces a scan on the next tick anyway
    SQUAD_ID_SCAN = 1000,         -- squad ids examined when looking for herds (highest id seen so far: 342)
    SAVE_EVERY_SECONDS = 60,      -- write slow-changing data (the regrowth log) at most this often
    GROWTH_LOG = 8,               -- regrowth events remembered per workplace
    LEAN_ALLOWED = true,          -- lean times: the village events' "Lean times" choice may lower the mod's reserve for a while when the village is short of food (false: it is refused)
    YOUNG_EASING = true,          -- first-year easing: while the village is young the mod's reserve is gentler by itself, the more so the poorer its home region is in game and fish
    YOUNG_FLOOR_SHARE = 0.40,     -- a young village's reserve on the poorest start (a rich start keeps the usual one; in between, in proportion to the start richness)
    YOUNG_PEOPLE = 60,            -- a village of fewer people than this counts as young (the companies' EARLY_PEOPLE)
    YOUNG_DAYS = 365,             -- and only within this many game days of the game's start
    RICH_HARES_FULL = 32,         -- start richness: this many hares (the home region's herds when full, together) count as a rich hunt
    RICH_FISH_FULL = 400,         -- start richness: this many fish (the home region's ponds when full, together) count as a rich catch
    RICH_HERD_WEIGHT = 0.55,      -- the herds' share of the start richness score; the ponds have the rest (the soil is not read: no cheap live read)
    RICHNESS_EVERY_DAYS = 10,     -- the home region's herds and ponds are counted again after this many game days
}
-- (Retired 2026-12-13 with the pause: RESUME_BAND_SHARE and RESUME_BAND_MIN. A value a player saved for them is simply
-- not read any more: Bridge.applySettings takes only the keys that are in CONFIG.)
if Bridge.applySettings then Bridge.applySettings("stewardship", CONFIG) end   -- the player's own values from data/settings.lua

local JOB_HUNTER, JOB_FISHER = 3, 66       -- buildingStats.job (EUnitRole): row 14 "Hunting camp", row 59 "Fisherman's Hut"
local SQUAD_WILDLIFE = 5                   -- ESquadType::Wildlife
-- (the same five words the workshop_expertise and animal_handling modules use for ranks 0 to 4)
local RANK_NAMES = { [0] = "novice", [1] = "apprentice", [2] = "journeyman", [3] = "expert", [4] = "master" }
local FILE = Bridge.data .. "stewardship.lua"
-- A record is dropped only when its workplace, herd or pond was missing from this many looks at the town in a row
-- AND for this many ticks (2 minutes): one look that comes up short must not cost a record (see scan).
local FORGET_AFTER_LOOKS = 3
local FORGET_AFTER_TICKS = 40

-- The game's own reserve, by the code reading (untested in play). Goods: 330 small game, 9 pelts, 30 fish, 32 eel;
-- keys: 318 hunting_limit, 319 fishing_limit (ManorLords_enums.hpp, EItemType). The functions of this table follow
-- further down (the rule's verdict, the reads, the one write, the manual steps).
local GAME_LIMITS = {
    REGION_CLASS = "/Script/ManorLords.Region",
    MEAT = 330, PELTS = 9, FISH = 30, EEL = 32, HUNT_KEY = 318, FISH_KEY = 319,
    -- { producedGoodType, goodType, what it is }: the six reads of the manual read step
    ASKS = { { 330, 318, "small game (330) under hunting_limit (318)" }, { 30, 319, "fish (30) under fishing_limit (319)" },
        { 32, 319, "eel (32) under fishing_limit (319)" } },
    HERD_DEFAULT_SHARE = 0.9, POND_DEFAULT_SHARE = 0.7,     -- the game's defaults by the code reading (untested in play)
    REPAIR_TO_DEFAULT = true,     -- a stale reserve is mended to the game's own default for the present size (false: to this plugin's floor)
    SIZES_KEPT = 6,               -- full sizes remembered per region and kind (to know a default of an earlier size)
}

Bridge.G.stewardship = Bridge.G.stewardship or {}
local S = Bridge.G.stewardship
S.tickNo = S.tickNo or 0
S.workplaces = S.workplaces or {}
S.reserves = S.reserves or {}      -- one entry per region and product of the player's that has a camp or hut (see buildReserves)
S.maxSquadId = S.maxSquadId or 0
S.missing = S.missing or {}        -- record key -> { since = tick first missed, looks = looks in a row without it }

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

local function save(now)
    if now then S.dirtyNow = true else S.dirty = true end
end

-- Per-map record:
--   floor    the climbing floor per herd or pond ("<region>|<product>#<squad id, pond or eel>")
--   reserve  per region and product ("<region>|<product>"): the last write of the pass (day, value, old, oldLimited,
--            why, ok), what was mended (mended = { from, full }) and the full sizes seen (sizes)
--   growth   the regrowth log per workplace
--   paused   LEFTOVER of the version before 2026-12-13: the workplaces that version put to rest. Read only to tell
--            the player; an entry goes when the workplace is found awake or is gone.
--   lean, leanLast, richness
-- (A file of an older version also holds worked, override and floors keyed by workplace; override is taken out on
-- sight, the old floors are forgotten like any record whose owner is gone.)
-- (The map's name costs a search through every object each time it is asked for, 0.2 ms: it is asked for
-- once per scan and remembered in S.levelName.)
local function levelData()
    local data = loadData()
    local level = S.levelName or tostring(Bridge.levelName() or "?")
    local D = data[level]
    if type(D) ~= "table" then D = {}; data[level] = D end
    for _, k in ipairs({ "paused", "floor", "growth", "reserve" }) do
        if type(D[k]) ~= "table" then D[k] = {} end
    end
    if D.override ~= nil then D.override = nil; save(false) end
    return D
end

local function flush()
    if not (S.dirtyNow or (S.dirty and os.time() - (S.lastSave or 0) >= CONFIG.SAVE_EVERY_SECONDS)) then return end
    Bridge.atomicWrite(FILE, "-- stewardship: per map, the reserves this module set and what it has learned\nreturn " .. ser(S.data or {}, "") .. "\n")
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
    wp.clumps, wp.eels = {}, {}
    for _, p in ipairs(wp.clumpPaths or {}) do
        local f = find(p)
        if f then wp.clumps[#wp.clumps + 1] = f else whole = false end
    end
    for _, p in ipairs(wp.eelPaths or {}) do
        local f = find(p)
        if f then wp.eels[#wp.eels + 1] = f else whole = false end
    end
    if not wp.b then whole = false end
    if not whole then S.rescan = true end      -- something is gone: do nothing with this workplace until the next scan
    return whole
end

local function detach(wp)
    wp.b, wp.clumps, wp.eels = nil, nil, nil
end

local function ceil(v) return math.floor(v + 0.9999) end
local function whole(v) return math.floor((tonumber(v) or 0) + 0.5) end   -- a head count is shown without decimals
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end

local function rankFrom(points, size)
    local r = math.floor((tonumber(points) or 0) / size)
    if r < 0 then r = 0 elseif r > 4 then r = 4 end
    return r
end

-- One entry per region and product that a camp or hut of the player's works: the unit the game's reserve number has.
-- { id = "<region>|<product>", regionKey, regionName, regionPath, kind = "game" | "fish", product (330, 30 or 32),
--   key (318 or 319), twin (9 for game: the pelts row), wps = the workplaces of that kind in the region }.
-- An entry that was there before the scan is kept (what was read and decided stays known between scans).
local function buildReserves(found)
    local before, list, byId = {}, {}, {}
    for _, R in ipairs(S.reserves or {}) do before[R.id] = R end
    local function add(wp, kind, product)
        local regionKey = (wp.regionName ~= "?" and wp.regionName ~= "") and wp.regionName or wp.regionPath
        local id = regionKey .. "|" .. product
        local R = byId[id]
        if not R then
            R = before[id] or { id = id }
            R.regionKey, R.regionName, R.regionPath, R.kind, R.product = regionKey, wp.regionName, wp.regionPath, kind, product
            R.key = kind == "game" and GAME_LIMITS.HUNT_KEY or GAME_LIMITS.FISH_KEY
            R.twin = kind == "game" and GAME_LIMITS.PELTS or nil
            R.wps = {}
            byId[id] = R
            list[#list + 1] = R
        end
        R.wps[#R.wps + 1] = wp
        return R
    end
    for _, wp in ipairs(found) do
        wp.res = nil
        if wp.regionPath and wp.regionMine then
            if wp.hunter then
                wp.res = add(wp, "game", GAME_LIMITS.MEAT)
            else
                local eel = #wp.eelPaths > 0 and add(wp, "fish", GAME_LIMITS.EEL) or nil
                local pond = (#wp.clumpPaths > 0 or not eel) and add(wp, "fish", GAME_LIMITS.FISH) or nil
                wp.res = pond or eel                    -- the one the workplace's panel line speaks of
            end
        end
    end
    S.reserves = list
end

local function scan()
    S.lastScan = S.tickNo
    S.rescan = false
    local found = {}
    local buildings = FindAllOf("SMBuildingMaster")
    if not buildings or #buildings == 0 then S.world = false; S.levelName = nil; S.workplaces = found; S.reserves = {}; return end
    S.world = true
    S.levelName = tostring(Bridge.levelName() or "?")
    local pc = FindFirstOf("PlayerController")
    local pawn = Bridge.playerPawn and Bridge.playerPawn() or (valid(pc) and pc.Pawn or nil)   -- (not the controller's: that is a villager in walk-about mode)
    if not valid(pawn) then S.workplaces = found; S.reserves = {}; return end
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
                regionPath = hasRegion and pathOf(region) or nil,
                regionMine = hasRegion and region.ownerPawn == pawn or false,      -- the reserve of a region that is not the player's is never touched
                clumpPaths = {}, eelPaths = {}, herds = {},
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
        -- eel waters: the same three fields of the same parent class (class name from the object listing; since 2026-12-13)
        for _, f in ipairs(FindAllOf("Resource_Eel_C") or {}) do
            pcall(function()
                if not f:IsValid() then return end
                local home = f.Region
                for i, wp in ipairs(found) do
                    if not wp.hunter and home == regions[i] then wp.eelPaths[#wp.eelPaths + 1] = pathOf(f) end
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
    buildReserves(found)

    -- forget records whose owner no longer exists (a demolished workplace, a herd that was replaced, a region with no
    -- camp or hut left). Not at the first look that misses one: a look can come up short (a town half loaded or
    -- being left, one building that could not be read), and a record dropped by mistake cannot be had back. So only
    -- after FORGET_AFTER_LOOKS looks in a row without it, the first of them FORGET_AFTER_TICKS ago or longer.
    local D = levelData()
    local alive = { paused = {}, growth = {}, floor = {}, reserve = {} }
    for _, wp in ipairs(found) do alive.paused[wp.key], alive.growth[wp.key] = true, true end
    for _, R in ipairs(S.reserves) do
        alive.reserve[R.id] = true
        for _, wp in ipairs(R.wps) do
            if R.kind == "game" then
                for _, h in ipairs(wp.herds) do alive.floor[R.id .. "#" .. h.id] = true end
            else
                alive.floor[R.id .. "#" .. (R.product == GAME_LIMITS.EEL and "eel" or "pond")] = true
            end
        end
    end
    local was = (S.missingLevel == S.levelName and type(S.missing) == "table") and S.missing or {}
    local missing = {}
    for name, set in pairs(alive) do
        for key in pairs(D[name]) do
            local mk = name .. ":" .. tostring(key)
            if not set[key] then
                local m = type(was[mk]) == "table" and was[mk] or nil
                missing[mk] = { since = m and tonumber(m.since) or S.tickNo, looks = (m and tonumber(m.looks) or 0) + 1, name = name, key = key }
            end
        end
    end
    S.missing, S.missingLevel = missing, S.levelName
    for _, m in pairs(missing) do
        if m.looks >= FORGET_AFTER_LOOKS and S.tickNo - m.since >= FORGET_AFTER_TICKS then
            if D[m.name][m.key] ~= nil then D[m.name][m.key] = nil; save(false) end
        end
    end
end

-- Present and full size of what a workplace lives off, as plain numbers:
--   a camp: one entry per herd of its region { id = squad id, now, full }
--   a hut:  the pond (all fish clumps of the region together) and the eel water, each a list of none or one entry
--           { id = "pond" | "eel", now, full, clumps }
local function measure(wp)
    if wp.hunter then
        local sc = live.sc
        if #wp.herds > 0 and not valid(sc) then error("the game's squad list could not be reached", 0) end
        local list = {}
        for _, h in ipairs(wp.herds) do
            local handle = { Value = h.id }
            if sc:IsValidSquad(handle) then
                if h.max > 0 then list[#list + 1] = { id = h.id, now = tonumber(sc:GetSquadUnitCount(handle)) or 0, full = h.max } end
            else
                S.rescan = true
            end
        end
        return list
    end
    local function sum(objs, id)
        local amt, cap, n = 0, 0, 0
        for _, f in ipairs(objs or {}) do
            if valid(f) then amt = amt + (tonumber(f.amt) or 0); cap = cap + (tonumber(f.capacity) or 0); n = n + 1 else S.rescan = true end
        end
        if n == 0 then return {} end
        return { { id = id, now = amt, full = cap, clumps = n } }
    end
    return sum(wp.clumps, "pond"), sum(wp.eels, "eel")
end

-- ---------------------------------------------------------------- lean times (added 2026-12-05)
-- The village events' "Lean times" choice (research\hunger_quests.md): while the village is short of food the player
-- may let the hunters (and fishers) take the stock lower for a while. D.lean = { pct, hardMin (animals, or nil for the
-- usual HARD_MIN_ANIMALS), untilDay (game day, daysTotal), since, by, why, warned = { [key] = day }, notes = { text } }.
-- It is part of this module's records (data\stewardship.lua), so it follows the save. The usual rule comes back on
-- untilDay, or earlier when whoever set it calls it off (the events plugin does once food is no longer short).
-- Since 2026-12-13 a lower floor only lowers what this plugin WOULD write: it never lowers a number that already
-- stands in the game, its own included (the write only ever raises; see the head of this file).
local function activeLean(D)
    local L = D and D.lean
    if type(L) ~= "table" or not CONFIG.LEAN_ALLOWED or not tonumber(L.pct) then return nil end
    return L
end
-- share, least floor and target floor for a workplace of this rank and full stock, with lean times (or nil) and the
-- first-year easing's share (or nil; it never touches the least floor). The 4th value: whether the easing really
-- lowered the target (the panel says "gentler" only then; audit ST14, 2026-12-06). Unchanged by the reshape of
-- 2026-12-13: what was the hard minimum is now simply the least number the rule gives.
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
    if hard >= max then hard = math.max(0, max - 1) end      -- always below a full stock, or a small herd could never be hunted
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

-- ---------------------------------------------------------------- the game's own reserve: verdict, reads, the one write
-- The game's default reserve for a full size, by the code reading: floor(0.9 x a herd), floor(0.7 x a pond). (The game
-- works in single precision; the small addition keeps 0.7 x 150 at 105 as the owner's save has it.)
function GAME_LIMITS.default(kind, full)
    local share = kind == "game" and GAME_LIMITS.HERD_DEFAULT_SHARE or GAME_LIMITS.POND_DEFAULT_SHARE
    return math.floor(share * (tonumber(full) or 0) + 0.000001)
end

-- The verdict for one region and product, from plain values only (no game access; the tests call it directly):
--   i = { kind = "game" | "fish", limited = the game's entry exists (true / false), limit = the game's number,
--         stocks = { { now, full, clumps } ... } (the region's herds, or its one pond),
--         floor  = this plugin's floor now (the climbing floor of a depleted stock; never above the proper floor),
--         target = the proper floor (what the floor climbs to), climb = the climbing number without that cap,
--         seen = { full sizes this plugin saw earlier }, own = the number this plugin last wrote (or nil),
--         mended = { from, full } the stale number this plugin mended last (or nil), mending = { full } a mend that
--         is under way (or nil), drought = the drought flag for a fish pond }
-- Returns { action = "none" | "write", value, stale = nil | "none" | "above" | "default", was (the size the number
--   is the default of), maybe (the same, when it is only a hint), mending, full, floor, defaultNow, aim, drought, why }.
-- The rule:
--   * no reserve (missing, unticked, zero)         -> the floor
--   * below the floor                              -> the floor
--   * stale (above the full size; the game's default for a size it no longer has)
--                                                  -> mended: the aim is the game's own default for the present size.
--     A number that is too high is lowered to the aim at once. A number that is too low is raised to it at once if
--     the stock is well, and step by step with the climbing number if the stock is depleted (so that a workplace is
--     not left idle for a year by a mend).
--   * anything else at or above the floor stands, whoever set it. Never above the full size, never below 1.
function GAME_LIMITS.decide(i)
    local kind = i.kind == "game" and "game" or "fish"
    local full, clumps, present = 0, 0, {}
    for _, s in ipairs(i.stocks or {}) do
        local f = whole(s.full)
        if f >= 1 then present[f] = true end
        if f > full then full, clumps = f, math.floor(tonumber(s.clumps) or 0) end
    end
    local out = { action = "none", full = full }
    if full < 1 then out.why = "no herd or pond here: nothing to protect"; return out end
    local what = kind == "game" and "herd" or "pond"
    local floor = clamp(whole(i.floor), 1, full)
    local target = clamp(whole(i.target or i.floor), floor, full)
    local climb = math.max(floor, whole(i.climb or i.floor))
    local dNow = GAME_LIMITS.default(kind, full)
    local aim = clamp(GAME_LIMITS.REPAIR_TO_DEFAULT and math.max(dNow, target) or target, 1, full)   -- what a mended reserve is
    local step = clamp(math.min(aim, climb), 1, full)                                                -- how far a raise goes today
    out.floor, out.defaultNow, out.aim = floor, dNow, aim
    if i.drought then
        out.drought = true
        out.why = "drought: the game's weather has cut the pond (to about a fifth of full, whatever the reserve says). That is not over-fishing: nothing is mended or flagged until the drought flag is down"
        return out
    end
    local limit = math.floor(tonumber(i.limit) or 0)
    if i.limited ~= true or limit <= 0 then
        out.action, out.value, out.stale = "write", floor, "none"
        out.why = "no reserve is set in the game (the entry is missing, unticked or zero), so the last " .. (kind == "game" and "animal" or "fish") ..
            " may be taken: this plugin's floor " .. floor .. " is due"
        return out
    end
    local own = tonumber(i.own)
    local mended = type(i.mended) == "table" and i.mended or nil
    local putBack = mended ~= nil and tonumber(mended.from) == limit and tonumber(mended.full) == full
    if limit > full then
        if putBack then
            out.why = "the reserve " .. limit .. " is above the full " .. what .. " (" .. full .. "), so nothing is taken. This plugin mended it once and it was put back: it is your own number and stands"
            return out
        end
        out.action, out.value, out.stale = "write", aim, "above"
        out.why = "the game's reserve " .. limit .. " is above the full " .. what .. " (" .. full .. "), so nothing can be taken: mended to " .. aim ..
            (aim == dNow and ", the game's own default for this size" or "")
        return out
    end
    local inStep = false
    for size in pairs(present) do if GAME_LIMITS.default(kind, size) == limit then inStep = true end end
    -- is it the game's default for a size the herd or pond no longer has?
    local was, how = nil, nil
    if not inStep and limit ~= own and not putBack then
        for _, size in ipairs(type(i.seen) == "table" and i.seen or {}) do
            size = whole(size)
            if size >= 1 and not present[size] and GAME_LIMITS.default(kind, size) == limit then was, how = size, "seen"; break end
        end
        if not was and kind == "fish" and clumps > 0 then
            -- a pond the game made holds the same whole number of fish in every clump (the owner's: 15 clumps of 10,
            -- reserve 105; our save editor then made it 15 clumps of 26)
            for k = 1, 2000 do
                local size = clumps * k
                local d = GAME_LIMITS.default(kind, size)
                if d > limit then break end
                if d == limit and not present[size] then was, how = size, "clumps"; break end
            end
        end
    end
    local staleWords = was and ("the game's reserve " .. limit .. " is the game's default for a " .. what .. " of " .. was ..
        (how == "seen" and " (a size this plugin saw here earlier)" or (" (" .. clumps .. " clumps of " .. math.floor(was / clumps) .. ")")) ..
        "; this " .. what .. " now holds up to " .. full .. ", for which the game's own number would be " .. dNow) or nil
    -- a size by the clumps alone is proof enough only for a number that is under the proper floor anyway
    if was and how == "clumps" and limit >= target then out.maybe, was = was, nil end
    -- a mend under way: the number is this plugin's own last step towards the aim
    local mending = (not was) and (not inStep) and own ~= nil and limit == own and type(i.mending) == "table" and tonumber(i.mending.full) == full and limit < aim
    if was or mending then
        if was then out.stale, out.was = "default", was end
        if mending then out.mending = true end
        local words = was and staleWords or ("a stale reserve is being mended: " .. limit .. " so far, the aim is " .. aim)
        if was and how == "seen" and limit > aim then
            out.action, out.value = "write", aim
            out.why = words .. ": mended to " .. aim
        elseif limit < step then
            out.action, out.value = "write", step
            out.why = words .. ": " .. (step == aim and ("mended to " .. aim) or ("raised to " .. step .. " for now, since the " .. what .. " is depleted; the aim is " .. aim))
        else
            out.why = words .. (limit < aim and (": the " .. what .. " is depleted, so the reserve is raised step by step as it recovers (the aim is " .. aim .. ")") or ": it stands")
        end
        return out
    end
    if limit < floor then
        out.action, out.value = "write", floor
        out.why = "the game's reserve " .. limit .. " is below this plugin's floor " .. floor .. ": raised to the floor"
        return out
    end
    out.why = (inStep and ("in step: the game's reserve " .. limit .. " is the game's own default for this " .. what .. " of " .. full))
        or (limit == own and ("the game's reserve " .. limit .. " is the number this plugin set, and it is not below the floor " .. floor))
        or (putBack and ("the reserve " .. limit .. " was mended by this plugin once and put back: it is your own number and stands"))
        or ("the game's reserve " .. limit .. " is not below this plugin's floor " .. floor .. ": a stricter number stands") ..
            (out.maybe and ("; it would also be the game's default for a " .. what .. " of " .. out.maybe .. ", but that alone is no proof that it is stale") or "")
    return out
end

-- One region of the PLAYER's by its path: found afresh, its class checked, its owner checked. nil and why otherwise.
function GAME_LIMITS.region(path, pawn)
    if not valid(pawn) then return nil, "the player's pawn was not found" end
    local r = find(path)
    if not r then return nil, "the region was not found" end
    local cls = find(GAME_LIMITS.REGION_CLASS)
    if not cls then return nil, "the class " .. GAME_LIMITS.REGION_CLASS .. " was not found" end
    local okc, isRegion = pcall(function() return r:IsA(cls) end)
    if not okc or isRegion ~= true then return nil, "the object is not a region (" .. GAME_LIMITS.REGION_CLASS .. ")" end
    local oko, mine = pcall(function() return r.ownerPawn == pawn end)
    if not oko or mine ~= true then return nil, "the region is not yours" end
    return r
end

-- The game's number and whether the entry exists, as a plain number and true / false; or nil and why. Two reads, each
-- in its own pcall. THESE ARE THE READS THAT READ_PROVEN GUARDS (the manual steps make them on go = true).
function GAME_LIMITS.read(region, product, key)
    local okl, v = pcall(function() return region:getCraftingConsumptionLimit(product, key) end)
    if not okl then return nil, "getCraftingConsumptionLimit failed: " .. tostring(v) end
    if type(v) ~= "number" then return nil, "getCraftingConsumptionLimit answered a " .. type(v) .. ", not a number" end
    local limit = math.floor(v)
    local okb, y = pcall(function() return region:isCraftingConsumptionLimited(product, key) end)
    if not okb then return nil, "isCraftingConsumptionLimited failed: " .. tostring(y) end
    if type(y) ~= "boolean" then return nil, "isCraftingConsumptionLimited answered a " .. type(y) .. ", not true or false" end
    return { limit = limit, limited = y }
end

-- THE ONE WRITE (WRITE_PROVEN guards it in the pass; the manual step write_once makes it on go = true).
-- spec = { product, key, twin (or nil), regionName }. Reads the old state first (without it nothing is written: an
-- undo must be possible), writes a line to the log file BEFORE the call, calls
--     region:setCraftingConsumptionLimit(product, key, value)     and, for game, the twin (9, 318) with the same value
-- each in its own pcall, and reads the number back. The caller has checked the region (GAME_LIMITS.region) and the
-- value's range. Returns plain values only:
--   { ok, written (the call went out), value, old = { limit, limited }, twinOld, back = { limit, limited }, twinBack, error }
function GAME_LIMITS.write(region, spec, value, tag)
    value = math.floor(tonumber(value) or 0)
    local out = { ok = false, value = value }
    if value < 1 then out.error = "a reserve below 1 is never written"; return out end
    local old, e1 = GAME_LIMITS.read(region, spec.product, spec.key)
    if not old then out.error = "the old value could not be read (" .. tostring(e1) .. "): nothing was written"; return out end
    out.old = old
    if spec.twin then
        local twinOld, e2 = GAME_LIMITS.read(region, spec.twin, spec.key)
        if not twinOld then out.error = "the twin's old value could not be read (" .. tostring(e2) .. "): nothing was written"; return out end
        out.twinOld = twinOld
    end
    Bridge.log(string.format("stewardship: %s: about to call setCraftingConsumptionLimit(%d, %d, %d)%s on the region %s (it was %d, %s)",
        tostring(tag), spec.product, spec.key, value,
        spec.twin and ((out.twinOld.limited == true and out.twinOld.limit >= value)
            and string.format(" (the twin (%d, %d) stands at %d and is left)", spec.twin, spec.key, out.twinOld.limit)
            or string.format(" and (%d, %d, %d)", spec.twin, spec.key, value)) or "",
        tostring(spec.regionName), old.limit, old.limited and "limited" or "not limited"))
    local okw, ew = pcall(function() region:setCraftingConsumptionLimit(spec.product, spec.key, value) end)
    if not okw then out.error = "setCraftingConsumptionLimit failed: " .. tostring(ew); return out end
    out.written = true            -- the call went out: from here on the old state is worth remembering
    local twinError
    -- the twin is never lowered (FOUND IN PLAY 2026-12-13: meat stood at 10, pelts at 16; writing 11 to both would have
    -- loosened the pelts row, and this plugin only ever raises the game's number)
    if spec.twin and out.twinOld.limited == true and out.twinOld.limit >= value then
        out.twinKept = true
    elseif spec.twin then
        local okt, et = pcall(function() region:setCraftingConsumptionLimit(spec.twin, spec.key, value) end)
        if not okt then twinError = "the twin (" .. spec.twin .. ", " .. spec.key .. ") was not written: " .. tostring(et) end
    end
    local back, e3 = GAME_LIMITS.read(region, spec.product, spec.key)
    out.back = back
    if spec.twin then out.twinBack = GAME_LIMITS.read(region, spec.twin, spec.key) end
    if not back then out.error = "written, but the number could not be read back: " .. tostring(e3); return out end
    if back.limit ~= value or back.limited ~= true then
        out.error = "written, but the game answers " .. tostring(back.limit) .. " (" .. (back.limited and "limited" or "not limited") .. "), not " .. value
        return out
    end
    out.ok, out.error = twinError == nil, twinError
    return out
end

-- ---------------------------------------------------------------- the pass: each workplace, then each region and kind
-- A look at one workplace (attached for this tick): what it lives off, who works there, the regrowth log. Reads only.
local function evaluate(wp, D)
    local b, key = wp.b, wp.key
    if not b:IsValid() then S.rescan = true; return end
    local a, c = measure(wp)
    if wp.hunter then wp.herdStocks, wp.pondStocks, wp.eelStocks = a, {}, {}
    else wp.herdStocks, wp.pondStocks, wp.eelStocks = {}, a, c end
    -- the stock the panel line and the regrowth log speak of: the herd nearest to empty; the pond (the eel water where
    -- there is no pond)
    local stock, max = 0, 0
    if wp.hunter then
        local best
        for _, s in ipairs(a) do
            if not best or s.now / s.full < best.now / best.full then best = s end
        end
        if best then stock, max = best.now, best.full end
    else
        local s = a[1] or c[1]
        if s then stock, max = s.now, s.full end
    end
    local asleep = b.sleep == true
    local workers = tonumber(b.numActiveWorkerFamilies) or 0
    local built = b.Data.constructed == true
    wp.stock, wp.max, wp.asleep, wp.workers, wp.built = stock, max, asleep, workers, built

    -- a leftover of the version before 2026-12-13: a workplace that version put to rest. It is not woken (this
    -- version calls no setSleep); the panel line tells the player. Found awake, the leftover is forgotten.
    if D.paused[key] then
        if asleep then wp.oldPause = true
        else D.paused[key] = nil; wp.oldPause = false; save(true) end
    else
        wp.oldPause = false
    end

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

    -- regrowth log (what the stock gains on its own)
    if wp.lastStock and stock > wp.lastStock and max > 0 then
        local log = D.growth[key]
        if type(log) ~= "table" then log = {}; D.growth[key] = log end
        log[#log + 1] = { day = S.absDay or 0, from = wp.lastStock, to = stock }
        while #log > CONFIG.GROWTH_LOG do table.remove(log, 1) end
        save(false)
    end
    wp.lastStock = stock
    wp.error = nil
    wp.lookTick = S.tickNo
end

-- has the pass already written (or tried to write) this region and kind on this game day?
local function wroteToday(R, D)
    for _, o in ipairs(S.reserves) do
        if o.regionKey == R.regionKey and o.kind == R.kind then
            local rec = D.reserve[o.id]
            if type(rec) == "table" and tonumber(rec.day) == S.daysTotal then return true end
        end
    end
    return false
end

-- One region and kind: the floor rule's ONE number, the game's number (once reading is proven), the verdict, and
-- (once writing is proven) the write. pawn: the player's pawn of this tick.
local function evaluateReserve(R, D, pawn)
    R.decision, R.whyNot, R.error = nil, nil, nil
    local hunter = R.kind == "game"
    -- the stocks, as plain numbers from this tick's look at one of the region's workplaces (they all see the same)
    local src
    for _, wp in ipairs(R.wps) do if wp.lookTick == S.tickNo then src = wp; break end end
    if not src then R.state = "nothing done: no workplace of this region could be looked at"; R.acting = false; return end
    local stocks = hunter and src.herdStocks or (R.product == GAME_LIMITS.EEL and src.eelStocks or src.pondStocks)
    R.stocks = {}
    for _, s in ipairs(stocks or {}) do
        if whole(s.full) >= 1 then R.stocks[#R.stocks + 1] = { id = s.id, now = whole(s.now), full = whole(s.full), clumps = s.clumps } end
    end
    if #R.stocks == 0 then
        R.floor, R.target, R.hard, R.share, R.full, R.game = nil, nil, nil, nil, 0, nil
        R.state = hunter and "no wild herd lives in this region: nothing to protect" or "no fish pond in this region: nothing to protect"
        R.acting = false
        return
    end
    -- who works here: the least practised of the built, staffed, unpaused workplaces sets the floor (the highest one)
    local rank, working = nil, 0
    for _, wp in ipairs(R.wps) do
        if wp.lookTick == S.tickNo and wp.built and (wp.workers or 0) > 0 and not wp.asleep then
            working = working + 1
            if not rank or (wp.rank or 0) < rank then rank = wp.rank or 0 end
        end
    end
    if not rank then
        for _, wp in ipairs(R.wps) do
            if wp.lookTick == S.tickNo and (not rank or (wp.rank or 0) < rank) then rank = wp.rank or 0 end
        end
    end
    rank = rank or 0
    R.rank = rank

    -- the floor rule per herd (or for the pond), with the climbing floor; the region's ONE number is the highest
    local lean = activeLean(D)
    local floor, target, hard, full, share, young, climb = 0, 0, 0, 0, nil, false, 0
    for _, s in ipairs(R.stocks) do
        local sh, h, t, eased = rule(rank, s.full, hunter, lean, S.youngShare)
        local catch = math.max(1, math.floor(CONFIG.RECOVERY_CATCH_SHARE * s.full + 0.5))
        local skey = R.id .. "#" .. tostring(s.id)
        -- the floor of this stock: the target, or for a stock found depleted a ratchet that follows its recovery upward
        local f = math.max(tonumber(D.floor[skey]) or h, s.now - catch, h)
        if f > climb then climb = f end                      -- (the climbing number before the proper floor caps it: a mend climbs on to its own aim)
        if f > t then f = t end
        if D.floor[skey] ~= f then D.floor[skey] = f; save(false) end
        s.floor, s.target = f, t
        if f > floor then floor = f end
        if t > target then target = t end
        if s.full > full then full, hard, share = s.full, h, sh end
        if eased then young = true end
        -- lean times: a stock that falls to the least floor anyway is told once (in the status), per region and kind per lean
        if lean and s.now <= h then
            lean.warned = type(lean.warned) == "table" and lean.warned or {}
            if not lean.warned[R.id] then
                lean.warned[R.id] = S.daysTotal or 0
                lean.notes = type(lean.notes) == "table" and lean.notes or {}
                local text = "day " .. tostring(S.daysTotal or "?") .. ": the " .. (hunter and "herd" or "pond") .. " in " ..
                    tostring(R.regionName) .. " fell to the least floor during lean times (" .. s.now .. " of " .. s.full .. ")"
                lean.notes[#lean.notes + 1] = text
                Bridge.log("stewardship: " .. text)
                save(true)
            end
        end
    end
    floor, target = clamp(floor, 1, full), clamp(target, 1, full)
    R.floor, R.target, R.hard, R.share, R.full, R.climb = floor, target, hard, share, full, climb
    R.lean, R.young = lean ~= nil, S.youngShare ~= nil and young

    -- the full sizes seen here (to know later that a reserve is the default of a size the herd or pond no longer has)
    local rec = D.reserve[R.id]
    if type(rec) ~= "table" then rec = {}; D.reserve[R.id] = rec end
    if type(rec.sizes) ~= "table" then rec.sizes = {} end
    for _, s in ipairs(R.stocks) do
        local known = false
        for _, v in ipairs(rec.sizes) do if v == s.full then known = true end end
        if not known then
            rec.sizes[#rec.sizes + 1] = s.full
            while #rec.sizes > GAME_LIMITS.SIZES_KEPT do table.remove(rec.sizes, 1) end
            save(false)
        end
    end

    R.acting = working > 0
    if working == 0 then
        R.game = nil
        R.state = "no workplace here is built, staffed and awake: nothing to do"
        return
    end
    R.drought = (R.product == GAME_LIMITS.FISH) and S.drought == true     -- (a drought does not cut eel)

    -- the game's own number: read by itself only once that read is proven
    if not READ_PROVEN then
        R.game = nil
        R.state = "showing this plugin's floor " .. floor .. " only: the game's own reserve has not been read yet (READ_PROVEN is false; prove it with stewardship_step { step = \"game_limits\", go = true })"
        return
    end
    local region, whyNot = GAME_LIMITS.region(R.regionPath, pawn)
    if not region then R.game = nil; R.error = whyNot; R.state = "nothing done: " .. tostring(whyNot); return end
    local game, e = GAME_LIMITS.read(region, R.product, R.key)
    if not game then R.game = nil; R.error = e; R.state = "nothing done: the game's reserve could not be read (" .. tostring(e) .. ")"; return end
    R.game = game

    -- a mend under way ends when somebody else changes the number
    if rec.mending and not (rec.ok and rec.value == game.limit) then rec.mending = nil; save(false) end
    local ask = { kind = R.kind, limited = game.limited, limit = game.limit, stocks = R.stocks, floor = floor, target = target, climb = climb,
        seen = rec.sizes, own = rec.ok and rec.value or nil, mended = rec.mended, mending = rec.mending, drought = R.drought }
    local d = GAME_LIMITS.decide(ask)
    R.decision = d
    R.state = d.why
    if d.action ~= "write" then return end

    -- the write: only by the settings, only once proven, at most once per region and kind per game day
    if not CONFIG.ENFORCE then R.whyNot = "advice only (the setting ENFORCE is off)"
    elseif not WRITE_PROVEN then R.whyNot = "writing the game's reserve is not proven yet (WRITE_PROVEN is false): shown only"
    elseif not S.daysTotal then R.whyNot = "the game day is not known"
    elseif wroteToday(R, D) then R.whyNot = "already written (or tried) for this region and kind today: at most once a game day" end
    if R.whyNot then return end

    local res = GAME_LIMITS.write(region, { product = R.product, key = R.key, twin = R.twin, regionName = R.regionName }, d.value, "the pass")
    -- (the day is noted for a try that failed too: a call that fails is not made again every three seconds)
    rec.day, rec.value, rec.why, rec.ok, rec.error = S.daysTotal, d.value, d.why, res.ok == true, res.error
    rec.old, rec.oldLimited = nil, nil
    if res.old then rec.old, rec.oldLimited = res.old.limit, res.old.limited end
    if (d.stale == "above" or d.stale == "default") and res.written then rec.mended = { from = res.old.limit, full = d.full } end
    if d.stale == "default" and res.written then rec.mending = { full = d.full } end
    save(true)
    if res.written then S.writes = (S.writes or 0) + 1 end
    if res.back then
        -- what the status and the panel line say from now on: the verdict on the number as it stands after the write
        R.game = res.back
        ask.limited, ask.limit, ask.own, ask.mended, ask.mending = res.back.limited, res.back.limit, rec.ok and rec.value or nil, rec.mended, rec.mending
        R.decision = GAME_LIMITS.decide(ask)
        R.state = R.decision.why
        if R.decision.action == "write" then R.whyNot = "already written (or tried) for this region and kind today: at most once a game day" end
    end
    R.lastAction = "day " .. tostring(S.daysTotal) .. ": " .. (res.ok and "set" or "tried to set") .. " the game's reserve to " .. d.value ..
        " (it was " .. (res.old and ((res.old.limited and "" or "not limited, ") .. res.old.limit) or "unknown") .. ")" .. (res.error and ("; " .. res.error) or "")
    if not res.ok then R.error = res.error end
end

-- what the status says of a workplace (plain values of the last tick)
local function stateOf(wp)
    if wp.error then return "nothing done: " .. tostring(wp.error) end
    if not wp.lookTick then return "not looked at yet" end
    if (tonumber(wp.max) or 0) <= 0 then
        return wp.hunter and "no wild herd lives in this region: nothing to protect" or "no fish pond in this region: nothing to protect"
    end
    if wp.asleep and wp.oldPause then
        return "paused by an earlier version of this mod, which rested workplaces; this version pauses and wakes nothing: resume it with the game's own pause button"
    end
    if wp.asleep then return "paused by the player: left alone" end
    if not wp.built then return "not built yet" end
    if (wp.workers or 0) <= 0 then return "no workers assigned: nothing to do" end
    local R = wp.res
    if type(R) ~= "table" then return "nothing done: the workplace's region could not be read, or is not yours" end
    return "working: " .. tostring(R.state or "not looked at yet") .. (R.whyNot and (" (" .. R.whyNot .. ")") or "")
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
        -- switched off: nothing is read, shown or set (and nothing is woken: this version never paused anything)
        for _, wp in ipairs(S.workplaces) do wp.error, wp.lookTick, wp.state = nil, nil, "module switched off" end
        for _, R in ipairs(S.reserves) do R.game, R.decision, R.whyNot, R.acting, R.state = nil, nil, nil, false, "module switched off" end
        flush()
        return
    end

    live.sc, live.tc = find(S.scPath), find(S.tcPath)

    -- the game day (for the regrowth log and the once-a-day rule) and the drought flag (the read the journal, the
    -- villager card, the weather plugin and the core's weather view make: the calendar's isDrought)
    pcall(function()
        local tc = live.tc
        if not tc then S.rescan = true; return end
        S.absDay, S.absLevel = tc.Year * 365 + tc.day, S.levelName or Bridge.levelName()
        S.daysTotal = tonumber(tc.daysTotal)
        S.drought = tc.isDrought == true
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
            if not ok then wp.error = tostring(err); S.rescan = true end
        end
        detach(wp)
    end
    local pawn = Bridge.playerPawn and Bridge.playerPawn() or nil
    for _, R in ipairs(S.reserves) do
        local ok, err = pcall(evaluateReserve, R, D, pawn)
        if not ok then R.error = tostring(err); R.state = "nothing done: " .. tostring(err) end
    end
    for _, wp in ipairs(S.workplaces) do
        local R = wp.res
        if type(R) == "table" then wp.floor, wp.target, wp.hard, wp.share = R.floor, R.target, R.hard, R.share end
        wp.state = stateOf(wp)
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
-- One short line, in plain words, on the People tab of a hunting camp or a fishing hut (the workshop_expertise module
-- shows it under its summary): the stock, and what the game's reserve is and whether it fits. Quiet lettering in the
-- game's own panel; no popup, no letter, no line in the game's message log. Worked out from what the last tick left
-- behind (plain values, no game object).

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
    local R = wp.res
    local label = hunter and T("Herd") or T("Pond")
    local stockText, advice
    if max <= 0 then
        stockText = hunter and T("no wild herd in this region") or T("no fish pond in this region")
        advice = T("Nothing here to protect")
    else
        local n = { n = whole(stock), max = whole(max) }
        local eel = (not hunter) and type(R) == "table" and R.product == GAME_LIMITS.EEL
        stockText = hunter and T("{n} of {max} animals", n) or (eel and T("{n} of {max} eels", n) or T("{n} of {max} fish", n))
        local mine = false         -- a number of this mod's own rule is named: the word on lean times or the young village follows
        if wp.asleep and wp.oldPause then
            advice = T("Paused by an earlier version of this mod: resume it with the game's own pause button")
        elseif wp.asleep then
            advice = T("Paused by you")
        elseif (tonumber(wp.workers) or 0) <= 0 then
            advice = T("Nobody is assigned here")
        elseif type(R) ~= "table" or not tonumber(R.floor) then
            return nil                                             -- the region could not be read: no line rather than a wrong one
        elseif type(R.game) ~= "table" then
            advice = T("This mod's reserve would be {floor} (the game's own reserve has not been read yet)", { floor = whole(R.floor) })
            mine = true
        else
            local d = type(R.decision) == "table" and R.decision or {}
            -- a mend aims at the game's own number for this herd or pond; anything else at this mod's proper floor
            local mend = d.stale == "default" or d.stale == "above" or d.mending == true
            local a = { limit = whole(R.game.limit), value = whole(d.value), target = whole(mend and d.aim or R.target), size = whole(d.was) }
            if d.drought then
                advice = T("Drought has cut the pond: the reserve is left alone until it has passed")
            elseif d.stale == "none" then
                advice = hunter and T("No reserve is set in the game: the last animal may be hunted") or T("No reserve is set in the game: the last fish may be caught")
            elseif d.stale == "above" then
                advice = hunter and T("The game's reserve of {limit} is more than the full herd: nothing is hunted", a)
                    or T("The game's reserve of {limit} is more than the full pond: nothing is fished", a)
            elseif d.stale == "default" then
                advice = hunter and T("The game's reserve of {limit} was made for a herd of {size}", a) or T("The game's reserve of {limit} was made for a pond of {size}", a)
            elseif d.action == "write" and not d.mending then
                advice = hunter and T("The game's reserve of {limit} is low for this herd", a) or T("The game's reserve of {limit} is low for this pond", a)
            else
                advice = hunter and T("Hunting stops at {limit} (the game's reserve)", a) or T("Fishing stops at {limit} (the game's reserve)", a)
            end
            if d.action == "write" then
                -- "sets" only when this mod really writes; else "would set"
                local writes = CONFIG.ENFORCE and READ_PROVEN and WRITE_PROVEN
                advice = advice .. (writes and T("; this mod sets it to {value}", a) or T("; this mod would set it to {value}", a))
                if a.value < a.target then
                    advice = advice .. (hunter and T(", and to {target} once the herd has recovered", a) or T(", and to {target} once the pond has recovered", a))
                end
                mine = not mend
            elseif mend and a.limit < a.target then
                -- a stale reserve of a depleted stock: nothing to set today, the next step comes with its recovery
                advice = advice .. (hunter and T("; to be raised to {target} as the herd recovers", a) or T("; to be raised to {target} as the pond recovers", a))
            end
        end
        if mine then
            if R.lean then advice = advice .. T(" (lean times: the limit is lower for now)")
            elseif R.young then advice = advice .. T(" (a young village: the limit is gentler this first year)") end
        end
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
-- regrowth log compares with, the regions' reserves as last read, the day last seen, and the old state a manual
-- write_once remembered: it belongs to the game that was left). Nothing is written, neither on disk nor to the
-- game. The next tick looks at the town afresh and reads the file again, as after a start.
local function reloadRecords()
    S.data = nil
    S.dirty, S.dirtyNow = false, false                             -- nothing of the old records may be written
    S.workplaces, S.reserves = {}, {}
    S.missing, S.missingLevel = {}, nil                            -- who was missed before says nothing about these records
    S.world, S.levelName, S.scPath, S.tcPath = false, nil, nil, nil
    S.absDay, S.absLevel = nil, nil
    S.daysTotal, S.people, S.youngShare, S.youngWhy, S.drought = nil, nil, nil, nil, nil    -- read again by the next scan (the easing waits for it)
    S.manualWrite = nil
    S.rescan = true
end

-- live is exposed for dry tests with stand-in objects
Bridge.mods["stewardship"] = {
    tick = tick, live = live, config = CONFIG, composeLine = composeLine,
    records = { files = { "stewardship.lua" }, flush = flushRecords, reload = reloadRecords },
}
-- for the test kit only: the rule and the verdict as plain functions, and the two "proven" constants (read, and set
-- for a test; in the game they are what this file says)
if Bridge.TESTKIT then
    Bridge.mods["stewardship"].test = {
        rule = rule, decide = GAME_LIMITS.decide, default = GAME_LIMITS.default,
        proven = function(read, write)
            if read ~= nil then READ_PROVEN = read == true end
            if write ~= nil then WRITE_PROVEN = write == true end
            return READ_PROVEN, WRITE_PROVEN
        end,
    }
end

function Bridge.commands.stewardship_status()
    local out = {}
    local D = S.world and levelData() or { paused = {}, growth = {}, reserve = {} }
    for _, wp in ipairs(S.workplaces or {}) do
        local growth = {}
        for _, g in ipairs(D.growth[wp.key] or {}) do growth[#growth + 1] = "day " .. g.day .. ": " .. g.from .. " -> " .. g.to end
        out[#out + 1] = {
            workplace = wp.kind, region = wp.regionName, id = wp.key,
            stockNow = wp.stock or 0, stockFull = wp.max or 0,
            stockPct = (wp.max or 0) > 0 and math.floor(100 * wp.stock / wp.max + 0.5) or 0,
            herdsInRegion = wp.hunter and #wp.herds or nil,
            -- (the names the editor's page reads: the floor now, and the floor once a depleted stock has recovered)
            enforcedFloor = wp.floor, properFloor = wp.target, leastFloor = wp.hard,
            floorSharePct = wp.share and math.floor(wp.share * 100 + 0.5) or nil,
            state = wp.state or "not looked at yet",
            pausedByStewardship = wp.oldPause == true,       -- only a leftover of the version before 2026-12-13
            pausedNow = wp.asleep == true,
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
    -- per region and kind: present and full size, the game's number (once read), this plugin's floor, what it would
    -- write or wrote and why not, stale or in step
    local reserves = {}
    for i, R in ipairs(S.reserves or {}) do
        local rec = type(D.reserve[R.id]) == "table" and D.reserve[R.id] or {}
        local d = type(R.decision) == "table" and R.decision or nil
        local stocks = {}
        for j, s in ipairs(R.stocks or {}) do
            stocks[j] = { what = R.kind == "game" and ("herd, squad " .. tostring(s.id)) or (s.id == "eel" and "eel water" or "pond"),
                now = s.now, full = s.full, clumps = s.clumps, floor = s.floor, properFloor = s.target }
        end
        local gameSet = nil                                  -- (true / false once read; nil before)
        if type(R.game) == "table" then gameSet = R.game.limited == true end
        local fit
        if not d then fit = "not known: the game's own reserve has not been read"
        elseif d.drought then fit = "drought: not judged"
        elseif d.stale == "none" then fit = "stale: no reserve is set"
        elseif d.stale == "above" then fit = "stale: above the full size"
        elseif d.stale == "default" then fit = "stale: the game's default for a size of " .. tostring(d.was) .. ", which it no longer has"
        elseif d.mending then fit = "stale, being mended step by step (the aim is " .. tostring(d.aim) .. ")"
        elseif d.action == "write" then fit = "not stale, but below this plugin's floor"
        else fit = "in step" .. (d.maybe and (" (it would also be the default of a size of " .. d.maybe .. ": see state)") or "") end
        reserves[i] = {
            region = R.regionName, kind = R.kind, product = R.product, key = R.key, twin = R.twin,
            what = R.kind == "game" and "small game" or (R.product == GAME_LIMITS.EEL and "eel" or "fish"),
            stocks = stocks, fullSize = R.full,
            gameReserve = type(R.game) == "table" and R.game.limit or "not read yet",
            gameReserveSet = gameSet,
            gameDefaultForThisSize = d and d.defaultNow or ((R.full or 0) > 0 and GAME_LIMITS.default(R.kind, R.full) or nil),
            pluginFloor = R.floor, properFloor = R.target, leastFloor = R.hard, rank = R.rank,
            fit = fit, mendAim = (d and (d.stale == "default" or d.stale == "above" or d.mending)) and d.aim or nil,
            wouldWrite = (d and d.action == "write") and d.value or nil,
            whyNot = R.whyNot,
            wrote = rec.day and ("day " .. tostring(rec.day) .. ": " .. tostring(rec.value) .. " (it was " ..
                (rec.oldLimited == false and "not limited, " or "") .. tostring(rec.old) .. ")" .. (rec.ok and "" or ("; it did not hold: " .. tostring(rec.error))) ..
                "; " .. tostring(rec.why)) or "nothing yet",
            lastAction = R.lastAction,
            drought = R.drought == true or nil,
            leanTimes = R.lean == true or nil, youngEasing = R.young == true or nil,
            state = R.state or "not looked at yet", error = R.error,
        }
    end
    local readWords = READ_PROVEN and "proven: the pass reads the game's reserve by itself"
        or "NOT proven (READ_PROVEN = false): the pass shows this plugin's floor only. The step that proves it: stewardship_step { step = \"game_limits\", go = true }"
    local writeWords = WRITE_PROVEN and (READ_PROVEN and "proven: the pass sets the game's reserve by itself, at most once per region and kind per game day"
            or "WRITE_PROVEN is true but READ_PROVEN is not: nothing is written without the read")
        or "NOT proven (WRITE_PROVEN = false): the pass only shows what it would write. The steps that prove it: stewardship_step { step = \"write_once\", region = <n>, kind = \"game\" or \"fish\", value = <n>, go = true } and { step = \"write_undo\", go = true }"
    return {
        enabled = CONFIG.ENABLED, enforcing = CONFIG.ENABLED and CONFIG.ENFORCE,
        worldLoaded = S.world and true or false,
        ticks = S.tickNo, lastTickMs = S.tickMs or 0, writesMade = S.writes or 0,
        lever = "the game's own reserve number (the region's limit for small game, fish and eel, the row on the workplace's limits tab); no workplace is paused or woken, no fish or animals are ever added",
        gameLimits = "the game has a hunting reserve and a fishing reserve of its own (the region's limit for small game, fish and eel: by default 90% of a herd and 70% of a pond; by a reading of the game's code and of our own saves). This mod keeps that number sensible: where it is missing, unticked or below the mod's floor it sets the floor, and where it no longer fits the herd or pond it mends it. A stricter number of yours always stands, and nobody is paused",
        gameLimitsRead = S.gameLimitsRead or "never (stewardship_step { step = \"game_limits\", go = true })",
        proven = {
            readingTheGamesReserve = readWords, writingTheGamesReserve = writeWords,
            herdsPondsAndWorkplaces = "proven in play (the reads this plugin has always made)",
            eelWaters = "counted since 2026-12-13 by the same reads as fish clumps (Resource_Eel_C from the object listing); not yet seen live",
            droughtFlag = "the calendar's isDrought, a read the journal, villager and weather plugins make; drought now: " .. tostring(S.drought == true),
            undoByTheGamesUnlimitedCall = "setCraftingConsumptionUnlimited(producedGoodType, goodType): name and arguments confirmed in the header and object listings; never run by this mod",
        },
        manualWriteToUndo = type(S.manualWrite) == "table" and (S.manualWrite.regionName .. " (" .. S.manualWrite.product .. ", " .. S.manualWrite.key .. ") = " ..
            S.manualWrite.value .. ", written " .. tostring(S.manualWrite.at) .. "; it was " .. (S.manualWrite.old.limited and "" or "not limited, ") .. S.manualWrite.old.limit) or nil,
        rule = string.format("the reserve this mod wants at least: %.0f%% of full for novices to %.0f%% for masters, never under %.0f%% of full or %.0f animals; it is set as the game's own reserve only where that is missing, unticked or lower",
            CONFIG.FLOOR_SHARE_NOVICE * 100, CONFIG.FLOOR_SHARE_MASTER * 100, CONFIG.HARD_MIN_SHARE * 100, CONFIG.HARD_MIN_ANIMALS),
        youngEasing = S.youngShare and ("on: " .. tostring(S.youngWhy)) or ("off: " .. tostring(S.youngWhy or "not looked yet")),
        startRichness = (S.world and type(D.richness) == "table") and string.format("%s (score %.2f) in %s on day %s: %d herds of %d hares when full (%d now), %d fish clumps of %d fish when full (%d now); soil not read",
            tostring(D.richness.level), tonumber(D.richness.score) or 0, tostring(D.richness.region), tostring(D.richness.day), D.richness.herds or 0, D.richness.hares or 0,
            D.richness.haresNow or 0, D.richness.clumps or 0, D.richness.fish or 0, D.richness.fishNow or 0) or "not read yet",
        homeError = S.homeError,
        leanTimes = (S.world and leanWords(activeLean(D))) or "not in force",
        leanTimesLast = (S.world and type(D.leanLast) == "table") and (leanWords(D.leanLast) .. "; " .. tostring(D.leanLast.ended or "")) or nil,
        leanWarnings = (S.world and type(D.lean) == "table" and type(D.lean.notes) == "table") and D.lean.notes
            or ((S.world and type(D.leanLast) == "table" and type(D.leanLast.notes) == "table") and D.leanLast.notes or nil),
        reserves = reserves,
        workplaces = out,
    }
end

-- ---------------------------------------------------------------- lean times: the services (asked by the village events)
-- stewardship.leanFloor { pct = 25, hardMin = 4, untilDay = <daysTotal>, by = "events", why = "..." }: lower this
-- plugin's floor until that day. { off = true, why = "..." }: the usual rule back now. The next pass (within three
-- seconds) works with it; nothing is asked of the game from inside this call. Since 2026-12-13 nothing wakes (nothing
-- rests), and a number already standing in the game is not lowered: woke is 0 and the two lists are empty.
-- Returns { ok, woke, wokeList, stillResting, untilDay, note } or { ok = false, error }. Plain values only.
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
        return { ok = true, did = "the usual floor is back" }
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
    return { ok = true, woke = 0, wokeList = {}, stillResting = {}, untilDay = D.lean.untilDay,
        note = "this plugin's floor is lower until then; it rests nobody, so nobody wakes, and a reserve already standing in the game is not lowered" }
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
-- stewardship.rested { pct, hardMin }: the camps and huts this module rests now. Since 2026-12-13 it rests none, so
-- the list is always empty (the village events raise their "Lean times" question only for a rested workplace that a
-- lower floor would wake: by this answer they find none). Reads nothing.
local function rested()
    return {}
end

-- ---------------------------------------------------------------- the manual steps (2026-12-13)
-- stewardship_step { step = ..., go = true }. Nothing calls a step by itself: no timer, no service, no other step.
-- Without go = true a step makes NO game access at all and only says what it would call. On go, every object's class
-- is checked first (/Script/ManorLords.Region), every game call runs in its own pcall, and only plain numbers and
-- true / false leave the step.
--
--   game_limits   READS ONLY. On each region of the player's:
--                     region:getCraftingConsumptionLimit(330, 318)   region:isCraftingConsumptionLimited(330, 318)   small game
--                     region:getCraftingConsumptionLimit(30, 319)    region:isCraftingConsumptionLimited(30, 319)    fish
--                     region:getCraftingConsumptionLimit(32, 319)    region:isCraftingConsumptionLimited(32, 319)    eel
--                 beside each herd's, pond's and eel water's present and full size (read as this module always reads
--                 them) and this plugin's verdict on each number. It is the step that proves READ_PROVEN.
--   write_once    ONE WRITE. { region = <n: the number game_limits gives the region>, kind = "game" | "fish",
--                 value = <n>, product = 30 | 32 (only where a region has both fish and eel) }:
--                     reads the old state: get and is for (product, key) and, for game, for the twin (9, 318)
--                     a line to the log file
--                     region:setCraftingConsumptionLimit(product, key, value)        game: (330, 318); fish: (30, 319) or (32, 319)
--                     region:setCraftingConsumptionLimit(9, 318, value)              game only: the twin, so that the panel's two rows agree
--                     reads the number back
--                 and remembers the old number and whether it was limited (in memory, and in the log line). Refused
--                 when the value is below 1 or above the full herd or pond, when the region has no such herd or pond,
--                 and while an earlier write_once on another region or kind is not undone.
--   write_undo    puts the old state back: region:setCraftingConsumptionLimit(product, key, <old number>) where the
--                 entry existed, region:setCraftingConsumptionUnlimited(product, key) where it did not (name and the
--                 two arguments, producedGoodType then goodType, confirmed in CXXHeaderDump\ManorLords.hpp, class
--                 ARegion, and in UE4SS_ObjectDump.txt: two whole numbers in, nothing out). The same for the twin.
--                 Reads back.
-- (Names and the order of the arguments, producedGoodType then goodType, from the header listing; what the reads
-- return, a whole number and yes / no, from the object listing.) ALL FOUR FUNCTIONS ARE CALLS OUR MOD HAS NEVER MADE:
-- by the code reading the reads are plain look-ups, the write stores a number and sets nothing else off, and the
-- unlimited call removes the entry; that is a reading, not a test.

-- the player's regions, class checked, in the order of their names (so that region = <n> means the same from one
-- step to the next); objects of the calling step only
function GAME_LIMITS.myRegions(pawn, cls)
    local regions, skipped, all = {}, 0, nil
    pcall(function() all = FindAllOf("BP_Region_C") end)
    for _, r in ipairs(all or {}) do
        pcall(function()
            if not r:IsValid() or r.ownerPawn ~= pawn then return end
            if r:IsA(cls) ~= true then skipped = skipped + 1; return end
            local name = "?"
            pcall(function() name = r.regionName:ToString() end)
            regions[#regions + 1] = { obj = r, name = name, path = pathOf(r) or "",
                out = { region = name, limits = {}, herds = {}, pond = { clumps = 0, now = 0, full = 0 }, eel = { clumps = 0, now = 0, full = 0 } } }
        end)
    end
    table.sort(regions, function(a, b) if a.name ~= b.name then return a.name < b.name end return a.path < b.path end)
    for i, R in ipairs(regions) do R.out.n = i end
    return regions, skipped
end

-- each herd, pond and eel water of those regions, read as this module always reads them (Wildlife squads by their
-- originRegion: GetSquadUnitCount and maxSize; the fish and eel clumps of the region: amt and capacity). Returns
-- whether the squad list could be reached.
function GAME_LIMITS.sizes(regions)
    local sc
    pcall(function() sc = FindFirstOf("SquadComponent") end)
    local herdsRead = valid(sc)
    if herdsRead then
        local top = math.max(CONFIG.SQUAD_ID_SCAN, S.maxSquadId + 500)
        for id = 1, top do
            local h = { Value = id }
            local okv, there = pcall(function() return sc:IsValidSquad(h) end)
            if okv and there then
                pcall(function()
                    local s = sc:GetSquad(h)
                    if tonumber(s.squadType) ~= SQUAD_WILDLIFE then return end
                    local home = s.originRegion
                    for _, R in ipairs(regions) do
                        if home == R.obj then
                            local full = tonumber(s.maxSize) or 0
                            R.out.herds[#R.out.herds + 1] = { squad = id, now = tonumber(sc:GetSquadUnitCount(h)) or 0, full = full,
                                defaultLimitByCodeReading = GAME_LIMITS.default("game", full) }
                        end
                    end
                end)
            end
        end
    end
    for _, spec in ipairs({ { "Resource_Fish_C", "pond" }, { "Resource_Eel_C", "eel" } }) do
        local clumps
        pcall(function() clumps = FindAllOf(spec[1]) end)
        for _, f in ipairs(clumps or {}) do
            pcall(function()
                if not f:IsValid() then return end
                local home = f.Region
                for _, R in ipairs(regions) do
                    if home == R.obj then
                        local p = R.out[spec[2]]
                        p.clumps, p.now, p.full = p.clumps + 1, p.now + (tonumber(f.amt) or 0), p.full + (tonumber(f.capacity) or 0)
                    end
                end
            end)
        end
    end
    for _, R in ipairs(regions) do
        for _, name in ipairs({ "pond", "eel" }) do
            local p = R.out[name]
            p.now, p.full = whole(p.now), whole(p.full)
            p.defaultLimitByCodeReading = GAME_LIMITS.default("fish", p.full)
        end
        R.out.pond.note = R.out.pond.clumps == 0 and "no fish in this region" or "all fish clumps of the region together (as this module counts a pond)"
        R.out.eel.note = R.out.eel.clumps == 0 and "no eel in this region" or "all eel clumps of the region together"
    end
    return herdsRead
end

function GAME_LIMITS.readStep(args)
    local NEVER = "these are calls our mod has never made (read from the header listing and the game's code, never run)"
    local would = {}
    for _, a in ipairs(GAME_LIMITS.ASKS) do
        would[#would + 1] = "region:getCraftingConsumptionLimit(" .. a[1] .. ", " .. a[2] .. ")   -- " .. a[3]
        would[#would + 1] = "region:isCraftingConsumptionLimited(" .. a[1] .. ", " .. a[2] .. ")"
    end
    if args.go ~= true then
        return { ok = true, would = would,
            on = "each region of yours, after its class was checked (" .. GAME_LIMITS.REGION_CLASS .. "); each call inside its own pcall; reads only",
            beside = "each herd's present and full size (squad list: GetSquadUnitCount, maxSize) and each pond's and eel water's (clumps: amt, capacity), as this module always reads them",
            warning = NEVER, note = "add go = true to make the read" }
    end
    local pawn = Bridge.playerPawn and Bridge.playerPawn() or nil
    if not valid(pawn) then return { ok = false, error = "no game is running (the player's pawn was not found)" } end
    local cls = find(GAME_LIMITS.REGION_CLASS)
    if not cls then return { ok = false, error = "the class " .. GAME_LIMITS.REGION_CLASS .. " was not found: nothing was called" } end
    local regions, skipped = GAME_LIMITS.myRegions(pawn, cls)
    if #regions == 0 then return { ok = false, error = "no region of yours was found", notRegions = skipped } end
    -- the six reads per region
    local calls, failed = 0, 0
    for _, R in ipairs(regions) do
        for _, a in ipairs(GAME_LIMITS.ASKS) do
            local e = { product = a[1], key = a[2], what = a[3] }
            local okl, v = pcall(function() return R.obj:getCraftingConsumptionLimit(a[1], a[2]) end)
            calls = calls + 1
            if okl and type(v) == "number" then e.limit = v
            else failed = failed + 1; e.limitError = okl and ("answered a " .. type(v) .. ", not a number") or tostring(v) end
            local okb, y = pcall(function() return R.obj:isCraftingConsumptionLimited(a[1], a[2]) end)
            calls = calls + 1
            if okb and type(y) == "boolean" then e.limited = y
            else failed = failed + 1; e.limitedError = okb and ("answered a " .. type(y) .. ", not true or false") or tostring(y) end
            R.out.limits[#R.out.limits + 1] = e
        end
    end
    local herdsRead = GAME_LIMITS.sizes(regions)
    local out = { ok = failed == 0, calls = calls, callsFailed = failed, regions = {}, notRegions = skipped > 0 and skipped or nil,
        herdsRead = herdsRead or "the game's squad list could not be reached: no herd was read",
        reading = "limit 0 with limited = false: the game keeps no reserve there (missing or unticked). A limit equal to defaultLimitByCodeReading with limited = true: the game's own default is in force. The number is one per region and product: with two herds in a region, note which one it fits. verdict: what this plugin makes of each number (its floor is known only where a camp or hut of yours works the region and the pass has looked at it)",
        note = "read only: nothing was written. The defaults named are from a reading of the game's code, untested in play",
        next = "if the numbers fit what the workplace's limits tab shows, READ_PROVEN can be set true in the plugin's file" }
    -- this plugin's verdict on each number that was read (plain arithmetic on the numbers above and the pass's floors)
    for i, R in ipairs(regions) do
        R.out.verdict = {}
        for _, e in ipairs(R.out.limits) do
            local kind = e.key == GAME_LIMITS.HUNT_KEY and "game" or "fish"
            local stocks = {}
            if kind == "game" then
                for _, h in ipairs(R.out.herds) do stocks[#stocks + 1] = { now = h.now, full = h.full } end
            else
                local p = e.product == GAME_LIMITS.EEL and R.out.eel or R.out.pond
                if p.clumps > 0 then stocks[1] = { now = p.now, full = p.full, clumps = p.clumps } end
            end
            if #stocks > 0 and e.limit ~= nil and e.limited ~= nil then
                local mine
                for _, P in ipairs(S.reserves or {}) do
                    if P.regionPath == R.path and P.product == e.product and tonumber(P.floor) then mine = P end
                end
                local rec = mine and S.world and levelData().reserve[mine.id] or nil
                if mine then
                    rec = type(rec) == "table" and rec or {}
                    local d = GAME_LIMITS.decide({ kind = kind, limited = e.limited, limit = e.limit, stocks = stocks, floor = mine.floor,
                        target = mine.target, climb = mine.climb, seen = rec.sizes, own = rec.ok and rec.value or nil,
                        mended = rec.mended, mending = rec.mending, drought = e.product == GAME_LIMITS.FISH and S.drought == true })
                    R.out.verdict[#R.out.verdict + 1] = { product = e.product, key = e.key, pluginFloor = mine.floor, gameDefaultForThisSize = d.defaultNow,
                        stale = d.stale or false, mendAim = (d.stale == "default" or d.stale == "above" or d.mending) and d.aim or nil, wouldWrite = d.action == "write" and d.value or nil, why = d.why }
                else
                    R.out.verdict[#R.out.verdict + 1] = { product = e.product, key = e.key,
                        why = "no floor of this plugin's here (no camp or hut of yours works it, or the pass has not looked yet)" }
                end
            end
        end
        out.regions[i] = R.out
        R.obj = nil
    end
    S.gameLimitsRead = os.date("%H:%M:%S") .. ": " .. #regions .. " region(s), " .. calls .. " calls, " .. failed .. " failed"
    return out
end

function GAME_LIMITS.writeOnce(args)
    local NEVER = "setCraftingConsumptionLimit is a call our mod has never made (read from the header listing and the game's code, never run)"
    local kind = args.kind
    if kind ~= "game" and kind ~= "fish" then return { ok = false, error = "kind must be \"game\" or \"fish\"; nothing was called" } end
    local n, value = tonumber(args.region), tonumber(args.value)
    if not n or n < 1 or n ~= math.floor(n) then return { ok = false, error = "region must be the number game_limits gives the region (1, 2, ...); nothing was called" } end
    if not value or value ~= math.floor(value) then return { ok = false, error = "value must be a whole number; nothing was called" } end
    if value < 1 then return { ok = false, error = "a reserve below 1 is never written; nothing was called" } end
    n, value = math.floor(n), math.floor(value)
    local product = kind == "game" and GAME_LIMITS.MEAT or tonumber(args.product)
    if kind == "fish" and product ~= nil and product ~= GAME_LIMITS.FISH and product ~= GAME_LIMITS.EEL then
        return { ok = false, error = "product must be 30 (fish) or 32 (eel); nothing was called" }
    end
    local key = kind == "game" and GAME_LIMITS.HUNT_KEY or GAME_LIMITS.FISH_KEY
    local twin = kind == "game" and GAME_LIMITS.PELTS or nil
    if args.go ~= true then
        local p = product and tostring(product) or "30 or 32"
        local would = { "region:getCraftingConsumptionLimit(" .. p .. ", " .. key .. ") and region:isCraftingConsumptionLimited(" .. p .. ", " .. key .. ")   -- the old state, remembered for the undo" }
        if twin then would[#would + 1] = "region:getCraftingConsumptionLimit(" .. twin .. ", " .. key .. ") and region:isCraftingConsumptionLimited(" .. twin .. ", " .. key .. ")   -- the twin's old state" end
        would[#would + 1] = "a line to the log file"
        would[#would + 1] = "region:setCraftingConsumptionLimit(" .. p .. ", " .. key .. ", " .. value .. ")"
        if twin then would[#would + 1] = "region:setCraftingConsumptionLimit(" .. twin .. ", " .. key .. ", " .. value .. ")   -- the pelts row, so that the panel's two rows agree" end
        would[#would + 1] = "region:getCraftingConsumptionLimit and region:isCraftingConsumptionLimited again   -- the number read back"
        return { ok = true, would = would,
            on = "your region number " .. n .. " (regions of yours in the order of their names, as game_limits numbers them), after its class was checked (" .. GAME_LIMITS.REGION_CLASS .. "); each call inside its own pcall",
            refusedWhen = "the value is above the full herd or pond, the region has no such herd or pond, or an earlier write_once elsewhere is not undone",
            warning = NEVER, note = "nothing was called. Add go = true to make the one write; stewardship_step { step = \"write_undo\", go = true } puts the old state back" }
    end
    local pawn = Bridge.playerPawn and Bridge.playerPawn() or nil
    if not valid(pawn) then return { ok = false, error = "no game is running (the player's pawn was not found)" } end
    local cls = find(GAME_LIMITS.REGION_CLASS)
    if not cls then return { ok = false, error = "the class " .. GAME_LIMITS.REGION_CLASS .. " was not found: nothing was called" } end
    local regions = GAME_LIMITS.myRegions(pawn, cls)
    local names = {}
    for i, R in ipairs(regions) do names[i] = i .. ": " .. R.name end
    local R = regions[n]
    if not R then return { ok = false, error = "you have no region number " .. n .. "; nothing was written", regions = names } end
    GAME_LIMITS.sizes(regions)
    local full, what = 0, "herd"
    if kind == "game" then
        for _, h in ipairs(R.out.herds) do if h.full > full then full = h.full end end
    else
        if not product then product = (R.out.pond.clumps > 0 or R.out.eel.clumps == 0) and GAME_LIMITS.FISH or GAME_LIMITS.EEL end
        local p = product == GAME_LIMITS.EEL and R.out.eel or R.out.pond
        full, what = p.full, product == GAME_LIMITS.EEL and "eel water" or "pond"
    end
    full = whole(full)
    if full < 1 then return { ok = false, error = "the region " .. R.name .. " has no " .. what .. ": nothing was written", regions = names } end
    if value > full then return { ok = false, error = "a reserve above the full " .. what .. " (" .. full .. ") is never written; nothing was written", region = R.name } end
    local M = S.manualWrite
    if type(M) == "table" and (M.regionPath ~= R.path or M.product ~= product) then
        return { ok = false, error = "an earlier write_once is not undone (" .. tostring(M.regionName) .. ", product " .. tostring(M.product) ..
            "): run stewardship_step { step = \"write_undo\", go = true } first; nothing was written" }
    end
    local region, whyNot = GAME_LIMITS.region(R.path, pawn)          -- found afresh by its path: class and owner checked once more
    if not region then return { ok = false, error = tostring(whyNot) .. "; nothing was written", region = R.name } end
    local res = GAME_LIMITS.write(region, { product = product, key = key, twin = twin, regionName = R.name }, value, "write_once")
    for _, e in ipairs(regions) do e.obj = nil end
    if res.written then
        -- the write went out: remember the state before the FIRST write of this run of tests
        if type(M) ~= "table" then
            S.manualWrite = { level = tostring(Bridge.levelName() or "?"), regionName = R.name, regionPath = R.path, kind = kind, product = product, key = key, twin = twin,
                old = res.old, twinOld = res.twinOld, value = value, at = os.date("%H:%M:%S") }
        else
            M.value, M.at = value, os.date("%H:%M:%S")
        end
    end
    return { ok = res.ok, region = R.name, n = n, kind = kind, product = product, key = key, twin = twin, value = value, fullSize = full,
        old = res.old, twinOld = res.twinOld, readBack = res.back, twinReadBack = res.twinBack, error = res.error,
        remembered = type(S.manualWrite) == "table" and ("the old state: " .. (S.manualWrite.old.limited and "" or "not limited, ") .. S.manualWrite.old.limit) or "nothing (nothing was written)",
        undo = "stewardship_step { step = \"write_undo\", go = true }",
        watch = "the workplace's limits tab (close and open it: by the code reading an open tab is not redrawn) and one " .. (kind == "game" and "hunter" or "fisher") ..
            ": with the value at or above the present stock he should stop with the game's own \"limit reached\" reason, nobody laid off",
        next = "if the row shows the number and the worker obeys it, undo, and WRITE_PROVEN can be set true in the plugin's file" }
end

function GAME_LIMITS.writeUndo(args)
    local M = S.manualWrite
    if type(M) ~= "table" then return { ok = false, error = "there is no write_once to undo (none was made, it was undone already, or a save was loaded since)" } end
    local function plan(product, old)
        if old.limited then return "region:setCraftingConsumptionLimit(" .. product .. ", " .. M.key .. ", " .. old.limit .. ")   -- the old number" end
        return "region:setCraftingConsumptionUnlimited(" .. product .. ", " .. M.key .. ")   -- there was no entry: the game's own unlimited call"
    end
    local would = { "a line to the log file", plan(M.product, M.old) }
    if M.twin and M.twinOld then would[#would + 1] = plan(M.twin, M.twinOld) end
    would[#would + 1] = "region:getCraftingConsumptionLimit and region:isCraftingConsumptionLimited   -- the state read back"
    if args.go ~= true then
        return { ok = true, would = would, on = "the region " .. tostring(M.regionName) .. ", found again and its class and owner checked",
            warning = "setCraftingConsumptionUnlimited and setCraftingConsumptionLimit are calls our mod has never made in play before these steps",
            note = "nothing was called. Add go = true to put the old state back" }
    end
    if tostring(Bridge.levelName() or "?") ~= M.level then
        return { ok = false, error = "the write was made on another map (" .. tostring(M.level) .. "): nothing was called" }
    end
    local pawn = Bridge.playerPawn and Bridge.playerPawn() or nil
    local region, whyNot = GAME_LIMITS.region(M.regionPath, pawn)
    if not region then return { ok = false, error = tostring(whyNot) .. "; nothing was called" } end
    Bridge.log("stewardship: write_undo: about to put back (" .. M.product .. ", " .. M.key .. ") on the region " .. tostring(M.regionName) .. ": " ..
        (M.old.limited and ("the number " .. M.old.limit) or "no entry (setCraftingConsumptionUnlimited)") ..
        ((M.twin and M.twinOld) and ("; the twin (" .. M.twin .. ", " .. M.key .. "): " .. (M.twinOld.limited and ("the number " .. M.twinOld.limit) or "no entry")) or ""))
    local errors = {}
    local function putBack(product, old)
        local ok, e
        if old.limited then ok, e = pcall(function() region:setCraftingConsumptionLimit(product, M.key, old.limit) end)
        else ok, e = pcall(function() region:setCraftingConsumptionUnlimited(product, M.key) end) end
        if not ok then errors[#errors + 1] = "(" .. product .. ", " .. M.key .. "): " .. tostring(e) end
        local back = GAME_LIMITS.read(region, product, M.key)
        if ok and not (back and back.limited == old.limited and (not old.limited or back.limit == old.limit)) then
            errors[#errors + 1] = "(" .. product .. ", " .. M.key .. "): put back, but the game answers " .. (back and (tostring(back.limit) .. ", " .. (back.limited and "limited" or "not limited")) or "nothing readable")
        end
        return back
    end
    local back = putBack(M.product, M.old)
    local twinBack = (M.twin and M.twinOld) and putBack(M.twin, M.twinOld) or nil
    local ok = #errors == 0
    local out = { ok = ok, region = M.regionName, product = M.product, key = M.key, twin = M.twin, wanted = M.old, twinWanted = M.twinOld,
        readBack = back, twinReadBack = twinBack, called = would, error = (not ok) and table.concat(errors, "; ") or nil,
        note = ok and "the old state is back" or "the old state is NOT fully back: set it by hand on the workplace's limits tab (the old state is in wanted, and in the log file)" }
    if ok then S.manualWrite = nil end
    return out
end

function GAME_LIMITS.step(args)
    args = type(args) == "table" and args or {}
    -- (each game call of a step has its own pcall; this one is for whatever was not foreseen)
    local function guarded(f)
        local ok, r = pcall(f, args)
        if ok then return r end
        return { ok = false, error = "the step stopped: " .. tostring(r) .. ". See the log file for a write that went out before this" }
    end
    if args.step == "game_limits" then return guarded(GAME_LIMITS.readStep) end
    if args.step == "write_once" then return guarded(GAME_LIMITS.writeOnce) end
    if args.step == "write_undo" then return guarded(GAME_LIMITS.writeUndo) end
    local NEVER = "these are calls our mod has never made (read from the header listing and the game's code, never run)"
    return { ok = args.step == nil, error = args.step ~= nil and ("no step " .. tostring(args.step)) or nil,
        steps = {
            "game_limits: reads only (go): on each region of yours, the game's own hunting and fishing reserve (getCraftingConsumptionLimit and isCraftingConsumptionLimited for small game, fish and eel), beside each herd's and pond's present and full size, and this plugin's verdict. " .. NEVER,
            "write_once: ONE write (region = <n>, kind = \"game\" or \"fish\", value = <n>, go): setCraftingConsumptionLimit on that region of yours, (330, 318) with the twin (9, 318), or (30 or 32, 319); a line to the log file first; reads the number back; remembers the old number and whether it was limited. " .. NEVER,
            "write_undo: (go) puts the old state back: the old number, or setCraftingConsumptionUnlimited where there was no entry. " .. NEVER,
        },
        note = "without go = true a step only says what it would do and calls nothing" }
end

-- on the platform: this feature's answers as named services (the old Bridge.* names route through the core)
if Bridge.Domesday and Bridge.Domesday.provide then
    Bridge.Domesday.provide("stewardship.line", "stewardship", Bridge.stewardshipLine, "stewardshipLine")
end

-- ---------------------------------------------------------------- the plugin (PLATFORM.md phase 5)
-- The plugin's timer runs the module's tick (so the plugin card measures it, and the game-update check still gates
-- it), and the module entry Bridge.mods.stewardship stays under the feature's old name for its records (copied with
-- every save), its settings, the game-update check and the other features that look it up.
--
-- THE ABOUT follows the two constants at the head of this file, by hand (the Mods page reads it from this file as a
-- plain text, so it cannot be worked out here). While WRITE_PROVEN is false the plugin changes nothing in the game,
-- and the about must say so. On the day WRITE_PROVEN (and READ_PROVEN) are set true, put this text in its place
-- (the tests check that the two agree):
--   Keeps the game's own hunting and fishing reserve sensible for the size of your town, and mends a reserve that no longer fits the herd or pond. Nobody is paused: hunters and fishers stop at the reserve, as the game has them do.
local PLUGIN_FEATURE = "stewardship"
return {
    name = PLUGIN_FEATURE,
    title = "Sustainable hunting and fishing",
    version = "3.0.0",
    api = "1",
    feature = PLUGIN_FEATURE,
    about = "Keeps the game's own hunting and fishing reserve sensible for the size of your town, and mends a reserve that no longer fits the herd or pond. Nobody is paused: hunters and fishers stop at the reserve, as the game has them do.",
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
        -- the manual steps on the game's own hunting and fishing reserve (GAME_LIMITS.step above): one read, one
        -- write, its undo; each only on go = true
        api.command("step", function(args) return GAME_LIMITS.step(args) end)
    end,

    -- switched off or reloaded: what is only in memory is written, and the module entry goes (Bridge.featureOn then
    -- says "off" for it). Nothing is asked of the game: this version pauses nothing, so there is nothing to wake, and
    -- the reserves it set stay in the game as the player's to change on the limits tab.
    stop = function(api)
        local m = Bridge.mods[PLUGIN_FEATURE]
        if type(m) == "table" and m.plugin == PLUGIN_FEATURE then
            if type(m.records) == "table" and type(m.records.flush) == "function" then pcall(m.records.flush) end
            Bridge.mods[PLUGIN_FEATURE] = nil
        end
    end,
}
