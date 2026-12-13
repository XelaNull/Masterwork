-- Herd regrowth: a Domesday plugin (the user, 2026-12-06: "make the rate at which a Small Game herd replenishes depend
-- directly on how many animals it has ... like a real population").
--
-- What the game does (read in the live game, v0.8.117, 2026-12-06):
--   * A herd of hares is a squad of type Wildlife (5) whose units are VAMP_Hare_C (role 20). FSquad.maxSize is the full
--     herd (16-18 normal, 26-28 rich). FSquad.babyTime (int) is the herd's breeding counter: 0 on every full herd seen,
--     6 on a herd below full (Mistlitz, 2026-12-05). It is not in FSavedSquad, so a load starts it again.
--   * The threshold it is compared with is per resource-node TYPE, not per herd: the game's settings object
--     Default__ResourceSettings.ResourceNodeData[i].Properties.BreedingThreshold. SmallGame (ENodeType 10): 30.
--     Deer (4): 162. Every other type: 0. (The same rows hold the herd sizes: SmallGame 16-18, rich 26-28.)
--   * Inferred, NOT yet seen step by step: a herd below full adds to babyTime as time passes and gets one new hare when
--     babyTime reaches the threshold, which then starts again. This plugin's watcher checks exactly that (status:
--     `model`), and measures the game's own pace by herd size, before any write is allowed.
--   * GetSquad hands back a COPY of the squad: babyTime cannot be written per herd (no setter; native memory).
--
-- The lever (the only one found): the SmallGame BreedingThreshold on the settings object. One number for all herds of
-- hares. It is a plain int on a default object that the game's own breeding code reads; writing it adds no animal and
-- calls nothing: the game itself still decides and makes each birth. It is not saved; a restart of the game resets it.
-- Per-herd pace from one shared number: each look sets the threshold to the smallest per-herd target among the herds
-- below full, but never at or below what any herd that is not yet due will reach before the next look (so no herd gives
-- birth before its own target). A herd that is due while another herd's counter is higher waits (shown as `held`).
--
-- The rule (logistic): births per game day = STRENGTH x the game's own pace x 4 (n/K)(1 - n/K), n hares of K full.
--   So a half-full herd regrows at STRENGTH times the game's pace; a nearly empty or nearly full one much slower.
--   Per herd: target threshold T = game threshold / (STRENGTH x 4 (n/K)(1 - n/K)), kept within MIN_T .. MAX_T.
--
-- Writes: only the one above, only when PROVEN.threshold is true AND the watcher's model holds AND ENABLED. The first
-- test is the command herd_growth_test { value = N, go = true } (without go it only says what it would do), undone by
-- herd_growth_restore. On stop, or ENABLED off, the game's own value is put back.
-- NEVER used here: SpawnLivestock, breedAnimal, spawnManorServantsInside, the cheat manager, LoadAsset, hooks.

local PROVEN = {
    threshold = false,   -- set true only after herd_growth_test has shown, with the user told, that the game obeys it
}

local SQUAD_WILDLIFE = 5          -- ESquadType::Wildlife
local NODE_SMALLGAME = 10         -- ENodeType::SmallGame
local HARE_CLASS = "VAMP_Hare_C"
local SETTINGS_PATH = "/Script/ManorLords.Default__ResourceSettings"
local K = {
    SCAN_EVERY_TICKS = 20,   -- look for herds every this many ticks (a tick is 3 s; a scan costs about 10 ms)
    SQUAD_ID_SCAN = 1500,    -- squad ids examined (stewardship has seen up to 342)
    MIN_T = 3,               -- never set the threshold below this
    MAX_T = 3000,            -- nor above this
    MIN_SHAPE = 0.05,        -- the logistic shape never counts as less than this (a herd of 1 still regrows, slowly)
    MAX_GAP_DAYS = 5,        -- two looks further apart than this (a load, a date change): start the herd's count again
    MIN_STEP_DAYS = 0.5,     -- game days of watching below full before a herd's counter pace counts as measured
    MODEL_BIRTHS = 3,        -- births seen at the threshold before the model counts as holding
    BIRTH_LOG = 40,          -- births remembered
    SAVE_EVERY_TICKS = 20,
}

Bridge.G.herd_growth = Bridge.G.herd_growth or {}
local S = Bridge.G.herd_growth          -- kept across plugin reloads within one game run
S.tickNo = S.tickNo or 0
S.known = S.known or {}                 -- squad id -> true (this level)
S.maxId = S.maxId or 0
-- S.original: the game's own threshold, first read in this game run. The settings object keeps our value across plugin
-- reloads and save loads, so once known it is never read again as the original.

