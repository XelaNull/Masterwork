-- Retinue skills: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_retinue_skills.lua; its text is below,
-- unchanged, and the plugin part is at the end).
-- retinue_skills: the retinue skill tree the game's retinue screen was laid out for.
--
-- What the game has (checked live): the retinue screen adds up the retainers' combatExperience and shows it
-- as "<sum> / 1,000" over four empty tier rows (I..IV) of four padlocked skill buttons each. Nothing is
-- behind them. A retinue holds at most 24 men and this mod's experience bonus tops out at 41 per man, so
-- 24 x 41 = 984: the designers' 1,000 is very nearly "a full retinue of fully seasoned men".
--
-- What this module does with that:
--   * POOL   The retinue's expertise is the game's own figure: the sum of its living retainers' experience.
--            It is read fresh every tick, never stored, so it cannot stack or drift.
--   * TIERS  Four tiers open at pool thresholds (CONFIG.tiers). They are far below 1,000 on purpose: a
--            starting retinue of five has 25, and a campaign rarely fields 24 champions.
--   * SKILLS Each tier offers three skills; the player picks ONE per tier. A skill is a small percentage
--            change for every retainer of that retinue, handed to the shared Bridge.setStatMod service
--            (source "retinue_skills"), so it never stacks and disappears if this module is switched off.
--            All skills together can never move one stat by more than CONFIG.maxPerStat.
--   * A tier whose threshold is no longer met (a veteran died) goes dormant; the choice is kept.
--   * The choices are the only thing remembered: data/retinue_skills.lua, per map and retinue region.
--
-- Choosing is done on the retinue screen by mod_retinue_ui.lua (click a slot; or Ctrl+M / Ctrl+N), which
-- calls Bridge.mods.retinue_skills.view / chooseSlot / takeKeys / dropKeys. Without that module the tree still works
-- through Bridge.commands.retinue_skills_choose({ tier = 1, skill = "sword_drill" }).
--
-- Not done on purpose: no squad skill (shield wall, raiding, ...) is granted and morale/stamina are not
-- touched, because neither could be verified with the retinue stood down.

local CONFIG = {
    enabled = true,           -- false: remove every skill effect and do nothing
    scale = 1000,             -- the game's own "out of" figure for retinue expertise (only shown, never used in maths)
    maxPerStat = 0.10,        -- all chosen skills together change one stat by at most this fraction (10%)
    lockWhileEngaged = true,  -- choices cannot be changed while that retinue's squad is in a fight
    keyToChoose = true,       -- register the two Ctrl+letter keys below (they only act while the retinue screen is open)
    keyNextTier = "M",        -- Ctrl+M: move the keyboard marker to the next open tier
    keyNextSkill = "N",       -- Ctrl+N: switch the marked tier to its next skill (after the last one: none)
    surveyEveryTicks = 2,     -- re-read the retinues every this many 3-second ticks (a new choice is applied on the next tick)
    markerSeconds = 60,      -- the keyboard marker is forgotten this long after the last Ctrl+letter press
    tiers = {                 -- pool = sum of the retinue's experience; one skill may be chosen per tier
        { numeral = "I", name = "Drill", pool = 25, skills = {       -- 25: five fresh retainers (5 each)
            { id = "sword_drill",  name = "Sword drill",      mods = { att = 0.02 } },
            { id = "shield_drill", name = "Shield drill",     mods = { def = 0.02 } },
            { id = "even_drill",   name = "Even drill",       mods = { att = 0.01, def = 0.01 } },
        } },
        { numeral = "II", name = "Tactics", pool = 60, skills = {    -- 60: five men at 12, or twelve fresh men
            { id = "press",        name = "Press the attack", mods = { att = 0.03, def = -0.01 } },
            { id = "hold",         name = "Hold the line",    mods = { def = 0.03, att = -0.01 } },
            { id = "close_order",  name = "Close order",      mods = { att = 0.01, def = 0.01, block = 0.03 } },
        } },
        { numeral = "III", name = "Arms", pool = 150, skills = {     -- 150: more than 24 fresh men (120), so it must be earned ("veteran" is a quirk, so not used as a name here)
            { id = "shock",        name = "Shock",            mods = { att = 0.02, charge = 0.04 } },
            { id = "guard",        name = "Guard",            mods = { def = 0.02, block = 0.03 } },
            { id = "breakers",     name = "Armour breakers",  mods = { att = 0.01, armorPierce = 0.04 } },
        } },
        { numeral = "IV", name = "Household", pool = 300, skills = { -- 300: ten men at 30, or eight champions
            { id = "champions",    name = "Lord's champions", mods = { att = 0.03 } },
            { id = "iron_guard",   name = "Iron guard",       mods = { def = 0.03 } },
            { id = "campaigners",  name = "Old campaigners",  mods = { att = 0.015, def = 0.015 } },
        } },
    },
}
if Bridge.applySettings then Bridge.applySettings("retinue_skills", CONFIG) end   -- the player's own values from data/settings.lua

