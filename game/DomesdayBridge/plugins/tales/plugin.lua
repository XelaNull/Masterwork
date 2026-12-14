-- Tales: branching quests and negotiations with characters who remember you (built-in plugin, 2026-12-05).
-- Design: game\research\quest_system_design.md (section 7 is the build plan). What this file does:
--   * the ledger (flags, characters, tales in hand, timers, what was said) kept in api.store, so it follows the save;
--   * the evaluator (engine.lua: the prototype's tales.lua) and the book (book\*.lua, plain data);
--   * the village's state for the tales' conditions, from reads the mod already uses (calendar, population,
--     buildings, silver, regional wealth, influence, the king's favour, stock of a good, the retinue);
--   * commands to begin a tale, read its scene, answer it, run follow-ups, and a dry run on a copy.
-- Since 0.2.0 (2026-12-13, phases 2 to 5 of the plan as far as a desk allows; NOTHING BELOW HAS RUN IN THE GAME YET):
--   * OUTCOMES: what an answer costs and brings is made in the game, each kind through the call the mod has already
--     proven for it (the table MAKE below names the proof of each). A kind with no proven call is only written down
--     (the record says why). Setting OUTCOMES_REAL.
--   * SHOWN AND ANSWERED: a scene is shown on the village events' own card, by asking the events plugin for it
--     (service "events.choice", answer on the bus as "events.answered"). No card, window or letter of the tales' own.
--     The card has two buttons, a scene two to seven answers: the first button is one answer, the second turns to the
--     others ("Something else"), and the last page holds the last two. A scene that came due by itself waits for the
--     village events' own next turn and takes it (their spacing, their count); only what follows the player's own
--     click (the other answers, the next scene of the same talk, the reply's card when that is switched on) comes
--     without a turn. "Without a turn" is not "at once": the village events tell an answer from their own tick, 0 to
--     6 seconds after the click, and raise a following card 6 to 12 seconds after it.
--     The village events have no turns in a settlement of fewer than 15 people (their MIN_PEOPLE): a scene that
--     waits for a turn keeps waiting there, with no days counted against it. tales_status says so.
--     WHILE NOBODY ANSWERS "events.choice" (the village events switched off, or not started yet) NOTHING IS SHOWN:
--     the tales then stand still (no clock runs on a scene nobody could see) and none begins by itself.
--     tales_status says so.
--   * THE REPLY (setting TELL_REPLY, OFF by default since 2026-12-13: the owner's rule is that the player already
--     gets too many messages). What was said to an answer is kept in the record (the ledger's log, the outcomes,
--     tales_status: recent); when the tale goes straight on it is told first on the next scene's own card. Only
--     with the setting on does a tale that rests or ends send one more card for it.
--   * SWITCHED OFF OR STOPPED: the card asked of the village events is taken back through their own cancel, so that
--     none is shown with nobody listening; it stays in the record and is asked for again when the tales run again.
--     A stop that is only a restart (a changed setting, a changed file) leaves the card where it is.
--   * BEGINNING BY ITSELF (setting BEGIN_BY_ITSELF, off until a watched live test): at most MAX_OPEN tales in hand
--     (one), never in a game's first season, never while a tale could not be shown, one card at a time.

local DIR = Bridge.dir .. "plugins/tales/"
local BOOK = {                               -- book\<name>.lua, in this order (no folder listing in the game's Lua)
    "wendreda", "goat", "tibb_wedding", "swans", "odo_grievance",         -- the first tale to describe a character gives his description
    "miller", "bell", "ghost", "pig", "well", "hermit",                   -- the village
    "fair", "wat_meg", "misrule", "harvest", "plough", "visitation",      -- the year's turning, and long threads
    "boundary", "hawk", "survey", "knight", "paychest", "butts",          -- lords, the Crown, companies
}
local SEASONS = { [0] = "winter", [1] = "spring", [2] = "summer", [3] = "autumn" }
local SERVICE = "events.choice"              -- the village events' card, asked for by another plugin (see the note at askCard)
local ASKER = "tales"                        -- who asks, in that service and in its answer
local MORE = "@more"                         -- a button that turns to the scene's other answers
local SEASON_DAYS = 91                       -- no tale begins by itself in a game's first season
local RETRY_DAYS = 5                         -- a card the game would not show is asked for again after this many days
local SAID_DAYS = 15                         -- a card of news left unread this long is put away (the events' own rule)
local STOP_CANCEL_MS = 5000                  -- a stop not followed by a start within this time is a real switching off
local SMALL_VILLAGE = 15                     -- the village events' MIN_PEOPLE: below it their deck has no turns (status only)
-- kept across restarts of the plugin within one game run: is it running? (a stop asks this a few seconds later)
Bridge.G.tales = Bridge.G.tales or {}
local RUN = Bridge.G.tales
-- goods the tales may move, by the game's numbers (the village events' list; 147 and 8 are leftovers, never used),
-- and which of them are kept in a granary (the events' FOOD); the stores' building numbers (events, companies)
local ITEM = { [6] = "Tools", [12] = "Linen", [16] = "Timber", [18] = "Herbs", [28] = "Ale", [141] = "Honey",
    [172] = "Wheat Bread", [216] = "Firewood", [330] = "Small Game", [335] = "Beef" }
local IN_GRANARY = { [18] = true, [28] = true, [141] = true, [172] = true, [330] = true, [335] = true }
local STOREHOUSES = { [72] = true, [99] = true }
local GRANARIES = { [80] = true, [68] = true }

-- the engine and the tales get only plain Lua: no game, no files, no globals of the mod
local function sandbox()
    return { math = math, string = string, table = table, pairs = pairs, ipairs = ipairs, next = next, type = type,
        tostring = tostring, tonumber = tonumber, select = select, error = error, pcall = pcall, assert = assert,
        setmetatable = setmetatable, getmetatable = getmetatable, rawget = rawget, rawset = rawset, rawequal = rawequal }
end

local API = nil
local S = { texts = {}, problems = {} }      -- this run only: the loaded engine and book, and what loading said

-- the plugin's own words in the player's language (the tales' words go through the engine's T.translate below)
local function tr(s, a)
    local D = Bridge.Domesday
    if D and D.t then local ok, r = pcall(D.t, s, a, "tales"); if ok and type(r) == "string" then return r end end
    if type(s) ~= "string" then return s end
    return (s:gsub("{([%w_]+)}", function(k) local v = a and a[k]; if v ~= nil then return tostring(v) end return nil end))
end

-- (re)load the engine and the book whenever one of their files changed
-- keep = true (the day's work): the book as it is loaded, without reading its 24 files again to see whether one
-- changed; a command, or the plugin starting, still looks.
local function loadBook(keep)
    if keep and S.T and S.B then return S.T, S.B end
    local changed = false
    local function read(key, path)
        local text = Bridge.readFile(path)
        if text ~= S.texts[key] then S.texts[key] = text; changed = true end
        return text
    end
    local engineText = read("engine", DIR .. "engine.lua")
    local tales = {}
    for _, id in ipairs(BOOK) do tales[id] = read(id, DIR .. "book/" .. id .. ".lua") end
    if not changed and S.T and S.B then return S.T, S.B end
    S.T, S.B, S.loadError, S.problems = nil, nil, nil, {}
    if not engineText then S.loadError = "engine.lua is missing"; return nil end
    local chunk, err = load(engineText, "=tales_engine", "t", sandbox())
    if not chunk then S.loadError = "engine: " .. tostring(err); return nil end
    local ok, T = pcall(chunk)
    if not ok or type(T) ~= "table" then S.loadError = "engine: " .. tostring(T); return nil end
    local stories = {}
    for _, id in ipairs(BOOK) do
        local text = tales[id]
        if not text then
            S.problems[#S.problems + 1] = "book\\" .. id .. ".lua is missing"
        else
            local c, e = load(text, "=tale_" .. id, "t", {})
            local okc, story = false, e
            if c then okc, story = pcall(c) end
            if okc and type(story) == "table" then stories[#stories + 1] = story
            else S.problems[#S.problems + 1] = id .. ": " .. tostring(story) end
        end
    end
    local okb, B = pcall(T.book, stories)
    if not okb then S.loadError = "book: " .. tostring(B); return nil end
    local okv, problems = pcall(T.validate, B)
    for _, p in ipairs(okv and problems or { "validate: " .. tostring(problems) }) do S.problems[#S.problems + 1] = p end
    -- the tales' words in the player's language (the Domesday i18n layer, domain "tales"; the English where none)
    T.translate = function(text)
        local D = Bridge.Domesday
        if D and D.t then return D.t(text, nil, "tales") end
        return text
    end
    S.T, S.B = T, B
    return T, B
end

-- ---------------------------------------------------------------- the record that follows the save
local function data()
    local d = API.store.get()
    d.ledger = type(d.ledger) == "table" and d.ledger or {}
    d.world = type(d.world) == "table" and d.world or {}         -- what the answers brought: made in the game, or only written down (why)
    d.recent = type(d.recent) == "table" and d.recent or {}      -- follow-ups and silences, newest last
    d.said = type(d.said) == "table" and d.said or {}            -- replies still to be shown as a card of news, oldest first
    d.bands = type(d.bands) == "table" and d.bands or {}         -- the company a tale is about, kept for as long as the tale is told
    -- also: d.card (the one card asked of the village events), d.next (the card to ask for after the player's own
    -- click), d.clock (the scene whose days to answer are running: it is on the player's screen), d.retry, d.serial,
    -- d.firstSeen (the first day the tales saw of this game)
    return d
end
local function remember(list, item, keep)
    list[#list + 1] = item
    while #list > (keep or 30) do table.remove(list, 1) end
end

-- ---------------------------------------------------------------- the village as the tales see it (reads only)
local valid = Bridge.valid or function(o) if o == nil then return false end local ok, v = pcall(function() return o:IsValid() end) return ok and v == true end
local function clamp(v, lo, hi) if v < lo then return lo elseif v > hi then return hi end return v end
local function signed(n) return (n > 0 and "+" or "") .. tostring(n) end
-- the player's own pawn in the map (never the controller's pawn: that is a villager while the player walks about)
local function me()
    local p = Bridge.playerPawn and Bridge.playerPawn(true) or nil
    return valid(p) and p or nil
end
local function homeRegion(pawn)
    local name = valid(pawn) and pawn:GetFullName() or nil
    if not name then return nil end
    local best, people = nil, -1
    for _, r in ipairs(FindAllOf("BP_Region_C") or {}) do
        if valid(r) then
            pcall(function()
                local own = r.ownerPawn
                if valid(own) and own:GetFullName() == name then
                    local n = tonumber(r:getNumTotalPopulation()) or 0
                    if n > people then best, people = r, n end
                end
            end)
        end
    end
    return best
end
-- another lord by his name (the companies' way: an AI pawn of the map that is no bandit's)
local function lordNamed(name)
    for _, p in ipairs(FindAllOf("PawnCPP") or {}) do
        if valid(p) then
            local hit = false
            pcall(function()
                if p.isAI ~= true or not p:GetFullName():find("PersistentLevel", 1, true) then return end
                local arr = p.traits
                for i = 1, #arr do if arr[i]:ToString() == "bandit" then return end end
                if p.lordsName:ToString() == name then hit = true end
            end)
            if hit then return p end
        end
    end
    return nil
end
-- the state table the engine reads. vars: what a command adds (a band, a lord) for tales that need one.
local function gameState(vars)
    local cal = API.view.calendar()
    if not cal then return nil, "no game running (the calendar is not there)" end
    local s = { day = tonumber(cal.daysTotal) or 0, month = tonumber(cal.month) or 1, season = SEASONS[tonumber(cal.season) or 1] or "spring" }
    local pop = API.view.population()
    s.people = (pop and tonumber(pop.total)) or 0
    s.scale = clamp(s.people / 40, 0.5, 3)
    local pawn = me()
    s.silver, s.influence, s.favour, s.wealth = 0, 0, 0, 0
    if pawn then
        pcall(function() s.silver = tonumber(pawn.silver) or 0 end)
        pcall(function() s.influence = tonumber(pawn.influence) or 0 end)
        pcall(function() s.favour = tonumber(pawn.kingsFavour) or 0 end)
    end
    local region = homeRegion(pawn)
    -- (no English stand-in for the village's name: with none the engine says "the village" in the player's language)
    if region then
        pcall(function() s.wealth = tonumber(region.regionalWealth) or 0 end)
        pcall(function() s.village = region.regionName:ToString() end)
    end
    -- a good's stock is read when a tale asks for it, not before
    s.goods = setmetatable({}, { __index = function(t, item)
        local n = 0
        if region then pcall(function() n = tonumber(region:getStockOfGood(tonumber(item), false, false)) or 0 end) end
        rawset(t, item, n)
        return n
    end })
    s.buildings = {}
    for _, b in ipairs(API.view.buildings() or {}) do
        if b.built ~= false then s.buildings[b.type] = (s.buildings[b.type] or 0) + 1 end
    end
    s.retinue = 0
    pcall(function() s.retinue = #(Bridge.retinueUnits() or {}) end)
    s.honour = 50                                -- (the good name is diplomacy's; not read yet: no tale tests it)
    -- a lord's friendship is read when a tale asks for it (the game's own number: getRelationsWith, diplomacy's read)
    s.lords = setmetatable({}, { __index = function(t, name)
        local n = 0
        local lord = pawn and type(name) == "string" and lordNamed(name) or nil
        if lord then pcall(function() n = tonumber(pawn:getRelationsWith(lord)) or 0 end) end
        rawset(t, name, n)
        return n
    end })
    if type(vars) == "table" then
        if type(vars.band) == "table" then s.band = vars.band end
        if type(vars.lords) == "table" then s.lords = vars.lords end
    end
    local d = data()
    s.ledger = d.ledger
    if not s.ledger.seed then s.ledger.seed = tostring(Bridge.levelName and Bridge.levelName() or "domesday") .. "|" .. s.day end
    -- "co.camped": a company camps by the village with your welcome (the companies mod's records, read each time).
    -- Only when the companies mod answers; a tale run by hand with flags set keeps them when it does not.
    if API.has and API.has("companies.camped") then
        local okC, band = pcall(API.ask, "companies.camped")
        s.ledger.flags = type(s.ledger.flags) == "table" and s.ledger.flags or {}
        if okC and type(band) == "table" then
            s.ledger.flags["co.camped"] = band.key
            -- (no English stand-ins for title and captain: with none the engine says them in the player's language)
            s.camped = { key = tostring(band.key), title = band.title and tostring(band.title) or nil, regard = tonumber(band.regard) or 0 }
            if not s.band then s.band = s.camped end
        elseif okC then
            s.ledger.flags["co.camped"] = nil
        end
    end
    s.given = s.band                             -- the company this look began with (bandFor puts it back)
    return s
end

local function setPace(T)
    T.pace.maxOpen = math.floor(clamp(tonumber(API.settings.MAX_OPEN) or 1, 1, 3))
    T.pace.gapDays = tonumber(API.settings.GAP_DAYS) or 40
    T.pace.firstDay = math.max(SEASON_DAYS, math.floor(tonumber(API.settings.FIRST_DAY) or 0))
end
local function ready(vars, keep)
    local T, B = loadBook(keep)
    if not T then return nil, nil, nil, S.loadError or "the tales could not be loaded" end
    setPace(T)
    local s, why = gameState(vars)
    if not s then return nil, nil, nil, why end
    return T, B, s
end
local function deepCopy(v, seen)
    if type(v) ~= "table" then return v end
    seen = seen or {}
    if seen[v] then return seen[v] end
    local out = {}
    seen[v] = out
    for k, x in pairs(v) do out[deepCopy(k, seen)] = deepCopy(x, seen) end
    return out
end
-- a stand-in company for a tale that needs one (args.band = "crazy_goose" or a table { key, title, captain, regard })
-- A band given once (when its tale opens) is kept in the record (d.bands[key]), so later answers, scenes and the
-- matters page still name it; with no band in args, the tale's own band (its thread's vars.band) is used.
local function bandVars(args)
    local d = data()
    local b = args and args.band
    if b == nil then
        local threads = d.ledger.threads or {}
        local th = args and args.tale and threads[tostring(args.tale)]
        local key = th and th.vars and th.vars.band
        if not key then
            for _, t in pairs(threads) do if t.status == "open" and t.vars and t.vars.band then key = t.vars.band; break end end
        end
        local kept = key and d.bands[key]
        if not kept then return nil end
        return { band = kept }
    end
    if type(b) == "string" then b = d.bands[b] or { key = b } end
    if type(b) ~= "table" then return nil end
    local band = { key = tostring(b.key or "company"), title = b.title and tostring(b.title) or nil,
        captain = b.captain and tostring(b.captain) or nil, regard = tonumber(b.regard) or 0 }
    d.bands[band.key] = band
    return { band = band }
end
-- the company one tale is about, for the scene that is read next: the camped company when the tale is about that
-- one (its regard is the companies' own, fresh), else the one kept with the tale, else what this look began with
local function bandFor(d, s, tid)
    local th = (d.ledger.threads or {})[tid]
    local key = th and th.vars and th.vars.band
    local kept = key and d.bands[key] or nil
    if kept and s.camped and s.camped.key == key then s.band = s.camped
    elseif kept then s.band = kept
    else s.band = s.given end
end

-- ---------------------------------------------------------------- outcomes: what an answer costs and brings, made in the game
-- Every kind of change goes through the one call the mod has already proven for it in the live game; the place of
-- the proof stands beside each. Nothing here is a new kind of call. A change with no proven call is not made: it is
-- written down with the reason (d.world, tales_status) and the tale goes on.
-- Each MAKE.<op>(w, op, tid) returns: words for the player (nil when nothing changed), and, when the change could NOT
-- be made, why. w = { me = the player's pawn, meName, region = the home region }.
local function worldNow()
    local pawn = me()
    if not pawn then return nil end
    local okN, name = pcall(function() return pawn:GetFullName() end)
    local region = okN and homeRegion(pawn) or nil
    if not region then return nil end
    return { me = pawn, meName = name, region = region }
end
local function stockOf(w, item)
    local ok, n = pcall(function() return tonumber(w.region:getStockOfGood(item, false, false)) end)
    return (ok and n and n > 0) and math.floor(n) or 0
end
-- a finished granary or storehouse of the player's in the home region (the village events' storeFor)
local function storeFor(w, granary)
    local kinds, found = granary and GRANARIES or STOREHOUSES, nil
    local okr, regionName = pcall(function() return w.region:GetFullName() end)
    for _, b in ipairs(FindAllOf("SMBuildingMaster") or {}) do
        if not found and valid(b) then
            pcall(function()
                local own = b.ownerPawn
                if not (valid(own) and own:GetFullName() == w.meName and kinds[tonumber(b.Data.bType) or -1]) then return end
                if b.Data.constructed == false then return end
                if okr then
                    local reg = b.Region
                    if valid(reg) and reg:GetFullName() ~= regionName then return end
                end
                found = b
            end)
        end
    end
    return found
end
local function itemWords(item) return tr(ITEM[item] or "goods") end
-- influence and the king's favour: whole numbers on the pawn, never below 0; what is said is what really changed
local function standing(w, field, delta, words)
    local have = 0
    pcall(function() have = math.floor(tonumber(w.me[field]) or 0) end)
    local now = math.max(0, math.floor(have + (tonumber(delta) or 0)))
    if now == have then return nil end
    local ok, e = pcall(function() w.me[field] = now end)
    if not ok then return nil, tostring(e) end
    return tr(words, { n = signed(now - have) })
end
local MAKE = {}
-- silver: pawn:changeSilver(n), never more than is there (events `apply`; diplomacy `giveSilver`)
function MAKE.silver(w, op)
    local n = math.floor(tonumber(op[2]) or 0)
    local have = 0
    pcall(function() have = math.floor(tonumber(w.me.silver) or 0) end)
    if n < 0 then n = -math.min(-n, math.max(0, have)) end
    if n == 0 then return nil end
    local ok, e = pcall(function() w.me:changeSilver(n) end)
    if not ok then return nil, tostring(e) end
    return tr("{n} Silver", { n = signed(n) })
end
-- regional wealth: region.regionalWealth = n, never below 0 (events `apply`; companies; breed_release)
function MAKE.wealth(w, op)
    local have = 0
    pcall(function() have = math.floor(tonumber(w.region.regionalWealth) or 0) end)
    local now = math.max(0, math.floor(have + (tonumber(op[2]) or 0)))
    if now == have then return nil end
    local ok, e = pcall(function() w.region.regionalWealth = now end)
    if not ok then return nil, tostring(e) end
    return tr("{n} Regional Wealth", { n = signed(now - have) })
end
-- goods in: store:addToInventory({ Type, amt }) on a finished store of the home region (events `apply`, lever
-- store.give); with no such store their worth goes to the village instead, as the village events do it.
-- goods out: region:consumeGood(item, n, store, false, true, false), never more than is there, measured by the stock
-- before and after (companies `apply`, their step take_goods; lever store.take)
function MAKE.goods(w, op)
    local item, n = math.floor(tonumber(op[2]) or 0), math.floor(tonumber(op[3]) or 0)
    if n == 0 then return nil end
    if not ITEM[item] then return nil, "goods number " .. item .. " is not among those the tales may move" end
    local store = storeFor(w, IN_GRANARY[item] == true)
    if n > 0 then
        if not store then
            local have = 0
            pcall(function() have = math.floor(tonumber(w.region.regionalWealth) or 0) end)
            local ok, e = pcall(function() w.region.regionalWealth = have + n end)
            if not ok then return nil, tostring(e) end
            return tr("+{n} Regional Wealth (no store for the {item})", { n = n, item = itemWords(item) })
        end
        local ok, e = pcall(function() store:addToInventory({ Type = item, amt = n }) end)
        if not ok then return nil, tostring(e) end
        return tr("{n} {item}", { n = signed(n), item = itemWords(item) })
    end
    local before = stockOf(w, item)
    local want = math.min(-n, before)
    if want <= 0 then return nil end                             -- nothing there to take: nothing changes
    if not store then return nil, "no finished store of yours to take the " .. ITEM[item] .. " from" end
    local ok, e = pcall(function() w.region:consumeGood(item, want, store, false, true, false) end)
    if not ok then return nil, tostring(e) end
    local taken = math.max(0, math.min(want, before - stockOf(w, item)))
    if taken <= 0 then return nil, "the stores gave up none of the " .. ITEM[item] end
    return tr("{n} {item}", { n = signed(-taken), item = itemWords(item) })
end
-- influence: pawn.influence = n (events `apply`, diplomacy, companies, fair_fight)
function MAKE.influence(w, op) return standing(w, "influence", op[2], "{n} Influence") end
-- the king's favour: pawn.kingsFavour = n (events `apply`, claims)
function MAKE.favour(w, op) return standing(w, "kingsFavour", op[2], "{n} King's Favor") end
-- the player's good name with the lords: diplomacy's own number, through its service (events `apply`)
function MAKE.honour(w, op)
    local n = tonumber(op[2]) or 0
    if n == 0 then return nil end
    if not (API.has and API.has("lords.goodName")) then return nil, "nobody keeps your good name (Lords and letters is off)" end
    local ok, e = pcall(API.ask, "lords.goodName", n)
    if not ok then return nil, tostring(e) end
    return tr("{n} to your good name", { n = signed(n) })
end
-- the retinue's experience: the core's own record of the retinue, through its service (events `apply`)
function MAKE.retinue(w, op)
    local x = tonumber(op[2]) or 0
    if x == 0 then return nil end
    if x < 0 then return nil, "the tales never take experience away" end
    if not (API.has and API.has("retinue.grant")) then return nil, "the retinue's record does not answer" end
    local ok, n = pcall(API.ask, "retinue.grant", x)
    if not ok then return nil, tostring(n) end
    n = tonumber(n) or 0
    if n <= 0 then return nil end                                -- no retainers: nobody to learn anything
    return n == 1 and tr("+{n} experience for 1 retainer", { n = x }) or tr("+{n} experience for {k} retainers", { n = x, k = n })
end
-- one lord's friendship: pawn:changeRelations(lord, n) (diplomacy `addFriend`; companies `apply`, by the lord's name)
function MAKE.lord(w, op)
    local name, n = tostring(op[2] or ""), tonumber(op[3]) or 0
    if n == 0 then return nil end
    local lord = lordNamed(name)
    if not lord then return nil, "no lord called " .. name .. " in this game" end
    local ok, e = pcall(function() w.me:changeRelations(lord, n + 0.0) end)
    if not ok then return nil, tostring(e) end
    return tr("{n} friendship with {lord}", { n = signed(n), lord = name })
end
-- a company's goodwill: the companies' own record, through their service "companies.goodwill"(band, delta, why)
-- (the Travelling companies plugin, since 2026-12-13: true and what it did, or false and why; records only). While
-- nobody answers it (that plugin is off) the change is only written down.
function MAKE.band(w, op, tid)
    local n = tonumber(op[2]) or 0
    if n == 0 then return nil end
    local th = (data().ledger.threads or {})[tid]
    local key = th and th.vars and th.vars.band
    if not key then return nil, "the tale names no company" end
    if not (API.has and API.has("companies.goodwill")) then return nil, "nobody keeps a company's goodwill (Travelling companies is off: companies.goodwill)" end
    local ok, yes, why = pcall(API.ask, "companies.goodwill", key, n, "the tale " .. tostring(tid))
    if not ok then return nil, tostring(yes) end
    if yes == nil then return nil, "the companies gave no answer (companies.goodwill)" end
    if yes == false then return nil, "the companies did not take it: " .. tostring(why) end
    return nil                                                   -- (no words: a company's regard shows in how it speaks)
end
-- Make the world changes one answer (or one silence) asked for. Returns the words of what really changed, for the
-- player, and the changes that were only written down, each with its reason.
local function outcomes(d, s, tid, ops, how)
    local did, held = {}, {}
    if type(ops) ~= "table" or #ops == 0 then return did, held end
    local real = API.settings.OUTCOMES_REAL ~= false
    local w = real and worldNow() or nil
    local lines = {}
    for i, op in ipairs(ops) do
        local words = {}
        for k, v in ipairs(op) do words[k] = tostring(v) end
        lines[i] = table.concat(words, " ")
    end
    if real and w then API.log("outcomes of " .. tostring(tid) .. " (" .. tostring(how) .. "): " .. table.concat(lines, "; ")) end
    for i, op in ipairs(ops) do
        local rec = { day = s.day, tale = tid, how = how, op = lines[i] }
        local fn = MAKE[op[1]]
        if not real then rec.why = "outcomes are switched off"
        elseif not w then rec.why = "no settlement of yours was found"
        elseif not fn then rec.why = "no proven way to make it"
        else
            local ok, said, why = pcall(fn, w, op, tid)
            if not ok then rec.why = tostring(said)
            elseif why then rec.why = tostring(why)
            else
                rec.made = true
                if said then rec.said = said; did[#did + 1] = said end
            end
        end
        if not rec.made then held[#held + 1] = lines[i] .. " (" .. tostring(rec.why) .. ")" end
        remember(d.world, rec, 60)
    end
    return did, held
end

-- ---------------------------------------------------------------- shown and answered: the village events' own card
-- THE CONTRACT with the events plugin (it offers this since 2026-12-13; the tales stand still while it does not
-- answer). How the real service keeps it, for whoever reads the states below:
--   * "shown" is said only once the game lists the card for the player; until then it is "queued", also while the
--     card is being raised. The days to answer are counted from "shown".
--   * an answer is told from the events' tick, 0 to 6 seconds after the click; a card that follows comes 6 to 12
--     seconds after it.
--   * a card that waits for the deck's turn keeps waiting in a settlement of fewer than 15 people (no turns there).
--   * "one at a time" is per asker: the tales have one card with the events, whatever other askers have.
--   ok, state = ask("events.choice", { id = "tales", key, title, text, a, b, follows, days })
--       a, b: the two buttons' words; no b: a card of news with one button (a: its words, or the events' own).
--       follows = true: it follows the player's own click (shown as soon as nothing else waits); otherwise it waits
--       for the village events' next turn and takes it. days: put away unanswered after this many game days.
--       Asking again with the same key changes nothing and tells how it stands: true, "queued" | true, "shown";
--       false, why when it is not taken. { id, key, cancel = true } takes it back.
--   the answer, on the bus: "events.answered" { id = "tales", key, choice = "a" | "b" | "silent" | "unshown", day }
-- One card is asked for at a time (d.card), whatever the number of tales.
local function canShow()
    if API.settings.SHOW_IN_GAME == false then return false, "showing tales in the game is switched off" end
    if not (API.has and API.has(SERVICE)) then return false, "the village events offer no way to show it yet (" .. SERVICE .. ")" end
    return true
end
-- what silence does to a scene, in the words of the village events' own closing line
local function silenceWords(T, B, s, tid, node)
    if node.haggle then return tr("the haggling ends") end
    if type(node.silent) == "string" then
        for _, c in ipairs(node.choices or {}) do
            if c.id == node.silent then return tr("as if you chose \"{label}\"", { label = T.render(B, s, tid, c.label) }) end
        end
    elseif type(node.silent) == "table" then
        return tr("the matter settles itself")
    end
    return tr("the matter lapses")
end
-- The card of the scene that waits in a tale: its request for the events plugin and what its buttons mean.
-- page: which of the open answers stands on the first button. lead: what was said to the last answer, when the tale
-- went straight on (told first, on the same card). Returns nil and why when there is nothing to show.
local function sceneCard(T, B, d, s, tid, page, lead, follows)
    bandFor(d, s, tid)
    local sc = T.scene(B, s, tid)
    if not sc then return nil, "nothing waits in " .. tostring(tid) end
    local open, closed = {}, {}
    for _, c in ipairs(sc.choices or {}) do if c.ok then open[#open + 1] = c else closed[#closed + 1] = c end end
    if #open == 0 then return nil, "no answer is open to you" end
    local pages = math.max(1, #open - 1)
    page = math.floor(clamp(tonumber(page) or 1, 1, pages))
    local a, b = open[page], nil
    if #open > 1 then b = (page == pages) and open[page + 1] or MORE end
    local th = d.ledger.threads[tid]
    local node = B.stories[tid].nodes[sc.node] or {}
    -- the days left to answer: all of them until the card has been on the player's screen (d.clock)
    local left = tonumber(sc.answerDays) or 30
    local ck = d.clock
    if ck and ck.tale == tid and ck.node == sc.node then left = math.max(1, left - (s.day - (tonumber(ck.from) or s.day))) end
    local parts = {}
    if type(lead) == "string" and lead ~= "" then parts[#parts + 1] = lead end
    parts[#parts + 1] = sc.text
    local aside = {}
    if sc.speakerName and sc.moodWords then aside[#aside + 1] = tr("{name} is {mood}.", { name = sc.speakerName, mood = sc.moodWords }) end
    if sc.quip then aside[#aside + 1] = sc.quip end
    if #aside > 0 then parts[#parts + 1] = table.concat(aside, " ") end
    if #sc.recall > 0 then parts[#parts + 1] = tr("You recall: {what}", { what = sc.recall[#sc.recall] }) end
    if #open > 2 then
        local lines = { tr("You may answer:") }
        for i, c in ipairs(open) do lines[#lines + 1] = i .. ". " .. tostring(c.label) end
        parts[#parts + 1] = table.concat(lines, "{br}")
    end
    for _, c in ipairs(closed) do parts[#parts + 1] = tr("Not open to you: {label}. {why}", { label = tostring(c.label), why = tostring(c.why or "") }) end
    local text = table.concat(parts, "{br}{br}") .. tr("{br}{br}Left unanswered for {n} days: {what}.", { n = left, what = silenceWords(T, B, s, tid, node) })
    local key = table.concat({ tid, sc.node, #th.path, page }, "|")
    local bWords = nil
    if b == MORE then bWords = tr("Something else ({n} more)", { n = #open - page }) elseif b then bWords = b.label end
    return { kind = "scene", key = key, tale = tid, node = sc.node, step = #th.path, page = page, pages = pages,
        a = a.id, b = (b == MORE) and MORE or (b and b.id) or nil, asked = s.day,
        req = { id = ASKER, key = key, title = sc.title, text = text, a = a.label, b = bWords, follows = follows == true, days = left } }
end
-- ask the village events for the card in hand (again each day: the same key changes nothing there and tells how it
-- stands). Once it is on the player's screen, the scene's days to answer begin.
local function askCard(d, s)
    local c = d.card
    if not c then return end
    local ok, yes, state = pcall(API.ask, SERVICE, c.req)
    if not ok or yes == nil then c.state = "the village events gave no answer"; return end
    if yes == false then c.state = "not taken: " .. tostring(state); return end
    c.state = tostring(state or "queued")
    c.withdrawn = nil
    if c.state ~= "shown" and c.shown then
        -- it was on the screen and is not any more (the village events lost it, a save loaded): its days begin anew
        c.shown = nil
        if c.kind == "scene" and d.clock and d.clock.tale == c.tale and d.clock.node == c.node then d.clock = nil end
    end
    if c.state == "shown" then
        c.shown = c.shown or s.day
        if c.kind == "scene" then
            local ck = d.clock
            if not (ck and ck.tale == c.tale and ck.node == c.node) then
                d.clock = { tale = c.tale, node = c.node, from = s.day }
                local th = (d.ledger.threads or {})[c.tale]
                if th then th.awaitingSince = s.day end
            end
        end
    end
end
local function takeBack(c)
    if c and API.has and API.has(SERVICE) then pcall(API.ask, SERVICE, { id = ASKER, key = c.key, cancel = true }) end
end
-- a card that is not on the player's screen for us any more: its days to answer begin anew when it is shown again
local function unshow(d, c, state)
    c.shown, c.state = nil, state
    if c.kind == "scene" and d.clock and d.clock.tale == c.tale and d.clock.node == c.node then d.clock = nil end
end
-- The tales are switched off (ENABLED): the card asked of the village events is taken back, once, so that none is
-- shown with nobody listening. It stays in the record (d.card) and is asked for again when the tales are switched on.
local function standDown(d)
    local c = d.card
    if not c or c.withdrawn then return end
    if not (API.has and API.has(SERVICE)) then return end        -- (nobody to take it back from now: tried again the next day)
    takeBack(c)
    c.withdrawn = true
    unshow(d, c, "taken back: the tales are switched off")
    API.store.save()
end
-- While tales are shown in the game, a scene's days to answer run only while its card is on the player's screen:
-- a scene still waiting for its turn (or for a card that cannot be shown) is not settled by a silence the player
-- never chose. A scene with no answer open at all is left to its days, and lapses.
local function holdClocks(T, B, d, s)
    if API.settings.SHOW_IN_GAME == false then d.clock = nil; return end
    local threads = d.ledger.threads or {}
    local ck = d.clock
    if ck then
        local th = threads[ck.tale]
        if not (th and th.status == "open" and th.node == ck.node) then d.clock = nil; ck = nil end
    end
    for tid, th in pairs(threads) do
        if th.status == "open" and th.node then
            if ck and ck.tale == tid then
                th.awaitingSince = tonumber(ck.from) or th.awaitingSince
            else
                bandFor(d, s, tid)
                local okS, sc = pcall(T.scene, B, s, tid)
                local any = false
                if okS and type(sc) == "table" then for _, c in ipairs(sc.choices or {}) do if c.ok then any = true end end end
                if any then th.awaitingSince = s.day end
            end
        end
    end
end
-- what was said to an answer (or what silence brought), with what really changed, and the tale's ending if it ended
local function replyText(T, B, s, tid, r, did)
    local parts = {}
    if type(r.said) == "string" and r.said ~= "" then parts[#parts + 1] = r.said end
    if did and #did > 0 then parts[#parts + 1] = "(" .. table.concat(did, ", ") .. ")" end
    local text = table.concat(parts, " ")
    if r.ended then
        local story = B.stories[tid]
        local ending = story and story.endings and story.endings[r.ended]
        if ending then text = text .. (text ~= "" and "{br}{br}" or "") .. tostring(T.render(B, s, tid, ending)) end
    end
    return text
end
local function titleOf(T, B, s, tid, nodeName)
    local story = B.stories[tid]
    if not story then return tostring(tid) end
    local node = nodeName and story.nodes[nodeName] or nil
    return tostring(T.render(B, s, tid, (node and node.title) or story.title))
end
-- The reply to an answer when the tale rests or ends. With TELL_REPLY on (off unless the player switched it on) it
-- comes as one more card of news; otherwise it is kept in the record only (tales_status: recent; the ledger's log
-- has what was said, the outcomes what changed).
local function queueSaid(d, s, tid, title, text)
    if type(text) ~= "string" or text == "" then return end
    if API.settings.TELL_REPLY ~= true then
        remember(d.recent, { day = s.day, text = "the reply in " .. tostring(tid) .. " (kept here, no card for it): " .. text })
        return
    end
    remember(d.said, { tale = tid, title = title, text = text, day = s.day }, 6)
end
-- ---- moments acted out in the village
-- A few moments of the tales fit one of the scenes the Village scenes plugin plays (plugins/scenes: a gathering, a
-- feast, a vigil). When such an answer is given, or a tale ends so, the scene is asked for. Whether it is played is
-- the scenes' own matter (few people, never in a storm or a fire, days apart): the tale goes on the same either
-- way, and nothing of the tale waits for it. Not watched in play yet: ACT.proven ships false, and while it is false
-- nothing is ever asked and the setting is hidden.
-- The moments are named by the book's own ids and chosen from its scenes; no tale was changed for them.
--   AT    "tale/scene" = every answer given in that scene; "tale/scene/answer" = that answer only
--         (false: this answer has no scene, though its scene has one)
--   ENDS  "tale#outcome" = the tale ends so
local ACT = {
    proven = false,
    SERVICE = "scenes.play",
    AT = {
        ["tibb_wedding/wedding"] = "feast",              -- Tibb and Alys are married
        ["wat_meg/wedding"] = "feast",                   -- Wat and Meg are married
        ["harvest/supper"] = "feast",                    -- the harvest supper ...
        ["harvest/supper/none"] = false,                 -- ... unless none is given
        ["harvest/procession"] = "gathering",            -- the harvest home is brought in
        ["misrule/election"] = "gathering",              -- a Lord of Misrule is chosen ...
        ["misrule/election/forbid"] = false,             -- ... unless it is forbidden
        ["misrule/twelfth/wassail"] = "feast",           -- Twelfth Night: the wassail
        ["misrule/twelfth/orchard"] = "gathering",       -- Twelfth Night: out to the orchard
        ["bell/casting"] = "gathering",                  -- the bell is cast
        ["bell/naming"] = "vigil",                       -- the bell is hung and named
        ["wendreda/curse/mass"] = "vigil",               -- a mass against the friar's curse
        ["pig/trial"] = "gathering",                     -- the sow stands trial
        ["visitation/arrival"] = "gathering",            -- the bishop arrives ...
        ["visitation/arrival/dinner"] = "feast",         -- ... and is given a dinner
    },
    ENDS = {
        ["bell#rung_dawn"] = "vigil", ["bell#rung_late"] = "vigil", ["bell#pie"] = "vigil", ["bell#storm_bell"] = "vigil",   -- the bell rings
    },
}
-- the scene that fits what was just told on the bus, and the moment's name; nil when none does
local function sceneFor(event, info)
    if type(info) ~= "table" then return nil end
    if event == "tales.answered" then
        local at = tostring(info.tale) .. "/" .. tostring(info.node)
        local one = at .. "/" .. tostring(info.choice)
        if ACT.AT[one] ~= nil then return ACT.AT[one] or nil, one end
        return ACT.AT[at] or nil, at
    elseif event == "tales.ended" then
        local at = tostring(info.tale) .. "#" .. tostring(info.outcome)
        return ACT.ENDS[at], at
    end
    return nil
end
local function actOut(event, info)
    if not ACT.proven or API.settings.ENABLED == false or API.settings.ACT_OUT == false then return end
    if not (API.has and API.has(ACT.SERVICE)) then return end
    local scene, moment = sceneFor(event, info)
    if not scene then return end
    local ok, yes, state = pcall(API.ask, ACT.SERVICE, { scene = scene, by = ASKER, why = moment })
    local played = ok and yes == true
    RUN.acted = { scene = scene, moment = moment, played = played, answer = played and "begun" or tostring(ok and state or yes) }
end
if Bridge.TESTKIT then RUN.kitAct = { ACT = ACT, sceneFor = sceneFor } end
local function tell(event, info)
    if API.emit then pcall(API.emit, event, info) end
    pcall(actOut, event, info)
end
-- silence settled a scene (the engine's result r): its outcomes are made, and it is told like the village events
-- tell theirs ("No answer was given. ...")
local function settleSilence(T, B, d, s, r)
    bandFor(d, s, r.thread)
    if d.clock and d.clock.tale == r.thread then d.clock = nil end
    local did = outcomes(d, s, r.thread, r.world, "silence")
    remember(d.recent, { day = s.day, text = "no answer in " .. tostring(r.thread) .. ": " .. tostring(r.said or r.ended) })
    local text = replyText(T, B, s, r.thread, r, did)
    if text ~= "" then queueSaid(d, s, r.thread, titleOf(T, B, s, r.thread, r.node), tr("No answer was given. {text}", { text = text })) end
    if r.ended then tell("tales.ended", { tale = r.thread, outcome = r.ended }) end
end
-- One answer given: the ledger moves on, its outcomes are made. Returns the engine's result, with r.did (what
-- changed, in words) and r.held (what was only written down).
local function answer(T, B, d, s, tid, cid, how)
    bandFor(d, s, tid)
    local r = T.choose(B, s, tid, tostring(cid))
    if not r.ok then return r end
    r.did, r.held = outcomes(d, s, tid, r.world, how or ("answer " .. tostring(cid)))
    tell("tales.answered", { tale = tid, node = r.node, choice = r.choice, luck = r.luck })
    if r.ended then tell("tales.ended", { tale = tid, outcome = r.ended }) end
    return r
end
-- Show what is due, one card at a time: first a reply still to be told, then the card that follows the player's
-- own click (d.next), then the scene that has waited longest. Returns false and why when nothing can be shown.
local function present(T, B, d, s)
    local c = d.card
    if c and c.kind == "scene" then
        -- a card of a scene that no longer waits (answered by command, settled by silence, closed by another tale)
        local th = (d.ledger.threads or {})[c.tale]
        if not (th and th.status == "open" and th.node == c.node and #(th.path or {}) == c.step) then takeBack(c); d.card = nil; c = nil end
    end
    local can, why = canShow()
    if not can then
        if c then c.state = "not shown: " .. why end
        return false, why
    end
    if c and c.kind == "said" and not c.shown and (s.day - (tonumber(c.asked) or s.day)) > 2 * SAID_DAYS then
        -- news nobody could be told for a month is not kept in the way of the tale itself
        takeBack(c); d.card = nil; c = nil
    end
    if c then askCard(d, s); return true end
    if #d.said > 0 then
        local n = table.remove(d.said, 1)
        d.serial = (tonumber(d.serial) or 0) + 1
        local key = "said|" .. tostring(n.tale) .. "|" .. d.serial
        d.card = { kind = "said", key = key, tale = n.tale, asked = s.day,
            req = { id = ASKER, key = key, title = n.title, text = n.text, follows = true, days = SAID_DAYS } }
        askCard(d, s)
        return true
    end
    local nx = d.next
    d.next = nil
    local card = nil
    if type(nx) == "table" then
        local th = (d.ledger.threads or {})[nx.tale]
        if th and th.status == "open" and th.node then card = sceneCard(T, B, d, s, nx.tale, nx.page, nx.lead, true) end
    end
    if not card then
        if d.retry and s.day < d.retry then return true end
        for _, m in ipairs(T.awaiting(B, s)) do
            card = sceneCard(T, B, d, s, m.thread, 1, nil, false)
            if card then break end
        end
    end
    if card then
        -- (a key of its own for every card asked for: the same scene shown again is a new card to the village events)
        d.serial = (tonumber(d.serial) or 0) + 1
        card.key = card.key .. "|" .. d.serial
        card.req.key = card.key
        d.card = card
        d.retry = nil
        askCard(d, s)
    end
    return true
end
-- the village events told what became of a card of ours
local function handleAnswer(e)
    local d = data()
    local c = d.card
    if not c or c.key ~= e.key then return end                   -- (a card long gone, or not ours: nothing changes)
    if not API.settings.ENABLED then
        -- switched off: every tale stands still, so the answer is not taken. The card has left the player's screen
        -- with the click; it stays in the record and is asked for again when the tales are switched on.
        c.withdrawn = true
        unshow(d, c, "answered while the tales were switched off: not taken")
        remember(d.recent, { day = tonumber(e.day) or 0, text = "an answer came while the tales were switched off (" .. tostring(c.key) .. "): not taken" })
        API.store.save()
        return
    end
    local T, B, s = ready(nil, true)
    if not T then return end                                     -- (no game to answer in: the card is asked for again)
    if c.kind == "scene" then
        -- a late answer: the scene the card was for no longer waits (the tale ended, was closed by another tale, or
        -- moved on by command). Nothing is answered: the same button could mean another thing in the scene of now.
        local th = (d.ledger.threads or {})[c.tale]
        if not (th and th.status == "open" and th.node == c.node and #(th.path or {}) == c.step) then
            d.card = nil
            if d.clock and d.clock.tale == c.tale and d.clock.node == c.node then d.clock = nil end
            remember(d.recent, { day = s.day, text = "a late answer for " .. tostring(c.tale) .. " (" .. tostring(c.node) .. ") was not taken: that scene no longer waits" })
            present(T, B, d, s)
            API.store.save()
            return
        end
    end
    d.card = nil
    local which = tostring(e.choice)
    if c.kind == "said" then
        -- read, or never read: nothing more to it
    elseif which == "a" or which == "b" then
        local target = c[which]
        if target == MORE then
            d.next = { tale = c.tale, page = (tonumber(c.page) or 1) + 1 }
        elseif target then
            local node = B.stories[c.tale] and B.stories[c.tale].nodes[c.node] or {}
            local r = answer(T, B, d, s, c.tale, target, "answer " .. tostring(target))
            if not r.ok then
                -- (the means went elsewhere between the asking and the answer: the scene again, saying so)
                d.next = { tale = c.tale, page = 1, lead = tr("That cannot be done now. {why}", { why = tostring(r.why or "") }) }
            else
                local stays = node.haggle and r.next == c.node          -- a counter-offer: the same haggle, the same days
                if not stays and d.clock and d.clock.tale == c.tale then d.clock = nil end
                local words = replyText(T, B, s, c.tale, r, r.did)
                if r.next then d.next = { tale = c.tale, page = 1, lead = (not stays) and words or nil }
                else queueSaid(d, s, c.tale, c.req and c.req.title or titleOf(T, B, s, c.tale, c.node), words) end
            end
        end
    elseif which == "silent" then
        if c.kind == "scene" then
            -- the card lay unanswered for all its days: silence settles the scene now
            local th = (d.ledger.threads or {})[c.tale]
            if th and th.status == "open" and th.node == c.node then
                th.awaitingSince = s.day - 100000
                d.clock = nil
                for _, r in ipairs(T.silence(B, s)) do settleSilence(T, B, d, s, r) end
            end
        end
    else
        -- the game would not show it: asked for again in a few days (the scene's days do not run meanwhile)
        d.retry = s.day + RETRY_DAYS
        remember(d.recent, { day = s.day, text = "a card could not be shown (" .. tostring(c.key) .. ")" })
    end
    present(T, B, d, s)
    API.store.save()
end
-- One piece of work at a time: an answer that arrives while a day's work or a command is under way (the events
-- plugin answering inside our own asking) waits until that is done.
local function work(fn, ...)
    S.busy = true
    local r = table.pack(pcall(fn, ...))
    S.busy = false
    local n = 0
    while S.inbox and #S.inbox > 0 and n < 4 do
        n = n + 1
        local e = table.remove(S.inbox, 1)
        S.busy = true
        local ok, err = pcall(handleAnswer, e)
        S.busy = false
        if not ok and API then API.log("answer: " .. tostring(err)) end
    end
    if not r[1] then error(r[2], 0) end
    return table.unpack(r, 2, r.n)
end
local function onAnswered(e)
    if type(e) ~= "table" or e.id ~= ASKER then return end
    if S.busy then S.inbox = S.inbox or {}; S.inbox[#S.inbox + 1] = e; return end
    work(handleAnswer, e)
end

-- ---------------------------------------------------------------- beginning by itself
-- the first day a tale may begin: never in a game's first season, by the game's own count of days and by the days
-- the tales have seen of it (a game whose count does not start at nothing)
local function firstDayOf(d)
    local first = math.max(SEASON_DAYS, math.floor(tonumber(API.settings.FIRST_DAY) or 0))
    local seen = tonumber(d.firstSeen)
    if seen and seen < SEASON_DAYS then first = math.max(first, seen + SEASON_DAYS) end
    return first
end
local function mayBegin(d, s)
    if not API.settings.BEGIN_BY_ITSELF then return false, "tales do not begin by themselves (the setting is off)" end
    local can, why = canShow()
    if not can then return false, "a tale could not be shown: " .. why end
    local first = firstDayOf(d)
    if s.day < first then return false, "no tale begins before day " .. first .. " (never in a game's first season)" end
    if d.card or d.next or #d.said > 0 then return false, "something of a tale is still on its way to you" end
    local open, most = 0, math.floor(clamp(tonumber(API.settings.MAX_OPEN) or 1, 1, 3))
    for _, th in pairs(d.ledger.threads or {}) do if th.status == "open" then open = open + 1 end end
    if open >= most then return false, (most == 1) and "a tale is in hand" or "as many tales are in hand as may be" end
    return true
end
-- a follow-up that would begin ANOTHER tale waits while as many tales are in hand as may be
local function holdBeginnings(d, s, most)
    local threads = d.ledger.threads or {}
    local open = 0
    for _, th in pairs(threads) do if th.status == "open" then open = open + 1 end end
    for _, t in ipairs(d.ledger.timers or {}) do
        if (tonumber(t.day) or 0) <= s.day and threads[t.thread] == nil then
            if open >= most then t.day = s.day + 1 else open = open + 1 end
        end
    end
end

-- ---------------------------------------------------------------- the day's work
local function dailyWork(cal)
    if not API.settings.ENABLED then standDown(data()); return end
    local d = data()
    if not d.firstSeen and type(cal) == "table" and tonumber(cal.daysTotal) then d.firstSeen = tonumber(cal.daysTotal); API.store.save() end
    local any = d.card ~= nil or d.next ~= nil or #d.said > 0 or #(d.ledger.timers or {}) > 0
    if not any then for _, th in pairs(d.ledger.threads or {}) do if th.status == "open" then any = true; break end end end
    -- nothing in hand: the village is looked at only on a day a tale could begin
    if not any and not mayBegin(d, { day = (type(cal) == "table" and tonumber(cal.daysTotal)) or 0 }) then return end
    local T, B, s = ready(nil, true)
    if not T then return end
    d.firstSeen = d.firstSeen or s.day
    local threads = d.ledger.threads or {}
    holdClocks(T, B, d, s)
    holdBeginnings(d, s, T.pace.maxOpen)
    -- a tale another tale begins is about the same company and the same lord
    local from = {}
    for _, t in ipairs(d.ledger.timers or {}) do if t.from and t.from ~= t.thread and threads[t.thread] == nil then from[t.thread] = t.from end end
    for _, f in ipairs(T.due(B, s)) do
        local th, src = d.ledger.threads[f.thread], from[f.thread] and d.ledger.threads[from[f.thread]] or nil
        if th and src and type(src.vars) == "table" and type(th.vars) == "table" then
            for _, k in ipairs({ "band", "lord" }) do if th.vars[k] == nil then th.vars[k] = src.vars[k] end end
        end
        if from[f.thread] then tell("tales.begun", { tale = f.thread }) end
        remember(d.recent, { day = s.day, text = f.thread .. " moves on to " .. tostring(f.node) })
    end
    for _, r in ipairs(T.silence(B, s)) do settleSilence(T, B, d, s, r) end
    if mayBegin(d, s) then
        -- a lord's tale needs a neighbour by name, who comes with the letters (the plan's phase 7): not by itself yet.
        -- A company's tale is about the company camped by the village now.
        local begun = T.begin(B, s,
            function(id, story) if story.kind == "company" and s.camped then d.bands[s.camped.key] = s.camped; return { band = s.camped.key } end return nil end,
            function(id, story) if story.kind == "lord" then return false end if story.kind == "company" and not s.camped then return false end return true end)
        if begun then
            remember(d.recent, { day = s.day, text = "a tale begins: " .. begun })
            tell("tales.begun", { tale = begun })
        end
    end
    present(T, B, d, s)
    API.store.save()
end

-- ---------------------------------------------------------------- commands (tales_<name>)
local function cmdStatus()
    local T, B = loadBook()
    local d = data()
    local can, whyNot = canShow()
    local out = { ok = T ~= nil, error = S.loadError, engine = T and T.version or nil, problems = S.problems, tales = {}, inHand = {},
        timers = {}, recent = d.recent, outcomes = d.world, worldReported = {},
        settings = { enabled = API.settings.ENABLED, beginByItself = API.settings.BEGIN_BY_ITSELF, shownInGame = API.settings.SHOW_IN_GAME ~= false,
            outcomesReal = API.settings.OUTCOMES_REAL ~= false, tellReply = API.settings.TELL_REPLY == true },
        shown = { can = can, why = whyNot, repliesWaiting = #d.said, clock = d.clock, retryOnDay = d.retry },
        begins = { firstDay = firstDayOf(d), firstSeenOnDay = d.firstSeen } }
    for _, rec in ipairs(d.world) do if not rec.made then out.worldReported[#out.worldReported + 1] = rec end end
    local c = d.card
    if c then
        out.shown.card = { kind = c.kind, tale = c.tale, scene = c.node, page = c.page, pages = c.pages, state = c.state, askedOnDay = c.asked, shownOnDay = c.shown,
            title = c.req and c.req.title, first = c.req and c.req.a, second = c.req and c.req.b,
            waitsForATurn = (c.req and c.req.follows ~= true) or nil }
        -- a card that waits for the village events' turn keeps waiting where they have none
        if c.state == "queued" and c.req and c.req.follows ~= true then
            local okP, pop = pcall(API.view.population)
            local people = okP and type(pop) == "table" and tonumber(pop.total) or nil
            if people and people < SMALL_VILLAGE then
                out.shown.note = "the village events have no turns in a settlement of fewer than " .. SMALL_VILLAGE .. " people (" .. people .. " now): the card waits, and no days are counted against it"
            end
        end
    end
    if B then
        for _, id in ipairs(B.order) do
            local st = B.stories[id]
            local th = (d.ledger.threads or {})[id]
            out.tales[#out.tales + 1] = { id = id, title = st.title, kind = st.kind, scenes = (function() local n = 0; for _ in pairs(st.nodes or {}) do n = n + 1 end; return n end)(),
                state = th and (th.status .. (th.node and (" at " .. th.node) or (th.status == "open" and ", waiting for a follow-up" or "")) .. (th.outcome and (" (" .. th.outcome .. ")") or "")) or "not begun" }
        end
    end
    for _, t in ipairs(d.ledger.timers or {}) do out.timers[#out.timers + 1] = { day = t.day, tale = t.thread, scene = t.node } end
    for id, th in pairs(d.ledger.threads or {}) do if th.status == "open" then out.inHand[#out.inHand + 1] = id end end
    -- would a tale begin by itself today, and if not, why not
    pcall(function()
        local cal = API.view.calendar()
        if not cal then out.begins.why = "no game running"; return end
        local okB, whyB = mayBegin(d, { day = tonumber(cal.daysTotal) or 0 })
        out.begins.byItself, out.begins.why = okB, whyB
    end)
    -- moments acted out in the village (plugins/scenes): what stands in the way, and how the last asking went
    local hasScenes = (API.has and API.has(ACT.SERVICE)) and true or false
    out.actedOut = { proven = ACT.proven, setting = API.settings.ACT_OUT ~= false, service = hasScenes, last = RUN.acted,
        would = (not ACT.proven and "nothing: not watched in play yet") or (API.settings.ACT_OUT == false and "nothing: switched off")
            or (not hasScenes and "nothing: the Village scenes are not running") or "ask for a scene at a wedding, a supper, a naming and the like" }
    return out
end
local function cmdOffers(args)
    local T, B, s, why = ready(bandVars(args))
    if not T then return { ok = false, error = why } end
    local snap = { day = s.day, season = s.season, people = s.people, silver = s.silver, wealth = s.wealth, retinue = s.retinue }
    return { ok = true, couldBegin = T.offers(B, s), village = snap }
end
-- { tale, band = "..." or { key, title, captain, regard }, lord = "a lord's name", show = true (ask for its card at once) }
local function cmdOpen(args)
    args = args or {}
    local vars = bandVars(args)
    local T, B, s, why = ready(vars)
    if not T then return { ok = false, error = why } end
    local tid = tostring(args.tale or "")
    local tv = nil
    if vars then tv = { band = vars.band.key } end
    if type(args.lord) == "string" and args.lord ~= "" then tv = tv or {}; tv.lord = args.lord end
    local th, err = T.open(B, s, tid, tv)
    if not th then return { ok = false, error = err } end
    local d = data()
    tell("tales.begun", { tale = tid })
    if args.show then d.next = { tale = tid, page = 1 } end
    local shown, whyNot = present(T, B, d, s)
    API.store.save()
    return { ok = true, tale = tid, scene = T.scene(B, s, tid), shown = shown and (d.card and d.card.state or "waits its turn") or ("not shown: " .. tostring(whyNot)) }
end
local function cmdScene(args)
    args = args or {}
    local T, B, s, why = ready(bandVars(args))
    if not T then return { ok = false, error = why } end
    local tid = tostring(args.tale or "")
    local sc = T.scene(B, s, tid)
    if not sc then return { ok = false, error = "nothing waits in " .. tid } end
    return { ok = true, scene = sc }
end
local function cmdChoose(args)
    args = args or {}
    local T, B, s, why = ready(bandVars(args))
    if not T then return { ok = false, error = why } end
    local tid = tostring(args.tale or "")
    local d = data()
    local r = answer(T, B, d, s, tid, tostring(args.choice or ""), "answer " .. tostring(args.choice))
    if not r.ok then return r end
    if d.clock and d.clock.tale == tid then d.clock = nil end
    present(T, B, d, s)
    API.store.save()
    r.worldNote = (API.settings.OUTCOMES_REAL ~= false) and "did: what really changed in the game; held: what was only written down, and why"
        or "outcomes are switched off: these world changes are written down, not made"
    r.nextScene = T.scene(B, s, tid)
    return r
end
local function cmdDue(args)
    local T, B, s, why = ready(bandVars(args))
    if not T then return { ok = false, error = why } end
    local d = data()
    local fired = T.due(B, s)
    local silent = T.silence(B, s)
    for _, r in ipairs(silent) do settleSilence(T, B, d, s, r) end
    present(T, B, d, s)
    API.store.save()
    return { ok = true, day = s.day, followUps = fired, silences = silent }
end
local function cmdMatters(args)
    local T, B, s, why = ready(bandVars(args))
    if not T then return { ok = false, error = why } end
    return { ok = true, matters = T.matters(B, s) }
end
-- The card as the village events would be asked to show it. { tale, page }: that tale's waiting scene (nothing is
-- asked, nothing changes); with no tale: the card in hand and how it stands.
local function cmdCard(args)
    args = args or {}
    local d = data()
    if not args.tale then
        local can, whyNot = canShow()
        return { ok = true, card = d.card, next = d.next, repliesWaiting = d.said, canShow = can, why = whyNot }
    end
    local T, B, s, why = ready(bandVars(args))
    if not T then return { ok = false, error = why } end
    local card, whyNone = sceneCard(T, B, d, s, tostring(args.tale), args.page, args.lead, false)
    if not card then return { ok = false, error = whyNone } end
    return { ok = true, card = card }
end
-- Ask for a card now: { tale } that tale's waiting scene, as if it followed the player's own click (it does not wait
-- for the village events' turn); with no tale: whatever is due. For the live tests.
local function cmdShow(args)
    args = args or {}
    local T, B, s, why = ready(bandVars(args))
    if not T then return { ok = false, error = why } end
    local d = data()
    if args.tale then
        local th = (d.ledger.threads or {})[tostring(args.tale)]
        if not (th and th.status == "open" and th.node) then return { ok = false, error = "nothing waits in " .. tostring(args.tale) } end
        d.next = { tale = tostring(args.tale), page = tonumber(args.page) or 1 }
    end
    local shown, whyNot = present(T, B, d, s)
    API.store.save()
    return { ok = shown == true, error = (not shown) and whyNot or nil, card = d.card }
end
-- One world change by hand, for the live tests (one kind of change per test): { op = { "silver", 5 } },
-- { op = { "goods", 216, 2 } }, { op = { "lord", "Name", 1 } } ... Without go = true it only says what it would do.
local function cmdOutcome(args)
    args = args or {}
    local op = args.op
    if type(op) ~= "table" or type(op[1]) ~= "string" then return { ok = false, error = "give op = { \"silver\", 5 } (silver, wealth, goods, influence, favour, honour, retinue, lord, band)" } end
    if not MAKE[op[1]] then return { ok = false, error = "no proven way to make '" .. op[1] .. "'" } end
    local w = worldNow()
    if not w then return { ok = false, error = "no settlement of yours was found" } end
    if not args.go then return { ok = true, would = "make " .. table.concat((function() local t = {}; for i, v in ipairs(op) do t[i] = tostring(v) end; return t end)(), " ") .. " (send go = true to do it)" } end
    local d = data()
    local s = { day = tonumber((API.view.calendar() or {}).daysTotal) or 0 }
    local did, held = outcomes(d, s, tostring(args.tale or "by hand"), { op }, "by hand")
    API.store.save()
    return { ok = #held == 0, did = did, held = held }
end
-- A whole walk on a COPY of the ledger: { tale, choices = { "examine", "spare" }, days = 0 } or { tale, steps = { { choose = "buy" }, { pass = 36 }, ... } }.
-- The village is the real one, read now; the ledger and the world are copies (T.simulate makes the world changes on them).
local function cmdDry(args)
    args = args or {}
    local vars = bandVars(args)
    local T, B, s, why = ready(vars)
    if not T then return { ok = false, error = why } end
    s.ledger = deepCopy(s.ledger)
    -- the stock of every good the book asks about, read through the lazy reader BEFORE it is taken off (taken off
    -- first, the dry run saw an empty village store); then a plain copy the walk may change
    local goods = {}
    for _, item in ipairs({ 6, 12, 16, 18, 28, 172, 216, 330, 335 }) do goods[item] = tonumber(s.goods[item]) or 0 end
    s.goods = goods
    local tid = tostring(args.tale or "")
    local lines = {}
    local function show()
        local sc = T.scene(B, s, tid)
        if not sc then lines[#lines + 1] = "(nothing waits in " .. tid .. ")"; return end
        lines[#lines + 1] = "== " .. tostring(sc.title) .. " [day " .. s.day .. "]" .. (sc.speakerName and (" - " .. sc.speakerName .. ", " .. tostring(sc.moodWords)) or "")
        lines[#lines + 1] = sc.text
        if sc.quip then lines[#lines + 1] = "(" .. sc.quip .. ")" end
        for _, rc in ipairs(sc.recall or {}) do lines[#lines + 1] = "You recall: " .. rc end
        for i, c in ipairs(sc.choices) do lines[#lines + 1] = i .. ". [" .. c.id .. "] " .. c.label .. (c.ok and "" or ("  [closed: " .. tostring(c.why) .. "]")) end
    end
    if not s.ledger.threads or not s.ledger.threads[tid] or s.ledger.threads[tid].status ~= "open" then
        if s.ledger.threads then s.ledger.threads[tid] = nil end
        local th, err = T.open(B, s, tid, vars and { band = vars.band.key } or nil)
        if not th then return { ok = false, error = err } end
    end
    local steps = args.steps
    if type(steps) ~= "table" then
        steps = {}
        for _, c in ipairs(args.choices or {}) do steps[#steps + 1] = { choose = c } end
    end
    show()
    for _, st in ipairs(steps) do
        if st.pass then
            s.day = s.day + (tonumber(st.pass) or 0)
            for _, f in ipairs(T.due(B, s)) do lines[#lines + 1] = "... day " .. s.day .. ": " .. f.thread .. " moves on to " .. tostring(f.node) end
            for _, r in ipairs(T.silence(B, s)) do
                local did = T.simulate(s, r.world)
                lines[#lines + 1] = "... no answer: " .. tostring(r.said or r.ended) .. (#did > 0 and (" [" .. table.concat(did, ", ") .. "]") or "")
            end
        else
            local r = T.choose(B, s, tid, tostring(st.choose))
            if not r.ok then lines[#lines + 1] = "> " .. tostring(st.choose) .. ": refused (" .. tostring(r.why) .. ")"; break end
            local did = T.simulate(s, r.world)
            lines[#lines + 1] = "> " .. tostring(r.label or st.choose) .. (r.luck and ("  (" .. r.luck .. " luck)") or "")
            if r.said then lines[#lines + 1] = "  " .. r.said end
            if #did > 0 then lines[#lines + 1] = "  [" .. table.concat(did, ", ") .. "]" end
            if r.ended then lines[#lines + 1] = "  [the tale ends: " .. r.ended .. "]" end
        end
        show()
    end
    return { ok = true, transcript = lines, note = "a copy: the save's record and the game are untouched" }
end
local function cmdReset(args)
    args = args or {}
    local d = data()
    if args.tale then
        local tid = tostring(args.tale)
        if d.ledger.threads then d.ledger.threads[tid] = nil end
        local keep = {}
        for _, t in ipairs(d.ledger.timers or {}) do if t.thread ~= tid then keep[#keep + 1] = t end end
        d.ledger.timers = keep
        if d.ledger.unlocked then d.ledger.unlocked[tid] = nil end
        if d.card and d.card.tale == tid then takeBack(d.card); d.card = nil end
        if d.next and d.next.tale == tid then d.next = nil end
        if d.clock and d.clock.tale == tid then d.clock = nil end
        local said = {}
        for _, n in ipairs(d.said) do if n.tale ~= tid then said[#said + 1] = n end end
        d.said = said
    else
        takeBack(d.card)
        d.ledger, d.world, d.recent, d.said = {}, {}, {}, {}
        d.card, d.next, d.clock, d.retry = nil, nil, nil, nil
    end
    API.store.save()
    return { ok = true, reset = args.tale or "everything" }
end

return {
    name = "tales",
    title = "Tales",
    version = "0.2.0",
    api = "1",
    about = "Not in play yet: stories that branch and remember you, such as a friar with a doubtful relic or a mercenary's goat.",
    author = "Domesday",
    settings = {
        ENABLED = { type = "bool", default = true, text = "The tales' record is kept, and what follows from your answers comes due. Off: every tale stands still." },
        SHOW_IN_GAME = { type = "bool", default = true, order = 1, since = "0.2.0", label = "Tales come as village events",
            text = "A scene of a tale takes the place of one village event, on the same card. Off: nothing of a tale is shown." },
        TELL_REPLY = { type = "bool", default = false, order = 2, since = "0.2.0", label = "A card for the reply",
            text = "When a tale rests or ends, what was said to your answer comes as one more short card. Off: no card more; the reply is kept in the record, and when the tale goes straight on it is told on the next scene's card." },
        OUTCOMES_REAL = { type = "bool", default = true, order = 3, since = "0.2.0", label = "Answers cost and bring what they say",
            text = "Silver, goods, influence and the like change with your answer. Off: the change is only written down." },
        ACT_OUT = { type = "bool", default = true, order = 3.5, hide = not ACT.proven, label = "Act out moments of a tale in the village",
            text = "At a wedding, a harvest supper, the naming of a bell and the like, a few villagers come together for a short while. Off: a tale is told in words only." },
        BEGIN_BY_ITSELF = { type = "bool", default = false, order = 4, group = "When tales begin", label = "Tales begin by themselves",
            text = "A tale may begin when one fits the village. Off: a tale begins only when it is started by hand." },
        MAX_OPEN = { type = "number", default = 1, min = 1, max = 3, step = 1, order = 5, group = "When tales begin", label = "Tales in hand at once",
            text = "No new tale begins while this many are still running." },
        GAP_DAYS = { type = "number", default = 40, min = 10, max = 365, step = 5, unit = "days", order = 6, group = "When tales begin", label = "Days between two tales",
            text = "At least this many game days pass between one tale beginning and the next." },
        FIRST_DAY = { type = "number", default = 120, min = 100, max = 720, step = 10, unit = "days", order = 7, group = "When tales begin", label = "First day a tale may begin",
            text = "Counted from the start of the game. Never in the first season, whatever is set here." },
    },
    start = function(api)
        API = api
        RUN.on = true
        loadBook()
        api.onDay(function(cal) local ok, e = pcall(work, dailyWork, cal); if not ok then api.log("day: " .. tostring(e)) end end)
        -- the village events tell what became of a card (their own tick, on the game thread; never from a hook)
        api.on("events.answered", function(e) local ok, err = pcall(onAnswered, e); if not ok then api.log("answer: " .. tostring(err)) end end)
        api.command("status", cmdStatus)
        api.command("offers", cmdOffers)
        api.command("open", function(args) return work(cmdOpen, args) end)
        api.command("scene", cmdScene)
        api.command("choose", function(args) return work(cmdChoose, args) end)
        api.command("due", function(args) return work(cmdDue, args) end)
        api.command("matters", cmdMatters)
        api.command("card", cmdCard)
        api.command("show", function(args) return work(cmdShow, args) end)
        api.command("outcome", function(args) return work(cmdOutcome, args) end)
        api.command("dry", cmdDry)
        api.command("reset", function(args) return work(cmdReset, args) end)
        if S.loadError then api.log("could not load: " .. S.loadError) end
        -- switched off by its own setting: what was asked of the village events is taken back (one record looked
        -- at, one cancel; while the events do not answer yet it is tried again at each day's turn)
        if not api.settings.ENABLED then pcall(function() standDown(data()) end) end
    end,
    reloaded = function(api) API = api; S.busy = false; S.inbox = nil end,
    -- Stopped (switched off on the Mods page, or about to be started again after a changed setting or file): nobody
    -- listens for an answer from now on. The card in hand has its days to answer set back (they begin anew when a
    -- running plugin sees it shown), and, unless the plugin is running again a few seconds later, it is taken back
    -- through the village events' cancel. It stays in the record and is asked for again when the tales run again.
    stop = function(api)
        RUN.on = false
        local okD, d = pcall(data)
        local c = okD and type(d) == "table" and d.card or nil
        if not c then return end
        if c.kind == "scene" and d.clock and d.clock.tale == c.tale and d.clock.node == c.node then d.clock = nil end
        c.shown = nil
        local key = c.key
        local function back()
            if RUN.on then return end                            -- (it was only a restart: the card stays where it is)
            local D = Bridge.Domesday
            if D and D.has and D.ask and D.has(SERVICE) then pcall(D.ask, SERVICE, { id = ASKER, key = key, cancel = true }) end
        end
        if Bridge.after then Bridge.after(STOP_CANCEL_MS, back) else back() end
    end,
}
