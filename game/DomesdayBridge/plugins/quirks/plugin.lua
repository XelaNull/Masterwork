-- Quirks: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_quirks.lua; its text is below,
-- and the plugin part is at the end). Corrected on 2026-12-13 after the redundancy audit; what that audit says of the
-- game was read from the decompiled program and is untested in play (game\research\redundancy_audit_2026-12-13\A_retinue.md).
-- mod_quirks: retainer quirks that actually do something.
-- The game gives every retainer one quirk (ASMUnit.quirks, an array of row names from DT_Quirks) and shows
-- its line on the retinue screen, but the quirk has no gameplay effect. This module gives most quirks a
-- small, capped, thematic change to the retainer's combat stats through Bridge.setStatMod (source "quirks").
-- Nothing is written to the unit directly and nothing in the game's data tables is changed.
-- The effect is derived from the quirk the unit carries, so it cannot stack. The module also remembers
-- name -> quirk in data/quirks.lua and uses that only if a retainer turns up with an empty quirk list.
-- A retainer's quirk can change through service (mod_service_record.lua writes the unit's quirk, which the
-- game saves); this module simply follows whatever quirk the unit carries. It offers Bridge.quirkInfo(q)
-- and Bridge.mods.quirks.rescan() to that module.
--
-- ARMOUR PIERCING: EFFECT UNPROVEN. The audit of 2026-12-13 found no fight code that reads a soldier's armorPierce:
-- the game may not read this number at all (a second reading is under way; one live fight would settle it). Five
-- quirks carry a share of it: keen_eye, thief, betrayer, bandit, smith. Nothing was taken away, the shares are still
-- handed to the applier. But until the stat is proven:
--   * no text the player reads names an armour piercing share or promises a way through armour (UNPROVEN below, and
--     the five descriptions); the status lists the shares as unproven;
--   * thief and smith, for whom it was the whole effect, each got a small share of ATTACK besides, so that the quirk
--     is not an empty one. Why attack: in the game's hit, damage is the attacker's attack set against the target's
--     defence, which is the very thing armour piercing was meant to help with, and attack is read at every blow.
--     Thief +2% (quick hands; the size of "in_love"), smith +3% (he keeps his own blade keen; the size of "bastard").
--   * betrayer and bandit keep their armour piercing and their drawback; as far as proven effects go they are now
--     drawbacks only, and their texts say no more than that.
-- Worth knowing when choosing numbers (the same audit): block counts only against blows from the front, and charge
-- only in a charge.

local CONFIG = {
    enabled = true,          -- false removes every quirk effect at the next scan
    scale = 1.0,             -- multiplies every effect below (0.5 = half strength); the cap still applies
    maxPerStat = 0.10,       -- hard cap on the total quirk change to any one stat of one retainer (+-10%)
    scanEveryTicks = 3,      -- re-read the retinue every N module ticks (a tick is 3 s, so 3 = every 9 s)
    useLedgerFallback = true -- if a retainer has no quirk on the unit, use the one remembered for his name
}
if Bridge.applySettings then Bridge.applySettings("quirks", CONFIG) end   -- the player's own values from data/settings.lua

