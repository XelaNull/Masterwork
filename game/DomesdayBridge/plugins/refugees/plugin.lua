-- Refugees: families who ask the village for shelter (a Domesday plugin, written at the desk 2026-12-13).
-- NOTHING OF IT HAS RUN IN THE GAME. Every part is switched by PROVEN below; while a switch is false this plugin does
-- nothing but answer its two commands (refugees_step, refugees_status).
--
-- WHAT THE GAME DOES BY ITSELF (the knowledge store: game\inside-growpopulation.md, game\families-per-house-and-
-- monthly-arrivals.md, game\leaving-families-banditry-and-defeat.md; read from the game's program, untested in play):
--   * Once a game day, in the day change and before the date moves, the game runs its growth step for every region.
--     On any day the step may add one person to a household of one or two. On a GROWTH DAY it makes one new household
--     of one man in a finished home with a free place, if no family of the region is homeless and the region's monthly
--     figure N is above 0. N is the sum the population tooltip shows (the game's EGrowthModifier: Base,
--     NoBurgagePlotAvailability, Approval). The growth days of a month are N days spread evenly, day 1 always one.
--   * So the game grows a village when the people approve and a home stands free: growth is EARNED. With N below 0
--     families leave, by the same spacing of days.
--   * The step never makes a family without a home. Real homelessness (a burnt or pulled-down home) the game punishes
--     itself: the factor "homelessness" in the approval list, and no new household in the whole region while one
--     family is homeless.
--
-- WHAT REFUGEES ARE, AND WHY THEY ARE NOT THAT: they come for a reason in the world (a flood, a hard frost, a failed
-- harvest, fighting nearby), seldom, whether or not the village has earned newcomers; the player may refuse them; and
-- every family taken in costs food at once and food each day until it has a home.
--
-- THE ROAD TO REAL FAMILIES (the owner allowed a call of Region:growPopulation for this, narrowly; it is NOT used):
--   * What is known of the freeze of 2026-12-13 (crash-rules\growpopulation-on-day-1-froze-the-game.md): an armed
--     growPopulation on day 1 of a month, with a home just finished, was followed within seconds by a game frozen for
--     good. Whether the call ran is not proven (the watcher's notes died with the game). The reading of the game's
--     program found no loop that can run for ever in the step; not read were the game's unit maker and what a new unit
--     runs when it begins to exist. Three guesses, none proven: something in that unread part; the game's own
--     month-start work in the same tick; our call landing while the game walked the lists the step adds to.
--   * The same reading says what a call on any OTHER day can do: add one person to a household of one or two, and
--     move the 30-day runaway timer of stray livestock one day on. It makes a new household ONLY on a growth day. Our
--     own call on a day 3 agrees (one person, no family), and so do the co-op mod's 180 calls without a family. A call
--     kept away from the growth days therefore cannot bring a family at all, and a call on a growth day is the one
--     that was armed when the game froze. So no call is written here.
--   * The safer road, with no call of ours: the game's own step brings the families, and we raise what it reads. The
--     step looks at the region's Approval as it stands at the end of the day; the approval_rows plugin (a service of
--     this pack, being built) can hold a small named bonus on that number for some days. While sheltered families
--     wait, this plugin asks for one such row ("Shelter given"). Where that carries the game's monthly figure up, the
--     game itself brings one more household on its own growth days; each household the game brings while families
--     wait is counted as one of them housed. HONESTLY: the row is small (5 points at most, the service's own cap), so
--     it lifts the figure only in a village whose approval stands near one of the game's edges. Elsewhere a sheltered
--     family simply takes the place of a newcomer the month would have brought anyway, and costs food meanwhile.
--     The step grow_once measures exactly this in play (the game's figure before and after the row).
--   * Without the approval rows (not there, or not proven) there is no road, and then NO BAND COMES: a choice that
--     could only cost would be a trap.
--
-- WHEN THEY COME: only for a reason seen on the bus or in proven reads (weather.calamity: a flood, a frost, a drought,
-- hail or a late frost of severity 2 or 3; battle.ended with 20 or more fallen; a region of the map that changed its
-- lord); then with an even chance; never in the game's first year; at most once in YEARS_BETWEEN game years; never
-- while a band is sheltered or their card is out; one to three families, by the size of the village.
--
-- HOW THE PLAYER IS ASKED: on the village events' own card (the service "events.choice", as the Tales do): it takes
-- a turn of the events' deck, so no message is added. The card has two buttons: "Take them all in" and "Not all of
-- them"; the second turns the page ("Take one family in" / "Turn them all away"); a single family is one page.
--
-- WHAT FOLLOWS:
--   taken in     food from the stores at once and each day (the pack's proven way: region:consumeGood, measured by the
--                stock before and after); the row "Shelter given" while they wait and free homes are enough; the row
--                "Strangers without a roof" (a malus) instead while more families wait than homes stand free; after
--                STAY_DAYS the families still without a roof go on their way.
--   turned away  the row "Turned from the gate" (a small malus) for some days.
--   unanswered   they go on down the road; nothing follows.
--
-- EQUAL FOOTING: the other lords cannot be asked and get no refugees. What keeps this fair: nothing is given. A
-- household arrives only through the game's own step, by the game's own rule (a free finished home, nobody homeless,
-- the monthly figure above 0), the same rule every lord's region grows by; and the player pays food for it.
--
-- NEVER used here: Region:growPopulation, AddNewFamily, SpawnLivestock, the cheat manager, hooks, widgets, LoadAsset,
-- popups, letters or scrolls of our own.

Bridge.G.refugees = Bridge.G.refugees or {}
local S = Bridge.G.refugees
S.steps = type(S.steps) == "table" and S.steps or {}      -- the manual steps' own notes (what a step did, for its undo)

-- monthly: one read that is new to this pack, region:GetMonthlyPopChange()      (refugees_step arrivals_look)
-- choice:  a card of ours on the village events' card, asked and answered        (choice_once / choice_undo)
-- feed:    food eaten from the stores our way (the pack's consumeGood; our pick of kinds and of the store)
--                                                                                (feed_once / feed_undo)
-- road:    a row of ours through approval_rows, seen in the game's monthly figure (grow_once / grow_undo)
-- (2026-12-13 18:05, watched in play, save Foothills: feed_once ate one Cabbage out of the granary (177 to 176) and
-- feed_undo gave it back (177). So: feed = true. 17:52 arrivals_look answered, but with a figure of 0 and no growth
-- days (no free home in the village): that says nothing yet, monthly stays false.)
-- (18:35 to 18:40: choice_once queued "Families at the gate (a test)"; it came on the village events' next turn,
-- day 2433, the player answered with the first button and refugees_status held it. So: choice = true.)
local PROVEN = { monthly = false, choice = true, feed = true, road = false }

local OWN = "refugees"
local CHOICE = "events.choice"           -- the village events' card, asked for by another plugin
local ROWS = "approval_rows"             -- the service of named approval rows (asked for; nothing happens without it)
local C = {
    FIRST_DAYS = 365,        -- no band in the game's first year
    REASON_WAIT = 4,         -- the road takes them this many days after the reason
    REASON_DAYS = 45,        -- a reason older than this brings nobody
    CHANCE = 0.5,            -- of the reasons that could bring a band, this share does
    BATTLE_FALLEN = 20,      -- a fight with this many fallen is fighting worth fleeing from
    MIN_FAMILIES = 5,        -- no band asks a hamlet smaller than this
    ANSWER_DAYS = 10,        -- they wait at the gate this long for an answer
    RETRY_DAYS = 5,          -- a card the game would not show is asked for again after this many days
    STAY_DAYS = 60,          -- a sheltered family still without a home after this many days goes on its way
    FOOD_AT_ONCE = 4,        -- food each family eats from the stores on the day it is taken in
    FOOD_TEN_DAYS = 5,       -- and in every ten days it waits for a home
    ROW_SHELTER = 5,         -- "Shelter given": approval while they wait (the service's cap for one row)
    ROW_CROWDED = 3,         -- "Strangers without a roof": approval lost while more wait than homes stand free
    ROW_TURNED = 2,          -- "Turned from the gate": approval lost ...
    TURNED_DAYS = 20,        -- ... for this many days
}
-- the names of our rows in the game's approval list (given in English; the service puts them into the player's language)
local ROW = { shelter = "Shelter given", crowded = "Strangers without a roof", turned = "Turned from the gate" }
-- the stores, and what people eat, by the game's numbers (each is named in `enums` below and checked before the start)
local GRANARY = { [80] = true, [68] = true }             -- EBuildingType::Granary_Lv1, Granary_Lv2
local STOREHOUSE = { [72] = true, [99] = true }          -- EBuildingType::Storehouse_Lv1, Storehouse_Lv2
local FOOD = { 170, 172, 171, 279, 330, 331, 220, 30, 296, 337, 338, 339, 320, 323, 332, 333, 334, 335, 336, 348 }

-- The words, in the voice of the village events. One text for one family, one for several ({n}).
local TEXT = {
    flood = { title = "Families from the drowned valley",
        one = "The river has taken the low farms. One family stands at your gate with what it could carry, and asks for a roof and leave to stay.",
        many = "The river has taken the low farms. {n} families stand at your gate with what they could carry, and ask for a roof and leave to stay." },
    frost = { title = "Driven down by the cold",
        one = "The frost has emptied the hill farms. One family has come down through the snow, the children wrapped in sacking, and asks to be taken in.",
        many = "The frost has emptied the hill farms. {n} families have come down through the snow, their children wrapped in sacking, and ask to be taken in." },
    hard = { title = "Families on the road",
        one = "The harvest failed in the next valley, and their lord had nothing to give them. One family asks for a place among your people.",
        many = "The harvest failed in the next valley, and their lord had nothing to give them. {n} families ask for a place among your people." },
    war = { title = "Families fleeing the fighting",
        one = "There has been fighting on the roads, and farms are burning. One family begs shelter within your bounds.",
        many = "There has been fighting on the roads, and farms are burning. {n} families beg shelter within your bounds." },
}
-- which calamity of the weather is which reason (a thunderstorm or a gale drives nobody from home)
local CALAMITY = { flood = "flood", frost = "frost", drought = "hard", hail = "hard", late_frost = "hard" }

local API = nil                          -- the plugin's api, while it runs
local R = {}

local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function whole(v) v = tonumber(v); if v == nil or v ~= v then return nil end return math.floor(v + 0.5) end

-- a text in the player's language (the Domesday i18n layer, domain "refugees"); the English where there is none
local function tr(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, OWN); if ok and type(r) == "string" then return r end end
    if type(s) ~= "string" then return s end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end

-- ---------------------------------------------------------------- the record that follows the save
-- reason  { kind, day, spent, rolled }   the latest reason in the world for a band
-- owners  { [region key] = owner key }   who held each region at the last look (a change is fighting nearby)
-- lastBand                               the day the last band came to the gate
-- retry                                  not before this day (a card the game would not show)
-- card    { key, page, families, reason, reasonDay, region, asked, prev, state, answer, req }   their card, while it is out
-- band    { families, settled, since, untilDay, lastDay, lastFamilies, region, owed, eaten, hungry, row, rowWhy, reason }
-- last    what became of the last band; recent: the last few lines of the record
function R.data()
    if not API then return nil end
    local d = API.store.get()
    if type(d) ~= "table" then return nil end
    d.owners = type(d.owners) == "table" and d.owners or {}
    d.recent = type(d.recent) == "table" and d.recent or {}
    return d
end
function R.save() if API then pcall(API.store.save) end end
function R.remember(d, day, text)
    d.recent[#d.recent + 1] = { day = day, text = text }
    while #d.recent > 12 do table.remove(d.recent, 1) end
    if API then API.log("day " .. tostring(day) .. ": " .. text) end
end

function R.ready()
    for _, k in ipairs({ "monthly", "choice", "feed", "road" }) do
        if PROVEN[k] ~= true then return false, "not proven in play yet: " .. k .. " (refugees_step)" end
    end
    return true
end
-- does anything of this run by itself now?
function R.live()
    if not (S.running and API) then return false, "the plugin is not running" end
    if API.settings and API.settings.ENABLED == false then return false, "switched off in the settings" end
    return R.ready()
end

-- ---------------------------------------------------------------- the calendar, and the game's growth days
function R.calendar()
    local c = API and API.view and API.view.calendar and API.view.calendar() or nil
    if type(c) ~= "table" or not whole(c.daysTotal) then return nil end
    return { day = whole(c.daysTotal), month = whole(c.month) or 1, dom = whole(c.dayOfMonth) or 1 }
end
-- the days of a month as the game's growth step counts them
function R.monthDays(month)
    if month == 2 then return 28 end
    if month == 4 or month == 6 or month == 9 or month == 11 then return 30 end
    return 31
end
-- the growth days of a month in which the region's monthly figure is n: n days spread evenly, day 1 always
function R.growthDays(n, len)
    local out = {}
    n = math.min(math.floor(tonumber(n) or 0), 31)
    for i = 0, n - 1 do
        local day = math.floor(1.25 + i * len / n)
        if day >= 1 and day <= len and out[#out] ~= day then out[#out + 1] = day end
    end
    return out
end
-- Is this day of the month one on which nothing of ours is to be tried? The last day, day 1 and day 2 always (the
-- month's own work and the game's day-1 household fall into the two day changes around day 1); and every other growth
-- day of the figure n, and of n + 1 (what a row may lift it to), with the day before and the day after.
function R.forbidden(dom, n, len)
    if dom <= 2 then return true, "day " .. dom .. " of the month: the game's own arrival day and the day after it" end
    if dom >= len then return true, "the last day of the month: the month turns in the next day change" end
    n = math.max(0, math.floor(tonumber(n) or 0))
    for _, figure in ipairs({ n, n + 1 }) do
        for _, g in ipairs(R.growthDays(figure, len)) do
            if g > 1 and math.abs(dom - g) <= 1 then
                return true, "day " .. dom .. " is at a growth day of the game (day " .. g .. " with a monthly figure of " .. figure .. ")"
            end
        end
    end
    return false
end
function R.nextGrowthDay(dom, n, len)
    for _, g in ipairs(R.growthDays(n, len)) do if g >= dom then return g end end
    return nil
end

-- ---------------------------------------------------------------- reads of the game (kinds this pack has proven)
function R.keyOf(o)
    local ok, k = pcall(function() return o:GetFullName():match("[^.:%s]+$") end)
    return ok and k or nil
end
function R.player()
    local p = Bridge.playerPawn and Bridge.playerPawn(true) or nil
    return valid(p) and p or nil
end
-- The map in one look: the player's regions by key, the one with the most families (home), and who holds each region.
-- The objects are for this call's work only: never kept.
function R.map(p)
    local mine = p:GetFullName()
    local m = { regions = {}, owners = {}, home = nil, homeKey = nil }
    local most = -1
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        if valid(r) then
            pcall(function()
                local key = R.keyOf(r)
                if not key then return end
                local own = r.ownerPawn
                if not valid(own) then m.owners[key] = ""; return end
                m.owners[key] = R.keyOf(own) or "?"
                if own:GetFullName() ~= mine then return end
                m.regions[key] = r
                local n = #r.workerFamilies
                if n > most or (n == most and key < m.homeKey) then m.home, m.homeKey, most = r, key, n end
            end)
        end
    end
    return m
end
-- the world for one piece of work: the player, the region wanted (or home), its key; nil in the menu
function R.world(wantKey)
    local p = R.player()
    if not p then return nil end
    local m = R.map(p)
    local r, key = m.home, m.homeKey
    if wantKey and m.regions[wantKey] then r, key = m.regions[wantKey], wantKey end
    if not r then return nil end
    return { p = p, r = r, key = key, owners = m.owners, mine = wantKey == nil or m.regions[wantKey] ~= nil }
end
function R.families(r) return #r.workerFamilies end
-- The region's buildings in one look: free family places in finished homes (homeless tents not counted; the village
-- events' reads: isResidentialBuilding, isHomelessTent, getMaxResidingFamilies, getNumResidingFamilies), and a
-- finished granary and storehouse of the player's there.
function R.survey(p, r)
    local mine, here = p:GetFullName(), r:GetFullName()
    local sv = { free = 0, granary = nil, storehouse = nil }
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        if valid(b) then
            pcall(function()
                local own = b.ownerPawn
                if not (valid(own) and own:GetFullName() == mine) then return end
                if b.Data.constructed == false then return end
                local reg = b.Region
                if not (valid(reg) and reg:GetFullName() == here) then return end
                local t = whole(b.Data.bType) or -1
                if GRANARY[t] then sv.granary = sv.granary or b; return end
                if STOREHOUSE[t] then sv.storehouse = sv.storehouse or b; return end
                if not b:isResidentialBuilding() or b:isHomelessTent() then return end
                local max, now = tonumber(b:getMaxResidingFamilies()) or 0, tonumber(b:getNumResidingFamilies()) or 0
                if max > now then sv.free = sv.free + (max - now) end
            end)
        end
    end
    return sv
end
function R.stock(r, item)
    local ok, n = pcall(function() return tonumber(r:getStockOfGood(item, false, false)) end)
    return (ok and n and n > 0) and math.floor(n) or 0
end
function R.foodInStores(r)
    local total, kinds = 0, {}
    for _, item in ipairs(FOOD) do
        local k = R.stock(r, item)
        if k > 0 then total = total + k; kinds[#kinds + 1] = { item = item, k = k } end
    end
    table.sort(kinds, function(a, b) if a.k ~= b.k then return a.k > b.k end return a.item < b.item end)
    return total, kinds
end
-- n portions eaten from the stores: the kinds held most of first, no more than half the meal from one kind while
-- others remain, and only what is there (the village events' way with their guests). consumeGood says nothing back,
-- so the stock is read before and after. Returns the portions eaten.
function R.eat(r, sv, n)
    local store = sv.granary or sv.storehouse
    n = math.floor(tonumber(n) or 0)
    if not store or n <= 0 then return 0 end
    local _, kinds = R.foodInStores(r)
    local left, eaten = n, 0
    for pass = 1, 2 do
        for _, f in ipairs(kinds) do
            if left <= 0 then break end
            local want = math.min(left, f.k)
            if pass == 1 and #kinds > 1 then want = math.min(want, math.max(1, math.ceil(n / 2))) end
            if want > 0 then
                local before = R.stock(r, f.item)
                pcall(function() r:consumeGood(f.item, want, store, false, true, false) end)
                local took = math.max(0, math.min(want, before - R.stock(r, f.item)))
                f.k = f.k - took; left = left - took; eaten = eaten + took
            end
        end
    end
    return eaten
end
-- THE ONE READ THAT IS NEW TO THIS PACK: the region's monthly figure, the families the game would bring this month
-- (below 0: families leave). Called only from the step arrivals_look, from grow_once, and once that is proven.
function R.monthly(r) return whole(r:GetMonthlyPopChange()) end

-- ---------------------------------------------------------------- the approval rows (another plugin's service)
function R.rowsReady()
    if not (API and API.has and API.ask) then return false end
    if API.has(ROWS .. ".add") ~= true then return false end
    local ok, yes = pcall(API.ask, ROWS .. ".ready")
    return ok and yes == true
end
function R.row(key, name, amount, days)
    if not R.rowsReady() then return false, "the approval rows are not there, or not proven yet" end
    local ok, took, what = pcall(API.ask, ROWS .. ".add", { owner = OWN, region = key, amount = amount, name = name, days = math.max(1, days) })
    if not ok then return false, tostring(took) end
    if took ~= true then return false, tostring(what) end
    return true, what
end
function R.rowEnd(key, name)
    if not (API and API.has and API.has(ROWS .. ".end")) then return end
    pcall(API.ask, ROWS .. ".end", { owner = OWN, region = key, name = name })
end

-- ---------------------------------------------------------------- the card
function R.size(families)
    local n = 1
    if families >= 10 then n = 2 end
    if families >= 25 then n = 3 end
    local most = math.floor(tonumber(API and API.settings and API.settings.MAX_FAMILIES) or 3)
    return math.max(1, math.min(n, most, 3))
end
-- what the player is told before choosing
function R.costWords(n, free)
    local parts = { tr("Each family taken in eats {a} food from your stores at once, and about {f} more in every ten days until it has a home. They move into free homes as newcomers do, and shelter given draws them the sooner (+{p} Approval while they wait). Free homes now: <h>{h}</>. Any still without a roof after {s} days go on their way.",
        { a = C.FOOD_AT_ONCE, f = C.FOOD_TEN_DAYS, p = C.ROW_SHELTER, h = free, s = C.STAY_DAYS }) }
    if free < n then
        parts[#parts + 1] = tr("There are not homes enough: while more families wait than homes stand free, the village grumbles instead (-{m} Approval).", { m = C.ROW_CROWDED })
    end
    return table.concat(parts, " ")
end
function R.request(key, n, reason, page, free)
    local words = TEXT[reason] or TEXT.hard
    local silent = tr("Left unanswered for {d} days: they go on down the road.", { d = C.ANSWER_DAYS })
    local turned = { m = C.ROW_TURNED, d = C.TURNED_DAYS }
    local req = { id = OWN, key = key, title = tr(words.title), days = C.ANSWER_DAYS, follows = page == 2 }
    if page == 2 then
        req.text = tr("You will not take them all. One family may stay, or all must go on.") .. "{br}{br}" .. R.costWords(1, free) .. "{br}{br}" .. silent
        req.a = tr("Take one family in (-{n} food now)", { n = C.FOOD_AT_ONCE })
        req.b = tr("Turn them all away (-{m} Approval for {d} days)", turned)
    elseif n == 1 then
        req.text = tr(words.one) .. "{br}{br}" .. R.costWords(1, free) .. "{br}{br}" .. silent
        req.a = tr("Take them in (-{n} food now)", { n = C.FOOD_AT_ONCE })
        req.b = tr("Turn them away (-{m} Approval for {d} days)", turned)
    else
        req.text = tr(words.many, { n = n }) .. "{br}{br}" .. R.costWords(n, free) .. "{br}{br}" .. silent
        req.a = tr("Take them all in (-{n} food now)", { n = n * C.FOOD_AT_ONCE })
        req.b = tr("Not all of them")
    end
    return req
end
-- ask the village events for the card in hand (again each day: the same key changes nothing there and tells how it
-- stands). Returns false and why when it is not taken.
function R.askCard(d)
    local c = d.card
    if type(c) ~= "table" or type(c.req) ~= "table" then return false, "no card" end
    if not (API.has and API.has(CHOICE)) then c.state = "the village events are not there"; return false, c.state end
    local ok, yes, state = pcall(API.ask, CHOICE, c.req)
    if not ok or yes == nil then c.state = "the village events gave no answer"; return false, c.state end
    if yes == false then c.state = "not taken: " .. tostring(state); return false, c.state end
    c.state = tostring(state or "queued")
    return true, c.state
end
function R.showCard(d, w, day, n, reason, reasonDay, page, prev)
    local sv = R.survey(w.p, w.r)
    local key = "band|" .. tostring(day) .. "|" .. tostring(page)
    d.card = { key = key, page = page, families = n, reason = reason, reasonDay = reasonDay, region = w.key, asked = day, prev = prev,
        req = R.request(key, n, reason, page, sv.free) }
    local ok, why = R.askCard(d)
    if not ok then
        -- not taken (one at a time, the events switched off): nobody came; the same reason may bring them in a few days
        d.card = nil
        d.lastBand = prev
        d.retry = day + C.RETRY_DAYS
        if type(d.reason) == "table" and d.reason.day == reasonDay then d.reason.spent, d.reason.rolled = nil, true end
        R.remember(d, day, "the families' card was not taken by the village events (" .. tostring(why) .. ")")
    end
    return ok
end

-- ---------------------------------------------------------------- what follows an answer
-- the standing row of a sheltered band: "Shelter given" while free homes are enough for those who wait, "Strangers
-- without a roof" while they are not. Asked for when it changes, and again on a later day when it was not taken.
function R.bandRow(d, key, sv, day)
    local b = d.band
    local waiting = b.families - b.settled
    local want = waiting > sv.free and "crowded" or "shelter"
    if b.row == want then return end
    if b.row then R.rowEnd(key, ROW[b.row]); b.row = nil end
    local amount = want == "shelter" and C.ROW_SHELTER or -C.ROW_CROWDED
    local ok, why = R.row(key, ROW[want], amount, b.untilDay - day)
    if ok then b.row, b.rowWhy = want, nil else b.rowWhy = tostring(why) end
end
function R.takeIn(d, w, k, c, day)
    local sv = R.survey(w.p, w.r)
    local want = k * C.FOOD_AT_ONCE
    local eaten = R.eat(w.r, sv, want)
    d.band = { families = k, settled = 0, since = day, untilDay = day + C.STAY_DAYS, lastDay = day, lastFamilies = R.families(w.r), region = w.key,
        owed = 0, eaten = eaten, hungry = want - eaten, reason = c.reason }
    R.bandRow(d, w.key, sv, day)
    Bridge.log("refugees: " .. k .. " families taken in on " .. w.key .. " (day " .. day .. "): " .. eaten .. " of " .. want .. " food eaten, " .. sv.free .. " free homes")
    R.remember(d, day, k .. (k == 1 and " family was" or " families were") .. " taken in (" .. eaten .. " food eaten, " .. sv.free .. " free homes)")
end
function R.turnAway(d, w, c, day)
    local ok, why = R.row(w.key, ROW.turned, -C.ROW_TURNED, C.TURNED_DAYS)
    d.last = { day = day, what = "turned away", families = c.families }
    R.remember(d, day, "the families were turned from the gate" .. (ok and "" or (" (no row: " .. tostring(why) .. ")")))
end
function R.endBand(d, key, day, what)
    local b = d.band
    R.rowEnd(key, ROW.shelter)
    R.rowEnd(key, ROW.crowded)
    d.last = { day = day, what = what, families = b.families, housed = b.settled, eaten = b.eaten, wentHungry = b.hungry }
    d.band = nil
    R.remember(d, day, what .. ": " .. b.settled .. " of " .. b.families .. " families have a home; they ate " .. b.eaten .. " food")
end
-- an answered card is settled (from the answer itself, or on the next day when the world could not be read then)
function R.settleCard(d, day)
    local c = d.card
    if type(c) ~= "table" or c.answer == nil then return end
    local w = R.world(c.region)
    if not w then return end
    local which = c.answer
    d.card = nil
    if which == "a" then
        R.takeIn(d, w, c.page == 2 and 1 or c.families, c, day)
    elseif which == "b" then
        if c.page ~= 2 and c.families >= 2 then R.showCard(d, w, day, c.families, c.reason, c.reasonDay, 2, c.prev)
        else R.turnAway(d, w, c, day) end
    elseif which == "silent" then
        d.last = { day = day, what = "unanswered", families = c.families }
        R.remember(d, day, "the families at the gate got no answer and went on down the road")
    else
        -- the game would not show it: nobody came; the same reason may bring them in a few days
        d.lastBand = c.prev
        d.retry = day + C.RETRY_DAYS
        if type(d.reason) == "table" and d.reason.day == c.reasonDay then d.reason.spent, d.reason.rolled = nil, true end
        R.remember(d, day, "the families' card could not be shown")
    end
end
-- the bus: "events.answered" { id, key, choice, day }
function R.answered(e)
    if type(e) ~= "table" or e.id ~= OWN then return end
    local t = S.steps.choice
    if t and tostring(e.key) == t.key then
        -- the step's own test card: noted, and nothing follows
        S.lastAnswer = { key = t.key, choice = tostring(e.choice), day = e.day }
        S.steps.choice = nil
        return
    end
    if not R.live() then return end
    local d = R.data()
    local c = d and d.card
    if type(c) ~= "table" or tostring(e.key) ~= c.key then return end
    c.answer = tostring(e.choice)
    local cal = R.calendar()
    R.settleCard(d, whole(e.day) or (cal and cal.day) or c.asked)
    R.save()
end

-- ---------------------------------------------------------------- reasons in the world
function R.reason(d, kind, day)
    if not kind or not day then return false end
    local cur = d.reason
    if type(cur) == "table" and cur.day and day >= cur.day and day - cur.day <= C.REASON_DAYS and not cur.spent then return false end   -- the first reason stands
    d.reason = { kind = kind, day = day }
    return true
end
-- a region that has another lord than at the last look (both of them lords: a region newly settled is no fighting)
function R.owners(d, owners, day)
    local changed, war = false, false
    for key, now in pairs(owners) do
        local was = d.owners[key]
        if was ~= now then
            changed = true
            if was ~= nil and was ~= "" and now ~= "" then war = true end
        end
    end
    if changed then d.owners = owners end
    if war then R.reason(d, "war", day) end
    return changed
end

-- ---------------------------------------------------------------- may a band come today?
function R.mayCome(d, families, day)
    if day <= C.FIRST_DAYS then return false, "never in the first year" end
    if d.band then return false, "a band is sheltered already" end
    if d.card then return false, "their card is out" end
    if d.retry and day < d.retry then return false, "asked again on day " .. d.retry end
    local gap = math.floor((tonumber(API.settings.YEARS_BETWEEN) or 1.5) * 365)
    if d.lastBand and day >= d.lastBand and day - d.lastBand < gap then
        return false, "the last band came on day " .. d.lastBand .. " (at most one in " .. gap .. " days)"
    end
    local why = d.reason
    if type(why) ~= "table" or why.spent or not why.day or day < why.day or day - why.day > C.REASON_DAYS then return false, "nothing in the world gives a reason" end
    if day - why.day < C.REASON_WAIT then return false, "they are on the road (the reason is " .. (day - why.day) .. " days old)" end
    if families < C.MIN_FAMILIES then return false, "the village is too small (" .. families .. " families)" end
    if not (API.has and API.has(CHOICE)) then return false, "the village events are not there to ask through" end
    if not R.rowsReady() then return false, "no road for them: the approval rows are not there, or not proven yet" end
    return true
end
function R.roll()
    local f = S.test and S.test.roll or math.random
    return f()
end

-- ---------------------------------------------------------------- a sheltered band, day by day
function R.bandDay(d, w, day)
    local b = d.band
    if not w.mine then return R.endBand(d, b.region, day, "the village is no longer yours") end
    local days = math.max(0, math.min(day - (tonumber(b.lastDay) or day), 2))        -- (the calendar tells at most two days at once)
    b.lastDay = day
    local now = R.families(w.r)
    local waiting = b.families - b.settled
    -- a household the game brought in since the last look is one of them
    if now > b.lastFamilies and waiting > 0 then
        local came = math.min(now - b.lastFamilies, waiting)
        b.settled, waiting = b.settled + came, waiting - came
        R.remember(d, day, came .. (came == 1 and " sheltered family has" or " sheltered families have") .. " a home now")
    end
    b.lastFamilies = now
    if waiting <= 0 then return R.endBand(d, w.key, day, "all are housed") end
    if day >= b.untilDay then return R.endBand(d, w.key, day, "those without a roof went on their way") end
    local sv = R.survey(w.p, w.r)
    if days > 0 then
        b.owed = b.owed + waiting * days * C.FOOD_TEN_DAYS / 10
        local n = math.floor(b.owed)
        if n >= 1 then
            local eaten = R.eat(w.r, sv, n)
            b.owed, b.eaten, b.hungry = b.owed - n, b.eaten + eaten, b.hungry + (n - eaten)
        end
    end
    R.bandRow(d, w.key, sv, day)
end

-- ---------------------------------------------------------------- once a game day
function R.day(cal)
    if not R.live() then return end
    local d = R.data()
    local day = d and whole(cal and cal.daysTotal)
    if not day then return end
    local w = nil
    if d.band then w = R.world(d.band.region) elseif d.card then w = R.world(d.card.region) else w = R.world() end
    if not w then return end
    R.owners(d, w.owners, day)
    if d.band then R.bandDay(d, w, day) end
    if d.card then
        if d.card.answer ~= nil then R.settleCard(d, day)
        elseif not R.askCard(d) and day - d.card.asked >= C.RETRY_DAYS then
            -- the village events would not keep it: nobody came
            R.remember(d, day, "the families' card was dropped (" .. tostring(d.card.state) .. ")")
            d.lastBand, d.card = d.card.prev, nil
        end
    else
        local families = R.families(w.r)
        if R.mayCome(d, families, day) then
            local why = d.reason
            if not why.rolled and R.roll() >= C.CHANCE then
                why.spent = true
                R.remember(d, day, "a reason for refugees passed without any (" .. tostring(why.kind) .. ")")
            else
                why.spent = true
                local prev = d.lastBand
                d.lastBand = day
                R.showCard(d, w, day, R.size(families), why.kind, why.day, 1, prev)
            end
        end
    end
    R.save()
end
-- the bus: what gives a reason. Plain numbers are kept; nothing in the game is called.
function R.onCalamity(e)
    if type(e) ~= "table" or not R.live() then return end
    local kind = CALAMITY[tostring(e.kind)]
    if not kind or (tonumber(e.sev) or 0) < 2 then return end
    local d, cal = R.data(), R.calendar()
    if d and R.reason(d, kind, whole(e.day) or (cal and cal.day)) then R.save() end
end
function R.onBattle(e)
    if type(e) ~= "table" or not R.live() then return end
    if (tonumber(e.mine) or 0) + (tonumber(e.enemy) or 0) < C.BATTLE_FALLEN then return end
    local d, cal = R.data(), R.calendar()
    if d and R.reason(d, "war", whole(e.day) or (cal and cal.day)) then R.save() end
end

-- ---------------------------------------------------------------- the manual steps (refugees_step)
-- One request, one thing. Without go = true a writing step touches nothing and says what it would do.
R.STEPS = {
    { "look", "READS ONLY, all of kinds this pack already uses: your largest village's families, people, homeless families, approval, free family places in finished homes, food in the stores, the day of the month and whether it is one of the days on which nothing is tried. With arrivals_look proven it also tells the game's monthly figure and its next growth day. After grow_once: how many families have come since." },
    { "arrivals_look", "READS ONLY, but ONE READ THAT IS NEW TO THIS PACK: region:GetMonthlyPopChange(), a line in the log first. Tells the game's monthly figure (the families it would bring this month; below 0 they leave), the growth days that follow from it, and the next one. Proves: monthly." },
    { "feed_once", "ONE portion of the food the village holds most of is eaten from the stores (region:consumeGood, the pack's proven call), a line in the log first; the stock is read before and after. Proves: feed." },
    { "feed_undo", "Puts that one portion back through the lever store.give." },
    { "choice_once", "THIS IS A MESSAGE SCROLL: asks the village events for ONE test card (\"Families at the gate\", two buttons), a line in the log first. It waits for the village events' next turn and takes it. Answer it either way: nothing follows, and refugees_status tells the answer that arrived. Proves: choice." },
    { "choice_undo", "Takes the test card back, shown or not." },
    { "grow_once", "THE ROAD, for ONE family: reads the game's monthly figure, asks approval_rows for the row \"Shelter given\" (+" .. C.ROW_SHELTER .. ") until a few days into the next month, a line in the log first, and reads the figure again. REFUSED on the last day, day 1 and day 2 of a month and at the game's other growth days. No family is made by a call: if the figure rose, the game brings one itself on its next growth day; look tells how many have come since. Needs approval_rows proven. Proves: road." },
    { "grow_undo", "Ends that row (the number is taken back at once; the entry leaves the game's list at the next day change)." },
}
R.ORDER = "look, arrivals_look, feed_once, feed_undo, choice_once (answer it; or choice_undo), then, once approval_rows is proven by its own steps: grow_once, look again after the game's next growth day, grow_undo"
function R.note(step, text)
    S.lastStep = step .. ": " .. text
    S.lastStepAt = os.time()
end
local function would(text) return { ok = true, would = text, note = "add go = true to do it" } end
local function noGame() return { ok = false, error = "no game is running, or you hold no village" } end

function R.stepLook()
    local w, cal = R.world(), R.calendar()
    if not (w and cal) then return noGame() end
    local sv = R.survey(w.p, w.r)
    local len = R.monthDays(cal.month)
    local out = { ok = true, region = w.key, today = cal.day, month = cal.month, dayOfMonth = cal.dom, daysInMonth = len,
        families = R.families(w.r), people = whole(w.r:getNumTotalPopulation()), homelessFamilies = whole(w.r:getNumHomelessFamilies()),
        approval = whole(w.r.Approval), freeFamilyPlaces = sv.free, granary = sv.granary ~= nil, storehouse = sv.storehouse ~= nil,
        foodInStores = (R.foodInStores(w.r)), approvalRowsReady = R.rowsReady(), villageEventsThere = API.has(CHOICE) == true }
    local n = nil
    if PROVEN.monthly == true then
        n = R.monthly(w.r)
        out.gameMonthlyFigure, out.gameGrowthDays, out.gameNextGrowthDay = n, R.growthDays(n, len), R.nextGrowthDay(cal.dom, n, len)
    else
        out.gameMonthlyFigure = "not read: run arrivals_look"
    end
    local no, why = R.forbidden(cal.dom, n, len)
    out.nothingTriedToday, out.why = no, why
    local g = S.steps.grow
    if g and g.region == w.key then
        out.sinceGrowOnce = { day = g.day, days = cal.day - g.day, familiesThen = g.families, familiesNow = out.families, came = out.families - g.families,
            figureBefore = g.before, figureAfter = g.after }
    end
    if (out.homelessFamilies or 0) > 0 then out.note = "a family is homeless: the game brings no new household to this region until it has a home" end
    return out
end
function R.stepArrivals()
    local w, cal = R.world(), R.calendar()
    if not (w and cal) then return noGame() end
    Bridge.log("refugees: step arrivals_look: about to call GetMonthlyPopChange on " .. w.key)
    local n = R.monthly(w.r)
    local len = R.monthDays(cal.month)
    local no, why = R.forbidden(cal.dom, n, len)
    R.note("arrivals_look", w.key .. ": monthly figure " .. tostring(n) .. " on day " .. cal.dom .. " of month " .. cal.month)
    return { ok = n ~= nil, region = w.key, gameMonthlyFigure = n, dayOfMonth = cal.dom, daysInMonth = len, gameGrowthDays = R.growthDays(n, len),
        gameNextGrowthDay = R.nextGrowthDay(cal.dom, n, len), nothingTriedToday = no, why = why, approval = whole(w.r.Approval),
        note = "the game runs its growth step in each day change, before the date moves: the household of a growth day comes as that day turns into the next" }
end
function R.stepFeed(a)
    if S.steps.feed then return { ok = false, error = "a feed test is still on: run feed_undo first" } end
    local w = R.world()
    if not w then return noGame() end
    local sv = R.survey(w.p, w.r)
    local store = sv.granary or sv.storehouse
    if not store then return { ok = false, error = "no finished granary or storehouse in " .. w.key } end
    local total, kinds = R.foodInStores(w.r)
    if total < 1 then return { ok = false, error = "no food in the stores of " .. w.key } end
    local item, before = kinds[1].item, kinds[1].k
    local from = sv.granary and "granary" or "storehouse"
    if a.go ~= true then return would("one portion of the goods number " .. item .. " (" .. before .. " in store) eaten in " .. w.key .. ": region:consumeGood(" .. item .. ", 1, the " .. from .. ", false, true, false)") end
    Bridge.log("refugees: step feed_once: about to call consumeGood(" .. item .. ", 1) at the " .. from .. " of " .. w.key .. " (" .. before .. " in store)")
    w.r:consumeGood(item, 1, store, false, true, false)
    local after = R.stock(w.r, item)
    S.steps.feed = { region = w.key, item = item, store = from }
    R.note("feed_once", "goods " .. item .. " in " .. w.key .. ": " .. before .. " -> " .. after)
    return { ok = after == before - 1, region = w.key, item = item, before = before, after = after, from = "the " .. from }
end
function R.stepFeedUndo(a)
    local t = S.steps.feed
    if not t then return { ok = true, note = "no feed test is on" } end
    local w = R.world(t.region)
    if not (w and w.mine) then S.steps.feed = nil; return { ok = true, note = "that village is not yours in this game: forgotten" } end
    if a.go ~= true then return would("one portion of the goods number " .. t.item .. " put back into the " .. t.store .. " of " .. t.region .. " (the lever store.give)") end
    Bridge.log("refugees: step feed_undo: about to pull store.give (" .. t.item .. ", 1) for the " .. t.store .. " of " .. t.region)
    local before = R.stock(w.r, t.item)
    local ok, what = API.pull("store.give", { item = t.item, amount = 1, region = w.r, store = t.store })
    local after = R.stock(w.r, t.item)
    if ok then S.steps.feed = nil end
    R.note("feed_undo", ok and ("goods " .. t.item .. ": " .. before .. " -> " .. after) or tostring(what))
    return { ok = ok == true, item = t.item, before = before, after = after, error = (not ok) and tostring(what) or nil }
end
function R.stepChoice(a)
    if S.steps.choice then return { ok = false, error = "the test card is still out (" .. S.steps.choice.key .. "): answer it, or run choice_undo" } end
    local d = R.data()
    if d and d.card then return { ok = false, error = "a card of a real band is out" } end
    if not (API.has and API.has(CHOICE)) then return { ok = false, error = "nobody answers " .. CHOICE .. ": the village events are switched off or not started" } end
    local w, cal = R.world(), R.calendar()
    if not (w and cal) then return noGame() end
    local key = "test|" .. cal.day
    local sv = R.survey(w.p, w.r)
    local req = R.request(key, 2, "hard", 1, sv.free)
    req.title = tr("Families at the gate (a test)")
    req.b = tr("Turn them away")
    if a.go ~= true then
        return { ok = true, would = "one card asked of the village events: a message scroll, on their next turn", title = req.title, text = req.text, a = req.a, b = req.b,
            note = "add go = true to do it" }
    end
    Bridge.log("refugees: step choice_once: about to ask " .. CHOICE .. " for the test card " .. key)
    local yes, state = API.ask(CHOICE, req)
    if yes ~= true then
        R.note("choice_once", "not taken: " .. tostring(state))
        return { ok = false, error = "the village events did not take it: " .. tostring(state) }
    end
    S.steps.choice = { key = key, day = cal.day }
    S.lastAnswer = nil
    R.note("choice_once", key .. ": " .. tostring(state))
    return { ok = true, key = key, state = tostring(state), title = req.title,
        note = "a message scroll comes on the village events' next turn (events_status says when; none in a settlement of fewer than 15 people). Either answer changes nothing; refugees_status then shows it under testAnswer." }
end
function R.stepChoiceUndo()
    local t = S.steps.choice
    if not t then return { ok = true, note = "no test card is out" } end
    local yes, state = nil, nil
    if API.has and API.has(CHOICE) then yes, state = API.ask(CHOICE, { id = OWN, key = t.key, cancel = true }) end
    S.steps.choice = nil
    R.note("choice_undo", tostring(state))
    return { ok = yes == true, state = tostring(state) }
end
function R.stepGrow(a)
    if S.steps.grow then return { ok = false, error = "the test row is still on: run grow_undo first" } end
    local d = R.data()
    if d and d.band then return { ok = false, error = "a band is sheltered: its own row stands" } end
    if not R.rowsReady() then return { ok = false, error = "the approval rows are not there, or not proven yet (approval_rows_step): there is no road without them" } end
    local w, cal = R.world(), R.calendar()
    if not (w and cal) then return noGame() end
    local len = R.monthDays(cal.month)
    if cal.dom <= 2 or cal.dom >= len then
        local _, why = R.forbidden(cal.dom, 0, len)
        return { ok = false, refused = true, error = "not today: " .. tostring(why) }
    end
    local days = (len - cal.dom) + 4                                   -- past the next day 1 and its day change
    if a.go ~= true then                                               -- (nothing of the game is called without go, not even the read)
        return would("the game's monthly figure read (region:GetMonthlyPopChange); refused then if today is at one of the game's growth days; else the row \"" ..
            ROW.shelter .. "\" (+" .. C.ROW_SHELTER .. " Approval) asked of approval_rows for " .. w.key .. ", " .. days .. " days, and the figure read again")
    end
    Bridge.log("refugees: step grow_once: about to call GetMonthlyPopChange on " .. w.key)
    local before = R.monthly(w.r)
    local no, why = R.forbidden(cal.dom, before, len)
    if no then return { ok = false, refused = true, gameMonthlyFigure = before, error = "not today: " .. tostring(why) } end
    Bridge.log("refugees: step grow_once: about to ask approval_rows for '" .. ROW.shelter .. "' +" .. C.ROW_SHELTER .. " on " .. w.key .. " for " .. days .. " days")
    local approvalBefore = whole(w.r.Approval)
    local ok, row = R.row(w.key, ROW.shelter, C.ROW_SHELTER, days)
    if not ok then
        R.note("grow_once", "the row was not taken: " .. tostring(row))
        return { ok = false, error = "the row was not taken: " .. tostring(row) }
    end
    local after = R.monthly(w.r)
    local families = R.families(w.r)
    S.steps.grow = { region = w.key, day = cal.day, families = families, before = before, after = after, untilDay = cal.day + days }
    R.note("grow_once", w.key .. ": monthly figure " .. tostring(before) .. " -> " .. tostring(after) .. ", families " .. families)
    local lifted = before ~= nil and after ~= nil and after > before
    return { ok = true, region = w.key, figureBefore = before, figureAfter = after, lifted = lifted, families = families,
        approvalBefore = approvalBefore, approvalNow = whole(w.r.Approval), rowDays = days,
        gameNextGrowthDay = R.nextGrowthDay(cal.dom, after, len) or 1,
        note = lifted and "the figure rose: the game brings one more household itself on its next growth day, into a free finished home, if no family is homeless. Run look after that day."
            or "the figure did not rise: this village's approval is not near enough to one of the game's edges for a row of this size. No family will come that the month would not have brought anyway. Run look after the next day 1 all the same." }
end
function R.stepGrowUndo()
    local t = S.steps.grow
    if not t then return { ok = true, note = "no test row is on" } end
    Bridge.log("refugees: step grow_undo: about to ask approval_rows to end '" .. ROW.shelter .. "' on " .. t.region)
    R.rowEnd(t.region, ROW.shelter)
    local w = R.world(t.region)
    local now = w and R.families(w.r) or nil
    S.steps.grow = nil
    R.note("grow_undo", "the row is ended")
    return { ok = true, region = t.region, familiesThen = t.families, familiesNow = now, came = now and (now - t.families) or nil }
end
function R.step(a)
    a = type(a) == "table" and a or {}
    local step = a.step
    if step == nil then
        local list = {}
        for i, s in ipairs(R.STEPS) do list[i] = s[1] .. ": " .. s[2] end
        return { ok = true, steps = list, order = R.ORDER, proven = { monthly = PROVEN.monthly, choice = PROVEN.choice, feed = PROVEN.feed, road = PROVEN.road },
            note = "refugees_step { step = \"look\" }; a writing step wants go = true" }
    end
    if not (S.running and API) then return { ok = false, error = "the plugin is not running" } end
    if step == "look" then return R.stepLook() end
    if step == "arrivals_look" then return R.stepArrivals() end
    if step == "feed_once" then return R.stepFeed(a) end
    if step == "feed_undo" then return R.stepFeedUndo(a) end
    if step == "choice_once" then return R.stepChoice(a) end
    if step == "choice_undo" then return R.stepChoiceUndo() end
    if step == "grow_once" then return R.stepGrow(a) end
    if step == "grow_undo" then return R.stepGrowUndo() end
    return { ok = false, error = "no step named " .. tostring(step) }
end
function R.status()
    local ready, why = R.ready()
    local live, whyNot = R.live()
    local notProven = {}
    for _, k in ipairs({ "monthly", "choice", "feed", "road" }) do if PROVEN[k] ~= true then notProven[#notProven + 1] = k end end
    local out = { ok = true, plugin = OWN, running = S.running == true, ready = ready, working = live == true, why = (live ~= true) and (whyNot or why) or nil,
        proven = { monthly = PROVEN.monthly, choice = PROVEN.choice, feed = PROVEN.feed, road = PROVEN.road },
        notProven = #notProven > 0 and table.concat(notProven, ", ") or "nothing",
        wouldDo = "With everything proven: for a reason in the world (a flood, a frost, a failed harvest of severity 2 or more; a fight with " .. C.BATTLE_FALLEN ..
            " fallen; a region that changed its lord), with an even chance, never in the first year and at most once in the years set, one to three families ask for shelter on the village events' card. Taken in, each eats " ..
            C.FOOD_AT_ONCE .. " food at once and " .. C.FOOD_TEN_DAYS .. " in ten days until the game's own growth step has brought it into a free home; the row \"" .. ROW.shelter ..
            "\" (+" .. C.ROW_SHELTER .. ") stands meanwhile, or \"" .. ROW.crowded .. "\" (-" .. C.ROW_CROWDED .. ") while homes are too few; after " .. C.STAY_DAYS ..
            " days the rest go on. Turned away: \"" .. ROW.turned .. "\" (-" .. C.ROW_TURNED .. ") for " .. C.TURNED_DAYS .. " days. No family is ever made by a call of this plugin.",
        approvalRowsReady = R.rowsReady(), villageEventsThere = (API and API.has and API.has(CHOICE)) == true,
        testCard = S.steps.choice and S.steps.choice.key or nil, testAnswer = S.lastAnswer, testRow = S.steps.grow, feedTest = S.steps.feed,
        lastStep = S.lastStep, lastError = S.lastError or "none" }
    local d, cal = R.data(), R.calendar()
    if d then
        out.reason, out.lastBandDay, out.last, out.recent = d.reason, d.lastBand, d.last, d.recent
        if d.card then out.card = { key = d.card.key, page = d.card.page, families = d.card.families, asked = d.card.asked, state = d.card.state } end
        if d.band then
            local b = d.band
            out.band = { families = b.families, housed = b.settled, waiting = b.families - b.settled, since = b.since, untilDay = b.untilDay, region = b.region,
                foodEaten = b.eaten, wentHungry = b.hungry, row = b.row and ROW[b.row] or "none", rowWhy = b.rowWhy }
        end
        if cal and live == true then
            local okw, w = pcall(R.world)
            if okw and w then
                local may, whyNo = R.mayCome(d, R.families(w.r), cal.day)
                out.bandMayComeToday = may
                out.whyNoBand = whyNo
            end
        end
    end
    return out
end

if Bridge.TESTKIT then S.test = { R = R, PROVEN = PROVEN, C = C, ROW = ROW, TEXT = TEXT } end      -- (for the desk tests of tools\testkit: seen only there)

-- ---------------------------------------------------------------- the plugin
local function guarded(what, fn)
    return function(...)
        local ok, e = pcall(fn, ...)
        if not ok then S.lastError = what .. ": " .. tostring(e) end
    end
end
return {
    name = OWN,
    title = "Refugees",
    version = "0.1.0",
    api = "1",
    about = "Now and then, after a flood, a hard frost or fighting nearby, families ask your village for shelter. Take them in and they eat from your stores until a home stands free; turn them away and the village remembers.",
    author = "Domesday",

    -- the game's numbers this file holds (checked before the plugin starts): the stores, and what people eat
    enums = {
        { "EBuildingType", "Granary_Lv1", 80 }, { "EBuildingType", "Granary_Lv2", 68 },
        { "EBuildingType", "Storehouse_Lv1", 72 }, { "EBuildingType", "Storehouse_Lv2", 99 },
        { "EItemType", "RyeBread", 170 }, { "EItemType", "WheatBread", 172 }, { "EItemType", "Berries", 171 }, { "EItemType", "mushrooms", 279 },
        { "EItemType", "SmallGame", 330 }, { "EItemType", "Venison", 331 }, { "EItemType", "Eggs", 220 }, { "EItemType", "fish", 30 },
        { "EItemType", "apples", 296 }, { "EItemType", "Carrots", 337 }, { "EItemType", "Cabbages", 338 }, { "EItemType", "Beetroots", 339 },
        { "EItemType", "sausage", 320 }, { "EItemType", "smokedfish", 323 }, { "EItemType", "Mutton", 332 }, { "EItemType", "Chevon", 333 },
        { "EItemType", "Pork", 334 }, { "EItemType", "Beef", 335 }, { "EItemType", "ChickenMeat", 336 }, { "EItemType", "Cheese", 348 },
    },

    -- (out of the game's Settings until every part is proven in play: a switch that does nothing is not shown)
    settings = {
        ENABLED = { type = "bool", default = true, hide = not R.ready(),
            text = "Families may ask your village for shelter after a calamity or fighting nearby. Off: none come, and none who wait are fed." },
        YEARS_BETWEEN = { type = "number", default = 1.5, min = 1, max = 4, step = 0.5, unit = "years", order = 1, hide = not R.ready(),
            label = "Years between two bands", text = "At least this many game years pass between two bands of refugees." },
        MAX_FAMILIES = { type = "number", default = 3, min = 1, max = 3, step = 1, order = 2, hide = not R.ready(),
            label = "Families in a band, at most", text = "A band is one to three families, by the size of your village; never more than this." },
    },

    start = function(api)
        API = api
        S.running = true
        api.command("step", function(args)
            local ok, r = pcall(R.step, args)
            if ok then return r end
            S.lastError = "step: " .. tostring(r)
            return { ok = false, error = tostring(r) }
        end)
        api.command("status", function() return R.status() end)
        -- (each of these returns at once while a switch of PROVEN is false; the answer to the step's own test card is
        -- the one thing heard before that)
        api.on("events.answered", guarded("answer", R.answered))
        api.on("weather.calamity", guarded("calamity", R.onCalamity))
        api.on("battle.ended", guarded("battle", R.onBattle))
        api.onDay(guarded("day", R.day))
    end,

    -- a save was loaded: the record is that save's now; a manual step's notes belong to the game left behind
    reloaded = function(api)
        API = api
        S.steps = {}
        S.lastAnswer = nil
    end,

    -- stopped. Switched off for good (the loader marks that before it calls stop): a card that is out is taken back and
    -- a step's test card and test row with it. (Our rows are ended by approval_rows itself when their owner stops.)
    stop = function(api)
        local P = Bridge.G and Bridge.G.plug
        local forGood = type(P) == "table" and type(P.off) == "table" and P.off[OWN] == true
        if forGood then
            pcall(function()
                local d = R.data()
                if d and d.card and api.has and api.has(CHOICE) then api.ask(CHOICE, { id = OWN, key = d.card.key, cancel = true }) end
                if S.steps.choice then R.stepChoiceUndo() end
                if S.steps.grow then R.stepGrowUndo() end
            end)
            S.steps = {}
        end
        S.running = false
        API = nil
    end,
}
