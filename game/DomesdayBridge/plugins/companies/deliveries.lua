-- deliveries.lua: what is traded at a company's camp is carried by the village's own people (the user, 2026-12-05:
-- "someone should physically have to go to their camp and cart back the supplies gained ... instead of it just being
-- added to our stores"). Part of the companies feature: plugin.lua loads it (and loads it again whenever this file
-- changes), as it does camp.lua. Design, proofs and the test ladder: research\company_deliveries.md.
--
-- With the setting CART_DELIVERIES on, a deal at the camp makes a delivery instead of instant stock:
--   buy:  the purse pays at once (as before); carriers walk to the camp, take the goods, and carry them to a
--         storehouse or granary, where they are added when they arrive.
--   sell: carriers walk to the store that holds the goods and take them there (they leave the stores at that
--         moment, not before), then carry them to the camp. The regional wealth is paid at the pick-up, in
--         proportion to what was really taken (a purse, not a load).
--   swap: both: your goods leave the store at the pick-up, theirs go into a store at the drop, in proportion.
-- The game moves goods the same way (read live 2026-12-05): a storehouse hand on MovingItemBetweenBuilding (22) walks
-- from the store to the source, picks up (PickupGoods, 4), and carries the load back, by hand or with a handcart.
-- The camp is not a building, so the legs are GoToLocation walks and the mod does the pick-up and the drop.
--
-- Calls (all proven in this game before): unit:setTask(GoToLocation 17) (events' walk to the woods 2026-12-01,
-- weather's shelter); reads of Tasks, realPos, Inventory, locomotionStance, DisplayName, workerFamilyID, a family's
-- assignedTo and familyMembers (villager card, events, weather); region:consumeGood and building:addToInventory (the
-- camp's deals); K2_GetActorLocation; the buildingStats table. NEVER RUN, kept off by settings until their steps pass:
-- unit:equipResource (CART_LOOK), unit:equip(218 Handcart) (CART_HANDCART), unit:unequip (both).
--
-- Records: L.deliveries in companies.lua (it follows the save). Plain values only: a carrier is kept by household and
-- given name (the unit's path is a shortcut for this session only); places are numbers. No game object is kept
-- between looks. After a load the same person is looked for by household and name and sent on; whoever cannot be
-- found is replaced, or, if they carried goods, those goods arrive at once (the company log says so).
--
-- Loading this file makes no game call. Dry run (stand-ins only, touches nothing in the game):
--   local C = loadfile(Bridge.dir .. "plugins/companies/deliveries.lua")(); return Bridge.json(C.dry())

local Cart = {}

local K = {
    GOTO = 17,                  -- ETaskType::GoToLocation
    FREE = { [0] = true, [30] = true, [19] = true },   -- no task, Lazy ("Waiting"), Delaying: free to be asked
    LEAVE = {},                 -- tasks a carrier is never pulled out of (filled below): they wait, the leg's time runs on
    BAD_STANCE = { [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [10] = true, [13] = true },  -- armed, handcart, banner
    STORES = { [72] = true, [99] = true, [80] = true, [68] = true },
    GRANARY = { [80] = true, [68] = true },
    STOREHOUSE = { [72] = true, [99] = true },
    CAMP_SIDE_CM = 1000,        -- carriers meet the quartermaster this far from the camp's middle, on the village side (by the
                                -- flag at 9 m; the tents ring the fire at 5-6 m and have no collision, so nearer would walk into them)
    CAMP_NEAR_M = 10,           -- this close to the meeting point: at the camp
    STORE_NEAR_M = 8,           -- this close to the store's door side ...
    STORE_EXTRA_M = 5,          -- ... or within the store's own reach plus this: at the store
    STORE_OUT_CM = 150,         -- the door side: this far out of the store's reach, towards where the carrier comes from
    TOOK_NEAR = 2.5,            -- the game took the carrier to other work within this many times the nearness: arrived
    PROGRESS_M = 3,             -- a walker who has not come this much nearer ...
    STUCK_DAYS = 0.6,           -- ... in this many game days is sent again (about 27 s at speed 1)
    LEG_DAYS = 6,               -- one leg taking longer than this: the carrier is given up (replaced, or settled)
    WAIT_DAYS = 4,              -- a part nobody is free to carry for this long is settled at once
    MOVE_WAIT_DAYS = 4,         -- a band moving its tents: deliveries wait this long for the new site, then settle at once
    RESEND_S = 10,              -- seconds between two orders to a carrier the game has given other work
    MAX_SENDS = 8,              -- orders per leg before the carrier is given up
    MAX_STUCK = 3,              -- orders again after standing still, before the carrier is given up
    REPLACE = 2,                -- carriers given up who are replaced by another person, per delivery
    SCAN_GAP_S = 9,             -- seconds between two looks for a free person while a part waits
    HANDCART = 218,             -- DT_Items 218 Handcart: an Accessory (slot 4) with stance 10 (read 2026-12-05)
    SLOT_HANDS = 1,             -- goods are carried in the Weapon slot (EquipmentSlot 1, stance 1 "Tool": read 2026-12-05)
    SLOT_CART = 4,
}
for _, t in ipairs({ 13, 14, 24, 36, 37, 38, 39, 45, 49, 50, 54, 55 }) do K.LEAVE[t] = true end   -- eat, warm up, fight, flee, fire, equip, rally
Cart.K = K

local MONTHS = { "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December" }
local NUMW = { "One", "Two", "Three", "Four", "Five", "Six" }

-- ---------------------------------------------------------------- pure parts (plain numbers; the dry run uses them)
local function num(v) return tonumber(v) or 0 end
local function dist(ax, ay, bx, by) return math.sqrt((num(ax) - num(bx)) ^ 2 + (num(ay) - num(by)) ^ 2) / 100 end   -- metres
Cart.dist = dist

-- total split into n shares, the first ones a little larger
function Cart.split(total, n)
    total, n = math.max(0, math.floor(num(total))), math.max(1, math.floor(num(n)))
    local out, base, rest = {}, math.floor(total / n), total % n
    for i = 1, n do out[i] = base + (i <= rest and 1 or 0) end
    return out
end
-- how many people carry a deal: one per `each` goods of the bigger side, at most `most`
function Cart.count(giveQty, getQty, each, most)
    local q = math.max(num(giveQty), num(getQty))
    return math.max(1, math.min(math.max(1, math.floor(num(most))), math.ceil(q / math.max(1, num(each)))))
end
-- a point `out` cm beyond radius r of (cx, cy), towards (fx, fy)
function Cart.toward(cx, cy, fx, fy, out)
    local dx, dy = num(fx) - num(cx), num(fy) - num(cy)
    local len = math.sqrt(dx * dx + dy * dy)
    if len < 1 then dx, dy, len = 1, 0, 1 end
    return num(cx) + dx / len * out, num(cy) + dy / len * out
end
function Cart.campPoint(site, rx, ry) return Cart.toward(site.x, site.y, rx, ry, K.CAMP_SIDE_CM) end
function Cart.when(D)
    if D.month and D.dom and MONTHS[D.month] then return D.dom .. " " .. MONTHS[D.month] end
    return "day " .. tostring(D.day)
end
-- "Two" .. "Six" in the player's language (tr: Cart.line's translator), figures above that
local function count(n, tr) return NUMW[n] and tr(NUMW[n]) or tostring(n) end
-- the English as it stands, {name} filled in: what Cart.line says without a translator
local function fill(s, a) return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end)) end
-- every person carrying for a delivery now: "fam|name" -> true
function Cart.usedSet(L)
    local used = {}
    for _, D in ipairs(type(L.deliveries) == "table" and L.deliveries or {}) do
        for _, c in ipairs(type(D.carriers) == "table" and D.carriers or {}) do
            if c.name and (c.leg == "fetch" or c.leg == "out" or c.leg == "back") then used[tostring(c.fam) .. "|" .. tostring(c.name)] = true end
        end
    end
    return used
