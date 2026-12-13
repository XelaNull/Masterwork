-- Ox driving: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_animal_handling.lua; its text is below,
-- unchanged, and the plugin part is at the end).
-- Animal handling: driving an ox at the plough is a skill a farmhand learns by doing it.
--
-- What the game does (checked in the live game, v0.8.117, unless marked "inferred"):
--   * Oxen are VAMP_Ox_C units. A farmhouse (building type 69) keeps its own in building.oxen (the ox's
--     animalAssignedTo is the farmhouse); the families that work there are building.assignedFamilyIDs,
--     places in region.workerFamilies.
--   * A unit's work is unit.Tasks[1].Type (ETaskType): 10 = OxPlowing, 46 = PloughManual (by hand; people
--     also do that in their vegetable gardens), 41 = Follow, 5 / 7 / 6 = fetch the plough / fetch the
--     animal / go back to the farm.
--   * Seen at the plough (March of year 7), carting the harvest, and on the stable's timber oxen alike: the
--     OX holds the work task (10 at the plough) and the person holds Follow with the ox as targetUnit,
--     walking three metres behind. The ox's Speed sets the pace: writing ox.Speed = 0.05 stopped the ox
--     dead (1 unit of ground in a tick against about 1980 in a tick at four times speed), the person
--     stopped behind it by himself, and putting the old value back set both moving again. The game did not
--     touch the value in between and uses its ordinary 15.625 at the plough. Raised by 10% for 25 ticks
--     on one ox, that ox covered 10% more ground per tick and its driver stayed the same three metres
--     behind (a follower keeps up by himself). unit.realPos is where a unit is (the actor's own location
--     does not move).
--   * Ploughing is counted by ground covered, not by strokes: every plant point of a field has its own
--     "plowed" figure (inferred from the save's layout; hand ploughing does use strokes). So a team that
--     stands still ploughs nothing.
--   * When: a field's own calendar (GetFieldActivityForMonth). Winter crops are ploughed September to
--     November, spring crops March to May, fallow fields March to August. The same person keeps an ox
--     for days on end.
--   * The game's own speed perks (EPerkEffect IncreasedPlowSpeed, OxHandlerSpeedBuff) are left alone: this
--     module never assumes a speed. It reads what the game gave the unit and only ever writes that value
--     times its own factor, or the balk value, and puts the game's value back afterwards.
--   MADE EXACT 2026-12-13 (read from the game's decompiled program, research\redundancy_audit_2026-12-13\
--   B_herds_woods_fields.md section 6 and its second round; untested in play):
--   * "Ploughing is counted by ground covered" is now read, not only inferred: ox ploughing has no stroke count.
--     When the ox reaches the end of a furrow the furrow is marked ploughed in one step and the next is fetched.
--     So field time is the ox's walking time and Speed is the lever, as found live. It stops in winter.
--   * The game has no skill per person. It has the ox-handler job: a family that takes that job takes an ox over
--     from a helper who is guiding it ("Was replaced as an ox guide by a professional").
--   * The two speed perks: by this reading NEITHER DOES ANYTHING in native code in this game build. For
--     IncreasedPlowSpeed the building keeps a test that nothing asks, and its size (the till-speed number) is read
--     by nothing; OxHandlerSpeedBuff has no reader at all (its productivity modifier is added nowhere). So this
--     module's boon cannot stack with them. The limit of the reading: a blueprint could still act on them; one
--     field ploughed with and without the perk settles it. The rule above (read, multiply, put back) stays.
--   * A unit's Speed is worked out anew by the game at every equip and unequip and on several other occasions
--     (15.625 x the body item's row value). If that falls between a balk and its put-back, the put-back would write
--     a stale number: the check "is Speed still what I wrote" before every put-back is what covers it.
--   * Nobody's birth day can be read from a live unit (unit.Age is 1 for everybody), so a person is the
--     region, the family (its place in the region's list, which the save keeps) and the name.
--
-- What this module does:
--   1. Every tick (3 seconds) it looks at the player's farmhouses: their oxen and the members of their
--      families. An ox team is a unit on task 10 together with its partner (the person the ox follows or
--      who follows the ox). Whoever of the two holds task 10 sets the pace and is the unit we slow or stop.
--   2. The driver earns a plough-day for every game day on which he or she is seen driving (XP_RATE scales
--      it; fractions are kept, screens show whole days). Five levels by plough-days, see CONFIG.
--   3. While the team ploughs, each tick is a balk with a chance equal to the level's lost share: the pace
--      is set to (almost) nothing for that tick and put back at the next one. Because it is a share of
--      ticks, the share of ploughing time lost is the same at every game speed. An expert's or master's ox
--      also walks a little faster (only when the ox is the one that sets the pace).
--   4. Bridge.commands.animal_handling_status() tells who can do what; Bridge.oxDriverLine(unit) gives one
--      line for a person. Nothing is written on any widget from here.
-- People ploughing by hand, soldiers, other lords' farms, and oxen carting the harvest or hauling timber
-- are never touched (the last two work the same way and could be added; they are not).

-- Everything here is a plain named value, so the settings file can override it (see the line below the table).
-- Whatever is set, the code keeps it inside the hard limits further down.
local CONFIG = {
    ENABLED = true,                -- false: put every pace back, change nothing, teach nothing (records are kept)
    XP_RATE = 1.0,                 -- one dial on how fast anybody learns (plough-days earned per day driven)

    -- Plough-days needed for each level; everybody starts as a Novice. Measured in the player's town in
    -- spring of year 7 (nine fields, 6.7 morgen, some 2600 plant points, two oxen): the same two people
    -- drove the two oxen from 1 March to late May and earned 84 and 76 plough-days, losing 10.6% of 527
    -- ticks to balking. Without balking that season is about 70 days. With these numbers and that
    -- town: Apprentice at the end of the first season, Journeyman in the third year, Expert in the fifth,
    -- Master late in the seventh. A town with more field per ox learns faster, one with less slower;
    -- XP_RATE moves all of it at once.
    DAYS_APPRENTICE = 75,
    DAYS_JOURNEYMAN = 190,
    DAYS_EXPERT = 330,
    DAYS_MASTER = 500,
    -- Share of ploughing time lost to the ox balking, by level.
    BALK_NOVICE = 0.12,
    BALK_APPRENTICE = 0.08,
    BALK_JOURNEYMAN = 0.04,
    BALK_EXPERT = 0.02,
    BALK_MASTER = 0.00,
    -- Pace gained while the ox walks, by level (the lower three get none).
    -- With the numbers above the whole job goes at 0.88 / 0.92 / 0.96 / 1.00 / 1.05 of the plain game's pace.
    BOON_EXPERT = 0.02,
    BOON_MASTER = 0.05,

    FORGET_REAL_DAYS = 60,         -- somebody who is gone keeps the record this many days of real time
}
if Bridge.applySettings then Bridge.applySettings("animal_handling", CONFIG) end

-- Not settings: limits and the module's own clockwork.
local MAX_BALK = 0.30              -- most ploughing time any level can lose, whatever the settings say
local MAX_BOON = 0.15              -- most pace any level can gain
local BALK_SPEED = 0.05            -- what unit.Speed is set to during a balk (the game's own is about 15.6)
local MAX_DAYS_PER_TICK = 3        -- when the game runs faster than we look: most days one look can count
local SCAN_EVERY_TICKS = 20        -- look for the player's farmhouses once in this many ticks (a tick is 3 seconds)
local CENSUS_EVERY_TICKS = 20      -- check who of the known drivers is still there, renamed or moved
local SAVE_EVERY_SECONDS = 30      -- write the ledger at most this often (at high game speed a minute is many days)
local TICK_SECONDS = 3
local MAX_EVENTS = 12              -- level-ups remembered per map

local T_OX_PLOWING = 10            -- ETaskType::OxPlowing
local WATCHED = { [5] = true, [6] = true, [7] = true, [10] = true, [40] = true, [41] = true, [64] = true }
local BT_FARMHOUSE = 69            -- EBuildingType::Farmhouse
local LEDGER = Bridge.data .. "animal_handling.lua"
local EPS = 0.001

Bridge.G.animal_handling = Bridge.G.animal_handling or {}
local S = Bridge.G.animal_handling
S.tickNo = S.tickNo or 0
S.mem = S.mem or {}                -- unit path -> { base = the game's own Speed, wrote = what we set }
S.links = S.links or {}            -- unit path -> person key (this run of the game only)
S.balkAt = S.balkAt or {}
S.droveAt = S.droveAt or {}

-- ---- small helpers -------------------------------------------------------------------------------
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end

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

local function clamp(v, lo, hi)
    v = tonumber(v) or 0
    if v < lo then return lo elseif v > hi then return hi end
    return v
end

-- A text in the player's language (the English is the key in lang/<language>.lua); English when there is none.
local function tr(s, a)
    local D = Bridge.Domesday
    if D and D.t then
        local ok, r = pcall(D.t, s, a, "animal_handling")
        if ok and type(r) == "string" then return r end
    end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end end))
end

-- The five levels, built from the settings each time this file is run (it is re-run whenever a setting
-- changes): shares kept inside the limits, thresholds never falling from one level to the next.
-- `line` is what a player reads beside a driver's name: a whole phrase, so that it can be translated.
local LEVELS = {
    { name = "Novice",     days = 0,                      balk = CONFIG.BALK_NOVICE,     boon = 0,
      line = "Novice ox driver" },
    { name = "Apprentice", days = CONFIG.DAYS_APPRENTICE, balk = CONFIG.BALK_APPRENTICE, boon = 0,
      line = "Apprentice ox driver" },
    { name = "Journeyman", days = CONFIG.DAYS_JOURNEYMAN, balk = CONFIG.BALK_JOURNEYMAN, boon = 0,
      line = "Journeyman ox driver" },
    { name = "Expert",     days = CONFIG.DAYS_EXPERT,     balk = CONFIG.BALK_EXPERT,     boon = CONFIG.BOON_EXPERT,
      line = "Expert ox driver" },
    { name = "Master",     days = CONFIG.DAYS_MASTER,     balk = CONFIG.BALK_MASTER,     boon = CONFIG.BOON_MASTER,
      line = "Master ox driver" },
}
for i, row in ipairs(LEVELS) do
    row.balk, row.boon = clamp(row.balk, 0, MAX_BALK), clamp(row.boon, 0, MAX_BOON)
    row.days = clamp(row.days, 0, 100000)
    if i > 1 and row.days < LEVELS[i - 1].days then row.days = LEVELS[i - 1].days end
end

local function levelOf(days)
    days = tonumber(days) or 0
    local L = 1
    for i, row in ipairs(LEVELS) do
        if days >= row.days then L = i end
    end
    return L
end

local function balkShare(L) return LEVELS[L] and LEVELS[L].balk or 0 end
local function boonOf(L) return LEVELS[L] and LEVELS[L].boon or 0 end

local function gives(L)
    local b, s = balkShare(L), boonOf(L)
    local parts = {}
    if b > 0 then parts[#parts + 1] = string.format("the ox balks about %d%% of the time", math.floor(b * 100 + 0.5))
    else parts[#parts + 1] = "the ox does not balk" end
    -- the boon is only ever put on an ox that holds the ploughing task (a person's pace is never raised, see below)
    if s > 0 then parts[#parts + 1] = string.format("ploughs %d%% faster (when the ox leads the team, as seen in every case so far)", math.floor(s * 100 + 0.5)) end
    return table.concat(parts, "; ")
end

-- ---- the pace of one unit ------------------------------------------------------------------------
-- Works on anything with a Speed field, so the self-test can run it on stand-ins.
-- mem[key] = { base = the game's own value, wrote = the value we set }. We never build on a value we wrote.
local function sane(v) return type(v) == "number" and v == v and v > 1 and v < 100 end

-- The game's own value for a unit that now shows `cur`.
local function ownSpeed(cur, m)
    if m then
        if type(cur) == "number" and math.abs(cur - m.wrote) <= EPS then return m.base end   -- still what we set
        -- changed since. The game works Speed out afresh at every equip and unequip, as 15.625 x the body item's
        -- row value (knowledge/game/inside-walking-speed.md, read from decompiled game code, untested): any
        -- walking pace found here is the game's own now, also one far from the old one, and is built on (until
        -- 2026-12-13 a value outside half to twice the kept one was written over with the kept one: that fought
        -- the game). Only what is no walking pace at all (junk, or a value worked out from our balk value) falls
        -- back on the value we kept.
        if not sane(cur) then return m.base end
        return cur
    end
    if sane(cur) then return cur end
    return nil
end

-- Hold a unit at balk pace, or at the game's pace times (1 + boon). C (optional, the self-test's) counts writes.
-- Returns true when held.
local function setPace(mem, u, key, balk, boon, C)
    local cur = u.Speed
    local base = ownSpeed(cur, mem[key])
    if not base then mem[key] = nil; return false end              -- nothing we understand: leave the unit alone
    local want = balk and BALK_SPEED or base * (1 + boon)
    if type(cur) ~= "number" or math.abs(cur - want) > EPS then
        u.Speed = want
        if C then C.writes = (C.writes or 0) + 1 end
    end
    if balk or boon > 0 then mem[key] = { base = base, wrote = want } else mem[key] = nil end
    return true
end

-- Give a unit back the game's own pace and forget it. The kept value is written only while the field still holds
-- what we set (or no walking pace at all: an ox must never be left standing at a balk value somebody worked on).
-- Any other walking pace is the game's own already (it reset the unit) or another module's: left as it is.
local function release(mem, u, key, C)
    local m = mem[key]
    if not m then return end
    local cur = u.Speed
    local ours = type(cur) == "number" and math.abs(cur - m.wrote) <= EPS
    if (ours or not sane(cur)) and sane(m.base) and (type(cur) ~= "number" or math.abs(cur - m.base) > EPS) then
        u.Speed = m.base
        if C then C.restores = (C.restores or 0) + 1 end
    end
    mem[key] = nil
end

local function restoreAll()
    for key in pairs(S.mem) do
        local u = find(key)
        if u then pcall(release, S.mem, u, key) end
        S.mem[key] = nil
    end
end

-- ---- the ledger ----------------------------------------------------------------------------------
-- data/animal_handling.lua: return { v = 1, maps = { [map] = { people = { [key] = person }, tot = {...}, events = {...} } } }
-- person = { n = name, f = family id, r = region, role = 0..3, days = plough-days (with fractions), d = game day
--            last counted, first = game day first driven, y = { [year] = days that year }, tk / lt / b = ticks at
--            the plough, ticks lost, balks; gone = real time first found missing }
local function ser(v, ind)
    local t = type(v)
    if t == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return "0" end
        if math.type(v) == "integer" then return tostring(v) end
        if v == math.floor(v) and math.abs(v) < 1e15 then return string.format("%d", v) end
        return string.format("%.4f", v)
    elseif t == "boolean" then return tostring(v)
    elseif t == "string" then return string.format("%q", v)
    elseif t == "table" then
        local keys = {}
        for k in pairs(v) do
            if type(k) == "string" or type(k) == "number" then keys[#keys + 1] = k end
        end
        table.sort(keys, function(a, b)
            if type(a) ~= type(b) then return type(a) == "number" end
            return a < b
        end)
        if #keys == 0 then return "{}" end
        local pad = ind .. "  "
        local parts = {}
        for _, k in ipairs(keys) do
            local ks = type(k) == "number" and ("[" .. ser(k, pad) .. "]") or ("[" .. string.format("%q", k) .. "]")
            parts[#parts + 1] = pad .. ks .. " = " .. ser(v[k], pad) .. ","
        end
        return "{\n" .. table.concat(parts, "\n") .. "\n" .. ind .. "}"
    end
    return "nil"
end

-- Make whatever came out of the file safe to work with: wrong shapes are dropped, never trusted.
local function tidy(led)
    if type(led) ~= "table" then led = {} end
    if type(led.maps) ~= "table" then led.maps = {} end
    led.v = 1
    for name, D in pairs(led.maps) do
        if type(name) ~= "string" or type(D) ~= "table" then led.maps[name] = nil
        else
            if type(D.people) ~= "table" then D.people = {} end
            if type(D.tot) ~= "table" then D.tot = {} end
            if type(D.events) ~= "table" then D.events = {} end
            for key, p in pairs(D.people) do
                if type(key) ~= "string" or type(p) ~= "table" or type(p.n) ~= "string" or type(p.f) ~= "number"
                   or type(p.r) ~= "string" then
                    D.people[key] = nil
                else
                    p.days = math.max(0, tonumber(p.days) or 0)
                    if p.days ~= p.days or p.days > 100000 then p.days = 0 end
                    if type(p.y) ~= "table" then p.y = {} end
                    if p.gone ~= nil and type(p.gone) ~= "number" then p.gone = nil end
                end
            end
        end
    end
    return led
end

-- Returns the ledger and, when the file was there but could not be used, a word about it.
local function readLedger(path)
    local text = Bridge.readFile(path)
    if not text or text:match("^%s*$") then return tidy({}), nil end
    local chunk = load(text, "=animal_handling_ledger", "t", {})
    local ok, t = false, nil
    if chunk then ok, t = pcall(chunk) end
    if ok and type(t) == "table" and type(t.maps) == "table" then return tidy(t), nil end
    -- unreadable: keep what was there beside it and start empty rather than fail every tick
    Bridge.atomicWrite(path:gsub("%.lua$", "") .. ".unreadable.lua", text)
    return tidy({}), "the ledger file could not be read; it was kept as " .. (path:match("[^/\\]+$") or path):gsub("%.lua$", "") .. ".unreadable.lua and a new one started"
end

local function writeLedger(path, led)
    return Bridge.atomicWrite(path, "-- Animal handling: who has driven an ox at the plough, per map. Written by mod_animal_handling.lua.\nreturn " .. ser(led, "") .. "\n")
end

local function ledger()
    if S.ledger then return S.ledger end
    local led, err = readLedger(LEDGER)
    S.ledger, S.ledgerError = led, err
    return led
end

local function mapData(create)
    local led = ledger()
    local level = S.level
    if type(level) ~= "string" then return nil end
    local D = led.maps[level]
    if not D and create then
        D = { people = {}, tot = {}, events = {} }
        led.maps[level] = D
        S.dirty = true
    end
    return D
end

local function save(force)
    if not S.dirty or not S.ledger then return end
    local now = os.time()
    if not force and now - (S.savedAt or 0) < SAVE_EVERY_SECONDS then return end
    if writeLedger(LEDGER, S.ledger) then S.dirty = false; S.saves = (S.saves or 0) + 1 else S.saveFailed = now end
    S.savedAt = now
end

local function personKey(rkey, fam, name) return tostring(rkey) .. "|" .. tostring(fam) .. "|" .. tostring(name) end

-- ---- finding the player's farmhouses ----------------------------------------------------------------
local function regionKey(r) return r:GetFullName():match("[^.:]+$") end

-- Once in a while (and at once when a farmhouse we knew cannot be found: a load, another map): which map
-- this is, and the player's farmhouses and regions, kept as paths. Costs about a millisecond.
local function scan()
    S.lastScan, S.rescan = S.tickNo, false
    local level = Bridge.levelName()
    if S.level ~= level then
        restoreAll()
        S.level = level
        S.links, S.balkAt, S.droveAt = {}, {}, {}
    end
    local farms, regions = {}, {}
    S.farms, S.regions, S.world = farms, regions, false
    local pc = find(S.pcPath)
    if not pc then
        pc = FindFirstOf("PlayerController")
        S.pcPath = valid(pc) and pathOf(pc) or nil
    end
    local pawn = Bridge.playerPawn and Bridge.playerPawn() or (valid(pc) and pc.Pawn or nil)   -- (not the controller's: that is a villager in walk-about mode)
    local pawnPath = valid(pawn) and pathOf(pawn) or nil
    if not pawnPath then return end
    local buildings = FindAllOf("SMBuildingMaster")
    if not buildings or #buildings == 0 then return end
    S.world = true
    for _, b in ipairs(buildings) do
        pcall(function()
            if not b:IsValid() or tonumber(b.Data.bType) ~= BT_FARMHOUSE then return end
            local own = b.ownerPawn
            if not valid(own) or pathOf(own) ~= pawnPath then return end      -- the player's own only
            local r = b.Region
            if not valid(r) then return end
            local rown = r.ownerPawn
            if not valid(rown) or pathOf(rown) ~= pawnPath then return end
            local path, rpath = pathOf(b), pathOf(r)
            if not path or not rpath then return end
            farms[#farms + 1] = { path = path, rpath = rpath, rkey = regionKey(r), town = r.regionName:ToString() }
        end)
    end
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        pcall(function()
            if not r:IsValid() then return end
            local own = r.ownerPawn
            if valid(own) and pathOf(own) == pawnPath then regions[regionKey(r)] = pathOf(r) end
        end)
    end
    local tc = find(S.tcPath)
    if not tc then
        tc = FindFirstOf("TemporalComponent")
        S.tcPath = valid(tc) and pathOf(tc) or nil
    end
    -- the game's own speed setting lives on its manager (4.0 was read at four times speed)
    local eng = valid(tc) and tc.masterPtr or nil
    S.engPath = valid(eng) and pathOf(eng) or nil
end

-- ---- who is ploughing with an ox --------------------------------------------------------------------
local function taskOf(u)
    local tasks = u.Tasks
    if #tasks == 0 then return 0, nil end
    local t = tasks[1]
    local ty = tonumber(t.Type) or 0
    if not WATCHED[ty] then return ty, nil end
    local tu = t.targetUnit
    if valid(tu) then return ty, pathOf(tu) end
    return ty, nil
end


-- One farmhouse: its oxen, its people, and the teams among them (added to `teams`).
local function lookFarm(farm, today, teams)
    local b, r = find(farm.path), find(farm.rpath)
    if not b or not r then S.rescan = true; return end
    local oxen, people, busy = {}, {}, false
    local arr = b.oxen
    for i = 1, #arr do
        local o = arr[i]
        if valid(o) and not o.dead then
            local ty, tup = taskOf(o)
            oxen[#oxen + 1] = { u = o, ty = ty, tup = tup }
            if ty ~= 0 then busy = true end
        end
    end
    if #oxen == 0 then return end                                  -- no ox, no ox ploughing
    -- While none of the farm's oxen has a task there is no team as far as we know, and the people are only
    -- looked at now and then (reading a person's task is the dear part of a tick). Should a person ever be
    -- seen on the ploughing task with an idle ox, they are looked at every tick from then on.
    if not busy and not S.idleOxPloughs and S.tickNo % 5 ~= 0 then return end
    local ids, wf = b.assignedFamilyIDs, r.workerFamilies
    local nwf = #wf
    for i = 1, #ids do
        local id = ids[i]
        if type(id) == "number" and id >= 0 and id < nwf then
            local members = wf[id + 1].familyMembers
            for j = 1, #members do
                local h = members[j]
                if valid(h) and not h.dead then
                    local ty, tup = taskOf(h)
                    if WATCHED[ty] then people[#people + 1] = { u = h, ty = ty, tup = tup, fam = id } end
                end
            end
        end
    end
    if not busy and #people == 0 then return end
    for _, o in ipairs(oxen) do o.path = pathOf(o.u) end
    for _, h in ipairs(people) do h.path = pathOf(h.u) end

    local used = {}
    for _, h in ipairs(people) do
        if h.ty == T_OX_PLOWING then
            local ox
            for _, o in ipairs(oxen) do
                if o.path and ((h.tup and o.path == h.tup) or (o.tup and o.tup == h.path)) then ox = o; break end
            end
            teams[#teams + 1] = { farm = farm, driver = h, ox = ox }
            if ox then used[ox.path] = true end
            if not busy then S.idleOxPloughs = true end
        end
    end
    for _, o in ipairs(oxen) do
        if o.ty == T_OX_PLOWING and o.path and not used[o.path] then
            local driver
            for _, h in ipairs(people) do
                if h.tup == o.path or (o.tup and o.tup == h.path) then driver = h; break end
            end
            if driver then teams[#teams + 1] = { farm = farm, driver = driver, ox = o }
            end                                                    -- (an ox at the plough and nobody of the farm with it: left alone)
        end
    end
end

-- A level-up is kept as its parts (who, which level) and worded when it is shown.
local function addEvent(D, today, name, L)
    local ev = D.events
    ev[#ev + 1] = { day = today, n = name, l = L }
    while #ev > MAX_EVENTS do table.remove(ev, 1) end
end

-- One team, one tick: the driver's day, then balk or go.
local function handleTeam(team, today, year, led)
    local h = team.driver
    local u = h.u
    if not h.path then return end
    local role = tonumber(u.currentUnitRole) or -1
    local arole = tonumber(u.assignedUnitRole) or -1
    if role < 0 or role > 3 or arole < 0 or arole > 3 then return end      -- family people only: no soldier, no animal
    local name = u.DisplayName:ToString()
    if type(name) ~= "string" or name == "" then return end
    local D = mapData(true)
    if not D then return end
    local rkey = team.farm.rkey
    local key = personKey(rkey, h.fam, name)
    -- the same unit known under another name or family a moment ago keeps its record
    local linked = S.links[h.path]
    if linked and linked ~= key and D.people[linked] and not D.people[key] then
        local q = D.people[linked]
        D.people[linked] = nil
        q.n, q.f, q.r = name, h.fam, rkey
        D.people[key] = q
        S.moves = (S.moves or 0) + 1
        S.dirty, S.saveNow = true, true
    end
    S.links[h.path] = key
    local p = D.people[key]
    if not p then
        p = { n = name, f = h.fam, r = rkey, role = role, days = 0, first = today, y = {}, tk = 0, lt = 0, b = 0 }
        D.people[key] = p
        S.dirty = true
    end
    if p.gone then p.gone = nil; S.dirty = true end
    if p.role ~= role then p.role = role; S.dirty = true end

    -- the day: once per game day; when the game runs faster than we look and he was driving at the last
    -- look too, the days in between count as well
    local before = levelOf(p.days)
    if p.d ~= today then
        local n = 1
        if type(p.d) == "number" and p.d < today and S.droveAt[key] == S.tickNo - 1 then
            n = math.min(today - p.d, MAX_DAYS_PER_TICK)
        end
        local gain = n * clamp(CONFIG.XP_RATE, 0, 100)
        if gain > 0 then
            p.days = (tonumber(p.days) or 0) + gain
            if year then p.y[year] = (tonumber(p.y[year]) or 0) + gain end
            D.tot.days = (tonumber(D.tot.days) or 0) + gain
        end
        p.d = today
        S.dirty = true
    end
    S.droveAt[key] = S.tickNo
    local L = levelOf(p.days)
    if L > before then
        addEvent(D, today, name, L)
        S.saveNow = true
    end

    -- balk or go. Whoever of the two holds the ploughing task sets the pace.
    local balk = math.random() < balkShare(L)
    local held = false
    if team.ox and team.ox.ty == T_OX_PLOWING and team.ox.path then
        if setPace(S.mem, team.ox.u, team.ox.path, balk, boonOf(L)) then led[team.ox.path] = true; held = true end
    end
    if h.ty == T_OX_PLOWING then
        -- a person's pace is only ever stopped and put back, never raised: other modules may hold it too
        if setPace(S.mem, u, h.path, balk, 0) then led[h.path] = true; held = true end
    end
    if not held then return end

    p.tk = (tonumber(p.tk) or 0) + 1
    D.tot.ticks = (tonumber(D.tot.ticks) or 0) + 1
    if balk then
        p.lt = (tonumber(p.lt) or 0) + 1
        D.tot.lost = (tonumber(D.tot.lost) or 0) + 1
        if S.balkAt[key] ~= S.tickNo - 1 then
            p.b = (tonumber(p.b) or 0) + 1
            D.tot.balks = (tonumber(D.tot.balks) or 0) + 1
        end
        S.balkAt[key] = S.tickNo
    end
    S.dirty = true
end

-- ---- who is still there ------------------------------------------------------------------------------
local function census(D)
    local now = os.time()
    -- the same unit under another name or in another family: the record goes with it
    local moves = {}
    for path, key in pairs(S.links) do
        local u = find(path)
        local p = D.people[key]
        if not u or u.dead or not p then S.links[path] = nil
        else
            local name, fam = u.DisplayName:ToString(), u.workerFamilyID
            if type(name) == "string" and name ~= "" and type(fam) == "number" and fam >= 0 and (name ~= p.n or fam ~= p.f) then
                moves[#moves + 1] = { path = path, old = key, name = name, fam = fam }
            end
        end
    end
    for _, m in ipairs(moves) do
        local p = D.people[m.old]
        local nk = personKey(p and p.r, m.fam, m.name)
        if p and not D.people[nk] then
            D.people[m.old] = nil
            p.n, p.f = m.name, m.fam
            D.people[nk] = p
            S.links[m.path] = nk
            S.moves = (S.moves or 0) + 1
            S.dirty, S.saveNow = true, true
        end
    end
    -- is everybody in the ledger still among the player's people?
    local drop = {}
    for key, p in pairs(D.people) do
        local here = false
        local r = find(S.regions and S.regions[p.r])
        if r then
            local wf = r.workerFamilies
            if p.f >= 0 and p.f < #wf then
                local members = wf[p.f + 1].familyMembers
                for j = 1, #members do
                    local u = members[j]
                    if valid(u) and not u.dead and u.DisplayName:ToString() == p.n then
                        here = true
                        local path = pathOf(u)
                        if path and not S.links[path] then S.links[path] = key end
                        break
                    end
                end
            end
        end
        if here then
            if p.gone then p.gone = nil; S.dirty = true end
        elseif not p.gone then
            p.gone = now; S.dirty = true
        elseif now - p.gone > clamp(CONFIG.FORGET_REAL_DAYS, 1, 3650) * 86400 then
            drop[#drop + 1] = key
        end
    end
    for _, key in ipairs(drop) do D.people[key] = nil; S.forgotten = (S.forgotten or 0) + 1; S.dirty = true end
end

-- ---- the tick -----------------------------------------------------------------------------------------
local function tick()
    local t0 = os.clock()
    S.tickNo = S.tickNo + 1
    if not CONFIG.ENABLED then
        if next(S.mem) ~= nil then restoreAll() end
        S.teamsNow = 0
        S.tickMs = (os.clock() - t0) * 1000
        return
    end

    local heavy = false                                            -- a scan or a census ran: the ledger waits a tick
    if S.rescan or not S.lastScan or S.tickNo - S.lastScan >= SCAN_EVERY_TICKS then
        local ok, err = pcall(scan)
        if not ok then S.scanError = tostring(err) end
        heavy = true
    end

    -- While the game stands still (speed 0: inferred to be the pause, never seen) nothing is rolled, counted
    -- or put back: everything stays as it is until time runs again.
    local eng = find(S.engPath)
    local speed = eng and tonumber(eng.gameSpeed) or nil
    S.gameSpeed = speed
    if speed and speed <= 0 then
        S.tickNo = S.tickNo - 1                                   -- a tick that did not happen
        S.tickMs = (os.clock() - t0) * 1000
        return
    end

    local led, teams = {}, {}
    local today, year
    if S.world and S.farms and #S.farms > 0 then
        local tc = find(S.tcPath)
        if tc then
            today, year = tonumber(tc.daysTotal), tonumber(tc.Year)
            if today then today = math.floor(today) end
            if year then year = math.floor(year) end
        end
        if today then
            if S.today and today < S.today then S.droveAt, S.balkAt = {}, {} end   -- a load back in time
            if S.today and today > S.today and S.dayTick then
                local len = (S.tickNo - S.dayTick) / (today - S.today)
                S.dayLenTicks = S.dayLenTicks and (S.dayLenTicks * 0.9 + len * 0.1) or len   -- a running average
            end
            if S.today ~= today then S.today, S.dayTick = today, S.tickNo end
            S.year = year
            for _, farm in ipairs(S.farms) do
                local ok, err = pcall(lookFarm, farm, today, teams)
                if not ok then S.lookError = tostring(err) end
            end
            for _, team in ipairs(teams) do
                local ok, err = pcall(handleTeam, team, today, year, led)
                if not ok then S.teamError = tostring(err) end
            end
        end
    end
    S.teamsNow = #teams
    if #teams > 0 then S.lastTeamDay = today end

    -- whoever we hold and who is not at the plough with a known driver now gets the game's pace back
    for key in pairs(S.mem) do
        if not led[key] then
            local u = find(key)
            if u then pcall(release, S.mem, u, key) end
            S.mem[key] = nil
        end
    end


    if S.world and today and not S.rescan and S.tickNo % CENSUS_EVERY_TICKS == 7 then
        local D = mapData(false)
        if D and next(D.people) ~= nil then
            local ok, err = pcall(census, D)
            if not ok then S.censusError = tostring(err) end
            heavy = true
        end
    end
    if not heavy then
        if S.saveNow then S.saveNow = false; save(true) else save(false) end
    end

    -- os.clock counts in whole milliseconds here, so the average over many ticks is the figure to read
    local ms = (os.clock() - t0) * 1000
    S.tickMs = ms
    S.tickMsSum, S.tickMsN = (S.tickMsSum or 0) + ms, (S.tickMsN or 0) + 1
    if ms > (S.tickMsMax or 0) then S.tickMsMax = ms end
end

-- ---- the core's copy of the ledger per save ---------------------------------------------------------------
-- The core keeps a copy of data/animal_handling.lua with every save the game writes and puts the right one
-- back when a save is loaded. For that it calls the two functions below (see records in Bridge.mods).

-- The game is writing a save: put the ledger on disk now if anything in it has changed since the last
-- write. Plain Lua (nothing is asked of the game) and it never throws. Plough-days go straight into the
-- ledger as they are earned, so there is nothing else waiting in memory.
local function flushRecords()
    pcall(save, true)
end

-- The ledger file was just replaced (or taken away) because a save was loaded: forget what was read from it
-- and what was worked out with it, and write nothing. The next tick looks at the town afresh and reads the
-- file again (no file: nobody has driven yet), as after a start.
-- S.mem is left alone on purpose: it does not come from the ledger, it is the game's own pace of the units
-- we hold. The next look (the map counts as new, see scan) gives each of them its pace back or drops it.
local function reloadRecords()
    S.ledger, S.ledgerError = nil, nil
    S.dirty, S.saveNow = false, false                              -- nothing of the old ledger may be written
    S.links, S.balkAt, S.droveAt = {}, {}, {}                      -- who is who, and who drove at the last look
    S.level, S.today, S.dayTick, S.lastTeamDay = nil, nil, nil, nil
    S.farms, S.regions, S.world = nil, nil, false
    S.rescan = true
end

Bridge.mods["animal_handling"] = {
    tick = tick,
    records = { files = { "animal_handling.lua" }, flush = flushRecords, reload = reloadRecords },
}

-- ---- what others may ask ---------------------------------------------------------------------------------
-- One short line for a person, or nil: "Apprentice ox driver". Safe to call with anything.
function Bridge.oxDriverLine(unit)
    local ok, line = pcall(function()
        if not CONFIG.ENABLED or not valid(unit) then return nil end
        local D = mapData(false)
        if not D then return nil end
        local p
        local path = pathOf(unit)
        local key = path and S.links[path]
        if key then p = D.people[key] end
        if not p then
            local name, fam = unit.DisplayName:ToString(), unit.workerFamilyID
            local n = 0
            for _, q in pairs(D.people) do
                if q.n == name and q.f == fam and not q.gone then p = q; n = n + 1 end
            end
            if n ~= 1 then p = nil end
        end
        if not p or (tonumber(p.days) or 0) < 1 then return nil end
        return tr(LEVELS[levelOf(p.days)].line)
    end)
    if ok then return line end
    return nil
end

function Bridge.commands.animal_handling_status()
    local out = { enabled = CONFIG.ENABLED, map = S.level, today = S.today, xpRate = CONFIG.XP_RATE,
                  farmhouses = S.farms and #S.farms or 0, teamsNow = S.teamsNow or 0, lastPloughingDay = S.lastTeamDay,
                  heldNow = 0, tickMsMax = S.tickMsMax, ticksPerDay = S.dayLenTicks, gameSpeed = S.gameSpeed,
                  tickMsAverage = (S.tickMsN or 0) > 0 and string.format("%.3f", S.tickMsSum / S.tickMsN) or nil,
                  ledgerNote = S.ledgerError, drivers = {}, levels = {}, events = {},
                  ledgerWrites = S.saves or 0, lastLedgerWriteFailed = S.saveFailed and os.date("%Y-%m-%d %H:%M:%S", S.saveFailed) or "never",
                  recordsMovedWithTheirUnit = S.moves or 0, driversForgotten = S.forgotten or 0 }
    for _ in pairs(S.mem) do out.heldNow = out.heldNow + 1 end
    for i, row in ipairs(LEVELS) do
        out.levels[i] = { name = row.name, fromPloughDays = row.days, gives = gives(i) }
    end
    for _, k in ipairs({ "scanError", "lookError", "teamError", "censusError" }) do
        if S[k] then out[k] = S[k] end
    end
    local D = mapData(false)
    local tot = D and D.tot or {}
    local ticks, lost = tonumber(tot.ticks) or 0, tonumber(tot.lost) or 0
    out.totals = { balks = tonumber(tot.balks) or 0, ploughTicks = ticks, ticksLost = lost,
                   secondsLost = lost * TICK_SECONDS, secondsAtThePlough = ticks * TICK_SECONDS,
                   shareLost = ticks > 0 and string.format("%.1f%%", 100 * lost / ticks) or "0.0%",
                   ploughDaysEarned = math.floor(tonumber(tot.days) or 0) }
    if D then
        local list = {}
        for _, p in pairs(D.people) do list[#list + 1] = p end
        table.sort(list, function(a, b)
            if a.days ~= b.days then return a.days > b.days end
            return a.n < b.n
        end)
        for _, p in ipairs(list) do
            local L = levelOf(p.days)
            local nextRow = LEVELS[L + 1]
            out.drivers[#out.drivers + 1] = {
                name = p.n, family = p.f, level = LEVELS[L].name, ploughDays = math.floor(p.days),
                exact = string.format("%.2f", p.days), gives = gives(L),
                nextLevelAt = nextRow and nextRow.days or nil, lastDay = p.d,
                balks = tonumber(p.b) or 0, ticksLost = tonumber(p.lt) or 0, ploughTicks = tonumber(p.tk) or 0,
                thisYear = S.year and math.floor(tonumber(p.y[S.year]) or 0) or nil, gone = p.gone and true or nil,
            }
        end
        for i, e in ipairs(D.events) do
            -- (a status line for developers, in English; entries written before 2026-12-06 hold a ready sentence)
            local said = e.text or (tostring(e.n) .. " became " .. (LEVELS[tonumber(e.l) or 1] or LEVELS[1]).line)
            out.events[i] = "day " .. tostring(e.day) .. ": " .. tostring(said)
        end
    end
    return out
end


-- Stand-in runs: no game object is touched. For each level a unit with a Speed is ploughed for `ticks` ticks
-- while "the game" resets its Speed now and then and changes its own value once; then the ledger is written,
-- read back, and a broken file is tried, all on a scratch file.
function Bridge.commands.animal_handling_selftest(args)
    args = args or {}
    local ticks = math.max(50, math.min(20000, math.floor(tonumber(args.ticks) or 600)))
    local seed = math.floor(tonumber(args.seed) or 12345)
    local function rnd()
        seed = (seed * 1103515245 + 12345) % 2147483648
        return seed / 2147483648
    end
    local out = { ticks = ticks, levels = {} }
    for L, row in ipairs(LEVELS) do
        local own = 15.625
        local unit, mem, C = { Speed = own }, {}, {}
        local lost, done, ideal, wrong = 0, 0, 0, 0
        for i = 1, ticks do
            if i == math.floor(ticks / 2) then own = 17.1875; unit.Speed = own end      -- a perk of the game's own arrives
            if i % 37 == 0 then unit.Speed = own end                                    -- the game resets it now and then
            local balk = rnd() < balkShare(L)
            setPace(mem, unit, "stand-in", balk, boonOf(L), C)
            local want = balk and BALK_SPEED or own * (1 + boonOf(L))
            if math.abs(unit.Speed - want) > EPS then wrong = wrong + 1 end
            if balk then lost = lost + 1 end
            done, ideal = done + unit.Speed, ideal + own
        end
        release(mem, unit, "stand-in", C)
        out.levels[L] = { name = row.name, target = string.format("%.1f%%", 100 * balkShare(L)),
                          lost = string.format("%.1f%%", 100 * lost / ticks), pace = string.format("%.3f", done / ideal),
                          wrongValues = wrong, drift = math.abs(unit.Speed - own), leftInMemory = next(mem) ~= nil,
                          writes = C.writes or 0 }
    end
    -- released in the middle of a balk, and a value worked out from ours by somebody else
    do
        local unit, mem, C = { Speed = 15.625 }, {}, {}
        setPace(mem, unit, "x", true, 0, C)
        local during = unit.Speed
        release(mem, unit, "x", C)
        local a = unit.Speed
        setPace(mem, unit, "x", true, 0, C)
        unit.Speed = unit.Speed * 1.03                    -- somebody multiplied our balk value
        setPace(mem, unit, "x", false, 0, C)
        out.midBalk = { during = during, afterRelease = a, afterForeignChange = unit.Speed, memoryEmpty = next(mem) == nil }
        local odd = { Speed = 0 }
        out.oddSpeedLeftAlone = (setPace(mem, odd, "odd", true, 0, C) == false) and odd.Speed == 0
    end
    -- the ledger on a scratch file
    local scratch = Bridge.data .. "animal_handling_selftest.lua"
    local sample = tidy({ maps = { Test_Map = { people = {
        ["R|3|Anna \"the\" Elder"] = { n = "Anna \"the\" Elder", f = 3, r = "R", role = 1, days = 12.3456, d = 1700, y = { [6] = 12.3456 }, tk = 40, lt = 5, b = 4 },
        ["R|4|Paulus"] = { n = "Paulus", f = 4, r = "R", role = 2, days = 100, d = 1701, y = {}, gone = 1790000000 },
        ["bad"] = "not a person",
    }, tot = { ticks = 40, lost = 5, balks = 4 }, events = { { day = 1700, n = "Anna", l = 2 } } } } })
    local wrote = writeLedger(scratch, sample)
    local back, err = readLedger(scratch)
    local p = back.maps.Test_Map and back.maps.Test_Map.people["R|3|Anna \"the\" Elder"]
    local q = back.maps.Test_Map and back.maps.Test_Map.people["R|4|Paulus"]
    out.ledger = { written = wrote == true, readBack = err == nil and p ~= nil and math.abs(p.days - 12.3456) < 0.0001 and p.y[6] ~= nil
                       and q ~= nil and q.days == 100 and q.gone == 1790000000 and back.maps.Test_Map.people.bad == nil
                       and back.maps.Test_Map.tot.lost == 5 and #back.maps.Test_Map.events == 1,
                   levelOfRead = p and LEVELS[levelOf(p.days)].name or nil }
    Bridge.writeFile(scratch, "return { maps = { oops = ")
    local broken, err2 = readLedger(scratch)
    local kept = Bridge.readFile(Bridge.data .. "animal_handling_selftest.unreadable.lua")
    out.brokenFile = { startedEmpty = type(broken.maps) == "table" and next(broken.maps) == nil, note = err2, copyKept = kept ~= nil }
    Bridge.writeFile(scratch, "return 42")
    local wrongShape, err3 = readLedger(scratch)
    out.wrongShape = { startedEmpty = next(wrongShape.maps) == nil, noted = err3 ~= nil }
    os.remove(scratch)
    os.remove(Bridge.data .. "animal_handling_selftest.unreadable.lua")
    return out
end

-- (the desk tests of tools\testkit run the pace rules on stand-ins)
if Bridge.TESTKIT then S.test = { setPace = setPace, release = release, ownSpeed = ownSpeed, BALK_SPEED = BALK_SPEED } end

-- on the platform: this feature's answer is a named service, given in start() below so that it goes with the plugin
-- when the plugin is switched off (the old Bridge.oxDriverLine name then routes through the core)
local oxDriverLine = Bridge.oxDriverLine

-- ---------------------------------------------------------------- the plugin (PLATFORM.md phase 5)
-- Everything above is the module mod_animal_handling.lua as it was until 2026-12-01, unchanged. This part makes it a built-in
-- plugin: the plugin's timer runs the module's tick (so the plugin card measures it, and the game-update check still
-- gates it), and the module entry Bridge.mods.animal_handling stays under the feature's old name for its records (copied with every
-- save), its settings, the game-update check and the other features that look it up.
local PLUGIN_FEATURE = "animal_handling"
return {
    name = PLUGIN_FEATURE,
    title = "Ox driving",
    version = "2.0.0",
    api = "1",
    feature = PLUGIN_FEATURE,
    about = "Ploughing with an ox becomes a skill: a novice's ox balks now and then, a master's never does and walks faster.",
    author = "Domesday",

    start = function(api)
        api.provide("oxDriving.line", oxDriverLine, "oxDriverLine")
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
        pcall(restoreAll)                                          -- every ox and driver we hold gets the game's own pace back
        local m = Bridge.mods[PLUGIN_FEATURE]
        if type(m) == "table" and m.plugin == PLUGIN_FEATURE then
            if type(m.records) == "table" and type(m.records.flush) == "function" then pcall(m.records.flush) end
            Bridge.mods[PLUGIN_FEATURE] = nil
        end
    end,
}