local SOURCE = "retinue_skills"
local FILE = Bridge.data .. "retinue_skills.lua"
local STATS = { "att", "def", "block", "charge", "rangedAtt", "armorPierce" }
local LABEL = { att = "attack", def = "defence", block = "block", charge = "charge", rangedAtt = "ranged attack", armorPierce = "armour piercing" }

Bridge.G.retinue_skills = Bridge.G.retinue_skills or {}
local S = Bridge.G.retinue_skills
S.pending = S.pending or {}             -- key presses waiting for the retinue screen ("tier" / "skill")
S.keysRegistered = S.keysRegistered or {}
S.retinues = S.retinues or {}           -- retinue key -> what the last tick found (plain values only)
S.squadKey = S.squadKey or {}           -- squad id -> retinue key
S.cursor = S.cursor or {}               -- retinue key -> tier marked for the keyboard

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end

-- A text in the player's language (the English is the key in lang/<language>.lua); English when there is none.
-- The tier and skill names of CONFIG.tiers and the stat words of LABEL are keys too.
local function tr(s, a)
    if type(s) ~= "string" then return s end
    local D = Bridge.Domesday
    if D and D.t then
        local ok, r = pcall(D.t, s, a, SOURCE)
        if ok and type(r) == "string" then return r end
    end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end end))
end

-- ---------------------------------------------------------------- remembered choices
local function loadChoices()
    if S.choices then return S.choices end
    local choices = {}
    local text = Bridge.readFile(FILE)
    if text then
        local chunk = load(text, "=retinue_skills_data", "t", {})
        if chunk then
            local ok, t = pcall(chunk)
            if ok and type(t) == "table" and type(t.choices) == "table" then
                for key, list in pairs(t.choices) do
                    if type(key) == "string" and type(list) == "table" then
                        choices[key] = {}
                        for tier, id in pairs(list) do
                            if type(tier) == "number" and type(id) == "string" then choices[key][tier] = id end
                        end
                    end
                end
            else
                S.dataNote = "data file could not be read; starting with no choices"
            end
        else
            S.dataNote = "data file could not be read; starting with no choices"
        end
    end
    S.choices = choices
    return choices
end

