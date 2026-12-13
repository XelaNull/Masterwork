-- domesday_core.lua: the Domesday platform core, API v1 (PLATFORM.md, phase 1, begun 2026-12-01).
-- Loaded by commands.lua before the feature modules, and again whenever its text changes. Its state lives in
-- Bridge.G.core, so registrations survive a reload of this file (a module re-registers when it reloads).
--
-- What it gives features and, later, other people's plugins (the global `Domesday`):
--   * the bus:      Domesday.on(event, owner, fn), Domesday.emit(event, data), Domesday.off(owner)
--   * three clocks, all on the game thread (PLATFORM.md section 8):
--       Domesday.every(owner, name, seconds, fn)   from the core's 3-second pass
--       "day.begin", "month.begin", "season.begin", "day.jump" events from the calendar
--       Domesday.onFrame(owner, fn(dt))            every rendered frame, from the camera pawn's ReceiveTick
--     Nothing here uses the task loop (Bridge.startTask): heavy use of it is the suspect of four crashes.
--   * levers:       Domesday.lever(id, def), Domesday.pull(id, fn): every write the mod makes, with its proof
--   * views:        Domesday.view.calendar(), .weather(), .population(): class-checked reads, plain values back
--   * settings:     Domesday.settings(owner, schema): a schema the editor can show (values: Bridge.applySettings)
--   * status:       the command platform_status, with a watchdog for the frame service
-- Rules kept here for everyone: check an object's class before reading it; copy a returned struct into plain
-- numbers at once; keep objects the mod makes by path; a handler that fails 5 times in a row is set aside.

local VERSION = "1.0.0"
Bridge.G.core = Bridge.G.core or {}
local C = Bridge.G.core
C.handlers = C.handlers or {}      -- event -> owner -> { fn, fails, calls, ms, lastError }
C.frame = C.frame or {}            -- owner -> { fn, fails, calls, ms, lastError }
C.every = C.every or {}            -- owner:name -> { owner, fn, period, nextAt, fails, calls, ms, lastError }
C.schema = C.schema or {}          -- owner -> settings schema
C.levers = C.levers or {}          -- id -> { about, owner, proven, pulls, refused, failures, lastError }
C.recent = C.recent or {}          -- the last 40 events emitted, newest first
C.cal = C.cal or {}                -- the calendar as last seen
C.frameCalls = C.frameCalls or 0

local D = {}
D.version = VERSION
local MAX_FAILS = 5
local SLOW_MS = 15                 -- a handler's call this long is remembered (platform_status: slowCalls)
local FRAME_TICK = "/Game/CPP_BP/MyPawnCPP_BP3.MyPawnCPP_BP3_C:ReceiveTick"

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function num(v) v = tonumber(v); return v or 0 end
local function classOf(path) local ok, c = pcall(StaticFindObject, path); if ok and valid(c) then return c end return nil end
local function isA(o, cls) if not (cls and valid(o)) then return false end local ok, v = pcall(function() return o:IsA(cls) end); return ok and v == true end
local function log(t) if Bridge.log then Bridge.log("core: " .. tostring(t)) end end
D.valid, D.isA, D.classOf = valid, isA, classOf

-- "1.x" plugins run on 1.y; another major version is refused with a plain reason
function D.require(want)
    local maj = tonumber(tostring(want or "1"):match("^(%d+)")) or 1
    if maj ~= tonumber(VERSION:match("^(%d+)")) then
        error("the Domesday API is " .. VERSION .. "; this was written for " .. tostring(want), 2)
    end
    return D
end

-- ---------------------------------------------------------------- the bus
local function entry(fn) return { fn = fn, fails = 0, calls = 0, ms = 0 } end
-- one handler per owner and event: registering again (a module reloaded) replaces the old one
function D.on(event, owner, fn)
    if type(event) ~= "string" or type(owner) ~= "string" or type(fn) ~= "function" then error("Domesday.on(event, owner, fn)", 2) end
    C.handlers[event] = C.handlers[event] or {}
    C.handlers[event][owner] = entry(fn)
end
function D.off(owner)
    for _, hs in pairs(C.handlers) do hs[owner] = nil end
    C.frame[owner] = nil
    for k, e in pairs(C.every) do if e.owner == owner then C.every[k] = nil end end
