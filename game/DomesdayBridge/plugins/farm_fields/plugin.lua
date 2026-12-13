-- Farmhouse fields: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_farm_fields.lua; its text is below,
-- unchanged, and the plugin part is at the end).
-- Farm fields: a farmhouse works only the fields you gave it.
--
-- What the game has (checked in the live game, v0.8.117, unless marked "inferred"):
--   * A workplace has ONE work area: workAreaLimited, workAreaCenter, workAreaRange (a radius in cm) and
--     workAreaRangeSq on the building. The player's tool allows a radius of 1 m to 200 m. The building's own
--     setWorkArea(centre, radius) takes any radius from Lua (50 cm and 300 m were both accepted, the square
--     is kept in step); resetWorkArea() switches the limit off and puts the centre on the building. A circle
--     written from Lua stayed as written for more than 50 game days: the game does not overwrite it.
--     The save record of a building has the three values (inferred: it survives a save and load).
--   * A field is a building of type 5 in the engine's fieldArr, with an outline (FieldPoints, world
--     coordinates) and its actor location in the middle of the outline's bounding box. It has no name, no
--     owner and no list of farmhouses: only its crop (getCropType, rotating each year), its size
--     (GetFieldSizeInMorgen), what it needs now (GetCurrentFieldActivityFilteredByCompletion: 1 plough,
--     2 sow, 3 harvest, 5 growing, 0 nothing) and who is on it (unitCache_farmingTasks: people whose first
--     task is 46 ploughing by hand, 11 sowing, 12 harvesting, and an ox with task 10 at the plough).
--   * Field work is done by the families and oxen of farmhouses (building type 69, job 42) of the region. A
--     field gets an ox team or people ploughing by hand. There is no per-field or per-farmhouse lever other
--     than the farmhouse's work area.
--   * The work area is honoured when field work is handed out, and what counts is the field's centre. Seen in
--     spring ploughing with two farmhouses: one limited by the player's own circle only ever worked fields
--     whose centres were inside it. The other, with a 55 m circle of this module around one field's centre,
--     ploughed that field and left its neighbour alone for eight days (centre 57 m off, part of its outline
--     inside the circle, in need of ploughing, idle people at the farmhouse, while the other farmhouse's idle
--     people ploughed by hand); once the circle held the neighbour's centre too, an ox team of that farmhouse
--     was on it within days. It is not the single plant that is tested: a field with 5% of its area outside
--     the circle was ploughed to the last plant and then sown by that farmhouse's people, and one with 30%
--     outside was ploughed well past the share that lies inside. Over some 50 game days its people and oxen
--     were seen 39 times on fields inside its circle and never on another. Not seen yet: harvest under a
--     circle of this module (inferred to follow the same rule); the safety valve (see manage) is there in
--     case it does not.
--     MADE EXACT 2026-12-13 (read from the game's decompiled program, research\redundancy_audit_2026-12-13\
--     B_herds_woods_fields.md section 7; untested in play):
--       - The rule is confirmed and it is the game's ONLY filter: the routine that picks a field for a farm worker
--         takes every field of the region (every farmhouse sees every unpaused field) and asks the work-area
--         test once per field, with ONE point, the position of the field's own actor. "What counts is the
--         field's centre" is therefore MEASURED here, not read: that this point is the middle of the drawn field
--         was not checked in the code; the live results above say it is close enough.
--       - Among the fields left the game goes by the field's build priority from 7 down and sends the worker to a
--         field with fewer workers than an even share among the fields of that priority; it passes over a field
--         an ox team is ploughing. Nothing of that is changed here.
--       - "There is no per-field or per-farmhouse lever other than the farmhouse's work area" (above) holds per
--         FARMHOUSE. Per field the game has two more, for every farmhouse alike and not used here: a PAUSED field
--         is passed over by every farmhouse, and the field's build priority orders the rest.
--       - setWorkArea stores centre, range and range squared, switches the limit on and sends the region one
--         notice; nothing else. The game's own callers are the player's tool and the load routine.
--   * The panel's work-area row is not redrawn at the moment the player places the area (its hook never saw
--     a fresh placement), so placements are found on the 3-second tick by watching the centre and radius.
--
-- What this does: per farmhouse it keeps the list of fields you made its own, and it places that
-- farmhouse's one work-area circle itself so that the centres of its own fields are inside and the centre
-- of no other field is (as wide as the fields' outlines where that is possible). Where one circle cannot
-- hold all of them without taking in a field that is not its own, the own fields that need work are taken
-- in turn (harvest before sowing before ploughing).
--
-- Choosing fields, with the game's own work-area tool on the farmhouse:
--   * a small work area placed on a field (up to POINT_MAX_M radius, or holding no other field's centre)
--     adds that field to the farmhouse's own fields; on a field that already is its own, takes it off;
--   * the first such placement starts the list: with that field, and with the fields the farmhouse's own
--     work area held until then (nothing it worked is dropped; from "no limit" it is just that field);
--   * a larger work area over several fields is an ordinary one: a farmhouse without own fields is left to
--     the game entirely, for one with own fields exactly the fields whose centres it holds become the list;
--   * switching the limit off (the reset button) forgets the list and hands the farmhouse back to the game.
-- A placement by the player is told from the circle this module wrote by comparing centre and radius with
-- what it wrote last. The list is kept per map in data/farm_fields.lua (farmhouse and fields by type and
-- position to the metre) together with the work area you had before, which ENABLED = false puts back exactly.
local CONFIG = {
    ENABLED = true,            -- false: give every farmhouse back the work area you had set yourself, and do nothing else
    PICK_BY_PLACING = true,    -- placing a farmhouse's work area, small, on a field adds that field to its own fields (on an own field: takes it off)
    SHOW_ON_PANEL = true,      -- say on the farmhouse's panel which fields are its own
    MARGIN_M = 2,              -- metres the circle reaches past the centre of an own field
    GUARD_M = 2,               -- metres the circle stays away from the centre of a field that is not its own
    PICK_SLACK_M = 4,          -- a work area placed this close outside a field's edge still counts as placed on that field
    POINT_MAX_M = 30,          -- a work area of at most this radius placed on a field always means that one field (a larger one only if it holds no other field's middle)
    IDLE_DAYS = 2,             -- own fields that cannot share one circle are taken in turn: move on when nobody has worked the current ones for this many game days
    UNWORKED_DAYS = 3,         -- safety: own fields need work and nobody has been on any of them for this many game days: widen the circle, then lift the limit until the work is done (0: never)
    SCAN_EVERY_TICKS = 10,     -- look for farmhouses and fields every this many ticks (a tick is 3 s)
    FORGET_AFTER_SCANS = 4,    -- a farmhouse or field that was there and is missing from this many looks in a row is forgotten
}
if Bridge.applySettings then Bridge.applySettings("farm_fields", CONFIG) end   -- the player's own values from data/settings.lua

local JOB_FARMER = 42                       -- buildingStats.job of the farmhouse (row 69 "Farmhouse")
local FILE = Bridge.data .. "farm_fields.lua"
local CROPS = { [0] = "fallow", [1] = "wheat", [2] = "flax", [3] = "barley", [7] = "rye", [15] = "oats" }
local NEEDS = { [0] = "nothing to do", [1] = "to be ploughed", [2] = "to be sown", [3] = "to be harvested",
                [4] = "to be fertilised", [5] = "growing", [6] = "to be carted", [7] = "to be ploughed or sown" }
local URGENCY = { [3] = 1, [2] = 2, [7] = 3, [1] = 4, [4] = 5, [6] = 6 }
local STALE_SECONDS = 60 * 24 * 3600        -- a record of a farmhouse not met for this long (real time) is dropped

Bridge.G.farm_fields = Bridge.G.farm_fields or {}
local S = Bridge.G.farm_fields
S.tickNo = S.tickNo or 0
S.farms = S.farms or {}          -- farmhouses found by the last look (plain values, no game objects)
S.fields = S.fields or {}        -- fields found by the last look
S.farmByPath = S.farmByPath or {}
S.seen = S.seen or {}            -- farmhouse key -> its work area as last seen { limited, x, y, z, range }
S.plan = S.plan or {}            -- farmhouse key -> the circle worked out for it
S.turn = S.turn or {}            -- farmhouse key -> whose turn it is where the own fields cannot share a circle
S.valve = S.valve or {}          -- farmhouse key -> the safety valve { since = day nobody was seen on its fields, stage }
S.audit = S.audit or {}          -- farmhouse key -> where its people were seen doing field work { own, other, since }
S.live = S.live or {}          -- farmhouse key -> met in this world
S.liveField = S.liveField or {}  -- field key -> met in this world
S.gone = S.gone or {}            -- key -> looks in a row it was missing from
S.hooked = S.hooked or {}
S.calls = S.calls or {}
S.moves = S.moves or 0           -- circles written
S.picks = S.picks or 0           -- placements by the player taken as a choice of field
S.writes = S.writes or 0         -- texts changed on a panel
S.rowsAdded = S.rowsAdded or 0

-- ---------------------------------------------------------------- side file
local function ser(v, ind)
    local t = type(v)
    if t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return "0" end
        if v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%d", v) end
        return string.format("%.17g", v)                               -- (in full: a work area is given back exactly)
    elseif t == "boolean" then return tostring(v)
    elseif t == "string" then return string.format("%q", v)
    elseif t == "table" then
        local keys = {}
        for k in pairs(v) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b)
            if type(a) == "number" and type(b) == "number" then return a < b end
            return tostring(a) < tostring(b)
        end)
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
        local chunk = load(text, "=farm_fields", "t", {})
        if chunk then
            local ok, t = pcall(chunk)
            if ok and type(t) == "table" then data = t end
        end
    end
    S.data = data
    return data
end

-- Per map: farms = { [farmhouse key] = { fields = { field key, ... }, info = { [field key] = { x, y, crop, morgen } },
--   before = the work area the player had, circle = the one written last, released = given back while switched off } }
local function levelData()
    local data = loadData()
    local level = S.levelName or tostring(Bridge.levelName() or "?")
    local D = data[level]
    if type(D) ~= "table" then D = {}; data[level] = D end
    if type(D.farms) ~= "table" then D.farms = {} end
    for key, rec in pairs(D.farms) do
        if type(rec) ~= "table" then D.farms[key] = nil
        else
            if type(rec.fields) ~= "table" then rec.fields = {} end
            if type(rec.info) ~= "table" then rec.info = {} end
        end
    end
    return D
end

local function save(now)
    if now then S.dirtyNow = true else S.dirty = true end
end

local function flush()
    if not (S.dirtyNow or (S.dirty and os.time() - (S.lastSave or 0) >= 60)) then return end
    Bridge.atomicWrite(FILE, "-- farm fields: per map, the fields each farmhouse was given and the work area it had before\nreturn " .. ser(S.data or {}, "") .. "\n")
    S.dirty, S.dirtyNow, S.lastSave = false, false, os.time()
end

-- ---------------------------------------------------------------- lookups
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end

-- Crash safety: no game object is kept between ticks. A look remembers each object's path (a string);
-- every tick finds the objects again by path, uses them, and lets go of them before it returns.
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

local function round(v) return math.floor(v + 0.5) end

local function cropName(c) return CROPS[tonumber(c) or -1] or ("crop " .. tostring(c)) end

-- "oats 0.6": a field as the player can recognise it on its own panel (crop and size in morgen)
local function describe(f)
    if type(f) ~= "table" then return "a field" end
    return cropName(f.crop) .. " " .. string.format("%.1f", tonumber(f.morgen) or 0)
end

local function listWords(t)
    if #t == 0 then return "" end
    if #t == 1 then return t[1] end
    return table.concat(t, ", ", 1, #t - 1) .. " and " .. t[#t]
end

-- building types that are farmhouses (read once per run from the game's table)
local function farmTypes()
    if S.farmTypes then return S.farmTypes end
    local types, n = {}, 0
    for _, t in ipairs(FindAllOf("DataTable") or {}) do
        if valid(t) and t:GetFullName():match("[^.]+$") == "buildingStats" then
            pcall(function()
                t:ForEachRow(function(name, row)
                    pcall(function()
                        if tonumber(row.job) == JOB_FARMER and row.isWork == true then
                            local id = tonumber(tostring(name))
                            if id then types[id] = true; n = n + 1 end
                        end
                    end)
                end)
            end)
        end
    end
    if n > 0 then S.farmTypes = types end
    return types
end

-- ---------------------------------------------------------------- geometry (all in the game's cm)
local function insidePoly(poly, px, py)
    local n, hit = #poly, false
    local j = n
    for i = 1, n do
        local a, b = poly[i], poly[j]
        if ((a[2] > py) ~= (b[2] > py)) and (px < (b[1] - a[1]) * (py - a[2]) / (b[2] - a[2]) + a[1]) then hit = not hit end
        j = i
    end
    return hit
end

local function edgeDistance(poly, px, py)
    local best = math.huge
    local n = #poly
    for i = 1, n do
        local a, b = poly[i], poly[i % n + 1]
        local vx, vy = b[1] - a[1], b[2] - a[2]
        local len2 = vx * vx + vy * vy
        local t = len2 > 0 and ((px - a[1]) * vx + (py - a[2]) * vy) / len2 or 0
        if t < 0 then t = 0 elseif t > 1 then t = 1 end
        local dx, dy = px - (a[1] + t * vx), py - (a[2] + t * vy)
        local d = math.sqrt(dx * dx + dy * dy)
        if d < best then best = d end
    end
    return best
end

-- the field of a region that a point lies on (or, with slack, right beside)
local function fieldAt(x, y, regionPath, slack)
    local hit
    for _, f in ipairs(S.fields) do
        if f.regionPath == regionPath and insidePoly(f.poly, x, y) then
            if not hit or f.morgen < hit.morgen then hit = f end
        end
    end
    if hit or not slack or slack <= 0 then return hit end
    local best
    for _, f in ipairs(S.fields) do
        if f.regionPath == regionPath then
            local d = edgeDistance(f.poly, x, y)
            if d <= slack and (not best or d < best) then hit, best = f, d end
        end
    end
    return hit
end

-- the smallest circle around a few points { x, y } (every pair and triple is tried: the lists are short)
local function smallestCircle(pts)
    local n = #pts
    if n == 0 then return nil end
    local ox, oy = pts[1].x, pts[1].y
    if n == 1 then return ox, oy, 0 end
    local bx, by, br
    local function try(x, y, r)
        if not x or (br and r >= br) then return end
        local lim = (r + 0.5) * (r + 0.5)
        for _, p in ipairs(pts) do
            local dx, dy = p.x - ox - x, p.y - oy - y
            if dx * dx + dy * dy > lim then return end
        end
        bx, by, br = x, y, r
    end
    for i = 1, n - 1 do
        local ax, ay = pts[i].x - ox, pts[i].y - oy
        for j = i + 1, n do
            local qx, qy = pts[j].x - ox, pts[j].y - oy
            try((ax + qx) / 2, (ay + qy) / 2, math.sqrt((ax - qx) ^ 2 + (ay - qy) ^ 2) / 2)
            for k = j + 1, n do
                local cx, cy = pts[k].x - ox, pts[k].y - oy
                local d = 2 * (ax * (qy - cy) + qx * (cy - ay) + cx * (ay - qy))
                if math.abs(d) > 1e-6 then
                    local a2, q2, c2 = ax * ax + ay * ay, qx * qx + qy * qy, cx * cx + cy * cy
                    local ux = (a2 * (qy - cy) + q2 * (cy - ay) + c2 * (ay - qy)) / d
                    local uy = (a2 * (cx - qx) + q2 * (ax - cx) + c2 * (qx - ax)) / d
                    try(ux, uy, math.sqrt((ax - ux) ^ 2 + (ay - uy) ^ 2))
                end
            end
        end
    end
    if not bx then return nil end
    return bx + ox, by + oy, br
end

-- ---------------------------------------------------------------- the work area of a building
local function readArea(b)
    local c = b.workAreaCenter
    return { limited = b.workAreaLimited == true, x = c.X, y = c.Y, z = c.Z, range = b.workAreaRange }
end

local function copyArea(a)
    if type(a) ~= "table" then return { limited = false, x = 0, y = 0, z = 0, range = 0 } end
    return { limited = a.limited == true, x = tonumber(a.x) or 0, y = tonumber(a.y) or 0, z = tonumber(a.z) or 0, range = tonumber(a.range) or 0 }
end

local function sameCircle(a, b)
    return math.abs(a.x - b.x) < 1 and math.abs(a.y - b.y) < 1 and math.abs((a.range or a.r) - (b.range or b.r)) < 1
end

local function sameArea(a, b)
    if a.limited ~= b.limited then return false end
    return sameCircle(a, b)
end

-- put back exactly what was there (the game's reset moves the centre onto the building: the numbers the
-- player had are written back over it)
local function writeArea(b, a)
    a = copyArea(a)
    if a.limited then
        b:setWorkArea({ X = a.x, Y = a.y, Z = a.z }, a.range)
    else
        b:resetWorkArea()
        b.workAreaCenter = { X = a.x, Y = a.y, Z = a.z }
        b.workAreaRange = a.range
        b.workAreaRangeSq = a.range * a.range
    end
end

local function areaWords(a)
    if type(a) ~= "table" then return "not known" end
    if not a.limited then return "no limit" end
    return string.format("a circle of %.0f m radius", (tonumber(a.range) or 0) / 100)
end

-- ---------------------------------------------------------------- the look at the town
local function infoOf(f)
    return { x = round(f.x), y = round(f.y), crop = f.crop, morgen = round(f.morgen * 100) / 100 }
end

local function readNeed(f, o)
    local act = tonumber(o:GetCurrentFieldActivityFilteredByCompletion()) or 0
    local workers = #o.unitCache_farmingTasks
    f.act, f.workers = act, workers
    f.need = (act ~= 0 and act ~= 5) or workers > 0
    f.crop = tonumber(o:getCropType()) or 0
end

local function inList(list, key)
    for i, k in ipairs(list) do if k == key then return i end end
    return nil
end

local function scan()
    S.lastScan = S.tickNo
    S.rescan = false
    local farms, fields, byPath = {}, {}, {}
    local eng = FindFirstOf("MyRTSMultiEngineCPP_BP_C")
    local pc = FindFirstOf("PlayerController")
    local pawn = Bridge.playerPawn and Bridge.playerPawn() or (valid(pc) and pc.Pawn or nil)   -- (not the controller's: that is a villager in walk-about mode)
    if not valid(eng) or not valid(pawn) then
        S.world, S.levelName, S.enginePath = false, nil, nil
        S.farms, S.fields, S.farmByPath = farms, fields, byPath
        return
    end
    local buildings = FindAllOf("SMBuildingMaster")
    if not buildings or #buildings == 0 then
        S.world, S.levelName, S.enginePath = false, nil, nil
        S.farms, S.fields, S.farmByPath = farms, fields, byPath
        return
    end
    -- another world than last time (a save was loaded): nothing seen before counts any more
    local enginePath = pathOf(eng)
    if enginePath ~= S.enginePath then
        S.seen, S.plan, S.turn, S.valve, S.audit, S.live, S.liveField, S.gone = {}, {}, {}, {}, {}, {}, {}, {}
        S.enginePath = enginePath
    end
    S.world = true
    S.levelName = tostring(Bridge.levelName() or "?")
    local tc = FindFirstOf("TemporalComponent")
    S.tcPath = valid(tc) and pathOf(tc) or nil
    local mine = pawn:GetAddress()
    local types = farmTypes()

    for _, b in ipairs(buildings) do
        pcall(function()
            if not b:IsValid() then return end
            if not types[tonumber(b.Data.bType) or -1] then return end
            local owner = b.ownerPawn
            if not valid(owner) or owner:GetAddress() ~= mine then return end
            local path = pathOf(b)
            if not path then return end
            local loc = b:K2_GetActorLocation()
            local region = b.Region
            local hasRegion = valid(region)
            local farm = {
                path = path, x = loc.X, y = loc.Y, z = loc.Z,
                key = "farm@" .. round(loc.X / 100) .. "," .. round(loc.Y / 100),
                regionPath = hasRegion and pathOf(region) or "?",
                regionName = hasRegion and region.regionName:ToString() or "?",
                built = b.Data.constructed == true,
                families = tonumber(b.numActiveWorkerFamilies) or 0,
            }
            farms[#farms + 1] = farm
            byPath[path] = farm
        end)
    end
    table.sort(farms, function(a, b) return a.key < b.key end)

    local fa = eng.fieldArr
    local n = 0
    pcall(function() n = #fa end)
    for i = 1, n do
        pcall(function()
            local o = fa[i]
            if not valid(o) then return end
            local owner = o.ownerPawn
            if not valid(owner) or owner:GetAddress() ~= mine then return end
            local path = pathOf(o)
            if not path then return end
            local loc = o:K2_GetActorLocation()
            local poly, reach = {}, 0
            local pts = o.FieldPoints
            for k = 1, #pts do
                local p = pts[k]
                local px, py = p.X, p.Y
                poly[#poly + 1] = { px, py }
                local d = math.sqrt((px - loc.X) ^ 2 + (py - loc.Y) ^ 2)
                if d > reach then reach = d end
            end
            if #poly < 3 then return end
            local region = o.Region
            local f = {
                path = path, x = loc.X, y = loc.Y, z = loc.Z, poly = poly, reach = reach,
                key = "field@" .. round(loc.X / 100) .. "," .. round(loc.Y / 100),
                regionPath = valid(region) and pathOf(region) or "?",
                morgen = tonumber(o:GetFieldSizeInMorgen()) or 0,
                crop = 0, act = 0, workers = 0, need = false,
            }
            readNeed(f, o)
            fields[#fields + 1] = f
        end)
    end

    -- keep what the last look knew about a farmhouse (what it was told, what it is doing)
    local old = {}
    for _, farm in ipairs(S.farms or {}) do old[farm.key] = farm end
    for _, farm in ipairs(farms) do
        local o = old[farm.key]
        if o then farm.state, farm.note = o.state, o.note end
    end
    S.farms, S.fields, S.farmByPath = farms, fields, byPath

    -- the records against what exists: a field that was redrawn is found again by where it lay, a field or
    -- farmhouse that was there in this world and is gone is forgotten after a few looks
    local D = levelData()
    local now = os.time()
    local alive, byKey = {}, {}
    for _, farm in ipairs(farms) do alive[farm.key] = farm end
    for _, f in ipairs(fields) do byKey[f.key] = f end
    for key, rec in pairs(D.farms) do
        local farm = alive[key]
        if farm then
            S.live[key], S.gone[key] = true, nil
            if not rec.lastSeen or now - rec.lastSeen > 86400 then rec.lastSeen = now; save(false) end
            for i = #rec.fields, 1, -1 do
                local fk = rec.fields[i]
                local f = byKey[fk]
                if f then
                    S.liveField[fk], S.gone[fk] = true, nil
                    local info = rec.info[fk]
                    if type(info) ~= "table" or info.crop ~= f.crop then rec.info[fk] = infoOf(f); save(false) end
                else
                    local info = rec.info[fk]
                    local nf = type(info) == "table" and fieldAt(tonumber(info.x) or 0, tonumber(info.y) or 0, farm.regionPath) or nil
                    if nf then
                        -- redrawn: the field that now lies where its middle was takes its place
                        rec.info[fk] = nil
                        if inList(rec.fields, nf.key) then table.remove(rec.fields, i)
                        else rec.fields[i] = nf.key; rec.info[nf.key] = infoOf(nf) end
                        farm.note = "a field of its own was redrawn: " .. describe(nf) .. " is kept in its place"
                        S.plan[key] = nil
                        save(true)
                    elseif S.liveField[fk] then
                        S.gone[fk] = (S.gone[fk] or 0) + 1
                        if S.gone[fk] >= CONFIG.FORGET_AFTER_SCANS then
                            table.remove(rec.fields, i)
                            rec.info[fk] = nil
                            farm.note = "a field of its own (" .. describe(info) .. ") no longer exists: taken off its list"
                            S.plan[key], S.gone[fk], S.liveField[fk] = nil, nil, nil
                            save(true)
                        end
                    end
                end
            end
        elseif S.live[key] then
            S.gone[key] = (S.gone[key] or 0) + 1
            if S.gone[key] >= CONFIG.FORGET_AFTER_SCANS then
                D.farms[key] = nil
                S.gone[key], S.live[key], S.seen[key], S.plan[key], S.turn[key], S.valve[key] = nil, nil, nil, nil, nil, nil
                save(true)
            end
        elseif rec.lastSeen and now - rec.lastSeen > STALE_SECONDS then
            -- not met in this world, nor anywhere for a long time. Still only after a few looks in a row: the
            -- first look after a load can come up short, and a list dropped by mistake cannot be had back
            S.gone[key] = (S.gone[key] or 0) + 1
            if S.gone[key] >= CONFIG.FORGET_AFTER_SCANS then
                D.farms[key] = nil
                S.gone[key] = nil
                save(false)
            end
        end
    end
end

-- ---------------------------------------------------------------- where the circle goes
-- The rule relied on (see the header): a field is inside a work area when its centre, the field's actor
-- location, is inside the circle. So a circle holds exactly the fields whose centres it holds.
-- (2026-12-13: the game's code tests exactly that one point per field; that the point is the field's middle is
-- measured in play, not read from the code.)
local function urgency(f) return f.need and (URGENCY[f.act] or 7) or 9 end

local function planFor(farm, own, others, wide)
    local M, Gd = CONFIG.MARGIN_M * 100, CONFIG.GUARD_M * 100
    local turn = S.turn[farm.key]
    if not turn then turn = {}; S.turn[farm.key] = turn end
    local order = {}
    for _, f in ipairs(own) do
        f.d = math.sqrt((f.x - farm.x) ^ 2 + (f.y - farm.y) ^ 2)
        order[#order + 1] = f
    end
    table.sort(order, function(a, b)
        local ua, ub = urgency(a), urgency(b)
        if ua ~= ub then return ua < ub end
        if a.d ~= b.d then return a.d < b.d end
        return a.key < b.key
    end)
    -- the field the circle is built around: the most pressing one, but the one it was built around last
    -- time for as long as that still needs work (no hopping between fields)
    local seed = order[1]
    local anyNeed = seed.need == true
    if anyNeed and turn.seed then
        for _, f in ipairs(order) do if f.key == turn.seed and f.need then seed = f end end
    end
    -- nobody has worked the fields in the circle for days while another own field waits: its turn
    local today = S.day
    if anyNeed and today and type(turn.group) == "table" then
        local worked, waiting = false, nil
        for _, f in ipairs(order) do
            if turn.group[f.key] then
                if f.workers > 0 then worked = true end
            elseif f.need and not waiting then waiting = f end
        end
        if worked or not turn.workedDay or today < turn.workedDay then turn.workedDay = today end
        if waiting and today - turn.workedDay >= CONFIG.IDLE_DAYS then
            seed = waiting
            turn.workedDay = today
        end
    end
    turn.seed = seed.key

    local parts = { seed.key, "|" }
    for _, f in ipairs(order) do parts[#parts + 1] = f.key .. (f.need and "!" or "") end
    parts[#parts + 1] = "|"
    for _, o in ipairs(others) do parts[#parts + 1] = o.key end
    parts[#parts + 1] = "|" .. M .. "," .. Gd .. (wide and ",wide" or "")
    local hash = table.concat(parts, ";")
    local cached = S.plan[farm.key]
    if cached and cached.hash == hash then return cached end

    local function clear(x, y, r)
        local lim = (r + Gd) * (r + Gd)
        for _, o in ipairs(others) do
            if (o.x - x) ^ 2 + (o.y - y) ^ 2 <= lim then return false, o end
        end
        return true
    end
    local group, cx, cy = { seed }, seed.x, seed.y
    local waiting = {}
    for _, f in ipairs(order) do
        if f ~= seed then
            local pts = {}
            for _, g in ipairs(group) do pts[#pts + 1] = g end
            pts[#pts + 1] = f
            local x, y, r = smallestCircle(pts)
            local ok, by = false, nil
            if x then ok, by = clear(x, y, r + M) end
            if ok then group, cx, cy = pts, x, y
            else waiting[#waiting + 1] = { f = f, by = by } end
        end
    end

    -- the radius: every centre in the group inside (with the margin), no other centre inside (with the
    -- guard), and between those two as wide as the fields themselves so that the circle looks like them
    local z = 0
    for _, g in ipairs(group) do z = z + g.z end
    z = z / #group
    local need, show = 0, 0
    for _, g in ipairs(group) do
        local d2 = math.sqrt((g.x - cx) ^ 2 + (g.y - cy) ^ 2)
        local d3 = math.sqrt(d2 * d2 + (g.z - z) ^ 2)
        if d3 > need then need = d3 end
        if d2 + g.reach > show then show = d2 + g.reach end
    end
    need = need + M
    local free = math.huge
    for _, o in ipairs(others) do
        local d = math.sqrt((o.x - cx) ^ 2 + (o.y - cy) ^ 2) - Gd
        if d < free then free = d end
    end
    local r = math.max(need, math.min(show, free))
    local tight = false
    if wide then
        -- (the safety valve, see manage: the whole outline of the own fields, whatever else that takes in)
        r = math.max(need, show)
    elseif r >= free + Gd then                          -- (only if two centres lie within the margin of each other)
        r = math.max(50, (free + Gd) / 2)
        tight = true
    end

    local names, set, keys = {}, {}, {}
    for _, g in ipairs(group) do names[#names + 1] = describe(g); set[g.key] = true; keys[#keys + 1] = g.key end
    local why
    if #waiting == 0 then
        why = (#own == 1) and ("covers its own field (" .. names[1] .. ")") or ("covers all " .. #own .. " own fields")
    else
        local w, pressing = {}, 0
        for _, x in ipairs(waiting) do
            w[#w + 1] = describe(x.f)
            if x.f.need then pressing = pressing + 1 end
        end
        why = "covers " .. listWords(names) .. "; " .. listWords(w) .. (#w == 1 and " waits its turn" or " wait their turn") ..
            ": one circle over all of them would take in " .. describe(waiting[1].by) .. ", which is not this farmhouse's" ..
            (pressing > 0 and (" (" .. pressing .. " of the waiting " .. (pressing == 1 and "has" or "have") .. " work now)") or "")
    end
    if tight then why = why .. "; another field's centre lies right beside it and cannot be kept out" end
    if wide then why = why .. "; widened to the whole outline of these fields because nobody worked them" end
    local waitKeys = {}
    for _, x in ipairs(waiting) do waitKeys[#waitKeys + 1] = x.f.key end

    local plan = { hash = hash, x = round(cx), y = round(cy), z = round(z), range = round(r), group = keys, waiting = waitKeys, why = why }
    S.plan[farm.key] = plan
    turn.group = set
    if not turn.workedDay then turn.workedDay = today end
    return plan
end

-- Keep the farmhouse's circle on its own fields.
--
-- The safety valve: this module must never be the reason a crop is lost. If own fields have pressing work
-- (ploughing, sowing or harvest, by the game's own measure), the farmhouse is built, awake and has families,
-- and yet nobody has been on any of its own fields for UNWORKED_DAYS game days, the circle is first widened
-- to the whole outline of the fields in it (stage 1) and, if still nobody comes, the limit is lifted
-- altogether until that work is done (stage 2). Both are said in the status.
local function manage(farm, b, rec, cur)
    local key = farm.key
    local mine = {}
    for _, k in ipairs(rec.fields) do mine[k] = true end
    local own, others = {}, {}
    for _, f in ipairs(S.fields) do
        if f.regionPath == farm.regionPath then
            if mine[f.key] then own[#own + 1] = f else others[#others + 1] = f end
        end
    end
    if #own == 0 then
        -- none of its own fields is there right now (deleted or redrawn: the next looks sort that out);
        -- the circle is left where it is
        farm.state = "none of its own fields can be found: the work area is left where it is"
        return
    end
    local pressing, worked = false, false
    for _, f in ipairs(own) do
        local o = find(f.path)
        if o then readNeed(f, o) else S.rescan = true end
        if f.workers > 0 then worked = true end
        if f.act == 1 or f.act == 2 or f.act == 3 or f.act == 7 then pressing = true end
    end

    local v = S.valve[key]
    if not v then v = {}; S.valve[key] = v end
    local today = S.day
    local able = farm.built and not farm.asleep and (farm.families or 0) > 0
    if not pressing then
        v.stage, v.since = nil, today
    elseif worked or not able or not today or not v.since or today < v.since then
        v.since = today
    elseif CONFIG.UNWORKED_DAYS > 0 and today - v.since >= CONFIG.UNWORKED_DAYS and (v.stage or 0) < 2 then
        v.stage = (v.stage or 0) + 1
        v.since = today
        S.valveTrips = (S.valveTrips or 0) + 1
        farm.note = v.stage == 1
            and ("SAFETY: nobody worked its own fields for " .. CONFIG.UNWORKED_DAYS .. " days although they need work: the circle was widened to their whole outline")
            or "SAFETY: still nobody worked its own fields: the limit is lifted until that work is done"
    end
    farm.unworkedDays = (pressing and able and today and v.since) and (today - v.since) or 0
    farm.safety = v.stage

    if v.stage == 2 then
        if cur.limited then
            b:resetWorkArea()
            rec.circle = nil
            S.moves = S.moves + 1
        end
        if not rec.lifted then rec.lifted = true; save(true) end
        farm.state = "SAFETY: nobody worked its own fields although they need work, so the limit is lifted until that work is done (meanwhile the game hands out every field in reach)"
        return
    end
    if rec.lifted then rec.lifted = nil; save(true) end

    local plan = planFor(farm, own, others, v.stage == 1)
    if not cur.limited or not sameCircle(cur, plan) then
        b:setWorkArea({ X = plan.x, Y = plan.y, Z = plan.z }, plan.range)
        local now = readArea(b)
        rec.circle = { x = now.x, y = now.y, z = now.z, range = now.range }
        S.moves = S.moves + 1
        S.audit[key] = { own = 0, other = 0, since = today }           -- (what its people do is counted afresh from tomorrow)
        save(true)
    elseif type(rec.circle) ~= "table" or not sameCircle(cur, rec.circle) then
        rec.circle = { x = cur.x, y = cur.y, z = cur.z, range = cur.range }
        save(false)
    end
    farm.state = plan.why
end

-- Evidence, gathered while it works (on each look at the town, not each tick): who is on which field.
-- Every unit the game lists as working a field (people, and an ox at the plough) has a workplace. Where that
-- is a farmhouse with own fields, the field is either one inside its circle or it is not. Counted from the
-- day after the circle last moved (work begun before that is finished first). Shown by the status.
local function audit(D)
    local today = S.day
    if not today then return end
    for _, f in ipairs(S.fields) do
        local o = find(f.path)
        if o then
            local cache = o.unitCache_farmingTasks
            for j = 1, #cache do
                local u = cache[j]
                if valid(u) then
                    local wp = u:getWorkplace()
                    local farm = valid(wp) and S.farmByPath[pathOf(wp) or ""] or nil
                    local rec = farm and D.farms[farm.key] or nil
                    local plan = farm and S.plan[farm.key] or nil
                    if rec and plan and #rec.fields > 0 and not rec.released and not rec.lifted then
                        local a = S.audit[farm.key]
                        if not a then a = { own = 0, other = 0, since = today }; S.audit[farm.key] = a end
                        if today > (a.since or today) then
                            if inList(plan.group, f.key) then a.own = a.own + 1
                            else
                                a.other = a.other + 1
                                a.lastOther = describe(f) .. (inList(rec.fields, f.key) and " (an own field that is waiting its turn)" or " (not its own)")
                                a.lastOtherDay = today
                            end
                        end
                    end
                end
            end
        end
    end
end

-- What the player meant by placing a work area (centre and radius):
--   "point"  it lies on a field and is small (POINT_MAX_M), or holds the centre of no other field: that one
--            field is meant
--   "area"   it holds the centres of other fields as well: an ordinary work area over those fields
--   "off"    neither
-- Returns the kind, the field under the centre (or nil) and the fields whose centres are inside.
local function placement(farm, area)
    local under = fieldAt(area.x, area.y, farm.regionPath, CONFIG.PICK_SLACK_M * 100)
    local inside, others = {}, 0
    local r2 = area.range * area.range
    for _, f in ipairs(S.fields) do
        if f.regionPath == farm.regionPath and (f.x - area.x) ^ 2 + (f.y - area.y) ^ 2 <= r2 then
            inside[#inside + 1] = f
            if f ~= under then others = others + 1 end
        end
    end
    if under and area.range <= CONFIG.POINT_MAX_M * 100 then return "point", under, inside end
    if others > 0 then return "area", under, inside end
    if under then return "point", under, inside end
    return "off", nil, inside
end

-- The player placed the work area of a farmhouse that has own fields.
local function placedOnOwn(farm, rec, cur)
    local kind, f, inside = placement(farm, cur)
    if kind == "point" then
        local at = inList(rec.fields, f.key)
        if at then
            table.remove(rec.fields, at)
            rec.info[f.key] = nil
            farm.note = "you placed the work area on " .. describe(f) .. ", one of its own fields: taken off its list"
        else
            rec.fields[#rec.fields + 1] = f.key
            rec.info[f.key] = infoOf(f)
            S.liveField[f.key] = true
            farm.note = "you placed the work area on " .. describe(f) .. ": added to its own fields"
        end
    elseif kind == "area" then
        rec.fields, rec.info = {}, {}
        for _, g in ipairs(inside) do
            rec.fields[#rec.fields + 1] = g.key
            rec.info[g.key] = infoOf(g)
            S.liveField[g.key] = true
        end
        farm.note = #inside == 1 and "you drew a work area over one field: it is now this farmhouse's one own field"
            or ("you drew a work area over " .. #inside .. " fields: exactly those are now its own fields")
    else
        farm.note = "you placed the work area off any field: its own fields are unchanged (a small area on a field adds or removes that field; switching the limit off forgets them)"
        return
    end
    S.picks = S.picks + 1
    S.plan[farm.key], S.valve[farm.key], S.turn[farm.key] = nil, nil, nil
    rec.lifted = nil
    save(true)
end

local function checkFarmBody(farm, b, D)
    local key = farm.key
    local cur = readArea(b)
    local rec = D.farms[key]
    local seen = S.seen[key]
    farm.built = b.Data.constructed == true
    farm.asleep = b.sleep == true
    farm.families = tonumber(b.numActiveWorkerFamilies) or 0

    if not CONFIG.ENABLED then
        if rec and not rec.released then
            if type(rec.before) == "table" and (#rec.fields > 0 or rec.circle) then writeArea(b, rec.before) end
            rec.released, rec.circle, rec.lifted = true, nil, nil
            S.plan[key], S.turn[key], S.valve[key] = nil, nil, nil
            save(true)
        end
        farm.state = "switched off: the work area is as you set it yourself (" .. areaWords(readArea(b)) .. ")"
        return
    end

    if rec and rec.released then
        -- switched on again: what the farmhouse has now is what the player set in the meantime
        rec.released = nil
        rec.before = copyArea(cur)
        rec.circle = nil
        seen = nil
        save(true)
    end

    if rec and #rec.fields > 0 then
        if not cur.limited and seen and seen.limited and not rec.lifted then
            -- the player switched the limit off: the list is forgotten and the game decides again
            D.farms[key] = nil
            S.plan[key], S.turn[key], S.valve[key] = nil, nil, nil
            farm.note = "you switched the limit off: its own fields are forgotten and the game decides again"
            farm.state = "not limited: works every field in its reach"
            save(true)
            return
        end
        local placed = cur.limited and seen ~= nil and
            ((type(rec.circle) == "table" and not sameCircle(cur, rec.circle)) or (rec.circle == nil and not seen.limited))
        if placed then
            -- the circle is not where this module put it: the player placed it
            if CONFIG.PICK_BY_PLACING then placedOnOwn(farm, rec, cur)
            else farm.note = "you moved the work area, but it is kept on this farmhouse's own fields (switch the limit off to let the game decide again)" end
        end
        if #rec.fields == 0 then
            -- the last own field was taken off: back to what the player had before
            writeArea(b, rec.before)
            D.farms[key] = nil
            S.plan[key], S.turn[key], S.valve[key] = nil, nil, nil
            farm.state = "no own fields any more: the work area is as you had it before (" .. areaWords(rec.before) .. ")"
            save(true)
            return
        end
        if type(rec.before) ~= "table" then rec.before = copyArea(nil); save(false) end
        manage(farm, b, rec, cur)
        return
    end

    if rec then
        -- a record without fields: its last own field no longer exists and the look at the town took it off
        -- the list. If the farmhouse still has what this module gave it (its circle, or no limit from the safety
        -- valve), it gets back what the player had before, as when the last field is taken off by hand. Left
        -- alone, the circle would stay on the vanished field and the farmhouse would work no field at all.
        local oursNow = rec.lifted == true and not cur.limited
        if not oursNow and type(rec.circle) == "table" and cur.limited then
            local okc, same = pcall(sameCircle, cur, rec.circle)
            oursNow = okc and same == true
        end
        if oursNow and type(rec.before) == "table" then
            writeArea(b, rec.before)
            D.farms[key] = nil
            S.plan[key], S.turn[key], S.valve[key] = nil, nil, nil
            farm.state = "no own fields any more: the work area is as you had it before (" .. areaWords(rec.before) .. ")"
            save(true)
            return
        end
        D.farms[key] = nil
        save(false)
    end
    if CONFIG.PICK_BY_PLACING and seen and cur.limited and not sameArea(cur, seen) then
        -- a farmhouse without own fields had its work area placed. An ordinary area over several fields is
        -- left to the game. A small one on a single field starts the list: that field, and with it the
        -- fields the farmhouse's own work area held until now (so that nothing it worked is dropped)
        local kind, f = placement(farm, cur)
        if kind == "point" then
            local list, info = {}, {}
            if seen.limited then
                local r2 = seen.range * seen.range
                for _, g in ipairs(S.fields) do
                    if g.regionPath == farm.regionPath and (g.x - seen.x) ^ 2 + (g.y - seen.y) ^ 2 <= r2 then
                        list[#list + 1] = g.key
                        info[g.key] = infoOf(g)
                    end
                end
            end
            local had, already = #list, info[f.key] ~= nil
            if not already then list[#list + 1] = f.key; info[f.key] = infoOf(f) end
            rec = { fields = list, info = info, before = copyArea(seen), lastSeen = os.time() }
            D.farms[key] = rec
            S.live[key] = true
            for _, k in ipairs(list) do S.liveField[k] = true end
            S.picks = S.picks + 1
            S.plan[key], S.turn[key], S.valve[key] = nil, nil, nil
            local held = had == 1 and "the one field its work area held" or ("the " .. had .. " fields its work area held")
            if had == 0 then
                farm.note = "you placed the work area on " .. describe(f) .. ": it is now this farmhouse's one own field"
            elseif already then
                farm.note = "you placed the work area on " .. describe(f) .. ": " .. held .. (had == 1 and " is now kept as its own field" or " are now kept as its own fields")
            else
                farm.note = "you placed the work area on " .. describe(f) .. ": added to " .. held .. "; " .. (had == 1 and "both" or "all") .. " are now its own fields"
            end
            save(true)
            manage(farm, b, rec, cur)
            return
        end
        farm.note = nil
    end
    farm.state = cur.limited and ("limited by your own work area (" .. areaWords(cur) .. "); no own fields chosen")
        or "not limited: works every field in its reach"
end

-- One farmhouse: has the player done something with its work area, and is the circle where it should be?
local function checkFarm(farm, b, D)
    if S.busy then return end                                          -- (never from inside itself: writing the area may make the panel redraw)
    S.busy = true
    local ok, err = pcall(checkFarmBody, farm, b, D)
    local oks = pcall(function() S.seen[farm.key] = readArea(b) end)
    S.busy = false
    if not ok then
        farm.state = "nothing done: " .. tostring(err)
        S.lastError = tostring(err)
    end
    return ok and oks
end

-- ---------------------------------------------------------------- the farmhouse's panel
-- Checked live: the panel of a selected building (Inventory_C) has a work-area row, W_InventoryTab_WorkArea_C:
-- an icon, the text WorkAreaText ("Unlimited Work Area" / "Limited Work Area", written by its
-- updateWorkAreaLabel) and the two buttons (set, reset). Its People tab (W_InventoryTab_People_C) ends in the
-- box PeopleSection_VB, where other modules add rows of the game's own kind (YieldModifierEntryWidget_C).
--   work-area row   the game's own words, then on a second line ours. Everything from the line break on is
--                   ours and is rewritten each time, so it is never there twice.
--   People tab      one row "Own fields": which fields, and how to choose them. Marked with Type ROW_MARK;
--                   found again by that mark, replaced only when its words are not what they should be.
local TAB_DIR = "/Game/ManorLords/UI/Widgets/Widgets_Inventory/"
local AREA_TAB = TAB_DIR .. "W_InventoryTab_WorkArea.W_InventoryTab_WorkArea_C"
local PEOPLE_TAB = TAB_DIR .. "W_InventoryTab_People.W_InventoryTab_People_C"
local ENTRY_CLASS = TAB_DIR .. "Production/YieldModifierEntryWidget.YieldModifierEntryWidget_C"
local ROW_ICON = "/Game/ManorLords/UI/Icons/Flat/ui_icon_yield.ui_icon_yield"
local ROW_MARK = "DomesdayFarmFields"
local LINE_MARK = "\n"
local HOOKS = {
    { key = "area:updateWorkAreaLabel", path = AREA_TAB .. ":updateWorkAreaLabel", kind = "area" },
    { key = "ppl:RebuildPeopleList",    path = PEOPLE_TAB .. ":RebuildPeopleList", kind = "people" },
}

local function recOf(farm)
    if not farm or not S.world then return nil end
    local rec = levelData().farms[farm.key]
    if rec and #rec.fields > 0 and not rec.released then return rec end
    return nil
end

-- the panel's words in the player's language (plugins\farm_fields\lang\<lang>.lua); English with the {names} filled
-- without the layer. (The status notes and the records stay English: describe, farm.note.)
local function T(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "farm_fields"); if ok and type(r) == "string" then return r end end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end

-- "wheat (0.6 morgen)": a field as the player can recognise it on its own panel (the crop's name is one of CROPS)
local function fieldWord(f)
    if type(f) ~= "table" then return T("a field") end
    return T("{crop} ({size} morgen)", { crop = T(cropName(f.crop)), size = string.format("%.1f", tonumber(f.morgen) or 0) })
end
local function fieldWords(rec, limit)
    local names = {}
    for i, k in ipairs(rec.fields) do
        if i > limit then break end
        names[#names + 1] = fieldWord(rec.info[k])
    end
    local more = #rec.fields - #names
    local list = table.concat(names, ", ")
    if more > 0 then return T("{list} and {n} more", { list = list, n = more }) end
    return list
end

-- the second line of the work-area row (short: the row is narrow)
local function areaLine(farm)
    if not (CONFIG.ENABLED and CONFIG.SHOW_ON_PANEL) or not farm then return nil end
    local rec = recOf(farm)
    if not rec then return nil end
    -- (no wider than the game's own "Unlimited Work Area": the two buttons after it must stay where they are)
    local n = 0
    for _, f in ipairs(S.fields) do if f.regionPath == farm.regionPath then n = n + 1 end end
    if n >= #rec.fields and n > 0 then return T("Own fields: {n} of {all}", { n = #rec.fields, all = n }) end
    return T("Own fields: {n}", { n = #rec.fields })
end

-- the row on the People tab: { type, name, effect }
local function peopleRow(farm)
    if not (CONFIG.ENABLED and CONFIG.SHOW_ON_PANEL) or not farm then return nil end
    local rec = recOf(farm)
    if rec then
        local effect = T("Works only these fields")
        if CONFIG.PICK_BY_PLACING then effect = T("Place a small work area on a field to add or remove it") end
        -- fields that lie apart are worked in turn: say so while some of them wait (the plan of the last tick)
        local plan = S.plan[farm.key]
        if type(plan) == "table" and type(plan.group) == "table" and type(plan.waiting) == "table" and #plan.waiting > 0 then
            effect = T("In turn: {now} now, {waiting} waiting", { now = #plan.group, waiting = #plan.waiting })
        end
        if rec.lifted then effect = T("Nobody worked these fields, so the farmhouse may work any field until that work is done") end
        -- (three fields by name: with "(0.6 morgen)" after each, a fourth would not fit the row)
        return { type = T("Own fields"), name = fieldWords(rec, 3), effect = effect }
    end
    if not CONFIG.PICK_BY_PLACING then return nil end
    return { type = T("Own fields"), name = T("None chosen"), effect = T("Place a small work area on a field to choose it") }
end

local function syncAreaTab(tab, fromGame)
    if not valid(tab) then return end
    local b = tab.building
    if not valid(b) then return end
    local farm = S.farmByPath[pathOf(b) or ""]
    -- (This hook only writes the line of text. A placement is noticed by the tick, within three seconds: acting
    -- on it from here could, right after a load, mistake the save's own work area for a fresh placement.)
    local tb = tab.WorkAreaText
    if not valid(tb) then return end
    local cur = tb:GetText():ToString()
    local at = cur:find(LINE_MARK, 1, true)
    local base = at and cur:sub(1, at - 1) or cur
    local line = areaLine(farm)
    local want = line and (base .. LINE_MARK .. line) or base
    if want ~= cur then
        tb:SetText(FText(want))
        S.writes = S.writes + 1
    end
    S.lastAreaText = want
end

local function isEntry(c)
    local ok, yes = pcall(function() return c:GetClass():GetFullName():find("YieldModifierEntryWidget_C", 1, true) ~= nil end)
    return ok and yes == true
end

local function innerText(box)
    if not valid(box) then return nil end
    local tb = box.TextBlock_16
    if not valid(tb) then return nil end
    return tb
end

local function rowWords(c)
    local name, effect = "?", "?"
    local tb = innerText(c.modifierName)
    if tb then name = tb:GetText():ToString() end
    tb = innerText(c.ModifierEffect)
    if tb then effect = tb:GetText():ToString() end
    return name, effect
end

local function makeRow(row)
    local cls = StaticFindObject(ENTRY_CLASS)
    local lib = StaticFindObject("/Script/UMG.Default__WidgetBlueprintLibrary")
    local pc = FindFirstOf("PlayerController")
    if not (valid(cls) and valid(lib) and valid(pc)) then return nil end
    local e = lib:Create(pc, cls, pc)
    if not valid(e) then return nil end
    local icon = StaticFindObject(ROW_ICON)
    if not valid(icon) then icon = nil end
    -- the game's own way of filling a row, then our words in place of its (a key without a translation shows as itself)
    e:InitEntry(FName("Maintenance"), icon, FName("Double"), FName("CraftingSpeed"), "0", true)
    local mn = e.modifierName
    if valid(mn) then mn:changeText(FName(row.name)) end
    local me = e.ModifierEffect
    if valid(me) then me:changeText(FName(row.effect)) end
    local mt = e.ModifierType
    if valid(mt) then mt:SetText(FText(row.type)) end
    -- the row has no number: the "0%" and the colon before it are not shown
    local mv, colon = e.ModifierValue, e.Colon
    if valid(mv) then mv:SetVisibility(1) end
    if valid(colon) then colon:SetVisibility(1) end
    e.Type = FName(ROW_MARK)
    return e
end

local function syncPeopleTab(tab)
    if not valid(tab) then return end
    local box = tab.PeopleSection_VB
    if not valid(box) then return end
    local b = tab.building
    local farm = valid(b) and S.farmByPath[pathOf(b) or ""] or nil
    local want = peopleRow(farm)
    local ours, same = {}, false
    for i = 0, (tonumber(box:GetChildrenCount()) or 0) - 1 do
        local c = box:GetChildAt(i)
        if valid(c) and isEntry(c) and c.Type:ToString() == ROW_MARK then
            ours[#ours + 1] = c
            if want and #ours == 1 then
                local name, effect = rowWords(c)
                same = name:lower() == want.name:lower() and effect:lower() == want.effect:lower()
            end
        end
    end
    if want and same and #ours == 1 then return end
    if not want and #ours == 0 then return end
    for _, c in ipairs(ours) do box:RemoveChild(c) end
    if want then
        local e = makeRow(want)
        if e then box:AddChild(e); S.rowsAdded = S.rowsAdded + 1 end
        S.lastRow = want.type .. "  " .. want.name .. " / " .. want.effect
    end
end

-- the live widgets of a class (they come and go with the panel: always found by a search, never remembered)
local function widgetsOf(class)
    local out = {}
    for _, w in ipairs(FindAllOf(class) or {}) do
        if valid(w) and w:GetFullName():find("/Engine/Transient", 1, true) then out[#out + 1] = w end
    end
    return out
end

local function syncPanels()
    local open = 0
    for _, def in ipairs({ { "W_InventoryTab_WorkArea_C", syncAreaTab }, { "W_InventoryTab_People_C", syncPeopleTab } }) do
        for _, w in ipairs(widgetsOf(def[1])) do
            local okv, vis = pcall(function() return w:IsVisible() end)
            if okv and vis == true then
                open = open + 1
                local ok, e = pcall(def[2], w, false)
                if not ok then S.panelError = tostring(e) end
            end
        end
    end
    S.panelsOpen = open
end

-- called by the game right after it has written the work-area row or rebuilt the People list
local function onPanelHook(kind, w)
    if not valid(w) then return end
    if kind == "area" then syncAreaTab(w, true) else syncPeopleTab(w) end
end

-- Hooks are registered once per run of the game and only pass the call on to whatever code this file last
-- loaded (Bridge.mods.farm_fields), so re-reading the file never adds a second hook.
local function registerHooks()
    for _, h in ipairs(HOOKS) do
        if not S.hooked[h.key] then
            local fn = StaticFindObject(h.path)
            if valid(fn) then                                          -- (a panel's class is loaded once a building has been selected)
                local key, kind = h.key, h.kind
                local ok, e = pcall(function()
                    RegisterHook(h.path, function(self)
                        pcall(function()                               -- nothing in a hook may ever throw into the game
                            if Bridge.featureOn and not Bridge.featureOn("farm_fields") then return end   -- switched off (a game update): hooks stay registered
                            local st = Bridge.G.farm_fields
                            if type(st) ~= "table" or type(st.calls) ~= "table" then return end
                            st.calls[key] = (st.calls[key] or 0) + 1
                            local m = Bridge.mods.farm_fields
                            if m and m.onPanelHook then
                                local okh, err = pcall(function() m.onPanelHook(kind, self:get()) end)
                                if not okh then st.panelError = tostring(err) end
                            end
                        end)
                    end)
                end)
                if ok then S.hooked[key] = true else S.hookError = key .. ": " .. tostring(e) end
            end
        end
    end
end

-- ---------------------------------------------------------------- the tick
local function run()
    pcall(registerHooks)
    if S.enginePath and not find(S.enginePath) then S.rescan = true end
    if S.rescan or not S.lastScan or S.tickNo - S.lastScan >= CONFIG.SCAN_EVERY_TICKS or S.reloaded then
        S.reloaded = false
        scan()
    end
    if not S.world then flush(); return end
    local D = levelData()
    local tc = find(S.tcPath)
    S.day = tc and tonumber(tc.daysTotal) or S.day
    for _, farm in ipairs(S.farms) do
        local b = find(farm.path)
        if b then checkFarm(farm, b, D) else S.rescan = true end
    end
    if S.lastScan == S.tickNo and CONFIG.ENABLED then
        local oka, ea = pcall(audit, D)
        if not oka then S.lastError = "audit: " .. tostring(ea) end
    end
    local ok, e = pcall(syncPanels)
    if not ok then S.panelError = tostring(e) end
    flush()
end

local function tick()
    S.tickNo = S.tickNo + 1
    local t0 = os.clock()
    local ok, err = pcall(run)
    S.busy = false
    S.tickMs = (os.clock() - t0) * 1000
    if S.tickMs > (S.worstTick or 0) then S.worstTick = S.tickMs end
    if not ok then error(err, 0) end
end

S.reloaded = true                  -- the file was (re)read: look at the town again on the next tick

-- ---------------------------------------------------------------- commands
local function fieldOut(f, farm)
    return {
        id = f.key, crop = cropName(f.crop), sizeMorgen = round(f.morgen * 100) / 100,
        state = (NEEDS[f.act] or ("activity " .. tostring(f.act))), atWork = f.workers, needsWork = f.need == true,
        metresFromFarmhouse = farm and round(math.sqrt((f.x - farm.x) ^ 2 + (f.y - farm.y) ^ 2) / 100) or nil,
    }
end

function Bridge.commands.farm_fields_status()
    local D = S.world and levelData() or { farms = {} }
    local byKey = {}
    for _, f in ipairs(S.fields or {}) do byKey[f.key] = f end
    local farms, taken = {}, {}
    for _, farm in ipairs(S.farms or {}) do
        local rec = D.farms[farm.key]
        local managed = rec ~= nil and #rec.fields > 0 and not rec.released
        local own = {}
        if rec then
            for _, k in ipairs(rec.fields) do
                local f = byKey[k]
                if f then own[#own + 1] = fieldOut(f, farm)
                else own[#own + 1] = { id = k, crop = cropName((rec.info[k] or {}).crop), sizeMorgen = (rec.info[k] or {}).morgen, state = "not found (deleted or redrawn?)" } end
                taken[k] = farm.key
            end
        end
        local seen, plan = S.seen[farm.key], S.plan[farm.key]
        local audit = S.audit[farm.key]
        local circle = "none (no limit)"
        if seen and seen.limited then
            circle = { x = round(seen.x), y = round(seen.y), radiusMetres = round(seen.range) / 100,
                       placedBy = managed and "this module" or "you", covers = managed and plan and plan.group or nil,
                       waiting = managed and plan and plan.waiting or nil }
        end
        if managed and rec.lifted then circle = "none: limit lifted by the safety valve until the pressing work is done" end
        farms[#farms + 1] = {
            farmhouse = farm.key, region = farm.regionName, built = farm.built, paused = farm.asleep == true, workerFamilies = farm.families,
            managed = managed, ownFields = own,
            circleNow = circle, why = farm.state or "not looked at yet",
            lastEvent = farm.note or "none",
            safety = managed and { daysNobodyOnItsFieldsWhileTheyNeedWork = farm.unworkedDays or 0, actsAfterDays = CONFIG.UNWORKED_DAYS,
                                   stage = farm.safety == 1 and "circle widened" or farm.safety == 2 and "limit lifted" or "none" } or nil,
            itsPeopleAndOxenSeenOnFields = managed and audit and { onFieldsInsideItsCircle = audit.own, onOtherFields = audit.other, lastOtherField = audit.lastOther, lastOtherDay = audit.lastOtherDay, countedSinceDay = audit.since,
                note = "counted on each look at the town; work begun before the circle moved is finished first" } or nil,
            yourSettingBefore = rec and areaWords(rec.before) or "unchanged (this module has not touched it)",
            yourSettingBeforeExact = rec and rec.before or nil,
            givenBackWhileSwitchedOff = rec and rec.released == true or nil,
        }
    end
    local fields = {}
    for _, f in ipairs(S.fields or {}) do
        local o = fieldOut(f, nil)
        o.x, o.y, o.ownFieldOf = round(f.x), round(f.y), taken[f.key]
        fields[#fields + 1] = o
    end
    local hooks = {}
    for _, h in ipairs(HOOKS) do hooks[h.key] = { hooked = S.hooked[h.key] == true, calls = S.calls[h.key] or 0 } end
    return {
        feature = "farm_fields", enabled = CONFIG.ENABLED, pickByPlacing = CONFIG.PICK_BY_PLACING,
        worldLoaded = S.world and true or false, level = S.levelName or "?", gameDay = S.day,
        howToChoose = "place a farmhouse's work area small, on one field, to add that field to its own fields (on an own field: to take it off); once it has own fields, a larger area over several fields makes exactly those its own; switching the limit off forgets the list",
        rule = "a field is taken to be inside a work area when its centre is (the game tests one point per field, the field's own place; that this is the field's middle is measured in play, not read from the game's code); the circle is kept around the centres of the own fields and away from every other field's centre",
        farmhouses = farms, fields = fields,
        ticks = S.tickNo, lastTickMs = S.tickMs or 0, worstTickMs = S.worstTick or 0,
        circlesWritten = S.moves, placementsTaken = S.picks,
        safetyValveTrips = S.valveTrips or 0,
        panel = { hooks = hooks, textWrites = S.writes, rowsAdded = S.rowsAdded, open = S.panelsOpen or 0,
                  lastAreaText = S.lastAreaText or "none", lastRow = S.lastRow or "none",
                  error = S.panelError or "none", hookError = S.hookError or "none" },
        lastError = S.lastError or "none",
    }
end

-- args: { farmhouse = "<key>", fields = { "<key>", ... } }   give a farmhouse exactly these own fields
--       { farmhouse = "<key>", clear = true }                 no own fields: back to the work area it had before
-- (keys as farm_fields_status lists them)
function Bridge.commands.farm_fields_set(args)
    args = type(args) == "table" and args or {}
    if not CONFIG.ENABLED then return { ok = false, error = "the feature is switched off (farm_fields ENABLED = false)" } end
    if S.busy then return { ok = false, error = "busy: try again" } end
    scan()
    if not S.world then return { ok = false, error = "no game is loaded" } end
    local farm
    for _, fm in ipairs(S.farms) do if fm.key == args.farmhouse then farm = fm end end
    if not farm then
        local known = {}
        for _, fm in ipairs(S.farms) do known[#known + 1] = fm.key end
        return { ok = false, error = "no such farmhouse: " .. tostring(args.farmhouse), farmhouses = known }
    end
    local b = find(farm.path)
    if not b then return { ok = false, error = "the farmhouse could not be reached" } end
    local D = levelData()
    local rec = D.farms[farm.key]
    if args.clear == true or (type(args.fields) == "table" and #args.fields == 0) then
        if rec then
            if not rec.released and (#rec.fields > 0 or rec.circle) then writeArea(b, rec.before) end
            D.farms[farm.key] = nil
            S.plan[farm.key], S.turn[farm.key], S.valve[farm.key] = nil, nil, nil
            farm.note = "its own fields were cleared (by command): the work area is as you had it before"
            save(true)
        end
        S.seen[farm.key] = readArea(b)
        farm.state = nil
        checkFarm(farm, b, D)
        pcall(syncPanels)
        flush()
        return { ok = true, farmhouse = farm.key, ownFields = {}, workArea = areaWords(readArea(b)) }
    end
    if type(args.fields) ~= "table" then return { ok = false, error = "give fields = { \"<field key>\", ... } or clear = true" } end
    local byKey, list, bad, dup = {}, {}, {}, {}
    for _, f in ipairs(S.fields) do byKey[f.key] = f end
    for _, k in ipairs(args.fields) do
        local f = byKey[k]
        if not f then bad[#bad + 1] = tostring(k) .. " (no such field)"
        elseif f.regionPath ~= farm.regionPath then bad[#bad + 1] = tostring(k) .. " (in another region than the farmhouse)"
        elseif not dup[k] then dup[k] = true; list[#list + 1] = k end
    end
    if #bad > 0 then return { ok = false, error = "fields not usable: " .. table.concat(bad, "; ") } end
    if not rec or rec.released then
        rec = { before = copyArea(readArea(b)), info = {}, lastSeen = os.time() }
        D.farms[farm.key] = rec
    end
    rec.fields, rec.info, rec.lifted = list, {}, nil
    for _, k in ipairs(list) do rec.info[k] = infoOf(byKey[k]); S.liveField[k] = true end
    S.live[farm.key] = true
    S.plan[farm.key], S.turn[farm.key], S.valve[farm.key] = nil, nil, nil
    S.seen[farm.key] = nil                                           -- (nothing the player did: the circle is simply put right)
    farm.note = "its own fields were set (by command)"
    save(true)
    local ok = checkFarm(farm, b, D)
    pcall(syncPanels)
    flush()
    local now = readArea(b)
    return { ok = ok == true, farmhouse = farm.key, ownFields = list, why = farm.state,
             circleNow = now.limited and { x = round(now.x), y = round(now.y), radiusMetres = round(now.range) / 100 } or "none" }
end

-- ---------------------------------------------------------------- the core's copy of the records per save
-- The core keeps a copy of data/farm_fields.lua with every save the game writes and puts the right one back
-- when a save is loaded. For that it calls the two functions below (see records in Bridge.mods).

-- The game is writing a save: put the records on disk now if anything changed since the last write (the
-- ordinary flush may wait a minute). Plain Lua, nothing is asked of the game, and it never throws.
local function flushRecords()
    pcall(function()
        if S.dirty or S.dirtyNow then S.dirtyNow = true; flush() end
    end)
end

-- The record file was just replaced (or taken away) because a save was loaded: forget what was read from it
-- and, with it, everything remembered about the world before: the work areas last seen (so the circles that
-- come with the save are not taken for placements by the player), the circles worked out, whose turn it
-- was, the safety valve, and who was met or missed. Nothing is written, neither on disk nor on a farmhouse.
-- The next tick looks at the town afresh, as after a start: a farmhouse with own fields in the new file gets
-- its circle from that list, one without is left exactly as the save has it.
-- The panel hooks stay registered (S.hooked is not touched); until that tick they find no farmhouse here,
-- so they change no record and no work area.
local function reloadRecords()
    S.data = nil
    S.dirty, S.dirtyNow = false, false                             -- nothing of the old records may be written
    S.seen, S.plan, S.turn, S.valve, S.audit, S.live, S.liveField, S.gone = {}, {}, {}, {}, {}, {}, {}, {}
    S.farms, S.fields, S.farmByPath = {}, {}, {}
    S.world, S.levelName, S.enginePath, S.tcPath, S.day = false, nil, nil, nil, nil
    S.rescan = true
end

-- (planFor, smallestCircle, insidePoly and fieldAt are exposed for dry tests with made-up fields)
Bridge.mods["farm_fields"] = {
    tick = tick, onPanelHook = onPanelHook, config = CONFIG,
    planFor = planFor, smallestCircle = smallestCircle, insidePoly = insidePoly, fieldAt = fieldAt, scan = scan,
    placement = placement, makeRow = makeRow, rowWords = rowWords, peopleRow = peopleRow, areaLine = areaLine,
    records = { files = { "farm_fields.lua" }, flush = flushRecords, reload = reloadRecords },
}
pcall(registerHooks)

-- ---------------------------------------------------------------- the plugin (PLATFORM.md phase 5)
-- Everything above is the module mod_farm_fields.lua as it was until 2026-12-01, unchanged. This part makes it a built-in
-- plugin: the plugin's timer runs the module's tick (so the plugin card measures it, and the game-update check still
-- gates it), and the module entry Bridge.mods.farm_fields stays under the feature's old name for its records (copied with every
-- save), its settings, the game-update check and the other features that look it up.
local PLUGIN_FEATURE = "farm_fields"
return {
    name = PLUGIN_FEATURE,
    title = "Farmhouse fields",
    version = "2.0.0",
    api = "1",
    feature = PLUGIN_FEATURE,
    about = "Choose which fields each farmhouse works: place its work area, made small, on a field to add it, and again to take it off.",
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
        -- switched off for good on the Mods page (the loader marks that in Bridge.G.plug.off before it calls stop; not
        -- so on a reload): every farmhouse gets back the work area the player had set, and the panel loses the mod's
        -- words, by the file's own ENABLED = false path (checkFarmBody, areaLine, peopleRow)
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