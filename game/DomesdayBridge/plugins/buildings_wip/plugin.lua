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
--
-- A GOOD THE GAME LEFT UNFINISHED: GINGERBREAD (added 2026-12-13; the hidden setting GINGERBREAD; every part of it
-- waits behind the PROVEN table further down, all false, and the test steps of buildings_wip_step). The goods table
-- has gingerbread (item 326) and no building bakes it. See the section "gingerbread" below.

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

-- ================================================================ gingerbread
-- The game's goods table holds gingerbread (EItemType::lebkuchen, 326) with a recipe of its own, and no building
-- bakes it. This part lets the bakery of a burgage plot (the "home bakery": artisanJob 38) bake it beside bread,
-- with the game's own calls and nothing else. No table row is written: what the item row says at run time is what
-- the bakers work from, so this file holds no ingredient number.
--   the work    building:EnableRecipe(326). (Another mod found that this alone makes the bakers bake it:
--               knowledge\mods\lebkuchen.md and knowledge\techniques\adding-a-recipe-to-a-workshop.md.)
--   the cap     region:setProductionLimit(326, GINGER.LIMIT), only where the region has no limit for it: the game's
--               own production limit, which the player changes on the bakery's panel like the one for bread.
--   the panel   the game's panels ask SMBuildingMaster:GetAllProducedGoods for the recipe choices and for the
--               production limit rows. A hook on it answers, for a home bakery, with a list that was made ready
--               beforehand on the game thread (the game's own answer plus 326). The hook itself does no work: it
--               counts the call, looks the building's address up in that ready table and hands the list back. With
--               nothing on offer the table is nil and the game's own answer stands.
-- WHO: every finished home bakery, whoever owns the region: the same rule for the player and for the other lords.
-- WHAT IS REMEMBERED (the plugin's store, which follows the save): per bakery "on" (this mod switched 326 on),
--   "off" (the player switched it off afterwards: left alone until they switch it on again), "theirs" (it was on
--   before this mod came: never touched), "step" (a test step did it); per region the limit this mod set, or
--   "theirs". Nothing of the game is kept between calls: a bakery is its place on the map, a region its name.
-- UNDO: when the plugin stops or is paused, 326 is switched off again in every bakery marked "on", "off" or "step"
--   (never in one marked "theirs"), the limit is lifted where this mod's number still stands, and the ready table
--   is emptied (the hook stays registered and answers nothing). What was wanted stays remembered, so the next start
--   switches the same bakeries on again. Gingerbread already baked stays in the stores: it is a good of the game's
--   own table. A SAVE MADE WHILE THIS RUNS holds recipe 326 as active in those bakeries: to play on without the
--   mod, switch the setting off and save once first.
-- NOT BUILT: the "keep this much flour back" rows for gingerbread. The other mod makes those widgets inside a hook;
--   here that would have to be queued for the game thread, and look_bakery first has to show whether the game makes
--   the rows by itself once the recipe is on. The other two functions that mod answers for (the consumed goods and
--   the available recipes) are not hooked: its own notes say the first did not bring the rows and no panel asks
--   the second.
--
-- Which kinds of game call the AUTOMATIC part may make. Set one to true only after its test step has passed with
-- the player watching (buildings_wip_step). With all four false nothing below runs by itself, whatever the setting.
local PROVEN = {
    read = false,    -- the looks: GetActiveRecipes, GetAllProducedGoods, isProductionLimited, getProductionLimit (steps look_good, look_bakery)
    bake = false,    -- building:EnableRecipe(326) and building:DisableRecipe(326)                     (steps bake_once, bake_undo)
    limit = false,   -- region:setProductionLimit(326, n) and region:setProductionUnlimited(326)       (steps limit_once, limit_undo)
    offer = false,   -- the hook on SMBuildingMaster:GetAllProducedGoods, answering from a ready table  (steps offer_once, offer_undo)
}
-- the setting is listed for the player only once all four have been watched
local function ready() return PROVEN.read and PROVEN.bake and PROVEN.limit and PROVEN.offer end

-- the game's numbers this part holds: each in one place, here (they are checked before the plugin starts: enums below)
local ITEM_LEBKUCHEN = 326          -- EItemType::lebkuchen: gingerbread
local JOB_BAKER = 38                -- EJobType::Baker: the artisan job of a burgage plot with the bakery extension
local EFFECT_LEBKUCHEN = 27         -- EPerkEffect::LebkuchenProduction: the game's own name for it; only asked about in look_good
local GINGER = {
    ITEM = ITEM_LEBKUCHEN,
    JOB = JOB_BAKER,
    PERK_EFFECT = EFFECT_LEBKUCHEN,
    LIMIT = 10,           -- the production limit a region starts with (kept small: it is a treat, not a staple)
    EVERY_TICKS = 20,     -- the bakeries are looked through every this many ticks (a tick is 3 seconds)
    BUILDING = "/Script/ManorLords.SMBuildingMaster",
    REGION = "/Script/ManorLords.Region",
    PERKS = "/Script/ManorLords.PerkComponent",
    ROW = "/Game/ManorLords/UI/Widgets/Widgets_Inventory/Widgets_WorkplaceLimits/WorkplaceLimitEntry.WorkplaceLimitEntry_C",
    HOOK = "/Script/ManorLords.SMBuildingMaster:GetAllProducedGoods",
}

S.ginger = S.ginger or {}
local Q = S.ginger              -- this game run's state; the hook holds this table and nothing else of this file
Q.live = Q.live or {}           -- bakery key -> true: 326 was seen switched on there since the start or the last load
Q.known = Q.known or {}         -- bakery key -> { path, addr }: the bakeries the ready table answers for
Q.calls = Q.calls or 0          -- how often the game asked GetAllProducedGoods through the hook (any building)
Q.answered = Q.answered or 0    -- how often the hook handed a list back
Q.stats = Q.stats or { passes = 0, enabled = 0, disabled = 0, limitsSet = 0, limitsLifted = 0 }
Q.force = true                  -- the file was read afresh: look through the bakeries on the next tick
-- Q.answers: nil, or address -> { [false] = list, [true] = list } (by the function's includeHidden argument)
local API = nil                 -- the plugin's api (start to stop): its store

local G = {}

local function classAt(path)
    local ok, c = pcall(StaticFindObject, path)
    if ok and valid(c) then return c end
    return nil
end
local function isA(o, cls)
    if not (cls and valid(o)) then return false end
    local ok, v = pcall(function() return o:IsA(cls) end)
    return ok and v == true
end
-- a list of whole numbers the game handed out, copied to plain numbers at once (its length first, never past it)
local function numbers(arr)
    if arr == nil then return nil end
    local out = {}
    local n = #arr
    for i = 1, n do
        local v = arr[i]
        if type(v) ~= "number" then v = v:get() end
        out[i] = tonumber(v) or -1
    end
    return out
end
local function has(list, v)
    for i = 1, #list do if list[i] == v then return true end end
    return false
end
local function plus(list, v)
    local out = {}
    for i = 1, #list do out[i] = list[i] end
    if not has(out, v) then out[#out + 1] = v end
    return out
end
local function short(e) return tostring(e):sub(1, 160) end
-- one question to the game: its answer, or nil and why
local function ask(what, fn)
    local ok, r = pcall(fn)
    if not ok then return nil, what .. " failed: " .. short(r) end
    if r == nil then return nil, what .. " gave nothing" end
    return r
end
local function pathOf(o)
    local ok, p = pcall(function() return o:GetFullName():match("^%S+%s+(.+)$") end)
    return ok and p or nil
end

-- the remembered part (see WHAT IS REMEMBERED above). create = false: nil when nothing was ever remembered.
local function gingerStore(create)
    local root
    if API and API.store then
        local ok, d = pcall(API.store.get)
        if ok and type(d) == "table" then root = d end
    end
    if not root then
        if not Q.mem and not create then return nil end
        Q.mem = Q.mem or {}
        root = Q.mem
    end
    local g = root.ginger
    if type(g) ~= "table" then
        if not create then return nil end
        g = {}
        root.ginger = g
    end
    if type(g.bakeries) ~= "table" then g.bakeries = {} end
    if type(g.limits) ~= "table" then g.limits = {} end
    return g
end
local function gingerSave() if API and API.store then pcall(API.store.save) end end
-- something of the game was changed in this run: a stop or a pause has to put it back
local function wrote() Q.held, Q.stopDone = true, nil end

-- Every finished home bakery: { key, b, addr }. b is the building itself, for THIS call only: nobody keeps it.
function G.bakeries()
    local cls = classAt(GINGER.BUILDING)
    if not cls then return nil, "the game's building class is not loaded" end
    local out, seen = {}, {}
    local all = FindAllOf("SMBuildingMaster") or {}
    for i = 1, #all do
        local b = all[i]
        pcall(function()
            if not isA(b, cls) then return end
            if tonumber(b.artisanJob) ~= GINGER.JOB then return end
            if b.Data.constructed ~= true then return end
            local loc = b:K2_GetActorLocation()
            local x, y = tonumber(loc.X), tonumber(loc.Y)
            local key = "bakery@" .. math.floor(x / 100 + 0.5) .. "," .. math.floor(y / 100 + 0.5)
            if seen[key] then return end
            seen[key] = true
            out[#out + 1] = { key = key, b = b, addr = b:GetAddress() }
        end)
    end
    table.sort(out, function(a, c) return a.key < c.key end)
    return out
end
function G.regionOf(b)
    local ok, r = pcall(function() return b.Region end)
    if ok and isA(r, classAt(GINGER.REGION)) then return r end
    return nil
end
function G.regionKey(r)
    local ok, k = pcall(function() return r:GetFullName():match("[^.:]+$") end)
    if ok and type(k) == "string" and k ~= "" then return k end
    return nil
end

-- the game's own lists of one building, as plain numbers
function G.active(b) return ask("GetActiveRecipes", function() return numbers(b:GetActiveRecipes()) end) end
function G.produced(b, hidden)
    Q.inside = true              -- our own question: the hook stays out of it, so this is the game's own answer
    local r, why = ask("GetAllProducedGoods", function() return numbers(b:GetAllProducedGoods(hidden == true)) end)
    Q.inside = nil
    return r, why
end
-- a region's production limit for a good: is one set (true / false; nil: could not ask), and the number (-1: none)
function G.limitOf(r, id)
    local lim, n
    local ok = pcall(function()
        lim = r:isProductionLimited(id) == true
        n = tonumber(r:getProductionLimit(id, -1))
    end)
    if not ok or type(n) ~= "number" then return nil end
    return lim, n
end

-- ---------------------------------------------------------------- gingerbread: the writes (each says so in the log first)
-- Switch recipe 326 on in one bakery. "enabled" and the active recipes after it; "active already"; or nil and why.
function G.enable(e)
    local active, why = G.active(e.b)
    if not active then return nil, why end
    if has(active, GINGER.ITEM) then return "active already", active end
    Bridge.log("buildings_wip: gingerbread: about to call EnableRecipe(" .. GINGER.ITEM .. ") on the home bakery " .. e.key)
    local ok, err = pcall(function() e.b:EnableRecipe(GINGER.ITEM) end)
    if not ok then return nil, "EnableRecipe failed: " .. short(err) end
    wrote()
    local after = G.active(e.b)
    if not (after and has(after, GINGER.ITEM)) then return nil, "EnableRecipe was called, but 326 is not among the active recipes" end
    Q.stats.enabled = Q.stats.enabled + 1
    return "enabled", after
end
-- Switch it off again. "disabled" and the active recipes after it; "not active"; or nil and why.
function G.disable(e)
    local active, why = G.active(e.b)
    if not active then return nil, why end
    if not has(active, GINGER.ITEM) then return "not active", active end
    Bridge.log("buildings_wip: gingerbread: about to call DisableRecipe(" .. GINGER.ITEM .. ") on the home bakery " .. e.key)
    local ok, err = pcall(function() e.b:DisableRecipe(GINGER.ITEM) end)
    if not ok then return nil, "DisableRecipe failed: " .. short(err) end
    local after = G.active(e.b)
    if not after or has(after, GINGER.ITEM) then return nil, "DisableRecipe was called, but 326 is still among the active recipes" end
    Q.stats.disabled = Q.stats.disabled + 1
    return "disabled", after
end
-- A region's limit for gingerbread, set only where it has none. "set", "theirs" (one is set already), or nil and why.
function G.limitSet(st, rk, r, n)
    local lim = G.limitOf(r, GINGER.ITEM)
    if lim == nil then return nil, "the region's production limit could not be read" end
    if lim then st.limits[rk] = "theirs"; return "theirs" end
    Bridge.log("buildings_wip: gingerbread: about to call setProductionLimit(" .. GINGER.ITEM .. ", " .. n .. ") on the region " .. rk)
    local ok, err = pcall(function() r:setProductionLimit(GINGER.ITEM, n) end)
    if not ok then return nil, "setProductionLimit failed: " .. short(err) end
    wrote()
    local now, got = G.limitOf(r, GINGER.ITEM)
    if now ~= true or got ~= n then return nil, "setProductionLimit was called, but the region does not hold the limit" end
    st.limits[rk] = n
    Q.stats.limitsSet = Q.stats.limitsSet + 1
    return "set"
end
-- Lift it again, only where this mod's number still stands. "lifted", "theirs" (changed since: left alone), or nil and why.
function G.limitLift(st, rk, r)
    local n = st.limits[rk]
    if type(n) ~= "number" then return nil, "this mod set no limit in the region " .. rk end
    local lim, got = G.limitOf(r, GINGER.ITEM)
    if lim == nil then return nil, "the region's production limit could not be read" end
    if not lim or got ~= n then st.limits[rk] = "theirs"; return "theirs" end      -- the player changed or lifted it: theirs for good
    Bridge.log("buildings_wip: gingerbread: about to call setProductionUnlimited(" .. GINGER.ITEM .. ") on the region " .. rk)
    local ok, err = pcall(function() r:setProductionUnlimited(GINGER.ITEM) end)
    if not ok then return nil, "setProductionUnlimited failed: " .. short(err) end
    st.limits[rk] = nil
    Q.stats.limitsLifted = Q.stats.limitsLifted + 1
    return "lifted"
end

-- ---------------------------------------------------------------- gingerbread: the hook and its ready table
-- What the hook runs after the game's own function: count, look up, hand back. q is this run's state (Q).
function G.answerer(q)
    return function(self, includeHidden)
        local answer
        pcall(function()                   -- nothing in a hook may ever throw into the game
            q.calls = q.calls + 1
            local t = q.answers
            if t == nil or q.inside then return end
            local e = t[self:get():GetAddress()]
            if e == nil then return end
            answer = e[includeHidden:get() == true]
            if answer ~= nil then q.answered = q.answered + 1 end
        end)
        return answer                      -- nil: the game's own answer stands
    end
end
-- Registered once per run of the game; it cannot be taken back, it goes quiet (Q.answers = nil).
-- again = true (the step offer_once): tried even after a failure.
function G.hook(again)
    if Q.hooked then return true end
    if Q.hookError and not again then return false, "RegisterHook failed before: " .. tostring(Q.hookError) end
    if type(RegisterHook) ~= "function" then return false, "the loader has no RegisterHook" end
    if not classAt(GINGER.HOOK) then return false, "the game's function GetAllProducedGoods was not found" end
    Bridge.log("buildings_wip: gingerbread: RegisterHook(" .. GINGER.HOOK .. ") (it answers from a list made ready beforehand, for a home bakery on that list only)")
    local ok, e = pcall(RegisterHook, GINGER.HOOK, function() end, G.answerer(Q))
    if not ok then Q.hookError = short(e); return false, "RegisterHook failed: " .. short(e) end
    Q.hooked, Q.hookError = true, nil
    return true
end
-- The list for one bakery, made ready here (game thread): the game's own answer for both forms of the question,
-- each with 326 added once. true, or nil and why.
function G.offer(e)
    local shown, why = G.produced(e.b, false)
    if not shown then return nil, why end
    local hidden, why2 = G.produced(e.b, true)
    if not hidden then return nil, why2 end
    local path = pathOf(e.b)
    if not path then return nil, "the bakery's name could not be read" end
    Q.answers = Q.answers or {}
    Q.answers[e.addr] = { [false] = plus(shown, GINGER.ITEM), [true] = plus(hidden, GINGER.ITEM) }
    Q.known[e.key] = { path = path, addr = e.addr }
    Q.held = true
    return true
end
function G.offerEnd(key)
    local k = Q.known[key]
    if not k then return false end
    if Q.answers then Q.answers[k.addr] = nil end
    Q.known[key] = nil
    if Q.answers and next(Q.answers) == nil then Q.answers = nil end
    return true
end
-- Every tick while a list is on offer: a bakery that is gone, is no bakery any more, or whose place in memory now
-- holds something else, is no longer answered for. (A handful of lookups by name; nothing while nothing is offered.)
function G.guard()
    if not Q.answers then return end
    local cls = classAt(GINGER.BUILDING)
    local gone = {}
    for key, k in pairs(Q.known) do
        local same = false
        pcall(function()
            local o = StaticFindObject(k.path)
            same = isA(o, cls) and o:GetAddress() == k.addr and tonumber(o.artisanJob) == GINGER.JOB
        end)
        if not same then gone[#gone + 1] = key end
    end
    for _, key in ipairs(gone) do G.offerEnd(key) end
end

-- ---------------------------------------------------------------- gingerbread: the automatic pass (game thread)
-- One bakery. Returns true when what is remembered changed.
function G.passOne(st, e)
    local active, why = G.active(e.b)
    if not active then error(why) end
    local onNow = has(active, GINGER.ITEM)
    local rec = st.bakeries[e.key]
    if rec == nil then
        if onNow then st.bakeries[e.key] = "theirs"; return true end      -- on before this mod came: never ours
        local did, err = G.enable(e)
        if not did then error(err) end
        st.bakeries[e.key], Q.live[e.key] = "on", true
        return true
    elseif rec == "on" then
        if onNow then Q.live[e.key] = true; return false end
        if Q.live[e.key] then                                             -- it was on and is off: the player's choice
            st.bakeries[e.key], Q.live[e.key] = "off", nil
            return true
        end
        local did, err = G.enable(e)                                      -- switched off by this mod's own undo: on again
        if not did then error(err) end
        Q.live[e.key] = true
        return false
    elseif rec == "off" then
        if onNow then st.bakeries[e.key], Q.live[e.key] = "on", true; return true end   -- the player switched it on again
    end
    return false                                                          -- "theirs", "step": left alone
end
function G.pass()
    local list, why = G.bakeries()
    if not list then Q.lastError = why; return end
    Q.stats.passes = Q.stats.passes + 1
    if #list == 0 then return end                  -- (no bakery, or no game: nothing is remembered and nothing forgotten)
    local st = gingerStore(true)
    local changed, regions = false, {}
    if PROVEN.offer then
        local ok, e = G.hook()
        if not ok then Q.lastError = e end
    end
    Q.fails = Q.fails or {}                        -- bakery key -> failed tries in a row; after three it is left for this run
    for _, e in ipairs(list) do
        if (Q.fails[e.key] or 0) < 3 then
            local ok, r = pcall(G.passOne, st, e)
            if not ok then
                Q.fails[e.key] = (Q.fails[e.key] or 0) + 1
                Q.lastError = e.key .. ": " .. short(r)
            else
                Q.fails[e.key] = nil
                if r then changed = true end
            end
        end
        if PROVEN.offer and Q.hooked then
            local did, err = G.offer(e)
            if not did then Q.lastError = e.key .. ": " .. tostring(err) end
        end
        if PROVEN.limit and st.bakeries[e.key] == "on" then
            local reg = G.regionOf(e.b)
            local rk = reg and G.regionKey(reg)
            if rk then regions[rk] = reg end
        end
    end
    -- (A record is never dropped because its bakery is not in the list: a plot that is being rebuilt is "not
    -- finished" for a while, and forgetting it then would lose the player's own choice. A record is a few letters.)
    for rk, reg in pairs(regions) do
        local rec = st.limits[rk]
        if rec == nil then
            local did, err = G.limitSet(st, rk, reg, GINGER.LIMIT)
            if did then changed = true else Q.lastError = rk .. ": " .. tostring(err) end
        elseif type(rec) == "number" then
            local lim, n = G.limitOf(reg, GINGER.ITEM)
            if lim ~= nil and (not lim or n ~= rec) then st.limits[rk] = "theirs"; changed = true end   -- the player changed or lifted it
        end
    end
    if changed then gingerSave() end
end

-- Put back what this part changed. everything = true: the plugin stops or is paused (what a test step did goes
-- too); false: only what the setting did (the first tick after a start or a load with the setting off).
function G.undo(everything)
    Q.answers, Q.known, Q.live, Q.fails = nil, {}, {}, nil
    Q.offDone, Q.force = true, true                -- (force: when the part runs again it looks at once)
    if everything then Q.stopDone, Q.held = true, nil end
    local st = gingerStore(false)
    if not st then return end
    local need = false
    for _, v in pairs(st.bakeries) do if v == "on" or v == "off" or (everything and v == "step") then need = true end end
    for _, v in pairs(st.limits) do if type(v) == "number" then need = true end end
    if not need then return end
    for _, e in ipairs(G.bakeries() or {}) do
        local rec = st.bakeries[e.key]
        -- ("off" too: the player may have switched it on again since the last look, and without this mod's list on
        -- the panel there would be no way to switch it off)
        if rec == "on" or rec == "off" or (everything and rec == "step") then
            local did, err = G.disable(e)
            if not did then Q.lastError = e.key .. ": " .. tostring(err)
            elseif rec == "step" then st.bakeries[e.key] = nil
            elseif rec == "off" and did == "disabled" then st.bakeries[e.key] = "on" end      -- their last word was "on"
        end
    end
    local cls = classAt(GINGER.REGION)
    for _, reg in ipairs(FindAllOf("BP_Region_C") or {}) do
        if isA(reg, cls) then
            local rk = G.regionKey(reg)
            if rk and type(st.limits[rk]) == "number" then
                local did, err = G.limitLift(st, rk, reg)
                if not did then Q.lastError = rk .. ": " .. tostring(err) end
            end
        end
    end
    gingerSave()
end
-- does a stop or a pause have something to put back?
function G.owes()
    return Q.held == true or (Q.stopDone ~= true and gingerStore(false) ~= nil)
end
function G.wanted() return on("GINGERBREAD") and PROVEN.read and PROVEN.bake end
function G.tick()
    G.guard()
    if not G.wanted() then
        if not Q.offDone then                      -- once after a start or a load: a save may hold what the setting did
            Q.offDone = true
            if gingerStore(false) then G.undo(false) end
        end
        return
    end
    Q.offDone = nil
    if Q.force or (S.ticks - (Q.passTick or 0)) >= GINGER.EVERY_TICKS then
        Q.force, Q.passTick = nil, S.ticks
        G.pass()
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
    local ok, err = pcall(cards)
    if not ok then S.note = "the card step failed: " .. tostring(err):sub(1, 120) end
    local okg, eg = pcall(G.tick)
    if not okg then Q.lastError = "the gingerbread pass failed: " .. short(eg) end
end

-- everything this plugin changed is put back (its switches count as off while this runs)
local function undoAll()
    allOff = true
    pcall(apply)
    pcall(cards)
    pcall(G.undo, true)
    allOff = false
end
local function holdsAnything()
    return next(S.held) ~= nil or next(S.cards) ~= nil or G.owes()
end

-- ---------------------------------------------------------------- gingerbread: the test steps (buildings_wip_step)
-- One small step per new kind of call. The looks only read. A write step refuses without go = true, says in the log
-- what it is about to call, does that one thing and reports plain numbers. Nothing is armed to run later, except
-- the hook of offer_once, which is the thing under test and answers nothing once offer_undo has run.
local function get(fn)
    local ok, v = pcall(fn)
    if ok then return v end
    return nil
end
local function join(list) return type(list) == "table" and ("[" .. table.concat(list, ", ") .. "]") or "unknown" end
local function refuse(step, would)
    return { ok = false, refused = true, step = step, would = would, note = "nothing was done: a write step needs go = true" }
end

-- An item row as plain numbers. Nothing is written, and no text of the row itself is read (the name comes from the
-- game's text table, as everywhere in this file).
function G.goodRow(id)
    id = math.tointeger(tonumber(id)) or id
    local r = ownRow("DT_Items", tostring(id))
    if not r then return nil end
    return {
        id = id,
        nameText = text("DT_Translation_Items", "ItemId_" .. tostring(id)),
        value = get(function() return tonumber(r.Value) end),
        spoilageRate = get(function() return tonumber(r.spoilageRate) end),
        category = get(function() return tonumber(r.ItemCategory) end),            -- EItemCategory: 2 is Food
        subcategory = get(function() return tonumber(r.Subcategory) end),          -- EItemSubcategory
        storageType = get(function() return tonumber(r.storageType) end),          -- EStorageType: 2 is Pantry
        requirementLevel = get(function() return tonumber(r.requirementLevel) end),
        laborValue = get(function() return tonumber(r.LaborValue) end),
        tradeable = get(function() return r.tradeable == true end),
        majorTrade = get(function() return r.isMajorTrade == true end),
        tool = get(function() return tonumber(r.craftingTool) end),
        inputs = goodsList(r.Resources),
        output = goodsList(r.craftingOutput),
        upgradesNeeded = get(function() return #r.upgradesRequiredToCraft end),
        techsNeeded = get(function() return #r.techsRequiredToCraft end),
        hasIcon = get(function() return valid(r.Icon) end),
    }
end
-- Which development does the game name for its own gingerbread effect? The perk's row name ("None": no row carries
-- the effect), or nil and why. (The call answers from the development table, not from what a region has picked.)
function G.perkNamed()
    local cls, pcls = classAt(GINGER.REGION), classAt(GINGER.PERKS)
    for _, reg in ipairs(FindAllOf("BP_Region_C") or {}) do
        local pc = isA(reg, cls) and get(function() return reg.PerkComponent end) or nil
        if isA(pc, pcls) then
            local ok, v = pcall(function() return pc:GetPerkForPerkEffect(GINGER.PERK_EFFECT) end)
            if not ok then return nil, "GetPerkForPerkEffect failed: " .. short(v) end
            local s = type(v) == "string" and v or get(function() return v:ToString() end)
            if type(s) ~= "string" then return nil, "GetPerkForPerkEffect gave no name" end
            return s
        end
    end
    return nil, "no region with a perk component was found"
end
-- One bakery of the list: by its key, by its place in the list, or (mustName = false) the first.
function G.pick(which, mustName)
    local list, why = G.bakeries()
    if not list then return nil, why end
    if #list == 0 then return nil, "no finished home bakery was found (a burgage plot with the bakery extension)", list end
    if type(which) == "string" then
        for _, e in ipairs(list) do if e.key == which then return e, nil, list end end
        return nil, "no home bakery is called " .. which .. " (look_bakery lists them)", list
    end
    if type(which) == "number" and list[which] then return list[which], nil, list end
    if mustName then return nil, "name one bakery: bakery = '<key>' (look_bakery lists them)", list end
    return list[1], nil, list
end
-- The limit rows the game holds for one building, as numbers (its panel has to be open for there to be any).
function G.rows(addr)
    local out = { held = 0, production = 0, reserve = 0, gingerbreadProduction = 0, gingerbreadReserve = 0, list = {} }
    local cls = classAt(GINGER.ROW)
    for _, w in ipairs(FindAllOf("WorkplaceLimitEntry_C") or {}) do
        pcall(function()
            if not isA(w, cls) then return end
            local wb = w.building
            if not valid(wb) or wb:GetAddress() ~= addr then return end
            local row = { good = tonumber(w.goodType), product = tonumber(w.currentlyProducedGoodType),
                production = w.isProductionLimit == true, targetStock = w.IsTargetStock == true,
                namesProduct = w.AppendProducedItemName == true }
            out.held = out.held + 1
            if row.production then
                out.production = out.production + 1
                if row.good == GINGER.ITEM then out.gingerbreadProduction = out.gingerbreadProduction + 1 end
            else
                out.reserve = out.reserve + 1
                if row.product == GINGER.ITEM then out.gingerbreadReserve = out.gingerbreadReserve + 1 end
            end
            if #out.list < 24 then out.list[#out.list + 1] = row end
        end)
    end
    return out
end

local STEP = {}
function STEP.look_good()
    local row = G.goodRow(GINGER.ITEM)
    if not row then return { ok = false, step = "look_good", error = "the goods table has no row " .. GINGER.ITEM .. ", or it is not loaded" } end
    local out = { ok = true, step = "look_good", good = row, inputs = {} }
    for _, g in ipairs(row.inputs) do
        local ir = G.goodRow(g.type) or { id = g.type, missing = true }
        ir.amount = tonumber(g.amt)
        ir.madeFrom = ir.inputs and #ir.inputs or nil      -- 0: the goods table has no recipe for it (bought or gathered)
        out.inputs[#out.inputs + 1] = ir
    end
    if row.tool and row.tool ~= 0 then out.tool = G.goodRow(row.tool) or { id = row.tool, missing = true } end
    local makers = 0
    local stats = tbl("buildingStats")
    if stats then
        pcall(function()
            stats:ForEachRow(function(_, r)
                for _, g in ipairs(goodsList(r.averageProduction)) do if g.type == GINGER.ITEM then makers = makers + 1 end end
            end)
        end)
    end
    out.buildingRowsThatMakeIt = makers
    out.perkEffect = GINGER.PERK_EFFECT
    out.perkNamedForIt, out.perkWhy = G.perkNamed()
    out.note = "inputs: what the game's own recipe asks for (type and amount). perkNamedForIt other than 'None' would mean the game has a development for gingerbread: then stop and look at that first."
    return out
end
function STEP.look_bakery(a)
    local e, why, list = G.pick(a.bakery, false)
    local out = { ok = e ~= nil, step = "look_bakery", bakeries = list and #list or 0, keys = {} }
    for i = 1, math.min(out.bakeries, 30) do out.keys[i] = list[i].key end
    if not e then out.error = why; return out end
    local b, st = e.b, gingerStore(false)
    out.bakery = e.key
    out.buildingType = get(function() return tonumber(b.Data.bType) end)
    out.activeRecipes = G.active(b)
    out.availableRecipes = ask("GetAllAvailableRecipes", function() return numbers(b:GetAllAvailableRecipes()) end)
    out.produced = G.produced(b, false)
    out.producedWithHidden = G.produced(b, true)
    out.consumed = ask("getCraftingConsumedGoodTypes", function() return numbers(b:getCraftingConsumedGoodTypes(false, false)) end)
    out.consumedAll = ask("getCraftingConsumedGoodTypes", function() return numbers(b:getCraftingConsumedGoodTypes(true, true)) end)
    out.producedNow = ask("GetCurrentlyProducedGoodTypes", function() return numbers(b:GetCurrentlyProducedGoodTypes()) end)
    out.gingerbreadActive = out.activeRecipes ~= nil and has(out.activeRecipes, GINGER.ITEM)
    out.remembered = st and st.bakeries[e.key] or nil
    out.onOffer = Q.answers ~= nil and Q.answers[e.addr] ~= nil
    local reg = G.regionOf(b)
    local rk = reg and G.regionKey(reg)
    out.region = rk
    if rk then
        local goods, noted = {}, {}
        local function note(id) if id ~= nil and not noted[id] then noted[id] = true; goods[#goods + 1] = id end end
        out.limits, out.reserves, out.stock = {}, {}, {}
        for _, p in ipairs(plus(out.producedWithHidden or out.activeRecipes or {}, GINGER.ITEM)) do
            note(p)
            local lim, n = G.limitOf(reg, p)
            out.limits[#out.limits + 1] = { good = p, limited = lim, limit = n }
            local row = G.goodRow(p)
            for _, g in ipairs(row and row.inputs or {}) do
                note(g.type)
                local rl, rn
                pcall(function()
                    rl = reg:isCraftingConsumptionLimited(p, g.type) == true
                    rn = tonumber(reg:getCraftingConsumptionLimit(p, g.type))
                end)
                out.reserves[#out.reserves + 1] = { product = p, good = g.type, limited = rl, limit = rn }
            end
        end
        for _, id in ipairs(goods) do
            out.stock[#out.stock + 1] = { good = id, inStore = get(function() return tonumber(reg:getStockOfGood(id, false, false)) end) }
        end
        out.limitByThisMod = st and st.limits[rk] or nil
    end
    out.rows = G.rows(e.addr)
    out.note = "rows: the limit rows the game holds for this bakery; open its panel first. gingerbreadReserve above 0 after bake_once would mean the game makes the 'keep back' rows by itself."
    return out
end
function STEP.bake_once(a)
    local e, why = G.pick(a.bakery, true)
    if not e then return { ok = false, step = "bake_once", error = why } end
    local before, why2 = G.active(e.b)
    if not before then return { ok = false, step = "bake_once", bakery = e.key, error = why2 } end
    if a.go ~= true then
        return refuse("bake_once", "EnableRecipe(" .. GINGER.ITEM .. ") on the home bakery " .. e.key .. " (its active recipes now: " .. join(before) .. ")")
    end
    if has(before, GINGER.ITEM) then
        return { ok = false, step = "bake_once", bakery = e.key, before = before, error = "recipe 326 is switched on there already: nothing was done" }
    end
    local did, after = G.enable(e)
    if not did then return { ok = false, step = "bake_once", bakery = e.key, before = before, error = after } end
    gingerStore(true).bakeries[e.key] = "step"
    gingerSave()
    return { ok = true, step = "bake_once", bakery = e.key, before = before, after = after,
        watch = "Watch this bakery: do the bakers fetch what the recipe asks for and bake gingerbread? Does bread go on being baked? Then run look_bakery for it again.",
        undo = "{ step = 'bake_undo', bakery = '" .. e.key .. "', go = true }" }
end
function STEP.bake_undo(a)
    local e, why = G.pick(a.bakery, true)
    if not e then return { ok = false, step = "bake_undo", error = why } end
    local st = gingerStore(false)
    local rec = st and st.bakeries[e.key] or nil
    local before = G.active(e.b)
    if a.go ~= true then
        return refuse("bake_undo", "DisableRecipe(" .. GINGER.ITEM .. ") on the home bakery " .. e.key .. " (its active recipes now: " .. join(before) .. "; remembered: " .. tostring(rec) .. ")")
    end
    if rec ~= "step" and a.anyway ~= true then
        return { ok = false, step = "bake_undo", bakery = e.key, before = before,
            error = "no test step switched 326 on in this bakery (remembered: " .. tostring(rec) .. "): nothing was done. anyway = true switches it off all the same" }
    end
    local did, after = G.disable(e)
    if not did then return { ok = false, step = "bake_undo", bakery = e.key, before = before, error = after } end
    if rec == "step" then st.bakeries[e.key] = nil; gingerSave() end
    return { ok = true, step = "bake_undo", bakery = e.key, did = did, before = before, after = after }
end
function STEP.limit_once(a)
    local e, why = G.pick(a.bakery, true)
    if not e then return { ok = false, step = "limit_once", error = why } end
    local reg = G.regionOf(e.b)
    local rk = reg and G.regionKey(reg)
    if not rk then return { ok = false, step = "limit_once", bakery = e.key, error = "the bakery's region was not found" } end
    local n = math.floor(tonumber(a.limit) or GINGER.LIMIT)
    if n < 1 or n > 500 then return { ok = false, step = "limit_once", error = "limit must be 1 to 500" } end
    local lim, cur = G.limitOf(reg, GINGER.ITEM)
    if a.go ~= true then
        return refuse("limit_once", "setProductionLimit(" .. GINGER.ITEM .. ", " .. n .. ") on the region " .. rk .. " (a limit is set now: " .. tostring(lim) .. ", the number: " .. tostring(cur) .. ")")
    end
    local did, err = G.limitSet(gingerStore(true), rk, reg, n)
    gingerSave()
    if not did then return { ok = false, step = "limit_once", region = rk, error = err } end
    local now, got = G.limitOf(reg, GINGER.ITEM)
    return { ok = did == "set", step = "limit_once", region = rk, did = did, limitedBefore = lim, limitBefore = cur, limitedNow = now, limitNow = got,
        note = did == "theirs" and "the region has a limit for gingerbread already: left as it is" or nil,
        watch = "With the list on offer (offer_once) the bakery's panel shows a production limit row for gingerbread: does it say " .. n .. "?",
        undo = "{ step = 'limit_undo', bakery = '" .. e.key .. "', go = true }" }
end
function STEP.limit_undo(a)
    local e, why = G.pick(a.bakery, true)
    if not e then return { ok = false, step = "limit_undo", error = why } end
    local reg = G.regionOf(e.b)
    local rk = reg and G.regionKey(reg)
    if not rk then return { ok = false, step = "limit_undo", bakery = e.key, error = "the bakery's region was not found" } end
    local st = gingerStore(false)
    local rec = st and st.limits[rk] or nil
    local lim, cur = G.limitOf(reg, GINGER.ITEM)
    if a.go ~= true then
        return refuse("limit_undo", "setProductionUnlimited(" .. GINGER.ITEM .. ") on the region " .. rk .. ", only if the limit is still this mod's (remembered: " .. tostring(rec) .. "; now: " .. tostring(cur) .. ")")
    end
    if type(rec) ~= "number" then return { ok = false, step = "limit_undo", region = rk, error = "this mod set no limit for gingerbread in this region (remembered: " .. tostring(rec) .. "): nothing was done" } end
    local did, err = G.limitLift(st, rk, reg)
    gingerSave()
    if not did then return { ok = false, step = "limit_undo", region = rk, error = err } end
    local now, got = G.limitOf(reg, GINGER.ITEM)
    return { ok = true, step = "limit_undo", region = rk, did = did, limitedBefore = lim, limitBefore = cur, limitedNow = now, limitNow = got }
end
function STEP.offer_once(a)
    local e, why = G.pick(a.bakery, true)
    if not e then return { ok = false, step = "offer_once", error = why } end
    if a.go ~= true then
        return refuse("offer_once", (Q.hooked and "the hook is registered already; " or ("RegisterHook(" .. GINGER.HOOK .. "), which stays for this run of the game; "))
            .. "then the list for the home bakery " .. e.key .. " is made ready: the game's own products plus " .. GINGER.ITEM)
    end
    local ok, err = G.hook(true)
    if not ok then return { ok = false, step = "offer_once", bakery = e.key, error = err } end
    local did, err2 = G.offer(e)
    if not did then return { ok = false, step = "offer_once", bakery = e.key, hookRegistered = true, error = err2 } end
    local ans = Q.answers[e.addr]
    return { ok = true, step = "offer_once", bakery = e.key, hookRegistered = true, list = ans[false], listWithHidden = ans[true],
        calls = Q.calls, answered = Q.answered,
        watch = "Open this bakery's panel: is gingerbread among the recipe choices and the production limits, and does a click on it switch the recipe? buildings_wip_status counts the calls: compare a minute with no panel open and a minute with this one open.",
        undo = "{ step = 'offer_undo', bakery = '" .. e.key .. "', go = true }" }
end
function STEP.offer_undo(a)
    local n = 0
    for _ in pairs(Q.known) do n = n + 1 end
    local which = type(a.bakery) == "string" and a.bakery or nil
    if a.go ~= true then
        return refuse("offer_undo", "the ready list of " .. (which or ("all " .. n .. " bakeries on offer")) .. " is taken away; the hook stays registered and answers nothing for it")
    end
    local took = 0
    if which then
        if G.offerEnd(which) then took = 1 end
    else
        took = n
        Q.answers, Q.known = nil, {}
    end
    return { ok = true, step = "offer_undo", taken = took, hookRegistered = Q.hooked == true, stillOnOffer = n - took, calls = Q.calls, answered = Q.answered,
        note = "the bakery's panel shows the game's own list again when it is next opened" }
end

local STEPS = {
    { step = "look_good", does = "read only: row 326 of the goods table and the rows of what its recipe asks for, as numbers; the perk the game names for its gingerbread effect" },
    { step = "look_bakery", does = "read only: one home bakery (bakery = '<key>', or the first): its recipe lists, its region's limits and stocks, the limit rows the game holds for it" },
    { step = "bake_once", does = "EnableRecipe(326) on ONE named home bakery (bakery = '<key>', go = true)" },
    { step = "bake_undo", does = "DisableRecipe(326) on that bakery (bakery = '<key>', go = true)" },
    { step = "limit_once", does = "setProductionLimit(326, limit or 10) on that bakery's region, only where it has none (bakery = '<key>', go = true)" },
    { step = "limit_undo", does = "setProductionUnlimited(326) there, only where this mod's number still stands (bakery = '<key>', go = true)" },
    { step = "offer_once", does = "registers the hook on GetAllProducedGoods (once per run of the game) and makes the list ready for ONE named bakery (bakery = '<key>', go = true)" },
    { step = "offer_undo", does = "takes that bakery's list away again, or all with no bakery named (go = true); the hook stays and answers nothing" },
}
function G.step(a)
    a = type(a) == "table" and a or {}
    if a.step == nil then
        return { ok = true, steps = STEPS, proven = { read = PROVEN.read, bake = PROVEN.bake, limit = PROVEN.limit, offer = PROVEN.offer },
            note = "one step per request: { step = '<name>' }. A write step without go = true only says what it would do." }
    end
    local f = STEP[a.step]
    if type(f) ~= "function" then return { ok = false, error = "no such step: " .. tostring(a.step), steps = STEPS } end
    local ok, r = pcall(f, a)
    if not ok then
        Q.lastError = tostring(a.step) .. ": " .. short(r)
        return { ok = false, step = a.step, error = short(r) }
    end
    if type(r) == "table" and r.ok == false and r.error then Q.lastError = tostring(a.step) .. ": " .. tostring(r.error) end
    return r
end

-- the gingerbread part of buildings_wip_status: what is proven, what it does and would do, the last error
function G.status()
    local st = gingerStore(false)
    local counts, limits, offered = { on = 0, off = 0, theirs = 0, step = 0 }, 0, 0
    if st then
        for _, v in pairs(st.bakeries) do counts[v] = (counts[v] or 0) + 1 end
        for _, v in pairs(st.limits) do if type(v) == "number" then limits = limits + 1 end end
    end
    for _ in pairs(Q.known) do offered = offered + 1 end
    local doing
    if G.wanted() then
        doing = "the setting is on: recipe 326 is switched on in every finished home bakery"
            .. (PROVEN.limit and (", a region with such a bakery gets a limit of " .. GINGER.LIMIT .. " where it has none") or ", no limit is set (not proven)")
            .. (PROVEN.offer and ", and the bakery's panel lists gingerbread" or ", and the panel does not list it (not proven)")
    elseif on("GINGERBREAD") then
        doing = "the setting is on, but nothing is done: the steps for 'read' and 'bake' have not passed in play yet"
    else
        doing = "nothing: the setting is off"
    end
    return {
        proven = { read = PROVEN.read, bake = PROVEN.bake, limit = PROVEN.limit, offer = PROVEN.offer },
        listedForThePlayer = ready(), setting = on("GINGERBREAD"), doing = doing,
        would = "with the setting on and all four parts proven: every finished home bakery gets recipe 326 switched on once (one where the player switches it off again is left alone), "
            .. "each region with such a bakery gets a production limit of " .. GINGER.LIMIT .. " for gingerbread where it has none, and the bakery's panel lists gingerbread among its recipes and limits. "
            .. "All of it is put back when the plugin stops.",
        bakeries = counts, limitsSetByThisMod = limits, limit = GINGER.LIMIT,
        hook = { registered = Q.hooked == true, error = Q.hookError, calls = Q.calls, answered = Q.answered, bakeriesOnOffer = offered },
        stats = { passes = Q.stats.passes, enabled = Q.stats.enabled, disabled = Q.stats.disabled, limitsSet = Q.stats.limitsSet, limitsLifted = Q.stats.limitsLifted },
        lastError = Q.lastError, steps = STEPS,
        notBuilt = "the 'keep this much back' rows for gingerbread's ingredients: look_bakery after bake_once shows whether the game makes them by itself",
    }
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
        gingerbread = G.status(),
    }
end

-- (for the desk tests of tools\testkit: the inner rules, seen only there)
if Bridge.TESTKIT then
    S.test = { tick = tick, audit = audit, apply = apply, cards = cards, hold = hold, release = release, undoAll = undoAll, candidates = CANDIDATES,
        ginger = { PROVEN = PROVEN, GINGER = GINGER, G = G, Q = Q, ready = ready } }
end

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
    about = "The game hides three buildings as unfinished. This mod checks what each one lacks. One switch, off by default and not yet tried in play, takes the 'unfinished' mark off the dyer's workshop and marks dyes as a trade good. The firewood cart and the food cart stay hidden. Gingerbread, a good the game has and nobody bakes, is prepared for the home bakery and stays switched off until it has been tried in play.",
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
        -- gingerbread (the section "gingerbread" above): hidden until its four test steps have passed in play. (since:
        -- 3.0.0 is the version this part was added in; the file's version was not raised for a hidden setting.)
        GINGERBREAD = { type = "bool", default = false, order = 5, since = "3.0.0", hide = not ready(),
            group = "Goods the game left unfinished", label = "Gingerbread at the home bakery",
            text = "On: the bakery of a burgage plot also bakes gingerbread, from what the game's own recipe asks for. Each region starts with a limit of 10. You change the limit and switch the recipe on the bakery's own panel, as for bread. Off: the bakeries bake bread only again. Gingerbread already in store stays. Not yet tried in play: save first." },
    },

    -- the game's numbers this plugin acts on (checked before it starts; the building types are also in its contract)
    enums = {
        { "EBuildingType", "FirewoodCart", 102 },
        { "EBuildingType", "FoodCart", 103 },
        { "EBuildingType", "Dyer", 473 },
        { "EItemType", "dyes", 302 },
        { "EItemType", "lebkuchen", ITEM_LEBKUCHEN },
        { "EJobType", "Baker", JOB_BAKER },
        { "EPerkEffect", "LebkuchenProduction", EFFECT_LEBKUCHEN, warn = true },     -- only asked about (look_good)
    },

    start = function(api)
        SET, allOff = api.settings or {}, false
        API = api
        Q.offDone, Q.stopDone, Q.force = nil, nil, true
        if type(api.command) == "function" then api.command("step", G.step) end      -- buildings_wip_step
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
        API = api or API
        pcall(undoAll)
        SET, allOff, API = {}, true, nil
        local m = Bridge.mods[PLUGIN_FEATURE]
        if type(m) == "table" and m.plugin == PLUGIN_FEATURE then
            if type(m.records) == "table" and type(m.records.flush) == "function" then pcall(m.records.flush) end
            Bridge.mods[PLUGIN_FEATURE] = nil
        end
    end,

    -- a save was loaded: the store holds that save's records now, and nothing seen in the game before counts any
    -- more. (No game call here: the next tick looks afresh.)
    reloaded = function(api)
        API = api or API
        Q.answers, Q.known, Q.live = nil, {}, {}
        Q.offDone, Q.stopDone, Q.held, Q.force = nil, nil, nil, true
    end,
}
