-- domesday_warehouse.lua: the platform's warehouse, live half (PLATFORM.md phase 2, begun 2026-12-01).
-- Loaded by commands.lua right after domesday_core.lua, and again whenever its text changes. State: Bridge.G.wh.
--
-- What it keeps, in plain files under the mod's data\warehouse\ (never in SaveGames, which syncs to Steam Cloud):
--   index.lua             the timelines and which save stood where on them
--   events_<T>.ndjson     every event on the platform's bus, one JSON object a line: { seq, t, day, event, data }
--   days_<T>.ndjson       one snapshot a game day from reads already proven: { seq, t, day, ..., regions, buildings }
-- The history before a save is in the save itself (each region's stocks for 365 days, the trading post's sales,
-- birth days ...): the editor reads that from the save files. This half adds what only the running game knows.
--
-- Timelines follow the save (PLATFORM.md 3.3): a save marks "this save = timeline T at event N". Loading it
-- continues T from N, or opens a branch when T already went on past N, so two futures never mix and nothing is
-- thrown away: an abandoned future stays readable. A save the warehouse never saw starts a new timeline.
-- Readers: a timeline's history is its parent's events up to `from` (its branch point), then its own.
--
-- Cost: a few file appends a game day; one building walk a game day (the weather walks them every tick).

local W = {}
local D = Bridge.Domesday
if not D then return W end
local DIR = Bridge.data .. "warehouse/"
local INDEX = DIR .. "index.lua"
local SKIP = { ["day.begin"] = true }               -- the days file has every day already
Bridge.G.wh = Bridge.G.wh or {}
local H = Bridge.G.wh
local valid = Bridge.valid
local function num(v) v = tonumber(v); return v or 0 end
local function log(t) if Bridge.log then Bridge.log("warehouse: " .. tostring(t)) end end

-- ---------------------------------------------------------------- files
local function append(path, line)
    local f = io.open(path, "ab")                    -- binary: plain \n line ends (text mode wrote \r\n on Windows)
    if not f and not H.triedDir then
        H.triedDir = true                            -- the folder is missing (an install from before): make it once
        pcall(function() os.execute('mkdir "' .. DIR:gsub("/", "\\"):gsub("\\$", "") .. '"') end)
        f = io.open(path, "ab")
    end
    if not f then H.writeError = "cannot write " .. path; return false end
    f:write(line, "\n")
    f:close()
    return true
end
local function readIndex()
    local text = Bridge.readFile(INDEX)
    if text then
        local chunk = load(text, "=warehouse_index", "t", {})
        local ok, t = false, nil
        if chunk then ok, t = pcall(chunk) end
        if ok and type(t) == "table" and type(t.timelines) == "table" then return t end
        H.indexNote = "index.lua could not be read; a new one was begun (the old one is kept as index.bad.lua)"
        Bridge.atomicWrite(DIR .. "index.bad.lua", text)
    end
    return { version = 1, timelines = {}, saves = {}, current = nil, nextId = 1 }
end
local function writeIndex()
    local ix = H.ix
    if not ix then return end
    if ix.current and ix.timelines[ix.current] then ix.timelines[ix.current].lastSeq = H.seq end
    Bridge.atomicWrite(INDEX, "-- the warehouse's timelines (domesday_warehouse.lua; PLATFORM.md phase 2)\nreturn " .. Bridge.ser(ix) .. "\n")
    -- the same as JSON, for the editor (which reads the warehouse but has no Lua)
    Bridge.atomicWrite(DIR .. "index.json", Bridge.json(ix))
    H.indexDirty = false
end
-- the highest seq written to a timeline's events file (after a crash the index may be behind the file)
local function lastSeqInFile(tid)
    local best = 0
    for _, f in ipairs({ "events_", "days_" }) do
        local text = Bridge.readFile(DIR .. f .. tid .. ".ndjson")
        if text then for s in text:gmatch('"seq":(%d+)') do local n = tonumber(s); if n and n > best then best = n end end end
    end
    return best
end

