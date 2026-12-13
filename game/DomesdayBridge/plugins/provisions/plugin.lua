-- Provisions: a Domesday plugin (the user, 2026-12-12: "make it so that armies have to be fed...literally food carted
-- to them... this way if you dont have enough good to feed them, they would disband.. surely even if he could hire
-- all of them he couldnt feed them.. whereas mine are my own people"). This file is the PLAYER's own army; the other
-- lords' side (a lord's land feeds only so many men) is in the fair_fight plugin.
--
-- What the game does: nothing ties a squad in the field to food. ManorLords.hpp has no function or field for
-- rations of a squad; a lord can keep any number of men under arms for as long and as far from home as he likes.
-- CONFIRMED 2026-12-13 by a reading of the game's decompiled program (research\redundancy_audit_2026-12-13\
-- C_lords_and_war.md section 5; untested in play): there is NO army food in the program. Its words for hunger and
-- supply belong to villagers and to a settlement's supply warnings; the squad's morale has no food term (its terms:
-- rain, home ground, a perk, combat experience, not equipped for melee, corpses near, recent losses, the balance of
-- army strength, trees around) and nothing in the squad code reads a region's food. Two things to know beside it:
--   * the game's own lever for "an army in a bad way" is morale, with a list of named effects per squad that its
--     tooltip shows; the code offers no way to add a term from outside, so the malus here stays a stat write;
--   * GOING HOME (5 below): by the same reading the Disband skill (skill 0) on a squad of a HIRED COMPANY is routed
--     to the game's dismissal of the WHOLE company; on an own squad (militia, retinue) it is the plain disband. So a
--     starving squad of a company the player hired would send the whole company home, not that one squad.
--
-- What this does:
--   1. Only the player's RALLIED squads eat provisions (militia, retinue and companies the player hired alike; stood
--      down, people eat at home as the game has it). Once a game day each squad needs one unit of food for every
--      MEN_PER_FOOD men, and at least one. A day's rations are eaten whole or not at all.
--   2. AT HOME (the squad stands in a region the player owns): the day's rations are taken from that region's
--      stores, the most plentiful kind of food first (region:consumeGood, the companies' proven call). Nobody walks.
--      If the stores cannot cover the day, the squad eats from its pack if that can, else it goes hungry.
--   3. AWAY (any other region, or none): it eats from its PACK, kept in this plugin's records (they follow the save)
--      as units of food and shown as days. When a squad that was at home is first seen away, the pack is filled up
--      to PACK_DAYS of rations from the stores at home, as far as they reach. While away, when the pack holds fewer
--      days than RESUPPLY_AT (plus, with LEAD_BY_WALK, the days the walk from home takes) and no run is under way
--      for it, a SUPPLY RUN starts: free people of the home region (the companies' deliveries recipe: nobody armed,
--      nobody in a squad, nobody pulled out of work) walk to a granary, where RUN_DAYS of rations leave the stores
--      at the pick-up, and then to where the squad stands (read afresh at every look: they are sent after a squad
--      that moved, and stand still while it fights). Within reach of the squad the pack takes what they carried
--      and they are sent home. One run a squad, MAX_RUNS at once.
--      "Home" is the region of the player's where the squad was last seen standing; for a squad never seen at
--      home, its retinue's region, else the region the game names as its origin, else the player's most peopled.
--   4. HUNGER: a day without rations is a hungry day. After HUNGRY_DAYS of them in a row the squad's men fight worse
--      by HUNGRY_MALUS percent (attack, defence, block): retainers through Bridge.setStatMod (the core applies it),
--      every other soldier through Bridge.soldierMod when the fair_fight plugin offers it (else the malus does not
--      reach them: this file never writes a soldier's stats). One day of rations clears it.
--   5. GOING HOME: after STARVE_DAYS hungry days in a row the squad should stand down. The game call for that has
--      never been run (gameStandDown below), so it sits behind the step "stand_down" and the constant
--      STAND_DOWN_PROVEN: while that is false a starving squad only keeps its malus.
--   6. What the player sees: one quiet tooltip on the squad's own card of the game's army panel (the card's step
--      and the constant CARD_PROVEN). No popup, no letter, no message, no window.
--
-- A failed run and the rule for goods already picked up: they are never lost. While the squad is still in the
-- field they reach its pack at once (the recipe's own rule for a carrier given up while carrying: the walk is the
-- mod's, and its failing is not the player's fault); when the squad is gone, stood down or home again they go
-- back into a granary at once (addToInventory, the recipe's drop). What has not left the stores yet is not taken:
-- an empty-handed carrier given up is replaced (K.REPLACE times a run), then that part of the run is dropped.
--
-- The deliveries recipe is REUSED, not copied: plugins\companies\deliveries.lua is loaded here as a second, separate
-- copy of its table (loading it makes no game call) and only its game layer and its plain helpers are called
-- (real(): goTask, send, read, candidates, unit, stores, store, now; toward, split, K.LEAVE). Each of them takes
-- the world, the records and the session from its caller, so the companies plugin's records and settings are never
-- read or touched. The run's own steps (legs, stuck walkers, replacing, settling) are written here after the
-- recipe's stepCarrier, because a camp, a deal and a purse are welded into the recipe's own.
--
-- How: one look every 3 seconds. With no squad rallied and no run open it does nothing at all four looks out of
-- five, and at the fifth reads whether any squad of the player's is called to arms. Rations are reckoned at the
-- bus event day.begin (at most K.CATCH_UP_DAYS missed days are made up). Nothing is kept across looks but paths,
-- ids, names and numbers; every game object is looked up again and its class checked.
-- Reads, all of kinds proven on this build (named where they stand): PlayerSquadUIOrder, IsValidSquad, GetSquad and
-- a squad's fields (claims, domesday_watch, companies; WeightedCenter and originRegion as herds and stewardship read
-- them on herds); regions' ownerPawn, regionName, retinueSquadID, getNumTotalPopulation, getStockOfGood (companies,
-- events); buildings' Data.bType, ownerPawn, Region, K2_GetActorLocation (companies); widget children of the army
-- panel (GetChildrenCount, GetChildAt, IsVisible; MainUICPP_C.W_HUD_ArmyPanelV2 as companies' camp.lua).
-- Writes of proven kinds: consumeGood, addToInventory, unit:setTask(GoToLocation) (all through the recipe's ways),
-- Bridge.setStatMod for RETAINERS, SetToolTipText.
-- NEW for the mod or for these objects, each behind its own step of provisions_step and idle while LIVE_WRITES is
-- false: gameStandDown (a NEW KIND of call), a tooltip on an army unit card (cardSet), a GoToLocation to where a
-- squad stands (sendLeg), consumeGood for a squad's rations (takeFood), Bridge.soldierMod (fair_fight's).
-- NEVER used here: LoadAsset, hooks, timers, the cheat manager, popups, letters, the player's log, FStrings inside
-- list entries, anything that makes a soldier, a villager, a squad or a cart, a write of a soldier's stats.

-- ---------------------------------------------------------------- the switches at the top
local LIVE_WRITES = false        -- false: everything is read, reckoned and kept (packs, hunger, what a run would carry and
                                 -- when it would arrive), but nothing is taken from the stores, nobody is sent walking, no
                                 -- malus is registered and nothing is set on a widget. The steps of provisions_step still do
                                 -- their one thing. Records made while false are forgotten when it becomes true.
local STAND_DOWN_PROVEN = true   -- true once the step "stand_down" has passed in the live game: only then (and with
                                 -- LIVE_WRITES and the setting STAND_DOWN_WHEN_STARVING) does the day's reckoning send a
                                 -- starving squad home
local CARD_PROVEN = false        -- true once the step "card" has passed: only then (and with LIVE_WRITES) does the look
                                 -- keep the tooltips on the army panel's cards
local LEAD_BY_WALK = true        -- a run sets out early by the days its walk takes: it starts when the pack holds fewer
                                 -- days than RESUPPLY_AT plus the walk from the home granary to the squad (people walk
                                 -- about 76 m a game day). false: at RESUPPLY_AT alone, as first specified
local MAX_RUNS = 2               -- supply runs under way at once for the whole army
local IDS_PROVEN = false         -- true once the step "names" has been read in the live game: only then does the first
                                 -- look of a session compare the numbers below (27 goods, 4 buildings) with the rows of
                                 -- the game's two tables and switch off the one that is no longer what this file takes
                                 -- it for. Before setting it: where a row's name is not this file's word although the
                                 -- good is the right one, write the row's name into K.ROW_NAME (the names of the rows
                                 -- have never been read; knowledge/techniques/table-write-guarded-by-row-name-and-
                                 -- expected-value.md). While false the tables are read by the step alone: this plugin's
                                 -- look makes no table read of its own, and none is added to it unproven.

local K = {
    -- what people eat: the list of the companies, events and traders plugins (DT_Items numbers)
    EDIBLE = { 170, 172, 171, 279, 330, 331, 220, 221, 30, 32, 323, 320, 332, 333, 334, 335, 336, 337, 338, 339, 45, 46, 296, 141, 348, 324, 326 },
    GRANARY = { [80] = true, [68] = true },     -- building numbers of the granaries (companies, events)
    STOREHOUSE = { [72] = true, [99] = true },  -- and of the storehouses, which serve when a region has no granary
    PANTRY = 2,                 -- EStorageType::Pantry: where the item table keeps food
    ITEMS = "/Game/NotStronghold/Data/DT_Items.DT_Items",
    STATS = "/Game/NotStronghold/Data/buildingStats.buildingStats",
    GOTO = 17,                  -- ETaskType::GoToLocation
    MILITIA = 1, HIRED = 2, RETINUE = 3,        -- ESquadType
    ENGAGED = 1, FLEEING = 3,   -- ESquadControl
    DISBAND = 0,                -- ESkillType::Disband
    CATCH_UP_DAYS = 3,          -- missed days of rations made up at most (after a load, or a jump of the calendar)
    IDLE_SCAN = 5,              -- with nothing rallied and no run open, the squads are looked at every this many looks
    WALK_M_PER_DAY = 76,        -- how far a villager walks in a game day (measured 2026-12-05, research\hunger_quests.md)
    MAX_WALK_DAYS = 12,         -- a squad farther from the home granary than this many days' walk gets no run
    CENTER_SANE_M = 150,        -- the squad's WeightedCenter is believed while it lies this near to one of its living men
    CARRY_EACH = 20,            -- food one person carries (the recipe's CART_CARRY_EACH); a bigger load sends more people
    MAX_CARRIERS = 3,           -- at most this many people carry one run
    STAND_OFF_CM = 600,         -- carriers stop this far short of the squad's middle, on their own side
    REACH_M = 15,               -- this near to the squad's middle: arrived
    MOVED_M = 25,               -- the squad has moved this far from where the carrier was sent: he is sent after it ...
    AIM_GAP_S = 9,              -- ... at most this often
    STORE_NEAR_M = 8,           -- the recipe's arrival rules at a store
    STORE_EXTRA_M = 5,
    STORE_OUT_CM = 150,
    TOOK_NEAR = 2.5,            -- the game gave the carrier other work within this many times the nearness: arrived
    PROGRESS_M = 3,             -- a walker who has not come this much nearer ...
    STUCK_DAYS = 0.6,           -- ... in this many game days is sent again
    LEG_DAYS = 16,              -- one leg taking longer than this: the carrier is given up
    WAIT_DAYS = 3,              -- a part nobody is free to carry for this long is dropped (nothing had left the stores)
    RESEND_S = 10,              -- seconds between two orders to a carrier the game has given other work
    MAX_SENDS = 8,              -- orders per leg before the carrier is given up
    MAX_STUCK = 3,              -- orders again after standing still, before the carrier is given up
    REPLACE = 2,                -- carriers given up empty-handed who are replaced by another person, per run
    SCAN_GAP_S = 9,             -- seconds between two looks for a free person, and between two tries to start a run
    RETRY_GAP_S = 30,           -- seconds before a run that could not start (no food, too far, no granary) is tried again
    FAIL_GAP_S = 120,           -- seconds after a run that failed before the next one for the same squad may start
    GRANARY_GAP_S = 30,         -- seconds before a region's granary is looked for again
    MALUS_GAP_S = 30,           -- seconds before a hungry squad's men are gone through again (new men, men left out)
    TIP_REFRESH_S = 30,         -- a card's tooltip is set again after this long (the game may have rebuilt the card)
    MAX_CARDS = 40,
    MAX_FAILS = 5,              -- failures in a row of one kind before that part rests
    LOG_MAX = 30,
    SOURCE = "hungry",          -- this plugin's name in Bridge.setStatMod and Bridge.soldierMod
    KIND = { [1] = "militia", [2] = "hired company", [3] = "retinue" },
    WHY = { nofood = "no food left at home", far = "too far from home for a run", nogranary = "no finished granary at home",
        norecipe = "the carrying recipe (plugins/companies/deliveries.lua) could not be loaded", busy = "the other supply runs are under way",
        noplace = "the squad's place could not be read", nohome = "no region of yours to supply it from" },
    FOOD_NAME = { [170] = "Rye Bread", [172] = "Wheat Bread", [171] = "Berries", [279] = "Mushrooms", [330] = "Small Game", [331] = "Venison",
        [220] = "Eggs", [221] = "Milk", [30] = "Carp", [32] = "Eel", [323] = "Smoked Fish", [320] = "Sausages", [332] = "Mutton", [333] = "Chevon",
        [334] = "Pork", [335] = "Beef", [336] = "Chicken", [337] = "Carrots", [338] = "Cabbages", [339] = "Beetroots", [45] = "Pears",
        [46] = "Quinces", [296] = "Apples", [141] = "Honey", [348] = "Cheese", [326] = "Lebkuchen" },
    -- For the check of the numbers only (checkIds), never shown: what a row of the item table is expected to be called
    -- where FOOD_NAME has no word for it or (once read in play) another one, and the four buildings' rows. Guesses
    -- from the game's English texts until the step "names" has been read.
    ROW_NAME = { [324] = "Zwieback" },
    BUILDING_NAME = { [80] = "Granary", [68] = "Large Granary", [72] = "Storehouse", [99] = "Large Storehouse" },
}
-- The army panel (CXXHeaderDump\W_HUD_ArmyPanelV2.hpp, W_HUD_ArmyUnitGrid.hpp, W_HUD_ArmyUnitCardV2.hpp; ManorLords.hpp
-- UMLArmyUnitContainerWidget.Container and UMLArmyUnitWidget.squadID). The tooltip goes on the squad's card itself
-- (TARGET ""): the card is the outermost widget of everything on it, so the words show wherever the mouse rests on
-- the card unless a part of the card has a tooltip of its own, and no tooltip of the game's is replaced. The
-- alternative: a named part of the card, for example "StatOverlay", "StatusBorder" or "Overlay".
local CARD = {
    MAIN = "MainUICPP_C", PANEL_FIELD = "W_HUD_ArmyPanelV2", PANEL_CLASS = "W_HUD_ArmyPanelV2_C",
    GRID_FIELD = "W_HUD_ArmyUnitGrid", GRID_CLASS = "W_HUD_ArmyUnitGrid_C",
    BOX_FIELD = "Container", BOX_CLASS = "UniformGridPanel",
    CARD_CLASS = "W_HUD_ArmyUnitCardV2_C", ID_FIELD = "squadID",
    TARGET = "",
}

Bridge.G.provisions = Bridge.G.provisions or {}
local S = Bridge.G.provisions
S.fails = S.fails or {}           -- kind -> failures in a row
S.rest = S.rest or {}             -- kind -> why it rests for this run ("eat", "run", "malus", "card", "stand_down", "tick")
S.malus = S.malus or {}           -- a man's full name -> { squad, how = "retainer" | "soldier" | "none" }
S.malusSquads = S.malusSquads or {}   -- "s<id>" -> { squad, pct, retainers, soldiers, unreached, men, at, byStep }
S.card = S.card or {}             -- panelPath, boxPath, tips = { card path -> { text, at } }
S.card.tips = S.card.tips or {}
S.granary = S.granary or {}       -- region path -> { path, x, y, z } of a finished granary of the player's there
S.granaryAt = S.granaryAt or {}   -- region path -> when it was last looked for
S.vol = S.vol or {}               -- "s<id>" -> what is only for this session: walkM, walkDays, why, tryAt, homeFood
S.cartSession = S.cartSession or ("run" .. os.time())   -- carriers: changes whenever the records are put back after a load
S.off = S.off or { item = {}, kind = {} }   -- goods and building numbers switched off for this session: number -> why

local API = nil
local DOMAIN = "provisions"
local REGION, PAWN, UNIT, BUILDING = "/Script/ManorLords.Region", "/Script/ManorLords.PawnCPP", "/Script/ManorLords.SMUnit", "/Script/ManorLords.SMBuildingMaster"
local CART_FILE = Bridge.dir .. "plugins/companies/deliveries.lua"

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function num(v) return tonumber(v) or 0 end
local function int(v) return math.floor(num(v) + 0.5) end
local function dist(ax, ay, bx, by) return math.sqrt((num(ax) - num(bx)) ^ 2 + (num(ay) - num(by)) ^ 2) / 100 end   -- metres
local function setting(k, d) local v = API and API.settings and API.settings[k]; if v == nil then return d end return v end
local function T(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, DOMAIN); if ok and type(r) == "string" then return r end end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end
local function note(text)
    S.last = os.date("%H:%M:%S ") .. tostring(text)
    if API then API.log(text) end
end
-- a part that fails K.MAX_FAILS times in a row rests until the plugin starts again or the step "retry"
local function bump(kind, e)
    S.fails[kind] = (S.fails[kind] or 0) + 1
    S.error = os.date("%H:%M:%S ") .. kind .. ": " .. tostring(e)
    if S.fails[kind] >= K.MAX_FAILS and not S.rest[kind] then
        S.rest[kind] = tostring(e)
        note(kind .. " rests after " .. K.MAX_FAILS .. " failures in a row: " .. tostring(e))
    end
end
local function good(kind) S.fails[kind] = nil end
local function lookup(path)
    if type(path) ~= "string" then return nil end
    local ok, o = pcall(StaticFindObject, path)
    if ok and valid(o) then return o end
    return nil
end
local CLS = {}
local function isA(o, clsPath)
    if not valid(o) then return false end
    local c = CLS[clsPath]
    if not valid(c) then c = lookup(clsPath); CLS[clsPath] = c end
    if not c then return false end
    local ok, v = pcall(function() return o:IsA(c) end)
    return ok and v == true
end
local function addr(o) local ok, a = pcall(function() return o:GetAddress() end); return ok and tonumber(a) or nil end
-- an object's path (what lookup finds it by again) and its class's name, from its full name; nil when it has none
local function pathOf(o)
    local ok, full = pcall(function() return o:GetFullName() end)
    if not ok or type(full) ~= "string" then return nil, nil end
    return full:match("^%S+%s+(.+)$"), full:match("^(%S+)")
end
-- a field of a game object that holds another object: that object, or nil when it is empty or gone
local function part(o, name)
    local x = nil
    pcall(function() local v = o[name]; if valid(v) then x = v end end)
    return x
end
-- the settings as clean numbers
local function cfg()
    return {
        men = math.max(1, int(setting("MEN_PER_FOOD", 20))),
        pack = math.max(0, int(setting("PACK_DAYS", 8))),
        at = math.max(0, int(setting("RESUPPLY_AT", 2))),
        run = math.max(1, int(setting("RUN_DAYS", 8))),
        hungry = math.max(1, int(setting("HUNGRY_DAYS", 2))),
        malus = math.min(90, math.max(0, int(setting("HUNGRY_MALUS", 25)))),
        starve = math.max(1, int(setting("STARVE_DAYS", 5))),
        standDown = setting("STAND_DOWN_WHEN_STARVING", true) ~= false,
    }
end
-- units of food a squad of so many men eats in a day
local function rations(men, c)
    men = int(men)
    if men <= 0 then return 0 end
    return math.max(1, math.ceil(men / c.men))
end

-- ---------------------------------------------------------------- the deliveries recipe (loaded, never changed)
-- A copy of the table deliveries.lua returns, of this plugin's own: the companies plugin keeps another. E is what
-- the recipe's game layer asks of its caller here: the session name (S.cartSession), nothing else.
local Cart, CartG = nil, nil
local E = { S = S, CONFIG = {} }
local function cartLib()
    if Cart and CartG then return Cart, CartG end
    if S.cartError and os.time() - num(S.cartTriedAt) < 60 then return nil, nil end
    S.cartTriedAt = os.time()
    local text = Bridge.readFile and Bridge.readFile(CART_FILE) or nil
    if not text then S.cartError = "deliveries.lua is missing"; return nil, nil end
    local chunk, err = load(text, "=provisions_carrying", "t", _ENV)
    if not chunk then S.cartError = tostring(err); return nil, nil end
    local ok, lib = pcall(chunk)
    if not (ok and type(lib) == "table") then S.cartError = "deliveries.lua did not load: " .. tostring(lib); return nil, nil end
    if type(lib.real) ~= "function" or type(lib.toward) ~= "function" or type(lib.split) ~= "function" or type(lib.K) ~= "table" or type(lib.K.LEAVE) ~= "table" then
        S.cartError = "deliveries.lua is not the recipe this was written for (real, toward, split or K.LEAVE is missing)"
        return nil, nil
    end
    local okg, G = pcall(lib.real)
    if not (okg and type(G) == "table") then S.cartError = "deliveries.lua real(): " .. tostring(G); return nil, nil end
    for _, f in ipairs({ "now", "stores", "store", "candidates", "unit", "read", "send" }) do
        if type(G[f]) ~= "function" then S.cartError = "deliveries.lua has no " .. f; return nil, nil end
    end
    Cart, CartG, S.cartError = lib, G, nil
    return Cart, CartG
end

-- ---------------------------------------------------------------- reading the game (plain reads only)
local function player()
    local p = Bridge.playerPawn and Bridge.playerPawn(true)
    if valid(p) and isA(p, PAWN) then return p end
    return nil
end
-- the squad component, found again by its remembered path
local function squadComp()
    local sc = lookup(S.scPath)
    if sc then return sc end
    S.scPath = nil
    local ok, f = pcall(FindFirstOf, "SquadComponent")
    if ok and valid(f) then S.scPath = (pathOf(f)); return f end
    return nil
end
-- is a battle of the player's on? (the battle watch's own flag: plain Lua)
local function battleOn()
    local W = Bridge.G.watch
    return type(W) == "table" and type(W.battle) == "table" and W.battle.on == true
end
-- the numbers of the player's squads (domesday_watch's read)
local function squadIds(sc)
    local ids = {}
    pcall(function()
        local order = sc.PlayerSquadUIOrder
        for i = 1, #order do
            local h, v = order[i], nil
            pcall(function() v = tonumber(h.Value) end)
            if not v then pcall(function() v = tonumber(h:get().Value) end) end
            if v and v > 0 then ids[#ids + 1] = math.floor(v) end
        end
    end)
    return ids
end
-- Is this squad called to arms? (2026-12-13, measured live: the player's rallied retinue read rallied = false with
-- rallyingStatus = 2. ERallyingStatus: 0 Disbanded, 1 Rallying, 2 Rallied. The status is the truth; the flag is kept
-- as a second witness.)
local function calledUp(q)
    local st = nil
    pcall(function() st = tonumber(q.rallyingStatus) end)
    if st ~= nil then return st == 2 end
    return q.rallied == true
end
-- the cheap look: is any squad of the player's called to arms?
local function anyRallied(pl, sc)
    local mine, found = addr(pl), false
    for _, id in ipairs(squadIds(sc)) do
        if not found then
            pcall(function()
                if sc:IsValidSquad({ Value = id }) ~= true then return end
                local q = sc:GetSquad({ Value = id })
                if not calledUp(q) then return end
                local own = q.ownerPawn
                if valid(own) and addr(own) ~= mine then return end
                found = true
            end)
        end
    end
    return found
end
-- the player's regions, the most peopled first: { obj (this call only), addr, path, name, people, retinue (squad number) }
local function myRegions(mine)
    local out = {}
    local ok, all = pcall(FindAllOf, "BP_Region_C")
    if not ok or type(all) ~= "table" then return out end
    for _, r in ipairs(all) do
        if isA(r, REGION) then
            pcall(function()
                local own = r.ownerPawn
                if not (valid(own) and addr(own) == mine) then return end
                local e = { obj = r, addr = addr(r), path = (pathOf(r)), name = "?", people = 0, retinue = 0 }
                pcall(function() e.name = r.regionName:ToString() end)
                pcall(function() e.retinue = int(r.retinueSquadID.Value) end)
                pcall(function() e.people = int(r:getNumTotalPopulation()) end)
                if e.path and e.addr then out[#out + 1] = e end
            end)
        end
    end
    table.sort(out, function(a, b) if a.people ~= b.people then return a.people > b.people end return tostring(a.path) < tostring(b.path) end)
    return out
end
-- every squad of the player's as plain values. Not rallied: { id, rallied = false }. Rallied: also men (alive), kind,
-- company, mark (the check that it is still the same squad), engaged, control, owned (it stands in a region of the
-- player's), regionPath, regionName, originAddr, x, y, z (cm; where it stands).
local function readSquads(ctx)
    local out, sc = {}, ctx.sc
    for _, id in ipairs(squadIds(sc)) do
        pcall(function()
            if sc:IsValidSquad({ Value = id }) ~= true then return end
            local q = sc:GetSquad({ Value = id })
            local own = q.ownerPawn
            if valid(own) and addr(own) ~= ctx.mine then return end
            local e = { id = id, rallied = calledUp(q) }
            out[#out + 1] = e
            if not e.rallied then return end
            e.kind, e.company = int(q.squadType), int(q.companyID)
            e.mark = e.kind .. ":" .. e.company
            e.engaged = q.isEngaged == true
            e.control = int(q.Control)
            -- the living men, and where the first of them stands
            local men, arr = 0, q.unitArr
            local fx, fy, fz = nil, nil, nil
            for j = 1, #arr do
                local u = arr[j]:get()
                if valid(u) and u.dead ~= true then
                    men = men + 1
                    if not fx and isA(u, UNIT) then pcall(function() local p = u.realPos; fx, fy, fz = num(p.X), num(p.Y), num(p.Z) end) end
                end
            end
            e.men = men
            -- where the squad stands: its own middle while that lies near one of its men, else that man
            local wx, wy = nil, nil
            pcall(function() local wc = q.WeightedCenter; wx, wy = num(wc.X), num(wc.Y) end)
            if wx and fx and dist(wx, wy, fx, fy) <= K.CENTER_SANE_M then e.x, e.y = wx, wy
            elseif fx then e.x, e.y = fx, fy end
            e.z = fz or 0
            e.owned = false
            local r = q.currentRegion
            if isA(r, REGION) then
                local m = ctx.byAddr[addr(r) or 0]
                if m then e.owned, e.regionPath, e.regionName = true, m.path, m.name
                else
                    e.regionPath = (pathOf(r))
                    pcall(function() e.regionName = r.regionName:ToString() end)
                end
            end
            pcall(function() local o = q.originRegion; if isA(o, REGION) then e.originAddr = addr(o) end end)
        end)
    end
    return out
end
-- everything one look needs, read once: the player, the regions, the squads. Objects in it are for this call only.
local function context(pl, sc, day)
    local ctx = { pl = pl, sc = sc, mine = addr(pl), cfg = cfg(), day = day }
    if not ctx.day then
        local cal = API and API.view.calendar() or nil
        if not cal then return nil end
        ctx.day = int(cal.daysTotal)
    end
    pcall(function() ctx.meName = pl:GetFullName() end)
    ctx.regions = myRegions(ctx.mine)
    ctx.byPath, ctx.byAddr, ctx.retinue = {}, {}, {}
    for _, r in ipairs(ctx.regions) do
        ctx.byPath[r.path] = r
        ctx.byAddr[r.addr] = r
        if r.retinue > 0 then ctx.retinue[r.retinue] = r end
    end
    ctx.squads = readSquads(ctx)
    ctx.byId, ctx.inField, ctx.rallied = {}, {}, 0
    for _, sq in ipairs(ctx.squads) do
        ctx.byId[sq.id] = sq
        if sq.rallied and num(sq.men) > 0 then
            ctx.rallied = ctx.rallied + 1
            if not sq.owned then ctx.inField[sq.id] = sq end
        end
    end
    return ctx
end
-- what a region holds of one good (the game's own getter; companies' and events' read)
local function stockOf(region, item)
    local ok, n = pcall(function() return tonumber(region:getStockOfGood(item, false, false)) end)
    return (ok and n and n > 0) and math.floor(n) or 0
end
-- a region's food by kind, the most plentiful first: { { item, n } }, and the total
local function foodIn(region)
    local kinds, total = {}, 0
    for _, i in ipairs(K.EDIBLE) do
        local n = S.off.item[i] and 0 or stockOf(region, i)       -- (a good switched off by the check of the numbers)
        if n > 0 then kinds[#kinds + 1] = { item = i, n = n }; total = total + n end
    end
    table.sort(kinds, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.item < b.item end)
    return kinds, total
end
-- Is a standing building of one of our numbers still the kind of store this file takes it for? Its own three limits
-- say (plain field reads on a building the look already holds; knowledge/game/storage-rows-of-the-building-table.md,
-- from the header, never read in play): a granary has room for food (storageLimitPantry), a storehouse for other
-- goods (storageLimitGeneric). Only a clear answer counts: the limit that should be there reads 0 while another one
-- is above 0, so the building is a store of another kind (a game update moved the numbers). Limits that all read 0,
-- or cannot be read, say nothing, and the building serves as before. A number found wrong is switched off for the
-- session with one line in the log.
local function storeKindOk(b, kind, isGranary)
    if S.off.kind[kind] then return false end
    local ok, pantry, generic, large = pcall(function() return tonumber(b.storageLimitPantry), tonumber(b.storageLimitGeneric), tonumber(b.storageLimitLarge) end)
    if not ok or not pantry or not generic then return true end
    local own, other = isGranary and pantry or generic, math.max(isGranary and generic or pantry, large or 0)
    if own > 0 or other <= 0 then return true end
    S.off.kind[kind] = "a building of this number has no room for " .. (isGranary and "food" or "common goods") .. " (limits: pantry " .. pantry .. ", generic " .. generic .. ", large " .. tostring(large) .. ")"
    note("building number " .. kind .. " is not the " .. (isGranary and "granary" or "storehouse") .. " this plugin takes it for: " .. S.off.kind[kind] .. ". It is left out until the game is started again")
    return false
end
-- how much more food a store has room for, by its own two numbers (plain field reads); nil when they do not say
-- (no limit read, or none above 0: a storehouse has no pantry limit)
local function pantryRoom(store)
    local ok, lim, held = pcall(function() return tonumber(store.storageLimitPantry), tonumber(store.numStoredPantry) end)
    if not ok or not lim or not held or lim <= 0 or held < 0 then return nil end
    return math.max(0, math.floor(lim - held))
end
-- a finished granary of the player's in the region (object of this call only) and its place; nil when there is none.
-- Found by one pass over the buildings (companies' storeFor), then remembered by its path.
local function granary(reg, ctx)
    local g = S.granary[reg.path]
    if g then
        local b = lookup(g.path)
        if b and isA(b, BUILDING) and not (g.kind and S.off.kind[g.kind]) then return b, g end
        S.granary[reg.path] = nil
    end
    if os.time() - num(S.granaryAt[reg.path]) < K.GRANARY_GAP_S then return nil, nil end
    S.granaryAt[reg.path] = os.time()
    local ok, all = pcall(FindAllOf, "SMBuildingMaster")
    if not ok or type(all) ~= "table" then return nil, nil end
    -- (2026-12-12: a region without a granary gave no rations at all. A storehouse, bType 72 / 99, the other kind of
    -- store the companies plugin's storeFor takes goods at, now serves when there is no granary.)
    local found, info, second, secondInfo = nil, nil, nil, nil
    for _, b in ipairs(all) do
        if not found and isA(b, BUILDING) then
            pcall(function()
                local kind = int(b.Data.bType)
                local isGranary = K.GRANARY[kind] == true
                if not isGranary and not K.STOREHOUSE[kind] then return end
                if S.off.kind[kind] then return end
                if not isGranary and second then return end
                local own = b.ownerPawn
                if not (valid(own) and addr(own) == ctx.mine) then return end
                if b.Data.constructed == false then return end
                local r = b.Region
                if not (valid(r) and addr(r) == reg.addr) then return end
                if not storeKindOk(b, kind, isGranary) then return end
                local l = b:K2_GetActorLocation()
                local e = { path = (pathOf(b)), x = num(l.X), y = num(l.Y), z = num(l.Z), storehouse = (not isGranary) or nil, kind = kind }
                if not e.path then return end
                if isGranary then found, info = b, e else second, secondInfo = b, e end
            end)
        end
    end
    if not found then found, info = second, secondInfo end
    if found then S.granary[reg.path] = info; return found, info end
    return nil, nil
end
-- n units of food out of a region's stores, the kinds in the order given (the most plentiful first). The proven
-- call, region:consumeGood(item, n, store, false, true, false); it says nothing back, so the stock is read before
-- and after. Returns what was taken, { ["item"] = n }, and the error if the call threw.
local function takeFood(region, store, n, kinds)
    local left, took, threw = math.floor(num(n)), {}, nil
    for _, f in ipairs(kinds) do
        if left <= 0 or threw then break end
        local want = math.min(left, f.n)
        if want > 0 then
            local before = stockOf(region, f.item)
            local ok, e = pcall(function() region:consumeGood(f.item, want, store, false, true, false) end)
            if not ok then threw = tostring(e) end
            local got = math.max(0, math.min(want, before - stockOf(region, f.item)))
            if got > 0 then
                local key = tostring(f.item)
                took[key] = (took[key] or 0) + got
                left = left - got
                f.n = f.n - got
            end
        end
    end
    return math.floor(num(n)) - left, took, threw
end
local function tookWords(took)
    local bits = {}
    for id, n in pairs(took or {}) do bits[#bits + 1] = (K.FOOD_NAME[tonumber(id) or 0] or ("item " .. tostring(id))) .. " " .. tostring(n) end
    table.sort(bits)
    return table.concat(bits, ", ")
end

-- ---------------------------------------------------------------- the records (per map, in the plugin's store)
-- L = { live, day (the last day reckoned), squads = { ["s<id>"] = rec }, runs = { run ... }, totals = { ... }, log = { ... } }
-- rec = { id, mark, men, food (units in the pack), hungry (days in a row), weak, starving, away, leftDay, home (a
--         region's path), homeName, last ("stores" | "pack" | "hungry"), sentHome }
local function data()
    local d = API.store.get()
    d.v = d.v or 1
    if type(d.levels) ~= "table" then d.levels = {} end
    local name = (Bridge.levelName and Bridge.levelName()) or "?"
    if type(d.levels[name]) ~= "table" then d.levels[name] = {} end
    local L = d.levels[name]
    if type(L.squads) ~= "table" then L.squads = {} end
    if type(L.runs) ~= "table" then L.runs = {} end
    if type(L.totals) ~= "table" then L.totals = {} end
    if type(L.log) ~= "table" then L.log = {} end
    return L
end
local function tally(L, key, n) L.totals[key] = num(L.totals[key]) + num(n) end
local function logLine(L, day, text)
    L.log[#L.log + 1] = "day " .. tostring(day) .. ": " .. tostring(text)
    while #L.log > K.LOG_MAX do table.remove(L.log, 1) end
    S.dirty = true
end
-- Records made while nothing was written to the game were only reckoned: when LIVE_WRITES becomes true they are
-- forgotten (packs nobody packed, hunger nobody felt, runs nobody walked). The other way round they are kept.
local function syncLive(L)
    if L.live == LIVE_WRITES then return end
    if L.live == false and LIVE_WRITES then
        L.squads, L.totals, L.day = {}, {}, nil
        for i = #L.runs, 1, -1 do if type(L.runs[i]) ~= "table" or L.runs[i].dry then table.remove(L.runs, i) end end
        logLine(L, "?", "writes to the game switched on: what was only reckoned before was forgotten")
    end
    L.live = LIVE_WRITES
    S.dirty = true
end
local function recOf(L, sq)
    local key = "s" .. sq.id
    local r = L.squads[key]
    if type(r) ~= "table" or r.mark ~= sq.mark then
        r = { id = sq.id, mark = sq.mark, food = 0, hungry = 0 }
        L.squads[key] = r
        S.dirty = true
    end
    return r
end
local function vol(id)
    local key = "s" .. tostring(id)
    local v = S.vol[key]
    if not v then v = {}; S.vol[key] = v end
    return v
end

-- ---------------------------------------------------------------- the rules
-- the home of a squad never seen standing in a region of the player's
local function homeGuess(sq, ctx)
    return ctx.retinue[sq.id] or (sq.originAddr and ctx.byAddr[sq.originAddr]) or ctx.regions[1]
end
-- the regions a squad may be supplied from: its home, then the player's most peopled region
local function supplyRegions(rec, ctx)
    local out = {}
    local home = rec.home and ctx.byPath[rec.home] or nil
    if home then out[1] = home end
    local main = ctx.regions[1]
    if main and main ~= home then out[#out + 1] = main end
    return out
end
-- The squad leaves home: its pack is filled up to PACK_DAYS of rations, as far as the stores reach.
local function fillPack(L, sq, rec, ctx)
    local need = rations(sq.men, ctx.cfg)
    local want = ctx.cfg.pack * need - int(rec.food)
    if need <= 0 or want <= 0 then return 0 end
    local got, from = 0, nil
    for _, reg in ipairs(supplyRegions(rec, ctx)) do
        if got <= 0 then
            local kinds, total = foodIn(reg.obj)
            local n = math.min(want, total)
            if n > 0 then
                if not LIVE_WRITES then got, from = n, reg.name                    -- reckoned only
                elseif not S.rest.eat then
                    local store = granary(reg, ctx)
                    if store then
                        note("squad " .. sq.id .. " packs " .. n .. " food at " .. tostring(reg.name) .. ": region:consumeGood(item, n, granary, false, true, false)")
                        local took, _, threw = takeFood(reg.obj, store, n, kinds)
                        if threw then bump("eat", threw) else good("eat") end
                        got, from = took, reg.name
                    end
                end
            end
        end
    end
    if got > 0 then
        rec.food = int(rec.food) + got
        tally(L, "packed", got)
        logLine(L, ctx.day, "squad " .. sq.id .. " (" .. sq.men .. " men) left home with " .. got .. " food in the pack, from " .. tostring(from) .. (LIVE_WRITES and "" or " (reckoned only)"))
    else
        logLine(L, ctx.day, "squad " .. sq.id .. " (" .. sq.men .. " men) left home with nothing new in the pack (no food at home, or no granary to take it from)")
    end
    return got
end
-- Where a rallied squad stands now: at home (its home is remembered) or away (the pack is filled when it leaves).
local function place(L, sq, rec, ctx)
    rec.men = sq.men
    local V = vol(sq.id)
    if sq.owned then
        if rec.away then rec.away = nil; S.dirty = true end
        if sq.regionPath and rec.home ~= sq.regionPath then rec.home, rec.homeName = sq.regionPath, sq.regionName; S.dirty = true end
        V.walkM, V.walkDays, V.why = nil, nil, nil
        return
    end
    if not (rec.home and ctx.byPath[rec.home]) then
        local h = homeGuess(sq, ctx)
        if h and rec.home ~= h.path then rec.home, rec.homeName = h.path, h.name; S.dirty = true end
    end
    if not rec.away then
        rec.away, rec.leftDay = true, ctx.day
        S.dirty = true
        local ok, e = pcall(fillPack, L, sq, rec, ctx)
        if not ok then bump("eat", e) end
    end
    -- how long the walk from the home granary is (for the run's early start and for the account)
    V.walkM, V.walkDays = nil, nil
    local home = rec.home and ctx.byPath[rec.home] or nil
    if home and sq.x then
        local _, g = granary(home, ctx)
        if g then V.walkM = dist(g.x, g.y, sq.x, sq.y); V.walkDays = V.walkM / K.WALK_M_PER_DAY end
    end
end
-- One day's rations for one squad: whole or not at all.
local function eatDay(L, sq, rec, ctx)
    local need = rations(sq.men, ctx.cfg)
    if need <= 0 then return end
    local fed, how = false, nil
    if sq.owned then
        local reg = sq.regionPath and ctx.byPath[sq.regionPath] or nil
        if reg then
            local kinds, total = foodIn(reg.obj)
            vol(sq.id).homeFood = total
            if total >= need then
                if not LIVE_WRITES then fed, how = true, "stores"                  -- reckoned only
                elseif not S.rest.eat then
                    local store = granary(reg, ctx)
                    if store then
                        local took, _, threw = takeFood(reg.obj, store, need, kinds)
                        if threw then bump("eat", threw) else good("eat") end
                        if took >= need then fed, how = true, "stores"
                        elseif took > 0 then rec.food = int(rec.food) + took end   -- a short take is kept in the pack, not lost
                    else
                        -- no granary and no storehouse in the region yet (an early village): the food is in the
                        -- people's own keeping and the men eat at home as the game has it; nothing is taken
                        fed, how = true, "home"
                    end
                end
            end
        end
        if fed then tally(L, "eatenAtHome", need) end
    end
    if not fed and int(rec.food) >= need then
        rec.food = int(rec.food) - need
        fed, how = true, "pack"
        tally(L, "eatenFromPacks", need)
    end
    if fed then
        if int(rec.hungry) > 0 then logLine(L, ctx.day, "squad " .. sq.id .. " ate again after " .. int(rec.hungry) .. " hungry days") end
        rec.hungry, rec.starving = 0, nil
    else
        rec.hungry = int(rec.hungry) + 1
        tally(L, "hungryDays", 1)
        if rec.hungry == 1 or rec.hungry == ctx.cfg.hungry or rec.hungry == ctx.cfg.starve then
            logLine(L, ctx.day, "squad " .. sq.id .. " (" .. sq.men .. " men) went without rations: hungry day " .. rec.hungry .. (sq.owned and " at home" or " in the field"))
        end
    end
    rec.last = how or "hungry"
    S.dirty = true
end

-- ---------------------------------------------------------------- hunger: the men fight worse
local function unitByKey(key)
    local u = lookup(type(key) == "string" and key:match("^%S+%s+(.+)$") or nil)
    if u and isA(u, UNIT) then return u end
    return nil
end
-- One man's malus off. A retainer's entry is also taken out of the core's list by its key (plain Lua, no game call:
-- Bridge.setStatMod itself returns early for a man who is dead or gone, and his name may be given to another).
local function malusOff(key, m)
    pcall(function()
        local t = Bridge.G.statMods and Bridge.G.statMods[key]
        if type(t) == "table" then t[K.SOURCE] = nil end
    end)
    local u = unitByKey(key)
    if not u then return end
    if m.how == "retainer" then
        if type(Bridge.setStatMod) == "function" then pcall(Bridge.setStatMod, u, K.SOURCE, nil) end
    elseif m.how == "soldier" then
        if type(Bridge.soldierMod) == "function" then pcall(Bridge.soldierMod, u, K.SOURCE, nil) end
    end
end
local function malusClearSquad(id)
    for key, m in pairs(S.malus) do
        if m.squad == id then malusOff(key, m); S.malus[key] = nil end
    end
    S.malusSquads["s" .. tostring(id)] = nil
end
local function malusClearAll()
    for key, m in pairs(S.malus) do malusOff(key, m) end
    S.malus, S.malusSquads = {}, {}
    pcall(function()
        for _, t in pairs(Bridge.G.statMods or {}) do if type(t) == "table" then t[K.SOURCE] = nil end end
    end)
end
-- The malus registered on every living man of one squad: a retainer through Bridge.setStatMod, any other soldier
-- through Bridge.soldierMod if the fair_fight plugin offers it. Never a write of a stat here.
local function malusOn(ctx, sq, pct, byStep)
    local key = "s" .. sq.id
    local M = S.malusSquads[key]
    if not M then M = { squad = sq.id }; S.malusSquads[key] = M end
    if byStep then M.byStep = true end
    local retinue = ctx.retinue[sq.id] ~= nil or sq.kind == K.RETINUE
    local hasSoldier, hasRetainer = type(Bridge.soldierMod) == "function", type(Bridge.setStatMod) == "function"
    local f = -pct / 100
    local r, s, un = 0, 0, 0
    pcall(function()
        local q = ctx.sc:GetSquad({ Value = sq.id })
        local arr = q.unitArr
        for j = 1, #arr do
            local u = arr[j]:get()
            if isA(u, UNIT) and u.dead ~= true then
                local k = u:GetFullName()
                -- registered anew at every pass (it only sets a table under this plugin's source name): so a man
                -- refused before, or forgotten by a restart of the fair_fight plugin, is reached again
                if retinue and hasRetainer then
                    Bridge.setStatMod(u, K.SOURCE, { att = f, def = f, block = f })
                    S.malus[k] = { squad = sq.id, how = "retainer" }
                    r = r + 1
                elseif not retinue and hasSoldier then
                    local ok, took = pcall(Bridge.soldierMod, u, K.SOURCE, { att = f, def = f, block = f })
                    if ok and took == true then
                        S.malus[k] = { squad = sq.id, how = "soldier" }
                        s = s + 1
                    else
                        S.malus[k] = { squad = sq.id, how = "none" }
                        un = un + 1
                    end
                else
                    S.malus[k] = { squad = sq.id, how = "none" }
                    un = un + 1
                end
            end
        end
    end)
    M.pct, M.retainers, M.soldiers, M.unreached, M.men, M.at = pct, r, s, un, sq.men, os.time()
    return M
end
-- every look while a squad is rallied: who is weak with hunger, and the malus on or off accordingly
local function malusUpkeep(L, ctx)
    local pct, after = ctx.cfg.malus, ctx.cfg.hungry
    for _, sq in ipairs(ctx.squads) do
        local key = "s" .. sq.id
        local rec, M = L.squads[key], S.malusSquads[key]
        local weak = sq.rallied and num(sq.men) > 0 and rec ~= nil and rec.mark == sq.mark and int(rec.hungry) >= after
        if rec and (rec.weak == true) ~= weak then rec.weak = weak or nil; S.dirty = true end
        if weak and pct > 0 and LIVE_WRITES and not S.rest.malus then
            if not M or M.men ~= sq.men or M.pct ~= pct or os.time() - num(M.at) >= K.MALUS_GAP_S then
                local ok, e = pcall(malusOn, ctx, sq, pct, false)
                if ok then good("malus") else bump("malus", e) end
            end
        elseif M and not (M.byStep and sq.rallied) then      -- the step's own malus stays while the squad is rallied
            malusClearSquad(sq.id)
        end
    end
    for _, M in pairs(S.malusSquads) do
        if not ctx.byId[M.squad] then malusClearSquad(M.squad) end
    end
end

-- ---------------------------------------------------------------- going home (a NEW KIND of game call: never run)
-- a squad's flags now, plain values; nil when there is no such squad
local function squadFlags(ctx, id)
    local out = nil
    pcall(function()
        local sc = ctx.sc
        if sc:IsValidSquad({ Value = id }) ~= true then return end
        local q = sc:GetSquad({ Value = id })
        local own = q.ownerPawn
        local o = { rallied = calledUp(q), engaged = q.isEngaged == true, control = int(q.Control), kind = int(q.squadType), men = 0 }
        -- a read new for the mod (FSquad.rallyingStatus: 0 disbanded, 1 rallying, 2 rallied), only ever made by the step
        -- "stand_down" and the call behind it; on its own, so that its failing does not hide the squad
        pcall(function() o.rallyingStatus = int(q.rallyingStatus) end)
        o.yours = not (valid(own) and addr(own) ~= ctx.mine)
        local arr = q.unitArr
        for j = 1, #arr do local u = arr[j]:get(); if valid(u) and u.dead ~= true then o.men = o.men + 1 end end
        out = o
    end)
    return out
end
-- why a squad must not be stood down now; nil when it may be
local function standDownRefusal(f)
    if not f then return "there is no such squad" end
    if not f.yours then return "it is not your squad" end
    if not f.rallied then return "it is not rallied" end
    if f.engaged or f.control == K.ENGAGED then return "it is engaged in a fight" end
    if f.control == K.FLEEING then return "it is fleeing" end
    if battleOn() then return "a battle of yours is on" end
    return nil
end
-- (2026-12-13, read from the game's code, untested in play: for a squad whose companyID is in the game's list of
-- hired companies this skill dismisses the WHOLE company; for an own squad it is the plain disband.)
-- NEW KIND: USquadComponent:SetSkillActive(FSquadHandle squadID, ESkillType Skill, bool bActive,
-- bool bSkipAvailabilityCheck) with Skill = Disband (0), bActive = true and bSkipAvailabilityCheck = false: the skill
-- behind the army panel's own Disband button (W_HUD_ArmyCommandList.Skill_Disband, a W_HUD_ArmySkillButtonV2 with a
-- SkillType), for one squad by its number, with the game's own check of whether that squad may disband now left on.
-- Never called on a squad that is engaged or fleeing, nor while a battle of the player's is on.
local function gameStandDown(ctx, id)
    local what = { call = "SquadComponent:SetSkillActive({ Value = " .. tostring(id) .. " }, 0 (Disband), true, false)" }
    what.before = squadFlags(ctx, id)
    local no = standDownRefusal(what.before)
    if no then what.refused = no; return false, what end
    note("calling " .. what.call)
    local ok, e = pcall(function() ctx.sc:SetSkillActive({ Value = id }, K.DISBAND, true, false) end)
    if not ok then what.error = tostring(e) end
    what.after = squadFlags(ctx, id)
    what.stoodDown = what.after == nil or what.after.rallied == false or what.after.rallyingStatus == 0
    note("SetSkillActive(Disband) " .. (ok and "returned" or ("failed: " .. tostring(e))) .. "; squad " .. tostring(id) .. " is " ..
        (what.stoodDown and "no longer rallied" or "still rallied right after the call (the game stands it down within about 5 s)"))
    return ok, what
end

-- ---------------------------------------------------------------- the day's reckoning (the bus event day.begin)
local function reckon(cal)
    if setting("ENABLED", true) == false or S.rest.tick then return end
    local today = type(cal) == "table" and tonumber(cal.daysTotal) or nil
    if not today then return end
    today = math.floor(today)
    local pl = player()
    if not pl then return end
    local sc = squadComp()
    if not sc then return end
    local L = data()
    syncLive(L)
    if not anyRallied(pl, sc) then return end       -- nobody to feed
    local ctx = context(pl, sc, today)
    if not ctx then return end
    L.day = today
    for _, sq in ipairs(ctx.squads) do
        if sq.rallied and num(sq.men) > 0 then
            local rec = recOf(L, sq)
            place(L, sq, rec, ctx)
            -- the days since this squad's rations were last reckoned: 1 as a rule; more after a load or a jump of
            -- the calendar (made up to K.CATCH_UP_DAYS); none when the day was reckoned already, or lies before it
            local last = tonumber(rec.day)
            local n = last and (today - last) or 1
            rec.day = today
            S.dirty = true
            if n > K.CATCH_UP_DAYS then n = K.CATCH_UP_DAYS end
            for _ = 1, n do eatDay(L, sq, rec, ctx) end
            if int(rec.hungry) >= ctx.cfg.starve then
                rec.starving = true
                if LIVE_WRITES and STAND_DOWN_PROVEN and ctx.cfg.standDown and not S.rest.stand_down and rec.sentHome ~= today then
                    rec.sentHome = today
                    local ok, what = gameStandDown(ctx, sq.id)
                    if ok then good("stand_down") elseif not what.refused then bump("stand_down", what.error or "the call failed") end
                    logLine(L, today, "squad " .. sq.id .. " starved for " .. int(rec.hungry) .. " days: " ..
                        (what.refused and ("not sent home yet (" .. what.refused .. ")") or (what.error and ("the call to send it home failed: " .. what.error))
                            or "sent home" .. (what.stoodDown and "" or " (the game stands a squad down a few seconds after the call: measured 2026-12-13)")))
                end
            end
        end
    end
    -- records of squads that are no more
    for key, rec in pairs(L.squads) do
        if type(rec) ~= "table" or not ctx.byId[rec.id] then L.squads[key] = nil; S.vol[key] = nil; S.dirty = true end
    end
    S.active = true
    if S.dirty then S.dirty = false; API.store.save() end
end

-- ---------------------------------------------------------------- supply runs
-- run = { id, squad, mark, food (asked for), day, home (region path), homeName, store (the granary's path), sx, sy,
--   sz, sr (its place and reach), carriers = { c ... }, replaced, taken, delivered, returned, lostFood, notes,
--   byStep, test (a run to a squad standing at home: the step's), dry + eta (reckoned only), finished, failed, errors }
-- c = { leg = "wait" | "fetch" | "out" | "done" | "lost", want (to fetch), hold (carried now), took = { ["item"] = n },
--   name, fam, key, session (the recipe's way of finding the person again), tx, ty, tz (where sent), qx, qy (where
--   the squad stood then), legSince, prog, progD, best, sends, stuck, at, aimAt, held, since, why }
local function runOf(L, id)
    for _, run in ipairs(L.runs) do if type(run) == "table" and run.squad == id and not run.finished then return run end end
    return nil
end
local function runWalking(run)
    for _, c in ipairs(run.carriers or {}) do if c.leg == "fetch" or c.leg == "out" then return true end end
    return false
end
local function runNote(run, text)
    run.notes = type(run.notes) == "table" and run.notes or {}
    run.notes[#run.notes + 1] = text
    while #run.notes > 6 do table.remove(run.notes, 1) end
    S.dirty = true
end
local function runLine(run)
    local names = {}
    for _, c in ipairs(run.carriers or {}) do
        if c.name then names[#names + 1] = tostring(c.name) .. " (" .. tostring(c.leg) .. (c.why and (": " .. tostring(c.why)) or "") .. ")" end
    end
    return "squad " .. tostring(run.squad) .. ": a supply run from " .. tostring(run.homeName) .. " for " .. num(run.food) .. " food" ..
        (run.dry and " (reckoned only)" or "") .. ": " .. num(run.taken) .. " left the stores, " .. num(run.delivered) .. " reached the pack" ..
        (num(run.returned) > 0 and (", " .. num(run.returned) .. " went back into the stores") or "") ..
        (num(run.lostFood) > 0 and (", " .. num(run.lostFood) .. " were lost") or "") ..
        (#names > 0 and ("; " .. table.concat(names, ", ")) or "") ..
        ((type(run.notes) == "table" and #run.notes > 0) and (" [" .. table.concat(run.notes, "; ") .. "]") or "")
end
-- the squad a run is for, while it is still in the field (rallied, men alive, the same squad; away, or for the
-- step's test run wherever it stands)
local function fieldSquad(run, ctx)
    local sq = run.test and ctx.byId[run.squad] or ctx.inField[run.squad]
    if sq and sq.rallied and num(sq.men) > 0 and sq.mark == run.mark then return sq end
    return nil
end
-- the world the recipe's game layer wants: the home region, the player's name, the day
local function worldOf(run, ctx)
    local home = run.home and ctx.byPath[run.home] or nil
    if not home then return nil, nil end
    return { region = home.obj, meName = ctx.meName, day = ctx.day }, home
end
-- one order: unit:setTask(GoToLocation), the recipe's send (events' and deliveries' proven call)
local function order(c, u, why)
    c.sends = num(c.sends) + 1
    c.at = os.time()
    if why then note("setTask(GoToLocation " .. tostring(c.tx) .. ", " .. tostring(c.ty) .. ") for " .. why) end
    local ok = CartG.send(E, u, c.tx, c.ty, c.tz, nil)
    return ok == true
end
-- start a leg: to the granary's door side ("fetch"), or to a point short of where the squad stands now ("out")
local function sendLeg(run, c, u, leg, now, sq)
    local p = CartG.read(E, u)
    if not p then return false end
    local x, y, z
    if leg == "out" then
        if not (sq and sq.x) then return false end
        x, y = Cart.toward(sq.x, sq.y, p.x, p.y, K.STAND_OFF_CM)
        z = num(sq.z)
        c.qx, c.qy, c.aimAt = math.floor(sq.x), math.floor(sq.y), os.time()
    else
        x, y = Cart.toward(run.sx, run.sy, p.x, p.y, num(run.sr) + K.STORE_OUT_CM)
        z = num(run.sz)
    end
    if c.leg ~= leg then S.dirty = true end     -- a new leg is kept at once; a new aim on the same leg with the next change
    c.leg, c.tx, c.ty, c.tz = leg, math.floor(x), math.floor(y), math.floor(z)
    c.legSince, c.prog, c.progD, c.best, c.sends, c.stuck, c.held, c.busy = now, now, nil, nil, 0, nil, nil, nil
    return order(c, u, tostring(c.name) .. " (" .. leg .. ", squad " .. tostring(run.squad) .. ")")
end
-- a carrier who has handed over walks home: one order to the granary he came from, not followed
local function sendHome(run, c, u)
    local p = CartG.read(E, u)
    if not p then return end
    local x, y = Cart.toward(run.sx, run.sy, p.x, p.y, num(run.sr) + K.STORE_OUT_CM)
    note("setTask(GoToLocation " .. math.floor(x) .. ", " .. math.floor(y) .. ") for " .. tostring(c.name) .. " (home)")
    CartG.send(E, u, math.floor(x), math.floor(y), math.floor(num(run.sz)), nil)
end
-- what a carrier holds goes into the squad's pack
local function deliver(L, run, c, rec, how)
    local n = math.floor(num(c.hold))
    c.hold = nil
    if n <= 0 then return 0 end
    rec.food = int(rec.food) + n
    run.delivered = num(run.delivered) + n
    tally(L, how, n)
    S.dirty = true
    return n
end
-- rations back into a granary of the home region, kind by kind (store:addToInventory, the recipe's drop). This only
-- ever returns what one of this plugin's own runs took out, so it is done whatever LIVE_WRITES says.
-- The store's room is asked first (2026-12-13; pantryRoom, the building's own numStoredPantry against its
-- storageLimitPantry: field reads, from the header, never read in play). The store the rations came from is taken if
-- it has room, else the region's granary if that has; when both are known to be too full, nothing is put anywhere and
-- the answer is false, "full", so that the caller can keep the rations with the squad instead. With crowded = true
-- (the caller has nowhere else) they go in as before the room was asked for: rather over a limit than lost. A store
-- whose numbers say nothing is taken as before.
local function putBack(run, took, ctx, crowded)
    local _, home = worldOf(run, ctx)
    if not home then return false end
    local total = 0
    for _, n in pairs(took or {}) do total = total + math.max(0, math.floor(num(n))) end
    local store, full = nil, nil
    local first = CartG and run.store and CartG.store(E, run.store) or nil
    for pass = 1, 2 do
        local b = first
        if pass == 2 then b = nil; if not store then b = granary(home, ctx) end end
        if b and not store then
            local room = pantryRoom(b)
            if crowded or room == nil or room >= total then store = b else full = full or (b == first and "the store they came from" or "the granary") .. " has room for " .. room .. " of " .. total end
        end
    end
    if not store then
        if full then note("rations not put back, " .. full .. ": they stay with the squad if it has a record") end
        return false, full and "full" or nil
    end
    local all = true
    for id, n in pairs(took or {}) do
        local item, amt = tonumber(id), math.floor(num(n))
        if item and amt > 0 then
            note("rations brought back: granary:addToInventory({ Type = " .. item .. ", amt = " .. amt .. " })")
            if not pcall(function() store:addToInventory({ Type = item, amt = amt }) end) then all = false end
        end
    end
    return all
end
-- The rule for goods already picked up when a carrier or a run is given up: never lost. The squad still in the
-- field: its pack has them at once. Else: back into a granary. Only if neither can be done does the squad's record
-- keep them, and without a record they are gone (the run's line says so).
local function settleHeld(L, run, c, ctx)
    local n = math.floor(num(c.hold))
    if n <= 0 then c.hold = nil; return "nothing" end
    local sq = fieldSquad(run, ctx)
    local rec = sq and L.squads["s" .. sq.id] or nil
    if rec and rec.mark == run.mark then deliver(L, run, c, rec, "reachedAtOnce"); return "pack" end
    local ok, back, whyNot = pcall(putBack, run, c.took, ctx)
    if ok and back then
        c.hold = nil
        run.returned = num(run.returned) + n
        tally(L, "returned", n)
        S.dirty = true
        return "stores"
    end
    rec = L.squads["s" .. tostring(run.squad)]
    if type(rec) == "table" and rec.mark == run.mark then deliver(L, run, c, rec, "reachedAtOnce"); return "pack" end
    if ok and whyNot == "full" then
        -- no record to keep them with, and the stores are full by their own numbers: in they go all the same
        ok, back = pcall(putBack, run, c.took, ctx, true)
        if ok and back then
            c.hold = nil
            run.returned = num(run.returned) + n
            tally(L, "returned", n)
            S.dirty = true
            return "stores"
        end
    end
    c.hold = nil
    run.lostFood = num(run.lostFood) + n
    tally(L, "lost", n)
    S.dirty = true
    return "lost"
end
-- a carrier given up: dead, gone after a load, stuck, too long on the way, kept from it
local function lost(L, run, c, ctx, why)
    run.trouble = num(run.trouble) + 1
    local who = tostring(c.name or "a carrier")
    if num(c.hold) > 0 then
        local where = settleHeld(L, run, c, ctx)
        c.want, c.leg, c.why = 0, "lost", why
        runNote(run, who .. " " .. why .. "; the rations they carried: " .. where .. " at once")
        return
    end
    if num(c.want) > 0 and num(run.replaced) < K.REPLACE then
        run.carriers[#run.carriers + 1] = { leg = "wait", want = c.want, since = ctx.day }
        run.replaced = num(run.replaced) + 1
        run.scanAt = nil
        c.want, c.leg, c.why = 0, "lost", why
        runNote(run, who .. " " .. why .. "; somebody else is asked instead")
        return
    end
    c.want, c.leg, c.why = 0, "lost", why
    runNote(run, who .. " " .. why .. "; their part was dropped (nothing had left the stores)")
end
-- arrived where the leg went
local function arrive(L, run, c, u, sq, ctx, now)
    if c.leg == "fetch" then
        -- at the granary: the carrier's share leaves the stores now, measured
        local _, home = worldOf(run, ctx)
        local want = math.floor(num(c.want))
        local got, took, threw = 0, {}, nil
        if home and want > 0 then
            local kinds = foodIn(home.obj)
            local store = (run.store and CartG.store(E, run.store)) or granary(home, ctx)
            if store then
                note(tostring(c.name) .. " picks up " .. want .. " food at a granary of " .. tostring(run.homeName) .. ": region:consumeGood(item, n, granary, false, true, false)")
                got, took, threw = takeFood(home.obj, store, want, kinds)
            end
        end
        c.want = 0
        if threw then bump("eat", threw) end
        if got <= 0 then
            c.leg, c.why = "done", "found no food left in the stores"
            runNote(run, tostring(c.name) .. " found no food left in the stores")
            return
        end
        c.hold, c.took = got, took
        run.taken = num(run.taken) + got
        tally(L, "pickedUp", got)
        S.dirty = true
        if not sendLeg(run, c, u, "out", now, sq) then lost(L, run, c, ctx, "could not set off for the squad") end
        return
    end
    -- at the squad: the pack takes what was carried, and the carrier is sent home
    local rec = L.squads["s" .. sq.id]
    if type(rec) == "table" and rec.mark == run.mark then deliver(L, run, c, rec, "carried") else settleHeld(L, run, c, ctx) end
    c.leg = "done"
    S.dirty = true
    pcall(sendHome, run, c, u)
end
-- one carrier, one look (after the recipe's stepCarrier: the same rules, the squad in the camp's place)
local function stepCarrier(L, run, c, sq, ctx, w, now)
    local u = CartG.unit(E, w, c)
    if not u then return lost(L, run, c, ctx, "could not be found (dead, or gone)") end
    local p = CartG.read(E, u)
    if not p then return lost(L, run, c, ctx, "could not be read") end
    local out = c.leg == "out"
    local d, near
    if out then d, near = dist(p.x, p.y, sq.x, sq.y), K.REACH_M
    else d, near = dist(p.x, p.y, c.tx, c.ty), K.STORE_NEAR_M end
    local arrived = d <= near
    if not arrived and not out then arrived = dist(p.x, p.y, run.sx, run.sy) <= num(run.sr) / 100 + K.STORE_EXTRA_M end
    if c.best == nil or d < c.best then c.best = d end
    local ours = p.task == K.GOTO and p.gx ~= nil and dist(p.gx, p.gy, c.tx, c.ty) < 1.5
    -- the game gave them other work right at the place (it may, the moment a walk ends): arrived
    if not arrived and not ours and not c.held and c.best <= near * K.TOOK_NEAR then arrived = true end
    if arrived then return arrive(L, run, c, u, sq, ctx, now) end
    if out then
        -- the squad fights or flees: nobody walks into that. The carrier stands where he is and goes on afterwards
        if sq.engaged or sq.control == K.ENGAGED or sq.control == K.FLEEING then
            if not c.held then
                c.held = true
                c.tx, c.ty, c.tz = math.floor(p.x), math.floor(p.y), math.floor(p.z)
                c.sends = 0
                order(c, u, tostring(c.name) .. " (waits: squad " .. tostring(run.squad) .. " is fighting)")
                S.dirty = true
            end
            c.prog = now
            return
        end
        if c.held then
            local since = c.legSince
            if not sendLeg(run, c, u, "out", now, sq) then return lost(L, run, c, ctx, "could not be sent on") end
            c.legSince = since
            return
        end
        -- the squad moved on: he is sent after it (the leg's time runs on)
        if sq.x and dist(sq.x, sq.y, c.qx, c.qy) > K.MOVED_M and os.time() - num(c.aimAt) >= K.AIM_GAP_S then
            local since = c.legSince
            if not sendLeg(run, c, u, "out", now, sq) then return lost(L, run, c, ctx, "could not be sent on") end
            c.legSince = since
            return
        end
    end
    if now - num(c.legSince or now) > K.LEG_DAYS then return lost(L, run, c, ctx, "took too long on the way") end
    if ours then
        if c.progD == nil or d < c.progD - K.PROGRESS_M then c.progD, c.prog = d, now
        elseif now - num(c.prog or now) > K.STUCK_DAYS then
            if num(c.sends) >= K.MAX_SENDS or num(c.stuck) >= K.MAX_STUCK then return lost(L, run, c, ctx, "was stuck on the way") end
            c.progD, c.prog, c.stuck = d, now, num(c.stuck) + 1
            order(c, u, nil)
        end
        return
    end
    if Cart.K.LEAVE[p.task] then c.busy = p.task; return end      -- eating, warming up, fleeing, a fire ...: not pulled out
    if os.time() - num(c.at) < K.RESEND_S then return end
    if num(c.sends) >= K.MAX_SENDS then return lost(L, run, c, ctx, "kept being called away to other work") end
    c.progD, c.prog = d, now
    order(c, u, nil)
end
-- people for the parts nobody carries yet (fresh: look now, else at most every K.SCAN_GAP_S seconds): the recipe's
-- candidates (free grown-ups of the home region, unarmed, in no squad, store folk first, then the nearest)
local function assign(L, run, ctx, w, now, fresh)
    local clock = os.time()
    if not fresh and clock - num(run.scanAt) < K.SCAN_GAP_S then return end
    run.scanAt = clock
    local cands = CartG.candidates(E, w, { deliveries = L.runs }, run.sx, run.sy)
    local i = 1
    for _, c in ipairs(run.carriers) do
        if c.leg == "wait" then
            while i <= #cands do
                local k = cands[i]
                i = i + 1
                c.name, c.fam, c.key, c.session = k.name, k.fam, k.key, S.cartSession
                if sendLeg(run, c, k.obj, "fetch", now, nil) then break end
                c.name, c.fam, c.key, c.session, c.leg = nil, nil, nil, nil, "wait"
            end
        end
    end
end
-- a run that is no longer wanted or can no longer go on: what is carried is settled by the rule, walkers go home
local function callOff(L, run, ctx, why)
    local w = worldOf(run, ctx)
    for _, c in ipairs(run.carriers) do
        if c.leg ~= "done" and c.leg ~= "lost" then
            local walking = c.leg == "fetch" or c.leg == "out"
            if num(c.hold) > 0 then settleHeld(L, run, c, ctx) end
            if walking and w and CartG then
                local okU, u = pcall(CartG.unit, E, w, c)
                if okU and u then pcall(sendHome, run, c, u) end
            end
            c.want, c.leg, c.why = 0, "done", why
        end
    end
    runNote(run, why)
    run.finished, run.failed = true, true
end
-- a run that keeps failing, or whose recipe is gone: settled from its own counts, plain Lua, no game call
local function plainSettle(L, run, why)
    local rec = L.squads["s" .. tostring(run.squad)]
    for _, c in ipairs(run.carriers or {}) do
        if c.leg ~= "done" and c.leg ~= "lost" then
            local n = math.floor(num(c.hold))
            if n > 0 then
                if type(rec) == "table" and rec.mark == run.mark then
                    rec.food = int(rec.food) + n
                    run.delivered = num(run.delivered) + n
                    tally(L, "reachedAtOnce", n)
                else
                    run.lostFood = num(run.lostFood) + n
                    tally(L, "lost", n)
                end
            end
            c.hold, c.want, c.leg, c.why = nil, 0, "done", why
        end
    end
    runNote(run, why)
    run.finished, run.failed = true, true
end
local function stepRun(L, run, ctx, now)
    if run.finished then return end
    local sq = fieldSquad(run, ctx)
    if run.dry then
        -- reckoned only: the rations count as arrived when the walk's days are over
        if not sq then run.finished, run.failed = true, true; runNote(run, "the squad is no longer in the field"); return end
        if ctx.day >= num(run.eta) then
            local rec = L.squads["s" .. sq.id]
            if type(rec) == "table" and rec.mark == run.mark then
                rec.food = int(rec.food) + math.floor(num(run.food))
                run.delivered = math.floor(num(run.food))
                tally(L, "carried", run.delivered)
            end
            run.finished = true
            S.dirty = true
        end
        return
    end
    local C = cartLib()
    if not C then return plainSettle(L, run, "the carrying recipe could not be loaded; what was carried was settled at once") end
    if not (LIVE_WRITES or run.byStep) then return callOff(L, run, ctx, "writes to the game were switched off") end
    local w = worldOf(run, ctx)
    if not w then return callOff(L, run, ctx, "the home region is no longer yours") end
    if not sq then return callOff(L, run, ctx, "the squad is no longer in the field (gone, stood down, or home again)") end
    -- people for the parts nobody carries yet; a part that waits too long is dropped
    local waiting = false
    for _, c in ipairs(run.carriers) do
        if c.leg == "wait" then
            if ctx.day >= num(c.since or ctx.day) + K.WAIT_DAYS then
                c.want, c.leg, c.why = 0, "lost", "nobody was free to carry it"
                runNote(run, "nobody was free to carry a part for " .. K.WAIT_DAYS .. " days; it was dropped (nothing had left the stores)")
            else
                waiting = true
            end
        end
    end
    if waiting and not sq.engaged then assign(L, run, ctx, w, now, false) end
    for _, c in ipairs(run.carriers) do
        if c.leg == "fetch" or c.leg == "out" then stepCarrier(L, run, c, sq, ctx, w, now) end
    end
    for _, c in ipairs(run.carriers) do
        if c.leg ~= "done" and c.leg ~= "lost" then return end
    end
    run.finished = true
    if num(run.delivered) <= 0 then run.failed = true end
end
-- a run from one region, if it can be made: the run, or nil and why not
local function runFrom(L, sq, rec, ctx, now, home, need, test)
    local V = vol(sq.id)
    local kinds, total = foodIn(home.obj)
    V.homeFood = total
    if total < need then return nil, "nofood" end
    local want = math.min(ctx.cfg.run * need, total)
    local _, g = granary(home, ctx)
    if not g then return nil, "nogranary" end
    local walk = dist(g.x, g.y, sq.x, sq.y) / K.WALK_M_PER_DAY
    if walk > K.MAX_WALK_DAYS then return nil, "far" end
    local run = { id = "r" .. tostring(ctx.day) .. "_" .. tostring(sq.id) .. "_" .. tostring(os.time() % 100000), squad = sq.id, mark = sq.mark,
        food = want, day = ctx.day, home = home.path, homeName = home.name, carriers = {}, replaced = 0, taken = 0, delivered = 0 }
    if not (LIVE_WRITES or test) then
        -- reckoned only: nobody walks; the rations arrive after the days the walk would take
        run.dry, run.eta = true, ctx.day + math.max(1, math.ceil(walk))
        return run, nil
    end
    local C, G = cartLib()
    if not C then return nil, "norecipe" end
    local w = { region = home.obj, meName = ctx.meName, day = ctx.day }
    local stores = G.stores(E, w, true, kinds[1].item)       -- the granaries, with what each holds of the most plentiful kind
    if type(stores) == "table" then
        for i = #stores, 1, -1 do if S.off.kind[int(stores[i].bt)] then table.remove(stores, i) end end   -- (a number switched off)
    end
    if type(stores) ~= "table" or #stores == 0 then return nil, "nogranary" end
    table.sort(stores, function(a, b)
        if num(a.holds) ~= num(b.holds) then return num(a.holds) > num(b.holds) end
        return dist(a.x, a.y, sq.x, sq.y) < dist(b.x, b.y, sq.x, sq.y)
    end)
    local s = stores[1]
    if dist(s.x, s.y, sq.x, sq.y) / K.WALK_M_PER_DAY > K.MAX_WALK_DAYS then return nil, "far" end
    run.store, run.sx, run.sy, run.sz, run.sr = s.path, math.floor(num(s.x)), math.floor(num(s.y)), math.floor(num(s.z)), math.floor(num(s.r))
    local people = math.max(1, math.min(K.MAX_CARRIERS, math.ceil(want / K.CARRY_EACH)))
    local shares = C.split(want, people)
    for i = 1, people do run.carriers[i] = { leg = "wait", want = shares[i], since = ctx.day } end
    return run, nil
end
-- Start a supply run for a squad now (test: the step's, also with LIVE_WRITES false and for a squad at home).
-- Returns the run, or nil and why not.
local function startRun(L, sq, rec, ctx, now, test)
    local V = vol(sq.id)
    if not sq.x then V.why = "noplace"; return nil, "noplace" end
    local need = rations(sq.men, ctx.cfg)
    if need <= 0 then return nil, "noplace" end
    local why = "nohome"
    for _, home in ipairs(supplyRegions(rec, ctx)) do
        local run, no = runFrom(L, sq, rec, ctx, now, home, need, test)
        if run then
            L.runs[#L.runs + 1] = run
            tally(L, "runs", 1)
            V.why = nil
            S.dirty = true
            logLine(L, ctx.day, "squad " .. sq.id .. ": a supply run for " .. run.food .. " food set out from " .. tostring(home.name) .. (run.dry and " (reckoned only)" or ""))
            if not run.dry then
                run.byStep = test or nil
                run.test = (test and sq.owned) or nil
                local w = worldOf(run, ctx)
                if w then
                    local ok, e = pcall(assign, L, run, ctx, w, now, true)
                    if not ok then bump("run", e) end
                end
            end
            return run, nil
        end
        why = no or why
    end
    V.why = why
    return nil, why
end
-- every look: the open runs, then new ones where a pack runs low
local function runsLook(L, ctx)
    local now = ctx.day
    if CartG then
        local ok, v = pcall(CartG.now, E, { day = ctx.day })
        if ok and tonumber(v) then now = tonumber(v) end
    end
    for i = #L.runs, 1, -1 do
        local run = L.runs[i]
        if type(run) ~= "table" or type(run.carriers) ~= "table" then
            table.remove(L.runs, i)
            S.dirty = true
        else
            local ok, e = pcall(stepRun, L, run, ctx, now)
            if ok then run.errors = nil; good("run")
            else
                run.errors = num(run.errors) + 1
                bump("run", e)
                if run.errors >= K.MAX_FAILS then pcall(plainSettle, L, run, "something went wrong with the carrying; what was carried was settled at once") end
            end
            if run.finished then
                if not run.failed then tally(L, "runsArrived", 1)
                else
                    tally(L, "runsFailed", 1)
                    vol(run.squad).failAt = os.time()          -- the next run for this squad waits a while
                end
                logLine(L, ctx.day, runLine(run))
                table.remove(L.runs, i)
                S.dirty = true
            end
        end
    end
    if S.rest.run then return end
    local c = ctx.cfg
    for _, sq in ipairs(ctx.squads) do
        local rec = ctx.inField[sq.id] and L.squads["s" .. sq.id] or nil
        if rec and rec.mark == sq.mark and not runOf(L, sq.id) then
            local V = vol(sq.id)
            local need = rations(sq.men, c)
            local days = need > 0 and math.floor(int(rec.food) / need) or 0
            local lead = (LEAD_BY_WALK and tonumber(V.walkDays)) or 0
            if days >= c.at + lead then
                V.why = nil
            elseif #L.runs >= MAX_RUNS then
                V.why = "busy"
            elseif os.time() - num(V.failAt) >= K.FAIL_GAP_S and not (sq.engaged or sq.control == K.ENGAGED or sq.control == K.FLEEING) then
                local slow = V.why == "nofood" or V.why == "far" or V.why == "nogranary" or V.why == "norecipe" or V.why == "nohome"
                if os.time() - num(V.tryAt) >= (slow and K.RETRY_GAP_S or K.SCAN_GAP_S) then
                    V.tryAt = os.time()
                    local ok, e = pcall(startRun, L, sq, rec, ctx, now, false)
                    if not ok then bump("run", e) end
                end
            end
        end
    end
end

-- ---------------------------------------------------------------- the squad's card on the army panel
-- the words for one squad's card; nil when it has none (not rallied, no record yet)
local function cardText(L, sq, ctx)
    if not (sq and sq.rallied and num(sq.men) > 0) then return nil end
    local rec = L.squads["s" .. sq.id]
    if type(rec) ~= "table" or rec.mark ~= sq.mark then return nil end
    local c = ctx.cfg
    local need = rations(sq.men, c)
    local hungry = int(rec.hungry)
    local lines = {}
    if sq.owned then
        local here = sq.regionName or "?"
        if hungry > 0 then lines[#lines + 1] = T("No food left in the stores here ({region}).", { region = here })
        else lines[#lines + 1] = T("Rations: from the stores here ({region}).", { region = here }) end
    else
        local home = rec.homeName or "?"
        lines[#lines + 1] = T("Days of rations in the pack: {n}.", { n = need > 0 and math.floor(int(rec.food) / need) or 0 })
        local run, why = runOf(L, sq.id), vol(sq.id).why
        if run and (run.dry or runWalking(run)) then lines[#lines + 1] = T("Rations are on their way from home ({region}).", { region = run.homeName or home })
        elseif run then lines[#lines + 1] = T("Nobody at home is free to carry rations yet ({region}).", { region = run.homeName or home })
        elseif why == "nofood" then lines[#lines + 1] = T("No food left at home ({region}).", { region = home })
        elseif why == "far" then lines[#lines + 1] = T("Too far from home for rations to reach them ({region}).", { region = home })
        elseif why == "nogranary" then lines[#lines + 1] = T("No granary at home to fetch rations from ({region}).", { region = home })
        elseif why == "busy" then lines[#lines + 1] = T("Rations for other squads are being carried first.") end
    end
    if hungry > 0 then
        local M = S.malusSquads["s" .. sq.id]
        if M and (num(M.retainers) + num(M.soldiers)) > 0 then
            lines[#lines + 1] = T("Hungry, days in a row: {n}. The men fight worse: {p}% less attack, defence and block.", { n = hungry, p = int(M.pct) })
        else
            lines[#lines + 1] = T("Hungry, days in a row: {n}.", { n = hungry })
        end
        if LIVE_WRITES and STAND_DOWN_PROVEN and c.standDown then
            lines[#lines + 1] = T("Hungry days in a row before the squad goes home: {n}.", { n = c.starve })
        end
    end
    return table.concat(lines, "\n")
end
local function mainUi()
    local m = lookup(S.mainPath)
    if m then return m end
    S.mainPath = nil
    local ok, f = pcall(FindFirstOf, CARD.MAIN)
    if ok and valid(f) then S.mainPath = (pathOf(f)); return f end
    return nil
end
-- the army panel and the box its unit cards hang in, each checked by its class's name; nil and why when not found
local function cardBox()
    local W = S.card
    local panel, box = lookup(W.panelPath), lookup(W.boxPath)
    if panel and box then return panel, box, nil end
    W.panelPath, W.boxPath = nil, nil
    local main = mainUi()
    if not main then return nil, nil, "the game's main screen (MainUICPP_C) was not found" end
    panel = part(main, CARD.PANEL_FIELD)
    local pp, pc = nil, nil
    if panel then pp, pc = pathOf(panel) end
    if not (pp and pc == CARD.PANEL_CLASS) then return nil, nil, "MainUICPP_C." .. CARD.PANEL_FIELD .. " is " .. tostring(pc or "empty") end
    local grid = part(panel, CARD.GRID_FIELD)
    local gc = nil
    if grid then gc = select(2, pathOf(grid)) end
    if gc ~= CARD.GRID_CLASS then return nil, nil, CARD.PANEL_FIELD .. "." .. CARD.GRID_FIELD .. " is " .. tostring(gc or "empty") end
    box = part(grid, CARD.BOX_FIELD)
    local bp, bc = nil, nil
    if box then bp, bc = pathOf(box) end
    if not (bp and bc == CARD.BOX_CLASS) then return nil, nil, CARD.GRID_FIELD .. "." .. CARD.BOX_FIELD .. " is " .. tostring(bc or "empty") end
    W.panelPath, W.boxPath = pp, bp
    return panel, box, nil
end
-- the unit cards now in the box: { { obj (this call only), path, squad } }, how many children, and the class of a
-- child that is no unit card (if any)
local function cardList(box)
    local out, n, other = {}, 0, nil
    pcall(function() n = int(box:GetChildrenCount()) end)
    for i = 0, math.min(n, K.MAX_CARDS) - 1 do
        pcall(function()
            local w = box:GetChildAt(i)
            if not valid(w) then return end
            local path, cls = pathOf(w)
            if not path then return end
            if cls ~= CARD.CARD_CLASS then other = cls; return end
            local id = int(w[CARD.ID_FIELD].Value)
            if id > 0 then out[#out + 1] = { obj = w, path = path, squad = id } end
        end)
    end
    return out, n, other
end
-- NEW ON THIS OBJECT: SetToolTipText (the claims, diplomacy and retinue plugins' call) on an army unit card
local function cardSet(card, text)
    local x = card
    if CARD.TARGET ~= "" then x = part(card, CARD.TARGET) end
    if not valid(x) then return false, "the card has no " .. CARD.TARGET end
    local ok, e = pcall(function() x:SetToolTipText(FText(text)) end)
    return ok, ok and nil or tostring(e)
end
-- every look while the army panel is up: each card's words, set only when they changed or after a while
local function cardLook(L, ctx)
    if S.rest.card then return end
    local panel, box = cardBox()
    if not (panel and box) then return end
    local okv, vis = pcall(function() return panel:IsVisible() end)
    if not (okv and vis == true) then return end
    local now = os.clock()
    local seen = {}
    for _, c in ipairs((cardList(box))) do
        seen[c.path] = true
        local text = cardText(L, ctx.byId[c.squad], ctx) or ""
        local t = S.card.tips[c.path]
        local stale = t ~= nil and now - t.at > K.TIP_REFRESH_S
        if stale then
            local okh, hov = pcall(function() return c.obj:IsHovered() end)
            if okh and hov == true then stale = false end      -- not under the player's mouse
        end
        if (t == nil and text ~= "") or (t ~= nil and (t.text ~= text or stale)) then
            local ok, e = cardSet(c.obj, text)
            if ok then
                good("card")
                if text == "" then S.card.tips[c.path] = nil else S.card.tips[c.path] = { text = text, at = now } end
            else
                bump("card", e)
            end
        end
    end
    for path in pairs(S.card.tips) do if not seen[path] then S.card.tips[path] = nil end end
end
-- this plugin's words off every card that carries them
local function cardsOff()
    for path in pairs(S.card.tips) do
        local w = lookup(path)
        if w then pcall(cardSet, w, "") end
    end
    S.card.tips = {}
end

-- ---------------------------------------------------------------- the look (every 3 s)
local function squadPlain(L, sq, ctx)
    local need = rations(sq.men, ctx.cfg)
    local rec, V = L.squads["s" .. sq.id], S.vol["s" .. sq.id] or {}
    local e = { squad = sq.id, kind = K.KIND[sq.kind] or ("type " .. tostring(sq.kind)), men = sq.men, rationsADay = need,
        where = sq.owned and "at home" or "away", region = sq.regionName or "no region", engaged = sq.engaged or nil, control = sq.control }
    if num(sq.company) >= 0 then e.company = sq.company end
    if ctx.retinue[sq.id] ~= nil or sq.kind == K.RETINUE then e.retainers = true end
    if type(rec) == "table" and rec.mark == sq.mark then
        e.home, e.packFood, e.packDays = rec.homeName, int(rec.food), need > 0 and math.floor(int(rec.food) / need) or 0
        e.hungryDays, e.lastMeal = int(rec.hungry), rec.last
        if rec.weak then e.weakWithHunger = true end
        if rec.starving then e.starving = true end
        if V.walkM then e.walkFromHomeM, e.walkDays = math.floor(V.walkM), math.floor(num(V.walkDays) * 10) / 10 end
        if V.homeFood then e.homeFoodLastSeen = V.homeFood end
        if V.why then e.noRunBecause = K.WHY[V.why] or V.why end
        local run = runOf(L, sq.id)
        if run then e.run = run.id end
        local M = S.malusSquads["s" .. sq.id]
        if M then e.malus = { percent = M.pct, retainers = M.retainers, soldiers = M.soldiers, notReached = M.unreached, byStep = M.byStep } end
        e.card = cardText(L, sq, ctx)
    else
        e.record = "none yet"
    end
    return e
end
local function runsPlain(L)
    local out = {}
    for _, run in ipairs(L.runs) do
        if type(run) == "table" then
            local cs = {}
            for _, c in ipairs(run.carriers or {}) do
                cs[#cs + 1] = tostring(c.name or "(nobody yet)") .. ": " .. tostring(c.leg) .. (num(c.want) > 0 and (", to fetch " .. num(c.want)) or "") ..
                    (num(c.hold) > 0 and (", carrying " .. num(c.hold) .. " (" .. tookWords(c.took) .. ")") or "") .. ", orders " .. num(c.sends) ..
                    (c.best and (", nearest " .. math.floor(c.best) .. " m") or "") .. (c.held and ", waiting out a fight" or "") ..
                    (c.busy and (", busy with task " .. tostring(c.busy)) or "") .. (c.why and (" (" .. tostring(c.why) .. ")") or "")
            end
            out[#out + 1] = { id = run.id, squad = run.squad, from = run.homeName, food = run.food, startedDay = run.day, reckonedOnly = run.dry or nil,
                arrivesDay = run.eta, taken = run.taken, delivered = run.delivered, byStep = run.byStep, carriers = cs, notes = run.notes, errors = run.errors }
        end
    end
    return out
end
-- (written further down, after the checks it runs; named here so that tickBody can call it. FOUND IN PLAY 2026-12-13:
-- without this line the call below reached for a global of that name, and every tick ended there with an error)
local idsOnce
local function tickBody()
    S.ticks = (S.ticks or 0) + 1
    if S.rest.tick then return end
    local enabled = setting("ENABLED", true) ~= false
    if (not S.active or not enabled) and S.ticks % K.IDLE_SCAN ~= 0 then return end      -- idle: nothing at all
    local pl = player()
    if not pl then return end
    local sc = squadComp()
    if not sc then return end
    idsOnce()
    local L = data()
    if not enabled then
        -- switched off: open runs are called off once (what is carried is settled by the rule) and no day is owed
        -- when it is switched on again; nothing else
        S.active = false
        if not S.offSeen then
            S.offSeen = true
            for _, rec in pairs(L.squads) do if type(rec) == "table" then rec.day = nil end end
            API.store.save()
        end
        if #L.runs > 0 then
            local ctx = context(pl, sc, nil)
            if ctx then
                for i = #L.runs, 1, -1 do
                    local run = L.runs[i]
                    if type(run) == "table" and type(run.carriers) == "table" and not run.dry then
                        pcall(callOff, L, run, ctx, "provisions were switched off")
                        logLine(L, ctx.day, runLine(run))
                    end
                    table.remove(L.runs, i)
                end
                S.dirty = false
                API.store.save()
            end
        end
        return
    end
    syncLive(L)
    if S.active and #L.runs == 0 and S.ticks % 2 == 1 then return end     -- no carrier to follow: every second look is enough
    if not S.active then
        -- the one cheap look: is any squad called to arms, is a run open?
        if #L.runs == 0 and not anyRallied(pl, sc) then
            if next(S.malus) ~= nil or next(S.malusSquads) ~= nil then malusClearAll() end
            if next(S.card.tips) ~= nil then cardsOff() end
            return
        end
        S.active = true
    end
    local ctx = context(pl, sc, nil)
    if not ctx then return end
    for _, sq in ipairs(ctx.squads) do
        if sq.rallied and num(sq.men) > 0 then
            place(L, sq, recOf(L, sq), ctx)
        else
            -- stood down: people eat at home as the game has it; hunger is over, the pack is kept
            local rec = L.squads["s" .. sq.id]
            if type(rec) == "table" and (int(rec.hungry) > 0 or rec.away or rec.weak or rec.starving or rec.day) then
                rec.hungry, rec.away, rec.weak, rec.starving, rec.day = 0, nil, nil, nil, nil
                S.vol["s" .. sq.id] = nil
                S.dirty = true
            end
        end
    end
    runsLook(L, ctx)
    malusUpkeep(L, ctx)
    if LIVE_WRITES and CARD_PROVEN then
        local ok, e = pcall(cardLook, L, ctx)
        if not ok then bump("card", e) end
    end
    local seen = {}
    for _, sq in ipairs(ctx.squads) do
        if sq.rallied then seen[#seen + 1] = squadPlain(L, sq, ctx) end
    end
    S.seen, S.seenDay, S.squadsInAll = seen, ctx.day, #ctx.squads
    if ctx.rallied == 0 and #L.runs == 0 then S.active = false end
    if S.dirty then S.dirty = false; API.store.save() end
end
local function tick()
    local t0 = os.clock()
    local ok, e = pcall(tickBody)
    if ok then good("tick") else bump("tick", e) end
    S.tickMs = (os.clock() - t0) * 1000
end
local function onDay(cal)
    local ok, e = pcall(reckon, cal)
    if not ok then bump("tick", e) end
end

-- ---------------------------------------------------------------- the numbers against the game's tables
-- The lists at the top are bare numbers. After a game update, or under a mod that ships its own table, number 170
-- may be something else than rye bread. checkIds reads, for each of the 27 goods, its row of the item table (its
-- name and where it is stored) and, for the four buildings, their rows of the building table (name and limits), and
-- says for each whether it still is what this file takes it for:
--   a good:     the row is there, it is kept in a pantry (storageType 2), and its name is the expected one;
--   a building: the row is there, it has room of its kind (pantry for a granary, generic for a storehouse), and its
--               name is the expected one.
-- Names are compared without regard to case, spaces and signs. Reads only (StaticFindObject, FindRow, fields: the
-- reads of the carrying recipe's reachOf and of the companies, events and traders plugins). UNTESTED LIVE, and the
-- rows' names have never been read: so this runs by itself only once IDS_PROVEN is true, and until then through the
-- step "names" alone, which changes nothing.
-- If the table is missing, or more than half of the numbers fail, the table is not what this check expects and
-- nothing is judged (trusted = false).
local function plainName(s) return (tostring(s or ""):lower():gsub("[^%a%d]", "")) end
local function checkIds()
    local rep = { goods = {}, buildings = {}, off = { item = {}, kind = {} }, trusted = false }
    local items, stats = lookup(K.ITEMS), lookup(K.STATS)
    if not items or not stats then rep.error = "the item table or the building table was not found"; return rep end
    local bad, n = 0, 0
    for _, id in ipairs(K.EDIBLE) do
        local want = K.ROW_NAME[id] or K.FOOD_NAME[id]
        local e = { id = id, expected = want }
        local ok, err = pcall(function()
            local row = items:FindRow(tostring(id))
            if not row then e.why = "the item table has no row " .. id; return end
            if type(row.Name) == "string" then e.name = row.Name else pcall(function() e.name = row.Name:ToString() end) end
            e.storage = tonumber(row.storageType)
            if e.storage and e.storage ~= K.PANTRY then e.why = "row " .. id .. " (\"" .. tostring(e.name) .. "\") is not kept in a pantry (storage kind " .. e.storage .. ")"
            elseif want and e.name and plainName(e.name) ~= plainName(want) then e.why = "row " .. id .. " is called \"" .. e.name .. "\", not \"" .. want .. "\"" end
        end)
        if not ok then e.why = "row " .. id .. " could not be read: " .. tostring(err); e.unread = true end
        n = n + 1
        if e.why then bad = bad + 1; if not e.unread then rep.off.item[id] = e.why end end    -- (not read: not judged)
        rep.goods[#rep.goods + 1] = e
    end
    for _, list in ipairs({ K.GRANARY, K.STOREHOUSE }) do
        for kind in pairs(list) do
            local isGranary = list == K.GRANARY
            local want = K.BUILDING_NAME[kind]
            local e = { id = kind, expected = want, granary = isGranary }
            local ok, err = pcall(function()
                local row = stats:FindRow(tostring(kind))
                if not row then e.why = "the building table has no row " .. kind; return end
                pcall(function() e.name = row.DisplayName:ToString() end)
                e.pantry, e.generic = tonumber(row.storageLimitPantry), tonumber(row.storageLimitGeneric)
                local own = isGranary and e.pantry or e.generic
                if own and own <= 0 then e.why = "row " .. kind .. " (\"" .. tostring(e.name) .. "\") has no room for " .. (isGranary and "food" or "common goods")
                elseif want and e.name and plainName(e.name) ~= plainName(want) then e.why = "row " .. kind .. " is called \"" .. e.name .. "\", not \"" .. want .. "\"" end
            end)
            if not ok then e.why = "row " .. kind .. " could not be read: " .. tostring(err); e.unread = true end
            n = n + 1
            if e.why then bad = bad + 1; if not e.unread then rep.off.kind[kind] = e.why end end
            rep.buildings[#rep.buildings + 1] = e
        end
    end
    table.sort(rep.buildings, function(a, b) return a.id < b.id end)
    rep.checked, rep.failed = n, bad
    rep.trusted = bad * 2 <= n
    if not rep.trusted then rep.error = bad .. " of " .. n .. " numbers do not match their rows: the tables are not what this check expects, so nothing is judged" end
    return rep
end
-- what the check found is put to use: each number that failed is switched off for the session, one line in the log
-- each; a check that cannot be trusted switches nothing off and says so in one line
local function applyIds(rep)
    if not rep.trusted then note("the numbers of goods and buildings were not checked against the game's tables: " .. tostring(rep.error)); return 0 end
    local n = 0
    for id, why in pairs(rep.off.item) do
        if not S.off.item[id] then S.off.item[id] = why; n = n + 1; note("food number " .. id .. " is left out of the rations until the game is started again: " .. why) end
    end
    for kind, why in pairs(rep.off.kind) do
        if not S.off.kind[kind] then S.off.kind[kind] = why; n = n + 1; note("building number " .. kind .. " is left out as a store until the game is started again: " .. why) end
    end
    if n > 0 then S.granary, S.granaryAt = {}, {} end
    return n
end
-- once a session, at the first look with a game running (only once IDS_PROVEN is true); tried again a few times
-- while the tables are not there yet
idsOnce = function()
    if not IDS_PROVEN or S.idsDone then return end
    S.idsTries = (S.idsTries or 0) + 1
    local ok, rep = pcall(checkIds)
    if ok and (rep.trusted or not (rep.error and rep.checked == nil)) then S.idsDone = true; applyIds(rep)
    elseif S.idsTries >= 5 then S.idsDone = true; note("the numbers of goods and buildings could not be checked: " .. tostring(ok and rep.error or rep)) end
end

-- (the desk tests of tools\testkit run these rules on stand-ins; setProven is theirs alone)
if Bridge.TESTKIT then
    S.test = { K = K, checkIds = checkIds, applyIds = applyIds, idsOnce = idsOnce, foodIn = foodIn, granary = granary, pantryRoom = pantryRoom,
        putBack = putBack, settleHeld = settleHeld, cartLib = cartLib, setProven = function(v) IDS_PROVEN = v end, liveWrites = LIVE_WRITES }
end

-- ---------------------------------------------------------------- commands
local function cmdStatus()
    local out = { ok = true, enabled = setting("ENABLED", true) ~= false, liveWrites = LIVE_WRITES, standDownProven = STAND_DOWN_PROVEN,
        cardProven = CARD_PROVEN, leadByWalk = LEAD_BY_WALK, maxRuns = MAX_RUNS, watching = S.active == true, settings = cfg(),
        squadsRallied = S.seen or {}, squadsSeenOnDay = S.seenDay, squadsInAll = S.squadsInAll,
        carryingRecipe = (Cart and "loaded") or S.cartError or "not needed yet", soldierMod = type(Bridge.soldierMod) == "function",
        battle = battleOn(), resting = S.rest, lastAction = S.last or "none", error = S.error or "none",
        tickMs = S.tickMs and (math.floor(S.tickMs * 100 + 0.5) / 100) or nil }
    out.idsProven = IDS_PROVEN
    out.switchedOff = {}
    for id, why in pairs(S.off.item) do out.switchedOff[#out.switchedOff + 1] = "food " .. id .. ": " .. why end
    for kind, why in pairs(S.off.kind) do out.switchedOff[#out.switchedOff + 1] = "building " .. kind .. ": " .. why end
    table.sort(out.switchedOff)
    local men = 0
    for _ in pairs(S.malus) do men = men + 1 end
    out.menWithMalus = men
    local tips = 0
    for _ in pairs(S.card.tips) do tips = tips + 1 end
    out.cardsWithWords = tips
    if API and player() then
        local L = data()
        out.lastDayReckoned, out.runs, out.totals, out.recordsAreLive = L.day, runsPlain(L), L.totals, L.live
        local log = {}
        for i = math.max(1, #L.log - 11), #L.log do log[#log + 1] = L.log[i] end
        out.log = log
    end
    return out
end

local STEPS = {
    { "look", "reads only (no go needed): your regions (food by kind, granary, people free to carry), every rallied squad (men, region, at home or away, pack, hunger, the walk from home), the squads not rallied, the runs under way" },
    { "eat", "(go) one day's rations for { squad = id } from the stores of the region it stands in, once: region:consumeGood(item, n, granary, false, true, false), the most plentiful kind first. The squad must stand in a region of yours. Its records are left alone" },
    { "run", "(go) start one supply run for { squad = id } now, also with LIVE_WRITES false and for a squad standing at home: people of the home region walk to a granary (setTask GoToLocation), the rations leave the stores there (consumeGood), they walk to the squad, its pack takes the rations, they are sent home. The look follows the run by itself" },
    { "card", "(go) set the tooltip on each rallied squad's card of the army panel, once: SetToolTipText on W_HUD_ArmyUnitCardV2_C. Without go: the panel, its cards and the words. { clear = true, go = true } takes them off" },
    { "hungry", "(go) register the hunger malus on the men of { squad = id }, once: retainers through Bridge.setStatMod, other soldiers through Bridge.soldierMod if fair_fight offers it. { off = true, go = true } takes it off again" },
    { "stand_down", "NEW GAME CALL (go): SquadComponent:SetSkillActive({ Value = id }, 0 (Disband), true, false) for { squad = id }. Refused for a squad that is not yours, not rallied, engaged or fleeing, and while a battle is on" },
    { "retry", "(go) let every part that rests after failures try again, and load the carrying recipe again (no game call)" },
    { "names", "reads only (go), never run: the rows of the item table for the 27 food numbers (name, storage kind) and of the building table for granaries 80, 68 and storehouses 72, 99 (name, limits), set against what this plugin takes them for. Changes nothing and switches nothing off" },
}
local function cmdStep(args)
    args = type(args) == "table" and args or {}
    local step = args.step
    if not step then
        local list = {}
        for _, s in ipairs(STEPS) do list[#list + 1] = s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, note = "one step per request; without go = true a step only says what it would do" }
    end
    if step == "names" then
        -- UNTESTED LIVE. The reads are of kinds proven elsewhere (FindRow on the two tables: companies, events,
        -- traders, the carrying recipe), but this plugin's own look has never made them, and the rows' names have
        -- never been read: that is what this step is for. What it shows decides K.ROW_NAME and IDS_PROVEN.
        if args.go ~= true then
            return { ok = true, would = "read " .. #K.EDIBLE .. " rows of " .. K.ITEMS .. " (Name, storageType) and 4 rows of " .. K.STATS
                .. " (DisplayName, storageLimitPantry, storageLimitGeneric) and set them against this plugin's lists. Nothing is written and nothing is switched off",
                idsProven = IDS_PROVEN, switchedOffNow = S.off }
        end
        Bridge.log("provisions step names: about to read the rows of the item table and the building table")
        local okc, rep = pcall(checkIds)
        if not okc then return { ok = false, error = tostring(rep) } end
        local out = { ok = rep.error == nil, error = rep.error, checked = rep.checked, failed = rep.failed, trusted = rep.trusted, idsProven = IDS_PROVEN, goods = {}, buildings = {}, wouldSwitchOff = {} }
        for _, e in ipairs(rep.goods) do
            out.goods[#out.goods + 1] = e.id .. ": \"" .. tostring(e.name) .. "\", storage kind " .. tostring(e.storage) .. "; expected \"" .. tostring(e.expected) .. "\"" .. (e.why and "  <-- " .. e.why or "")
        end
        for _, e in ipairs(rep.buildings) do
            out.buildings[#out.buildings + 1] = e.id .. ": \"" .. tostring(e.name) .. "\", pantry " .. tostring(e.pantry) .. ", generic " .. tostring(e.generic) .. "; expected \"" .. tostring(e.expected) .. "\" ("
                .. (e.granary and "a granary" or "a storehouse") .. ")" .. (e.why and "  <-- " .. e.why or "")
        end
        if rep.trusted then
            for id, why in pairs(rep.off.item) do out.wouldSwitchOff[#out.wouldSwitchOff + 1] = "food " .. id .. ": " .. why end
            for kind, why in pairs(rep.off.kind) do out.wouldSwitchOff[#out.wouldSwitchOff + 1] = "building " .. kind .. ": " .. why end
            table.sort(out.wouldSwitchOff)
        end
        out.reading = "a row whose name is only worded otherwise (the good is the right one) belongs into K.ROW_NAME or K.BUILDING_NAME; when nothing is left under wouldSwitchOff that should not be there, IDS_PROVEN may be set to true in plugins/provisions/plugin.lua"
        return out
    end
    if step == "retry" then
        if args.go ~= true then return { ok = true, would = "forget what rests after failures", resting = S.rest, carryingRecipe = S.cartError or "no error" } end
        S.rest, S.fails, S.cartError, S.cartTriedAt, S.error = {}, {}, nil, nil, nil
        Cart, CartG = nil, nil
        S.active = true
        return { ok = true, resting = S.rest }
    end
    local pl = player()
    if not pl then return { ok = false, error = "no game is running (the player's pawn was not found)" } end
    local sc = squadComp()
    if not sc then return { ok = false, error = "the squad component was not found" } end
    local ctx = context(pl, sc, nil)
    if not ctx then return { ok = false, error = "the calendar could not be read" } end
    local L = data()
    syncLive(L)

    if step == "look" then
        local out = { ok = true, day = ctx.day, liveWrites = LIVE_WRITES, battle = battleOn(), regions = {}, squads = {}, notRallied = {}, runs = runsPlain(L) }
        local C, G = cartLib()
        out.carryingRecipe = C and "loaded" or tostring(S.cartError)
        out.soldierMod = type(Bridge.soldierMod) == "function"
        for _, r in ipairs(ctx.regions) do
            local kinds, total = foodIn(r.obj)
            local e = { name = r.name, people = r.people, food = total, byKind = {}, retinueSquad = r.retinue > 0 and r.retinue or nil }
            for _, f in ipairs(kinds) do e.byKind[#e.byKind + 1] = (K.FOOD_NAME[f.item] or ("item " .. f.item)) .. " " .. f.n end
            local _, g = granary(r, ctx)
            e.granary = g and "found" or "none found (a region is looked at again after " .. K.GRANARY_GAP_S .. " s)"
            if G and g then
                local okc, cands = pcall(G.candidates, E, { region = r.obj, meName = ctx.meName, day = ctx.day }, { deliveries = L.runs }, g.x, g.y)
                if okc and type(cands) == "table" then
                    e.freeToCarry, e.firstOfThem = #cands, {}
                    for i = 1, math.min(5, #cands) do
                        local k = cands[i]
                        e.firstOfThem[i] = tostring(k.name) .. " (task " .. tostring(k.task) .. (k.store and ", store folk" or "") .. ", " .. math.floor(num(k.d)) .. " m from the granary)"
                    end
                else
                    e.freeToCarry = "could not be read: " .. tostring(cands)
                end
            end
            out.regions[#out.regions + 1] = e
        end
        for _, sq in ipairs(ctx.squads) do
            if sq.rallied then out.squads[#out.squads + 1] = squadPlain(L, sq, ctx) else out.notRallied[#out.notRallied + 1] = sq.id end
        end
        return out
    end

    if step == "card" then
        local panel, box, why = cardBox()
        if not (panel and box) then return { ok = false, error = why } end
        local list, n, other = cardList(box)
        local out = { ok = true, children = n, otherChildClass = other, cards = {},
            tooltipOn = CARD.TARGET == "" and "the card itself (W_HUD_ArmyUnitCardV2_C)" or ("the card's " .. CARD.TARGET) }
        pcall(function() out.panelVisible = panel:IsVisible() == true end)
        local set = 0
        for i, c in ipairs(list) do
            local text = cardText(L, ctx.byId[c.squad], ctx)
            local e = { squad = c.squad, words = text or "none (not rallied, or no record yet: the next look or day makes one)" }
            if args.go == true then
                if args.clear == true then
                    local ok, e2 = cardSet(c.obj, "")
                    e.cleared, e.error = ok, e2
                    S.card.tips[c.path] = nil
                elseif text then
                    local ok, e2 = cardSet(c.obj, text)
                    e.set, e.error = ok, e2
                    if ok then set = set + 1; S.card.tips[c.path] = { text = text, at = os.clock() } end
                end
            end
            out.cards[i] = e
        end
        if args.go ~= true then out.would = "SetToolTipText(FText(words)) on each card above that has words"; out.note = "add go = true to do it"
        else out.set = set end
        return out
    end

    local id = math.floor(num(args.squad))
    local sq = ctx.byId[id]
    if step == "stand_down" then
        local flags = squadFlags(ctx, id)
        local no = standDownRefusal(flags)
        if args.go ~= true then
            return { ok = true, would = "SquadComponent:SetSkillActive({ Value = " .. id .. " }, 0 (Disband), true, false)", squad = flags,
                refusedNow = no, note = "add go = true to call it" }
        end
        local ok, what = gameStandDown(ctx, id)
        if not ok and not what.refused then bump("stand_down", what.error or "the call failed") end
        return { ok = ok == true, result = what }
    end
    if not (sq and sq.rallied and num(sq.men) > 0) then
        local have = {}
        for _, s in ipairs(ctx.squads) do if s.rallied and num(s.men) > 0 then have[#have + 1] = s.id end end
        return { ok = false, error = "give { squad = id } of a rallied squad of yours with living men", ralliedSquads = have }
    end

    if step == "eat" then
        if not sq.owned then return { ok = false, error = "squad " .. id .. " stands away from your regions: there it eats from its pack" } end
        local reg = ctx.byPath[sq.regionPath]
        if not reg then return { ok = false, error = "the region it stands in was not found among yours" } end
        local need = rations(sq.men, ctx.cfg)
        local kinds, total = foodIn(reg.obj)
        local first = {}
        for i = 1, math.min(3, #kinds) do first[i] = (K.FOOD_NAME[kinds[i].item] or ("item " .. kinds[i].item)) .. " " .. kinds[i].n end
        local plan = "region:consumeGood(item, n, granary, false, true, false) for " .. need .. " food of " .. tostring(reg.name) .. ", the most plentiful kind first"
        if args.go ~= true then return { ok = true, would = plan, men = sq.men, rations = need, foodThere = total, mostPlentiful = first, note = "add go = true to do it" } end
        if total < need then return { ok = false, error = "the stores of " .. tostring(reg.name) .. " hold " .. total .. " food, the squad needs " .. need .. ": nothing was called" } end
        local store = granary(reg, ctx)
        if not store then return { ok = false, error = "no finished granary of yours was found in " .. tostring(reg.name) .. ": nothing was called" } end
        note("step eat: " .. plan)
        local took, map, threw = takeFood(reg.obj, store, need, kinds)
        local _, after = foodIn(reg.obj)
        if threw then bump("eat", threw) else good("eat") end
        return { ok = threw == nil and took >= need, taken = took, byKind = tookWords(map), foodBefore = total, foodAfter = after, error = threw }
    end

    if step == "hungry" then
        local pct = ctx.cfg.malus
        local retinue = ctx.retinue[id] ~= nil or sq.kind == K.RETINUE
        local way = retinue and "Bridge.setStatMod(unit, \"hungry\", { att, def, block })"
            or (type(Bridge.soldierMod) == "function" and "Bridge.soldierMod(unit, \"hungry\", { att, def, block })" or "none: Bridge.soldierMod is not there (the fair_fight plugin is not running), so the malus cannot reach these soldiers")
        if args.off == true then
            if args.go ~= true then return { ok = true, would = "take the malus off the men of squad " .. id, registered = S.malusSquads["s" .. id], note = "add go = true to do it" } end
            malusClearSquad(id)
            return { ok = true, squad = id, off = true }
        end
        if args.go ~= true then
            return { ok = true, would = "register -" .. pct .. "% attack, defence and block on the " .. sq.men .. " men of squad " .. id, by = way,
                note = "add go = true to do it; { off = true, go = true } takes it off again; it stays until then or until the plugin stops" }
        end
        if pct <= 0 then return { ok = false, error = "the setting HUNGRY_MALUS is 0: there is nothing to register" } end
        note("step hungry: -" .. pct .. "% on squad " .. id .. " by " .. way)
        local M = malusOn(ctx, sq, pct, true)
        return { ok = true, squad = id, percent = pct, by = way, retainers = M.retainers, soldiers = M.soldiers, notReached = M.unreached,
            note = "retainers: the core's applier writes the stats within 3 s (Bridge.commands.retinue shows the bonus); other soldiers: fair_fight applies it while a battle is on" }
    end

    if step == "run" then
        if runOf(L, id) then return { ok = false, error = "a supply run for squad " .. id .. " is under way already", runs = runsPlain(L) } end
        if sq.engaged or sq.control == K.ENGAGED or sq.control == K.FLEEING then return { ok = false, error = "squad " .. id .. " is fighting or fleeing: nobody is sent to it now" } end
        local need = rations(sq.men, ctx.cfg)
        if args.go ~= true then
            -- reads only: no record is made, nothing is packed
            local old = L.squads["s" .. id]
            if not (type(old) == "table" and old.mark == sq.mark) then old = nil end
            local homePath = (old and old.home) or (sq.owned and sq.regionPath) or nil
            if not (homePath and ctx.byPath[homePath]) then local h = homeGuess(sq, ctx); homePath = h and h.path or nil end
            local homes, walkM = {}, nil
            for i, h in ipairs(supplyRegions({ home = homePath }, ctx)) do
                local _, total = foodIn(h.obj)
                local _, g = granary(h, ctx)
                homes[#homes + 1] = tostring(h.name) .. " (food " .. total .. (g and "" or ", no granary found") .. ")"
                if i == 1 and g and sq.x then walkM = dist(g.x, g.y, sq.x, sq.y) end
            end
            return { ok = true, would = "a supply run of " .. (ctx.cfg.run * need) .. " food (as far as the stores reach) for squad " .. id .. ": setTask(GoToLocation) to a granary, consumeGood there, setTask(GoToLocation) to the squad, the pack, setTask(GoToLocation) home",
                from = homes, squadStands = sq.owned and "at home" or "away", walkFromHomeM = walkM and math.floor(walkM) or nil,
                walkDays = walkM and (math.floor(walkM / K.WALK_M_PER_DAY * 10) / 10) or nil, packFoodNow = old and int(old.food) or 0, note = "add go = true to start it" }
        end
        local rec = recOf(L, sq)
        place(L, sq, rec, ctx)
        local now = ctx.day
        local C, G = cartLib()
        if not C then return { ok = false, error = "the carrying recipe could not be loaded: " .. tostring(S.cartError) } end
        local okn, v = pcall(G.now, E, { day = ctx.day })
        if okn and tonumber(v) then now = tonumber(v) end
        local run, why = startRun(L, sq, rec, ctx, now, true)
        S.active = true
        if S.dirty then S.dirty = false; API.store.save() end
        if not run then return { ok = false, error = "no run was started: " .. (K.WHY[why] or tostring(why)) } end
        return { ok = true, run = runsPlain(L), note = "the look every 3 s follows it: provisions_status shows each carrier's leg; at the end the squad's packFood rises by what was carried" }
    end
    return { ok = false, error = "no step " .. tostring(step) }
end

return {
    name = "provisions",
    title = "Provisions",
    version = "0.1.0",
    api = "1",
    about = "Not in force yet: reckons the rations your rallied squads would need, one food a day for every 20 men, and makes nobody go hungry.",
    author = "Domesday",

    settings = {
        ENABLED = { type = "bool", default = true, text = "Rallied squads need rations: at home from the stores, away from a pack that your people refill from home. Off: squads need no food, as in the game." },
        MEN_PER_FOOD = { type = "number", default = 20, min = 5, max = 100, text = "Men one unit of food feeds for a day. A rallied squad eats one unit a day for every this many men, and at least one." },
        PACK_DAYS = { type = "number", default = 8, min = 0, max = 14, text = "Days of rations a squad takes in its pack from the stores at home when it leaves your regions." },
        RESUPPLY_AT = { type = "number", default = 2, min = 0, max = 14, text = "Days of rations in a squad's pack below which your people set out from home with more." },
        RUN_DAYS = { type = "number", default = 8, min = 1, max = 14, text = "Days of rations for the squad that one supply run carries out to it." },
        HUNGRY_DAYS = { type = "number", default = 2, min = 1, max = 30, text = "Days in a row without rations after which a squad's men fight worse." },
        HUNGRY_MALUS = { type = "number", default = 25, min = 0, max = 75, text = "Percent of attack, defence and block that men weak with hunger lose." },
        STARVE_DAYS = { type = "number", default = 5, min = 1, max = 60, text = "Days in a row without rations after which a squad goes home." },
        STAND_DOWN_WHEN_STARVING = { type = "bool", default = true, text = "A squad that has gone without rations for that many days in a row goes home. Off: it stays in the field and only fights worse." },
    },

    start = function(api)
        API = api
        S.fails, S.rest, S.error = {}, {}, nil
        S.vol, S.granary, S.granaryAt = {}, {}, {}
        S.cartError, S.cartTriedAt, S.offSeen = nil, nil, nil
        S.off, S.idsDone, S.idsTries = { item = {}, kind = {} }, nil, nil     -- the numbers are judged anew in every session
        S.active, S.ticks = true, 0                 -- the first look reads the squads and picks up open runs
        api.every(3, tick, "tick")
        api.onDay(onDay)
        api.command("status", cmdStatus)
        api.command("step", cmdStep)
        -- The rule numbers the player's own army lives under, for whoever asks (plain values, no game call). The
        -- fair_fight plugin asks every game day and holds the other lords' armies to the same numbers: there is one
        -- set, this one. live: whether this plugin's own writes to the game are switched on (LIVE_WRITES).
        api.provide("provisions.rules", function()
            local c = cfg()
            return { enabled = setting("ENABLED", true) ~= false, menPerFood = c.men, hungryDays = c.hungry, hungryMalus = c.malus,
                starveDays = c.starve, standDown = c.standDown, live = LIVE_WRITES }
        end)
        api.log("started (LIVE_WRITES " .. tostring(LIVE_WRITES) .. ", STAND_DOWN_PROVEN " .. tostring(STAND_DOWN_PROVEN) .. ", CARD_PROVEN " .. tostring(CARD_PROVEN) .. ")")
    end,

    -- switched off, a setting changed, or the file changed: every malus comes off and this plugin's words leave the
    -- cards. Open runs stay in the records: the next start's first look picks them up (or calls them off).
    stop = function(api)
        pcall(malusClearAll)
        pcall(cardsOff)
        if API == api then API = nil end
    end,

    -- a save was loaded: the store holds that save's packs and runs now. The men and widgets of the old game are
    -- gone: every malus comes off, and carriers are looked for again by household and name (the recipe's way: a new
    -- session), then sent on, replaced or settled.
    reloaded = function(api)
        pcall(malusClearAll)
        S.card.tips, S.card.panelPath, S.card.boxPath, S.mainPath, S.scPath = {}, nil, nil, nil, nil
        S.vol, S.granary, S.granaryAt, S.seen = {}, {}, {}, nil
        S.cartSession = "run" .. os.time() .. "_" .. tostring(math.random(1000, 9999))
        S.active = true
    end,
}
