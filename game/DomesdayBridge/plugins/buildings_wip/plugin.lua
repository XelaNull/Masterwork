-- Unfinished buildings: a built-in Domesday plugin (PLATFORM.md phase 5; until 2026-12-01 the module mod_buildings_wip.lua).
--
-- The buildingStats table flags three rows bWorkInProgress and hides them from the build menu:
--   102 firewood_cart, 103 food_cart, 473 dyers_shop.
--
-- What this plugin does (3.0.0, 2026-12-13; the plan and the evidence: research\unfinished_buildings_plan_2026-12-13.md):
--
--  1. It audits each of the three against the live game data, and a known-good building (the tannery) with the same
--     checks to prove the audit itself works. The audit only reads. It is the report of the buildings_wip_status
--     command and of the editor's "Unfinished parts of the game" block.
--  2. It has one switch per building, all OFF by default (the plugin's settings DYER, FIREWOOD_CART, FOOD_CART).
--     A switch that is ON makes these writes, and nothing else:
--       every building : its row's bWorkInProgress true -> false and bVisibleInUi false -> true
--       the dyer only  : item row 302 "dyes": tradeable false -> true (dyes are the workshop's only product, and in
--                        the game's data nothing consumes them and they cannot be sold)
--     Each write is guarded: the row must carry the name it has in this game version, the field must hold the game's
--     own value, and the audit must have confirmed that the game has the building's blueprint. A field somebody else
--     already changed is left alone and is never undone by this plugin.
--  3. Every write is undone when its switch goes off and when the plugin stops. Data-table edits do not survive a
--     restart of the game, so the tick (every 3 seconds) writes them again; nothing is stored in a data file.
--
-- What it does NOT do: it places, converts and pays for nothing; it gives the carts no goods and no workers (the
-- game has none for them); it adds no pictures. As of 2026-12-13 NO write of this plugin has been made in a running
-- game: the switches are off, and the first live looks are listed in the research file.
--
-- UNTESTED STEP, OFF (the hidden setting ADD_CARD): for a building this plugin shows that the build menu's own list
-- lacks, append it to W_HUD_BuildingContainer_C.AvailableBuildings and call RebuildWidgetContainer(). Both are a new
-- kind of write for this mod (the recipe is the Sun Correction mod's: knowledge\techniques\a-new-building-type-from-lua.md).

local CONFIG = {
    -- Re-run the full audit every this many ticks (a tick is 3 seconds; 100 = five minutes).
    AUDIT_EVERY_TICKS = 100,
    -- A finished vanilla workshop audited with the same checks; if it fails, the audit is not trusted.
    CONTROL_ROW = "28",   -- tannery
}
-- (until 3.0.0 the module had a setting SHOW_IF_COMPLETE under the old module name "buildings_wip"; it showed a
-- building by itself once the audit found nothing missing, which never happened. The switches below replace it;
-- they are the plugin's own settings, so they are listed under "plugin_buildings_wip".)

-- The tables this plugin writes to, by their exact paths: a table of the same name elsewhere is never written to.
local PATHS = {
    buildingStats = "/Game/NotStronghold/Data/buildingStats.buildingStats",
    DT_Items = "/Game/NotStronghold/Data/DT_Items.DT_Items",
    DT_Upgrades = "/Game/NotStronghold/Data/DT_Upgrades.DT_Upgrades",
}

-- The flagged rows. rowName: the row's DisplayName in game 0.8.117, the guard of every write to it. category: the
-- row's BuildingCategory there (EBuildingCategory: 2 Residential, 4 Industry), used only by the untested card step.
-- lacks: what the desk study of 2026-12-13 found, each with its class (a: built here, b: needs one live look or a new
-- kind of call first, c: needs game code, d: needs new art). They are report text; the audit below reads the live game.
local CANDIDATES = {
    { id = "102", key = "FIREWOOD_CART", name = "Firewood Cart", rowName = "firewood_cart", category = 2,
      lacks = {
        "b: nothing in its row or in the game's listed functions supplies the firewood its description promises; whether the game's program does is not known (place one and watch)",
        "b: its row asks for tech 111 (tier 1); no development is known to give it",
        "b: a market stall belongs to a family that fills it; this one has no job and no workers, so whether the market copes with it is not known",
        "b or d: whether the game has its blueprint is not known at the desk; its row names no preview mesh",
      } },
    { id = "103", key = "FOOD_CART", name = "Food Cart", rowName = "food_cart", category = 2,
      lacks = {
        "b: its row lists bread as its product but is not set up as a market stall, and has no job and no workers; whether the game's program supplies the bread is not known (place one and watch)",
        "b: its row asks for tech 111 (tier 1); no development is known to give it",
        "b or d: whether the game has its blueprint is not known at the desk; its row names no preview mesh",
      } },
    { id = "473", key = "DYER", name = "Dyer's Workshop", rowName = "dyers_shop", category = 4,
      item = { id = "302", name = "dyes" },
      lacks = {
        "a: hidden from the build menu by two flags (this plugin's switch clears them)",
        "a: its only product, dyes, cannot be sold (the switch marks dyes as a trade good); b: dyes also have no goods category, so the trading post may still not list them",
        "b: nothing in the game consumes dyes",
        "b: whether its three families do the work (job 63, berries into dyes with the stirring stick) has not been seen",
        "d: its row names no picture for the tooltip and none for the building window",
      } },
}

-- Hidden rows that are NOT unfinished and are deliberately not touched (reported for clarity only).
local LEFT_ALONE = {
    "485 Zeidler's Hut: finished vanilla feature; a Forester's Hut is converted to it (upgrade 38) once the region has the 'Woodland Beekeeping' (Zeidlerei) development. Hidden from the build menu on purpose.",
    "105 Brewery_idk_lol: old stand-alone brewery superseded by the burgage-plot brewery extension; no production defined, no name text.",
    "40, 52, 68, 77, 97, 99, 116, 120, 122: upgrade levels and internal rows, hidden on purpose.",
}

local S = Bridge.G.buildings_wip or {}
Bridge.G.buildings_wip = S
S.held = S.held or {}           -- "<row>.<field>" -> true while this plugin's value stands in that field (this game run)
S.cards = S.cards or {}         -- row id -> true while the untested card step has added it to a build menu's list
S.why = S.why or {}             -- row id -> why a switch that is on changed nothing (plain words), or nil
S.blueprint = S.blueprint or {} -- row id -> true / false: does the game have its blueprint (the audit's answer)
S.ticks = S.ticks or 0
S.changed = nil                 -- (the record of the module before 3.0.0; it never held anything)

-- The plugin's settings (api.settings, handed over in start). Until then, and after stop, every switch is off.
local SET = {}
local allOff = false            -- true while everything is being put back (the plugin stops, or a game update paused it)
local function on(key) return not allOff and SET[key] == true end

-- ---------------------------------------------------------------- lookups
-- Crash safety: no game object is kept between calls. Only a table's path (a string) is remembered,
-- and the table is looked up again by that path every time it is needed.
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end

-- a table this plugin may write to: by its exact path only (nil while it is not loaded)
local function exact(name)
    local ok, t = pcall(StaticFindObject, PATHS[name])
    if ok and valid(t) then return t end
    return nil
end

local tablePaths = {}              -- table name -> object path (for reading: the text tables are found by name)
local function tbl(name)
    if PATHS[name] then
        local t = exact(name)
        if t then return t end
    end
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

-- a row of a table this plugin writes to (exact path only)
local function ownRow(tableName, rowName)
    local t = exact(tableName)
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

-- ---------------------------------------------------------------- the audit (reads only)
-- Returns a list of plain-language problems; an empty list means "complete, only flagged".
local function auditRow(id, used)
    local missing = {}
    local function miss(s) missing[#missing + 1] = s end
    local r = row("buildingStats", id)
    if not r then return { "its row is not in the buildingStats table" } end
    local ok, err = pcall(function()
        local bp, pkg = blueprintExists(r)
        if bp ~= nil then S.blueprint[id] = bp end      -- (an answer once given is kept: a later "could not ask" undoes nothing)
        if bp == nil then miss("could not confirm that its blueprint exists")
        elseif not bp then miss("no blueprint (" .. tostring(pkg) .. ")") end

        if not text("DT_Translation_BuildingNames", "buildingID_" .. id) then miss("no name text") end
        if not text("DT_Translation_BuildingDescriptions", "buildingID_" .. id .. "_descr") then miss("no description text") end
        if #r.constructionGoods == 0 and r.constructionCost == 0 then miss("no construction cost defined") end

        local workers = 0
        pcall(function() local w = r.workerTypes; workers = w.X + w.Y + w.Z + w.W end)
        if not r.isWork or r.job == 0 or workers <= 0 then
            -- The carts are described as "passive" market stalls with no workers. Whether the game has any
            -- code behind that cannot be read from data.
            miss("no job and no worker places: it is meant to work by itself, which cannot be confirmed from data")
            if tonumber(r.buildingFunction) ~= 3 then miss("not set up as a market stall (building function is not Stall)") end
        elseif not text("DT_Translation_Jobs", "JobID_" .. r.job) then
            miss("its job has no name text")
        end

        -- a development the row asks for (two whole numbers of the first entry; plain values only)
        pcall(function()
            if #r.requiredTech > 0 then
                local t = r.requiredTech[1]
                miss("asks for tech " .. tostring(tonumber(t.ID)) .. " (tier " .. tostring(tonumber(t.tier)) .. ") before it can be built; what gives that is not known")
            end
        end)

        local made = goodsList(r.averageProduction)
        if #made == 0 then miss("no production defined") end
        for _, g in ipairs(made) do
            local item = row("DT_Items", tostring(g.type))
            if not item then miss("it makes a good that does not exist (" .. g.type .. ")")
            elseif used == nil then miss("could not check whether its output is used")
            elseif not used[g.type] then
                -- (a trade flag this plugin set itself does not count: the audit says what the game ships)
                local ours = S.held["item" .. tostring(g.type) .. ".tradeable"] == true
                if ours then
                    miss("its output (" .. itemName(g.type) .. ") is a dead end in the game's own data: nothing consumes it, and only this mod's switch marks it as a trade good")
                elseif not item.tradeable then
                    miss("its output (" .. itemName(g.type) .. ") is a dead end: nothing consumes it and it cannot be traded")
                end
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

-- ---------------------------------------------------------------- the guarded writes
-- One plain value on a table row. `game` is the value the game ships, `ours` the value this plugin wants there.
--   written     the field held the game's value and now holds ours (noted in S.held)
--   held        our value from earlier in this game run still stands
--   theirs      the field already held `ours` and we did not put it there: left alone, never undone by us
--   unexpected  the field holds something else: left alone
--   refused     the write did not take
local function hold(r, field, game, ours, mark)
    local cur = r[field]
    if type(game) == "boolean" then cur = (cur == true) end
    if cur == ours then
        if S.held[mark] then return "held" end
        return "theirs"
    end
    if cur ~= game then return "unexpected" end
    r[field] = ours
    local now = r[field]
    if type(game) == "boolean" then now = (now == true) end
    if now ~= ours then return "refused" end
    S.held[mark] = true
    S.writes = (S.writes or 0) + 1
    return "written"
end
-- put the game's value back, only where our value still stands
local function release(r, field, game, ours, mark)
    if not S.held[mark] then return nil end
    local cur = r[field]
    if type(game) == "boolean" then cur = (cur == true) end
    if cur == ours then r[field] = game end
    S.held[mark] = nil
    S.undone = (S.undone or 0) + 1
    return "undone"
end

local function nameOf(r, field)
    local s = nil
    pcall(function() s = r[field]:ToString() end)
    if type(s) == "string" then return s end
    return nil
end

local function marksOf(c)
    local m = { wip = c.id .. ".bWorkInProgress", vis = c.id .. ".bVisibleInUi" }
    if c.item then m.trade = "item" .. c.item.id .. ".tradeable" end
    return m
end
local function holdsAny(c)
    local m = marksOf(c)
    return S.held[m.wip] == true or S.held[m.vis] == true or (m.trade ~= nil and S.held[m.trade] == true)
end

-- One building: make its writes when its switch is on and every guard passes, undo them otherwise.
local function applyOne(c)
    local want, why = on(c.key), nil
    if want then
        local bp = S.blueprint[c.id]
        if bp == nil then want, why = false, "its switch is on, but nothing was changed: not yet confirmed that the game has its blueprint"
        elseif bp == false then want, why = false, "its switch is on, but nothing was changed: the game has no blueprint for it" end
    end
    -- a row is only fetched when there is something to do with it (normally there is not)
    if not want and not holdsAny(c) then S.why[c.id] = why; return end
    local m = marksOf(c)
    local r = ownRow("buildingStats", c.id)
    if not r then S.why[c.id] = "the building table is not loaded"; return end
    if want then
        local name = nameOf(r, "DisplayName")
        if name ~= c.rowName then
            want, why = false, "its switch is on, but nothing was changed: row " .. c.id .. " is named '" .. tostring(name) .. "', not '" .. c.rowName .. "' (a game update or another mod)"
        end
    end
    if want then
        local a = hold(r, "bWorkInProgress", true, false, m.wip)
        local b = hold(r, "bVisibleInUi", false, true, m.vis)
        if a == "theirs" and b == "theirs" then why = "already shown by the game or by another mod: left as it is"
        elseif a == "unexpected" or b == "unexpected" or a == "refused" or b == "refused" then why = "its flags did not take the change (" .. a .. ", " .. b .. ")" end
    else
        release(r, "bVisibleInUi", false, true, m.vis)
        release(r, "bWorkInProgress", true, false, m.wip)
    end
    if c.item then
        local ir = ownRow("DT_Items", c.item.id)
        if ir then
            if want and nameOf(ir, "Name") == c.item.name then
                local t = hold(ir, "tradeable", false, true, m.trade)
                if t == "refused" then why = (why and (why .. "; ") or "") .. "the trade flag of " .. c.item.name .. " did not take the change" end
            else
                release(ir, "tradeable", false, true, m.trade)
            end
        end
    end
    S.why[c.id] = why
end

local function apply()
    for _, c in ipairs(CANDIDATES) do
        local ok, err = pcall(applyOne, c)
        if not ok then S.why[c.id] = "error: " .. tostring(err):sub(1, 120) end
    end
end

-- ---------------------------------------------------------------- UNTESTED STEP, OFF: a card in the build menu's own list
-- Runs only while the hidden setting ADD_CARD is on (or to take back what it added). For each build menu: copy its
-- list to plain values; append a building this plugin shows that the list lacks; assign the list back; have the menu
-- made again. Never run in a game as of 2026-12-13. The list assignment and RebuildWidgetContainer() are both new
-- kinds of write for this mod.
local function cards()
    local wantAny, haveAny = false, false
    local want = {}
    for _, c in ipairs(CANDIDATES) do
        want[c.id] = on("ADD_CARD") and S.held[c.id .. ".bVisibleInUi"] == true
        if want[c.id] then wantAny = true end
        if S.cards[c.id] then haveAny = true end
    end
    if not wantAny and not haveAny then return end
    for _, m in ipairs(FindAllOf("W_HUD_BuildingContainer_C") or {}) do
        -- only a menu on a player's screen: never the class's own template object
        local okp, player = pcall(function() return m:GetOwningPlayer() end)
        if valid(m) and okp and valid(player) then
            local a = m.AvailableBuildings
            local n = #a
            local entries, at, whole = {}, {}, n > 0
            for i = 1, n do
                local e = a[i]
                local t = tonumber(e.Type)
                if not t then whole = false; break end
                entries[i] = { Type = t, Category = tonumber(e.Category) or 0, bCreateSeparatorAfter = e.bCreateSeparatorAfter == true }
                at[tostring(t)] = i
            end
            if whole then            -- (a list that could not be read in full is never written back)
                local changed = false
                for _, c in ipairs(CANDIDATES) do
                    if want[c.id] and not at[c.id] then
                        entries[#entries + 1] = { Type = tonumber(c.id), Category = c.category, bCreateSeparatorAfter = false }
                        S.cards[c.id] = true
                        changed = true
                    elseif not want[c.id] and S.cards[c.id] and at[c.id] then
                        table.remove(entries, at[c.id])
                        at = {}
                        for i, e in ipairs(entries) do at[tostring(e.Type)] = i end
                        changed = true
                    end
                end
                if changed then
                    m.AvailableBuildings = entries
                    m:RebuildWidgetContainer()
                    S.cardWrites = (S.cardWrites or 0) + 1
                end
            end
        end
    end
    for _, c in ipairs(CANDIDATES) do if not want[c.id] then S.cards[c.id] = nil end end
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
    local ok, err = pcall(cards)
    if not ok then S.note = "the card step failed: " .. tostring(err):sub(1, 120) end
end

-- everything this plugin changed is put back (its switches count as off while this runs)
local function undoAll()
    allOff = true
    pcall(apply)
    pcall(cards)
    allOff = false
end
local function holdsAnything()
    return next(S.held) ~= nil or next(S.cards) ~= nil
end

S.forceAudit = true   -- the module text changed: audit again on the next tick
Bridge.mods["buildings_wip"] = { tick = tick }

function Bridge.commands.buildings_wip_status()
    local list, shown = {}, {}
    for _, c in ipairs(CANDIDATES) do
        local r = row("buildingStats", c.id)
        local missing = (S.audit and S.audit[c.id]) or { "not audited yet" }
        local m = marksOf(c)
        local e = { id = c.id, name = c.name, missing = missing, complete = #missing == 0,
            switch = c.key, switchOn = on(c.key),
            shownByMod = S.held[m.vis] == true,
            tradeFlagByMod = m.trade ~= nil and S.held[m.trade] == true or nil,
            cardAddedByMod = S.cards[c.id] == true or nil,
            blueprint = S.blueprint[c.id], why = S.why[c.id], lacks = c.lacks }
        if r then e.flaggedWip = r.bWorkInProgress and true or false; e.visibleInMenu = r.bVisibleInUi and true or false end
        if e.shownByMod then shown[#shown + 1] = c.name end
        list[#list + 1] = e
    end
    return {
        doing = #shown == 0 and "nothing: all three flagged buildings stay as the game ships them" or ("shown by the mod: " .. table.concat(shown, ", ")),
        note = S.note,
        controlOk = S.controlOk, controlMissing = S.controlMissing,
        writes = S.writes or 0, undone = S.undone or 0,
        addCard = on("ADD_CARD"), cardWrites = S.cardWrites or 0,
        ticks = S.ticks, ticksSinceAudit = S.ticks - (S.auditTick or 0), auditMs = S.auditMs,
        buildings = list, leftAlone = LEFT_ALONE,
    }
end

-- (for the desk tests of tools\testkit: the inner rules, seen only there)
if Bridge.TESTKIT then S.test = { tick = tick, audit = audit, apply = apply, cards = cards, hold = hold, release = release, undoAll = undoAll, candidates = CANDIDATES } end

-- ---------------------------------------------------------------- the plugin (PLATFORM.md phase 5)
-- The plugin's timer runs the module's tick (so the plugin card measures it, and the game-update check still gates
-- it), and the module entry Bridge.mods.buildings_wip stays under the feature's old name for its records (copied with
-- every save), the game-update check and the other features that look it up.
local PLUGIN_FEATURE = "buildings_wip"
return {
    name = PLUGIN_FEATURE,
    title = "Unfinished buildings",
    version = "3.0.0",
    api = "1",
    feature = PLUGIN_FEATURE,
    about = "The game hides three buildings as unfinished. This mod checks what each one lacks. One switch, off by default and not yet tried in play, takes the 'unfinished' mark off the dyer's workshop and marks dyes as a trade good. The firewood cart and the food cart stay hidden.",
    author = "Domesday",

    settings = {
        DYER = { type = "bool", default = false, order = 1, since = "3.0.0",
            group = "Buildings the game left unfinished", label = "Dyer's workshop",
            text = "On: takes the game's 'unfinished' mark off the dyer's workshop, so the build menu can show it, and marks dyes as a trade good. Not yet tried in play: save first." },
        -- The carts: the game has no workers and no goods for them, so a switch cannot make one work. Their switches
        -- are kept for the live looks of the research file and are not listed for the player (hide: editor only).
        FIREWOOD_CART = { type = "bool", default = false, order = 2, since = "3.0.0", hide = true,
            group = "Buildings the game left unfinished", label = "Firewood cart",
            text = "On: takes the game's 'unfinished' mark off the firewood cart, nothing more. The game gave it no workers and no goods, so it cannot work yet. For testing: save first." },
        FOOD_CART = { type = "bool", default = false, order = 3, since = "3.0.0", hide = true,
            group = "Buildings the game left unfinished", label = "Food cart",
            text = "On: takes the game's 'unfinished' mark off the food cart, nothing more. The game gave it no workers and no goods, so it cannot work yet. For testing: save first." },
        -- the untested step (see the head of this file)
        ADD_CARD = { type = "bool", default = false, order = 4, since = "3.0.0", hide = true,
            group = "Buildings the game left unfinished", label = "Add the card to the build menu's list",
            text = "Untested. For a building switched on above that the build menu's own list lacks: adds it to that list and has the menu made again." },
    },

    -- the game's numbers this plugin acts on (checked before it starts; the building types are also in its contract)
    enums = {
        { "EBuildingType", "FirewoodCart", 102 },
        { "EBuildingType", "FoodCart", 103 },
        { "EBuildingType", "Dyer", 473 },
        { "EItemType", "dyes", 302 },
    },

    start = function(api)
        SET, allOff = api.settings or {}, false
        local m = Bridge.mods[PLUGIN_FEATURE]
        if type(m) == "table" and type(m.tick) == "function" and not m.plugin then
            local real = m.tick
            m.tick, m.plugin = function() end, PLUGIN_FEATURE      -- the module loop's tick: nothing (it still runs the game-update check)
            api.every(3, function()
                if Bridge.featureOn and not Bridge.featureOn(PLUGIN_FEATURE) then
                    if holdsAnything() then undoAll() end       -- paused (a game update, or switched off): nothing of ours stays
                    return
                end
                real()
            end, "tick")
        end
    end,

    -- switched off or reloaded: every write is undone, what is only in memory is written, and the module entry goes
    -- (Bridge.featureOn then says "off" for it)
    stop = function(api)
        pcall(undoAll)
        SET, allOff = {}, true
        local m = Bridge.mods[PLUGIN_FEATURE]
        if type(m) == "table" and m.plugin == PLUGIN_FEATURE then
            if type(m.records) == "table" and type(m.records.flush) == "function" then pcall(m.records.flush) end
            Bridge.mods[PLUGIN_FEATURE] = nil
        end
    end,
}
