-- Unfinished buildings: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_buildings_wip.lua; its text is below,
-- unchanged, and the plugin part is at the end).
-- buildings_wip: the game's "work in progress" buildings.
--
-- The buildingStats table flags three rows bWorkInProgress and hides them from the build menu:
--   102 firewood_cart, 103 food_cart, 473 dyers_shop.
-- This module audits each of them against the live game data (and audits a known-good building, the
-- tannery, with the same checks to prove the audit itself works). A building is shown (flag cleared,
-- bVisibleInUi set) ONLY if the audit finds nothing missing. Data-table edits do not survive a restart,
-- so the decision is re-applied on every tick; nothing needs to be stored in a data file.
--
-- As of game v0.8.117 none of the three passes, so the module changes nothing and only reports.
-- It never places, converts or pays for anything.

local CONFIG = {
    -- Show a flagged building automatically when the audit finds nothing missing (and the control passes).
    SHOW_IF_COMPLETE = true,
    -- Row names to show even though the audit fails. EXPERIMENTAL and empty on purpose: the build menu's own
    -- list (not just the row flags) decides which cards exist, so this alone may show nothing.
    FORCE_SHOW = {},
    -- Re-run the full audit every this many ticks (a tick is 3 seconds; 100 = five minutes).
    AUDIT_EVERY_TICKS = 100,
    -- A finished vanilla workshop audited with the same checks; if it fails, the audit is not trusted.
    CONTROL_ROW = "28",   -- tannery
}
if Bridge.applySettings then Bridge.applySettings("buildings_wip", CONFIG) end   -- the player's own values from data/settings.lua

-- The flagged rows, with the values the game ships (used to put a row back if we ever changed it).
local CANDIDATES = {
    { id = "102", name = "Firewood Cart",   wip = true, visible = false },
    { id = "103", name = "Food Cart",       wip = true, visible = false },
    { id = "473", name = "Dyer's Workshop", wip = true, visible = false },
}

-- Hidden rows that are NOT unfinished and are deliberately not touched (reported for clarity only).
local LEFT_ALONE = {
    "485 Zeidler's Hut: finished vanilla feature; a Forester's Hut is converted to it (upgrade 38) once the region has the 'Woodland Beekeeping' (Zeidlerei) development. Hidden from the build menu on purpose.",
    "105 Brewery_idk_lol: old stand-alone brewery superseded by the burgage-plot brewery extension; no production defined, no name text.",
    "40, 52, 68, 77, 97, 99, 116, 120, 122: upgrade levels and internal rows, hidden on purpose.",
}

local S = Bridge.G.buildings_wip or {}
Bridge.G.buildings_wip = S
S.changed = S.changed or {}     -- row id -> true while this module holds the row shown
S.ticks = S.ticks or 0

-- ---------------------------------------------------------------- lookups
-- Crash safety: no game object is kept between calls. Only a table's path (a string) is remembered,
-- and the table is looked up again by that path every time it is needed.
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end

local tablePaths = {}              -- table name -> object path
local function tbl(name)
    local p = tablePaths[name]
    if p then
        local ok, t = pcall(StaticFindObject, p)
        if ok and valid(t) then return t end
        tablePaths[name] = nil
    end
    for _, d in ipairs(FindAllOf("DataTable") or {}) do
        if valid(d) then
            local ok, full = pcall(function() return d:GetFullName() end)
            if ok and type(full) == "string" and full:match("[^.]+$") == name then
                tablePaths[name] = full:match("^%S+%s+(.+)$")
                return d
            end
        end
    end
    return nil
end

local function row(tableName, rowName)
    local t = tbl(tableName)
    if not t then return nil end
    local ok, r = pcall(function() return t:FindRow(rowName) end)
    if ok and r then return r end
    return nil
end

local function text(tableName, key)
    local r = row(tableName, key)
    if not r then return nil end
    local ok, s = pcall(function() return r.en_US:ToString() end)
    if ok and type(s) == "string" and #s > 0 then return s end
    return nil
end

