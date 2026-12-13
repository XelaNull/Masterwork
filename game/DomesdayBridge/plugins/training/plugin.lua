-- Training: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_training.lua; its text is below,
-- and the plugin part is at the end). Changed on 2026-12-13: training is no longer written into the game (see below).
-- mod_training: soldier training for the player's retainers.
--
-- What the game does on its own (v0.8.117. Read from the game's decompiled program on 2026-12-13 and UNTESTED in play:
-- game\research\redundancy_audit_2026-12-13\A_retinue.md, knowledge\game\inside-the-soldier-stat-rebuild-and-training.md):
--   every soldier has meleeTraining and archeryTraining; a hired retainer starts at melee 2.0, archery 0.
--   meleeTraining is the BASE of his fight numbers: each time he takes up or lays down his arms (a rally, a
--   stand-down) and at every load the game works out defence = 2 x meleeTraining and attack = 2 x meleeTraining + 1
--   and adds his equipment on top. AI lords weigh a squad by its leader's meleeTraining. Nothing reads
--   archeryTraining. The game can raise both by itself (a training task, +0.1 a stroke), but nothing hands that task out.
-- What this module did until 2026-12-13 and does no longer: it wrote its own growing number (2 towards 5) into the
--   game's meleeTraining, believing that the field fed nothing. By the game's code that was up to +6 attack and +6
--   defence a man, and its own percentage came on top of that.
-- What this module does:
--   * melee training grows slowly with game days survived, faster while the retinue is rallied, and
--     after fighting (read from the gain in combat experience, which this module never writes);
--   * archery training grows the same way, but only for a retainer who carries a ranged weapon;
--   * both stop growing at a cap. They live in this module's OWN records (data/training.lua, which follows the
--     save) and nowhere else: in normal running NOTHING is written to the game's meleeTraining or archeryTraining;
--   * training acts only through Bridge.setStatMod (one source, never stacked): up to +10% attack and +10% block
--     from melee training, up to +10% ranged attack from archery training.
-- The one write that is left, once per man (RESTORE_BASE below): a retainer whose game meleeTraining still holds the
-- raised value this module wrote there before 2026-12-13 gets the game's hire value 2.0 back. The game uses the field
-- only at his next rally, stand-down or load, so his attack and defence follow then; nothing is done to hurry that.
-- A value in the game's field that is not the one in our record is not ours: it is left alone and named in the status.
-- The game's archeryTraining is left as it is (nothing reads it).