-- ---------------------------------------------------------------- timelines
local function newTimeline(parent, from, why)
    local ix = H.ix
    local id = "t" .. ix.nextId
    ix.nextId = ix.nextId + 1
    ix.timelines[id] = { parent = parent, from = from, created = os.date("%Y-%m-%d %H:%M:%S"), why = why, lastSeq = from or 0 }
    ix.current = id
    H.seq = from or 0
    H.indexDirty = true
    log("timeline " .. id .. (parent and (" branched from " .. parent .. " at event " .. tostring(from)) or " begun") .. ": " .. tostring(why))
    return id
end
local function ensureLoaded()
    if H.ix then return end
    H.ix = readIndex()
    local ix = H.ix
    if ix.current and ix.timelines[ix.current] then
        H.seq = math.max(tonumber(ix.timelines[ix.current].lastSeq) or 0, lastSeqInFile(ix.current))
    else
        newTimeline(nil, 0, "the warehouse's first day")
        writeIndex()
    end
end

-- ---------------------------------------------------------------- recording
-- event data as plain values only (numbers, text, true/false, and tables of those), never game objects
local function plain(v, depth)
    local t = type(v)
    if t == "number" or t == "string" or t == "boolean" then return v end
    if t ~= "table" or (depth or 0) > 3 then return nil end
    local out, n = {}, 0
    for k, x in pairs(v) do
        if type(k) == "string" or type(k) == "number" then
            local p = plain(x, (depth or 0) + 1)
            if p ~= nil then out[k] = p; n = n + 1 end
            if n >= 40 then break end
        end
    end
    return out
end
local function dayNow() return D.view and D.view.calendar and (D.view.calendar() or {}).daysTotal or nil end
local function record(event, data)
    ensureLoaded()
    H.seq = (H.seq or 0) + 1
    local line = Bridge.json({ seq = H.seq, t = os.time(), day = dayNow(), event = event, data = plain(data) })
    if append(DIR .. "events_" .. H.ix.current .. ".ndjson", line) then H.events = (H.events or 0) + 1 end
    H.indexDirty = true
end