-- quirk -> stat changes (fractions: 0.05 = +5%) and a one-line description for the UI.
-- Stats: att, def, block, charge, rangedAtt, armorPierce. No mods = flavour only.
-- armorPierce: effect unproven, the game may not read this number (see the top); a description must not promise it.
local EFFECTS = {
    falcon       = { mods = { rangedAtt = 0.04 },                         desc = "His falcon marks targets for him." },
    afraid_horses= { mods = { charge = -0.05 },                           desc = "Flinches around horses, so his charge is weaker." },
    relic        = { mods = { def = 0.03 },                               desc = "Trusts the relic at his neck and stands firmer." },
    devout       = { mods = { def = 0.03 },                               desc = "His saint steadies him in the line." },
    musician     = { desc = "Entertains the camp. No combat effect." },
    gambler      = { mods = { att = 0.04, def = -0.04 },                  desc = "Takes chances: hits harder, guards worse." },
    bookmaker    = { desc = "Takes bets on battles. No combat effect." },
    scarred      = { mods = { def = 0.03 },                               desc = "Learned the hard way to watch his back." },
    in_love      = { mods = { att = 0.02 },                               desc = "Fights to be noticed." },
    clean        = { desc = "Obsessed with cleanliness. No combat effect." },
    vegetarian   = { desc = "Picky eater. No combat effect." },
    monk         = { mods = { def = 0.03 },                               desc = "Monastic discipline keeps his guard up." },
    scholar      = { desc = "Collects books. No combat effect." },
    animal_lover = { mods = { charge = 0.03 },                            desc = "Good with horses: a slightly better charge." },
    prankster    = { desc = "Plays jokes on comrades. No combat effect." },
    joker        = { desc = "Always has an anecdote. No combat effect." },
    thinker      = { mods = { block = 0.03 },                             desc = "Reads an opponent like a riddle." },
    polyglot     = { desc = "Speaks several languages. No combat effect." },
    berserker    = { mods = { att = 0.10, def = -0.08, block = -0.05 },   desc = "Frenzied: much harder blows, little thought for defence." },
    twin         = { desc = "Has an evil twin. No combat effect." },
    poet         = { desc = "Recites verses. No combat effect." },
    pagan        = { desc = "Secretly pagan. No combat effect." },
    keen_eye     = { mods = { rangedAtt = 0.10, armorPierce = 0.03 },     desc = "Sharp eyes: better shooting." },
    thief        = { mods = { att = 0.02, armorPierce = 0.03 },           desc = "Quick hands: his blow is in before the guard closes." },
    charmer      = { desc = "Charms everyone he meets. No combat effect." },
    drunkard     = { mods = { att = 0.03, block = -0.05 },                desc = "Dutch courage: bolder but clumsier with a shield." },
    coward       = { mods = { att = -0.05, charge = -0.05, def = 0.03 },  desc = "Hangs back: weaker attack and charge, careful of his own skin." },
    prosthetic   = { mods = { rangedAtt = -0.08, block = -0.03 },         desc = "One good eye: poorer aim and a blind side." },
    chess        = { mods = { block = 0.04 },                             desc = "Thinks a move ahead and parries it." },
    philosopher  = { desc = "Argues with priests. No combat effect." },
    glutton      = { mods = { charge = -0.03 },                           desc = "Heavy on his feet: a slightly weaker charge." },
    mute         = { desc = "Speaks with gestures. No combat effect." },
    wanderer     = { desc = "Never stays long. No combat effect." },
    healer       = { mods = { def = 0.04 },                               desc = "Tends his own hurts and keeps fighting." },
    storyteller  = { desc = "Knows many legends. No combat effect." },
    prophet      = { desc = "Claims prophetic dreams. No combat effect." },
    artist       = { desc = "Studied the arts. No combat effect." },
    sinner       = { mods = { att = 0.03, def = -0.02 },                  desc = "Fights like a man with nothing to lose." },
    miracle      = { mods = { def = 0.02 },                               desc = "Believes he is protected." },
    betrayer     = { mods = { armorPierce = 0.03, def = -0.03 },          desc = "Nobody covers a turncoat's flank." },
    veteran      = { mods = { att = 0.05, def = 0.05 },                   desc = "Seen it all before: steadier in attack and defence." },
    bastard      = { mods = { att = 0.03 },                               desc = "Something to prove." },
    foreigner    = { desc = "From a distant land. No combat effect." },
    arrogant     = { mods = { att = 0.04, block = -0.04 },                desc = "Overconfident: presses the attack, neglects his shield." },
    peasant      = { desc = "Of peasant stock. No combat effect." },
    bandit       = { mods = { armorPierce = 0.04, block = -0.02 },        desc = "A brawler's habits: sloppy on the shield." },
    mercenary    = { mods = { att = 0.03, def = 0.02 },                   desc = "A professional's habits." },
    chivalrious  = { mods = { charge = 0.06, def = 0.03 },                desc = "Trained to the knightly charge and to hold his ground." },
    pilgrim      = { desc = "Has seen many shrines. No combat effect." },
    hunter       = { mods = { rangedAtt = 0.08, att = 0.02 },             desc = "A tracker's aim and a steady hand." },
    smith        = { mods = { att = 0.03, armorPierce = 0.06 },           desc = "Keeps his own blade keen: it strikes harder." },
    engineer     = { desc = "Built siege engines. No combat effect." },
    brewer       = { desc = "Makes his own beer. No combat effect." },
}