local API = nil
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function num(v) local n = tonumber(v); if not n or n ~= n then return 0 end return n end
local function round(v) return math.floor(v + 0.5) end
local function r3(v) return math.floor(v * 1000 + 0.5) / 1000 end
local function setting(k, d) local v = API and API.settings and API.settings[k]; if v == nil then return d end return v end

-- ---------------------------------------------------------------- game reads
local function find(cacheKey, className)
    local o = S[cacheKey]
    if valid(o) then return o end
    S[cacheKey] = nil
    local ok, f = pcall(FindFirstOf, className)
    if ok and valid(f) then S[cacheKey] = f; return f end
    return nil
end
local function squads() return find("sc", "SquadComponent") end
local function clock()
    local tc = find("tc", "TemporalComponent")
    if not tc then return nil end
    local ok, t = pcall(function() return tc:getTotalDaysAndHours() end)
    if ok and type(t) == "number" and t == t then return t end
    return nil
end
local function meName()
    local p = Bridge.playerPawn and Bridge.playerPawn() or nil
    if not valid(p) then return nil end
    local ok, n = pcall(function() return p:GetFullName() end)
    return ok and n or nil
end

-- the SmallGame row of the game's resource settings; the struct is reached afresh each time (no struct kept)
local function smallGameRow()
    local ok, rs = pcall(StaticFindObject, SETTINGS_PATH)
    if not (ok and valid(rs)) then return nil, "the resource settings object was not found" end
    local row, err = nil, "no SmallGame row in ResourceNodeData"
    pcall(function()
        local arr = rs.ResourceNodeData
        for i = 1, #arr do
            if num(arr[i].Type) == NODE_SMALLGAME then row = arr[i]; return end
        end
    end)
    return row, row and nil or err
end
local function thresholdNow()
    local row = smallGameRow()
    if not row then return nil end
    local ok, v = pcall(function() return num(row.Properties.BreedingThreshold) end)
    return ok and v or nil
end
-- THE write (the only one): the SmallGame BreedingThreshold. Returns ok, what
local function writeThreshold(v)
    v = math.floor(v)
    local row, err = smallGameRow()
    if not row then return false, err end
    local before = thresholdNow()
    local ok, e = pcall(function() row.Properties.BreedingThreshold = v end)
    if not ok then return false, "write failed: " .. tostring(e) end
    local after = thresholdNow()
    S.lastWrite = { at = os.date("%H:%M:%S"), from = before, to = v, readBack = after }
    if after ~= v then return false, "written, but it reads back as " .. tostring(after) end
    return true, { from = before, to = v }
end
local function original()
    if S.original == nil then
        local v = thresholdNow()
        if v and v > 0 then S.original = v end
    end
    return S.original
end

-- one herd, copied into plain values
local function readHerd(sc, id, me)
    local h = { Value = id }
    if not sc:IsValidSquad(h) then return nil end
    local out = nil
    pcall(function()
        local s = sc:GetSquad(h)
        if num(s.squadType) ~= SQUAD_WILDLIFE then return end
        local maxSize = num(s.maxSize)
        if maxSize <= 0 then return end
        local r = { id = id, max = maxSize, n = num(sc:GetSquadUnitCount(h)), b = num(s.babyTime), hare = false }
        local arr = s.unitArr
        for k = 1, math.min(#arr, 3) do
            local u = arr[k]:get()
            if valid(u) then
                local okC, cn = pcall(function() return u:GetClass():GetFName():ToString() end)
                if okC and cn == HARE_CLASS then r.hare = true end
                break
            end
        end
        pcall(function()
            local reg = s.originRegion
            if valid(reg) then
                r.region = reg:GetFName():ToString()
                local own = reg.ownerPawn
                r.mine = (me ~= nil and valid(own) and own:GetFullName() == me) or nil
            end
        end)
        out = r
    end)
    return out
end

local function scan(sc)
    local known = {}
    local top = math.max(K.SQUAD_ID_SCAN, S.maxId + 500)
    for id = 1, top do
        local ok, v = pcall(function() return sc:IsValidSquad({ Value = id }) end)
        if ok and v == true then
            if id > S.maxId then S.maxId = id end
            pcall(function()
                local s = sc:GetSquad({ Value = id })
                if num(s.squadType) == SQUAD_WILDLIFE and num(s.maxSize) > 0 then known[id] = true end
            end)
        end
    end
    S.known = known
    S.scannedAt = S.tickNo
end

-- ---------------------------------------------------------------- the records (they follow the save)
local function data()
    local d = API.store.get()
    d.herds = d.herds or {}          -- ["h<id>"] = { id, region, mine, hare, max, n, b, t, G, births, taken, stepB, stepDays, stepReal, held }
    d.bySize = d.bySize or {}        -- ["<n>/<max>"] = { days, births }: the game's own pace (threshold at the game's value)
    d.birthLog = d.birthLog or {}    -- { t, id, from, to, bBefore, bAfter, G }
    d.model = d.model or { atThreshold = 0, notAtThreshold = 0 }
    return d