local function saveChoices()
    local choices = loadChoices()
    local keys = {}
    for key, _ in pairs(choices) do keys[#keys + 1] = key end
    table.sort(keys)
    local parts = {}
    for _, key in ipairs(keys) do
        local one = {}
        for tier = 1, #CONFIG.tiers do
            local id = choices[key][tier]
            if type(id) == "string" then one[#one + 1] = string.format("[%d] = %q", tier, id) end
        end
        if #one > 0 then parts[#parts + 1] = string.format("  [%q] = { %s },", key, table.concat(one, ", ")) end
    end
    Bridge.atomicWrite(FILE, "-- one chosen skill per tier, per map and retinue region (written by mod_retinue_skills.lua)\nreturn { choices = {\n" ..
        table.concat(parts, "\n") .. "\n} }\n")
    S.savedAt = os.date("%H:%M:%S")
end

-- ---------------------------------------------------------------- pure helpers
local function skillIndex(tier, id)
    local t = CONFIG.tiers[tier]
    if not t or id == nil then return nil end
    for i, sk in ipairs(t.skills) do if sk.id == id then return i end end
    return nil
end

local function pctText(v)
    local p = v * 100
    if math.abs(p - math.floor(p + 0.5)) < 0.001 then return string.format("%+d%%", math.floor(p + 0.5)) end
    return string.format("%+.1f%%", p)
end

local function effectText(mods)
    local parts = {}
    for _, f in ipairs(STATS) do
        if tonumber(mods[f]) and mods[f] ~= 0 then parts[#parts + 1] = pctText(mods[f]) .. " " .. tr(LABEL[f]) end
    end
    return table.concat(parts, ", ")
end

-- the summed, capped effect of the chosen skills in the open tiers
local function totalMods(key, pool)
    local chosen = loadChoices()[key] or {}
    local sum, any = {}, false
    for tier, t in ipairs(CONFIG.tiers) do
        local i = skillIndex(tier, chosen[tier])
        if i and pool >= t.pool - 0.001 then
            for f, v in pairs(t.skills[i].mods) do sum[f] = (sum[f] or 0) + v; any = true end
        end
    end
    if not any then return nil end
    for f, v in pairs(sum) do
        if v > CONFIG.maxPerStat then sum[f] = CONFIG.maxPerStat elseif v < -CONFIG.maxPerStat then sum[f] = -CONFIG.maxPerStat end
    end
    return sum
end

-- ---------------------------------------------------------------- reading the game
-- Which retinues exist, who is in them, and their pool. Reads only; game objects are not kept.
local function survey()
    local level = "Unknown"
    pcall(function() level = Bridge.levelName() end)
    local squadKey, retinues, unitKey = {}, {}, {}
    local sc = FindFirstOf("SquadComponent")
    if not valid(sc) then return nil, "no SquadComponent" end
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        pcall(function()
            if not valid(r) then return end
            local id = r.retinueSquadID.Value
            if type(id) ~= "number" or id <= 0 then return end
            local region = r:GetFullName():match("([^.:]+)$") or "region"
            local key = level .. "|" .. region
            squadKey[id] = key
            local rec = { key = key, region = region, squad = id, pool = 0, retainers = 0, engaged = false, rallied = false, live = {}, units = {} }
            retinues[key] = rec
            local sq = sc:GetSquad({ Value = id })
            pcall(function() rec.engaged = sq.isEngaged == true end)
            pcall(function() rec.rallied = sq.rallied == true end)
            pcall(function()
                local arr = sq.unitArr
                for i = 1, #arr do
                    local u = arr[i]:get()
                    if valid(u) then unitKey[u:GetFullName()] = key end
                end
            end)
        end)
    end
    local unplaced = 0
    for _, u in ipairs(Bridge.retinueUnits()) do
        pcall(function()
            if not valid(u) then return end
            if u.dead then Bridge.setStatMod(u, SOURCE, nil); return end   -- a dead man: drop his effect and read nothing else from him
            local full = u:GetFullName()
            local key = unitKey[full]
            if not key then
                local sid = u.assignedSquadID.Value
                if type(sid) == "number" then key = squadKey[sid] end
            end
            local rec = key and retinues[key]
            if not rec then
                unplaced = unplaced + 1
                Bridge.setStatMod(u, SOURCE, nil)   -- we cannot tell whose man he is: no skill effect rather than a guess
                return
            end
            local xp = u.combatExperience
            if type(xp) ~= "number" or xp ~= xp then return end
            rec.pool = rec.pool + xp
            rec.retainers = rec.retainers + 1
            rec.units[#rec.units + 1] = u        -- used inside this call only, dropped before the record is kept
            for _, f in ipairs(STATS) do
                local v = u[f]
                if type(v) == "number" and math.abs(v) > 0.0001 then rec.live[f] = true end
            end
        end)
    end
    return retinues, nil, squadKey, unplaced
end

local function tick()
    if not CONFIG.enabled then
        if not S.cleared then
            for _, u in ipairs(Bridge.retinueUnits()) do pcall(function() Bridge.setStatMod(u, SOURCE, nil) end) end
            S.cleared = true
            S.retinues, S.squadKey = {}, {}
        end
        S.pending = {}
        return
    end
    S.cleared = nil
    -- the survey costs about 3 ms (it walks every unit to find the retainers), so it is not run on every tick
    S.sinceSurvey = (S.sinceSurvey or CONFIG.surveyEveryTicks) + 1
    if S.sinceSurvey < CONFIG.surveyEveryTicks and not S.surveyNow then return end
    S.sinceSurvey, S.surveyNow = 0, nil
    local t0 = os.clock()
    local retinues, err, squadKey, unplaced = survey()
    if not retinues then S.lastNote = err; return end
    S.lastNote, S.unplaced = nil, unplaced
    for key, rec in pairs(retinues) do
        local mods = totalMods(key, rec.pool)
        for _, u in ipairs(rec.units) do pcall(function() Bridge.setStatMod(u, SOURCE, mods) end) end
        rec.units = nil
        rec.mods = mods
    end
    S.retinues, S.squadKey = retinues, squadKey
    S.ticks = (S.ticks or 0) + 1
    S.lastMs = (os.clock() - t0) * 1000
    -- the keyboard marker is forgotten when the keys have not been used for a while
    if next(S.cursor) ~= nil and os.time() - (S.cursorAt or 0) > CONFIG.markerSeconds then S.cursor = {} end
    -- key presses made while no retinue screen is taking them are dropped, so they cannot fire later
    if #S.pending > 0 then
        if S.pendingSeen then S.pending = {}; S.pendingSeen = nil else S.pendingSeen = true end
    else
        S.pendingSeen = nil
    end
end

-- ---------------------------------------------------------------- what the screen shows
local function keyFor(squadId)
    if type(squadId) == "string" then return squadId end
    if type(squadId) == "number" then return S.squadKey[squadId] end
    local only, n = nil, 0
    for key, _ in pairs(S.retinues) do only = key; n = n + 1 end
    if n == 1 then return only end
    return nil
end

local function keyHint()
    if not CONFIG.keyToChoose then return nil end
    local a, b = S.keysRegistered.tier, S.keysRegistered.skill
    if a and b then return tr("Ctrl+{tier} (next tier) and Ctrl+{skill} (next skill)", { tier = a, skill = b }) end
    return nil
end

-- A plain table describing one retinue's tree (no game objects), or nil if that retinue is unknown.
local function view(squadId)
    if not CONFIG.enabled then return nil end
    local key = keyFor(squadId)
    local rec = key and S.retinues[key]
    if not rec then return nil end
    local chosen = loadChoices()[key] or {}
    local v = { key = key, region = rec.region, pool = rec.pool, scale = CONFIG.scale, retainers = rec.retainers,
        engaged = rec.engaged and CONFIG.lockWhileEngaged, tiers = {}, openTiers = 0, keyHint = keyHint(),
        keys = { tier = S.keysRegistered.tier, skill = S.keysRegistered.skill },
        maxPerStatPct = CONFIG.maxPerStat * 100, total = rec.mods and effectText(rec.mods) or "" }
    for tier, t in ipairs(CONFIG.tiers) do
        local open = rec.pool >= t.pool - 0.001
        if open then v.openTiers = v.openTiers + 1 elseif not v.nextTier then v.nextTier = tier end
        local ci = skillIndex(tier, chosen[tier])
        local tv = { numeral = t.numeral, name = tr(t.name), need = t.pool, open = open, chosen = ci, skills = {} }
        for i, sk in ipairs(t.skills) do
            local idle = {}
            for _, f in ipairs(STATS) do
                if tonumber(sk.mods[f]) and sk.mods[f] ~= 0 and not rec.live[f] then idle[#idle + 1] = tr(LABEL[f]) end
            end
            tv.skills[i] = { id = sk.id, name = tr(sk.name), effect = effectText(sk.mods), chosen = ci == i,
                -- stats the game currently has at zero for every man of this retinue: a percentage of nothing
                -- (a list in the player's language, for the screen's "Your men have no ... at present")
                idle = #idle > 0 and table.concat(idle, ", ") or nil }
        end
        v.tiers[tier] = tv
    end
    local cur = S.cursor[key]
    if cur and v.tiers[cur] and v.tiers[cur].open then v.cursor = cur end
    return v
end

-- Choose skill `index` of `tier` (index nil or 0, or the skill already chosen: clear the tier's choice).
-- Returns ok, a sentence for the player.
local function chooseSlot(squadId, tier, index)
    if not CONFIG.enabled then return false, tr("Retinue skills are switched off.") end
    local key = keyFor(squadId)
    local rec = key and S.retinues[key]
    if not rec then return false, tr("Still counting this retinue; try again in a moment.") end
    local t = CONFIG.tiers[tier]
    if not t then return false, tr("There is no such tier.") end
    if rec.pool < t.pool - 0.001 then
        return false, tr("Tier {n} is locked: the retinue needs {need} experience and has {have}.",
            { n = t.numeral, need = t.pool, have = string.format("%.0f", math.floor(rec.pool)) })
    end
    if CONFIG.lockWhileEngaged and rec.engaged then return false, tr("Skills cannot be changed while the retinue is fighting.") end
    local sk = (type(index) == "number" and index >= 1) and t.skills[index] or nil
    if type(index) == "number" and index >= 1 and not sk then return false, tr("That slot has no skill.") end
    local choices = loadChoices()
    choices[key] = choices[key] or {}
    local msg
    if not sk or choices[key][tier] == sk.id then
        if choices[key][tier] == nil then return true, tr("Tier {n} has no skill chosen.", { n = t.numeral }) end
        choices[key][tier] = nil
        msg = tr("Tier {n}: skill dropped.", { n = t.numeral })
    else
        choices[key][tier] = sk.id
        msg = tr("Tier {n}: {skill} chosen ({effect}).", { n = t.numeral, skill = tr(sk.name), effect = effectText(sk.mods) })
    end
    local ok = pcall(saveChoices)
    if not ok then msg = tr("{message} (it could not be saved)", { message = msg }) end
    rec.mods = totalMods(key, rec.pool)   -- shown at once; the soldiers get it within a few seconds
    S.surveyNow = true                    -- hand it to the soldiers on the very next tick
    S.lastChoice = os.date("%H:%M:%S ") .. key .. " " .. msg
    return true, msg
end

-- The retinue screen calls this (about ten times a second while open) to act on Ctrl+letter presses.
-- Returns a sentence if something happened.
local function takeKeys(squadId)
    if #S.pending == 0 then return nil end
    local list = S.pending
    S.pending = {}
    S.pendingSeen = nil
    -- switched off after the keys were registered (a key bind cannot be taken back in a running game):
    -- the presses are dropped instead of acting
    if not CONFIG.keyToChoose then return nil end
    local v = view(squadId)
    if not v then return nil end
    local msg
    S.cursorAt = os.time()
    for n = 1, math.min(#list, 4) do
        local what = list[n]
        local open = {}
        for tier, tv in ipairs(v.tiers) do if tv.open then open[#open + 1] = tier end end
        if #open == 0 then return tr("No tier is open yet: the retinue needs {need} experience.", { need = CONFIG.tiers[1].pool }) end
        local cur = S.cursor[v.key]
        local at = nil
        for i, tier in ipairs(open) do if tier == cur then at = i end end
        if what == "tier" then
            at = at and (at % #open) + 1 or 1
            S.cursor[v.key] = open[at]
            local tv = v.tiers[open[at]]
            -- (tv.name is already in the player's language: view() gave it)
            if S.keysRegistered.skill then
                msg = tr("Tier {n} ({name}) marked. Ctrl+{key} switches its skill.", { n = tv.numeral, name = tv.name, key = tostring(S.keysRegistered.skill) })
            else
                msg = tr("Tier {n} ({name}) marked.", { n = tv.numeral, name = tv.name })
            end
        elseif what == "skill" then
            local tier = at and open[at] or open[1]
            S.cursor[v.key] = tier
            local tv = v.tiers[tier]
            local nextIndex = (tv.chosen or 0) + 1
            if nextIndex > #tv.skills then nextIndex = 0 end
            local _, m = chooseSlot(v.key, tier, nextIndex)
            msg = m
            v = view(v.key) or v
        end
    end
    return msg
end

-- The retinue screen calls this when it opens. A Ctrl+letter press made before that waits in S.pending for
-- some seconds (tick drops it only at its second survey), and must not act on the screen that opens
-- meanwhile. Plain Lua, no game object: safe to call from inside a hook.
local function dropKeys()
    S.pending = {}
    S.pendingSeen = nil
end

-- ---------------------------------------------------------------- keys (registered once per game run)
-- The callback may run outside the game thread, so it only notes the press; the screen picks it up.
local function registerKey(action, letter)
    if S.keysRegistered[action] then return end
    local ok, e = pcall(function()
        if type(RegisterKeyBind) ~= "function" or type(Key) ~= "table" or type(ModifierKey) ~= "table" then error("no key support") end
        local k = Key[letter]
        if k == nil then error("unknown key " .. tostring(letter)) end
        if type(IsKeyBindRegistered) == "function" and IsKeyBindRegistered(k, { ModifierKey.CONTROL }) then
            error("Ctrl+" .. letter .. " is already used by another mod")
        end
        RegisterKeyBind(k, { ModifierKey.CONTROL }, function()
            local st = Bridge and Bridge.G and Bridge.G.retinue_skills
            if st and type(st.pending) == "table" and #st.pending < 8 then st.pending[#st.pending + 1] = action end
        end)
    end)
    if ok then S.keysRegistered[action] = letter else S.keyNote = tostring(e) end
end
if CONFIG.enabled and CONFIG.keyToChoose then
    registerKey("tier", CONFIG.keyNextTier)
    registerKey("skill", CONFIG.keyNextSkill)
end

-- For the core, which keeps a copy of the record files with every save of the game (commands.lua).
-- The core has just put another retinue_skills.lua in place (a save was loaded), or removed it: forget the
-- choices read from the old file and everything worked out from them. The next tick reads the retinues
-- again and the new file with them; no file means no skill is chosen. Until then view() gives nil and
-- chooseSlot() refuses ("not known yet"), so nothing can be written from the old game.
-- The registered keys (S.keysRegistered) are not records and stay.
local function reloadRecords()
    S.choices = nil                      -- read again by loadChoices()
    S.dataNote = nil                     -- a complaint about the old file says nothing about the new one
    S.retinues, S.squadKey = {}, {}      -- what the last tick found, with the old choices' effect in it
    S.cursor = {}                        -- the keyboard marker belonged to the old game's retinue
    S.pending, S.pendingSeen = {}, nil   -- key presses made before the load must not act on the new choices
    S.surveyNow = true                   -- read the retinues on the very next tick
end

Bridge.mods["retinue_skills"] = { tick = tick, view = view, chooseSlot = chooseSlot, takeKeys = takeKeys, dropKeys = dropKeys, config = CONFIG,
    records = {
        files = { "retinue_skills.lua" },
        flush = function() end,   -- nothing waits in memory: chooseSlot() writes the file at once on every choice
        reload = reloadRecords,
    },
}

-- Bridge.commands.retinue_skills_choose({ tier = 2, skill = "hold" })   skill = nil clears; squad optional
Bridge.commands.retinue_skills_choose = function(args)
    args = type(args) == "table" and args or {}
    local tier = tonumber(args.tier)
    local index = tonumber(args.index)
    if not index and type(args.skill) == "string" and tier then index = skillIndex(tier, args.skill) or -1 end
    if index == -1 then return { ok = false, message = "unknown skill id" } end
    local ok, msg = chooseSlot(args.squad, tier, index or 0)
    return { ok = ok, message = msg }
end

Bridge.commands.retinue_skills_status = function()
    local list = {}
    for key, rec in pairs(S.retinues or {}) do
        local v = view(key)
        local chosen, open = {}, {}
        if v then
            for tier, tv in ipairs(v.tiers) do
                open[tier] = tv.open
                chosen[tier] = tv.chosen and tv.skills[tv.chosen].name or "none"
            end
        end
        list[#list + 1] = { retinue = key, squad = rec.squad, retainers = rec.retainers, pool = string.format("%.1f", rec.pool),
            tiersOpen = open, chosen = chosen, effectNow = rec.mods and effectText(rec.mods) or "none",
            engaged = rec.engaged, rallied = rec.rallied, nextTierAt = v and v.nextTier and CONFIG.tiers[v.nextTier].pool or "all open" }
    end
    local thresholds = {}
    for i, t in ipairs(CONFIG.tiers) do thresholds[i] = t.numeral .. " " .. t.name .. " at " .. t.pool end
    return {
        module = "retinue_skills", enabled = CONFIG.enabled,
        state = (not CONFIG.enabled and "switched off") or S.lastNote or ((S.ticks or 0) > 0 and "running") or "not run yet",
        lastTickMs = string.format("%.2f", S.lastMs or 0),
        retinues = list, thresholds = thresholds, scale = CONFIG.scale,
        maxPerStatPct = string.format("%g", CONFIG.maxPerStat * 100), ticks = S.ticks or 0, unplacedRetainers = S.unplaced or 0,
        keys = { tier = S.keysRegistered.tier and ("Ctrl+" .. S.keysRegistered.tier) or "not registered",
                 skill = S.keysRegistered.skill and ("Ctrl+" .. S.keysRegistered.skill) or "not registered",
                 note = S.keyNote or "none", waiting = #S.pending },
        dataFile = FILE, savedAt = S.savedAt or "not written this session", dataNote = S.dataNote or "none",
        lastChoice = S.lastChoice or "none",
        squadSkillsGranted = false, moraleOrStaminaChanged = false,
    }
end

-- ---------------------------------------------------------------- the plugin (PLATFORM.md phase 5)
-- Everything above is the module mod_retinue_skills.lua as it was until 2026-12-01, unchanged. This part makes it a built-in
-- plugin: the plugin's timer runs the module's tick (so the plugin card measures it, and the game-update check still
-- gates it), and the module entry Bridge.mods.retinue_skills stays under the feature's old name for its records (copied with every
-- save), its settings, the game-update check and the other features that look it up.
local PLUGIN_FEATURE = "retinue_skills"
return {
    name = PLUGIN_FEATURE,
    title = "Retinue skill tree",
    version = "2.0.0",
    api = "1",
    feature = PLUGIN_FEATURE,
    about = "The retinue screen's locked skill rows open as your retainers gain experience: four tiers, one skill chosen in each (such as Sword drill or Hold the line), a small boost for every retainer.",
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
        -- the skills' effect goes with the plugin (rewards audit Q6, 2026-12-06): this source is taken off every
        -- soldier's shared stat changes (plain Lua, no game call); the core's applier puts the game's values back at
        -- its next look. The choices are kept, and the next survey after a restart hands them out again at once.
        pcall(function()
            for _, t in pairs(Bridge.G.statMods or {}) do if type(t) == "table" then t[SOURCE] = nil end end
        end)
        S.surveyNow = true
    end,
}