local STATS = { "att", "def", "block", "charge", "rangedAtt", "armorPierce" }
local STAT_LABEL = { att = "attack", def = "defence", block = "block", charge = "charge", rangedAtt = "ranged attack", armorPierce = "armour piercing" }
-- Stats whose effect in a fight is unproven (2026-12-13: no fight code was found that reads armorPierce). A share of
-- such a stat is still handed to the applier, but it is left out of every text the player reads and listed in the
-- status instead. When a live fight proves the stat, take its line out of this table and the texts name it again.
local UNPROVEN = { armorPierce = "effect unproven: the game may not read this number" }
local FILE = Bridge.data .. "quirks.lua"

Bridge.G.quirks = Bridge.G.quirks or {}
local S = Bridge.G.quirks
S.tickCount = 0          -- scan on the first tick after every (re)load of this file
S.last = S.last or {}    -- what the last scan saw, for the status command

-- a text in the player's language (plugins\quirks\lang\<lang>.lua); English with the placeholders filled when there
-- is no language layer or no translation
local function tr(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "quirks"); if ok and type(r) == "string" then return r end end
    if type(s) ~= "string" then return s end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end

local function clamp(v)
    local m = CONFIG.maxPerStat
    if v > m then return m elseif v < -m then return -m end
    return v
end

-- whole-number percentages for the status report (5 for +5%, rather than 0.05000000000000001)
local function pctOf(mods)
    if not mods then return nil end
    local p = {}
    for f, v in pairs(mods) do p[f] = (v > 0 and 1 or -1) * math.floor(math.abs(v) * 100 + 0.5) end
    return p
end

