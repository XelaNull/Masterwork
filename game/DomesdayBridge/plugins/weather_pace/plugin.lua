-- People react to the weather: a built-in Domesday plugin. Study, design and test steps: research\weather_pace.md.
--
-- What it does: in rain and storms the village's people hurry (they walk faster about their errands and their work);
-- in heavy snow or thick fog they walk slowly; in ordinary weather they walk at the game's own pace. People close to a
-- fire that breaks out while it rains (most likely a lightning strike) hurry harder for a while.
--
-- How (each read and the one write below were used in this game before, by another feature):
--   * The weather: the game's TemporalComponent (raining, snowing, fogLevel, snowLevel, enableThunderstorm), read
--     every 3 seconds. The weather plugin's own calamities: its service weather.calamityNow when it offers one, else
--     its records in memory (Bridge.G.weather), read only. While one of its calamities rages with a pace of its own,
--     the weather plugin paces everyone who is NOT at work, and this plugin paces those at work at the SAME pace.
--   * The pace: unit.Speed (BRIDGE_GUIDE "Movement"; animal_handling, workshop_expertise and weather write it).
--     Speed is not in the save (FSavedUnit has no Speed field), so nothing this plugin writes is ever saved. The
--     game's own value is remembered per person (UniqueID) and put back; a value this plugin wrote is never taken
--     for the game's own (the rule of animal_handling and weather).
--   * Never stacked: a person another feature holds (the ox drivers of animal_handling, the ranked workers of
--     workshop_expertise, the weather plugin's calamity pace) is left alone. When another feature takes someone this
--     plugin held, it read this plugin's value as the game's own; that one remembered number in the other feature's
--     memory is set back to the game's own (a "handover"), and this plugin forgets the person without writing.
--   * The cost: the people are looked at a few a frame (PEOPLE_PER_FRAME) from the platform's frame service, only
--     while the weather calls for a pace other than normal or someone is still held; in fair weather nothing runs
--     but the 3-second weather read.
--   * Not fought over with the game: the game works Speed out afresh at every equip and unequip (15.625 x the body
--     item's row value; knowledge/game/inside-walking-speed.md, read from decompiled game code). A person whose
--     Speed is no longer the value written here has been reset: a sweep builds on the new value (the comparison is
--     with the value written, not a clock), and a release leaves it as it is and forgets the person.
--   * Built, switched off: "lying snow slows only people who are off a road" (PROVEN.road, the setting
--     SNOW_OFF_ROADS, onRoad() below, and the read-only test step "road" that must pass first).
-- NEVER used here: LoadAsset, SpawnLivestock, breedAnimal, the cheat manager, ExecuteWithDelay, LoopAsync, key-bind
-- closures, setTask, FStrings inside list entries, the player's log.
--
-- Which kinds of game write the AUTOMATIC behaviour may do. Set one to true only after its test step has passed with
-- the user in play (weather_pace_step one / back / trial). The test steps themselves run with go = true regardless.
local PROVEN = {
    pace = true,    -- unit.Speed on the village's people, by the weather. Passed 2026-12-05 with the user: steps one,
                    -- back, trial (70 held at x1.8, all 200 put back); realPos 1.9 -> 3.9 m/s at x2 (Sigmund, Niclas),
                    -- and the user saw it on screen. The game sets Speed back now and then; the sweeps re-apply it.
    road = false,   -- KEEP false until the step weather_pace_step { step = "road", go = true } has been run in play,
                    -- watched, and has shown: a walker on a road reads the on-road byte 1, a walker in a field 0, the
                    -- level-of-detail byte is below 3 for walkers near the camera, and the game ran on. Only then may
                    -- the sweeps read a hidden byte of every person (a NEW KIND of read for this plugin: UE4SS
                    -- RegisterCustomProperty at ASMUnit 0x7CA and 0x8DD, offsets of Steam build 26185246 only). While
                    -- false, onRoad() answers "unknown" for everybody, lying snow slows everyone as before, and
                    -- the setting SNOW_OFF_ROADS is not shown.
}

Bridge.G.weather_pace = Bridge.G.weather_pace or {}
local S = Bridge.G.weather_pace
S.held = S.held or {}           -- UniqueID -> { base = the game's own Speed, wrote = what this plugin set, seen = sweep }
S.cur = S.cur or 1              -- the village's pace now (eased toward S.target)
S.target = S.target or 1
S.applied = S.applied or 1      -- S.cur in steps of STEP: what the people are given
S.sweepNo = S.sweepNo or 0
S.lastSweepEnd = S.lastSweepEnd or 0
S.stats = S.stats or { writes = 0, restores = 0, handovers = 0, frames = 0, frameMs = 0, sweepFrames = 0, sweepMs = 0, sweeps = 0 }
S.steps = S.steps or {}
S.fires = S.fires or {}         -- building key -> true: burning when last looked at
S.strikes = S.strikes or {}     -- { x, y, untilT, what }: fires that broke out in the rain, people near them hurry

local API = nil                 -- the api of the running copy (set in start)

-- ---------------------------------------------------------------- the game's numbers
local UNIT_CLASS = "/Script/ManorLords.SMUnit"
local BUILDING_CLASS = "/Script/ManorLords.SMBuildingMaster"
local EPS = 0.001
local STEP = 0.025               -- the village's pace moves in steps this size (each step is one write per person)
local FULL_CHANGE = 0.3          -- EASE_SECONDS is the time for a change of this size
local RESWEEP_S = 3              -- while anyone is held: everybody looked at again this often (new people, the game)
-- no pace outside these, whatever the settings say. 1.33 is the user's ceiling (2026-12-05: x2 and x1.8 looked
-- "excessive and slidy", since the walk cycle does not speed up; at x1.33 the sliding is not noticeable)
local MIN_F, MAX_F = 0.5, 1.33
local FIRE_SCAN_S = 6            -- while it rains: the player's buildings looked at for a new fire this often
local MAX_STRIKES = 4
-- ETaskType: work (the same list as weather's WORK_TASKS and workshop_expertise's WALK_TASKS)
local WORK_TASKS = {}
for _, t in ipairs({ 3, 4, 5, 6, 7, 10, 11, 12, 18, 20, 22, 23, 25, 27, 28, 29, 31, 33, 40, 42, 46, 47, 48, 56, 57, 58, 60, 61, 62, 63, 65, 66, 67 }) do WORK_TASKS[t] = true end
-- never touched: the ox team (10 ox ploughing, 41 following the ox), fighting and fleeing, rallying, training,
-- mounting, leading an animal (64)
local SKIP_TASKS = {}
for _, t in ipairs({ 10, 24, 34, 35, 36, 37, 38, 39, 41, 45, 55, 59, 64 }) do SKIP_TASKS[t] = true end
-- ELocomotionStance: armed (sword, spear, two-handed, crossbow) or carrying a banner: soldiers' business
local SKIP_STANCE = { [2] = true, [3] = true, [4] = true, [6] = true, [13] = true }

-- ---------------------------------------------------------------- small helpers
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function num(v) return tonumber(v) or 0 end
local function clamp(v, lo, hi) v = tonumber(v) or lo; if v < lo then return lo elseif v > hi then return hi end return v end
local function find(path)
    if type(path) ~= "string" then return nil end
    local ok, o = pcall(StaticFindObject, path)
    if ok and valid(o) then return o end
    return nil
end
local function pathOf(o)
    local ok, p = pcall(function() return o:GetFullName():match("^%S+%s+(.+)$") end)
    return ok and p or nil
end
local function isA(o, cls) if not (cls and valid(o)) then return false end local ok, v = pcall(function() return o:IsA(cls) end); return ok and v == true end
local function sane(v) return type(v) == "number" and v == v and v > 1 and v < 100 end
local function quant(f) return math.floor(f / STEP + 0.5) * STEP end
local function setting(k, d) local v = API and API.settings and API.settings[k]; if v == nil then return d end return v end
local function D() return Bridge.Domesday or Domesday end
local function log(text) if API then API.log(text) else Bridge.log("weather_pace: " .. tostring(text)) end end
local function m1(cm) return math.floor(num(cm) / 100 + 0.5) end   -- centimetres -> whole metres

-- ---------------------------------------------------------------- the weather
local function tcObj()
    local tc = find(S.tcPath)
    if tc then return tc end
    tc = FindFirstOf("TemporalComponent")
    if valid(tc) then S.tcPath = pathOf(tc); return tc end
    return nil
end
-- the sky now, as plain numbers
local function readSky()
    local tc = tcObj()
    if not tc then return nil end
    local s = {}
    for _, k in ipairs({ "raining", "targetRaining", "snowing", "snowLevel", "fogLevel", "cloudiness", "wind" }) do
        local ok, v = pcall(function() return tc[k] end)
        s[k] = (ok and type(v) == "number" and v == v) and v or 0
    end
    local ok, t = pcall(function() return tc.enableThunderstorm end)
    s.thunderstorm = ok and t == true
    return s
end

-- The weather plugin's calamity under way, if it paces people itself: { kind, sev, pace } or nil.
-- Its own answer (service weather.calamityNow, see research\weather_pace.md) when it offers one; else its records in
-- memory, read only.
local function calamityNow()
    local Dm = D()
    if Dm and Dm.has and Dm.has("weather.calamityNow") then
        local c = Dm.ask("weather.calamityNow")
        if type(c) ~= "table" or c.phase ~= "raging" or c.paceOn == false then return nil end
        local p = tonumber(c.pace) or 1
        if math.abs(p - 1) < EPS then return nil end
        return { kind = tostring(c.kind), sev = c.sev, pace = p }
    end
    if Bridge.featureOn and not Bridge.featureOn("weather") then return nil end
    local W, mod = Bridge.G.weather, Bridge.mods and Bridge.mods.weather
    if type(W) ~= "table" or type(W.data) ~= "table" or type(mod) ~= "table" then return nil end
    local cfg = type(mod.config) == "table" and mod.config or {}
    if cfg.ENABLED == false or cfg.USE_PACE == false or (type(W.broken) == "table" and W.broken.PACE) then return nil end
    local levels = W.data.levels
    local D2 = type(levels) == "table" and S.levelName and levels[S.levelName] or nil
    local c = type(D2) == "table" and D2.cal or nil
    if type(c) ~= "table" or c.phase ~= "raging" then return nil end
    local K = type(mod.kinds) == "table" and mod.kinds[c.kind] or nil
    local p = K and tonumber(K.pace) or 1
    if math.abs(p - 1) < EPS then return nil end
    return { kind = tostring(c.kind), sev = c.sev, pace = p }
end

-- What the weather asks of the village: the pace, and why. Thresholds have a small band (HYSTERESIS) so that a value
-- hovering at a threshold does not switch the pace back and forth.
local function judge(s, cal)
    local hy = clamp(setting("HYSTERESIS", 0.05), 0, 0.3)
    local was = S.mode or "normal"
    local function over(v, at, keep) at = tonumber(at) or 2; return v >= (keep and (at - hy) or at) end
    if cal then return clamp(cal.pace, MIN_F, MAX_F), "calamity", "the weather plugin's " .. cal.kind .. " (its own pace " .. cal.pace .. ")" end
    if not s then return 1, "normal", "the weather cannot be read" end
    local slow, mode, why, fogPace = nil, nil, nil, nil
    local deep = num(setting("DEEP_SNOW_AT", 0))
    local falling = over(s.snowing, setting("HEAVY_SNOW_AT", 0.6), was == "snow")
    local lying = deep > 0 and over(s.snowLevel, deep, was == "snow")
    if falling or lying then
        slow, mode = clamp(setting("SNOW_PACE", 0.75), MIN_F, 1), "snow"
        why = string.format("heavy snow (falling %.2f, lying %.2f)", s.snowing, s.snowLevel)
    end
    if over(s.fogLevel, setting("HEAVY_FOG_AT", 0.35), was == "fog") then
        local f = clamp(setting("FOG_PACE", 0.85), MIN_F, 1)
        fogPace = f
        if not slow or f < slow then slow, mode, why = f, "fog", string.format("thick fog (%.2f)", s.fogLevel) end
    end
    -- (the 4th answer: when LYING snow alone is what slows the village, the pace of a person on a road: the game's
    -- own, or the fog's when that counts too. nil: no road rule in this weather. Used only with SNOW_OFF_ROADS.)
    if slow then return slow, mode, why, (mode == "snow" and lying and not falling) and (fogPace or 1) or nil end
    local rainAt = setting("RAIN_AT", 0.45)
    if over(s.raining, setting("STORM_AT", 0.8), was == "storm") or (s.thunderstorm and over(s.raining, rainAt, was == "storm" or was == "rain")) then
        return clamp(setting("STORM_PACE", 1.35), 1, MAX_F), "storm", string.format("a storm (rain %.2f%s)", s.raining, s.thunderstorm and ", thunder" or "")
    end
    if over(s.raining, rainAt, was == "rain" or was == "storm") then
        return clamp(setting("RAIN_PACE", 1.25), 1, MAX_F), "rain", string.format("rain (%.2f)", s.raining)
    end
    return 1, "normal", "ordinary weather"
end

-- ---------------------------------------------------------------- one person's pace
-- Another feature holds this person: its name and its memory record ({ base, wrote }) or nil.
local function foreignHold(u, uid, ctx)
    local we = Bridge.G.workshop_expertise
    if type(we) == "table" and type(we.walk) == "table" and we.walk[uid] then return "workshop_expertise", we.walk[uid] end
    if ctx.needPath then
        local key = pathOf(u)
        if key then
            local ah = Bridge.G.animal_handling
            if type(ah) == "table" and type(ah.mem) == "table" and ah.mem[key] then return "animal_handling", ah.mem[key] end
            local wx = Bridge.G.weather
            if type(wx) == "table" and type(wx.speed) == "table" and wx.speed[key] then return "weather", wx.speed[key] end
        end
    end
    return nil
end
-- The other feature took a person this plugin held: it read this plugin's value as the game's own. Its remembered
-- game value is set back to the real one, so its own next look writes (game value) x (its factor), and its release
-- puts the game's value back. Only that one number in its memory is changed, and only when it is exactly ours.
local function handover(m, fm)
    if type(fm) == "table" and type(fm.base) == "number" and math.abs(fm.base - m.wrote) <= EPS then
        fm.base = m.base
        S.stats.handovers = S.stats.handovers + 1
        return true
    end
    return false
end
-- The game's own Speed of a person now showing `cur`, with this plugin's memory m (or nil).
-- (The memory lives in Bridge.G, which outlives a reload of this plugin; only a restart of the mod's whole Lua could
-- lose it, and then a written value would be taken for the game's own once. No guess is made to catch that: a guess
-- could take a perk of the game's own for this plugin's write and remove it.)
local function ownSpeed(cur, m)
    if m and type(cur) == "number" and math.abs(cur - m.wrote) <= EPS then return m.base end     -- still ours
    if not sane(cur) then return nil end
    return cur                                                     -- the game's own (first sight, or the game changed it)
end
-- ---------------------------------------------------------------- on a road or off it (built, switched off)
-- "Lying snow slows only people who are off a road": the setting SNOW_OFF_ROADS, off by default.
-- The game keeps its own answer to "is this walker on a road now" in a hidden byte of the unit (ASMUnit 0x7CA: 1 on
-- a road stretch, else 0) and keeps that byte up to date only for a walker whose level-of-detail byte (0x8DD) is
-- below 3 (near the camera) or who pushes a handcart; for anybody else it may be stale
-- (knowledge/game/inside-walking-speed.md: read from decompiled game code of Steam build 26185246, UNTESTED LIVE).
-- A hidden byte is read by telling UE4SS that the class has a byte field at that place (RegisterCustomProperty): a
-- kind of call this plugin has never made. So, today:
--   * onRoad(unit) answers nil (unknown) for everybody, and unknown means today's behaviour: slowed like anyone;
--   * the two bytes are registered and read only by the manual, read-only step
--     weather_pace_step { step = "road", go = true };
--   * the automatic use is switched off in code by PROVEN.road (see there for what the step must show first).
local ROAD = { ON = "DomesdayUnitOnRoad", LOD = "DomesdayUnitLod", ON_AT = 0x7CA, LOD_AT = 0x8DD, LOD_BELOW = 3, BUILD = "Steam build 26185246" }
-- Make the two hidden bytes readable as unit[ROAD.ON] and unit[ROAD.LOD]: once per run of the mod's Lua (S.roadBytes;
-- if the mod's whole Lua is restarted inside one game run it would register them a second time, with unknown
-- effect: restart the game instead). Refused on any other game build: the offsets are this build's.
-- Returns true, or false and why.
local function registerRoadBytes()
    if S.roadBytes then return true end
    if type(RegisterCustomProperty) ~= "function" or type(PropertyTypes) ~= "table" or PropertyTypes.ByteProperty == nil then
        return false, "this UE4SS offers no RegisterCustomProperty (or no byte type)"
    end
    local seen = nil
    local text = Bridge.readFile and Bridge.readFile(tostring(Bridge.data or "") .. "game_version.lua") or nil
    if type(text) == "string" then
        local chunk = load(text, "=game_version", "t", {})
        local ok, t = false, nil
        if chunk then ok, t = pcall(chunk) end
        if ok and type(t) == "table" and type(t.text) == "string" then seen = t.text end
    end
    if not (seen and seen:find(ROAD.BUILD, 1, true)) then
        return false, "the game is not " .. ROAD.BUILD .. " (the mod's record says: " .. tostring(seen or "nothing") .. "): the two places are that build's and are not read on another"
    end
    if not find(UNIT_CLASS) then return false, "the unit class is not loaded" end
    RegisterCustomProperty({ Name = ROAD.ON, Type = PropertyTypes.ByteProperty, BelongsToClass = UNIT_CLASS, OffsetInternal = ROAD.ON_AT })
    RegisterCustomProperty({ Name = ROAD.LOD, Type = PropertyTypes.ByteProperty, BelongsToClass = UNIT_CLASS, OffsetInternal = ROAD.LOD_AT })
    S.roadBytes = os.date("%H:%M:%S")
    return true
end
-- The two bytes of one unit as plain numbers: onRoadByte, lodByte (nil where unreadable). Only after registerRoadBytes.
local function roadBytesOf(u)
    local on, lod = nil, nil
    pcall(function() on = u[ROAD.ON] end)
    pcall(function() lod = u[ROAD.LOD] end)
    return tonumber(on), tonumber(lod)
end
-- From the two bytes: true (on a road), false (off it), nil (unknown: the byte is not being kept for this walker,
-- or reads as neither 0 nor 1).
local function roadAnswer(on, lod)
    if type(on) ~= "number" or type(lod) ~= "number" or lod >= ROAD.LOD_BELOW then return nil end
    if on == 1 then return true elseif on == 0 then return false end
    return nil
end
-- Is this person on a road now? true / false / nil (unknown). TODAY ALWAYS nil: PROVEN.road is false.
local function onRoad(u)
    if PROVEN.road ~= true or not S.roadBytes then return nil end
    return roadAnswer(roadBytesOf(u))
end
-- (the desk tests put their own answer here; nothing else ever does)
local onRoadNow = onRoad
-- may the sweeps use the road rule at all
local function roadRuleOn() return PROVEN.road == true and setting("SNOW_OFF_ROADS", false) == true end

-- Hold a person at (the game's own) x f. Returns true when held.
local function apply(u, uid, m, f, sweepNo)
    local cur = u.Speed
    local base = ownSpeed(cur, m)
    if not base then S.held[uid] = nil; return false end
    local want = base * f
    if type(cur) ~= "number" or math.abs(cur - want) > EPS then
        u.Speed = want
        S.stats.writes = S.stats.writes + 1
    end
    -- (m is S.held[uid] when there is one: it is written over, not replaced; no new table per person per sweep)
    if m then m.base, m.wrote, m.seen = base, want, sweepNo; S.held[uid] = m
    else S.held[uid] = { base = base, wrote = want, seen = sweepNo } end
    return true
end
-- Give a person the game's own pace back, but only if the Speed is still the one this plugin wrote (a value the
-- game or another feature set since is theirs, and is left as it is). Forgets the person.
local function release(u, uid, m)
    local cur = u.Speed
    if type(cur) == "number" and math.abs(cur - m.wrote) <= EPS and sane(m.base) then
        u.Speed = m.base
        S.stats.restores = S.stats.restores + 1
    end
    S.held[uid] = nil
end
-- Everyone this plugin holds gets the game's pace back, now (switched off, stopped). One look at every person.
local function restoreAll(why)
    local n = 0
    if next(S.held) ~= nil or S.test then
        local tuid = S.test and S.test.uid
        for _, u in ipairs(FindAllOf("VAMP_DefaultUnit_C") or {}) do
            pcall(function()
                if not u:IsValid() then return end
                local uid = u.UniqueID
                local m = S.held[uid]
                if m then release(u, uid, m); n = n + 1 end
                if tuid and uid == tuid and S.test.wrote then
                    local cur = u.Speed
                    if type(cur) == "number" and math.abs(cur - S.test.wrote) <= EPS then u.Speed = S.test.base; n = n + 1 end
                end
                local a = S.test and S.test.asf
                if a and tuid and uid == tuid and a.was then
                    local v = tonumber(u.animSpeedFac)
                    if v and math.abs(v - a.value) <= EPS then u.animSpeedFac = a.was end
                end
            end)
        end
    end
    S.held, S.sweep = {}, nil
    if S.test then S.test.wrote = nil; S.test.watch = nil; S.test.asf = nil end
    if n > 0 then log("pace put back for " .. n .. " people (" .. tostring(why) .. ")") end
    return n
end

-- One person, looked at during a sweep. ctx: what the sweep was started with.
local function visit(u, ctx)
    if not isA(u, ctx.unitClass) then return end                    -- (isA looks at valid(u) itself)
    local uid = u.UniqueID
    if type(uid) ~= "number" then return end
    local c = ctx.count
    c.seen = c.seen + 1
    if S.test and S.test.uid == uid then c.test = c.test + 1; return end   -- the one-person test leaves the rest alone
    local m = S.held[uid]
    if u.dead == true then S.held[uid] = nil; return end
    local who, fm = foreignHold(u, uid, ctx)
    if who then
        if m then handover(m, fm); S.held[uid] = nil end            -- theirs now: forgotten without a write
        c.elsewhere = c.elsewhere + 1
        return
    end
    local f = ctx.factor
    local role, arole = math.floor(num(u.currentUnitRole)), math.floor(num(u.assignedUnitRole))
    local tasks = u.Tasks
    local task = #tasks > 0 and math.floor(num(tasks[1].Type)) or 0
    local left = role > 3 or arole == 4 or arole == 5 or SKIP_TASKS[task] or SKIP_STANCE[math.floor(num(u.locomotionStance))] == true
    if left then
        f = 1; c.left = c.left + 1
    elseif ctx.cal and not WORK_TASKS[task] then
        -- the weather plugin paces those not at work in its calamity: yield them (put ours back first, so that it
        -- reads the game's own value)
        if m then release(u, uid, m) end
        c.calamity = c.calamity + 1
        return
    elseif WORK_TASKS[task] and not ctx.atWork then
        f = 1
    end
    -- lying snow slows only people who are off a road (ctx.road: the pace of somebody on one; set only while the
    -- rule is on). Unknown is not "on a road": such a person is slowed like anyone, as before the rule.
    if ctx.road and f < ctx.road and onRoadNow(u) == true then
        f = ctx.road
        c.onRoad = (c.onRoad or 0) + 1
    end
    if f ~= 1 and ctx.strikes then
        local okp, x, y = pcall(function() local p = u.realPos; return p.X, p.Y end)
        if okp and type(x) == "number" then
            for _, st in ipairs(ctx.strikes) do
                if (x - st.x) ^ 2 + (y - st.y) ^ 2 <= ctx.r2 then f = math.max(f, 1) * ctx.boltPace; c.nearFire = c.nearFire + 1; break end
            end
        end
    elseif f == 1 and ctx.strikes and ctx.canWrite and not left then
        -- fair weather but a fire broke out in the rain: people near it hurry all the same
        local okp, x, y = pcall(function() local p = u.realPos; return p.X, p.Y end)
        if okp and type(x) == "number" then
            for _, st in ipairs(ctx.strikes) do
                if (x - st.x) ^ 2 + (y - st.y) ^ 2 <= ctx.r2 then f = ctx.boltPace; c.nearFire = c.nearFire + 1; break end
            end
        end
    end
    if not ctx.canWrite then f = 1 end
    f = quant(clamp(f, MIN_F, MAX_F))
    if math.abs(f - 1) < EPS then
        if m then release(u, uid, m) end
        return
    end
    if apply(u, uid, m, f, ctx.no) then
        c.held = c.held + 1
        local sp = tonumber(S.held[uid] and S.held[uid].base)
        if sp then ctx.bases[sp] = (ctx.bases[sp] or 0) + 1 end
    end
end

-- ---------------------------------------------------------------- the sweep: everyone, a few a frame
local function canWrite() return PROVEN.pace == true or (S.trial ~= nil) end
local function startSweep(now)
    if not S.world or type(S.regionPaths) ~= "table" or #S.regionPaths == 0 then return end
    S.sweepNo = S.sweepNo + 1
    local strikes = nil
    if #S.strikes > 0 and setting("LIGHTNING", true) then
        strikes = {}
        for _, st in ipairs(S.strikes) do strikes[#strikes + 1] = { x = st.x, y = st.y } end
    end
    local r = clamp(setting("LIGHTNING_RADIUS_M", 40), 5, 300) * 100
    S.sweep = { no = S.sweepNo, regions = S.regionPaths, ri = 1, fi = 1, mi = 1, t0 = now, frames = 0, ms = 0,
        ctx = { no = S.sweepNo, factor = S.applied, cal = S.cal, canWrite = canWrite(), atWork = setting("AT_WORK", true) ~= false,
            road = roadRuleOn() and S.road or nil,
            strikes = strikes, r2 = r * r, boltPace = clamp(setting("LIGHTNING_PACE", 1.2), 1, MAX_F), bases = {},
            count = { seen = 0, held = 0, elsewhere = 0, left = 0, calamity = 0, nearFire = 0, test = 0 } } }
end
-- do the features that hold people by path (ox drivers, the weather plugin's calamity pace) hold anyone now? Asked
-- every frame: one of them may take someone in the middle of a sweep
local function pathHoldsNow()
    local ah, wx = Bridge.G.animal_handling, Bridge.G.weather
    return (type(ah) == "table" and type(ah.mem) == "table" and next(ah.mem) ~= nil) or (type(wx) == "table" and type(wx.speed) == "table" and next(wx.speed) ~= nil)
end
local function finishSweep(now)
    local sw = S.sweep
    S.sweep = nil
    S.lastSweepEnd = now
    S.lastSweepFactor = sw.ctx.factor
    S.lastSweepWrite = sw.ctx.canWrite
    S.lastCompleteSweep = sw.no
    S.stats.sweeps = S.stats.sweeps + 1
    -- the usual pace (shown by the status): the game's own value most people have
    local best, bn = nil, 0
    for v, n in pairs(sw.ctx.bases) do if n > bn then best, bn = v, n end end
    if best then S.ref = best end
    S.lastSweep = { factor = sw.ctx.factor, frames = sw.frames, seconds = math.floor((now - sw.t0) * 10 + 0.5) / 10, ms = sw.ms, count = sw.ctx.count,
        wrote = sw.ctx.canWrite, calamity = sw.ctx.cal and sw.ctx.cal.kind or nil }
    for _, m in pairs(S.held) do if m.seen ~= sw.no then S.staleCheck = true; break end end
end
local function sweepStep(budget)
    local sw = S.sweep
    local ctx = sw.ctx
    ctx.unitClass = find(UNIT_CLASS)                              -- looked up each frame (never kept between frames)
    if not ctx.unitClass then return true end
    ctx.needPath = pathHoldsNow()
    while budget > 0 do
        local path = sw.regions[sw.ri]
        if not path then return true end
        local r = find(path)
        if not r then
            sw.ri, sw.fi, sw.mi = sw.ri + 1, 1, 1
        else
            local wf = r.workerFamilies
            local nf = #wf
            while budget > 0 and sw.fi <= nf do
                local members = wf[sw.fi].familyMembers
                local nm = #members
                while budget > 0 and sw.mi <= nm do
                    local u = members[sw.mi]
                    sw.mi = sw.mi + 1
                    budget = budget - 1
                    local ok, e = pcall(visit, u, ctx)
                    if not ok then S.visitError = tostring(e) end
                end
                if sw.mi > nm then sw.fi, sw.mi = sw.fi + 1, 1 end
            end
            if sw.fi > nf then sw.ri, sw.fi, sw.mi = sw.ri + 1, 1, 1 end
        end
    end
    return sw.regions[sw.ri] == nil
end

-- ---------------------------------------------------------------- the one-person test (steps one, back, asf)
local function testUnit()
    local t = S.test
    if not t then return nil end
    local u = find(t.path)
    if u and isA(u, find(UNIT_CLASS)) and u.UniqueID == t.uid then return u end
    return nil
end
local function sampleOf(u)
    local s = {}
    pcall(function()
        local tasks = u.Tasks
        s = { speed = u.Speed, ground = u.velo, animRate = u.currentAnimSpd, animDefault = u.currentAnimSpdDefault, animFac = u.animSpeedFac,
            loco = u.locomotionAnim, idle = u.locomotionIsIdle == true, task = #tasks > 0 and math.floor(num(tasks[1].Type)) or 0 }
    end)
    return s
end
local function fmtSample(t, s)
    return string.format("%4.1fs Speed %.3f ground %.2f walk-cycle %.3f (clip %.3f x fac %.3f) loco %s task %s%s", t, num(s.speed), num(s.ground),
        num(s.animRate), num(s.animDefault), num(s.animFac), tostring(s.loco), tostring(s.task), s.idle and " standing" or "")
end
local function testWatch(now)
    local t = S.test
    if not t then return end
    local w = t.watch
    if w and now >= (w.nextAt or 0) then
        w.nextAt = now + 0.5
        local u = testUnit()
        if not u then t.watch = nil; t.note = "the test villager could not be found any more"; return end
        w.samples[#w.samples + 1] = fmtSample(now - w.t0, sampleOf(u))
        if #w.samples >= w.max then t.watch = nil end
    end
    -- the animSpeedFac probe: written once, then read every frame for a few seconds, then put back if still ours
    local a = t.asf
    if a then
        local u = testUnit()
        if not u then t.asf = nil; return end
        local v = tonumber(u.animSpeedFac)
        a.frames = a.frames + 1
        if v and math.abs(v - a.value) <= EPS then a.kept = a.kept + 1 elseif not a.firstChange then a.firstChange = { frame = a.frames, value = v } end
        if now - a.t0 >= a.seconds then
            if v and math.abs(v - a.value) <= EPS and a.was then u.animSpeedFac = a.was end
            t.asfResult = string.format("animSpeedFac written %.3f (was %.3f): still ours in %d of %d frames over %.0f s%s", a.value, num(a.was), a.kept, a.frames, a.seconds,
                a.firstChange and string.format("; the game first changed it at frame %d, to %.3f", a.firstChange.frame, num(a.firstChange.value)) or "; the game never changed it")
            Bridge.log("weather_pace asf probe: " .. t.asfResult)
            t.asf = nil
        end
    end
end

-- ---------------------------------------------------------------- every frame (the platform's frame service)
local function frameBody(now)
    if S.test then testWatch(now) end
    if not S.world then S.lastFrame = now; return end
    -- the village's pace eases toward the target
    local last = S.lastFrame or now
    S.lastFrame = now
    local step = (now - last) * FULL_CHANGE / clamp(setting("EASE_SECONDS", 20), 1, 600)
    if S.cur < S.target then S.cur = math.min(S.target, S.cur + step) elseif S.cur > S.target then S.cur = math.max(S.target, S.cur - step) end
    S.applied = quant(S.cur)
    if not S.sweep then
        local need = (canWrite() and (math.abs(S.applied - 1) > EPS or #S.strikes > 0)) or next(S.held) ~= nil
        if not need then return end
        if S.applied == S.lastSweepFactor and S.lastSweepWrite == canWrite() and now - S.lastSweepEnd < RESWEEP_S then return end
        startSweep(now)
        if not S.sweep then return end
    end
    local sw = S.sweep
    local done = sweepStep(math.floor(clamp(setting("PEOPLE_PER_FRAME", 6), 1, 60)))
    local ms = (os.clock() - now) * 1000
    if S.sweep == sw then sw.frames, sw.ms = sw.frames + 1, sw.ms + ms end
    S.stats.sweepFrames, S.stats.sweepMs = S.stats.sweepFrames + 1, S.stats.sweepMs + ms
    if done and S.sweep == sw then finishSweep(os.clock()) end
end
-- (os.clock counts whole milliseconds in this game: single frames read 0 or 1, the averages over many are the figure)
local function frame(dt)
    -- Nothing to do (no game; or ordinary weather with everyone at the game's own pace: nobody held, no fire, no
    -- test): back at once, before the clock is read. S.lastFrame is cleared, so the easing starts from "now" when the
    -- weather next changes. (S.stats.frames therefore counts the busy frames only; the platform's own figure for
    -- this handler, weather_pace_status coreFrameMsAverage, still counts every frame.)
    if not S.sweep and not S.test and (not S.world or (S.cur == S.target and math.abs(S.applied - 1) < EPS and #S.strikes == 0 and next(S.held) == nil)) then
        S.lastFrame = nil
        return
    end
    local t0 = os.clock()
    local ok, e = pcall(frameBody, t0)
    if not ok then S.frameError = tostring(e) end
    S.stats.frames = S.stats.frames + 1
    S.stats.frameMs = S.stats.frameMs + (os.clock() - t0) * 1000
end

-- ---------------------------------------------------------------- every 3 seconds
local function lookForFires(meName, now)
    S.nextFireScan = now + FIRE_SCAN_S
    local seen, first = {}, not S.firesPrimed
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        pcall(function()
            if not b:IsValid() then return end
            local own = b.ownerPawn
            if not (valid(own) and own:GetFullName() == meName) then return end
            if b.onFire ~= true then return end
            local loc = b:K2_GetActorLocation()
            local x, y = loc.X, loc.Y                                  -- copied at once
            local key = math.floor(x / 100 + 0.5) .. "," .. math.floor(y / 100 + 0.5)
            seen[key] = true
            if not S.fires[key] and not first and #S.strikes < MAX_STRIKES then
                S.strikes[#S.strikes + 1] = { x = x, y = y, untilT = now + clamp(setting("LIGHTNING_SECONDS", 25), 3, 300), what = "a fire at " .. m1(x) .. "," .. m1(y) .. " m" }
                -- (the Mod page shows this line to the player: no map coordinates in it; `what` above keeps them for the status command)
                log("a fire broke out in the rain: people near it hurry")
            end
        end)
    end
    S.fires, S.firesPrimed = seen, true
end
local function tick()
    local now = os.clock()
    if setting("ENABLED", true) == false then
        S.target, S.cur, S.applied, S.cal, S.why, S.mode, S.road = 1, 1, 1, nil, "switched off", "normal", nil
        if next(S.held) ~= nil or S.sweep then restoreAll("switched off") end
        S.world = false
        return
    end
    local me = Bridge.playerPawn and Bridge.playerPawn(true) or nil
    if not valid(me) then
        -- the main menu or a loading screen: no sweeps. The memory is kept (dropping it while people still showed a
        -- written pace would let the next sweep take that pace for the game's own); people never met again are
        -- forgotten by the stale check after the next whole sweep, and a new map's people never match a written value
        S.world, S.sweep, S.regionPaths = false, nil, nil
        S.fires, S.firesPrimed, S.strikes = {}, false, {}
        if next(S.held) ~= nil then S.staleCheck = true end
        return
    end
    local meName = me:GetFullName()
    S.levelName = Bridge.levelName and Bridge.levelName() or nil
    -- the player's regions, by path, for the sweeps (only paths are kept)
    -- (FindAllOf walks every object and regions change hands rarely: looked up afresh every 10th tick (30 s), when
    -- none is known, and when the player's pawn is another one; a region just claimed joins up to 30 s late)
    S.regionAge = (S.regionAge or 0) + 1
    if type(S.regionPaths) ~= "table" or #S.regionPaths == 0 or S.regionOwner ~= meName or S.regionAge >= 10 then
        local paths = {}
        for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
            pcall(function()
                if r:IsValid() and valid(r.ownerPawn) and r.ownerPawn:GetFullName() == meName then
                    local p = pathOf(r)
                    if p then paths[#paths + 1] = p end
                end
            end)
        end
        S.regionPaths, S.regionOwner, S.regionAge = paths, meName, 0
    end
    S.world = #S.regionPaths > 0
    -- the weather and what it asks
    local sky = readSky()
    S.sky = sky
    local okc, cal = pcall(calamityNow)
    S.cal = okc and cal or nil
    if not okc then S.calError = tostring(cal) end
    local f, mode, why, road = judge(sky, S.cal)
    S.mode, S.why = mode, why
    if S.trial then road = nil end
    -- the pace of people on a road while lying snow alone slows the village (nil: no such rule now). Kept, once the
    -- snow has gone, until the village's pace has eased back up to it, so that nobody on a road is slowed in passing.
    if road and roadRuleOn() then S.road = road
    elseif S.road and not (roadRuleOn() and not S.trial and f >= S.road and S.applied < S.road) then S.road = nil end
    if S.trial then
        if now >= S.trial.untilT then
            log(PROVEN.pace and "the trial ended: the village eases back to the weather's pace" or "the trial ended: everyone gets the game's own pace back")
            S.trial = nil
        else
            f, S.why = S.trial.factor, "a trial (weather_pace_step trial) for " .. math.ceil(S.trial.untilT - now) .. " s more"
        end
    end
    if not canWrite() then f = 1 end
    S.target = clamp(f, MIN_F, MAX_F)
    -- lightning: a fire that breaks out while it rains (most likely a strike; the game's own thunder sets fires in
    -- "Difficult" weather, and so does the weather plugin's thunderstorm)
    for i = #S.strikes, 1, -1 do if now >= S.strikes[i].untilT then table.remove(S.strikes, i) end end
    local wet = sky and (sky.raining >= num(setting("RAIN_AT", 0.45)) or sky.thunderstorm) or (S.cal and (S.cal.kind == "thunder" or S.cal.kind == "hail"))
    if setting("LIGHTNING", true) and canWrite() and wet then
        if now >= (S.nextFireScan or 0) then pcall(lookForFires, meName, now) end
    elseif not wet then
        S.fires, S.firesPrimed = {}, false
    end
    -- people this plugin held who were not met in the last whole sweep (gone, moved away, another map)
    if S.staleCheck and not S.sweep then
        S.staleCheck = false
        local stale, n = {}, 0
        for uid, m in pairs(S.held) do if m.seen ~= S.lastCompleteSweep then stale[uid] = m; n = n + 1 end end
        if n > 0 then
            for _, u in ipairs(FindAllOf("VAMP_DefaultUnit_C") or {}) do
                pcall(function() if u:IsValid() then local uid = u.UniqueID; local m = stale[uid]; if m then release(u, uid, m) end end end)
            end
            for uid in pairs(stale) do S.held[uid] = nil end
            S.staleDropped = (S.staleDropped or 0) + n
        end
    end
end

-- ---------------------------------------------------------------- commands
local function countHeld() local n = 0; for _ in pairs(S.held) do n = n + 1 end; return n end
local function skyText(s)
    if not s then return "unreadable" end
    return string.format("rain %.2f (target %.2f), snow %.2f, lying snow %.2f, fog %.2f, cloud %.2f, wind %.2f, thunderstorm %s",
        s.raining, s.targetRaining, s.snowing, s.snowLevel, s.fogLevel, s.cloudiness, s.wind, tostring(s.thunderstorm))
end
local function cmdStatus()
    local st = S.stats
    local out = {
        enabled = setting("ENABLED", true), proven = PROVEN, writesAllowed = canWrite(),
        weather = skyText(S.sky), mode = S.mode or "normal", why = S.why or "not looked yet",
        calamity = S.cal and (S.cal.kind .. " at pace " .. S.cal.pace .. ": the weather plugin paces those not at work, this plugin those at work") or "none",
        targetPace = S.target, pace = math.floor(S.cur * 1000 + 0.5) / 1000, paceGiven = S.applied,
        heldNow = countHeld(), sweeping = S.sweep ~= nil, lastSweep = S.lastSweep,
        writes = st.writes, restores = st.restores, handovers = st.handovers, staleDropped = S.staleDropped or 0,
        costMsPerFrameAverage = st.frames > 0 and math.floor(st.frameMs / st.frames * 10000 + 0.5) / 10000 or 0,
        costMsPerSweepingFrame = st.sweepFrames > 0 and math.floor(st.sweepMs / st.sweepFrames * 10000 + 0.5) / 10000 or 0,
        frames = st.frames, sweepFrames = st.sweepFrames, sweeps = st.sweeps,
        lightning = {}, trial = S.trial and string.format("pace %.2f for %d s more", S.trial.factor, math.ceil(S.trial.untilT - os.clock())) or "none",
        usualSpeed = S.ref, problems = S.visitError or S.calError or "none",
        roadRule = PROVEN.road ~= true and "not in use: PROVEN.road is false (the step \"road\" has not passed in play); lying snow slows everyone"
            or (setting("SNOW_OFF_ROADS", false) ~= true and "off (the setting SNOW_OFF_ROADS)")
            or (S.road and ("on: people on a road walk at pace " .. tostring(S.road)) or "on, but lying snow alone is not what slows the village now"),
        roadBytes = S.roadBytes and ("registered at " .. tostring(S.roadBytes)) or "not registered",
        test = S.test and { name = S.test.name, uid = S.test.uid, wrote = S.test.wrote, note = S.test.note, asf = S.test.asfResult } or "none",
        frameService = (D() and D().frameReady and D().frameReady()) and "running" or "not ready",
        frameError = S.frameError,
    }
    -- the platform's own measure of this plugin's frame handler (calls and milliseconds since it was registered)
    pcall(function()
        local h = Bridge.G.core.frame["plugin:weather_pace"]
        if h and h.calls > 0 then out.coreFrameMsAverage = math.floor(h.ms / h.calls * 10000 + 0.5) / 10000; out.coreFrameCalls = h.calls end
    end)
    for _, s in ipairs(S.strikes) do out.lightning[#out.lightning + 1] = s.what .. ", " .. math.max(0, math.ceil(s.untilT - os.clock())) .. " s more" end
    if #out.lightning == 0 then out.lightning = setting("LIGHTNING", true) and "no fire in the rain just now" or "off" end
    return out
end

-- Every villager looked at now, in one go; nothing is written. What this plugin would do with the weather as it is.
local function cmdDry(args)
    local t0 = os.clock()
    local me = Bridge.playerPawn and Bridge.playerPawn(true) or nil
    if not valid(me) then return { ok = false, error = "no game" } end
    local meName = me:GetFullName()
    local sky = readSky()
    local okc, cal = pcall(calamityNow)
    cal = okc and cal or nil
    local f, mode, why = judge(sky, cal)
    if args.factor then f, why = clamp(args.factor, MIN_F, MAX_F), "the factor asked for" end
    local unitClass = find(UNIT_CLASS)
    local c = { people = 0, wouldChange = 0, atWork = 0, notAtWork = 0, workshop_expertise = 0, animal_handling = 0, weather = 0, leftAlone = 0, heldNow = countHeld() }
    local speeds = {}
    local ctx = { needPath = true }
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        pcall(function()
            if not (r:IsValid() and valid(r.ownerPawn) and r.ownerPawn:GetFullName() == meName) then return end
            local wf = r.workerFamilies
            for i = 1, #wf do
                local members = wf[i].familyMembers
                for j = 1, #members do
                    pcall(function()
                        local u = members[j]
                        if not (valid(u) and isA(u, unitClass)) or u.dead == true then return end
                        c.people = c.people + 1
                        local s = string.format("%.4f", num(u.Speed))
                        speeds[s] = (speeds[s] or 0) + 1
                        local who = foreignHold(u, u.UniqueID, ctx)
                        if who then c[who] = c[who] + 1; return end
                        local role, arole = math.floor(num(u.currentUnitRole)), math.floor(num(u.assignedUnitRole))
                        local tasks = u.Tasks
                        local task = #tasks > 0 and math.floor(num(tasks[1].Type)) or 0
                        if role > 3 or arole == 4 or arole == 5 or SKIP_TASKS[task] or SKIP_STANCE[math.floor(num(u.locomotionStance))] then c.leftAlone = c.leftAlone + 1; return end
                        if WORK_TASKS[task] then c.atWork = c.atWork + 1 else c.notAtWork = c.notAtWork + 1 end
                        if math.abs(f - 1) > EPS and not (cal and not WORK_TASKS[task]) and (setting("AT_WORK", true) ~= false or not WORK_TASKS[task]) then c.wouldChange = c.wouldChange + 1 end
                    end)
                end
            end
        end)
    end
    return { ok = true, weather = skyText(sky), mode = mode, why = why, pace = f, calamity = cal and cal.kind or "none",
        counts = c, speeds = speeds, writesAllowed = canWrite(),
        note = canWrite() and "the village eases to this pace over EASE_SECONDS" or "PROVEN.pace is false: nothing is written outside the test steps",
        readMs = math.floor((os.clock() - t0) * 1000 + 0.5) }
end

-- the test steps: ONE new kind of call per request; without go = true a step only says what it would do
local STEPS = {
    { "read", "reads only: the weather, the weather plugin's calamity, what pace that asks for and why (also: weather_pace_dry)" },
    { "pick", "reads only: picks one villager to test, the nearest one walking to the camera (or { name = \"...\" }); nothing is written" },
    { "one", "WRITE (go): the picked villager's Speed set to the game's own x { factor = 1.3 }; watched every half second for 12 s (step look)" },
    { "look", "reads only: the picked villager now and the samples taken since step one: does Speed hold, does the walk cycle follow" },
    { "back", "WRITE (go): the picked villager's Speed put back to the game's own (only if it still shows the written value)" },
    { "trial", "WRITE (go): every villager at { factor = 1.3 } for { seconds = 60 } through the plugin's own sweeps, then back to the weather (normal while PROVEN.pace is false)" },
    { "asf", "WRITE (go), optional: the picked villager's animSpeedFac set to { value = 1.25 } once and read every frame for 3 s, then put back: does the game keep it? (the field that speeds feet and walk cycle together)" },
    { "restore", "WRITE (go): every person this plugin holds gets the game's own pace back now (the emergency stop; switching the plugin off does the same)" },
    { "road", "reads only (go), a NEW KIND of read, never run: makes two hidden bytes of the unit readable (UE4SS RegisterCustomProperty: \"on a road now\" and the level of detail) and reads them with Speed, realSpeed and the first task for up to three walkers: { names = { \"...\" } }, or the three walking nearest the camera. Nothing is written to the game" },
}
-- for the step "road": up to `most` of the player's people, the named ones or else those walking nearest the camera.
-- Reads of kinds the step "pick" makes already.
local function roadWalkers(meName, cx, cy, names, most)
    local unitClass = find(UNIT_CLASS)
    local want = nil
    if type(names) == "table" and #names > 0 then
        want = {}
        for _, n in ipairs(names) do want[tostring(n):lower()] = true end
    end
    local found = {}
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        pcall(function()
            if not (r:IsValid() and valid(r.ownerPawn) and r.ownerPawn:GetFullName() == meName) then return end
            local wf = r.workerFamilies
            for i = 1, #wf do
                local members = wf[i].familyMembers
                for j = 1, #members do
                    pcall(function()
                        local u = members[j]
                        if not (valid(u) and isA(u, unitClass)) or u.dead == true then return end
                        local name = ""; pcall(function() name = u.DisplayName:ToString() end)
                        local d = 0
                        if want then
                            if not want[name:lower()] then return end
                        elseif num(u.velo) < 1 then return end            -- walking now
                        local p = u.realPos
                        local x, y = p.X, p.Y
                        if cx then d = (x - cx) ^ 2 + (y - cy) ^ 2 end
                        found[#found + 1] = { u = u, name = name, d = d }
                    end)
                end
            end
        end)
    end
    table.sort(found, function(a, b) return a.d < b.d end)
    while #found > most do found[#found] = nil end
    return found
end
local function cmdStep(args)
    local step = tostring(args.step or "list")
    local go = args.go == true
    if step == "list" then
        local list = {}
        for i, s in ipairs(STEPS) do list[#list + 1] = i .. ". " .. s[1] .. ": " .. s[2] .. (S.steps[s[1]] and (" [tried " .. S.steps[s[1]].at .. ": " .. tostring(S.steps[s[1]].result) .. "]") or "") end
        return { ok = true, steps = list, proven = PROVEN, note = "one step per request; without go = true a step only says what it would do" }
    end
    local function record(ok, result)
        S.steps[step] = { ok = ok, result = type(result) == "table" and "see the answer" or result, at = os.date("%H:%M:%S") }
        Bridge.log("weather_pace step " .. step .. ": " .. tostring(ok))
        return { ok = ok, step = step, result = result }
    end
    if step == "read" then
        local sky = readSky()
        local okc, cal = pcall(calamityNow)
        local f, mode, why = judge(sky, okc and cal or nil)
        return record(sky ~= nil, { weather = skyText(sky), calamity = okc and cal or (okc and "none" or tostring(cal)), mode = mode, why = why, pace = f,
            service = (D() and D().has and D().has("weather.calamityNow")) and "weather.calamityNow" or "none (the weather plugin's records are read)" })
    elseif step == "pick" then
        if S.test and (S.test.wrote or S.test.asf) then return { ok = false, error = "the last test villager still has a written value: step back first (or wait for the asf probe)" } end
        local me = Bridge.playerPawn and Bridge.playerPawn(true) or nil
        if not valid(me) then return { ok = false, error = "no game" } end
        local meName = me:GetFullName()
        local cx, cy
        pcall(function() local l = me:K2_GetActorLocation(); cx, cy = l.X, l.Y end)
        local want = args.name and tostring(args.name):lower() or nil
        local unitClass = find(UNIT_CLASS)
        local best, bestD = nil, nil
        local ctx = { needPath = true }
        for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
            pcall(function()
                if not (r:IsValid() and valid(r.ownerPawn) and r.ownerPawn:GetFullName() == meName) then return end
                local wf = r.workerFamilies
                for i = 1, #wf do
                    local members = wf[i].familyMembers
                    for j = 1, #members do
                        pcall(function()
                            local u = members[j]
                            if not (valid(u) and isA(u, unitClass)) or u.dead == true then return end
                            local uid = u.UniqueID
                            if S.held[uid] or foreignHold(u, uid, ctx) then return end
                            local role, arole = math.floor(num(u.currentUnitRole)), math.floor(num(u.assignedUnitRole))
                            local tasks = u.Tasks
                            local task = #tasks > 0 and math.floor(num(tasks[1].Type)) or 0
                            if role > 3 or arole == 4 or arole == 5 or SKIP_TASKS[task] or SKIP_STANCE[math.floor(num(u.locomotionStance))] then return end
                            if not sane(u.Speed) then return end
                            local name = ""; pcall(function() name = u.DisplayName:ToString() end)
                            local d
                            if want then
                                if name:lower() ~= want then return end
                                d = 0
                            else
                                if num(u.velo) < 1 then return end                -- walking now
                                local p = u.realPos
                                local x, y = p.X, p.Y
                                d = cx and ((x - cx) ^ 2 + (y - cy) ^ 2) or 0
                            end
                            if not bestD or d < bestD then best, bestD = { uid = uid, path = pathOf(u), name = name, task = task, speed = u.Speed }, d end
                        end)
                    end
                end
            end)
        end
        if not best then return record(false, want and ("nobody of yours is called " .. tostring(args.name) .. " (or they are held by another feature)") or "nobody of yours is walking just now") end
        S.test ={ uid = best.uid, path = best.path, name = best.name }
        return record(true, string.format("%s (task %d, Speed %.3f)%s", best.name, best.task, best.speed, (not want and cx) and string.format(", %d m from the camera", math.floor(math.sqrt(bestD) / 100 + 0.5)) or ""))
    elseif step == "one" or step == "back" or step == "look" or step == "asf" then
        local t = S.test
        if not t then return { ok = false, error = "no test villager: step pick first" } end
        local u = testUnit()
        if not u then return { ok = false, error = "the test villager " .. tostring(t.name) .. " cannot be found any more: step pick again" } end
        local who, fm = foreignHold(u, t.uid, { needPath = true })
        if step == "look" then
            if who and t.wrote then
                handover({ base = t.base, wrote = t.wrote }, fm)
                t.wrote, t.watch = nil, nil
                t.note = who .. " took the test villager; its memory was given the game's own pace"
            end
            local s = sampleOf(u)
            local verdict = "nothing written"
            if t.wrote then
                verdict = math.abs(num(s.speed) - t.wrote) <= EPS and "Speed still holds the written value" or string.format("Speed is %.3f now: the game (or another feature) changed it", num(s.speed))
            end
            return { ok = true, name = t.name, now = fmtSample(0, s), verdict = verdict, heldBy = who or "nobody else",
                samples = t.watch and t.watch.samples or t.samples or {}, note = t.note,
                reading = "ground = Speed x fac when walking; walk-cycle = clip x fac. If ground rose with Speed but walk-cycle did not, the feet slide by that much" }
        end
        if who then return { ok = false, error = "the test villager is held by " .. who .. " now: step pick again" } end
        if step == "one" then
            local fct = clamp(args.factor or 1.3, MIN_F, MAX_F)
            local cur = u.Speed
            if not sane(cur) then return { ok = false, error = "Speed reads " .. tostring(cur) } end
            local base = (t.wrote and math.abs(cur - t.wrote) <= EPS) and t.base or cur
            if not go then return { ok = true, would = string.format("set %s's Speed %.3f -> %.3f (x %.2f) and watch for 12 s", t.name, base, base * fct, fct) } end
            Bridge.log(string.format("weather_pace step one: %s Speed %.3f -> %.3f", t.name, base, base * fct))
            local before = sampleOf(u)
            u.Speed = base * fct
            t.base, t.wrote = base, base * fct
            t.samples = { fmtSample(0, before) .. " (before)" }
            t.watch = { t0 = os.clock(), nextAt = os.clock() + 0.5, samples = t.samples, max = 25 }
            return record(true, string.format("%s now walks at %.3f (was %.3f); step look in a few seconds", t.name, base * fct, base))
        elseif step == "back" then
            if not t.wrote then return { ok = false, error = "nothing written on the test villager" } end
            local cur = u.Speed
            local ours = type(cur) == "number" and math.abs(cur - t.wrote) <= EPS
            if not go then return { ok = true, would = ours and string.format("put %s's Speed %.3f back to %.3f", t.name, cur, t.base) or string.format("nothing: Speed is %.3f, not the written %.3f (the game changed it; it is left as it is)", num(cur), t.wrote) } end
            if ours then u.Speed = t.base end
            local was = t.wrote
            t.wrote, t.watch = nil, nil
            return record(true, ours and string.format("%s's Speed back to %.3f", t.name, t.base) or string.format("left as it is: Speed %.3f was not the written %.3f", num(cur), was))
        else -- asf
            local value = clamp(args.value or 1.25, 0.5, 2)
            local was = tonumber(u.animSpeedFac)
            if not go then return { ok = true, would = string.format("set %s's animSpeedFac %.3f -> %.3f once, read it every frame for 3 s, then put %.3f back if it still shows %.3f", t.name, num(was), value, num(was), value) } end
            if t.asf then return { ok = false, error = "the probe is still running" } end
            Bridge.log(string.format("weather_pace step asf: %s animSpeedFac %.3f -> %.3f", t.name, num(was), value))
            u.animSpeedFac = value
            t.asf = { value = value, was = was, t0 = os.clock(), seconds = 3, frames = 0, kept = 0 }
            t.asfResult = nil
            return record(true, "written; in 4 s weather_pace_status (test.asf) says whether the game kept it")
        end
    elseif step == "trial" then
        local fct = clamp(args.factor or 1.3, MIN_F, MAX_F)
        local secs = clamp(args.seconds or 60, 10, 600)
        if not go then return { ok = true, would = string.format("every villager at x %.2f for %d s (eased in over EASE_SECONDS), then back to the weather's pace and put back", fct, secs) } end
        Bridge.log(string.format("weather_pace step trial: x %.2f for %d s", fct, secs))
        S.trial = { factor = fct, untilT = os.clock() + secs }
        S.target = fct
        return record(true, string.format("trial on: x %.2f for %d s; weather_pace_status shows the writes and the cost", fct, secs))
    elseif step == "restore" then
        if not go then return { ok = true, would = "put back the game's own pace of the " .. countHeld() .. " people this plugin holds" } end
        S.trial = nil
        S.target, S.cur, S.applied = 1, 1, 1
        local n = restoreAll("the restore step")
        return record(true, n .. " people given their own pace back")
    elseif step == "road" then
        -- READ ONLY, and the one place where the two hidden bytes are registered. UNTESTED LIVE: this step is the
        -- test PROVEN.road waits for. What it should show (knowledge/game/inside-walking-speed.md): a walker on a
        -- road reads the on-road byte 1, a walker in a field 0; the level-of-detail byte is below 3 with the camera
        -- close and 3 or more from far away; realSpeed equals Speed on and off a road (0.8 x Speed for a handcart
        -- pusher off a road).
        local plan = "make two hidden bytes of the unit class readable (UE4SS RegisterCustomProperty on " .. UNIT_CLASS .. ": byte " .. string.format("0x%X", ROAD.ON_AT)
            .. " \"on a road now\", byte " .. string.format("0x%X", ROAD.LOD_AT) .. " level of detail; " .. ROAD.BUILD .. " only), then read them with Speed, realSpeed and the first task's type"
            .. " for up to three walkers ({ names = { \"...\" } }, or the three walking nearest the camera). Nothing is written to the game"
        if not go then return { ok = true, would = plan, registered = S.roadBytes or "not yet", note = "a NEW KIND of read, never run: warn the player first, and run it watched" } end
        local me = Bridge.playerPawn and Bridge.playerPawn(true) or nil
        if not valid(me) then return { ok = false, error = "no game" } end
        local cx, cy
        pcall(function() local l = me:K2_GetActorLocation(); cx, cy = l.X, l.Y end)
        local names = type(args.names) == "table" and args.names or (args.name and { args.name } or nil)
        local who = roadWalkers(me:GetFullName(), cx, cy, names, 3)
        if #who == 0 then return record(false, (names and "nobody of yours has one of these names" or "nobody of yours is walking just now") .. " (nothing was registered or read)") end
        Bridge.log("weather_pace step road: " .. (S.roadBytes and "the two bytes were registered at " .. tostring(S.roadBytes) or "about to RegisterCustomProperty twice on " .. UNIT_CLASS))
        local okc, okr, whyNot = pcall(registerRoadBytes)
        if not (okc and okr) then return record(false, tostring(okc and whyNot or okr) .. " (nothing was read)") end
        Bridge.log("weather_pace step road: registered; reading " .. #who .. " walker(s)")
        local rows = {}
        for _, k in ipairs(who) do
            local on, lod = roadBytesOf(k.u)
            local sp, rs, task = nil, nil, nil
            pcall(function()
                local tasks = k.u.Tasks
                sp, rs, task = k.u.Speed, k.u.realSpeed, #tasks > 0 and math.floor(num(tasks[1].Type)) or 0
            end)
            local ans = roadAnswer(on, lod)
            rows[#rows + 1] = string.format("%s: on-road byte %s, level-of-detail byte %s -> %s; Speed %s, realSpeed %s, first task %s%s", k.name, tostring(on), tostring(lod),
                ans == true and "ON a road" or ans == false and "OFF the road" or "unknown (the byte is not being kept for this walker, or is neither 0 nor 1)",
                type(sp) == "number" and string.format("%.3f", sp) or tostring(sp), type(rs) == "number" and string.format("%.3f", rs) or tostring(rs), tostring(task),
                cx and string.format(", %d m from the camera", math.floor(math.sqrt(k.d) / 100 + 0.5)) or "")
        end
        return record(true, { walkers = rows, registeredAt = S.roadBytes,
            reading = "expected: byte 1 on a road and 0 in a field, the level-of-detail byte below 3 with the camera close; realSpeed = Speed on and off a road. "
                .. "Only when that holds, and the game ran on, may PROVEN.road be set to true in plugins/weather_pace/plugin.lua" })
    end
    return { ok = false, error = "unknown step; try { step = 'list' }" }
end

-- ---------------------------------------------------------------- the plugin
-- (the desk tests of tools\testkit: the rules, and the two places a test may set: PROVEN.road and the road answer)
if Bridge.TESTKIT then
    S.kit = { PROVEN = PROVEN, ROAD = ROAD, judge = judge, visit = visit, apply = apply, release = release, ownSpeed = ownSpeed, tick = tick, frame = frame,
        onRoad = onRoad, roadAnswer = roadAnswer, setOnRoad = function(fn) onRoadNow = fn or onRoad end }
end
local PLUGIN = {
    name = "weather_pace",
    title = "Weather and pace",
    version = "0.2.0",
    api = "1",
    about = "People hurry through rain and storms and walk slowly through heavy snow and thick fog.",
    author = "Domesday",

    settings = {
        ENABLED = { type = "bool", default = true, text = "People change their pace with the weather. Off: everyone walks at the game's own pace again at once." },
        RAIN_PACE = { type = "number", default = 1.2, min = 1, max = 1.33, text = "Pace in rain, as a multiple of the game's own walking pace (1.2: a fifth faster). No pace goes above 1.33: faster than that, feet visibly slide." },
        STORM_PACE = { type = "number", default = 1.33, min = 1, max = 1.33, text = "Pace in a storm (very heavy rain, or rain with thunder)." },
        SNOW_PACE = { type = "number", default = 0.75, min = 0.5, max = 1, text = "Pace in heavy snow (0.75: a quarter slower)." },
        FOG_PACE = { type = "number", default = 0.85, min = 0.5, max = 1, text = "Pace in thick fog. Snow or fog wins over rain: nobody hurries through a blizzard." },
        RAIN_AT = { type = "number", default = 0.45, min = 0.1, max = 1, text = "Rain this hard or harder counts as rain (the game's rain strength, 0 to 1: a shower is about 0.2 to 0.4, steady rain 0.5 to 0.7)." },
        STORM_AT = { type = "number", default = 0.8, min = 0.3, max = 1, text = "Rain this hard or harder counts as a storm (about 0.8 to 1 in play). Rain with the game's thunder counts as a storm as soon as it counts as rain." },
        HEAVY_SNOW_AT = { type = "number", default = 0.6, min = 0.1, max = 1, text = "Falling snow this heavy or heavier counts as heavy snow (the same 0 to 1 scale as rain)." },
        DEEP_SNOW_AT = { type = "number", default = 0, min = 0, max = 1, text = "Snow lying this deep or deeper also slows people, even when none is falling (0 to 1; 0: only falling snow counts)." },
        HEAVY_FOG_AT = { type = "number", default = 0.35, min = 0.05, max = 1, text = "Fog this thick or thicker counts as thick fog (the game's fog level, 0 to 1). The game itself keeps it at 0, so this is mostly the storm gloom of the Weather mod." },
        HYSTERESIS = { type = "number", default = 0.05, min = 0, max = 0.3, text = "Once a kind of weather counts, it keeps counting until it falls this far below its threshold (stops the pace flickering)." },
        EASE_SECONDS = { type = "number", default = 20, min = 1, max = 300, text = "Seconds of real time the village takes to change pace by 0.3 (from normal to a storm's pace, or back)." },
        AT_WORK = { type = "bool", default = true, text = "The weather's pace also holds for people on work errands (carrying, fetching, going to the fields). Off: only for people with no work task." },
        LIGHTNING = { type = "bool", default = true, text = "When a fire breaks out in one of your buildings while it rains (most likely lightning), people near it hurry for a while." },
        LIGHTNING_PACE = { type = "number", default = 1.2, min = 1, max = 1.33, text = "Extra pace for people near such a fire (on top of the rain's pace; the total never goes above 1.33)." },
        LIGHTNING_RADIUS_M = { type = "number", default = 40, min = 5, max = 200, text = "People within this many metres of the fire hurry." },
        LIGHTNING_SECONDS = { type = "number", default = 25, min = 3, max = 300, text = "Seconds of real time they keep hurrying." },
        PEOPLE_PER_FRAME = { type = "number", default = 6, min = 1, max = 60, text = "How many people are given their pace in each frame while the weather changes it. More: a change reaches everyone sooner, at a small cost in frame rate." },
    },

    start = function(api)
        API = api
        -- (dead while PROVEN.road is false: the automatic use of the road bytes waits for the step "road")
        if PROVEN.road == true then pcall(registerRoadBytes) end
        api.every(3, function() tick() end, "tick")
        local Dm = D()
        if Dm and Dm.onFrame then
            -- owner "plugin:weather_pace": the loader's Domesday.off removes it when the plugin stops
            Dm.onFrame("plugin:" .. api.name, frame)
        end
        api.command("status", cmdStatus)
        api.command("dry", cmdDry)
        api.command("step", cmdStep)
        -- who this plugin holds now (UniqueID -> true), for other features that want to stay clear
        api.provide("weather_pace.holds", function() local t = {}; for uid in pairs(S.held) do t[uid] = true end; return t end)
        -- the village's pace now and why: { pace, target, mode, why }
        api.provide("weather_pace.now", function() return { pace = S.applied, target = S.target, mode = S.mode or "normal", why = S.why or "" } end)
    end,

    -- switched off, reloaded, or a setting changed: everyone gets the game's own pace back (a restart takes them up
    -- again within a sweep)
    stop = function(api)
        S.trial = nil
        pcall(restoreAll, "the plugin stopped")
        S.sweep = nil
    end,
}
-- "Lying snow slows only people who are off a road": the setting is read everywhere above (off unless set), but it is
-- listed for the player only once PROVEN.road is true, so that no switch that does nothing shows in the settings.
if PROVEN.road == true then
    PLUGIN.settings.SNOW_OFF_ROADS = { type = "bool", default = false, text = "Snow lying on the ground slows only people who are off a road; on a road they walk at their usual pace. Needs \"Snow lying this deep\" above 0." }
end
return PLUGIN
