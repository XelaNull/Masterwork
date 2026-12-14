-- Carrying: a Domesday plugin. Goods are sent one way from one of the player's regions to another, and they are
-- CARRIED: they leave the stores when the load sets out, they are nowhere for the days the road takes, and they go
-- into a storehouse or granary of the other region when the load arrives.
--
-- WHAT THE GAME DOES BY ITSELF (checked first, 2026-12-13; from the header dump and another mod's code, not in play):
--   * The pack station (EBuildingType::PackStation 112, a family there as EJobType::PackStationWorker, a mule, the
--     task ETaskType::MuleTrade_Interregion). Its planner (packTrainPlanner_InterRegion_C) has three boxes: the other
--     region, the good to give and the good to take, and a "barter value" under them
--     (SMBuildingMaster.muleTrain_sellingType / muleTrain_buyingType / trainConnectionRegion,
--     changeTrainConnectionRegion, muleTrain_getValueRatio). It is an EXCHANGE: a good for a good, weighed by their
--     worth. Nothing in it sends goods one way, no amount, no "keep this many here".
--   * A second planner (packTrainPlanner_connection_C; trainConnectionSource / trainConnectionTarget) ties a station
--     to two buildings; it carries the same two goods and the same barter value.
--   * The trading post's partner limit has a value "Owned" (ETradePartnerLimit 3): by its name, trade kept to the
--     player's own regions. That is buying and selling for regional wealth through two trading posts, not sending.
--     What it does in play is not in our notes.
--   So the game has no one-way sending. This plugin adds it and takes nothing away from the pack station.
--
-- THE RULE OF A SENDING
--   From:    one of the player's regions, out of its stores (region:consumeGood with a storehouse or granary named:
--            the game takes there first, then from the region's other buildings).
--   To:      another of the player's regions that has a finished storehouse (a granary for what a pantry keeps).
--   How much at once: what the free families can carry. A family carries CARRY_EACH (20, the number the provisions
--            and the companies' deliveries use for one person's load), a load takes MAX_CARRIERS families at most (3),
--            and a family that is out with a load is not free again until it is home: there and back.
--            "Free" is the region's own count of families without work (region:getNumUnassignedFamilies, a NEW call:
--            until it is proven one family is reckoned for each region).
--   How long: the metres between the store the load leaves and the store it goes to, at ROAD_PACE metres a game day
--            (76: what a villager was measured to walk, the provisions' number), a day at least.
--   What it costs: no coin and no goods. The carriers' time: the families of a load are counted as away in this
--            plugin's own book until they are home, which is what limits how much is on the road at once. The game's
--            families themselves are not taken off their work and nobody is made to walk (see NOT BUILT).
--   Never sent:
--     * more than is free of other claims (getStockOfGood with the reservations taken off);
--     * more than leaves "keep" behind (the order's own number);
--     * THE LAST FOOD: after a load of food the region still holds FOOD_KEPT_PER_HEAD units of food for each of its
--       people, and beside that what its rallied squads need for K.ARMY_DAYS days by the provisions plugin's own
--       reckoning (read from that plugin's last look; see armyShare);
--     * timber, animals, carts, tools in use: only the goods of the list below, kept in a storehouse or a granary.
--   On the road: the load lives in this plugin's records, which follow the save. A game loaded in the middle finds
--            the load where that save left it, and it arrives on its day (or at once, when the day has passed).
--   Arriving: as much as the stores there have room for goes in (addToInventory, read back each time); what does not
--            fit waits WAIT_DAYS days at the door and is tried again each day; then it is carried back, which takes
--            the road's days again. Back home it goes into the stores whatever their room: rather over a limit than
--            lost. A load is never dropped: with no store at either end it stays in the records and is tried daily.
--   A standing order ("20 firewood every 30 days while more than 100 stay here"): the same rule, made fresh each
--            time; with nothing to spare it waits and looks again in a few days; an order that fails for a reason
--            that will not pass (a region lost) is switched off after three tries. By command only so far.
--
-- WHERE THE PLAYER ORDERS IT: one quiet line on the storehouse's or granary's own panel (the game's Inventory_C):
--     Send  -  20  +   <  Firewood  >   to  Zweiau  >   [Send]
--   and under it one sentence: the days on the road, or why nothing can go. No key, no popup, no letter, no scroll.
--   It is built from parts this pack has proven elsewhere (the open panel and its building: breed_release; text
--   blocks and a line made into a panel, the game's own text button, presses read every frame: traders), but on a
--   panel where none of ours has stood yet, so it sits behind PROVEN.panel and the steps panel_look / panel_once.
--
-- OTHER LORDS: as far as we know each holds one region, so a rule about goods between two regions of one lord has
--   nothing to act on for them, and it gives the player no gain to match: goods are moved, never made, and the
--   moving costs days. The step look_regions counts the lords who hold more than one region, to check the belief.
--
-- NOTHING HERE RUNS BY ITSELF UNTIL IT WAS WATCHED IN PLAY. With every switch of PROVEN false this plugin answers
-- its commands and does nothing else: no goods are taken or given, no order is kept, nothing is put on a panel, no
-- frame function is registered. The steps of carrying_step make the watched tests, one thing each.
--
-- Reads of kinds proven in this pack: Bridge.playerPawn, FindAllOf("BP_Region_C") with ownerPawn, regionName,
-- getNumTotalPopulation, getStockOfGood(item, minusReservation, false) (provisions, traders, companies); buildings'
-- Data.bType, Data.constructed, ownerPawn, Region, K2_GetActorLocation, storageLimitPantry / numStoredPantry and
-- their Generic sisters (provisions); the item table's storageType (traders, companies); the open Inventory_C and
-- its building (breed_release).
-- Writes of kinds proven in this pack, each still behind its own switch because the use is new: region:consumeGood(
-- item, n, store, false, true, false) and store:addToInventory({ Type, amt }) (provisions, traders, companies).
-- NEW calls: region:getNumUnassignedFamilies(), building:GetStorageSpaceLeft(kind, true, true).
-- NEVER used here: LoadAsset, hooks, key binds, timers of the loader, the cheat manager, popups, letters, the
-- player's log, setTask, anything that makes or moves a person or an animal, the pack station's own fields.
--
-- NOT BUILT: real carriers on the road (the provisions' supply runs walk real people; a walk across two regions is
-- far longer than any that recipe was watched on); a "keep here" number and a standing order on the panel line;
-- a redraw of the open panel after a load left (the game redraws its panels on its own changes).

-- ---------------------------------------------------------------- the switches
-- Set one to true only after its steps have passed with the owner watching (carrying_step). ready() needs take and
-- give; the others each switch one refinement.
-- (2026-12-13 17:55, watched in play, save Foothills: take_once took 2 Salt out of Mistlitz (121 to 119), take_undo
-- put them back (121); taken again, give_once put them into Schwarzholz (0 to 2), give_undo took them out, take_undo
-- brought them home. So: take = true, give = true. NOT SEEN: a whole load on its way for days, and the panel.)
local PROVEN = {
    take = true,       -- goods out of a region's stores for a load (steps take_once, take_undo)
    give = true,       -- goods into a store of the other region, and back home (steps give_once, give_undo)
    -- (2026-12-13 17:52, watched in play: look_room, three stores of one region, the game's answer equal to limit
    -- minus stored each time: 2425, 240, 2083. So: room = true.)
    room = true,       -- a store's free room asked of the game: building:GetStorageSpaceLeft (step look_room). Until
                       -- then the building's own two numbers are subtracted (storageLimit* minus numStored*)
    -- (2026-12-13 18:02, watched in play and compared on the screen: look_families gave 36 for Schwarzholz and 1 for
    -- Mistlitz, and the first number of the game's top bar read 36 and 1 with each village chosen. So: families = true.)
    families = true,   -- the families free to carry asked of the game: region:getNumUnassignedFamilies (step
                       -- look_families). Until then K.CARRIERS_UNPROVEN for each region
    panel = false,     -- the line on a storehouse's or granary's own panel (steps panel_look, panel_once, panel_undo)
}
local function ready() return PROVEN.take == true and PROVEN.give == true end
-- The settings show only once the player has a way to send a load: the line on the storehouse's panel. Until then a
-- load can only be ordered by command, and settings for something without a button would only puzzle.
local function shown() return ready() and PROVEN.panel == true end

local BT_GRANARY_1, BT_GRANARY_2 = 80, 68           -- EBuildingType::Granary_Lv1, EBuildingType::Granary_Lv2
local BT_STOREHOUSE_1, BT_STOREHOUSE_2 = 72, 99     -- EBuildingType::Storehouse_Lv1, EBuildingType::Storehouse_Lv2
local ST_GENERIC, ST_PANTRY = 0, 2                  -- EStorageType::Generic, EStorageType::Pantry
local VIS_VISIBLE, VIS_COLLAPSED, VIS_SELF = 0, 1, 4   -- ESlateVisibility: Visible, Collapsed, SelfHitTestInvisible

-- The game's numbers this plugin holds, each with the game's own name: checked against the game before the plugin
-- starts (and on the desk by tools\namecheck). The rows of EItemType are also THE LIST OF WHAT A FAMILY CAN CARRY
-- between two regions: show = the name the player reads, pantry = kept in a granary (else in a storehouse), food =
-- people eat it (the list of provisions, traders and companies). The item table's own storageType corrects the
-- pantry flag where it can be read (kindOf). Timber, animals, carts and harness are not on it and are never sent.
local ENUMS = {
    { "EBuildingType", "Granary_Lv1", BT_GRANARY_1 }, { "EBuildingType", "Granary_Lv2", BT_GRANARY_2 },
    { "EBuildingType", "Storehouse_Lv1", BT_STOREHOUSE_1 }, { "EBuildingType", "Storehouse_Lv2", BT_STOREHOUSE_2 },
    { "EStorageType", "Generic", ST_GENERIC }, { "EStorageType", "Pantry", ST_PANTRY },
    { "/Script/UMG.ESlateVisibility", "Visible", VIS_VISIBLE, warn = true },
    { "/Script/UMG.ESlateVisibility", "Collapsed", VIS_COLLAPSED, warn = true },
    { "/Script/UMG.ESlateVisibility", "SelfHitTestInvisible", VIS_SELF, warn = true },
    -- what people eat (K.EDIBLE is made of the rows marked food: the list of provisions, traders and companies)
    { "EItemType", "RyeBread", 170, show = "Rye Bread", pantry = true, food = true }, { "EItemType", "WheatBread", 172, show = "Wheat Bread", pantry = true, food = true },
    { "EItemType", "Berries", 171, show = "Berries", pantry = true, food = true }, { "EItemType", "mushrooms", 279, show = "Mushrooms", pantry = true, food = true },
    { "EItemType", "SmallGame", 330, show = "Small Game", pantry = true, food = true }, { "EItemType", "Venison", 331, show = "Venison", pantry = true, food = true },
    { "EItemType", "Eggs", 220, show = "Eggs", pantry = true, food = true }, { "EItemType", "Milk", 221, show = "Milk", pantry = true, food = true },
    { "EItemType", "fish", 30, show = "Carp", pantry = true, food = true }, { "EItemType", "Eel", 32, show = "Eel", pantry = true, food = true },
    { "EItemType", "smokedfish", 323, show = "Smoked Fish", pantry = true, food = true }, { "EItemType", "sausage", 320, show = "Sausages", pantry = true, food = true },
    { "EItemType", "Mutton", 332, show = "Mutton", pantry = true, food = true }, { "EItemType", "Chevon", 333, show = "Chevon", pantry = true, food = true },
    { "EItemType", "Pork", 334, show = "Pork", pantry = true, food = true }, { "EItemType", "Beef", 335, show = "Beef", pantry = true, food = true },
    { "EItemType", "ChickenMeat", 336, show = "Chicken", pantry = true, food = true }, { "EItemType", "Carrots", 337, show = "Carrots", pantry = true, food = true },
    { "EItemType", "Cabbages", 338, show = "Cabbages", pantry = true, food = true }, { "EItemType", "Beetroots", 339, show = "Beetroots", pantry = true, food = true },
    { "EItemType", "Pears", 45, show = "Pears", pantry = true, food = true }, { "EItemType", "Quinces", 46, show = "Quinces", pantry = true, food = true },
    { "EItemType", "apples", 296, show = "Apples", pantry = true, food = true }, { "EItemType", "Honey", 141, show = "Honey", pantry = true, food = true },
    { "EItemType", "Cheese", 348, show = "Cheese", pantry = true, food = true }, { "EItemType", "zweiback", 324, show = "Zwieback", pantry = true, food = true },
    { "EItemType", "lebkuchen", 326, show = "Lebkuchen", pantry = true, food = true },
    -- kept in a granary, not eaten as they are
    { "EItemType", "WheatGrain", 1, show = "Wheat", pantry = true }, { "EItemType", "RyeGrain", 299, show = "Rye", pantry = true },
    { "EItemType", "Barley", 165, show = "Barley", pantry = true },
    { "EItemType", "OatGrain", 349, show = "Oats", pantry = true }, { "EItemType", "WheatFlour", 5, show = "Wheat Flour", pantry = true },
    { "EItemType", "RyeFlour", 33, show = "Rye Flour", pantry = true },
    { "EItemType", "Malt", 29, show = "Malt", pantry = true }, { "EItemType", "Ale", 28, show = "Ale", pantry = true },
    { "EItemType", "mead", 325, show = "Mead", pantry = true }, { "EItemType", "cider", 327, show = "Cider", pantry = true },
    { "EItemType", "Herbs", 18, show = "Herbs", pantry = true },
    -- kept in a storehouse
    { "EItemType", "Firewood", 216, show = "Firewood" }, { "EItemType", "Charcoal", 13, show = "Charcoal" },
    { "EItemType", "planks", 17, show = "Planks" }, { "EItemType", "Rubble", 15, show = "Stone" },
    { "EItemType", "Clay", 146, show = "Clay" }, { "EItemType", "clayTILES", 269, show = "Rooftiles" },
    { "EItemType", "IronOre", 14, show = "Iron Ore" }, { "EItemType", "IronSlabs", 35, show = "Iron Slabs" },
    { "EItemType", "Irontools", 6, show = "Tools" }, { "EItemType", "WoodenParts", 7, show = "Wooden Parts" },
    { "EItemType", "Hides", 3, show = "Hides" }, { "EItemType", "Leather", 4, show = "Leather" },
    { "EItemType", "Pelts", 9, show = "Pelts" }, { "EItemType", "Shoes", 10, show = "Shoes" },
    { "EItemType", "Wool", 23, show = "Wool" }, { "EItemType", "Yarn", 148, show = "Yarn" },
    { "EItemType", "Flax", 11, show = "Flax" },
    { "EItemType", "Cloth_Linen", 12, show = "Linen" }, { "EItemType", "Clothes", 149, show = "Clothes" },
    { "EItemType", "Salt", 145, show = "Salt" }, { "EItemType", "Wax", 142, show = "Wax" },
    { "EItemType", "Candle", 153, show = "Candles" }, { "EItemType", "dyes", 302, show = "Dyes" },
    { "EItemType", "spears", 133, show = "Spears" }, { "EItemType", "weapons_sidearms", 177, show = "Sidearms" },
    { "EItemType", "weapons_polearms", 178, show = "Polearms" },
    { "EItemType", "warbows", 205, show = "Warbows" }, { "EItemType", "crossbows", 206, show = "Crossbows" },
    { "EItemType", "shields_small", 270, show = "Small Shields" },
    { "EItemType", "shields_large", 271, show = "Large Shields" }, { "EItemType", "militia_helmets_resource", 273, show = "Helmets" },
    { "EItemType", "gambesons", 163, show = "Gambesons" }, { "EItemType", "mail_armor", 164, show = "Mail Armor" },
    { "EItemType", "PlateArmor", 293, show = "Plate Armor" },
}
local GOODS, GOOD = {}, {}           -- the goods in the list's order; good number -> { id, name, pantry, food }

local K = {
    GRANARY = { [BT_GRANARY_1] = true, [BT_GRANARY_2] = true },
    STOREHOUSE = { [BT_STOREHOUSE_1] = true, [BT_STOREHOUSE_2] = true },
    EDIBLE = {}, IS_EDIBLE = {},
    ITEMS_TABLE = "DT_Items.DT_Items",   -- the item table, found among the game's data tables by this end of its name
    CARRIERS_UNPROVEN = 1,      -- families reckoned free in a region until PROVEN.families
    ARMY_DAYS = 16,             -- days of rations left at home for each rallied squad of the region: a pack of 8 days
                                -- and a supply run of 8, the provisions plugin's own two numbers as they ship
    ARMY_FRESH_DAYS = 3,        -- the provisions plugin's last look counts while it is no older than this
    MOST = 100000,              -- "as much as a load takes": the amount asked when none is given
    MAX_DAYS = 90,              -- no road is reckoned longer than this
    MAX_LOADS = 24,             -- loads on the road at once, for the whole realm
    MAX_ORDERS = 12,            -- standing orders
    ORDER_EVERY = 30,           -- days between two loads of a standing order, when the order does not say
    ORDER_RETRY_DAYS = 3,       -- an order with nothing to spare looks again after this many days
    ORDER_MAX_FAILS = 3,        -- an order that failed this often in a row is switched off
    MAX_MISSES = 3,             -- takes (or gives) in a row that did not do what was asked: that part rests
    STEP_MAX = 5,               -- the most a test step moves
    LOG_MAX = 40,
}
for _, e in ipairs(ENUMS) do
    if e[1] == "EItemType" then
        local g = { id = e[3], name = e.show, pantry = e.pantry == true, food = e.food == true }
        GOODS[#GOODS + 1], GOOD[g.id] = g, g
        if g.food then K.EDIBLE[#K.EDIBLE + 1] = g.id; K.IS_EDIBLE[g.id] = true end
    end
end

-- the line on the panel
local UI = {
    PANEL = "Inventory_C",
    HOST = "panelImage_overlay",                       -- where the line is hung: the part of the panel breed_release proved
    HOSTS = { "panelImage_overlay", "MainVB", "general_and_storage_vb", "general_VB" },   -- what panel_look reports on
    FONT_FROM = "regionName",                          -- the panel's own quiet text, whose lettering ours copies
    BUTTON = "/Game/UI/Common/menuButton.menuButton_C",
    LIB = "/Script/UMG.Default__WidgetBlueprintLibrary",
    CLASS = { VerticalBox = "/Script/UMG.VerticalBox", HorizontalBox = "/Script/UMG.HorizontalBox", TextBlock = "/Script/UMG.TextBlock" },
    PARTS = 11,               -- 0 "Send" 1 - 2 count 3 + 4 < 5 good 6 > 7 "to" 8 region 9 > 10 Send
    LOOK_S = 0.3, FIND_S = 3, GOODS_S = 5, GAP_S = 0.6, FLASH_S = 5, FONT = 13, STEP = 5, DEFAULT_N = 20,
}

Bridge.G.carrying = Bridge.G.carrying or {}
local S = Bridge.G.carrying
S.rest = S.rest or {}             -- "take" | "give" | "day" -> why that part rests until the plugin starts again
S.misses = S.misses or {}         -- kind -> misses in a row
S.kind = S.kind or {}             -- good -> its storage kind (session)
S.ui = S.ui or {}
S.ui.blocks = S.ui.blocks or {}   -- panel path -> the path of our block on it
S.ui.sel = S.ui.sel or {}         -- store path -> what the line on its panel shows: { item, n, toName, goods, max ... }
S.ui.was = S.ui.was or {}         -- button path -> was pressed at the last frame

local API = nil
local DOMAIN = "carrying"
local REGION, PAWN, BUILDING = "/Script/ManorLords.Region", "/Script/ManorLords.PawnCPP", "/Script/ManorLords.SMBuildingMaster"

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function num(v) return tonumber(v) or 0 end
local function int(v) return math.floor(num(v) + 0.5) end
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function setting(k, d) local v = API and API.settings and API.settings[k]; if v == nil then return d end return v end
-- a text in the player's language (the platform's layer); English with the {names} filled without it
local function T(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, DOMAIN); if ok and type(r) == "string" then return r end end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end
local function blog(text) if Bridge.log then Bridge.log("carrying: " .. tostring(text)) end end
local function note(text)
    S.last = os.date("%H:%M:%S ") .. tostring(text)
    if API then API.log(text) end
end
-- a take or a give that did not do what was asked: counted; K.MAX_MISSES in a row and that part rests
local function miss(kind, text)
    S.misses[kind] = (S.misses[kind] or 0) + 1
    S.error = os.date("%H:%M:%S ") .. kind .. ": " .. tostring(text)
    note(S.error)
    if S.misses[kind] >= K.MAX_MISSES and not S.rest[kind] then
        S.rest[kind] = tostring(text)
        note(kind .. " rests after " .. K.MAX_MISSES .. " misses in a row; carrying_step { step = \"retry\" } wakes it")
    end
end
local function good(kind) S.misses[kind] = nil end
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
local function pathOf(o)
    local ok, full = pcall(function() return o:GetFullName() end)
    if not ok or type(full) ~= "string" then return nil end
    return full:match("^%S+%s+(.+)$")
end
local function className(o) local ok, s = pcall(function() return o:GetClass():GetFName():ToString() end); return ok and s or nil end
local function cfg()
    return {
        each = clamp(int(setting("CARRY_EACH", 20)), 1, 200),
        most = clamp(int(setting("MAX_CARRIERS", 3)), 1, 20),
        pace = clamp(num(setting("ROAD_PACE", 76)), 10, 2000),
        perHead = clamp(num(setting("FOOD_KEPT_PER_HEAD", 1)), 0, 20),
        wait = clamp(int(setting("WAIT_DAYS", 5)), 1, 60),
    }
end
local function goodName(id)
    local g = GOOD[id]
    if g then return T(g.name) end
    return T("goods no. {n}", { n = tostring(id) })
end

-- ---------------------------------------------------------------- reading the game (plain reads, proven kinds)
local function player()
    local p = Bridge.playerPawn and Bridge.playerPawn(true)
    if valid(p) and isA(p, PAWN) then return p end
    return nil
end
-- Everything one command or one look needs: the player, the day, the player's regions (the most peopled first).
-- The objects in it are for this call only; nothing of it is kept.
local function world()
    local pl = player()
    if not pl then return nil, "no game is running" end
    local cal = API and API.view.calendar() or nil
    if not cal then return nil, "no calendar (the menu, or a loading screen)" end
    local w = { pl = pl, mine = addr(pl), day = int(cal.daysTotal), regions = {}, byPath = {}, byName = {}, byAddr = {}, cfg = cfg() }
    local ok, all = pcall(FindAllOf, "BP_Region_C")
    if ok and type(all) == "table" then
        for _, r in ipairs(all) do
            if isA(r, REGION) then
                pcall(function()
                    local own = r.ownerPawn
                    if not (valid(own) and addr(own) == w.mine) then return end
                    local e = { obj = r, addr = addr(r), path = pathOf(r), name = "?", people = 0 }
                    pcall(function() e.name = r.regionName:ToString() end)
                    pcall(function() e.people = int(r:getNumTotalPopulation()) end)
                    if e.path and e.addr then w.regions[#w.regions + 1] = e end
                end)
            end
        end
    end
    table.sort(w.regions, function(a, b) if a.people ~= b.people then return a.people > b.people end return tostring(a.path) < tostring(b.path) end)
    for _, r in ipairs(w.regions) do
        w.byPath[r.path], w.byAddr[r.addr] = r, r
        w.byName[string.lower(r.name)] = w.byName[string.lower(r.name)] or r
    end
    return w
end
-- A region of the player's by what a command or a record holds of it: its place in the list (a number), its path,
-- or its name. A record is looked up by path first and by name when the path is gone (a region's name stays; whether
-- its path stays across a load of the game has not been watched).
local function regionBy(w, key, name)
    if type(key) == "number" then return w.regions[math.floor(key)] end
    if type(key) == "string" then
        local r = w.byPath[key] or w.byName[string.lower(key)]
        if r then return r end
        local n = tonumber(key)
        if n then return w.regions[math.floor(n)] end
    end
    if type(name) == "string" then return w.byName[string.lower(name)] end
    return nil
end
-- the player's finished storehouses and granaries, by region: one pass over the buildings, once a call.
-- { obj (this call only), path, bt, pantry (a granary), x, y }
local function storesOf(w, reg)
    if not w.stores then
        w.stores = {}
        local ok, all = pcall(FindAllOf, "SMBuildingMaster")
        if ok and type(all) == "table" then
            for _, b in ipairs(all) do
                if isA(b, BUILDING) then
                    pcall(function()
                        local bt = int(b.Data.bType)
                        local pantry = K.GRANARY[bt] == true
                        if not pantry and not K.STOREHOUSE[bt] then return end
                        local own = b.ownerPawn
                        if not (valid(own) and addr(own) == w.mine) then return end
                        if b.Data.constructed == false then return end
                        local r = b.Region
                        if not valid(r) then return end
                        local ra = addr(r)
                        if not (ra and w.byAddr[ra]) then return end
                        local l = b:K2_GetActorLocation()
                        local e = { obj = b, path = pathOf(b), bt = bt, pantry = pantry, x = num(l.X), y = num(l.Y) }
                        if not e.path then return end
                        w.stores[ra] = w.stores[ra] or {}
                        table.insert(w.stores[ra], e)
                    end)
                end
            end
        end
        for _, list in pairs(w.stores) do table.sort(list, function(a, b) return a.path < b.path end) end
    end
    return w.stores[reg.addr] or {}
end
-- a store of the region for goods of one kind: the one named (by path) when it is of that kind, else the first of
-- that kind; with any = true a store of the other kind serves when there is none of the right one
local function storeFor(w, reg, pantry, path, any)
    local first, other = nil, nil
    for _, s in ipairs(storesOf(w, reg)) do
        if s.pantry == pantry then
            if path and s.path == path then return s end
            first = first or s
        else
            other = other or s
        end
    end
    return first or (any and other or nil)
end
local function stockOf(regionObj, item, free)
    local ok, n = pcall(function() return tonumber(regionObj:getStockOfGood(item, free == true, false)) end)
    return (ok and n and n > 0) and math.floor(n) or 0
end
local function foodOf(reg)
    local t = 0
    for _, i in ipairs(K.EDIBLE) do t = t + stockOf(reg.obj, i, false) end
    return t
end
-- The item table's own word on where a good is kept: 0 a storehouse, 2 a granary, anything else is not for carrying.
-- Read once a session for each good; without the table the list's own flag stands.
local function itemsTable()
    local t = lookup(S.itemsPath)
    if t then return t end
    if S.itemsTried and os.time() - S.itemsTried < 60 then return nil end
    S.itemsTried = os.time()
    local ok, all = pcall(FindAllOf, "DataTable")
    if ok and type(all) == "table" then
        for _, x in ipairs(all) do
            if valid(x) then
                local p = pathOf(x)
                if p and p:sub(-#K.ITEMS_TABLE) == K.ITEMS_TABLE then S.itemsPath = p; return x end
            end
        end
    end
    return nil
end
local function kindOf(id)
    local g = GOOD[id]
    if not g then return nil end
    if S.kind[id] == nil then
        local k = g.pantry and ST_PANTRY or ST_GENERIC
        pcall(function()
            local t = itemsTable()
            local r = t and t:FindRow(tostring(id)) or nil
            local st = r and tonumber(r.storageType) or nil
            if st then k = math.floor(st) end
        end)
        S.kind[id] = k
    end
    return S.kind[id]
end
-- A store's free room for goods of one kind. By the building's own two numbers (plain field reads, as provisions
-- reads them); nil when they do not say (no limit of that kind). Once PROVEN.room, the game's own answer, which also
-- counts goods on their way in and goods being made.
local function roomByFields(b, pantry)
    local ok, lim, held = pcall(function()
        if pantry then return tonumber(b.storageLimitPantry), tonumber(b.numStoredPantry) end
        return tonumber(b.storageLimitGeneric), tonumber(b.numStoredGeneric)
    end)
    if not ok or not lim or not held or lim <= 0 or held < 0 then return nil, lim, held end
    return math.max(0, math.floor(lim - held)), lim, held
end
local function roomByGame(b, pantry)
    local ok, n = pcall(function() return tonumber(b:GetStorageSpaceLeft(pantry and ST_PANTRY or ST_GENERIC, true, true)) end)
    if ok and n then return math.max(0, math.floor(n)) end
    return nil
end
local function roomOf(b, pantry)
    if PROVEN.room == true then
        local n = roomByGame(b, pantry)
        if n then return n end
    end
    return (roomByFields(b, pantry))
end
-- the families of a region that are free to carry, and where the number comes from
local function freeFamilies(reg)
    if PROVEN.families == true then
        local ok, n = pcall(function() return tonumber(reg.obj:getNumUnassignedFamilies()) end)
        if ok and n then return math.max(0, math.floor(n)), "the game's count of families without work" end
    end
    return K.CARRIERS_UNPROVEN, "one family reckoned for each region (the game's count is not proven yet)"
end
-- What the region's rallied squads need at home, by the provisions plugin's own last look (its session table: plain
-- values it writes for its status; nothing of the game is read here). A squad counts for the region it calls home,
-- or stands in while at home: its rations for one day times K.ARMY_DAYS.
local function armyShare(reg, day)
    local P = Bridge.G and Bridge.G.provisions
    if type(P) ~= "table" or type(P.seen) ~= "table" then return 0 end
    if math.abs(num(P.seenDay) - num(day)) > K.ARMY_FRESH_DAYS then return 0 end
    local n = 0
    for _, e in ipairs(P.seen) do
        if type(e) == "table" and (e.home == reg.name or (e.where == "at home" and e.region == reg.name)) then
            n = n + num(e.rationsADay) * K.ARMY_DAYS
        end
    end
    return math.floor(n)
end

-- ---------------------------------------------------------------- the records (per map, in the plugin's store)
-- L = { seq, loads = { load ... }, orders = { order ... }, totals = { ... }, log = { ... }, held (the steps' own) }
-- load  = { id, item, n (what is still carried), sent, from, fromName, to, toName, store (the store it left, a path),
--           leftDay, days, eta, carriers, state = "out" | "waiting" | "back" | "home", waitSince, freeDay, how }
-- order = { id, from, fromName, to, toName, item, amount, keep, untilN, every, nextDay, sent, fails, lastWhy, off }
local function data()
    local d = API.store.get()
    d.v = d.v or 1
    if type(d.levels) ~= "table" then d.levels = {} end
    local name = (Bridge.levelName and Bridge.levelName()) or "?"
    if type(d.levels[name]) ~= "table" then d.levels[name] = {} end
    local L = d.levels[name]
    if type(L.loads) ~= "table" then L.loads = {} end
    if type(L.orders) ~= "table" then L.orders = {} end
    if type(L.totals) ~= "table" then L.totals = {} end
    if type(L.log) ~= "table" then L.log = {} end
    L.seq = int(L.seq)
    return L
end
local function save() S.dirty = false; if API then pcall(API.store.save) end end
local function tally(L, key, n) L.totals[key] = num(L.totals[key]) + num(n) end
local function logLine(L, day, text)
    L.log[#L.log + 1] = "day " .. tostring(day) .. ": " .. tostring(text)
    while #L.log > K.LOG_MAX do table.remove(L.log, 1) end
    S.dirty = true
end
-- the families of a region that are out with a load (there, waiting, back, or walking home)
local function busyCarriers(L, reg)
    local n = 0
    for _, l in ipairs(L.loads) do
        if type(l) == "table" and (l.from == reg.path or l.fromName == reg.name) then n = n + int(l.carriers) end
    end
    return n
end
local function onRoadTo(L, reg, item)
    local n = 0
    for _, l in ipairs(L.loads) do
        if type(l) == "table" and l.item == item and (l.state == "out" or l.state == "waiting") and (l.to == reg.path or l.toName == reg.name) then n = n + int(l.n) end
    end
    return n
end
local function onRoadFrom(L, reg)
    local n = 0
    for _, l in ipairs(L.loads) do
        if type(l) == "table" and l.state ~= "home" and (l.from == reg.path or l.fromName == reg.name) then n = n + int(l.n) end
    end
    return n
end

-- ---------------------------------------------------------------- the rule
-- The amount of one load is the smallest of its limits. q = { asked, free (stock no other task has a claim on),
-- total, keep, carriers (families free now), most (families a load), each (what one carries), and for food:
-- foodTotal, foodFloor; for an order with a target: untilN, destStock, onRoad }. Returns the amount, the name of the
-- limit that says no (when the amount is 0) and every limit as a number. Pure: no game call.
local function reckon(q)
    local lim = {
        asked = math.floor(num(q.asked)),
        free = math.floor(num(q.free)),
        keep = math.floor(num(q.total) - num(q.keep)),
        carry = math.floor(math.max(0, math.min(num(q.carriers), num(q.most))) * num(q.each)),
    }
    if q.food then lim.food = math.floor(num(q.foodTotal) - num(q.foodFloor)) end
    if q.untilN then lim.target = math.floor(num(q.untilN) - num(q.destStock) - num(q.onRoad)) end
    local n = math.huge
    for _, v in pairs(lim) do if v < n then n = v end end
    n = math.max(0, math.floor(n))
    local why = nil
    if n <= 0 then
        -- the reason told is the first of these that says no
        if lim.asked <= 0 then why = "asked"
        elseif num(q.total) <= 0 then why = "none"
        elseif lim.free <= 0 then why = "reserved"
        elseif lim.keep <= 0 then why = "keep"
        elseif lim.food and lim.food <= 0 then why = "food"
        elseif lim.target and lim.target <= 0 then why = "target"
        else why = "carry" end
    end
    return n, why, lim
end
-- why a sending is refused, in plain words for a command's answer
local WHY = {
    asked = "no amount was asked for", none = "the region has none of it", reserved = "all of it is reserved for other work",
    keep = "no more than the amount to keep is there", food = "the last food stays: the people's floor and the army's rations",
    target = "the other region has its target already", carry = "no family is free to carry",
    same = "the two regions are the same", nofrom = "the region to send from is not one of yours", noto = "the region to send to is not one of yours",
    nogood = "not a good a family can carry between regions", nostorehere = "no finished storehouse or granary in the region to send from",
    nostorethere = "no finished store of the right kind in the region to send to", many = "too many loads are on the road already",
    nottaken = "the goods could not be taken from the stores", rest = "taking goods rests after misses: carrying_step retry",
    notyet = "not proven in play yet", off = "carrying is switched off in its settings",
}
-- the same for the player, as one quiet sentence on the panel
local function whyWords(key, a)
    if key == "none" then return T("There is none of it here.") end
    if key == "reserved" then return T("All of it is spoken for.") end
    if key == "keep" then return T("No more than you keep here.") end
    if key == "food" then return T("The last food stays here.") end
    if key == "target" then return T("They have enough of it there.") end
    if key == "carry" then return T("No family is free to carry.") end
    if key == "nostorehere" then return T("There is no finished store here to take it from.") end
    if key == "nostorethere" then return T("{region} has no finished store for it.", a) end
    if key == "many" then return T("Too many loads are on the road.") end
    if key == "notyet" then return T("Not in force yet.") end
    return T("Nothing can be sent now.")
end
-- The plan of one sending, made fresh from the game: no change yet.
-- o = { from, fromName, to, toName, item, amount, keep, untilN, store (the store to take from, a path) }
-- Returns p (plain values: ok, why, n, days, carriers, limits ...) and x (the objects, for this call only).
local function plan(w, L, o)
    local c = w.cfg
    local item = math.floor(num(o.item))
    local p = { ok = false, item = item, good = GOOD[item] and GOOD[item].name or nil, asked = o.amount == nil and K.MOST or math.max(0, int(o.amount)), keep = math.max(0, int(o.keep)) }
    local from, to = regionBy(w, o.from, o.fromName), regionBy(w, o.to, o.toName)
    if not from then p.why = "nofrom"; return p end
    if not to then p.why = "noto"; return p end
    p.from, p.fromName, p.to, p.toName = from.path, from.name, to.path, to.name
    if from.addr == to.addr then p.why = "same"; return p end
    local kind = kindOf(item)
    if kind ~= ST_PANTRY and kind ~= ST_GENERIC then p.why = "nogood"; return p end
    local pantry = kind == ST_PANTRY
    p.kept = pantry and "granary" or "storehouse"
    local src = storeFor(w, from, pantry, o.store, true)
    if not src then p.why = "nostorehere"; return p end
    local dst = storeFor(w, to, pantry, nil, false)
    if not dst then p.why = "nostorethere"; return p end
    p.metres = math.floor(math.sqrt((src.x - dst.x) ^ 2 + (src.y - dst.y) ^ 2) / 100)
    p.days = clamp(math.ceil(p.metres / c.pace), 1, K.MAX_DAYS)
    local free, from_how = freeFamilies(from)
    local busy = busyCarriers(L, from)
    local q = { asked = p.asked, free = stockOf(from.obj, item, true), total = stockOf(from.obj, item, false), keep = p.keep,
        carriers = math.max(0, free - busy), most = c.most, each = c.each }
    if K.IS_EDIBLE[item] then
        q.food, q.foodTotal = true, foodOf(from)
        p.foodForPeople, p.foodForArmy = math.ceil(from.people * c.perHead), armyShare(from, w.day)
        q.foodFloor = p.foodForPeople + p.foodForArmy
    end
    if o.untilN ~= nil then q.untilN, q.destStock, q.onRoad = math.max(0, int(o.untilN)), stockOf(to.obj, item, false), onRoadTo(L, to, item) end
    local n, why, lim = reckon(q)
    p.stock, p.stockFree, p.foodInRegion, p.familiesFree, p.familiesOut, p.familiesFrom = q.total, q.free, q.foodTotal, free, busy, from_how
    p.limits = lim
    if n > 0 and #L.loads >= K.MAX_LOADS then n, why = 0, "many" end
    p.n, p.why = n, why
    p.carriers = n > 0 and math.ceil(n / c.each) or 0
    p.ok = n > 0
    return p, { from = from, to = to, src = src, dst = dst, pantry = pantry }
end
-- goods out of a region's stores: the proven call, with the stock read before and after, because the call itself
-- takes what there is even when it answers no. Returns what really left, the error if the call threw, before, after.
local function take(reg, storeObj, item, n)
    local before = stockOf(reg.obj, item, false)
    blog("about to call region:consumeGood(" .. item .. ", " .. n .. ", store, false, true, false) in " .. tostring(reg.name))
    local ok, e = pcall(function() reg.obj:consumeGood(item, n, storeObj, false, true, false) end)
    local after = stockOf(reg.obj, item, false)
    return clamp(before - after, 0, n), (not ok) and tostring(e) or nil, before, after
end
-- goods into one store: the proven call, read back the same way
local function give(reg, storeObj, item, n)
    local before = stockOf(reg.obj, item, false)
    blog("about to call store:addToInventory({ Type = " .. item .. ", amt = " .. n .. " }) in " .. tostring(reg.name))
    local ok, e = pcall(function() storeObj:addToInventory({ Type = item, amt = n }) end)
    local after = stockOf(reg.obj, item, false)
    return clamp(after - before, 0, n), (not ok) and tostring(e) or nil, before, after
end
-- One load sets out. Returns the load, or nil and the plan that says why not.
local function send(w, L, o, how)
    local p, x = plan(w, L, o)
    if not p.ok then return nil, p end
    if not ready() then p.ok, p.why = false, "notyet"; return nil, p end
    if setting("ENABLED", true) == false then p.ok, p.why = false, "off"; return nil, p end
    if S.rest.take then p.ok, p.why = false, "rest"; return nil, p end
    local got, threw, before, after = take(x.from, x.src.obj, p.item, p.n)
    if threw or got < p.n then
        miss("take", "consumeGood(" .. p.item .. ", " .. p.n .. ") in " .. x.from.name .. ": the stock went from " .. before .. " to " .. after .. (threw and (" (" .. threw .. ")") or ""))
    else
        good("take")
    end
    if got <= 0 then p.ok, p.why = false, "nottaken"; return nil, p end
    L.seq = L.seq + 1
    local load = { id = "c" .. L.seq, item = p.item, n = got, sent = got, from = x.from.path, fromName = x.from.name, to = x.to.path, toName = x.to.name,
        store = x.src.path, leftDay = w.day, days = p.days, eta = w.day + p.days, carriers = math.ceil(got / w.cfg.each), state = "out", how = how }
    L.loads[#L.loads + 1] = load
    tally(L, "sent", got)
    tally(L, "loads", 1)
    logLine(L, w.day, got .. " " .. tostring(p.good) .. " left " .. x.from.name .. " for " .. x.to.name .. ": " .. p.days .. " days on the road, " .. load.carriers .. " families (" .. tostring(how) .. ")")
    save()                    -- at once: from now on the goods are nowhere but in these records
    return load, p
end
-- A load's goods into the stores of one region, as far as they have room; with crowded = true the rest goes in
-- whatever the room (home again: rather over a limit than lost) and a store of the other kind serves when there is
-- none of the right one. Each give is read back; a give that did less than asked stops the look. True when nothing
-- is left to put in.
local function putIn(w, reg, load, crowded)
    local pantry = kindOf(load.item) == ST_PANTRY
    local list = {}
    for _, s in ipairs(storesOf(w, reg)) do
        if s.pantry == pantry then list[#list + 1] = { s = s, room = roomOf(s.obj, pantry), first = (crowded and s.path == load.store) and 1 or 0 } end
    end
    if #list == 0 and crowded then
        for _, s in ipairs(storesOf(w, reg)) do list[#list + 1] = { s = s, first = 0 } end
    end
    if #list == 0 then return false, "nostore" end
    -- home again: the store the load left comes first. Then the most room; a store whose numbers say nothing last.
    table.sort(list, function(a, b)
        if a.first ~= b.first then return a.first > b.first end
        local ra, rb = a.room or -1, b.room or -1
        if ra ~= rb then return ra > rb end
        return a.s.path < b.s.path
    end)
    local function into(e, amt)
        if amt <= 0 then return true end
        local got, threw, before, after = give(reg, e.s.obj, load.item, amt)
        if got > 0 then load.n = int(load.n) - got; S.dirty = true end
        if threw or got < amt then
            miss("give", "addToInventory(" .. load.item .. ", " .. amt .. ") in " .. reg.name .. ": the stock went from " .. before .. " to " .. after .. (threw and (" (" .. threw .. ")") or ""))
            return false
        end
        good("give")
        return true
    end
    for _, e in ipairs(list) do
        if int(load.n) > 0 then
            local amt = e.room == nil and int(load.n) or math.min(int(load.n), e.room)
            if not into(e, amt) then return false, "miss" end
        end
    end
    if int(load.n) > 0 and crowded then
        if not into(list[1], int(load.n)) then return false, "miss" end
    end
    return int(load.n) <= 0, "full"
end
local function canGive() return PROVEN.give == true and not S.rest.give end
-- one load, one look: arrive, wait, turn back, come home
local function stepLoad(w, L, load, i)
    local day, name = w.day, goodName(load.item)
    if load.state == "home" then
        if day >= num(load.freeDay) then table.remove(L.loads, i); S.dirty = true end
        return
    end
    if not canGive() then return end                     -- the load waits where it is, untouched
    if (load.state == "out" and day >= num(load.eta)) or load.state == "waiting" then
        local to = regionBy(w, load.to, load.toName)
        local done, why, n0 = false, "gone", int(load.n)
        if to then done, why = putIn(w, to, load, false) end
        if n0 > int(load.n) then tally(L, "delivered", n0 - int(load.n)) end
        if done then
            logLine(L, day, int(load.sent) .. " " .. name .. " from " .. tostring(load.fromName) .. " reached the stores of " .. tostring(load.toName))
            load.state, load.n, load.freeDay = "home", 0, day + int(load.days)
        elseif why ~= "miss" then
            if load.state ~= "waiting" then
                load.state, load.waitSince = "waiting", day
                logLine(L, day, int(load.n) .. " " .. name .. " wait at " .. tostring(load.toName) .. ": " .. (to and "no room in its stores" or "the region is no longer yours"))
            end
            if not to or day >= num(load.waitSince) + w.cfg.wait then
                load.state, load.eta = "back", day + int(load.days)
                logLine(L, day, int(load.n) .. " " .. name .. " are carried back to " .. tostring(load.fromName))
            end
            S.dirty = true
        end
        return
    end
    if load.state == "back" and day >= num(load.eta) then
        local n0 = int(load.n)
        local from, to = regionBy(w, load.from, load.fromName), regionBy(w, load.to, load.toName)
        local done = false
        if from then done = putIn(w, from, load, true) end
        if not done and not from and to then done = putIn(w, to, load, true) end
        if done then
            tally(L, "returned", n0)
            logLine(L, day, n0 .. " " .. name .. " came back to the stores of " .. tostring(from and load.fromName or load.toName))
            table.remove(L.loads, i)
        else
            load.eta, load.stranded = day + 1, true            -- no store at either end: kept, and tried again tomorrow
        end
        S.dirty = true
    end
end
-- the standing orders that are due
local HARD = { nofrom = true, noto = true, same = true, nogood = true }
local function ordersLook(w, L)
    for _, o in ipairs(L.orders) do
        if type(o) == "table" and not o.off and w.day >= num(o.nextDay) then
            local ok, load, p = pcall(send, w, L, { from = o.from, fromName = o.fromName, to = o.to, toName = o.toName, item = o.item,
                amount = o.amount, keep = o.keep, untilN = o.untilN }, "order " .. tostring(o.id))
            if ok and load then
                o.fails, o.lastWhy, o.sent, o.lastDay, o.nextDay = 0, nil, num(o.sent) + 1, w.day, w.day + math.max(1, int(o.every))
            else
                local why = ok and (type(p) == "table" and p.why or "?") or tostring(load)
                o.lastWhy, o.nextDay = WHY[why] or why, w.day + K.ORDER_RETRY_DAYS
                if not ok or HARD[why] then o.fails = num(o.fails) + 1 end
                if num(o.fails) >= K.ORDER_MAX_FAILS then
                    o.off = true
                    logLine(L, w.day, "standing order " .. tostring(o.id) .. " was switched off: " .. tostring(o.lastWhy))
                end
            end
            S.dirty = true
        end
    end
end
-- Once for each new game day (and at once after a load of the game or a jump of the calendar): the loads, then the
-- orders. With no load and no order nothing of the game is read.
local function dayLook(day)
    S.lastDay = day
    if S.rest.day or not API then return end
    local L = data()
    if #L.loads == 0 and #L.orders == 0 then return end
    local w = world()
    if not w then S.lastDay = nil; return end
    for i = #L.loads, 1, -1 do
        local load = L.loads[i]
        if type(load) ~= "table" then table.remove(L.loads, i)
        else
            local ok, e = pcall(stepLoad, w, L, load, i)
            if not ok then S.error = os.date("%H:%M:%S ") .. "load " .. tostring(load.id) .. ": " .. tostring(e) end
        end
    end
    if ready() and setting("ENABLED", true) ~= false then ordersLook(w, L) end
    if S.dirty then save() end
end
local function tick()
    local cal = API and API.view.calendar() or nil
    if not cal then return end
    local day = int(cal.daysTotal)
    if day == S.lastDay then return end
    local ok, e = pcall(dayLook, day)
    if not ok then
        S.dayFails = (S.dayFails or 0) + 1
        S.error = os.date("%H:%M:%S ") .. "day: " .. tostring(e)
        if S.dayFails >= 5 then S.rest.day = tostring(e) end
    else
        S.dayFails = 0
    end
end

-- ---------------------------------------------------------------- the line on a storehouse's own panel
-- Everything here runs only while uiOn(): PROVEN.panel with take and give proven, or the step panel_once.
local function uiOn()
    if not API then return false end
    if S.ui.byStep == true then return true end
    return PROVEN.panel == true and ready() and setting("ENABLED", true) ~= false and setting("PANEL_LINE", true) ~= false
end
local function later(fn)
    local function run() local ok, e = pcall(fn); if not ok then S.ui.error = tostring(e) end end
    if Bridge.after and Bridge.mainVersion and Bridge.mainVersion >= 2 then Bridge.after(0, run) else run() end
end
-- the building panels: found by class at most every FIND_S seconds, by their remembered paths in between
local function uiPanels()
    local U, now = S.ui, os.clock()
    if U.panelPaths and now - (U.panelsAt or 0) < UI.FIND_S then
        local list, whole = {}, true
        for _, p in ipairs(U.panelPaths) do
            local o = lookup(p)
            if o then list[#list + 1] = o else whole = false end
        end
        if whole then return list end
    end
    local list, paths = {}, {}
    local ok, all = pcall(FindAllOf, UI.PANEL)
    if ok and type(all) == "table" then
        for _, inv in ipairs(all) do
            local p = pathOf(inv)
            if p then list[#list + 1] = inv; paths[#paths + 1] = p end
        end
    end
    U.panelPaths, U.panelsAt = paths, now
    return list
end
-- the storehouse or granary a panel shows, if it is the player's own and finished: { path, bt, pantry, regAddr }
local function panelStore(inv, mine)
    local st = nil
    pcall(function()
        local b = inv.building
        if not isA(b, BUILDING) then return end
        local bt = int(b.Data.bType)
        local pantry = K.GRANARY[bt] == true
        if not pantry and not K.STOREHOUSE[bt] then return end
        if b.Data.constructed == false then return end
        local own = b.ownerPawn
        if not (valid(own) and addr(own) == mine) then return end
        local r = b.Region
        if not valid(r) then return end
        local p = pathOf(b)
        if p then st = { path = p, bt = bt, pantry = pantry, regAddr = addr(r) } end
    end)
    return st
end
-- a plain widget of the engine's own kind, made into the panel (the traders' way on the Trade tab's rows)
local function uiNew(kind, inv)
    local c = lookup(UI.CLASS[kind])
    if not c then return nil end
    local outer = inv
    pcall(function() local t = inv.WidgetTree; if valid(t) then outer = t end end)
    local ok, x = pcall(StaticConstructObject, c, outer)
    if ok and valid(x) then return x end
    return nil
end
local function uiSetText(tb, s)
    local ok, cur = pcall(function() return tb:GetText():ToString() end)
    if not ok or cur ~= s then pcall(function() tb:SetText(FText(s)) end) end
end
local function uiShow(wdg, vis) pcall(function() if wdg:GetVisibility() ~= vis then wdg:SetVisibility(vis) end end) end
-- Our block: a VerticalBox of two: the line (a HorizontalBox of UI.PARTS) and the sentence under it. The texts take
-- the lettering of the panel's own quiet text and stand back a little; the buttons are the game's own text button.
local function uiMake(inv, hostName)
    local lib, cls = lookup(UI.LIB), lookup(UI.BUTTON)
    local okp, pc = pcall(FindFirstOf, "PlayerController")
    if not (lib and cls and okp and valid(pc)) then return nil, "no widget library, button class or player controller" end
    local host = nil
    pcall(function() local h = inv[hostName or UI.HOST]; if valid(h) then host = h end end)
    if not host then return nil, "the panel has no " .. tostring(hostName or UI.HOST) end
    local block, line = uiNew("VerticalBox", inv), uiNew("HorizontalBox", inv)
    if not (block and line) then return nil, "the line could not be made" end
    local font, colour = nil, nil
    pcall(function() local src = inv[UI.FONT_FROM]; font = src.Font; colour = src.ColorAndOpacity end)
    local function text(quiet, minWidth)
        local t = uiNew("TextBlock", inv)
        if not t then return nil end
        -- (the size is changed on our own text's copy of the font, never on the game's)
        pcall(function() if font then t:SetFont(font); local f = t.Font; f.Size = UI.FONT; t:SetFont(f) end end)
        pcall(function() if colour then t:SetColorAndOpacity(colour) end end)
        if quiet then pcall(function() t:SetRenderOpacity(0.8) end) end
        if minWidth then pcall(function() t:SetMinDesiredWidth(minWidth) end) end
        return t
    end
    local function button(label)
        local b = lib:Create(pc, cls, pc)
        if not valid(b) then return nil end
        pcall(function() b.FontSize = UI.FONT end)
        pcall(function()
            local tb = b.TextBlock
            local f = tb.Font
            if math.floor(num(f.Size)) ~= UI.FONT then f.Size = UI.FONT; tb:SetFont(f) end
            uiSetText(tb, label)
            -- the game's text button is never narrower than 300 (a SizeBox inside it): too wide for one sign
            local sb = b.Button_35:GetChildAt(0)
            if className(sb) == "SizeBox" and num(sb.MinDesiredWidth) > 1 then sb:SetMinDesiredWidth(0) end
        end)
        return b
    end
    local parts = { text(true), button("-"), text(false, 30), button("+"), button("<"), text(false, 90), button(">"),
        text(true), text(false, 70), button(">"), button(T("Send")) }
    for k = 1, UI.PARTS do if not parts[k] then return nil, "a piece of the line could not be made" end end
    for k = 1, UI.PARTS do
        local slot = line:AddChild(parts[k])
        if valid(slot) then pcall(function() slot:SetPadding({ Left = 3, Top = 0, Right = 3, Bottom = 0 }); slot:SetVerticalAlignment(2) end) end
    end
    local status = text(true)
    if not status then return nil, "the sentence could not be made" end
    block:AddChild(line)
    local ss = block:AddChild(status)
    if valid(ss) then pcall(function() ss:SetHorizontalAlignment(2); ss:SetPadding({ Left = 0, Top = 2, Right = 0, Bottom = 0 }) end) end
    local slot = host:AddChild(block)
    if valid(slot) then
        pcall(function()
            slot:SetHorizontalAlignment(2)           -- centred
            slot:SetVerticalAlignment(3)             -- at the foot
            slot:SetPadding({ Left = 12, Top = 4, Right = 12, Bottom = 6 })
        end)
    end
    return block
end
-- the goods of a store's kind that the region has free stock of, in the list's order
local function goodsHere(reg, pantry)
    local out = {}
    for _, g in ipairs(GOODS) do
        local id = g.id
        local k = kindOf(id)
        if ((pantry and k == ST_PANTRY) or (not pantry and k == ST_GENERIC)) and stockOf(reg.obj, id, true) > 0 then out[#out + 1] = id end
    end
    return out
end
-- What the line on one store's panel says now, as plain values; nil when it has nothing to say (one region only,
-- or nothing here to send and nothing on the road from here).
local function uiView(w, st, now)
    local U = S.ui
    local reg = w.byAddr[st.regAddr or 0]
    if not reg then return nil end
    local dests = {}
    for _, r in ipairs(w.regions) do if r.addr ~= reg.addr then dests[#dests + 1] = r end end
    if #dests == 0 then return nil end
    local sel = U.sel[st.path]
    if not sel then sel = {}; U.sel[st.path] = sel end
    if not sel.goods or now - num(sel.goodsAt) >= UI.GOODS_S then sel.goods, sel.goodsAt, sel.planAt = goodsHere(reg, st.pantry), now, nil end
    local to = nil
    for _, r in ipairs(dests) do if r.name == sel.toName then to = r end end
    if not to then to = dests[1]; sel.toName, sel.planAt = to.name, nil end
    local has = false
    for _, g in ipairs(sel.goods) do if g == sel.item then has = true end end
    if not has then sel.item, sel.planAt = sel.goods[1], nil end
    local L = data()
    local road = onRoadFrom(L, reg)
    if not sel.item and road <= 0 and not (sel.flash and now < num(sel.flashUntil)) then return nil end
    local v = { store = st.path, from = reg.path, fromName = reg.name, to = to.path, toName = to.name, item = sel.item,
        several = #dests > 1, kinds = #sel.goods, max = 0, n = 0, dests = {} }
    for i, r in ipairs(dests) do v.dests[i] = r.name end
    if sel.item then
        if not sel.planAt or now - sel.planAt >= UI.GOODS_S then
            local p = plan(w, L, { from = reg.path, fromName = reg.name, to = to.path, toName = to.name, item = sel.item, store = st.path })
            sel.max, sel.why, sel.days, sel.planAt = p.ok and p.n or 0, p.why, p.days, now
        end
        v.max, v.days = int(sel.max), sel.days
        if v.max > 0 then
            sel.n = clamp(int(sel.n or UI.DEFAULT_N), 1, v.max)
            v.n = sel.n
        end
    end
    if sel.flash and now < num(sel.flashUntil) then v.words = sel.flash
    elseif sel.item and v.max <= 0 then v.words = whyWords(sel.why, { region = to.name })
    elseif sel.item then
        v.words = T("{days} days on the road to {region}.", { days = tostring(v.days), region = to.name })
    else v.words = "" end
    if road > 0 and not (sel.flash and now < num(sel.flashUntil)) then
        v.words = (v.words ~= "" and (v.words .. " ") or "") .. T("On the road from here: {n}.", { n = tostring(road) })
    end
    return v
end
-- write the view into our block; returns the entry the presses are read from (paths and plain values only)
local function uiFill(block, v)
    local a = nil
    pcall(function()
        local line, status = block:GetChildAt(0), block:GetChildAt(1)
        local k = {}
        for i = 0, UI.PARTS - 1 do k[i] = line:GetChildAt(i) end
        uiShow(line, v.item and VIS_SELF or VIS_COLLAPSED)
        uiSetText(status, v.words or "")
        uiShow(status, (v.words and v.words ~= "") and VIS_SELF or VIS_COLLAPSED)
        if v.item then
            uiSetText(k[0], T("Send"))
            uiSetText(k[2], tostring(v.n))
            uiSetText(k[5], goodName(v.item))
            uiSetText(k[7], T("to"))
            uiSetText(k[8], v.toName)
            local can = v.max > 0
            uiShow(k[1], can and VIS_VISIBLE or VIS_COLLAPSED); uiShow(k[3], can and VIS_VISIBLE or VIS_COLLAPSED)
            uiShow(k[4], v.kinds > 1 and VIS_VISIBLE or VIS_COLLAPSED); uiShow(k[6], v.kinds > 1 and VIS_VISIBLE or VIS_COLLAPSED)
            uiShow(k[9], v.several and VIS_VISIBLE or VIS_COLLAPSED)
            -- dimmed, not hidden, when nothing can go: the sentence under the line says why
            local want = can and 1 or 0.45
            if math.abs(num(k[10]:GetRenderOpacity()) - want) > 0.01 then k[10]:SetRenderOpacity(want) end
        end
        a = { store = v.store, from = v.from, fromName = v.fromName, to = v.to, toName = v.toName, item = v.item, n = v.n, max = v.max,
            kinds = v.kinds, several = v.several, dests = v.dests,
            minus = pathOf(k[1]), plus = pathOf(k[3]), prev = pathOf(k[4]), next = pathOf(k[6]), nextTo = pathOf(k[9]), act = pathOf(k[10]),
            count = pathOf(k[2]) }
    end)
    if a and a.minus and a.plus and a.act then return a end
    return nil
end
-- our blocks off every panel (the plugin stops, the step is undone, the line is switched off)
local function uiSweep()
    local U, n = S.ui, 0
    for _, bp in pairs(U.blocks) do
        local b = lookup(bp)
        if b then pcall(function() b:RemoveFromParent() end); n = n + 1 end
    end
    U.blocks, U.active, U.was, U.hold, U.pressed, U.dirty = {}, {}, {}, nil, nil, false
    return n
end
local function uiLook(now)
    local U = S.ui
    if not uiOn() then
        if U.dirty then uiSweep() end
        U.active = {}
        return
    end
    -- (the regions are read only when an open panel shows a store of the player's: any other panel costs one look
    -- at its building)
    local pl = player()
    local mine = pl and addr(pl) or nil
    local w, active, seen = nil, {}, {}
    for _, inv in ipairs(uiPanels()) do
        local okp, e = pcall(function()
            local pp = pathOf(inv)
            if not pp then return end
            seen[pp] = true
            local block = lookup(U.blocks[pp])
            local st, v = nil, nil
            if mine and inv:IsVisible() then
                st = panelStore(inv, mine)
                if st then w = w or world() end
                if st and w then v = uiView(w, st, now) end
            end
            if not v then
                if block then uiShow(block, VIS_COLLAPSED) end
                return
            end
            if not (block and valid(block:GetParent())) then
                local why
                block, why = uiMake(inv, U.host)
                if not block then U.error = why; return end
                U.blocks[pp], U.made, U.dirty = pathOf(block), (U.made or 0) + 1, true
            end
            uiShow(block, VIS_SELF)
            local a = uiFill(block, v)
            if a then active[#active + 1] = a end
        end)
        if not okp then U.error = tostring(e) end
    end
    for pp in pairs(U.blocks) do if not seen[pp] then U.blocks[pp] = nil end end
    U.active = active
end
-- a click on Send: one load, by the rule; the sentence under the line says what happened
local function uiSend(a)
    local U = S.ui
    local sel = U.sel[a.store]
    if not sel then return end
    local words
    local w = world()
    if not w then return end
    local ok, load, p = pcall(send, w, data(), { from = a.from, fromName = a.fromName, to = a.to, toName = a.toName, item = a.item, amount = a.n, store = a.store }, "panel")
    if ok and load then
        words = T("Sent: {n} {item} to {region}, {days} days on the road.", { n = tostring(load.n), item = goodName(load.item), region = load.toName, days = tostring(load.days) })
    elseif ok then words = whyWords(type(p) == "table" and p.why or nil, { region = a.toName })
    else U.error = tostring(load); words = T("Nothing can be sent now.") end
    sel.flash, sel.flashUntil, sel.planAt, sel.goodsAt = words, os.clock() + UI.FLASH_S, nil, nil
    U.last, U.at = words, 0
end
-- every frame while a line shows: the presses. - and + step the amount (and go on while held); < and > choose the
-- good, the last > the region; Send is a click when it is let go with the mouse still on it.
local function uiPress(now)
    local U = S.ui
    local function state(path)
        local b = lookup(path)
        if not b then return nil end
        local ok, down, over = pcall(function() local x = b.Button_35; return x:IsPressed() == true, x:IsHovered() == true end)
        if ok then return down, over end
        return nil
    end
    for _, a in ipairs(U.active or {}) do
        local sel = U.sel[a.store]
        if sel and a.item then
            if a.max > 0 then
                for _, side in ipairs({ "minus", "plus" }) do
                    local id = a[side]
                    local down = state(id)
                    if down then
                        local by, h, go = (side == "minus" and -1 or 1) * UI.STEP, U.hold, false
                        if not h or h.id ~= id then U.hold = { id = id, since = now, last = now }; go = true
                        elseif now - h.since > 0.4 and now - h.last > 0.12 then h.last = now; go = true end
                        if go then
                            -- (from 1 the first step up goes to 5, then 10, 15 ...; the ends are 1 and the most)
                            local n = int(sel.n or a.n)
                            n = by > 0 and (math.floor(n / UI.STEP) + 1) * UI.STEP or (math.ceil(n / UI.STEP) - 1) * UI.STEP
                            sel.n = clamp(n, 1, a.max)
                            a.n = sel.n
                            local c = lookup(a.count)
                            if c then uiSetText(c, tostring(a.n)) end
                        end
                    elseif U.hold and U.hold.id == id then U.hold = nil end
                end
            end
            -- the choosers act once a press
            for _, side in ipairs({ "prev", "next", "nextTo" }) do
                local id = a[side]
                local down = state(id)
                if down and not U.was[id] then
                    if side == "nextTo" then
                        local at = 1
                        for i, name in ipairs(a.dests) do if name == a.toName then at = i end end
                        sel.toName = a.dests[at % #a.dests + 1]
                    elseif sel.goods and #sel.goods > 0 then
                        local at = 1
                        for i, g in ipairs(sel.goods) do if g == sel.item then at = i end end
                        at = side == "next" and (at % #sel.goods + 1) or ((at - 2) % #sel.goods + 1)
                        sel.item = sel.goods[at]
                    end
                    sel.planAt, sel.n, sel.flash, U.at = nil, nil, nil, 0
                end
                U.was[id] = down or nil
            end
            local down, over = state(a.act)
            if down then U.pressed = a.act
            elseif U.pressed == a.act then
                U.pressed = nil
                if over and a.max > 0 and now - (U.lastAct or 0) >= UI.GAP_S then
                    U.lastAct, U.clicks = now, (U.clicks or 0) + 1
                    local act = { store = a.store, from = a.from, fromName = a.fromName, to = a.to, toName = a.toName, item = a.item, n = a.n }
                    later(function() uiSend(act) end)
                end
            end
        end
    end
end
local function uiFrame()
    local U = S.ui
    if not API then return end
    local now = os.clock()
    if U.active and #U.active > 0 then
        local ok, e = pcall(uiPress, now)
        if not ok then U.error = tostring(e) end
    end
    if now - (U.at or 0) < UI.LOOK_S then return end
    U.at = now
    local ok, e = pcall(uiLook, now)
    if not ok then U.error = tostring(e) end
end
-- the frame function is registered only when the line is on: with the panel unproven nothing of ours runs a frame
local function uiHook(on)
    local D = Bridge.Domesday
    if not (D and D.onFrame and API) then return false end
    if on and not S.ui.hooked then
        pcall(D.onFrame, "plugin:" .. API.name, function() if API then uiFrame() end end)
        S.ui.hooked = true
    elseif not on and S.ui.hooked then
        pcall(D.onFrame, "plugin:" .. API.name, function() end)
        S.ui.hooked = false
    end
    return true
end

-- ---------------------------------------------------------------- the commands
local function loadPlain(l, day)
    local e = { id = l.id, item = l.item, good = GOOD[l.item] and GOOD[l.item].name or nil, amount = int(l.n), sent = int(l.sent), from = l.fromName, to = l.toName,
        leftDay = l.leftDay, daysOnTheRoad = l.days, families = l.carriers, state = l.state, orderedBy = l.how }
    if l.state == "out" then e.arrivesDay, e.daysLeft = l.eta, day and math.max(0, int(l.eta) - day) or nil
    elseif l.state == "waiting" then e.waitingSince = l.waitSince
    elseif l.state == "back" then e.homeDay = l.eta; e.stranded = l.stranded
    elseif l.state == "home" then e.familiesHomeDay = l.freeDay end
    return e
end
local function orderPlain(o)
    return { id = o.id, item = o.item, good = GOOD[o.item] and GOOD[o.item].name or nil, amount = o.amount, keepHere = o.keep, untilThereAre = o.untilN,
        from = o.fromName, to = o.toName, everyDays = o.every, nextDay = o.nextDay, loadsSent = num(o.sent), switchedOff = o.off == true or nil,
        lastRefusal = o.lastWhy, failures = num(o.fails) }
end
local function provenPlain()
    return { take = PROVEN.take, give = PROVEN.give, room = PROVEN.room, families = PROVEN.families, panel = PROVEN.panel }
end
local function notProven()
    local out = {}
    for _, k in ipairs({ "take", "give", "room", "families", "panel" }) do if PROVEN[k] ~= true then out[#out + 1] = k end end
    return out
end
local function cmdStatus()
    local out = { ok = true, feature = "carrying", enabled = setting("ENABLED", true) ~= false, proven = provenPlain(), ready = ready(),
        lastError = S.error or "none", last = S.last or "none", rests = {}, settings = cfg() }
    for k, v in pairs(S.rest) do out.rests[#out.rests + 1] = k .. ": " .. tostring(v) end
    if not ready() then
        out.does = "nothing by itself: it answers its commands. Not proven in play yet: " .. table.concat(notProven(), ", ")
        out.would = "once take and give are proven: a load ordered with carrying_send (or on a storehouse's panel, once the panel is proven) leaves the stores at once, is in these records for the days of the road, and goes into a store of the other region on its day"
    else
        out.does = "loads ordered by command" .. (PROVEN.panel and " or on a storehouse's panel" or "") .. " are carried by the rule; standing orders are looked at once a game day"
    end
    out.gameItself = "the pack station barters a good for a good of equal worth with a mule; it has no one-way sending"
    local cal = API and API.view.calendar() or nil
    local day = cal and int(cal.daysTotal) or nil
    out.day, out.lastDayLookedAt = day, S.lastDay
    if API then
        local L = data()
        out.loads, out.orders = {}, {}
        for _, l in ipairs(L.loads) do if type(l) == "table" then out.loads[#out.loads + 1] = loadPlain(l, day) end end
        for _, o in ipairs(L.orders) do if type(o) == "table" then out.orders[#out.orders + 1] = orderPlain(o) end end
        out.totals, out.log, out.heldByTheSteps = L.totals, L.log, L.held
    end
    local U = S.ui
    out.panel = { on = uiOn(), byStep = U.byStep == true, frameFunction = U.hooked == true, host = U.host or UI.HOST, linesShown = U.active and #U.active or 0,
        made = U.made or 0, clicks = U.clicks or 0, last = U.last or "none", error = U.error or "none" }
    return out
end
-- the order a command names: { from, to, item, amount, keep, until }; regions by name, path or their number in
-- carrying_step look_regions
local function orderArgs(args)
    return { from = args.from, to = args.to, item = tonumber(args.item) or 216, amount = args.amount ~= nil and tonumber(args.amount) or nil,
        keep = tonumber(args.keep) or 0, untilN = args["until"] ~= nil and tonumber(args["until"]) or nil }
end
local function cmdPlan(args)
    args = type(args) == "table" and args or {}
    local w, why = world()
    if not w then return { ok = false, error = why } end
    local p = plan(w, data(), orderArgs(args))
    p.reason = p.why and (WHY[p.why] or p.why) or nil
    p.note = "a plan only: nothing was taken"
    return p
end
local function cmdSend(args)
    args = type(args) == "table" and args or {}
    local w, why = world()
    if not w then return { ok = false, error = why } end
    local L = data()
    if args.go ~= true or not ready() then
        local p = plan(w, L, orderArgs(args))
        p.reason = p.why and (WHY[p.why] or p.why) or nil
        p.sent = false
        p.note = not ready() and ("nothing was taken: not proven in play yet (" .. table.concat(notProven(), ", ") .. ")") or "nothing was taken: add go = true to send it"
        return p
    end
    local load, p = send(w, L, orderArgs(args), "command")
    if not load then p.reason = WHY[p.why] or p.why; p.sent = false; return p end
    return { ok = true, sent = true, load = loadPlain(load, w.day), plan = p }
end
local function cmdOrder(args)
    args = type(args) == "table" and args or {}
    local w, why = world()
    if not w then return { ok = false, error = why } end
    local L = data()
    local o = orderArgs(args)
    if o.amount == nil or o.amount < 1 then return { ok = false, error = "a standing order needs amount = how many each time" } end
    local p = plan(w, L, o)
    if HARD[p.why or ""] or p.why == "nostorehere" then return { ok = false, error = WHY[p.why] or p.why } end
    local every = clamp(int(args.every or K.ORDER_EVERY), 1, 365)
    local would = o.amount .. " " .. tostring(p.good) .. " from " .. tostring(p.fromName) .. " to " .. tostring(p.toName) .. " every " .. every .. " days while more than " .. o.keep .. " stay"
    if args.go ~= true or not ready() then
        return { ok = true, kept = false, would = would, firstLoadNow = p.ok and p.n or 0, firstRefusal = p.why and (WHY[p.why] or p.why) or nil,
            note = not ready() and ("no order was kept: not proven in play yet (" .. table.concat(notProven(), ", ") .. ")") or "no order was kept: add go = true" }
    end
    local live = 0
    for _, x in ipairs(L.orders) do if type(x) == "table" and not x.off then live = live + 1 end end
    if live >= K.MAX_ORDERS then return { ok = false, error = "there are " .. K.MAX_ORDERS .. " standing orders already" } end
    L.seq = L.seq + 1
    local rec = { id = "o" .. L.seq, from = p.from, fromName = p.fromName, to = p.to, toName = p.toName, item = p.item, amount = o.amount, keep = o.keep,
        untilN = o.untilN, every = every, nextDay = w.day, sent = 0, fails = 0 }
    L.orders[#L.orders + 1] = rec
    logLine(L, w.day, "standing order " .. rec.id .. ": " .. would)
    save()
    return { ok = true, kept = true, order = orderPlain(rec), note = "looked at once a game day; the first load goes at the next look if the rule lets it" }
end
local function cmdOrderOff(args)
    args = type(args) == "table" and args or {}
    local L = data()
    for i, o in ipairs(L.orders) do
        if type(o) == "table" and o.id == args.id then
            table.remove(L.orders, i)
            save()
            return { ok = true, removed = orderPlain(o), note = "loads already on the road go on" }
        end
    end
    return { ok = false, error = "no standing order " .. tostring(args.id) }
end
-- a load on the road turns round: it is home after as many days as it has been out
local function cmdRecall(args)
    args = type(args) == "table" and args or {}
    local w, why = world()
    if not w then return { ok = false, error = why } end
    local L = data()
    for _, l in ipairs(L.loads) do
        if type(l) == "table" and l.id == args.id then
            if l.state ~= "out" and l.state ~= "waiting" then return { ok = false, error = "that load is " .. tostring(l.state) .. " already" } end
            local out = l.state == "waiting" and int(l.days) or clamp(w.day - int(l.leftDay), 1, int(l.days))
            l.state, l.eta = "back", w.day + out
            logLine(L, w.day, "load " .. l.id .. " was called back to " .. tostring(l.fromName))
            save()
            return { ok = true, load = loadPlain(l, w.day) }
        end
    end
    return { ok = false, error = "no load " .. tostring(args.id) }
end

-- ---------------------------------------------------------------- the steps of the watched tests
local STEPS = {
    { "look_regions", "reads only: your regions with their people, stores and the days between them, and how many other lords hold more than one region" },
    { "look_stores", "reads only: { from, to, item } two regions' stock of one good (all, and free of other claims) and every store's limit, stored and room as plain numbers" },
    { "look_room", "(go) NEW CALL building:GetStorageSpaceLeft(kind, true, true) on the stores of { region }, beside the room by the building's own two numbers" },
    { "look_families", "(go) NEW CALL region:getNumUnassignedFamilies() on each of your regions" },
    { "take_once", "(go) { from, item, amount 1 to " .. K.STEP_MAX .. " } region:consumeGood(item, n, store, false, true, false), read back; what left is held in the records, nothing is armed" },
    { "take_undo", "(go) what take_once holds goes back into the store it left (addToInventory), read back" },
    { "give_once", "(go) { to } what take_once holds goes into a store of another region (store:addToInventory), read back" },
    { "give_undo", "(go) what give_once gave is taken out of that store again (consumeGood) and is held as before" },
    { "panel_look", "reads only: the building panels that are open, the store each shows, and the parts the line could hang on" },
    { "panel_once", "(go) the line on the open storehouse or granary panel, optional { host }; it stays until panel_undo. Its Send button moves goods only once take and give are proven" },
    { "panel_undo", "(go) the line off every panel, the frame function unregistered" },
    { "retry", "(go) a part that rests after misses is woken" },
}
local function stepLookRegions(w)
    local out = { ok = true, regions = {}, roads = {} }
    local L = data()
    for i, r in ipairs(w.regions) do
        local e = { number = i, name = r.name, people = r.people, stores = {}, familiesOutWithLoads = busyCarriers(L, r) }
        for _, s in ipairs(storesOf(w, r)) do e.stores[#e.stores + 1] = (s.pantry and "granary" or "storehouse") .. " (type " .. s.bt .. ") at " .. math.floor(s.x / 100) .. "," .. math.floor(s.y / 100) end
        out.regions[i] = e
    end
    for i = 1, #w.regions do
        for j = i + 1, #w.regions do
            local a, b = w.regions[i], w.regions[j]
            for _, pantry in ipairs({ false, true }) do
                local s, d = storeFor(w, a, pantry, nil, false), storeFor(w, b, pantry, nil, false)
                if s and d then
                    local m = math.floor(math.sqrt((s.x - d.x) ^ 2 + (s.y - d.y) ^ 2) / 100)
                    out.roads[#out.roads + 1] = { from = a.name, to = b.name, between = pantry and "granaries" or "storehouses", metres = m, days = clamp(math.ceil(m / w.cfg.pace), 1, K.MAX_DAYS) }
                end
            end
        end
    end
    -- the other lords: how many regions each holds (the belief: one each)
    local held, several, lords = {}, 0, 0
    local ok, all = pcall(FindAllOf, "BP_Region_C")
    if ok and type(all) == "table" then
        for _, r in ipairs(all) do
            if isA(r, REGION) then
                pcall(function()
                    local own = r.ownerPawn
                    if not valid(own) then return end
                    local a = addr(own)
                    if a and a ~= w.mine then held[a] = (held[a] or 0) + 1 end
                end)
            end
        end
    end
    for _, n in pairs(held) do lords = lords + 1; if n > 1 then several = several + 1 end end
    out.otherLords, out.otherLordsWithSeveralRegions = lords, several
    out.note = #w.regions < 2 and "you hold one region: there is nowhere to send to" or nil
    return out
end
local function storePlain(s)
    local room, lim, held = roomByFields(s.obj, s.pantry)
    return { kind = s.pantry and "granary" or "storehouse", type = s.bt, x = math.floor(s.x / 100), y = math.floor(s.y / 100),
        limit = lim, stored = held, room = room == nil and "its numbers do not say" or room }
end
local function stepLookStores(w, args)
    local item = math.floor(tonumber(args.item) or 216)
    local from, to = regionBy(w, args.from or 1), regionBy(w, args.to or 2)
    if not from or not to then return { ok = false, error = "from and to are regions of yours: a name, or the number look_regions gives (default 1 and 2)" } end
    local out = { ok = true, item = item, good = GOOD[item] and GOOD[item].name or "not on the list", keptIn = kindOf(item) == ST_PANTRY and "granary" or (kindOf(item) == ST_GENERIC and "storehouse" or "neither") }
    for key, r in pairs({ from = from, to = to }) do
        local e = { region = r.name, people = r.people, stock = stockOf(r.obj, item, false), stockFreeOfOtherClaims = stockOf(r.obj, item, true), stores = {} }
        if K.IS_EDIBLE[item] then e.foodInAll, e.foodKeptForPeople, e.foodKeptForArmy = foodOf(r), math.ceil(r.people * w.cfg.perHead), armyShare(r, w.day) end
        for _, s in ipairs(storesOf(w, r)) do e.stores[#e.stores + 1] = storePlain(s) end
        out[key] = e
    end
    return out
end
local function heldWords(h)
    if type(h) ~= "table" or int(h.n) <= 0 then return "nothing" end
    return int(h.n) .. " of good " .. tostring(h.item) .. " from " .. tostring(h.fromName) .. (h.where == "given" and (", given to " .. tostring(h.toName)) or ", in hand")
end
local function cmdStep(args)
    args = type(args) == "table" and args or {}
    local step = args.step
    if step == nil then
        local list = {}
        for _, s in ipairs(STEPS) do list[#list + 1] = s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, proven = provenPlain(), note = "one step a request, in this order; a step marked (go) only says what it would do without go = true" }
    end
    if step == "retry" then
        if args.go ~= true then return { ok = true, would = "wake the parts that rest", rests = S.rest } end
        S.rest, S.misses, S.dayFails = {}, {}, 0
        return { ok = true, note = "every part is awake again" }
    end
    if step == "panel_undo" then
        if args.go ~= true then return { ok = true, would = "RemoveFromParent on each block of ours (" .. tostring(S.ui.made or 0) .. " made this session) and the frame function unregistered", note = "add go = true to do it" } end
        S.ui.byStep = nil
        blog("step panel_undo: about to take our blocks off the panels")
        local n = uiSweep()
        if not uiOn() then uiHook(false) end
        return { ok = true, blocksRemoved = n }
    end
    local w, why = world()
    if not w then return { ok = false, error = why } end
    local L = data()
    if step == "look_regions" then return stepLookRegions(w) end
    if step == "look_stores" then return stepLookStores(w, args) end
    if step == "look_room" then
        local reg = regionBy(w, args.region or 1)
        if not reg then return { ok = false, error = "region is one of yours: a name or the number look_regions gives" } end
        if args.go ~= true then
            return { ok = true, would = "building:GetStorageSpaceLeft(kind, true, true) on the " .. #storesOf(w, reg) .. " stores of " .. reg.name .. " (kind 2 for a granary, 0 for a storehouse); a read, new to the pack", note = "add go = true to do it" }
        end
        local out = { ok = true, region = reg.name, stores = {} }
        for _, s in ipairs(storesOf(w, reg)) do
            local e = storePlain(s)
            blog("step look_room: about to call GetStorageSpaceLeft(" .. (s.pantry and ST_PANTRY or ST_GENERIC) .. ", true, true) on a " .. e.kind .. " of " .. reg.name)
            local n = roomByGame(s.obj, s.pantry)
            e.roomByTheGame = n == nil and "the call gave no number" or n
            out.stores[#out.stores + 1] = e
        end
        out.note = "the two rooms should agree, or the game's be smaller by what is on its way in; then PROVEN.room may be set"
        return out
    end
    if step == "look_families" then
        if args.go ~= true then
            return { ok = true, would = "region:getNumUnassignedFamilies() on each of your " .. #w.regions .. " regions; a read, new to the pack", note = "add go = true to do it" }
        end
        local out = { ok = true, regions = {} }
        for _, r in ipairs(w.regions) do
            blog("step look_families: about to call getNumUnassignedFamilies() on " .. r.name)
            local okc, n = pcall(function() return tonumber(r.obj:getNumUnassignedFamilies()) end)
            out.regions[#out.regions + 1] = { region = r.name, people = r.people, familiesWithoutWork = (okc and n) or ("the call failed: " .. tostring(n)), outWithLoads = busyCarriers(L, r) }
        end
        out.note = "compare with the number the game shows at the top of the screen for each region; then PROVEN.families may be set"
        return out
    end
    local h = L.held
    if step == "take_once" then
        local item = math.floor(tonumber(args.item) or 216)
        local n = clamp(int(args.amount or 1), 1, K.STEP_MAX)
        local from = regionBy(w, args.from or 1)
        if not from then return { ok = false, error = "from is a region of yours: a name or the number look_regions gives" } end
        local kind = kindOf(item)
        if kind ~= ST_PANTRY and kind ~= ST_GENERIC then return { ok = false, error = WHY.nogood } end
        local src = storeFor(w, from, kind == ST_PANTRY, nil, true)
        if not src then return { ok = false, error = WHY.nostorehere } end
        local free = stockOf(from.obj, item, true)
        if args.go ~= true then
            return { ok = true, would = "region:consumeGood(" .. item .. ", " .. n .. ", store, false, true, false) in " .. from.name .. ", the stock read before and after; what left is held in the records until give_once or take_undo",
                stock = stockOf(from.obj, item, false), stockFreeOfOtherClaims = free, held = heldWords(h), note = "add go = true to do it" }
        end
        if type(h) == "table" and int(h.n) > 0 and h.where == "hand" then return { ok = false, error = "something is still held: give_once or take_undo first", held = heldWords(h) } end
        if free < n then return { ok = false, error = "only " .. free .. " of it is free in " .. from.name .. ": nothing was taken" } end
        local got, threw, before, after = take(from, src.obj, item, n)
        L.held = { item = item, n = got, from = from.path, fromName = from.name, store = src.path, where = "hand", day = w.day }
        if got <= 0 then L.held = nil end
        save()
        return { ok = threw == nil and got == n, asked = n, taken = got, stockBefore = before, stockAfter = after, error = threw, held = heldWords(L.held),
            note = "watch: the storehouse's own number fell by " .. n .. ". Next: give_once { to }, or take_undo" }
    end
    if step == "take_undo" then
        if args.go ~= true then return { ok = true, would = "store:addToInventory of what is in hand, into the store it left", held = heldWords(h), note = "add go = true to do it" } end
        if not (type(h) == "table" and int(h.n) > 0 and h.where == "hand") then return { ok = false, error = "nothing is in hand", held = heldWords(h) } end
        local from = regionBy(w, h.from, h.fromName)
        local src = from and storeFor(w, from, kindOf(h.item) == ST_PANTRY, h.store, true) or nil
        if not src then return { ok = false, error = "the store it left is gone, and the region has no other: the goods stay held", held = heldWords(h) } end
        local got, threw, before, after = give(from, src.obj, h.item, int(h.n))
        h.n = int(h.n) - got
        if h.n <= 0 then L.held = nil end
        save()
        return { ok = threw == nil and L.held == nil, putBack = got, stockBefore = before, stockAfter = after, error = threw, held = heldWords(L.held) }
    end
    if step == "give_once" then
        if not (type(h) == "table" and int(h.n) > 0 and h.where == "hand") then return { ok = false, error = "nothing is in hand: take_once first", held = heldWords(h) } end
        local to = regionBy(w, args.to or 2)
        local from = regionBy(w, h.from, h.fromName)
        if not to then return { ok = false, error = "to is a region of yours: a name or the number look_regions gives" } end
        if from and to.addr == from.addr then return { ok = false, error = WHY.same } end
        local pantry = kindOf(h.item) == ST_PANTRY
        local dst, room = nil, nil
        for _, s in ipairs(storesOf(w, to)) do
            if not dst and s.pantry == pantry then
                local r = roomOf(s.obj, pantry)
                if r == nil or r >= int(h.n) then dst, room = s, r end
            end
        end
        if not dst then return { ok = false, error = "no finished store of the right kind with room in " .. to.name, held = heldWords(h) } end
        if args.go ~= true then
            return { ok = true, would = "store:addToInventory({ Type = " .. h.item .. ", amt = " .. int(h.n) .. " }) on a " .. (pantry and "granary" or "storehouse") .. " of " .. to.name .. ", the stock read before and after",
                room = room == nil and "its numbers do not say" or room, stock = stockOf(to.obj, h.item, false), held = heldWords(h), note = "add go = true to do it" }
        end
        local n = int(h.n)
        local got, threw, before, after = give(to, dst.obj, h.item, n)
        if got > 0 then h.where, h.to, h.toName, h.toStore, h.n = "given", to.path, to.name, dst.path, got end
        save()
        return { ok = threw == nil and got == n, asked = n, given = got, stockBefore = before, stockAfter = after, error = threw, held = heldWords(L.held),
            note = "watch: the store's own number rose by " .. n .. ". give_undo takes it out again" }
    end
    if step == "give_undo" then
        if args.go ~= true then return { ok = true, would = "region:consumeGood of what give_once gave, from the store it went into; it is in hand again afterwards", held = heldWords(h), note = "add go = true to do it" } end
        if not (type(h) == "table" and int(h.n) > 0 and h.where == "given") then return { ok = false, error = "nothing was given", held = heldWords(h) } end
        local to = regionBy(w, h.to, h.toName)
        local dst = to and storeFor(w, to, kindOf(h.item) == ST_PANTRY, h.toStore, true) or nil
        if not dst then return { ok = false, error = "the store it went into is gone", held = heldWords(h) } end
        local free = stockOf(to.obj, h.item, true)
        if free < int(h.n) then return { ok = false, error = "only " .. free .. " of it is free in " .. to.name .. " now: nothing was taken" } end
        local got, threw, before, after = take(to, dst.obj, h.item, int(h.n))
        if got > 0 then h.where, h.n, h.to, h.toName, h.toStore = "hand", got, nil, nil, nil end
        save()
        return { ok = threw == nil and got > 0, takenBack = got, stockBefore = before, stockAfter = after, error = threw, held = heldWords(L.held) }
    end
    if step == "panel_look" then
        local out = { ok = true, panels = {}, lineOn = uiOn(), hostNow = S.ui.host or UI.HOST }
        for _, inv in ipairs(uiPanels()) do
            pcall(function()
                local e = { panel = pathOf(inv), open = inv:IsVisible() == true }
                if e.open then
                    local st = panelStore(inv, w.mine)
                    local reg = st and w.byAddr[st.regAddr or 0] or nil
                    e.shows = st and ((st.pantry and "granary" or "storehouse") .. " (type " .. st.bt .. ") of " .. tostring(reg and reg.name)) or "not a finished store of yours"
                    e.parts = {}
                    for _, hn in ipairs(UI.HOSTS) do
                        local line = hn .. ": missing"
                        pcall(function()
                            local x = inv[hn]
                            if valid(x) then line = hn .. ": " .. tostring(className(x)) .. ", " .. tostring(x:GetChildrenCount()) .. " children, visibility " .. tostring(x:GetVisibility()) end
                        end)
                        e.parts[#e.parts + 1] = line
                    end
                    pcall(function() local f = inv[UI.FONT_FROM]; e.letteringFrom = UI.FONT_FROM .. ": " .. tostring(className(f)) .. ", size " .. tostring(num(f.Font.Size)) end)
                end
                out.panels[#out.panels + 1] = e
            end)
        end
        out.note = "open a storehouse's panel first. panel_once hangs the line on hostNow; another of the parts: panel_once { host = \"MainVB\" }"
        return out
    end
    if step == "panel_once" then
        local host = type(args.host) == "string" and args.host or UI.HOST
        local okHost = false
        for _, hn in ipairs(UI.HOSTS) do if hn == host then okHost = true end end
        if not okHost then return { ok = false, error = "host is one of: " .. table.concat(UI.HOSTS, ", ") } end
        if args.go ~= true then
            return { ok = true, would = "on every open panel of a finished storehouse or granary of yours: a VerticalBox with a HorizontalBox (5 text blocks, 6 of the game's text buttons) and one text block, made into the panel and added to its " .. host ..
                "; the frame function is registered and reads the buttons. It stays until panel_undo", sendMovesGoods = ready(), regions = #w.regions, note = "add go = true to do it" }
        end
        if #w.regions < 2 then return { ok = false, error = "you hold one region: the line has nothing to say and is not shown" } end
        if S.ui.dirty and S.ui.host ~= host then uiSweep() end
        S.ui.byStep, S.ui.host, S.ui.error = true, host, nil
        blog("step panel_once: about to make the line on the open store panels (host " .. host .. ")")
        if not uiHook(true) then
            S.ui.byStep = nil
            return { ok = false, error = "the frame service is missing (Domesday.onFrame): nothing was made" }
        end
        local now = os.clock()
        S.ui.at = now
        local okl, e = pcall(uiLook, now)
        return { ok = okl and S.ui.error == nil, error = (not okl and tostring(e)) or S.ui.error, linesShown = S.ui.active and #S.ui.active or 0, blocksMade = S.ui.made or 0, host = host,
            sendMovesGoods = ready(), note = "watch: the line stands at the foot of " .. host .. " in quiet lettering; - and + step the number, < > change the good, Send answers in the sentence under it. panel_undo takes it off" }
    end
    return { ok = false, error = "no step " .. tostring(step) }
end

if Bridge.TESTKIT then      -- (for the desk tests of tools\testkit: seen only there)
    S.test = { PROVEN = PROVEN, K = K, UI = UI, GOOD = GOOD, WHY = WHY, reckon = reckon, plan = plan, send = send, world = world, data = data,
        ready = ready, armyShare = armyShare, uiFrame = uiFrame, uiLook = uiLook, uiPress = uiPress, uiOn = uiOn, whyWords = whyWords,
        setProven = function(k, v) PROVEN[k] = v end }
end

return {
    name = "carrying",
    title = "Carrying between regions",
    version = "0.1.0",
    api = "1",
    about = "Not in force yet: goods will be sent one way from one of your regions to another, carried by free families over the days the road takes.",
    author = "Domesday",

    -- A row stays out of the game (hide: the editor still shows it) until what it switches is proven in play.
    settings = {
        ENABLED = { type = "bool", default = true, hide = not shown(),
            text = "Goods can be sent from one of your regions to another. Off: no new load sets out; loads on the road still arrive." },
        CARRY_EACH = { type = "number", default = 20, min = 5, max = 60, step = 5, order = 1, hide = not shown(), group = "A load",
            label = "What one family carries", text = "A load is this much for each family that carries it." },
        MAX_CARRIERS = { type = "number", default = 3, min = 1, max = 10, step = 1, order = 2, hide = not shown(), group = "A load",
            label = "Most families on one load", text = "Only families without work carry, and a family is away until it is home again." },
        ROAD_PACE = { type = "number", default = 76, min = 30, max = 300, step = 2, unit = "m", order = 3, hide = not shown(), group = "A load",
            label = "Metres a day on the road", text = "The days on the road are the way between the two stores at this pace." },
        FOOD_KEPT_PER_HEAD = { type = "number", default = 1, min = 0, max = 5, step = 0.25, order = 4, hide = not shown(), group = "What stays",
            label = "Food that stays, for each person", text = "No load of food leaves a region with less food than this for each of its people. Rations for its rallied squads stay too." },
        WAIT_DAYS = { type = "number", default = 5, min = 1, max = 30, step = 1, unit = "days", order = 5, hide = not shown(), group = "What stays",
            label = "Days a load waits for room", text = "A load that finds the stores full waits this long, then it is carried back." },
        PANEL_LINE = { type = "bool", default = true, order = 6, hide = not (ready() and PROVEN.panel == true), group = "On the building panel",
            label = "The Send line on a storehouse's panel", text = "A storehouse's or granary's own panel shows one line to send goods to another of your regions." },
    },

    enums = ENUMS,                 -- the game's numbers this plugin holds (above): checked before it starts

    start = function(api)
        API = api
        S.rest, S.misses, S.dayFails, S.error = {}, {}, 0, nil
        S.kind, S.itemsTried = {}, nil
        S.lastDay = nil               -- the first look of a session goes through the loads at once
        S.ui.byStep, S.ui.error, S.ui.hooked = nil, nil, false
        api.every(5, tick, "tick")
        api.onDay(function(cal)
            local day = type(cal) == "table" and tonumber(cal.daysTotal) or nil
            if day and int(day) ~= S.lastDay then
                local ok, e = pcall(dayLook, int(day))
                if not ok then S.error = os.date("%H:%M:%S ") .. "day: " .. tostring(e) end
            end
        end)
        api.command("status", cmdStatus)
        api.command("plan", cmdPlan)
        api.command("send", cmdSend)
        api.command("order", cmdOrder)
        api.command("order_off", cmdOrderOff)
        api.command("recall", cmdRecall)
        api.command("step", function(args)
            local ok, r = pcall(cmdStep, args)
            if ok then return r end
            return { ok = false, error = tostring(r) }
        end)
        if uiOn() then uiHook(true) end
        api.log("started (take " .. tostring(PROVEN.take) .. ", give " .. tostring(PROVEN.give) .. ", room " .. tostring(PROVEN.room) ..
            ", families " .. tostring(PROVEN.families) .. ", panel " .. tostring(PROVEN.panel) .. ")")
    end,

    -- switched off, a setting changed, or the file changed: our line leaves the panels and no frame function stays.
    -- Loads on the road and standing orders stay in the records: the next start picks them up.
    stop = function(api)
        pcall(uiSweep)
        pcall(uiHook, false)
        if S.dirty and API then pcall(API.store.save) end
        if API == api then API = nil end
    end,

    -- a save was loaded and api.store holds that save's loads and orders now. What was read of the old game is
    -- forgotten; the next look goes through the loads at once, so one whose day has passed arrives then.
    reloaded = function(api)
        S.lastDay, S.kind, S.itemsPath, S.itemsTried = nil, {}, nil, nil
        S.ui.blocks, S.ui.sel, S.ui.active, S.ui.was, S.ui.panelPaths, S.ui.hold, S.ui.pressed = {}, {}, {}, {}, nil, nil, nil
    end,
}