-- What a quirk's shares give, as the player reads it: only the stats whose effect is proven (see UNPROVEN).
local function effectText(mods)
    if not mods then return tr("no effect") end
    local parts = {}
    for _, f in ipairs(STATS) do
        local v = mods[f]
        if v and v ~= 0 and not UNPROVEN[f] then parts[#parts + 1] = string.format("%s%d%% %s", v > 0 and "+" or "-", math.floor(math.abs(v) * 100 + 0.5), tr(STAT_LABEL[f])) end
    end
    if #parts == 0 then return tr("no effect") end
    return table.concat(parts, ", ")
end

-- The shares the player is NOT told of, for the status (English): "+3% armour piercing (effect unproven: ...)", or nil.
local function unprovenText(mods)
    if not mods then return nil end
    local parts = {}
    for _, f in ipairs(STATS) do
        local v = mods[f]
        if v and v ~= 0 and UNPROVEN[f] then
            parts[#parts + 1] = string.format("%s%d%% %s (%s)", v > 0 and "+" or "-", math.floor(math.abs(v) * 100 + 0.5), STAT_LABEL[f], UNPROVEN[f])
        end
    end
    if #parts == 0 then return nil end
    return table.concat(parts, ", ")
end

-- Sum the effects of a list of quirk names, scaled and capped per stat. Returns nil when there is nothing to apply.
local function modsFor(quirks)
    local sum, any = {}, false
    for _, q in ipairs(quirks) do
        local e = EFFECTS[q]
        if e and e.mods then
            for _, f in ipairs(STATS) do
                if e.mods[f] then sum[f] = (sum[f] or 0) + e.mods[f] * CONFIG.scale; any = true end
            end
        end
    end
    if not any then return nil end
    for f, v in pairs(sum) do sum[f] = clamp(v) end
    return sum
end

local function unitQuirks(u)
    local res = {}
    pcall(function()
        u.quirks:ForEach(function(_, e)
            local s = e:get():ToString()
            if s and s ~= "" and s ~= "None" then res[#res + 1] = s end
        end)
    end)
    return res
end

-- ---- remembered quirks (name -> list of quirk-list strings, one per retainer of that name) ----
local function loadLedger()
    if S.ledger then return S.ledger end
    local led = {}
    local text = Bridge.readFile(FILE)
    if text then
        local chunk = load(text, "=quirks", "t", {})
        if chunk then
            local ok, t = pcall(chunk)
            if ok and type(t) == "table" and type(t.byName) == "table" then led = t.byName end
        end
    end
    S.ledger = led
    return led
end

local function ledgerText(led)
    local names = {}
    for name, _ in pairs(led) do names[#names + 1] = name end
    table.sort(names)
    local parts = {}
    for _, name in ipairs(names) do
        local vals = {}
        for _, v in ipairs(led[name]) do vals[#vals + 1] = string.format("%q", v) end
        if #vals > 0 then parts[#parts + 1] = string.format("  [%q] = { %s },", name, table.concat(vals, ", ")) end
    end
    return "return { byName = {\n" .. table.concat(parts, "\n") .. "\n} }\n"
end

local function scan()
    local led = loadLedger()
    local units = Bridge.retinueUnits()
    local byName, seenList, dead, present = {}, {}, {}, {}
    S.qByKey = S.qByKey or {}       -- unit key -> his quirk list as last seen alive
    S.deadSeen = S.deadSeen or {}   -- unit key -> true once his death has been dealt with
    for _, u in ipairs(units) do
        pcall(function()
            if not u:IsValid() then return end
            local key = nil
            pcall(function() key = u:GetFullName() end)    -- tells namesakes apart for the retinue screen
            if key then present[key] = true end
            if u.dead then
                Bridge.setStatMod(u, "quirks", nil)
                if key and not S.deadSeen[key] then
                    S.deadSeen[key] = true
                    local name = nil
                    pcall(function() name = u.DisplayName:ToString() end)
                    if name then dead[#dead + 1] = { name = name, q = S.qByKey[key] } end
                end
                return
            end
            local name = u.DisplayName:ToString()
            local q = unitQuirks(u)
            if key then S.qByKey[key] = (#q > 0) and table.concat(q, ",") or nil end
            byName[name] = byName[name] or {}
            table.insert(byName[name], { unit = u, key = key, quirks = q, source = (#q > 0) and "unit" or "none" })
        end)
    end
    for _, tbl in ipairs({ S.qByKey, S.deadSeen }) do
        for k in pairs(tbl) do if not present[k] then tbl[k] = nil end end
    end
    -- A fallen man's remembered quirk dies with him, so that a later recruit of his name cannot inherit it:
    -- the name's entry goes when nobody of that name is left, otherwise his own quirk list leaves it.
    for _, d in ipairs(dead) do
        local list = led[d.name]
        if type(list) == "table" then
            if not byName[d.name] then led[d.name] = nil
            elseif d.q then for i, v in ipairs(list) do if v == d.q then table.remove(list, i); break end end end
        end
    end

    for name, live in pairs(byName) do
        local withQ, without = {}, {}
        for _, m in ipairs(live) do
            if #m.quirks > 0 then withQ[#withQ + 1] = table.concat(m.quirks, ",") else without[#without + 1] = m end
        end
        table.sort(withQ)
        if #without == 0 then
            led[name] = withQ                       -- everyone of this name carries his quirk: remember it
        elseif CONFIG.useLedgerFallback and led[name] then
            -- someone lost his quirk list: hand back what is remembered and not carried by a namesake.
            local left = {}
            for _, v in ipairs(led[name]) do left[#left + 1] = v end
            for _, v in ipairs(withQ) do
                for i, l in ipairs(left) do if l == v then table.remove(left, i); break end end
            end
            -- only when it is unambiguous (one man, one remembered entry); otherwise do nothing
            if #without == 1 and #left == 1 then
                local q = {}
                for s in left[1]:gmatch("[^,]+") do q[#q + 1] = s end
                without[1].quirks = q
                without[1].source = "ledger"
            end
        end
        for _, m in ipairs(live) do
            local mods = CONFIG.enabled and modsFor(m.quirks) or nil
            Bridge.setStatMod(m.unit, "quirks", mods)
            -- "earned" is set when the service record says this man's quirk came from his service
            local earned = nil
            if type(Bridge.serviceRecordEarned) == "function" then
                local ok, e = pcall(Bridge.serviceRecordEarned, m.unit)
                if ok and type(e) == "string" then earned = e end
            end
            -- A quirk changes the game's own stat by a share of it, so a stat the game has at zero for this man (a melee
            -- man's ranged attack) gains nothing: say so on his line, as retinue_skills does for its skills (rewards
            -- audit Q4, 2026-12-06). Read after the change is applied, which leaves a zero at zero.
            local effect = effectText(mods)
            if mods then
                local idle = {}
                for _, f in ipairs(STATS) do
                    if mods[f] and mods[f] ~= 0 and not UNPROVEN[f] then    -- (a stat the player is not told of is not named here either)
                        local v = nil
                        pcall(function() v = m.unit[f] end)
                        if type(v) == "number" and math.abs(v) <= 0.0001 then idle[#idle + 1] = tr(STAT_LABEL[f]) end
                    end
                end
                if #idle > 0 then
                    effect = effect .. " " .. tr("(no effect on his {stats}: the game gives him none)", { stats = table.concat(idle, ", ") })
                end
            end
            -- effect: what the player reads (the retinue screen shows it). pct: every share handed to the applier.
            -- unproven: the shares among them that the player is not told of (nil when there is none).
            seenList[#seenList + 1] = { name = name, key = m.key, quirks = m.quirks, source = m.source, pct = pctOf(mods), effect = effect, earned = earned,
                unproven = unprovenText(mods) }
        end
    end

    local text = ledgerText(led)
    if #units > 0 and text ~= S.ledgerText then
        if S.ledgerText ~= nil or text ~= (Bridge.readFile(FILE) or "") then Bridge.atomicWrite(FILE, text) end
        S.ledgerText = text
    end
    S.last = seenList
    S.lastScan = os.time()
end

Bridge.mods["quirks"] = {
    config = CONFIG,
    tick = function()
        local n = S.tickCount or 0
        S.tickCount = n + 1
        if n % math.max(1, math.floor(tonumber(CONFIG.scanEveryTicks) or 1)) == 0 then   -- (0 or nonsense from settings: every tick, never a division by zero)
            local t0 = os.clock()
            scan()
            S.lastMs = (os.clock() - t0) * 1000
        end
    end,
    -- Re-read the retinue now. The service-record module calls this right after a retainer earns a new
    -- quirk, so the new quirk's effect replaces the old one at once instead of at the next scan.
    rescan = function() scan() end,
    -- For the core, which keeps a copy of the record files with every save of the game (commands.lua).
    records = {
        files = { "quirks.lua" },
        -- Nothing waits in memory: scan() writes the file in the same pass in which a remembered quirk changes.
        flush = function() end,
        -- The core has just put another quirks.lua in place (a save was loaded), or removed it: forget what
        -- was read from the old file and what the last scan made of it. The next tick scans at once and reads
        -- the new file; no file means nothing is remembered yet.
        reload = function()
            S.ledger = nil        -- the remembered quirks, read again by loadLedger()
            S.ledgerText = nil    -- the text last written: the next scan compares with the new file instead
            S.last = {}           -- the last scan's list for the status command (names and sources from the old game)
            S.lastScan = nil
            S.tickCount = 0       -- scan on the very next tick
        end,
    },
}

-- The game's own line for each quirk (English), read once per load of this module; missing table = no text.
local function gameTexts()
    if S.texts then return S.texts end
    local texts = {}
    -- the table is walked once; if it was not there, look again at most once a minute
    if S.textsTried and os.time() - S.textsTried < 60 then return texts end
    S.textsTried = os.time()
    pcall(function()
        for _, t in ipairs(FindAllOf("DataTable") or {}) do
            if t:IsValid() and t:GetFullName():match("[^.]+$") == "DT_Translation_Quirks" then
                t:ForEachRow(function(rowName, row)
                    pcall(function() texts[tostring(rowName)] = row.en_US:ToString() end)
                end)
            end
        end
    end)
    if next(texts) ~= nil then S.texts = texts end
    return texts
end

-- What a quirk is and does, for other modules (the service record uses it to decide which quirks are
-- "flavour only" and may therefore be replaced by an earned one). Returns nil for a name this module does
-- not know, so a caller can do nothing rather than guess.
--   { quirk, flavourOnly = true/false, effect = "+5% attack, +5% defence", description = "...", gameText = "...",
--     unproven = "+3% armour piercing (effect unproven: ...)" or nil }
-- effect is what the player may be told: a share whose effect is unproven is not in it (see UNPROVEN).
function Bridge.quirkInfo(q)
    local e = EFFECTS[q]
    if not e then return nil end
    local mods = e.mods and modsFor({ q }) or nil
    return {
        quirk = q,
        flavourOnly = e.mods == nil,          -- by design, whatever the scale setting says
        effect = effectText(mods),
        unproven = unprovenText(mods),
        description = e.desc,
        gameText = gameTexts()[q],
    }
end

function Bridge.commands.quirks_status()
    local texts = gameTexts()
    local names = {}
    for q, _ in pairs(EFFECTS) do names[#names + 1] = q end
    table.sort(names)
    local tbl, withEffect, unproven = {}, 0, {}
    for _, q in ipairs(names) do
        local e = EFFECTS[q]
        local mods = e.mods and modsFor({ q }) or nil
        if mods then withEffect = withEffect + 1 end
        local u = unprovenText(mods)
        if u then unproven[#unproven + 1] = q .. ": " .. u .. "; the player is told only: " .. effectText(mods) end
        tbl[#tbl + 1] = { quirk = q, gameText = texts[q], effect = effectText(mods), pct = pctOf(mods), description = e.desc, flavourOnly = mods == nil,
            unproven = u }
    end
    return {
        -- the quirks with a share whose effect in a fight is unproven (in `table`, pct holds every share; effect only the proven)
        unproven = unproven,
        unprovenNote = "A share listed here is still handed to the shared stat changes, but no text the player reads names it. Armour piercing: the audit of 2026-12-13 found no fight code that reads it (read from the game's program, untested in play).",
        module = "quirks", enabled = CONFIG.enabled,
        state = (not CONFIG.enabled and "switched off") or (S.lastScan and "running") or "not run yet",
        scale = CONFIG.scale, maxPerStatPct = string.format("%g", CONFIG.maxPerStat * 100),
        scanSeconds = CONFIG.scanEveryTicks * 3, lastScan = S.lastScan and os.date("%H:%M:%S", S.lastScan) or "never",
        lastTickMs = string.format("%.2f", S.lastMs or 0), dataFile = FILE,
        quirksKnown = #names, quirksWithEffect = withEffect,
        retainers = S.last or {},
        table = tbl,
    }
end

-- on the platform: this feature's answers as named services (the old Bridge.* names route through the core)
if Bridge.Domesday and Bridge.Domesday.provide then
    Bridge.Domesday.provide("quirks.info", "quirks", Bridge.quirkInfo, "quirkInfo")
end

-- ---------------------------------------------------------------- the plugin (PLATFORM.md phase 5)
-- Everything above is the module mod_quirks.lua (as it was until 2026-12-01, corrected on 2026-12-13: the top of this
-- file says how). This part makes it a built-in
-- plugin: the plugin's timer runs the module's tick (so the plugin card measures it, and the game-update check still
-- gates it), and the module entry Bridge.mods.quirks stays under the feature's old name for its records (copied with every
-- save), its settings, the game-update check and the other features that look it up.
local PLUGIN_FEATURE = "quirks"
return {
    name = PLUGIN_FEATURE,
    title = "Retainer quirks",
    version = "2.0.0",
    api = "1",
    feature = PLUGIN_FEATURE,
    about = "Most retainer quirks now change how he fights: a berserker strikes harder but guards worse, a keen eye shoots better, a coward hangs back. Each change is small, at most 10% a stat.",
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
        -- the quirks' effect goes with the plugin (rewards audit Q6, 2026-12-06): this source is taken off every
        -- soldier's shared stat changes (plain Lua, no game call); the core's applier puts the game's values back at
        -- its next look. A restart scans at once (S.tickCount = 0 when the file loads) and hands the effects out again.
        pcall(function()
            for _, t in pairs(Bridge.G.statMods or {}) do if type(t) == "table" then t.quirks = nil end end
        end)
        S.tickCount = 0
    end,
}