-- what the save and the load mean for the timelines
local function onSaved(data)
    ensureLoaded()
    local slot = data and data.slot
    if not slot then return end
    -- (seq + 1: the "game.saved" event itself is recorded right after this, as the save's own last event)
    H.ix.saves[tostring(slot)] = { timeline = H.ix.current, seq = H.seq + 1, daysTotal = data.daysTotal, level = data.level, at = os.date("%Y-%m-%d %H:%M:%S") }
    local tl = H.ix.timelines[H.ix.current]
    if tl then tl.level = tl.level or data.level end
    writeIndex()
end
local function onLoaded(data)
    ensureLoaded()
    H.bset = nil                                     -- yesterday's buildings belong to the game before the load
    local ix = H.ix
    local slot = data and data.slot and tostring(data.slot) or nil
    local mark = slot and ix.saves[slot] or nil
    local cur = ix.timelines[ix.current]
    if mark and ix.timelines[mark.timeline] and (not data.level or not mark.level or mark.level == data.level) then
        local tl = ix.timelines[mark.timeline]
        local went = math.max(tonumber(tl.lastSeq) or 0, mark.timeline == ix.current and H.seq or lastSeqInFile(mark.timeline))
        if went > mark.seq then
            newTimeline(mark.timeline, mark.seq, "loaded " .. slot .. ", made at event " .. mark.seq .. " of " .. mark.timeline .. " (which went on to " .. went .. ")")
        else
            if ix.current ~= mark.timeline then
                if cur then cur.lastSeq = H.seq end
                ix.current, H.seq = mark.timeline, mark.seq
                log("timeline " .. mark.timeline .. " continued from event " .. mark.seq .. " (loaded " .. slot .. ")")
            end
        end
    elseif cur and (H.seq or 0) == (cur.from or 0) and not cur.level then
        cur.level, cur.why = data and data.level, (cur.why or "") .. "; the first game seen: " .. tostring(slot)   -- an empty timeline: take it
    else
        newTimeline(nil, 0, "loaded " .. tostring(slot) .. ", a save the warehouse has not seen (" .. tostring(data and data.how) .. ")")
    end
    local tl = ix.timelines[ix.current]
    if tl then tl.level = tl.level or (data and data.level) end
    writeIndex()
end

-- ---------------------------------------------------------------- the daily snapshot (proven reads only)
local function snapshot(day)
    local me = Bridge.playerPawn and Bridge.playerPawn(true)
    if not valid(me) then return nil end
    local meName = me:GetFullName()
    local s = { day = day, regions = {}, buildings = {}, people = 0 }
    pcall(function() s.silver = math.floor(num(me.silver)) end)
    pcall(function() s.influence = math.floor(num(me.influence)) end)
    local cal = D.view.calendar()
    if cal then s.year, s.month, s.dayOfYear = cal.year, cal.month, cal.day end
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        pcall(function()
            local own = r.ownerPawn
            if not (valid(own) and own:GetFullName() == meName) then return end
            local people = math.floor(num(r:getNumTotalPopulation()))
            if people <= 0 then return end
            local rec = { people = people }
            pcall(function() rec.name = r.regionName:ToString() end)
            pcall(function() rec.wealth = math.floor(num(r.regionalWealth)) end)
            pcall(function() rec.families = #r.workerFamilies end)
            pcall(function() rec.firewood = math.floor(num(r:getStockOfGood(216, false, false))) end)
            s.regions[#s.regions + 1] = rec
            s.people = s.people + people
        end)
    end
    local kinds, built, sites, now = {}, 0, 0, {}
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        pcall(function()
            if not b:IsValid() then return end
            local own = b.ownerPawn
            if not (valid(own) and own:GetFullName() == meName) then return end
            local bt = math.floor(num(b.Data.bType))
            local t = tostring(bt)
            local site = b.Data.constructed == false
            -- a building's id (PLATFORM.md 3.3): its type and its place to the metre, copied into plain numbers at once
            local loc = b:K2_GetActorLocation()
            local x, y = math.floor(num(loc.X) / 100 + 0.5), math.floor(num(loc.Y) / 100 + 0.5)
            now[t .. "@" .. x .. "," .. y] = { type = bt, x = x, y = y, site = site }
            if site then sites = sites + 1; return end
            kinds[t] = (kinds[t] or 0) + 1
            built = built + 1
        end)
    end
    s.buildings, s.built, s.sites = kinds, built, sites
    s.diff = now
    local wv = D.view.weather()
    local function r3(x) return math.floor(num(x) * 1000 + 0.5) / 1000 end
    if wv then s.weather = { rain = r3(wv.raining), snow = r3(wv.snowing), cloud = r3(wv.cloudiness), wind = r3(wv.wind), lyingSnow = r3(wv.snowLevel), drought = wv.drought } end
    return s
end
local function onDay(cal)
    ensureLoaded()
    local t0 = os.clock()
    local ok, s = pcall(snapshot, cal and cal.daysTotal)
    if not ok then H.snapError = tostring(s); return end
    if not s then return end
    -- buildings begun, finished and gone since the day before: one event each, before the day's own record.
    -- Only against a day seen in this same run of this timeline (after a load the old set means nothing).
    local now, was = s.diff, H.bset
    s.diff = nil
    if was and H.bsetTimeline == H.ix.current then
        local n, wasAt, upgraded = 0, {}, {}
        for k, b in pairs(was) do wasAt[b.x .. "," .. b.y] = k end
        local function say(event, b, k, extra)
            if n >= 60 then return end                -- a cap, so a mass change cannot flood the log
            n = n + 1
            local d = { type = b.type, x = b.x, y = b.y, id = k }
            if extra then for a, v in pairs(extra) do d[a] = v end end
            D.emit(event, d)                          -- on the bus: the warehouse records it, any feature may listen
        end
        for k, b in pairs(now) do
            local old = was[k]
            if not old then
                local ok = wasAt[b.x .. "," .. b.y]       -- the same place, another type: an upgrade (a plot to level 2 ...)
                if ok and not now[ok] then upgraded[ok] = true; say("building.upgraded", b, k, { from = was[ok].type })
                else say(b.site and "building.begun" or "building.finished", b, k) end
            elseif old.site and not b.site then say("building.finished", b, k) end
        end
        for k, b in pairs(was) do
            if not now[k] and not upgraded[k] then say(b.site and "building.abandoned" or "building.gone", b, k) end
        end
    end
    H.bset, H.bsetTimeline = now, H.ix.current
    -- a day is a step of the timeline like an event: a save loaded after any day played opens a branch
    -- (seen 2026-12-01: with snapshots sharing the last event's number, a load after nine days of play "continued"
    -- the timeline, and the abandoned days stayed mixed with the replayed ones)
    H.seq = (H.seq or 0) + 1
    H.indexDirty = true
    s.seq, s.t = H.seq, os.time()
    if append(DIR .. "days_" .. H.ix.current .. ".ndjson", Bridge.json(s)) then H.days = (H.days or 0) + 1 end
    H.snapMs = math.floor((os.clock() - t0) * 1000)
    -- (the index is written by the 60 s pass below and by a save or a load, not here a second time; after a crash
    -- the seq is found again in the day and event files, lastSeqInFile)
end

-- ---------------------------------------------------------------- wiring
D.onAny("warehouse", function(event, data) if not SKIP[event] then record(event, data) end end)
D.on("game.saved", "warehouse", onSaved)
D.on("game.loaded", "warehouse", onLoaded)
D.on("day.begin", "warehouse", onDay)
D.every("warehouse", "index", 60, function() if H.indexDirty then writeIndex() end end)

-- what other features may ask (PLATFORM.md 3.4: the query side starts small)
D.provide("warehouse.timeline", "warehouse", function()
    ensureLoaded()
    return { current = H.ix.current, seq = H.seq, timeline = H.ix.timelines[H.ix.current] }
end)

function Bridge.commands.warehouse_status()
    ensureLoaded()
    local ix = H.ix
    local tls = {}
    for id, tl in pairs(ix.timelines) do
        tls[#tls + 1] = string.format("%s%s: %s%s, events to %s, level %s, begun %s", id, id == ix.current and " (current)" or "",
            tl.parent and ("branch of " .. tl.parent .. " at " .. tostring(tl.from)) or "a root", tl.why and (" (" .. tl.why .. ")") or "",
            tostring(id == ix.current and H.seq or tl.lastSeq), tostring(tl.level), tostring(tl.created))
    end
    table.sort(tls)
    local saves = {}
    for slot, m in pairs(ix.saves) do saves[#saves + 1] = string.format("%s = %s at event %s (game day %s, %s)", slot, m.timeline, tostring(m.seq), tostring(m.daysTotal), tostring(m.at)) end
    table.sort(saves)
    return { folder = DIR, current = ix.current, seq = H.seq, eventsThisRun = H.events or 0, daysThisRun = H.days or 0,
        lastSnapshotMs = H.snapMs, timelines = tls, saves = saves,
        problems = { write = H.writeError or "none", snapshot = H.snapError or "none", index = H.indexNote or "none" } }
end
-- the last n lines of the current timeline's events or days file (for a quick look; the editor reads the files)
function Bridge.commands.warehouse_tail(args)
    ensureLoaded()
    args = args or {}
    local which = args.days and "days_" or "events_"
    local text = Bridge.readFile(DIR .. which .. H.ix.current .. ".ndjson") or ""
    local lines = {}
    for l in text:gmatch("[^\n]+") do lines[#lines + 1] = l end
    local n = math.max(1, math.min(30, tonumber(args.n) or 5))
    local out = {}
    for i = math.max(1, #lines - n + 1), #lines do out[#out + 1] = lines[i] end
    return { file = which .. H.ix.current .. ".ndjson", lines = out, total = #lines }
end

ensureLoaded()
Bridge.Warehouse = W
return W