local CONFIG = {
    ENABLED           = true,   -- false: training stops growing and its bonus is taken off every retainer (what was already earned stays in this mod's own records)
    MELEE_BASE        = 2.0,    -- melee training every retainer starts with in this mod's count
    MELEE_CAP         = 5.0,    -- melee training stops growing here (lowering it later never takes away what was earned)
    ARCHERY_BASE      = 0.0,    -- archery training every retainer starts with in this mod's count
    ARCHERY_CAP       = 3.0,    -- archery training stops growing here (likewise)
    PER_DAY_IDLE      = 0.0015, -- training gained per game day while stood down (about 0.55 a year)
    PER_DAY_RALLIED   = 0.004,  -- training gained per game day while rallied and drilling (about 1.5 a year)
    PER_XP            = 0.03,   -- training gained per point of combat experience earned in a fight
    MAX_XP_STEP       = 2.0,    -- a jump in experience larger than this in one step is a restore or an edit, not a fight: ignored
    MAX_DAYS_STEP     = 5,      -- most game days credited in one step (guards against clock jumps)
    MELEE_ATT_MAX     = 0.10,   -- the most attack that melee training can add
    MELEE_BLOCK_MAX   = 0.10,   -- the most block that melee training can add
    ARCHERY_RANGED_MAX = 0.10,  -- the most ranged attack that archery training can add
    BONUS_STEP        = 0.005,  -- the bonus moves in steps of this size (half a percent), so each change is large enough to be applied
    EVERY_TICKS       = 2,      -- do the work every this many 3-second ticks
    SAVE_EVERY_SEC    = 30,     -- write the records file at most this often
}
if Bridge.applySettings then Bridge.applySettings("training", CONFIG) end   -- the player's own values from data/settings.lua

local NAME = "training"
local FILE = Bridge.data .. "training.lua"
local EPS = 0.0005

-- The game's own meleeTraining: the one write this module still makes, once per man (2026-12-13; see the top).
local RESTORE_BASE = true        -- false: nothing at all is written to the game; a man whose field still holds our old value stays "owed"
local GAME_HIRE_MELEE = 2.0      -- what the game gives a hired retainer (a fixed number in its code, not a setting): the value put back
-- How far the game's value may be from the one in our record and still count as "the value this module wrote". Our
-- record is written a few seconds after the game takes its save, so it can be one step of growth ahead of the saved
-- field (0.06 at the very most, in the thick of a fight; mostly under 0.01). The game's own training moves in steps of 0.1.
local RESTORE_TOL = 0.05
local UNIT_CLASS = "/Script/ManorLords.SMUnit"

Bridge.G.training = Bridge.G.training or {}
local S = Bridge.G.training
S.units = S.units or {}          -- unit full name -> { melee, archery, lastDay, lastXp, name, rallied, g, was, saw, gm, ga }
S.counters = S.counters or {}
S.restore = S.restore or { wrote = 0, notSoldier = 0 }   -- this session's writes to the game's meleeTraining (the put-back)
S.tickNo = S.tickNo or 0
if S.shape ~= 2 then
    -- This file was loaded over what the module of before 2026-12-13 left in memory (a reload in a running game). That
    -- module wrote every man's training into the game, so each man it knew is owed the put-back, and its copy of the
    -- records file is read again in the new shape.
    S.ledger = nil
    for _, st in pairs(S.units) do
        if type(st) == "table" and st.g == nil and tonumber(st.melee) then st.g, st.was = "owed", st.melee end
    end
    S.shape = 2
end

local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end

-- ---------------------------------------------------------------- this module's records (data/training.lua)
-- One entry per man, under his name: { melee, archery, g = ..., was = ..., saw = ... }. melee and archery are HIS
-- TRAINING: this file is the truth for them, the game's fields are not. g says what became of the game's own
-- meleeTraining for him:
--   "owed"     this module wrote `was` into the game's field before 2026-12-13; putting 2.0 back is still to be decided
--   "back"     2.0 was put back, once (`saw`: what the field held)
--   "base"     the field was found at 2.0 already; nothing was written
--   "alone"    the field held `saw`, which is not the `was` we wrote: not ours, left alone
--   "failed"   the field held our value `saw`, the game refused the write of 2.0: not tried again
--   "norecord" the field held `saw` (above 2.0) and we had no record for him: left alone
--   "new"      first seen since 2026-12-13: this module never wrote his field
-- THE OLD SHAPE, written until 2026-12-13, is { melee, archery } and nothing else. The module of that time wrote that
-- very melee number into the game, so such an entry is read as g = "owed", was = melee.
local function loadLedger()
    if S.ledger then return S.ledger end
    local led = { level = "", day = -1, byName = {} }
    local text = Bridge.readFile(FILE)
    if text then
        local chunk = load(text, "=training", "t", {})
        if chunk then
            local ok, t = pcall(chunk)
            if ok and type(t) == "table" and type(t.byName) == "table" then
                led.level = tostring(t.level or "")
                led.day = tonumber(t.day) or -1
                for name, list in pairs(t.byName) do
                    if type(name) == "string" and type(list) == "table" then
                        local out = {}
                        for _, e in ipairs(list) do
                            local m, a = type(e) == "table" and tonumber(e[1]) or nil, type(e) == "table" and tonumber(e[2]) or nil
                            -- (not cut to the caps: training earned under a higher cap is kept)
                            if m and a then
                                local rec = { math.max(m, CONFIG.MELEE_BASE), math.max(a, CONFIG.ARCHERY_BASE) }
                                if type(e.g) == "string" then
                                    rec.g, rec.was, rec.saw = e.g, tonumber(e.was), tonumber(e.saw)
                                else
                                    rec.g, rec.was = "owed", m          -- the old shape
                                    led.oldShape = (led.oldShape or 0) + 1
                                end
                                out[#out + 1] = rec
                            end
                        end
                        led.byName[name] = out
                    end
                end
            end
        end
    end
    S.ledger = led
    return led
end

local function saveLedger(led)
    local names = {}
    for name, list in pairs(led.byName) do if #list > 0 then names[#names + 1] = name end end
    table.sort(names)
    local parts = {}
    for _, name in ipairs(names) do
        local vals = {}
        for _, e in ipairs(led.byName[name]) do
            local s = string.format("{ %.4f, %.4f, g = %q", e[1], e[2], tostring(e.g or "new"))
            if tonumber(e.was) then s = s .. string.format(", was = %.4f", e.was) end
            if tonumber(e.saw) then s = s .. string.format(", saw = %.4f", e.saw) end
            vals[#vals + 1] = s .. " }"
        end
        parts[#parts + 1] = string.format("  [%q] = { %s },", name, table.concat(vals, ", "))
    end
    Bridge.atomicWrite(FILE, string.format("-- soldier training, this mod's own record (none of it is written to the game): name = { { melee, archery, g = what became of the game's own meleeTraining, was = what this mod once wrote there, saw = what the field held when that was settled }, ... }\nreturn { level = %q, day = %d, byName = {\n%s\n} }\n",
        led.level, led.day, table.concat(parts, "\n")))
    S.lastSave = os.time()
    S.dirty = false
end

-- ---------------------------------------------------------------- game lookups
-- Game day counter (verified: engine:getDaysTotal() returns a number, 365 days a year).
local function gameDay(anyUnit)
    local day = nil
    pcall(function()
        local e = anyUnit.masterPtr
        if e and e:IsValid() then
            local d = e:getDaysTotal()
            if type(d) == "number" and d >= 0 then day = math.floor(d) end
        end
    end)
    return day
end

-- Which retainers are rallied right now: the members of each region's retinue squad.
local function ralliedSet()
    local set = {}
    pcall(function()
        local sc = FindFirstOf("SquadComponent")
        if not sc or not sc:IsValid() then return end
        for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
            pcall(function()
                local id = r.retinueSquadID.Value
                if not id or id <= 0 then return end
                local arr = sc:GetSquad({ Value = id }).unitArr
                for i = 1, #arr do
                    pcall(function()
                        local u = arr[i]:get()
                        if u and u:IsValid() then set[u:GetFullName()] = true end
                    end)
                end
            end)
        end
    end)
    return set
end

local function bonusFor(melee, archery)
    -- A cap set no higher than the starting value means "no training of this kind": a share of 0, never a
    -- division by zero (a "not a number" bonus would also blot out every other bonus on that stat).
    local function share(v, base, cap)
        if not (cap > base) then return 0 end
        return clamp((v - base) / (cap - base), 0, 1)
    end
    local fm = share(melee, CONFIG.MELEE_BASE, CONFIG.MELEE_CAP)
    local fa = share(archery, CONFIG.ARCHERY_BASE, CONFIG.ARCHERY_CAP)
    -- Whole steps only: the shared applier skips a change smaller than 0.001 of a stat point and then
    -- believes it was made, so a bonus that creeps up a hair per day would never reach the soldier.
    local function q(v)
        if not (CONFIG.BONUS_STEP > 0) then return v end   -- no step set: the bonus as it is
        return math.floor(v / CONFIG.BONUS_STEP + 0.0001) * CONFIG.BONUS_STEP
    end
    return { att = q(CONFIG.MELEE_ATT_MAX * fm), block = q(CONFIG.MELEE_BLOCK_MAX * fm), rangedAtt = q(CONFIG.ARCHERY_RANGED_MAX * fa) }
end

-- ---------------------------------------------------------------- the game's own meleeTraining: the one-time put-back
-- Is this object one of the game's soldiers? Asked before the one write this module makes to the game.
local function isSoldier(u)
    local ok, v = pcall(function()
        local c = StaticFindObject(UNIT_CLASS)
        return c ~= nil and c:IsValid() and u:IsValid() and u:IsA(c) == true
    end)
    return ok and v == true
end

-- What the game's field is expected to hold for a record (to pair namesakes with their records after a load).
local function fieldOf(e)
    if e.g == "owed" then return tonumber(e.was) or e[1] end
    if e.g == "alone" or e.g == "norecord" then return tonumber(e.saw) or GAME_HIRE_MELEE end
    return GAME_HIRE_MELEE
end

-- A man whose record says "owed": this module once wrote st.was into his meleeTraining. Settled once per man, and the
-- record keeps the outcome, so it is never looked at again for him:
--   the field is at the hire value already            -> "base", nothing written
--   the field holds the value we wrote, above 2.0     -> 2.0 is written, once: "back"
--   the field holds anything else                     -> not ours: "alone", nothing written
-- gm is the field as read in this step (a plain number). Returns what the field holds afterwards.
-- The game uses the field only at the man's next rally, stand-down or load; nothing here tries to force that.
local function settleBase(u, st, gm, name)
    local was = tonumber(st.was) or st.melee
    if math.abs(gm - GAME_HIRE_MELEE) <= EPS then
        st.g, st.saw = "base", gm
        return gm
    end
    if gm > GAME_HIRE_MELEE and math.abs(gm - was) <= RESTORE_TOL then
        if not isSoldier(u) then
            -- not an object of the game's soldier class (or the class is not there): nothing is written, and he stays owed
            S.restore.notSoldier = (S.restore.notSoldier or 0) + 1
            return gm
        end
        S.lastSave = nil                         -- the record of it goes to the file in this very step
        local wrote = pcall(function() u.meleeTraining = GAME_HIRE_MELEE end)
        if not wrote then
            -- the game refused the write: said once, and not tried again for him
            st.g, st.saw = "failed", gm
            S.restore.failed = (S.restore.failed or 0) + 1
            return gm
        end
        st.g, st.saw = "back", gm
        S.restore.wrote = (S.restore.wrote or 0) + 1
        local now = nil
        pcall(function() now = u.meleeTraining end)
        if type(now) ~= "number" or math.abs(now - GAME_HIRE_MELEE) > EPS then S.restore.oddReadBack = tostring(name) .. ": " .. tostring(now) end
        if Bridge.log then
            pcall(Bridge.log, string.format("training: %s's meleeTraining put back to %.1f, once (it held %.3f, written by this mod before 2026-12-13). The game works his attack and defence out again at his next rally, stand-down or load.",
                tostring(name), GAME_HIRE_MELEE, gm))
        end
        return GAME_HIRE_MELEE
    end
    st.g, st.saw = "alone", gm
    return gm
end

-- ---------------------------------------------------------------- the work
local function step()
    local units = Bridge.retinueUnits()
    if #units == 0 then S.note = "no retainers found (no world loaded, or the player has none)"; return end
    -- the calendar is asked of a living retainer (a dead one is only ever looked at to drop his bonus)
    local day = nil
    for _, u in ipairs(units) do
        local alive = false
        pcall(function() alive = u:IsValid() and not u.dead end)
        if alive then day = gameDay(u); break end
    end
    if not day then S.note = "game calendar not found: doing nothing"; return end
    local level = Bridge.levelName()
    -- Another map, or the calendar went backwards: a different game or an older save was loaded. Unit
    -- object names can repeat after a load, so what this session remembered must not be carried over.
    if (S.level and S.level ~= level) or (S.day and day < S.day) then
        S.units = {}
        S.counters.worldChanged = (S.counters.worldChanged or 0) + 1
    end
    S.day, S.level = day, level
    local led = loadLedger()
    -- The records file belongs to one point in one game (the core keeps a copy of it with every save and puts that
    -- copy in place when the save is loaded). An earlier day or another map means the file is not this game's: then
    -- nothing of it is used, the men start again in this module's count, and the game's fields are left alone.
    local ledgerUsable = (led.level == level) and (led.day >= 0) and (day >= led.day - 1)
    S.ledgerUsable = ledgerUsable
    local rallied = ralliedSet()

    -- collect the living, drop the dead
    local byName, seenKeys, deadNames, deadKeys = {}, {}, {}, {}
    S.deadSeen = S.deadSeen or {}                       -- dead men already dealt with (unit key -> true)
    for _, u in ipairs(units) do
        pcall(function()
            if not u:IsValid() then return end
            local key = u:GetFullName()
            if u.dead then
                deadKeys[key] = true
                -- the first look at him dead: the records file is written again, without him (it is the only place
                -- his training is kept, so that must not wait until somebody else's training changes)
                if not S.deadSeen[key] then S.deadSeen[key] = true; S.dirty = true end
                if S.units[key] then S.units[key] = nil end
                Bridge.setStatMod(u, NAME, nil)
                -- his training dies with him: a later recruit of the same name must not inherit it
                pcall(function() deadNames[u.DisplayName:ToString()] = true end)
                return
            end
            local m, a, xp = u.meleeTraining, u.archeryTraining, u.combatExperience
            if type(m) ~= "number" or type(a) ~= "number" or type(xp) ~= "number" then return end
            local name = u.DisplayName:ToString()
            seenKeys[key] = true
            byName[name] = byName[name] or {}
            table.insert(byName[name], { unit = u, key = key, name = name, m = m, a = a, xp = xp })
        end)
    end

    -- A man renamed on the retinue screen: the same unit (same key) under a new name, with the game's numbers
    -- last seen on him. He keeps his session state, and his entry under the OLD name leaves the records file,
    -- so that a later recruit who gets the old name does not inherit his training.
    for name, live in pairs(byName) do
        for _, L in ipairs(live) do
            local st = S.units[L.key]
            if st and st.name and st.name ~= name and st.melee and st.archery
                and math.abs(L.m - (st.gm or L.m)) <= 0.01 and math.abs(L.a - (st.ga or L.a)) <= 0.01 then
                local old = st.name
                local list = led.byName[old]
                if type(list) == "table" then
                    local best, bd = nil, nil
                    for i, e in ipairs(list) do
                        local d = math.abs(e[1] - st.melee) + math.abs(e[2] - st.archery)
                        if not bd or d < bd then best, bd = i, d end
                    end
                    if best then table.remove(list, best) end
                    if #list == 0 then led.byName[old] = nil end
                end
                st.name = name
                S.dirty = true
                S.counters.renamed = (S.counters.renamed or 0) + 1
                S.lastRename = "'" .. old .. "' is now '" .. name .. "'"
            end
        end
    end

    local newByName = {}
    for name, live in pairs(byName) do
        -- Namesakes are paired with their records the same way at every load: the man with the higher value in the
        -- game's field first (while the field still holds what we wrote, that IS his record), then the more experienced.
        table.sort(live, function(x, y)
            if x.m ~= y.m then return x.m > y.m end
            if x.xp ~= y.xp then return x.xp > y.xp end
            return x.key < y.key
        end)
        -- The records still free for a man seen for the first time: all of this name, less one for each man already
        -- known in this session (his own: the nearest to what he has), so that a recruit who shares a veteran's name
        -- does not get the veteran's record.
        local pool = {}
        for _, e in ipairs(ledgerUsable and led.byName[name] or {}) do pool[#pool + 1] = e end
        for _, L in ipairs(live) do
            local known = S.units[L.key]
            if known and known.name == name and known.melee and known.archery then
                local best, bd = nil, nil
                for i, e in ipairs(pool) do
                    local d = math.abs(e[1] - known.melee) + math.abs(e[2] - known.archery)
                    if not bd or d < bd then best, bd = i, d end
                end
                if best then table.remove(pool, best) end
            end
        end
        table.sort(pool, function(x, y)
            local fx, fy = fieldOf(x), fieldOf(y)
            if fx ~= fy then return fx > fy end
            return x[1] > y[1]
        end)
        local nextFree = 0
        local out = {}
        for _, L in ipairs(live) do
            local u, st = L.unit, S.units[L.key]
            if st and st.name ~= name then st = nil end   -- the object name now belongs to someone else
            local m, a
            if not st then
                -- First sight of this soldier in this session. His training is what OUR record says, whatever the game's
                -- fields hold; a man we have no record of starts at the starting values.
                nextFree = nextFree + 1
                local e = pool[nextFree]
                st = { lastDay = day, lastXp = L.xp }
                if e then
                    m, a = e[1], e[2]
                    st.g, st.was, st.saw = e.g, e.was, e.saw
                    S.counters.fromRecord = (S.counters.fromRecord or 0) + 1
                else
                    m, a = CONFIG.MELEE_BASE, CONFIG.ARCHERY_BASE
                    -- no record of ours: a value above the hire value in the game's field cannot be shown to be ours
                    if L.m > GAME_HIRE_MELEE + EPS then st.g, st.saw = "norecord", L.m else st.g = "new" end
                end
                S.units[L.key] = st
            else
                m, a = st.melee, st.archery
                -- growth since the last step
                local dDays = day - st.lastDay
                if dDays < 0 then dDays = 0 elseif dDays > CONFIG.MAX_DAYS_STEP then dDays = CONFIG.MAX_DAYS_STEP end
                local dXp = L.xp - st.lastXp
                if dXp < 0 or dXp > CONFIG.MAX_XP_STEP then dXp = 0 end
                local gain = dDays * (rallied[L.key] and CONFIG.PER_DAY_RALLIED or CONFIG.PER_DAY_IDLE) + dXp * CONFIG.PER_XP
                -- growth stops at the cap; a man already above it (earned under a higher cap) keeps what he has
                if gain > 0 then
                    if m < CONFIG.MELEE_CAP then m = math.min(CONFIG.MELEE_CAP, m + gain) end
                    local ranged = false
                    pcall(function() ranged = (u.rangedAtt or 0) > 0 end)
                    if ranged and a < CONFIG.ARCHERY_CAP then a = math.min(CONFIG.ARCHERY_CAP, a + gain) end
                end
                st.lastDay, st.lastXp = day, L.xp
            end
            m = math.max(m, CONFIG.MELEE_BASE)
            a = math.max(a, CONFIG.ARCHERY_BASE)
            -- (Until 2026-12-13 m and a were written to the game's meleeTraining and archeryTraining here. No longer:
            -- they are this module's own numbers and reach the soldier only as the percentages below.)
            if not st.melee or math.abs(st.melee - m) > 0.00001 or math.abs(st.archery - a) > 0.00001 then S.dirty = true end
            st.melee, st.archery, st.name, st.rallied = m, a, name, rallied[L.key] and true or false
            -- the game's own field: the put-back of our old value, settled once per man
            local gm, gWas = L.m, st.g
            if st.g == "owed" and RESTORE_BASE then gm = settleBase(u, st, L.m, name) end
            if st.g ~= gWas then S.dirty = true end
            st.gm, st.ga = gm, L.a                       -- the game's two numbers as last seen on him (reported; never used as his training)
            Bridge.setStatMod(u, NAME, bonusFor(m, a))
            out[#out + 1] = { m, a, g = st.g, was = st.was, saw = st.saw }
        end
        newByName[name] = out
    end

    -- forget session state of soldiers that no longer exist (for example after a load)
    for key, _ in pairs(S.units) do if not seenKeys[key] then S.units[key] = nil end end
    for key, _ in pairs(S.deadSeen) do if not deadKeys[key] then S.deadSeen[key] = nil end end

    -- keep ledger names that are simply not present right now only while the file is for this game
    if ledgerUsable then
        for name, list in pairs(led.byName) do if not newByName[name] and not deadNames[name] then newByName[name] = list end end
    end
    if led.level ~= level or not ledgerUsable then S.dirty = true end
    led.byName, led.level, led.day = newByName, level, day
    if S.dirty and (not S.lastSave or os.time() - S.lastSave >= CONFIG.SAVE_EVERY_SEC) then saveLedger(led) end
    S.note = "ok"
end

Bridge.mods[NAME] = {
    config = CONFIG,
    tick = function()
        S.tickNo = S.tickNo + 1
        if S.tickNo % math.max(1, math.floor(tonumber(CONFIG.EVERY_TICKS) or 1)) ~= 0 then return end   -- (0 from settings: every tick, never a division by zero)
        if not CONFIG.ENABLED then
            -- switched off: take the bonus off once, forget the session state, write nothing (to the game or to the
            -- records: what was earned stays in the records file, and no put-back is made while off)
            if not S.cleared then
                for _, u in ipairs(Bridge.retinueUnits()) do
                    pcall(function() if u:IsValid() then Bridge.setStatMod(u, NAME, nil) end end)
                end
                S.units, S.cleared = {}, true
            end
            S.note = "switched off"
            return
        end
        S.cleared = nil
        local t0 = os.clock()
        step()
        S.lastMs = (os.clock() - t0) * 1000
    end,
    -- For the core, which keeps a copy of the record files with every save of the game (commands.lua).
    records = {
        files = { "training.lua" },
        -- The records file is written at most every SAVE_EVERY_SEC seconds, so up to that much may still be only
        -- in memory when the game saves: write it now. Plain Lua (no game calls) and it never throws.
        -- (Since 2026-12-13 this file is the ONLY place a man's training is kept: the game's fields no longer hold it.)
        flush = function()
            pcall(function()
                if S.dirty and S.ledger then saveLedger(S.ledger) end
            end)
        end,
        -- The core has just put another training.lua in place (a save was loaded), or removed it: forget what
        -- was read from the old file and everything remembered about the old game's soldiers, and write none
        -- of it back. The next tick reads the new file; no file means nothing is remembered yet.
        reload = function()
            S.ledger = nil              -- the records file's contents, read again by loadLedger()
            S.dirty = false             -- nothing of the old game is waiting to be written
            S.lastSave = nil
            S.units = {}                -- per soldier: training, last day and last experience seen (the baselines for growth)
            S.deadSeen = nil            -- the dead of the old game
            S.day, S.level = nil, nil   -- the last day and map seen
            S.ledgerUsable = nil
            S.tickNo = -1               -- do the work on the very next tick
        end,
    },
}

-- A text in the player's language (the English is the key in lang/<language>.lua); English when there is none.
local function tr(s, a)
    local D = Bridge.Domesday
    if D and D.t then
        local ok, r = pcall(D.t, s, a, NAME)
        if ok and type(r) == "string" then return r end
    end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end end))
end

-- One man's training as the player reads it on the retinue screen (after "Training: "): how far he is, what it
-- gives him, and whether he is drilling now (a rallied retinue trains faster). Kept short: the screen's line is 62.
local function playerLine(st, b)
    local parts = { tr("melee {have} of {cap}", { have = string.format("%.1f", st.melee), cap = string.format("%g", tonumber(CONFIG.MELEE_CAP) or 0) }) }
    if st.archery >= 0.05 then                                     -- archery is left out for a man who has none
        parts[#parts + 1] = tr("archery {have} of {cap}", { have = string.format("%.1f", st.archery), cap = string.format("%g", tonumber(CONFIG.ARCHERY_CAP) or 0) })
    end
    if b.att > 0 and math.abs(b.att - b.block) < 0.00001 then
        parts[#parts + 1] = tr("+{pct}% attack and block", { pct = string.format("%.1f", b.att * 100) })
    else
        if b.att > 0 then parts[#parts + 1] = tr("+{pct}% attack", { pct = string.format("%.1f", b.att * 100) }) end
        if b.block > 0 then parts[#parts + 1] = tr("+{pct}% block", { pct = string.format("%.1f", b.block * 100) }) end
    end
    if b.rangedAtt > 0 then parts[#parts + 1] = tr("+{pct}% ranged attack", { pct = string.format("%.1f", b.rangedAtt * 100) }) end
    parts[#parts + 1] = st.rallied and tr("drilling") or tr("at rest")
    return table.concat(parts, ", ")
end

-- What became of the game's own meleeTraining for one man, in plain words (for the status; English, not shown in the game).
local function fieldWords(st)
    local saw, was = tonumber(st.saw), tonumber(st.was)
    local function n(v) return v and string.format("%.3f", v) or "?" end
    if st.g == "back" then return "put back to " .. string.format("%.1f", GAME_HIRE_MELEE) .. " once (it held " .. n(saw) .. ", written by this mod)" end
    if st.g == "base" then return "found at the hire value already: nothing written" end
    if st.g == "alone" then return "left alone: the game holds " .. n(saw) .. ", which is not the " .. n(was) .. " this mod wrote" end
    if st.g == "norecord" then return "left alone: the game holds " .. n(saw) .. " and this mod has no record of him" end
    if st.g == "failed" then return "left alone: the game refused the write of " .. string.format("%.1f", GAME_HIRE_MELEE) .. " (it holds " .. n(saw) .. ")" end
    if st.g == "owed" then return "still holds what this mod wrote (" .. n(was) .. "): the put-back is owed" end
    return "never written by this mod"
end

-- What the module is doing right now.
Bridge.commands.training_status = function()
    local list, nRallied = {}, 0
    local field = { putBack = 0, alreadyAtHireValue = 0, neverWritten = 0, leftAlone = 0, owed = 0, leftAloneWhy = {} }
    for key, st in pairs(S.units) do
        if st.melee then
            local b = bonusFor(st.melee, st.archery)
            if st.rallied then nRallied = nRallied + 1 end
            -- key: the unit's full name, so that the retinue screen can tell two men of one name apart
            -- line: the ready sentence the retinue screen shows (in the player's language; left out if it cannot be made)
            local okLine, said = pcall(playerLine, st, b)
            local words = fieldWords(st)
            if st.g == "back" then field.putBack = field.putBack + 1
            elseif st.g == "base" then field.alreadyAtHireValue = field.alreadyAtHireValue + 1
            elseif st.g == "owed" then field.owed = field.owed + 1
            elseif st.g == "alone" or st.g == "norecord" or st.g == "failed" then
                field.leftAlone = field.leftAlone + 1
                field.leftAloneWhy[#field.leftAloneWhy + 1] = tostring(st.name) .. ": " .. words
            else field.neverWritten = field.neverWritten + 1 end
            -- melee, archery: his training in this mod's records. gameMelee: the game's own field as last read (not his training).
            list[#list + 1] = { name = st.name, key = key, melee = string.format("%.3f", st.melee), archery = string.format("%.3f", st.archery),
                rallied = st.rallied, attPct = string.format("%.2f", b.att * 100), blockPct = string.format("%.2f", b.block * 100),
                rangedPct = string.format("%.2f", b.rangedAtt * 100), line = okLine and said or nil,
                gameMelee = tonumber(st.gm) and string.format("%.3f", st.gm) or "not read", gameMeleeState = words }
        end
    end
    table.sort(list, function(x, y) return tostring(x.name) < tostring(y.name) end)
    table.sort(field.leftAloneWhy)
    -- the game's own meleeTraining: what this module still does to it (the one-time put-back), in counts of the living men
    field.restoreBase = RESTORE_BASE
    field.hireValue, field.tolerance = GAME_HIRE_MELEE, RESTORE_TOL
    field.writesThisSession = S.restore.wrote or 0
    field.notOfTheSoldierClass = S.restore.notSoldier or 0
    field.oddReadBack = S.restore.oddReadBack or "none"
    field.oldShapeEntriesRead = S.ledger and S.ledger.oldShape or 0
    field.owedNote = (field.owed > 0) and (RESTORE_BASE and "owed men are settled at the next step" or "RESTORE_BASE is false: nothing is written, the old values stay in the game") or "none"
    field.inNormalRunning = "nothing is written to the game's meleeTraining or archeryTraining: training is kept in this mod's records and acts only as percentages through the shared stat changes"
    field.whenItShows = "The game works a soldier's attack and defence out from meleeTraining only when he takes up or lays down his arms (a rally, a stand-down) and when a save is loaded. A man who was put back keeps his old attack and defence until then. This mod does nothing to hurry it."
    field.evidence = "read from the game's decompiled program on 2026-12-13, untested in play (game\\research\\redundancy_audit_2026-12-13\\A_retinue.md)"
    return {
        module = NAME, enabled = CONFIG.ENABLED, state = (S.note == "ok" and "running") or S.note or "not run yet",
        level = S.ledger and S.ledger.level or "", dayNumber = S.day or -1, dataFile = FILE,
        retainerCount = #list, rallied = nRallied, ledgerUsable = S.ledgerUsable and true or false,
        takenFromRecords = S.counters.fromRecord or 0,
        worldChanges = S.counters.worldChanged or 0, renames = S.counters.renamed or 0, lastRename = S.lastRename or "none",
        lastTickMs = string.format("%.2f", S.lastMs or 0),
        caps = { melee = CONFIG.MELEE_CAP, archery = CONFIG.ARCHERY_CAP, attPct = CONFIG.MELEE_ATT_MAX * 100, blockPct = CONFIG.MELEE_BLOCK_MAX * 100, rangedPct = CONFIG.ARCHERY_RANGED_MAX * 100 },
        perDay = { idle = tostring(CONFIG.PER_DAY_IDLE), rallied = tostring(CONFIG.PER_DAY_RALLIED), perXp = tostring(CONFIG.PER_XP) },
        gameField = field,
        retainers = list,   -- the same field name as in quirks_status and service_record_status
    }
end

-- for the desk tests only (tools\testkit): the rules, and the one constant a test must be able to turn
if Bridge.TESTKIT then
    S.test = { bonusFor = bonusFor, hireValue = GAME_HIRE_MELEE, tolerance = RESTORE_TOL,
        setRestoreBase = function(on) RESTORE_BASE = on and true or false end }
end

-- ---------------------------------------------------------------- the plugin (PLATFORM.md phase 5)
-- Everything above is the module mod_training.lua (as it was until 2026-12-01, and changed on 2026-12-13: the top of
-- this file says how). This part makes it a built-in
-- plugin: the plugin's timer runs the module's tick (so the plugin card measures it, and the game-update check still
-- gates it), and the module entry Bridge.mods.training stays under the feature's old name for its records (copied with every
-- save), its settings, the game-update check and the other features that look it up.
local PLUGIN_FEATURE = "training"
return {
    name = PLUGIN_FEATURE,
    title = "Soldier training",
    version = "2.0.0",
    api = "1",
    feature = PLUGIN_FEATURE,
    about = "Retainers train over time, faster while rallied and after each battle: melee training raises attack and block, archery raises ranged attack for men with a bow, up to +10% each.",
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
        if type(m) == "table" and m.plugin == PLUGIN_FEATURE then
            if type(m.records) == "table" and type(m.records.flush) == "function" then pcall(m.records.flush) end
            Bridge.mods[PLUGIN_FEATURE] = nil
        end
        -- the bonus goes with the plugin (rewards audit Q6, 2026-12-06): this source is taken off every soldier's
        -- shared stat changes (plain Lua, no game call); the core's applier puts the game's values back at its next
        -- look. What was earned stays in the records, and the bonus comes back when the plugin is switched on again.
        pcall(function()
            for _, t in pairs(Bridge.G.statMods or {}) do if type(t) == "table" then t[NAME] = nil end end
        end)
    end,
}