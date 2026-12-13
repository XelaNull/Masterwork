-- Frontier: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_frontier.lua; its text is below,
-- and the plugin part is at the end). Its report was corrected on 2026-12-13 after the redundancy audit; what that audit
-- says of the game was read from the decompiled program and is untested in play
-- (game\research\redundancy_audit_2026-12-13\A_retinue.md, knowledge\game\inside-squad-skill-availability.md).
-- mod_frontier: the game's other half-built systems (tier-3 retinue, WIP policies, hidden squad skills).
--
-- After investigation NOTHING here changes the game. Every candidate was either already working in the
-- unmodded game (tier-3 armour, the wiki tab) or could not be shown to have a working effect behind it
-- (WIP policies, hidden skills). This module therefore only OBSERVES and reports, so the player and the
-- editor can see where those systems stand. It writes no game object and keeps no data file.
--
-- Bridge.commands.frontier_status() returns the report (computed on request, cached for a few seconds).

local CONFIG = {
    enabled = true,            -- false: frontier_status returns only { enabled = false }
    cacheSeconds = 10,         -- how long a computed report is reused, so repeated status calls stay cheap
    tier3ArmourItem = 293,     -- DT_Items row "armour_retinue_tier3_variations": what the editor's armour upgrade gives a retainer
    -- ESkillType values the game has but never shows to the player (IsSkillVisibleToPlayer is false even when available).
    -- The routine behind IsSkillVisibleToPlayer answers "no" for exactly these four at once, by four numbers in its
    -- code, before it looks at the squad; every other skill goes on to the availability test. (Until 2026-12-13 this
    -- list had 14, 16 and 19: 15 was missing. The same four numbers are in the plugin's `enums` at the end of the file.)
    hiddenSkills = { [14] = "Encamp", [15] = "AttackGates", [16] = "BuildSiegeCamp (siege ladders)", [19] = "Raiding" },
    -- (Not shipped, and so not switches: unhiding the WIP policies 4, 7, 8, 10 (no text, no demonstrable effect) and
    -- showing the hidden squad skills (needs a rallied squad to test, and may spawn camps or ladders). Two settings
    -- for them used to be listed here; nothing read them, so they were taken away rather than offered on the Mod page.)
}
if Bridge.applySettings then Bridge.applySettings("frontier", CONFIG) end   -- the player's own values from data/settings.lua

local function ints(arr)
    local t = {}
    pcall(function()
        for i = 1, #arr do
            local v = arr[i]
            if type(v) ~= "number" then pcall(function() v = v:get() end) end   -- arrays returned by value hold wrapped elements
            t[#t + 1] = tonumber(v)
        end
    end)
    return t
end

-- Every game object is checked with this before use; nothing is kept after a report has been built.
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end

local function retinueReport()
    local out = { retainers = 0, tier3 = 0, squads = {} }
    for _, u in ipairs(Bridge.retinueUnits()) do
        pcall(function()
            if not valid(u) or u.dead then return end
            out.retainers = out.retainers + 1
            if tonumber(u.equipmentOnRally.bodyType) == CONFIG.tier3ArmourItem then out.tier3 = out.tier3 + 1 end
        end)
    end
    pcall(function()
        local sc = FindFirstOf("SquadComponent")
        if not valid(sc) then return end
        for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
            pcall(function()
                if not valid(r) then return end
                local id = r.retinueSquadID.Value
                if type(id) ~= "number" or id <= 0 then return end
                if sc:IsValidSquad({ Value = id }) ~= true then return end
                local sq = sc:GetSquad({ Value = id })
                out.squads[#out.squads + 1] = { squad = id, template = sq.unitType:ToString(), maxSize = sq.maxSize }
            end)
        end
    end)
    return out
end

-- What the policy figures are (the report's words; from the game's program, untested in play):
--   * getMaxPolicies is NOT a maximum and not a number of slots. It answers 1 when the region has a manor and 0 when
--     it has none. The report gives it as hasManor (yes or no), and the bare answer beside it.
--   * base is what getAllAvailablePolicies answers: the list BasePolicyTypes of the game's policy settings, plus the
--     policies 15 (Coinage), 16 (GuildBrotherhood), 17 (PublicWeaponBan) and 18 (PurchasePrivilage) when the region is
--     found in certain hidden sets of its own. What fills those sets was not read (development perks, most likely).
local POLICY_NOTES = {
    hasManor = "getMaxPolicies is not a maximum or a number of slots: the game answers 1 when the region has a manor and 0 when it has none",
    base = "what getAllAvailablePolicies answers: the policy settings' BasePolicyTypes, plus 15 (Coinage), 16 (GuildBrotherhood), 17 (PublicWeaponBan) and 18 (PurchasePrivilage) when the region is in certain hidden sets of its own; what fills those sets was not read",
    wip = "the wip flag is on the game's policy widget; what the unfinished policies 4, 7, 8 and 10 do was not read",
    evidence = "read from the game's decompiled program on 2026-12-13, untested in play",
}

local function policyReport()
    local out = { base = {}, signed = {}, wipShown = {}, wipHidden = {}, normalShown = {}, normalHidden = {}, hasManor = "not read", notes = POLICY_NOTES }
    pcall(function()
        for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
            pcall(function()
                if not valid(r) then return end
                if r.retinueSquadID.Value > 0 then
                    out.base = ints(r:getAllAvailablePolicies())
                    out.signed = ints(r.policiesSigned)
                    -- (the same call as before; only what the report says of its answer changed: see POLICY_NOTES)
                    local n = tonumber(r:getMaxPolicies())
                    out.getMaxPoliciesAnswer = n
                    if n ~= nil then out.hasManor = (n >= 1) and "yes" or "no" end
                end
            end)
        end
    end)
    -- The policy panel in the live UI: which entries carry the designers' "wip" flag, and which are hidden.
    pcall(function()
        -- Each entry exists twice (once in the widget class template, never shown, and once in the live panel),
        -- so an id counts as shown when any widget carrying it is visible.
        local byId = {}
        for _, w in ipairs(FindAllOf("policyWidget_C") or {}) do
            pcall(function()
                if not valid(w) then return end
                local id = tonumber(w.policyID)
                if not id or id <= 0 then return end
                local e = byId[id]
                if not e then e = { wip = false, shown = false }; byId[id] = e end
                if w.wip then e.wip = true end
                if w:IsVisible() then e.shown = true end
            end)
        end
        for id, e in pairs(byId) do
            local key = (e.wip and "wip" or "normal") .. (e.shown and "Shown" or "Hidden")
            out[key][#out[key] + 1] = id
        end
        for _, k in ipairs({ "wipShown", "wipHidden", "normalShown", "normalHidden" }) do table.sort(out[k]) end
    end)
    return out
end

local function skillReport()
    local out = { hiddenFromPlayer = {}, buttons = {},
        hiddenHow = "The game's IsSkillVisibleToPlayer answers no for 14, 15, 16 and 19 by four numbers in its code, before it looks at the squad, so these skills are never shown, also when they are available. Read from the game's decompiled program on 2026-12-13, untested in play." }
    for id, name in pairs(CONFIG.hiddenSkills) do out.hiddenFromPlayer[#out.hiddenFromPlayer + 1] = id .. " " .. name end
    table.sort(out.hiddenFromPlayer)
    pcall(function()
        local seen = {}
        for _, b in ipairs(FindAllOf("W_HUD_ArmySkillButtonV2_C") or {}) do
            pcall(function()
                if not valid(b) then return end
                local s = tonumber(b.SkillType)
                if s and not seen[s] then seen[s] = true; out.buttons[#out.buttons + 1] = s end
            end)
        end
        table.sort(out.buttons)
    end)
    return out
end

local cache, cacheAt = nil, 0

Bridge.commands.frontier_status = function()
    if not CONFIG.enabled then return { enabled = false } end
    local now = os.time()
    if cache and now - cacheAt < CONFIG.cacheSeconds then return cache end
    local res = {
        enabled = true,
        changesMade = 0,                       -- this module never writes to the game
        note = "report only: nothing in these systems was safe to switch on",
        retinue = retinueReport(),
        policies = policyReport(),
        skills = skillReport(),
    }
    cache, cacheAt = res, now
    return res
end

-- Nothing to do per tick: the report is built only when asked for.
Bridge.mods["frontier"] = { tick = function() end, config = CONFIG }

-- ---------------------------------------------------------------- the plugin (PLATFORM.md phase 5)
-- Everything above is the module mod_frontier.lua (as it was until 2026-12-01; its report was corrected on 2026-12-13:
-- the top of this file says how). This part makes it a built-in
-- plugin: the plugin's timer runs the module's tick (so the plugin card measures it, and the game-update check still
-- gates it), and the module entry Bridge.mods.frontier stays under the feature's old name for its records (copied with every
-- save), its settings, the game-update check and the other features that look it up.
local PLUGIN_FEATURE = "frontier"
return {
    name = PLUGIN_FEATURE,
    title = "Unfinished systems report",
    version = "2.0.0",
    api = "1",
    feature = PLUGIN_FEATURE,
    about = "Changes nothing in play: a report in the editor on the game's half-built parts, such as tier-3 retinue armour, unfinished policies and hidden squad skills.",
    author = "Domesday",

    -- the game's numbers the report names (only reported with, never acted on: a change is a line on the card)
    enums = {
        { "ESkillType", "Encamp", 14, warn = true },
        { "ESkillType", "AttackGates", 15, warn = true },
        { "ESkillType", "BuildSiegeCamp", 16, warn = true },
        { "ESkillType", "Raiding", 19, warn = true },
    },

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
    end,
}