end
-- run one handler, measured and guarded; five failures in a row set it aside until its owner registers again
local function run(h, owner, what, ...)
    if h.fails >= MAX_FAILS then return false end
    local t0, kb0 = os.clock(), collectgarbage("count")
    local ok, e = pcall(h.fn, ...)
    local took = (os.clock() - t0) * 1000
    h.ms, h.calls = h.ms + took, h.calls + 1
    if took > (h.max or 0) then h.max = took end          -- the worst single call: what the player feels as a hitch
    if took >= SLOW_MS then
        -- the last 30 slow calls, with the Lua memory before and after (a fall during the call: the collector ran in it)
        C.slow = C.slow or {}
        table.insert(C.slow, 1, { at = os.date("%H:%M:%S"), owner = owner, what = what, ms = math.floor(took), kb0 = math.floor(kb0), kb1 = math.floor(collectgarbage("count")) })
        C.slow[31] = nil
    end
    if ok then h.fails = 0; return true end
    h.fails, h.lastError = h.fails + 1, tostring(e)
    if h.fails == 1 or h.fails == MAX_FAILS then
        log(owner .. " failed on " .. what .. (h.fails == MAX_FAILS and " (set aside after " .. MAX_FAILS .. " in a row)" or "") .. ": " .. tostring(e))
    end
    return false
