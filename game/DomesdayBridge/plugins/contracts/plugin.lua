-- Supply orders (contracts): a Domesday plugin.
-- WRITTEN AT THE DESK 2026-12-13. NOTHING OF IT HAS RUN IN THE GAME. Every part that calls the game stands behind a
-- switch of PROVEN below, all false as shipped: with them false this plugin does nothing but answer its commands.
--
-- The idea is another mod's (Merchant Guild: a guild's board of delivery contracts; knowledge\mods\merchant-guild.md,
-- whose scripts ship compiled, so only the idea is taken). Players have asked for trade with the other lords
-- (knowledge\landscape\what-players-ask-for.md). The owner wants the whole idea in this pack, in its own manner.
--
-- WHAT IT IS
--   Now and then a town of another lord sends an order: one to three goods your village makes, a fixed amount of
--   each, a fixed reward in regional wealth and a number of days. The order stands on the trading post's own panel in
--   quiet lettering with a small Accept button. Once accepted, the same line counts the days and carries a Deliver
--   button. Deliver takes the goods from the region's stores and pays the reward at once.
--
-- WHO ORDERS (decided at the desk; the reasons)
--   The other lords' towns, by name: "Cristoff of Schwarzholz". A real region of the map that another lord holds,
--   towns and near ones first (the travelling traders' reads: BP_Region_C, ownerPawn, lordsName, regionName,
--   getNumTotalPopulation, K2_GetActorLocation). It makes the map feel lived in, and it ties to what Lords and
--   letters keeps: the lord's friendship is read (getRelationsWith, that plugin's read) and a friendly lord pays a
--   little more; a lord who thinks ill of you (below FRIEND_MIN) sends no order; a kept order is good for your name
--   and a broken one bad for it (the service lords.goodName, records only), and the lord you failed sends no order
--   for SORE_DAYS. On a map where no other lord holds land a nameless merchant house orders instead, so the feature
--   never depends on the lords being there.
--   What a lord is short of is NOT read: no read of another lord's stores is proven in this pack. The order is drawn
--   from what YOUR region makes, which is the rule the owner set.
--
-- WHAT AN ORDER IS
--   goods    one to three goods the region MADE in the last 30 days, by its buildings' own production records
--            (ProductionTrackerComponent:getGoodsProducedOver, the read events and workshop_expertise make). A good
--            no building of yours made is never asked for. Livestock, carts and goods that cannot be traded are left
--            out (the item table's own word, as the traders read it).
--   amount   a share (ORDER_SHARE) of what the region makes of the good in the order's days; never more than
--            MAX_AMOUNT of one good.
--   reward   the game's own price of each good on the day the order is made (region:getPriceOfGood, the traders'
--            read) times the amount, plus a modest premium (PREMIUM, 15%; a friendly lord up to 5 points more).
--            Fixed when the order is made and never worked out again.
--   days     about DEADLINE_DAYS, counted from the day you accept.
--   seldom   about every OFFER_EVERY_DAYS (45) game days; at most MAX_OPEN (3) orders stand at a time, accepted or
--            not; an order nobody accepted goes after OFFER_DAYS without any harm.
--   broken   an order accepted and not delivered by its day: your good name falls a little (NAME_LOSS, 2), a forfeit
--            of FORFEIT (10%) of the reward leaves regional wealth (never below nothing), and that lord sends no
--            order for SORE_DAYS.
--
-- DELIVERY (chosen: both ways; the reasons)
--   By the Deliver button beside the order, on the day the player chooses: goods are not held back for an order, the
--   village goes on eating and exporting, so the player must be the one to say "now". And by itself on the last day
--   if every good is there (COLLECT_AT_DEADLINE): an order the player could keep is not lost to a forgotten click,
--   and it costs no message. It is the whole order or nothing: the free stock is counted first, because the game's
--   consumeGood takes what there is even when it answers false.
--   Goods leave through region:consumeGood(good, n, store, false, true, false) and the reward comes through
--   region:addRegionalWealth(n), both proven in play by the travelling traders; each is read back.
--
-- EQUAL FOOTING, SAID PLAINLY
--   The other lords cannot take orders: nothing in this pack makes a lord produce, carry or sell goods, so an order
--   is a gain only the player can have. For that reason the reward is kept modest: the game's own price and 15%, an
--   order every month and a half, three standing at most. The lords are the buyers here, not rivals for the orders.
--
-- NO MESSAGE. No letter, popup or scroll: the trading post's panel, the Mod page's log and contracts_status.
--
-- Game calls, every one a kind this pack already makes elsewhere (the report names plugin and line):
--   reads   BP_Region_C (ownerPawn, regionName, regionalWealth, getNumTotalPopulation, getStockOfGood,
--           getPriceOfGood, K2_GetActorLocation), PawnCPP (lordsName, getRelationsWith), SMBuildingMaster (ownerPawn,
--           Data.bType, Data.constructed, Region, ProductionTrackerComponent:getGoodsProducedOver), the tables
--           DT_Items and DT_Translation_Items, TemporalComponent.daysTotal, Inventory_C (building, IsVisible,
--           panelImage_overlay, regionName's lettering)
--   writes  region:consumeGood, region:addRegionalWealth, store:addToInventory (only the undo of the step take_once);
--           on the panel: engine widgets made with StaticConstructObject into the panel's own WidgetTree, the game's
--           menuButton_C made with WidgetBlueprintLibrary:Create, AddChild on panelImage_overlay
-- NEVER used here: hooks, key binds, LoadAsset, timers of the loader, consumeRegionalWealth (it takes the money even
-- when it fails), the building panel's trade box, GetEntriesOfItemType, any spawn call.
-- All work runs on the game thread: api.onDay, the core's frame service for the panel, Bridge.after for a click.

-- Which parts may run BY THEMSELVES. Set one to true only after its steps (contracts_step) were watched in play.
-- The steps themselves run by hand with go = true whatever stands here.
-- (2026-12-13, watched in play, save Foothills. 17:52 look_goods: 69 buildings asked, 69 answered, 11 goods, the game
-- ran on: goods = true. 17:51 look_lords and 17:56 offer_once, contracts_orders, offer_undo: offers = true. 17:56
-- take_once 121 to 120 Salt and back, pay_once 3 to 4 regional wealth and back: deliver = true. NOT SEEN: an order
-- coming by the day clock by itself, a whole delivery, the forfeit, and the panel. The feature needs all four.)
local PROVEN = {
    goods = true,      -- the look at what the region makes: getGoodsProducedOver(30) on EVERY finished building of
                       -- the player's in the region (proven on workplaces and plots; here on all of them), the item
                       -- table's rows and the game's price. Step look_goods.
    offers = true,     -- orders come by the day clock (records only; who orders is read as the traders read it).
                       -- Steps look_lords, offer_once, offer_undo.
    deliver = true,    -- goods taken and the reward paid from this plugin: region:consumeGood and
                       -- region:addRegionalWealth (proven by the traders; here in a new place), and the forfeit.
                       -- Steps take_once, take_undo, pay_once, pay_undo.
    panel = false,     -- the lines and buttons on the trading post's panel (the hunting camp's place on Inventory_C,
                       -- the Trade tab's kind of widgets; never seen together). Steps panel_look, panel_once,
                       -- panel_undo, panel_try.
}

local BT_TRADING_POST = 6      -- EBuildingType::TradingPost
local BT_STOREHOUSE_1 = 72     -- EBuildingType::Storehouse_Lv1
local BT_STOREHOUSE_2 = 99     -- EBuildingType::Storehouse_Lv2
local BT_GRANARY_1 = 80        -- EBuildingType::Granary_Lv1
local BT_GRANARY_2 = 68        -- EBuildingType::Granary_Lv2
local ENUMS = {
    { "EBuildingType", "TradingPost", BT_TRADING_POST },
    { "EBuildingType", "Storehouse_Lv1", BT_STOREHOUSE_1 }, { "EBuildingType", "Storehouse_Lv2", BT_STOREHOUSE_2 },
    { "EBuildingType", "Granary_Lv1", BT_GRANARY_1 }, { "EBuildingType", "Granary_Lv2", BT_GRANARY_2 },
}
local STOREHOUSES = { [BT_STOREHOUSE_1] = true, [BT_STOREHOUSE_2] = true }
local GRANARIES = { [BT_GRANARY_1] = true, [BT_GRANARY_2] = true }
-- not goods for an order: livestock, carts and harness (the traders' list of item numbers, game 0.8.117). The item
-- table's own "tradeable" and its storage kind are asked as well, so a number that moved lets nothing dangerous in.
local NOT_GOODS = {}
for _, i in ipairs({ 36, 42, 43, 44, 72, 98, 108, 109, 110, 137, 156, 218, 222, 232, 234, 236, 254, 284, 303, 305, 321, 345, 346, 347 }) do NOT_GOODS[i] = true end

local MADE_DAYS = 30           -- "what the region makes": the last 30 days of each building's production record
local MAX_BUILDINGS = 600      -- a look at the buildings stops here (a bad list must not cost a second)
local MAX_STANDING = 3         -- orders standing at a time, accepted or not (the panel shows this many lines)
local MIN_AMOUNT = 3           -- fewer than this of a good is no order
local FRIEND_BONUS = 0.05      -- a lord at the top of friendship pays this much more than the premium
local STATES = { open = true, accepted = true }

Bridge.G.contracts = Bridge.G.contracts or {}
local S = Bridge.G.contracts   -- session state: plain values only, never a game object
S.steps = S.steps or {}
S.panel = S.panel or {}
local API = nil
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end

-- ---------------------------------------------------------------- small helpers
local function cfg() return (API and API.settings) or {} end
local function n0(v) return tonumber(v) or 0 end
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function round(v) return math.floor(v + 0.5) end
local function hash(s) local h = 5381; for i = 1, #s do h = (h * 33 + s:byte(i)) % 2147483647 end; return h end
-- a number from 0 to 1 that is the same every time for the same words (so a loaded save does not roll again)
local function unit(s) return (hash(tostring(s)) % 10000) / 9999 end
-- a text in the player's language (plugins\contracts\lang\<lang>.lua when there is one); English with the {names}
-- filled without the language layer
local function tr(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "contracts"); if ok and type(r) == "string" then return r end end
    if type(s) ~= "string" then return s end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end
local function andList(list)
    if #list == 0 then return tr("nothing") end
    if #list == 1 then return list[1] end
    return tr("{list} and {last}", { list = table.concat(list, ", ", 1, #list - 1), last = list[#list] })
end
local function classOf(path) local ok, c = pcall(StaticFindObject, path); if ok and valid(c) then return c end return nil end
local function isA(o, cls) if not (cls and valid(o)) then return false end local ok, v = pcall(function() return o:IsA(cls) end); return ok and v == true end
-- the first word of an object's full name: its class ("TextBlock", "Overlay", "Inventory_C")
local function kindOf(o) local ok, s = pcall(function() return o:GetFullName():match("^(%S+)") end); return ok and s or nil end
local function pathOf(o) local ok, p = pcall(function() return o:GetFullName():match("^%S+%s+(.+)$") end); return ok and p or nil end
local function lookup(p) if type(p) ~= "string" then return nil end local ok, o = pcall(StaticFindObject, p); if ok and valid(o) then return o end return nil end
local function say(text) if API then API.log(text) else Bridge.log("contracts: " .. tostring(text)) end end
local function fail(what, e) S.lastError = what .. ": " .. tostring(e); S.lastErrorAt = os.time() end
-- work after a click: queued for the game thread
local function later(fn)
    local function run() local ok, e = pcall(fn); if not ok then fail("after a click", e) end end
    if Bridge.after then Bridge.after(0, run) else run() end
end
-- every part of the rule is proven: only then anything runs by itself, and only then the player sees a setting
local function ready() return PROVEN.goods == true and PROVEN.offers == true and PROVEN.deliver == true and PROVEN.panel == true end

-- ---------------------------------------------------------------- records (api.store: they follow the save)
-- d.levels[<map>] = L = { orders = { order }, history = { order }, log = { { day, text } }, sore = { [town] = day },
--                         nextDay, seq, kept, broken, earned, owed }
-- order = { id, from, lord, house, friend, goods = { { item, amt, price, storage } }, reward, premium, days, made,
--           lapse, state, accepted, due, got = { [item] = n }, paid, test }
local function data()
    local d = API.store.get()
    d.levels = type(d.levels) == "table" and d.levels or {}
    return d
end
local function levelRec(level, peek)
    local d = data()
    local L = d.levels[level]
    if type(L) ~= "table" then
        L = {}
        if not peek then d.levels[level] = L end
    end
    for _, k in ipairs({ "orders", "history", "log", "sore" }) do L[k] = type(L[k]) == "table" and L[k] or {} end
    return L
end
local function save() if API then pcall(API.store.save) end end
local function logLine(L, day, text)
    L.log[#L.log + 1] = { day = day, text = text }
    while #L.log > 30 do table.remove(L.log, 1) end
    say("day " .. tostring(day) .. ": " .. text)
end
local function orderOf(L, id)
    id = math.floor(n0(id))
    for _, o in ipairs(L.orders) do if o.id == id then return o end end
    return nil
end
-- an order that is settled leaves the list of standing orders; the last twelve are kept for the status
local function retire(L, o)
    for i = #L.orders, 1, -1 do if L.orders[i] == o then table.remove(L.orders, i) end end
    L.history[#L.history + 1] = o
    while #L.history > 12 do table.remove(L.history, 1) end
end
local function standing(L)
    local open, accepted = 0, 0
    for _, o in ipairs(L.orders) do
        if o.state == "open" then open = open + 1 elseif o.state == "accepted" then accepted = accepted + 1 end
    end
    return open, accepted
end

-- ---------------------------------------------------------------- the world (reads the traders and the letters make)
local function world()
    local me = Bridge.playerPawn and Bridge.playerPawn(true) or nil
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
    return { me = me, meName = meName, region = region, people = people, day = math.floor(tonumber(tc.daysTotal) or 0), level = level }
end
local function regionName(r) local ok, v = pcall(function() return r.regionName:ToString() end); return ok and v or "?" end
local function wealthOf(w) local ok, v = pcall(function() return w.region.regionalWealth end); return ok and tonumber(v) or 0 end
local function stockOf(w, id, free)
    local ok, v = pcall(function() return tonumber(w.region:getStockOfGood(id, free == true, false)) end)
    return ok and v or 0
end
local function priceOf(w, id)
    local ok, v = pcall(function() return tonumber(w.region:getPriceOfGood(id)) end)
    if ok and v and v > 0 then return v end
    return nil
end
-- the player's finished trading post, storehouse and granary in the main region. One look at every building: call it
-- seldom (an offer, a delivery, a step). The objects are for this call only.
local function scan(w)
    local out = {}
    local okr, rn = pcall(function() return w.region:GetFullName() end)
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        if valid(b) and not (out.post and out.store and out.granary) then
            pcall(function()
                local own = b.ownerPawn
                if not (valid(own) and own:GetFullName() == w.meName) then return end
                local bt = math.floor(tonumber(b.Data.bType) or -1)
                local want = (bt == BT_TRADING_POST and not out.post) or (STOREHOUSES[bt] and not out.store) or (GRANARIES[bt] and not out.granary)
                if not want then return end
                if b.Data.constructed == false then return end
                if okr then local reg = b.Region; if valid(reg) and reg:GetFullName() ~= rn then return end end
                if bt == BT_TRADING_POST then out.post = b elseif STOREHOUSES[bt] then out.store = b else out.granary = b end
            end)
        end
    end
    return out
end
-- the store a good is kept in: the granary for storage kind 2, the storehouse otherwise; nil when there is none
-- (never the other kind in its place)
local function storeFor(B, storage)
    if storage == 2 then return B.granary end
    return B.store
end

-- ---------------------------------------------------------------- goods: the item table's word, names, what is made
local G = {}
function G.tableNamed(part)
    for _, t in ipairs(FindAllOf("DataTable") or {}) do
        if valid(t) then
            local ok, full = pcall(function() return t:GetFullName() end)
            if ok and full:find(part, 1, true) then return t end
        end
    end
    return nil
end
-- The item table's word on a good, kept for the game day: { known, storage, tradeable }.
--   known = true   the table has a row for it
--   known = false  the table was read and has NO row: the good is gone from the game (an update): its orders end
--   known = nil    the table could not be read now: nothing is concluded
function G.info(id, day)
    S.items = S.items or {}
    local c = S.items[id]
    if c and c.day == day then return c end
    local info = { day = day }
    pcall(function()
        local t = G.tableNamed("DT_Items.DT_Items")
        if not t then return end
        local r = t:FindRow(tostring(id))
        if r == nil then info.known = false; return end
        info.known = true
        info.storage = tonumber(r.storageType) or 0
        info.tradeable = r.tradeable ~= false
    end)
    S.items[id] = info
    return info
end
-- the game's own name of a good in the player's language (the item table has a column for each), English otherwise
function G.name(id)
    id = math.floor(n0(id))
    local lang = "en_US"
    pcall(function() lang = Bridge.Domesday.lang() or "en_US" end)
    S.names = S.names or {}
    local key = lang .. "|" .. id
    if S.names[key] == nil then
        local name = false
        pcall(function()
            local t = G.tableNamed("DT_Translation_Items.DT_Translation_Items")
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
    return tr("goods no. {n}", { n = id })
end
-- may this good stand in an order: nil, or why not (plain English: for the steps and the status, not for the player)
function G.unfit(w, id)
    if NOT_GOODS[id] then return "livestock, a cart or harness" end
    local info = G.info(id, w.day)
    if info.known == nil then return "the item table could not be read" end
    if info.known == false then return "not in the game's item table" end
    if not info.tradeable then return "it cannot be traded" end
    if info.storage ~= 0 and info.storage ~= 2 then return "it is kept in neither a storehouse nor a granary" end
    if not priceOf(w, id) then return "the game gives no price for it" end
    return nil
end
-- What the region made in the last `days` days: { [good] = amount }, and how many buildings were asked.
-- Each finished building of the player's in the main region is asked for its own production record
-- (ProductionTrackerComponent:getGoodsProducedOver: the read events and workshop_expertise make on a workplace).
-- A HEAVY LOOK (every building): made when an order is drawn up and by the step look_goods, never on a clock of its own.
function G.made(w, days)
    local out, seen, asked = {}, 0, 0
    local okr, rn = pcall(function() return w.region:GetFullName() end)
    local trackerClass = classOf("/Script/ManorLords.ProductionTrackerComponent")
    if not (okr and trackerClass) then return out, 0, 0 end
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        if seen >= MAX_BUILDINGS then break end
        if valid(b) then
            pcall(function()
                local own = b.ownerPawn
                if not (valid(own) and own:GetFullName() == w.meName) then return end
                if b.Data.constructed == false then return end
                local reg = b.Region
                if not (valid(reg) and reg:GetFullName() == rn) then return end
                seen = seen + 1
                local ptc = b.ProductionTrackerComponent
                if not isA(ptc, trackerClass) then return end
                local r = ptc:getGoodsProducedOver(days)
                asked = asked + 1
                if type(r) ~= "table" then return end
                for k, v in pairs(r) do
                    if type(k) == "userdata" then k = k:get() end
                    if type(v) == "userdata" then v = v:get() end
                    if type(k) == "number" and type(v) == "number" and v > 0 then
                        k = math.floor(k)
                        out[k] = (out[k] or 0) + math.min(v, 100000)
                    end
                end
            end)
        end
    end
    return out, seen, asked
end
-- the goods made, as plain rows for an order to be drawn from: { { item, made, price, storage } }, sorted by number
function G.candidates(w, made, floor)
    local list, left = {}, {}
    for id, n in pairs(made) do
        local why = G.unfit(w, id)
        if not why and n < floor then why = "the region made only " .. n .. " in " .. MADE_DAYS .. " days" end
        if why then left[#left + 1] = { item = id, made = n, why = why }
        else list[#list + 1] = { item = id, made = n, price = priceOf(w, id), storage = G.info(id, w.day).storage } end
    end
    table.sort(list, function(a, b) return a.item < b.item end)
    table.sort(left, function(a, b) return a.item < b.item end)
    return list, left
end

-- ---------------------------------------------------------------- the rule (plain values in, plain values out)
local R = {}
function R.round5(n) if n >= 10 then return math.floor(n / 5 + 0.5) * 5 end return math.floor(n + 0.5) end
-- An order drawn from what the region makes. cands = { { item, made (in MADE_DAYS days), price, storage } };
-- o = { seed, share, premium, days, maxAmount, friend (-100 to 100) }. Returns { goods, days, reward, premium, base },
-- or nil and why. The same seed gives the same order.
function R.draw(cands, o)
    if #cands == 0 then return nil, "the region makes nothing an order could ask for" end
    local seed = tostring(o.seed)
    local u = unit(seed .. ":count")
    local count = (u < 0.5 and 1) or (u < 0.85 and 2) or 3
    count = math.min(count, #cands)
    local days = math.max(10, R.round5(n0(o.days) * (0.67 + 0.66 * unit(seed .. ":days"))))
    -- the goods the region makes most of (by worth) come up most often
    local pool, goods = {}, {}
    for _, c in ipairs(cands) do pool[#pool + 1] = c end
    for i = 1, count do
        local sum = 0
        for _, c in ipairs(pool) do sum = sum + c.made * c.price end
        local pick, acc, at = unit(seed .. ":good" .. i) * sum, 0, #pool
        for k, c in ipairs(pool) do acc = acc + c.made * c.price; if pick <= acc then at = k; break end end
        local c = table.remove(pool, at)
        local amt = R.round5(c.made * clamp(n0(o.share), 0, 1) * days / MADE_DAYS)
        amt = math.floor(math.min(amt, math.max(1, n0(o.maxAmount))))
        if amt >= MIN_AMOUNT then goods[#goods + 1] = { item = c.item, amt = amt, price = c.price, storage = c.storage } end
    end
    if #goods == 0 then return nil, "the region makes too little of anything for an order" end
    table.sort(goods, function(a, b) return a.item < b.item end)
    local base = 0
    for _, g in ipairs(goods) do base = base + g.amt * g.price end
    local premium = clamp(n0(o.premium), 0, 1) + clamp(n0(o.friend), 0, 100) / 100 * FRIEND_BONUS
    return { goods = goods, days = days, base = base, premium = premium, reward = math.max(1, round(base * (1 + premium))) }
end
-- the days until the next order: OFFER_EVERY_DAYS, a quarter either way
function R.gap(every, seed) return math.max(5, round(math.max(10, n0(every)) * (0.75 + 0.5 * unit(tostring(seed) .. ":gap")))) end
if Bridge.TESTKIT then S.kit = { R = R, G = G, PROVEN = PROVEN } end   -- (the desk tests of tools\testkit; never in the game)

-- ---------------------------------------------------------------- who orders
local H = {}
-- The towns that could send an order: real regions of the map that another lord holds. Reads only (the traders' and
-- the letters' reads). { { name, lord, people, km, friend, weight } }
function H.towns(w)
    local mx, my = 0, 0
    pcall(function() local l = w.region:K2_GetActorLocation(); mx, my = n0(l.X), n0(l.Y) end)
    local myName = regionName(w.region)
    local list = {}
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        if valid(r) then
            pcall(function()
                local own = r.ownerPawn
                if not valid(own) or own:GetFullName() == w.meName then return end     -- nobody's land, or the player's own
                local e = { name = regionName(r), people = tonumber(r:getNumTotalPopulation()) or 0 }
                if e.name == "?" or e.name == "" or e.name == myName then return end
                local okn, n = pcall(function() return own.lordsName:ToString() end)
                if not (okn and n and n ~= "") then return end
                e.lord = n
                local okf, f = pcall(function() return tonumber(w.me:getRelationsWith(own)) end)
                e.friend = okf and f or 0
                local l = r:K2_GetActorLocation()
                e.km = math.sqrt((n0(l.X) - mx) ^ 2 + (n0(l.Y) - my) ^ 2) / 100000
                e.weight = (e.people > 0 and 3 or 1) / (1 + e.km)
                list[#list + 1] = e
            end)
        end
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end
-- Who sends the next order: a town of another lord (not one that is sore at you, not one whose lord thinks ill of
-- you), or the nameless merchant house when no town will. Returns { name, lord, friend } or { house = true }.
function H.pick(towns, L, day, seed)
    local floor = n0(cfg().FRIEND_MIN)
    local list, sum = {}, 0
    for _, e in ipairs(towns) do
        -- (2026-12-13, seen in play: all five regions of the one other lord had no people, and an order would have
        -- come "from Himmelreich". Land without a village orders nothing: the merchant house does.)
        if n0(e.people) > 0 and n0(L.sore[e.name]) <= day and e.friend >= floor then list[#list + 1] = e; sum = sum + e.weight end
    end
    if #list == 0 then return { house = true, friend = 0 } end
    local pick, acc = unit(tostring(seed) .. ":who") * sum, 0
    for _, e in ipairs(list) do acc = acc + e.weight; if pick <= acc then return e end end
    return list[#list]
end
-- "Cristoff of Schwarzholz", "Schwarzholz", "A merchant house": always the first words of a line
function H.who(o)
    if o.house then return tr("A merchant house") end
    if o.lord then return tr("{lord} of {town}", { lord = o.lord, town = o.from }) end
    return tostring(o.from)
end

-- ---------------------------------------------------------------- the money and the goods (each write read back)
local M = {}
M.MISS_LINES = 20
function M.missed(text)
    S.misses = (S.misses or 0) + 1
    S.lastMiss = text
    if S.misses <= M.MISS_LINES then Bridge.log("contracts: a write did not take: " .. tostring(text) .. (S.misses == M.MISS_LINES and " (no more such lines in this game run)" or "")) end
end
-- Regional wealth up or down by n through the game's own addRegionalWealth (wealth + n, never below 0, and the top
-- bar is marked for redraw: proven by the traders in play, both ways). The region's class is checked first; the wealth
-- is read before and after, and what is returned is what it really moved by.
function M.wealth(w, n, what)
    n = math.floor(n0(n))
    if n == 0 then return 0 end
    if not isA(w.region, classOf("/Script/ManorLords.Region")) then M.missed("the region is not a Region: no wealth was moved for " .. tostring(what)); return 0 end
    local have = wealthOf(w)
    if n < 0 then n = -math.min(-n, math.floor(have)) end
    if n == 0 then return 0 end
    Bridge.log("contracts: region:addRegionalWealth(" .. n .. ") for " .. tostring(what) .. " (regional wealth " .. tostring(have) .. ")")
    local okw, e = pcall(function() w.region:addRegionalWealth(n) end)
    local got = wealthOf(w)
    local moved = got - have
    if not okw or math.abs(moved - n) >= 1 then
        M.missed("addRegionalWealth(" .. n .. ") on " .. tostring(have) .. " reads " .. tostring(got) .. (okw and "" or (" (" .. tostring(e) .. ")")))
        if n > 0 then return clamp(moved, 0, n) end
        return clamp(moved, n, 0)
    end
    return n
end
-- Goods out of the stores: region:consumeGood(good, n, store, false, true, false), the traders' proven shape (the
-- store first, then the region's other buildings; reserved goods are left). The stock is read before and after:
-- what is returned is what really left, never more than asked.
function M.take(w, item, n, store, what)
    n = math.floor(n0(n))
    if n < 1 then return 0 end
    if not isA(w.region, classOf("/Script/ManorLords.Region")) then M.missed("the region is not a Region: nothing was taken for " .. tostring(what)); return 0 end
    local before = stockOf(w, item, false)
    Bridge.log("contracts: region:consumeGood(" .. item .. ", " .. n .. ") for " .. tostring(what) .. " (in store " .. tostring(before) .. ")")
    local okc, e = pcall(function() w.region:consumeGood(item, n, store, false, true, false) end)
    local after = stockOf(w, item, false)
    local taken = math.floor(clamp(before - after, 0, n))
    if taken < n then M.missed("consumeGood(" .. item .. ", " .. n .. "): the stock went from " .. tostring(before) .. " to " .. tostring(after) .. (okc and "" or (" (" .. tostring(e) .. ")"))) end
    return taken
end
-- the player's good name with the lords (Lords and letters keeps it; records only). Nothing when that plugin is off.
function M.goodName(delta)
    delta = math.floor(n0(delta))
    if delta == 0 or not (API and API.has and API.has("lords.goodName")) then return false end
    local ok = pcall(API.ask, "lords.goodName", delta)
    return ok
end

-- ---------------------------------------------------------------- an order's life
local O = {}
function O.left(o, g) return math.max(0, g.amt - n0(o.got and o.got[tostring(g.item)])) end
-- "40 Planks and 20 Ale"; withStock: "40 Planks (55 in store) and 20 Ale (12 in store)"
function O.goodsWords(w, o, withStock)
    local bits = {}
    for _, g in ipairs(o.goods) do
        if withStock and w then bits[#bits + 1] = tr("{n} {item} ({have} in store)", { n = g.amt, item = G.name(g.item), have = math.floor(stockOf(w, g.item, true)) })
        else bits[#bits + 1] = tr("{n} {item}", { n = g.amt, item = G.name(g.item) }) end
    end
    return andList(bits)
end
-- what the stores lack for the order now: { { item, short } } (the free stock: reserved goods do not count)
function O.short(w, o)
    local out = {}
    for _, g in ipairs(o.goods) do
        local need = O.left(o, g)
        local have = math.floor(stockOf(w, g.item, true))
        if need > have then out[#out + 1] = { item = g.item, short = need - have } end
    end
    return out
end
function O.shortWords(short)
    local bits = {}
    for _, s in ipairs(short) do bits[#bits + 1] = tr("{n} {item}", { n = s.short, item = G.name(s.item) }) end
    return tr("Not yet: {goods} short.", { goods = andList(bits) })
end
-- a good of the order that is gone from the game's item table (the table was read and has no row for it)
function O.goneGood(w, o)
    for _, g in ipairs(o.goods) do
        if G.info(g.item, w.day).known == false then return g.item end
    end
    return nil
end
-- The order ends without harm: no loss of name, no forfeit, nobody sore. What was already taken of it is paid for at
-- the order's own prices (only a taking that stopped half-way leaves anything to pay).
function O.cancel(w, L, o, why)
    local owed = 0
    for _, g in ipairs(o.goods) do owed = owed + n0(o.got and o.got[tostring(g.item)]) * g.price end
    owed = round(owed)
    if owed > 0 and o.state == "accepted" then o.paid = M.wealth(w, owed, "goods already taken for order " .. o.id) end
    o.state, o.why, o.endDay = "cancelled", why, w.day
    retire(L, o)
    logLine(L, w.day, "order " .. o.id .. " (" .. H.who(o) .. ") was withdrawn without harm: " .. why)
end
-- A new order in the records. No game call but the looks that drew it up.
function O.add(L, w, who, drawn, test)
    L.seq = math.floor(n0(L.seq)) + 1
    local o = { id = L.seq, from = who.name, lord = who.lord, house = who.house == true or nil, friend = who.friend,
        goods = drawn.goods, reward = drawn.reward, premium = drawn.premium, base = drawn.base, days = drawn.days,
        made = w.day, lapse = w.day + math.max(1, math.floor(n0(cfg().OFFER_DAYS))), state = "open", got = {}, test = test or nil }
    L.orders[#L.orders + 1] = o
    return o
end
-- Accept: records only. The day the goods are due is fixed here.
function O.accept(w, L, o)
    if not o or o.state ~= "open" then return false, tr("That order is no longer open.") end
    local gone = O.goneGood(w, o)
    if gone then O.cancel(w, L, o, "good " .. gone .. " is no longer in the game's item table"); save(); return false, tr("That order was withdrawn.") end
    o.state, o.accepted, o.due = "accepted", w.day, w.day + o.days
    logLine(L, w.day, "you accepted order " .. o.id .. " of " .. H.who(o) .. ": " .. O.goodsWords(nil, o) .. " by day " .. o.due .. " for " .. o.reward .. " regional wealth")
    pcall(API.emit, "contracts.accepted", { id = o.id, from = o.from, lord = o.lord, due = o.due, reward = o.reward })
    save()
    return true, tr("Accepted: {d} days to deliver.", { d = o.days })
end
-- Deliver: the whole order or nothing. The free stock is counted first; then each good is taken (read back) and the
-- reward is paid (read back). how: "hand" (the button, the command) or "deadline".
function O.deliver(w, L, o, how)
    if not o or o.state ~= "accepted" then return false, tr("That order is not waiting for delivery.") end
    local gone = O.goneGood(w, o)
    if gone then O.cancel(w, L, o, "good " .. gone .. " is no longer in the game's item table"); save(); return false, tr("That order was withdrawn.") end
    local short = O.short(w, o)
    if #short > 0 then return false, O.shortWords(short) end
    local B = scan(w)
    for _, g in ipairs(o.goods) do
        local store = storeFor(B, g.storage)
        if O.left(o, g) > 0 and not store then
            return false, (g.storage == 2) and tr("You have no granary to take the goods from.") or tr("You have no storehouse to take the goods from.")
        end
    end
    local whole = true
    for _, g in ipairs(o.goods) do
        local need = O.left(o, g)
        if need > 0 then
            local taken = M.take(w, g.item, need, storeFor(B, g.storage), "order " .. o.id)
            local k = tostring(g.item)
            o.got[k] = n0(o.got[k]) + taken
            if taken < need then whole = false end
        end
    end
    if not whole then
        -- (a taking that did not go through: what left the stores is kept on the order and is not asked for again)
        save()
        return false, tr("Some goods could not be taken. What was taken is kept for this order.")
    end
    local paid = M.wealth(w, o.reward, "order " .. o.id)
    o.state, o.paid, o.endDay, o.how = "done", paid, w.day, how
    if paid < o.reward then L.owed = n0(L.owed) + (o.reward - paid) end
    L.kept, L.earned = n0(L.kept) + 1, n0(L.earned) + paid
    retire(L, o)
    if not o.test then M.goodName(n0(cfg().NAME_GAIN)) end
    logLine(L, w.day, "order " .. o.id .. " of " .. H.who(o) .. " delivered (" .. tostring(how) .. "): " .. O.goodsWords(nil, o) .. " for " .. paid .. " regional wealth"
        .. (paid < o.reward and (" (" .. (o.reward - paid) .. " still owed to you)") or ""))
    pcall(API.emit, "contracts.delivered", { id = o.id, from = o.from, lord = o.lord, reward = paid, how = how })
    save()
    return true, tr("Delivered: {n} regional wealth paid.", { n = paid })
end
-- Broken: the day has passed. A little of your good name, the forfeit, and that lord sends no order for a while.
function O.breakIt(w, L, o)
    local C = cfg()
    local forfeit = math.floor(o.reward * clamp(n0(C.FORFEIT), 0, 0.5))
    local took = 0
    if forfeit > 0 then took = -M.wealth(w, -forfeit, "the forfeit of order " .. o.id) end
    local named = M.goodName(-math.abs(n0(C.NAME_LOSS)))
    if not o.house and o.from then L.sore[o.from] = w.day + math.max(0, math.floor(n0(C.SORE_DAYS))) end
    -- (goods a half-done taking had already removed are paid for at the order's own prices: nothing is kept unpaid)
    local owed = 0
    for _, g in ipairs(o.goods) do owed = owed + n0(o.got[tostring(g.item)]) * g.price end
    if owed > 0 then o.paid = M.wealth(w, round(owed), "goods already taken for order " .. o.id) end
    o.state, o.endDay, o.forfeit = "broken", w.day, took
    L.broken = n0(L.broken) + 1
    retire(L, o)
    logLine(L, w.day, "order " .. o.id .. " of " .. H.who(o) .. " was not delivered by day " .. tostring(o.due) .. ": forfeit " .. took .. " regional wealth"
        .. (named and (", your good name " .. (-math.abs(n0(C.NAME_LOSS)))) or "") .. (o.house and "" or (", no order from " .. tostring(o.from) .. " until day " .. tostring(L.sore[o.from]))))
    pcall(API.emit, "contracts.broken", { id = o.id, from = o.from, lord = o.lord, forfeit = took })
end
-- Draw up one order now from what the region makes. Returns the order, or nil and why (plain English).
function O.offer(w, L, seed, made)
    local C = cfg()
    local cands = G.candidates(w, made, n0(C.MADE_MIN))
    local who = H.pick(H.towns(w), L, w.day, seed)
    local drawn, why = R.draw(cands, { seed = seed, share = C.ORDER_SHARE, premium = C.PREMIUM, days = C.DEADLINE_DAYS, maxAmount = C.MAX_AMOUNT, friend = who.friend })
    if not drawn then return nil, why end
    local o = O.add(L, w, who, drawn)
    logLine(L, w.day, H.who(o) .. " asks for " .. O.goodsWords(nil, o) .. " within " .. o.days .. " days, for " .. o.reward .. " regional wealth (order " .. o.id .. ")")
    pcall(API.emit, "contracts.offered", { id = o.id, from = o.from, lord = o.lord, reward = o.reward, days = o.days })
    return o
end

-- ---------------------------------------------------------------- the day clock (only once every part is proven)
local function eligible(w, B)
    local C = cfg()
    if (w.people or 0) < n0(C.MIN_PEOPLE) then return false, "the village is smaller than " .. n0(C.MIN_PEOPLE) .. " people" end
    if not B.post then return false, "no finished trading post in " .. regionName(w.region) end
    return true
end
local function dayPass(w, L)
    local C = cfg()
    -- 1. orders whose goods the game no longer has; open orders nobody took; accepted orders at their day
    for i = #L.orders, 1, -1 do
        local o = L.orders[i]
        local gone = O.goneGood(w, o)
        if gone then
            O.cancel(w, L, o, "good " .. gone .. " is no longer in the game's item table")
        elseif o.state == "open" and w.day >= n0(o.lapse) then
            o.state, o.endDay = "lapsed", w.day
            retire(L, o)
            logLine(L, w.day, "order " .. o.id .. " of " .. H.who(o) .. " was not taken up and is gone")
        elseif o.state == "accepted" and w.day >= n0(o.due) then
            local ok = false
            if C.COLLECT_AT_DEADLINE ~= false then ok = O.deliver(w, L, o, "deadline") end
            if not ok and o.state == "accepted" and w.day > n0(o.due) then
                -- (a test order of the step offer_once costs nothing when its day passes)
                if o.test then O.cancel(w, L, o, "a test order whose day has passed") else O.breakIt(w, L, o) end
            end
        elseif not STATES[o.state] then
            retire(L, o)                                   -- (a record of an unknown kind: put away, never acted on)
        end
    end
    -- 2. what a payment that did not take still owes the player
    if n0(L.owed) > 0 then L.owed = math.max(0, n0(L.owed) - M.wealth(w, L.owed, "what an earlier order still owed")) end
    -- 3. a new order, seldom
    if L.nextDay == nil then L.nextDay = w.day + math.max(1, math.floor(n0(C.FIRST_AFTER_DAYS))) end
    if w.day >= L.nextDay then
        local seed = w.level .. ":" .. w.day
        L.nextDay = w.day + R.gap(C.OFFER_EVERY_DAYS, seed)
        local open, accepted = standing(L)
        local ok, why = eligible(w, scan(w))
        if not ok then L.waitWhy = why
        elseif open + accepted >= math.min(MAX_STANDING, math.max(1, math.floor(n0(C.MAX_OPEN)))) then L.waitWhy = "as many orders stand as may (" .. (open + accepted) .. ")"
        else
            local o, whyNot = O.offer(w, L, seed, (G.made(w, MADE_DAYS)))
            L.waitWhy = o and nil or whyNot
        end
    end
end
local function onDay()
    if not (ready() and cfg().ENABLED == true) then return end
    if Bridge.featureOn and not Bridge.featureOn("contracts") then return end
    local w = world()
    if not w then return end
    local L = levelRec(w.level)
    if L.dayDone == w.day then return end
    L.dayDone = w.day
    local ok, e = pcall(dayPass, w, L)
    if not ok then fail("the day's pass", e) end
    save()
end

-- ---------------------------------------------------------------- the trading post's panel
-- The place is the hunting camp button's (breed_release, seen in play): the building panel Inventory_C has an
-- overlay over its picture, panelImage_overlay, and what a mod adds there the game leaves alone. The pieces are the
-- Trade tab's (traders, seen in play): engine widgets made into the panel's own WidgetTree, the game's text button
-- menuButton_C at a small size, a click read by asking the button each frame whether it is pressed (no hook). The
-- lettering is copied from the panel's own region name, a little faded, as the owner chose for the Trade tab.
-- NOT ON THE TRADE TAB ITSELF: the traders plugin treats every widget after the game's own in that tab's column and
-- under each row as its own and removes it at its next look. Until that file knows its own widgets by name, two
-- writers cannot share the tab.
-- Nothing is kept between frames but paths: a widget is looked up again each time.
local P = { CLASS = "Inventory_C", BUTTON = "/Game/UI/Common/menuButton.menuButton_C", LIB = "/Script/UMG.Default__WidgetBlueprintLibrary",
    LOOK_S = 0.4, FIND_S = 3, GAP_S = 0.6, FLASH_S = 3, FONT = 14, WORDS_W = 520, QUIET = 0.85, DIM = 0.45,
    H_ALIGN = 2, V_ALIGN = 3,            -- centred, at the foot of the picture (EHorizontalAlignment, EVerticalAlignment)
    PAD = { Left = 24, Top = 12, Right = 24, Bottom = 12 } }
function P.on()
    if not API then return false end
    if Bridge.featureOn and not Bridge.featureOn("contracts") then return false end
    if S.tryPanel == true then return true end
    local C = cfg()
    return ready() and C.ENABLED == true and C.PANEL_LINES ~= false
end
function P.new(kind, owner)
    local c = classOf("/Script/UMG." .. kind)
    local tree = owner.WidgetTree
    if not (c and valid(tree)) then return nil end
    local ok, wdg = pcall(StaticConstructObject, c, tree)
    if ok and valid(wdg) then return wdg end
    return nil
end
-- the building panels: found by class at most every FIND_S seconds, by their remembered paths in between
function P.panels()
    local U = S.panel
    local now = os.clock()
    if U.paths and now - (U.foundAt or -100) < P.FIND_S then
        local list, whole = {}, true
        for _, p in ipairs(U.paths) do local o = lookup(p); if o then list[#list + 1] = o else whole = false end end
        if whole then return list end
    end
    local list, paths = {}, {}
    local ok, all = pcall(FindAllOf, P.CLASS)
    if ok and type(all) == "table" then
        for _, inv in ipairs(all) do
            local p = valid(inv) and pathOf(inv) or nil
            if p then list[#list + 1] = inv; paths[#paths + 1] = p end
        end
    end
    U.paths, U.foundAt = paths, now
    return list
end
-- the trading post a panel shows now (its type only: cheap), or nil
function P.postOf(inv)
    local b = nil
    pcall(function()
        if not inv:IsVisible() then return end
        local x = inv.building
        if not isA(x, classOf("/Script/ManorLords.SMBuildingMaster")) then return end
        if math.floor(n0(x.Data.bType)) ~= BT_TRADING_POST or x.Data.constructed == false then return end
        b = x
    end)
    return b
end
-- is it the player's own, in the main region
function P.mine(b, w)
    local ok, yes = pcall(function()
        local own = b.ownerPawn
        if not (valid(own) and own:GetFullName() == w.meName) then return false end
        local reg = b.Region
        return valid(reg) and reg:GetFullName() == w.region:GetFullName()
    end)
    return ok and yes == true
end
-- our block on a panel: looked up by its remembered path; it must still hang in the panel
function P.block(inv)
    local blk = lookup(S.panel.blocks and S.panel.blocks[pathOf(inv) or ""])
    if not blk then return nil end
    local ok, par = pcall(function() return blk:GetParent() end)
    if ok and valid(par) then return blk end
    return nil
end
function P.makeBlock(inv)
    local ov = inv.panelImage_overlay
    if not (valid(ov) and kindOf(ov) == "Overlay") then return nil, "the panel has no picture overlay (panelImage_overlay)" end
    local blk = P.new("VerticalBox", inv)
    if not blk then return nil, "the block could not be made" end
    local slot = ov:AddChild(blk)
    if valid(slot) then
        pcall(function()
            slot:SetHorizontalAlignment(P.H_ALIGN)
            slot:SetVerticalAlignment(P.V_ALIGN)
            slot:SetPadding(P.PAD)
        end)
    end
    S.panel.blocks = S.panel.blocks or {}
    S.panel.blocks[pathOf(inv) or ""] = pathOf(blk)
    S.panel.made, S.panel.dirty = n0(S.panel.made) + 1, true
    return blk
end
-- one line: the words (in a box of a fixed width, so that a long sentence wraps) and the small button
function P.makeLine(inv, blk)
    local lib, cls = classOf(P.LIB), classOf(P.BUTTON)
    local okp, pc = pcall(FindFirstOf, "PlayerController")
    if not (lib and cls and okp and valid(pc)) then return nil, "no widget library, button class or player controller" end
    local line, box, words = P.new("HorizontalBox", inv), P.new("SizeBox", inv), P.new("TextBlock", inv)
    if not (line and box and words) then return nil, "a piece of the line could not be made" end
    local act = lib:Create(pc, cls, pc)
    if not valid(act) then return nil, "the button could not be made" end
    -- the lettering of the panel's own region name (copied onto our own text; the game's text is never written)
    pcall(function()
        local src = inv.regionName
        if not (valid(src) and (kindOf(src) == "MLTextBlock" or kindOf(src) == "TextBlock")) then return end
        words:SetFont(src.Font)
        words:SetColorAndOpacity(src.ColorAndOpacity)
    end)
    pcall(function() local f = words.Font; if n0(f.Size) > P.FONT or n0(f.Size) < 8 then f.Size = P.FONT; words:SetFont(f) end end)
    pcall(function() words:SetRenderOpacity(P.QUIET) end)
    pcall(function() words:SetAutoWrapText(true) end)
    pcall(function() box:SetWidthOverride(P.WORDS_W); box:SetContent(words) end)
    pcall(function() act.FontSize = P.FONT end)
    local function add(wdg, right)
        local slot = line:AddChild(wdg)
        if valid(slot) then pcall(function() slot:SetPadding({ Left = 0, Top = 0, Right = right, Bottom = 0 }); slot:SetVerticalAlignment(2) end) end
    end
    add(box, 14); add(act, 0)
    local slot = blk:AddChild(line)
    if valid(slot) then pcall(function() slot:SetPadding({ Left = 0, Top = 2, Right = 0, Bottom = 2 }) end) end
    return line
end
function P.setText(tb, s)
    local ok, cur = pcall(function() return tb:GetText():ToString() end)
    if not ok or cur ~= s then pcall(function() tb:SetText(FText(s)) end) end
end
function P.show(wdg, vis) pcall(function() if wdg:GetVisibility() ~= vis then wdg:SetVisibility(vis) end end) end
-- write one line; returns the button's path
function P.fill(line, l)
    local path = nil
    pcall(function()
        local box, act = line:GetChildAt(0), line:GetChildAt(1)
        P.setText(box:GetChildAt(0), l.words)
        if l.act then
            P.show(act, 0)
            local tb = act.TextBlock
            local f = tb.Font
            if math.floor(n0(f.Size)) ~= P.FONT then f.Size = P.FONT; tb:SetFont(f) end
            P.setText(tb, l.act)
            -- (the game's text button is never narrower than 300: too wide for one word; the traders' finding)
            local sb = act.Button_35:GetChildAt(0)
            if kindOf(sb) == "SizeBox" and n0(sb.MinDesiredWidth) > 1 then sb:SetMinDesiredWidth(0) end
            local want = l.dim and P.DIM or 1
            if math.abs(n0(act:GetRenderOpacity()) - want) > 0.01 then act:SetRenderOpacity(want) end
            path = pathOf(act)
        else
            P.show(act, 1)
        end
    end)
    return path
end
-- The lines to show now, from the records: accepted orders first (the nearest day first), then open ones.
function P.lines(w, L, now)
    local list = {}
    for _, o in ipairs(L.orders) do if STATES[o.state] then list[#list + 1] = o end end
    table.sort(list, function(a, b)
        if (a.state == "accepted") ~= (b.state == "accepted") then return a.state == "accepted" end
        if a.state == "accepted" and a.due ~= b.due then return a.due < b.due end
        return a.id < b.id
    end)
    local lines = {}
    for _, o in ipairs(list) do
        if #lines >= MAX_STANDING then break end
        local l = { order = o.id, kind = o.state }
        local who = H.who(o)
        if o.state == "open" then
            l.words = tr("{who} asks for {goods} within {d} days, for {n} regional wealth.", { who = who, goods = O.goodsWords(w, o), d = o.days, n = o.reward })
            l.act = tr("Accept")
        else
            local left = n0(o.due) - w.day
            local goods = O.goodsWords(w, o, true)
            if left > 1 then l.words = tr("{who}: {goods}. {d} days left, for {n} regional wealth.", { who = who, goods = goods, d = left, n = o.reward })
            elseif left == 1 then l.words = tr("{who}: {goods}. One day left, for {n} regional wealth.", { who = who, goods = goods, n = o.reward })
            else l.words = tr("{who}: {goods}. Due today, for {n} regional wealth.", { who = who, goods = goods, n = o.reward }) end
            l.act = tr("Deliver")
            l.dim = #O.short(w, o) > 0                      -- dimmed, not dead: a click still says what is short
        end
        lines[#lines + 1] = l
    end
    -- what the last click did, in place of the order's line for a moment (the order itself may be gone by then)
    local f = S.panel.flash
    if f and now < f.untilT then
        local hit = false
        for _, l in ipairs(lines) do if l.order == f.order then l.words, l.act, l.flash, hit = f.text, nil, true, true end end
        if not hit and #lines < MAX_STANDING then lines[#lines + 1] = { order = f.order, words = f.text, flash = true } end
    elseif f then S.panel.flash = nil end
    return lines
end
-- put the lines on one panel's block; returns the buttons that can be clicked
function P.dress(inv, lines)
    local active = {}
    local blk = P.block(inv)
    if #lines == 0 then
        if blk then P.show(blk, 1) end
        return active
    end
    if not blk then
        local why
        blk, why = P.makeBlock(inv)
        if not blk then S.panel.error = why; return active end
    end
    P.show(blk, 4)                                          -- seen; the block itself takes no click, its buttons do
    local n = blk:GetChildrenCount()
    for k = n - 1, #lines, -1 do
        local extra = blk:GetChildAt(k)
        if valid(extra) then pcall(function() extra:RemoveFromParent() end) end
    end
    for i, l in ipairs(lines) do
        local line = (i <= n) and blk:GetChildAt(i - 1) or nil
        if not (valid(line) and kindOf(line) == "HorizontalBox") then
            local why
            line, why = P.makeLine(inv, blk)
            if not line then S.panel.error = why; return active end
        end
        local btn = P.fill(line, l)
        if btn and not l.flash then active[#active + 1] = { act = btn, order = l.order, kind = l.kind } end
    end
    return active
end
-- take every block of ours off every panel (the plugin stops, or the panel part is switched off)
function P.sweep()
    local n = 0
    for _, p in pairs(S.panel.blocks or {}) do
        local blk = lookup(p)
        if blk then pcall(function() blk:RemoveFromParent() end); n = n + 1 end
    end
    S.panel.blocks, S.panel.active, S.panel.pressed, S.panel.dirty = {}, {}, nil, false
    return n
end
function P.look(now)
    local U = S.panel
    if not P.on() then
        if U.dirty then P.sweep() end
        return
    end
    local posts, others = {}, {}
    for _, inv in ipairs(P.panels()) do
        local b = P.postOf(inv)
        if b then posts[#posts + 1] = { inv = inv, b = b } else others[#others + 1] = inv end
    end
    -- a panel that shows something else now: our block on it is put out of sight (the game reuses the panel)
    for _, inv in ipairs(others) do local blk = P.block(inv); if blk then P.show(blk, 1) end end
    if #posts == 0 then U.active = {}; return end
    local w = world()
    if not w then U.active = {}; return end
    local L = levelRec(w.level, true)
    local lines = P.lines(w, L, now)
    local active = {}
    for _, e in ipairs(posts) do
        if P.mine(e.b, w) then
            for _, a in ipairs(P.dress(e.inv, lines)) do active[#active + 1] = a end
        else
            local blk = P.block(e.inv)
            if blk then P.show(blk, 1) end
        end
    end
    U.active, U.shown = active, #lines
end
function P.act(a)
    local w = world()
    if not w then return end
    local L = levelRec(w.level)
    local o = orderOf(L, a.order)
    local ok, words
    if a.kind == "open" then ok, words = O.accept(w, L, o)
    else ok, words = O.deliver(w, L, o, "hand") end
    S.panel.flash = { order = a.order, text = tostring(words), untilT = os.clock() + P.FLASH_S }
    S.panel.last = (ok and "done: " or "refused: ") .. tostring(words)
    S.panel.lookAt = 0
end
-- every frame while a button of ours shows: pressed, then let go with the mouse still on it, is a click
function P.press(now)
    local U = S.panel
    for _, a in ipairs(U.active or {}) do
        local btn = lookup(a.act)
        if btn then
            local ok, down, over = pcall(function() local x = btn.Button_35; return x:IsPressed() == true, x:IsHovered() == true end)
            if ok then
                if down then U.pressed = a.act
                elseif U.pressed == a.act then
                    U.pressed = nil
                    if over and now - (U.lastAct or -100) >= P.GAP_S then
                        U.lastAct, U.clicks = now, n0(U.clicks) + 1
                        local act = { order = a.order, kind = a.kind }
                        later(function() P.act(act) end)
                    end
                end
            end
        end
    end
end
function P.frame()
    local U = S.panel
    local now = os.clock()
    if U.active and #U.active > 0 then P.press(now) end
    if now - (U.lookAt or -100) < P.LOOK_S then return end
    U.lookAt = now
    local ok, e = pcall(P.look, now)
    if not ok then U.error = tostring(e) end
end
-- the frame service is asked for only while the panel part may run (proven, or the watched run of panel_try)
function P.hook(on)
    local D = Bridge.Domesday
    if not (API and D and D.onFrame) then return false end
    if on then
        pcall(D.onFrame, "plugin:" .. API.name, function() if API then P.frame() end end)
    else
        pcall(D.onFrame, "plugin:" .. API.name, function() end)
    end
    S.panel.hooked = on == true
    return true
end
if Bridge.TESTKIT and S.kit then S.kit.P, S.kit.O, S.kit.H, S.kit.M = P, O, H, M end

-- ---------------------------------------------------------------- reports
local function orderOut(w, o)
    local out = { id = o.id, from = H.who(o), state = o.state, reward = o.reward, premiumPercent = round(n0(o.premium) * 100), days = o.days,
        madeOnDay = o.made, goesUnacceptedOnDay = o.state == "open" and o.lapse or nil, acceptedOnDay = o.accepted, dueOnDay = o.due,
        daysLeft = (o.state == "accepted" and w) and (n0(o.due) - w.day) or nil, test = o.test, paid = o.paid, forfeit = o.forfeit, why = o.why, goods = {} }
    for _, g in ipairs(o.goods or {}) do
        out.goods[#out.goods + 1] = { good = g.item, name = G.name(g.item), amount = g.amt, priceEach = g.price, taken = n0(o.got and o.got[tostring(g.item)]),
            inStore = w and math.floor(stockOf(w, g.item, true)) or nil }
    end
    return out
end
local function wouldDo()
    if ready() then
        return "Runs by itself: about every " .. n0(cfg().OFFER_EVERY_DAYS) .. " game days a town of another lord orders goods the region makes (at most "
            .. MAX_STANDING .. " standing); the orders stand on the trading post's panel with Accept and Deliver; goods are taken and paid on Deliver, or by themselves on the last day when they are there; an order not kept costs a little good name and a forfeit."
    end
    local missing = {}
    for _, k in ipairs({ "goods", "offers", "deliver", "panel" }) do if PROVEN[k] ~= true then missing[#missing + 1] = k end end
    return "Nothing by itself: not proven in play yet (" .. table.concat(missing, ", ") .. "). Only the commands and the steps of contracts_step answer."
        .. (S.tryPanel and " The watched run of the panel (panel_try) is ON until the game is closed." or "")
end
local function cmdStatus()
    local out = { feature = "contracts", enabled = cfg().ENABLED == true, proven = { goods = PROVEN.goods, offers = PROVEN.offers, deliver = PROVEN.deliver, panel = PROVEN.panel },
        ready = ready(), whatItDoes = wouldDo(), lastError = S.lastError or "none", writesThatDidNotTake = n0(S.misses), lastSuchWrite = S.lastMiss or "none",
        steps = S.steps, panelTry = S.tryPanel == true,
        equalFooting = "the other lords cannot take orders (nothing in the pack makes a lord deliver goods), so the reward is kept modest: the game's price and the premium" }
    local U = S.panel
    out.panel = { runs = P.on(), linesShown = n0(U.shown), buttons = U.active and #U.active or 0, blocksMade = n0(U.made), clicks = n0(U.clicks), last = U.last or "none", error = U.error or "none" }
    pcall(function()
        local w = world()
        if not w then out.world = "no settlement of yours on the map"; return end
        local L = levelRec(w.level, true)
        out.day, out.map, out.region = w.day, w.level, regionName(w.region)
        out.orders, out.settled = {}, {}
        for _, o in ipairs(L.orders) do out.orders[#out.orders + 1] = orderOut(w, o) end
        for i = #L.history, math.max(1, #L.history - 5), -1 do out.settled[#out.settled + 1] = orderOut(nil, L.history[i]) end
        out.nextOrderDay = L.nextDay or "not set (set by the day clock once every part is proven)"
        out.noOrderBecause = L.waitWhy
        out.kept, out.broken, out.earned, out.stillOwedToYou = n0(L.kept), n0(L.broken), n0(L.earned), n0(L.owed)
        out.sore = {}
        for name, day in pairs(L.sore) do if n0(day) > w.day then out.sore[#out.sore + 1] = name .. " until day " .. day end end
        out.lately = {}
        for i = #L.log, math.max(1, #L.log - 9), -1 do out.lately[#out.lately + 1] = "day " .. tostring(L.log[i].day) .. ": " .. tostring(L.log[i].text) end
    end)
    return out
end
local function cmdOrders()
    local w = world()
    if not w then return { ok = false, error = "no settlement of yours on the map" } end
    local L = levelRec(w.level, true)
    local out = { ok = true, day = w.day, orders = {} }
    for _, o in ipairs(L.orders) do
        local row = orderOut(w, o)
        row.line = (o.state == "open") and (H.who(o) .. " asks for " .. O.goodsWords(w, o) .. " within " .. o.days .. " days, for " .. o.reward .. " regional wealth")
            or (H.who(o) .. ": " .. O.goodsWords(w, o, true) .. ", due day " .. tostring(o.due) .. ", for " .. o.reward .. " regional wealth")
        out.orders[#out.orders + 1] = row
    end
    out.note = "contracts_accept { order = id } (records only); contracts_deliver { order = id, go = true } (takes the goods and pays)"
    return out
end
-- contracts_accept { order = id }: records only
local function cmdAccept(args)
    local w = world()
    if not w then return { ok = false, error = "no settlement of yours on the map" } end
    local L = levelRec(w.level)
    local o = orderOf(L, args and args.order)
    if not o then return { ok = false, error = "no standing order " .. tostring(args and args.order) } end
    local ok, words = O.accept(w, L, o)
    return { ok = ok, said = words, order = (o.state == "accepted") and orderOut(w, o) or nil }
end
-- contracts_deliver { order = id, go = true }: the whole order, by hand. Without go it says what it would take and pay.
local function cmdDeliver(args)
    args = type(args) == "table" and args or {}
    local w = world()
    if not w then return { ok = false, error = "no settlement of yours on the map" } end
    local L = levelRec(w.level)
    local o = orderOf(L, args.order)
    if not o then return { ok = false, error = "no standing order " .. tostring(args.order) } end
    if o.state ~= "accepted" then return { ok = false, error = "order " .. o.id .. " is " .. tostring(o.state) .. ": accept it first" } end
    local short = O.short(w, o)
    if args.go ~= true then
        return { ok = true, would = "region:consumeGood for " .. O.goodsWords(w, o, true) .. ", then region:addRegionalWealth(" .. o.reward .. "); each read back"
            .. (#short > 0 and ". AS THE STORES STAND IT WOULD BE REFUSED: " .. O.shortWords(short) or ""), note = "add go = true to do it" }
    end
    local wealth = wealthOf(w)
    local ok, words = O.deliver(w, L, o, "hand")
    return { ok = ok, said = words, regionalWealthBefore = wealth, regionalWealthAfter = wealthOf(w), order = orderOut(w, o) }
end

-- ---------------------------------------------------------------- the steps for the watched tests
-- One new kind of thing a step. Without go = true a step touches nothing and says what it would do. A write step
-- puts one line in the log before its call and gives back plain numbers of what it did and saw. Nothing is armed.
local STEPS = {
    { "look_goods", "READS ONLY. What your region made in the last 30 days (getGoodsProducedOver on each finished building of yours there), and for each good: what the stores hold, what of that is free, the game's price, and whether an order could ask for it. Proves: goods." },
    { "look_lords", "READS ONLY. The towns that could send an order: every region another lord holds, with its lord, people, distance and his friendship; and who would send one today. Proves part of: offers." },
    { "offer_once", "RECORDS ONLY. One small test order in the records: { item = 17, amount = 2, go = true } (no item: the good the last look_goods found most of; amount 1 to 5; days = 3 by default). Nothing in the game is touched. Proves: offers (with contracts_orders and contracts_accept)." },
    { "offer_undo", "RECORDS ONLY. Takes every test order out of the records again: { go = true }." },
    { "take_once", "ONE WRITE: region:consumeGood(item, amount, store, false, true, false) once, the stock read before and after: { item = 17, amount = 1, go = true } (amount 1 to 5; refused when the free stock does not cover it). Proves part of: deliver." },
    { "take_undo", "ONE WRITE: puts back what take_once took (store:addToInventory, the traders' proven call), the stock read back: { go = true }." },
    { "pay_once", "ONE WRITE: region:addRegionalWealth(amount) once, regional wealth read before and after: { amount = 1, go = true } (1 to 50). Proves part of: deliver." },
    { "pay_undo", "ONE WRITE: region:addRegionalWealth(-amount) for what pay_once paid, read back: { go = true }." },
    { "panel_look", "READS ONLY. The building panels (Inventory_C): which is open, whether it shows your trading post, its picture overlay and how many children that has, the lettering that would be copied, and the lines that would stand there: { go = true }. Open the trading post's panel first." },
    { "panel_once", "WIDGETS, ONCE: puts the block of lines on the open trading post's panel (engine widgets into the panel's WidgetTree, one menuButton_C a line, AddChild on panelImage_overlay). Nothing reads a click yet: { go = true }. Look at it: where it stands, how it reads. Proves part of: panel." },
    { "panel_undo", "Takes our block off the panel again (RemoveFromParent on our own widgets): { go = true }." },
    { "panel_try", "A WATCHED RUN of the panel part before it is marked proven: { on = true, go = true } lets the lines stand and their buttons be clicked until the game is closed or { on = false, go = true }. A click on Accept writes records; a click on Deliver takes the goods and pays (the player's own act at that moment). The day clock stays off: no order comes, lapses or is collected by itself." },
}
local function record(step, w, ok, result)
    S.steps[step] = { day = w and w.day, ok = ok, result = type(result) == "table" and "see the answer" or result }
    Bridge.log("contracts step " .. step .. " done: " .. tostring(ok) .. (type(result) == "table" and "" or (" " .. tostring(result))))
    return { ok = ok, step = step, result = result }
end
local T = {}
function T.look_goods(w, args)
    if args.go ~= true then
        return { ok = true, would = "for every finished building of yours in " .. regionName(w.region) .. ": ProductionTrackerComponent:getGoodsProducedOver(" .. MADE_DAYS .. "); then for each good made: region:getStockOfGood twice (all, and without reserved goods), region:getPriceOfGood, and its row in the item table. Reads only", note = "add go = true to read" }
    end
    Bridge.log("contracts step look_goods: getGoodsProducedOver(" .. MADE_DAYS .. ") on the player's finished buildings in the main region")
    local made, seen, asked = G.made(w, MADE_DAYS)
    local floor = n0(cfg().MADE_MIN)
    local cands, left = G.candidates(w, made, floor)
    local rows, best = {}, nil
    for _, c in ipairs(cands) do
        rows[#rows + 1] = { good = c.item, name = G.name(c.item), madeIn30Days = c.made, inStore = math.floor(stockOf(w, c.item, false)), free = math.floor(stockOf(w, c.item, true)),
            priceEach = c.price, keptIn = c.storage == 2 and "granary" or "storehouse", couldBeOrdered = true }
        if not best or c.made * c.price > best.made * best.price then best = c end
    end
    for _, c in ipairs(left) do
        rows[#rows + 1] = { good = c.item, name = G.name(c.item), madeIn30Days = c.made, inStore = math.floor(stockOf(w, c.item, false)), free = math.floor(stockOf(w, c.item, true)),
            priceEach = priceOf(w, c.item), couldBeOrdered = false, why = c.why }
    end
    S.lastGoods = { day = w.day, best = best and best.item or nil, count = #cands }
    local sample = nil
    local C = cfg()
    local drawn = R.draw(cands, { seed = w.level .. ":" .. w.day, share = C.ORDER_SHARE, premium = C.PREMIUM, days = C.DEADLINE_DAYS, maxAmount = C.MAX_AMOUNT, friend = 0 })
    if drawn then
        sample = { days = drawn.days, reward = drawn.reward, worthAtTheGamesPrice = drawn.base, goods = {} }
        for _, g in ipairs(drawn.goods) do sample.goods[#sample.goods + 1] = g.amt .. " " .. G.name(g.item) .. " at " .. g.price end
    end
    return record("look_goods", w, true, { region = regionName(w.region), day = w.day, buildingsOfYours = seen, buildingsWithARecord = asked, goodsMade = #rows, couldBeOrdered = #cands,
        goods = rows, anOrderDrawnTodayWouldBe = sample or "none: the region makes too little", note = "reads only; nothing was written, not even a record" })
end
function T.look_lords(w, args)
    if args.go ~= true then
        return { ok = true, would = "for every region of the map that another lord holds: its name, its lord's name (lordsName), its people, its place, and your pawn's getRelationsWith(that lord). Reads only", note = "add go = true to read" }
    end
    Bridge.log("contracts step look_lords: the regions other lords hold, and getRelationsWith for each lord")
    local L = levelRec(w.level, true)
    local towns = H.towns(w)
    local rows = {}
    for _, e in ipairs(towns) do
        rows[#rows + 1] = { town = e.name, lord = e.lord, people = e.people, km = math.floor(e.km * 10 + 0.5) / 10, friendship = e.friend,
            soreUntilDay = n0(L.sore[e.name]) > w.day and L.sore[e.name] or nil, wouldOrder = n0(e.people) > 0 and n0(L.sore[e.name]) <= w.day and e.friend >= n0(cfg().FRIEND_MIN),
            whyNot = n0(e.people) <= 0 and "nobody lives there" or nil }
    end
    local who = H.pick(towns, L, w.day, w.level .. ":" .. w.day)
    return record("look_lords", w, true, { towns = rows, anOrderTodayWouldComeFrom = H.who({ house = who.house, lord = who.lord, from = who.name }),
        goodNameKeptBy = (API.has and API.has("lords.goodName")) and "Lords and letters (the service lords.goodName answers)" or "nobody (Lords and letters is off): a kept or broken order changes no name" })
end
function T.offer_once(w, args)
    local item = args.item ~= nil and math.floor(n0(args.item)) or (S.lastGoods and S.lastGoods.best)
    if not item then return { ok = false, error = "name a good: { item = 17, amount = 2 }, or run look_goods first (the good it finds most of is used)" } end
    local amount = math.floor(clamp(n0(args.amount == nil and 2 or args.amount), 1, 5))
    local days = math.floor(clamp(n0(args.days == nil and 3 or args.days), 1, 30))
    local why = G.unfit(w, item)
    if why then return { ok = false, error = "good " .. item .. " (" .. G.name(item) .. ") cannot stand in an order: " .. why } end
    local price = priceOf(w, item)
    local base = amount * price
    local reward = math.max(1, round(base * (1 + clamp(n0(cfg().PREMIUM), 0, 1))))
    if args.go ~= true then
        return { ok = true, would = "write ONE test order into the records: " .. amount .. " " .. G.name(item) .. " within " .. days .. " days for " .. reward .. " regional wealth (the game's price " .. price .. " each). Records only", note = "add go = true to do it" }
    end
    local L = levelRec(w.level)
    local open, accepted = standing(L)
    if open + accepted >= MAX_STANDING then return { ok = false, error = MAX_STANDING .. " orders stand already" } end
    local who = H.pick(H.towns(w), L, w.day, w.level .. ":" .. w.day .. ":test")
    local o = O.add(L, w, who, { goods = { { item = item, amt = amount, price = price, storage = G.info(item, w.day).storage } }, days = days, base = base,
        premium = clamp(n0(cfg().PREMIUM), 0, 1), reward = reward }, true)
    logLine(L, w.day, "TEST order " .. o.id .. ": " .. H.who(o) .. " asks for " .. O.goodsWords(nil, o) .. " within " .. o.days .. " days, for " .. o.reward .. " regional wealth")
    save()
    return record("offer_once", w, true, { order = orderOut(w, o), next = "contracts_orders shows it; contracts_accept { order = " .. o.id .. " } accepts it (records only); offer_undo takes it away" })
end
function T.offer_undo(w, args)
    local L = levelRec(w.level, true)
    local n = 0
    for _, o in ipairs(L.orders) do if o.test then n = n + 1 end end
    if args.go ~= true then return { ok = true, would = "take " .. n .. " test order(s) out of the records", note = "add go = true to do it" } end
    L = levelRec(w.level)
    for i = #L.orders, 1, -1 do if L.orders[i].test then table.remove(L.orders, i) end end
    save()
    return record("offer_undo", w, true, n .. " test order(s) taken out of the records")
end
function T.take_once(w, args)
    local item = math.floor(n0(args.item))
    local amount = math.floor(n0(args.amount == nil and 1 or args.amount))
    if item < 1 then return { ok = false, error = "name the good: { item = 17, amount = 1 }" } end
    if amount < 1 or amount > 5 then return { ok = false, error = "amount: a whole number from 1 to 5" } end
    local why = G.unfit(w, item)
    if why then return { ok = false, error = "good " .. item .. ": " .. why .. "; nothing was called" } end
    if S.take then return { ok = false, error = "a take test is still on (" .. S.take.amount .. " of good " .. S.take.item .. "): take_undo first" } end
    local free, all = math.floor(stockOf(w, item, true)), math.floor(stockOf(w, item, false))
    if free < amount then return { ok = false, error = "the free stock of " .. G.name(item) .. " is " .. free .. " (" .. all .. " with reserved goods): it does not cover " .. amount .. "; nothing was called" } end
    local B = scan(w)
    local storage = G.info(item, w.day).storage
    local store = storeFor(B, storage)
    if not store then return { ok = false, error = "no finished " .. (storage == 2 and "granary" or "storehouse") .. " in " .. regionName(w.region) .. "; nothing was called" } end
    if args.go ~= true then
        return { ok = true, would = "call region:consumeGood(" .. item .. ", " .. amount .. ", the " .. (storage == 2 and "granary" or "storehouse") .. ", false, true, false) once on " .. regionName(w.region)
            .. " (" .. G.name(item) .. ": " .. all .. " in store, " .. free .. " free) and read the stock back. take_undo puts the goods back", note = "add go = true to do it" }
    end
    local taken = M.take(w, item, amount, store, "the step take_once")
    local after = math.floor(stockOf(w, item, false))
    if taken > 0 then S.take = { item = item, amount = taken, storage = storage, day = w.day } end
    return record("take_once", w, taken == amount, { good = item, name = G.name(item), asked = amount, taken = taken, inStoreBefore = all, inStoreAfter = after,
        note = taken == amount and "as asked. take_undo puts it back" or "NOT as asked: PROVEN.deliver stays false" })
end
function T.take_undo(w, args)
    local t = S.take
    if not t then return { ok = false, error = "no take test is on" } end
    if args.go ~= true then return { ok = true, would = "call addToInventory({ Type = " .. t.item .. ", amt = " .. t.amount .. " }) on your " .. (t.storage == 2 and "granary" or "storehouse") .. " and read the stock back", note = "add go = true to do it" } end
    local B = scan(w)
    local store = storeFor(B, t.storage)
    if not isA(store, classOf("/Script/ManorLords.SMBuildingMaster")) then return { ok = false, error = "no finished store of that kind: nothing was called" } end
    local before = math.floor(stockOf(w, t.item, false))
    Bridge.log("contracts step take_undo: addToInventory({ Type = " .. t.item .. ", amt = " .. t.amount .. " }) (in store " .. before .. ")")
    local ok, e = pcall(function() store:addToInventory({ Type = t.item, amt = t.amount }) end)
    local after = math.floor(stockOf(w, t.item, false))
    local back = after - before == t.amount
    if back then S.take = nil end
    return record("take_undo", w, ok and back, { good = t.item, putBack = t.amount, inStoreBefore = before, inStoreAfter = after, error = (not ok) and tostring(e) or nil })
end
function T.pay_once(w, args)
    local amount = math.floor(n0(args.amount == nil and 1 or args.amount))
    if amount < 1 or amount > 50 then return { ok = false, error = "amount: a whole number from 1 to 50" } end
    if S.pay then return { ok = false, error = "a pay test is still on (" .. S.pay.amount .. "): pay_undo first" } end
    local have = wealthOf(w)
    if args.go ~= true then
        return { ok = true, would = "call region:addRegionalWealth(" .. amount .. ") once on " .. regionName(w.region) .. " (regional wealth " .. have .. " -> " .. (have + amount) .. ") and read it back. pay_undo takes it off again", note = "add go = true to do it" }
    end
    local moved = M.wealth(w, amount, "the step pay_once")
    local now = wealthOf(w)
    if moved > 0 then S.pay = { amount = moved, day = w.day } end
    return record("pay_once", w, moved == amount, { asked = amount, moved = moved, regionalWealthBefore = have, regionalWealthAfter = now,
        note = moved == amount and "as asked; the top bar should show it at once. pay_undo takes it off" or "NOT as asked: PROVEN.deliver stays false" })
end
function T.pay_undo(w, args)
    local t = S.pay
    if not t then return { ok = false, error = "no pay test is on" } end
    local have = wealthOf(w)
    if args.go ~= true then return { ok = true, would = "call region:addRegionalWealth(" .. (-t.amount) .. ") once (regional wealth " .. have .. " -> " .. math.max(0, have - t.amount) .. ") and read it back", note = "add go = true to do it" } end
    local moved = M.wealth(w, -t.amount, "the step pay_undo")
    if moved == -t.amount then S.pay = nil end
    return record("pay_undo", w, moved == -t.amount, { asked = -t.amount, moved = moved, regionalWealthBefore = have, regionalWealthAfter = wealthOf(w) })
end
function T.panel_look(w, args)
    if args.go ~= true then
        return { ok = true, would = "read, of every building panel (Inventory_C): is it visible, the type and owner of its building, the class of panelImage_overlay and the number of its children, the class of its regionName text and that text's font size; and say which lines would stand on your trading post's panel. Reads only",
            note = "open the trading post's panel, then add go = true" }
    end
    Bridge.log("contracts step panel_look: reads of the building panels")
    local rows, found = {}, false
    for _, inv in ipairs(P.panels()) do
        local row = { panel = pathOf(inv) }
        pcall(function() row.visible = inv:IsVisible() == true end)
        pcall(function()
            local b = inv.building
            if not valid(b) then row.building = "none"; return end
            row.buildingType = math.floor(n0(b.Data.bType))
        end)
        local b = P.postOf(inv)
        row.showsATradingPost = b ~= nil
        row.yoursInTheMainRegion = b ~= nil and P.mine(b, w)
        pcall(function()
            local ov = inv.panelImage_overlay
            row.overlay = valid(ov) and kindOf(ov) or "none"
            if valid(ov) and kindOf(ov) == "Overlay" then row.overlayChildren = ov:GetChildrenCount() end
        end)
        pcall(function()
            local src = inv.regionName
            row.lettering = valid(src) and kindOf(src) or "none"
            if valid(src) then row.letteringSize = tonumber(src.Font.Size) end
        end)
        pcall(function() row.widgetTree = valid(inv.WidgetTree) end)
        row.ourBlock = P.block(inv) ~= nil
        if row.yoursInTheMainRegion then found = true end
        rows[#rows + 1] = row
    end
    local lines = {}
    for _, l in ipairs(P.lines(w, levelRec(w.level, true), os.clock())) do lines[#lines + 1] = l.words .. (l.act and ("  [" .. l.act .. "]") or "") end
    return record("panel_look", w, found, { panels = rows, linesThatWouldStand = lines, buttonClass = classOf(P.BUTTON) ~= nil, widgetLibrary = classOf(P.LIB) ~= nil,
        note = found and "your trading post's panel is open: panel_once may be tried" or "no open panel shows your trading post: open it and look again" })
end
function T.panel_once(w, args)
    local target = nil
    for _, inv in ipairs(P.panels()) do
        local b = P.postOf(inv)
        if b and P.mine(b, w) then target = inv end
    end
    if not target then return { ok = false, error = "no open panel shows your trading post in " .. regionName(w.region) .. ": open it first" } end
    local lines = P.lines(w, levelRec(w.level, true), os.clock())
    if #lines == 0 then return { ok = false, error = "no order stands: offer_once first, so that there is a line to show" } end
    if args.go ~= true then
        return { ok = true, would = "put a block of " .. #lines .. " line(s) on " .. tostring(pathOf(target)) .. ": a VerticalBox added to panelImage_overlay (centred, at the foot), each line a wrapping text of " .. P.WORDS_W
            .. " wide in the region name's lettering and one menuButton_C. Nothing reads a click. panel_undo takes it off", note = "add go = true to do it" }
    end
    Bridge.log("contracts step panel_once: a block of " .. #lines .. " line(s) on " .. tostring(pathOf(target)) .. " (StaticConstructObject, WidgetBlueprintLibrary:Create, AddChild on panelImage_overlay)")
    S.panel.error = nil
    local active = P.dress(target, lines)
    local blk = P.block(target)
    local out = { panel = pathOf(target), blockMade = blk ~= nil, lines = #lines, buttons = #active, error = S.panel.error }
    pcall(function() if blk then out.blockChildren = blk:GetChildrenCount() end end)
    pcall(function() out.overlayChildren = target.panelImage_overlay:GetChildrenCount() end)
    out.note = "look at the panel: where the block stands, whether the words read quietly, whether the button is small. Nothing happens on a click. panel_undo takes it off"
    return record("panel_once", w, blk ~= nil and S.panel.error == nil, out)
end
function T.panel_undo(w, args)
    local n = 0
    for _ in pairs(S.panel.blocks or {}) do n = n + 1 end
    if args.go ~= true then return { ok = true, would = "RemoveFromParent on " .. n .. " block(s) of ours", note = "add go = true to do it" } end
    Bridge.log("contracts step panel_undo: RemoveFromParent on " .. n .. " block(s) of ours")
    local took = P.sweep()
    return record("panel_undo", w, true, took .. " block(s) taken off")
end
function T.panel_try(w, args)
    local now = S.tryPanel == true
    if args.go ~= true then
        return { ok = true, tryPanel = now, would = "set the watched run of the panel " .. (args.on == true and "ON" or "off") .. " (it is " .. (now and "on" or "off") .. "). On: the lines stand on your trading post's panel and a click on Accept or Deliver acts, until the game is closed. The day clock stays off",
            note = "add go = true to do it" }
    end
    S.tryPanel = (args.on == true) or nil
    Bridge.log("contracts step panel_try: the watched run of the panel is " .. (S.tryPanel and "on (until the game is closed)" or "off"))
    local hooked = P.hook(P.on())
    if not P.on() then P.sweep() end
    return record("panel_try", w, true, { tryPanel = S.tryPanel == true, frameService = hooked and "asked for" or "not there (Domesday.onFrame): the panel cannot run",
        note = S.tryPanel and "open your trading post's panel: the lines come within half a second" or "off: our blocks were taken off" })
end
local function cmdStep(args)
    args = type(args) == "table" and args or {}
    local step = args.step
    if step == nil or step == "list" then
        local list = {}
        for i, s in ipairs(STEPS) do list[#list + 1] = i .. ". " .. s[1] .. ": " .. s[2] .. (S.steps[s[1]] and (" [tried: " .. tostring(S.steps[s[1]].ok) .. "]") or "") end
        return { ok = true, steps = list, proven = { goods = PROVEN.goods, offers = PROVEN.offers, deliver = PROVEN.deliver, panel = PROVEN.panel },
            note = "one step per request, in this order; without go = true a step only says what it would do" }
    end
    local fn = T[tostring(step)]
    if not fn then return { ok = false, error = "no step " .. tostring(step) } end
    local w = world()
    if not w then return { ok = false, error = "no settlement of yours on the map" } end
    local ok, r = pcall(fn, w, args)
    if ok then return r end
    fail("step " .. tostring(step), r)
    return { ok = false, error = tostring(r) }
end

-- ---------------------------------------------------------------- the plugin
return {
    name = "contracts",
    title = "Supply orders",
    version = "0.1.0",
    api = "1",
    about = "Towns of the other lords order goods your village makes: accept an order on the trading post's panel, deliver by its day and be paid in regional wealth.",
    author = "Domesday",

    enums = ENUMS,

    -- Every row stays out of the game (hide) until every part is proven in play: a switch that does nothing is not
    -- shown to the player. The editor shows them all.
    settings = {
        ENABLED = { type = "bool", default = true, hide = not ready(), text = "Towns of the other lords order goods from you" },

        OFFER_EVERY_DAYS = { type = "number", default = 45, min = 15, max = 180, step = 5, unit = "days", group = "How often orders come", order = 1, hide = not ready(),
            label = "Days between two orders", text = "About this many game days pass between two orders (each gap varies by a quarter either way)." },
        MAX_OPEN = { type = "number", default = 3, min = 1, max = 3, step = 1, group = "How often orders come", order = 2, hide = not ready(),
            label = "Most orders standing at a time", text = "Accepted or not. No new order comes while this many stand." },
        MIN_PEOPLE = { type = "number", default = 20, min = 0, max = 200, step = 5, group = "How often orders come", order = 3, hide = not ready(),
            text = "No orders come to a village smaller than this" },

        PREMIUM = { type = "number", default = 0.15, min = 0, max = 0.5, scale = 100, unit = "%", step = 5, group = "What an order is", order = 4, hide = not ready(),
            label = "Reward above the market price", text = "An order pays the game's own price of its goods and this much more. A lord who is your friend pays a little more still." },
        ORDER_SHARE = { type = "number", default = 0.35, min = 0.1, max = 1, scale = 100, unit = "%", step = 5, group = "What an order is", order = 5, hide = not ready(),
            label = "Share of what you make that an order asks for", text = "Of each good, counted over the order's days. 100%: everything your village makes of it in that time." },
        DEADLINE_DAYS = { type = "number", default = 30, min = 15, max = 90, step = 5, unit = "days", group = "What an order is", order = 6, hide = not ready(),
            label = "Days to deliver", text = "About this many days from the day you accept (each order varies by a third either way)." },
        MAX_AMOUNT = { type = "number", default = 120, min = 10, max = 500, step = 10, group = "What an order is", order = 7, hide = not ready(),
            label = "Most of one good in an order", text = "An order never asks for more than this of one good." },

        COLLECT_AT_DEADLINE = { type = "bool", default = true, group = "Delivery", order = 8, hide = not ready(),
            label = "Collected by itself on the last day", text = "On an order's last day the goods are taken and paid for by themselves if your stores hold all of them. Off: only the Deliver button delivers." },
        FORFEIT = { type = "number", default = 0.1, min = 0, max = 0.5, scale = 100, unit = "%", step = 5, group = "Delivery", order = 9, hide = not ready(),
            label = "Forfeit for an order not kept", text = "This share of the reward leaves your regional wealth when an accepted order is not delivered by its day." },
        NAME_LOSS = { type = "number", default = 2, min = 0, max = 10, step = 1, group = "Delivery", order = 10, hide = not ready(),
            label = "Good name lost for an order not kept", text = "Points of your good name with the lords (kept by Lords and letters). That lord also sends no order for a season." },

        PANEL_LINES = { type = "bool", default = true, group = "On the building panel", order = 11, hide = not ready(),
            label = "Orders on the trading post's panel", text = "The orders stand on the trading post's own panel, each with a small Accept or Deliver button. Off: nothing is shown and no order can be accepted." },

        OFFER_DAYS = { type = "number", default = 20, min = 5, max = 90, hide = true, text = "An order nobody accepted goes after this many days, without any harm" },
        FIRST_AFTER_DAYS = { type = "number", default = 15, min = 1, max = 120, hide = true, text = "The first order comes about this many days after the village is first played with this mod" },
        MADE_MIN = { type = "number", default = 6, min = 1, max = 100, hide = true, text = "A good the region made fewer than this many of in 30 days is not asked for" },
        SORE_DAYS = { type = "number", default = 120, min = 0, max = 720, hide = true, text = "A lord whose order was not kept sends no order for this many days" },
        FRIEND_MIN = { type = "number", default = -30, min = -100, max = 100, hide = true, text = "A lord whose friendship is below this sends no order" },
        NAME_GAIN = { type = "number", default = 1, min = 0, max = 5, hide = true, text = "Points of your good name gained for an order kept" },
    },

    start = function(api)
        API = api
        S.misses, S.lastMiss = nil, nil
        api.onDay(onDay)
        api.command("status", cmdStatus)
        api.command("orders", cmdOrders)
        api.command("accept", cmdAccept)
        api.command("deliver", cmdDeliver)
        api.command("step", cmdStep)
        -- the frame service only while the panel part may run: proven and switched on, or the watched run
        if P.on() then P.hook(true) end
    end,

    -- switched off, a setting changed or the file changed: our blocks leave the panels and the frame service is let
    -- go. Goods and money are never held: every delivery is settled when it is made, and the orders stay with the save.
    stop = function(api)
        pcall(function() if S.panel.dirty or next(S.panel.blocks or {}) ~= nil then P.sweep() end end)
        if S.panel.hooked then P.hook(false) end
        if API == api then API = nil end
    end,

    -- a save was loaded and api.store holds its data now: forget what was read from the other game (no game calls)
    reloaded = function(api)
        S.items, S.names, S.lastGoods, S.take, S.pay = nil, nil, nil, nil, nil
        S.panel.flash, S.panel.active, S.panel.pressed, S.panel.lookAt = nil, {}, nil, nil
    end,
}