end

-- logistic shape 4 (n/K)(1 - n/K), never below MIN_SHAPE
local function shape(n, max)
    if max <= 0 then return 0 end
    local x = n / max
    return math.max(K.MIN_SHAPE, 4 * x * (1 - x))
end
local function targetT(n, max, G0)
    local str = math.max(0.05, num(setting("STRENGTH", 1)))
    local t = G0 / (str * shape(n, max))
    return math.max(K.MIN_T, math.min(K.MAX_T, round(t)))
end
-- the herd's counter pace (babyTime per game day), once measured
local function stepPerDay(r)
    if num(r.stepDays) >= K.MIN_STEP_DAYS and num(r.stepB) > 0 then return r.stepB / r.stepDays end
    return nil
end
local function modelHolds(d)
    return num(d.model.atThreshold) >= K.MODEL_BIRTHS and num(d.model.notAtThreshold) == 0
end

-- ---------------------------------------------------------------- the watcher: one look at every herd
local function observe(d, sc, t, G, G0)
    local me = meName()
    local now = os.clock()
    local seen = {}
    for id in pairs(S.known) do
        local h = readHerd(sc, id, me)
        if not h then S.rescan = true else
            local key = "h" .. id
            seen[key] = true
            local r = d.herds[key]
            if not r or r.max ~= h.max then
                r = { id = id, births = 0, taken = 0, stepB = 0, stepDays = 0, stepReal = 0 }
                d.herds[key] = r
            end
            r.region, r.mine, r.hare, r.max = h.region, h.mine, h.hare, h.max
            local dt = (r.t and t) and (t - r.t) or nil
            if dt and dt >= 0 and dt <= K.MAX_GAP_DAYS and r.n then
                local natural = G0 ~= nil and r.G == G0 and G == G0
                if h.n > r.n then
                    local born = h.n - r.n
                    r.births = r.births + born
                    r.lastBirth = r3(t)
                    -- the model: a birth comes when the counter has reached the threshold (it was within one look of it)
                    local stepNow = stepPerDay(r)
                    local near = r.G and r.b and (r.b >= r.G or (stepNow and r.b + stepNow * dt >= r.G))
                    if r.G and r.b then
                        if near and h.b < r.b then d.model.atThreshold = num(d.model.atThreshold) + 1
                        elseif stepNow then d.model.notAtThreshold = num(d.model.notAtThreshold) + 1 end
                    end
                    local log = d.birthLog
                    log[#log + 1] = { t = r3(t), id = id, from = r.n, to = h.n, bBefore = r.b, bAfter = h.b, G = r.G }
                    while #log > K.BIRTH_LOG do table.remove(log, 1) end
                    if natural and r.n < r.max then
                        local sk = r.n .. "/" .. r.max
                        local bs = d.bySize[sk] or { days = 0, births = 0 }
                        bs.births = bs.births + born
                        d.bySize[sk] = bs
                    end
                elseif h.n < r.n then
                    r.taken = r.taken + (r.n - h.n)
                end
                -- the counter's pace: only between two looks with no birth and no reset, both below full
                if h.n == r.n and r.n < r.max and h.b >= r.b and dt > 0 then
                    r.stepB = r.stepB + (h.b - r.b)
                    r.stepDays = r.stepDays + dt
                    if r.real then r.stepReal = r.stepReal + (now - r.real) end
                end
                if natural and r.n < r.max then
                    local sk = r.n .. "/" .. r.max
                    local bs = d.bySize[sk] or { days = 0, births = 0 }
                    bs.days = bs.days + dt
                    d.bySize[sk] = bs
                end
            end
            r.n, r.b, r.t, r.G, r.real = h.n, h.b, t, G, now
        end
    end
    for key, r in pairs(d.herds) do if not seen[key] then r.gone = true else r.gone = nil end end
end

-- ---------------------------------------------------------------- the rule: which threshold now
-- Returns the threshold to set (nil: leave the game's own value), and per herd its target and whether it is held.
local function decide(d, G0, tickDays)
    if not G0 then return nil, "the game's own threshold is not known" end
    local below, lo, minT = {}, 0, nil
    for _, r in pairs(d.herds) do
        if r.hare and not r.gone and r.n and r.n > 0 and r.n < r.max then below[#below + 1] = r end
    end
    if #below == 0 then return G0, "every herd of hares is full" end
    for _, r in ipairs(below) do
        local step = stepPerDay(r)
        if not step then return G0, "herd " .. r.id .. "'s counter pace is not measured yet" end
        r.target = targetT(r.n, r.max, G0)
        r.due = r.b + step * tickDays >= r.target
        if not minT or r.target < minT then minT = r.target end
    end
    -- never let a herd that is not due reach the threshold before the next look
    for _, r in ipairs(below) do
        if not r.due then
            local reach = math.floor(r.b + stepPerDay(r) * tickDays) + 1
            if reach > lo then lo = reach end
        end
    end
    local G = math.max(K.MIN_T, minT, lo)
    for _, r in ipairs(below) do r.held = (r.due and G > r.target) or nil end
    return math.min(K.MAX_T, G), nil
end

local function tick()
    S.tickNo = S.tickNo + 1
    local sc = squads()
    local t = clock()
    if not (sc and t) then return end
    if S.rescan or not S.scannedAt or S.tickNo - S.scannedAt >= K.SCAN_EVERY_TICKS or S.tickNo < S.scannedAt then
        S.rescan = nil
        scan(sc)
    end
    local G0 = original()
    local G = thresholdNow()
    local d = data()
    local t0 = os.clock()
    observe(d, sc, t, G, G0)
    -- game days per look, for the rule (a look every 3 s)
    if S.lastT and t > S.lastT and t - S.lastT < K.MAX_GAP_DAYS then S.tickDays = t - S.lastT end
    S.lastT = t

    local enabled = setting("ENABLED", true) ~= false
    local want, why = decide(d, G0, S.tickDays or 0.3)
    S.why = why
    if not enabled then want = G0; S.why = "switched off: the game's own pace" end
    S.want = want
    local allowed = PROVEN.threshold and modelHolds(d)
    if not allowed then
        S.writeState = PROVEN.threshold and "watching: the model has not held yet" or "watching only (writes not proven)"
        -- a test value left by herd_growth_test stays until herd_growth_restore; nothing else is written
    elseif want and G and want ~= G then
        local ok, what = writeThreshold(want)
        S.writeState = ok and ("threshold " .. tostring(G) .. " -> " .. tostring(want)) or ("write refused: " .. tostring(what))
        if not ok and API then API.log(S.writeState) end
    end
    S.tickMs = r3((os.clock() - t0) * 1000)
    if S.tickNo % K.SAVE_EVERY_TICKS == 0 then API.store.save() end
end

-- ---------------------------------------------------------------- commands
local function herdLine(r, G, G0)
    local step = stepPerDay(r)
    local out = {
        squad = r.id, region = r.region, yours = r.mine or false, hares = r.hare, count = r.n, full = r.max,
        babyTime = r.b, births = r.births, taken = r.taken, lastBirthDay = r.lastBirth, gone = r.gone,
        counterPerGameDay = step and r3(step) or "not measured (needs the herd below full for a while)",
    }
    if step and G and G > 0 then
        out.regrowthNow = r3(step / G) .. " hares a game day (threshold " .. G .. ")"
        if G0 then
            out.gamesOwnPace = r3(step / G0) .. " hares a game day (threshold " .. G0 .. ")"
            local T = targetT(num(r.n), r.max, G0)
            out.target = r3(step / T) .. " hares a game day (threshold " .. T .. ", shape " .. r3(shape(num(r.n), r.max)) .. ")"
        end
    elseif G0 and r.n and r.max then
        out.targetThreshold = targetT(num(r.n), r.max, G0)
    end
    out.held = r.held
    if num(r.n) >= num(r.max) then out.note = "full: the game does not breed a full herd" end
    return out
end

local function cmdStatus()
    local d = data()
    local G0, G = original(), thresholdNow()
    local herds = {}
    for _, r in pairs(d.herds) do herds[#herds + 1] = herdLine(r, G, G0) end
    table.sort(herds, function(a, b) return a.squad < b.squad end)
    local sizes = {}
    for k, v in pairs(d.bySize) do
        sizes[#sizes + 1] = { size = k, gameDays = r3(v.days), births = v.births,
            perGameDay = v.days > 0 and r3(v.births / v.days) or nil }
    end
    table.sort(sizes, function(a, b) return a.size < b.size end)
    return {
        ok = true, enabled = setting("ENABLED", true) ~= false, strength = setting("STRENGTH", 1),
        proven = PROVEN, model = { holds = modelHolds(d), birthsAtThreshold = d.model.atThreshold,
            birthsElsewhere = d.model.notAtThreshold, needs = K.MODEL_BIRTHS },
        threshold = { now = G, gamesOwn = G0, wouldSet = S.want, why = S.why, writes = S.writeState, lastWrite = S.lastWrite },
        herds = herds, gamesOwnPaceBySize = sizes, births = d.birthLog, tickMs = S.tickMs,
        gameDaysPerLook = S.tickDays and r3(S.tickDays) or nil,
    }
end

-- the first write test: set the SmallGame threshold once. Without go = true it only says what it would do.
local function cmdTest(args)
    local v = math.floor(num(args.value))
    if v < K.MIN_T or v > K.MAX_T then return { ok = false, error = "value must be " .. K.MIN_T .. " to " .. K.MAX_T } end
    local G0, G = original(), thresholdNow()
    local call = "StaticFindObject(\"" .. SETTINGS_PATH .. "\").ResourceNodeData[<the SmallGame row>].Properties.BreedingThreshold = " .. v
    if args.go ~= true then
        return { ok = true, would = call, now = G, gamesOwn = G0, note = "add go = true to write it; herd_growth_restore puts the game's own value back" }
    end
    local ok, what = writeThreshold(v)
    if API then API.log("test write: " .. call .. (ok and " (done)" or (" (" .. tostring(what) .. ")"))) end
    return { ok = ok, result = what, gamesOwn = G0 }
end
local function cmdRestore()
    local G0, G = original(), thresholdNow()
    if not G0 then return { ok = false, error = "the game's own value is not known" } end
    if G == G0 then return { ok = true, result = "already the game's own value " .. G0 } end
    local ok, what = writeThreshold(G0)
    return { ok = ok, result = what }
end

return {
    name = "herd_growth",
    title = "Herd regrowth",
    version = "0.1.0",
    api = "1",
    -- While PROVEN.threshold is false nothing is written, so the texts say it only watches.
    -- `about` must be ONE plain string literal: the loader reads it from the file's text while the mod is switched off
    -- (a `cond and A or B` gave no description at all). Once the write is proven, put the plain text back (it is
    -- already translated):
    --   "Herds of hares regrow at a pace that follows their size, like a real population: a half-full herd regrows fastest, a nearly empty one slowly, and the pace eases off as the herd nears full."
    about = "Herds of hares are to regrow at a pace that follows their size, like a real population: a half-full herd fastest, a nearly empty one slowly. Not active yet in this version: it only watches, and herds regrow at the game's own pace.",
    author = "Domesday",

    settings = {
        ENABLED = { type = "bool", default = true, text = PROVEN.threshold
            and "Let each herd of hares regrow at a pace that follows its size. Off: the game's own pace."
            or "Let each herd of hares regrow at a pace that follows its size (not active yet in this version: it only watches). Off: the game's own pace." },
        STRENGTH = { type = "number", default = 1, min = 0.25, max = 4, text = "How fast a half-full herd regrows, against the game's own pace (1 about the same, 2 about twice as fast; now and then a herd waits a little so that the others keep their pace). Emptier and fuller herds regrow slower than this." },
    },

    start = function(api)
        API = api
        S.known, S.scannedAt, S.lastT, S.tickDays = {}, nil, nil, nil
        api.every(3, tick)
        api.command("status", cmdStatus)
        api.command("test", cmdTest)
        api.command("restore", cmdRestore)
        api.on("day.jump", function() S.rescan = true; S.lastT = nil end)
        api.on("game.loaded", function() S.rescan = true; S.lastT = nil end)
    end,

    reloaded = function(api) S.rescan = true; S.lastT = nil end,

    stop = function(api)
        -- put the game's own value back if this plugin changed it
        local G0, G = S.original, thresholdNow()
        if G0 and G and G ~= G0 then pcall(writeThreshold, G0) end
    end,
}