end
local function short(data)
    if type(data) ~= "table" then return tostring(data) end
    local bits = {}
    for k, v in pairs(data) do
        if #bits >= 6 then bits[#bits + 1] = "..."; break end
        if type(v) ~= "table" and type(v) ~= "userdata" and type(v) ~= "function" then bits[#bits + 1] = tostring(k) .. "=" .. tostring(v) end
    end
    return table.concat(bits, ", ")
end
-- emit: every handler gets (data, event); returns how many ran without error
function D.emit(event, data)
    table.insert(C.recent, 1, { at = os.date("%H:%M:%S"), day = C.cal.day, event = event, what = short(data) })
    for i = #C.recent, 41, -1 do C.recent[i] = nil end
    local n = 0
    local hs = C.handlers[event]
    if hs then for owner, h in pairs(hs) do if run(h, owner, event, data, event) then n = n + 1 end end end
    for owner, h in pairs(C.any) do run(h, owner, "any:" .. event, event, data) end     -- the warehouse hears all
    return n
end
-- every event, whatever it is: fn(event, data) (the warehouse; a debugging view)
C.any = C.any or {}
function D.onAny(owner, fn) C.any[owner] = entry(fn) end

-- ---------------------------------------------------------------- services: one feature answers, others ask
-- Domesday.provide(name, owner, fn, legacy): fn answers `name`. legacy: the old Bridge.<legacy> function name; the
-- core puts a stand-in there that routes through Domesday.ask, so callers written against the old name keep working
-- and every call is measured and guarded. Domesday.ask(name, ...) returns fn's results, or nil when nobody answers
-- or the answer keeps failing (set aside after 5 failures in a row until its owner provides again).
-- Domesday.share(name, owner, value) / Domesday.get(name): a shared table (a helper library, not a call).
C.services = C.services or {}
C.shared = C.shared or {}
C.wrappers = C.wrappers or setmetatable({}, { __mode = "k" })     -- the stand-ins, so one is never taken for a real answer
function D.ask(name, ...)
    local s = C.services[name]
    if not s or not s.fn or s.fails >= MAX_FAILS then return nil end
    local t0 = os.clock()
    local r = table.pack(pcall(s.fn, ...))
    s.ms, s.calls = s.ms + (os.clock() - t0) * 1000, s.calls + 1
    if r[1] then s.fails = 0; return table.unpack(r, 2, r.n) end
    s.fails, s.lastError = s.fails + 1, tostring(r[2])
    if s.fails == 1 or s.fails == MAX_FAILS then log("service " .. name .. " (" .. tostring(s.owner) .. ") failed: " .. tostring(r[2])) end
    return nil
end
function D.provide(name, owner, fn, legacy)
    if type(fn) ~= "function" or C.wrappers[fn] then return false end
    local s = C.services[name] or { calls = 0, ms = 0 }
    s.owner, s.fn, s.fails, s.lastError, s.legacy = owner, fn, 0, nil, legacy
    C.services[name] = s
    if legacy then
        local stand = function(...) return D.ask(name, ...) end
        C.wrappers[stand] = true
        Bridge[legacy] = stand
    end
    return true
end
function D.has(name) local s = C.services[name]; return s ~= nil and s.fn ~= nil and s.fails < MAX_FAILS end
-- the core's own retinue helpers (commands.lua), through thunks so a reloaded commands.lua is the one called
D.provide("retinue.units", "core", function(...) return Bridge.retinueUnits(...) end)
D.provide("retinue.grant", "core", function(...) return Bridge.retinueGrant(...) end)
function D.share(name, owner, value) C.shared[name] = { owner = owner, value = value } end
function D.get(name) local s = C.shared[name]; return s and s.value end

-- ---------------------------------------------------------------- clock 1: the core's 3-second pass
function D.every(owner, name, seconds, fn)
    C.every[owner .. ":" .. name] = { owner = owner, fn = fn, period = math.max(3, tonumber(seconds) or 3), nextAt = 0, fails = 0, calls = 0, ms = 0 }
end

-- ---------------------------------------------------------------- clock 2: game days
local function calendarNow()
    local tc = FindFirstOf("TemporalComponent")
    if not valid(tc) then return nil end
    local ok, t = pcall(function()
        return { daysTotal = math.floor(num(tc.daysTotal)), day = math.floor(num(tc.day)), month = math.floor(num(tc.month)),
            year = math.floor(num(tc.Year)), season = math.floor(num(tc.Season)), dayOfMonth = math.floor(num(tc.dayOfTheMonth)) }
    end)
    return ok and t or nil
end
local function watchCalendar()
    local now = calendarNow()
    if not now then return end
    local was = C.cal
    if was.daysTotal and now.daysTotal ~= was.daysTotal then
        if math.abs(now.daysTotal - was.daysTotal) > 2 then
            D.emit("day.jump", { from = was.daysTotal, to = now.daysTotal })             -- a load, or the editor
        else
            D.emit("day.begin", now)
            if now.month ~= was.month then D.emit("month.begin", now) end
            if now.season ~= was.season then D.emit("season.begin", now) end
        end
    end
    C.cal = now
end

-- ---------------------------------------------------------------- clock 3: every frame (the camera pawn's tick)
-- Measured 2026-12-01: the camera pawn's ReceiveTick is the only blueprint tick that runs every frame (88 a second
-- there), always after the game's own per-frame writes. The hook is registered once per game run and cannot be
-- taken back; with no frame handler it returns at once.
function D.frameDispatch(dt)
    C.frameCalls = C.frameCalls + 1
    for owner, h in pairs(C.frame) do run(h, owner, "frame", dt) end
end
function D.hasFrameWork() return next(C.frame) ~= nil end
local function ensureFrameHook()
    if C.frameHook == "registered" then return true end
    -- main.lua version 2 drives everything from the camera pawn's tick and calls frameDispatch itself: no second hook
    if Bridge.frameDriver and Bridge.frameDriver.hooked then C.frameHook = "registered"; C.frameVia = "main.lua's frame driver"; return true end
    if Bridge.mainVersion and Bridge.mainVersion >= 2 then C.frameHook = "waiting for main.lua's frame driver"; return false end
    if C.frameHookTriedAt and os.clock() - C.frameHookTriedAt < 30 then return false end   -- the pawn class may load later
    C.frameHookTriedAt = os.clock()
    if not classOf("/Game/CPP_BP/MyPawnCPP_BP3.MyPawnCPP_BP3_C") then C.frameHook = "waiting for the camera pawn's class"; return false end
    local ok, e = pcall(RegisterHook, FRAME_TICK, function(ctx, dtP)
        local core = Bridge.G.core
        if not core or next(core.frame) == nil then return end
        local dt = 0.011
        pcall(function() dt = dtP:get() end)
        local api = Bridge.Domesday
        if api and api.frameDispatch then pcall(api.frameDispatch, dt) end
    end)
    C.frameHook = ok and "registered" or ("failed: " .. tostring(e))
    log("frame service: hook on the camera pawn's ReceiveTick " .. C.frameHook)
    return ok
end
function D.onFrame(owner, fn)
    C.frame[owner] = entry(fn)
    return ensureFrameHook(), C.frameHook
end
function D.frameReady() return C.frameHook == "registered" end

-- ---------------------------------------------------------------- the world click (one for everyone)
-- One left-mouse key bind for the whole platform. Its callback runs off the game thread, so it only counts the
-- press (a number in a table that already has the key: nothing is allocated there); the frame service picks it up
-- on the game thread within a frame and offers it to the listeners, highest priority first, until one returns
-- true. Before (to 2026-12-01) the villager card owned the bind and called the others' Bridge.worldClick listeners.
-- fn(click) gets { at = os.clock() } and reads the mouse itself; it must return at once when its feature is off.
C.clickers = C.clickers or {}                       -- owner -> { fn, priority, fails, calls, ms, claimed }
C.input = C.input or { clicks = 0, done = 0 }
local function ensureClickBind()
    if C.lmbBound then return true end
    if type(RegisterKeyBind) ~= "function" or type(Key) ~= "table" or not Key.LEFT_MOUSE_BUTTON then return false end
    local inp = C.input
    local ok, e = pcall(RegisterKeyBind, Key.LEFT_MOUSE_BUTTON, function() inp.clicks = inp.clicks + 1 end)
    C.lmbBound = ok or nil
    log("world click: left-mouse key bind " .. (ok and "registered (counts only)" or ("failed: " .. tostring(e))))
    return ok
end
function D.dispatchClick()
    local order = {}
    for owner, h in pairs(C.clickers) do order[#order + 1] = owner end
    table.sort(order, function(a, b)
        local pa, pb = C.clickers[a].priority or 0, C.clickers[b].priority or 0
        if pa ~= pb then return pa > pb end
        return a < b
    end)
    local click = { at = os.clock() }
    for _, owner in ipairs(order) do
        local h = C.clickers[owner]
        if h and h.fails < MAX_FAILS then
            local t0 = os.clock()
            local ok, claimed = pcall(h.fn, click)
            h.ms, h.calls = h.ms + (os.clock() - t0) * 1000, h.calls + 1
            if not ok then
                h.fails, h.lastError = h.fails + 1, tostring(claimed)
                if h.fails == 1 or h.fails == MAX_FAILS then log(owner .. " failed on a world click: " .. tostring(claimed)) end
            else
                h.fails = 0
                if claimed == true then h.claimed = (h.claimed or 0) + 1; C.lastClick = owner; return owner end
            end
        end
    end
    C.lastClick = "nobody"
    return nil
end
local function pumpClicks()
    local inp = C.input
    if inp.clicks == inp.done then return end
    inp.done = inp.clicks                                 -- several presses inside one frame count as one click
    D.dispatchClick()
end
function D.onWorldClick(owner, fn, priority)
    local e = entry(fn)
    e.priority = tonumber(priority) or 0
    C.clickers[owner] = e
    C.frame["core.input"] = C.frame["core.input"] or entry(pumpClicks)
    C.frame["core.input"].fn = pumpClicks                -- this copy of the file's pump (after a reload)
    ensureFrameHook()
    return ensureClickBind()
end
function D.clickBound() return C.lmbBound == true end

-- ---------------------------------------------------------------- hover (the mouse resting on things)
-- About 7 times a second (from the frame service, game thread) the listeners are asked, highest priority first,
-- whether the mouse rests on something of theirs; the first to return true owns the hover. One that owned it and
-- no longer does is told (its `lost` function), so it can hide its card. Listeners read the mouse themselves and
-- must return at once when their feature is off or they have nothing on screen. (Before 2026-12-01 the camp's
-- hover card was looked at once every 3 seconds.)
C.hovers = C.hovers or {}                           -- owner -> { fn, lost, priority, fails, calls, ms, owned }
local HOVER_EVERY = 0.15
local function pumpHover(dt)
    C.hoverAcc = (C.hoverAcc or 0) + (tonumber(dt) or 0.011)
    if C.hoverAcc < HOVER_EVERY then return end
    C.hoverAcc = 0
    local order = {}
    for owner in pairs(C.hovers) do order[#order + 1] = owner end
    table.sort(order, function(a, b)
        local pa, pb = C.hovers[a].priority or 0, C.hovers[b].priority or 0
        if pa ~= pb then return pa > pb end
        return a < b
    end)
    local now = nil
    for _, owner in ipairs(order) do
        local h = C.hovers[owner]
        if h and h.fails < MAX_FAILS then
            local t0 = os.clock()
            local ok, mine = pcall(h.fn)
            h.ms, h.calls = h.ms + (os.clock() - t0) * 1000, h.calls + 1
            if not ok then
                h.fails, h.lastError = h.fails + 1, tostring(mine)
                if h.fails == 1 or h.fails == MAX_FAILS then log(owner .. " failed on hover: " .. tostring(mine)) end
            else
                h.fails = 0
                if mine == true then now = owner; break end
            end
        end
    end
    local was = C.hoverOwner
    if was and was ~= now then
        local h = C.hovers[was]
        if h and h.lost then pcall(h.lost) end
    end
    if now and now ~= was then local h = C.hovers[now]; h.owned = (h.owned or 0) + 1 end
    C.hoverOwner = now
end
function D.onHover(owner, fn, priority, lost)
    local e = entry(fn)
    e.priority, e.lost = tonumber(priority) or 0, lost
    C.hovers[owner] = e
    C.frame["core.hover"] = C.frame["core.hover"] or entry(pumpHover)
    C.frame["core.hover"].fn = pumpHover
    ensureFrameHook()
end

-- ---------------------------------------------------------------- levers: every write the mod makes, with its proof
-- def = { about = "...", owner = "weather", proven = "Steam build 26185246, 2026-12-01" or nil }
-- An unproven lever refuses unless its test is on (Domesday.testLever(id, true)), so a plugin cannot make a
-- never-run kind of write by accident.
C.testing = C.testing or {}
function D.lever(id, def)
    def = def or {}
    local old = C.levers[id] or {}
    C.levers[id] = { about = def.about or old.about or "", owner = def.owner or old.owner or "?", proven = def.proven or old.proven,
        pulls = old.pulls or 0, refused = old.refused or 0, failures = old.failures or 0, lastError = old.lastError }
end
function D.testLever(id, on) C.testing[id] = on and true or nil end
function D.pull(id, fn, ...)
    local l = C.levers[id]
    if not l then error("no lever " .. tostring(id), 2) end
    if not l.proven and not C.testing[id] then l.refused = l.refused + 1; return false, "lever " .. id .. " is not proven on this game build" end
    local ok, e = pcall(fn, ...)
    if ok then l.pulls = l.pulls + 1; return true, e end
    l.failures, l.lastError = l.failures + 1, tostring(e)
    return false, e
end
-- what is proven today on Steam build 26185246 (the developer's game, 2026-11-30 and 12-01; BRIDGE_GUIDE.md,
-- MASTER_PLAN.md). The features still pull their own way; this list is the platform's record and its promise.
local PROVEN = "Steam build 26185246 (2026-11-30/12-01)"
for id, about in pairs({
    ["sky.targets"] = "rain, snow, cloud and wind targets on the TemporalComponent",
    ["sky.present"] = "the sky's present rain, snow, cloud, wind and lying snow (write in small steps)",
    ["light.exposure"] = "the sun's globalExposure (DirectionalLightActor_C): darker days",
    ["fog.level"] = "TemporalComponent.fogLevel (a faint haze only)",
    ["trees.wind"] = "BuildingsMPC windLevel / windTime every frame (the real gale; needs the frame service)",
    ["weather.thunder"] = "the game's own lightning strike (spawnThunder)",
    ["weather.drought"] = "the game's own drought flag and level",
    ["building.fire"] = "set a building on fire (StartFire)",
    ["building.collapse"] = "a roof falls in (collapseBuilding)",
    ["building.demolish"] = "demolish with refund (demolish(true))",
    ["building.sleep"] = "pause or wake a workplace (setSleep)",
    ["field.clear"] = "a field's standing crop lost, ploughing kept (eraseCrops(false))",
    ["store.take"] = "goods taken from a store (consumeGood)",
    ["store.give"] = "goods put into a store (addToInventory)",
    ["unit.die"] = "a villager dies (just_die)",
    ["unit.walkTo"] = "a villager walks to a point (setTask GoToLocation)",
    ["unit.goHome"] = "a villager goes home (a copy of a housemate's Going Home task)",
    ["unit.speed"] = "a unit's walking pace (Speed, held and put back)",
    ["camera.follow"] = "the camera follows a villager (setFollowMode)",
    ["log.add"] = "a line in the game's own log (addLog)",
    ["quest.raise"] = "a village event raised through the game's quest director",
    ["letter.paragraph"] = "paragraphs added to the game's letter table",
    ["merchant.spawn"] = "a free merchant spawned (spawnFreeMerchant)",
    ["mercs.reroll"] = "the month's mercenary offer rerolled (rerollMercenaries)",
    ["actor.spawnMesh"] = "a StaticMeshActor with a loaded mesh (spawn, mobility, mesh, no collision, destroy)",
    ["actor.physics"] = "physics on a spawned mesh: scale, material, SetSimulatePhysics, CCD, damping, velocity",
    ["material.dynamic"] = "a dynamic material instance of BasicShapeMaterial (Color, Roughness)",
    ["ui.card"] = "the game's tooltip card and button widgets in the viewport",
}) do if not C.levers[id] then D.lever(id, { about = about, owner = "core", proven = PROVEN }) end end
for id, about in pairs({
    ["actor.instancedLayer"] = "an instanced mesh added to an actor (AddComponentByClass): crashed twice inside storms",
    ["emitter.copy"] = "a copy of a particle emitter (SpawnEmitterAttached, auto-destroy): crashed the game",
    ["log.read"] = "reading the player's log entries' text: crashed the game",
}) do if not C.levers[id] then D.lever(id, { about = about, owner = "core", proven = nil }) end end

-- ---------------------------------------------------------------- views: class-checked reads, plain values back
D.view = {}
function D.view.calendar() return calendarNow() end
function D.view.weather()
    local tc = FindFirstOf("TemporalComponent")
    if not valid(tc) then return nil end
    local ok, t = pcall(function()
        return { raining = num(tc.raining), snowing = num(tc.snowing), cloudiness = num(tc.cloudiness), wind = num(tc.wind),
            snowLevel = num(tc.snowLevel), fog = num(tc.fogLevel), drought = tc.isDrought == true, droughtLevel = num(tc.droughtLevel),
            targets = { raining = num(tc.targetRaining), snowing = num(tc.targetSnowing), cloudiness = num(tc.targetCloudiness), wind = num(tc.windTarget) } }
    end)
    return ok and t or nil
end
-- the player's regions with people in them: { { name, people } }, and the total
function D.view.population()
    local me = Bridge.playerPawn and Bridge.playerPawn(true)
    if not valid(me) then return nil end
    local meName = me:GetFullName()
    local out, total = {}, 0
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        pcall(function()
            local own = r.ownerPawn
            if valid(own) and own:GetFullName() == meName then
                local n = math.floor(num(r:getNumTotalPopulation()))
                if n > 0 then out[#out + 1] = { name = r:GetFName():ToString(), people = n }; total = total + n end
            end
        end)
    end
    return { regions = out, total = total }
end

-- ---------------------------------------------------------------- what each setting means (for the editor)
-- A feature that declares a schema (Domesday.settings below) gives its own words. For all the others, the words
-- come from the feature's own file: the comment on a setting's line in its CONFIG table, plus deeper-indented
-- comment lines that continue it (a section heading, indented like the keys, is not taken). First match wins, so
-- the CONFIG table near the top of the file is the one read.
C.texts = C.texts or {}                             -- module -> { src, map }
-- Three ways the files write it, all read: a comment beside the setting; several settings on one line sharing the
-- line's comment (THUNDERSTORM = true, HAILSTORM = true, ...); a comment on the line(s) just above the setting.
local function parseTexts(src)
    local map, lastKey, above, section = {}, nil, nil, nil
    for line in (src .. "\n"):gmatch("([^\n]*)\n") do
        local comment = line:match("%-%-%s*(.-)%s*$")
        if comment == "" then comment = nil end
        local body = (line:gsub("%-%-.*$", ""))
        local keys = {}
        local localConst = body:match("^%s*local%s+([%u][%u%d_]*)%s*=[^=]")       -- local FULL_XP = 1000 -- ... (core settings)
        if localConst then keys[1] = localConst
        elseif not body:match("^%s*local%s") and not body:match("^%s*function") and not body:match("{%s*$") then
            for k in body:gmatch("([%a_][%w_]*)%s*=[^=]") do keys[#keys + 1] = k end
        end
        if #keys > 0 then
            -- its own comment; else the note just above; else the heading of the run it belongs to
            if above then section = above end
            local t = comment or above or section
            if t then for _, k in ipairs(keys) do if not map[k] then map[k] = t end end end
            lastKey = (#keys == 1 and comment and map[keys[1]] == comment) and keys[1] or nil
            above = nil
        elseif comment and body:match("^%s*$") then
            if lastKey and line:match("^%s%s%s%s%s%s%s%s%s%s%s%s+%-%-") then          -- deeper: it continues the line above
                if #map[lastKey] < 500 then map[lastKey] = map[lastKey] .. " " .. comment end
            else                                                                       -- a note for what follows
                above = above and (above .. " " .. comment) or comment
                lastKey = nil
            end
        else
            lastKey, above, section = nil, nil, nil                                    -- a gap ends the run
        end
    end
    return map
end
-- settings that live in the core itself, not in a feature's file
local CORE_SOURCES = { retinue = "Scripts/commands.lua" }
function D.settingText(module, key)
    local s = C.schema[module]
    if type(s) == "table" and type(s[key]) == "table" and s[key].text then return s[key].text end
    if module == "compat" then
        if key == "CHECKS_ON" then return "check every feature against the game after each game update, and switch off what no longer fits" end
        local f = key:match("^FORCE_ON_(.+)$")
        if f then return "keep " .. f .. " running even if the update check switched it off (at your own risk)" end
    end
    local src = Bridge.G.modText and Bridge.G.modText[module]
    if not src and CORE_SOURCES[module] then src = Bridge.readFile(Bridge.dir .. CORE_SOURCES[module]) end
    -- a feature that is a built-in plugin now (PLATFORM.md phase 5): its settings' words are in the plugin's file
    if not src and Bridge.Plugins and Bridge.Plugins.featureText then src = Bridge.Plugins.featureText(module) end
    if type(src) ~= "string" then return nil end
    local t = C.texts[module]
    if not t or t.src ~= src or t.reader ~= parseTexts then t = { src = src, map = parseTexts(src), reader = parseTexts }; C.texts[module] = t end
    return t.map[key]
end

-- ---------------------------------------------------------------- settings schema (for the editor)
-- schema = { KEY = { type = "number"|"bool"|"text"|"choice", default = ..., min, max, choices, text = "..." } }
-- Returns the values (the player's saved ones over the defaults), the same way the features' CONFIG works.
function D.settings(owner, schema)
    C.schema[owner] = schema
    local defaults = {}
    for k, s in pairs(schema or {}) do defaults[k] = s.default end
    if Bridge.applySettings then Bridge.applySettings(owner, defaults) end
    return defaults
end

-- ---------------------------------------------------------------- clock 1 on frames: the timers, one at a time
-- Until 2026-12-06 every timer that was due ran inside the same 3-second pass, so in one frame: about 27 timers,
-- 31 ms together on average (measured over 4.4 hours), a hitch the player can see. Now the frame service looks 20
-- times a second and runs the ONE timer that is most overdue, so the timers spread themselves over the frames
-- (50 ms apart) and a frame carries one timer at most. Where no frames come (the main menu, a loading screen) the
-- 3-second pass below runs them as before. C.everySpread = false puts the old behaviour back.
local EVERY_SLICE = 0.05
local function pumpEvery(dt)
    if C.everySpread == false then return end
    C.everyAcc = (C.everyAcc or 0) + (tonumber(dt) or 0.011)
    if C.everyAcc < EVERY_SLICE then return end
    C.everyAcc = 0
    local now = os.clock()
    C.everyPumpAt = now
    local bestKey, best
    for key, e in pairs(C.every) do
        if now >= e.nextAt and (not best or e.nextAt < best.nextAt) then bestKey, best = key, e end
    end
    if best then best.nextAt = now + best.period; run(best, best.owner, "every " .. bestKey) end
end
C.frame["core.every"] = C.frame["core.every"] or entry(pumpEvery)
C.frame["core.every"].fn = pumpEvery                 -- this copy of the file's pump (after a reload)
C.frame["core.every"].fails = 0

-- ---------------------------------------------------------------- the core's pass (called from Bridge.periodicBody)
function D.periodic()
    pcall(watchCalendar)
    local now = os.clock()
    -- the timers: only when the frame service is not running them (no frames for a second)
    if C.everySpread == false or not C.everyPumpAt or now - C.everyPumpAt > 1 then
        for key, e in pairs(C.every) do
            if now >= e.nextAt then e.nextAt = now + e.period; run(e, e.owner, "every " .. key) end
        end
    end
    -- the frame service's own watchdog: handlers waiting, but the hook has not fired for 10 s
    if next(C.frame) ~= nil then
        if C.frameHook ~= "registered" then ensureFrameHook() end
        if Bridge.frameDriver then C.frameVia = Bridge.frameDriver.state end
        -- (no frames on a loading screen or in the menu: main.lua's fallback drives then, and that is not a stall)
        if Bridge.frameDriven and not Bridge.frameDriven() then C.frameSeen, C.frameSeenAt = C.frameCalls, now
        elseif C.frameSeen ~= C.frameCalls then C.frameSeen, C.frameSeenAt = C.frameCalls, now
        elseif C.frameSeenAt and now - C.frameSeenAt > 10 and not C.frameStallSaid then
            C.frameStallSaid = true
            log("WATCHDOG: the frame service has not run for " .. math.floor(now - C.frameSeenAt) .. " s (" .. tostring(C.frameHook) .. ")")
        end
        if C.frameSeenAt and now - C.frameSeenAt <= 10 then C.frameStallSaid = nil end
    end
end

-- ---------------------------------------------------------------- status
function Bridge.commands.platform_status()
    local function list(t)
        local out = {}
        for owner, h in pairs(t or {}) do
            out[#out + 1] = string.format("%s: %d calls, %.1f ms, worst %.1f ms%s", owner, h.calls or 0, h.ms or 0, h.max or 0,
                (h.fails or 0) > 0 and (", failing (" .. h.fails .. "): " .. tostring(h.lastError)) or "")
        end
        table.sort(out)
        return out
    end
    local bus = {}
    for ev, hs in pairs(C.handlers) do bus[ev] = list(hs) end
    local every = {}
    for key, e in pairs(C.every) do every[#every + 1] = string.format("%s every %ds: %d calls, %.1f ms, worst %.1f ms%s", key, e.period, e.calls, e.ms or 0, e.max or 0, e.fails > 0 and (", failing: " .. tostring(e.lastError)) or "") end
    table.sort(every)
    local proven, unproven = 0, {}
    for id, l in pairs(C.levers) do if l.proven then proven = proven + 1 else unproven[#unproven + 1] = id .. ": " .. l.about end end
    table.sort(unproven)
    local recent = {}
    for i = 1, math.min(12, #C.recent) do local r = C.recent[i]; recent[i] = r.at .. " (day " .. tostring(r.day) .. ") " .. r.event .. (r.what ~= "" and (": " .. r.what) or "") end
    local schemas = {}
    for owner in pairs(C.schema) do schemas[#schemas + 1] = owner end
    table.sort(schemas)
    local services = {}
    for name, s in pairs(C.services) do
        services[#services + 1] = string.format("%s (%s%s): %d calls, %.1f ms%s", name, tostring(s.owner), s.legacy and (", Bridge." .. s.legacy) or "",
            s.calls or 0, s.ms or 0, (s.fails or 0) > 0 and (", failing: " .. tostring(s.lastError)) or "")
    end
    table.sort(services)
    local shared = {}
    for name, s in pairs(C.shared) do shared[#shared + 1] = name .. " (" .. tostring(s.owner) .. ")" end
    table.sort(shared)
    local slow = {}
    for i, s in ipairs(C.slow or {}) do slow[i] = string.format("%s %s (%s): %d ms, Lua memory %d -> %d KB", s.at, s.owner, s.what, s.ms, s.kb0, s.kb1) end
    local clickers = {}
    for owner, h in pairs(C.clickers) do
        clickers[#clickers + 1] = string.format("%s (priority %d): %d clicks offered, %d claimed%s", owner, h.priority or 0, h.calls, h.claimed or 0,
            h.fails > 0 and (", failing: " .. tostring(h.lastError)) or "")
    end
    table.sort(clickers)
    return { api = VERSION, slowCalls = slow, loop = Bridge.frameDriver and Bridge.frameDriver.state or "main.lua version 1 (timer threads)",
        frameService = { hook = C.frameHook or "not needed yet", via = C.frameVia, calls = C.frameCalls, handlers = list(C.frame) },
        worldClick = { keyBind = C.lmbBound and "registered" or "not yet", listeners = clickers, lastClaimedBy = C.lastClick, presses = C.input.clicks },
        hover = (function()
            local out = {}
            for owner, h in pairs(C.hovers) do
                out[#out + 1] = string.format("%s (priority %d): %d looks, %.1f ms, owned %d times%s", owner, h.priority or 0, h.calls, h.ms, h.owned or 0,
                    h.fails > 0 and (", failing: " .. tostring(h.lastError)) or "")
            end
            table.sort(out)
            return { listeners = out, ownedNowBy = C.hoverOwner or "nobody" }
        end)(),
        services = services, shared = shared,
        bus = bus, every = every, calendar = C.cal, levers = { proven = proven, notProven = unproven }, recentEvents = recent, settingsSchemas = schemas }
end

Bridge.Domesday = D
Domesday = D
return D
