-- Travelling traders: a Domesday plugin (built-in once listed in Scripts\plugins_builtin.txt).
-- Study and design: research\travelling_traders.md. The screen and the sign: post.lua beside this file.
--
-- The user's words (2026-12-05): "Traveling traders... other towns' trader with cart arriving to our trading post...
-- we could use this to either pick up the pace at which things marked export are sold (even without trading route)..
-- or even to offer things for sale optionally that are not marked for Import. We could make it so when the other
-- towns trader is present a flag appears at our trading post."
--
-- RESHAPED 2026-12-13 TO FOLLOW THE GAME'S OWN RULES (the owner approved; read from the game's decompiled program,
-- untested in play: research\redundancy_audit_2026-12-13\D_work_trade_weather.md, the traders part of round one and
-- of the second round, sections 1 to 3; knowledge\game\travelling-merchants-spawn-and-trade-in-code.md and
-- consumegood-addtoinventory-and-regional-wealth-in-code.md).
--
-- WHAT THE GAME ALREADY DOES. It keeps its own travelling merchants (up to two for every trade point of the map,
-- one more for each trade route of a region; seen: 8 trade points, 16 and 1). When a merchant's own Trade task
-- brings him to a trading post he buys the region's exports, then sells it imports:
--   * he buys only goods whose trade rule is Export or Full, only out of the trading post's OWN stock (goods have to
--     be carried there first), about 10 units a visit (50 with a pack animal), and of each good only what lies above
--     the amount the player set to keep; minor goods need no trade route, major goods need the route;
--   * he pays the post's price times the region's export modifier, at least 1, and ALL OF IT GOES TO REGIONAL
--     WEALTH (the game's trade tax is dormant: its rate key is never set);
--   * he sells only goods on the import list, below the amount set, while the region can pay.
--
-- THE RULES OUR VISITOR FOLLOWS, the game's own:
--   1. FOR SALE: a good is for sale only when its trade rule is Export or Full AND its stock is above the amount set
--      to keep at the trading post; what is for sale is the stock minus that amount. NO AMOUNT SET (the list holds
--      -1, the default of every good) MEANS KEEP EVERYTHING: such a good is not sold. (Until 2026-12-13 this plugin
--      sold 75% of such a good, its own rule KEEP_UNSET, and by hand any good not imported. Both are retired.)
--   2. MONEY: the whole price goes to regional wealth. No trade tax is taken or imitated, the treasury is not
--      touched by a sale. (PROVEN.addWealth: the game's own region:addRegionalWealth, which marks the top bar for
--      redraw, in place of the write of region.regionalWealth; step wealth_once.) When he SELLS to the player the
--      region's wealth is read first. The game's consumeRegionalWealth is never called here: it takes the money
--      even when it answers false.
--   3. PRICES: (PROVEN.gamePrices) asked of the game: the trading post's getPriceOfGood and the region's export and
--      import price modifiers; step prices shows them beside the plugin's own. Until proven the plugin's own price
--      stands: the region's getPriceOfGood as before, and its own list when that gives nothing.
--   4. TAKING GOODS: the game's consumeGood takes what there is even when it answers false, so the stock is counted
--      first and never more is asked for than lies above the amount to keep.
--
-- WHAT THE VISITING TRADER ADDS OVER THE GAME'S OWN TRAVELLING MERCHANTS, and nothing more:
--   * more than about ten units a visit: each game day of his stay (EVERY_DAYS between visits, STAY_DAYS long) he
--     buys a share of what is for sale (SELL_SHARE, at most SELL_MAX of a good), out of a purse (PURSE_PER_DAY);
--   * every store of the region: he buys from the storehouses and granaries, not only from the post's own shelf;
--   * goods the game's merchants need a trade route for: he buys major goods too, route or not;
--   * and he sells: up to OFFER_COUNT goods the player has NOT marked for import (nor export), food first to a
--     hungry village, tools, shoes and salt cheaply to a young one; and garden seed (the user, 2026-12-05): a small
--     lot (GARDEN_LOT) of carrots, cabbages or beetroots, of every kind the stores hold fewer than 3 of. Optional.
--   While he is there the trading post's own Trade tab carries a line under each good he deals in (-, a number, +,
--   Sell or Buy), and under a good marked for export with no amount set one quiet line saying why he takes none:
--   "Set an amount to keep at the trading post and the trader buys what is above it."
--   No message, no popup, no letter (the user's message fatigue). He is seen through: the game's merchant walking in
--   (ARRIVE_WITH_MERCHANT: a visit begins when one of the game's own travelling merchants reaches the post, read
--   only, or after MERCHANT_WAIT_DAYS anyway), the hover card on the trading post, his lines on the Trade tab, the
--   Mod page log, and his cart and a flag beside the post.
--   (Until 2026-12-06 a click on the post opened a dialog with Buy buttons; the user had it removed for the tab.)
--
-- Notes from the same reading of the game's code:
--   * ARRIVE_WITH_MERCHANT: at the very moment the game's merchant reaches the post he makes his own purchases and
--     sales, so the stock this plugin reads at the visit's start may already be less by his hand. No conflict.
--   * engine:spawnFreeMerchant (the never-call step spawn_merchant): the game calls it itself every day through its
--     own rule above, so there is no need for it. With a region it makes a ROUTE merchant for that region, not "a
--     merchant here"; with a region on a map that has no trade points it divides by zero; with no regular road its
--     place is never set. Its blocked-place loop is bounded (100 tries), unlike SpawnLivestock's. It makes its unit
--     through the same general spawn routine as the calls that hung this game. It stays on the never-call list.
--   * setTask on a merchant (the never-call step merchant_walk): his trading hangs on his own Trade task arriving;
--     a walk order replaces that task. Never-call, as before.
--
-- Game writes made by the automatic behaviour (all proven in this game by the companies plugin, 2026-12-01..05):
--   region:consumeGood(item, n, store, false, true, false)   goods out of the stores (his purchases)
--   region.regionalWealth = n                                 regional wealth paid or taken (as companies' apply)
--   pawn:changeSilver(-n)                                     silver, when regional wealth cannot pay for a purchase
--   store:addToInventory({ Type = item, amt = n })            goods into a storehouse or granary (your purchases)
--   the game's card and buttons (BigTooltipGeneric_C, menuButton_C) as the company camp's dialog and hover card
-- Behind PROVEN below (off until the test steps have passed with the player):
--   sign  -> spawn and destroy plain StaticMeshActors with already loaded meshes (the company camp's calls; NEW place)
--   walk  -> (never automatic, never run: on the never-call list) setTask(GoToLocation 17) on one of the game's free merchants
--   hold  -> (never automatic, never run) one write of a free merchant's Speed, put back afterwards (step merchant_hold)
--   addWealth  -> region:addRegionalWealth(n) in place of the write of region.regionalWealth (step wealth_once; never run)
--   gamePrices -> post:getPriceOfGood(good), region:GetRegionalExportPriceModifierForGoodType(good, base) and
--                 region:GetRegionalImportPriceModifierForGoodType(good, base): reads (step prices; never run)
-- NEVER used here: LoadAsset, SpawnLivestock, breedAnimal, the cheat manager, ExecuteWithDelay, LoopAsync, closures in
-- key binds, the pak files; the game's consumeRegionalWealth, changeTreasury and changeTaxRate.
-- engine:spawnFreeMerchant is only a gated, never-automatic test step (spawn_merchant).
-- All work runs on the game thread: the plugin's 3-second timer, api.onDay, and the core's world click and hover
-- (both run from the frame service); a click only reads the mouse and queues the work with Bridge.after.
--
-- THE TRADER AS A PERSON (decided at the desk, 2026-12-13; nothing of it was tried in the game that day):
--   (a) CHOSEN: no person of our own. The figure the player sees walk in is one of the game's own travelling merchants
--       with his pack animal (ARRIVE_WITH_MERCHANT: reads only, engine.freeMerchants and each one's realPos); the
--       trader himself is his cart, flag and barrel (PROVEN.sign). Nothing is spawned, nobody is given an order.
--   (b) KEPT READY, OFF: the step merchant_hold (by hand, go = true; nothing automatic uses it). The merchant who
--       walked in stands by the post while the trader is there: ONE write of his Speed (a kind of write the pack
--       has proven on villagers and oxen, new on a merchant), put back when the visit ends, when the plugin stops
--       and by { release = true }. No setTask: his own trade task is left as the game made it.
--   (c) NEVER: a person made by us. spawn_merchant (engine:spawnFreeMerchant makes a unit; the three calls that hung
--       this game all make a unit through one routine, knowledge/game/inside-spawnlivestock.md, and by the reading
--       of 2026-12-13 this call makes its unit through that same routine; see the note above) and merchant_walk (setTask over a game merchant's own trade
--       task: setTask ends the task he has, knowledge/game/inside-settask.md) stay on the never-call list. No
--       automatic code path reaches either; the desk tests of tools\testkit hold that line.

-- Which kinds of game write the AUTOMATIC behaviour may do beyond the proven ones above. Set one to true only after its
-- test steps have passed with the user in play (traders_step). The test steps themselves run with go = true regardless.
local PROVEN = {
    sign = true,    -- the cart, flag and barrel beside the trading post (steps sign_site, sign_put, sign_take)
                    -- PASSED 2026-12-06 (Mistlitz, day 912-914): 3 pieces put twice 12 m from the post, taken down
                    -- twice (visit_end, and the tick while this flag was still false), no errors. How it LOOKS is
                    -- the user's to judge (setting SIGN switches it off).
    walk = false,   -- a free merchant walked to the post's side (step merchant_walk); NEVER RUN, on the never-call
                    -- list, and nothing automatic uses it
    hold = false,   -- a free merchant held at the post by his Speed (step merchant_hold); never run. Nothing
                    -- automatic holds a merchant whatever this says: only the put-back is automatic
    addWealth = true,    -- regional wealth moved by the game's own region:addRegionalWealth(n) (wealth + n, never
                         -- below 0, and the lord's top bar marked for redraw) in place of the write of
                         -- region.regionalWealth. PASSED IN PLAY 2026-12-13 (Mistlitz): +1 and -1 read back
                         -- (2342 -> 2343, 2357 -> 2356); +50 twice took 2102 to 2202 and the top bar, which rounds
                         -- to hundreds, went from "2.1k" to "2.2k" at once; -50 twice put it back.
    gamePrices = false,  -- prices asked of the game: post:getPriceOfGood(good) and the region's export and import
                         -- price modifiers. NEVER RUN. Set true only after step prices has passed and its numbers
                         -- were looked at. Until then the plugin's own price stands (priceOf).
}

local TRADING_POST = 6                              -- building type (function 14 Trader); type 85 (function 9) are the map's edge tradepoints
local STOREHOUSES = { [72] = true, [99] = true }
local GRANARIES = { [80] = true, [68] = true }
local RULE_NAMES = { [0] = "no trade", [1] = "import", [2] = "export", [3] = "import and export" }   -- ETradeRule
local LIMIT_NAMES = { [0] = "anyone", [1] = "free merchants", [2] = "local", [3] = "own regions" }    -- ETradePartnerLimit
local LIMIT_OWNED = 3
-- (rewards audit, 2026-12-06) "local" partners: the game's meaning is not known here, and this trader comes from
-- another lord's town, so a good the player limited to local partners is left alone rather than sold against the mark
local LIMIT_LOCAL = 2
local MIN_LOT = 3                                   -- he does not bother with fewer than this of a good
local ARRIVE_M = 25                                 -- a free merchant this close to the post brings the trader
local T_GOTO = 17
-- (step merchant_hold) the Speed written to a merchant who is held: an odd number of our own, so that a merchant we
-- hold is known again by it after a load (no object is ever kept). The pack's own pace writers leave a Speed outside
-- 1 to 100 alone (weather_pace, weather, animal_handling: sane()), so none of them takes this for a pace of the game's.
-- The co-op mod held livestock merchants at 0.01 this way (knowledge/techniques/merchants-from-lua.md).
local HOLD_SPEED = 0.0137
local HOLD_BASE = 15.625                            -- a merchant's own Speed as the co-op mod read it on every one; ours is read first
local DEFAULT_FEE = 10                              -- TradeSettings.importFee (read 2026-12-05: 10)

-- not goods for a trader's cart: livestock, carts and harness (EItemType, 0.8.117). Oxen (234) can be marked for trade.
local NOT_GOODS = {}
for _, i in ipairs({ 36, 42, 43, 44, 72, 98, 108, 109, 110, 137, 156, 218, 222, 232, 234, 236, 254, 284, 303, 305, 321, 345, 346, 347 }) do NOT_GOODS[i] = true end

-- goods by the game's numbers: name and the item table's Value (copied from companies, 2026-12-05; names the game
-- shows). Others are named from DT_Translation_Items.
local ITEM = {
    [3] = { "Hides", 1.0 }, [4] = { "Leather", 1.5 }, [6] = { "Tools", 1.5 }, [7] = { "Wooden Parts", 1.0 }, [9] = { "Pelts", 1.0 },
    [10] = { "Shoes", 3.5 }, [12] = { "Linen", 1.0 }, [13] = { "Charcoal", 1.0 }, [14] = { "Iron Ore", 1.0 }, [15] = { "Stone", 1.0 },
    [16] = { "Timber", 1.0 }, [17] = { "Planks", 0.5 }, [18] = { "Herbs", 1.0 }, [28] = { "Ale", 3.5 }, [30] = { "Carp", 1.0 },
    [32] = { "Eel", 1.5 }, [34] = { "Linen Clothes", 3.0 }, [45] = { "Pears", 3.0 }, [46] = { "Quinces", 0.5 }, [133] = { "Spears", 1.0 },
    [141] = { "Honey", 2.0 }, [142] = { "Wax", 2.0 }, [145] = { "Salt", 2.5 }, [149] = { "Clothes", 1.5 }, [153] = { "Candles", 3.0 },
    [163] = { "Gambesons", 5.0 }, [164] = { "Mail Armor", 4.0 }, [170] = { "Rye Bread", 1.5 }, [171] = { "Berries", 0.5 },
    [172] = { "Wheat Bread", 2.5 }, [177] = { "Sidearms", 3.0 }, [178] = { "Polearms", 2.0 }, [205] = { "Warbows", 1.0 },
    [206] = { "Crossbows", 2.5 }, [216] = { "Firewood", 0.5 }, [220] = { "Eggs", 1.0 }, [221] = { "Milk", 1.5 },
    [270] = { "Small Shields", 1.0 }, [271] = { "Large Shields", 1.5 }, [273] = { "Helmets", 3.0 }, [279] = { "Mushrooms", 0.5 },
    [296] = { "Apples", 2.0 }, [320] = { "Sausages", 3.5 }, [323] = { "Smoked Fish", 2.5 }, [325] = { "Mead", 4.0 },
    [326] = { "Lebkuchen", 4.0 }, [327] = { "Cider", 3.5 }, [330] = { "Small Game", 1.0 }, [331] = { "Venison", 1.0 },
    [332] = { "Mutton", 2.0 }, [333] = { "Chevon", 2.0 }, [334] = { "Pork", 2.0 }, [335] = { "Beef", 2.5 }, [336] = { "Chicken", 2.0 },
    [337] = { "Carrots", 1.5 }, [338] = { "Cabbages", 2.0 }, [339] = { "Beetroots", 0.5 }, [348] = { "Cheese", 2.5 },
}
-- what a trader's cart may carry (he sells from these; never arms)
local WARES = { 6, 10, 145, 149, 4, 12, 153, 141, 28, 170, 172, 323, 348, 18, 142, 34, 3, 9, 327, 296 }
-- what people eat (to tell a hungry village), the provisions he brings to one, and what a young village lacks
local EDIBLE = { 170, 172, 171, 279, 330, 331, 220, 221, 30, 32, 323, 320, 332, 333, 334, 335, 336, 337, 338, 339, 45, 46, 296, 141, 348, 324, 326 }
local IS_EDIBLE = {}
for _, i in ipairs(EDIBLE) do IS_EDIBLE[i] = true end
local PROVISIONS = { 170, 172, 323, 348, 320, 296 }
local EARLY_GOODS = { 6, 10, 145 }                   -- tools, shoes, salt
-- seed for the burgage plots' gardens (the user, 2026-12-05): there is no seed item; the gardens grow these kinds
-- (Vegetables 230 is the generic good). Any kind the stores hold fewer than GARDEN_SHORT of is offered as a small lot,
-- marked for import or not (the companies plugin does the same: GARDEN_SEEDS, a lot of 4).
local GARDEN_SEED = { 337, 338, 339 }                -- carrots, cabbages, beetroots
local GARDEN_SHORT = 3
local FOOD = { [18] = true, [28] = true, [141] = true, [170] = true, [172] = true, [320] = true, [323] = true, [325] = true,
    [327] = true, [330] = true, [332] = true, [335] = true, [348] = true, [296] = true }   -- granary goods if the item table cannot be read

Bridge.G.traders = Bridge.G.traders or {}
local S = Bridge.G.traders                           -- session state: plain values only (never game objects)
S.steps = S.steps or {}
local API = nil                                      -- the api of the running copy (start sets it)
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end

-- ---------------------------------------------------------------- small helpers
local function cfg() return (API and API.settings) or {} end
local function n0(v) return tonumber(v) or 0 end
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function hash(s) local h = 5381; for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end; return h end
local function unit(s) return (hash(s) % 10000) / 9999 end
-- a text in the player's language (plugins\traders\lang\<lang>.lua; the other mods' files too, e.g. goods' names);
-- English with the placeholders filled when there is no language layer or no translation
local function tr(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "traders"); if ok and type(r) == "string" then return r end end
    if type(s) ~= "string" then return s end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end
-- the first letter as a capital: ASCII, Latin-1, Latin Extended-A and Cyrillic; anything else (CJK) is left as it is
local function cap(s)
    s = tostring(s)
    if s == "" then return s end
    local b1, b2 = s:byte(1, 2)
    if b1 >= 97 and b1 <= 122 then return string.char(b1 - 32) .. s:sub(2) end
    if not b2 or b1 < 0xC0 or b1 >= 0xE0 then return s end
    local cp, up = (b1 - 0xC0) * 64 + (b2 - 0x80), nil
    if cp >= 0xE0 and cp <= 0xFE and cp ~= 0xF7 then up = cp - 0x20
    elseif cp >= 0x430 and cp <= 0x44F then up = cp - 0x20
    elseif cp >= 0x450 and cp <= 0x45F then up = cp - 0x50
    elseif cp >= 0x100 and cp <= 0x17F then
        local oddLower = (cp <= 0x137) or (cp >= 0x14A and cp <= 0x177)
        if oddLower and cp % 2 == 1 then up = cp - 1
        elseif not oddLower and cp % 2 == 0 and ((cp >= 0x13A and cp <= 0x148) or (cp >= 0x17A and cp <= 0x17E)) then up = cp - 1 end
    end
    if not up then return s end
    return string.char(0xC0 + math.floor(up / 64), 0x80 + up % 64) .. s:sub(3)
end
local function andList(list)
    if #list == 0 then return tr("nothing") end
    if #list == 1 then return list[1] end
    return tr("{list} and {last}", { list = table.concat(list, ", ", 1, #list - 1), last = list[#list] })
end
local function classOf(path) local ok, c = pcall(StaticFindObject, path); if ok and valid(c) then return c end return nil end
local function isA(o, cls) if not (cls and valid(o)) then return false end local ok, v = pcall(function() return o:IsA(cls) end); return ok and v == true end
local function say(text) if API then API.log(text) else Bridge.log("traders: " .. tostring(text)) end end
-- work after a click: queued on the game thread (main.lua version 2's Bridge.after); with an older main.lua it runs at
-- once (the click itself already runs on the game thread, from the core's frame service)
local function later(fn, ms)
    local function run() local ok, e = pcall(fn); if not ok then S.uiError = tostring(e) end end
    if Bridge.after and Bridge.mainVersion and Bridge.mainVersion >= 2 then Bridge.after(ms or 0, run) else run() end
end

-- ---------------------------------------------------------------- records (api.store: they follow the save)
-- d.levels[<map>] = L = { visit, nextDay, due = { since }, history = { ... }, log = { { day, text } }, waitWhy }
local function data()
    local d = API.store.get()
    d.levels = type(d.levels) == "table" and d.levels or {}
    return d
end
local function levelRec(level, peek)
    local d = data()
    local L = d.levels[level]
    if type(L) ~= "table" then
        L = { history = {}, log = {} }
        if peek then return L end
        d.levels[level] = L
    end
    L.history = type(L.history) == "table" and L.history or {}
    L.log = type(L.log) == "table" and L.log or {}
    return L
end
local function save() if API then pcall(API.store.save) end end
local function logLine(L, day, text)
    L.log[#L.log + 1] = { day = day, text = text }
    while #L.log > 30 do table.remove(L.log, 1) end
end

-- ---------------------------------------------------------------- the screen part (post.lua)
local POST_FILE = Bridge.dir .. "plugins/traders/post.lua"
local Post = nil
local function postLib()
    -- the file is read again at most every 30 s (it was read from disk at every 3-second look)
    if Post and os.clock() - (S.postReadAt or 0) < 30 then return Post end
    S.postReadAt = os.clock()
    local text = Bridge.readFile(POST_FILE)
    if not text then S.postLoadError = "post.lua is missing"; return Post end
    if Post and text == S.postText then return Post end
    local chunk, err = load(text, "=traders/post.lua", "t", _ENV)
    if not chunk then S.postLoadError = tostring(err); return Post end
    local ok, lib = pcall(chunk)
    if ok and type(lib) == "table" then Post, S.postText, S.postLoadError = lib, text, nil
    else S.postLoadError = tostring(lib) end
    return Post
end

-- ---------------------------------------------------------------- the world
local function world()
    local me = Bridge.playerPawn and Bridge.playerPawn() or nil
    if not valid(me) then return nil end
    local meName = me:GetFullName()
    local region, people = nil, -1
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        if valid(r) then
            pcall(function()
                local own = r.ownerPawn
                if valid(own) and own:GetFullName() == meName then
                    local n = tonumber(r:getNumTotalPopulation()) or 0
                    if n > people then region, people = r, n end
                end
            end)
        end
    end
    if not region then return nil end
    local tc = FindFirstOf("TemporalComponent")
    if not valid(tc) then return nil end
    local level = "Unknown"
    pcall(function() level = Bridge.levelName() end)
    return { me = me, meName = meName, region = region, people = people, day = tonumber(tc.daysTotal) or 0, level = level }
end
local function regionName(r) local ok, v = pcall(function() return r.regionName:ToString() end); return ok and v or tr("the next valley") end
local function silverOf(w) local ok, v = pcall(function() return w.me.silver end); return ok and tonumber(v) or 0 end
local function wealthOf(w) local ok, v = pcall(function() return w.region.regionalWealth end); return ok and tonumber(v) or 0 end
local function scaleOf(w) return clamp((w.people or 40) / 40, 0.5, 3) end
local function isEarly(w) return w ~= nil and (w.people or 999) < n0(cfg().EARLY_PEOPLE) end

-- The player's trading post, storehouse and granary in the main region (finished ones). One look at every building:
-- call it seldom (a day's sales, a deal, the post's place every minute). The objects are for this call only.
local function scan(w)
    local out = {}
    local okr, rn = pcall(function() return w.region:GetFullName() end)
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        if valid(b) and not (out.post and out.store and out.granary) then
            pcall(function()
                local own = b.ownerPawn
                if not (valid(own) and own:GetFullName() == w.meName) then return end
                local bt = tonumber(b.Data.bType) or -1
                local want = (bt == TRADING_POST and not out.post) or (STOREHOUSES[bt] and not out.store) or (GRANARIES[bt] and not out.granary)
                if not want then return end
                if b.Data.constructed == false then return end
                if okr then local reg = b.Region; if valid(reg) and reg:GetFullName() ~= rn then return end end
                if bt == TRADING_POST then out.post = b elseif STOREHOUSES[bt] then out.store = b else out.granary = b end
            end)
        end
    end
    return out
end
local function posOf(b)
    local ok, p = pcall(function() local l = b:K2_GetActorLocation(); return { x = math.floor(n0(l.X)), y = math.floor(n0(l.Y)), z = math.floor(n0(l.Z)) } end)
    return ok and p or nil
end

-- ---------------------------------------------------------------- goods
local function tableNamed(part)
    for _, t in ipairs(FindAllOf("DataTable") or {}) do
        if valid(t) then
            local ok, full = pcall(function() return t:GetFullName() end)
            if ok and full:find(part, 1, true) then return t end
        end
    end
    return nil
end
local function itemName(id)
    id = tonumber(id) or -1
    -- the game's own name in the player's language (its item table has a column per language); in English, or when the
    -- table has no such row, the mod's own name (translated through the lang files)
    local lang = "en_US"
    pcall(function() lang = Bridge.Domesday.lang() or "en_US" end)
    if ITEM[id] and lang == "en_US" then return ITEM[id][1] end
    S.names = S.names or {}
    local key = lang .. "|" .. id
    if S.names[key] == nil then
        local name = false
        pcall(function()
            local t = tableNamed("DT_Translation_Items.DT_Translation_Items")
            local r = t and t:FindRow("ItemId_" .. id)
            if r then
                local s = nil
                if lang ~= "en_US" then pcall(function() s = r[lang]:ToString() end) end
                if not s or s == "" then s = r.en_US:ToString() end
                if s and s ~= "" then name = s end
            end
        end)
        S.names[key] = name
    end
    if S.names[key] then return S.names[key] end
    if ITEM[id] then return tr(ITEM[id][1]) end
    return tr("goods no. {n}", { n = id })
end
-- the item table's word on a good: storage kind (0 storehouse, 2 granary) and tradeable; cached for the session
local function itemInfo(id)
    S.items = S.items or {}
    if S.items[id] == nil then
        local info = { storage = FOOD[id] and 2 or 0, tradeable = true, read = false }
        pcall(function()
            local r = tableNamed("DT_Items.DT_Items"):FindRow(tostring(id))
            if r then info.storage = tonumber(r.storageType) or info.storage; info.tradeable = r.tradeable ~= false; info.read = true end
        end)
        S.items[id] = info
    end
    return S.items[id]
end
local function inGranary(id) return itemInfo(id).storage == 2 end
-- a good a trader's cart can carry: not livestock, not a cart or harness, tradeable, kept in a storehouse or granary
local function isGood(id)
    if NOT_GOODS[id] then return false end
    local info = itemInfo(id)
    return info.tradeable and (info.storage == 0 or info.storage == 2)
end
local function stockOf(w, id, minusReserved)
    local ok, v = pcall(function() return tonumber(w.region:getStockOfGood(id, minusReserved == true, false)) end)
    return ok and v or 0
end
-- the plugin's own list price of a good (the item table's Value as copied in ITEM, times 2): the last fallback
local function listPrice(id) return math.max(1, math.floor((ITEM[id] and ITEM[id][2] or 1) * 2 + 0.5)) end
-- The plugin's own price of a good, as before 2026-12-13: the region's getPriceOfGood (a proven read), and the list
-- price when that gives nothing. It holds neither of the game's two price modifiers.
local function priceOf(w, id)
    local ok, v = pcall(function() return tonumber(w.region:getPriceOfGood(id)) end)
    if ok and v and v > 0 then return v end
    return listPrice(id)
end
-- THE GAME'S OWN PRICE (read from its code on 2026-12-13, untested in play). Its travelling merchant pays, for a good
-- he buys at a trading post: round(export modifier x the post's price), at least 1. He asks, for a good he sells:
-- round(import modifier x the price at the map's first trade point), at least 1, plus the import fee.
--   the post's price:  ASMBuildingMaster:getPriceOfGood(goodType) -> a whole number (it asks the engine, which asks
--                      the building's region: by that reading the same number as region:getPriceOfGood);
--   the modifiers:     ARegion:GetRegionalExportPriceModifierForGoodType(goodType, InBaseModifier) -> a float, and
--                      ...Import...: the base handed in plus the region's perk values for that good.
-- (return kinds from UE4SS_ObjectDump.txt.) Which base the game's merchant hands in is not shown by the reading
-- (likely TradeSettings.baseTradeValue or 1.0): PRICE.BASE is 1.0 until step prices has shown baseTradeValue.
-- THREE NEW KINDS OF READ, all in PRICE.game: nothing automatic calls it while PROVEN.gamePrices is false; the step
-- prices calls it by hand. The trade point's own price (for what he sells) is not read: the post's price stands for it.
local PRICE = { BASE = 1.0, MOD_MIN = 0.05, MOD_MAX = 20 }
-- post: the player's trading post (optional; without it the region's own getPriceOfGood, a proven read, is the base).
-- Returns plain numbers { base, from = "post" | "region", exportMod, importMod, export, import } (export = what the
-- game's merchant would pay for one, import = what he would ask for one before the import fee), or nil and why.
function PRICE.game(w, id, post)
    if not isA(w.region, classOf("/Script/ManorLords.Region")) then return nil, "the region is not a Region: nothing was asked" end
    local out = {}
    if post ~= nil then
        if not isA(post, classOf("/Script/ManorLords.SMBuildingMaster")) then return nil, "the trading post is not a building: nothing was asked" end
        local ok, v = pcall(function() return tonumber(post:getPriceOfGood(id)) end)
        if ok and v and v > 0 then out.base, out.from = v, "post" end
    end
    if not out.base then
        local ok, v = pcall(function() return tonumber(w.region:getPriceOfGood(id)) end)
        if ok and v and v > 0 then out.base, out.from = v, "region" end
    end
    if not out.base then return nil, "the game gave no price" end
    local oke, e = pcall(function() return tonumber(w.region:GetRegionalExportPriceModifierForGoodType(id, PRICE.BASE)) end)
    local oki, i = pcall(function() return tonumber(w.region:GetRegionalImportPriceModifierForGoodType(id, PRICE.BASE)) end)
    local function sane(ok, v) return ok and v ~= nil and v == v and v >= PRICE.MOD_MIN and v <= PRICE.MOD_MAX end
    if sane(oke, e) then out.exportMod, out.export = e, math.max(1, math.floor(e * out.base + 0.5)) end
    if sane(oki, i) then out.importMod, out.import = i, math.max(1, math.floor(i * out.base + 0.5)) end
    if not (out.export or out.import) then return nil, "the game gave no price modifier" end
    return out
end
-- The price of one of a good for a deal with him. side: "export" (he buys it from you) or "import" (he sells it to
-- you). The game's own when PROVEN.gamePrices and the game could be asked; else the plugin's own. Second value: true
-- when it is the game's.
local function marketOf(w, id, side, post)
    if PROVEN.gamePrices then
        local p = PRICE.game(w, id, post)
        if p and p[side] then return p[side], true end
    end
    return priceOf(w, id), false
end
local function importFee()
    if S.fee == nil then
        S.fee = DEFAULT_FEE
        pcall(function() local t = StaticFindObject("/Script/ManorLords.Default__TradeSettings"); if valid(t) then S.fee = tonumber(t.importFee) or DEFAULT_FEE end end)
    end
    return S.fee
end

-- The player's marks at the trading post, per good (region-wide: ARegion.tradeRules, targetInventory and
-- tradePartnerLimits are arrays indexed by good number + 1; read live 2026-12-05). Read at most once a game day
-- unless fresh. m.rule[good] = 1 import, 2 export, 3 both; m.target[good] = the amount set at the post (-1 none).
local function marks(w, fresh)
    local c = S.marks
    if c and not fresh and c.day == w.day and c.key == w.meName then return c end
    local m = { day = w.day, key = w.meName, rule = {}, export = {}, import = {}, target = {}, limit = {} }
    local ok, e = pcall(function()
        local tr = w.region.tradeRules
        for i = 1, #tr do
            local v = tonumber(tr[i]) or 0
            if v ~= 0 then m.rule[i - 1] = v end
        end
    end)
    if not ok then m.error = tostring(e) end
    for g, v in pairs(m.rule) do
        if v == 2 or v == 3 then m.export[#m.export + 1] = g end
        if v == 1 or v == 3 then m.import[#m.import + 1] = g end
        pcall(function() m.target[g] = tonumber(w.region.targetInventory[g + 1]) end)
        pcall(function() m.limit[g] = tonumber(w.region.tradePartnerLimits[g + 1]) end)
    end
    table.sort(m.export); table.sort(m.import)
    S.marks = m
    return m
end
-- THE GAME'S RULE FOR WHAT IS FOR SALE (2026-12-13; read from its code: the merchant's buying and
-- GetTargetInventory). A good is for sale only when its trade rule is Export (2) or Full (3) AND its stock is above
-- the amount set to keep at the trading post; what is for sale is the stock minus that amount. No amount set (the
-- list holds -1, the default of every good; an amount that could not be read counts the same) means the game keeps
-- everything: nothing of such a good is for sale.
-- Returns what is for sale (0 or more), what is kept, and, when the marks themselves put nothing up for sale, why:
-- "rule" (not marked Export or Full) or "unset" (no amount to keep set).
local function forSale(m, id, stock)
    local rule = m.rule[id]
    if rule ~= 2 and rule ~= 3 then return 0, stock, "rule" end
    local t = m.target[id]
    if type(t) ~= "number" or t < 0 then return 0, stock, "unset" end
    return math.max(0, stock - t), t, nil
end

-- How hungry the village is ("starving", "short", "fed"), from the region's stock of everything people eat; read at
-- most once a game day (the companies' rule).
local function hunger(w)
    if not (w and w.region) then return "fed", 0 end
    local c = S.hungerCache
    if c and c.day == w.day and c.key == w.meName then return c.level, c.food end
    local food = 0
    for _, i in ipairs(EDIBLE) do
        local ok, n = pcall(function() return tonumber(w.region:getStockOfGood(i, false, false)) end)
        if ok and n and n > 0 then food = food + n end
    end
    local people = math.max(1, w.people or 1)
    local level = "fed"
    if food < people * 0.5 then level = "starving"
    elseif food < people * n0(cfg().FOOD_SHORT_PER_HEAD) then level = "short" end
    S.hungerCache = { day = w.day, key = w.meName, level = level, food = food }
    return level, food
end
local function hungry(w) return cfg().READ_HUNGER ~= false and hunger(w) ~= "fed" end

-- ---------------------------------------------------------------- his purchases: your export goods
-- The lots he would buy for `days` days now. Returns lots { item, stock, keep, qty, each, market, total } and
-- the goods he leaves, with why. B (a scan, optional): goods with no storehouse or granary of their kind to be taken
-- from are left out before his purse is shared (sellDay could not take them; rewards audit 2026-12-06).
-- cap (optional): what is left of the purse he brought for the whole visit (purseOf), when that is less than the days' share.
-- post (optional; else B's): the trading post, for the game's price once PROVEN.gamePrices.
local function exportPlan(w, m, days, B, cap, post)
    days = days or 1
    local C = cfg()
    local lots, skipped = {}, {}
    for _, g in ipairs(m.export) do
        if not isGood(g) then skipped[#skipped + 1] = { item = g, why = tr("not a good for his cart") }
        elseif m.limit[g] == LIMIT_OWNED then skipped[#skipped + 1] = { item = g, why = tr("you trade it with your own regions only") }
        elseif m.limit[g] == LIMIT_LOCAL then skipped[#skipped + 1] = { item = g, why = tr("you trade it with local partners only") }
        elseif B and not (inGranary(g) and B.granary or (not inGranary(g)) and B.store) then
            skipped[#skipped + 1] = { item = g, why = inGranary(g) and tr("you have no granary for him to take it from") or tr("you have no storehouse for him to take it from") }
        else
            -- the game's rule: only what lies above the amount set to keep; no amount set, nothing for sale
            local stock = stockOf(w, g, true)
            local surplus, keep, no = forSale(m, g, stock)
            if no then
                -- (m.export holds only goods marked Export or Full, so the reason here is always: no amount set)
                skipped[#skipped + 1] = { item = g, unset = true, why = tr("set an amount to keep at the trading post and the trader buys what is above it") }
            elseif surplus < MIN_LOT then
                skipped[#skipped + 1] = { item = g, why = tr("nothing above what you keep ({stock} in store, {keep} kept, as set at the trading post)", { stock = stock, keep = keep }) }
            else
                local qty = math.floor(surplus * clamp(n0(C.SELL_SHARE), 0, 1) * days + 0.5)
                qty = math.min(math.max(MIN_LOT, qty), math.max(1, math.floor(n0(C.SELL_MAX) * days)), surplus)
                local market = marketOf(w, g, "export", post or (B and B.post) or nil)
                lots[#lots + 1] = { item = g, stock = stock, keep = keep, qty = qty, market = market, each = market * n0(C.EXPORT_PRICE) }
            end
        end
    end
    table.sort(lots, function(a, b) return a.qty * a.each > b.qty * b.each end)
    local purse = math.floor(n0(C.PURSE_PER_DAY) * days)
    if cap then purse = math.max(0, math.min(purse, math.floor(cap))) end
    local out = {}
    for _, l in ipairs(lots) do
        while l.qty > MIN_LOT and l.qty * l.each > purse do l.qty = l.qty - 1 end
        l.total = math.max(1, math.floor(l.qty * l.each + 0.5))
        if l.each <= 0 or l.total > purse then skipped[#skipped + 1] = { item = l.item, why = tr("his purse is spent") }
        else purse = purse - l.total; out[#out + 1] = l end
    end
    return out, skipped
end
local function lotsWords(lots)
    local bits = {}
    for _, l in ipairs(lots) do bits[#bits + 1] = tr("{n} {item} ({total})", { n = l.qty, item = itemName(l.item), total = l.total }) end
    return andList(bits)
end
local function soldWords(v)
    local bits = {}
    local ids = {}
    for id in pairs(v.sold or {}) do ids[#ids + 1] = tonumber(id) end
    table.sort(ids)
    for _, id in ipairs(ids) do bits[#bits + 1] = tr("{n} {item}", { n = v.sold[tostring(id)], item = itemName(id) }) end
    return #bits > 0 and andList(bits) or nil
end
-- A write to the game that did not take (read back after it): one line in the log, at most MISS_LINES a game run.
-- Nothing is tried again and nothing is shown to the player: the line is for whoever reads the log after a game
-- update or beside another mod that writes the same numbers (2026-12-13).
local MISS_LINES = 20
local function missed(text)
    S.misses = (S.misses or 0) + 1
    if S.misses <= MISS_LINES then Bridge.log("traders: a write did not take: " .. tostring(text) .. (S.misses == MISS_LINES and " (no more such lines in this game run)" or "")) end
end
-- Regional wealth up or down by n (never below 0). The value is read back after the write: what is returned is what
-- the region's wealth really changed by, so a write that did not take is neither counted as paid nor as earned.
-- THE WHOLE PRICE moves here and nowhere else: no share of a sale is held back as a tax and none goes to the
-- treasury (the game's own trade tax is dormant; it is never imitated).
-- How it is moved: by the write of region.regionalWealth (proven); once PROVEN.addWealth, by the game's own
-- region:addRegionalWealth(n) on a region whose class was checked (wealth + n, never below 0, and the top bar is
-- marked for redraw). The game's consumeRegionalWealth is never called: it takes the money even when it fails.
local function payWealth(w, n)
    local have = wealthOf(w)
    local now = math.max(0, have + n)
    if now == have then return 0 end
    local want = math.floor(now)
    local okw, e, how
    if PROVEN.addWealth and isA(w.region, classOf("/Script/ManorLords.Region")) then
        local by = want - math.floor(have)
        how = "addRegionalWealth(" .. by .. ") on a regional wealth of " .. tostring(have) .. " should give " .. want
        okw, e = pcall(function() w.region:addRegionalWealth(by) end)
    else
        how = "regional wealth was set from " .. tostring(have) .. " to " .. want
        okw, e = pcall(function() w.region.regionalWealth = want end)
    end
    local okr, got = pcall(function() return tonumber(w.region.regionalWealth) end)
    if okr and got and math.abs(got - want) >= 1 then
        missed(how .. " and reads " .. tostring(got) .. (okw and "" or " (" .. tostring(e) .. ")"))
        -- what it really moved by, in the direction asked for and no further than asked
        if n > 0 then return math.max(0, math.min(got - have, now - have)) end
        return math.min(0, math.max(got - have, now - have))
    end
    return now - have
end
if Bridge.TESTKIT then S.kit = { payWealth = payWealth, missed = missed, MISS_LINES = MISS_LINES } end   -- (the desk tests of tools\testkit)
-- His purse for the whole visit (2026-12-06, with the Trade tab's hand sales): PURSE_PER_DAY for each day of his stay,
-- set at his arrival. The daily sale spends at most a day's share of it; a sale by hand may spend whatever is left.
-- A visit begun before this existed gets a purse for the days it has left.
local function purseOf(w, v)
    if v.purse == nil then v.purse = math.floor(n0(cfg().PURSE_PER_DAY) * math.max(1, n0(v.leave) - n0(w.day))) end
    return math.max(0, n0(v.purse))
end
-- One day's (or `days` days') purchases: each lot is taken from the stores first and paid for in proportion to what
-- really left (the stock is read before and after). THE STOCK IS COUNTED FIRST: the game's consumeGood takes what
-- there is even when it answers false, so never more is asked for than lies above the amount to keep at that moment.
-- Returns the words, or nil.
-- B (optional): the day's look at the buildings, when the caller has made one already.
local function sellDay(w, L, v, days, B)
    local m = marks(w, true)
    B = B or scan(w)
    local plan = exportPlan(w, m, days, B, purseOf(w, v))
    if #plan == 0 then return nil end
    local did, earned = {}, 0
    for _, lot in ipairs(plan) do
        local store = inGranary(lot.item) and B.granary or B.store
        local ask = store and math.min(math.floor(lot.qty), math.floor(stockOf(w, lot.item, true) - lot.keep)) or 0
        if ask >= 1 then
            local before = stockOf(w, lot.item, false)
            pcall(function() w.region:consumeGood(lot.item, ask, store, false, true, false) end)
            local after = stockOf(w, lot.item, false)
            local taken = math.max(0, math.min(ask, before - after))
            if taken < ask then missed("consumeGood(" .. lot.item .. ", " .. ask .. ") for the day's sale: the stock went from " .. before .. " to " .. after) end
            if taken > 0 then
                local pay = math.max(1, math.floor(lot.total * taken / lot.qty + 0.5))
                local paid = payWealth(w, pay)
                earned = earned + paid
                v.sold = type(v.sold) == "table" and v.sold or {}
                local k = tostring(lot.item)
                v.sold[k] = (v.sold[k] or 0) + taken
                did[#did + 1] = taken .. " " .. itemName(lot.item)
            end
        end
    end
    if #did == 0 then return nil end
    v.earned = (v.earned or 0) + earned
    v.purse = math.max(0, purseOf(w, v) - earned)
    local words = tr("{goods} for {n} regional wealth", { goods = andList(did), n = earned })
    local line = tr("the trader from {from} bought {words}", { from = v.from, words = words })
    logLine(L, w.day, line)
    say("day " .. w.day .. ": " .. line)
    pcall(API.emit, "traders.sold", { day = w.day, from = v.from, goods = andList(did), wealth = earned })
    return words
end

-- ---------------------------------------------------------------- his wares: goods you do not import
-- Rolled once at his arrival (a list of { item, qty }); quantities and prices are worked out when shown.
local function rollOffers(w, m, seed)
    local C = cfg()
    local s = scaleOf(w)
    local need = hungry(w)
    local early = isEarly(w)
    local order = {}
    for _, g in ipairs(WARES) do order[#order + 1] = g end
    table.sort(order, function(a, b) return unit(seed .. "w" .. a) < unit(seed .. "w" .. b) end)
    local pool, seen = {}, {}
    local function add(g) if not seen[g] then seen[g] = true; pool[#pool + 1] = g end end
    if need then for _, g in ipairs(PROVISIONS) do add(g) end end
    if early then for _, g in ipairs(EARLY_GOODS) do add(g) end end
    for i = 1, math.min(5, #order) do add(order[i]) end
    local scored = {}
    for _, g in ipairs(pool) do
        if not m.rule[g] and isGood(g) then
            local stock = stockOf(w, g, false)
            local sc = (stock == 0 and 3 or (stock < 10 and 2 or 1)) + unit(seed .. "s" .. g) * 0.9
            if need and IS_EDIBLE[g] then sc = sc + 3 end
            if early then for _, e in ipairs(EARLY_GOODS) do if e == g then sc = sc + 2 end end end
            scored[#scored + 1] = { item = g, score = sc }
        end
    end
    table.sort(scored, function(a, b) return a.score > b.score end)
    local out = {}
    for i = 1, math.min(math.floor(n0(C.OFFER_COUNT)), #scored) do
        local g = scored[i].item
        local qty = math.max(3, math.floor(8 * s + 0.5))
        if need and IS_EDIBLE[g] then qty = math.max(qty, math.floor((w.people or 10) * 0.3 + 0.5)) end
        out[#out + 1] = { item = g, qty = qty }
    end
    return out
end
-- How many of an offer are still on his cart (rewards audit, 2026-12-06: what the purse could not stretch to stays on
-- offer). o.left is set by a purchase; an offer bought before o.left existed counts as sold out.
local function offerLeft(o)
    if o.left ~= nil then return math.max(0, tonumber(o.left) or 0) end
    if o.bought then return 0 end
    return tonumber(o.qty) or 0
end
-- READ_HUNGER's "food first" (rewards audit, 2026-12-06): his wares are rolled at his arrival, so when the village goes
-- hungry during a visit and none of his wares still on offer is food, he puts one kind of provisions on his cart (one a
-- visit; never a good the player marks at the trading post). True when one was added.
local function addFoodIfHungry(w, v, m)
    if not (cfg().OFFERS and hungry(w)) or v.foodAdded then return false end
    v.offers = type(v.offers) == "table" and v.offers or {}
    local listed = {}
    for _, o in ipairs(v.offers) do
        if IS_EDIBLE[o.item] and not m.rule[o.item] and offerLeft(o) > 0 then return false end
        listed[o.item] = true
    end
    local pick = nil
    for _, g in ipairs(PROVISIONS) do
        if not pick and not listed[g] and not m.rule[g] and isGood(g) then pick = g end
    end
    if not pick then return false end
    local qty = math.max(3, math.floor(8 * scaleOf(w) + 0.5), math.floor((w.people or 10) * 0.3 + 0.5))
    v.offers[#v.offers + 1] = { item = pick, qty = qty }
    v.foodAdded = true
    return true
end
-- an offer's terms now: { qty, each, total, pay = "wealth"|"silver", market, text } (qty 0: cannot pay for any)
-- post (optional): the trading post, for the game's price once PROVEN.gamePrices
local function offerTerms(w, o, post)
    local C = cfg()
    local market = marketOf(w, o.item, "import", post)
    local share = clamp(n0(C.OFFER_FEE_SHARE), 0, 1)
    local kind = ""
    if isEarly(w) then for _, e in ipairs(EARLY_GOODS) do if e == o.item then share = share * 0.5; kind = " " .. tr("(a young village's price)") end end end
    if hungry(w) and IS_EDIBLE[o.item] then share = share * 0.5; kind = " " .. tr("(he sees your people are hungry)") end
    if o.seed then share = clamp(n0(C.OFFER_FEE_SHARE), 0, 1) * 0.5; kind = " " .. tr("(your gardens may take them up as seed)") end
    local each = market + importFee() * share
    local wealth, silver = wealthOf(w), silverOf(w)
    local onCart = offerLeft(o)                       -- a seed lot's qty is already what is left of it (seedOffers)
    local qty = onCart
    local pay, purse = "wealth", wealth
    if wealth < qty * each and silver > wealth then pay, purse = "silver", silver end
    while qty > 0 and math.ceil(qty * each) > purse do qty = qty - 1 end
    local total = math.ceil(qty * each)
    local stock = stockOf(w, o.item, false)
    local text = tr("{n} {item} at {each} each{kind}; the market asks {market}, importing would cost {import}. Your stores hold {stock}.",
        { n = onCart, item = itemName(o.item), each = string.format("%.1f", each), kind = kind, market = market, import = market + importFee(), stock = stock })
    if qty <= 0 then text = text .. " " .. tr("You cannot pay for any now.")
    elseif qty < onCart then
        text = text .. " " .. (pay == "silver" and tr("Your silver stretches to {n}.", { n = qty }) or tr("Your regional wealth stretches to {n}.", { n = qty }))
    end
    return { qty = qty, each = each, total = total, pay = pay, market = market, stock = stock, text = text, kind = kind }
end
-- Garden seed on offer now: a lot of GARDEN_LOT of every vegetable kind the stores hold fewer than GARDEN_SHORT of,
-- whatever the trading post's marks say; one lot of each kind a visit. Worked out when shown (stocks change).
-- v.seedBought[kind] = how many of that lot were bought; what the purse could not stretch to stays on offer (rewards
-- audit, 2026-12-06), qty below is what is left of the lot.
local function seedOffers(w, v)
    local C = cfg()
    local out = {}
    if not C.GARDEN_SEEDS then return out end
    v.seedBought = type(v.seedBought) == "table" and v.seedBought or {}
    local lot = math.max(1, math.floor(n0(C.GARDEN_LOT)))
    for _, g in ipairs(GARDEN_SEED) do
        local left = lot - (tonumber(v.seedBought[tostring(g)]) or 0)
        if left > 0 and stockOf(w, g, false) < GARDEN_SHORT then
            out[#out + 1] = { item = g, qty = left, seed = true }
        end
    end
    return out
end
-- Buy an offer o of the visit (one of v.offers, or a seed lot from seedOffers). Goods first (stock read before and
-- after), then the price for what really came in. expect (optional): the terms the Trade tab's line showed { qty, total,
-- pay }; when the terms now differ, nothing is bought and the line shows the new ones at its next look (rewards audit,
-- 2026-12-06: the click must buy what the button said).
-- want (optional, the Trade tab's - and +): buy this many of it and no more.
local function buyLot(w, L, v, o, expect, want)
    if not o then return false, tr("no such offer") end
    if offerLeft(o) < 1 then return false, tr("you bought that already") end
    local m = marks(w, true)
    if not o.seed and m.rule[o.item] then return false, tr("you trade {item} at the trading post yourself now", { item = itemName(o.item) }) end
    local B = scan(w)
    local t = offerTerms(w, o, B.post)
    if want then
        t.qty = math.floor(clamp(n0(want), 0, t.qty))
        t.total = math.ceil(t.qty * t.each)
    end
    if expect and (expect.qty ~= t.qty or expect.total ~= t.total or expect.pay ~= t.pay) then
        return false, tr("his terms have changed since you looked; nothing was bought")
    end
    if t.qty < 1 then return false, tr("you cannot pay for that now") end
    local store = inGranary(o.item) and B.granary or B.store
    if not store then
        return false, inGranary(o.item) and tr("you have no granary to put it in; nothing changed hands") or tr("you have no storehouse to put it in; nothing changed hands")
    end
    -- THE PURSE IS LOOKED AT FIRST, before any goods move: the region's wealth (or the silver) must cover the whole
    -- price now. Nothing here ever calls the game's consumeRegionalWealth, which takes the money even when it fails.
    if (t.pay == "silver" and silverOf(w) or wealthOf(w)) < t.total then return false, tr("you cannot pay for that now") end
    local before = stockOf(w, o.item, false)
    pcall(function() store:addToInventory({ Type = o.item, amt = math.floor(t.qty) }) end)
    local after = stockOf(w, o.item, false)
    local got = math.max(0, math.min(t.qty, after - before))
    if got < math.floor(t.qty) then missed("addToInventory(" .. o.item .. ", " .. math.floor(t.qty) .. ") for a purchase: the stock went from " .. before .. " to " .. after) end
    if got <= 0 then return false, tr("the goods could not be put in your stores; nothing was paid") end
    local asked = math.max(1, math.ceil(t.total * got / t.qty))
    -- what is counted as spent is what really left the treasury or the region's wealth (read back), never more than
    -- asked: a payment that did not take is not written into the visit's sums as if it had (2026-12-13)
    local price = asked
    if t.pay == "silver" then
        local had = silverOf(w)
        local oks, e = pcall(function() w.me:changeSilver(-asked) end)
        local has = silverOf(w)
        if had > 0 and math.abs((had - has) - asked) >= 1 then
            missed("changeSilver(-" .. asked .. ") for a purchase: the silver went from " .. had .. " to " .. has .. (oks and "" or " (" .. tostring(e) .. ")"))
            price = math.floor(clamp(had - has, 0, asked) + 0.5)
        end
    else price = math.floor(clamp(-payWealth(w, -asked), 0, asked) + 0.5) end
    if o.seed then
        v.seedBought = type(v.seedBought) == "table" and v.seedBought or {}
        local k = tostring(o.item)
        v.seedBought[k] = (tonumber(v.seedBought[k]) or 0) + got
    else
        o.left = offerLeft(o) - got                   -- the rest stays on his cart (offerLeft)
        o.bought = (tonumber(o.bought) or 0) + got
    end
    v.spent = (v.spent or 0) + price
    -- silver and regional wealth kept apart for the departure line (rewards audit, 2026-12-06)
    if t.pay == "silver" then v.spentSilver = (v.spentSilver or 0) + price
    else v.spentWealth = (v.spentWealth or 0) + price end
    S.hungerCache = nil
    local words = t.pay == "silver" and tr("{n} {item} for {price} silver", { n = got, item = itemName(o.item), price = price })
        or tr("{n} {item} for {price} regional wealth", { n = got, item = itemName(o.item), price = price })
    local line = tr("you bought {words} from the trader from {from}", { words = words, from = v.from })
    logLine(L, w.day, line)
    say("day " .. w.day .. ": " .. line)
    pcall(API.emit, "traders.bought", { day = w.day, from = v.from, item = o.item, amount = got, price = price, pay = t.pay, seed = o.seed == true })
    return true, words
end
local function buyOffer(w, L, v, i, expect, want) return buyLot(w, L, v, v.offers and v.offers[i], expect, want) end

-- ---------------------------------------------------------------- who comes, when
-- A real region of the map other than the player's: towns (people) and near ones first. Reads only.
local function pickOrigin(w, seed)
    local myName = regionName(w.region)
    local mx, my = 0, 0
    pcall(function() local l = w.region:K2_GetActorLocation(); mx, my = n0(l.X), n0(l.Y) end)
    local list, sum = {}, 0
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        if valid(r) then
            pcall(function()
                local own = r.ownerPawn
                if valid(own) and own:GetFullName() == w.meName then return end
                local e = { name = regionName(r), people = tonumber(r:getNumTotalPopulation()) or 0 }
                if e.name == myName then return end
                if valid(own) then local ok, n = pcall(function() return own.lordsName:ToString() end); if ok and n and n ~= "" then e.lord = n end end
                local l = r:K2_GetActorLocation()
                e.km = math.sqrt((n0(l.X) - mx) ^ 2 + (n0(l.Y) - my) ^ 2) / 100000
                e.weight = (e.people > 0 and 3 or 1) / (1 + e.km)
                sum = sum + e.weight
                list[#list + 1] = e
            end)
        end
    end
    if #list == 0 then return { name = tr("a town beyond the hills"), people = 0 } end
    table.sort(list, function(a, b) return a.name < b.name end)
    local pick, acc = unit(seed) * sum, 0
    for _, e in ipairs(list) do acc = acc + e.weight; if pick <= acc then return e end end
    return list[#list]
end
local function originWords(v)
    if v.lord and (v.people or 0) > 0 then return tr("a trader from {from}, {lord}'s town", { from = v.from, lord = v.lord }) end
    if v.lord then return tr("a trader from {from}, in {lord}'s lands", { from = v.from, lord = v.lord }) end
    return tr("a trader from {from}", { from = v.from })
end
local function eligible(w, B)
    local C = cfg()
    if (w.people or 0) < n0(C.MIN_PEOPLE) then return false, "the village is smaller than " .. n0(C.MIN_PEOPLE) .. " people" end
    if not B.post then return false, "you have no finished trading post in " .. regionName(w.region) end
    return true
end
local function nextGap(seed)
    local every = math.max(5, n0(cfg().EVERY_DAYS))
    return math.max(3, math.floor(every * (0.75 + 0.5 * unit(seed)) + 0.5))
end
local function startVisit(w, L, how)
    local C = cfg()
    local seed = w.level .. ":" .. w.day
    local o = pickOrigin(w, seed)
    local stay = math.max(1, math.floor(n0(C.STAY_DAYS) + (unit(seed .. "stay") - 0.5) * 2 + 0.5))
    local m = marks(w, true)
    local v = { id = seed, from = o.name, lord = o.lord, people = o.people, arrive = w.day, leave = w.day + stay, how = how,
        lastSale = w.day, sold = {}, earned = 0, spent = 0, purse = math.floor(n0(C.PURSE_PER_DAY) * stay) }
    v.offers = C.OFFERS and rollOffers(w, m, seed) or {}
    L.visit, L.due, L.waitWhy = v, nil, nil
    S.active = true
    if S.tab then S.tab.qty, S.tab.flash = nil, nil end       -- a number chosen with - / + for the last trader is not his
    local line = tr(how == "merchant" and "{Origin} has come to your trading post with one of the travelling merchants; he stays until about day {day}"
        or "{Origin} has come to your trading post; he stays until about day {day}", { Origin = cap(originWords(v)), day = v.leave })
    logLine(L, w.day, line)
    say("day " .. w.day .. ": " .. line)
    pcall(API.emit, "traders.arrived", { day = w.day, from = v.from, lord = v.lord, leave = v.leave, how = how })
    save()
    return v
end
local function hoverHide()
    S.hoverOn = nil
    if Post then pcall(Post.ui.hide, "hover") end
end
local function signDown(why)
    if not (Post and Post.signAny()) then return end
    local n = Post.signTake()
    S.signTries = 0
    say("the trader's cart and flag taken down (" .. tostring(why) .. "), " .. n .. " pieces")
end
-- ---------------------------------------------------------------- a merchant held at the post (step merchant_hold only)
-- Nothing here runs unless the step merchant_hold was run by hand in this save: L.hold is its record (plain numbers,
-- kept with the save). The automatic part is the put-back alone.
-- every travelling merchant of the game, class checked: fn(unit, number in the list). Reads only.
local function eachMerchant(fn)
    local eng = FindFirstOf("RTSMultiEngineCPP")
    if not valid(eng) then return false end
    local UNIT = classOf("/Script/ManorLords.SMUnit")
    if not UNIT then return false end
    local ok = pcall(function()
        local fm = eng.freeMerchants
        for i = 1, #fm do
            local u = fm[i]
            if isA(u, UNIT) then fn(u, i) end
        end
    end)
    return ok
end
-- Give every merchant we hold his own pace back: a free merchant whose Speed still reads our mark (HOLD_SPEED) gets
-- the Speed that was read before the hold; one whose Speed reads anything else is the game's or another mod's and
-- is left alone. The record goes once the merchants could be looked through (with no engine to ask, as in the main
-- menu, it stays and the next look tries again). Returns how many were let go, or nil when they could not be read.
local function holdRelease(L)
    local h = type(L) == "table" and L.hold or nil
    local base = type(h) == "table" and tonumber(h.base) or HOLD_BASE
    if not (base > 1 and base < 100) then base = HOLD_BASE end
    local n = 0
    local read = eachMerchant(function(u)
        local cur = tonumber(u.Speed)
        if cur and math.abs(cur - HOLD_SPEED) < 0.0005 then
            u.Speed = base
            local now = tonumber(u.Speed)
            if now and math.abs(now - base) < 0.01 then n = n + 1
            else missed("a held merchant's Speed was set back to " .. base .. " and reads " .. tostring(now)) end
        end
    end)
    if not read then return nil end
    if type(L) == "table" then L.hold = nil end
    if h then say("the merchant held at the trading post has his own pace again (" .. n .. " found with our mark)") end
    return n
end
local function endVisit(w, L, why)
    local v = L.visit
    if not v then return end
    if L.hold then pcall(holdRelease, L) end
    -- what was spent, silver and regional wealth apart (a visit begun before they were kept apart: its whole sum as wealth)
    local spentSilver = v.spentSilver or 0
    local spentWealth = v.spentWealth or math.max(0, (v.spent or 0) - spentSilver)
    L.history[#L.history + 1] = { from = v.from, lord = v.lord, arrive = v.arrive, left = w.day, how = v.how, sold = soldWords(v) or "nothing", earned = v.earned or 0, spent = v.spent or 0,
        spentSilver = spentSilver, spentWealth = spentWealth }
    while #L.history > 12 do table.remove(L.history, 1) end
    L.visit = nil
    L.nextDay = w.day + nextGap(v.id .. "next")
    S.active = false
    if S.tab then S.tab.qty, S.tab.flash = nil, nil end
    local line = tr("the trader from {from} has gone ({why}): he bought {sold} for {earned} regional wealth; you spent {silver} silver and {wealth} regional wealth on his wares. The next one in about {n} days",
        { from = v.from, why = tostring(why), sold = soldWords(v) or tr("nothing"), earned = v.earned or 0, silver = spentSilver, wealth = spentWealth, n = L.nextDay - w.day })
    logLine(L, w.day, line)
    say("day " .. w.day .. ": " .. line)
    pcall(API.emit, "traders.left", { day = w.day, from = v.from, earned = v.earned or 0, spent = v.spent or 0, days = w.day - v.arrive })
    hoverHide()
    pcall(signDown, "he left")
    save()
end

-- ---------------------------------------------------------------- the hover card
-- (His dialog, a card with Buy buttons opened by a click on the trading post, stood here until 2026-12-06. The user:
-- "get rid of the previous popup and choices.. its superseded by this new UI". All dealing is on the trading post's
-- Trade tab now, see below; a click on the post is the game's own again.)
local function nearPost()
    local p = S.postPos
    if not p then return nil end
    return { x = p.x, y = p.y, z = p.z, r = Post and Post.CONFIG.POST_R_M or 10 }
end
-- the hover card: true while the mouse rests on the trading post (or his cart) and the card shows (the core asks this
-- about 7 times a second: nothing is read unless a trader is there and the card is wanted)
local function onHover()
    local C = cfg()
    if not (C.ENABLED and C.HOVER_CARD and S.active and Post and S.postPos) then if S.hoverOn then hoverHide() end return false end
    local mx, my = Post.ui.mouse()
    if mx and S.hoverMx == mx and S.hoverMy == my and os.clock() - (S.hoverAt or 0) < 1 then return S.hoverOn ~= nil end
    S.hoverMx, S.hoverMy, S.hoverAt = mx, my, os.clock()
    local on = Post.plain(false) and Post.under(mx, my, S.postPos, S.signSite) or nil
    if not on then if S.hoverOn then hoverHide() end return false end
    if not S.hoverOn then
        local ok = Post.ui.show("hover", { header = S.hoverHeader or tr("A travelling trader"), body = S.hoverBody or tr("Deal with him on the trading post's Trade tab."), near = nearPost() })
        S.hoverOn = ok and on or nil
    else
        pcall(Post.ui.place, "hover")
    end
    return S.hoverOn ~= nil
end

-- ---------------------------------------------------------------- the Trade tab: a button under each good he deals in
-- The user (2026-12-06): "it says tomorrow he would take whatever.. but it isnt showing up as Sell options for me to
-- choose"; then "Yes, try Trade tab". While a trader is there, the trading post's own Trade tab (the game's
-- generalMarketTradeWidget_C: one targetStockWidget_tradeTarget_C row per good of the chosen category) gets one of the
-- game's own text buttons (menuButton_C) on a second line under each good he deals in:
--   Sell: a good you marked Export or Full that he can carry, above the amount you set to keep at the trading post
--         (the game's rule, forSale), up to SELL_MAX a click, paid from his purse for the visit (purseOf). Under a good
--         marked for export with no amount set: one quiet line of words saying why he takes none
--   Buy:  his wares and garden seed lots (buyLot)
-- Proven with the user on 2026-12-06 (a test button under Planks): AddChild to the row's VerticalBox_0 shows, the game
-- leaves it alone and enabled, and Button_35:IsPressed() reads the click. A row is 830 wide and full, hence the
-- second line; the game's default font (26) made the button 990 wide, 15 fits. The game rebuilds the rows on a change
-- of category and on reopening, so the buttons are put back at every look (the hunting camp's button does the same).
-- Session state is plain values only: a button is remembered by its path and looked up again each frame.
local TAB = { WIDGET = "generalMarketTradeWidget_C", ROW = "targetStockWidget_tradeTarget_C", BUTTON = "/Game/UI/Common/menuButton.menuButton_C",
    LIB = "/Script/UMG.Default__WidgetBlueprintLibrary", LISTS = { "goodsList_basic", "goodsList_advanced" },
    NOTE_W = 770, LOOK_S = 0.3, MARKS_S = 2, STORES_S = 5, SWEEP_S = 1, GAP_S = 0.6, FLASH_S = 2.5, FONT = 15 }
S.tab = S.tab or {}
local function tabPath(o) local ok, p = pcall(function() return o:GetFullName():match("^%S+%s+(.+)$") end); return ok and p or nil end
local function tabFind(p) if type(p) ~= "string" then return nil end local ok, o = pcall(StaticFindObject, p); if ok and valid(o) then return o end return nil end
local function className(o) local ok, s = pcall(function() return o:GetClass():GetFName():ToString() end); return ok and s or nil end

-- What he would pay for a lot of good g sold by hand now: { qty, total, each, stock, keep }, or nil when he takes none.
-- With nil comes, where there is one worth telling, why (in the player's language, the words exportPlan uses): the
-- Trade tab says it under a good marked for export that he does not take.
-- stores = { store = bool, granary = bool } (is there a storehouse / a granary to take it from).
-- post (optional): the trading post, for the game's price once PROVEN.gamePrices.
local function handTerms(w, m, v, g, stores, post)
    if not isGood(g) then return nil end
    local rule = m.rule[g]
    if rule ~= 2 and rule ~= 3 then return nil end                     -- the game's rule: only a good marked Export or Full is for sale
    if m.limit[g] == LIMIT_OWNED then return nil, tr("you trade it with your own regions only") end
    if m.limit[g] == LIMIT_LOCAL then return nil, tr("you trade it with local partners only") end
    if stores and not ((inGranary(g) and stores.granary) or (not inGranary(g) and stores.store)) then
        return nil, inGranary(g) and tr("you have no granary for him to take it from") or tr("you have no storehouse for him to take it from")
    end
    local C = cfg()
    local stock = stockOf(w, g, true)
    local surplus, keep, no = forSale(m, g, stock)
    -- no amount set: the game keeps everything, and so does he. The Trade tab says why under that good, with a capital
    -- and a full stop: "Set an amount to keep at the trading post and the trader buys what is above it."
    if no == "unset" then return nil, tr("set an amount to keep at the trading post and the trader buys what is above it") end
    if no then return nil end
    if surplus < MIN_LOT then
        return nil, tr("nothing above what you keep ({stock} in store, {keep} kept, as set at the trading post)", { stock = stock, keep = keep })
    end
    local each = marketOf(w, g, "export", post) * n0(C.EXPORT_PRICE)
    if each <= 0 then return nil end
    local qty = math.min(surplus, math.max(MIN_LOT, math.floor(n0(C.SELL_MAX))), math.floor(purseOf(w, v) / each))
    if qty < MIN_LOT then return nil, tr("his purse is spent") end
    return { qty = qty, total = math.max(1, math.floor(qty * each + 0.5)), each = each, stock = stock, keep = keep }
end
-- Sell one lot of good g to him by hand (the Trade tab's Sell button). expect: the terms the button showed { qty, total };
-- when they differ now, nothing is sold. Goods first (stock read before and after), then his payment for what left.
-- want (optional): the quantity chosen with the line's - and +.
-- A sale by hand is the lot the button named or nothing: THE STOCK IS COUNTED FIRST (the game's consumeGood takes
-- what there is even when it answers false), and when it no longer covers the lot above the amount to keep, nothing
-- is taken.
local function sellHand(w, L, v, g, expect, want)
    local m = marks(w, true)
    local B = scan(w)
    local t = handTerms(w, m, v, g, { store = B.store ~= nil, granary = B.granary ~= nil }, B.post)
    if not t then return false, tr("he takes none of that now") end
    if want then                                       -- the Trade tab's - and +: this many and no more
        t.qty = math.floor(clamp(n0(want), 0, t.qty))
        if t.qty < 1 then return false, tr("he takes none of that now") end
        t.total = math.max(1, math.floor(t.qty * t.each + 0.5))
    end
    if expect and (expect.qty ~= t.qty or expect.total ~= t.total) then return false, tr("his terms have changed since you looked; nothing was sold") end
    local store = inGranary(g) and B.granary or B.store
    if stockOf(w, g, true) - t.keep < t.qty then return false, tr("his terms have changed since you looked; nothing was sold") end
    local before = stockOf(w, g, false)
    Bridge.log("traders: hand sale, consumeGood(" .. g .. ", " .. t.qty .. ")")
    pcall(function() w.region:consumeGood(g, math.floor(t.qty), store, false, true, false) end)
    local after = stockOf(w, g, false)
    local taken = math.max(0, math.min(t.qty, before - after))
    if taken < math.floor(t.qty) then missed("consumeGood(" .. g .. ", " .. math.floor(t.qty) .. ") for a sale by hand: the stock went from " .. before .. " to " .. after) end
    if taken <= 0 then return false, tr("the goods could not be taken from your stores; nothing was paid") end
    local paid = payWealth(w, math.max(1, math.floor(t.total * taken / t.qty + 0.5)))
    v.sold = type(v.sold) == "table" and v.sold or {}
    local k = tostring(g)
    v.sold[k] = (v.sold[k] or 0) + taken
    v.earned = (v.earned or 0) + paid
    v.byHand = (v.byHand or 0) + paid
    v.purse = math.max(0, purseOf(w, v) - paid)
    local words = tr("{n} {item} for {price} regional wealth", { n = taken, item = itemName(g), price = paid })
    local line = tr("you sold {words} to the trader from {from} (by hand, on the Trade tab)", { words = words, from = v.from })
    logLine(L, w.day, line)
    say("day " .. w.day .. ": " .. line)
    pcall(API.emit, "traders.sold", { day = w.day, from = v.from, goods = taken .. " " .. itemName(g), wealth = paid, byHand = true })
    return true, words
end
-- the Trade tab's list showing now, if it is the list of the player's trading post in the main region
local function tabWidget(w)
    local rn = nil
    pcall(function() rn = w.region:GetFullName() end)
    for _, tw in ipairs(FindAllOf(TAB.WIDGET) or {}) do
        if valid(tw) then
            local ok, yes = pcall(function()
                if not tw:IsVisible() then return false end
                local b = tw.building
                if not valid(b) or math.floor(n0(b.Data.bType)) ~= TRADING_POST then return false end
                local own = b.ownerPawn
                if not (valid(own) and own:GetFullName() == w.meName) then return false end
                local reg = b.Region
                return rn == nil or not valid(reg) or reg:GetFullName() == rn
            end)
            if ok and yes then return tw end
        end
    end
    return nil
end
local function tabAnyVisible()
    for _, tw in ipairs(FindAllOf(TAB.WIDGET) or {}) do
        if valid(tw) then local ok, vis = pcall(function() return tw:IsVisible() end); if ok and vis then return true end end
    end
    return false
end
-- every row of a trade list: fn(row, box) with box the row's VerticalBox_0 (its first child is the game's own line)
local function tabRows(tw, fn)
    for _, ln in ipairs(TAB.LISTS) do
        pcall(function()
            local list = tw[ln]
            if not valid(list) then return end
            for k = 0, list:GetChildrenCount() - 1 do
                local row = list:GetChildAt(k)
                if valid(row) and className(row) == TAB.ROW then
                    local box = row.VerticalBox_0
                    if valid(box) and className(box) == "VerticalBox" then fn(row, box) end
                end
            end
        end)
    end
end
-- our lines under a row: every child after the game's own first one (the game puts one child in this box)
local function tabOurs(box)
    local ours = {}
    for k = 1, box:GetChildrenCount() - 1 do
        local c = box:GetChildAt(k)
        if valid(c) then ours[#ours + 1] = c end
    end
    return ours
end
-- The note at the foot of the tab (see tabNote below). The tab's own column, main_vb, holds three things of the
-- game's: a hidden header, the row of categories, and the box around the list (at most 256 high, inside a tab fixed at
-- 315). Anything after those three is ours. Returns main_vb, the list's box, and our note if it stands.
local function tabFoot(tw)
    local vb, list, note = nil, nil, nil
    pcall(function()
        vb = tw.main_vb
        if not (valid(vb) and className(vb) == "VerticalBox") then vb = nil; return end
        list = vb:GetChildAt(2)
        if not (valid(list) and className(list) == "SizeBox") then list = nil end
        for k = vb:GetChildrenCount() - 1, 3, -1 do
            local c = vb:GetChildAt(k)
            if valid(c) then
                -- ours is a SizeBox (it holds the note to the tab's width) around the note's text
                if className(c) == "SizeBox" and not note then note = c else c:RemoveFromParent() end
            end
        end
    end)
    return vb, list, note
end
-- the note off, and the list back to its own height (the game fits the tab's height to what is in it by itself)
local function tabNoteOff(tw)
    local vb, list, note = tabFoot(tw)
    if note then pcall(function() note:RemoveFromParent() end) end
    S.tab.note = nil
    local full = tonumber(S.tab.listMax)
    if list and full and math.abs(n0(list.MaxDesiredHeight) - full) > 0.5 then pcall(function() list:SetMaxDesiredHeight(full) end) end
    return note ~= nil
end
-- take every line of ours off every trade list, shown or not (the visit is over, or the plugin stops)
local function tabSweep()
    local n = 0
    for _, tw in ipairs(FindAllOf(TAB.WIDGET) or {}) do
        if valid(tw) then
            if tabNoteOff(tw) then n = n + 1 end
            tabRows(tw, function(row, box)
                for _, b in ipairs(tabOurs(box)) do pcall(function() b:RemoveFromParent() end); n = n + 1 end
            end)
        end
    end
    S.tab.active, S.tab.pressed, S.tab.hold, S.tab.dirty = {}, nil, nil, false
    return n
end
-- a plain widget of the engine's own kind, owned by the row (StaticConstructObject into the row's WidgetTree: the
-- Settings tab's way, proven there)
local function tabNew(kind, row)
    local c = classOf("/Script/UMG." .. kind)
    local tree = row.WidgetTree
    if not (c and valid(tree)) then return nil end
    local ok, w = pcall(StaticConstructObject, c, tree)
    if ok and valid(w) then return w end
    return nil
end
-- One line (the user, 2026-12-06: "a + - quantity selection along with a sell button"), a HorizontalBox of seven:
--   0 words  1 minus  2 count  3 plus  4 total  5 coin  6 the Sell / Buy button
-- The - and + wear the row's own button style (with a hidden picture inside for their size, as the game's have), the
-- texts the font and colour of the row's price, the coin is the row's own coin picture.
local TAB_PARTS = 7
local function tabMakeLine(row, box, lib, cls, pc)
    local line = tabNew("HorizontalBox", row)
    if not line then return nil, "the line could not be made" end
    local font, colour = nil, nil
    pcall(function() font = row.priceTxt.Font; colour = row.priceTxt.ColorAndOpacity end)
    -- The user (2026-12-06): "the bolded font is too pronounced". The price's font is the game's heavy numeral face
    -- (GermaniaOne 14): right for a number, too loud for a sentence. The words take the font of the good's name on the
    -- same row (semi-bold italic 12) and stand back a little; the numbers keep the numeral face at the stock's size.
    local nameFont = nil
    pcall(function() nameFont = row.TextBox_resource_name.Font end)
    local function text(justify, minWidth, quiet)
        local t = tabNew("TextBlock", row)
        if not t then return nil end
        if quiet and nameFont then
            pcall(function() t:SetFont(nameFont) end)
            pcall(function() t:SetRenderOpacity(0.8) end)
        else
            -- the size is changed on our own text's copy, never on the game's price text
            pcall(function() if font then t:SetFont(font); local f = t.Font; f.Size = 13; t:SetFont(f) end end)
        end
        pcall(function() if colour then t:SetColorAndOpacity(colour) end end)
        if justify then pcall(function() t:SetJustification(justify) end) end
        if minWidth then pcall(function() t:SetMinDesiredWidth(minWidth) end) end
        return t
    end
    -- the first picture inside a widget of the game's (a button's sign, the coin beside the price)
    local function pictureIn(wdg, depth)
        if not valid(wdg) or (depth or 0) > 4 then return nil end
        if className(wdg) == "Image" then return wdg end
        local found = nil
        pcall(function()
            if wdg.GetChildrenCount then
                for k = 0, wdg:GetChildrenCount() - 1 do
                    found = found or pictureIn(wdg:GetChildAt(k), (depth or 0) + 1)
                end
            end
        end)
        return found
    end
    local function small(src)
        local b, img = tabNew("Button", row), tabNew("Image", row)
        if not (b and img) then return nil end
        -- (SetStyle takes the style BY VALUE: the engine's UButton::SetStyle copies the whole FButtonStyle struct
        -- into the new button, so ours keeps its own copy and nothing done to it later reaches the game's button.
        -- The pictures the brushes point at are the game's own objects, shared, and are never changed here.)
        pcall(function() b:SetStyle(src.WidgetStyle) end)
        local picture = pictureIn(src)
        pcall(function() if picture then img:SetBrush(picture.Brush) end; img:SetVisibility(2) end)   -- hidden: it only gives the size
        pcall(function() b:SetContent(img) end)
        -- a new button pads its content 4, 2; the game's own pad theirs 0 (read 2026-12-06: ours came out 40x35, theirs 32x31)
        pcall(function() img.Slot:SetPadding({ Left = 0, Top = 0, Right = 0, Bottom = 0 }) end)
        return b
    end
    local words = text(nil, nil, true)
    local minus = small(row.button_decrease_amt)
    local count = text(1, 34)
    local plus = small(row.button_increase_amt)
    local total = text(2, 30)
    local coin = tabNew("Image", row)
    local act = lib:Create(pc, cls, pc)
    if not (words and minus and count and plus and total and coin and valid(act)) then return nil, "a piece of the line could not be made" end
    pcall(function() local c = pictureIn(row.HorizontalBox_38); if c then coin:SetBrush(c.Brush) end end)
    pcall(function() act.FontSize = TAB.FONT end)
    local function add(w, left, right)
        local slot = line:AddChild(w)
        if valid(slot) then pcall(function() slot:SetPadding({ Left = left or 0, Top = 0, Right = right or 0, Bottom = 0 }); slot:SetVerticalAlignment(2) end) end
    end
    add(words, 0, 14); add(minus); add(count, 2, 2); add(plus); add(total, 14, 3); add(coin, 0, 14); add(act)
    local slot = box:AddChild(line)
    if valid(slot) then pcall(function() slot:SetHorizontalAlignment(3); slot:SetPadding({ Left = 0, Top = 2, Right = 8, Bottom = 4 }) end) end
    return line
end
local function tabSetText(tb, s)
    local ok, cur = pcall(function() return tb:GetText():ToString() end)
    if not ok or cur ~= s then pcall(function() tb:SetText(FText(s)) end) end
end
local function tabShow(wdg, vis)
    pcall(function() if wdg:GetVisibility() ~= vis then wdg:SetVisibility(vis) end end)
end
local function tabTotal(kind, q, each)
    if kind == "sell" then return math.max(1, math.floor(q * each + 0.5)) end
    return math.ceil(q * each)
end
local function tabTotalText(kind, pay, total)
    if kind == "sell" then return "+" .. total end
    if pay == "silver" then return tr("{n} silver", { n = total }) end
    return tostring(total)
end
-- write a line's words and numbers; returns the paths of its three buttons and two number texts (or nil)
local function tabFill(line, l)
    local p = {}
    local ok = pcall(function()
        local words, minus, count, plus, total, coin, act = line:GetChildAt(0), line:GetChildAt(1), line:GetChildAt(2), line:GetChildAt(3),
            line:GetChildAt(4), line:GetChildAt(5), line:GetChildAt(6)
        tabSetText(words, l.words)
        local ctl = l.flashOnly and 1 or 0                      -- Collapsed, or Visible
        tabShow(minus, ctl); tabShow(plus, ctl); tabShow(act, ctl)
        tabShow(count, l.flashOnly and 1 or 4); tabShow(total, l.flashOnly and 1 or 4)
        tabShow(coin, (l.flashOnly or l.pay == "silver") and 1 or 4)
        if not l.flashOnly then
            tabSetText(count, tostring(l.q))
            tabSetText(total, tabTotalText(l.kind, l.pay, l.total))
            local tb = act.TextBlock
            local f = tb.Font
            if math.floor(n0(f.Size)) ~= TAB.FONT then f.Size = TAB.FONT; tb:SetFont(f) end
            tabSetText(tb, l.act)
            -- the game's text button is never narrower than 300 (a SizeBox inside it): too wide for one word
            local sb = act.Button_35:GetChildAt(0)
            if className(sb) == "SizeBox" and n0(sb.MinDesiredWidth) > 1 then sb:SetMinDesiredWidth(0) end
        end
        p.minus, p.plus, p.act, p.count, p.total = tabPath(minus), tabPath(plus), tabPath(act), tabPath(count), tabPath(total)
    end)
    if ok and p.minus and p.plus and p.act then return p end
    return nil
end
local function eachWords(each)
    if each == math.floor(each) then return string.format("%d", each) end
    return string.format("%.1f", each)
end
-- the lines for good g: what stands under its row (post: the tab's own trading post, only once PROVEN.gamePrices)
local function tabLines(w, m, v, g, seeds, now, post)
    local C, T = cfg(), S.tab
    local lines = {}
    local selling = false
    if C.OFFERS and not m.rule[g] then
        for i, o in ipairs(v.offers or {}) do
            if o.item == g and offerLeft(o) >= 1 then
                selling = true
                local t = offerTerms(w, o, post)
                if t.qty >= 1 then lines[#lines + 1] = { kind = "buy", item = g, offer = i, max = t.qty, each = t.each, pay = t.pay, note = t.kind } end
            end
        end
    end
    for _, o in ipairs(seeds) do
        if o.item == g then
            selling = true
            local t = offerTerms(w, o, post)
            if t.qty >= 1 then lines[#lines + 1] = { kind = "seed", item = g, max = t.qty, each = t.each, pay = t.pay, note = t.kind } end
        end
    end
    local whyNot = nil
    if not selling then
        local t, why = handTerms(w, m, v, g, T.stores, post)
        if t then lines[#lines + 1] = { kind = "sell", item = g, max = t.qty, each = t.each }
        elseif why and (m.rule[g] == 2 or m.rule[g] == 3) then whyNot = why end
    end
    T.qty = T.qty or {}
    for _, l in ipairs(lines) do
        l.key = l.kind .. ":" .. g
        l.q = math.floor(clamp(tonumber(T.qty[l.key]) or l.max, 1, l.max))
        l.total = tabTotal(l.kind, l.q, l.each)
        local a = { each = eachWords(l.each) }
        if l.kind == "sell" then l.words, l.act = tr("He pays {each} each", a), tr("Sell")
        -- the reason for a kinder price stands after it: " (a young village's price)", " (he sees your people are hungry)" ...
        else l.words, l.act = tr("He asks {each} each", a) .. (l.note or ""), tr("Buy") end
    end
    -- a good you marked for export that he does not take: one quiet line of words saying why (no - / +, no button).
    -- With no amount to keep set it reads "Set an amount to keep at the trading post and the trader buys what is above it."
    if whyNot then lines[#lines + 1] = { kind = "sell", item = g, flash = true, flashOnly = true, words = cap(whyNot) .. "." } end
    -- what the last click on this good did, shown in its line's words for a moment (and no click taken meanwhile)
    local f = T.flash and T.flash[g]
    if f and now < f.untilT then
        local hit = false
        for _, l in ipairs(lines) do
            if (l.kind == "sell") == (f.kind == "sell") then l.words, l.flash, hit = f.text, true, true end
        end
        if not hit then lines[#lines + 1] = { kind = f.kind, item = g, flash = true, flashOnly = true, words = f.text } end
    elseif f then T.flash[g] = nil end
    return lines
end
-- The note at the foot of the tab. The user (2026-12-06): "I only see the sell button": his wares were there, but a
-- list is long (food: 1,333 high in a window of 256) and what he sells mostly stands in its second half, far below
-- the fold, or in another category altogether. So one quiet sentence under the list, always in view, says what he
-- sells and where; the list gives up the note's height while it stands (the tab itself is fixed at 315 high).
-- seen[good] = true for every row of the lists shown now.
local function tabNoteText(v, m, seeds, seen, w)
    -- his purse and his days stand in the note too: the most he takes at a click is capped by what he has left to pay
    local left = math.floor(w and purseOf(w, v) or math.max(0, n0(v.purse)))
    local stay = w and math.max(0, n0(v.leave) - n0(w.day)) or 0
    local purse = stay <= 1 and tr("He has {n} regional wealth left to pay you with and stays a day more.", { n = left })
        or tr("He has {n} regional wealth left to pay you with and stays about {d} more days.", { n = left, d = stay })
    local here, away, had = {}, {}, {}
    local function put(g)
        if had[g] then return end
        had[g] = true
        if seen[g] then here[#here + 1] = itemName(g) else away[#away + 1] = itemName(g) end
    end
    if cfg().OFFERS then
        for _, o in ipairs(v.offers or {}) do if offerLeft(o) >= 1 and not m.rule[o.item] then put(o.item) end end
    end
    for _, o in ipairs(seeds) do put(o.item) end
    if #here == 0 and #away == 0 then return purse end
    if #here == 0 then
        return tr("The trader from {from} also sells {goods}: choose their category to find the Buy button under each.", { from = v.from, goods = andList(away) }) .. " " .. purse
    end
    local s = tr("The trader from {from} sells {goods} here: scroll to each of them for its Buy button.", { from = v.from, goods = andList(here) })
    if #away > 0 then s = s .. " " .. tr("In other categories: {goods}.", { goods = andList(away) }) end
    return s .. " " .. purse
end
local function tabNote(tw, text)
    local T = S.tab
    if not text then tabNoteOff(tw); return end
    local vb, list, note = tabFoot(tw)
    if not (vb and list) then return end
    -- the list's own height, read while no note of ours stands under it
    if not note and n0(list.MaxDesiredHeight) > 100 then T.listMax = n0(list.MaxDesiredHeight) end
    if not T.listMax then return end
    local words = nil
    if note then pcall(function() words = note:GetChildAt(0) end) end
    if note and not (valid(words) and className(words) == "TextBlock") then pcall(function() note:RemoveFromParent() end); note = nil end
    if not note then
        -- a text that wraps wants its whole unwrapped width (read 2026-12-06: 1,088, and the tab's column grew to
        -- 1,108 with it), so it stands in a box of the list's width
        note, words = tabNew("SizeBox", tw), tabNew("TextBlock", tw)
        if not (note and words) then T.error = "the note could not be made"; return end
        pcall(function() note:SetWidthOverride(TAB.NOTE_W); note:SetContent(words) end)
        -- the lettering of the list's own headings ("minor trade"): the game's choice for words on this background
        pcall(function()
            -- (each child is checked before a call on it: pcall does not catch a call on a widget that is not there)
            local first = list:GetChildAt(0)
            if not valid(first) then return end
            local head = first:GetChildAt(0)
            if not valid(head) then return end
            local src = nil
            for k = 0, head:GetChildrenCount() - 1 do
                local c = head:GetChildAt(k)
                if className(c) == "Overlay" then
                    for j = 0, c:GetChildrenCount() - 1 do
                        local x = c:GetChildAt(j)
                        if className(x) == "localizedTextBox_C" then src = x.TextBlock_16 end
                    end
                end
            end
            if valid(src) then
                words:SetFont(src.Font)
                local f = words.Font
                if n0(f.Size) > 13 then f.Size = 13; words:SetFont(f) end
                words:SetColorAndOpacity(src.ColorAndOpacity)
            end
        end)
        pcall(function() words:SetAutoWrapText(true) end)
        local slot = vb:AddChild(note)
        -- centred in the tab's column like the game's own things there, which leaves a margin of about 35 either side
        -- (the user, 2026-12-06, of the note hard against the left edge: "the words overlap on the left side like it
        -- needs margin or padding on the left")
        if valid(slot) then pcall(function() slot:SetPadding({ Left = 0, Top = 4, Right = 0, Bottom = 0 }); slot:SetHorizontalAlignment(2) end) end
        T.dirty, T.notes = true, (T.notes or 0) + 1
    end
    tabSetText(words, text)
    -- Room for the note. The user (2026-12-06): "can you resize the window to be slightly larger? ... the extra words
    -- at the bottom squishes the usable portion". Nothing to do but leave the list its own height: the game itself
    -- eases the tab's height (the building panel's SizeBox "trade_sizeBox") towards what is in it, 315 without the
    -- note and about 363 with it. NEVER set that box's height from here: tried on 2026-12-06, the game eased it back
    -- up, the mod pulled it down again at every look, and the user saw the tab "refreshing and resizing from smaller
    -- to taller".
    if math.abs(n0(list.MaxDesiredHeight) - T.listMax) > 0.5 then pcall(function() list:SetMaxDesiredHeight(T.listMax) end) end
    T.note = text
end
local function tabLook(now)
    local C, T = cfg(), S.tab
    local on = API ~= nil and C.ENABLED == true and C.TAB_BUTTONS ~= false and S.active == true
        and not (Bridge.featureOn and not Bridge.featureOn("traders"))
    if not on then
        if T.dirty and now - (T.sweptAt or 0) >= TAB.SWEEP_S then T.sweptAt = now; tabSweep() end
        return
    end
    if not tabAnyVisible() then T.active, T.pressed, T.hold = {}, nil, nil; return end
    local t0 = os.clock()
    local w = world()
    if not w then return end
    local v = levelRec(w.level, true).visit
    if not v then return end
    local tw = tabWidget(w)
    if not tw then T.active, T.pressed, T.hold = {}, nil, nil; return end
    if not T.marksAt or now - T.marksAt >= TAB.MARKS_S then marks(w, true); T.marksAt = now end
    if not T.stores or now - (T.storesAt or 0) >= TAB.STORES_S then
        local B = scan(w)
        T.stores, T.storesAt = { store = B.store ~= nil, granary = B.granary ~= nil }, now
    end
    local m = marks(w, false)
    -- a hungry village: he adds one kind of provisions to his wares, once a visit (the dialog did this when opened)
    if T.marksAt == now and addFoodIfHungry(w, v, m) then save() end
    local seeds = seedOffers(w, v)
    local lib, cls = classOf(TAB.LIB), classOf(TAB.BUTTON)
    local okp, pc = pcall(FindFirstOf, "PlayerController")
    if not (lib and cls and okp and valid(pc)) then T.error = "no widget library, button class or player controller"; return end
    local active, seen = {}, {}
    -- (the tab's own trading post, checked by tabWidget above: asked for its prices only once PROVEN.gamePrices)
    local post = nil
    if PROVEN.gamePrices then pcall(function() post = tw.building end) end
    tabRows(tw, function(row, box)
        local g = math.floor(n0(row.ItemId))
        seen[g] = true
        local lines = tabLines(w, m, v, g, seeds, now, post)
        local ours = tabOurs(box)
        -- anything of ours that is not a whole line (an older button, a broken line) goes, and is made again
        local whole = {}
        for _, c in ipairs(ours) do
            local okc, n = pcall(function() return c:GetChildrenCount() end)
            if className(c) == "HorizontalBox" and okc and n == TAB_PARTS and #whole < #lines then whole[#whole + 1] = c
            else pcall(function() c:RemoveFromParent() end) end
        end
        for i, l in ipairs(lines) do
            local line = whole[i]
            if not line then
                local why
                line, why = tabMakeLine(row, box, lib, cls, pc)
                if not line then T.error = why; return end
                T.made, T.dirty = (T.made or 0) + 1, true
            end
            local p = tabFill(line, l)
            if p then
                active[#active + 1] = { minus = p.minus, plus = p.plus, act = p.act, count = p.count, totalText = p.total, kind = l.kind, item = l.item,
                    offer = l.offer, q = l.q, max = l.max, each = l.each, total = l.total, pay = l.pay, key = l.key, flash = l.flash }
            end
        end
    end)
    T.active = active
    local okn, en = pcall(function() tabNote(tw, next(seen) and tabNoteText(v, m, seeds, seen, w) or nil) end)
    if not okn then T.error = "note: " .. tostring(en) end
    T.ms = math.floor((os.clock() - t0) * 10000 + 0.5) / 10
end
local function tabAct(a)
    local w = world()
    if not w then return end
    local L = levelRec(w.level)
    local v = L.visit
    if not v then return end
    local ok, words
    if a.kind == "sell" then
        ok, words = sellHand(w, L, v, a.item, { qty = a.q, total = a.total }, a.q)
    elseif a.kind == "seed" then
        local lot = nil
        for _, o in ipairs(seedOffers(w, v)) do if o.item == a.item then lot = o end end
        if lot then ok, words = buyLot(w, L, v, lot, { qty = a.q, total = a.total, pay = a.pay }, a.q) else ok, words = false, tr("your stores have some of that now") end
    else
        ok, words = buyOffer(w, L, v, a.offer, { qty = a.q, total = a.total, pay = a.pay }, a.q)
    end
    save()
    local T = S.tab
    T.flash = T.flash or {}
    T.flash[a.item] = { kind = a.kind, untilT = os.clock() + TAB.FLASH_S,
        text = ok and (a.kind == "sell" and tr("Sold: {words}", { words = words }) or tr("Bought: {words}", { words = words })) or (cap(tostring(words)) .. ".") }
    T.last = (ok and "done: " or "refused: ") .. tostring(words)
    if T.qty then T.qty[a.key] = nil end                       -- the next lot starts at the most he takes again
    T.lookAt, T.marksAt = 0, nil
end
-- one step of a line's quantity (its - or +): the number and the total are rewritten at once
local function tabStep(a, by)
    local T = S.tab
    T.qty = T.qty or {}
    local q = math.floor(clamp((tonumber(T.qty[a.key]) or a.q) + by, 1, a.max))
    if q == a.q then return end
    T.qty[a.key], a.q = q, q
    a.total = tabTotal(a.kind, q, a.each)
    local c, t = tabFind(a.count), tabFind(a.totalText)
    if c then tabSetText(c, tostring(q)) end
    if t then tabSetText(t, tabTotalText(a.kind, a.pay, a.total)) end
end
-- every frame while lines show (no hook; the hunting camp's way): a press on - or + steps the quantity, and goes on
-- stepping while held; a press on Sell / Buy that is let go over the button is a click
local function tabPress(now)
    local T = S.tab
    for _, a in ipairs(T.active) do
        if not a.flash and a.max then
            for _, side in ipairs({ "minus", "plus" }) do
                local b = tabFind(a[side])
                if b then
                    local ok, down = pcall(function() return b:IsPressed() end)
                    local id = a[side]
                    if ok and down then
                        local by = side == "minus" and -1 or 1
                        local h = T.hold
                        if not h or h.id ~= id then
                            T.hold = { id = id, since = now, last = now }
                            tabStep(a, by)
                        elseif now - h.since > 0.4 and now - h.last > 0.07 then
                            h.last = now
                            tabStep(a, by * (now - h.since > 1.6 and 3 or 1))
                        end
                    elseif T.hold and T.hold.id == id then T.hold = nil end
                end
            end
            local b = tabFind(a.act)
            if b then
                local ok, down, over = pcall(function() local x = b.Button_35; return x:IsPressed(), x:IsHovered() end)
                if ok then
                    if down then T.pressed = a.act
                    elseif T.pressed == a.act then
                        T.pressed = nil
                        if over and now - (T.lastAct or 0) >= TAB.GAP_S then
                            T.lastAct, T.clicks = now, (T.clicks or 0) + 1
                            local act = { kind = a.kind, item = a.item, offer = a.offer, q = a.q, total = a.total, pay = a.pay, key = a.key }
                            later(function() tabAct(act) end)
                        end
                    end
                end
            end
        end
    end
end
local function tabFrame()
    local T = S.tab
    local now = os.clock()
    if T.active and #T.active > 0 then tabPress(now) end
    if now - (T.lookAt or 0) < TAB.LOOK_S then return end
    T.lookAt = now
    local ok, e = pcall(tabLook, now)
    if not ok then T.error = tostring(e) end
end

-- ---------------------------------------------------------------- the clocks
-- the game's own travelling merchants: is one at the trading post now? (reads only; about 18 people)
local function merchantAtPost()
    local p = S.postPos
    if not p then return nil end
    local eng = FindFirstOf("RTSMultiEngineCPP")
    if not valid(eng) then return nil end
    local UNIT = classOf("/Script/ManorLords.SMUnit")
    local found = nil
    pcall(function()
        local fm = eng.freeMerchants
        for i = 1, #fm do
            local u = fm[i]
            if isA(u, UNIT) then
                local r = u.realPos
                local d = math.sqrt((n0(r.X) - p.x) ^ 2 + (n0(r.Y) - p.y) ^ 2) / 100
                if d <= ARRIVE_M then found = math.floor(d); break end
            end
        end
    end)
    return found
end
local function signUpkeep(w, L, v)
    if not Post then return end
    if not v.site then
        if v.siteTried and w.day < v.siteTried + 3 then return end
        v.siteTried = w.day
        local B = scan(w)
        if not B.post then return end
        local site, why = Post.chooseSite(Bridge.world(), B.post)
        if site then v.site = site; v.siteWhy = nil else v.siteWhy = why end
        save()
        return
    end
    S.signSite = v.site
    if (S.ticks or 0) % 5 ~= 0 and not S.signNow then return end
    S.signNow = nil                                   -- (set by start: the cart comes back at the first look after a restart)
    if Post.signStanding() > 0 then return end
    if (S.signTries or 0) >= 3 then return end
    S.signTries = (S.signTries or 0) + 1
    local n, why = Post.signPut(v.site)
    say("the trader's cart and flag put up beside the trading post: " .. n .. " pieces" .. (why and (" (" .. tostring(why) .. ")") or ""))
end
local function tick()
    S.ticks = (S.ticks or 0) + 1
    local C = cfg()
    local P = postLib()
    local wk = P and P.worldNow() or nil
    if wk ~= S.worldKey then
        S.worldKey, S.postPos, S.signSite, S.hoverOn, S.signTries = wk, nil, nil, nil, 0
        if P then P.forgetOldWorld(wk) end
    end
    if not wk or not API then S.active = false; return end
    if S.stale then S.stale = nil; hoverHide() end                          -- the records were replaced (a load)
    if not C.ENABLED then
        S.active = false
        if S.hoverOn then hoverHide() end
        if P and P.signAny() then signDown("switched off") end
        return
    end
    local level = "Unknown"
    pcall(function() level = Bridge.levelName() end)
    local L = levelRec(level, true)
    local v = L.visit
    S.active = v ~= nil
    -- (a merchant held by the step merchant_hold in a visit that is over, as after loading an older save: let go)
    if L.hold and not v and holdRelease(L) then save() end
    if not v and not L.due then
        if P and P.signAny() then signDown("no trader") end
        return
    end
    local w = world()
    if not w then return end
    if not S.postPos or S.ticks % 20 == 0 then
        local B = scan(w)
        S.postPos = B.post and posOf(B.post) or nil
    end
    if not v then
        -- a visit is due: it begins when one of the game's merchants reaches the post (every other look)
        if C.ARRIVE_WITH_MERCHANT and S.ticks % 2 == 0 then
            local d = merchantAtPost()
            if d then levelRec(level); startVisit(w, levelRec(level), "merchant") end
        end
        return
    end
    if w.day > v.leave then endVisit(w, levelRec(level), tr("his days were up")); return end
    if PROVEN.sign and C.SIGN then signUpkeep(w, levelRec(level), v)
    elseif P and P.signAny() then signDown("the sign is off") end
    -- the hover card's words (plain text kept for the hover service, which reads nothing itself)
    local stay = math.max(0, v.leave - w.day)
    S.hoverHeader = tr("A travelling trader")
    local Origin = cap(originWords(v))
    local bits = { stay <= 1 and tr("{Origin}. He has set up beside your trading post for a day more.", { Origin = Origin })
        or tr("{Origin}. He has set up beside your trading post for about {n} more days.", { Origin = Origin, n = stay }) }
    bits[#bits + 1] = (C.OFFERS and #(v.offers or {}) > 0) and tr("He buys the goods you mark for export, above the amount you set to keep, and sells goods you do not import.")
        or tr("He buys the goods you mark for export, above the amount you set to keep.")
    -- what the dialog used to say, kept short: what he has taken so far, and where to deal with him
    local sold = soldWords(v)
    if sold then bits[#bits + 1] = tr("So far he has bought {sold} for {n} regional wealth.", { sold = sold, n = v.earned or 0 }) end
    if C.TAB_BUTTONS ~= false then bits[#bits + 1] = tr("Open the trading post's Trade tab to sell to him or buy from him.") end
    S.hoverBody = table.concat(bits, " ")
end
local function onDay(cal)
    local C = cfg()
    if not C.ENABLED or not API then return end
    if Bridge.featureOn and not Bridge.featureOn("traders") then return end
    local w = world()
    if not w then return end
    local L = levelRec(w.level)
    local day = tonumber(cal and cal.daysTotal) or w.day
    local v = L.visit
    if v then
        -- a trader stands at a trading post: with the post pulled down (or lost with the region) he packs up and
        -- goes, and nothing is bought that day (2026-12-13; until then he went on buying from a village with no post)
        local B = scan(w)
        if not B.post then endVisit(w, L, tr("your trading post is gone")); save(); return end
        local days = math.min(2, day - (v.lastSale or day))
        if days > 0 then
            v.lastSale = day
            local ok, e = pcall(sellDay, w, L, v, days, B)
            if not ok then S.sellError = tostring(e) end
        end
        if day >= v.leave then endVisit(w, L, tr("his days were up")) end
        save()
        return
    end
    if not L.nextDay then L.nextDay = day + math.max(1, math.floor(n0(C.FIRST_AFTER_DAYS))); save(); return end
    if day < L.nextDay then return end
    local ok, why = eligible(w, scan(w))
    if not ok then L.nextDay, L.waitWhy, L.due = day + 5, why, nil; save(); return end
    if C.ARRIVE_WITH_MERCHANT then
        if not L.due then L.due = { since = day }; S.active = false; save(); return end
        if day - (L.due.since or day) < n0(C.MERCHANT_WAIT_DAYS) then return end
        startVisit(w, L, "road")
    else
        startVisit(w, L, "road")
    end
end

-- ---------------------------------------------------------------- reports
local function visitOut(w, v)
    if not v then return "none" end
    local o = { from = v.from, lord = v.lord, arrived = v.arrive, leaves = v.leave, how = v.how, sold = soldWords(v) or "nothing yet", earned = v.earned or 0,
        spent = v.spent or 0, offers = {}, sign = v.site and ("x " .. v.site.x .. ", y " .. v.site.y .. ", " .. v.site.ring .. " m from the post") or (v.siteWhy or "no place chosen") }
    for _, of in ipairs(v.offers or {}) do o.offers[#o.offers + 1] = of.qty .. " " .. itemName(of.item) .. (of.bought and (" (bought " .. of.bought .. ")") or "") end
    return o
end
local function cmdStatus()
    local C = cfg()
    local out = { enabled = C.ENABLED == true, proven = PROVEN, active = S.active == true, hover = S.hoverOn or "nothing", postPos = S.postPos, steps = S.steps,
        errors = { ui = S.uiError, sell = S.sellError, postLoad = S.postLoadError } }
    pcall(function()
        local w = world()
        if not w then out.world = "no settlement"; return end
        local L = levelRec(w.level, true)
        out.day, out.map = w.day, w.level
        out.visit = visitOut(w, L.visit)
        out.nextVisitDay = L.nextDay or "not set yet (set at the next game day)"
        out.due = L.due and ("since day " .. tostring(L.due.since) .. (C.ARRIVE_WITH_MERCHANT and ", waiting for a travelling merchant to reach the post" or "")) or "no"
        out.waitWhy = L.waitWhy
        out.history = L.history
        out.lately = {}
        for i = #L.log, math.max(1, #L.log - 14), -1 do out.lately[#out.lately + 1] = "day " .. tostring(L.log[i].day) .. ": " .. tostring(L.log[i].text) end
        out.signStanding = Post and Post.signStanding() or 0
        out.purseLeft = L.visit and L.visit.purse or nil
        out.merchantHeld = L.hold and ("since day " .. tostring(L.hold.day) .. ", his own Speed " .. tostring(L.hold.base) .. " (step merchant_hold)") or "none"
    end)
    local T = S.tab
    out.tradeTab = { on = C.TAB_BUTTONS ~= false, linesShown = T.active and #T.active or 0, made = T.made or 0, clicks = T.clicks or 0, last = T.last,
        lookMs = T.ms, error = T.error, note = T.note, listHeight = T.listMax }
    return out
end
-- Would a trader come, what would he buy, what would he offer. Reads only (nothing is written, not even the records).
-- args: { people = 30 } pretends a village of that size (a young village's terms).
local function cmdDry(args)
    args = args or {}
    local w = world()
    if not w then return { ok = false, error = "no settlement" } end
    if args.people then w.people = tonumber(args.people) or w.people end
    S.hungerCache = nil
    local C = cfg()
    local L = levelRec(w.level, true)
    local m = marks(w, true)
    local B = scan(w)
    local out = { ok = true, day = w.day, people = w.people, region = regionName(w.region), wealth = wealthOf(w), silver = silverOf(w),
        hunger = hunger(w), young = isEarly(w), importFee = importFee() }
    out.post = B.post and { at = posOf(B.post), workers = n0(B.post.numActiveWorkerFamilies), connected = B.post.isConnectedToTradeNetwork == true } or "none"
    out.storehouse, out.granary = B.store ~= nil, B.granary ~= nil
    local ok, why = eligible(w, B)
    out.wouldCome = ok and "yes" or ("no: " .. tostring(why))
    out.nextVisitDay = L.nextDay or ("not set yet: day " .. (w.day + math.floor(n0(C.FIRST_AFTER_DAYS))) .. " if set today")
    out.due = L.due and L.due.since or "no"
    out.visitNow = visitOut(w, L.visit)
    local o = pickOrigin(w, w.level .. ":" .. w.day)
    out.aTraderTodayWouldComeFrom = cap(originWords({ from = o.name, lord = o.lord, people = o.people })) .. " (" .. string.format("%.1f", o.km or 0) .. " km)"
    out.marks = { export = {}, import = {}, readError = m.error }
    for _, g in ipairs(m.export) do out.marks.export[#out.marks.export + 1] = itemName(g) .. " (" .. g .. ", " .. RULE_NAMES[m.rule[g]] .. ", keep " .. tostring(m.target[g]) .. ", partners " .. tostring(LIMIT_NAMES[m.limit[g] or 0]) .. ")" end
    for _, g in ipairs(m.import) do out.marks.import[#out.marks.import + 1] = itemName(g) .. " (" .. g .. ", up to " .. tostring(m.target[g]) .. ")" end
    local plan, skipped = exportPlan(w, m, 1, nil, L.visit and L.visit.purse or nil, B.post)
    out.wouldBuyADay = {}
    for _, l in ipairs(plan) do
        out.wouldBuyADay[#out.wouldBuyADay + 1] = l.qty .. " " .. itemName(l.item) .. " for " .. l.total .. " (in store " .. l.stock .. ", kept " .. l.keep .. " as set at the trading post, for sale " .. (l.stock - l.keep) .. ", price " .. l.market .. ")"
    end
    -- beside the game's own merchants (read from the game's code on 2026-12-13, untested in play; the head of this file)
    out.besideTheGame = "the game's own travelling merchants already buy exports (about 10 units a visit, 50 with a pack animal, from the trading post's own stock, above the amount you set) and sell imports at the post. This trader follows the same rules: only a good marked Export or Full, only what lies above the amount set to keep, and a good with no amount set (-1) is not sold at all. What he adds: more than about ten units a visit, every store of the region, and goods the game's merchants need a trade route for; and he sells goods you do not import. The whole price goes to regional wealth: no trade tax, nothing to or from the treasury for a sale"
    out.prices = PROVEN.gamePrices and "asked of the game (the trading post's getPriceOfGood and the region's export and import modifiers); the plugin's own price where the game gives none"
        or "the plugin's own (the region's getPriceOfGood, else its list): asking the game for the post's price and the two modifiers is not proven yet (step prices)"
    out.wealthMovedBy = PROVEN.addWealth and "the game's addRegionalWealth" or "a write of regionalWealth (the game's addRegionalWealth is not proven yet: step wealth_once)"
    out.leaves = {}
    for _, s in ipairs(skipped) do out.leaves[#out.leaves + 1] = itemName(s.item) .. ": " .. s.why end
    local offers = (L.visit and L.visit.offers) or rollOffers(w, m, w.level .. ":" .. w.day)
    out.wouldOffer = {}
    for _, of in ipairs(offers) do
        local t = offerTerms(w, of, B.post)
        out.wouldOffer[#out.wouldOffer + 1] = t.text .. (t.qty >= 1 and (" -> buy " .. t.qty .. " for " .. t.total .. " " .. t.pay) or "")
    end
    out.gardenSeed = {}
    for _, of in ipairs(seedOffers(w, L.visit and { seedBought = L.visit.seedBought } or {})) do
        local t = offerTerms(w, of, B.post)
        out.gardenSeed[#out.gardenSeed + 1] = t.text .. (t.qty >= 1 and (" -> buy " .. t.qty .. " for " .. t.total .. " " .. t.pay) or "")
    end
    if #out.gardenSeed == 0 then out.gardenSeed = C.GARDEN_SEEDS and "none: your stores hold carrots, cabbages and beetroots (3 or more of each)" or "off (GARDEN_SEEDS)" end
    out.sign = { proven = PROVEN.sign, setting = C.SIGN == true, meshes = Post and Post.signMeshes() or "post.lua not loaded" }
    return out
end

-- ---------------------------------------------------------------- test steps (one new kind of call per step)
-- Without go = true a step only says what it would do. Run them one per request, in the order of the list.
local STEPS = {
    { "marks", "read only: the region's trade marks as the game holds them (tradeRules, targetInventory, tradePartnerLimits) with names" },
    { "visit_start", "records only: a trader arrives now: { go = true } ({ from = 'Schwarzholz' } to choose the town)" },
    { "sell_day", "proven writes (consumeGood, regional wealth): one day's purchases now: { go = true }" },
    { "buy", "proven writes (addToInventory, regional wealth or silver): buy offer n: { offer = 1, go = true }, or a garden seed lot: { seed = 337, go = true }" },
    { "wealth_once", "RUN IN PLAY 2026-12-13, both ways: region:addRegionalWealth(amount) once on your region, and regional wealth read back: { amount = 1, go = true } (a whole number from -50 to 50, not 0; a negative one only when the region's wealth covers it). The game's own way to move regional wealth: it marks the top bar for redraw" },
    { "prices", "READ ONLY, NEW READS, never run: for each good he would deal in, the game's price (post:getPriceOfGood, the region's export and import price modifiers) beside the plugin's own: { go = true }" },
    { "sign_site", "read only (line traces as the company camp): where his cart and flag would stand" },
    { "sign_put", "NEW HERE (the company camp's spawn calls, proven there): put his cart, flag and barrel beside the post: { go = true }" },
    { "sign_take", "take them down again (K2_DestroyActor on our own pieces): { go = true }" },
    { "merchant_watch", "read only: the game's travelling merchants: where, their task, which head to your post, how far, their pace, pack animal, and your region's trade route merchants" },
    { "merchant_hold", "NEW KIND OF WRITE, never run, never automatic: the travelling merchant standing within 25 m of your trading post is held there while the trader stays, by ONE write of his Speed: { go = true }. Put back by { release = true, go = true }, when the visit ends and when the plugin stops. It keeps one of the game's merchants from his rounds for those days" },
    { "merchant_walk", "WARNING, never run: setTask(GoToLocation) on the game's own free merchant nearest your post, to the sign's place: { go = true }. It may stop that merchant trading for the rest of the game run" },
    { "spawn_merchant", "DANGER, never automatic, and not needed: engine:spawnFreeMerchant(your region). The game calls it itself every day and keeps two travelling merchants a trade point (read from the game's code, untested in play); with a region it makes a trade ROUTE merchant for that region, and on a map with no trade points it divides by zero. Ran once for companies (17 -> 18), but spawn calls (SpawnLivestock) hung the game on 2026-12-05: save first. { go = true, sure = true }" },
    { "visit_end", "records (and the sign down): the trader leaves now: { go = true }" },
}
local function record(step, w, ok, result)
    S.steps[step] = { day = w and w.day, ok = ok, result = result }
    Bridge.log("traders step " .. step .. " done: " .. tostring(ok) .. " " .. tostring(result))
    return { ok = ok, step = step, result = result }
end
local function cmdStep(args)
    args = args or {}
    local step = tostring(args.step or "list")
    local go = args.go == true
    if step == "list" then
        local list = {}
        for i, s in ipairs(STEPS) do list[#list + 1] = i .. ". " .. s[1] .. ": " .. s[2] .. (S.steps[s[1]] and (" [tried: " .. tostring(S.steps[s[1]].ok) .. " " .. tostring(S.steps[s[1]].result) .. "]") or "") end
        return { ok = true, steps = list, proven = PROVEN, note = "one step per request; without go = true a step says what it would do" }
    end
    local w = world()
    if not w then return { ok = false, error = "no settlement" } end
    local L = levelRec(w.level, true)
    local v = L.visit
    if step == "marks" then
        local m = marks(w, true)
        local rows = {}
        for g, r in pairs(m.rule) do rows[#rows + 1] = { good = g, name = itemName(g), rule = RULE_NAMES[r] or r, keep = m.target[g], partners = LIMIT_NAMES[m.limit[g] or 0], stock = stockOf(w, g, false), price = priceOf(w, g) } end
        table.sort(rows, function(a, b) return a.good < b.good end)
        return record(step, w, m.error == nil, { marks = rows, error = m.error })
    elseif step == "visit_start" then
        if v then return { ok = false, error = "a trader is here already (visit_end first)" } end
        local o = args.from and { name = tostring(args.from) } or pickOrigin(w, w.level .. ":" .. w.day)
        if not go then return { ok = true, would = "a trader from " .. o.name .. " would arrive now and stay about " .. n0(cfg().STAY_DAYS) .. " days (records only)" } end
        L = levelRec(w.level)
        local nv = startVisit(w, L, "test")
        if args.from then nv.from, nv.lord, nv.people = tostring(args.from), nil, 0; save() end
        return record(step, w, true, "a trader from " .. nv.from .. " until day " .. nv.leave)
    elseif step == "sell_day" then
        if not v then return { ok = false, error = "no trader here (visit_start first)" } end
        local plan = exportPlan(w, marks(w, true), 1, scan(w), purseOf(w, v))
        if not go then return { ok = true, would = #plan > 0 and ("buy " .. lotsWords(plan)) or "buy nothing (nothing above what you keep)" } end
        Bridge.log("traders step sell_day: consumeGood and regional wealth for " .. #plan .. " lots")
        L = levelRec(w.level)
        local words = sellDay(w, L, L.visit, 1)
        save()
        return record(step, w, true, words or "nothing taken")
    elseif step == "buy" then
        if not v then return { ok = false, error = "no trader here (visit_start first)" } end
        local o, i = nil, math.floor(tonumber(args.offer) or 1)
        if args.seed then
            local item = math.floor(tonumber(args.seed) or 0)
            for _, s in ipairs(seedOffers(w, v)) do if s.item == item then o = s end end
            if not o then return { ok = false, error = "no garden seed lot of " .. itemName(item) .. " on offer (the stores hold 3 or more, or it was bought)" } end
        else
            o = v.offers and v.offers[i]
            if not o then return { ok = false, error = "no offer " .. i } end
        end
        local t = offerTerms(w, o)
        if not go then return { ok = true, would = "buy " .. t.qty .. " " .. itemName(o.item) .. " for " .. t.total .. " " .. t.pay } end
        Bridge.log("traders step buy: addToInventory " .. itemName(o.item))
        L = levelRec(w.level)
        local ok, words = buyLot(w, L, L.visit, o)
        save()
        return record(step, w, ok, words)
    elseif step == "wealth_once" then
        -- ONE NEW CALL, BY HAND ONLY: region:addRegionalWealth(amount), once, on the player's main region (its class
        -- checked), then regional wealth is read back. Nothing else is called. What the live look must tell: the
        -- number moved by exactly the amount, and the top bar shows it at once. Nothing automatic uses the call
        -- until PROVEN.addWealth is set by hand in this file.
        local amount = math.floor(tonumber(args.amount) or 1)
        if amount == 0 or amount < -50 or amount > 50 then return { ok = false, error = "amount: a whole number from -50 to 50, not 0 (1 when left out)" } end
        local have = wealthOf(w)
        if amount < 0 and have < -amount then return { ok = false, error = "regional wealth is " .. have .. ": it does not cover " .. (-amount) .. "; nothing was called" } end
        if not go then
            return { ok = true, would = "call region:addRegionalWealth(" .. amount .. ") once on " .. regionName(w.region) .. " (regional wealth " .. have .. " -> " .. (have + amount) .. ") and read regional wealth back. { step = 'wealth_once', amount = " .. (-amount) .. ", go = true } puts it back" }
        end
        if not isA(w.region, classOf("/Script/ManorLords.Region")) then return { ok = false, error = "the region is not a Region: nothing was called" } end
        Bridge.log("traders step wealth_once: region:addRegionalWealth(" .. amount .. ") on a regional wealth of " .. have)
        local ok, e = pcall(function() w.region:addRegionalWealth(amount) end)
        local okr, now = pcall(function() return tonumber(w.region.regionalWealth) end)
        local took = ok and okr and now == have + amount
        return record(step, w, took == true, "regional wealth " .. have .. " -> " .. tostring(okr and now or "not read") .. (ok and "" or (" (" .. tostring(e) .. ")"))
            .. (took and (". Look at the top bar: did the number change at once? { step = 'wealth_once', amount = " .. (-amount) .. ", go = true } puts it back") or ": NOT as asked; PROVEN.addWealth stays false"))
    elseif step == "prices" then
        -- READ ONLY, BY HAND ONLY. THREE NEW KINDS OF READ (PRICE.game: the post's getPriceOfGood and the region's two
        -- price modifiers) and one new field of a default object already read for the import fee
        -- (TradeSettings.baseTradeValue). For each good he would deal in (your export goods, his wares, garden seed)
        -- the game's price stands beside the plugin's own. Nothing is written, bought or sold.
        local m = marks(w, true)
        local goods, had, names = {}, {}, {}
        local function add(g, deal)
            if had[g] or not isGood(g) then return end
            had[g] = true
            goods[#goods + 1] = { good = g, deal = deal }
            names[#names + 1] = itemName(g)
        end
        for _, g in ipairs(m.export) do add(g, "he buys it") end
        for _, o in ipairs((v and v.offers) or (cfg().OFFERS and rollOffers(w, m, w.level .. ":" .. w.day)) or {}) do add(o.item, "he sells it") end
        if cfg().GARDEN_SEEDS then for _, g in ipairs(GARDEN_SEED) do add(g, "he sells it as garden seed") end end
        if #goods == 0 then return { ok = false, error = "he would deal in no goods now: nothing to ask a price for" } end
        if not go then
            return { ok = true, would = "for " .. #goods .. " goods (" .. table.concat(names, ", ") .. "): post:getPriceOfGood(good), region:GetRegionalExportPriceModifierForGoodType(good, " .. PRICE.BASE .. "), region:GetRegionalImportPriceModifierForGoodType(good, " .. PRICE.BASE .. "), and one read of TradeSettings.baseTradeValue. Reads only: nothing is written, bought or sold. NEW READS, never run" }
        end
        local B = scan(w)
        if not B.post then return { ok = false, error = "no finished trading post" } end
        Bridge.log("traders step prices: post:getPriceOfGood and the region's export and import price modifiers for " .. #goods .. " goods")
        local C = cfg()
        local fee, share = importFee(), clamp(n0(C.OFFER_FEE_SHARE), 0, 1)
        local out = { goods = {}, importFee = fee, baseHandedIn = PRICE.BASE, usedByTheTraderToday = PROVEN.gamePrices and "the game's prices" or "the plugin's own prices (PROVEN.gamePrices is false)" }
        pcall(function() local t = StaticFindObject("/Script/ManorLords.Default__TradeSettings"); if valid(t) then out.baseTradeValue = tonumber(t.baseTradeValue) end end)
        local read = 0
        for _, e in ipairs(goods) do
            local own = priceOf(w, e.good)
            local row = { good = e.good, name = itemName(e.good), deal = e.deal, pluginPrice = own, pluginListPrice = listPrice(e.good),
                pluginTraderPays = own * n0(C.EXPORT_PRICE), pluginTraderAsks = own + fee * share }
            local p, why = PRICE.game(w, e.good, B.post)
            if p then
                read = read + 1
                row.gamePostPrice, row.gamePriceFrom, row.gameExportModifier, row.gameImportModifier = p.base, p.from, p.exportMod, p.importMod
                row.gameMerchantPays, row.gameMerchantAsks = p.export, p.import and (p.import + fee) or nil
            else
                row.gameError = why
            end
            out.goods[#out.goods + 1] = row
        end
        out.note = "gameMerchantPays = round(export modifier x the post's price), at least 1; gameMerchantAsks = round(import modifier x the post's price), at least 1, plus the import fee (the game itself takes the price at the map's first trade point there, which is not read). A modifier is the base handed in plus the region's perk values: with another base b it would read b + (modifier - " .. PRICE.BASE .. ")"
        return record(step, w, read == #goods, out)
    elseif step == "sign_site" then
        if not postLib() then return { ok = false, error = "post.lua: " .. tostring(S.postLoadError) } end
        local B = scan(w)
        if not B.post then return { ok = false, error = "no finished trading post" } end
        local site, why = Post.chooseSite(Bridge.world(), B.post)
        if site and v then L = levelRec(w.level); L.visit.site = site; S.signSite = site; save() end
        return record(step, w, site ~= nil, site or why)
    elseif step == "sign_put" then
        if not postLib() then return { ok = false, error = "post.lua: " .. tostring(S.postLoadError) } end
        local site = (v and v.site) or S.testSite
        if not site then
            local B = scan(w)
            if not B.post then return { ok = false, error = "no finished trading post" } end
            local why
            site, why = Post.chooseSite(Bridge.world(), B.post)
            if not site then return { ok = false, error = why } end
            S.testSite = site
        end
        if not go then return { ok = true, would = "spawn a cart, a flag and a barrel (StaticMeshActors, loaded meshes only) at x " .. site.x .. ", y " .. site.y, meshes = Post.signMeshes() } end
        Bridge.log("traders step sign_put: SpawnActor(StaticMeshActor) x3 at " .. site.x .. "," .. site.y)
        local n, why = Post.signPut(site)
        S.signSite = site
        return record(step, w, n > 0, n .. " pieces" .. (why and (" (" .. tostring(why) .. ")") or ""))
    elseif step == "sign_take" then
        if not postLib() then return { ok = false, error = "post.lua: " .. tostring(S.postLoadError) } end
        if not go then return { ok = true, would = "take down " .. Post.signStanding() .. " pieces" } end
        Bridge.log("traders step sign_take: K2_DestroyActor on our pieces")
        local n = Post.signTake()
        return record(step, w, true, n .. " pieces taken down")
    elseif step == "merchant_watch" then
        local B = scan(w)
        local p = B.post and posOf(B.post) or nil
        local out = { post = p, merchants = {} }
        local eng = FindFirstOf("RTSMultiEngineCPP")
        local UNIT = classOf("/Script/ManorLords.SMUnit")
        pcall(function()
            local fm = eng.freeMerchants
            out.count = #fm
            for i = 1, #fm do
                local u = fm[i]
                if isA(u, UNIT) then
                    local r = u.realPos
                    local e = { i = i, x = math.floor(n0(r.X)), y = math.floor(n0(r.Y)) }
                    local t = u.Tasks
                    if #t > 0 then
                        e.task = n0(t[1].Type)
                        local f = t[1].finalLocation.Pos
                        e.toX, e.toY = math.floor(n0(f.X)), math.floor(n0(f.Y))
                        if p then e.toYourPost = math.sqrt((e.toX - p.x) ^ 2 + (e.toY - p.y) ^ 2) < 2000 end
                    end
                    if p then e.metresFromPost = math.floor(math.sqrt((e.x - p.x) ^ 2 + (e.y - p.y) ^ 2) / 100) end
                    -- (2026-12-13, for the trader as a person: each a plain read of a listed field, each in its own
                    -- pcall) his pace, whether the game counts him dead, and whether his pack animal is with him
                    pcall(function() e.speed = tonumber(u.Speed) end)
                    pcall(function() e.dead = u.dead == true end)
                    pcall(function() e.packAnimal = valid(u.mountActor) end)
                    if p and e.metresFromPost and e.metresFromPost <= ARRIVE_M then
                        e.atYourPost = true
                        out.atYourPost = (out.atYourPost or 0) + 1
                    end
                    if e.toYourPost then out.headedToYourPost = (out.headedToYourPost or 0) + 1 end
                    out.merchants[#out.merchants + 1] = e
                    pcall(function() out.names = out.names or {}; out.names[u:GetFullName()] = i end)
                end
            end
        end)
        -- the merchants of your region's own trade routes (ARegion.tradeRouteMerchants): how many, and whether each
        -- is one of the travelling merchants above (then a visit that waits for a merchant sees him too)
        pcall(function()
            local rm = w.region.tradeRouteMerchants
            out.routeMerchants = { count = #rm, alsoTravelling = 0 }
            for i = 1, #rm do
                local u = rm[i]
                if isA(u, UNIT) and out.names and out.names[u:GetFullName()] then out.routeMerchants.alsoTravelling = out.routeMerchants.alsoTravelling + 1 end
            end
        end)
        out.names = nil
        out.visit = v and ("a trader is here until day " .. tostring(v.leave) .. " (came by: " .. tostring(v.how) .. ")") or (L.due and ("due since day " .. tostring(L.due.since) .. ": the next merchant within " .. ARRIVE_M .. " m of the post brings him") or "none due")
        out.held = L.hold and "one is held (merchant_hold)" or "none"
        return record(step, w, out.count ~= nil, out)
    elseif step == "merchant_hold" then
        -- Way (b) of the trader as a person (see the head of this file): the game's own merchant who walked in stands
        -- by the post while the trader is there. One write, u.Speed (the pack's pace writers and the co-op mod's hold
        -- of a livestock merchant are this kind of write; NEW on a travelling merchant, never run). No setTask: his
        -- trade task stays the game's. BY HAND ONLY: nothing automatic calls this; the put-back alone is automatic
        -- (endVisit, the plugin's stop, a look with no trader). What the live look must tell: does he stand, does his
        -- pack animal stand with him, does he walk on when let go, and does the game take him off its list meanwhile.
        if args.release == true then
            if not L.hold then return { ok = true, result = "no merchant is held" } end
            if not go then return { ok = true, would = "give the held merchant his own Speed (" .. tostring(L.hold.base) .. ") back" } end
            Bridge.log("traders step merchant_hold: release, Speed back to " .. tostring(L.hold.base))
            local n = holdRelease(levelRec(w.level))
            save()
            return record(step, w, n ~= nil, n and (n .. " merchant(s) let go") or "the merchants could not be read; the record is kept and the next look tries again")
        end
        if not v then return { ok = false, error = "no trader here: a merchant is held only while one stays (visit_start first)" } end
        if L.hold then return { ok = false, error = "one is held already: { step = 'merchant_hold', release = true, go = true } lets him go" } end
        local B = scan(w)
        local p = B.post and posOf(B.post) or nil
        if not p then return { ok = false, error = "no finished trading post" } end
        local best, bd, bi, speed = nil, nil, nil, nil
        eachMerchant(function(u, i)
            if u.dead == true then return end
            local r = u.realPos
            local d = math.sqrt((n0(r.X) - p.x) ^ 2 + (n0(r.Y) - p.y) ^ 2) / 100
            if d <= ARRIVE_M and (not bd or d < bd) then best, bd, bi, speed = u, d, i, tonumber(u.Speed) end
        end)
        if not best then return { ok = false, error = "no travelling merchant stands within " .. ARRIVE_M .. " m of the trading post now (merchant_watch shows where they are)" } end
        if not (speed and speed > 1 and speed < 100) then return { ok = false, error = "his Speed reads " .. tostring(speed) .. " (another hand holds it, or it is not a pace): nothing was written" } end
        if not go then return { ok = true, would = "travelling merchant no. " .. bi .. " (" .. math.floor(bd) .. " m from the post, Speed " .. speed .. ") would be held: Speed " .. HOLD_SPEED .. " until the trader leaves on day " .. tostring(v.leave) .. ". NEW kind of write on a merchant; he is kept from his rounds meanwhile" } end
        Bridge.log("traders step merchant_hold: Speed " .. speed .. " -> " .. HOLD_SPEED .. " on free merchant " .. bi)
        -- the record first, kept with the save: a hold with no record could not be put back after a load
        L = levelRec(w.level)
        L.hold = { base = speed, day = w.day, no = bi }
        save()
        local ok, e = pcall(function() best.Speed = HOLD_SPEED end)
        local now = nil
        pcall(function() now = tonumber(best.Speed) end)
        if not (ok and now and math.abs(now - HOLD_SPEED) < 0.0005) then
            missed("a merchant's Speed was set to " .. HOLD_SPEED .. " and reads " .. tostring(now) .. (ok and "" or " (" .. tostring(e) .. ")"))
            -- (a Speed that reads as neither his own nor our mark would not be known again: his own is written back)
            if now and math.abs(now - speed) > 0.01 then pcall(function() best.Speed = speed end) end
            L.hold = nil
            save()
            return record(step, w, false, "the write did not take (Speed reads " .. tostring(now) .. "); nothing is held")
        end
        return record(step, w, true, "merchant no. " .. bi .. " held " .. math.floor(bd) .. " m from the post (Speed " .. speed .. " -> " .. HOLD_SPEED .. "); watch him, then { step = 'merchant_hold', release = true, go = true }")
    elseif step == "merchant_walk" then
        local B = scan(w)
        local p = B.post and posOf(B.post) or nil
        if not p then return { ok = false, error = "no finished trading post" } end
        local to = (v and v.site) or S.testSite or { x = p.x + 1500, y = p.y, z = p.z }
        local eng = FindFirstOf("RTSMultiEngineCPP")
        local UNIT = classOf("/Script/ManorLords.SMUnit")
        local best, bd, bi = nil, nil, nil
        pcall(function()
            local fm = eng.freeMerchants
            for i = 1, #fm do
                local u = fm[i]
                if isA(u, UNIT) then
                    local r = u.realPos
                    local d = math.sqrt((n0(r.X) - p.x) ^ 2 + (n0(r.Y) - p.y) ^ 2)
                    if not bd or d < bd then best, bd, bi = u, d, i end
                end
            end
        end)
        if not best then return { ok = false, error = "no free merchant found" } end
        local metres = math.floor(bd / 100)
        -- (a walk to (0, 0, 0) is ended by the game at once, knowledge/game/inside-settask.md: none is given there.
        -- ID -1 below is right for a walk: it is a work-slot number for field work only. No label is set.)
        if n0(to.x) == 0 and n0(to.y) == 0 and n0(to.z) == 0 then return { ok = false, error = "the place to walk to reads as (0, 0, 0): nothing was called" } end
        if not go then return { ok = true, would = "free merchant no. " .. bi .. " (" .. metres .. " m from the post) would be given a GoToLocation to x " .. to.x .. ", y " .. to.y .. ". WARNING: it may stop trading for the rest of this game run" } end
        Bridge.log("traders step merchant_walk: setTask(GoToLocation) on free merchant " .. bi)
        local task = { Type = T_GOTO, TargetLocation = { Pos = { X = to.x, Y = to.y, Z = to.z }, floor = 0, Rotation = { Pitch = 0, Yaw = 0, Roll = 0 } },
            finalLocation = { Pos = { X = to.x, Y = to.y, Z = to.z }, floor = 0, Rotation = { Pitch = 0, Yaw = 0, Roll = 0 } },
            targetEntityLocation = { X = to.x, Y = to.y, Z = to.z }, resourceType = 0, resourceAmt = 0, executed = false, ID = -1, bPaidInAdvance = false }
        local ok, e = pcall(function() best:setTask(task) end)
        return record(step, w, ok, ok and ("merchant no. " .. bi .. " sent " .. metres .. " m; watch with merchant_watch") or tostring(e))
    elseif step == "spawn_merchant" then
        local eng = FindFirstOf("RTSMultiEngineCPP")
        if not valid(eng) then return { ok = false, error = "no engine" } end
        if not (go and args.sure == true) then
            return { ok = true, would = "engine:spawnFreeMerchant(" .. regionName(w.region) .. "): one more merchant, by the reading of the game's code a trade ROUTE merchant for this region (the game makes its own every day, so this is not needed; on a map with no trade points the call divides by zero). DANGER: spawn calls hung the game on 2026-12-05 (SpawnLivestock); this one ran once for companies. Save first; needs { go = true, sure = true }" }
        end
        Bridge.log("traders step spawn_merchant: engine:spawnFreeMerchant(" .. regionName(w.region) .. ")")
        local before = #eng.freeMerchants
        local ok, e = pcall(function() eng:spawnFreeMerchant(w.region) end)
        return record(step, w, ok, ok and ("free merchants " .. before .. " -> " .. #eng.freeMerchants) or tostring(e))
    elseif step == "visit_end" then
        if not v then return { ok = false, error = "no trader here" } end
        if not go then return { ok = true, would = "the trader from " .. v.from .. " leaves now" } end
        endVisit(w, levelRec(w.level), "sent away by a test step")
        return record(step, w, true, "gone")
    end
    return { ok = false, error = "unknown step; try { step = 'list' }" }
end

-- (the desk tests of tools\testkit: the plugin's own rules, handed out only there, never in the game)
if Bridge.TESTKIT and S.kit then
    local K = S.kit
    K.world, K.levelRec, K.marks, K.scan, K.exportPlan, K.handTerms, K.sellHand = world, levelRec, marks, scan, exportPlan, handTerms, sellHand
    K.buyLot, K.offerTerms, K.offerLeft, K.seedOffers, K.purseOf, K.HOLD_SPEED, K.ARRIVE_M = buyLot, offerTerms, offerLeft, seedOffers, purseOf, HOLD_SPEED, ARRIVE_M
    K.PROVEN, K.PRICE, K.forSale, K.priceOf, K.marketOf, K.sellDay, K.tabLines = PROVEN, PRICE, forSale, priceOf, marketOf, sellDay, tabLines
end

-- ---------------------------------------------------------------- the plugin
return {
    name = "traders",
    title = "Travelling traders",
    version = "0.3.0",
    api = "1",
    about = "A visiting trader with a cart buys what you mark for export: more than the game's own traders, from every store, route or not. He sells goods you do not import.",
    author = "Domesday",

    -- The rows on the game's Settings > Mods tab (the row fields of PLUGINS.md: label, text as the line of meaning
    -- under it, step, unit, scale, group, order, hide). Labels and headings are those of the hand-written entry in
    -- Scripts\domesday_settingsmenu.lua, word for word, so their translations (plugins\_platform\lang) still fit; a
    -- row with no label has its text as its label. Three tuning numbers stay in the editor (hide). While that
    -- hand-written entry stands, the menu uses it and not these fields; both now say the same, but for the lower
    -- end of SELL_MAX, which is 3 here and was 5 there.
    settings = {
        ENABLED = { type = "bool", default = true, text = "Traders from other towns visit your trading post" },

        EVERY_DAYS = { type = "number", default = 30, min = 10, max = 120, step = 5, unit = "days", group = "How often they come", order = 1,
            label = "Days between two visits", text = "About this many game days between two visits (each gap varies by a quarter either way)" },
        STAY_DAYS = { type = "number", default = 6, min = 2, max = 20, step = 1, unit = "days", group = "How often they come", order = 2,
            label = "Days a trader stays at your trading post", text = "About how many days a trader stays at your trading post (a change counts from the next trader)" },
        MIN_PEOPLE = { type = "number", default = 10, min = 0, max = 200, step = 5, group = "How often they come", order = 3,
            text = "No traders come to a village smaller than this" },
        ARRIVE_WITH_MERCHANT = { type = "bool", default = true, group = "How often they come", order = 4,
            label = "He walks in with one of the game's merchants", text = "A visit begins when one of the game's own travelling merchants reaches your trading post, so you can see him walk in (if none comes for a few days, the trader arrives anyway)" },
        MERCHANT_WAIT_DAYS = { type = "number", default = 5, min = 0, max = 30, step = 1, unit = "days", group = "How often they come", order = 5,
            label = "Longest wait for a merchant", text = "How many days a trader who is due waits for one of the game's travelling merchants before he arrives unseen" },
        FIRST_AFTER_DAYS = { type = "number", default = 10, min = 1, max = 120, hide = true, text = "The first trader comes about this many days after you first play the village with this mod" },

        SELL_SHARE = { type = "number", default = 0.2, min = 0.05, max = 1, scale = 100, unit = "%", step = 5, group = "What he buys", order = 6,
            label = "Share of your spare export goods he buys a day", text = "Each day the trader buys this share of an export good's stock above the amount you set to keep at the trading post; never fewer than 3 of a good, so a small surplus may go whole." },
        SELL_MAX = { type = "number", default = 40, min = 3, max = 500, step = 5, group = "What he buys", order = 7,
            label = "Most of one good he buys at a time", text = "In his daily round, and again at each sale by hand on the Trade tab. His purse is the limit on the whole visit." },
        PURSE_PER_DAY = { type = "number", default = 60, min = 5, max = 1000, step = 5, group = "What he buys", order = 8,
            label = "His purse for each day of his stay", text = "Regional wealth he brings for each day of his stay; all of it is his purse for the visit, and every sale to him is paid from it" },
        EXPORT_PRICE = { type = "number", default = 1.0, min = 0.3, max = 2, step = 0.05, unit = "x", group = "What he buys", order = 9,
            label = "What he pays for your exports", text = "What he pays for your exports, against the market price (1 = the market price)" },
        -- RETIRED 2026-12-13: nothing reads KEEP_UNSET any more (the game's rule stands: no amount set, nothing for
        -- sale). The row itself is still here only because tools\testkit\tests\settings_own_rows_test.lua holds the
        -- tab's rows as they stood (20 rows, this one among them, with this label): take the row and that test's
        -- line out together.
        KEEP_UNSET = { type = "number", default = 0.25, min = 0, max = 1, scale = 100, unit = "%", step = 5, group = "What he buys", order = 10,
            label = "Share of an export good he always leaves you", text = "No longer used. He follows the game's own rule now: he buys only what is above the amount you set to keep at the trading post, and a good with no amount set is not sold." },

        OFFERS = { type = "bool", default = true, group = "What he sells", order = 11,
            label = "He sells goods too", text = "The trader also sells goods you do not import (on the trading post's Trade tab)" },
        OFFER_COUNT = { type = "number", default = 3, min = 1, max = 6, step = 1, group = "What he sells", order = 12,
            text = "How many kinds of goods he offers" },
        OFFER_FEE_SHARE = { type = "number", default = 0.5, min = 0, max = 1, scale = 100, unit = "%", step = 5, group = "What he sells", order = 13,
            label = "His mark-up, as a share of the import fee", text = "His prices are the market price plus this share of the game's import fee. 100% is what importing costs." },
        GARDEN_SEEDS = { type = "bool", default = true, group = "What he sells", order = 14,
            label = "He sells garden vegetables for seed", text = "He sells a few carrots, cabbages or beetroots of any kind your stores hold fewer than 3 of (marked for import or not): they go into your stores, and the burgage plots' gardens may take them up as seed" },
        GARDEN_LOT = { type = "number", default = 4, min = 1, max = 20, step = 1, group = "What he sells", order = 15,
            text = "How many of one vegetable kind he sells as garden seed" },
        READ_HUNGER = { type = "bool", default = true, group = "What he sells", order = 16,
            label = "Food first, and cheaper, for a hungry village", text = "He sees when your people go hungry and offers food first, at a kinder price (food you do not mark at the trading post; when none of his wares is food, he adds one kind of provisions, once a visit)" },
        FOOD_SHORT_PER_HEAD = { type = "number", default = 2, min = 0.5, max = 10, hide = true, text = "Food in store per person below which the village counts as short of food" },
        EARLY_PEOPLE = { type = "number", default = 60, min = 0, max = 300, hide = true, text = "A village smaller than this is young: tools, shoes and salt at a kinder price" },

        TAB_BUTTONS = { type = "bool", default = true, group = "On the building panel", order = 17,
            label = "Sell and Buy lines on the Trade tab", text = "While a trader is there, the trading post's Trade tab shows a line under each good he deals in: choose how many with - and +, then Sell or Buy" },
        HOVER_CARD = { type = "bool", default = true, group = "On the building panel", order = 18,
            label = "A card when the mouse rests on the trading post", text = "While a trader is there, resting the mouse on the trading post shows a small card saying who he is" },
        SIGN = { type = "bool", default = true, group = "On the building panel", order = 19,
            label = "His cart and flag beside the trading post", text = "His cart and a flag stand beside the trading post while he is there" },
    },

    start = function(api)
        API = api
        S.misses = nil            -- (the lines about writes that did not take: counted anew)
        api.every(3, function()
            if Bridge.featureOn and not Bridge.featureOn("traders") then return end
            tick()
        end, "tick")
        api.onDay(onDay)
        api.command("status", cmdStatus)
        api.command("dry", cmdDry)
        api.command("step", cmdStep)
        local D = Bridge.Domesday
        pcall(postLib)                        -- the screen part, read now (the hover card may be asked for before the first look)
        if D and D.onHover then D.onHover("traders", function() local ok, on = pcall(onHover); return ok and on == true end, 45, function() pcall(hoverHide) end) end
        if D and D.onFrame then D.onFrame("plugin:" .. api.name, function() if API then tabFrame() end end) end
        -- stop takes the cart and flag down, so a fresh start may put them up again (found 2026-12-06: after three
        -- reloads in one visit the three tries were spent and the cart stayed away)
        S.signTries = 0
        S.stale = true
        S.signNow = true          -- the cart comes back at the next look, not up to 15 s later
        S.hungerCache = nil       -- read again with the changed settings
    end,

    -- switched off, a setting changed, or the file changed: the hover card closes, the Trade tab's lines go, the cart and flag come down (the
    -- next start puts them up again while a trader is there), and the hover is left with nothing to do. A merchant
    -- held by the step merchant_hold gets his own pace back (looked for only when this save's record says one is
    -- held). Goods and money are never held: every sale and purchase is settled when it is made, and the visit's
    -- record stays with the save, so a trader who is there is there again at the next start.
    stop = function(api)
        pcall(hoverHide)
        pcall(function() if Post and Post.signAny() then Post.signTake() end end)
        pcall(function() if S.tab.dirty then tabSweep() end end)
        pcall(function()
            if not API then return end
            local L = levelRec(Bridge.levelName(), true)
            if L.hold and holdRelease(L) then save() end
        end)
        local D = Bridge.Domesday
        if D then
            pcall(D.onFrame, "plugin:" .. api.name, function() end)
            pcall(D.onHover, "traders", function() return false end, 45, function() end)
        end
        S.active = false
        if API == api then API = nil end
    end,

    -- a save was loaded and api.store holds its data now: forget what was read (no game calls here)
    reloaded = function(api)
        S.stale, S.active, S.postPos, S.signSite, S.marks, S.hungerCache, S.signTries = true, nil, nil, nil, nil, nil, 0
        if S.tab then S.tab.qty, S.tab.flash = nil, nil end
    end,
}
