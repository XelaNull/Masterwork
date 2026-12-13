-- Busier foresters: a Domesday plugin (2026-12-06; not in Scripts\plugins_builtin.txt yet).
-- The user: "even fully staffed, the Forester's Hut plants far too few trees to keep up."
--
-- How the game plants (found 2026-12-06 in the user's game, read-only: one hut in Mistlitz, 1 family, 3 workers,
-- work area limited to 80 m, spring, 15 whole game days watched):
--   * The Forester's Hut is building type 86 (EBuildingType::Forester, job 50 "Forester"; default work area 200 m).
--   * Its workers get the task ETaskType::PlantTree (57, "Planting"). Each planting: the task's spot
--     (Tasks[1].TargetLocation.Pos = targetEntityLocation) is a random place in the work area; the worker walks
--     there straight from the last hole (not back to the hut), stands, and digs with anim 117 "digging"
--     (DT_AnimsetWork row: 5 repetitions): unit.targetRepetitions goes 0 -> 5 on arrival and unit.repetitions counts
--     0..5 (it is 0/0 while walking, so no stale count is ever mistaken for a hole). The exe's log lines put the
--     planting in performHit ("finished planting, adding growing foliage"): the stroke counter workshop_expertise
--     shortens for crafts. Then a moment with no task, and a new spot.
--   * Measured: a hole takes 28.5 game-seconds of digging and 52.6 of walking between holes (a game day is about
--     40 game-seconds): 0.51 holes per worker and game day; foresters' time: walking 51%, digging 35%, no task 11%,
--     Lazy (30) 2%.
--   * A new tree is a new instance of the region's own mesh stc_oak_photog_babyA (region.regionalFoliage), kept as
--     "growing foliage" on the region (FSavedRegion.growingFoliage: mesh, transform, LastGrowthDay) and grown by
--     the game setup's treeGrowthRate (1.0 in the user's game). 8 of 23 holes left a tree (35%): 0.18 new trees per
--     worker and game day.
--   * Game rules that cut the rate: foresters do not plant in winter ("newTask(forester):not working in the
--     winter"; the perk Experienced Forestry lifts it), and "the base chance of failure (50%) when planting Trees"
--     (the origin Bamberg Smallholders lifts it). Neither perk is held in Mistlitz.
--   * So digging is about a third of a planting: BOOST 2 makes about 1.2x the plantings, BOOST 5 (one stroke) about
--     1.4x. The walk and the 50% failure are the larger parts; no lever for them is proven.
--   MADE EXACT 2026-12-13 (read from the game's decompiled program, research\redundancy_audit_2026-12-13\
--   B_herds_woods_fields.md section 5 and its second round; untested in play):
--   * The 50% is a FIXED half in the code: without the effect "no failed plantings" a finished planting gives a
--     sapling only on a fair coin toss. The settings number ChanceSuccessfulTreePlant (50) is read by nothing: it is
--     no lever for the forester. Winter: one effect test on the unit's region lets foresters work in winter.
--   * The spot is not "a place that needs a tree": it is one random point inside the hut's work area (30 m when no
--     range is stored), tested only for a free box of 6 m. A smaller work area means denser planting and more
--     throws that find no room.
--   * targetRepetitions: the game sets it ONCE when a work animation starts (the animation table's count divided
--     by the task building's summed productivity, at least 1; the productivity list has nothing for foresters) and
--     then only compares it at every stroke. So this plugin's write is of the kind the game expects, and it has to
--     come after the animation has started (a polled write can miss a hole or come late). The other lever, the
--     animation table's count, would change every forester of every lord at once.
--   * How to ask "is this effect in force for the region": PerkComponent:GetPerkForPerkEffect never looks at the
--     region it is called on. It walks the development table in the table's own order and names the FIRST row that
--     carries the effect ("None" when there is none). This file's check (that perk among the region's active
--     perks) is right while one row carries the effect. PerkHelperLibrary:IsEffectActive is the exact answer (the
--     very test the winter rule and the coin toss make), never called by us; its first argument is an interface
--     value, so a "no" from it counts only after it has once said "yes" for an effect the region is known to
--     hold. It says yes for a disabled effect that sits in a picked perk's row.
--
-- What this plugin does:
--   * WATCH (reads only, on by default): looks at the foresters every WATCH_EVERY_S seconds and measures what one
--     planting costs (walking, digging, other work), how many plantings a worker makes in a game day, and how many
--     of them leave a new tree (the instance counts of the region's own tree meshes rise by one).
--   * ENABLED (the one write, OFF by default): when a forester starts digging a planting hole, its stroke count
--     unit.targetRepetitions is lowered to ceil(n / BOOST), never below the next stroke (the workshop_expertise
--     way: n is always the game's own number, never one this plugin wrote). Nothing is saved: the game sets a
--     new count for every planting, so switching off returns the game's own pace at the next hole.
--
-- Reads: buildings (Data.bType, Data.constructed, ownerPawn, Region, assignedFamilyIDs, workAreaRange,
--   workAreaLimited, sleep), region.workerFamilies[].familyMembers, region.regionalFoliage (GetInstanceCount,
--   StaticMesh name), units (Tasks[1].Type / TargetLocation.Pos / targetEntityLocation, repetitions,
--   targetRepetitions, realPos, velo, currAnim, currAnimAction, UniqueID, dead), the engine's gameSpeed, the
--   region's PerkComponent:GetActivePerkInSlot and GetPerkForPerkEffect and the enum EPerkEffect's GetNameByValue
--   (status only), MLGameInstance.gameSetup.currentGameSetup.treeGrowthRate (status only). Only in the manual step
--   effect_rows (go = true): the development table's rows by name (FindRow) and each row's Effects set.
-- NEVER used here: setTask, SpawnLivestock, breedAnimal, spawnManorServantsInside, the cheat manager, LoadAsset,
--   hooks, ExecuteWithDelay, LoopAsync, FStrings inside list entries, the player's log, popups or messages.
--
-- Which kinds of game write the AUTOMATIC behaviour may do. Set one to true only after its test step has passed
-- with the user in play (forester_step { step = "shorten_one", go = true }). The test step runs with go = true
-- regardless of ENABLED.
local PROVEN = {
    shorten = true,    -- unit.targetRepetitions on a forester digging a planting hole. PROVEN 2026-12-06 (Mistlitz,
                       -- shorten_one): written 5 -> 3 at stroke 0, the game kept 3, the hole finished in 16 game-s
                       -- (28.5 on average for 5 strokes) and a tree count rose.
}

Bridge.G.forester = Bridge.G.forester or {}
local S = Bridge.G.forester

local API = nil

-- ---------------------------------------------------------------- the game's numbers
local BT_FORESTER = 86             -- EBuildingType::Forester
local TASK_PLANT = 57              -- ETaskType::PlantTree ("Planting")
local SEASON_WINTER = 0            -- ESeason::Winter
local BUILDING = "/Script/ManorLords.SMBuildingMaster"
local UNIT = "/Script/ManorLords.SMUnit"
local REGION = "/Script/ManorLords.Region"
local ISMC = "/Script/Engine.InstancedStaticMeshComponent"
local NEAR_UNITS = 400             -- within 4 m of the task's spot counts as "at the spot"
local STILL_VELO = 1               -- a unit going slower than this is standing (digging, not walking)
local MAX_BOOST = 5
local FIND_EVERY_SCANS = 5         -- the huts are looked for by class every 5th scan (15 s); between, by path
local MAX_GAP_S = 5                -- a longer gap between two looks (a menu, a load) is not counted as time
local TEST_WAIT_S = 900            -- an armed test step waits this long (real time) for a forester to dig
local KEEP_DAYS = 60
-- perks (DT_Translation_PerkEffects): the perk effects IncreasedForesterSuccessRate and
-- ForestersPlantTreesAllYearRound come from these perks (PerkComponent:GetPerkForPerkEffect, read 2026-12-06)
-- Since 2026-12-13 the status decides by the EFFECT (section 5, rulesOf: the same call, asked again in the game as
-- it stands), because a table mod or a game update can move an effect to another row and leave every name as it
-- was. These two names are only the fallback, for when the effect cannot be asked. (So the sentence in the note
-- below, "the code compares perk names, never these numbers", now holds for the fallback only: the status asks the
-- game by the two perk effect numbers. They stay warn = true, because nothing acts on the answer.)
-- WHAT THE CALL GIVES BACK (looked up on the desk, 2026-12-13, because the header dump was read as "it returns
-- nothing"): CXXHeaderDump\ManorLords.hpp prints `void GetPerkForPerkEffect(const EPerkEffect InPerkEffect);`, but
-- that dump prints EVERY function as void (all 1717 in ManorLords.hpp, and Engine.hpp's K2_GetActorLocation and
-- GetInstanceCount, whose answers this mod uses every day): it leaves the return value out. UE4SS's object dump of
-- the same day (ue4ss\UE4SS_ObjectDump.txt) lists the function's own properties:
--     EnumProperty  ...PerkComponent:GetPerkForPerkEffect:InPerkEffect   [o: 0]
--     NameProperty  ...PerkComponent:GetPerkForPerkEffect:ReturnValue    [o: 4]
-- the same shape as GetActivePerkInSlot (EnumProperty Slot, NameProperty ReturnValue), whose answer this plugin has
-- read as a name since 6 December. So the call answers with a perk's row name: no out value, no field set on the
-- component, no delegate. What was seen on 6 December, by this file's own note above: the call named
-- BambergSmallholders and ConsiderateForestHusbandry for the two effects in a region (Mistlitz) that holds neither,
-- so it answers from the table ("which perk gives this effect"), not from what the region has picked.
-- NOT ON RECORD from that day: the exact argument sent (the number, or the name through ...ByString), and what
-- comes back for an effect that no row or several rows carry. forester_status in a running game settles the first
-- (gameRules[n].decidedBy names the game's answer or says why there was none); the step effect_rows the second.
local PERK_NO_FAILURE = "BambergSmallholders"          -- origin "Bamberg Smallholders"
local PERK_ALL_YEAR = "ConsiderateForestHusbandry"     -- "Experienced Forestry"
-- The game's numbers above, by name: enum, value, the number held here. Enum numbers move between game versions
-- (knowledge\game\perk-effect-numbers-moved-between-versions.md), so the platform checks these when the plugin starts
-- (compat.lua's checkEnums) and tools\namecheck checks them on the desk after a game update.
--   * The two this plugin ACTS on: the building type that finds the huts and the task whose stroke count is lowered.
--     If either number now means something else the plugin is refused: it would shorten some other job's work.
--   * warn = true, a change is said on the plugin's card and nothing stops: the season number (the calendar hands on
--     the game's own; here it only decides which days the measured averages count), and the two perk effects (20 and
--     53 in 0.8.117), which are only what the status command's game rules stand on: the code compares perk names,
--     never these numbers.
local ENUMS = {
    { "EBuildingType", "Forester", BT_FORESTER },
    { "ETaskType", "PlantTree", TASK_PLANT },
    { "ESeason", "Winter", SEASON_WINTER, warn = true },
    { "EPerkEffect", "IncreasedForesterSuccessRate", 20, warn = true },
    { "EPerkEffect", "ForestersPlantTreesAllYearRound", 53, warn = true },
}

-- ---------------------------------------------------------------- small helpers
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function D() return Bridge.Domesday or Domesday end
local function num(v) return tonumber(v) or 0 end
local function clamp(v, lo, hi) v = tonumber(v) or lo; if v < lo then return lo elseif v > hi then return hi end return v end
local function setting(k, d) local v = API and API.settings and API.settings[k]; if v == nil then return d end return v end
local function round(v, p) local m = 10 ^ (p or 2); return math.floor(num(v) * m + 0.5) / m end
local function str(x)
    if type(x) == "string" then return x end
    local ok, v = pcall(function() return x:ToString() end)
    return ok and v or tostring(x)
end
local function pathOf(o)
    local ok, n = pcall(function() return o:GetFullName() end)
    if not ok or type(n) ~= "string" then return nil end
    return n:match("^%S+%s+(.+)$")
end
local function lookup(path)
    if type(path) ~= "string" then return nil end
    local ok, o = pcall(StaticFindObject, path)
    if ok and valid(o) then return o end
    return nil
end
local CLS = {}
local function isA(o, clsPath)
    local c = CLS[clsPath]
    if not valid(c) then c = lookup(clsPath); CLS[clsPath] = c end
    if not c then return false end
    local ok, v = pcall(function() return o:IsA(c) end)
    return ok and v == true
end
local function dist2d(ax, ay, bx, by)
    if not (ax and ay and bx and by) then return nil end
    local dx, dy = ax - bx, ay - by
    return math.sqrt(dx * dx + dy * dy)
end
local function note(text)
    S.last = os.date("%H:%M:%S ") .. text
    if setting("LOG", false) == true and API then API.log(text) end
end
local function calendar()
    local ok, c = pcall(function() return API and API.view.calendar() end)
    return ok and type(c) == "table" and c or nil
end
local function gameSpeed()
    local e = lookup(S.engPath)
    if not e then
        local ok, f = pcall(FindFirstOf, "RTSMultiEngineCPP")
        if ok and valid(f) then e = f; S.engPath = pathOf(f) end
    end
    if not e then return 1 end
    local ok, v = pcall(function() return tonumber(e.gameSpeed) end)
    return ok and v or 1
end

local function freshStats()
    return { digsSeen = 0, plantings = 0, endedWithStrokesLeft = 0, shortened = 0, strokesSeen = 0, strokesSaved = 0,
             successes = 0, gainsWithoutPlanting = 0, gainsByMesh = {}, strokeCounts = {}, anims = {},
             digGameS = 0, walkGameS = 0, walksMeasured = 0, readBackRestored = 0,
             split = { walking = 0, digging = 0, otherTask = 0, noTask = 0 }, otherTasks = {},
             distTarget = {}, distEntity = {} }
end
local function reset(all)
    S.digs, S.lastEnd, S.lastCounts, S.pending, S.seenToday = {}, {}, {}, {}, {}
    S.planters, S.huts = {}, {}
    S.lastPassAt, S.passDay = nil, nil
    if all or not S.stats then S.stats = freshStats(); S.row = nil end
end
if not S.stats then reset(true) end
S.scanNo = S.scanNo or 0
S.gameClock = S.gameClock or 0
S.meshNames = S.meshNames or {}

local function bucket(t, k) k = tostring(k); t[k] = (t[k] or 0) + 1 end
local function distBucket(t, d)
    if not d then bucket(t, "none") return end
    local m = d / 100
    bucket(t, m < 2 and "<2m" or m < 4 and "2-4m" or m < 10 and "4-10m" or m < 50 and "10-50m" or ">=50m")
end

-- ---------------------------------------------------------------- the day's row
local function newRow(cal, partial)
    return { day = cal and cal.daysTotal or -1, season = cal and cal.season or -1, partial = partial and true or nil,
             staffed = 0, workersSeen = 0, plantings = 0, successes = 0, shortened = 0,
             digGameS = 0, walkGameS = 0, otherGameS = 0 }
end
local function row()
    if not S.row then S.row = newRow(calendar(), true); S.seenToday = {} end
    return S.row
end
local function closeDay(cal)
    local r = S.row
    if r and r.day >= 0 then
        local store = API and API.store.get() or {}
        store.days = type(store.days) == "table" and store.days or {}
        local days = store.days
        r.digGameS, r.walkGameS, r.otherGameS = round(r.digGameS, 1), round(r.walkGameS, 1), round(r.otherGameS, 1)
        days[#days + 1] = r
        while #days > KEEP_DAYS do table.remove(days, 1) end
    end
    S.row = newRow(cal, false)
    S.seenToday = {}
end

-- ---------------------------------------------------------------- 1. the huts and their people (every 3 s)
local function scan()
    S.scanNo = S.scanNo + 1
    -- WATCH off stops the look only when the boost is off too: the look is also what finds the hole to shorten
    if setting("WATCH", true) == false and setting("ENABLED", false) ~= true then S.planters = {}; return end
    local pawn = Bridge.playerPawn and Bridge.playerPawn(true) or nil
    if not valid(pawn) then S.world = false; S.planters, S.huts = {}, {}; return end
    S.world = true
    local mine = pathOf(pawn)
    if S.scanNo % FIND_EVERY_SCANS == 1 or not S.hutPaths then
        local list = {}
        local ok, all = pcall(FindAllOf, "SMBuildingMaster")
        if ok and type(all) == "table" then
            for _, b in ipairs(all) do
                if valid(b) and num(b.Data.bType) == BT_FORESTER then list[#list + 1] = pathOf(b) end
            end
        end
        S.hutPaths = list
    end
    local huts, planters = {}, {}
    for _, p in ipairs(S.hutPaths or {}) do
        local b = lookup(p)
        if b and isA(b, BUILDING) and num(b.Data.bType) == BT_FORESTER then
            local own = b.ownerPawn
            if valid(own) and pathOf(own) == mine then
                local h = { key = p, built = b.Data.constructed == true, paused = b.sleep == true, families = 0, workers = 0,
                            workAreaM = round(num(b.workAreaRange) / 100, 0), workAreaLimited = b.workAreaLimited == true }
                local r = b.Region
                if valid(r) and isA(r, REGION) then
                    h.region = pathOf(r)
                    h.regionName = str(r.regionName)
                    local ids, wf = b.assignedFamilyIDs, r.workerFamilies
                    local nwf = #wf
                    for i = 1, #ids do
                        local id = ids[i]
                        if type(id) == "number" and id >= 0 and id < nwf then
                            h.families = h.families + 1
                            local members = wf[id + 1].familyMembers
                            for j = 1, #members do
                                local m = members[j]
                                if valid(m) and isA(m, UNIT) and not m.dead then
                                    local mp = pathOf(m)
                                    if mp then
                                        h.workers = h.workers + 1
                                        planters[#planters + 1] = { path = mp, uid = num(m.UniqueID), hut = p, region = h.region }
                                    end
                                end
                            end
                        end
                    end
                end
                huts[#huts + 1] = h
            end
        end
    end
    S.huts, S.planters = huts, planters
    local r = row()
    local staffed = 0
    for _, h in ipairs(huts) do if h.built and not h.paused then staffed = staffed + h.workers end end
    if staffed > r.staffed then r.staffed = staffed end
end

-- ---------------------------------------------------------------- 2. the region's trees (counts per mesh)
local function foliageCounts(regionPath)
    local r = lookup(regionPath)
    if not r or not isA(r, REGION) then return nil end
    local names = S.meshNames[regionPath]
    if not names then names = {}; S.meshNames[regionPath] = names end
    local rf = r.regionalFoliage
    local out = {}
    for i = 1, #rf do
        local c = rf[i]
        if valid(c) and isA(c, ISMC) then
            local ok, n = pcall(function() return c:GetInstanceCount() end)
            if ok and type(n) == "number" then out[i] = n end
            if not names[i] then
                local okm, mn = pcall(function() local m = c.StaticMesh; return valid(m) and m:GetFName():ToString() or "?" end)
                names[i] = okm and mn or "?"
            end
        end
    end
    return out
end

-- ---------------------------------------------------------------- 3. the one write: fewer strokes for this hole
local function maybeShorten(u, key, rec, n, rep)
    local test = S.test
    local testing = test and test.armed
    local auto = setting("ENABLED", false) == true and PROVEN.shorten == true
    if not auto and not testing then return end
    if n < 2 then rec.why = "one stroke only"; return end
    if not rec.near then
        rec.why = "not within 4 m of the task's spot"
        if testing then test.passedOver = (test.passedOver or 0) + 1; test.lastPassedOver = rec.why end
        return
    end
    local boost = clamp(testing and test.factor or setting("BOOST", 2), 1, MAX_BOOST)
    local newN = math.ceil(n / boost)
    if newN < rep + 1 then newN = rep + 1 end
    if newN >= n then rec.why = "nothing to take off"; return end
    local ok, e = pcall(function() u.targetRepetitions = newN end)
    if not ok then
        rec.why = "write failed: " .. tostring(e)
        if testing then test.armed = false; test.result = { wrote = false, error = tostring(e) } end
        return
    end
    rec.wrote = newN
    S.stats.shortened = S.stats.shortened + 1
    S.stats.strokesSaved = S.stats.strokesSaved + (n - newN)
    row().shortened = row().shortened + 1
    if testing then
        test.armed = false
        test.unit, test.rec = key, rec
        test.result = { wrote = true, worker = key, gameStrokes = n, strokeWhenWritten = rep, wroteStrokes = newN,
                        at = os.date("%H:%M:%S"), finished = "not yet (watching)" }
        note(string.format("test: forester %s, strokes %d -> %d (at stroke %d)", key, n, newN, rep))
    end
end

-- ---------------------------------------------------------------- 4. the look at the foresters (frame service, throttled)
local function look(dt)
    if setting("WATCH", true) == false and setting("ENABLED", false) ~= true then return end
    local now = os.clock()
    if S.nextLook and now < S.nextLook then return end
    S.nextLook = now + clamp(setting("WATCH_EVERY_S", 1), 0.25, 5)
    local planters = S.planters
    if not planters or #planters == 0 then S.lastPassAt = nil; return end
    local t0 = os.clock()

    local cal = calendar()
    local day = cal and cal.daysTotal or -1
    local sameDay = S.passDay ~= nil and S.passDay == day
    local gap = S.lastPassAt and (now - S.lastPassAt) or 0
    if gap > MAX_GAP_S then gap = 0 end
    local speed = gameSpeed()
    local dG = gap * speed                                            -- game-seconds since the last look
    S.gameClock = S.gameClock + dG
    S.lastPassAt, S.passDay = now, day
    local st, r = S.stats, row()
    if S.test and S.test.armed and now - (S.test.armedAt or now) > TEST_WAIT_S then
        S.test.armed = false; S.test.result = { wrote = false, why = "no forester started digging within " .. TEST_WAIT_S .. " s" }
    end

    -- the trees of each region with foresters: what rose since the last look
    local gains, counted = {}, {}
    for _, p in ipairs(planters) do
        local rg = p.region
        if rg and not counted[rg] then
            counted[rg] = true
            local c = foliageCounts(rg)
            local before = S.lastCounts[rg]
            if c and before and sameDay then
                local g = { total = 0, byMesh = {} }
                for i, n in pairs(c) do
                    local b0 = before[i]
                    if b0 and n > b0 then
                        g.total = g.total + (n - b0)
                        local mn = (S.meshNames[rg] or {})[i] or ("#" .. i)
                        g.byMesh[mn] = (g.byMesh[mn] or 0) + (n - b0)
                    end
                end
                gains[rg] = g
            end
            S.lastCounts[rg] = c
        end
    end

    local ended = {}
    for _, p in ipairs(planters) do
        local u = lookup(p.path)
        if u and isA(u, UNIT) and not u.dead then
            local key = tostring(p.uid)
            local ty, tx, tyy, ex, ey = -1, nil, nil, nil, nil
            local tasks = u.Tasks
            if #tasks > 0 then
                local t = tasks[1]
                ty = num(t.Type)
                if ty == TASK_PLANT then
                    local a = t.TargetLocation.Pos
                    tx, tyy = num(a.X), num(a.Y)
                    local e = t.targetEntityLocation
                    ex, ey = num(e.X), num(e.Y)
                end
            end
            local n, rep = num(u.targetRepetitions), num(u.repetitions)
            local pos = u.realPos
            local px, py = num(pos.X), num(pos.Y)
            local still = num(u.velo) <= STILL_VELO
            local dT, dE = dist2d(px, py, tx, tyy), dist2d(px, py, ex, ey)
            local near = (dT and dT <= NEAR_UNITS) or (dE and dE <= NEAR_UNITS) or false
            local phase
            -- digging: on the planting task, strokes still to do, and standing or at the spot (a stroke count left
            -- over from an earlier action is not a hole: that worker is still walking, away from the spot)
            if ty == TASK_PLANT and n >= 1 and rep < n and (still or near) then phase = "digging"
            elseif ty == TASK_PLANT then phase = "walking"
            elseif ty >= 0 then phase = "otherTask"
            else phase = "noTask" end

            st.split[phase] = st.split[phase] + dG
            if phase == "digging" then r.digGameS = r.digGameS + dG
            elseif phase == "walking" then r.walkGameS = r.walkGameS + dG
            else r.otherGameS = r.otherGameS + dG end
            if phase == "otherTask" then bucket(st.otherTasks, ty) end
            if (phase == "digging" or phase == "walking") and not S.seenToday[key] then
                S.seenToday[key] = true
                r.workersSeen = r.workersSeen + 1
            end

            local rec = S.digs[key]
            if phase == "digging" then
                local isNew = rec == nil or rec.done or rep < num(rec.lastRep) or (n ~= rec.n and n ~= rec.wrote)
                if isNew then
                    rec = { n = n, lastRep = rep, startedAt = now, startG = S.gameClock, region = p.region,
                            near = near, dTarget = dT, dEntity = dE }
                    S.digs[key] = rec
                    st.digsSeen = st.digsSeen + 1
                    st.strokesSeen = st.strokesSeen + n
                    bucket(st.strokeCounts, n)
                    bucket(st.anims, num(u.currAnim) .. "/" .. num(u.currAnimAction))
                    distBucket(st.distTarget, dT)
                    distBucket(st.distEntity, dE)
                    local le = S.lastEnd[key]
                    if le and S.gameClock - le < 600 then
                        st.walkGameS = st.walkGameS + (S.gameClock - le)
                        st.walksMeasured = st.walksMeasured + 1
                    end
                    maybeShorten(u, key, rec, n, rep)
                else
                    rec.lastRep = rep
                    if rec.wrote and not rec.readBack then
                        rec.readBack = n                                -- what the game holds one look after the write
                        if n ~= rec.wrote then st.readBackRestored = st.readBackRestored + 1 end
                    end
                end
            elseif rec and not rec.done then
                -- the hole is finished (or the work was broken off): the dig ended since the last look
                rec.done = true
                rec.endG = S.gameClock
                local target = rec.wrote or rec.n
                local finished = (ty ~= TASK_PLANT) or rep >= target or num(rec.lastRep) >= target - 1
                if finished then
                    st.plantings = st.plantings + 1
                    r.plantings = r.plantings + 1
                    st.digGameS = st.digGameS + (rec.endG - rec.startG)
                    ended[rec.region or "?"] = (ended[rec.region or "?"] or 0) + 1
                else
                    st.endedWithStrokesLeft = st.endedWithStrokesLeft + 1
                end
                S.lastEnd[key] = S.gameClock
                if S.test and S.test.rec == rec and S.test.result then
                    local res = S.test.result
                    res.finished = finished and "yes" or "broken off"
                    res.lastStrokeSeen = rec.lastRep
                    res.gameHeldAfterWrite = rec.readBack
                    res.digRealSeconds = round(now - rec.startedAt, 1)
                    res.digGameSeconds = round(rec.endG - rec.startG, 1)
                    res.taskAfter = ty
                    note("test: the shortened hole " .. (finished and "was finished" or "was broken off") .. " after stroke " .. tostring(rec.lastRep))
                end
                if finished then note(string.format("planting by %s: %d strokes%s", key, rec.n, rec.wrote and (" (shortened to " .. rec.wrote .. ")") or "")) end
            end
        end
    end

    -- trees that appeared: matched with the plantings that ended in this look or the one before
    for rg, g in pairs(gains) do
        local pend = S.pending[rg] or 0
        local fresh = ended[rg] or 0
        local want = pend + fresh
        local got = g.total
        local matched = math.min(got, want)
        if matched > 0 then
            st.successes = st.successes + matched
            r.successes = r.successes + matched
            for mn, k in pairs(g.byMesh) do st.gainsByMesh[mn] = (st.gainsByMesh[mn] or 0) + k end
            if S.test and S.test.result and S.test.result.finished == "yes" and not S.test.result.treeSeen then
                S.test.result.treeSeen = "a tree count rose in the same look"
            end
        end
        if got > want then st.gainsWithoutPlanting = st.gainsWithoutPlanting + (got - want) end
        -- what is still owed: this look's ends wait one more look; older ones are given up
        S.pending[rg] = math.max(0, fresh - math.max(0, got - pend))
    end
    for rg, k in pairs(ended) do if not gains[rg] then S.pending[rg] = k end end

    local ms = (os.clock() - t0) * 1000
    S.lookMs = ms
    if ms > (S.worstLookMs or 0) then S.worstLookMs = ms end
end

-- ---------------------------------------------------------------- 5. what the status says
-- The two game rules a region's perks change (no failed plantings; planting in winter) are decided by the EFFECT,
-- not by a perk's name (2026-12-13; knowledge\game\development-table-in-0-8-117.md: an effect is a member of a
-- row's set, and a table mod such as AllPerks, or a game update, can move it to another row and leave every name
-- as it was):
--   1. the effect's number is the one ENUMS holds (the one place it stands; the platform checks it at start). The
--      game is asked what it calls that number now (the read the platform's own check makes: the enum by its path,
--      GetNameByValue). If it has another name, the effect is NOT asked by a number that now means something else;
--   2. PerkComponent:GetPerkForPerkEffect(number) says which perk gives the effect: the call of 2026-12-06 that
--      found the two names at the top (a read, made in the live game then);
--   3. the rule holds when that perk is one of the region's active perks (GetActivePerkInSlot, as before).
-- Whenever a step cannot be made (no number, another name, the call fails or names no perk) the two perk NAMES
-- decide, as they did until today, and the status says so (decidedBy).
-- (2026-12-13, read from the game's code, untested in play: the call of step 2 answers from the TABLE, not from
-- the region: the first row in table order that carries the effect, whatever component it is called on.)
-- Known limit: the call names ONE perk. If a table mod puts the effect on several rows and the region holds another
-- of them, this still says "no" (PerkHelperLibrary.IsEffectActive would answer that; we have never called it).
-- The table itself could answer it: a row's Effects is the set of its effects, by name in the cooked table
-- (knowledge\game\development-table-in-0-8-117.md), and the rows are few and known. Rows are read by name all over
-- this mod (FindRow), but a SET inside a row has never been read by it, so that read is not made by itself: it is
-- the manual step effect_rows (go = true), and until it has passed in play the rule stays as above.
-- Status only: nothing in this plugin acts on the answer.
local EFFECT = { NO_FAILURE = "IncreasedForesterSuccessRate", ALL_YEAR = "ForestersPlantTreesAllYearRound",
    ENUM = "/Script/ManorLords.EPerkEffect",
    -- for the step effect_rows: the table, and its 17 real rows as read live on 2026-12-12 (research\audit\table_rows.txt)
    TABLE = "/Game/UI/Development/DT_RegionDevelopmentTech.DT_RegionDevelopmentTech", TABLE_CLASS = "/Script/Engine.DataTable",
    ROWS = { "BambergSmallholders", "OfTheVogtland", "WoodwrightsOfFranconia", "RegensburgGuildsmen", "SmithsOfPassau", "BornOfTheAlps",
        "StrasburgMasons", "NurembergProspectors", "WeidenHinterlanders", "BarleyAndBrew", "LeatherAndLoom", "ConsiderateForestHusbandry",
        "Zeidlerei", "SmokeAndSeason", "PracticedHusbandry", "Fieldcraft", "FertileStead" } }
-- the number held for an effect: read from ENUMS, never written a second time
local function effectNumber(name)
    for _, e in ipairs(ENUMS) do
        if e[1] == "EPerkEffect" and e[2] == name and type(e[3]) == "number" then return e[3] end
    end
    return nil
end
-- does the game still call this number by this name? true or false; nil when it cannot be asked
local function effectStillNamed(n, name)
    local e = lookup(EFFECT.ENUM)
    if not e then return nil end
    local ok, got = pcall(function() return e:GetNameByValue(n):ToString() end)
    if not ok or type(got) ~= "string" then return nil end
    return (got:match("::(.+)$") or got) == name
end
-- the perk that gives an effect, by the game's own answer; nil and why when it cannot be asked
local function perkGiving(pc, effect)
    local n = effectNumber(effect)
    if not n then return nil, "no number is held for " .. effect end
    if effectStillNamed(n, effect) == false then return nil, "the game no longer calls EPerkEffect " .. n .. " " .. effect end
    local ok, v = pcall(function() return pc:GetPerkForPerkEffect(n) end)
    if not ok then return nil, "GetPerkForPerkEffect failed" end
    if v == nil then return nil, "GetPerkForPerkEffect gave nothing" end
    local s = str(v)
    -- (a row's name, not whatever an unreadable answer prints as)
    if type(s) ~= "string" or s == "" or s == "None" or not s:match("^[%w_ %-']+$") then return nil, "GetPerkForPerkEffect named no perk for " .. effect end
    return s, nil
end
-- a region's active perks and the two rules: { perks, noFail, noFailPerk, noFailBy, noFailByEffect, allYear,
-- allYearPerk, allYearBy, allYearByEffect }; ...ByEffect: true when the game named the perk for the effect, false
-- when the perk's name decided. nil when the region or its perk component is not found
local function rulesOf(regionPath)
    local r = lookup(regionPath)
    if not r or not isA(r, REGION) then return nil end
    local pc = r.PerkComponent
    if not valid(pc) then return nil end
    local out, has = { perks = {} }, {}
    for slot = 1, 3 do
        local ok, v = pcall(function() return pc:GetActivePerkInSlot(slot) end)
        if ok then local s = str(v); if s ~= "None" then out.perks[#out.perks + 1] = s; has[s] = true end end
    end
    local function decide(effect, fallbackPerk)
        local perk, why = perkGiving(pc, effect)
        if perk then return has[perk] == true, perk, "the effect " .. effect .. ": the game says the perk " .. perk .. " gives it", true end
        return has[fallbackPerk] == true, fallbackPerk, "the perk's name " .. fallbackPerk .. " (the effect could not be asked: " .. tostring(why) .. ")", false
    end
    out.noFail, out.noFailPerk, out.noFailBy, out.noFailByEffect = decide(EFFECT.NO_FAILURE, PERK_NO_FAILURE)
    out.allYear, out.allYearPerk, out.allYearBy, out.allYearByEffect = decide(EFFECT.ALL_YEAR, PERK_ALL_YEAR)
    return out
end
-- The manual step effect_rows: which rows of the development table carry the two effects, read from the table
-- itself. The table by its path and its rows by name are reads this mod makes everywhere; going through a row's
-- Effects SET is new to us. One other mod reads it so (MLTweaks 1.3.0, for game 0.8.104:
-- set:ForEach(function(e) ... e:get() ... end)); Better Origin Developments only writes it (Empty, Add), and puts
-- IncreasedForesterSuccessRate on OfTheVogtland too, the very case the known limit above is about. Neither is
-- proof for this game version and our UE4SS, so the read is made only here, on request. Plain numbers and names
-- come back; nothing is kept and nothing is written.
local function effectRows()
    local t = lookup(EFFECT.TABLE)
    if not t then return { ok = false, error = "the development table is not loaded (" .. EFFECT.TABLE .. ")" } end
    if not isA(t, EFFECT.TABLE_CLASS) then return { ok = false, error = "what stands at the table's path is not a data table" } end
    local want = {}
    for _, name in ipairs({ EFFECT.NO_FAILURE, EFFECT.ALL_YEAR }) do
        local n = effectNumber(name)
        if n and effectStillNamed(n, name) ~= false then want[n] = name end
    end
    local out = { ok = true, rowsRead = 0, rowsNotFound = {}, setsNotRead = {}, effectsInRow = {},
                  carries = { [EFFECT.NO_FAILURE] = {}, [EFFECT.ALL_YEAR] = {} } }
    for _, rowName in ipairs(EFFECT.ROWS) do
        local okR, row = pcall(function() return t:FindRow(rowName) end)
        if not okR or row == nil then
            out.rowsNotFound[#out.rowsNotFound + 1] = rowName
        else
            local count, hit = 0, {}
            local okS, e = pcall(function()
                row.Effects:ForEach(function(el)
                    local v = tonumber(el:get())
                    count = count + 1
                    if v and want[v] then hit[want[v]] = true end
                end)
            end)
            if okS then
                out.rowsRead = out.rowsRead + 1
                out.effectsInRow[rowName] = count
                for effect in pairs(hit) do local list = out.carries[effect]; list[#list + 1] = rowName end
            else
                out.setsNotRead[#out.setsNotRead + 1] = rowName .. ": " .. tostring(e)
            end
        end
    end
    out.asOn6December = (#out.carries[EFFECT.NO_FAILURE] == 1 and out.carries[EFFECT.NO_FAILURE][1] == PERK_NO_FAILURE
        and #out.carries[EFFECT.ALL_YEAR] == 1 and out.carries[EFFECT.ALL_YEAR][1] == PERK_ALL_YEAR)
    out.note = out.rowsRead == 0 and "no row's set could be read: the table cannot answer by effect from Lua on this build"
        or "rows that carry an effect are listed under carries; more than one row for an effect means a table mod spread it (the status then names only one of them)"
    return out
end
-- For the test kit (tools/testkit), which runs this file without the game. (S.test is the armed test step's.)
if Bridge.TESTKIT then S.desk = { rulesOf = rulesOf, effectNumber = effectNumber } end
local function treeGrowthRate()
    local ok, v = pcall(function()
        local gi = FindFirstOf("MLGameInstance")
        if not valid(gi) then return nil end
        return tonumber(gi.gameSetup.currentGameSetup.treeGrowthRate)
    end)
    return ok and v or nil
end

local function measured()
    local st = S.stats
    local store = API and API.store.get() or {}
    local days = type(store.days) == "table" and store.days or {}
    local plantings, workerDays, successes, used = 0, 0, 0, 0
    for _, d in ipairs(days) do
        if not d.partial and d.season ~= SEASON_WINTER and num(d.workersSeen) > 0 then
            plantings, successes, workerDays, used = plantings + num(d.plantings), successes + num(d.successes), workerDays + num(d.workersSeen), used + 1
        end
    end
    local digAvg = st.plantings > 0 and st.digGameS / st.plantings or nil
    local walkAvg = st.walksMeasured > 0 and st.walkGameS / st.walksMeasured or nil
    local boost = clamp(setting("BOOST", 2), 1, MAX_BOOST)
    local speedup = nil
    if digAvg and walkAvg and digAvg + walkAvg > 0 then speedup = (digAvg + walkAvg) / (walkAvg + digAvg / boost) end
    local split, total = {}, 0
    for _, v in pairs(st.split) do total = total + v end
    for k, v in pairs(st.split) do split[k] = total > 0 and (round(v / total * 100, 0) .. "%") or "0%" end
    return {
        perWorkerAndGameDay = workerDays > 0 and round(plantings / workerDays, 2) or "not measured yet (needs whole game days outside winter with foresters at work)",
        newTreesPerWorkerAndGameDay = workerDays > 0 and round(successes / workerDays, 2) or "not measured yet",
        wholeDaysUsed = used, workerDays = workerDays,
        sinceStart = { holesStarted = st.digsSeen, plantingsFinished = st.plantings, brokenOff = st.endedWithStrokesLeft,
                       newTreesSeen = st.successes,
                       shareThatLeftATree = st.plantings > 0 and (round(st.successes / st.plantings * 100, 0) .. "%") or "n/a",
                       treeCountRisesWithNoPlanting = st.gainsWithoutPlanting, newTreesByMesh = st.gainsByMesh },
        onePlanting = { digGameSeconds = digAvg and round(digAvg, 1) or "n/a", walkGameSecondsBetweenHoles = walkAvg and round(walkAvg, 1) or "n/a",
                        strokesPerHole = st.strokeCounts, animAndAction = st.anims,
                        distanceToTaskTargetWhenDigging = st.distTarget, distanceToTaskEntityWhenDigging = st.distEntity },
        foresterTime = split, otherTasksSeen = st.otherTasks,
        boostWouldMakePlantingTimes = speedup and round(speedup, 2) or "n/a (needs a measured dig and walk)",
    }
end

local function cmdStatus()
    local cal = calendar()
    local huts, regionsSeen, rules = {}, {}, {}
    local rulesHow = { regions = 0, byEffect = 0, byName = 0, mixed = 0 }
    for _, h in ipairs(S.huts or {}) do
        huts[#huts + 1] = { region = h.regionName, built = h.built, paused = h.paused, families = h.families, workers = h.workers,
                            workAreaM = h.workAreaM, workAreaLimited = h.workAreaLimited }
        if h.region and not regionsSeen[h.region] then
            regionsSeen[h.region] = true
            -- (by the effect; the perk names only where the effect cannot be asked: rulesOf above)
            local g = rulesOf(h.region) or { perks = {}, noFail = false, allYear = false }
            local noFailName = g.noFailPerk == PERK_NO_FAILURE and "Bamberg Smallholders" or ("the perk " .. tostring(g.noFailPerk))
            local allYearName = g.allYearPerk == PERK_ALL_YEAR and "Experienced Forestry" or ("the perk " .. tostring(g.allYearPerk))
            rules[#rules + 1] = { region = h.regionName, perks = g.perks,
                plantingFails = g.noFail and ("never (" .. noFailName .. ")") or "half the time (the game's base 50%)",
                winter = g.allYear and ("foresters plant all year (" .. allYearName .. ")") or "foresters do not plant in winter",
                decidedBy = (g.noFailBy or g.allYearBy) and { plantingFails = g.noFailBy, winter = g.allYearBy } or nil }
            if g.noFailByEffect ~= nil then
                rulesHow.regions = rulesHow.regions + 1
                if g.noFailByEffect and g.allYearByEffect then rulesHow.byEffect = rulesHow.byEffect + 1
                elseif not g.noFailByEffect and not g.allYearByEffect then rulesHow.byName = rulesHow.byName + 1
                else rulesHow.mixed = rulesHow.mixed + 1 end
            end
        end
    end
    -- in one line, truthfully: did the game answer by effect, or did the two perk names decide
    local decided = "no region with a Forester's Hut was asked"
    if rulesHow.regions > 0 then
        if rulesHow.byEffect == rulesHow.regions then
            decided = "by the effect: the game named the perk that gives each (GetPerkForPerkEffect), and the region's active perks were compared with it. The game names one perk for an effect: one spread over several perks by a table mod is not seen"
        elseif rulesHow.byName == rulesHow.regions then
            decided = "by the two perk names only: the game gave no perk for the effects (why: decidedBy in each region's line)"
        else
            decided = "partly by the effect, partly by the perk names (decidedBy in each region's line says which, and why)"
        end
    end
    local now = {}
    for _, p in ipairs(S.planters or {}) do
        local rec = S.digs[tostring(p.uid)]
        now[#now + 1] = { worker = p.uid, digging = rec and not rec.done and true or false,
                          strokes = rec and not rec.done and (tostring(rec.lastRep) .. "/" .. tostring(rec.wrote or rec.n)) or nil }
    end
    local ok, m = pcall(measured)
    return {
        ok = true, version = "0.1.0",
        enabled = setting("ENABLED", false) == true, boost = clamp(setting("BOOST", 2), 1, MAX_BOOST),
        watching = setting("WATCH", true) ~= false, proven = PROVEN,
        writesNow = (setting("ENABLED", false) == true and PROVEN.shorten == true) and "yes: each new hole is dug with fewer strokes"
            or (setting("ENABLED", false) == true and "no: ENABLED, but PROVEN.shorten is false until its test step passes")
            or "no: ENABLED is off (reads only)",
        test = S.test and { armed = S.test.armed, factor = S.test.factor, passedOver = S.test.passedOver, lastPassedOver = S.test.lastPassedOver,
                            result = S.test.result } or "none",
        today = cal and { daysTotal = cal.daysTotal, season = cal.season, winter = cal.season == SEASON_WINTER } or "no game",
        treeGrowthRate = treeGrowthRate(),
        gameRules = rules, gameRulesDecided = decided,
        huts = huts, foresters = now,
        measured = ok and m or ("error: " .. tostring(m)),
        thisDay = S.row,
        cost = { lastLookMs = round(S.lookMs or 0, 3), worstLookMs = round(S.worstLookMs or 0, 3) },
        last = S.last or "nothing yet",
    }
end

local STEPS = {
    { "shorten_one", "WRITE (go): the next forester who starts digging a planting hole gets unit.targetRepetitions = ceil(n / factor) once (factor 2 unless { factor = ... }); then watched to the end of that hole" },
    { "disarm", "forget an armed shorten_one" },
    { "reset", "forget what was measured since the plugin started (the saved day rows stay)" },
    { "effect_rows", "READ (go), a kind this mod has never made: the development table's 17 rows by name and each row's Effects set; says which rows carry the two planting effects. Save first" },
}
local function cmdStep(args)
    local step = args.step
    if not step then
        local list = {}
        for _, s in ipairs(STEPS) do list[#list + 1] = s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, note = "one step per request; without go = true a step only says what it would do" }
    end
    if step == "shorten_one" then
        local factor = clamp(args.factor or 2, 1.25, MAX_BOOST)
        if args.go ~= true then
            return { ok = true, would = "arm a one-time write: the next forester seen starting a planting hole (task 57, standing, within 4 m of the task's spot, at least 2 strokes) gets targetRepetitions = ceil(n / " .. factor .. ")" }
        end
        S.test = { armed = true, armedAt = os.clock(), factor = factor }
        note("test armed: shorten_one, factor " .. factor)
        return { ok = true, armed = true, factor = factor, note = "watch forester_status().test for the result" }
    elseif step == "disarm" then
        if S.test then S.test.armed = false end
        return { ok = true, disarmed = true }
    elseif step == "reset" then
        if args.go ~= true then return { ok = true, would = "forget the figures measured since the plugin started" } end
        reset(true)
        return { ok = true, reset = true }
    elseif step == "effect_rows" then
        if args.go ~= true then
            return { ok = true, would = "read " .. #EFFECT.ROWS .. " rows of " .. EFFECT.TABLE .. " by name (FindRow) and go through each row's Effects set (ForEach), looking for "
                         .. EFFECT.NO_FAILURE .. " and " .. EFFECT.ALL_YEAR .. "; nothing is written",
                     warning = "this mod has never read a set inside a table row: the game may stop. Save first, then add go = true." }
        end
        note("step effect_rows: reading the development table's rows and their Effects sets")
        local r = effectRows()
        S.effectRows = { at = os.date("%H:%M:%S"), result = r }
        return r
    end
    return { ok = false, error = "no step " .. tostring(step) }
end

return {
    name = "forester",
    title = "Busier foresters",
    version = "0.1.0",
    api = "1",
    about = "Foresters dig each planting hole with fewer strokes, so a Forester's Hut plants more saplings in a day.",
    author = "Domesday",

    enums = ENUMS,                 -- the game's numbers this plugin holds (above): checked before it starts

    settings = {
        ENABLED = { type = "bool", default = true, text = "Foresters dig each planting hole faster. Off: the game's own pace." },
        BOOST = { type = "number", default = 2, min = 1, max = 5, text = "How many times faster a planting hole is dug (2: 5 strokes become 3). The walk to each planting spot stays as it is, so a hut plants about a fifth more at 2 and about two fifths more at 5." },
        WATCH = { type = "bool", default = true, text = "Watch the foresters at work and count the trees they plant (this only looks; it changes nothing)." },
        WATCH_EVERY_S = { type = "number", default = 1, min = 0.25, max = 5, text = "Seconds of real time between two looks at the foresters (shorter: more exact counts, a little more load on the game)." },
        LOG = { type = "bool", default = false, text = "Write each planting this mod sees to the mod's log." },
    },

    start = function(api)
        API = api
        reset(false)
        api.every(3, scan, "scan")
        api.onDay(function(cal) closeDay(cal) end)
        local Dm = D()
        if Dm and Dm.onFrame then Dm.onFrame("plugin:" .. api.name, look) end
        api.command("status", cmdStatus)
        api.command("step", cmdStep)
    end,

    -- another save was loaded: its own day rows are in api.store now; what was being watched belongs to the old game
    reloaded = function(api)
        reset(true)
    end,

    stop = function(api)
        -- nothing to put back: a lowered stroke count only lasts until the hole is finished
        if S.test then S.test.armed = false end
    end,
}
