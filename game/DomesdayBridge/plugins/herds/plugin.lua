-- Hidden herds: a Domesday plugin (built-in, listed in Scripts\plugins_builtin.txt). Design: research\hidden_herds.md
-- (the first design, which moved the game's real herds, is research\wandering_herds.md; its code is kept as
-- research\herds_v1_plugin.lua.txt).
--
-- The user's goal: first-year food on every map. A start with only seasonal food cannot feed a village through its
-- first year, so players re-roll maps. While a village is young the plugin keeps up to two HIDDEN herds of hares of
-- its own: virtual herds that live only in this plugin's records (they follow the save). The game's real herds are
-- never touched.
--   * A rumour names a wood in the player's home region, 150-450 m from the village (one quiet line).
--   * Someone of the player's must spend 15 s within 40 m of that wood: the herd is found.
--   * The player's hunting camp then sends one of its people at a time: walk to the wood, walk between two or three
--     points in it, walk back to the camp, and Small Game (330) goes into the home granary.
--   * The herd regrows like a real one (full 16, about 2 every 6 days) and is never hunted below half.
--   * At each new season it moves to another wood of the home region (farther from the village by preference) and
--     must be found again; a hint of the direction is given.
--   * After the village's first year (from when the plugin first sees the save), or at EARLY_PEOPLE people, the herds
--     fade: no new rumours, regrowth and yields shrink over FADE_DAYS, then they leave.
--
-- Game calls (each proven in this game before, by another feature):
--   reads: regions (ownerPawn, getNumTotalPopulation, workerFamilies, familyMembers, assignedTo), buildings (Data,
--     ownerPawn, Region, K2_GetActorLocation), units (realPos, Tasks[1].Type, Tasks[1].finalLocation, DisplayName,
--     workerFamilyID, currentUnitRole, locomotionStance, Inventory length, assignedSquadID), getRegionByPos, the tree
--     foliage's GetInstancesOverlappingSphere, LineTraceSingle for ground, TemporalComponent:getTotalDaysAndHours,
--     region:getStockOfGood, rivers' splines.
--   writes (each behind PROVEN below and a test step, herds_step, one new kind per step):
--     unit:setTask(GoToLocation 17)  (events' walk to the woods; companies' deliveries)        PROVEN.walk
--     granary:addToInventory({ Type = 330, amt })  (companies' deals; lever store.give)        PROVEN.give
--     log text rows (AddRow, copied from fire_started) + pawn:addLog  (weather's log lines)      PROVEN.log_line
-- NEVER used here (they hung or crashed the game, or are unproven): SpawnLivestock, breedAnimal, LoadAsset, moving
-- resource nodes, steering hares, the Delaying task (19), equip/equipResource/unequip, ExecuteWithDelay, LoopAsync,
-- key-bind closures, the cheat manager, reading the player's log entries, FStrings inside list-of-struct entries.

-- Which kinds of game write the AUTOMATIC behaviour may do. Set one to true only after its test step has passed with
-- the user in play (herds_step log_line / walk / give). The test steps themselves run with go = true regardless.
local PROVEN = {
    log_line = false,   -- this plugin's rows in the log text tables, and its lines in the game's log
    walk = true,        -- setTask(GoToLocation) on a camp's hunter (trips) and on a villager sent to look (herds_send)
                        -- PASSED 2026-12-06 (Mistlitz, days 789-803): Cristina walked camp -> wood (408 m) -> 2 points
                        -- -> camp; called away 3 times on the way back and sent again each time (4 orders of 8)
    give = true,        -- Small Game into the home granary at the end of a trip (automatic trips wait for it as well as
                        -- for walk: a trip takes hares from the herd, so it must be able to bring them in)
                        -- PASSED 2026-12-06: 2 into the granary, Small Game in the stores 99 -> 101
}

Bridge.G.herds2 = Bridge.G.herds2 or {}
local S = Bridge.G.herds2
S.steps = S.steps or {}
S.session = S.session or ("run" .. os.time())     -- a new one whenever a save's records are put back

local UNIT_PATH = "/Script/ManorLords.SMUnit"
local BUILDING_PATH = "/Script/ManorLords.SMBuildingMaster"
local REGION_PATH = "/Script/ManorLords.Region"
local T_GOTO, T_HUNT = 17, 18
local SMALL_GAME, CAMP_TYPE = 330, 14
local GRANARY = { [80] = true, [68] = true }
local MAP_EDGE = 111600 - 5000                 -- playable border (cm), kept clear of
local FREE = { [0] = true, [30] = true, [19] = true }          -- no task, waiting, delaying: free to be asked
local LEAVE = {}                                               -- never pulled out of: eat, warm up, fight, flee, fire, rally, go home
for _, t in ipairs({ 13, 14, 24, 36, 37, 38, 39, 45, 49, 50, 53, 54, 55 }) do LEAVE[t] = true end
local BAD_STANCE = { [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [10] = true, [13] = true }  -- armed, handcart, banner
local BOW_STANCE = 5                           -- a hunter at work carries his bow (read 2026-12-05): allowed for trips only
local OUTDOOR = {}                             -- outdoor work a villager sent to look may be taken from (events' walk list)
for _, t in ipairs({ 3, 23, 31, 56, 57, 62, 66, 67 }) do OUTDOOR[t] = true end
-- the walker (the shape of companies' deliveries.lua stepCarrier)
local K = {
    ARRIVE_M = 8,          -- this close to a wood point: there
    CAMP_NEAR_M = 20,      -- this close to the camp's middle: back
    CAMP_SIDE_CM = 1200,   -- the trip ends this far from the camp's middle, on the wood's side
    POINT_CM = 1400,       -- the wood's other points lie this far from its middle
    TOOK_NEAR = 2.5,       -- the game gave them other work within this many times the nearness: arrived
    PROGRESS_M = 3,        -- a walker who has not come this much nearer ...
    STUCK_DAYS = 0.6,      -- ... in this many game days is sent again
    LEG_DAYS = 4,          -- one leg taking longer than this, plus its length at PACE_M_DAY: given up
    PACE_M_DAY = 25,       -- a slow walker's metres in one game day (a hunter was measured at about 58)
    RESEND_S = 10,         -- real seconds between two orders to someone the game has given other work
    MAX_SENDS = 8,         -- orders per leg before giving up
    MAX_STUCK = 3,
    SCAN_GAP_S = 9,        -- real seconds between two looks for a free hunter
    MAX_LOOKS = 2,         -- people sent to look at once
}
local DIRS = { "north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west" }
local VOICES = { "dd_hdlog_rumour1", "dd_hdlog_rumour2", "dd_hdlog_rumour3" }
local LOG_TABLES = { "/Game/Translation/HoodedHorse/DT_Translation_LogEntries.DT_Translation_LogEntries",
    "/Game/Translation/HoodedHorse/CombinedDataTables/CDT_AllMenus_Resources_Logs.CDT_AllMenus_Resources_Logs" }
local LOG_TEMPLATE = "fire_started"
local LANGS = { "en_US", "zh_CN", "zh_TW", "ja_JA", "ko_KR", "de_DE", "es_ES", "fr_FR", "pt_BR", "pl_PL", "ru_RU", "it_IT", "tr_TR", "cs_CZ", "hu_HU", "uk_UA", "da_DK", "nl_NL", "sv_SE" }
-- a line is "<words>+: <place>": the words are a row of the log tables, the place is added after them
local LOG_WORDS = {
    dd_hdlog_test = "A herd is watched (a test line from the Domesday mod).",
    dd_hdlog_rumour1 = "Charcoal burners speak of hares",
    dd_hdlog_rumour2 = "A swineherd has seen hares",
    dd_hdlog_rumour3 = "Woodcutters tell of hares",
    dd_hdlog_found = "Your people have found the hares",
    dd_hdlog_moved = "The hares have moved on",
    dd_hdlog_left = "The hares have left",
}

-- ---------------------------------------------------------------- small helpers (plain Lua)
local function num(v) local n = tonumber(v); if not n or n ~= n then return 0 end return n end
local function d2(ax, ay, bx, by) return (ax - bx) ^ 2 + (ay - by) ^ 2 end
local function dist(ax, ay, bx, by) return math.sqrt(d2(ax, ay, bx, by)) end
local function round(v) return math.floor(v + 0.5) end
local function m(cm) return round(num(cm) / 100) end
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function segDist(px, py, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local L = dx * dx + dy * dy
    local t = L > 0 and ((px - ax) * dx + (py - ay) * dy) / L or 0
    t = clamp(t, 0, 1)
    return dist(px, py, ax + t * dx, ay + t * dy)
end
-- compass words as the editor's map shows it (top = -Y, right = +X); a guess until the user confirms it in play
local function compass(fx, fy, tx, ty)
    local ang = math.deg(math.atan(tx - fx, -(ty - fy)))          -- 0 = north, 90 = east
    return DIRS[(math.floor((ang + 22.5) / 45) % 8) + 1]
end
local function deepcopy(v) if type(v) ~= "table" then return v end local t = {}; for k, x in pairs(v) do t[k] = deepcopy(x) end return t end
-- a text in the player's language (the Domesday i18n layer, domain "herds"); English, filled in, without it
local function tx(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "herds"); if ok and type(r) == "string" then return r end end
    if type(a) ~= "table" then return s end
    return (s:gsub("{([%w_]+)}", function(k) if a[k] == nil then return nil end return tostring(a[k]) end))
end
-- A wood's name and a move's hint in the player's language, built from the plain parts the records keep (kind, dm,
-- dir: "fir wood" / "broadleaf wood" / "mixed wood", metres, one of DIRS). wood.name itself stays English in the
-- record (old saves, the events, the commands' answers).
local function woodName(w)
    if type(w) ~= "table" then return tx("the woods") end
    if not (w.kind and w.dm and w.dir) then return tostring(w.name or tx("the woods")) end
    return tx("the {kind} {m} m {dir} of the village", { kind = tx(w.kind), m = w.dm, dir = tx(w.dir) })
end
local function hintWords(p)      -- p = { dir, kind, dm }: where a herd moved to
    return tx("towards the {dir}, to a {kind} some {m} m from the village", { dir = tx(p.dir), kind = tx(p.kind), m = p.dm })
end

-- ---------------------------------------------------------------- game reads (each look finds its objects again)
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local CLS = {}
local function cls(path)
    local c = CLS[path]
    if c == nil then local ok, o = pcall(StaticFindObject, path); c = (ok and valid(o)) and o or false; CLS[path] = c end
    return c or nil
end
local function isA(o, path) local c = cls(path); if not (c and valid(o)) then return false end local ok, v = pcall(function() return o:IsA(c) end); return ok and v == true end
local function vec(v) return { x = num(v.X), y = num(v.Y), z = num(v.Z) } end      -- copied at once into numbers
-- A unit's true place is its realPos: its actor location stays where it was drawn last (proven 2026-12-05).
local function unitPos(u)
    local ok, v = pcall(function() return vec(u.realPos) end)
    if ok and v and (v.x ~= 0 or v.y ~= 0) then return v end
    local ok2, v2 = pcall(function() return vec(u:K2_GetActorLocation()) end)
    return ok2 and v2 or nil
end
local function pathOf(o) local ok, p = pcall(function() return o:GetFullName():match("^%S+%s+(.+)$") end); return ok and p or nil end
local function find(path)
    if type(path) ~= "string" then return nil end
    local ok, o = pcall(StaticFindObject, path)
    if ok and valid(o) then return o end
    return nil
end
local function ground(x, y)
    local KSL = find("/Script/Engine.Default__KismetSystemLibrary")
    if not KSL then return nil end
    local black = { R = 0, G = 0, B = 0, A = 0 }
    local hit = {}
    local was = KSL:LineTraceSingle(Bridge.world(), { X = x, Y = y, Z = 60000 }, { X = x, Y = y, Z = -20000 }, 0, false, {}, 0, hit, true, black, black, 0.0)
    if not was then return nil end
    local z = nil
    pcall(function() z = num(hit.ImpactPoint.Z) end)
    return z
end
local function engine() local e = FindFirstOf("RTSMultiEngineCPP"); return valid(e) and e or nil end
local function regionAt(x, y)
    local eng = engine()
    if not eng then return nil end
    local ok, r = pcall(function() return eng:getRegionByPos({ X = x, Y = y, Z = 0.0 }, false) end)
    if ok and isA(r, REGION_PATH) then return r end
    return nil
end
-- the tree foliage, found for this look only
local function treeComps()
    local eng = engine()
    if not eng then return {} end
    local names = {}
    pcall(function()
        local t = eng.treeMeshes
        for i = 1, #t do local mm = t[i]; if valid(mm) then names[mm:GetFName():ToString()] = true end end
    end)
    local out = {}
    for _, c in ipairs(FindAllOf("FoliageInstancedStaticMeshComponent") or {}) do
        pcall(function()
            if not valid(c) then return end
            local mm = c.StaticMesh
            if not valid(mm) then return end
            local n = mm:GetFName():ToString()
            if names[n] then out[#out + 1] = { c = c, fir = n:lower():find("fir") ~= nil } end
        end)
    end
    return out
end
local function treesAt(comps, x, y, z, rcm)
    local total, fir = 0, 0
    for _, e in ipairs(comps) do
        pcall(function()
            local a = e.c:GetInstancesOverlappingSphere({ X = x, Y = y, Z = z }, rcm, true)
            local n = type(a) == "table" and #a or 0
            total = total + n
            if e.fir then fir = fir + n end
        end)
    end
    return total, fir
end

-- the player, the home region (the one of the player's holding most people), the calendar and the game clock
local API
local function cfg() return API.settings end
local function world()
    local cal = API.view.calendar()
    if not cal then return nil end
    local me = Bridge.playerPawn and Bridge.playerPawn(true)
    if not valid(me) then return nil end
    local w = { at = os.clock(), me = me, meName = me:GetFullName(), daysTotal = math.floor(num(cal.daysTotal)), season = math.floor(num(cal.season)),
        month = math.floor(num(cal.month)), year = math.floor(num(cal.year)) }
    w.level = tostring(Bridge.levelName and Bridge.levelName() or "?")
    -- one pass over the regions gives both: the people of all the player's regions (what API.view.population().total
    -- gives; that view walked the regions a second time) and the largest of them
    local best, bn, people = nil, nil, 0
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        pcall(function()
            if not isA(r, REGION_PATH) then return end
            local own = r.ownerPawn
            if valid(own) and own:GetFullName() == w.meName then
                local n = num(r:getNumTotalPopulation())
                if n > 0 then people = people + math.floor(n) end
                if not bn or n > bn then best, bn = r, n end
            end
        end)
    end
    w.people = people
    if not best then return nil end
    w.region, w.homePeople = best, bn
    pcall(function() w.homeFull = best:GetFullName(); w.homeName = best.regionName:ToString() end)
    if not w.homeFull then return nil end
    w.clock = w.daysTotal
    -- the game's clock: by its remembered path (a search by class only when that no longer finds it)
    local tc = find(S.tcPath)
    if not tc then tc = FindFirstOf("TemporalComponent"); S.tcPath = valid(tc) and pathOf(tc) or nil end
    if valid(tc) then
        local ok, t = pcall(function() return tc:getTotalDaysAndHours() end)
        if ok and type(t) == "number" and t >= w.daysTotal - 1 then w.clock = t end
    end
    return w
end

-- buildings as plain values: all of them (woods keep clear of every building), the village's middle (the player's
-- buildings in the home region), and the player's finished hunting camps
local function lookBuildings(w)
    local all, camps, sx, sy, sn, ax, ay, an = {}, {}, 0, 0, 0, 0, 0, 0
    local granaries = 0
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        pcall(function()
            if not isA(b, BUILDING_PATH) then return end
            local l = vec(b:K2_GetActorLocation())
            local t = math.floor(num(b.Data.bType))
            local own = b.ownerPawn
            local mine = valid(own) and own:GetFullName() == w.meName
            all[#all + 1] = { x = l.x, y = l.y, t = t, mine = mine or nil }
            if not mine then return end
            local home = false
            pcall(function() local reg = b.Region; home = valid(reg) and reg:GetFullName() == w.homeFull end)
            local built = b.Data.constructed ~= false
            if t ~= 5 and t ~= 10 then
                ax, ay, an = ax + l.x, ay + l.y, an + 1
                if home then sx, sy, sn = sx + l.x, sy + l.y, sn + 1 end
            end
            if t == CAMP_TYPE and built then camps[#camps + 1] = { path = pathOf(b), full = b:GetFullName(), x = l.x, y = l.y, z = l.z, home = home } end
            if GRANARY[t] and built and home then granaries = granaries + 1 end
        end)
    end
    w.buildings, w.camps, w.granaries = all, camps, granaries
    if sn > 0 then w.cx, w.cy = sx / sn, sy / sn elseif an > 0 then w.cx, w.cy = ax / an, ay / an end
end
local function lookRivers()
    local segs = {}
    for _, r in ipairs(FindAllOf("BP_River_C") or {}) do
        pcall(function()
            local sp = r.SplineComp
            local len = num(sp:GetSplineLength())
            local n = math.max(1, math.ceil(len / 1500))
            local hw = num(sp:GetFloatPropertyAtSplinePoint(0, FName("RiverWidth"))) / 2
            local px, py
            for i = 0, n do
                local p = vec(sp:GetLocationAtDistanceAlongSpline(len * i / n, 1))
                if px then segs[#segs + 1] = { ax = px, ay = py, bx = p.x, by = p.y, hw = hw } end
                px, py = p.x, p.y
            end
        end)
    end
    return segs
end

-- ---------------------------------------------------------------- the woods: a survey in pieces (home region only)
local function startSurvey(W)
    local C = cfg()
    local cands = {}
    local r = C.NEAR_MIN_M
    while r <= C.NEAR_MAX_M do
        for k = 0, 15 do
            local a = k * math.pi / 8 + (r / 100) * 0.13          -- each ring turned a little, so bearings do not line up
            cands[#cands + 1] = { x = W.cx + math.cos(a) * r * 100, y = W.cy + math.sin(a) * r * 100 }
        end
        r = r + 50
    end
    S.survey = { cands = cands, i = 0, woods = {}, rejected = {}, cx = W.cx, cy = W.cy, homeFull = W.homeFull, day = W.daysTotal, at = os.clock() }
end
local function reject(job, why) job.rejected[why] = (job.rejected[why] or 0) + 1 end
local function surveyStep(W, perLook)
    local job = S.survey
    if not job then return true end
    local C = cfg()
    local comps = treeComps()
    local n = 0
    while job.i < #job.cands and n < perLook do
        job.i, n = job.i + 1, n + 1
        local c = job.cands[job.i]
        local ok = math.abs(c.x) < MAP_EDGE and math.abs(c.y) < MAP_EDGE
        if not ok then reject(job, "map edge") end
        if ok then for _, b in ipairs(W.buildings or {}) do if d2(c.x, c.y, b.x, b.y) < (C.CLEAR_BUILDINGS_M * 100) ^ 2 then ok = false; reject(job, "buildings"); break end end end
        if ok then for _, s in ipairs(W.rivers or {}) do if segDist(c.x, c.y, s.ax, s.ay, s.bx, s.by) - s.hw < 3000 then ok = false; reject(job, "river"); break end end end
        if ok then
            local reg = regionAt(c.x, c.y)
            local inHome = false
            if reg then pcall(function() inHome = reg:GetFullName() == job.homeFull end) end
            if not inHome then ok = false; reject(job, "outside your home region") end
        end
        local z
        if ok then z = ground(c.x, c.y); if not z then ok = false; reject(job, "no ground") end end
        if ok then
            local t, fir = treesAt(comps, c.x, c.y, z + 500, C.WOODS_RADIUS_M * 100)
            if t < C.WOODS_MIN_TREES then ok = false; reject(job, "too few trees") else
                -- fir is the only kind told apart: the rest (oak, birch and the like) is a broadleaf wood
                local kind = fir > t * 0.6 and "fir wood" or (fir < t * 0.4 and "broadleaf wood" or "mixed wood")
                local dm = round(dist(c.x, c.y, job.cx, job.cy) / 1000) * 10
                local dir = compass(job.cx, job.cy, c.x, c.y)
                job.woods[#job.woods + 1] = { x = round(c.x), y = round(c.y), z = round(z), trees = t, fir = fir, kind = kind, dm = dm, dir = dir,
                    name = "the " .. kind .. " " .. dm .. " m " .. dir .. " of the village" }
            end
        end
    end
    return job.i >= #job.cands
end

-- ---------------------------------------------------------------- the records (follow the save, through api.store)
local function data()
    local d = API.store.get()
    d.levels = nil                                    -- the first design's records (moved real herds): not used any more
    d.games = type(d.games) == "table" and d.games or {}
    return d
end
local function fresh(day)
    return { startDay = day, herds = {}, nextId = 1, given = 0, nextRumourDay = nil, fadeDay = nil, lastDay = day, log = {}, walks = {},
        larder = 0, broughtIn = 0 }
end
local function rec(level, day)
    local d = data()
    local R = d.games[level]
    if type(R) ~= "table" then R = fresh(day); d.games[level] = R; S.dirty = true end
    R.herds = type(R.herds) == "table" and R.herds or {}
    R.walks = type(R.walks) == "table" and R.walks or {}
    R.log = type(R.log) == "table" and R.log or {}
    return R
end
local function note(R, day, text)
    R.log[#R.log + 1] = "day " .. tostring(day) .. ": " .. text
    while #R.log > 30 do table.remove(R.log, 1) end
    if S.dryRun then return end           -- a dry run plans on a copy: nothing is said, nothing saved
    S.dirty = true
    API.log(text)
end
local function saveSoon(force)
    if not S.dirty then return end
    if force or os.clock() - (S.savedAt or 0) > 30 then
        API.store.save(); S.dirty, S.savedAt = false, os.clock()
    end
end
local function herdById(R, id) for _, h in ipairs(R.herds) do if h.id == tonumber(id) then return h end end return nil end
local function liveHerds(R) local out = {}; for _, h in ipairs(R.herds) do if h.state ~= "gone" then out[#out + 1] = h end end return out end
local function unfound(h) return h.state == "rumoured" or h.state == "hidden" end

-- ---------------------------------------------------------------- log lines (the weather plugin's proven way)
local function ensureLogWords()
    local tables = 0
    for _, path in ipairs(LOG_TABLES) do
        local tt = find(path)
        if tt and tt:FindRow(LOG_TEMPLATE) then
            tables = tables + 1
            local have = {}
            tt:ForEachRow(function(name) local k = tostring(name); if k:sub(1, 9) == "dd_hdlog_" then have[k] = true end end)
            for key, text in pairs(LOG_WORDS) do
                if not have[key] then tt:AddRow(key, tt:FindRow(LOG_TEMPLATE)); have[key] = true end
                local row = tt:FindRow(key)
                -- every language column in its own words (the Domesday i18n layer; English where it has none)
                local D = Bridge.Domesday
                local function TL(lang)
                    if D and D.tl then local ok, s = pcall(D.tl, lang, text, nil, "herds"); if ok and type(s) == "string" then return s end end
                    return text
                end
                if row and (row.en_US:ToString() ~= text or row.de_DE:ToString() ~= TL("de_DE")) then
                    for _, lang in ipairs(LANGS) do row[lang] = TL(lang) end
                end
            end
        end
    end
    return tables
end
-- one line in the game's log (never a popup), attached to the player's building nearest the spot
local function logLine(key, suffix, x, y)
    local me = Bridge.playerPawn(true)
    if not valid(me) then return false, "no player" end
    local meName = me:GetFullName()
    if S.logWordsWorld ~= meName then
        if ensureLogWords() == 0 then return false, "the log text tables were not found" end
        S.logWordsWorld = meName
    end
    local best, bd
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        pcall(function()
            if not isA(b, BUILDING_PATH) then return end
            local own = b.ownerPawn
            if not (valid(own) and own:GetFullName() == meName) then return end
            local l = vec(b:K2_GetActorLocation()); local dd = d2(l.x, l.y, x, y)
            if not bd or dd < bd then best, bd = b, dd end
        end)
    end
    if not best then return false, "no building of yours to attach it to" end
    local l = vec(best:K2_GetActorLocation())
    Bridge.log("herds: addLog " .. key)
    me:addLog(FName("pop"), key .. (suffix and ("+: " .. suffix) or ""), "", 0, { X = l.x, Y = l.y, Z = l.z }, best)
    return true
end
-- something the player should hear: the records, the Mod page, and (once proven, if switched on) the game's log
local function say(R, day, key, suffix, x, y)
    local text = tx(LOG_WORDS[key] or key) .. " " .. tostring(suffix or "")      -- the suffix comes in the player's language
    note(R, day, text)
    if S.dryRun then return end
    if cfg().LOG_LINES and PROVEN.log_line then
        local ok, did, why = pcall(logLine, key, suffix, x, y)
        if not (ok and did) then S.logProblem = tostring(ok and why or did) end
    end
end

-- ---------------------------------------------------------------- the plan (plain values: the dry run and stand-ins use it too)
-- W = { daysTotal, clock, season, people, cx, cy, buildings, woods, camps, ground = fn(x, y) or nil }
local function phase(W, R, C)
    local young = W.people < C.EARLY_PEOPLE and W.daysTotal - num(R.startDay) < C.YOUNG_DAYS
    local fadeT = 0
    if R.fadeDay then fadeT = clamp((W.daysTotal - R.fadeDay) / math.max(1, C.FADE_DAYS), 0, 1) end
    return young, fadeT
end
-- a wood may take a herd: clear of buildings now, and away from the other herds' woods
local function woodFree(W, R, C, wood, except)
    for _, b in ipairs(W.buildings or {}) do if d2(wood.x, wood.y, b.x, b.y) < (C.CLEAR_BUILDINGS_M * 100) ^ 2 then return false end end
    for _, h in ipairs(R.herds) do
        if h ~= except and h.state ~= "gone" and h.wood and d2(wood.x, wood.y, h.wood.x, h.wood.y) < (C.SITE_APART_M * 100) ^ 2 then return false end
    end
    return true
end
-- the rumour's wood: a good wood round 250 m out (near enough for a young village, clear of the fields)
local function pickRumourWood(W, R, C)
    local best, bs
    for _, wd in ipairs(W.woods or {}) do
        if woodFree(W, R, C, wd, nil) then
            local s = wd.trees * 0.3 - math.abs(wd.dm - 250)
            if not bs or s > bs then best, bs = wd, s end
        end
    end
    return best
end
-- where a herd wanders to: another wood, farther from the village when there is one (one of the best three, by turn)
local function pickWanderWood(W, R, C, h)
    local here = h.wood
    local cands = {}
    for _, wd in ipairs(W.woods or {}) do
        if (not here or d2(wd.x, wd.y, here.x, here.y) >= (C.SITE_APART_M * 100) ^ 2) and woodFree(W, R, C, wd, h) then cands[#cands + 1] = wd end
    end
    if #cands == 0 then return nil end
    local farther = {}
    for _, wd in ipairs(cands) do if not here or wd.dm >= num(here.dm) then farther[#farther + 1] = wd end end
    local list = #farther > 0 and farther or cands
    table.sort(list, function(a, b) return a.dm + a.trees * 0.1 > b.dm + b.trees * 0.1 end)
    return list[(num(h.id) + num(h.moves)) % math.min(3, #list) + 1]
end
-- the wood's points: its middle and two more 14 m out, on the village's side
local function woodPoints(W, wood)
    local pts = { { x = wood.x, y = wood.y, z = wood.z } }
    local a0 = math.atan(num(W.cy) - wood.y, num(W.cx) - wood.x)
    for _, da in ipairs({ math.pi / 3, -math.pi / 3 }) do
        local x, y = round(wood.x + math.cos(a0 + da) * K.POINT_CM), round(wood.y + math.sin(a0 + da) * K.POINT_CM)
        local z = W.ground and W.ground(x, y) or nil
        pts[#pts + 1] = { x = x, y = y, z = round(z or wood.z) }
    end
    return pts
end
local function placeHerd(W, h, wood)
    h.wood = { x = wood.x, y = wood.y, z = wood.z, kind = wood.kind, dm = wood.dm, dir = wood.dir, name = wood.name, points = woodPoints(W, wood) }
    h.placedDay, h.presence, h.lastWho = W.daysTotal, 0, nil
end
-- Small Game one trip brings: generous while young, smaller as the herds fade; never below the floor (half of full,
-- falling to nothing while they fade, as they are leaving anyway). Returns n, floor, minimum.
-- A trip goes only when it can bring the setting's "at least" (lo); while the herds fade, 1 will do (the settings say
-- so). A "least" set above the "most" is taken down to the most, so "at most" always holds.
local function tripYield(C, h, young, fadeT)
    local lo, hi = C.YIELD_MIN, C.YIELD_MAX
    if young then lo, hi = C.YIELD_YOUNG_MIN, C.YIELD_YOUNG_MAX end
    lo, hi = math.max(1, math.floor(num(lo))), math.max(1, math.floor(num(hi)))
    if lo > hi then lo = hi end
    local base = lo + (num(h.trips) % (hi - lo + 1))
    local minimum = lo
    if fadeT > 0 then base = math.max(1, round(base * (1 - 0.5 * fadeT))); minimum = 1 end
    local floor = math.ceil(num(h.full) * C.FLOOR_PCT / 100 * (1 - fadeT))
    local n = math.min(base, math.floor(num(h.stock) - floor))
    return n, floor, minimum
end
local function herdLine(h)
    if not h.wood then return "herd " .. tostring(h.id) .. " (no wood)" end
    return h.wood.name
end

-- a new rumour, a find, a move, a departure (records and words; the caller saves)
local function giveRumour(W, R, C, wood)
    local h = { id = R.nextId, state = "rumoured", full = C.HERD_FULL, stock = C.HERD_FULL, givenDay = W.daysTotal, trips = 0, taken = 0, moves = 0 }
    R.nextId = R.nextId + 1
    placeHerd(W, h, wood)
    local voice = VOICES[(h.id - 1) % #VOICES + 1]
    local place = tx("in {place}", { place = woodName(wood) })
    h.heard = tx(LOG_WORDS[voice]) .. " " .. place
    R.herds[#R.herds + 1] = h
    R.given = num(R.given) + 1
    R.nextRumourDay = W.daysTotal + C.RUMOUR_GAP_DAYS
    say(R, W.daysTotal, voice, place, wood.x, wood.y)
    if not S.dryRun then API.emit("herds.rumour", { herd = h.id, place = wood.name, x = m(wood.x), y = m(wood.y), day = W.daysTotal }) end
    return h
end
local function markFound(W, R, h, who)
    h.state, h.foundDay, h.foundBy = "found", W.daysTotal, who
    -- who found them: "you", "your soldiers", "villagers" in the player's language; a villager's own name as it is
    local by = who and ((who == "you" or who == "your soldiers" or who == "villagers") and tx(who) or who) or nil
    say(R, W.daysTotal, "dd_hdlog_found", tx("in {place}", { place = woodName(h.wood) }) .. (by and (" (" .. by .. ")") or ""), h.wood.x, h.wood.y)
    if not S.dryRun then API.emit("herds.found", { herd = h.id, place = h.wood.name, by = who, x = m(h.wood.x), y = m(h.wood.y), day = W.daysTotal }) end
end
local function moveHerd(W, R, C, h, why)
    local to = pickWanderWood(W, R, C, h)
    if not to then h.moveDue = nil; h.moveWhy = "no other wood in your home region is free for it"; return false end
    local from = h.wood
    -- the hint's plain parts are kept too (hintTo), so it can be said again later in the player's language
    local part = { dir = compass(from.x, from.y, to.x, to.y), kind = to.kind, dm = to.dm }
    local hint = hintWords(part)
    placeHerd(W, h, to)
    h.state, h.moves, h.moveDue, h.moveWhy, h.hint, h.movedDay = "hidden", num(h.moves) + 1, nil, nil, hint, W.daysTotal
    h.hintTo = part
    h.heard = tx(LOG_WORDS.dd_hdlog_moved) .. " " .. hint
    say(R, W.daysTotal, "dd_hdlog_moved", hint .. (why and (" (" .. tx(why) .. ")") or ""), to.x, to.y)
    if not S.dryRun then API.emit("herds.moved", { herd = h.id, hint = hint, x = m(to.x), y = m(to.y), day = W.daysTotal }) end
    return true
end
local function leave(W, R, h)
    local wasFound = h.state == "found" or num(h.foundDay) > 0
    h.state, h.leftDay = "gone", W.daysTotal
    if wasFound then say(R, W.daysTotal, "dd_hdlog_left", tx("{place} for good", { place = woodName(h.wood) }), h.wood.x, h.wood.y)
    else note(R, W.daysTotal, "the hares in " .. h.wood.name .. " were never found, and have gone") end
    if not S.dryRun then API.emit("herds.left", { herd = h.id, place = h.wood.name, day = W.daysTotal }) end
end

-- once a game day (or for the days skipped): regrowth, the fade, wandering due, leaving
local function daily(W, R, C)
    local days = clamp(W.daysTotal - num(R.lastDay), 0, 60)
    R.lastDay = W.daysTotal
    local young, fadeT = phase(W, R, C)
    if not young and not R.fadeDay then
        R.fadeDay, fadeT = W.daysTotal, 0
        if #R.herds > 0 then note(R, W.daysTotal, "the village is no longer young: the hidden herds begin to fade") end
    end
    for _, h in ipairs(R.herds) do
        if h.state ~= "gone" then
            local grow = days * C.REGROW / math.max(1, C.REGROW_DAYS) * (1 - fadeT)
            h.stock = math.min(num(h.full), num(h.stock) + grow)
            if R.fadeDay and (fadeT >= 1 or num(h.stock) < 1) and not h.walk then leave(W, R, h)
            elseif C.WANDER and fadeT == 0 and C.WANDER_EVERY_DAYS > 0 and W.daysTotal - num(h.placedDay) >= C.WANDER_EVERY_DAYS then h.moveDue = "every " .. C.WANDER_EVERY_DAYS .. " days" end
        end
    end
    if R.lastSeason ~= nil and R.lastSeason ~= W.season and C.WANDER and C.WANDER_EVERY_DAYS <= 0 and fadeT == 0 then
        for _, h in ipairs(R.herds) do
            if h.state ~= "gone" and W.daysTotal - num(h.placedDay) >= C.MIN_STAY_DAYS then h.moveDue = "a new season" end
        end
    end
    R.lastSeason = W.season
    S.dirty = true
end
-- each look: a rumour due, herds to move (not while someone of yours is on the way to them), building near a herd
local function plan(W, R, C)
    local young, fadeT = phase(W, R, C)
    R.nextRumourDay = R.nextRumourDay or (num(R.startDay) + C.RUMOUR_FIRST_DAYS)
    S.why = nil
    if not young or R.fadeDay then S.why = "no new rumours: the village is no longer young (" .. (W.people >= C.EARLY_PEOPLE and (W.people .. " people") or "its first year is over") .. ")"
    elseif num(R.given) >= C.MAX_HERDS then S.why = "no new rumours: all " .. C.MAX_HERDS .. " hidden herds have been given"
    elseif W.daysTotal < R.nextRumourDay then S.why = "the next rumour comes about day " .. R.nextRumourDay
    elseif not W.woods then S.why = "a rumour is due: waiting for the look at the woods"
    else
        local wood = pickRumourWood(W, R, C)
        if wood then giveRumour(W, R, C, wood) else S.why = "a rumour is due, but no wood in your home region qualifies (" .. C.NEAR_MIN_M .. "-" .. C.NEAR_MAX_M .. " m out, " .. C.CLEAR_BUILDINGS_M .. " m from buildings)" end
    end
    if W.woods and fadeT == 0 then
        for _, h in ipairs(R.herds) do
            if h.state ~= "gone" and h.wood and not h.moveDue then
                for _, b in ipairs(W.buildings or {}) do
                    if d2(h.wood.x, h.wood.y, b.x, b.y) < (C.CLEAR_BUILDINGS_M * 50) ^ 2 then h.moveDue = "scared off by building"; break end
                end
            end
            if h.moveDue and not h.walk then moveHerd(W, R, C, h, h.moveDue ~= "a new season" and h.moveDue or nil) end
        end
    end
end

-- ---------------------------------------------------------------- who of the player's is near each wood
-- { [i] = who } for spots { { x, y } }: you in visit mode, your soldiers (commanded squads), or a villager of the home
-- region (at work, or sent to look). Positions from realPos.
local function explorersAt(W, spots, rcm)
    local found = {}
    if #spots == 0 then return found end
    local R2 = rcm ^ 2
    local function mark(x, y, who)
        for i, s in ipairs(spots) do if not found[i] and d2(x, y, s.x, s.y) < R2 then found[i] = who end end
    end
    local me = W.me
    pcall(function()      -- the player walking about in visit mode: the controller holds another pawn
        local pc = FindFirstOf("PlayerController")
        local p = valid(pc) and pc.Pawn or nil
        if valid(p) and p:GetFullName() ~= W.meName then local v = unitPos(p); if v then mark(v.x, v.y, "you") end end
    end)
    pcall(function()      -- the player's squads (retinue, militia, hired companies) with men out
        local sc = FindFirstOf("SquadComponent")
        if not valid(sc) then return end
        local cs = me.commandedSquads
        for i = 1, #cs do
            local h = { Value = num(cs[i].Value) }
            if sc:IsValidSquad(h) and num(sc:GetSquadUnitCount(h)) > 0 then
                local s = sc:GetSquad(h)
                local wc = s.WeightedCenter
                mark(num(wc.X), num(wc.Y), "your soldiers")
                local arr = s.unitArr
                for k = 1, math.min(#arr, 4) do
                    local u = arr[k]:get()
                    if isA(u, UNIT_PATH) then local v = unitPos(u); if v then mark(v.x, v.y, "your soldiers") end end
                end
            end
        end
    end)
    pcall(function()      -- the villagers of the home region
        local wf = W.region.workerFamilies
        for i = 1, #wf do
            pcall(function()
                local mm = wf[i].familyMembers
                for j = 1, #mm do
                    local u = mm[j]
                    if isA(u, UNIT_PATH) then
                        local v = unitPos(u)
                        if v then
                            for k, s in ipairs(spots) do
                                if not found[k] and d2(v.x, v.y, s.x, s.y) < R2 then
                                    local nm = "villagers"
                                    pcall(function() nm = u.DisplayName:ToString() end)
                                    found[k] = nm
                                end
                            end
                        end
                    end
                end
            end)
        end
    end)
    return found
end
local function exploreLook(W, R, C, dt)
    local spots, idx = {}, {}
    for _, h in ipairs(R.herds) do if unfound(h) and h.wood then spots[#spots + 1] = { x = h.wood.x, y = h.wood.y }; idx[#spots] = h end end
    if #spots == 0 then return end
    local who = explorersAt(W, spots, C.EXPLORE_RADIUS_M * 100)
    for j, h in ipairs(idx) do
        if who[j] then
            h.presence = num(h.presence) + math.min(dt, 10)
            h.lastWho = who[j]
            if h.presence >= C.EXPLORE_SECONDS then markFound(W, R, h, who[j]) end
            S.dirty = true
        end
    end
end

-- ---------------------------------------------------------------- the walker (shape of companies' deliveries.lua)
-- A walk: { kind = "trip" | "look", herd, key (the unit's path, this session only), name, fam, session, legs = { { x, y,
-- z, near, what } }, li, legSince, prog, progD, best, sends, stuck, at, carried, yield, noGoods, camp }. Plain values.
-- (Read from the decompiled game code on 2026-12-13, knowledge/game/inside-settask.md, untested live: ID is -1, a
-- work-slot number for field work only; a task to (0, 0, 0) is ended by the game at once, so sendLeg gives none
-- there; no label is set by these walks, and one would have to be set AFTER setTask, which clears it.)
local function goTask(x, y, z)
    local function point() return { Pos = { X = x + 0.0, Y = y + 0.0, Z = z + 0.0 }, floor = 0, Rotation = { Pitch = 0.0, Yaw = 0.0, Roll = 0.0 } } end
    return { Type = T_GOTO, TargetLocation = point(), finalLocation = point(), targetEntityLocation = { X = x + 0.0, Y = y + 0.0, Z = z + 0.0 },
        resourceType = 0, resourceAmt = 0, executed = false, ID = -1, bPaidInAdvance = false }
end
local function unitOf(wk)
    if wk.session ~= S.session then return nil end
    local u = find(wk.key)
    if not isA(u, UNIT_PATH) then return nil end
    local ok, same = pcall(function() return u.dead ~= true and u.DisplayName:ToString() == wk.name and math.floor(num(u.workerFamilyID)) == wk.fam end)
    if ok and same then return u end
    return nil
end
local function readUnit(u)
    local out = nil
    pcall(function()
        local ts = u.Tasks
        local task = #ts > 0 and math.floor(num(ts[1].Type)) or 0
        local p = u.realPos
        out = { task = task, x = num(p.X), y = num(p.Y), z = num(p.Z) }
        if task == T_GOTO then local f = ts[1].finalLocation.Pos; out.gx, out.gy = num(f.X), num(f.Y) end
    end)
    return out
end
local function sendLeg(u, wk, first)
    local leg = wk.legs[wk.li]
    wk.sends, wk.at = num(wk.sends) + 1, os.time()
    if first then Bridge.log("herds: setTask(GoToLocation " .. m(leg.x) .. "," .. m(leg.y) .. ") for " .. tostring(wk.name) .. " (" .. wk.kind .. ", " .. tostring(leg.what) .. ")") end
    -- (never to a place that reads as (0, 0, 0): counted as an order that failed, so the caps on orders still end it)
    local nowhere = num(leg.x) == 0 and num(leg.y) == 0 and num(leg.z) == 0
    local ok = not nowhere and pcall(function() u:setTask(goTask(leg.x, leg.y, leg.z)) end)
    if not ok then wk.failed = num(wk.failed) + 1 end
    return ok == true
end
if Bridge.TESTKIT then S.kit = { sendLeg = sendLeg, goTask = goTask } end   -- (the desk tests of tools\testkit)
local function beginLeg(W, u, wk)
    wk.legSince, wk.prog, wk.progD, wk.best, wk.sends, wk.stuck = W.clock, W.clock, nil, nil, 0, 0
    -- the leg's time limit grows with its length: a hunter covers about 58 m a game day (measured 2026-12-06), so the
    -- flat 4 days gave up a 400 m walk that was going well. Being stuck is caught sooner by STUCK_DAYS.
    wk.legLimit = K.LEG_DAYS
    local p = readUnit(u)
    local leg = wk.legs[wk.li]
    if p and leg then wk.legLimit = math.max(K.LEG_DAYS, K.LEG_DAYS + dist(p.x, p.y, leg.x, leg.y) / 100 / K.PACE_M_DAY) end
    return sendLeg(u, wk, true)
end

-- Small Game into the home granary (the companies' way: storeFor, addToInventory). Returns n put in, and where or why.
local function granaryOf(W)
    local found
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        if not found then
            pcall(function()
                if not isA(b, BUILDING_PATH) or not GRANARY[math.floor(num(b.Data.bType))] then return end
                local own = b.ownerPawn
                if not (valid(own) and own:GetFullName() == W.meName) then return end
                if b.Data.constructed == false then return end
                local reg = b.Region
                if not (valid(reg) and reg:GetFullName() == W.homeFull) then return end
                found = b
            end)
        end
    end
    return found
end
local function stock(W)
    local ok, v = pcall(function() return tonumber(W.region:getStockOfGood(SMALL_GAME, false, false)) end)
    return ok and num(v) or nil
end
local function give(W, n)
    n = math.floor(num(n))
    if n <= 0 then return 0, "nothing to give" end
    local g = granaryOf(W)
    if not g then return 0, "no finished granary of yours in the home region" end
    local before = stock(W)
    Bridge.log("herds: addToInventory(" .. SMALL_GAME .. ", " .. n .. ") at a granary")
    local ok, err = pcall(function() g:addToInventory({ Type = SMALL_GAME, amt = n }) end)
    if not ok then return 0, "addToInventory failed: " .. tostring(err) end
    return n, "the granary (Small Game in the stores " .. tostring(before) .. " -> " .. tostring(stock(W)) .. ")"
end
-- what a trip brought home: into the granary once giving is proven, else kept in the larder record
local function bringIn(W, R, wk, n, how)
    if n <= 0 then return end
    local h = herdById(R, wk.herd)
    local place = (h and h.wood) and h.wood.name or "the woods"
    if wk.noGoods then
        place = woodName(h and h.wood)                 -- this line is said in the player's language
        note(R, W.daysTotal, tx("{who} came back from {place}{how}; {n} Small Game would go into the granary (a test trip: no goods, and the herd keeps its hares)",
            { who = wk.name, place = place, how = how, n = n }))
        return
    end
    if PROVEN.give then
        local put, where = give(W, n)
        if put > 0 then R.broughtIn = num(R.broughtIn) + put; note(R, W.daysTotal, wk.name .. " brought " .. put .. " Small Game from " .. place .. how .. " into " .. where); return end
        R.larder = num(R.larder) + n
        note(R, W.daysTotal, wk.name .. " brought " .. n .. " Small Game from " .. place .. how .. "; kept for now: " .. tostring(where))
        return
    end
    R.larder = num(R.larder) + n
    note(R, W.daysTotal, wk.name .. " brought " .. n .. " Small Game from " .. place .. how .. "; kept in the records (giving goods is not switched on yet)")
end

local function endWalk(W, R, wk, why)
    wk.done, wk.why, wk.endDay = true, why, W.daysTotal
    local h = herdById(R, wk.herd)
    if h then h.walk = nil end
    if wk.kind == "trip" then
        if h and not wk.noGoods then h.lastTripEnd = W.clock end          -- a test trip does not start the hunters' rest
        if num(wk.carried) > 0 then bringIn(W, R, wk, wk.carried, " (" .. why .. ", it came in at once)"); wk.carried = 0
        else note(R, W.daysTotal, "the hunting trip to " .. (h and herdLine(h) or "the woods") .. " was given up: " .. tostring(wk.name) .. " " .. why) end
    else
        note(R, W.daysTotal, tostring(wk.name) .. " stopped looking round " .. (h and herdLine(h) or "the woods") .. ": " .. why)
    end
    S.dirty = true
end
local function nextLeg(W, R, wk, u)
    local h = herdById(R, wk.herd)
    local leg = wk.legs[wk.li]
    local nxt = wk.legs[wk.li + 1]
    -- the last point in the wood: the hunt is done, what was caught leaves the herd now
    -- (a test trip, noGoods, brings nothing in, so it takes nothing: the herd keeps its hares and its count of trips)
    if wk.kind == "trip" and leg.what == "wood" and nxt and nxt.what == "camp" and h then
        local C = cfg()
        local young, fadeT = phase(W, R, C)
        local n = tripYield(C, h, young, fadeT)
        n = math.max(0, math.min(n, num(wk.yield)))
        if not wk.noGoods then
            h.stock = num(h.stock) - n
            h.taken, h.trips = num(h.taken) + n, num(h.trips) + 1
        end
        wk.carried = n
    end
    if not nxt then
        wk.done, wk.endDay = true, W.daysTotal
        if h then h.walk = nil end
        if wk.kind == "trip" then
            if h and not wk.noGoods then h.lastTripEnd = W.clock end
            bringIn(W, R, wk, num(wk.carried), "")
            wk.carried = 0
            if not S.dryRun then API.emit("herds.trip", { herd = wk.herd, by = wk.name, day = W.daysTotal }) end
        else
            note(R, W.daysTotal, tostring(wk.name) .. " has looked round " .. (h and herdLine(h) or "the woods"))
        end
        S.dirty = true
        return
    end
    wk.li = wk.li + 1
    if not beginLeg(W, u, wk) then endWalk(W, R, wk, "could not be sent on") end
end
local function stepWalk(W, R, wk)
    local hh = herdById(R, wk.herd)
    if wk.kind == "look" and not (hh and unfound(hh)) then          -- found (or gone) meanwhile: nothing more to look for
        wk.done, wk.why, wk.endDay = true, "the herd was found", W.daysTotal
        if hh then hh.walk = nil end
        return
    end
    local u = unitOf(wk)
    if not u then return endWalk(W, R, wk, wk.session ~= S.session and "was on the way when a save was loaded" or "could not be found (dead, or gone)") end
    local p = readUnit(u)
    if not p then return endWalk(W, R, wk, "could not be read") end
    local leg = wk.legs[wk.li]
    local near = num(leg.near)
    local d = dist(p.x, p.y, leg.x, leg.y) / 100
    local arrived = d <= near
    if wk.best == nil or d < wk.best then wk.best = d end
    local ours = p.task == T_GOTO and p.gx ~= nil and dist(p.gx, p.gy, leg.x, leg.y) < 150
    -- the game gave them other work right at the place (it may, the moment a walk ends): arrived
    if not arrived and not ours and wk.best <= near * K.TOOK_NEAR then arrived = true end
    if arrived then return nextLeg(W, R, wk, u) end
    if W.clock - num(wk.legSince) > math.max(K.LEG_DAYS, num(wk.legLimit)) then return endWalk(W, R, wk, "took too long on the way") end
    if ours then
        if wk.progD == nil or d < wk.progD - K.PROGRESS_M then wk.progD, wk.prog = d, W.clock
        elseif W.clock - num(wk.prog) > K.STUCK_DAYS then
            if num(wk.sends) >= K.MAX_SENDS or num(wk.stuck) >= K.MAX_STUCK then return endWalk(W, R, wk, "was stuck on the way") end
            wk.progD, wk.prog, wk.stuck = d, W.clock, num(wk.stuck) + 1
            sendLeg(u, wk, false)
        end
        return
    end
    if LEAVE[p.task] then wk.busy = p.task; return end       -- eating, fleeing, a fire ...: not pulled out; the leg's time runs on
    if os.time() - num(wk.at) < K.RESEND_S then return end
    if num(wk.sends) >= K.MAX_SENDS then return endWalk(W, R, wk, "kept being called away to other work") end
    wk.retasked = num(wk.retasked) + 1
    wk.progD, wk.prog = d, W.clock
    sendLeg(u, wk, false)
end

-- ---------------------------------------------------------------- who goes
local function heldElsewhere(key, u)
    -- (a person another feature has marked as taken, e.g. sheltering from a storm, 2026-12-13)
    local tk = Bridge.G.taken
    if type(tk) == "table" and tk[key] ~= nil then return true end
    local ah = Bridge.G.animal_handling
    if type(ah) == "table" and type(ah.mem) == "table" and ah.mem[key] then return true end
    local we = Bridge.G.workshop_expertise
    if type(we) == "table" and type(we.walk) == "table" then
        local ok, uid = pcall(function() return u.UniqueID end)
        if ok and uid ~= nil and we.walk[uid] then return true end
    end
    return false
end
local function walking(R, key) for _, wk in ipairs(R.walks) do if not wk.done and wk.key == key then return true end end return false end
-- one person as plain values (and the object, for this call only), or nil and why they may not go.
-- hunter: a camp's own hunter may carry his bow (stance 5) and may be taken from a hunt (task 18).
local function personOf(R, u, hunter)
    if not isA(u, UNIT_PATH) then return nil, "not a person" end
    local out, why = nil, nil
    local ok = pcall(function()
        if u.dead == true then why = "dead"; return end
        local role = math.floor(num(u.currentUnitRole))
        local ts = u.Tasks
        local task = #ts > 0 and math.floor(num(ts[1].Type)) or 0
        if role ~= 0 and role ~= 1 and not (hunter and (role == 2 or role == 3) and task == T_HUNT) then why = "not a grown-up of the household"; return end
        local ar = math.floor(num(u.assignedUnitRole))
        if ar == 4 or ar == 5 then why = "a retainer or soldier (move their squad instead)"; return end
        -- a militia man at his everyday work may go: on 2026-12-06 all 24 men of a 77-person village carried a squad
        -- number (three militia squads of 16) with nobody called up, so "in a squad" left no hunter at all. A man
        -- called to arms is kept out by isBeingRallied, by his role (no longer 0/1) and by his armed stance.
        if u.isBeingRallied == true then why = "being called to arms (move the squad instead)"; return end
        local stance = math.floor(num(u.locomotionStance))
        if BAD_STANCE[stance] and not (hunter and stance == BOW_STANCE) then why = "armed, or with a cart"; return end
        if #u.Inventory > 0 then why = "carrying goods"; return end
        if LEAVE[task] then why = "busy (eating, warming up, fleeing or going home)"; return end
        if not (FREE[task] or task == T_GOTO or (hunter and task == T_HUNT) or (not hunter and (OUTDOOR[task] or task == T_HUNT))) then why = "busy at work (task " .. task .. ")"; return end
        local key = pathOf(u)
        if not key then why = "no name"; return end
        if heldElsewhere(key, u) then why = "held by another feature"; return end
        if walking(R, key) then why = "already walking for the herds"; return end
        local p = u.realPos
        out = { obj = u, key = key, name = u.DisplayName:ToString(), fam = math.floor(num(u.workerFamilyID)), task = task, x = num(p.X), y = num(p.Y), z = num(p.Z) }
    end)
    if not ok then return nil, "could not be read" end
    return out, why
end
-- the camp's people who could go now, free ones first, then the nearest to the wood. Also: how many families work there.
local function huntersFor(W, R, camp, wood)
    local C = cfg()
    local out, fams = {}, 0
    local wf = W.region.workerFamilies
    for i = 1, #wf do
        pcall(function()
            local f = wf[i]
            local a = f.assignedTo
            if not (isA(a, BUILDING_PATH) and a:GetFullName() == camp.full) then return end
            fams = fams + 1
            local sick = false
            pcall(function() local cs = f.ConsumptionStatus; sick = num(cs.sickness) > 0 or num(cs.injured) > 0 end)
            if sick then return end
            local mm = f.familyMembers
            for j = 1, #mm do
                local p = personOf(R, mm[j], true)
                if p then p.free = FREE[p.task] and 0 or 1; p.d = dist(p.x, p.y, wood.x, wood.y); out[#out + 1] = p end
            end
        end)
    end
    -- no family at the camp: any free grown-up of the home region, only if the setting allows it
    if fams == 0 and not C.CAMP_FAMILY_ONLY then
        for i = 1, #wf do
            pcall(function()
                local mm = wf[i].familyMembers
                for j = 1, #mm do
                    local p = personOf(R, mm[j], false)
                    if p and FREE[p.task] then p.free = 0; p.d = dist(p.x, p.y, wood.x, wood.y); out[#out + 1] = p end
                end
            end)
        end
    end
    table.sort(out, function(a, b) if a.free ~= b.free then return a.free < b.free end return a.d < b.d end)
    return out, fams
end
-- the nearest finished hunting camp of the HOME region (its families are the ones huntersFor looks at)
local function campFor(W, wood)
    local best, bd
    for _, c in ipairs(W.camps or {}) do
        if c.home then local dd = dist(c.x, c.y, wood.x, wood.y); if not bd or dd < bd then best, bd = c, dd end end
    end
    return best, bd
end
-- a trip for herd h now, or nil and why not. people = false: do not look for a hunter (the dry run's words)
local function tripPlan(W, R, C, h, people)
    if h.state ~= "found" then return nil, unfound(h) and "not found yet" or "gone" end
    if h.walk then return nil, "a trip is under way" end
    local gapLeft = num(h.lastTripEnd) + C.TRIP_GAP_DAYS - W.clock
    if h.lastTripEnd and gapLeft > 0 then return nil, "the hunters rest: the next trip in about " .. (math.floor(gapLeft * 10 + 0.5) / 10) .. " days" end
    local young, fadeT = phase(W, R, C)
    local n, floor, minimum = tripYield(C, h, young, fadeT)
    if n < minimum then return nil, "the herd is down to " .. math.floor(num(h.stock)) .. " of " .. num(h.full) .. "; hunting waits until it regrows to " .. (floor + minimum) .. " (a trip must bring at least " .. minimum .. ")" end
    local camp, cd = campFor(W, h.wood)
    if not camp then return nil, "you have no finished hunting camp in your home region: the herd waits" end
    if cd > C.TRIP_MAX_M * 100 then return nil, "your nearest hunting camp in the home region is " .. m(cd) .. " m from the wood (more than " .. C.TRIP_MAX_M .. " m): the herd waits" end
    local legs = {}
    local pts = h.wood.points or { { x = h.wood.x, y = h.wood.y, z = h.wood.z } }
    local stay = clamp(C.STAY_POINTS + (num(h.trips) % 2), 2, 4)
    for i = 1, stay do local p = pts[(i - 1) % #pts + 1]; legs[#legs + 1] = { x = p.x, y = p.y, z = p.z, near = K.ARRIVE_M, what = "wood" } end
    local L = math.max(1, dist(camp.x, camp.y, h.wood.x, h.wood.y))
    local bx, by = camp.x + (h.wood.x - camp.x) * K.CAMP_SIDE_CM / L, camp.y + (h.wood.y - camp.y) * K.CAMP_SIDE_CM / L
    legs[#legs + 1] = { x = round(bx), y = round(by), z = round(camp.z), near = K.CAMP_NEAR_M, what = "camp" }
    local plan = { herd = h.id, yield = n, camp = camp, campM = m(cd), legs = legs }
    if people == false then return plan end
    local cands, fams = huntersFor(W, R, camp, h.wood)
    plan.families = fams
    if #cands == 0 then
        if fams == 0 then return nil, "the hunting camp has no family working there" .. (C.CAMP_FAMILY_ONLY and "" or ", and nobody else is free") end
        return nil, "nobody of the hunting camp is free just now"
    end
    plan.hunter = cands[1]
    return plan
end
local function startWalk(W, R, kind, h, who, legs, extra)
    local wk = { kind = kind, herd = h.id, key = who.key, name = who.name, fam = who.fam, session = S.session, legs = legs, li = 1, startDay = W.daysTotal }
    for k, v in pairs(extra or {}) do wk[k] = v end
    if not beginLeg(W, who.obj, wk) then return nil, "the walk order failed" end
    R.walks[#R.walks + 1] = wk
    h.walk = kind
    S.dirty = true
    return wk
end
local function startTrip(W, R, plan, noGoods)
    local h = herdById(R, plan.herd)
    local wk, why = startWalk(W, R, "trip", h, plan.hunter, plan.legs, { yield = plan.yield, camp = plan.camp.path, noGoods = noGoods or nil })
    if wk then note(R, W.daysTotal, plan.hunter.name .. " sets off from the hunting camp for " .. herdLine(h) .. (noGoods and " (a test trip)" or "")) end
    return wk, why
end
-- the legs of a look: the wood's points, twice round (time enough within 40 m for the find)
local function lookLegs(h)
    local legs = {}
    local pts = h.wood.points or { { x = h.wood.x, y = h.wood.y, z = h.wood.z } }
    for i = 1, 2 * #pts do local p = pts[(i - 1) % #pts + 1]; legs[#legs + 1] = { x = p.x, y = p.y, z = p.z, near = K.ARRIVE_M, what = "wood" } end
    return legs
end

-- ---------------------------------------------------------------- the tick (every 3 s, on the game thread)
local function tick()
    local C = cfg()
    if not C.ENABLED then S.state = "switched off"; return end
    -- a finished game (the herds have faded and gone, nothing owed, no walk): looked at once a minute only
    if S.quietUntil and os.clock() < S.quietUntil then return end
    local t0 = os.clock()
    CLS = {}
    local w = world()
    if not w then S.state = "no game"; return end
    if S.levelKey ~= w.level then S.levelKey = w.level; S.slow, S.rivers, S.survey, S.woods = nil, nil, nil, nil end
    local dt = S.lastTick and math.min(10, w.at - S.lastTick) or 3
    S.lastTick = w.at
    local running = S.lastClock ~= nil and w.clock > S.lastClock          -- the game's clock moved: not paused
    S.lastClock, S.paused = w.clock, not running
    -- slow reads: buildings once a minute, rivers once per map
    if not S.slow or w.at - S.slow.at > 60 then
        local slow = { at = w.at, meName = w.meName, homeFull = w.homeFull }
        lookBuildings(slow)
        S.slow = slow
    end
    if not S.rivers then S.rivers = lookRivers() end
    local W = w
    W.buildings, W.camps, W.granaries, W.cx, W.cy, W.rivers, W.ground = S.slow.buildings, S.slow.camps, S.slow.granaries, S.slow.cx, S.slow.cy, S.rivers, ground
    if not W.cx then S.state = "no village yet"; return end
    local R = rec(w.level, w.daysTotal)
    if w.daysTotal + 2 < num(R.startDay) then          -- the calendar is before the records began: another game on this map
        local d = data(); d.games[w.level] = fresh(w.daysTotal); R = d.games[w.level]; S.dirty = true
        S.woods, S.woodsDay, S.survey = nil, nil, nil
        note(R, w.daysTotal, "a new game on " .. w.level .. ": the hidden herds' records start afresh")
    end
    R.homeName = W.homeName
    -- the woods: looked at in pieces; again every SURVEY_DAYS days (the village grows)
    -- (a calendar before the survey's day means another game or an older save: the woods are looked at again)
    -- (not once the fade has begun: woods are wanted only for a new rumour and for a move, and neither comes then)
    if not R.fadeDay and not S.survey and (not S.woods or W.daysTotal < num(S.woodsDay) or W.daysTotal - num(S.woodsDay) >= C.SURVEY_DAYS) then startSurvey(W) end
    if S.survey and surveyStep(W, 4) then
        S.woods, S.woodsRejected, S.woodsDay, S.woodsMs = S.survey.woods, S.survey.rejected, S.survey.day, round((os.clock() - S.survey.at) * 1000)
        S.survey = nil
    end
    W.woods = S.woods
    if R.lastDay ~= W.daysTotal then daily(W, R, C) end
    if running then plan(W, R, C) end
    -- explorers, every other tick, while the game runs
    S.exploreTick = (S.exploreTick or 0) + 1
    if running and S.exploreTick % 2 == 0 then exploreLook(W, R, C, dt * 2) end
    -- walks under way (and those a load left behind)
    if running then
        for _, wk in ipairs(R.walks) do
            if not wk.done then
                local ok, err = pcall(stepWalk, W, R, wk)
                if not ok then wk.error = tostring(err); endWalk(W, R, wk, "an error: " .. tostring(err)) end
            end
        end
    end
    local keep = {}
    for _, wk in ipairs(R.walks) do if not wk.done or W.daysTotal - num(wk.endDay) <= 5 then keep[#keep + 1] = wk end end
    R.walks = keep
    -- new trips, one at a time per herd (the camp's people are looked at every SCAN_GAP_S seconds at most)
    S.tripWhy = S.tripWhy or {}
    S.huntScanAt = S.huntScanAt or {}
    -- A trip takes its catch from the herd, so it goes only once the catch can reach the granary too: with walking
    -- proven but giving not, no trip starts (the hares would be taken for nothing).
    local auto = C.HUNT_TRIPS and PROVEN.walk and PROVEN.give
    for _, h in ipairs(R.herds) do
        if h.state == "found" and not h.walk then
            if auto and running then
                if os.clock() - num(S.huntScanAt[h.id]) >= K.SCAN_GAP_S then
                    S.huntScanAt[h.id] = os.clock()
                    local p, why = tripPlan(W, R, C, h, true)
                    if p then
                        local wk, why2 = startTrip(W, R, p, nil)
                        why = wk and nil or why2
                    end
                    S.tripWhy[h.id] = why
                end
            elseif not auto then
                local p, why = tripPlan(W, R, C, h, false)
                if p then why = "a trip could go now (" .. p.yield .. " Small Game), but hunting trips are " .. ((PROVEN.walk and PROVEN.give) and "switched off (HUNT_TRIPS)" or "not switched on yet (test steps walk and give)") end
                S.tripWhy[h.id] = why
            end
        elseif S.tripWhy then S.tripWhy[h.id] = nil end
    end
    -- what the records kept while giving goods was off goes in once it is on
    if PROVEN.give and num(R.larder) > 0 and running then
        local put, where = give(W, R.larder)
        if put > 0 then R.broughtIn = num(R.broughtIn) + put; note(R, W.daysTotal, put .. " Small Game kept from earlier trips went into " .. where); R.larder = 0 end
    end
    S.W = { day = W.daysTotal, clock = math.floor(W.clock * 100) / 100, people = W.people, home = W.homeName, village = m(W.cx) .. "," .. m(W.cy), level = W.level,
        camps = #W.camps, granaries = W.granaries, paused = S.paused or nil }
    S.state = "running"
    S.tickMs = math.floor((os.clock() - t0) * 10000) / 10
    saveSoon(false)
    local busy = not R.fadeDay or num(R.larder) > 0 or #R.walks > 0 or S.dirty
    if not busy then for _, h in ipairs(R.herds) do if h.state ~= "gone" then busy = true; break end end end
    S.quietUntil = (not busy) and (os.clock() + 60) or nil
end

-- ---------------------------------------------------------------- commands
local function openList(R)
    local out = {}
    for _, h in ipairs(R.herds) do
        if unfound(h) and h.wood then
            out[#out + 1] = { herd = h.id, state = h.state, wood = h.wood.name, x = m(h.wood.x), y = m(h.wood.y), heard = h.heard,
                secondsThere = round(num(h.presence)), needed = cfg().EXPLORE_SECONDS }
        end
    end
    return out
end
local function herdLines(W, R, C)
    local out = {}
    for _, h in ipairs(R.herds) do
        local e = { herd = h.id, state = h.state, wood = h.wood and h.wood.name, at = h.wood and (m(h.wood.x) .. "," .. m(h.wood.y)) or nil,
            hares = math.floor(num(h.stock) * 10) / 10, full = h.full, trips = h.trips, taken = h.taken, rumourDay = h.givenDay, foundDay = h.foundDay,
            foundBy = h.foundBy, moves = h.moves, hint = h.hint, moveDue = h.moveDue, moveProblem = h.moveWhy, leftDay = h.leftDay, walk = h.walk }
        if h.state == "found" then e.trip = (S.tripWhy and S.tripWhy[h.id]) or (h.walk and "a trip is under way") or "a trip can go" end
        out[#out + 1] = e
    end
    return out
end
local function walkLines(R)
    local out = {}
    for _, wk in ipairs(R.walks) do
        local leg = wk.legs[wk.li]
        out[#out + 1] = { kind = wk.kind, herd = wk.herd, who = wk.name, leg = wk.li .. " of " .. #wk.legs .. " (" .. tostring(leg and leg.what) .. ")",
            sends = wk.sends, carried = wk.carried, done = wk.done, why = wk.why, test = wk.noGoods }
    end
    return out
end
local function phaseWords(W, R, C)
    local young, fadeT = phase(W, R, C)
    if young and not R.fadeDay then return "young: day " .. (W.daysTotal - num(R.startDay)) .. " of the first " .. C.YOUNG_DAYS .. ", " .. W.people .. " of " .. C.EARLY_PEOPLE .. " people" end
    return "fading since day " .. tostring(R.fadeDay) .. " (" .. round(fadeT * 100) .. "% gone)"
end

local function cmdStatus()
    local C = cfg()
    local out = { enabled = C.ENABLED, proven = PROVEN, huntTrips = C.HUNT_TRIPS, logLines = C.LOG_LINES, state = S.state, tickMs = S.tickMs, world = S.W,
        woods = S.woods and (#S.woods .. " woods in your home region " .. C.NEAR_MIN_M .. "-" .. C.NEAR_MAX_M .. " m from the village (looked on day " .. tostring(S.woodsDay) .. ")")
            or (S.survey and ("looking at the woods: " .. S.survey.i .. " of " .. #S.survey.cands) or "not looked at yet"),
        woodsRejected = S.woodsRejected, logProblem = S.logProblem }
    if S.levelKey and S.W then
        local R = rec(S.levelKey, S.W.day)
        local W = { daysTotal = S.W.day, clock = S.W.clock, people = S.W.people }
        out.phase = phaseWords(W, R, C)
        out.nextRumour = S.why
        out.open = openList(R)
        out.herds = herdLines(W, R, C)
        out.walks = walkLines(R)
        out.larder = num(R.larder) > 0 and (R.larder .. " Small Game kept in the records, not yet in the granary") or nil
        out.broughtIn = R.broughtIn
        out.startDay = R.startDay
        out.lately = R.log
    end
    out.stepsTried = S.steps
    return out
end

-- dry: plans from the live world, reads only; the records are planned on a copy. args: { people, fresh = true (look at
-- the woods again now, ~100-300 ms) }
local function cmdDry(args)
    local C = cfg()
    CLS = {}
    local w = world()
    if not w then return { ok = false, error = "no game" } end
    local slow = { meName = w.meName, homeFull = w.homeFull }
    lookBuildings(slow)
    if not slow.cx then return { ok = false, error = "no buildings of yours: no village to plan round" } end
    w.buildings, w.camps, w.granaries, w.cx, w.cy, w.rivers, w.ground = slow.buildings, slow.camps, slow.granaries, slow.cx, slow.cy, S.rivers or lookRivers(), ground
    if tonumber(args.people) then w.people = tonumber(args.people) end
    local out = { ok = true, home = w.homeName, village = m(w.cx) .. "," .. m(w.cy), people = w.people, camps = #w.camps, granaries = w.granaries }
    if args.fresh or not S.woods then
        local saved = S.survey
        startSurvey(w)
        local t0 = os.clock()
        while not surveyStep(w, 200) do end
        w.woods, out.woodsRejected, out.woodsMs = S.survey.woods, S.survey.rejected, round((os.clock() - t0) * 1000)
        S.survey = saved
    else w.woods = S.woods end
    out.woods = {}
    for _, wd in ipairs(w.woods) do out.woods[#out.woods + 1] = wd.name .. ": " .. wd.trees .. " trees at " .. m(wd.x) .. "," .. m(wd.y) end
    -- a fresh game's year on a copy: day 0 = today, the village young
    local R = fresh(w.daysTotal)
    local savedDirty, savedWhy = S.dirty, S.why
    S.dryRun = true
    local ok, err = pcall(function()
        local W = deepcopy(w); W.region, W.me = w.region, w.me
        if not tonumber(args.people) then W.people = math.min(W.people, C.EARLY_PEOPLE - 1) end
        local start = W.daysTotal
        out.timeline = {}
        for day = start, start + C.YOUNG_DAYS + C.FADE_DAYS + 5 do
            W.daysTotal, W.clock, W.season = day, day, math.floor(((day - start) / 91) % 4)
            local before = #R.log
            daily(W, R, C)
            plan(W, R, C)
            -- a herd found 5 days after its rumour, then hunted at the gap (no walking: the plan only)
            for _, h in ipairs(R.herds) do
                if unfound(h) and day - num(h.movedDay or h.givenDay) >= 5 then markFound(W, R, h, "the dry run") end
                if h.state == "found" then
                    local p = tripPlan(W, R, C, h, false)
                    if p then
                        local young, fadeT = phase(W, R, C)
                        local n = tripYield(C, h, young, fadeT)
                        h.stock, h.trips, h.taken, h.lastTripEnd = h.stock - n, num(h.trips) + 1, num(h.taken) + n, day
                        R.broughtIn = num(R.broughtIn) + n
                    end
                end
            end
            for i = before + 1, #R.log do out.timeline[#out.timeline + 1] = R.log[i] end
            if (day - start) % 30 == 29 then out.timeline[#out.timeline + 1] = "day " .. day .. ": brought in so far " .. num(R.broughtIn) .. " Small Game" end
        end
        out.broughtInFirstYearAndFade = R.broughtIn
    end)
    S.dryRun, S.dirty, S.why = false, savedDirty, savedWhy
    if not ok then return { ok = false, error = tostring(err) } end
    -- the live hunters now, for the first wood a rumour would name
    local R0 = fresh(w.daysTotal)
    local wood = pickRumourWood(w, R0, C)
    if wood then
        out.firstRumour = LOG_WORDS[VOICES[1]] .. " in " .. wood.name
        local camp, cd = campFor(w, wood)
        if camp then
            local cands, fams = huntersFor(w, R0, camp, wood)
            out.camp = "the hunting camp at " .. m(camp.x) .. "," .. m(camp.y) .. " is " .. m(cd) .. " m from that wood; " .. fams .. " families work there; " .. #cands .. " could go now"
                .. (cands[1] and (" (first: " .. cands[1].name .. ", task " .. cands[1].task .. ")") or "")
        else out.camp = "no finished hunting camp of yours in the home region: a found herd would wait" end
    end
    out.sustainedPerHerdMonth = round(C.REGROW / math.max(1, C.REGROW_DAYS) * 30)
    return out
end

-- send one villager to look round a rumoured wood (herds_send, and the service herds.sendToLook)
local function cmdSend(args)
    local C = cfg()
    S.quietUntil = nil                 -- a command may give the plugin work again: the next look is a full one
    CLS = {}
    local W = world()
    if not W then return { ok = false, error = "no game" } end
    if not S.levelKey then return { ok = false, error = "the plugin has not looked at the game yet" } end
    local R = rec(W.level, W.daysTotal)
    local u = find(args.unit)
    if not isA(u, UNIT_PATH) then return { ok = false, error = "no villager at that path" } end
    local ofMine = false
    pcall(function() local home = u.Home; local own = isA(home, BUILDING_PATH) and home.ownerPawn or nil; ofMine = valid(own) and own:GetFullName() == W.meName end)
    if not ofMine then return { ok = false, error = "not one of your villagers" } end
    local who, why = personOf(R, u, false)
    if not who then return { ok = false, error = "they cannot go: " .. tostring(why) } end
    local h = args.herd and herdById(R, args.herd) or nil
    if args.herd and not (h and unfound(h)) then return { ok = false, error = "herd " .. tostring(args.herd) .. " is not waiting to be found" } end
    if not h then
        local bd
        for _, x in ipairs(R.herds) do if unfound(x) and x.wood then local dd = d2(who.x, who.y, x.wood.x, x.wood.y); if not bd or dd < bd then h, bd = x, dd end end end
    end
    if not h then return { ok = false, error = "no rumour is open" } end
    local looks = 0
    for _, wk in ipairs(R.walks) do if not wk.done and wk.kind == "look" then looks = looks + 1 end end
    if looks >= K.MAX_LOOKS then return { ok = false, error = "already " .. looks .. " people out looking" } end
    local d = m(dist(who.x, who.y, h.wood.x, h.wood.y))
    local allowed = (C.LOOK_WALKS and PROVEN.walk) or args.go == true
    if not allowed then
        return { ok = true, would = who.name .. " would walk " .. d .. " m to " .. h.wood.name .. " and look round it (needs PROVEN.walk and LOOK_WALKS, or go = true)" }
    end
    -- switched off, the plugin does nothing at all: nobody is sent (a walk started now would never be stepped)
    if not C.ENABLED then return { ok = false, error = "hidden herds are switched off (ENABLED): nobody is sent" } end
    local wk = startWalk(W, R, "look", h, who, lookLegs(h))
    if not wk then return { ok = false, error = "the walk order failed" } end
    note(R, W.daysTotal, who.name .. " goes to look round " .. h.wood.name)
    return { ok = true, did = who.name .. " walks " .. d .. " m to " .. h.wood.name, herd = h.id }
end

-- ---------------------------------------------------------------- the step ladder: ONE new kind of call per request
-- Without go = true a step only says what it would do.
local STEPS = {
    { "read", "reads only: home region, village, hunting camps and their people, granary, Small Game in stock, the game clock" },
    { "explore_read", "reads only: who of yours is within EXPLORE_RADIUS_M of { x, y } in metres (default: the open rumour's wood)" },
    { "log_line", "WRITE (go): this plugin's rows in the log text tables, and one test line in the game's log" },
    { "rumour", "records only (go): a hidden herd now, in the best wood, whatever the village's age (its line goes to the game's log only once log_line is proven); it is a real herd of the save: it counts as one of MAX_HERDS and the next rumour comes RUMOUR_GAP_DAYS later" },
    { "find", "records only (go): mark { herd } found, as if someone had looked round its wood" },
    { "walk", "WRITE (go): setTask(GoToLocation): one hunting trip to a found { herd } by a free person of your hunting camp; no goods are added, and the herd loses no hares and its hunters take no rest for it" },
    { "give", "WRITE (go): addToInventory { n = 2 } Small Game into your home granary; the stock is read before and after" },
    { "forget", "records only (go): wipe this map's hidden-herd records (to test again from the start); a walk under way stops after its current leg and what a hunter carries is lost; the young period and the count of hidden herds start again from today" },
}
-- the steps that write to the game or to the records refuse while the plugin is switched off ("Off: the plugin does
-- nothing at all"); forget is still allowed (it only wipes the records)
local WRITE_STEPS = { log_line = true, rumour = true, find = true, walk = true, give = true }
local function cmdStep(args)
    local step = tostring(args.step or "list")
    local go = args.go == true
    S.quietUntil = nil                 -- a step may give the plugin work again: the next look is a full one
    if step == "list" then
        local list = {}
        for i, s in ipairs(STEPS) do list[#list + 1] = i .. ". " .. s[1] .. ": " .. s[2] .. (S.steps[s[1]] and (" [tried: " .. tostring(S.steps[s[1]].result) .. "]") or "") end
        return { ok = true, steps = list, proven = PROVEN, note = "one step per request; without go = true a step only says what it would do" }
    end
    if go and WRITE_STEPS[step] and not cfg().ENABLED then
        return { ok = false, step = step, error = "hidden herds are switched off (ENABLED): this step does nothing while off" }
    end
    CLS = {}
    local function record(ok, result)
        S.steps[step] = { ok = ok, result = type(result) == "table" and "see the answer" or result, at = os.date("%H:%M:%S") }
        Bridge.log("herds step " .. step .. ": " .. tostring(ok))
        return { ok = ok, step = step, result = result }
    end
    local W = world()
    if not W then return { ok = false, error = "no game" } end
    local slow = { meName = W.meName, homeFull = W.homeFull }
    lookBuildings(slow)
    W.buildings, W.camps, W.granaries, W.cx, W.cy, W.ground, W.woods = slow.buildings, slow.camps, slow.granaries, slow.cx, slow.cy, ground, S.woods
    local R = rec(W.level, W.daysTotal)

    if step == "read" then
        local camps = {}
        for _, c in ipairs(W.camps) do
            local cands, fams = huntersFor(W, R, c, { x = c.x, y = c.y })
            local names = {}
            for i = 1, math.min(4, #cands) do names[#names + 1] = cands[i].name .. " (task " .. cands[i].task .. ")" end
            camps[#camps + 1] = "camp at " .. m(c.x) .. "," .. m(c.y) .. (c.home and " (home region)" or "") .. ": " .. fams .. " families, free now: " .. (#names > 0 and table.concat(names, ", ") or "nobody")
        end
        return record(true, { home = W.homeName, homePeople = W.homePeople, people = W.people, village = W.cx and (m(W.cx) .. "," .. m(W.cy)) or "-", camps = camps,
            granaries = W.granaries, smallGameInStock = stock(W), clock = W.clock, woods = S.woods and #S.woods or "not looked at yet" })
    elseif step == "explore_read" then
        local x, y = tonumber(args.x), tonumber(args.y)
        local spot
        if x and y then spot = { x = x * 100, y = y * 100 } else for _, h in ipairs(R.herds) do if unfound(h) and h.wood then spot = { x = h.wood.x, y = h.wood.y } end end end
        if not spot then return { ok = false, error = "give { x, y } in metres (no rumour is open)" } end
        local who = explorersAt(W, { spot }, cfg().EXPLORE_RADIUS_M * 100)
        return record(true, { spot = m(spot.x) .. "," .. m(spot.y), someoneThere = who[1] or "nobody" })
    elseif step == "log_line" then
        if not go then return { ok = true, would = "add rows dd_hdlog_* to the two log text tables (copies of fire_started) and post: " .. LOG_WORDS.dd_hdlog_test } end
        S.logWordsWorld = nil
        local ok, did, why = pcall(logLine, "dd_hdlog_test", "herds", W.cx or 0, W.cy or 0)
        return record(ok and did == true, ok and (did and "posted: look for the line in the game's log (it should read in words, not dd_hdlog_test), and check that nothing popped up on screen: LOG_LINES promises a log line, never a popup" or why) or tostring(did))
    elseif step == "rumour" then
        if not W.woods then return { ok = false, error = "the woods have not been looked at yet (wait a minute, or run herds_dry)" } end
        local wood = pickRumourWood(W, R, cfg())
        if not wood then return { ok = false, error = "no free wood qualifies" } end
        if not go then return { ok = true, would = "a hidden herd in " .. wood.name .. " at " .. m(wood.x) .. "," .. m(wood.y) .. " (records only; it counts as one of the save's " .. cfg().MAX_HERDS .. " hidden herds, and the next rumour comes " .. cfg().RUMOUR_GAP_DAYS .. " days later)" } end
        local h = giveRumour(W, R, cfg(), wood)
        saveSoon(true)
        return record(true, "herd " .. h.id .. ": " .. h.heard .. " at " .. m(wood.x) .. "," .. m(wood.y))
    elseif step == "find" then
        local h = args.herd and herdById(R, args.herd) or nil
        if not h then for _, x in ipairs(R.herds) do if unfound(x) then h = x; break end end end
        if not (h and unfound(h)) then return { ok = false, error = "no herd waiting to be found" } end
        if not go then return { ok = true, would = "mark herd " .. h.id .. " in " .. h.wood.name .. " found (records only)" } end
        markFound(W, R, h, "a test step")
        saveSoon(true)
        return record(true, "herd " .. h.id .. " found in " .. h.wood.name)
    elseif step == "walk" then
        local h = args.herd and herdById(R, args.herd) or nil
        if not h then for _, x in ipairs(R.herds) do if x.state == "found" then h = x; break end end end
        if not h then return { ok = false, error = "no found herd (steps rumour and find first)" } end
        local p, why = tripPlan(W, R, cfg(), h, true)
        if not p then return { ok = false, error = why } end
        if not go then return { ok = true, would = p.hunter.name .. " walks from where they are to " .. h.wood.name .. ", between " .. (#p.legs - 1) .. " points in it, and back to the hunting camp (" .. p.campM .. " m from the wood); no goods are added, and the herd loses no hares" } end
        local wk, why2 = startTrip(W, R, p, true)
        saveSoon(true)
        if not wk then return record(false, why2) end
        return record(true, p.hunter.name .. " sent: watch them walk; herds_status shows the leg; the walk is stepped every 3 s")
    elseif step == "give" then
        local n = math.floor(clamp(num(args.n ~= nil and args.n or 2), 1, 10))
        local g = granaryOf(W)
        if not g then return { ok = false, error = "no finished granary of yours in the home region" } end
        if not go then return { ok = true, would = "add " .. n .. " Small Game (330) to your granary; Small Game in the stores now " .. tostring(stock(W)) } end
        local put, where = give(W, n)
        return record(put > 0, put > 0 and (put .. " into " .. where) or where)
    elseif step == "forget" then
        if not go then return { ok = true, would = "wipe the hidden-herd records for " .. W.level .. " (" .. #R.herds .. " herds); a walk under way stops after its current leg and what a hunter carries is lost; the young period ("
            .. cfg().YOUNG_DAYS .. " days) and the count of hidden herds (" .. cfg().MAX_HERDS .. ") start again from today" } end
        local d = data(); d.games[W.level] = fresh(W.daysTotal); S.dirty = true; saveSoon(true)
        return record(true, "records wiped; walks under way are no longer followed (what they carried is lost); the young period and the count of hidden herds start again today; the first rumour comes about day " .. (W.daysTotal + cfg().RUMOUR_FIRST_DAYS) .. " if the village is young")
    end
    return { ok = false, error = "unknown step; try { step = 'list' }" }
end

-- ---------------------------------------------------------------- the camp's panel line (asked by stewardship)
-- One short sentence for the end of a hunting camp's line on its People tab, already in the player's language: the
-- rumour to follow, the herd that moved on and must be found again, or the found herd and its hares; nil when there
-- is nothing to say. Records only: no game call. (Written as breed_release's "breed_release.note".)
local function panelNote(path)
    if type(path) ~= "string" or not API or cfg().ENABLED ~= true then return nil end
    if not (S.levelKey and S.W) then return nil end
    local best, rank = nil, 0
    for _, h in ipairs(rec(S.levelKey, S.W.day).herds) do
        local r = h.wood and ((h.state == "rumoured" and 3) or (h.state == "hidden" and 2) or (h.state == "found" and 1)) or 0
        if r > rank then best, rank = h, r end
    end
    if not best then return nil end
    if rank == 3 then return tx(". Rumour: hares in {place}", { place = woodName(best.wood) }) end
    if rank == 2 then
        local hint = type(best.hintTo) == "table" and hintWords(best.hintTo) or best.hint
        if hint then return tx(". The hares have moved on {hint}", { hint = hint }) end
        return nil
    end
    return tx(". Hidden herd in {place}: {n} hares", { place = woodName(best.wood), n = math.floor(num(best.stock)) })
end

-- ---------------------------------------------------------------- the plugin
return {
    name = "herds",
    title = "Hidden herds",
    version = "0.2.0",
    api = "1",
    about = "Experimental: while your village is young, rumours tell of hidden hares in the woods; find them and your hunting camp hunts them through the first year.",
    author = "Domesday",

    settings = {
        ENABLED = { type = "bool", default = true, text = "Hidden herds: rumours, finds, hunting trips and wandering. Off: all of it rests (a walk already under way goes on when you switch it on again)." },
        HUNT_TRIPS = { type = "bool", default = true, text = "Your hunting camp sends one person at a time to hunt a found herd and bring Small Game to the granary (that person leaves the camp's own hunting while away)." },
        LOOK_WALKS = { type = "bool", default = true, text = "A villager may be sent to look round a rumoured wood (there is no button for it in the game yet)." },
        LOG_LINES = { type = "bool", default = true, text = "One short line in the game's log for a rumour, a find, a move and a departure (not active yet in this version). They are always on the editor's Mod page." },
        CAMP_FAMILY_ONLY = { type = "bool", default = true, text = "Only the families working at the hunting camp go hunting. Off: if the camp has no family, any free grown-up of the home region may go." },
        WANDER = { type = "bool", default = true, text = "A herd moves to another wood of your home region now and then, and must be found again. Off: a herd moves only when a building goes up close to its wood." },
        EARLY_PEOPLE = { type = "number", default = 60, min = 10, max = 300, text = "A village with fewer people than this counts as young." },
        YOUNG_DAYS = { type = "number", default = 365, min = 30, max = 1000, text = "How many game days a village counts as young, counted from the day you first play it with this mod." },
        MAX_HERDS = { type = "number", default = 2, min = 0, max = 4, text = "How many hidden herds one game gets in all." },
        RUMOUR_FIRST_DAYS = { type = "number", default = 7, min = 0, max = 120, text = "Game days before the first rumour." },
        RUMOUR_GAP_DAYS = { type = "number", default = 45, min = 5, max = 200, text = "Game days between one rumour and the next." },
        HERD_FULL = { type = "number", default = 16, min = 4, max = 40, text = "Hares in a hidden herd when full." },
        REGROW = { type = "number", default = 2, min = 0, max = 10, text = "How many hares a hidden herd regrows at a time (a real herd: about 2 every 6 days)." },
        REGROW_DAYS = { type = "number", default = 6, min = 1, max = 60, text = "Game days between two regrowths of a hidden herd." },
        FLOOR_PCT = { type = "number", default = 50, min = 0, max = 90, text = "Hunting never takes a herd below this share of full, in per cent (falls to nothing while the herds fade)." },
        YIELD_YOUNG_MIN = { type = "number", default = 3, min = 1, max = 10, text = "The least Small Game one trip brings while the village is young." },
        YIELD_YOUNG_MAX = { type = "number", default = 4, min = 1, max = 10, text = "The most Small Game one trip brings while the village is young." },
        YIELD_MIN = { type = "number", default = 2, min = 1, max = 10, text = "The least Small Game one trip brings once the village is no longer young (less while the herds fade, which begins at once then)." },
        YIELD_MAX = { type = "number", default = 3, min = 1, max = 10, text = "The most Small Game one trip brings once the village is no longer young (less while the herds fade)." },
        TRIP_GAP_DAYS = { type = "number", default = 2, min = 0, max = 30, text = "Game days between the end of one trip to a herd and the next." },
        TRIP_MAX_M = { type = "number", default = 700, min = 100, max = 2000, text = "A hunting camp farther than this from the herd's wood, in metres, does not hunt it." },
        STAY_POINTS = { type = "number", default = 2, min = 2, max = 4, text = "Points in the wood a hunter walks between (every other trip one more)." },
        WANDER_EVERY_DAYS = { type = "number", default = 0, min = 0, max = 365, text = "0: herds move at each new season. More: a herd moves after this many game days in one wood." },
        MIN_STAY_DAYS = { type = "number", default = 20, min = 0, max = 120, text = "A herd stays at least this many game days in a wood before a new season moves it." },
        FADE_DAYS = { type = "number", default = 90, min = 10, max = 365, text = "Once the village is no longer young, the herds fade over this many game days and then leave." },
        NEAR_MIN_M = { type = "number", default = 150, min = 50, max = 600, text = "A herd's wood is at least this far from the middle of the village, in metres." },
        NEAR_MAX_M = { type = "number", default = 450, min = 150, max = 1200, text = "A herd's wood is at most this far from the middle of the village, in metres." },
        CLEAR_BUILDINGS_M = { type = "number", default = 80, min = 30, max = 300, text = "Woods for a herd are at least this far from any building, in metres (a building within half of it scares the herd away)." },
        SITE_APART_M = { type = "number", default = 120, min = 50, max = 600, text = "Two herds' woods, and a herd's old and new wood, are at least this far apart, in metres." },
        WOODS_MIN_TREES = { type = "number", default = 120, min = 10, max = 1000, text = "Trees needed within the counting radius for a spot to count as woods." },
        WOODS_RADIUS_M = { type = "number", default = 40, min = 15, max = 100, text = "The counting radius for those trees, in metres." },
        SURVEY_DAYS = { type = "number", default = 15, min = 3, max = 120, text = "The woods are looked at again every this many game days (the village grows)." },
        EXPLORE_RADIUS_M = { type = "number", default = 40, min = 10, max = 150, text = "Someone of yours within this many metres of a rumoured wood counts as being there (you in visit mode, your soldiers, or a villager of your home region)." },
        EXPLORE_SECONDS = { type = "number", default = 15, min = 3, max = 300, text = "Seconds of real time (game running) someone must spend there, in all, before the herd is found." },
    },

    start = function(api)
        API = api
        S.quietUntil = nil
        api.every(3, function() tick() end, "tick")
        -- the hunting camp's People-tab line (stewardship asks): herds.note(campPath) -> one short sentence or nil
        api.provide("herds.note", panelNote)
        api.command("status", cmdStatus)
        api.command("dry", cmdDry)
        api.command("step", cmdStep)
        api.command("send", cmdSend)
        -- the villager card can offer "send to look": herds.sendToLook(unitPath[, herdId]) -> the herds_send answer
        api.provide("herds.sendToLook", function(unitPath, herdId) return cmdSend({ unit = unitPath, herd = herdId }) end)
        -- the rumoured woods waiting to be found: { { herd, state, wood, x, y, heard, secondsThere, needed } }
        api.provide("herds.open", function()
            if not (S.levelKey and S.W) then return {} end
            return openList(rec(S.levelKey, S.W.day))
        end)
        -- every hidden herd as plain values (these are the plugin's own; the game's real herds are not listed)
        api.provide("herds.list", function()
            if not (S.levelKey and S.W) then return {} end
            local out = {}
            for _, h in ipairs(rec(S.levelKey, S.W.day).herds) do
                out[#out + 1] = { herd = h.id, state = h.state, hidden = true, x = h.wood and m(h.wood.x), y = h.wood and m(h.wood.y), hares = math.floor(num(h.stock)) }
            end
            return out
        end)
    end,

    stop = function(api)
        pcall(function() saveSoon(true) end)
    end,

    -- a save was loaded: the store now holds that save's records. Walks under way belong to the old session: the next
    -- look ends them (what a hunter carried goes in at once).
    reloaded = function(api)
        S.slow, S.survey, S.W, S.why = nil, nil, nil, nil
        S.woods, S.woodsDay, S.woodsRejected = nil, nil, nil     -- another save (maybe another game on this map): look again
        S.dirty = false
        S.lastClock = nil
        S.quietUntil = nil
        S.session ="run" .. os.time() .. "-" .. math.random(1000)
    end,

    -- pure parts, for a stand-in test (no game calls): research\hidden_herds.md
    _pure = { phase = phase, pickRumourWood = pickRumourWood, pickWanderWood = pickWanderWood, tripYield = tripYield, daily = daily, plan = plan,
        fresh = fresh, compass = compass, woodPoints = woodPoints, tripPlan = tripPlan, S = S, setApi = function(a) API = a end },
}
