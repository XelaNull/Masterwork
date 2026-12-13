-- domesday_watch.lua: the platform's watchers (PLATFORM.md phase 4, begun 2026-12-01). Loaded by commands.lua after
-- the warehouse, and again whenever its text changes. State: Bridge.G.watch.
--
-- What the game does not record, caught as it happens and put on the bus (so the warehouse keeps it):
--   market   once a game day: what each of the player's stalls (food 91, firewood 92, goods 93) offers, and how far
--            the households live from each kind of stall. Found 2026-12-01: in 0.8 the market is bookkeeping only.
--            A stall's stock (and its distributedGoods list) sits at a fixed 10 of each good it offers, houses hold
--            next to nothing, and a day-long census found nobody walking to the market: goods go from the region's
--            stores straight into use. So there are no per-stall sales to catch; the region's daily "used" (in every
--            save, charted on the editor's Annals page) is the market's consumption.
--   census   for one game day, what the player's people are doing (their current task), a slice of them a pass:
--            does anyone walk to the market (task 15)? One "census.day" event, then it stops (watch_census starts one).
--   battles  idle until one of the player's squads is engaged. Then each pass reads the units of the engaged squads
--            and of the enemy squads they fight: a man who turns dead is a "battle.death" by name and side; deaths a
--            squad counts (deathTimes) that no name was caught for are counted too. "battle.begun" and "battle.ended".
-- Reads only, all of them already proven in the mod's features (BRIDGE_GUIDE.md), except two noted where they are:
-- the player's squad list (PlayerSquadUIOrder: plain numbers) and an enemy man's DisplayName (the same field as on
-- the player's own men). Each watcher runs from the core's 3-second pass, so the core measures it (watch_status).

local Wt = {}
local D = Bridge.Domesday
if not D then return Wt end
Bridge.G.watch = Bridge.G.watch or {}
local S = Bridge.G.watch
local valid = Bridge.valid
local function num(v) v = tonumber(v); return v or 0 end
local function log(t) if Bridge.log then Bridge.log("watch: " .. tostring(t)) end end
local function me() local p = Bridge.playerPawn and Bridge.playerPawn(true); return valid(p) and p or nil end
local function today() local c = D.view.calendar(); return c and c.daysTotal or nil end

-- budgets: what each watcher may cost a pass on average (ms), as measured by the core; watch_status says how it does
local BUDGET = { market = 0.5, census = 2.0, battles_idle = 0.3, battles_active = 6.0 }

-- ---------------------------------------------------------------- market: the stalls
local STALLS = { [91] = "food stall", [92] = "firewood stall", [93] = "goods stall" }
S.market = S.market or { stalls = {}, scanAt = 0 }
local M = S.market
local function stallScan()
    local p = me(); if not p then return end
    local meName = p:GetFullName()
    local found = {}
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        pcall(function()
            if not b:IsValid() then return end
            local t = math.floor(num(b.Data.bType))
            if not STALLS[t] then return end
            local own = b.ownerPawn
            if not (valid(own) and own:GetFullName() == meName) then return end
            if b.Data.constructed == false then return end
            local loc = b:K2_GetActorLocation()
            local id = t .. "@" .. math.floor(num(loc.X) / 100 + 0.5) .. "," .. math.floor(num(loc.Y) / 100 + 0.5)
            local old = M.stalls[id]
            found[id] = { obj = b, type = t, id = id, stock = old and old.stock or nil, out = old and old.out or {}, inn = old and old.inn or {} }
        end)
    end
    M.stalls, M.scanAt = found, os.clock()
end
local function stockOf(b)
    local s = {}
    local inv = b.Inventory
    for i = 1, #inv do
        local g = inv[i]
        local t, a = math.floor(num(g.Type)), math.floor(num(g.amt))     -- copied to plain numbers at once
        if t > 0 then s[t] = (s[t] or 0) + a end
    end
    return s
end
local function marketPass()
    if os.clock() - (M.scanAt or 0) > 30 or next(M.stalls) == nil and os.clock() - (M.scanAt or 0) > 10 then stallScan() end
    for id, st in pairs(M.stalls) do
        local ok, now = pcall(function() if not st.obj:IsValid() then return nil end return stockOf(st.obj) end)
        if ok and now then
            if st.stock then
                local seen = {}
                for g, a in pairs(now) do
                    seen[g] = true
                    local d = a - (st.stock[g] or 0)
                    if d < 0 then st.out[g] = (st.out[g] or 0) - d elseif d > 0 then st.inn[g] = (st.inn[g] or 0) + d end
                end
                for g, a in pairs(st.stock) do if not seen[g] and a > 0 then st.out[g] = (st.out[g] or 0) + a end end
            end
            st.stock = now
        elseif ok then M.stalls[id] = nil end
    end
end
-- how far the households live from the stalls (the census of 2026-12-01 found nobody walking to the market: in 0.8
-- the stalls hand goods to the houses, so a "shopping walk" is the home-to-stall distance). Straight lines, metres.
local function reach()
    local p = me(); if not p then return nil end
    local addr = p:GetAddress()
    local stalls = {}
    for _, st in pairs(M.stalls) do
        pcall(function() local l = st.obj:K2_GetActorLocation(); stalls[#stalls + 1] = { t = st.type, x = num(l.X), y = num(l.Y) } end)
    end
    if #stalls == 0 then return nil end
    local byType = {}
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        pcall(function()
            if not (r.ownerPawn:IsValid() and r.ownerPawn:GetAddress() == addr) then return end
            local wf = r.workerFamilies
            for i = 1, #wf do
                pcall(function()
                    local home = wf[i].familyHome
                    if not valid(home) then return end
                    local l = home:K2_GetActorLocation()
                    local hx, hy = num(l.X), num(l.Y)
                    local best = {}
                    for _, s in ipairs(stalls) do
                        local d = math.sqrt((s.x - hx) ^ 2 + (s.y - hy) ^ 2) / 100
                        if not best[s.t] or d < best[s.t] then best[s.t] = d end
                    end
                    for t, d in pairs(best) do
                        local e = byType[t] or { n = 0, sum = 0, max = 0 }
                        e.n, e.sum, e.max = e.n + 1, e.sum + d, math.max(e.max, d)
                        byType[t] = e
                    end
                end)
            end
        end)
    end
    local out = {}
    for t, e in pairs(byType) do out[STALLS[t]] = { families = e.n, averageM = math.floor(e.sum / e.n + 0.5), farthestM = math.floor(e.max + 0.5) } end
    return out
end
local function marketDay(cal)
    stallScan()
    marketPass()                      -- each stall's stock now (what it offers)
    local list, totOut, totIn = {}, {}, {}
    for id, st in pairs(M.stalls) do
        do
            list[#list + 1] = { id = id, type = st.type, offers = st.stock }
            for g, a in pairs(st.out) do totOut[g] = (totOut[g] or 0) + a end
            for g, a in pairs(st.inn) do totIn[g] = (totIn[g] or 0) + a end
        end
        st.out, st.inn = {}, {}
    end
    local okR, r = pcall(reach)
    M.lastDay = { day = cal and cal.daysTotal and cal.daysTotal - 1, stalls = #list, handedOut = totOut, restocked = totIn, reach = okR and r or nil }
    if #list > 0 or (okR and r) then D.emit("market.day", { day = M.lastDay.day, stalls = list, handedOut = totOut, restocked = totIn, reach = okR and r or nil }) end
end

-- ---------------------------------------------------------------- census: one game day of what people are doing
local TASKS = { [0] = "none", [1] = "construction", [3] = "chopping trees", [4] = "picking up goods", [13] = "going home to eat",
    [14] = "going home to warm up", [15] = "going to the market", [16] = "merchant going to buy", [17] = "going somewhere",
    [18] = "hunting", [19] = "waiting", [22] = "carrying goods between buildings", [23] = "gathering", [25] = "crafting",
    [26] = "selling at a stall", [30] = "idle", [31] = "gathering herbs", [43] = "setting up a stall", [52] = "praying",
    [53] = "in garrison", [60] = "collecting stock", [61] = "trading stock" }
S.census = S.census or { on = false }
local Cn = S.census
local function people()
    local p = me(); if not p then return {} end
    local addr, out = p:GetAddress(), {}
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        pcall(function()
            if not (r.ownerPawn:IsValid() and r.ownerPawn:GetAddress() == addr) then return end
            local wf = r.workerFamilies
            for i = 1, #wf do
                local m = wf[i].familyMembers
                for j = 1, #m do local u = m[j]; if valid(u) and not u.dead then out[#out + 1] = u end end
            end
        end)
    end
    return out
end
local SLICE = 30
local function censusPass()
    if not Cn.on or not Cn.started then return end                                 -- counting begins at a day's start
    if not Cn.list or Cn.at > #Cn.list then Cn.list, Cn.at = people(), 1 end     -- a fresh round of everyone
    local last = math.min(#Cn.list, Cn.at + SLICE - 1)
    for i = Cn.at, last do
        local u = Cn.list[i]
        pcall(function()
            if not u:IsValid() then return end
            local t = math.floor(num(u.Tasks[1].Type))
            Cn.by[t] = (Cn.by[t] or 0) + 1
            Cn.samples = Cn.samples + 1
        end)
    end
    Cn.at = last + 1
end
local function censusDay(cal)
    if not Cn.on then return end
    if not Cn.started then Cn.started = cal and cal.daysTotal; return end          -- begin counting at a day's start
    if cal and Cn.started and cal.daysTotal > Cn.started then
        local named = {}
        for t, n in pairs(Cn.by) do named[#named + 1] = { task = t, name = TASKS[t] or ("task " .. t), samples = n, share = Cn.samples > 0 and math.floor(n / Cn.samples * 1000 + 0.5) / 10 or 0 } end
        table.sort(named, function(a, b) return a.samples > b.samples end)
        Cn.result = { day = Cn.started, samples = Cn.samples, tasks = named, market = Cn.by[15] or 0 }
        D.emit("census.day", Cn.result)
        log("census of game day " .. tostring(Cn.started) .. ": " .. Cn.samples .. " looks, going to the market " .. (Cn.by[15] or 0))
        Cn.on, Cn.list = false, nil
    end
end
local function censusStart()
    Cn.on, Cn.by, Cn.samples, Cn.started, Cn.list, Cn.at, Cn.result = true, {}, 0, nil, nil, 1, Cn.result
end

-- ---------------------------------------------------------------- battles: who fell, by name
S.battle = S.battle or { on = false, units = {}, deaths = {} }
local B = S.battle
local function squadIds(sc)
    local ids = {}
    local order = sc.PlayerSquadUIOrder                -- the player's squads: plain numbers (first read 2026-12-01)
    for i = 1, #order do
        local h, v = order[i], nil
        pcall(function() v = tonumber(h.Value) end)
        if not v then pcall(function() v = tonumber(h:get().Value) end) end
        if v and v > 0 then ids[#ids + 1] = v end
    end
    return ids
end
local function enemyIdsOf(s)
    local ids = {}
    pcall(function() local v = tonumber(s.targetSquad.Value); if v and v > 0 then ids[#ids + 1] = v end end)
    pcall(function()
        local es = s.engagedSquads
        for i = 1, #es do
            local h, v = es[i], nil
            pcall(function() v = tonumber(h.Value) end)
            if not v then pcall(function() v = tonumber(h:get().Value) end) end
            if v and v > 0 then ids[#ids + 1] = v end
        end
    end)
    return ids
end
local battleRead
local function battlePass()
    -- timed apart while a battle is on, so the cost of fighting and of watching for a fight are known separately
    local t0 = os.clock()
    battleRead()
    local ms = (os.clock() - t0) * 1000
    if B.on then B.activeMs, B.activePasses = (B.activeMs or 0) + ms, (B.activePasses or 0) + 1
    else B.idleMs, B.idlePasses = (B.idleMs or 0) + ms, (B.idlePasses or 0) + 1 end
end
battleRead = function()
    -- the squad component is looked up once and kept while it stays valid (the lookup was 0.2 ms of a 0.25 ms pass)
    local sc = S.sc
    if not valid(sc) then sc = FindFirstOf("SquadComponent"); S.sc = sc end
    if not valid(sc) then return end
    local mine, engaged = {}, {}
    for _, id in ipairs(squadIds(sc)) do
        pcall(function()
            local s = sc:GetSquad({ Value = id })
            mine[id] = true
            if s.isEngaged == true then engaged[#engaged + 1] = { id = id, s = s } end
        end)
    end
    S.lastSquads = 0; for _ in pairs(mine) do S.lastSquads = S.lastSquads + 1 end
    if #engaged == 0 then
        if B.on and os.clock() - (B.lastEngagedAt or 0) > 20 then         -- 20 s without a fight: it is over
            D.emit("battle.ended", { began = B.beganDay, day = today(), seconds = math.floor(os.clock() - B.beganAt), mine = B.lost.mine, enemy = B.lost.enemy,
                named = B.lost.named, unnamed = B.lost.unnamed })
            log("battle over: " .. B.lost.mine .. " of ours and " .. B.lost.enemy .. " of theirs fell")
            B.on = false
        end
        return
    end
    B.lastEngagedAt = os.clock()
    if not B.on then
        B.on, B.beganAt, B.beganDay, B.units, B.deathCount = true, os.clock(), today(), {}, {}
        B.lost = { mine = 0, enemy = 0, named = 0, unnamed = 0 }
        D.emit("battle.begun", { day = B.beganDay, squads = #engaged })
        log("battle begun: " .. #engaged .. " of our squads engaged")
    end
    -- the squads to read: ours that fight, and the enemy squads they fight
    local read = {}
    for _, e in ipairs(engaged) do
        read[e.id] = { s = e.s, side = "mine" }
        for _, eid in ipairs(enemyIdsOf(e.s)) do
            if not mine[eid] and not read[eid] then
                pcall(function() if sc:IsValidSquad({ Value = eid }) == true then read[eid] = { s = sc:GetSquad({ Value = eid }), side = "enemy" } end end)
            end
        end
    end
    local day = today()
    for sid, r in pairs(read) do
        local namedNow = 0
        pcall(function()
            local arr = r.s.unitArr
            for i = 1, #arr do
                pcall(function()
                    local u = arr[i]:get()
                    if not (u and u:IsValid()) then return end
                    local key = u:GetFullName()
                    local rec = B.units[key]
                    if not rec then
                        rec = { name = u.DisplayName:ToString(), squad = sid, side = r.side, dead = u.dead == true }
                        B.units[key] = rec
                        return                                 -- first seen: dead already is not a death we saw
                    end
                    if not rec.dead and u.dead == true then
                        rec.dead = true
                        namedNow = namedNow + 1
                        B.lost[r.side] = B.lost[r.side] + 1
                        B.lost.named = B.lost.named + 1
                        D.emit("battle.death", { name = rec.name, side = r.side, squad = sid, day = day })
                    end
                end)
            end
        end)
        -- the squad's own count of its dead: deaths no name was caught for (taken off the field between passes)
        pcall(function()
            local n = #r.s.deathTimes
            local was = B.deathCount[sid]
            if was and n > was then
                local unnamed = (n - was) - namedNow
                if unnamed > 0 then
                    B.lost[r.side] = B.lost[r.side] + unnamed
                    B.lost.unnamed = B.lost.unnamed + unnamed
                    D.emit("battle.losses", { side = r.side, squad = sid, count = unnamed, day = day })
                end
            end
            B.deathCount[sid] = n
        end)
    end
end

-- ---------------------------------------------------------------- wiring
-- (the market is read once a game day, in marketDay: a 3-second watch of stall stock caught nothing, see above)
D.every("watch", "census", 3, censusPass)
D.every("watch", "battles", 3, battlePass)
D.on("day.begin", "watch", function(cal) pcall(marketDay, cal); pcall(censusDay, cal) end)
D.on("game.loaded", "watch", function() M.stalls, M.scanAt = {}, 0; B.on = false; B.units = {}; S.sc = nil end)

function Bridge.commands.watch_census() censusStart(); return { ok = true, note = "counting from the start of the next game day, for one game day" } end
function Bridge.commands.watch_status()
    local C = Bridge.G.core
    local function cost(name)
        local e = C.every["watch:" .. name]
        if not e then return nil end
        local per = e.calls > 0 and e.ms / e.calls or 0
        return { calls = e.calls, ms = math.floor(e.ms * 10 + 0.5) / 10, msPerPass = math.floor(per * 1000 + 0.5) / 1000, failing = e.fails > 0 and tostring(e.lastError) or nil }
    end
    local stalls = {}
    for id, st in pairs(M.stalls) do stalls[#stalls + 1] = { id = id, type = STALLS[st.type], stock = st.stock, handedOutToday = st.out, restockedToday = st.inn } end
    return { budgetsMsPerPass = BUDGET,
        market = { cost = cost("market"), stalls = stalls, lastDay = M.lastDay },
        census = { cost = cost("census"), on = Cn.on, startedDay = Cn.started, samplesSoFar = Cn.samples, result = Cn.result },
        battles = { cost = cost("battles"), squads = S.lastSquads, on = B.on, lost = B.lost,
            idleMsPerPass = B.idlePasses and B.idlePasses > 0 and math.floor(B.idleMs / B.idlePasses * 1000 + 0.5) / 1000 or nil,
            activeMsPerPass = B.activePasses and B.activePasses > 0 and math.floor(B.activeMs / B.activePasses * 1000 + 0.5) / 1000 or nil,
            activePasses = B.activePasses } }
end

Bridge.Watch = Wt
return Wt