local function goodsList(arr)
    local out = {}
    pcall(function() for i = 1, #arr do out[#out + 1] = { type = arr[i].Type, amt = arr[i].amt } end end)
    return out
end

local function itemName(id)
    return text("DT_Translation_Items", "ItemId_" .. id) or ("item " .. id)
end

-- Every good that something in the game takes as an input (recipes, tools, building upkeep, build costs, upgrades).
local function usedGoods()
    local used = {}
    local function mark(arr) for _, g in ipairs(goodsList(arr)) do used[g.type] = true end end
    local items, stats, ups = tbl("DT_Items"), tbl("buildingStats"), tbl("DT_Upgrades")
    if not (items and stats and ups) then return nil end
    items:ForEachRow(function(_, r) mark(r.Resources); if r.craftingTool ~= 0 then used[r.craftingTool] = true end end)
    stats:ForEachRow(function(_, r) mark(r.averageConsumption); mark(r.constructionGoods) end)
    ups:ForEachRow(function(_, r) mark(r.cost) end)
    return used
end

-- Does the blueprint package named by the row exist in the game's asset registry? true / false / nil (could not ask)
local function blueprintExists(r)
    local pkg
    if not pcall(function() pkg = r.BlueprintPath.AssetPath.PackageName:ToString() end) then return nil end
    if not pkg or pkg == "" or pkg == "None" then return false, "none" end
    local res
    local ok = pcall(function()
        local helpers = StaticFindObject("/Script/AssetRegistry.Default__AssetRegistryHelpers")
        if not valid(helpers) then error("no asset registry helpers") end
        local reg = helpers:GetAssetRegistry()
        if not valid(reg) then error("no asset registry") end
        local out = {}
        reg:GetAssetsByPackageName(FName(pkg), out, false, false)
        res = #out > 0
    end)
    if not ok then return nil, pkg end
    return res, pkg
end

-- The build menu makes its cards from a list kept on the menu widget; is this building type in it?
local function inMenuList(id)
    local found, seen = false, false
    pcall(function()
        for _, c in ipairs(FindAllOf("W_HUD_BuildingContainer_C") or {}) do
            if valid(c) then
                local a = c.AvailableBuildings
                local n = #a
                if n > 0 then seen = true end
                for i = 1, n do if tostring(a[i].Type) == id then found = true end end
            end
        end
    end)
    if not seen then return nil end
    return found
end

-- ---------------------------------------------------------------- the audit
-- Returns a list of plain-language problems; an empty list means "complete, only flagged".
local function auditRow(id, used)
    local missing = {}
    local function miss(s) missing[#missing + 1] = s end
    local r = row("buildingStats", id)
    if not r then return { "its row is not in the buildingStats table" } end
    local ok, err = pcall(function()
        local bp, pkg = blueprintExists(r)
        if bp == nil then miss("could not confirm that its blueprint exists")
        elseif not bp then miss("no blueprint (" .. tostring(pkg) .. ")") end

        if not text("DT_Translation_BuildingNames", "buildingID_" .. id) then miss("no name text") end
        if not text("DT_Translation_BuildingDescriptions", "buildingID_" .. id .. "_descr") then miss("no description text") end
        if #r.constructionGoods == 0 and r.constructionCost == 0 then miss("no construction cost defined") end

        local workers = 0
        pcall(function() local w = r.workerTypes; workers = w.X + w.Y + w.Z + w.W end)
        if not r.isWork or r.job == 0 or workers <= 0 then
            -- The carts are described as "passive" market stalls with no workers. Whether the game has any
            -- code behind that cannot be read from data, so such a row is never shown automatically.
            miss("no job and no worker places: it is meant to work by itself, which cannot be confirmed from data")
            if tonumber(r.buildingFunction) ~= 3 then miss("not set up as a market stall (building function is not Stall)") end
        elseif not text("DT_Translation_Jobs", "JobID_" .. r.job) then
            miss("its job has no name text")
        end

        local made = goodsList(r.averageProduction)
        if #made == 0 then miss("no production defined") end
        for _, g in ipairs(made) do
            local item = row("DT_Items", tostring(g.type))
            if not item then miss("it makes a good that does not exist (" .. g.type .. ")")
            elseif used == nil then miss("could not check whether its output is used")
            elseif not used[g.type] and not item.tradeable then
                miss("its output (" .. itemName(g.type) .. ") is a dead end: nothing consumes it and it cannot be traded")
            end
        end

        local listed = inMenuList(id)
        if listed == nil then miss("could not read the build menu's list")
        elseif not listed then miss("not in the build menu's own list of buildings, so clearing the flags would not add a card") end
    end)
    if not ok then miss("audit error: " .. tostring(err):sub(1, 120)) end
    return missing
end

local function audit()
    local t0 = os.clock()
    local used = usedGoods()
    S.controlMissing = auditRow(CONFIG.CONTROL_ROW, used)
    S.controlOk = #S.controlMissing == 0
    S.audit = {}
    for _, c in ipairs(CANDIDATES) do S.audit[c.id] = auditRow(c.id, used) end
    S.auditMs = (os.clock() - t0) * 1000
    S.auditTick = S.ticks
end

-- ---------------------------------------------------------------- applying the decision
local function forced(id)
    for _, v in ipairs(CONFIG.FORCE_SHOW) do if tostring(v) == id then return true end end
    return false
end

local function wantShown(c)
    if forced(c.id) then return true end
    local missing = S.audit and S.audit[c.id]
    return CONFIG.SHOW_IF_COMPLETE and S.controlOk == true and missing ~= nil and #missing == 0
end

local function apply()
    for _, c in ipairs(CANDIDATES) do
        local want = wantShown(c)
        -- a row is only fetched when there is something to do with it (normally there is not)
        local r = (want or S.changed[c.id]) and row("buildingStats", c.id) or nil
        if r then
            if want then
                if r.bWorkInProgress then r.bWorkInProgress = false end
                if not r.bVisibleInUi then r.bVisibleInUi = true end
                S.changed[c.id] = true
            elseif S.changed[c.id] then
                -- we showed it earlier and no longer should: put the shipped values back
                r.bWorkInProgress = c.wip
                r.bVisibleInUi = c.visible
                S.changed[c.id] = nil
            end
        end
    end
end

local function tick()
    S.ticks = S.ticks + 1
    if not tbl("buildingStats") then S.note = "buildingStats table not found; doing nothing"; return end
    S.note = nil
    if not S.audit or S.forceAudit or (S.ticks - (S.auditTick or 0)) >= CONFIG.AUDIT_EVERY_TICKS then
        S.forceAudit = nil
        audit()
    end
    apply()
end

S.forceAudit = true   -- the module text changed: audit again on the next tick
Bridge.mods["buildings_wip"] = { tick = tick }

function Bridge.commands.buildings_wip_status()
    local list, shown = {}, 0
    for _, c in ipairs(CANDIDATES) do
        local r = row("buildingStats", c.id)
        local missing = (S.audit and S.audit[c.id]) or { "not audited yet" }
        local e = { id = c.id, name = c.name, missing = missing, complete = #missing == 0,
            shownByMod = S.changed[c.id] == true, forced = forced(c.id) }
        if r then e.flaggedWip = r.bWorkInProgress and true or false; e.visibleInMenu = r.bVisibleInUi and true or false end
        if e.shownByMod then shown = shown + 1 end
        list[#list + 1] = e
    end
    return {
        -- (worded so that it is also true when a building is complete but showing it is switched off, or the control failed)
        doing = shown == 0 and "nothing: all three flagged buildings stay hidden" or (shown .. " building(s) shown"),
        note = S.note,
        controlOk = S.controlOk, controlMissing = S.controlMissing,
        showIfComplete = CONFIG.SHOW_IF_COMPLETE,
        ticks = S.ticks, ticksSinceAudit = S.ticks - (S.auditTick or 0), auditMs = S.auditMs,
        buildings = list, leftAlone = LEFT_ALONE,
    }
end

-- ---------------------------------------------------------------- the plugin (PLATFORM.md phase 5)
-- Everything above is the module mod_buildings_wip.lua as it was until 2026-12-01, unchanged. This part makes it a built-in
-- plugin: the plugin's timer runs the module's tick (so the plugin card measures it, and the game-update check still
-- gates it), and the module entry Bridge.mods.buildings_wip stays under the feature's old name for its records (copied with every
-- save), its settings, the game-update check and the other features that look it up.
local PLUGIN_FEATURE = "buildings_wip"
return {
    name = PLUGIN_FEATURE,
    title = "Unfinished buildings",
    version = "2.0.0",
    api = "1",
    feature = PLUGIN_FEATURE,
    about = "Watches the three buildings the game hides as unfinished (firewood cart, food cart, dyer's workshop) and adds one to the build menu once it is complete. None is yet, so nothing changes.",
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
    end,
}