-- Training: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_training.lua; its text is below,
-- unchanged, and the plugin part is at the end).
-- mod_training: soldier training for the player's retainers.
--
-- What the game does on its own (checked in the live game, v0.8.117):
--   every soldier has meleeTraining and archeryTraining; retainers start at melee 2, archery 0 and the
--   numbers never move and feed nothing we could observe. The "Archery range" building that was meant
--   to raise them has no blueprint, so it stays hidden.
-- What this module does:
--   * melee training grows slowly with game days survived, faster while the retinue is rallied, and
--     after fighting (read from the gain in combat experience, which this module never writes);
--   * archery training grows the same way, but only for a retainer who carries a ranged weapon;
--   * both stop growing at a cap and are written to the game's own fields (which the game stores in the save);
--   * training gives a small capped bonus through Bridge.setStatMod (one source, never stacked).
-- A side file (data/training.lua) remembers the values in case the game hands a retainer back at the
-- starting values; it is only used to put back what was lost, never to add.

local CONFIG = {
    ENABLED           = true,   -- false: training stops growing and its bonus is taken off every retainer (what was already earned stays in the game's own fields)
    MELEE_BASE        = 2.0,    -- melee training every retainer starts with (the game's own value)
    MELEE_CAP         = 5.0,    -- melee training stops growing here (lowering it later never takes away what was earned)
    ARCHERY_BASE      = 0.0,    -- archery training every retainer starts with (the game's own value)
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
    SAVE_EVERY_SEC    = 30,     -- write the side file at most this often
}
if Bridge.applySettings then Bridge.applySettings("training", CONFIG) end   -- the player's own values from data/settings.lua

local NAME = "training"
local FILE = Bridge.data .. "training.lua"
local EPS = 0.0005

Bridge.G.training = Bridge.G.training or {}
local S = Bridge.G.training
S.units = S.units or {}          -- unit full name -> { melee, archery, lastDay, lastXp }
S.counters = S.counters or { restored = 0, adopted = 0, pushedBack = 0 }
S.tickNo = S.tickNo or 0

local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end

-- ---------------------------------------------------------------- side file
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
                            local m, a = tonumber(e[1]), tonumber(e[2])
                            -- (not cut to the caps: training earned under a higher cap is kept)
                            if m and a then out[#out + 1] = { math.max(m, CONFIG.MELEE_BASE), math.max(a, CONFIG.ARCHERY_BASE) } end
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
        for _, e in ipairs(led.byName[name]) do vals[#vals + 1] = string.format("{ %.4f, %.4f }", e[1], e[2]) end
        parts[#parts + 1] = string.format("  [%q] = { %s },", name, table.concat(vals, ", "))
    end
    Bridge.atomicWrite(FILE, string.format("-- soldier training: name = { { melee, archery }, ... }\nreturn { level = %q, day = %d, byName = {\n%s\n} }\n",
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
    -- The side file belongs to one point in one game. An earlier day or another map means an older
    -- save or a new game: then the game's own values are the truth and nothing is put back.
    local ledgerUsable = (led.level == level) and (led.day >= 0) and (day >= led.day - 1)
    S.ledgerUsable = ledgerUsable
    local rallied = ralliedSet()

    -- collect the living, drop the dead
    local byName, seenKeys, deadNames = {}, {}, {}
    for _, u in ipairs(units) do
        pcall(function()
            if not u:IsValid() then return end
            local key = u:GetFullName()
            if u.dead then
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

    -- A man renamed on the retinue screen: the same unit (same key) under a new name, with the training
    -- last seen on him. He keeps his session state, and his entry under the OLD name leaves the side file,
    -- so that a later recruit who gets the old name does not inherit his training.
    for name, live in pairs(byName) do
        for _, L in ipairs(live) do
            local st = S.units[L.key]
            if st and st.name and st.name ~= name and st.melee and st.archery
                and math.abs(L.m - st.melee) <= 0.01 and math.abs(L.a - st.archery) <= 0.01 then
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
        table.sort(live, function(x, y) if x.m ~= y.m then return x.m > y.m end return x.key < y.key end)
        local stored = ledgerUsable and led.byName[name] or {}
        table.sort(stored, function(x, y) return x[1] > y[1] end)
        local out = {}
        for i, L in ipairs(live) do
            local u, st = L.unit, S.units[L.key]
            if st and st.name ~= name then st = nil end   -- the object name now belongs to someone else
            local m, a = L.m, L.a
            if not st then
                -- first sight of this soldier in this session
                local e = stored[i]
                if e and m <= CONFIG.MELEE_BASE + EPS and a <= CONFIG.ARCHERY_BASE + EPS and (e[1] > m + EPS or e[2] > a + EPS) then
                    -- the game handed him back at the starting values: put back what he had
                    m, a = math.max(m, e[1]), math.max(a, e[2])
                    S.counters.restored = S.counters.restored + 1
                end
                st = { lastDay = day, lastXp = L.xp }
                S.units[L.key] = st
            else
                if m < st.melee - EPS or a < st.archery - EPS then
                    -- the game lowered it during play (for example when re-equipping): keep what was earned
                    m, a = math.max(m, st.melee), math.max(a, st.archery)
                    S.counters.pushedBack = S.counters.pushedBack + 1
                elseif m > st.melee + EPS or a > st.archery + EPS then
                    S.counters.adopted = S.counters.adopted + 1   -- raised by the game or an editor: accept
                end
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
            if math.abs(m - L.m) > 0.00001 then u.meleeTraining = m end
            if math.abs(a - L.a) > 0.00001 then u.archeryTraining = a end
            if not st.melee or math.abs(st.melee - m) > 0.00001 or math.abs(st.archery - a) > 0.00001 then S.dirty = true end
            st.melee, st.archery, st.name, st.rallied = m, a, name, rallied[L.key] and true or false
            Bridge.setStatMod(u, NAME, bonusFor(m, a))
            out[#out + 1] = { m, a }
        end
        newByName[name] = out
    end

    -- forget session state of soldiers that no longer exist (for example after a load)
    for key, _ in pairs(S.units) do if not seenKeys[key] then S.units[key] = nil end end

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
            -- switched off: take the bonus off once, forget the session state, write nothing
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
        -- The side file is written at most every SAVE_EVERY_SEC seconds, so up to that much may still be only
        -- in memory when the game saves: write it now. Plain Lua (no game calls) and it never throws.
        flush = function()
            pcall(function()
                if S.dirty and S.ledger then saveLedger(S.ledger) end
            end)
        end,
        -- The core has just put another training.lua in place (a save was loaded), or removed it: forget what
        -- was read from the old file and everything remembered about the old game's soldiers, and write none
        -- of it back. The next tick reads the new file; no file means nothing is remembered yet.
        reload = function()
            S.ledger = nil              -- the side file's contents, read again by loadLedger()
            S.dirty = false             -- nothing of the old game is waiting to be written
            S.lastSave = nil
            S.units = {}                -- per soldier: training, last day and last experience seen (the baselines for growth)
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

-- What the module is doing right now.
Bridge.commands.training_status = function()
    local list, nRallied = {}, 0
    for key, st in pairs(S.units) do
        if st.melee then
            local b = bonusFor(st.melee, st.archery)
            if st.rallied then nRallied = nRallied + 1 end
            -- key: the unit's full name, so that the retinue screen can tell two men of one name apart
            -- line: the ready sentence the retinue screen shows (in the player's language; left out if it cannot be made)
            local okLine, said = pcall(playerLine, st, b)
            list[#list + 1] = { name = st.name, key = key, melee = string.format("%.3f", st.melee), archery = string.format("%.3f", st.archery),
                rallied = st.rallied, attPct = string.format("%.2f", b.att * 100), blockPct = string.format("%.2f", b.block * 100),
                rangedPct = string.format("%.2f", b.rangedAtt * 100), line = okLine and said or nil }
        end
    end
    table.sort(list, function(x, y) return tostring(x.name) < tostring(y.name) end)
    return {
        module = NAME, enabled = CONFIG.ENABLED, state = (S.note == "ok" and "running") or S.note or "not run yet",
        level = S.ledger and S.ledger.level or "", dayNumber = S.day or -1, dataFile = FILE,
        retainerCount = #list, rallied = nRallied, ledgerUsable = S.ledgerUsable and true or false,
        restoredFromFile = S.counters.restored, keptAfterGameLoweredIt = S.counters.pushedBack, acceptedHigherValue = S.counters.adopted,
        worldChanges = S.counters.worldChanged or 0, renames = S.counters.renamed or 0, lastRename = S.lastRename or "none",
        lastTickMs = string.format("%.2f", S.lastMs or 0),
        caps = { melee = CONFIG.MELEE_CAP, archery = CONFIG.ARCHERY_CAP, attPct = CONFIG.MELEE_ATT_MAX * 100, blockPct = CONFIG.MELEE_BLOCK_MAX * 100, rangedPct = CONFIG.ARCHERY_RANGED_MAX * 100 },
        perDay = { idle = tostring(CONFIG.PER_DAY_IDLE), rallied = tostring(CONFIG.PER_DAY_RALLIED), perXp = tostring(CONFIG.PER_XP) },
        retainers = list,   -- the same field name as in quirks_status and service_record_status
    }
end

-- ---------------------------------------------------------------- the plugin (PLATFORM.md phase 5)
-- Everything above is the module mod_training.lua as it was until 2026-12-01, unchanged. This part makes it a built-in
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