end
local function note(D, text)
    D.notes = type(D.notes) == "table" and D.notes or {}
    D.notes[#D.notes + 1] = text
    while #D.notes > 6 do table.remove(D.notes, 1) end
    D.changed = true
end

-- The dialog's line about a delivery under way: "Two of your people are bringing back 41 Cheese; they set out on 12 May."
-- tr: the plugin's translator (the English is the key, {name} filled in), given for the camp's dialog; without it (the
-- status report, the company log, the dry run) the same words in plain English. Whole sentences are the keys, so that
-- a language can order them as it needs; the English reads exactly as it did when it was put together from parts.
function Cart.line(D, itemName, tr)
    itemName = itemName or function() return "goods" end
    tr = tr or fill
    local going, waiting, legs = 0, 0, {}
    for _, c in ipairs(D.carriers or {}) do
        if c.leg == "wait" then waiting = waiting + 1
        elseif c.leg == "fetch" or c.leg == "out" or c.leg == "back" then going = going + 1; legs[c.leg] = true end
    end
    local a = { give = D.give and (D.give.qty .. " " .. itemName(D.give.item)) or tr("goods"),
        get = D.get and (D.get.qty .. " " .. itemName(D.get.item)) or tr("goods") }
    if D.month and D.dom and MONTHS[D.month] then a.when = tr("{day} {month}", { day = D.dom, month = tr(MONTHS[D.month]) })
    else a.when = tr("day {n}", { n = tostring(D.day) }) end
    if going > 0 then
        local one, s = going == 1, nil
        a.count = count(going, tr)
        if D.kind == "buy" then
            s = one and tr("One of your people is bringing back {get}; they set out on {when}.", a)
                or tr("{count} of your people are bringing back {get}; they set out on {when}.", a)
        elseif D.kind == "sell" then
            if legs.fetch and not legs.out then
                s = one and tr("One of your people is fetching {give} from your stores for the camp; they set out on {when}.", a)
                    or tr("{count} of your people are fetching {give} from your stores for the camp; they set out on {when}.", a)
            else
                s = one and tr("One of your people is carrying {give} to the camp; they set out on {when}.", a)
                    or tr("{count} of your people are carrying {give} to the camp; they set out on {when}.", a)
            end
        elseif legs.back and not legs.fetch and not legs.out then
            s = one and tr("One of your people is bringing back {get} for your {give}; they set out on {when}.", a)
                or tr("{count} of your people are bringing back {get} for your {give}; they set out on {when}.", a)
        else
            s = one and tr("One of your people is taking {give} to the camp and bringing back {get}; they set out on {when}.", a)
                or tr("{count} of your people are taking {give} to the camp and bringing back {get}; they set out on {when}.", a)
        end
        if waiting > 0 then
            s = s .. " " .. (waiting == 1 and tr("One more will go when somebody is free.")
                or tr("{count} more will go when somebody is free.", { count = count(waiting, tr) }))
        end
        return s
    end
    if waiting > 0 then
        if D.kind == "buy" then return tr("{get} wait at the camp until somebody is free to fetch them (agreed on {when}).", a) end
        return tr("{give} wait in your stores until somebody is free to carry them to the camp (agreed on {when}).", a)
    end
    return nil
end
-- Words for one carrier's part ("12 Firewood"), for notes
local function partWords(E, D, c)
    if D.give and num(c.give) > 0 then return num(c.give) .. " " .. E.itemName(D.give.item) end
    if D.get and num(c.get) > 0 then return num(c.get) .. " " .. E.itemName(D.get.item) end
    return "their part"
end

-- ---------------------------------------------------------------- the state machine (E: the plugin's helpers + E.G, the game layer)
-- A delivery D = { id, band, kind = "buy"|"swap"|"sell", label, day, month, dom,
--   give = { item, qty, taken, exchanged } | nil,  get = { item, qty, assigned, delivered } | nil,  sell = { total } | nil,
--   paid, site = { x, y, z } (the meeting point), campAt = { x, y } (the camp's middle when the point was made),
--   ref = { x, y } (the village side), carriers = { c ... }, replaced, notes, struck, finished }
-- A carrier c = { leg = "wait"|"fetch"|"out"|"back"|"done"|"lost", name, fam, key, session, give (to fetch), taken,
--   get (to bring back), hold = { item, n } (what they carry now), tx, ty, tz (target), store, sx, sy, sr (the store's
--   middle and reach), legSince, prog, progD, best (game days and metres), sends, at (seconds), since (day), look }

local function storeLegTarget(E, w, D, leg, fx, fy)
    local item = leg == "fetch" and D.give.item or D.get.item
    local list = E.G.stores(E, w, E.inGranary(item), leg == "fetch" and item or nil)
    if #list == 0 then return nil end
    -- fetch: the store holding most of it (then the nearest); back: the nearest
    table.sort(list, function(a, b)
        if leg == "fetch" and num(a.holds) ~= num(b.holds) then return num(a.holds) > num(b.holds) end
        return dist(a.x, a.y, fx, fy) < dist(b.x, b.y, fx, fy)
    end)
    local s = list[1]
    local x, y = Cart.toward(s.x, s.y, fx, fy, num(s.r) + K.STORE_OUT_CM)
    return x, y, num(s.z), s
end

local function resend(E, c, u, first)
    c.sends = num(c.sends) + 1
    c.at = E.G.clock()
    local ok = E.G.send(E, u, c.tx, c.ty, c.tz, first and (tostring(c.name) .. " " .. tostring(c.leg)) or nil)
    if ok and c.hold then E.G.lookOn(E, u, c, c.hold.item, num(c.hold.n)) end
    return ok
end
-- start a leg: choose where to (a store when the leg goes to one), then the order
local function send(E, w, D, c, u, leg, now)
    local p = E.G.read(E, u)
    if not p then return false end
    local x, y, z, s
    if leg == "out" then x, y, z = D.site.x, D.site.y, D.site.z
    else x, y, z, s = storeLegTarget(E, w, D, leg, p.x, p.y) end
    if not x then return false end
    c.leg, c.tx, c.ty, c.tz = leg, x, y, z
    if s then c.store, c.sx, c.sy, c.sr = s.path, s.x, s.y, s.r else c.sx, c.sy, c.sr = nil, nil, nil end
    c.legSince, c.prog, c.progD, c.best, c.sends, c.stuck = now, now, nil, nil, 0, nil
    D.changed = true
    return resend(E, c, u, true)
end

-- at the store: the carrier's share leaves the stores now (consumeGood; what was really taken is measured)
local function pickUp(E, w, L, D, c)
    local want = math.floor(num(c.give))
    c.give = 0
    if want <= 0 or not D.give then c.taken = num(c.taken); return 0 end
    local store = c.store and E.G.store(E, c.store) or nil
    if not store then store = E.storeFor(w, E.inGranary(D.give.item)) end
    local taken = store and E.G.take(E, w, D.give.item, want, store) or 0
    c.taken = num(c.taken) + taken
    D.give.taken = num(D.give.taken) + taken
    if D.kind == "sell" and taken > 0 and D.sell then
        -- the purse at the pick-up, in proportion to what was taken (as takeThenGive did)
        local target = math.floor(num(D.sell.total) * D.give.taken / math.max(1, num(D.give.qty)) + 0.5)
        local delta = target - num(D.paid)
        if delta > 0 then E.apply(w, L, { wealth = delta }, nil); D.paid = num(D.paid) + delta end
    end
    D.changed = true
    return taken
end
-- at the camp, a swap: what they give for what this carrier brought, counted over the whole deal so far
local function exchange(D, c)
    if c.exchanged or not (D.give and D.get) then return end
    c.exchanged = true
    D.give.exchanged = num(D.give.exchanged) + num(c.taken)
    local owed = 0
    if D.give.exchanged > 0 then
        owed = math.min(num(D.get.qty), math.max(1, math.floor(num(D.get.qty) * D.give.exchanged / math.max(1, num(D.give.qty)) + 0.0001)))
    end
    c.get = math.max(0, owed - num(D.get.assigned))
    D.get.assigned = num(D.get.assigned) + c.get
    D.changed = true
end
-- at the store: the carrier's load goes in (addToInventory); instant: without a walk (the old way)
local function dropOff(E, w, L, D, c, instant)
    local n = math.floor(num(c.get))
    c.get = 0
    if n <= 0 or not D.get then return end
    local item = D.get.item
    local store = (not instant and c.store) and E.G.store(E, c.store) or nil
    if not (store and E.G.put(E, store, item, n)) then
        local did = E.apply(w, L, { goods = { [tostring(item)] = n } }, nil)
        for _, s in ipairs(did or {}) do if tostring(s):find("no store", 1, true) then note(D, s) end end
    end
    c.brought = num(c.brought) + n
    D.get.delivered = num(D.get.delivered) + n
    D.changed = true
end
-- a carrier's part done at once, as the goods moved before deliveries (u: the person, to put the look away; may be nil)
local function settleCarrier(E, w, L, D, c, u)
    if c.leg == "done" or c.leg == "lost" then return end
    local before = c.leg
    if D.give and num(c.give) > 0 then pickUp(E, w, L, D, c) end
    if before ~= "back" then
        if D.kind == "swap" then exchange(D, c) end
        if D.kind ~= "buy" then D.handed = num(D.handed) + num(c.taken) end
    end
    if D.get and num(c.get) > 0 then dropOff(E, w, L, D, c, true) end
    if u then E.G.lookOff(E, u, c) end
    c.hold, c.leg, c.settled = nil, "done", true
    D.changed = true
end

local assignWaiting
-- a carrier given up: dead, gone after a load, stuck, or kept from it too long. Empty-handed: somebody else takes
-- the same part (up to K.REPLACE per delivery). Carrying goods: those arrive at once.
local function lost(E, w, L, D, c, now, why, u)
    if u then E.G.lookOff(E, u, c) end
    D.trouble = num(D.trouble) + 1
    local who = tostring(c.name or "A carrier")
    if not c.hold and num(D.replaced) < K.REPLACE then
        local nc = { leg = "wait", since = w.day, give = num(c.give) > 0 and c.give or nil, get = (D.kind == "buy" and num(c.get) > 0) and c.get or nil }
        c.give, c.get, c.leg, c.why = 0, 0, "lost", why
        D.replaced = num(D.replaced) + 1
        D.carriers[#D.carriers + 1] = nc
        note(D, who .. " " .. why .. "; somebody else went instead")
        assignWaiting(E, w, L, D, { nc }, now, true)
        return
    end
    note(D, who .. " " .. why .. (c.hold and ("; the " .. num(c.hold.n) .. " " .. E.itemName(c.hold.item) .. " they carried arrived at once") or "; their part was settled at once"))
    settleCarrier(E, w, L, D, c, nil)
    c.leg, c.why = "lost", why
end

-- arrived where the leg went
local function arrive(E, w, L, D, c, u, now)
    local leg = c.leg
    if leg == "fetch" then
        pickUp(E, w, L, D, c)
        if num(c.taken) <= 0 then
            E.G.lookOff(E, u, c)
            c.leg = "done"
            note(D, tostring(c.name) .. " found none of the " .. E.itemName(D.give.item) .. " left in the stores")
            return
        end
        c.hold = { item = D.give.item, n = num(c.taken) }
        if not send(E, w, D, c, u, "out", now) then lost(E, w, L, D, c, now, "could not set off for the camp", u) end
    elseif leg == "out" then
        E.G.lookOff(E, u, c)
        if D.kind == "sell" then
            D.handed = num(D.handed) + num(c.taken)
            c.hold, c.leg = nil, "done"
            D.changed = true
            return
        end
        if D.kind == "swap" then exchange(D, c); D.handed = num(D.handed) + num(c.taken) end
        if num(c.get) <= 0 then c.hold, c.leg = nil, "done"; D.changed = true; return end
        c.hold = { item = D.get.item, n = num(c.get) }
        if not send(E, w, D, c, u, "back", now) then
            -- no store of the right kind any more: the goods come in the old way (apply's own fallback)
            note(D, "there was no " .. (E.inGranary(D.get.item) and "granary" or "storehouse") .. " to carry the " .. E.itemName(D.get.item) .. " to")
            settleCarrier(E, w, L, D, c, u)
        end
    elseif leg == "back" then
        E.G.lookOff(E, u, c)
        dropOff(E, w, L, D, c, false)
        c.hold, c.leg = nil, "done"
    end
end

local function stepCarrier(E, w, L, D, c, now)
    local u = E.G.unit(E, w, c)
    if not u then return lost(E, w, L, D, c, now, "could not be found (dead, or gone)") end
    local p = E.G.read(E, u)
    if not p then return lost(E, w, L, D, c, now, "could not be read", u) end
    if c.redo then c.redo = nil; if not send(E, w, D, c, u, c.leg, now) then return lost(E, w, L, D, c, now, "could not be sent on", u) end return end
    local near = c.leg == "out" and K.CAMP_NEAR_M or K.STORE_NEAR_M
    local d = dist(p.x, p.y, c.tx, c.ty)
    local arrived = d <= near
    if not arrived and c.sx then arrived = dist(p.x, p.y, c.sx, c.sy) <= num(c.sr) / 100 + K.STORE_EXTRA_M end
    if c.best == nil or d < c.best then c.best = d end
    local ours = p.task == K.GOTO and p.gx ~= nil and dist(p.gx, p.gy, c.tx, c.ty) < 1.5
    -- the game gave them other work right at the place (it may, the moment a walk ends): arrived
    if not arrived and not ours and c.best <= near * K.TOOK_NEAR then arrived = true end
    if arrived then return arrive(E, w, L, D, c, u, now) end
    if now - num(c.legSince or now) > K.LEG_DAYS then return lost(E, w, L, D, c, now, "took too long on the way", u) end
    if ours then
        if c.progD == nil or d < c.progD - K.PROGRESS_M then c.progD, c.prog = d, now
        elseif now - num(c.prog or now) > K.STUCK_DAYS then
            if num(c.sends) >= K.MAX_SENDS or num(c.stuck) >= K.MAX_STUCK then return lost(E, w, L, D, c, now, "was stuck on the way", u) end
            c.progD, c.prog, c.stuck = d, now, num(c.stuck) + 1
            resend(E, c, u, false)
        end
        return
    end
    if K.LEAVE[p.task] then c.busy = p.task; return end       -- fleeing, eating, a fire ...: not pulled out; the leg's time runs on
    if E.G.clock() - num(c.at) < K.RESEND_S then return end
    if num(c.sends) >= K.MAX_SENDS then return lost(E, w, L, D, c, now, "kept being called away to other work", u) end
    c.retasked = num(c.retasked) + 1
    c.progD, c.prog = d, now
    resend(E, c, u, false)
end

-- people for the parts nobody carries yet (fresh: look now, else at most every K.SCAN_GAP_S seconds)
assignWaiting = function(E, w, L, D, list, now, fresh)
    local clock = E.G.clock()
    if fresh or clock - num(D.scanAt or -1e9) >= K.SCAN_GAP_S then
        D.scanAt = clock
        local buyFirst = D.kind == "buy"
        local rx, ry = (buyFirst and D.site or D.ref).x, (buyFirst and D.site or D.ref).y
        local cands = E.G.candidates(E, w, L, rx, ry)
        local i = 1
        for _, c in ipairs(list) do
            if c.leg == "wait" then
                while i <= #cands do
                    local k = cands[i]; i = i + 1
                    c.name, c.fam, c.key, c.session, c.storeFolk = k.name, k.fam, k.key, E.G.session(E), k.store == true
                    local leg = (D.give and num(c.give) > 0) and "fetch" or "out"
                    if send(E, w, D, c, k.obj, leg, now) then D.changed = true; break end
                    c.name, c.fam, c.key, c.session, c.storeFolk, c.leg = nil, nil, nil, nil, nil, "wait"
                end
            end
        end
    end
    for _, c in ipairs(list) do
        if c.leg == "wait" and w.day >= num(c.since or w.day) + K.WAIT_DAYS then
            note(D, "nobody was free to carry " .. partWords(E, D, c) .. "; it was settled at once")
            settleCarrier(E, w, L, D, c, nil)
        end
    end
end

-- the camp still standing? moved? (a struck camp: whatever has not reached it yet is settled at once)
local function campCheck(E, w, L, D)
    local cp = type(L.camp) == "table" and L.camp[D.band] or nil
    local site = nil
    if not D.testStrike and type(cp) == "table" and cp.welcomed and not cp.barred and not cp.hired and type(cp.site) == "table" and tonumber(cp.site.x) then site = cp.site end
    -- moving, not leaving: the band is still here (welcomed, not barred or hired) but its site was cleared to be
    -- chosen again (camp.lua: something was built too close, or a pick that failed waits to be tried again). Wait for
    -- the new site (campAt below then re-routes the carriers); only after MOVE_WAIT_DAYS is it settled at once.
    local moving = not site and not D.testStrike and type(cp) == "table" and cp.welcomed and not cp.barred and not cp.hired
    if moving and not D.struck then
        if not D.movingSince then D.movingSince, D.changed = w.day, true end
        if w.day - num(D.movingSince) < K.MOVE_WAIT_DAYS then return end
    end
    if site and D.movingSince then D.movingSince, D.changed = nil, true end
    if not site then
        if D.struck then return end
        D.struck, D.changed = true, true
        local n = 0
        for _, c in ipairs(D.carriers) do
            if c.leg == "wait" or c.leg == "fetch" or c.leg == "out" then
                local u = (c.leg ~= "wait" and c.name) and E.G.unit(E, w, c) or nil
                settleCarrier(E, w, L, D, c, u)
                n = n + 1
            end
        end
        if n > 0 then
            note(D, moving and (E.cap(E.bandTitle(D.band)) .. " moved their tents and had not settled again " .. K.MOVE_WAIT_DAYS .. " days later; what was agreed was settled at once")
                or (E.cap(E.bandTitle(D.band)) .. " struck camp before your people reached it; what was agreed was settled at once"))
        end
        return
    end
    if not D.campAt or math.abs(num(site.x) - num(D.campAt.x)) > 1 or math.abs(num(site.y) - num(D.campAt.y)) > 1 then
        D.campAt = { x = num(site.x), y = num(site.y) }
        local px, py = Cart.campPoint(site, D.ref.x, D.ref.y)
        D.site = { x = math.floor(px), y = math.floor(py), z = math.floor(num(site.z)) }
        for _, c in ipairs(D.carriers) do if c.leg == "out" then c.redo = true end end
        D.changed = true
    end
end

local function finish(E, w, L, D)
    D.finished, D.changed = true, true
    local bits = {}
    if D.give then
        if num(D.give.taken) > 0 then bits[#bits + 1] = "-" .. num(D.give.taken) .. " " .. E.itemName(D.give.item) .. " carried to the camp"
        else bits[#bits + 1] = "none of the " .. E.itemName(D.give.item) .. " was left in your stores, so nothing changed hands" end
    end
    if D.kind == "sell" and num(D.paid) > 0 then bits[#bits + 1] = "+" .. num(D.paid) .. " Regional Wealth" end
    if D.get and num(D.get.delivered) > 0 then bits[#bits + 1] = "+" .. num(D.get.delivered) .. " " .. E.itemName(D.get.item) .. " brought in" end
    local names, seen = {}, {}
    for _, c in ipairs(D.carriers) do if c.name and not c.settled and c.leg ~= "lost" and not seen[c.name] then seen[c.name] = true; names[#names + 1] = c.name end end
    local text = "at the camp of " .. E.bandTitle(D.band) .. ": " .. tostring(D.label) .. " (agreed on " .. Cart.when(D) .. ")" ..
        (#names > 0 and (", carried by " .. table.concat(names, ", ")) or "") .. ": " .. table.concat(bits, ", ")
    if type(D.notes) == "table" and #D.notes > 0 then text = text .. " (" .. table.concat(D.notes, "; ") .. ")" end
    E.logLine(L, w.day, text)
end

function Cart.settleAll(E, w, L, D, why)
    local n = 0
    for _, c in ipairs(D.carriers or {}) do
        if c.leg ~= "done" and c.leg ~= "lost" then
            local u = (c.leg ~= "wait" and c.name) and E.G.unit(E, w, c) or nil
            settleCarrier(E, w, L, D, c, u)
            n = n + 1
        end
    end
    if n > 0 and why then note(D, why) end
    finish(E, w, L, D)
end

local function stepDelivery(E, w, L, D, now)
    if D.finished then return end
    if not E.CONFIG.CART_DELIVERIES then return Cart.settleAll(E, w, L, D, "brought in at once: deliveries were switched off") end
    if w.day >= num(D.day or w.day) + (tonumber(E.CONFIG.CART_GIVE_UP_DAYS) or 15) then return Cart.settleAll(E, w, L, D, "it took too long; the rest was settled at once") end
    campCheck(E, w, L, D)
    local waiting = {}
    for _, c in ipairs(D.carriers) do if c.leg == "wait" then waiting[#waiting + 1] = c end end
    if #waiting > 0 then assignWaiting(E, w, L, D, waiting, now, false) end
    for _, c in ipairs(D.carriers) do
        if c.leg == "fetch" or c.leg == "out" or c.leg == "back" then stepCarrier(E, w, L, D, c, now) end
    end
    for _, c in ipairs(D.carriers) do if c.leg ~= "done" and c.leg ~= "lost" then return end end
    finish(E, w, L, D)
end

-- Every look while deliveries are open. Returns changed (a record changed: write it), open (some still under way).
function Cart.tick(E, w, L)
    local list = L.deliveries
    if type(list) ~= "table" then return false, false end
    local now = E.G.now(E, w) or w.day
    local changed = false
    for i = #list, 1, -1 do
        local D = list[i]
        if type(D) ~= "table" or type(D.carriers) ~= "table" then table.remove(list, i); changed = true
        else
            local ok, err = pcall(stepDelivery, E, w, L, D, now)
            if ok then D.errors = nil
            else
                D.errors = num(D.errors) + 1
                E.S.cartError = tostring(err)
                if D.errors >= 5 then
                    -- settled at once; if that fails too, the plugin settles what is still owed from the record's own counts
                    -- (E.settlePlain: plain Lua and apply). Only when both fail does the record stay, to be tried again.
                    local okS = pcall(Cart.settleAll, E, w, L, D, "something went wrong with the carrying; it was settled at once")
                    if not okS then
                        if type(E.settlePlain) == "function" then pcall(E.settlePlain, w, L, D) else D.finished = true end
                    end
                end
            end
            if D.changed then changed = true; D.changed = nil end
            if D.finished then table.remove(list, i); changed = true end
        end
    end
    if #list == 0 then L.deliveries = nil end
    return changed, L.deliveries ~= nil
end

-- A deal made into a delivery (reads only; the caller pays the purse, keeps the record, then calls Cart.kick).
-- Returns the delivery, or nil and why (then the caller does the deal the old way).
function Cart.start(E, w, L, band, cp, deal)
    local site = type(cp) == "table" and cp.site or nil
    if type(site) ~= "table" or not tonumber(site.x) then return nil, "the camp has no place" end
    local give, get, sell = nil, nil, nil
    if deal.kind == "buy" then
        local id, qty = next(type(deal.a) == "table" and deal.a.goods or {})
        if not id then return nil, "nothing to carry" end
        get = { item = tonumber(id), qty = math.floor(num(qty)) }
    elseif deal.kind == "swap" and type(deal.swap) == "table" then
        give = { item = deal.swap.take, qty = math.floor(num(deal.swap.takeQty)) }
        get = { item = deal.swap.give, qty = math.floor(num(deal.swap.giveQty)) }
    elseif deal.kind == "sell" and type(deal.sell) == "table" then
        give = { item = deal.sell.item, qty = math.floor(num(deal.sell.qty)) }
        sell = { total = math.floor(num(deal.sell.total)) }
    else return nil, "not a deal of goods" end
    if (give and give.qty <= 0) or (get and get.qty <= 0) then return nil, "nothing to carry" end
    -- somewhere to bring them, something to take them from (else the old way)
    local intoList = get and E.G.stores(E, w, E.inGranary(get.item), nil) or nil
    if get and #intoList == 0 then return nil, "no " .. (E.inGranary(get.item) and "granary" or "storehouse") .. " for the " .. E.itemName(get.item) end
    local fromList = give and E.G.stores(E, w, E.inGranary(give.item), give.item) or nil
    if give and #fromList == 0 then return nil, "no store for the " .. E.itemName(give.item) end
    -- the village side of the camp: the store nearest to it
    local ref, rd = nil, nil
    for _, s in ipairs(fromList or intoList) do local d = dist(s.x, s.y, site.x, site.y); if not rd or d < rd then ref, rd = s, d end end
    local px, py = Cart.campPoint(site, ref.x, ref.y)
    local n = Cart.count(give and give.qty or 0, get and get.qty or 0, E.CONFIG.CART_CARRY_EACH or 20, E.CONFIG.CART_CARRIERS or 3)
    local D = { id = "d" .. tostring(w.day) .. "_" .. tostring(math.floor(E.G.clock() % 100000)), band = band, kind = deal.kind, label = deal.label,
        day = w.day, month = w.month, dom = w.dom, give = give, get = get, sell = sell, paid = 0,
        site = { x = math.floor(px), y = math.floor(py), z = math.floor(num(site.z)) }, campAt = { x = num(site.x), y = num(site.y) },
        ref = { x = math.floor(num(ref.x)), y = math.floor(num(ref.y)) }, carriers = {}, replaced = 0, notes = {} }
    local gs = give and Cart.split(give.qty, n) or {}
    local ts = (deal.kind == "buy") and Cart.split(get.qty, n) or {}
    for i = 1, n do
        D.carriers[i] = { leg = "wait", since = w.day, give = gs[i], get = ts[i] }
    end
    if deal.kind == "buy" then get.assigned = get.qty end
    return D
end
-- send the people now (right after the deal)
function Cart.kick(E, w, L, D)
    local now = E.G.now(E, w) or w.day
    assignWaiting(E, w, L, D, D.carriers, now, true)
end

-- what the status shows
function Cart.status(L, itemName)
    local out = {}
    for _, D in ipairs(type(L.deliveries) == "table" and L.deliveries or {}) do
        local cs = {}
        for _, c in ipairs(D.carriers or {}) do
            cs[#cs + 1] = tostring(c.name or "(nobody yet)") .. ": " .. tostring(c.leg) .. (c.hold and (" carrying " .. num(c.hold.n) .. " " .. itemName(c.hold.item)) or "") ..
                ", orders " .. num(c.sends) .. (c.best and (", nearest " .. math.floor(c.best) .. " m") or "") .. (c.busy and (", busy with task " .. c.busy) or "") ..
                (c.why and (" (" .. c.why .. ")") or "")
        end
        out[#out + 1] = { band = D.band, kind = D.kind, label = D.label, agreed = Cart.when(D), day = D.day, line = Cart.line(D, itemName),
            taken = D.give and num(D.give.taken) or nil, delivered = D.get and num(D.get.delivered) or nil, paid = D.paid, carriers = cs,
            notes = D.notes, struck = D.struck == true, errors = D.errors }
    end
    return out
end

-- ---------------------------------------------------------------- the game layer (real calls; the dry run passes stand-ins)
function Cart.real()
    local R = {}
    local valid = (Bridge and Bridge.valid) or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
    local function classOf(path) local ok, c = pcall(StaticFindObject, path); if ok and valid(c) then return c end return nil end
    local function isA(o, cls) if not (cls and valid(o)) then return false end local ok, v = pcall(function() return o:IsA(cls) end); return ok and v == true end
    local function pathOf(o) local ok, p = pcall(function() return o:GetFullName():match("^%S+%s+(.+)$") end); return ok and p or nil end
    local function findPath(p) if type(p) ~= "string" then return nil end local ok, o = pcall(StaticFindObject, p); if ok and valid(o) then return o end return nil end
    local function classes() return classOf("/Script/ManorLords.SMUnit"), classOf("/Script/ManorLords.SMBuildingMaster") end
    R.classes, R.isA, R.pathOf, R.findPath = classes, isA, pathOf, findPath
    local reach = {}
    local function reachOf(bt)
        if reach[bt] then return reach[bt] end
        local r = 800
        pcall(function()
            local t = StaticFindObject("/Game/NotStronghold/Data/buildingStats.buildingStats")
            local row = t:FindRow(tostring(bt))
            if row then r = 0.5 * math.sqrt(num(row.Bounds.X) ^ 2 + num(row.Bounds.Y) ^ 2) end
        end)
        reach[bt] = r
        return r
    end
    local function point(x, y, z) return { Pos = { X = x + 0.0, Y = y + 0.0, Z = z + 0.0 }, floor = 0, Rotation = { Pitch = 0.0, Yaw = 0.0, Roll = 0.0 } } end
    -- a GoToLocation as the game's own (read live 2026-12-01) and events' walk (proven): the point three times, ID -1
    -- (Read from the decompiled game code on 2026-12-13, knowledge/game/inside-settask.md, untested live: ID is a
    -- work-slot number for field work only, so -1 is right; a task to (0, 0, 0) is ended by the game at once, so no
    -- such task is built: this throws instead, and every caller gives the order inside pcall and takes that as an
    -- order that failed. No label is set by these walks; one would have to be set AFTER setTask, which clears it.)
    function R.goTask(x, y, z)
        if (tonumber(x) or 0) == 0 and (tonumber(y) or 0) == 0 and (tonumber(z) or 0) == 0 then error("no walk is ordered to (0, 0, 0): the place could not be read", 0) end
        return { Type = K.GOTO, TargetLocation = point(x, y, z), finalLocation = point(x, y, z), targetEntityLocation = { X = x + 0.0, Y = y + 0.0, Z = z + 0.0 },
            resourceType = 0, resourceAmt = 0, executed = false, ID = -1, bPaidInAdvance = false }
    end
    function R.clock() return os.time() end
    function R.session(E) return E.S.cartSession end
    function R.now(E, w)
        local tc = FindFirstOf("TemporalComponent")
        if not valid(tc) then return nil end
        local ok, v = pcall(function() return tonumber(tc:getTotalDaysAndHours()) end)
        if ok and v then return v end
        return w and w.day or nil
    end
    -- the player's finished storehouses or granaries in the main region: { path, x, y, z, r (reach, cm), bt, holds (of item) }
    function R.stores(E, w, food, item)
        local _, BM = classes()
        if not BM then return {} end
        local kinds = food and K.GRANARY or K.STOREHOUSE
        local rn = nil
        pcall(function() rn = w.region:GetFullName() end)
        local out = {}
        for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
            pcall(function()
                if not isA(b, BM) then return end
                local bt = math.floor(num(b.Data.bType))
                if not kinds[bt] then return end
                local own = b.ownerPawn
                if not (valid(own) and own:GetFullName() == w.meName) then return end
                if b.Data.constructed == false then return end
                if rn then local reg = b.Region; if valid(reg) and reg:GetFullName() ~= rn then return end end
                local l = b:K2_GetActorLocation()
                local e = { path = pathOf(b), x = num(l.X), y = num(l.Y), z = num(l.Z), bt = bt, r = reachOf(bt), holds = 0 }
                if item then
                    local inv = b.Inventory
                    for i = 1, #inv do if num(inv[i].Type) == item then e.holds = e.holds + num(inv[i].amt) end end
                end
                if e.path then out[#out + 1] = e end
            end)
        end
        return out
    end
    function R.store(E, path) local _, BM = classes(); local b = findPath(path); if isA(b, BM) then return b end return nil end
    function R.take(E, w, item, n, store)
        local _, before = E.marketOf(w, item)
        Bridge.log("companies delivery: consumeGood(" .. tostring(item) .. ", " .. tostring(n) .. ") at a store")
        local ok = pcall(function() w.region:consumeGood(item, math.floor(n), store, false, true, false) end)
        local _, after = E.marketOf(w, item)
        if not ok then return 0 end
        return math.max(0, math.min(n, num(before) - num(after)))
    end
    function R.put(E, store, item, n)
        Bridge.log("companies delivery: addToInventory(" .. tostring(item) .. ", " .. tostring(n) .. ")")
        return pcall(function() store:addToInventory({ Type = item, amt = math.floor(n) }) end)
    end
    -- features that hold a person's pace or walk (as events' heldElsewhere)
    local function heldElsewhere(key, u)
        -- (a person another feature has marked as taken, e.g. sheltering from a storm, 2026-12-13)
        local tk = Bridge.G.taken
        if type(tk) == "table" and tk[key] ~= nil then return true end
        local ah = Bridge.G.animal_handling
        if type(ah) == "table" and type(ah.mem) == "table" and ah.mem[key] then return true end
        local we = Bridge.G.workshop_expertise
        if type(we) == "table" and type(we.walk) == "table" then
            local ok, uid = pcall(function() return u.UniqueID end)
            if ok and uid ~= nil and we.walk[uid] then return true end
        end
        return false
    end
    -- Who could carry now: grown-ups of the main region with nothing to do (no task, waiting, delaying), empty hands,
    -- not armed, not in a squad, no sickness in the house, not carrying already; storehouse and granary folk first,
    -- then the nearest to (x, y). obj is for this call only.
    function R.candidates(E, w, L, x, y)
        local UNIT, BM = classes()
        if not (UNIT and BM) then return {} end
        local used = Cart.usedSet(L)
        local out = {}
        local wf = w.region.workerFamilies
        for i = 1, #wf do
            pcall(function()
                local f = wf[i]
                local sick = false
                pcall(function() local cs = f.ConsumptionStatus; sick = num(cs.sickness) > 0 or num(cs.injured) > 0 end)
                if sick then return end
                local storeFolk = false
                pcall(function() local a = f.assignedTo; if isA(a, BM) and K.STORES[math.floor(num(a.Data.bType))] then storeFolk = true end end)
                local m = f.familyMembers
                for j = 1, #m do
                    pcall(function()
                        local u = m[j]
                        if not isA(u, UNIT) or u.dead == true then return end
                        local role = math.floor(num(u.currentUnitRole))
                        if role ~= 0 and role ~= 1 then return end
                        local ar = math.floor(num(u.assignedUnitRole))
                        if ar == 4 or ar == 5 then return end
                        -- a militia man at his everyday work may carry (2026-12-06: every man of a 77-person village
                        -- carried a squad number with nobody called up); called to arms: kept out here and by his role
                        if u.isBeingRallied == true then return end
                        if K.BAD_STANCE[math.floor(num(u.locomotionStance))] then return end
                        if #u.Inventory > 0 then return end
                        local ts = u.Tasks
                        local task = #ts > 0 and math.floor(num(ts[1].Type)) or 0
                        if not K.FREE[task] then return end
                        local key = pathOf(u)
                        if not key or heldElsewhere(key, u) then return end
                        local name = u.DisplayName:ToString()
                        local fam = math.floor(num(u.workerFamilyID))
                        if used[tostring(fam) .. "|" .. tostring(name)] then return end
                        local p = u.realPos
                        out[#out + 1] = { key = key, name = name, fam = fam, task = task, store = storeFolk, d = dist(p.X, p.Y, x, y), obj = u }
                    end)
                end
            end)
        end
        table.sort(out, function(a, b) if a.store ~= b.store then return a.store end return a.d < b.d end)
        return out
    end
    -- the carrier now: by path in this session (and the same name and household), else (after a load) by household
    -- and name, looked for once per session
    function R.unit(E, w, c)
        local UNIT = classes()
        if not UNIT or not c.name then return nil end
        local function same(u)
            local ok, v = pcall(function() return u.dead ~= true and u.DisplayName:ToString() == c.name and math.floor(num(u.workerFamilyID)) == c.fam end)
            return ok and v == true
        end
        if c.session == E.S.cartSession then
            if not c.key then return nil end
            local u = findPath(c.key)
            if isA(u, UNIT) and same(u) then return u end
            return nil
        end
        c.session, c.key = E.S.cartSession, nil
        local found = nil
        local wf = w.region.workerFamilies
        for i = 1, #wf do
            if found then break end
            pcall(function()
                local m = wf[i].familyMembers
                for j = 1, #m do
                    local u = m[j]
                    if not found and isA(u, UNIT) and math.floor(num(u.workerFamilyID)) == c.fam and same(u) then found = u end
                end
            end)
        end
        if found then c.key = pathOf(found) end
        return found
    end
    function R.read(E, u)
        local out = nil
        pcall(function()
            local ts = u.Tasks
            local task = #ts > 0 and math.floor(num(ts[1].Type)) or 0
            local p = u.realPos
            out = { task = task, x = num(p.X), y = num(p.Y), z = num(p.Z) }
            if task == K.GOTO then local tl = ts[1].TargetLocation.Pos; out.gx, out.gy = num(tl.X), num(tl.Y) end
        end)
        return out
    end
    function R.send(E, u, x, y, z, why)
        if why then Bridge.log("companies delivery: setTask(GoToLocation " .. math.floor(x) .. ", " .. math.floor(y) .. ") for " .. tostring(why)) end
        return pcall(function() u:setTask(R.goTask(x, y, z)) end)
    end
    -- the carrying look: never run, off by settings until steps carry_equip/carry_clear and cart_equip/cart_clear pass
    function R.lookOn(E, u, c, item, n)
        local C = E.CONFIG
        if C.CART_HANDCART and n >= (tonumber(C.CART_HANDCART_FROM) or 10) then
            if pcall(function() u:equip(K.HANDCART, true, false) end) then c.look = "cart" end
        elseif C.CART_LOOK then
            if pcall(function() u:equipResource(item, false) end) then c.look = "hands" end
        end
    end
    function R.lookOff(E, u, c)
        if not (c.look and u) then c.look = nil; return end
        local slot = c.look == "cart" and K.SLOT_CART or K.SLOT_HANDS
        pcall(function() u:unequip(slot) end)
        c.look = nil
    end
    return R
end

-- ---------------------------------------------------------------- the test steps (companies_step cart_* / carry_*), one call per request
-- record(step): the caller keeps what was tried. Without go = true a step says what it would do and does nothing.
function Cart.step(E, w, L, args)
    local G = E.G
    local S = E.S
    local step = tostring(args.step)
    local UNIT, BM = G.classes()
    if not (UNIT and BM) then return { ok = false, error = "no unit or building class" } end
    -- the camp: args.company, or the first with a place
    local name, cp = nil, nil
    for n, c in pairs(type(L.camp) == "table" and L.camp or {}) do
        if (not args.company or n == args.company) and type(c) == "table" and type(c.site) == "table" and tonumber(c.site.x) and not name then name, cp = n, c end
    end
    local function campPt(rx, ry)
        local x, y = Cart.campPoint(cp.site, rx, ry)
        return math.floor(x), math.floor(y), math.floor(num(cp.site.z))
    end
    local function watched()
        local W = S.cartWatch
        if type(W) ~= "table" then return nil, "no villager walked yet: run cart_walk first" end
        local u = G.unit(E, w, W)
        if not u then return nil, tostring(W.name) .. " could not be found now" end
        return u, W
    end
    local function look(u)
        local o = {}
        pcall(function()
            local ts = u.Tasks
            o.task = #ts > 0 and math.floor(num(ts[1].Type)) or 0
            o.queue = #ts
            o.stance = math.floor(num(u.locomotionStance))
            o.inventory = #u.Inventory
            o.wpnType = math.floor(num(u.Equipment.wpnType))
            o.goodsShown = #u.staticMeshGoods
            o.realSpeed = math.floor(num(u.realSpeed))
            local p = u.realPos
            o.x, o.y = math.floor(num(p.X)), math.floor(num(p.Y))
        end)
        return o
    end
    if step == "cart_who" then
        local out = { ok = true, step = step, setting = E.CONFIG.CART_DELIVERIES == true, camp = name or "no camp with a place: welcome a band first" }
        local refx, refy = 0, 0
        local all = {}
        for _, food in ipairs({ false, true }) do for _, s in ipairs(G.stores(E, w, food, nil)) do all[#all + 1] = s end end
        if cp then
            local best = nil
            for _, s in ipairs(all) do local d = dist(s.x, s.y, cp.site.x, cp.site.y); if not best or d < best then best, refx, refy = d, s.x, s.y end end
            local x, y, z = campPt(refx, refy)
            out.meetingPoint = x .. ", " .. y .. ", " .. z
            out.stores = {}
            for _, s in ipairs(all) do out.stores[#out.stores + 1] = (K.GRANARY[s.bt] and "granary" or "storehouse") .. " (type " .. s.bt .. ", reach " .. math.floor(s.r / 100) .. " m), " .. math.floor(dist(s.x, s.y, x, y)) .. " m from the meeting point" end
            out.couldCarry = {}
            for i, k in ipairs(G.candidates(E, w, L, x, y)) do
                if i <= 10 then out.couldCarry[#out.couldCarry + 1] = k.name .. " (task " .. k.task .. (k.store and ", store folk" or "") .. ", " .. math.floor(k.d) .. " m from the camp)" end
                out.free = i
            end
            out.free = out.free or 0
        end
        out.underWay = Cart.status(L, E.itemName)
        return out
    elseif step == "cart_walk" then
        if not cp then return { ok = false, error = "no camp with a place: welcome a band first (nothing was called)" } end
        local all = G.stores(E, w, false, nil)
        local refx, refy = cp.site.x + 10000, cp.site.y
        if #all > 0 then refx, refy = all[1].x, all[1].y end
        local x, y, z = campPt(refx, refy)
        local cands = G.candidates(E, w, L, x, y)
        local k = nil
        for _, c in ipairs(cands) do if not k and (not args.name or c.name == args.name) then k = c end end
        if not k then return { ok = false, error = "nobody free to walk right now (or no such name): nothing was called" } end
        local plan = "setTask(GoToLocation " .. x .. ", " .. y .. ", " .. z .. ") on " .. k.name .. " (task " .. k.task .. ", " .. math.floor(k.d) .. " m from the camp's meeting point)"
        if args.go ~= true then return { ok = true, wouldDo = plan, done = "nothing: pass go = true (the proven GoToLocation call, to a new place)" } end
        Bridge.log("companies step cart_walk: " .. plan)
        local ok, err = pcall(function() k.obj:setTask(G.goTask(x, y, z)) end)
        local p = G.read(E, k.obj) or {}
        S.cartWatch = { key = k.key, name = k.name, fam = k.fam, session = S.cartSession, tx = x, ty = y, x0 = p.x, y0 = p.y, t0 = G.now(E, w), c0 = os.time(), to = "the camp" }
        return { ok = ok, step = step, result = ok and plan or tostring(err), taskRightAfter = p.task, next = "companies_step { step = 'cart_watch' } in 10 s and 30 s (task 17 and metres to go falling = walking)" }
    elseif step == "cart_watch" then
        local u, W = watched()
        if not u then return { ok = false, error = W } end
        local o = look(u)
        o.ok, o.step, o.who, o.to = true, step, W.name, W.to
        o.ours = false
        pcall(function() local ts = u.Tasks; if #ts > 0 and math.floor(num(ts[1].Type)) == K.GOTO then local tl = ts[1].TargetLocation.Pos; o.ours = dist(tl.X, tl.Y, W.tx, W.ty) < 1.5 end end)
        o.metresToGo = math.floor(dist(o.x, o.y, W.tx, W.ty) * 10) / 10
        if W.sx then o.metresFromStoreMiddle = math.floor(dist(o.x, o.y, W.sx, W.sy) * 10) / 10; o.storeReach = math.floor(num(W.sr) / 10) / 10 end
        if W.x0 then o.metresMoved = math.floor(dist(o.x, o.y, W.x0, W.y0) * 10) / 10 end
        local now = G.now(E, w)
        if now and W.t0 then o.gameDays = math.floor((now - W.t0) * 100) / 100 end
        o.seconds = os.time() - num(W.c0)
        return o
    elseif step == "cart_back" then
        local u, W = watched()
        if not u then return { ok = false, error = W } end
        local p = G.read(E, u)
        if not p then return { ok = false, error = "could not read " .. tostring(W.name) } end
        local list = G.stores(E, w, args.granary == true, nil)
        table.sort(list, function(a, b) return dist(a.x, a.y, p.x, p.y) < dist(b.x, b.y, p.x, p.y) end)
        local s = list[1]
        if not s then return { ok = false, error = "no " .. (args.granary and "granary" or "storehouse") .. " (nothing was called)" } end
        local x, y = Cart.toward(s.x, s.y, p.x, p.y, num(s.r) + K.STORE_OUT_CM)
        x, y = math.floor(x), math.floor(y)
        local plan = "setTask(GoToLocation " .. x .. ", " .. y .. ") on " .. tostring(W.name) .. ": the door side of the nearest " .. (args.granary and "granary" or "storehouse") ..
            ", " .. math.floor(dist(s.x, s.y, p.x, p.y)) .. " m away (reach " .. math.floor(s.r / 100) .. " m)"
        if args.go ~= true then return { ok = true, wouldDo = plan, done = "nothing: pass go = true (the proven GoToLocation call, to a store)" } end
        Bridge.log("companies step cart_back: " .. plan)
        local ok, err = pcall(function() u:setTask(G.goTask(x, y, math.floor(s.z))) end)
        W.tx, W.ty, W.sx, W.sy, W.sr, W.x0, W.y0, W.t0, W.c0, W.to = x, y, s.x, s.y, s.r, p.x, p.y, G.now(E, w), os.time(), "the " .. (args.granary and "granary" or "storehouse")
        return { ok = ok, step = step, result = ok and plan or tostring(err), next = "cart_watch: when the walk ends, how near to the store's middle (metresFromStoreMiddle against storeReach)" }
    elseif step == "carry_equip" or step == "carry_clear" or step == "cart_equip" or step == "cart_clear" then
        local u, W = watched()
        if not u then return { ok = false, error = W } end
        local item = math.floor(tonumber(args.item) or 348)
        local plans = {
            carry_equip = "unit:equipResource(" .. item .. ", false) on " .. tostring(W.name),
            carry_clear = "unit:unequip(1) (the hands) on " .. tostring(W.name),
            cart_equip = "unit:equip(218 Handcart, true, false) on " .. tostring(W.name),
            cart_clear = "unit:unequip(4) (the handcart's slot) on " .. tostring(W.name) }
        local before = look(u)
        if args.go ~= true then return { ok = true, wouldDo = plans[step], now = before, done = "nothing: pass go = true (a NEVER RUN call)" } end
        Bridge.log("companies step " .. step .. ": " .. plans[step])
        local ok, err = pcall(function()
            if step == "carry_equip" then u:equipResource(item, false)
            elseif step == "carry_clear" then u:unequip(K.SLOT_HANDS)
            elseif step == "cart_equip" then u:equip(K.HANDCART, true, false)
            else u:unequip(K.SLOT_CART) end
        end)
        Bridge.log("companies step " .. step .. " returned " .. tostring(ok))
        return { ok = ok, step = step, result = ok and plans[step] or tostring(err), before = before, after = look(u),
            next = "look at " .. tostring(W.name) .. " in the game; cart_watch a few seconds later shows whether the game kept it" }
    elseif step == "cart_settle" then
        local n = type(L.deliveries) == "table" and #L.deliveries or 0
        if n == 0 then return { ok = true, step = step, result = "nothing under way" } end
        if args.go ~= true then return { ok = true, wouldDo = "settle " .. n .. " deliveries at once (goods into and out of the stores, as without deliveries)", done = "nothing: pass go = true" } end
        for _, D in ipairs(L.deliveries) do pcall(Cart.settleAll, E, w, L, D, "settled at once by hand") end
        L.deliveries = nil
        S.dirty = true
        return { ok = true, step = step, result = n .. " settled" }
    elseif step == "cart_test" then
        local what = tostring(args.what or "")
        local D = type(L.deliveries) == "table" and L.deliveries[1] or nil
        if not D then return { ok = false, error = "no delivery under way: make a deal at the camp first" } end
        if what == "strike" then
            if args.go ~= true then return { ok = true, wouldDo = "take the camp of " .. tostring(D.band) .. " as struck for this delivery (records only)", done = "nothing: pass go = true" } end
            D.testStrike = true; S.dirty = true
            return { ok = true, step = step, result = "the next look settles what has not reached the camp; carriers on the way back walk on" }
        elseif what == "lose" then
            local c = nil
            for _, x in ipairs(D.carriers) do if not c and (x.leg == "fetch" or x.leg == "out" or x.leg == "back") then c = x end end
            if not c then return { ok = false, error = "nobody is walking for it now" } end
            if args.go ~= true then return { ok = true, wouldDo = "take " .. tostring(c.name) .. " (" .. c.leg .. ") as lost (records only)", done = "nothing: pass go = true" } end
            c.session, c.fam = "test", -99 - num(c.fam)      -- the next look finds nobody of that household and name
            S.dirty = true
            return { ok = true, step = step, result = tostring(c.name) .. " will be taken for lost at the next look: " .. (c.hold and "what they carry arrives at once" or "somebody else goes instead") }
        end
        return { ok = false, error = "cart_test: what = 'lose' or 'strike'" }
    end
    return { ok = false, error = "unknown step " .. step }
end

-- ---------------------------------------------------------------- the dry run: every rule on stand-ins, no game call
local function copy(t) local o = {}; for k, v in pairs(t) do o[k] = v end; return o end
local SCEN = {}
-- (the labels stand in brackets so that the translation scan, which takes a quoted text right after "label =" for a
-- line the player sees, passes over these stand-ins: Buy 41 Cheese and Buy 55 Cheese were listed as untranslated)
local BUY = { kind = "buy", label = ("Buy 41 Cheese"), a = { goods = { ["348"] = 41 }, wealth = -60 } }
local SELL = { kind = "sell", label = ("Sell 12 Firewood"), sell = { item = 216, qty = 12, total = 30 } }
local SWAP = { kind = "swap", label = ("Swap 20 Firewood for 9 Tools"), swap = { take = 216, takeQty = 20, give = 6, giveQty = 9 } }
local function carrierOn(D, leg) for _, c in ipairs(D.carriers) do if c.leg == leg then return c end end end
local function unitOf(units, c) for _, u in ipairs(units) do if c and u.name == c.name then return u end end end
SCEN.buy = { deal = BUY, expect = { [348] = 41 } }
SCEN.buy_big = { deal = { kind = "buy", label = ("Buy 55 Cheese"), a ={ goods = { ["348"] = 55 } } }, expect = { [348] = 55 }, carriers = 3 }
SCEN.sell = { deal = SELL, expect = { [216] = -12, wealth = 30 } }
SCEN.swap = { deal = SWAP, expect = { [216] = -20, [6] = 9 } }
SCEN.swap_two = { deal = SWAP, each = 10, expect = { [216] = -20, [6] = 9 }, carriers = 2 }
-- (sim.used: what the village itself used meanwhile, left out of the count)
SCEN.swap_short = { deal = SWAP, each = 10, expect = { [216] = -12, [6] = 5 },
    event = function(t, sim) if t == 1 then sim.stock[216] = 12; sim.used = 28 end end }
SCEN.sell_none_left = { deal = SELL, expect = { wealth = 0 }, wantNote = "found none",      -- the village used them all first: nothing changes hands
    event = function(t, sim) if t == 1 then sim.stock[216] = 0; sim.used = 40 end end }
SCEN.no_granary = { deal = BUY, noGranary = true, expectNoStart = true }
SCEN.dies_empty = { deal = BUY, expect = { [348] = 41 }, wantNote = "somebody else",
    event = function(t, sim, units, L, C, S, D) if t == 4 then local u = unitOf(units, carrierOn(D, "out")); if u then u.dead = true end end end }
SCEN.dies_holding = { deal = BUY, expect = { [348] = 41 }, wantNote = "arrived at once",
    event = function(t, sim, units, L, C, S, D) if not sim.killed then local c = carrierOn(D, "back"); if c then local u = unitOf(units, c); if u then u.dead = true; sim.killed = true end end end end }
SCEN.retasked = { deal = SWAP, expect = { [216] = -20, [6] = 9 },
    event = function(t, sim, units, L, C, S, D) if t == 5 or t == 20 then for _, u in ipairs(units) do if u.task == 17 then u.task, u.tx = 4, nil end end end end }
SCEN.stuck = { deal = BUY, expect = { [348] = 41 }, wantNote = "stuck", stuckFirst = true }
SCEN.snatched = { deal = BUY, expect = { [348] = 41 }, snatch = true }
SCEN.strike = { deal = SWAP, expect = { [216] = -20, [6] = 9 }, wantNote = "struck camp",
    event = function(t, sim, units, L, C, S, D) if carrierOn(D, "out") then L.camp.band = nil end end }
SCEN.strike_returning = { deal = BUY, expect = { [348] = 41 },
    event = function(t, sim, units, L, C, S, D) if carrierOn(D, "back") then L.camp.band = nil end end }
SCEN.nobody_free = { deal = BUY, expect = { [348] = 41 }, wantNote = "nobody was free", allBusy = 9999 }
SCEN.late_free = { deal = SELL, expect = { [216] = -12, wealth = 30 }, allBusy = 30 }
SCEN.setting_off = { deal = SWAP, expect = { [216] = -20, [6] = 9 }, wantNote = "switched off",
    event = function(t, sim, units, L, C) if t == 6 then C.CART_DELIVERIES = false end end }
SCEN.reload = { deal = SWAP, expect = { [216] = -20, [6] = 9 },
    event = function(t, sim, units, L, C, S) if t == 8 then sim.session = "s2"; S.cartSession = "s2"; for _, u in ipairs(units) do u.task, u.tx = 30, nil end end end }
SCEN.reload_gone = { deal = BUY, expect = { [348] = 41 }, wantNote = "arrived at once",
    event = function(t, sim, units, L, C, S, D) if not sim.reloaded then local c = carrierOn(D, "back"); if c then sim.reloaded = true; sim.session = "s2"; S.cartSession = "s2"; local u = unitOf(units, c); if u then u.gone = true end end end end }
SCEN.camp_moved = { deal = BUY, expect = { [348] = 41 },
    event = function(t, sim, units, L) if t == 3 and L.camp.band then L.camp.band.site = { x = 12000, y = 6000, z = 0 } end end }
-- the live case (2026-12-06): camp.lua clears the site while it picks a new one; the delivery waits, then re-routes
SCEN.camp_repitched = { deal = BUY, expect = { [348] = 41 }, wantNoNote = "struck camp",
    event = function(t, sim, units, L)
        if not L.camp.band then return end
        if t == 3 then L.camp.band.site = nil end
        if t == 9 then L.camp.band.site = { x = 12000, y = 6000, z = 0 } end
    end }
SCEN.give_up = { deal = BUY, expect = { [348] = 41 }, wantNote = "took too long", slow = 45 }      -- walking, but far too slowly

local function runScenario(name, sc)
    local sim = { stock = { [348] = 0, [216] = 40, [6] = 2 }, wealth = 100, clock = 1000, t = 100.0, session = "s1", sends = 0 }
    local units = {}
    for i = 1, (sc.people or 5) do units[i] = { id = i, name = "Person" .. i, fam = 100 + i, task = (i % 2 == 0) and 30 or 0, x = 400 * i, y = 300, speed = sc.slow or 585 } end
    if sc.stuckFirst then units[1].speed = 0; units[1].x = 9000; units[1].y = 0 end   -- the nearest to the camp (chosen first), and stuck
    local stores = { S1 = { path = "S1", x = 0, y = 0, z = 0, r = 700, bt = 99 }, G1 = { path = "G1", x = 0, y = 3000, z = 0, r = 700, bt = 80 } }
    if sc.noGranary then stores.G1 = nil end
    local FOOD = { [348] = true }
    local NAMES = { [348] = "Cheese", [216] = "Firewood", [6] = "Tools" }
    local CONFIG = { CART_DELIVERIES = true, CART_CARRY_EACH = sc.each or 20, CART_CARRIERS = 3, CART_GIVE_UP_DAYS = 15, CART_LOOK = false, CART_HANDCART = false }
    local S = { cartSession = "s1" }
    local function key(u) return "U" .. u.id .. "@" .. sim.session end
    local G = {}
    function G.clock() return sim.clock end
    function G.now() return sim.t end
    function G.session(E) return E.S.cartSession end
    function G.stores(E, w, food, item)
        local out = {}
        for _, s in pairs(stores) do
            if (food and s.bt == 80) or (not food and s.bt == 99) then out[#out + 1] = { path = s.path, x = s.x, y = s.y, z = s.z, r = s.r, bt = s.bt, holds = item and (sim.stock[item] or 0) or 0 } end
        end
        return out
    end
    function G.store(E, path) return stores[path] end
    function G.take(E, w, item, n) local t = math.min(n, sim.stock[item] or 0); sim.stock[item] = (sim.stock[item] or 0) - t; return t end
    function G.put(E, store, item, n) sim.stock[item] = (sim.stock[item] or 0) + n; sim.walked = (sim.walked or 0) + n; return true end
    function G.candidates(E, w, L, x, y)
        local used = Cart.usedSet(L)
        local out = {}
        for _, u in ipairs(units) do
            if not u.dead and not u.gone and not u.busy and (u.task == 0 or u.task == 30) and not used[u.fam .. "|" .. u.name] then
                out[#out + 1] = { key = key(u), name = u.name, fam = u.fam, task = u.task, store = false, d = dist(u.x, u.y, x, y), obj = u }
            end
        end
        table.sort(out, function(a, b) return a.d < b.d end)
        return out
    end
    function G.unit(E, w, c)
        if not c.name then return nil end
        if c.session == E.S.cartSession then
            for _, u in ipairs(units) do if key(u) == c.key and not u.dead and not u.gone and u.name == c.name and u.fam == c.fam then return u end end
            return nil
        end
        c.session, c.key = E.S.cartSession, nil
        for _, u in ipairs(units) do if not u.dead and not u.gone and u.fam == c.fam and u.name == c.name then c.key = key(u); return u end end
        return nil
    end
    function G.read(E, u) return { task = u.task, x = u.x, y = u.y, z = 0, gx = u.task == 17 and u.tx or nil, gy = u.task == 17 and u.ty or nil } end
    function G.send(E, u, x, y) if u.dead or u.gone then return false end u.task, u.tx, u.ty = 17, x, y; sim.sends = sim.sends + 1; return true end
    function G.lookOn() end
    function G.lookOff(E, u, c) c.look = nil end
    local logs = {}
    local E = { CONFIG = CONFIG, S = S, G = G, inGranary = function(i) return FOOD[i] == true end, itemName = function(i) return NAMES[i] or "goods" end,
        bandTitle = function(n) return "the " .. n end, cap = function(s) return (s:gsub("^%l", string.upper)) end,
        marketOf = function(w, i) return 1, sim.stock[i] or 0 end,
        storeFor = function(w, food) return food and stores.G1 or stores.S1 end,
        apply = function(w, L, o)
            local did = {}
            if o.wealth then sim.wealth = sim.wealth + o.wealth; did[#did + 1] = "+" .. o.wealth .. " Regional Wealth" end
            for id, n in pairs(o.goods or {}) do
                local i = tonumber(id)
                if (FOOD[i] and stores.G1) or (not FOOD[i] and stores.S1) then sim.stock[i] = (sim.stock[i] or 0) + n; did[#did + 1] = "+" .. n .. " " .. (NAMES[i] or "goods")
                else sim.wealth = sim.wealth + n; did[#did + 1] = "+" .. n .. " Regional Wealth (no store for the " .. (NAMES[i] or "goods") .. ")" end
            end
            return did
        end,
        logLine = function(L, day, text) logs[#logs + 1] = "day " .. day .. ": " .. text end }
    local L = { camp = { band = { welcomed = true, site = { x = 12000, y = 0, z = 0 } } }, log = {} }
    local w = { day = math.floor(sim.t), month = 5, dom = 12, people = 60 }
    local before = copy(sim.stock); before.wealth = sim.wealth
    local D, why = Cart.start(E, w, L, "band", L.camp.band, sc.deal)
    if sc.expectNoStart then return { scenario = name, ok = D == nil, why = why } end
    if not D then return { scenario = name, ok = false, error = "did not start: " .. tostring(why) } end
    L.deliveries = { D }
    if sc.allBusy then for _, u in ipairs(units) do u.busy = true end end
    Cart.kick(E, w, L, D)
    local firstLine = Cart.line(D, E.itemName)
    local ticks, maxCarriers = 0, 0
    while L.deliveries and ticks < 2000 do
        ticks = ticks + 1
        sim.clock, sim.t = sim.clock + 3, sim.t + 3 / 45
        w.day = math.floor(sim.t)
        if sc.allBusy and ticks == sc.allBusy then for _, u in ipairs(units) do u.busy = nil end end
        for _, u in ipairs(units) do
            if not u.dead and u.task == 17 and u.tx then
                local dx, dy = u.tx - u.x, u.ty - u.y
                local len = math.sqrt(dx * dx + dy * dy)
                if len <= u.speed then
                    u.x, u.y, u.tx = u.tx, u.ty, nil
                    if sc.snatch then u.task = 4; u.x = u.x + 2500 else u.task = 30 end   -- the game hands out other work at once, and they walk off
                else u.x, u.y = u.x + dx / len * u.speed, u.y + dy / len * u.speed end
            end
        end
        if sc.event then sc.event(ticks, sim, units, L, CONFIG, S, D) end
        local going = 0
        for _, c in ipairs(D.carriers) do if c.leg == "fetch" or c.leg == "out" or c.leg == "back" then going = going + 1 end end
        if going > maxCarriers then maxCarriers = going end
        Cart.tick(E, w, L)
    end
    local got = {}
    for _, i in ipairs({ 348, 216, 6 }) do local dlt = (sim.stock[i] or 0) - (before[i] or 0) + (sim.used and i == 216 and sim.used or 0); if dlt ~= 0 then got[i] = dlt end end
    got.wealth = sim.wealth - before.wealth
    local ok = L.deliveries == nil
    local exp = sc.expect or {}
    for k, v in pairs(exp) do if (got[k] or 0) ~= v then ok = false end end
    for k, v in pairs(got) do if exp[k] == nil and v ~= 0 then ok = false end end
    if sc.carriers and maxCarriers ~= sc.carriers then ok = false end
    local noteText = table.concat(D.notes or {}, "; ")
    if sc.wantNote and not noteText:find(sc.wantNote, 1, true) then ok = false end
    if sc.wantNoNote and noteText:find(sc.wantNoNote, 1, true) then ok = false end
    local shown = {}
    for k, v in pairs(got) do shown[#shown + 1] = tostring(NAMES[k] or k) .. " " .. (v > 0 and "+" or "") .. v end
    table.sort(shown)
    return { scenario = name, ok = ok, ticks = ticks, gameDays = math.floor(ticks * 3 / 45 * 10) / 10, carriersAtOnce = maxCarriers, orders = sim.sends,
        changed = table.concat(shown, ", "), walkedIn = sim.walked or 0, firstLine = firstLine, log = logs[#logs], notes = noteText ~= "" and noteText or nil }
end

function Cart.dry(args)
    args = args or {}
    local names = {}
    for n in pairs(SCEN) do if not args.scenario or args.scenario == n then names[#names + 1] = n end end
    table.sort(names)
    local out, passed = {}, 0
    for _, n in ipairs(names) do
        local ok, r = pcall(runScenario, n, SCEN[n])
        if not ok then r = { scenario = n, ok = false, error = tostring(r) } end
        if r.ok then passed = passed + 1 end
        out[#out + 1] = r
    end
    return { ok = passed == #out, passed = passed, total = #out, scenarios = out }
end

return Cart
